import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'models.dart';

/// Toutes les données, chargées d'un coup (quelques milliers de séries au
/// plus : tient largement en mémoire).
class AppData {
  final List<Exercise> exercises;
  final List<WorkoutTemplate> templates;
  final List<Workout> workouts;
  final List<BodyWeight> bodyWeights;

  const AppData({
    this.exercises = const [],
    this.templates = const [],
    this.workouts = const [],
    this.bodyWeights = const [],
  });
}

/// Accès à la base SQLite locale.
class Repository {
  final Database db;
  Repository._(this.db);

  static const _version = 3;

  static Future<Repository> open({
    DatabaseFactory? factory,
    String? path,
  }) async {
    final f = factory ?? databaseFactory;
    final dbPath = path ?? p.join(await f.getDatabasesPath(), 'suivi_muscu.db');
    final db = await f.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: _version,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, _) => _create(db),
        onUpgrade: (db, from, _) async {
          if (from < 2) {
            await db.execute(
              'ALTER TABLE exercise ADD COLUMN garmin_category INTEGER',
            );
            await db.execute('ALTER TABLE workout_set ADD COLUMN done_at TEXT');
          }
          if (from < 3) {
            await db.execute(
              'ALTER TABLE exercise ADD COLUMN timed INTEGER NOT NULL DEFAULT 0',
            );
          }
        },
      ),
    );
    return Repository._(db);
  }

  static Future<void> _create(Database db) async {
    final b = db.batch();
    b.execute('''
      CREATE TABLE exercise (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        muscle TEXT NOT NULL DEFAULT 'Autre',
        load_type TEXT NOT NULL DEFAULT 'machine',
        increment REAL NOT NULL DEFAULT 2.5,
        rest_seconds INTEGER NOT NULL DEFAULT 90,
        note TEXT NOT NULL DEFAULT '',
        archived INTEGER NOT NULL DEFAULT 0,
        garmin_category INTEGER,
        timed INTEGER NOT NULL DEFAULT 0
      )''');
    b.execute('''
      CREATE TABLE template (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        position INTEGER NOT NULL DEFAULT 0
      )''');
    b.execute('''
      CREATE TABLE template_exercise (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        template_id INTEGER NOT NULL REFERENCES template(id) ON DELETE CASCADE,
        exercise_id INTEGER NOT NULL REFERENCES exercise(id) ON DELETE CASCADE,
        position INTEGER NOT NULL,
        target_sets INTEGER NOT NULL DEFAULT 4,
        target_reps INTEGER NOT NULL DEFAULT 10
      )''');
    b.execute('''
      CREATE TABLE workout (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        template_id INTEGER,
        name TEXT NOT NULL,
        start TEXT NOT NULL,
        end TEXT,
        note TEXT NOT NULL DEFAULT ''
      )''');
    b.execute('''
      CREATE TABLE workout_exercise (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        workout_id INTEGER NOT NULL REFERENCES workout(id) ON DELETE CASCADE,
        exercise_id INTEGER NOT NULL REFERENCES exercise(id) ON DELETE CASCADE,
        position INTEGER NOT NULL,
        target_reps INTEGER NOT NULL DEFAULT 0,
        note TEXT NOT NULL DEFAULT ''
      )''');
    b.execute('''
      CREATE TABLE workout_set (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        workout_exercise_id INTEGER NOT NULL
          REFERENCES workout_exercise(id) ON DELETE CASCADE,
        position INTEGER NOT NULL,
        weight REAL NOT NULL DEFAULT 0,
        reps INTEGER NOT NULL DEFAULT 0,
        done INTEGER NOT NULL DEFAULT 0,
        warmup INTEGER NOT NULL DEFAULT 0,
        done_at TEXT
      )''');
    b.execute('''
      CREATE TABLE body_weight (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        date TEXT NOT NULL,
        kg REAL NOT NULL
      )''');
    b.execute('CREATE INDEX idx_we_workout ON workout_exercise(workout_id)');
    b.execute('CREATE INDEX idx_set_we ON workout_set(workout_exercise_id)');
    await b.commit(noResult: true);
  }

  Future<void> close() => db.close();

  // ---------------------------------------------------------------- lecture

  Future<AppData> loadAll() async {
    final exercises = (await db.query(
      'exercise',
      orderBy: 'name COLLATE NOCASE',
    )).map(Exercise.fromMap).toList();

    final itemsByTemplate = <int, List<TemplateItem>>{};
    for (final r in await db.query('template_exercise', orderBy: 'position')) {
      (itemsByTemplate[r['template_id'] as int] ??= []).add(
        TemplateItem.fromMap(r),
      );
    }
    final templates = (await db.query('template', orderBy: 'position, id'))
        .map(
          (r) =>
              WorkoutTemplate.fromMap(r)
                  .copyWith(items: itemsByTemplate[r['id'] as int] ?? const []),
        )
        .toList();

    final setsByWe = <int, List<SetEntry>>{};
    for (final r in await db.query('workout_set', orderBy: 'position')) {
      (setsByWe[r['workout_exercise_id'] as int] ??= []).add(
        SetEntry.fromMap(r),
      );
    }
    final exByWorkout = <int, List<WorkoutExercise>>{};
    for (final r in await db.query('workout_exercise', orderBy: 'position')) {
      (exByWorkout[r['workout_id'] as int] ??= []).add(
        WorkoutExercise.fromMap(r)
            .copyWith(sets: setsByWe[r['id'] as int] ?? const []),
      );
    }
    final workouts = (await db.query('workout', orderBy: 'start DESC'))
        .map(
          (r) =>
              Workout.fromMap(r)
                  .copyWith(exercises: exByWorkout[r['id'] as int] ?? const []),
        )
        .toList();

    final bodyWeights = (await db.query(
      'body_weight',
      orderBy: 'date',
    )).map(BodyWeight.fromMap).toList();

    return AppData(
      exercises: exercises,
      templates: templates,
      workouts: workouts,
      bodyWeights: bodyWeights,
    );
  }

  // --------------------------------------------------------------- écriture

  Future<int> saveExercise(Exercise e, {DatabaseExecutor? txn}) async {
    final ex = txn ?? db;
    final map = e.toMap()..remove('id');
    if (e.id == null) return ex.insert('exercise', map);
    await ex.update('exercise', map, where: 'id = ?', whereArgs: [e.id]);
    return e.id!;
  }

  Future<void> deleteExercise(int id) =>
      db.delete('exercise', where: 'id = ?', whereArgs: [id]);

  Future<int> saveTemplate(WorkoutTemplate t, {DatabaseExecutor? txn}) async {
    Future<int> run(DatabaseExecutor ex) async {
      final map = {'name': t.name, 'position': t.position};
      final int id;
      if (t.id == null) {
        id = await ex.insert('template', map);
      } else {
        id = t.id!;
        await ex.update('template', map, where: 'id = ?', whereArgs: [id]);
      }
      await ex.delete(
        'template_exercise',
        where: 'template_id = ?',
        whereArgs: [id],
      );
      for (var i = 0; i < t.items.length; i++) {
        await ex.insert('template_exercise', {
          ...t.items[i].toMap(),
          'template_id': id,
          'position': i,
        });
      }
      return id;
    }

    if (txn != null) return run(txn);
    return db.transaction(run);
  }

  Future<void> deleteTemplate(int id) =>
      db.delete('template', where: 'id = ?', whereArgs: [id]);

  Future<void> reorderTemplates(List<int> ids) async {
    await db.transaction((txn) async {
      for (var i = 0; i < ids.length; i++) {
        await txn.update(
          'template',
          {'position': i},
          where: 'id = ?',
          whereArgs: [ids[i]],
        );
      }
    });
  }

  /// Enregistre la séance complète (exercices et séries remplacés).
  Future<int> saveWorkout(Workout w, {DatabaseExecutor? txn}) async {
    Future<int> run(DatabaseExecutor ex) async {
      final map = w.toMap()
        ..remove('id')
        ..remove('exercises');
      final int id;
      if (w.id == null) {
        id = await ex.insert('workout', map);
      } else {
        id = w.id!;
        await ex.update('workout', map, where: 'id = ?', whereArgs: [id]);
        await ex.delete(
          'workout_exercise',
          where: 'workout_id = ?',
          whereArgs: [id],
        );
      }
      for (var i = 0; i < w.exercises.length; i++) {
        final we = w.exercises[i];
        final weId = await ex.insert('workout_exercise', {
          'workout_id': id,
          'exercise_id': we.exerciseId,
          'position': i,
          'target_reps': we.targetReps,
          'note': we.note,
        });
        for (var j = 0; j < we.sets.length; j++) {
          await ex.insert('workout_set', {
            ...we.sets[j].toMap(),
            'workout_exercise_id': weId,
            'position': j,
          });
        }
      }
      return id;
    }

    if (txn != null) return run(txn);
    return db.transaction(run);
  }

  Future<void> deleteWorkout(int id) =>
      db.delete('workout', where: 'id = ?', whereArgs: [id]);

  Future<int> saveBodyWeight(BodyWeight b, {DatabaseExecutor? txn}) async {
    final ex = txn ?? db;
    final map = b.toMap()..remove('id');
    if (b.id == null) return ex.insert('body_weight', map);
    await ex.update('body_weight', map, where: 'id = ?', whereArgs: [b.id]);
    return b.id!;
  }

  Future<void> deleteBodyWeight(int id) =>
      db.delete('body_weight', where: 'id = ?', whereArgs: [id]);

  /// Remplace (ou complète si [merge]) toute la base par [data], en
  /// conservant les liens entre exercices, séances types et séances.
  Future<void> importData(AppData data, {bool merge = false}) async {
    await db.transaction((txn) async {
      if (!merge) {
        for (final t in [
          'workout_set',
          'workout_exercise',
          'workout',
          'template_exercise',
          'template',
          'exercise',
          'body_weight',
        ]) {
          await txn.delete(t);
        }
      }
      // Exercices : en fusion, on réutilise un exercice existant de même nom.
      final existing = <String, int>{};
      if (merge) {
        for (final r in await txn.query('exercise', columns: ['id', 'name'])) {
          existing[(r['name'] as String).trim().toLowerCase()] = r['id'] as int;
        }
      }
      final idMap = <int, int>{};
      for (final e in data.exercises) {
        final key = e.name.trim().toLowerCase();
        final newId =
            existing[key] ?? await saveExercise(e.withoutId(), txn: txn);
        existing[key] = newId;
        if (e.id != null) idMap[e.id!] = newId;
      }
      int mapId(int old) => idMap[old] ?? old;

      final templateIdMap = <int, int>{};
      var position = merge
          ? ((await txn.rawQuery(
                      'SELECT COALESCE(MAX(position), -1) + 1 AS p FROM template',
                    )).first['p']
                    as num)
                .toInt()
          : 0;
      for (final t in data.templates) {
        final newId = await saveTemplate(
          WorkoutTemplate(
            name: t.name,
            position: position++,
            items: [
              for (final i in t.items)
                i.copyWith(exerciseId: mapId(i.exerciseId)),
            ],
          ),
          txn: txn,
        );
        if (t.id != null) templateIdMap[t.id!] = newId;
      }
      for (final w in data.workouts) {
        await saveWorkout(
          Workout(
            templateId: w.templateId == null
                ? null
                : templateIdMap[w.templateId!],
            name: w.name,
            start: w.start,
            end: w.end ?? w.start,
            note: w.note,
            exercises: [
              for (final we in w.exercises)
                we.copyWith(exerciseId: mapId(we.exerciseId)),
            ],
          ),
          txn: txn,
        );
      }
      for (final b in data.bodyWeights) {
        await saveBodyWeight(
          BodyWeight(date: b.date, kg: b.kg),
          txn: txn,
        );
      }
    });
  }
}

extension on Exercise {
  /// copyWith ne sait pas remettre l'id à null : on reconstruit sans id.
  Exercise withoutId() => Exercise(
    name: name,
    muscle: muscle,
    loadType: loadType,
    increment: increment,
    restSeconds: restSeconds,
    note: note,
    archived: archived,
    garminCategory: garminCategory,
    timed: timed,
  );
}
