import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../theme.dart';

/// Chrono d'une série tenue dans le temps (gainage, chaise…). Décompte de
/// 3 s pour se mettre en place, puis le temps monte ; un signal sonore et
/// une vibration marquent l'objectif. Renvoie la durée tenue, en secondes.
Future<int?> showHoldTimer(
  BuildContext context, {
  required String title,
  required int targetSeconds,
}) => showModalBottomSheet<int>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  isDismissible: false,
  enableDrag: false,
  builder: (_) => HoldTimerSheet(title: title, targetSeconds: targetSeconds),
);

enum _Phase { ready, countdown, running }

class HoldTimerSheet extends StatefulWidget {
  final String title;
  final int targetSeconds;
  const HoldTimerSheet({
    super.key,
    required this.title,
    required this.targetSeconds,
  });

  @override
  State<HoldTimerSheet> createState() => _HoldTimerSheetState();
}

class _HoldTimerSheetState extends State<HoldTimerSheet> {
  static const _prep = 3;
  _Phase _phase = _Phase.ready;
  DateTime? _t0;
  Timer? _ticker;
  bool _targetSignaled = false;
  int _lastCount = _prep + 1;

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  double get _elapsed =>
      _t0 == null ? 0 : DateTime.now().difference(_t0!).inMilliseconds / 1000;

  void _start({bool skipPrep = false}) {
    _ticker?.cancel();
    setState(() {
      _phase = skipPrep ? _Phase.running : _Phase.countdown;
      _t0 = DateTime.now();
      _targetSignaled = false;
      _lastCount = _prep + 1;
    });
    if (skipPrep) HapticFeedback.heavyImpact();
    _ticker = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted) return;
      if (_phase == _Phase.countdown) {
        final left = _prep - _elapsed.floor();
        if (left <= 0) {
          HapticFeedback.heavyImpact();
          SystemSound.play(SystemSoundType.click);
          _phase = _Phase.running;
          _t0 = DateTime.now();
        } else if (left < _lastCount) {
          _lastCount = left;
          HapticFeedback.selectionClick();
        }
      } else if (_phase == _Phase.running &&
          !_targetSignaled &&
          widget.targetSeconds > 0 &&
          _elapsed >= widget.targetSeconds) {
        _targetSignaled = true;
        HapticFeedback.heavyImpact();
        Future.delayed(
          const Duration(milliseconds: 250),
          HapticFeedback.heavyImpact,
        );
        SystemSound.play(SystemSoundType.alert);
      }
      setState(() {});
    });
  }

  void _stop() {
    _ticker?.cancel();
    Navigator.pop(context, _elapsed.floor());
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final target = widget.targetSeconds;
    final running = _phase == _Phase.running;
    final secs = running ? _elapsed : 0.0;
    final reached = target > 0 && secs >= target;
    final color = reached ? Brand.success : t.colorScheme.primary;
    final progress = target <= 0 ? 0.0 : math.min(1.0, secs / target);
    final big = switch (_phase) {
      _Phase.ready => fmtClock(target),
      _Phase.countdown => '${math.max(1, _prep - _elapsed.floor())}',
      _Phase.running => fmtClock(secs.floor()),
    };
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.title,
              textAlign: TextAlign.center,
              style: t.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              switch (_phase) {
                _Phase.ready => 'Objectif : ${fmtRest(target)}',
                _Phase.countdown => 'En position…',
                _Phase.running =>
                  reached
                      ? 'Objectif atteint ! Tiens encore si tu peux'
                      : 'Tiens bon · objectif ${fmtRest(target)}',
              },
              style: t.textTheme.bodyMedium?.copyWith(
                color: reached ? Brand.success : t.colorScheme.onSurfaceVariant,
                fontWeight: reached ? FontWeight.w700 : null,
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: 220,
              height: 220,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CircularProgressIndicator(
                    value: _phase == _Phase.countdown
                        ? 1 - (_elapsed / _prep).clamp(0.0, 1.0)
                        : progress,
                    strokeWidth: 12,
                    strokeCap: StrokeCap.round,
                    color: _phase == _Phase.countdown
                        ? t.colorScheme.tertiary
                        : color,
                    backgroundColor: t.colorScheme.surfaceContainerHighest,
                  ),
                  Center(
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 200),
                      style: t.textTheme.displayMedium!.copyWith(
                        fontWeight: FontWeight.w900,
                        color: _phase == _Phase.countdown
                            ? t.colorScheme.tertiary
                            : running
                            ? color
                            : t.colorScheme.onSurface,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                      child: Text(big),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            if (_phase == _Phase.ready) ...[
              SizedBox(
                width: double.infinity,
                height: 56,
                child: FilledButton.icon(
                  onPressed: _start,
                  icon: const Icon(Icons.play_arrow_rounded, size: 28),
                  label: const Text('Démarrer (3 s pour se placer)'),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Annuler'),
                    ),
                  ),
                  Expanded(
                    child: TextButton(
                      onPressed: () => _start(skipPrep: true),
                      child: const Text('Sans décompte'),
                    ),
                  ),
                ],
              ),
            ] else ...[
              SizedBox(
                width: double.infinity,
                height: 64,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: reached ? Brand.success : null,
                  ),
                  onPressed: running ? _stop : null,
                  icon: const Icon(Icons.stop_rounded, size: 30),
                  label: Text(
                    running
                        ? 'Terminer · ${fmtRest(secs.floor())}'
                        : 'Prépare-toi',
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () {
                  _ticker?.cancel();
                  setState(() {
                    _phase = _Phase.ready;
                    _t0 = null;
                  });
                },
                child: const Text('Recommencer'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
