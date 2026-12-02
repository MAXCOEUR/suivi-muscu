import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/models.dart';
import '../format.dart';
import '../logic/stats.dart';
import '../scope.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'exercise_form_screen.dart';
import 'summary_screen.dart';

/// Écran de saisie d'une séance : la séance en cours ([workoutId] nul) ou une
/// séance passée à modifier.
class WorkoutScreen extends StatefulWidget {
  final int? workoutId;
  const WorkoutScreen({super.key, this.workoutId});

  @override
  State<WorkoutScreen> createState() => _WorkoutScreenState();
}

class _WorkoutScreenState extends State<WorkoutScreen> {
  Timer? _clock;

  bool get _live => widget.workoutId == null;

  @override
  void initState() {
    super.initState();
    if (_live) {
      _clock = Timer.periodic(const Duration(seconds: 30), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  Workout? _workout(AppState s) => _live
      ? s.active
      : s.workouts.where((w) => w.id == widget.workoutId).firstOrNull;

  Future<void> _update(Workout w) => AppScope.read(context).updateWorkout(w);

  Future<void> _addExercise(Workout w) async {
    final state = AppScope.read(context);
    final ex = await Navigator.push<Exercise>(
      context,
      MaterialPageRoute(
        builder: (_) => ExercisePickerScreen(
          exclude: {for (final we in w.exercises) we.exerciseId},
        ),
      ),
    );
    if (ex == null) return;
    var entry = state.buildEntry(ex);
    if (!_live) {
      entry = entry.copyWith(
          sets: [for (final s in entry.sets) s.copyWith(done: true)]);
    }
    await _update(w.copyWith(exercises: [...w.exercises, entry]));
  }

  Future<void> _finish(Workout w) async {
    final state = AppScope.read(context);
    final done = workoutDoneSets(w);
    final pending = w.exercises
        .fold<int>(0, (n, we) => n + we.sets.where((s) => !s.done).length);
    if (done == 0) {
      final ok = await confirm(context,
          title: 'Aucune série validée',
          message: 'La séance sera supprimée. Continuer ?',
          ok: 'Supprimer',
          destructive: true);
      if (!ok) return;
      await state.discardWorkout();
      if (mounted) Navigator.pop(context);
      return;
    }
    final ok = await confirm(
      context,
      title: 'Terminer la séance ?',
      message: pending > 0
          ? '$pending série${pending > 1 ? 's' : ''} non validée${pending > 1 ? 's' : ''} ne ser${pending > 1 ? 'ont' : 'a'} pas enregistrée${pending > 1 ? 's' : ''}.'
          : null,
      ok: 'Terminer',
    );
    if (!ok) return;
    final id = w.id;
    await state.finishWorkout();
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => SummaryScreen(workoutId: id!, justFinished: true)),
    );
  }

  Future<void> _menu(Workout w, String action) async {
    final state = AppScope.read(context);
    switch (action) {
      case 'note':
        final n = await askText(context,
            title: 'Note de séance', initial: w.note, maxLines: 4);
        if (n != null) await _update(w.copyWith(note: n));
      case 'rename':
        final n = await askText(context, title: 'Nom de la séance', initial: w.name);
        if (n != null && n.isNotEmpty) await _update(w.copyWith(name: n));
      case 'date':
        final d = await showDatePicker(
          context: context,
          initialDate: w.start,
          firstDate: DateTime(2015),
          lastDate: DateTime.now(),
        );
        if (d == null || !mounted) return;
        final t = await showTimePicker(
            context: context, initialTime: TimeOfDay.fromDateTime(w.start));
        final start = DateTime(d.year, d.month, d.day, t?.hour ?? w.start.hour,
            t?.minute ?? w.start.minute);
        final dur = (w.end ?? start).difference(w.start);
        await _update(w.copyWith(start: start, end: start.add(dur)));
      case 'discard':
        final ok = await confirm(context,
            title: 'Abandonner la séance ?',
            message: 'Toutes les séries saisies seront perdues.',
            ok: 'Abandonner',
            destructive: true);
        if (!ok) return;
        await state.discardWorkout();
        if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final w = _workout(state);
    if (w == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Séance introuvable')),
      );
    }
    final t = Theme.of(context);
    final done = workoutDoneSets(w);
    final total = w.exercises.fold<int>(0, (n, we) => n + we.sets.length);
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(w.name),
            Text(
              _live
                  ? '${fmtDuration(w.duration)} · $done/$total séries'
                  : '${fmtDay(w.start)} · ${fmtTime(w.start)}',
              style: t.textTheme.bodySmall
                  ?.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            onSelected: (a) => _menu(w, a),
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'note', child: Text('Note de séance')),
              const PopupMenuItem(value: 'rename', child: Text('Renommer')),
              if (!_live)
                const PopupMenuItem(value: 'date', child: Text('Changer la date')),
              if (_live)
                const PopupMenuItem(value: 'discard', child: Text('Abandonner la séance')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 140),
        children: [
          if (w.note.isNotEmpty)
            Card(
              child: ListTile(
                leading: const Icon(Icons.sticky_note_2_outlined),
                title: Text(w.note),
                onTap: () => _menu(w, 'note'),
              ),
            ),
          for (final (i, we) in w.exercises.indexed)
            if (state.exercise(we.exerciseId) case final ex?)
              ExerciseCard(
                key: ValueKey('ex-${we.exerciseId}'),
                workout: w,
                index: i,
                exercise: ex,
                live: _live,
                onChanged: _update,
              ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _addExercise(w),
            icon: const Icon(Icons.add),
            label: const Text('Ajouter un exercice'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          const SizedBox(height: 12),
          if (_live)
            FilledButton.icon(
              onPressed: () => _finish(w),
              icon: const Icon(Icons.flag),
              label: const Text('Terminer la séance'),
            )
          else
            FilledButton.icon(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.check),
              label: const Text('Terminé'),
            ),
        ],
      ),
      bottomNavigationBar: _live ? RestTimerBar(timer: state.restTimer) : null,
    );
  }
}

/// Carte d'un exercice dans la séance : dernière fois, séries à valider.
class ExerciseCard extends StatelessWidget {
  final Workout workout;
  final int index;
  final Exercise exercise;
  final bool live;
  final Future<void> Function(Workout) onChanged;

  const ExerciseCard({
    super.key,
    required this.workout,
    required this.index,
    required this.exercise,
    required this.live,
    required this.onChanged,
  });

  WorkoutExercise get entry => workout.exercises[index];

  Future<void> _setEntry(WorkoutExercise e) {
    final list = [...workout.exercises];
    list[index] = e;
    return onChanged(workout.copyWith(exercises: list));
  }

  Future<void> _setSet(int i, SetEntry s) {
    final sets = [...entry.sets];
    sets[i] = s;
    return _setEntry(entry.copyWith(sets: sets));
  }

  Future<void> _menu(BuildContext context, String a) async {
    final list = [...workout.exercises];
    switch (a) {
      case 'note':
        final n = await askText(context,
            title: 'Note — ${exercise.name}', initial: entry.note, maxLines: 3);
        if (n != null) await _setEntry(entry.copyWith(note: n));
      case 'up':
        if (index == 0) return;
        final e = list.removeAt(index);
        list.insert(index - 1, e);
        await onChanged(workout.copyWith(exercises: list));
      case 'down':
        if (index >= list.length - 1) return;
        final e = list.removeAt(index);
        list.insert(index + 1, e);
        await onChanged(workout.copyWith(exercises: list));
      case 'rest':
        final v = await pickRest(context, exercise.restSeconds);
        if (v != null && context.mounted) {
          await AppScope.read(context).saveExercise(exercise.copyWith(restSeconds: v));
        }
      case 'edit':
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ExerciseFormScreen(exercise: exercise)),
        );
      case 'remove':
        final ok = !entry.sets.any((s) => s.done) ||
            await confirm(context,
                title: 'Retirer ${exercise.name} ?',
                message: 'Les séries validées de cet exercice seront perdues.',
                ok: 'Retirer',
                destructive: true);
        if (!ok) return;
        list.removeAt(index);
        await onChanged(workout.copyWith(exercises: list));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = Theme.of(context);
    final last = state.lastFor(exercise.id!, current: workout);
    final bw = bodyWeightAt(state.bodyWeights, workout.start);
    final before = computeRecords(exercise, state.workouts,
        excludeWorkoutId: workout.id, before: workout.start, bodyWeight: bw);
    final sug = last == null || !live || !state.settings.suggestProgress
        ? null
        : suggestNext(exercise, last.entry, targetReps: entry.targetReps);
    final allDone = entry.sets.isNotEmpty && entry.sets.every((s) => s.done);

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (allDone)
                  const Padding(
                    padding: EdgeInsets.only(right: 6),
                    child: Icon(Icons.check_circle, color: Brand.success, size: 20),
                  ),
                Expanded(
                  child: Text(exercise.name,
                      style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                ),
                PopupMenuButton<String>(
                  onSelected: (a) => _menu(context, a),
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'note', child: Text('Note')),
                    PopupMenuItem(
                        value: 'rest',
                        child: Text('Repos : ${fmtRest(exercise.restSeconds)}')),
                    const PopupMenuItem(value: 'up', child: Text('Monter')),
                    const PopupMenuItem(value: 'down', child: Text('Descendre')),
                    const PopupMenuItem(value: 'edit', child: Text('Modifier l’exercice')),
                    const PopupMenuItem(value: 'remove', child: Text('Retirer de la séance')),
                  ],
                ),
              ],
            ),
            if (last != null)
              Padding(
                padding: const EdgeInsets.only(right: 8, bottom: 2),
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(
                      text: 'Dernière fois (${fmtAgo(last.workout.start)}) : ',
                      style: TextStyle(color: t.colorScheme.onSurfaceVariant),
                    ),
                    TextSpan(
                      text: summarizeSets(exercise, last.entry.doneSets),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ]),
                  style: t.textTheme.bodyMedium,
                ),
              )
            else
              Text('Première fois : choisis ta charge',
                  style: TextStyle(color: t.colorScheme.onSurfaceVariant)),
            if (sug != null && sug.progress)
              Container(
                margin: const EdgeInsets.only(top: 6, right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: t.colorScheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(Icons.trending_up, size: 18, color: t.colorScheme.primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        sug.reason ?? '',
                        style: TextStyle(
                            color: t.colorScheme.primary, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            if (entry.note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('📝 ${entry.note}', style: t.textTheme.bodySmall),
              ),
            if (exercise.note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('ℹ️ ${exercise.note}', style: t.textTheme.bodySmall),
              ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(
                children: [
                  SizedBox(
                      width: 30,
                      child: Text('Série', style: t.textTheme.labelSmall)),
                  Expanded(
                      child: Center(
                          child: Text(exercise.isBodyweight ? 'Lest (kg)' : 'Charge (kg)',
                              style: t.textTheme.labelSmall))),
                  Expanded(child: Center(child: Text('Reps', style: t.textTheme.labelSmall))),
                  const SizedBox(width: 44),
                ],
              ),
            ),
            for (final (i, s) in entry.sets.indexed)
              _SetRow(
                key: ValueKey('set-$index-$i-${entry.sets.length}'),
                number: i + 1,
                set: s,
                exercise: exercise,
                isRecord: isRecordSet(exercise, s, before, bodyWeight: bw),
                onChanged: (ns) => _setSet(i, ns),
                onDelete: () => _setEntry(entry.copyWith(
                    sets: [...entry.sets]..removeAt(i))),
                onToggle: () async {
                  final nowDone = !s.done;
                  await _setSet(
                      i,
                      nowDone
                          ? s.copyWith(done: true, doneAt: live ? DateTime.now() : null)
                          : s.copyWith(done: false, clearDoneAt: true));
                  if (!context.mounted) return;
                  if (nowDone) {
                    HapticFeedback.mediumImpact();
                    if (live && state.settings.autoStartRest) {
                      final next = _nextLabel(state, i);
                      state.restTimer.start(exercise.restSeconds, label: next);
                    }
                  }
                },
              ),
            Row(
              children: [
                TextButton.icon(
                  onPressed: () {
                    final base = entry.sets.isEmpty
                        ? SetEntry(reps: entry.targetReps > 0 ? entry.targetReps : 10)
                        : entry.sets.last.copyWith(warmup: false, clearDoneAt: true);
                    _setEntry(entry.copyWith(sets: [...entry.sets, base.copyWith(done: !live)]));
                  },
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Série'),
                ),
                const Spacer(),
                if (entry.sets.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(
                      'Volume ${fmtVolume(entry.doneSets.fold(0.0, (v, s) => v + effectiveWeight(exercise, s, bw) * s.reps))}',
                      style: t.textTheme.bodySmall
                          ?.copyWith(color: t.colorScheme.onSurfaceVariant),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Libellé de la prochaine série, pour la notification de fin de repos.
  String _nextLabel(AppState state, int justDone) {
    final sets = entry.sets;
    for (var j = justDone + 1; j < sets.length; j++) {
      if (!sets[j].done) {
        return '${exercise.name} — ${fmtLoad(exercise, sets[j].weight)} × ${sets[j].reps}';
      }
    }
    for (var k = index + 1; k < workout.exercises.length; k++) {
      final we = workout.exercises[k];
      final ex = state.exercise(we.exerciseId);
      final s = we.sets.where((s) => !s.done).firstOrNull;
      if (ex != null && s != null) {
        return '${ex.name} — ${fmtLoad(ex, s.weight)} × ${s.reps}';
      }
    }
    return '';
  }
}

class _SetRow extends StatelessWidget {
  final int number;
  final SetEntry set;
  final Exercise exercise;
  final bool isRecord;
  final ValueChanged<SetEntry> onChanged;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  const _SetRow({
    super.key,
    required this.number,
    required this.set,
    required this.exercise,
    required this.isRecord,
    required this.onChanged,
    required this.onToggle,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final inc = exercise.increment > 0 ? exercise.increment : 2.5;
    double round(double v) => (v * 100).round() / 100;
    final minW = exercise.isBodyweight ? -200.0 : 0.0;
    return Dismissible(
      key: ValueKey('dismiss-$number-${set.hashCode}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        color: t.colorScheme.errorContainer,
        child: Icon(Icons.delete_outline, color: t.colorScheme.onErrorContainer),
      ),
      onDismissed: (_) => onDelete(),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.only(top: 4, right: 8),
        padding: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          color: set.done ? Brand.success.withValues(alpha: 0.13) : null,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 30,
              child: InkWell(
                onTap: () => onChanged(set.copyWith(warmup: !set.warmup)),
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    children: [
                      Text(
                        set.warmup ? 'É' : '$number',
                        textAlign: TextAlign.center,
                        style: t.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: set.warmup ? t.colorScheme.tertiary : null,
                        ),
                      ),
                      if (isRecord)
                        const Icon(Icons.emoji_events, size: 14, color: Brand.gold),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: Center(
                child: FittedBox(
                  child: NumberStepper(
                    dense: true,
                    display: exercise.isBodyweight && set.weight == 0
                        ? 'PDC'
                        : fmtNum(set.weight),
                    onMinus: () => onChanged(set.copyWith(
                        weight: round((set.weight - inc).clamp(minW, 1000)))),
                    onPlus: () => onChanged(set.copyWith(weight: round(set.weight + inc))),
                    onTap: () async {
                      final v = await askNumber(context,
                          title: exercise.isBodyweight ? 'Lest / assistance' : 'Charge',
                          initial: set.weight,
                          suffix: 'kg',
                          allowNegative: exercise.isBodyweight,
                          helper: exercise.isBodyweight
                              ? '0 = poids du corps, négatif = assistance'
                              : null);
                      if (v != null) onChanged(set.copyWith(weight: round(v)));
                    },
                  ),
                ),
              ),
            ),
            Expanded(
              child: Center(
                child: FittedBox(
                  child: NumberStepper(
                    dense: true,
                    display: '${set.reps}',
                    onMinus: () =>
                        onChanged(set.copyWith(reps: (set.reps - 1).clamp(0, 999))),
                    onPlus: () => onChanged(set.copyWith(reps: set.reps + 1)),
                    onTap: () async {
                      final v = await askNumber(context,
                          title: 'Répétitions', initial: set.reps.toDouble(), decimal: false);
                      if (v != null) onChanged(set.copyWith(reps: v.round()));
                    },
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 44,
              child: IconButton.filled(
                onPressed: onToggle,
                style: IconButton.styleFrom(
                  backgroundColor:
                      set.done ? Brand.success : t.colorScheme.surfaceContainerHighest,
                  foregroundColor: set.done ? Colors.white : t.colorScheme.onSurfaceVariant,
                ),
                icon: const Icon(Icons.check),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Barre du minuteur de repos, en bas de l'écran de séance.
class RestTimerBar extends StatelessWidget {
  final Listenable timer;
  const RestTimerBar({super.key, required this.timer});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.read(context);
    return ListenableBuilder(
      listenable: timer,
      builder: (context, _) {
        final rt = state.restTimer;
        final t = Theme.of(context);
        if (!rt.running) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Row(
                children: [
                  Icon(Icons.timer_outlined, color: t.colorScheme.onSurfaceVariant),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('Le repos démarre quand tu valides une série',
                        style: t.textTheme.bodySmall
                            ?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                  ),
                  TextButton(
                    onPressed: () => rt.start(state.settings.defaultRestSeconds),
                    child: const Text('Lancer'),
                  ),
                ],
              ),
            ),
          );
        }
        return Material(
          color: t.colorScheme.surfaceContainerHigh,
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LinearProgressIndicator(
                  value: rt.progress,
                  minHeight: 4,
                  backgroundColor: Colors.transparent,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                  child: Row(
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Repos',
                              style: t.textTheme.labelMedium
                                  ?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                          Text(
                            fmtClock(rt.remainingSeconds),
                            style: t.textTheme.headlineMedium?.copyWith(
                              fontWeight: FontWeight.w900,
                              color: t.colorScheme.primary,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          rt.label.isEmpty ? '' : 'Ensuite : ${rt.label}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: t.textTheme.bodySmall,
                        ),
                      ),
                      TextButton(onPressed: () => rt.add(-15), child: const Text('−15')),
                      TextButton(onPressed: () => rt.add(15), child: const Text('+15')),
                      IconButton(
                        tooltip: 'Passer',
                        onPressed: rt.stop,
                        icon: const Icon(Icons.skip_next),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
