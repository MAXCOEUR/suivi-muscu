import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../format.dart';
import '../logic/stats.dart';
import '../scope.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'exercise_form_screen.dart';
import 'summary_screen.dart';

class ProgressScreen extends StatelessWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Progrès'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Exercices'),
              Tab(text: 'Poids du corps'),
            ],
          ),
        ),
        body: const TabBarView(children: [_ExercisesTab(), _BodyWeightTab()]),
      ),
    );
  }
}

class _ExercisesTab extends StatefulWidget {
  const _ExercisesTab();

  @override
  State<_ExercisesTab> createState() => _ExercisesTabState();
}

enum _Sort { muscle, recent, name }

class _ExercisesTabState extends State<_ExercisesTab> {
  bool _showArchived = false;
  String _q = '';
  _Sort _sort = _Sort.muscle;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = Theme.of(context);
    final q = _q.trim().toLowerCase();
    final list = state.exercises
        .where((e) => _showArchived || !e.archived)
        .where(
          (e) =>
              q.isEmpty ||
              e.name.toLowerCase().contains(q) ||
              e.muscle.toLowerCase().contains(q),
        )
        .toList();
    final bw = state.currentBodyWeight;
    final lastDone = <int, DateTime>{};
    for (final w in state.workouts.reversed) {
      for (final we in w.exercises) {
        if (we.doneSets.isNotEmpty) lastDone[we.exerciseId] = w.start;
      }
    }

    Widget tile(Exercise e) {
      final r = computeRecords(e, state.workouts, bodyWeight: bw);
      final last = lastDone[e.id];
      return ListTile(
        title: Text(
          e.name,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: e.archived ? t.colorScheme.onSurfaceVariant : null,
          ),
        ),
        subtitle: Text(
          r.isEmpty
              ? 'Pas encore fait'
              : [
                  if (_sort != _Sort.muscle) e.muscle,
                  '${r.sessions} séance${r.sessions > 1 ? 's' : ''}',
                  if (last != null) fmtAgo(last),
                  if (e.archived) 'archivé',
                ].join(' · '),
        ),
        trailing: r.isEmpty
            ? const Icon(Icons.chevron_right)
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.emoji_events, size: 16, color: Brand.gold),
                  const SizedBox(width: 4),
                  Text(
                    e.timed
                        ? fmtReps(e, r.maxReps ?? 0)
                        : e.isBodyweight && (r.maxWeight ?? 0) <= 0
                        ? '${r.maxReps} reps'
                        : '${fmtLoad(e, r.maxWeight ?? 0)} × ${r.maxWeightReps}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ExerciseDetailScreen(exerciseId: e.id!),
          ),
        ),
      );
    }

    final sections = <(String?, List<Exercise>)>[];
    switch (_sort) {
      case _Sort.muscle:
        final byMuscle = <String, List<Exercise>>{};
        for (final e in list) {
          (byMuscle[e.muscle] ??= []).add(e);
        }
        for (final m in [
          for (final m in muscleGroups)
            if (byMuscle.containsKey(m)) m,
          for (final m in byMuscle.keys)
            if (!muscleGroups.contains(m)) m,
        ]) {
          sections.add((m, byMuscle[m]!));
        }
      case _Sort.recent:
        list.sort(
          (a, b) => (lastDone[b.id] ?? DateTime(1970)).compareTo(
            lastDone[a.id] ?? DateTime(1970),
          ),
        );
        sections.add((null, list));
      case _Sort.name:
        list.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
        sections.add((null, list));
    }

    return Scaffold(
      floatingActionButton: FloatingActionButton(
        tooltip: 'Nouvel exercice',
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ExerciseFormScreen()),
        ),
        child: const Icon(Icons.add),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 100 + bottomInset(context)),
        children: [
          if (state.exercises.length > 3) ...[
            TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Rechercher un exercice',
                isDense: true,
              ),
              onChanged: (v) => setState(() => _q = v),
            ),
            const SizedBox(height: 8),
            SegmentedButton<_Sort>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: _Sort.muscle, label: Text('Muscle')),
                ButtonSegment(value: _Sort.recent, label: Text('Récents')),
                ButtonSegment(value: _Sort.name, label: Text('A → Z')),
              ],
              selected: {_sort},
              onSelectionChanged: (v) => setState(() => _sort = v.first),
            ),
          ],
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                state.exercises.isEmpty
                    ? 'Aucun exercice pour l’instant.\nAjoute-en un, ou importe ta note Keep depuis les réglages.'
                    : 'Aucun exercice ne correspond',
                textAlign: TextAlign.center,
                style: TextStyle(color: t.colorScheme.onSurfaceVariant),
              ),
            ),
          for (final (title, items) in sections) ...[
            if (title != null)
              SectionTitle(title)
            else
              const SizedBox(height: 8),
            Card(child: Column(children: [for (final e in items) tile(e)])),
          ],
          if (state.exercises.any((e) => e.archived))
            TextButton(
              onPressed: () => setState(() => _showArchived = !_showArchived),
              child: Text(
                _showArchived
                    ? 'Masquer les exercices archivés'
                    : 'Afficher les exercices archivés',
              ),
            ),
        ],
      ),
    );
  }
}

enum _Metric {
  top('Charge max'),
  e1rm('1RM estimé'),
  volume('Volume'),
  reps('Reps max'),
  time('Meilleur temps');

  final String label;
  const _Metric(this.label);
}

class ExerciseDetailScreen extends StatefulWidget {
  final int exerciseId;
  const ExerciseDetailScreen({super.key, required this.exerciseId});

  @override
  State<ExerciseDetailScreen> createState() => _ExerciseDetailScreenState();
}

class _ExerciseDetailScreenState extends State<ExerciseDetailScreen> {
  _Metric? _metric;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final e = state.exercise(widget.exerciseId);
    if (e == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Exercice supprimé')),
      );
    }
    final t = Theme.of(context);
    final bw = state.currentBodyWeight;
    final r = computeRecords(e, state.workouts, bodyWeight: bw);
    final series = progressSeries(e, state.workouts, bodyWeight: bw);
    final pureBodyweight = e.isBodyweight && (r.maxWeight ?? 0) <= 0;
    final metrics = e.timed
        ? [_Metric.time, if ((r.maxWeight ?? 0) > 0) _Metric.top]
        : [
            for (final m in _Metric.values)
              if (m != _Metric.time) m,
          ];
    final metric = metrics.contains(_metric)
        ? _metric!
        : (e.timed
              ? _Metric.time
              : pureBodyweight
              ? _Metric.reps
              : _Metric.top);
    final points = [
      for (final p in series)
        (
          p.date,
          switch (metric) {
            _Metric.top => p.topWeight,
            _Metric.e1rm => p.best1RM,
            _Metric.volume => p.volume,
            _Metric.reps || _Metric.time => p.bestReps.toDouble(),
          },
        ),
    ];
    String fmt(double v) => switch (metric) {
      _Metric.reps => '${v.round()} reps',
      _Metric.time => fmtRest(v.round()),
      _Metric.volume => fmtVolume(v),
      _ => fmtKg(v),
    };
    final history = [
      for (final w in state.workouts)
        for (final we in w.exercises)
          if (we.exerciseId == e.id && we.doneSets.isNotEmpty) (w, we),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(e.name),
        actions: [
          IconButton(
            tooltip: 'Modifier',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ExerciseFormScreen(exercise: e),
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 32 + bottomInset(context)),
        children: [
          Text(
            '${e.muscle} · ${e.loadType.label} · repos ${fmtRest(e.restSeconds)}',
            style: TextStyle(color: t.colorScheme.onSurfaceVariant),
          ),
          if (e.note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('ℹ️ ${e.note}'),
            ),
          const SectionTitle('Records'),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 1.55,
            crossAxisSpacing: 8,
            children: [
              if (e.timed) ...[
                StatTile(
                  label: r.maxRepsDate == null
                      ? 'Meilleur temps'
                      : 'Meilleur temps · ${fmtDayShort(r.maxRepsDate!)}',
                  value: r.isEmpty ? '—' : fmtRest(r.maxReps!),
                  icon: Icons.emoji_events,
                  color: Brand.gold,
                ),
                StatTile(
                  label: (r.maxWeight ?? 0) > 0 ? 'Lest max' : 'Séances',
                  value: r.isEmpty
                      ? '—'
                      : (r.maxWeight ?? 0) > 0
                      ? fmtLoad(e, r.maxWeight!)
                      : '${r.sessions}',
                  icon: (r.maxWeight ?? 0) > 0
                      ? Icons.fitness_center
                      : Icons.event_available,
                ),
              ] else ...[
                StatTile(
                  label: r.maxWeightDate == null
                      ? 'Charge max'
                      : 'Charge max · ${fmtDayShort(r.maxWeightDate!)}',
                  value: r.isEmpty
                      ? '—'
                      : '${fmtLoad(e, r.maxWeight!)} × ${r.maxWeightReps}',
                  icon: Icons.emoji_events,
                  color: Brand.gold,
                ),
                StatTile(
                  label: '1RM estimé',
                  value: r.isEmpty || (r.best1RM ?? 0) <= 0
                      ? '—'
                      : fmtKg(r.best1RM!),
                  icon: Icons.bolt,
                ),
                StatTile(
                  label: 'Reps max en une série',
                  value: r.isEmpty ? '—' : '${r.maxReps}',
                  icon: Icons.repeat,
                ),
                StatTile(
                  label: 'Meilleur volume',
                  value: r.isEmpty ? '—' : fmtVolume(r.bestVolume!),
                  icon: Icons.fitness_center,
                ),
              ],
            ],
          ),
          if (e.isBodyweight && !e.timed && bw == null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Astuce : renseigne ton poids (onglet Poids du corps) pour un 1RM et un volume réalistes.',
                style: t.textTheme.bodySmall,
              ),
            ),
          const SectionTitle('Progression'),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SegmentedButton<_Metric>(
              showSelectedIcon: false,
              segments: [
                for (final m in metrics)
                  ButtonSegment(value: m, label: Text(m.label)),
              ],
              selected: {metric},
              onSelectionChanged: (s) => setState(() => _metric = s.first),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 8, 8),
              child: DateLineChart(points: points, format: fmt),
            ),
          ),
          const SectionTitle('Historique'),
          if (history.isEmpty)
            Text(
              'Pas encore de séance avec cet exercice.',
              style: TextStyle(color: t.colorScheme.onSurfaceVariant),
            ),
          for (final (w, we) in history)
            Card(
              child: ListTile(
                title: Text(
                  summarizeSets(e, we.doneSets),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '${fmtDay(w.start)} · ${w.name}'
                  '${we.note.isEmpty ? '' : '\n📝 ${we.note}'}',
                ),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SummaryScreen(workoutId: w.id!),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BodyWeightTab extends StatelessWidget {
  const _BodyWeightTab();

  Future<void> _add(BuildContext context, {BodyWeight? edit}) async {
    final state = AppScope.read(context);
    final v = await askNumber(
      context,
      title: edit == null ? 'Poids du jour' : 'Modifier le poids',
      initial: edit?.kg ?? state.currentBodyWeight,
      suffix: 'kg',
    );
    if (v == null || v <= 0) return;
    await state.saveBodyWeight(
      BodyWeight(id: edit?.id, date: edit?.date ?? DateTime.now(), kg: v),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = Theme.of(context);
    final list = state.bodyWeights;
    final cur = state.currentBodyWeight;
    double? delta;
    if (list.length >= 2) {
      final monthAgo = DateTime.now().subtract(const Duration(days: 30));
      final ref = list.lastWhere(
        (b) => b.date.isBefore(monthAgo),
        orElse: () => list.first,
      );
      delta = list.last.kg - ref.kg;
    }
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(context),
        icon: const Icon(Icons.monitor_weight_outlined),
        label: const Text('Ajouter'),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 100 + bottomInset(context)),
        children: [
          Row(
            children: [
              Expanded(
                child: StatTile(
                  label: 'Poids actuel',
                  value: cur == null ? '—' : fmtKg(cur),
                  icon: Icons.monitor_weight_outlined,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: StatTile(
                  label: 'Sur 30 jours',
                  value: delta == null
                      ? '—'
                      : '${delta >= 0 ? '+' : ''}${fmtKg(delta)}',
                  icon: Icons.trending_up,
                ),
              ),
            ],
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 8, 8),
              child: DateLineChart(
                points: [for (final b in list) (b.date, b.kg)],
                format: fmtKg,
              ),
            ),
          ),
          Text(
            'Ton poids sert au calcul du volume et du 1RM des exercices au poids du corps (dips, tractions…).',
            style: t.textTheme.bodySmall?.copyWith(
              color: t.colorScheme.onSurfaceVariant,
            ),
          ),
          const SectionTitle('Mesures'),
          for (final b in list.reversed)
            Dismissible(
              key: ValueKey('bw-${b.id}'),
              direction: DismissDirection.endToStart,
              background: Container(
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 20),
                color: t.colorScheme.errorContainer,
                child: const Icon(Icons.delete_outline),
              ),
              onDismissed: (_) {
                state.deleteBodyWeight(b.id!);
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      content: Text(
                        'Mesure du ${fmtDayShort(b.date)} supprimée',
                      ),
                      action: SnackBarAction(
                        label: 'Annuler',
                        onPressed: () => state.saveBodyWeight(
                          BodyWeight(date: b.date, kg: b.kg),
                        ),
                      ),
                    ),
                  );
              },
              child: ListTile(
                title: Text(
                  fmtKg(b.kg),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(fmtDayYear(b.date)),
                onTap: () => _add(context, edit: b),
              ),
            ),
        ],
      ),
    );
  }
}
