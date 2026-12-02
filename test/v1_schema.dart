const v1Schema = <String>[
  '''
      CREATE TABLE exercise (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        muscle TEXT NOT NULL DEFAULT 'Autre',
        load_type TEXT NOT NULL DEFAULT 'machine',
        increment REAL NOT NULL DEFAULT 2.5,
        rest_seconds INTEGER NOT NULL DEFAULT 90,
        note TEXT NOT NULL DEFAULT '',
        archived INTEGER NOT NULL DEFAULT 0
      )''',
  '''
      CREATE TABLE template (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        position INTEGER NOT NULL DEFAULT 0
      )''',
  '''
      CREATE TABLE template_exercise (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        template_id INTEGER NOT NULL REFERENCES template(id) ON DELETE CASCADE,
        exercise_id INTEGER NOT NULL REFERENCES exercise(id) ON DELETE CASCADE,
        position INTEGER NOT NULL,
        target_sets INTEGER NOT NULL DEFAULT 4,
        target_reps INTEGER NOT NULL DEFAULT 10
      )''',
  '''
      CREATE TABLE workout (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        template_id INTEGER,
        name TEXT NOT NULL,
        start TEXT NOT NULL,
        end TEXT,
        note TEXT NOT NULL DEFAULT ''
      )''',
  '''
      CREATE TABLE workout_exercise (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        workout_id INTEGER NOT NULL REFERENCES workout(id) ON DELETE CASCADE,
        exercise_id INTEGER NOT NULL REFERENCES exercise(id) ON DELETE CASCADE,
        position INTEGER NOT NULL,
        target_reps INTEGER NOT NULL DEFAULT 0,
        note TEXT NOT NULL DEFAULT ''
      )''',
  '''
      CREATE TABLE workout_set (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        workout_exercise_id INTEGER NOT NULL
          REFERENCES workout_exercise(id) ON DELETE CASCADE,
        position INTEGER NOT NULL,
        weight REAL NOT NULL DEFAULT 0,
        reps INTEGER NOT NULL DEFAULT 0,
        done INTEGER NOT NULL DEFAULT 0,
        warmup INTEGER NOT NULL DEFAULT 0
      )''',
  '''
      CREATE TABLE body_weight (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        date TEXT NOT NULL,
        kg REAL NOT NULL
      )''',
  '''CREATE INDEX idx_we_workout ON workout_exercise(workout_id)''',
  '''CREATE INDEX idx_set_we ON workout_set(workout_exercise_id)''',
];
