import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../app_state.dart';
import '../data/models.dart';
import '../format.dart';
import '../logic/stats.dart';
import '../scope.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/hold_timer.dart';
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
  bool _wakelock = false;

  /// Exercices terminés que l'utilisateur a rouverts.
  final _expanded = <int>{};

  /// Une clé stable par exercice (une GlobalObjectKey construite à chaque
  /// build sur une nouvelle chaîne recréait la carte à chaque modification).
  final _keys = <int, GlobalKey>{};
  GlobalKey _keyFor(int exerciseId) => _keys[exerciseId] ??= GlobalKey();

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
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_live && !_wakelock && AppScope.read(context).settings.keepScreenOn) {
      _wakelock = true;
      WakelockPlus.enable().catchError((_) {});
    }
  }

  @override
  void dispose() {
    _clock?.cancel();
    if (_wakelock) WakelockPlus.disable().catchError((_) {});
    super.dispose();
  }

  Workout? _workout(AppState s) => _live
      ? s.active
      : s.workouts.where((w) => w.id == widget.workoutId).firstOrNull;

  Future<void> _update(Workout w) => AppScope.read(context).updateWorkout(w);

  /// Modification annulable : barre « Annuler » qui restaure [before].
  void _undoable(Workout before, String message) {
    final state = AppScope.read(context);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: SnackBarAction(
            label: 'Annuler',
            onPressed: () => state.updateWorkout(before),
          ),
        ),
      );
  }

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
        sets: [for (final s in entry.sets) s.copyWith(done: true)],
      );
    }
    await _update(w.copyWith(exercises: [...w.exercises, entry]));
    _scrollTo(ex.id!);
  }

  void _scrollTo(int exerciseId) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _keyFor(exerciseId).currentContext;
      if (ctx != null && ctx.mounted) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeOutCubic,
          alignment: 0.04,
        );
      }
    });
  }

  /// Après la dernière série d'un exercice : on va au suivant non terminé.
  void _exerciseDone(Workout w, int index) {
    for (var k = 1; k <= w.exercises.length; k++) {
      final we = w.exercises[(index + k) % w.exercises.length];
      if (we.sets.any((s) => !s.done)) {
        _scrollTo(we.exerciseId);
        return;
      }
    }
  }

  Future<void> _finish(Workout w) async {
    final state = AppScope.read(context);
    final done = workoutDoneSets(w);
    final pending = w.exercises.fold<int>(
      0,
      (n, we) => n + we.sets.where((s) => !s.done).length,
    );
    if (done == 0) {
      final ok = await confirm(
        context,
        title: 'Aucune série validée',
        message: 'La séance sera supprimée. Continuer ?',
        ok: 'Supprimer',
        destructive: true,
      );
      if (!ok) return;
      await state.discardWorkout();
      if (mounted) Navigator.pop(context);
      return;
    }
    if (pending > 0) {
      final ok = await confirm(
        context,
        title: 'Terminer la séance ?',
        message:
            '$pending série${pending > 1 ? 's' : ''} non validée${pending > 1 ? 's' : ''} ne ser${pending > 1 ? 'ont' : 'a'} pas enregistrée${pending > 1 ? 's' : ''}.',
        ok: 'Terminer',
      );
      if (!ok) return;
    }
    final id = w.id;
    await state.finishWorkout();
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => SummaryScreen(workoutId: id!, justFinished: true),
      ),
    );
  }

  Future<void> _menu(Workout w, String action) async {
    final state = AppScope.read(context);
    switch (action) {
      case 'note':
        final n = await askText(
          context,
          title: 'Note de séance',
          initial: w.note,
          maxLines: 4,
        );
        if (n != null) await _update(w.copyWith(note: n));
      case 'rename':
        final n = await askText(
          context,
          title: 'Nom de la séance',
          initial: w.name,
        );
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
          context: context,
          initialTime: TimeOfDay.fromDateTime(w.start),
        );
        final start = DateTime(
          d.year,
          d.month,
          d.day,
          t?.hour ?? w.start.hour,
          t?.minute ?? w.start.minute,
        );
        final dur = (w.end ?? start).difference(w.start);
        await _update(w.copyWith(start: start, end: start.add(dur)));
      case 'discard':
        final ok = await confirm(
          context,
          title: 'Abandonner la séance ?',
          message: 'Toutes les séries saisies seront perdues.',
          ok: 'Abandonner',
          destructive: true,
        );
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

    // Série en cours : la première non validée.
    (int, int)? current;
    if (_live) {
      outer:
      for (final (i, we) in w.exercises.indexed) {
        for (final (j, s) in we.sets.indexed) {
          if (!s.done) {
            current = (i, j);
            break outer;
          }
        }
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Hero(
              tag: 'workout-title',
              child: Material(
                type: MaterialType.transparency,
                child: Text(w.name, style: t.appBarTheme.titleTextStyle),
              ),
            ),
            Text(
              _live
                  ? '${fmtDuration(w.duration)} · $done/$total séries'
                  : '${fmtDay(w.start)} · ${fmtTime(w.start)}',
              style: t.textTheme.bodySmall?.copyWith(
                color: t.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        bottom: _live && total > 0
            ? PreferredSize(
                preferredSize: const Size.fromHeight(3),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: done / total),
                  duration: const Duration(milliseconds: 400),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, _) => LinearProgressIndicator(
                    value: v,
                    minHeight: 3,
                    backgroundColor: Colors.transparent,
                  ),
                ),
              )
            : null,
        actions: [
          PopupMenuButton<String>(
            onSelected: (a) => _menu(w, a),
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'note', child: Text('Note de séance')),
              const PopupMenuItem(value: 'rename', child: Text('Renommer')),
              if (!_live)
                const PopupMenuItem(
                  value: 'date',
                  child: Text('Changer la date'),
                ),
              if (_live)
                const PopupMenuItem(
                  value: 'discard',
                  child: Text('Abandonner la séance'),
                ),
            ],
          ),
        ],
      ),
      body: ReorderableListView.builder(
        padding: EdgeInsets.fromLTRB(12, 4, 12, 140 + bottomInset(context)),
        buildDefaultDragHandles: false,
        itemCount: w.exercises.length,
        onReorderItem: (a, b) {
          final list = [...w.exercises];
          final e = list.removeAt(a);
          list.insert(b, e);
          HapticFeedback.mediumImpact();
          _update(w.copyWith(exercises: list));
        },
        proxyDecorator: (child, _, anim) => AnimatedBuilder(
          animation: anim,
          builder: (_, c) =>
              Transform.scale(scale: 1 + 0.03 * anim.value, child: c),
          child: Material(
            elevation: 8,
            borderRadius: BorderRadius.circular(20),
            child: child,
          ),
        ),
        header: w.note.isEmpty
            ? null
            : Card(
                child: ListTile(
                  leading: const Icon(Icons.sticky_note_2_outlined),
                  title: Text(w.note),
                  onTap: () => _menu(w, 'note'),
                ),
              ),
        itemBuilder: (context, i) {
          final we = w.exercises[i];
          final ex = state.exercise(we.exerciseId);
          final key = _keyFor(we.exerciseId);
          if (ex == null) return SizedBox(key: key);
          final allDone = we.sets.isNotEmpty && we.sets.every((s) => s.done);
          return ExerciseCard(
            key: key,
            workout: w,
            index: i,
            exercise: ex,
            live: _live,
            currentSet: current != null && current.$1 == i ? current.$2 : null,
            collapsed: _live && allDone && !_expanded.contains(we.exerciseId),
            onToggleCollapse: () => setState(() {
              if (!_expanded.remove(we.exerciseId)) {
                _expanded.add(we.exerciseId);
              }
            }),
            onChanged: _update,
            onUndoable: _undoable,
            onExerciseDone: () {
              _expanded.remove(we.exerciseId);
              _exerciseDone(state.active ?? w, i);
            },
          );
        },
        footer: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OutlinedButton.icon(
                onPressed: () => _addExercise(w),
                icon: const Icon(Icons.add),
                label: const Text('Ajouter un exercice'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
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
        ),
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
  final int? currentSet;
  final bool collapsed;
  final VoidCallback onToggleCollapse;
  final Future<void> Function(Workout) onChanged;
  final void Function(Workout before, String message) onUndoable;
  final VoidCallback onExerciseDone;

  const ExerciseCard({
    super.key,
    required this.workout,
    required this.index,
    required this.exercise,
    required this.live,
    required this.onChanged,
    required this.onUndoable,
    required this.onExerciseDone,
    required this.onToggleCollapse,
    this.currentSet,
    this.collapsed = false,
  });

  WorkoutExercise get entry => workout.exercises[index];

  Future<void> _setEntry(WorkoutExercise e) {
    final list = [...workout.exercises];
    list[index] = e;
    return onChanged(workout.copyWith(exercises: list));
  }

  /// Modifie une série ; si elle n'est pas encore validée, la nouvelle charge
  /// (ou le nouveau nombre de reps) est reportée sur les séries suivantes
  /// non validées qui avaient la même valeur.
  Future<void> _editSet(int i, SetEntry ns) {
    final old = entry.sets[i];
    final sets = [...entry.sets];
    sets[i] = ns;
    if (!old.done) {
      for (var j = i + 1; j < sets.length; j++) {
        final s = sets[j];
        if (s.done) continue;
        sets[j] = s.copyWith(
          weight: ns.weight != old.weight && s.weight == old.weight
              ? ns.weight
              : null,
          reps: ns.reps != old.reps && s.reps == old.reps ? ns.reps : null,
        );
      }
    }
    return _setEntry(entry.copyWith(sets: sets));
  }

  Future<void> _menu(BuildContext context, String a) async {
    final list = [...workout.exercises];
    switch (a) {
      case 'note':
        final n = await askText(
          context,
          title: 'Note — ${exercise.name}',
          initial: entry.note,
          maxLines: 3,
        );
        if (n != null) await _setEntry(entry.copyWith(note: n));
      case 'rest':
        final v = await pickRest(context, exercise.restSeconds);
        if (v != null && context.mounted) {
          await AppScope.read(context)
              .saveExercise(exercise.copyWith(restSeconds: v));
        }
      case 'edit':
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ExerciseFormScreen(exercise: exercise),
          ),
        );
      case 'remove':
        final before = workout;
        list.removeAt(index);
        await onChanged(workout.copyWith(exercises: list));
        onUndoable(before, '${exercise.name} retiré de la séance');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = Theme.of(context);
    final last = state.lastFor(exercise.id!, current: workout);
    final allDone = entry.sets.isNotEmpty && entry.sets.every((s) => s.done);
    final dragHandle = ReorderableDragStartListener(
      index: index,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 8, 8, 8),
        child: Icon(
          Icons.drag_indicator,
          color: t.colorScheme.onSurfaceVariant,
        ),
      ),
    );

    if (collapsed) {
      return Card(
        child: InkWell(
          onTap: onToggleCollapse,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
            child: Row(
              children: [
                dragHandle,
                const Icon(Icons.check_circle, color: Brand.success),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        exercise.name,
                        style: t.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        summarizeSets(exercise, entry.doneSets),
                        style: t.textTheme.bodySmall?.copyWith(
                          color: t.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.expand_more),
              ],
            ),
          ),
        ),
      );
    }

    final bw = bodyWeightAt(state.bodyWeights, workout.start);
    final before = computeRecords(
      exercise,
      state.workouts,
      excludeWorkoutId: workout.id,
      before: workout.start,
      bodyWeight: bw,
    );
    final sug = last == null || !live || !state.settings.suggestProgress
        ? null
        : suggestNext(exercise, last.entry, targetReps: entry.targetReps);
    final lastSets = last?.entry.doneSets ?? const <SetEntry>[];

    Future<void> toggle(int i, SetEntry s) async {
      final nowDone = !s.done;
      await _setSet(
        i,
        nowDone
            ? s.copyWith(done: true, doneAt: live ? DateTime.now() : null)
            : s.copyWith(done: false, clearDoneAt: true),
      );
      if (nowDone) {
        HapticFeedback.mediumImpact();
        if (live && state.settings.autoStartRest) {
          state.restTimer.start(
            exercise.restSeconds,
            label: _nextLabel(state, i),
          );
        }
        final remaining = entry.sets.indexed
            .where((e) => e.$1 != i && !e.$2.done)
            .length;
        if (live && remaining == 0) onExerciseDone();
      }
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 6, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                dragHandle,
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  transitionBuilder: (c, a) =>
                      ScaleTransition(scale: a, child: c),
                  child: allDone
                      ? const Padding(
                          key: ValueKey('done'),
                          padding: EdgeInsets.only(right: 6),
                          child: Icon(
                            Icons.check_circle,
                            color: Brand.success,
                            size: 20,
                          ),
                        )
                      : const SizedBox(key: ValueKey('todo')),
                ),
                Expanded(
                  child: Text(
                    exercise.name,
                    style: t.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (allDone && live)
                  IconButton(
                    tooltip: 'Replier',
                    onPressed: onToggleCollapse,
                    icon: const Icon(Icons.expand_less),
                  ),
                PopupMenuButton<String>(
                  onSelected: (a) => _menu(context, a),
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'note', child: Text('Note')),
                    PopupMenuItem(
                      value: 'rest',
                      child: Text('Repos : ${fmtRest(exercise.restSeconds)}'),
                    ),
                    const PopupMenuItem(
                      value: 'edit',
                      child: Text('Modifier l’exercice'),
                    ),
                    const PopupMenuItem(
                      value: 'remove',
                      child: Text('Retirer de la séance'),
                    ),
                  ],
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(left: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (last != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 8, bottom: 2),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text:
                                  'Dernière fois (${fmtAgo(last.workout.start)}) : ',
                              style: TextStyle(
                                color: t.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            TextSpan(
                              text: summarizeSets(exercise, lastSets),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        style: t.textTheme.bodyMedium,
                      ),
                    )
                  else
                    Text(
                      exercise.timed
                          ? 'Première fois : lance le chrono ▶ et tiens le plus longtemps possible'
                          : exercise.isBodyweight
                          ? 'Première fois : poids du corps, ajoute un lest (+) ou une assistance (−) si besoin'
                          : 'Première fois : choisis ta charge',
                      style: TextStyle(color: t.colorScheme.onSurfaceVariant),
                    ),
                  if (sug != null && sug.progress)
                    Container(
                      margin: const EdgeInsets.only(top: 6, right: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: t.colorScheme.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.trending_up,
                            size: 18,
                            color: t.colorScheme.primary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              sug.reason ?? '',
                              style: TextStyle(
                                color: t.colorScheme.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (entry.note.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '📝 ${entry.note}',
                        style: t.textTheme.bodySmall,
                      ),
                    ),
                  if (exercise.note.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        'ℹ️ ${exercise.note}',
                        style: t.textTheme.bodySmall,
                      ),
                    ),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 30,
                          child: Text('Série', style: t.textTheme.labelSmall),
                        ),
                        Expanded(
                          child: Center(
                            child: Text(
                              exercise.isBodyweight
                                  ? 'Lest (kg)'
                                  : 'Charge (kg)',
                              style: t.textTheme.labelSmall,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Center(
                            child: Text(
                              exercise.timed ? 'Durée' : 'Reps',
                              style: t.textTheme.labelSmall,
                            ),
                          ),
                        ),
                        const SizedBox(width: 48),
                      ],
                    ),
                  ),
                  for (final (i, s) in entry.sets.indexed)
                    _SetRow(
                      key: ObjectKey(s),
                      number: i + 1,
                      set: s,
                      exercise: exercise,
                      current: currentSet == i,
                      previous: i < lastSets.length
                          ? lastSets[i]
                          : lastSets.lastOrNull,
                      isRecord: isRecordSet(
                        exercise,
                        s,
                        before,
                        bodyWeight: bw,
                      ),
                      onChanged: (ns) => _editSet(i, ns),
                      onDelete: () {
                        final before = workout;
                        _setEntry(
                          entry.copyWith(sets: [...entry.sets]..removeAt(i)),
                        );
                        onUndoable(before, 'Série ${i + 1} supprimée');
                      },
                      onToggle: () => toggle(i, s),
                      onHold: live && exercise.timed && !s.done
                          ? () async {
                              final secs = await showHoldTimer(
                                context,
                                title: '${exercise.name} · série ${i + 1}',
                                targetSeconds: s.reps,
                              );
                              if (secs != null && secs > 0) {
                                await toggle(i, s.copyWith(reps: secs));
                              }
                            }
                          : null,
                    ),
                  Row(
                    children: [
                      TextButton.icon(
                        onPressed: () {
                          final base = entry.sets.isEmpty
                              ? SetEntry(
                                  reps: entry.targetReps > 0
                                      ? entry.targetReps
                                      : (exercise.timed ? 30 : 10),
                                )
                              : entry.sets.last.copyWith(
                                  warmup: false,
                                  clearDoneAt: true,
                                );
                          _setEntry(
                            entry.copyWith(
                              sets: [
                                ...entry.sets,
                                base.copyWith(done: !live),
                              ],
                            ),
                          );
                        },
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Série'),
                      ),
                      const Spacer(),
                      if (entry.sets.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Text(
                            exercise.timed
                                ? 'Total ${fmtRest(entry.doneSets.fold(0, (v, s) => v + s.reps))}'
                                : 'Volume ${fmtVolume(entry.doneSets.fold(0.0, (v, s) => v + effectiveWeight(exercise, s, bw) * s.reps))}',
                            style: t.textTheme.bodySmall?.copyWith(
                              color: t.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _setSet(int i, SetEntry s) {
    final sets = [...entry.sets];
    sets[i] = s;
    return _setEntry(entry.copyWith(sets: sets));
  }

  /// Libellé de la prochaine série, pour la notification de repos.
  String _nextLabel(AppState state, int justDone) {
    final sets = entry.sets;
    for (var j = justDone + 1; j < sets.length; j++) {
      if (!sets[j].done) {
        return '${exercise.name} — ${fmtSet(exercise, sets[j])}';
      }
    }
    for (var k = index + 1; k < workout.exercises.length; k++) {
      final we = workout.exercises[k];
      final ex = state.exercise(we.exerciseId);
      final s = we.sets.where((s) => !s.done).firstOrNull;
      if (ex != null && s != null) {
        return '${ex.name} — ${fmtSet(ex, s)}';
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
  final bool current;
  final SetEntry? previous;
  final ValueChanged<SetEntry> onChanged;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  /// Ouvre le chrono (exercices chronométrés, série non validée).
  final VoidCallback? onHold;

  const _SetRow({
    super.key,
    required this.number,
    required this.set,
    required this.exercise,
    required this.isRecord,
    required this.onChanged,
    required this.onToggle,
    required this.onDelete,
    this.current = false,
    this.previous,
    this.onHold,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final timed = exercise.timed;
    final repStep = timed ? 5 : 1;
    final inc = exercise.increment > 0 ? exercise.increment : 2.5;
    double round(double v) => (v * 100).round() / 100;
    final minW = exercise.isBodyweight ? -200.0 : 0.0;
    final bg = set.done
        ? Brand.success.withValues(alpha: 0.13)
        : current
        ? t.colorScheme.primary.withValues(alpha: 0.08)
        : Colors.transparent;
    return Dismissible(
      key: ObjectKey(set),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: t.colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          Icons.delete_outline,
          color: t.colorScheme.onErrorContainer,
        ),
      ),
      onDismissed: (_) => onDelete(),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
        margin: const EdgeInsets.only(top: 4, right: 8),
        padding: const EdgeInsets.symmetric(vertical: 2),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: current ? t.colorScheme.primary : Colors.transparent,
            width: 1.5,
          ),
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
                          color: set.warmup
                              ? t.colorScheme.tertiary
                              : current
                              ? t.colorScheme.primary
                              : null,
                        ),
                      ),
                      if (isRecord)
                        TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: 1),
                          duration: const Duration(milliseconds: 700),
                          curve: Curves.elasticOut,
                          builder: (_, v, c) =>
                              Transform.scale(scale: v, child: c),
                          child: const Icon(
                            Icons.emoji_events,
                            size: 15,
                            color: Brand.gold,
                          ),
                        ),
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
                    display: !exercise.isBodyweight
                        ? fmtNum(set.weight)
                        : set.weight == 0
                        ? 'PDC'
                        : set.weight > 0
                        ? '+${fmtNum(set.weight)}'
                        : '−${fmtNum(-set.weight)}',
                    onMinus: () => onChanged(
                      set.copyWith(
                        weight: round((set.weight - inc).clamp(minW, 1000)),
                      ),
                    ),
                    onPlus: () => onChanged(
                      set.copyWith(weight: round(set.weight + inc)),
                    ),
                    onTap: () async {
                      final v = await askNumber(
                        context,
                        title: exercise.isBodyweight
                            ? '${exercise.name} · lest / assistance'
                            : '${exercise.name} · charge',
                        initial: set.weight,
                        suffix: 'kg',
                        allowNegative: exercise.isBodyweight,
                        steps: [-inc, inc, inc * 2, inc * 4],
                        previous: previous?.weight,
                        helper: exercise.isBodyweight
                            ? '0 = poids du corps, négatif = assistance'
                            : null,
                      );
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
                    display: timed ? '${set.reps}s' : '${set.reps}',
                    onMinus: () => onChanged(
                      set.copyWith(reps: (set.reps - repStep).clamp(0, 3600)),
                    ),
                    onPlus: () =>
                        onChanged(set.copyWith(reps: set.reps + repStep)),
                    onTap: () async {
                      final v = await askNumber(
                        context,
                        title: timed
                            ? '${exercise.name} · durée'
                            : '${exercise.name} · répétitions',
                        initial: set.reps.toDouble(),
                        decimal: false,
                        suffix: timed ? 's' : null,
                        steps: timed ? const [-5, 5, 10, 15] : null,
                        previous: previous?.reps.toDouble(),
                      );
                      if (v != null) onChanged(set.copyWith(reps: v.round()));
                    },
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 48,
              height: 48,
              child: GestureDetector(
                onLongPress: onHold == null ? null : onToggle,
                child: IconButton.filled(
                  tooltip: onHold == null
                      ? null
                      : 'Lancer le chrono (appui long : valider tel quel)',
                  onPressed: onHold ?? onToggle,
                  style: IconButton.styleFrom(
                    backgroundColor: set.done
                        ? Brand.success
                        : current
                        ? t.colorScheme.primary
                        : t.colorScheme.surfaceContainerHighest,
                    foregroundColor: set.done || current
                        ? (set.done ? Colors.white : t.colorScheme.onPrimary)
                        : t.colorScheme.onSurfaceVariant,
                  ),
                  icon: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    transitionBuilder: (c, a) => ScaleTransition(
                      scale: CurvedAnimation(
                        parent: a,
                        curve: Curves.easeOutBack,
                      ),
                      child: c,
                    ),
                    child: Icon(
                      onHold != null ? Icons.play_arrow_rounded : Icons.check,
                      key: ValueKey((set.done, onHold != null)),
                      size: set.done || onHold != null ? 26 : 22,
                    ),
                  ),
                ),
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
        return AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          alignment: Alignment.bottomCenter,
          child: !rt.running
              ? SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Row(
                      children: [
                        Icon(
                          Icons.timer_outlined,
                          color: t.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Le repos démarre quand tu valides une série',
                            style: t.textTheme.bodySmall?.copyWith(
                              color: t.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () =>
                              rt.start(state.settings.defaultRestSeconds),
                          child: const Text('Lancer'),
                        ),
                      ],
                    ),
                  ),
                )
              : Material(
                  color: t.colorScheme.surfaceContainerHigh,
                  child: SafeArea(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TweenAnimationBuilder<double>(
                          tween: Tween(end: rt.progress),
                          duration: const Duration(milliseconds: 500),
                          builder: (_, v, _) => LinearProgressIndicator(
                            value: v,
                            minHeight: 4,
                            backgroundColor: Colors.transparent,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                          child: Row(
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Repos',
                                    style: t.textTheme.labelMedium?.copyWith(
                                      color: t.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  Text(
                                    fmtClock(rt.remainingSeconds),
                                    style: t.textTheme.headlineMedium?.copyWith(
                                      fontWeight: FontWeight.w900,
                                      color: rt.remainingSeconds <= 10
                                          ? Brand.success
                                          : t.colorScheme.primary,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  rt.label.isEmpty
                                      ? ''
                                      : 'Ensuite : ${rt.label}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: t.textTheme.bodySmall,
                                ),
                              ),
                              TextButton(
                                onPressed: () => rt.add(-15),
                                child: const Text('−15'),
                              ),
                              TextButton(
                                onPressed: () => rt.add(15),
                                child: const Text('+15'),
                              ),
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
                ),
        );
      },
    );
  }
}
