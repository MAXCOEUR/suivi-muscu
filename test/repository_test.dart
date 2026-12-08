import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:suivi_muscu/app_state.dart';
import 'package:suivi_muscu/data/backup.dart';
import 'package:suivi_muscu/data/repository.dart';
import 'package:suivi_muscu/logic/keep_parser.dart';
import 'package:suivi_muscu/data/models.dart';
import 'package:suivi_muscu/services/settings.dart';

import 'v1_schema.dart';

void main() {
  sqfliteFfiInit();

  Future<AppState> newState() async {
    final s = AppState(
      openRepo: () => Repository.open(
        factory: databaseFactoryFfi,
        path: '${Directory.systemTemp.createTempSync('muscu').path}/t.db',
      ),
      settings: const Settings(),
    );
    await s.load();
    return s;
  }

  test('import Keep puis séance pré-remplie', () async {
    final s = await newState();
    await s.importKeep(parseKeepNote(keepNoteExample));
    expect(s.templates.length, 2);
    expect(s.exercises.length, 8);
    expect(s.workouts.length, 2);

    // Prochaine séance : après « Pec triceps » (la plus récente) vient « Dos biscep ».
    final next = s.suggestedTemplate!;
    expect(next.name, 'Dos biscep');
    final w = await s.startWorkout(template: next);
    expect(s.active, isNotNull);
    final lowRow = w.exercises.first;
    expect(lowRow.sets.length, 4);
    // La charge de la dernière fois est reprise telle quelle (37,5 kg),
    // sans augmentation automatique.
    expect(lowRow.sets.first.weight, 37.5);
    expect(lowRow.sets.first.done, isFalse);

    // Valide 2 séries puis termine : les séries non validées sont retirées.
    final sets = [...lowRow.sets];
    sets[0] = sets[0].copyWith(done: true);
    sets[1] = sets[1].copyWith(done: true);
    await s.updateWorkout(
      w.copyWith(
        exercises: [
          lowRow.copyWith(sets: sets),
          ...w.exercises.skip(1),
        ],
      ),
    );
    await s.finishWorkout();
    expect(s.active, isNull);
    expect(s.workouts.length, 3);
    expect(s.workouts.first.exercises.length, 1);
    expect(s.workouts.first.exercises.first.sets.length, 2);
  });

  test('sauvegarde JSON : export puis import (remplacer et ajouter)', () async {
    final s = await newState();
    await s.importKeep(parseKeepNote(keepNoteExample));
    final json = s.exportJson();
    final data = Backup.decode(json);
    expect(data.workouts.length, 2);

    final s2 = await newState();
    await s2.importBackup(data, merge: false);
    expect(s2.exercises.length, 8);
    expect(s2.templates.length, 2);
    expect(s2.workouts.length, 2);
    expect(s2.templates.first.items.length, 4);
    expect(s2.workouts.every((w) => w.templateId != null), isTrue);

    await s2.importBackup(data, merge: true);
    expect(s2.exercises.length, 8, reason: 'exercices fusionnés par nom');
    expect(s2.workouts.length, 4);

    await s2.importBackup(data, merge: false);
    expect(s2.workouts.length, 2);

    final csv = s2.exportCsv();
    expect(csv.split('\n').first, startsWith('date;heure;seance'));
    expect(csv, contains('Dips'));
    expect(() => Backup.decode('{"app":"autre"}'), throwsFormatException);
  });

  test(
    'migration de la base v1 → v3 (heure des séries, Garmin, chrono)',
    () async {
      final path = '${Directory.systemTemp.createTempSync('mig').path}/v1.db';
      final old = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) async {
            for (final q in v1Schema) {
              await db.execute(q);
            }
            await db.insert('exercise', {'name': 'Dips'});
          },
        ),
      );
      await old.close();
      final repo = await Repository.open(
        factory: databaseFactoryFfi,
        path: path,
      );
      var data = await repo.loadAll();
      expect(data.exercises.single.name, 'Dips');
      final at = DateTime(2026, 12, 2, 18, 30);
      await repo.saveExercise(
        data.exercises.single.copyWith(garminCategory: 30, timed: true),
      );
      await repo.saveWorkout(
        Workout(
          name: 'Test',
          start: at,
          end: at,
          exercises: [
            WorkoutExercise(
              exerciseId: data.exercises.single.id!,
              sets: [SetEntry(weight: 0, reps: 6, done: true, doneAt: at)],
            ),
          ],
        ),
      );
      data = await repo.loadAll();
      expect(data.exercises.single.garminCategory, 30);
      expect(data.exercises.single.timed, isTrue);
      expect(data.workouts.single.exercises.single.sets.single.doneAt, at);
      await repo.close();
    },
  );

  test('séance type Street workout : exercices PDC et chronométrés', () async {
    final s = await newState();
    await s.importKeep(parseKeepNote(keepNoteExample));
    final dipsBefore = s.exercises.where((e) => e.name == 'Dips').single.id;
    await s.addStreetWorkout();
    final tpl = s.templates.singleWhere((t) => t.name == 'Street workout');
    expect(tpl.items.length, 7);
    // « Dips » existait déjà : il est réutilisé.
    expect(s.exercises.where((e) => e.name == 'Dips').single.id, dipsBefore);
    final plank = s.exercises.singleWhere((e) => e.name == 'Gainage planche');
    expect(plank.timed, isTrue);
    expect(plank.isBodyweight, isTrue);
    expect(
      tpl.items.singleWhere((i) => i.exerciseId == plank.id).targetReps,
      45,
    );
    // Sauvegarde JSON : le type chronométré est conservé.
    final json = Backup.encode(s.data);
    final back = Backup.decode(json);
    expect(
      back.exercises.singleWhere((e) => e.name == 'Gainage planche').timed,
      isTrue,
    );
    // Séance pré-remplie : 3 × 45 s.
    final entry = s.buildEntry(plank, targetSets: 3, targetReps: 45);
    expect(entry.sets.map((x) => x.reps), [45, 45, 45]);
  });
}
