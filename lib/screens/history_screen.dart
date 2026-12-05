import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../format.dart';
import '../logic/stats.dart';
import '../scope.dart';
import '../widgets/common.dart';
import 'summary_screen.dart';
import 'workout_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime? _day;

  Future<void> _addPast() async {
    final state = AppScope.read(context);
    final d = await showDatePicker(
      context: context,
      initialDate: _day ?? DateTime.now(),
      firstDate: DateTime(2015),
      lastDate: DateTime.now(),
      helpText: 'Date de la séance oubliée',
    );
    if (d == null || !mounted) return;
    final tpl = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final t in state.templates)
              ListTile(
                leading: const Icon(Icons.list_alt),
                title: Text(t.name),
                onTap: () => Navigator.pop(ctx, t),
              ),
            ListTile(
              leading: const Icon(Icons.bolt),
              title: const Text('Séance libre'),
              onTap: () => Navigator.pop(ctx, 'libre'),
            ),
          ],
        ),
      ),
    );
    if (tpl == null || !mounted) return;
    final template = tpl is WorkoutTemplate ? tpl : null;
    final start = DateTime(d.year, d.month, d.day, 18);
    final entries = <WorkoutExercise>[
      for (final item in template?.items ?? const <TemplateItem>[])
        if (state.exercise(item.exerciseId) case final ex?)
          () {
            final e = state.buildEntry(
              ex,
              targetSets: item.targetSets,
              targetReps: item.targetReps,
            );
            return e.copyWith(
              sets: [for (final s in e.sets) s.copyWith(done: true)],
            );
          }(),
    ];
    final w = await state.addPastWorkout(
      Workout(
        templateId: template?.id,
        name: template?.name ?? 'Séance libre',
        start: start,
        end: start.add(const Duration(hours: 1)),
        exercises: entries,
      ),
    );
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => WorkoutScreen(workoutId: w.id)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = Theme.of(context);
    final byDay = <DateTime, List<Workout>>{};
    for (final w in state.workouts) {
      (byDay[DateTime(w.start.year, w.start.month, w.start.day)] ??= []).add(w);
    }
    final monthEnd = DateTime(_month.year, _month.month + 1);
    final inMonth = state.workouts
        .where((w) => !w.start.isBefore(_month) && w.start.isBefore(monthEnd))
        .toList();
    final shown = _day == null ? inMonth : (byDay[_day] ?? const <Workout>[]);
    final byId = state.exerciseById;
    final monthVolume = inMonth.fold<double>(
      0,
      (v, w) =>
          v +
          workoutVolume(
            w,
            byId,
            bodyWeight: bodyWeightAt(state.bodyWeights, w.start),
          ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Historique')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addPast,
        icon: const Icon(Icons.history),
        label: const Text('Séance oubliée'),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 100 + bottomInset(context)),
        children: [
          GestureDetector(
            onHorizontalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              if (v.abs() < 200) return;
              setState(() {
                _month = DateTime(_month.year, _month.month + (v < 0 ? 1 : -1));
                _day = null;
              });
            },
            child: Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
                child: Column(
                  children: [
                    Row(
                      children: [
                        IconButton(
                          onPressed: () => setState(() {
                            _month = DateTime(_month.year, _month.month - 1);
                            _day = null;
                          }),
                          icon: const Icon(Icons.chevron_left),
                        ),
                        Expanded(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            child: Text(
                              fmtMonth(_month),
                              key: ValueKey(_month),
                              textAlign: TextAlign.center,
                              style: t.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => setState(() {
                            _month = DateTime(_month.year, _month.month + 1);
                            _day = null;
                          }),
                          icon: const Icon(Icons.chevron_right),
                        ),
                      ],
                    ),
                    _MonthGrid(
                      month: _month,
                      trained: byDay.keys.toSet(),
                      selected: _day,
                      onTap: (d) => setState(() => _day = _day == d ? null : d),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${inMonth.length} séance${inMonth.length > 1 ? 's' : ''} · volume ${fmtVolume(monthVolume)}',
                      style: t.textTheme.bodySmall?.copyWith(
                        color: t.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SectionTitle(
            _day == null ? 'Séances du mois' : fmtDay(_day!),
            trailing: _day == null
                ? null
                : TextButton(
                    onPressed: () => setState(() => _day = null),
                    child: const Text('Tout le mois'),
                  ),
          ),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Aucune séance',
                textAlign: TextAlign.center,
                style: TextStyle(color: t.colorScheme.onSurfaceVariant),
              ),
            ),
          for (final w in shown)
            Card(
              child: ListTile(
                title: Text(
                  w.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '${fmtDay(w.start)} · ${fmtDuration(w.duration)}\n'
                  '${w.exercises.map((we) => byId[we.exerciseId]?.name).whereType<String>().join(' · ')}',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                isThreeLine: true,
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${workoutDoneSets(w)} séries',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      fmtVolume(
                        workoutVolume(
                          w,
                          byId,
                          bodyWeight: bodyWeightAt(state.bodyWeights, w.start),
                        ),
                      ),
                    ),
                  ],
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

class _MonthGrid extends StatelessWidget {
  final DateTime month;
  final Set<DateTime> trained;
  final DateTime? selected;
  final ValueChanged<DateTime> onTap;

  const _MonthGrid({
    required this.month,
    required this.trained,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final first = DateTime(month.year, month.month);
    final days = DateTime(month.year, month.month + 1, 0).day;
    final offset = first.weekday - 1;
    final today = DateTime.now();
    final todayD = DateTime(today.year, today.month, today.day);
    const labels = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
    final cells = <Widget>[
      for (final l in labels)
        Center(
          child: Text(
            l,
            style: t.textTheme.labelSmall?.copyWith(
              color: t.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      for (var i = 0; i < offset; i++) const SizedBox(),
      for (var d = 1; d <= days; d++)
        Builder(
          builder: (context) {
            final date = DateTime(month.year, month.month, d);
            final on = trained.contains(date);
            final sel = selected == date;
            return InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => onTap(date),
              child: Container(
                margin: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: on ? t.colorScheme.primary : null,
                  borderRadius: BorderRadius.circular(12),
                  border: sel
                      ? Border.all(color: t.colorScheme.onSurface, width: 2)
                      : date == todayD
                      ? Border.all(color: t.colorScheme.primary, width: 1.5)
                      : null,
                ),
                alignment: Alignment.center,
                child: Text(
                  '$d',
                  style: TextStyle(
                    fontWeight: on ? FontWeight.w900 : FontWeight.w500,
                    color: on ? t.colorScheme.onPrimary : null,
                  ),
                ),
              ),
            );
          },
        ),
    ];
    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: 1.1,
      children: cells,
    );
  }
}
