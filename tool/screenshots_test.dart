// Génère des captures d'écran de l'app (hors suite de tests) :
//   flutter test tool/screenshots_test.dart --update-goldens
// Les images sont écrites dans tool/captures/.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:suivi_muscu/app_state.dart';
import 'package:suivi_muscu/data/models.dart';
import 'package:suivi_muscu/data/repository.dart';
import 'package:suivi_muscu/logic/keep_parser.dart';
import 'package:suivi_muscu/main.dart';
import 'package:suivi_muscu/scope.dart';
import 'package:suivi_muscu/screens/exercise_form_screen.dart';
import 'package:suivi_muscu/screens/history_screen.dart';
import 'package:suivi_muscu/screens/keep_import_screen.dart';
import 'package:suivi_muscu/screens/progress_screen.dart';
import 'package:suivi_muscu/screens/settings_screen.dart';
import 'package:suivi_muscu/screens/summary_screen.dart';
import 'package:suivi_muscu/screens/workout_screen.dart';
import 'package:suivi_muscu/services/settings.dart';
import 'package:suivi_muscu/theme.dart';
import 'package:suivi_muscu/widgets/hold_timer.dart';

Future<void> _loadFonts() async {
  final dir =
      '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  final roboto = FontLoader('Roboto');
  for (final f in Directory(dir).listSync()) {
    if (f.path.contains('Roboto-') && f.path.endsWith('.ttf')) {
      final bytes = await File(f.path).readAsBytes();
      roboto.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
  }
  await roboto.load();
  final icons = FontLoader('MaterialIcons');
  final b = await File('$dir/MaterialIcons-Regular.otf').readAsBytes();
  icons.addFont(Future.value(ByteData.view(b.buffer)));
  await icons.load();
}

Future<AppState> _demoState() async {
  final s = AppState(
    openRepo: () => Repository.open(
      factory: databaseFactoryFfi,
      path: '${Directory.systemTemp.createTempSync('shots').path}/d.db',
    ),
    settings: const Settings(),
  );
  await s.load();
  await s.importKeep(parseKeepNote(keepNoteExample));
  // Quelques semaines d'historique avec progression.
  final now = DateTime.now();
  final ex = {for (final e in s.exercises) e.name: e};
  final base = {
    'Low row': 30.0,
    'Traction vertical': 32.5,
    'Arm curl': 7.5,
    'Curl poignet vertical poulie': 7.5,
    "C'est press": 37.5,
    'Dec couche smith': 12.5,
    'Dips': 0.0,
    'Triceps poulie': 7.5,
  };
  for (var k = 10; k >= 1; k--) {
    final tpl = s.templates[k % 2];
    final start = DateTime(now.year, now.month, now.day - k * 4 - 3, 18, 30);
    await s.addPastWorkout(
      Workout(
        templateId: tpl.id,
        name: tpl.name,
        start: start,
        end: start.add(const Duration(minutes: 62)),
        exercises: [
          for (final it in tpl.items)
            () {
              final e = s.exercise(it.exerciseId)!;
              final kg = e.isBodyweight
                  ? 0.0
                  : base[e.name]! + (10 - k) ~/ 3 * 2.5;
              final reps = e.isBodyweight
                  ? [5 + (10 - k) ~/ 4, 5, 4, 4]
                  : [10, 10, 10, 9 + (k % 2)];
              return WorkoutExercise(
                exerciseId: e.id!,
                targetReps: it.targetReps,
                sets: [
                  for (final r in reps)
                    SetEntry(weight: kg, reps: r, done: true),
                ],
              );
            }(),
        ],
      ),
    );
  }
  for (var k = 0; k < 8; k++) {
    await s.saveBodyWeight(
      BodyWeight(
        date: now.subtract(Duration(days: 50 - k * 7)),
        kg: 74.8 + k * 0.3 - (k % 3) * 0.2,
      ),
    );
  }
  ex.clear();
  return s;
}

void main() {
  sqfliteFfiInit();

  testWidgets('captures', (tester) async {
    Intl.defaultLocale = 'fr_FR';
    await initializeDateFormatting('fr_FR');
    await tester.runAsync(_loadFonts);
    final state = (await tester.runAsync(_demoState))!;
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    // Barre d'état et barre de navigation à 3 boutons, comme sur le
    // téléphone : rien d'interactif ne doit se retrouver dessous.
    const insets = FakeViewPadding(top: 24 * 2.625, bottom: 48 * 2.625);
    tester.view.padding = insets;
    tester.view.viewPadding = insets;
    addTearDown(tester.view.reset);

    Future<void> shot(
      String name,
      Widget home, {
      ThemeMode mode = ThemeMode.dark,
    }) async {
      await tester.pumpWidget(
        AppScope(
          state: state,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildTheme(Brightness.light),
            darkTheme: buildTheme(Brightness.dark),
            themeMode: mode,
            locale: const Locale('fr', 'FR'),
            supportedLocales: const [Locale('fr', 'FR')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: home,
          ),
        ),
      );
      await tester.runAsync(() async {
        for (final e in find.byType(Image).evaluate()) {
          await precacheImage((e.widget as Image).image, e);
        }
      });
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('captures/$name.png'),
      );
    }

    await shot('1_accueil', const HomeShell());

    final w = (await tester.runAsync(
      () => state.startWorkout(template: state.suggestedTemplate),
    ))!;
    final e0 = w.exercises[0];
    final e1 = w.exercises[1];
    await tester.runAsync(
      () => state.updateWorkout(
        w.copyWith(
          exercises: [
            e0.copyWith(
              sets: [for (final s in e0.sets) s.copyWith(done: true)],
            ),
            e1.copyWith(
              sets: [
                for (final (i, s) in e1.sets.indexed) s.copyWith(done: i < 1),
              ],
            ),
            ...w.exercises.skip(2),
          ],
        ),
      ),
    );
    state.restTimer.start(90, label: 'Traction vertical — 42,5 kg × 10');
    await shot('2_seance', const WorkoutScreen());
    state.restTimer.stop();
    await tester.runAsync(() => state.discardWorkout());

    await shot('3_bilan', SummaryScreen(workoutId: state.workouts.first.id!));
    await shot('4_historique', const HistoryScreen());
    final lowRow = state.exercises.firstWhere((e) => e.name == 'Low row');
    await shot('5_progression', ExerciseDetailScreen(exerciseId: lowRow.id!));
    await shot('6_exercices', const ProgressScreen());
    await shot('7_reglages', const SettingsScreen());
    await shot('8_import_keep', const KeepImportScreen());
    await shot('9_accueil_clair', const HomeShell(), mode: ThemeMode.light);

    // Street workout : poids du corps, lest, gainage chronométré.
    await tester.runAsync(() => state.addStreetWorkout());
    final street = state.templates.firstWhere(
      (t) => t.name == 'Street workout',
    );
    final sw = (await tester.runAsync(
      () => state.startWorkout(template: street),
    ))!;
    int idx(String n) =>
        sw.exercises.indexWhere((e) => state.exercise(e.exerciseId)!.name == n);
    final pull = sw.exercises[idx('Tractions')];
    final plankE = sw.exercises[idx('Gainage planche')];
    await tester.runAsync(
      () => state.updateWorkout(
        sw.copyWith(
          exercises: [
            pull.copyWith(
              sets: [
                for (final (i, s) in pull.sets.indexed)
                  s.copyWith(weight: i < 2 ? 5 : 0, done: i < 1),
              ],
            ),
            plankE.copyWith(
              sets: [
                for (final (i, s) in plankE.sets.indexed)
                  s.copyWith(reps: i == 0 ? 52 : s.reps, done: i == 0),
              ],
            ),
            for (final e in sw.exercises)
              if (e != pull && e != plankE) e,
          ],
        ),
      ),
    );
    await shot('10_street_workout', const WorkoutScreen());
    await tester.runAsync(() => state.discardWorkout());
    await shot(
      '11_chrono_gainage',
      const Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: Material(
            child: HoldTimerSheet(
              title: 'Gainage planche · série 2',
              targetSeconds: 45,
            ),
          ),
        ),
      ),
    );
    await shot('12_bibliotheque', const ExercisePickerScreen());
  });
}
