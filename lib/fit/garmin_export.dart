import 'dart:typed_data';

import '../data/models.dart';
import 'fit_writer.dart';

/// Catégories d'exercices Garmin (enum FIT `exercise_category`).
const garminCategories = <int, String>{
  0: 'Développé couché',
  1: 'Mollets',
  5: 'Core (L-sit…)',
  6: 'Crunch',
  7: 'Curl',
  8: 'Soulevé de terre',
  9: 'Écarté',
  10: 'Pont fessier',
  14: 'Élévations latérales',
  15: 'Leg curl',
  16: 'Relevé de jambes',
  17: 'Fentes',
  19: 'Gainage',
  20: 'Pliométrie (sauts)',
  21: 'Tractions / tirage vertical',
  22: 'Pompes',
  23: 'Rowing / tirage horizontal',
  24: 'Développé épaules',
  26: 'Shrug',
  27: 'Sit-up',
  28: 'Squat / presse',
  30: 'Triceps / dips',
  29: 'Corps entier',
  65534: 'Inconnu',
};

/// Exercice Garmin : catégorie + sous-type (nom précis), null = générique.
class GarminExercise {
  final int category;
  final int? name;
  const GarminExercise(this.category, [this.name]);
}

/// Correspondance par mots-clés (premier trouvé), du plus précis au plus
/// général. Numéros issus du profil FIT 21.x.
const _rules = <(List<String>, GarminExercise)>[
  // Poids du corps / street workout (avant les règles générales).
  (['muscle-up', 'muscle up'], GarminExercise(14, 13)),
  (
    ['australien', 'australian', 'rowing inversé', 'inverted row'],
    GarminExercise(23, 35),
  ),
  (['supination', 'chin-up', 'chin up', 'chinup'], GarminExercise(21, 39)),
  (['prise neutre'], GarminExercise(21, 43)),
  (['traction large', 'wide pull'], GarminExercise(21, 26)),
  (['dips banc', 'dips sur banc', 'bench dip'], GarminExercise(30, 0)),
  (['diamant', 'diamond'], GarminExercise(22, 15)),
  (['pompe pike', 'pike push', 'pompes pike'], GarminExercise(22, 84)),
  (
    ['pompe déclinée', 'pompes déclinées', 'decline push'],
    GarminExercise(22, 13),
  ),
  (
    ['pompe inclinée', 'pompes inclinées', 'incline push'],
    GarminExercise(22, 27),
  ),
  (
    ['planche latérale', 'gainage latéral', 'side plank'],
    GarminExercise(19, 66),
  ),
  (['mountain climber', 'grimpeur'], GarminExercise(19, 34)),
  (['l-sit', 'l sit'], GarminExercise(5, 88)),
  (['hollow'], GarminExercise(6, 24)),
  (['chaise', 'wall sit'], GarminExercise(28, 20)),
  (['pistol'], GarminExercise(28, 47)),
  (['squat sauté', 'squats sautés', 'jump squat'], GarminExercise(20, 37)),
  (['burpee'], GarminExercise(29, 0)),
  (
    ['relevé de genoux', 'releve de genoux', 'knee raise'],
    GarminExercise(16, 0),
  ),
  (['fentes marchées', 'walking lunge'], GarminExercise(17, 78)),
  (['pont fessier', 'glute bridge', 'hip thrust'], GarminExercise(10, 11)),
  (['sit-up', 'sit up'], GarminExercise(27, 37)),
  (['superman'], GarminExercise(13, 29)),
  (['suspension', 'dead hang'], GarminExercise(21)),
  (
    [
      'low row',
      'tirage horizontal',
      'tirage assis',
      'seated row',
      'rowing assis',
      'rowing poulie',
    ],
    GarminExercise(23, 18),
  ),
  (['rowing halt', 'dumbbell row', 'rowing un bras'], GarminExercise(23, 2)),
  (['rowing barre', 'barbell row', 'rowing'], GarminExercise(23, 45)),
  (
    [
      'traction vertical',
      'tirage vertical',
      'tirage poitrine',
      'lat pull',
      'pulldown',
      'tirage nuque',
    ],
    GarminExercise(21, 13),
  ),
  (['traction', 'pull up', 'pull-up', 'pullup'], GarminExercise(21, 38)),
  (['poignet', 'wrist'], GarminExercise(7, 5)),
  (['marteau', 'hammer'], GarminExercise(7, 16)),
  (['pupitre', 'preacher', 'larry'], GarminExercise(7, 19)),
  (
    ['curl poulie', 'cable curl', 'arm curl', 'curl machine'],
    GarminExercise(7, 8),
  ),
  (['curl barre', 'curl ez'], GarminExercise(7, 38)),
  (['leg curl', 'ischio'], GarminExercise(15, 0)),
  (['curl'], GarminExercise(7, 37)),
  (
    ['incliné smith', 'incline smith', 'incliné au smith'],
    GarminExercise(0, 10),
  ),
  (['smith'], GarminExercise(0, 22)),
  (['développé incliné', 'developpe incline', 'incline'], GarminExercise(0, 8)),
  (['dips'], GarminExercise(30, 2)),
  (['corde', 'rope'], GarminExercise(30, 19)),
  (['barre au front', 'skull'], GarminExercise(30, 13)),
  (['triceps', 'pushdown', 'pressdown'], GarminExercise(30, 39)),
  (
    [
      'militaire',
      'shoulder press',
      'développé épaule',
      'developpe epaule',
      'overhead',
    ],
    GarminExercise(24, 17),
  ),
  (
    [
      'élévation latérale',
      'elevation laterale',
      'lateral raise',
      'élévations latérales',
    ],
    GarminExercise(14, 34),
  ),
  (['oiseau', 'reverse fly'], GarminExercise(14, 3)),
  (
    ['élévation frontale', 'elevation frontale', 'front raise'],
    GarminExercise(14, 10),
  ),
  (
    ['écarté poulie', 'ecarte poulie', 'vis-à-vis', 'vis a vis', 'crossover'],
    GarminExercise(9, 0),
  ),
  (['écarté', 'ecarte', 'butterfly', 'pec deck', 'fly'], GarminExercise(9, 2)),
  (
    [
      'chest press',
      "c'est press",
      'presse pectorale',
      'développé',
      'developpe',
      'couché',
      'couche',
      'bench',
    ],
    GarminExercise(0, 1),
  ),
  (['presse', 'leg press'], GarminExercise(28, 0)),
  (['squat'], GarminExercise(28, 6)),
  (['fente', 'lunge'], GarminExercise(17, 21)),
  (['soulevé', 'souleve', 'deadlift'], GarminExercise(8, 0)),
  (['mollet', 'calf'], GarminExercise(1, 18)),
  (['shrug', 'haussement'], GarminExercise(26, 5)),
  (
    ['relevé de jambes', 'releve de jambes', 'leg raise'],
    GarminExercise(16, 1),
  ),
  (['crunch', 'abdo'], GarminExercise(6, 83)),
  (['gainage', 'planche', 'plank'], GarminExercise(19, 43)),
  (['pompe', 'push up', 'push-up'], GarminExercise(22, 77)),
];

const _byMuscle = <String, int>{
  'Dos': 23,
  'Biceps': 7,
  'Pectoraux': 0,
  'Triceps': 30,
  'Épaules': 24,
  'Jambes': 28,
  'Abdos': 6,
  'Avant-bras': 7,
};

/// Exercice Garmin deviné à partir du nom et du groupe musculaire.
GarminExercise guessGarminExercise(Exercise ex) {
  final n = ex.name.toLowerCase();
  for (final (words, g) in _rules) {
    if (words.any(n.contains)) return g;
  }
  return GarminExercise(_byMuscle[ex.muscle] ?? 65534);
}

/// Exercice Garmin utilisé à l'export : le choix manuel s'il existe.
GarminExercise garminExerciseFor(Exercise ex) {
  final auto = guessGarminExercise(ex);
  final manual = ex.garminCategory;
  if (manual == null || manual == auto.category) return auto;
  return GarminExercise(manual);
}

/// Variante lestée / assistée / poids du corps du sous-type Garmin.
int? _variantFor(GarminExercise g, Exercise ex, double weight) {
  final n = g.name;
  if (n == null) return null;
  final key = (g.category, n);
  if (weight > 0) {
    return switch (key) {
      (30, 2) => 40, // dips lestés
      (21, 38) => 24, // tractions lestées
      (21, 39) => 41,
      (21, 43) => 45,
      (21, 26) => 27,
      (22, 77) => 40, // pompes lestées
      (19, 43) => 117, // planche lestée
      (19, 66) => 67,
      (28, 47) => 48,
      (5, 88) => 92,
      (16, 1) => 2,
      _ => n,
    };
  }
  if (weight < 0) {
    return switch (key) {
      (21, 38) => 42, // tractions assistées (élastique)
      (21, 39) => 2,
      _ => n,
    };
  }
  if (ex.isBodyweight && key == (28, 6)) return 100; // air squat
  return n;
}

int? _weightField(double kg, int scale) =>
    kg <= 0 ? null : (kg * scale).round().clamp(0, 0xFFFE);

/// Série placée dans le temps.
class TimedSet {
  final Exercise exercise;
  final SetEntry set;
  final DateTime start;
  final DateTime end;
  const TimedSet(this.exercise, this.set, this.start, this.end);
}

/// Durée active estimée d'une série (≈ 3,5 s par répétition).
Duration _activeDuration(int reps) =>
    Duration(milliseconds: (reps * 3500).clamp(15000, 90000));

/// Place les séries validées dans le temps : avec l'heure réelle de
/// validation si toutes l'ont, sinon réparties sur la durée de la séance.
List<TimedSet> timeline(Workout w, Map<int, Exercise> exercises) {
  final items = <(Exercise, SetEntry)>[
    for (final we in w.exercises)
      if (exercises[we.exerciseId] case final ex?)
        for (final s in we.sets)
          if (s.done) (ex, s),
  ];
  if (items.isEmpty) return const [];
  final real = items.every((i) => i.$2.doneAt != null);
  final ordered = [...items];
  if (real) ordered.sort((a, b) => a.$2.doneAt!.compareTo(b.$2.doneAt!));
  final total = w.end != null && w.end!.isAfter(w.start)
      ? w.end!.difference(w.start)
      : Duration(minutes: 2 * items.length);
  final slot = total ~/ items.length;

  final out = <TimedSet>[];
  var prevEnd = w.start;
  for (final (i, (ex, s)) in ordered.indexed) {
    var end = real ? s.doneAt! : w.start.add(slot * (i + 1));
    var start = end.subtract(
      ex.timed
          ? Duration(seconds: s.reps.clamp(1, 3600))
          : _activeDuration(s.reps),
    );
    if (start.isBefore(prevEnd)) start = prevEnd;
    if (!end.isAfter(start)) end = start.add(const Duration(seconds: 1));
    out.add(TimedSet(ex, s, start, end));
    prevEnd = end;
  }
  return out;
}

/// Fichier .FIT d'activité « Musculation » d'une séance terminée, à importer
/// dans Garmin Connect (web : Importer des données).
Uint8List buildActivityFit(Workout w, Map<int, Exercise> exercises) {
  final sets = timeline(w, exercises);
  final start = w.start;
  var end = w.end ?? (sets.isEmpty ? start : sets.last.end);
  if (sets.isNotEmpty && sets.last.end.isAfter(end)) end = sets.last.end;
  final elapsedMs = end.difference(start).inMilliseconds;
  final activeMs = sets.fold<int>(
    0,
    (t, s) => t + s.end.difference(s.start).inMilliseconds,
  );

  final f = FitWriter();
  // file_id
  f.message(0, [
    FitField(0, FitType.enum_, 4), // activity
    FitField(1, FitType.uint16, 255), // development
    FitField(2, FitType.uint16, 0),
    FitField(
      3,
      FitType.uint32z,
      (start.millisecondsSinceEpoch ~/ 1000) & 0x7FFFFFFF,
    ),
    FitField(4, FitType.uint32, fitTime(start)),
  ]);
  // event : début du chrono
  f.message(21, [
    FitField(253, FitType.uint32, fitTime(start)),
    FitField(0, FitType.enum_, 0), // timer
    FitField(1, FitType.enum_, 0), // start
  ], local: 1);

  var index = 0;
  var prevEnd = start;
  for (final t in sets) {
    if (t.start.isAfter(prevEnd.add(const Duration(milliseconds: 999)))) {
      f.message(225, [
        FitField(254, FitType.uint32, fitTime(t.start)),
        FitField(0, FitType.uint32, t.start.difference(prevEnd).inMilliseconds),
        FitField(3, FitType.uint16, null),
        FitField(4, FitType.uint16, null),
        FitField(5, FitType.uint8, 0), // repos
        FitField(6, FitType.uint32, fitTime(prevEnd)),
        FitField(7, FitType.uint16, null),
        FitField(8, FitType.uint16, null),
        FitField(9, FitType.uint16, 1),
        FitField(10, FitType.uint16, index++),
      ], local: 2);
    }
    final g = garminExerciseFor(t.exercise);
    final name = _variantFor(g, t.exercise, t.set.weight);
    f.message(225, [
      FitField(254, FitType.uint32, fitTime(t.end)),
      FitField(0, FitType.uint32, t.end.difference(t.start).inMilliseconds),
      FitField(3, FitType.uint16, t.exercise.timed ? null : t.set.reps),
      FitField(4, FitType.uint16, _weightField(t.set.weight, 16)),
      FitField(5, FitType.uint8, 1), // active
      FitField(6, FitType.uint32, fitTime(t.start)),
      FitField(7, FitType.uint16, g.category),
      FitField(8, FitType.uint16, name),
      FitField(9, FitType.uint16, 1), // kg
      FitField(10, FitType.uint16, index++),
    ], local: 2);
    prevEnd = t.end;
  }

  f.message(21, [
    FitField(253, FitType.uint32, fitTime(end)),
    FitField(0, FitType.enum_, 0), // timer
    FitField(1, FitType.enum_, 4), // stop_all
  ], local: 1);
  // lap
  f.message(19, [
    FitField(254, FitType.uint16, 0),
    FitField(253, FitType.uint32, fitTime(end)),
    FitField(0, FitType.enum_, 9), // lap
    FitField(1, FitType.enum_, 1), // stop
    FitField(2, FitType.uint32, fitTime(start)),
    FitField(7, FitType.uint32, elapsedMs),
    FitField(8, FitType.uint32, elapsedMs),
    FitField(25, FitType.enum_, 10), // training
    FitField(39, FitType.enum_, 20), // strength_training
  ], local: 3);
  // session
  f.message(18, [
    FitField(254, FitType.uint16, 0),
    FitField(253, FitType.uint32, fitTime(end)),
    FitField(0, FitType.enum_, 8), // session
    FitField(1, FitType.enum_, 1), // stop
    FitField(2, FitType.uint32, fitTime(start)),
    FitField(5, FitType.enum_, 10), // training
    FitField(6, FitType.enum_, 20), // strength_training
    FitField(7, FitType.uint32, elapsedMs),
    FitField(8, FitType.uint32, elapsedMs),
    FitField(25, FitType.uint16, 0),
    FitField(26, FitType.uint16, 1),
    FitField(78, FitType.uint32, activeMs),
  ], local: 4);
  // activity
  final offset = end.timeZoneOffset.inSeconds;
  f.message(34, [
    FitField(253, FitType.uint32, fitTime(end)),
    FitField(0, FitType.uint32, elapsedMs),
    FitField(1, FitType.uint16, 1),
    FitField(2, FitType.enum_, 0), // manual
    FitField(3, FitType.enum_, 26), // activity
    FitField(4, FitType.enum_, 1), // stop
    FitField(5, FitType.uint32, fitTime(end) + offset),
  ], local: 5);
  return f.build();
}

/// Fichier .FIT d'entraînement (séance type) pour la montre : pour chaque
/// exercice, une étape « X reps » + une étape de repos, répétées N séries.
/// [lastWeight] donne la charge de la dernière fois (ou null).
Uint8List buildWorkoutFit(
  WorkoutTemplate t,
  Map<int, Exercise> exercises, {
  double? Function(int exerciseId)? lastWeight,
  DateTime? now,
}) {
  final created = now ?? DateTime.now();
  final steps = <List<FitField>>[];
  for (final item in t.items) {
    final ex = exercises[item.exerciseId];
    if (ex == null) continue;
    final g = garminExerciseFor(ex);
    final first = steps.length;
    final kg = lastWeight?.call(ex.id!);
    steps.add([
      FitField(0, FitType.string, ex.name, stringSize: 32),
      // Durée (ms) pour un exercice chronométré, sinon répétitions.
      FitField(1, FitType.enum_, ex.timed ? 0 : 29),
      FitField(
        2,
        FitType.uint32,
        ex.timed ? item.targetReps * 1000 : item.targetReps,
      ),
      FitField(3, FitType.enum_, 2), // open
      FitField(4, FitType.uint32, 0),
      FitField(7, FitType.enum_, 0), // active
      FitField(10, FitType.uint16, g.category),
      FitField(11, FitType.uint16, _variantFor(g, ex, kg ?? 0)),
      FitField(12, FitType.uint16, kg == null ? null : _weightField(kg, 100)),
      FitField(13, FitType.uint16, 1),
    ]);
    steps.add([
      FitField(0, FitType.string, 'Repos', stringSize: 32),
      FitField(1, FitType.enum_, 0), // time
      FitField(2, FitType.uint32, ex.restSeconds * 1000),
      FitField(3, FitType.enum_, 2),
      FitField(4, FitType.uint32, 0),
      FitField(7, FitType.enum_, 1), // rest
      FitField(10, FitType.uint16, null),
      FitField(11, FitType.uint16, null),
      FitField(12, FitType.uint16, null),
      FitField(13, FitType.uint16, null),
    ]);
    if (item.targetSets > 1) {
      steps.add([
        FitField(0, FitType.string, '', stringSize: 32),
        FitField(1, FitType.enum_, 6), // repeat_until_steps_cmplt
        FitField(2, FitType.uint32, first),
        FitField(3, FitType.enum_, null),
        FitField(4, FitType.uint32, item.targetSets),
        FitField(7, FitType.enum_, null),
        FitField(10, FitType.uint16, null),
        FitField(11, FitType.uint16, null),
        FitField(12, FitType.uint16, null),
        FitField(13, FitType.uint16, null),
      ]);
    }
  }

  final f = FitWriter();
  f.message(0, [
    FitField(0, FitType.enum_, 5), // workout
    FitField(1, FitType.uint16, 255),
    FitField(2, FitType.uint16, 0),
    FitField(
      3,
      FitType.uint32z,
      (created.millisecondsSinceEpoch ~/ 1000) & 0x7FFFFFFF,
    ),
    FitField(4, FitType.uint32, fitTime(created)),
  ]);
  f.message(26, [
    FitField(4, FitType.enum_, 10), // training
    FitField(11, FitType.enum_, 20), // strength_training
    FitField(6, FitType.uint16, steps.length),
    FitField(8, FitType.string, t.name, stringSize: 32),
  ], local: 1);
  for (final (i, s) in steps.indexed) {
    f.message(27, [FitField(254, FitType.uint16, i), ...s], local: 2);
  }
  return f.build();
}

/// Nom de fichier sans caractères gênants : « muscu-2026-12-02-dos-biceps.fit ».
String fitFileName(String prefix, DateTime? d, String name) {
  String two(int v) => v.toString().padLeft(2, '0');
  final slug = name
      .toLowerCase()
      .replaceAll(RegExp(r'[àâä]'), 'a')
      .replaceAll(RegExp(r'[éèêë]'), 'e')
      .replaceAll(RegExp(r'[îï]'), 'i')
      .replaceAll(RegExp(r'[ôö]'), 'o')
      .replaceAll(RegExp(r'[ùûü]'), 'u')
      .replaceAll('ç', 'c')
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  final date = d == null
      ? ''
      : '${d.year}-${two(d.month)}-${two(d.day)}-${two(d.hour)}${two(d.minute)}-';
  return '$prefix-$date${slug.isEmpty ? 'seance' : slug}.fit';
}
