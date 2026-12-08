import 'package:flutter/foundation.dart';

import 'data/backup.dart';
import 'data/library.dart';
import 'data/models.dart';
import 'data/repository.dart';
import 'logic/keep_parser.dart';
import 'logic/stats.dart';
import 'services/rest_timer.dart';
import 'services/settings.dart';

/// État global : toutes les données en mémoire + écriture en base.
class AppState extends ChangeNotifier {
  final Future<Repository> Function() _openRepo;
  final Notifier? notifier;
  late final RestTimer restTimer = RestTimer(notifier: notifier);

  AppState({
    Future<Repository> Function()? openRepo,
    this.notifier,
    Settings? settings,
  }) : _openRepo = openRepo ?? Repository.open,
       _settings = settings; // ignore: prefer_initializing_formals

  Repository? _repo;
  bool loading = true;
  String? error;

  Settings? _settings;
  Settings get settings => _settings ?? const Settings();

  List<Exercise> exercises = [];
  List<WorkoutTemplate> templates = [];

  /// Séances terminées, de la plus récente à la plus ancienne.
  List<Workout> workouts = [];
  List<BodyWeight> bodyWeights = [];

  /// Séance en cours (non terminée), s'il y en a une.
  Workout? active;

  Map<int, Exercise> get exerciseById => {for (final e in exercises) e.id!: e};
  Exercise? exercise(int id) => exerciseById[id];

  List<Exercise> get activeExercises =>
      exercises.where((e) => !e.archived).toList();

  double? get currentBodyWeight =>
      bodyWeights.isEmpty ? null : bodyWeights.last.kg;

  Future<void> load() async {
    try {
      _settings ??= await Settings.load();
      _applyTimerSettings();
      _repo ??= await _openRepo();
      await _reload();
      error = null;
    } catch (e, st) {
      debugPrint('Chargement impossible : $e\n$st');
      error = e.toString();
    }
    loading = false;
    notifyListeners();
  }

  Future<void> _reload() async {
    final data = await _repo!.loadAll();
    exercises = data.exercises;
    templates = data.templates;
    bodyWeights = data.bodyWeights;
    final inProgress = data.workouts.where((w) => w.inProgress).toList();
    // On garde la séance en cours éventuellement en cours d'édition.
    active = inProgress.isEmpty ? null : inProgress.first;
    workouts = data.workouts.where((w) => !w.inProgress).toList();
  }

  AppData get data => AppData(
    exercises: exercises,
    templates: templates,
    workouts: workouts,
    bodyWeights: bodyWeights,
  );

  void _applyTimerSettings() {
    restTimer
      ..vibrate = settings.vibrate
      ..notify = settings.restNotification;
  }

  Future<void> updateSettings(Settings s) async {
    _settings = s;
    _applyTimerSettings();
    notifyListeners();
    await s.save();
  }

  // ------------------------------------------------------------- exercices

  Future<Exercise> saveExercise(Exercise e) async {
    final id = await _repo!.saveExercise(e);
    await _reload();
    notifyListeners();
    return exercises.firstWhere((x) => x.id == id);
  }

  bool exerciseUsed(int id) =>
      workouts.any((w) => w.exercises.any((we) => we.exerciseId == id)) ||
      (active?.exercises.any((we) => we.exerciseId == id) ?? false);

  Future<void> deleteExercise(int id) async {
    await _repo!.deleteExercise(id);
    await _reload();
    notifyListeners();
  }

  // ---------------------------------------------------------- séances types

  Future<WorkoutTemplate> saveTemplate(WorkoutTemplate t) async {
    final pos = t.id == null
        ? (templates.isEmpty
              ? 0
              : templates
                        .map((t) => t.position)
                        .reduce((a, b) => a > b ? a : b) +
                    1)
        : t.position;
    final id = await _repo!.saveTemplate(t.copyWith(position: pos));
    await _reload();
    notifyListeners();
    return templates.firstWhere((x) => x.id == id);
  }

  Future<void> deleteTemplate(int id) async {
    await _repo!.deleteTemplate(id);
    await _reload();
    notifyListeners();
  }

  Future<void> reorderTemplates(List<WorkoutTemplate> ordered) async {
    templates = [for (final (i, t) in ordered.indexed) t.copyWith(position: i)];
    notifyListeners();
    await _repo!.reorderTemplates([for (final t in ordered) t.id!]);
  }

  WorkoutTemplate? get suggestedTemplate => nextTemplate(templates, workouts);

  // ------------------------------------------------------- séance en cours

  LastPerformance? lastFor(int exerciseId, {Workout? current}) =>
      lastPerformance(
        workouts,
        exerciseId,
        excludeWorkoutId: current?.id,
        before: current?.start,
      );

  WorkoutExercise buildEntry(Exercise ex, {int? targetSets, int? targetReps}) {
    final last = lastFor(ex.id!);
    final reps =
        targetReps ??
        (last == null || last.entry.targetReps <= 0
            ? (last?.entry.doneSets.first.reps ?? (ex.timed ? 30 : 10))
            : last.entry.targetReps);
    return WorkoutExercise(
      exerciseId: ex.id!,
      targetReps: reps,
      sets: prefillSets(
        ex: ex,
        targetSets: targetSets ?? (last?.entry.doneSets.length ?? 3),
        targetReps: reps,
        last: last,
        // La charge n'augmente jamais toute seule : on reprend celle de la
        // dernière fois. La suggestion reste un simple conseil affiché.
        applySuggestion: false,
      ),
    );
  }

  Future<Workout> startWorkout({WorkoutTemplate? template}) async {
    if (active != null) return active!;
    final byId = exerciseById;
    final entries = <WorkoutExercise>[];
    for (final item in template?.items ?? const <TemplateItem>[]) {
      final ex = byId[item.exerciseId];
      if (ex == null) continue;
      entries.add(
        buildEntry(
          ex,
          targetSets: item.targetSets,
          targetReps: item.targetReps,
        ),
      );
    }
    final w = Workout(
      templateId: template?.id,
      name: template?.name ?? 'Séance libre',
      start: DateTime.now(),
      exercises: entries,
    );
    final id = await _repo!.saveWorkout(w);
    active = w.copyWith(id: id);
    notifyListeners();
    notifier?.requestPermission();
    return active!;
  }

  /// Met à jour la séance en cours (ou une séance passée en modification).
  Future<void> updateWorkout(Workout w) async {
    if (w.inProgress) {
      active = w;
    } else {
      final i = workouts.indexWhere((x) => x.id == w.id);
      if (i >= 0) workouts[i] = w;
    }
    notifyListeners();
    await _repo!.saveWorkout(w);
  }

  Future<void> finishWorkout() async {
    final w = active;
    if (w == null) return;
    // On retire les séries non validées et les exercices vides.
    final cleaned = w.copyWith(
      end: DateTime.now(),
      exercises: [
        for (final we in w.exercises)
          if (we.sets.any((s) => s.done))
            we.copyWith(sets: we.sets.where((s) => s.done).toList()),
      ],
    );
    restTimer.stop();
    if (cleaned.exercises.isEmpty) {
      await _repo!.deleteWorkout(w.id!);
    } else {
      await _repo!.saveWorkout(cleaned);
    }
    await _reload();
    notifyListeners();
  }

  Future<void> discardWorkout() async {
    final w = active;
    if (w == null) return;
    restTimer.stop();
    await _repo!.deleteWorkout(w.id!);
    active = null;
    notifyListeners();
  }

  Future<void> deleteWorkout(int id) async {
    await _repo!.deleteWorkout(id);
    await _reload();
    notifyListeners();
  }

  /// Ajoute une séance passée (saisie après coup).
  Future<Workout> addPastWorkout(Workout w) async {
    final id = await _repo!.saveWorkout(w);
    await _reload();
    notifyListeners();
    return workouts.firstWhere((x) => x.id == id);
  }

  // --------------------------------------------------------- poids du corps

  Future<void> saveBodyWeight(BodyWeight b) async {
    await _repo!.saveBodyWeight(b);
    await _reload();
    notifyListeners();
  }

  Future<void> deleteBodyWeight(int id) async {
    await _repo!.deleteBodyWeight(id);
    await _reload();
    notifyListeners();
  }

  // --------------------------------------------------------- import/export

  String exportJson() => Backup.encode(data);
  String exportCsv() => Backup.toCsv(data);

  Future<void> importBackup(AppData d, {required bool merge}) async {
    if (!merge) restTimer.stop();
    await _repo!.importData(d, merge: merge);
    await _reload();
    notifyListeners();
  }

  /// Ajoute la séance type « Street workout » et ses exercices (les
  /// exercices déjà présents, même nom, sont réutilisés).
  Future<void> addStreetWorkout() async {
    final ids = <String, int>{};
    final exercises = <Exercise>[];
    for (final (i, e) in bodyweightLibrary.indexed) {
      if (streetWorkoutItems.any((it) => it.$1 == e.name)) {
        ids[e.name] = i + 1;
        exercises.add(e.copyWith(id: i + 1));
      }
    }
    await _repo!.importData(
      AppData(
        exercises: exercises,
        templates: [
          WorkoutTemplate(
            name: streetWorkoutName,
            items: [
              for (final (name, sets, reps) in streetWorkoutItems)
                TemplateItem(
                  exerciseId: ids[name]!,
                  targetSets: sets,
                  targetReps: reps,
                ),
            ],
          ),
        ],
      ),
      merge: true,
    );
    await _reload();
    notifyListeners();
  }

  Future<void> importKeep(KeepParseResult parsed) async {
    await _repo!.importData(
      Backup.fromKeep(parsed, date: DateTime.now()),
      merge: true,
    );
    await _reload();
    notifyListeners();
  }
}
