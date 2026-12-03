import 'package:flutter_test/flutter_test.dart';
import 'package:suivi_muscu/data/models.dart';
import 'package:suivi_muscu/logic/stats.dart';

Workout w(int id, DateTime d, List<WorkoutExercise> ex, {int? tpl}) => Workout(
  id: id,
  templateId: tpl,
  name: 'S$id',
  start: d,
  end: d.add(const Duration(hours: 1)),
  exercises: ex,
);

WorkoutExercise we(int ex, double kg, List<int> reps, {int target = 10}) =>
    WorkoutExercise(
      exerciseId: ex,
      targetReps: target,
      sets: [for (final r in reps) SetEntry(weight: kg, reps: r, done: true)],
    );

void main() {
  const row = Exercise(id: 1, name: 'Low row', increment: 2.5);
  const dips = Exercise(id: 2, name: 'Dips', loadType: LoadType.bodyweight);

  const plank = Exercise(
    id: 3,
    name: 'Gainage planche',
    loadType: LoadType.bodyweight,
    timed: true,
  );

  test('chronométré : +5 s si objectif atteint, pas de volume', () {
    final s = suggestNext(plank, we(3, 0, [45, 45, 50], target: 45))!;
    expect(s.progress, isTrue);
    expect(s.reps, 50);
    expect(s.weight, 0);
    final miss = suggestNext(plank, we(3, 0, [45, 30], target: 45))!;
    expect(miss.progress, isFalse);
    expect(miss.reps, 45);
    final wk = w(1, DateTime(2026, 12, 1), [
      we(3, 0, [45, 50]),
    ]);
    expect(workoutVolume(wk, {3: plank}, bodyWeight: 75), 0);
    final r = computeRecords(plank, [wk], bodyWeight: 75);
    expect(r.maxReps, 50);
    expect(r.bestVolume, 0);
    expect(summarizeSets(plank, wk.exercises.single.doneSets), '45-50 s');
    expect(
      isRecordSet(
        plank,
        const SetEntry(reps: 55, done: true),
        r,
        bodyWeight: 75,
      ),
      isTrue,
    );
  });

  test('poids du corps : +1 rep sans lest, assistance réduite sinon', () {
    final s = suggestNext(dips, we(2, 0, [10, 10, 10]))!;
    expect((s.weight, s.reps), (0.0, 11));
    final a = suggestNext(dips, we(2, -20, [10, 10, 10]))!;
    expect((a.weight, a.reps), (-17.5, 10));
  });

  test('suggestion : +2,5 kg si objectif atteint', () {
    final s = suggestNext(row, we(1, 37.5, [10, 10, 10, 10]))!;
    expect(s.progress, isTrue);
    expect(s.weight, 40);
    expect(s.reps, 10);
  });

  test('suggestion : même charge si objectif raté', () {
    final s = suggestNext(row, we(1, 37.5, [10, 10, 9, 8]))!;
    expect(s.progress, isFalse);
    expect(s.weight, 37.5);
  });

  test('dips au poids du corps : +1 rep', () {
    final s = suggestNext(dips, we(2, 0, [6, 6, 6, 6], target: 6))!;
    expect(s.progress, isTrue);
    expect(s.weight, 0);
    expect(s.reps, 7);
    expect(
      suggestNext(dips, we(2, 0, [6, 6, 5, 4], target: 6))!.progress,
      isFalse,
    );
  });

  test('pré-remplissage avec la dernière fois', () {
    final d = DateTime(2026, 11, 1);
    final ws = [
      w(2, d.add(const Duration(days: 3)), [
        we(2, 0, [6, 6, 5, 4], target: 6),
      ]),
      w(1, d, [
        we(1, 37.5, [10, 10, 10, 10]),
      ]),
    ];
    final lastRow = lastPerformance(ws, 1)!;
    final sets = prefillSets(
      ex: row,
      targetSets: 4,
      targetReps: 10,
      last: lastRow,
    );
    expect(sets.map((s) => s.weight).toSet(), {40.0});
    final lastDips = lastPerformance(ws, 2)!;
    final dsets = prefillSets(
      ex: dips,
      targetSets: 4,
      targetReps: 6,
      last: lastDips,
    );
    expect(dsets.map((s) => s.reps).toList(), [6, 6, 5, 4]);
    expect(dsets.every((s) => !s.done), isTrue);
  });

  test('records et nouveau record', () {
    final d = DateTime(2026, 11, 1);
    final ws = [
      w(2, d.add(const Duration(days: 7)), [
        we(1, 40, [10, 8]),
      ]),
      w(1, d, [
        we(1, 37.5, [10, 10, 10, 10]),
      ]),
    ];
    final r = computeRecords(row, ws);
    expect(r.maxWeight, 40);
    expect(r.maxWeightReps, 10);
    expect(r.sessions, 2);
    expect(r.bestVolume, 1500);
    final before = computeRecords(
      row,
      ws,
      before: d.add(const Duration(days: 1)),
    );
    expect(
      isRecordSet(
        row,
        const SetEntry(weight: 40, reps: 10, done: true),
        before,
      ),
      isTrue,
    );
    expect(
      isRecordSet(
        row,
        const SetEntry(weight: 30, reps: 10, done: true),
        before,
      ),
      isFalse,
    );
  });

  test('semaines d’affilée et prochaine séance', () {
    final now = DateTime(2026, 12, 2); // mercredi
    final ws = [
      w(3, DateTime(2026, 12, 1), [], tpl: 10),
      w(2, DateTime(2026, 11, 25), [], tpl: 11),
      w(1, DateTime(2026, 11, 10), [], tpl: 10),
    ];
    expect(weekStreak(ws, now), 2);
    expect(workoutsThisWeek(ws, now), 1);
    final tpls = [
      const WorkoutTemplate(id: 10, name: 'Dos biceps', position: 0),
      const WorkoutTemplate(id: 11, name: 'Pec triceps', position: 1),
    ];
    expect(nextTemplate(tpls, ws)!.id, 11);
  });

  test('1RM estimé', () {
    expect(estimate1RM(100, 1), 100);
    expect(estimate1RM(100, 10), closeTo(133.3, 0.1));
  });
}
