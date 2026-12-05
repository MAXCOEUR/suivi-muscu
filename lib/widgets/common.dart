import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../format.dart';

class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text.toUpperCase(),
              style: t.textTheme.labelMedium?.copyWith(
                color: t.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.1,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class StatTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color? color;
  const StatTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = color ?? t.colorScheme.primary;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: c),
            const SizedBox(height: 8),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 2,
              style: t.textTheme.bodySmall?.copyWith(
                color: t.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Valeur avec boutons − et + ; un appui sur la valeur ouvre la saisie.
class NumberStepper extends StatelessWidget {
  final String display;
  final VoidCallback onMinus;
  final VoidCallback onPlus;
  final VoidCallback onTap;
  final bool dense;
  final bool highlighted;

  const NumberStepper({
    super.key,
    required this.display,
    required this.onMinus,
    required this.onPlus,
    required this.onTap,
    this.dense = false,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final size = dense ? 42.0 : 48.0;
    Widget btn(IconData icon, VoidCallback f) => SizedBox(
      width: size,
      height: size,
      child: IconButton(
        padding: EdgeInsets.zero,
        iconSize: 18,
        style: IconButton.styleFrom(
          backgroundColor: t.colorScheme.surfaceContainerHighest,
        ),
        onPressed: () {
          HapticFeedback.selectionClick();
          f();
        },
        icon: Icon(icon),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        btn(Icons.remove, onMinus),
        const SizedBox(width: 2),
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            constraints: BoxConstraints(minWidth: dense ? 44 : 56),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            alignment: Alignment.center,
            child: Text(
              display,
              style: t.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: highlighted ? t.colorScheme.primary : null,
              ),
            ),
          ),
        ),
        const SizedBox(width: 2),
        btn(Icons.add, onPlus),
      ],
    );
  }
}

/// Saisie d'un nombre avec un pavé numérique en feuille du bas : gros
/// chiffres et raccourcis (−2,5 / +2,5 / +5…). Renvoie null si annulé.
Future<double?> askNumber(
  BuildContext context, {
  required String title,
  double? initial,
  String? suffix,
  bool decimal = true,
  bool allowNegative = false,
  String? helper,
  List<double>? steps,
  double? previous,
  String previousLabel = 'Dernière fois',
}) {
  return showModalBottomSheet<double>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => NumberPad(
      title: title,
      initial: initial,
      suffix: suffix,
      decimal: decimal,
      allowNegative: allowNegative,
      helper: helper,
      steps:
          steps ?? (decimal ? const [-2.5, 2.5, 5, 10] : const [-1, 1, 2, 5]),
      previous: previous,
      previousLabel: previousLabel,
    ),
  );
}

class NumberPad extends StatefulWidget {
  final String title;
  final double? initial;
  final String? suffix;
  final bool decimal;
  final bool allowNegative;
  final String? helper;
  final List<double> steps;
  final double? previous;
  final String previousLabel;

  const NumberPad({
    super.key,
    required this.title,
    this.initial,
    this.suffix,
    this.decimal = true,
    this.allowNegative = false,
    this.helper,
    this.steps = const [],
    this.previous,
    this.previousLabel = 'Dernière fois',
  });

  @override
  State<NumberPad> createState() => _NumberPadState();
}

class _NumberPadState extends State<NumberPad> {
  late String _text = widget.initial == null ? '' : _str(widget.initial!);

  /// Vrai tant que l'utilisateur n'a rien tapé : le premier chiffre remplace
  /// la valeur affichée.
  bool _fresh = true;

  String _str(double v) =>
      fmtNum(v).replaceAll(' ', '').replaceAll('\u202f', '');

  double? get _value => parseNum(_text);

  void _key(String k) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_fresh) {
        _text = '';
        _fresh = false;
      }
      switch (k) {
        case '⌫':
          if (_text.isNotEmpty) _text = _text.substring(0, _text.length - 1);
        case ',':
          if (!_text.contains(',')) _text = _text.isEmpty ? '0,' : '$_text,';
        case '±':
          _text = _text.startsWith('-') ? _text.substring(1) : '-$_text';
        default:
          if (_text.replaceAll(RegExp(r'[^0-9]'), '').length < 5) _text += k;
      }
    });
  }

  void _add(double d) {
    HapticFeedback.selectionClick();
    var v = (_value ?? 0) + d;
    if (!widget.allowNegative && v < 0) v = 0;
    v = (v * 100).round() / 100;
    setState(() {
      _text = _str(v);
      _fresh = true;
    });
  }

  void _submit([double? v]) {
    final value = v ?? _value;
    if (value == null) return;
    if (!widget.allowNegative && value < 0) return;
    Navigator.pop(context, widget.decimal ? value : value.roundToDouble());
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final keys = [
      '1', '2', '3', //
      '4', '5', '6',
      '7', '8', '9',
      widget.decimal ? ',' : (widget.allowNegative ? '±' : ''), '0', '⌫',
    ];
    Widget key(String k) => k.isEmpty
        ? const SizedBox()
        : Material(
            color: t.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _key(k),
              onLongPress: k == '⌫' ? () => setState(() => _text = '') : null,
              child: Center(
                child: k == '⌫'
                    ? const Icon(Icons.backspace_outlined)
                    : Text(
                        k,
                        style: t.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
          );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title, style: t.textTheme.titleMedium),
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 120),
                    style: t.textTheme.displayMedium!.copyWith(
                      fontWeight: FontWeight.w900,
                      color: _fresh
                          ? t.colorScheme.onSurfaceVariant
                          : t.colorScheme.primary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                    child: Text(_text.isEmpty ? '0' : _text),
                  ),
                ),
                if (widget.suffix != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(widget.suffix!, style: t.textTheme.titleLarge),
                  ),
              ],
            ),
            if (widget.helper != null)
              Text(widget.helper!, style: t.textTheme.bodySmall),
            const SizedBox(height: 10),
            Row(
              children: [
                for (final d in widget.steps)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () => _add(d),
                        child: Text('${d > 0 ? '+' : '−'}${fmtNum(d.abs())}'),
                      ),
                    ),
                  ),
              ],
            ),
            if (widget.previous != null) ...[
              const SizedBox(height: 6),
              TextButton.icon(
                onPressed: () => _submit(widget.previous),
                icon: const Icon(Icons.history, size: 18),
                label: Text(
                  '${widget.previousLabel} : ${fmtNum(widget.previous!)}'
                  '${widget.suffix == null ? '' : ' ${widget.suffix}'}',
                ),
              ),
            ],
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 2.1,
              children: [for (final k in keys) key(k)],
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: _value == null ? null : _submit,
              child: const Text('Valider'),
            ),
          ],
        ),
      ),
    );
  }
}

Future<String?> askText(
  BuildContext context, {
  required String title,
  String initial = '',
  String? hint,
  int maxLines = 1,
}) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        maxLines: maxLines,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: hint),
        onSubmitted: maxLines == 1 ? (v) => Navigator.pop(ctx, v.trim()) : null,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  String? message,
  String ok = 'Confirmer',
  bool destructive = false,
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: Theme.of(ctx).colorScheme.error,
                  foregroundColor: Theme.of(ctx).colorScheme.onError,
                )
              : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(ok),
        ),
      ],
    ),
  );
  return r ?? false;
}

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

/// Courbe simple (une valeur par date).
class DateLineChart extends StatelessWidget {
  final List<(DateTime, double)> points;
  final String Function(double) format;
  final double height;

  const DateLineChart({
    super.key,
    required this.points,
    required this.format,
    this.height = 220,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme.primary;
    if (points.length < 2) {
      return SizedBox(
        height: height * 0.5,
        child: Center(
          child: Text(
            points.isEmpty
                ? 'Pas encore de données'
                : 'La courbe apparaîtra après 2 séances',
            style: TextStyle(color: t.colorScheme.onSurfaceVariant),
          ),
        ),
      );
    }
    final t0 = points.first.$1;
    double x(DateTime d) => d.difference(t0).inHours / 24;
    final spots = [for (final p in points) FlSpot(x(p.$1), p.$2)];
    var minY = points.map((p) => p.$2).reduce((a, b) => a < b ? a : b);
    var maxY = points.map((p) => p.$2).reduce((a, b) => a > b ? a : b);
    if (maxY == minY) {
      maxY += 1;
      minY -= 1;
    }
    final pad = (maxY - minY) * 0.15;
    final maxX = spots.last.x <= 0 ? 1.0 : spots.last.x;
    return SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.only(right: 12, top: 12),
        child: LineChart(
          LineChartData(
            minX: 0,
            maxX: maxX,
            minY: minY - pad,
            maxY: maxY + pad,
            gridData: FlGridData(
              drawVerticalLine: false,
              getDrawingHorizontalLine: (_) => FlLine(
                color: t.colorScheme.outlineVariant.withValues(alpha: 0.4),
                strokeWidth: 1,
              ),
            ),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(),
              rightTitles: const AxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 44,
                  getTitlesWidget: (v, meta) {
                    if (v == meta.max || v == meta.min) return const SizedBox();
                    return Text(
                      fmtNum(v, maxDecimals: 1),
                      style: t.textTheme.labelSmall,
                    );
                  },
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 26,
                  interval: maxX / 3 <= 0 ? 1 : maxX / 3,
                  getTitlesWidget: (v, meta) => Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      fmtDayShort(t0.add(Duration(hours: (v * 24).round()))),
                      style: t.textTheme.labelSmall,
                    ),
                  ),
                ),
              ),
            ),
            lineTouchData: LineTouchData(
              touchTooltipData: LineTouchTooltipData(
                getTooltipColor: (_) => t.colorScheme.inverseSurface,
                getTooltipItems: (spots) => [
                  for (final s in spots)
                    LineTooltipItem(
                      '${format(s.y)}\n${fmtDayShort(t0.add(Duration(hours: (s.x * 24).round())))}',
                      TextStyle(
                        color: t.colorScheme.onInverseSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
            lineBarsData: [
              LineChartBarData(
                spots: spots,
                color: c,
                barWidth: 3,
                isCurved: true,
                curveSmoothness: 0.2,
                preventCurveOverShooting: true,
                dotData: FlDotData(
                  getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                    radius: 3.5,
                    color: c,
                    strokeWidth: 2,
                    strokeColor: t.colorScheme.surface,
                  ),
                ),
                belowBarData: BarAreaData(
                  show: true,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      c.withValues(alpha: 0.30),
                      c.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Petite pluie de confettis jouée une fois à l'ouverture (bilan de séance).
class Celebration extends StatefulWidget {
  final Widget child;
  final bool active;

  /// Plus de confettis (record battu).
  final bool intense;
  const Celebration({
    super.key,
    required this.child,
    this.active = true,
    this.intense = false,
  });

  @override
  State<Celebration> createState() => _CelebrationState();
}

class _CelebrationState extends State<Celebration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );
  late final List<_Confetto> _bits;

  @override
  void initState() {
    super.initState();
    final rnd = math.Random(7);
    _bits = List.generate(widget.intense ? 90 : 40, (_) => _Confetto(rnd));
    if (widget.active) {
      _c.forward();
      if (widget.intense) HapticFeedback.heavyImpact();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) return widget.child;
    return Stack(
      children: [
        widget.child,
        IgnorePointer(
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, _) => _c.isCompleted
                ? const SizedBox()
                : CustomPaint(
                    size: Size.infinite,
                    painter: _ConfettiPainter(_bits, _c.value),
                  ),
          ),
        ),
      ],
    );
  }
}

class _Confetto {
  final double x, speed, drift, size, spin, delay;
  final Color color;
  _Confetto(math.Random r)
    : x = r.nextDouble(),
      speed = 0.6 + r.nextDouble() * 0.6,
      drift = (r.nextDouble() - 0.5) * 0.25,
      size = 5 + r.nextDouble() * 6,
      spin = r.nextDouble() * 12,
      delay = r.nextDouble() * 0.25,
      color = const [
        Color(0xFFFF7A1A),
        Color(0xFFE8452C),
        Color(0xFFFACC15),
        Color(0xFF22C55E),
        Colors.white,
      ][r.nextInt(5)];
}

class _ConfettiPainter extends CustomPainter {
  final List<_Confetto> bits;
  final double t;
  _ConfettiPainter(this.bits, this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint();
    for (final b in bits) {
      final k = ((t - b.delay) / (1 - b.delay)).clamp(0.0, 1.0);
      if (k <= 0) continue;
      final y = -20 + k * b.speed * size.height * 1.1;
      final x = (b.x + b.drift * k) * size.width;
      p.color = b.color.withValues(alpha: (1 - k * k).clamp(0.0, 1.0));
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(b.spin * k);
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset.zero,
          width: b.size,
          height: b.size * 0.5,
        ),
        p,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}

/// Hauteur de la zone système en bas (barre de navigation ou geste), à
/// ajouter au bas des listes pour que le dernier élément reste accessible.
/// Vaut 0 quand le Scaffold a déjà une barre du bas qui la gère.
double bottomInset(BuildContext context) =>
    MediaQuery.paddingOf(context).bottom;
