import 'package:intl/intl.dart';

import 'data/models.dart';

/// 37.5 → « 37,5 », 40.0 → « 40 ».
String fmtNum(double v, {int maxDecimals = 2}) {
  final f = NumberFormat.decimalPatternDigits(
    locale: 'fr_FR',
    decimalDigits: maxDecimals,
  );
  var s = f.format(v);
  if (s.contains(',')) {
    s = s.replaceFirst(RegExp(r',?0+$'), '');
  }
  return s;
}

String fmtKg(double v) => '${fmtNum(v)} kg';

/// Charge affichée selon le type d'exercice (« PDC +5 kg » pour les dips).
String fmtLoad(Exercise ex, double w) {
  if (!ex.isBodyweight) return fmtKg(w);
  if (w == 0) return 'PDC';
  return w > 0 ? 'PDC +${fmtKg(w)}' : 'PDC −${fmtKg(-w)}';
}

/// Reps d'une série, ou durée pour un exercice chronométré (« 45 s »).
String fmtReps(Exercise ex, int reps) =>
    ex.timed ? fmtRest(reps) : '$reps rep${reps > 1 ? 's' : ''}';

/// « PDC +5 kg × 8 », « 40 kg × 10 », « 45 s », « PDC +5 kg · 45 s ».
String fmtSet(Exercise ex, SetEntry s) {
  if (!ex.timed) return '${fmtLoad(ex, s.weight)} × ${s.reps}';
  if (ex.isBodyweight && s.weight == 0) return fmtRest(s.reps);
  return '${fmtLoad(ex, s.weight)} · ${fmtRest(s.reps)}';
}

String fmtVolume(double v) {
  if (v >= 10000) return '${fmtNum(v / 1000, maxDecimals: 1)} t';
  return '${fmtNum(v, maxDecimals: 0)} kg';
}

String fmtDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes % 60;
  if (h > 0) return '$h h ${m.toString().padLeft(2, '0')}';
  return '$m min';
}

String fmtClock(int seconds) {
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

String fmtRest(int seconds) {
  if (seconds < 60) return '$seconds s';
  final m = seconds ~/ 60, s = seconds % 60;
  return s == 0 ? '$m min' : '$m min ${s.toString().padLeft(2, '0')}';
}

String fmtDay(DateTime d) => _cap(DateFormat('EEEE d MMMM', 'fr_FR').format(d));
String fmtDayShort(DateTime d) => DateFormat('d MMM', 'fr_FR').format(d);
String fmtDayYear(DateTime d) => DateFormat('d MMM yyyy', 'fr_FR').format(d);
String fmtMonth(DateTime d) => _cap(DateFormat('MMMM yyyy', 'fr_FR').format(d));
String fmtTime(DateTime d) => DateFormat('HH:mm', 'fr_FR').format(d);

/// « aujourd'hui », « hier », « il y a 3 jours », sinon la date.
String fmtAgo(DateTime d, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final days = DateTime(
    n.year,
    n.month,
    n.day,
  ).difference(DateTime(d.year, d.month, d.day)).inDays;
  if (days == 0) return "aujourd'hui";
  if (days == 1) return 'hier';
  if (days < 7) return 'il y a $days jours';
  if (days < 14) return 'il y a 1 semaine';
  if (days < 60) return 'il y a ${days ~/ 7} semaines';
  return 'le ${fmtDayYear(d)}';
}

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// Lit un nombre saisi (« 37,5 » ou « 37.5 »).
double? parseNum(String s) =>
    double.tryParse(s.trim().replaceAll(',', '.').replaceAll(' ', ''));
