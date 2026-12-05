import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:suivi_muscu/app_state.dart';
import 'package:suivi_muscu/data/repository.dart';
import 'package:suivi_muscu/logic/keep_parser.dart';
import 'package:suivi_muscu/scope.dart';
import 'package:suivi_muscu/screens/workout_screen.dart';
import 'package:suivi_muscu/services/settings.dart';

void main() {
  sqfliteFfiInit();

  testWidgets('valider une série lance le minuteur de repos', (tester) async {
    Intl.defaultLocale = 'fr_FR';
    await initializeDateFormatting('fr_FR');
    final state = (await tester.runAsync(() async {
      final s = AppState(
        openRepo: () => Repository.open(
          factory: databaseFactoryFfi,
          path: '${Directory.systemTemp.createTempSync('rt').path}/t.db',
        ),
        settings: const Settings(keepScreenOn: false),
      );
      await s.load();
      await s.importKeep(parseKeepNote(keepNoteExample));
      await s.startWorkout(template: s.templates.first);
      return s;
    }))!;
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AppScope(
        state: state,
        child: const MaterialApp(home: WorkoutScreen()),
      ),
    );
    await tester.pump();
    expect(state.restTimer.running, isFalse);
    // Comme sur le téléphone : un rendu a lieu pendant l'enregistrement.
    await tester.tap(find.byIcon(Icons.check).first);
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    expect(state.active!.exercises.first.sets.first.done, isTrue);
    expect(state.restTimer.running, isTrue);
    state.restTimer.stop();
    await tester.pumpWidget(const SizedBox());
  });
}
