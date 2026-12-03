import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:suivi_muscu/data/backup.dart';
import 'package:suivi_muscu/data/models.dart';
import 'package:suivi_muscu/fit/fit_writer.dart';
import 'package:suivi_muscu/fit/garmin_export.dart';
import 'package:suivi_muscu/logic/keep_parser.dart';

void _checkIntegrity(Uint8List b) {
  expect(b[0], 14);
  expect(String.fromCharCodes(b.sublist(8, 12)), '.FIT');
  final size = ByteData.view(b.buffer).getUint32(4, Endian.little);
  expect(b.length, 14 + size + 2);
  expect(
    fitCrc(b.sublist(0, 12)),
    ByteData.view(b.buffer).getUint16(12, Endian.little),
  );
  expect(fitCrc(b), 0, reason: 'CRC du fichier');
}

void main() {
  final data = Backup.fromKeep(
    parseKeepNote(keepNoteExample),
    date: DateTime(2026, 12, 2),
  );
  final byId = {for (final e in data.exercises) e.id!: e};
  Exercise ex(String name) => data.exercises.firstWhere((e) => e.name == name);

  test('street workout : exercices Garmin et séries chronométrées', () {
    Exercise bw(String n, {bool timed = false}) =>
        Exercise(name: n, loadType: LoadType.bodyweight, timed: timed);
    expect(guessGarminExercise(bw('Tractions')).name, 38);
    expect(guessGarminExercise(bw('Tractions supination')).name, 39);
    expect(guessGarminExercise(bw('Arm curl machine')).category, 7);
    expect(guessGarminExercise(bw('Pompes diamant')).name, 15);
    expect(guessGarminExercise(bw('Pompes inclinées')).category, 22);
    expect(guessGarminExercise(bw('Rowing australien')).name, 35);
    expect(guessGarminExercise(bw('Gainage latéral')).name, 66);
    expect(guessGarminExercise(bw('Chaise contre le mur')).name, 20);
    final plank = bw('Gainage planche', timed: true).copyWith(id: 1);
    final start = DateTime(2026, 12, 3, 10);
    final wk = Workout(
      name: 'Street',
      start: start,
      end: start.add(const Duration(minutes: 10)),
      exercises: [
        WorkoutExercise(
          exerciseId: 1,
          sets: [
            SetEntry(
              reps: 45,
              done: true,
              doneAt: start.add(const Duration(minutes: 2)),
            ),
          ],
        ),
      ],
    );
    final tl = timeline(wk, {1: plank});
    expect(tl.single.end.difference(tl.single.start).inSeconds, 45);
    _checkIntegrity(buildActivityFit(wk, {1: plank}));
  });

  test('correspondance des exercices Garmin', () {
    expect(guessGarminExercise(ex('Low row')).category, 23);
    expect(guessGarminExercise(ex('Low row')).name, 18);
    expect(guessGarminExercise(ex('Traction vertical')).name, 13);
    expect(guessGarminExercise(ex('Arm curl')).category, 7);
    expect(guessGarminExercise(ex('Curl poignet vertical poulie')).name, 5);
    expect(guessGarminExercise(ex("C'est press")).category, 0);
    expect(guessGarminExercise(ex('Dec couche smith')).name, 22);
    expect(guessGarminExercise(ex('Dips')).category, 30);
    expect(guessGarminExercise(ex('Triceps poulie')).name, 39);
    // Choix manuel.
    expect(
      garminExerciseFor(ex('Arm curl').copyWith(garminCategory: 29)).category,
      29,
    );
  });

  test('activité .FIT avec heures réelles', () {
    final start = DateTime(2026, 12, 2, 18, 0);
    final w = data.workouts.first.copyWith(
      start: start,
      end: start.add(const Duration(minutes: 50)),
      exercises: [
        for (final (i, we) in data.workouts.first.exercises.indexed)
          we.copyWith(
            sets: [
              for (final (j, s) in we.sets.indexed)
                s.copyWith(
                  doneAt: start.add(Duration(minutes: 3 + i * 12 + j * 3)),
                ),
            ],
          ),
      ],
    );
    final t = timeline(w, byId);
    expect(t.length, 16);
    for (var i = 1; i < t.length; i++) {
      expect(t[i].start.isBefore(t[i - 1].end), isFalse);
    }
    final bytes = buildActivityFit(w, byId);
    _checkIntegrity(bytes);
    final out = Platform.environment['FIT_OUT'];
    if (out != null) File('$out/activite.fit').writeAsBytesSync(bytes);
  });

  test('activité .FIT sans heures (séance saisie après coup)', () {
    final w = data.workouts.last;
    final t = timeline(w, byId);
    expect(t.length, 16);
    expect(t.first.start.isBefore(w.start), isFalse);
    expect(t.last.end.isAfter(w.end!), isFalse);
    _checkIntegrity(buildActivityFit(w, byId));
  });

  test('entraînement .FIT pour la montre', () {
    final tpl = data.templates.first;
    final bytes = buildWorkoutFit(
      tpl,
      byId,
      lastWeight: (_) => 37.5,
      now: DateTime(2026, 12, 2),
    );
    _checkIntegrity(bytes);
    final out = Platform.environment['FIT_OUT'];
    if (out != null) File('$out/entrainement.fit').writeAsBytesSync(bytes);
  });

  test('nom de fichier', () {
    expect(
      fitFileName(
        'muscu',
        DateTime(2026, 12, 2, 18, 5),
        "Pec triceps (épaules)",
      ),
      'muscu-2026-12-02-1805-pec-triceps-epaules.fit',
    );
  });
}
