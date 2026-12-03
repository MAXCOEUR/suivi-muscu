import '../data/models.dart';

/// Une ligne d'exercice reconnue dans une note, ex. « Low row 35+2.5 x10 x4 ».
class ParsedExercise {
  final String name;
  final double weight;
  final List<int> reps;
  final LoadType loadType;
  final String muscle;

  const ParsedExercise({
    required this.name,
    required this.weight,
    required this.reps,
    required this.loadType,
    required this.muscle,
  });

  int get sets => reps.length;

  /// Objectif de reps = le maximum noté (« 6-6-5-4 » → 6).
  int get targetReps =>
      reps.isEmpty ? 10 : reps.reduce((a, b) => a > b ? a : b);
}

class ParsedTemplate {
  final String name;
  final List<ParsedExercise> exercises;
  const ParsedTemplate(this.name, this.exercises);
}

class KeepParseResult {
  final List<ParsedTemplate> templates;

  /// Lignes qui ressemblaient à un exercice mais n'ont pas pu être lues.
  final List<String> ignored;
  const KeepParseResult(this.templates, this.ignored);

  int get exerciseCount => templates.fold(0, (n, t) => n + t.exercises.length);
}

final _digit = RegExp(r'\d');
final _weightRe = RegExp(r'^(\d+(?:\.\d+)?(?:\s*\+\s*\d+(?:\.\d+)?)*)');
final _repsListRe = RegExp(r'(\d+(?:\s*-\s*\d+)+)');
final _xNumberRe = RegExp(r'x\s*(\d+)');

/// Lit une note du type Google Keep :
///
/// ```
/// Dos biceps
/// Low row 35+2.5 x10 x4
/// Dips 0x 6-6-5-4 rep
/// ```
///
/// Une ligne sans chiffre est un titre de séance ; les lignes suivantes avec
/// des chiffres sont ses exercices. Les titres sans exercice (ex. « Salle de
/// sport ») sont ignorés.
KeepParseResult parseKeepNote(String text) {
  final templates = <ParsedTemplate>[];
  final ignored = <String>[];
  String? current;
  var currentEx = <ParsedExercise>[];

  void flush() {
    if (currentEx.isNotEmpty) {
      templates.add(ParsedTemplate(current ?? 'Séance', currentEx));
    }
    currentEx = [];
  }

  for (final raw in text.split(RegExp(r'\r?\n'))) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    if (!_digit.hasMatch(line)) {
      flush();
      current = _capitalize(line);
      continue;
    }
    final ex = parseExerciseLine(line);
    if (ex == null) {
      ignored.add(line);
    } else {
      currentEx.add(ex);
    }
  }
  flush();
  return KeepParseResult(templates, ignored);
}

/// Lit une seule ligne d'exercice. Formats reconnus :
/// « Nom 35+2.5 x10 x4 », « Nom 40x10 x4 », « Nom 45 x8 x4 »,
/// « Nom 0x 6-6-5-4 rep », « Nom 17,5 x8 x4 ».
ParsedExercise? parseExerciseLine(String line) {
  // Le nom s'arrête au premier nombre précédé d'un espace.
  final m = RegExp(r'^(.*?\D)\s+(\d.*)$').firstMatch(line.trim());
  if (m == null) return null;
  final name = _capitalize(m.group(1)!.trim());
  var rest = m
      .group(2)!
      .toLowerCase()
      .replaceAll(',', '.')
      .replaceAll('×', 'x');
  if (name.isEmpty) return null;

  final wm = _weightRe.firstMatch(rest);
  if (wm == null) return null;
  final weight = wm
      .group(1)!
      .split('+')
      .map((s) => double.parse(s.trim()))
      .fold<double>(0, (a, b) => a + b);
  rest = rest.substring(wm.end);

  List<int> reps;
  final list = _repsListRe.firstMatch(rest);
  if (list != null) {
    reps = list.group(1)!.split('-').map((s) => int.parse(s.trim())).toList();
  } else {
    final xs = _xNumberRe
        .allMatches(rest)
        .map((m) => int.parse(m.group(1)!))
        .toList();
    if (xs.isEmpty) return null;
    final r = xs[0];
    final sets = xs.length > 1 ? xs[1] : 1;
    if (r <= 0 || sets <= 0 || sets > 20) return null;
    reps = List.filled(sets, r);
  }
  if (reps.isEmpty) return null;

  return ParsedExercise(
    name: name,
    weight: weight,
    reps: reps,
    loadType: guessLoadType(name, weight),
    muscle: guessMuscle(name),
  );
}

LoadType guessLoadType(String name, double weight) {
  final n = name.toLowerCase();
  const bodyweightWords = [
    'dips',
    'pompe',
    'pdc',
    'gainage',
    'planche',
    'chaise',
    'burpee',
    'muscle-up',
    'muscle up',
    'pistol',
    'australien',
    'l-sit',
    'hollow',
    'suspension',
    'relevé de jambes',
    'releve de jambes',
  ];
  if (bodyweightWords.any(n.contains)) return LoadType.bodyweight;
  if (weight == 0) return LoadType.bodyweight;
  if (n.contains('poulie') || n.contains('cable') || n.contains('câble')) {
    return LoadType.cable;
  }
  if (n.contains('smith') || n.contains('barre')) return LoadType.barbell;
  if (n.contains('halt')) return LoadType.dumbbell;
  return LoadType.machine;
}

/// Exercices tenus dans le temps plutôt qu'en répétitions.
bool guessTimed(String name) {
  final n = name.toLowerCase();
  return [
    'planche',
    'gainage',
    'plank',
    'chaise',
    'hollow',
    'l-sit',
    'suspension',
    'dead hang',
    'maintien',
    'isométrique',
    'isometrique',
  ].any(n.contains);
}

String guessMuscle(String name) {
  final n = name.toLowerCase();
  bool has(List<String> words) => words.any(n.contains);
  if (has(['poignet', 'avant-bras', 'avant bras'])) return 'Avant-bras';
  if (has(['curl', 'biceps', 'bicep'])) return 'Biceps';
  if (has(['triceps', 'dips', 'extension', 'barre au front'])) return 'Triceps';
  if (has(['row', 'rowing', 'traction', 'tirage', 'pull', 'dos', 'lat'])) {
    return 'Dos';
  }
  if (has([
    'press',
    'couch',
    'pec',
    'chest',
    'écarté',
    'ecarte',
    'butterfly',
    'pompe',
  ])) {
    if (has(['épaule', 'epaule', 'militaire', 'shoulder'])) return 'Épaules';
    return 'Pectoraux';
  }
  if (has(['épaule', 'epaule', 'élévation', 'elevation', 'oiseau'])) {
    return 'Épaules';
  }
  if (has(['squat', 'jambe', 'leg', 'presse', 'mollet', 'fente', 'cuisse'])) {
    return 'Jambes';
  }
  if (has(['abdo', 'gainage', 'crunch', 'planche'])) return 'Abdos';
  return 'Autre';
}

String _capitalize(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// La note actuelle de l'utilisateur, proposée comme exemple à l'import.
const keepNoteExample = '''Salle de sport

Dos biscep
Low row 35+2.5 x10 x4
Traction vertical 40x10 x4
Arm curl 10x10 x4
Curl poignet vertical poulie 10x10 x4

Pec triceps
C'est press 45 x8 x4
Dec couche smith 17.5 x8 x4
Dips 0x 6-6-5-4 rep
Triceps poulie 10 x8 x4''';
