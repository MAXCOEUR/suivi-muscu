import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Notifications locales : compte à rebours du repos (visible sur l'écran
/// verrouillé) et alerte de fin de repos.
class Notifier {
  static const _restId = 1;
  static const _countdownId = 2;
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  bool _asked = false;

  Future<void> _init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings(
          '@mipmap/ic_launcher_foreground',
        ),
      ),
    );
    _ready = true;
  }

  Future<void> requestPermission() async {
    if (_asked) return;
    _asked = true;
    try {
      await _init();
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await android?.requestNotificationsPermission();
    } catch (e) {
      debugPrint('Permission notifications : $e');
    }
  }

  /// Notification permanente avec compte à rebours (chronomètre Android,
  /// qui défile tout seul même écran verrouillé), retirée à la fin du repos.
  Future<void> showCountdown(DateTime end, String next) async {
    try {
      await _init();
      final remaining = end.difference(DateTime.now()).inMilliseconds;
      if (remaining <= 0) return;
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          'repos_en_cours',
          'Repos en cours',
          channelDescription:
              'Compte à rebours du repos, visible sur l’écran verrouillé',
          importance: Importance.defaultImportance,
          priority: Priority.high,
          playSound: false,
          enableVibration: false,
          onlyAlertOnce: true,
          ongoing: true,
          autoCancel: false,
          visibility: NotificationVisibility.public,
          category: AndroidNotificationCategory.progress,
          showWhen: true,
          when: end.millisecondsSinceEpoch,
          usesChronometer: true,
          chronometerCountDown: true,
          timeoutAfter: remaining,
        ),
      );
      await _plugin.show(
        id: _countdownId,
        title: 'Repos en cours',
        body: next.isEmpty
            ? 'Prochaine série à la fin du compte à rebours'
            : 'Ensuite : $next',
        notificationDetails: details,
      );
    } catch (e) {
      debugPrint('Compte à rebours impossible : $e');
    }
  }

  Future<void> scheduleRestEnd(DateTime at, String body) async {
    try {
      await _init();
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'fin_repos',
          'Fin du repos',
          channelDescription: 'Prévient quand le temps de repos est écoulé',
          importance: Importance.high,
          priority: Priority.high,
          visibility: NotificationVisibility.public,
          category: AndroidNotificationCategory.alarm,
          enableVibration: true,
          timeoutAfter: 60000,
        ),
      );
      final when = tz.TZDateTime.from(at.toUtc(), tz.UTC);
      for (final mode in [
        AndroidScheduleMode.exactAllowWhileIdle,
        AndroidScheduleMode.inexactAllowWhileIdle,
      ]) {
        try {
          await _plugin.zonedSchedule(
            id: _restId,
            scheduledDate: when,
            notificationDetails: details,
            androidScheduleMode: mode,
            title: 'Repos terminé 💪',
            body: body,
          );
          return;
        } on PlatformException catch (e) {
          debugPrint('Programmation $mode impossible : $e');
        }
      }
    } catch (e) {
      debugPrint('Notification de repos impossible : $e');
    }
  }

  Future<void> cancelRest() async {
    if (!_ready) return;
    try {
      await _plugin.cancel(id: _restId);
      await _plugin.cancel(id: _countdownId);
    } catch (_) {}
  }
}

/// Minuteur de repos entre les séries. Continue de compter même si l'écran
/// est éteint : on mémorise l'heure de fin, et une notification programmée
/// prévient à la fin.
class RestTimer extends ChangeNotifier {
  final Notifier? notifier;
  RestTimer({this.notifier});

  DateTime? _endAt;
  int _total = 0;
  String _label = '';
  Timer? _ticker;
  bool vibrate = true;
  bool notify = true;

  bool get running => _endAt != null;
  int get totalSeconds => _total;
  String get label => _label;

  int get remainingSeconds {
    final e = _endAt;
    if (e == null) return 0;
    final r = e.difference(DateTime.now()).inMilliseconds;
    return r <= 0 ? 0 : (r / 1000).ceil();
  }

  double get progress =>
      _total <= 0 ? 0 : 1 - remainingSeconds / _total.clamp(1, 1 << 30);

  void start(int seconds, {String label = ''}) {
    if (seconds <= 0) return;
    _total = seconds;
    _label = label;
    _endAt = DateTime.now().add(Duration(seconds: seconds));
    _schedule();
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
    notifyListeners();
  }

  void add(int seconds) {
    final e = _endAt;
    if (e == null) return;
    var newEnd = e.add(Duration(seconds: seconds));
    final now = DateTime.now();
    if (!newEnd.isAfter(now)) newEnd = now.add(const Duration(seconds: 1));
    _endAt = newEnd;
    _total = (_total + seconds).clamp(1, 3600);
    _schedule();
    notifyListeners();
  }

  void stop() {
    _endAt = null;
    _ticker?.cancel();
    _ticker = null;
    notifier?.cancelRest();
    notifyListeners();
  }

  void _schedule() {
    final e = _endAt;
    if (e == null || !notify) return;
    notifier?.showCountdown(e, _label);
    notifier?.scheduleRestEnd(
      e,
      _label.isEmpty ? 'Série suivante !' : 'Série suivante : $_label',
    );
  }

  void _tick() {
    if (_endAt == null) return;
    if (remainingSeconds <= 0) {
      _endAt = null;
      _ticker?.cancel();
      _ticker = null;
      if (vibrate) {
        HapticFeedback.heavyImpact();
        Future.delayed(
          const Duration(milliseconds: 300),
          HapticFeedback.heavyImpact,
        );
      }
      SystemSound.play(SystemSoundType.alert);
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
}
