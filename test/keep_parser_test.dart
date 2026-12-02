import 'package:flutter_test/flutter_test.dart';
import 'package:suivi_muscu/data/models.dart';
import 'package:suivi_muscu/logic/keep_parser.dart';

void main() {
  test('lit la note Keep actuelle', () {
    final r = parseKeepNote(keepNoteExample);
    expect(r.ignored, isEmpty);
    expect(r.templates.map((t) => t.name), ['Dos biscep', 'Pec triceps']);
    expect(r.templates[0].exercises.length, 4);
    expect(r.templates[1].exercises.length, 4);

    final lowRow = r.templates[0].exercises[0];
    expect(lowRow.name, 'Low row');
    expect(lowRow.weight, 37.5);
    expect(lowRow.reps, [10, 10, 10, 10]);
    expect(lowRow.muscle, 'Dos');

    final traction = r.templates[0].exercises[1];
    expect(traction.weight, 40);
    expect(traction.reps, [10, 10, 10, 10]);

    final poignet = r.templates[0].exercises[3];
    expect(poignet.name, 'Curl poignet vertical poulie');
    expect(poignet.loadType, LoadType.cable);
    expect(poignet.muscle, 'Avant-bras');

    final smith = r.templates[1].exercises[1];
    expect(smith.weight, 17.5);
    expect(smith.reps, [8, 8, 8, 8]);
    expect(smith.loadType, LoadType.barbell);

    final dips = r.templates[1].exercises[2];
    expect(dips.name, 'Dips');
    expect(dips.weight, 0);
    expect(dips.reps, [6, 6, 5, 4]);
    expect(dips.loadType, LoadType.bodyweight);
    expect(dips.targetReps, 6);

    final tri = r.templates[1].exercises[3];
    expect(tri.weight, 10);
    expect(tri.reps.length, 4);
    expect(tri.muscle, 'Triceps');
  });

  test('variantes de format', () {
    expect(parseExerciseLine('Presse 120,5 x12 x3')!.weight, 120.5);
    expect(parseExerciseLine('Curl 12 x 10 x 3')!.reps, [10, 10, 10]);
    expect(parseExerciseLine('Squat 60x5')!.reps, [5]);
    expect(parseExerciseLine('Rien du tout 12'), isNull);
  });

  test('titre sans exercice ignoré', () {
    final r = parseKeepNote('Salle\n\nJambes\nSquat 60 x5 x5\n');
    expect(r.templates.single.name, 'Jambes');
  });
}
