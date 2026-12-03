import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Settings {
  final ThemeMode themeMode;
  final int defaultRestSeconds;
  final double defaultIncrement;
  final bool restNotification;
  final bool vibrate;
  final bool suggestProgress;
  final bool autoStartRest;
  final bool keepScreenOn;

  const Settings({
    this.themeMode = ThemeMode.dark,
    this.defaultRestSeconds = 90,
    this.defaultIncrement = 2.5,
    this.restNotification = true,
    this.vibrate = true,
    this.suggestProgress = true,
    this.autoStartRest = true,
    this.keepScreenOn = true,
  });

  Settings copyWith({
    ThemeMode? themeMode,
    int? defaultRestSeconds,
    double? defaultIncrement,
    bool? restNotification,
    bool? vibrate,
    bool? suggestProgress,
    bool? autoStartRest,
    bool? keepScreenOn,
  }) => Settings(
    themeMode: themeMode ?? this.themeMode,
    defaultRestSeconds: defaultRestSeconds ?? this.defaultRestSeconds,
    defaultIncrement: defaultIncrement ?? this.defaultIncrement,
    restNotification: restNotification ?? this.restNotification,
    vibrate: vibrate ?? this.vibrate,
    suggestProgress: suggestProgress ?? this.suggestProgress,
    autoStartRest: autoStartRest ?? this.autoStartRest,
    keepScreenOn: keepScreenOn ?? this.keepScreenOn,
  );

  static Future<Settings> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      return Settings(
        themeMode: ThemeMode.values.firstWhere(
          (m) => m.name == p.getString('themeMode'),
          orElse: () => ThemeMode.dark,
        ),
        defaultRestSeconds: p.getInt('defaultRestSeconds') ?? 90,
        defaultIncrement: p.getDouble('defaultIncrement') ?? 2.5,
        restNotification: p.getBool('restNotification') ?? true,
        vibrate: p.getBool('vibrate') ?? true,
        suggestProgress: p.getBool('suggestProgress') ?? true,
        autoStartRest: p.getBool('autoStartRest') ?? true,
        keepScreenOn: p.getBool('keepScreenOn') ?? true,
      );
    } catch (_) {
      return const Settings();
    }
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('themeMode', themeMode.name);
    await p.setInt('defaultRestSeconds', defaultRestSeconds);
    await p.setDouble('defaultIncrement', defaultIncrement);
    await p.setBool('restNotification', restNotification);
    await p.setBool('vibrate', vibrate);
    await p.setBool('suggestProgress', suggestProgress);
    await p.setBool('autoStartRest', autoStartRest);
    await p.setBool('keepScreenOn', keepScreenOn);
  }
}
