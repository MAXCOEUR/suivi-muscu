import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../fit/garmin_export.dart';
import '../format.dart';
import '../logic/stats.dart';
import '../scope.dart';
import '../services/export_file.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'workout_screen.dart';

/// Détail d'une séance terminée (et bilan juste après la fin).
class SummaryScreen extends StatelessWidget {
  final int workoutId;
  final bool justFinished;
  const SummaryScreen({
    super.key,
    required this.workoutId,
    this.justFinished = false,
  });

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final w = state.workouts.where((x) => x.id == workoutId).firstOrNull;
    if (w == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Séance supprimée')),
      );
    }
    final t = Theme.of(context);
    final byId = state.exerciseById;
    final bw = bodyWeightAt(state.bodyWeights, w.start);
    final vol = workoutVolume(w, byId, bodyWeight: bw);
    final sets = workoutDoneSets(w);

    // Séance précédente du même type, pour comparer.
    final prev = state.workouts
        .where(
          (x) =>
              x.id != w.id &&
              x.start.isBefore(w.start) &&
              (w.templateId != null
                  ? x.templateId == w.templateId
                  : x.name == w.name),
        )
        .firstOrNull;
    final prevVol = prev == null
        ? null
        : workoutVolume(prev, byId, bodyWeight: bw);

    // Records battus pendant cette séance.
    final records = <(Exercise, SetEntry)>[];
    for (final we in w.exercises) {
      final ex = byId[we.exerciseId];
      if (ex == null) continue;
      final before = computeRecords(
        ex,
        state.workouts,
        excludeWorkoutId: w.id,
        before: w.start,
        bodyWeight: bw,
      );
      final best = we.doneSets
          .where((s) => isRecordSet(ex, s, before, bodyWeight: bw))
          .toList();
      if (best.isNotEmpty) {
        best.sort(
          (a, b) => estimate1RM(
            b.weight,
            b.reps,
          ).compareTo(estimate1RM(a.weight, a.reps)),
        );
        records.add((ex, best.first));
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(justFinished ? 'Bilan' : 'Séance'),
        actions: [
          IconButton(
            tooltip: 'Envoyer vers Garmin (.fit)',
            icon: const Icon(Icons.watch_outlined),
            onPressed: () => exportFiles(
              context,
              files: [
                (
                  fitFileName('muscu', w.start, w.name),
                  buildActivityFit(w, byId),
                ),
              ],
              mime: 'application/vnd.ant.fit',
              subject: 'Séance ${w.name} (.fit)',
              help: garminActivityHelp,
            ),
          ),
          IconButton(
            tooltip: 'Modifier',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => WorkoutScreen(workoutId: w.id)),
            ),
          ),
          IconButton(
            tooltip: 'Supprimer',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final state = AppScope.read(context);
              final messenger = ScaffoldMessenger.of(context);
              Navigator.pop(context);
              await state.deleteWorkout(w.id!);
              messenger
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    content: Text('Séance « ${w.name} » supprimée'),
                    action: SnackBarAction(
                      label: 'Annuler',
                      onPressed: () => state.addPastWorkout(
                        Workout(
                          templateId: w.templateId,
                          name: w.name,
                          start: w.start,
                          end: w.end,
                          note: w.note,
                          exercises: w.exercises,
                        ),
                      ),
                    ),
                  ),
                );
            },
          ),
        ],
      ),
      body: Celebration(
        active: justFinished,
        intense: records.isNotEmpty,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 32 + bottomInset(context)),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: Brand.heroGradient,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (justFinished)
                    const Text(
                      'Séance terminée 💪',
                      style: TextStyle(
                        color: Colors.white70,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  Text(
                    w.name,
                    style: t.textTheme.headlineSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${fmtDay(w.start)} · ${fmtTime(w.start)}',
                    style: const TextStyle(color: Colors.white),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 1.55,
              crossAxisSpacing: 8,
              children: [
                StatTile(
                  label: 'Durée',
                  value: fmtDuration(w.duration),
                  icon: Icons.timer_outlined,
                ),
                StatTile(label: 'Séries', value: '$sets', icon: Icons.repeat),
                StatTile(
                  label: prevVol == null || prevVol == 0
                      ? 'Volume total'
                      : 'Volume (${vol >= prevVol ? '+' : ''}${fmtNum((vol - prevVol) / prevVol * 100, maxDecimals: 0)} % vs dernière)',
                  value: fmtVolume(vol),
                  icon: Icons.fitness_center,
                ),
                StatTile(
                  label: 'Records battus',
                  value: '${records.length}',
                  icon: Icons.emoji_events,
                  color: Brand.gold,
                ),
              ],
            ),
            if (records.isNotEmpty) ...[
              const SectionTitle('Records 🏆'),
              Card(
                child: Column(
                  children: [
                    for (final (ex, s) in records)
                      ListTile(
                        leading: const Icon(
                          Icons.emoji_events,
                          color: Brand.gold,
                        ),
                        title: Text(ex.name),
                        trailing: Text(
                          fmtSet(ex, s),
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SectionTitle('Exercices'),
            for (final we in w.exercises)
              if (byId[we.exerciseId] case final ex?)
                Card(
                  child: ListTile(
                    title: Text(
                      ex.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      [
                        summarizeSets(ex, we.doneSets),
                        if (we.note.isNotEmpty) '📝 ${we.note}',
                      ].join('\n'),
                    ),
                  ),
                ),
            if (w.note.isNotEmpty) ...[
              const SectionTitle('Note'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(w.note),
                ),
              ),
            ],
            if (justFinished) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => exportFiles(
                  context,
                  files: [
                    (
                      fitFileName('muscu', w.start, w.name),
                      buildActivityFit(w, byId),
                    ),
                  ],
                  mime: 'application/vnd.ant.fit',
                  subject: 'Séance ${w.name} (.fit)',
                  help: garminActivityHelp,
                ),
                icon: const Icon(Icons.watch_outlined),
                label: const Text('Envoyer vers Garmin (.fit)'),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Retour à l’accueil'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
