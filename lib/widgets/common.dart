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
            Text(value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(label,
                maxLines: 2,
                style: t.textTheme.bodySmall
                    ?.copyWith(color: t.colorScheme.onSurfaceVariant)),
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
    final size = dense ? 34.0 : 40.0;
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
        btn(Icons.add, onPlus),
      ],
    );
  }
}

/// Boîte de dialogue de saisie d'un nombre. Renvoie null si annulé.
Future<double?> askNumber(
  BuildContext context, {
  required String title,
  double? initial,
  String? suffix,
  bool decimal = true,
  bool allowNegative = false,
  String? helper,
}) async {
  final ctrl = TextEditingController(
      text: initial == null ? '' : fmtNum(initial).replaceAll(' ', ''));
  ctrl.selection = TextSelection(baseOffset: 0, extentOffset: ctrl.text.length);
  return showDialog<double>(
    context: context,
    builder: (ctx) {
      void submit() {
        final v = parseNum(ctrl.text);
        if (v == null) return;
        if (!allowNegative && v < 0) return;
        Navigator.pop(ctx, decimal ? v : v.roundToDouble());
      }

      return AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.numberWithOptions(
              decimal: decimal, signed: allowNegative),
          decoration: InputDecoration(suffixText: suffix, helperText: helper),
          onSubmitted: (_) => submit(),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          FilledButton(onPressed: submit, child: const Text('OK')),
        ],
      );
    },
  );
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
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('OK')),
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
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: Theme.of(ctx).colorScheme.error,
                  foregroundColor: Theme.of(ctx).colorScheme.onError)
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
                    return Text(fmtNum(v, maxDecimals: 1),
                        style: t.textTheme.labelSmall);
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
                      TextStyle(color: t.colorScheme.onInverseSurface, fontWeight: FontWeight.w600),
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
                    colors: [c.withValues(alpha: 0.30), c.withValues(alpha: 0.0)],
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
