import 'dart:convert';

import '../logic/keep_parser.dart';
import 'models.dart';
import 'repository.dart';

/// Format de sauvegarde JSON (fichier `.json` complet, réimportable).
class Backup {
  static const formatVersion = 1;
  static const app = 'suivi-muscu';

  static String encode(AppData data, {DateTime? now}) {
    final map = {
      'app': app,
      'format_version': formatVersion,
      'exported_at': (now ?? DateTime.now()).toIso8601String(),
      'exercises': data.exercises.map((e) => e.toMap()).toList(),
      'templates': data.templates.map((t) => t.toMap()).toList(),
      'workouts': data.workouts
          .where((w) => !w.inProgress)
          .map((w) => w.toMap())
          .toList(),
      'body_weights': data.bodyWeights.map((b) => b.toMap()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(map);
  }

  /// Lève une [FormatException] si le fichier n'est pas une sauvegarde valide.
  static AppData decode(String text) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } catch (_) {
      throw const FormatException("Ce fichier n'est pas un JSON valide.");
    }
    if (json is! Map || json['app'] != app) {
      throw const FormatException(
        "Ce fichier n'est pas une sauvegarde de Suivi Muscu.",
      );
    }
    final v = json['format_version'];
    if (v is! int || v > formatVersion) {
      throw const FormatException(
        'Sauvegarde créée par une version plus récente de l’app.',
      );
    }
    List<Map<String, Object?>> list(String key) =>
        ((json as Map)[key] as List? ?? const [])
            .map((e) => Map<String, Object?>.from(e as Map))
            .toList();
    try {
      return AppData(
        exercises: list('exercises').map(Exercise.fromMap).toList(),
        templates: list('templates').map(WorkoutTemplate.fromMap).toList(),
        workouts: list('workouts').map(Workout.fromMap).toList(),
        bodyWeights: list('body_weights').map(BodyWeight.fromMap).toList(),
      );
    } catch (e) {
      throw FormatException('Sauvegarde illisible : $e');
    }
  }

  /// Export CSV « une ligne par série », lisible dans un tableur.
  static String toCsv(AppData data) {
    final ex = {for (final e in data.exercises) e.id: e};
    final b = StringBuffer(
      'date;heure;seance;exercice;groupe;serie;charge_kg;reps;duree_s;echauffement;note_exercice\n',
    );
    final workouts = data.workouts.where((w) => !w.inProgress).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    String q(String s) =>
        s.contains(RegExp(r'[;"\n]')) ? '"${s.replaceAll('"', '""')}"' : s;
    String two(int n) => n.toString().padLeft(2, '0');
    for (final w in workouts) {
      final d = w.start;
      final date = '${d.year}-${two(d.month)}-${two(d.day)}';
      final time = '${two(d.hour)}:${two(d.minute)}';
      for (final we in w.exercises) {
        final e = ex[we.exerciseId];
        var n = 0;
        for (final s in we.sets.where((s) => s.done)) {
          n++;
          b.writeln(
            [
              date,
              time,
              q(w.name),
              q(e?.name ?? '?'),
              q(e?.muscle ?? ''),
              n,
              s.weight.toString().replaceAll('.', ','),
              (e?.timed ?? false) ? '' : s.reps,
              (e?.timed ?? false) ? s.reps : '',
              s.warmup ? 'oui' : 'non',
              q(we.note),
            ].join(';'),
          );
        }
      }
    }
    return b.toString();
  }

  /// Transforme une note Keep en données importables : exercices, séances
  /// types, et une première séance par séance type (datée [date]) pour que
  /// l'app connaisse tout de suite « la dernière fois ».
  static AppData fromKeep(KeepParseResult parsed, {required DateTime date}) {
    final exercises = <Exercise>[];
    final byName = <String, int>{};
    final templates = <WorkoutTemplate>[];
    final workouts = <Workout>[];
    var tid = 0;
    for (final (i, t) in parsed.templates.indexed) {
      final items = <TemplateItem>[];
      final wex = <WorkoutExercise>[];
      for (final p in t.exercises) {
        final key = p.name.toLowerCase();
        final id = byName[key] ??= () {
          final id = exercises.length + 1;
          exercises.add(
            Exercise(
              id: id,
              name: p.name,
              muscle: p.muscle,
              loadType: p.loadType,
            ),
          );
          return id;
        }();
        items.add(
          TemplateItem(
            exerciseId: id,
            targetSets: p.sets,
            targetReps: p.targetReps,
          ),
        );
        wex.add(
          WorkoutExercise(
            exerciseId: id,
            targetReps: p.targetReps,
            sets: [
              for (final r in p.reps)
                SetEntry(weight: p.weight, reps: r, done: true),
            ],
          ),
        );
      }
      tid++;
      templates.add(
        WorkoutTemplate(id: tid, name: t.name, position: i, items: items),
      );
      // Séances étalées d'un jour pour garder l'ordre des séances types.
      final start = DateTime(
        date.year,
        date.month,
        date.day - parsed.templates.length + i,
        18,
      );
      workouts.add(
        Workout(
          templateId: tid,
          name: t.name,
          start: start,
          end: start.add(const Duration(hours: 1)),
          note: 'Importé depuis la note Keep',
          exercises: wex,
        ),
      );
    }
    return AppData(
      exercises: exercises,
      templates: templates,
      workouts: workouts,
    );
  }
}
