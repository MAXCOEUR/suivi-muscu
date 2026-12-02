/// Modèles de données de l'app. Tout est stocké localement (SQLite).
library;

/// Type de charge d'un exercice. Pour [bodyweight], la charge saisie est un
/// lest (positif) ou une assistance (négatif) ajouté au poids du corps.
enum LoadType {
  machine('Machine'),
  barbell('Barre'),
  dumbbell('Haltères'),
  cable('Poulie'),
  bodyweight('Poids du corps'),
  other('Autre');

  final String label;
  const LoadType(this.label);

  static LoadType byName(String? name) => LoadType.values
      .firstWhere((t) => t.name == name, orElse: () => LoadType.machine);
}

const muscleGroups = <String>[
  'Dos',
  'Biceps',
  'Pectoraux',
  'Triceps',
  'Épaules',
  'Jambes',
  'Abdos',
  'Avant-bras',
  'Autre',
];

class Exercise {
  final int? id;
  final String name;
  final String muscle;
  final LoadType loadType;

  /// Pas d'incrément de la charge (kg) pour les boutons +/- et les suggestions.
  final double increment;

  /// Temps de repos entre deux séries, en secondes.
  final int restSeconds;
  final String note;
  final bool archived;

  /// Catégorie d'exercice Garmin (FIT) choisie à la main ; null = automatique.
  final int? garminCategory;

  const Exercise({
    this.id,
    required this.name,
    this.muscle = 'Autre',
    this.loadType = LoadType.machine,
    this.increment = 2.5,
    this.restSeconds = 90,
    this.note = '',
    this.archived = false,
    this.garminCategory,
  });

  bool get isBodyweight => loadType == LoadType.bodyweight;

  Exercise copyWith({
    int? id,
    String? name,
    String? muscle,
    LoadType? loadType,
    double? increment,
    int? restSeconds,
    String? note,
    bool? archived,
    int? garminCategory,
    bool clearGarminCategory = false,
  }) =>
      Exercise(
        id: id ?? this.id,
        name: name ?? this.name,
        muscle: muscle ?? this.muscle,
        loadType: loadType ?? this.loadType,
        increment: increment ?? this.increment,
        restSeconds: restSeconds ?? this.restSeconds,
        note: note ?? this.note,
        archived: archived ?? this.archived,
        garminCategory: clearGarminCategory
            ? null
            : (garminCategory ?? this.garminCategory),
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'muscle': muscle,
        'load_type': loadType.name,
        'increment': increment,
        'rest_seconds': restSeconds,
        'note': note,
        'archived': archived ? 1 : 0,
        'garmin_category': garminCategory,
      };

  factory Exercise.fromMap(Map<String, Object?> m) => Exercise(
        id: m['id'] as int?,
        name: m['name'] as String,
        muscle: (m['muscle'] as String?) ?? 'Autre',
        loadType: LoadType.byName(m['load_type'] as String?),
        increment: (m['increment'] as num?)?.toDouble() ?? 2.5,
        restSeconds: (m['rest_seconds'] as num?)?.toInt() ?? 90,
        note: (m['note'] as String?) ?? '',
        archived: (m['archived'] == 1 || m['archived'] == true),
        garminCategory: (m['garmin_category'] as num?)?.toInt(),
      );
}

/// Exercice prévu dans une séance type, avec son objectif.
class TemplateItem {
  final int exerciseId;
  final int targetSets;
  final int targetReps;

  const TemplateItem({
    required this.exerciseId,
    this.targetSets = 4,
    this.targetReps = 10,
  });

  TemplateItem copyWith({int? exerciseId, int? targetSets, int? targetReps}) =>
      TemplateItem(
        exerciseId: exerciseId ?? this.exerciseId,
        targetSets: targetSets ?? this.targetSets,
        targetReps: targetReps ?? this.targetReps,
      );

  Map<String, Object?> toMap() => {
        'exercise_id': exerciseId,
        'target_sets': targetSets,
        'target_reps': targetReps,
      };

  factory TemplateItem.fromMap(Map<String, Object?> m) => TemplateItem(
        exerciseId: m['exercise_id'] as int,
        targetSets: (m['target_sets'] as num?)?.toInt() ?? 4,
        targetReps: (m['target_reps'] as num?)?.toInt() ?? 10,
      );
}

/// Séance type, par exemple « Dos biceps ».
class WorkoutTemplate {
  final int? id;
  final String name;
  final int position;
  final List<TemplateItem> items;

  const WorkoutTemplate({
    this.id,
    required this.name,
    this.position = 0,
    this.items = const [],
  });

  WorkoutTemplate copyWith({
    int? id,
    String? name,
    int? position,
    List<TemplateItem>? items,
  }) =>
      WorkoutTemplate(
        id: id ?? this.id,
        name: name ?? this.name,
        position: position ?? this.position,
        items: items ?? this.items,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'position': position,
        'items': items.map((i) => i.toMap()).toList(),
      };

  factory WorkoutTemplate.fromMap(Map<String, Object?> m) => WorkoutTemplate(
        id: m['id'] as int?,
        name: m['name'] as String,
        position: (m['position'] as num?)?.toInt() ?? 0,
        items: ((m['items'] as List?) ?? const [])
            .map((e) => TemplateItem.fromMap(Map<String, Object?>.from(e as Map)))
            .toList(),
      );
}

/// Une série réalisée (ou prévue tant que [done] est faux).
class SetEntry {
  /// Charge en kg. Pour un exercice au poids du corps : lest (+) ou
  /// assistance (-), 0 = poids du corps seul.
  final double weight;
  final int reps;
  final bool done;
  final bool warmup;

  /// Heure de validation de la série (pour l'export Garmin). Nulle pour les
  /// séries saisies après coup.
  final DateTime? doneAt;

  const SetEntry({
    this.weight = 0,
    this.reps = 0,
    this.done = false,
    this.warmup = false,
    this.doneAt,
  });

  double get volume => weight * reps;

  SetEntry copyWith({
    double? weight,
    int? reps,
    bool? done,
    bool? warmup,
    DateTime? doneAt,
    bool clearDoneAt = false,
  }) =>
      SetEntry(
        weight: weight ?? this.weight,
        reps: reps ?? this.reps,
        done: done ?? this.done,
        warmup: warmup ?? this.warmup,
        doneAt: clearDoneAt ? null : (doneAt ?? this.doneAt),
      );

  Map<String, Object?> toMap() => {
        'weight': weight,
        'reps': reps,
        'done': done ? 1 : 0,
        'warmup': warmup ? 1 : 0,
        'done_at': doneAt?.toIso8601String(),
      };

  factory SetEntry.fromMap(Map<String, Object?> m) => SetEntry(
        weight: (m['weight'] as num?)?.toDouble() ?? 0,
        reps: (m['reps'] as num?)?.toInt() ?? 0,
        done: m['done'] == 1 || m['done'] == true,
        warmup: m['warmup'] == 1 || m['warmup'] == true,
        doneAt: m['done_at'] == null ? null : DateTime.tryParse(m['done_at'] as String),
      );
}

class WorkoutExercise {
  final int exerciseId;
  final String note;

  /// Objectif de reps (repris de la séance type), utilisé pour la suggestion
  /// de progression de la fois suivante. 0 = pas d'objectif.
  final int targetReps;
  final List<SetEntry> sets;

  const WorkoutExercise({
    required this.exerciseId,
    this.note = '',
    this.targetReps = 0,
    this.sets = const [],
  });

  List<SetEntry> get doneSets =>
      sets.where((s) => s.done && !s.warmup).toList();

  WorkoutExercise copyWith({
    int? exerciseId,
    String? note,
    int? targetReps,
    List<SetEntry>? sets,
  }) =>
      WorkoutExercise(
        exerciseId: exerciseId ?? this.exerciseId,
        note: note ?? this.note,
        targetReps: targetReps ?? this.targetReps,
        sets: sets ?? this.sets,
      );

  Map<String, Object?> toMap() => {
        'exercise_id': exerciseId,
        'note': note,
        'target_reps': targetReps,
        'sets': sets.map((s) => s.toMap()).toList(),
      };

  factory WorkoutExercise.fromMap(Map<String, Object?> m) => WorkoutExercise(
        exerciseId: m['exercise_id'] as int,
        note: (m['note'] as String?) ?? '',
        targetReps: (m['target_reps'] as num?)?.toInt() ?? 0,
        sets: ((m['sets'] as List?) ?? const [])
            .map((e) => SetEntry.fromMap(Map<String, Object?>.from(e as Map)))
            .toList(),
      );
}

/// Une séance réalisée. [end] est nul tant que la séance est en cours.
class Workout {
  final int? id;
  final int? templateId;
  final String name;
  final DateTime start;
  final DateTime? end;
  final String note;
  final List<WorkoutExercise> exercises;

  const Workout({
    this.id,
    this.templateId,
    required this.name,
    required this.start,
    this.end,
    this.note = '',
    this.exercises = const [],
  });

  bool get inProgress => end == null;

  Duration get duration => (end ?? DateTime.now()).difference(start);

  Workout copyWith({
    int? id,
    int? templateId,
    String? name,
    DateTime? start,
    DateTime? end,
    bool clearEnd = false,
    String? note,
    List<WorkoutExercise>? exercises,
  }) =>
      Workout(
        id: id ?? this.id,
        templateId: templateId ?? this.templateId,
        name: name ?? this.name,
        start: start ?? this.start,
        end: clearEnd ? null : (end ?? this.end),
        note: note ?? this.note,
        exercises: exercises ?? this.exercises,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'template_id': templateId,
        'name': name,
        'start': start.toIso8601String(),
        'end': end?.toIso8601String(),
        'note': note,
        'exercises': exercises.map((e) => e.toMap()).toList(),
      };

  factory Workout.fromMap(Map<String, Object?> m) => Workout(
        id: m['id'] as int?,
        templateId: m['template_id'] as int?,
        name: (m['name'] as String?) ?? 'Séance',
        start: DateTime.parse(m['start'] as String),
        end: m['end'] == null ? null : DateTime.parse(m['end'] as String),
        note: (m['note'] as String?) ?? '',
        exercises: ((m['exercises'] as List?) ?? const [])
            .map((e) =>
                WorkoutExercise.fromMap(Map<String, Object?>.from(e as Map)))
            .toList(),
      );
}

class BodyWeight {
  final int? id;
  final DateTime date;
  final double kg;

  const BodyWeight({this.id, required this.date, required this.kg});

  Map<String, Object?> toMap() => {
        'id': id,
        'date': date.toIso8601String(),
        'kg': kg,
      };

  factory BodyWeight.fromMap(Map<String, Object?> m) => BodyWeight(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        kg: (m['kg'] as num).toDouble(),
      );
}
