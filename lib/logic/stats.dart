import '../data/models.dart';

/// 1RM estimé (formule d'Epley). Pour 1 rep, c'est la charge elle-même.
double estimate1RM(double weight, int reps) {
  if (reps <= 0) return 0;
  if (reps == 1) return weight;
  return weight * (1 + reps / 30);
}

/// Charge « effective » d'une série : pour le poids du corps, on ajoute le
/// poids de l'utilisateur au lest (ou on retire l'assistance).
double effectiveWeight(Exercise ex, SetEntry s, double? bodyWeight) =>
    ex.isBodyweight ? (bodyWeight ?? 0) + s.weight : s.weight;

/// Dernière fois qu'un exercice a été fait dans une séance terminée
/// (en excluant éventuellement la séance [excludeWorkoutId]).
class LastPerformance {
  final Workout workout;
  final WorkoutExercise entry;
  const LastPerformance(this.workout, this.entry);
}

/// [workouts] doivent être triées de la plus récente à la plus ancienne.
LastPerformance? lastPerformance(
  List<Workout> workouts,
  int exerciseId, {
  int? excludeWorkoutId,
  DateTime? before,
}) {
  for (final w in workouts) {
    if (w.inProgress || w.id == excludeWorkoutId) continue;
    if (before != null && !w.start.isBefore(before)) continue;
    for (final we in w.exercises) {
      if (we.exerciseId == exerciseId && we.doneSets.isNotEmpty) {
        return LastPerformance(w, we);
      }
    }
  }
  return null;
}

/// Proposition de charge pour la prochaine fois (surcharge progressive).
class Suggestion {
  final double weight;
  final int reps;

  /// Vrai si l'app propose d'augmenter (charge ou reps) par rapport à la
  /// dernière fois.
  final bool progress;
  final String? reason;

  const Suggestion({
    required this.weight,
    required this.reps,
    this.progress = false,
    this.reason,
  });
}

/// Si toutes les séries de la dernière fois ont atteint l'objectif de reps,
/// on propose +[Exercise.increment] kg (ou +1 rep au poids du corps sans
/// lest). Sinon on garde la même charge.
Suggestion? suggestNext(Exercise ex, WorkoutExercise last, {int? targetReps}) {
  final sets = last.doneSets;
  if (sets.isEmpty) return null;
  final target = (targetReps != null && targetReps > 0)
      ? targetReps
      : (last.targetReps > 0 ? last.targetReps : sets.first.reps);
  // Charge de travail = charge la plus fréquente parmi les séries (la plus
  // lourde en cas d'égalité).
  final counts = <double, int>{};
  for (final s in sets) {
    counts[s.weight] = (counts[s.weight] ?? 0) + 1;
  }
  final work = counts.entries
      .reduce(
        (a, b) =>
            b.value > a.value || (b.value == a.value && b.key > a.key) ? b : a,
      )
      .key;
  final allHit = sets.every((s) => s.reps >= target) && sets.length >= 2;
  if (!allHit) {
    return Suggestion(weight: work, reps: target);
  }
  if (ex.timed) {
    final step = target >= 60 ? 10 : 5;
    return Suggestion(
      weight: work,
      reps: target + step,
      progress: true,
      reason: 'Objectif atteint : tu peux viser +$step s',
    );
  }
  if (ex.isBodyweight && work == 0) {
    return Suggestion(
      weight: 0,
      reps: target + 1,
      progress: true,
      reason: 'Objectif atteint : tu peux viser +1 rep',
    );
  }
  final inc = ex.increment > 0 ? ex.increment : 2.5;
  return Suggestion(
    weight: work + inc,
    reps: target,
    progress: true,
    reason:
        'Objectif atteint la dernière fois : tu peux tenter +${_fmt(inc)} kg',
  );
}

String _fmt(double v) => v == v.roundToDouble()
    ? v.toInt().toString()
    : v.toString().replaceAll('.', ',');

/// Séries pré-remplies pour un exercice d'une nouvelle séance.
List<SetEntry> prefillSets({
  required Exercise ex,
  required int targetSets,
  required int targetReps,
  LastPerformance? last,
  bool applySuggestion = true,
}) {
  final n = targetSets > 0 ? targetSets : (last?.entry.doneSets.length ?? 3);
  if (last == null) {
    return List.generate(n, (_) => SetEntry(weight: 0, reps: targetReps));
  }
  final prev = last.entry.doneSets;
  final sug = applySuggestion
      ? suggestNext(ex, last.entry, targetReps: targetReps)
      : null;
  if (sug != null && sug.progress) {
    return List.generate(
      n,
      (_) => SetEntry(weight: sug.weight, reps: sug.reps),
    );
  }
  return List.generate(n, (i) {
    final p = prev[i < prev.length ? i : prev.length - 1];
    return SetEntry(weight: p.weight, reps: p.reps);
  });
}

/// Résumé lisible d'une liste de séries : « 37,5 kg · 10-10-10-10 ».
String summarizeSets(Exercise ex, List<SetEntry> sets) {
  if (sets.isEmpty) return '—';
  final weights = sets.map((s) => s.weight).toSet();
  final reps = sets.map((s) => s.reps).join('-') + (ex.timed ? ' s' : '');
  String w(double v) {
    if (ex.isBodyweight) {
      if (v == 0) return 'PDC';
      return v > 0 ? 'PDC +${_fmt(v)} kg' : 'PDC −${_fmt(-v)} kg';
    }
    return '${_fmt(v)} kg';
  }

  if (weights.length == 1) {
    if (ex.timed && weights.first == 0) return reps;
    return '${w(weights.first)} · $reps';
  }
  final unit = ex.timed ? ' s' : '';
  return sets.map((s) => '${w(s.weight)}×${s.reps}$unit').join(', ');
}

/// Records personnels pour un exercice.
class Records {
  final double? maxWeight;
  final int? maxWeightReps;
  final double? best1RM;
  final int? maxReps;
  final double? bestVolume;
  final DateTime? maxWeightDate;
  final DateTime? best1RMDate;
  final DateTime? maxRepsDate;
  final DateTime? bestVolumeDate;
  final int sessions;

  const Records({
    this.maxWeight,
    this.maxWeightReps,
    this.best1RM,
    this.maxReps,
    this.bestVolume,
    this.maxWeightDate,
    this.best1RMDate,
    this.maxRepsDate,
    this.bestVolumeDate,
    this.sessions = 0,
  });

  bool get isEmpty => sessions == 0;
}

Records computeRecords(
  Exercise ex,
  List<Workout> workouts, {
  int? excludeWorkoutId,
  DateTime? before,
  double? bodyWeight,
}) {
  double? maxW, best1, bestVol;
  int? maxWReps, maxReps;
  DateTime? dW, d1, dR, dV;
  var sessions = 0;
  for (final w in workouts) {
    if (w.inProgress || w.id == excludeWorkoutId) continue;
    if (before != null && !w.start.isBefore(before)) continue;
    for (final we in w.exercises) {
      if (we.exerciseId != ex.id) continue;
      final sets = we.doneSets;
      if (sets.isEmpty) continue;
      sessions++;
      var vol = 0.0;
      for (final s in sets) {
        final eff = effectiveWeight(ex, s, bodyWeight);
        if (!ex.timed) vol += eff * s.reps;
        if (maxW == null ||
            s.weight > maxW ||
            (s.weight == maxW && s.reps > (maxWReps ?? 0))) {
          maxW = s.weight;
          maxWReps = s.reps;
          dW = w.start;
        }
        final e1 = ex.timed ? 0.0 : estimate1RM(eff, s.reps);
        if (best1 == null || e1 > best1) {
          best1 = e1;
          d1 = w.start;
        }
        if (maxReps == null || s.reps > maxReps) {
          maxReps = s.reps;
          dR = w.start;
        }
      }
      if (bestVol == null || vol > bestVol) {
        bestVol = vol;
        dV = w.start;
      }
    }
  }
  return Records(
    maxWeight: maxW,
    maxWeightReps: maxWReps,
    best1RM: best1,
    maxReps: maxReps,
    bestVolume: bestVol,
    maxWeightDate: dW,
    best1RMDate: d1,
    maxRepsDate: dR,
    bestVolumeDate: dV,
    sessions: sessions,
  );
}

/// Vrai si cette série bat un record (charge max, 1RM estimé, ou reps pour le
/// poids du corps sans lest) par rapport aux séances précédentes.
bool isRecordSet(
  Exercise ex,
  SetEntry s,
  Records before, {
  double? bodyWeight,
}) {
  if (!s.done || s.warmup || s.reps <= 0 || before.isEmpty) return false;
  if (ex.timed) {
    return s.weight >= (before.maxWeight ?? 0) &&
        s.reps > (before.maxReps ?? 0);
  }
  if (ex.isBodyweight && s.weight <= 0) {
    return s.weight == 0 && s.reps > (before.maxReps ?? 0);
  }
  final eff = effectiveWeight(ex, s, bodyWeight);
  return s.weight > (before.maxWeight ?? double.infinity) ||
      estimate1RM(eff, s.reps) > (before.best1RM ?? double.infinity) + 0.01;
}

/// Un point de la courbe de progression d'un exercice (une séance).
class ProgressPoint {
  final DateTime date;
  final double topWeight;
  final double best1RM;
  final double volume;
  final int totalReps;
  final int bestReps;
  const ProgressPoint({
    required this.date,
    required this.topWeight,
    required this.best1RM,
    required this.volume,
    required this.totalReps,
    required this.bestReps,
  });
}

/// Points dans l'ordre chronologique.
List<ProgressPoint> progressSeries(
  Exercise ex,
  List<Workout> workouts, {
  double? bodyWeight,
}) {
  final pts = <ProgressPoint>[];
  for (final w in workouts) {
    if (w.inProgress) continue;
    for (final we in w.exercises) {
      if (we.exerciseId != ex.id) continue;
      final sets = we.doneSets;
      if (sets.isEmpty) continue;
      var top = sets.first.weight, best = 0.0, vol = 0.0;
      var reps = 0, bestReps = 0;
      for (final s in sets) {
        final eff = effectiveWeight(ex, s, bodyWeight);
        if (s.weight > top) top = s.weight;
        if (!ex.timed) {
          final e1 = estimate1RM(eff, s.reps);
          if (e1 > best) best = e1;
          vol += eff * s.reps;
        }
        reps += s.reps;
        if (s.reps > bestReps) bestReps = s.reps;
      }
      pts.add(
        ProgressPoint(
          date: w.start,
          topWeight: top,
          best1RM: best,
          volume: vol,
          totalReps: reps,
          bestReps: bestReps,
        ),
      );
    }
  }
  pts.sort((a, b) => a.date.compareTo(b.date));
  return pts;
}

/// Volume total (kg × reps) d'une séance, poids du corps compris.
double workoutVolume(
  Workout w,
  Map<int, Exercise> exercises, {
  double? bodyWeight,
}) {
  var v = 0.0;
  for (final we in w.exercises) {
    final ex = exercises[we.exerciseId];
    if (ex == null) continue;
    if (ex.timed) continue;
    for (final s in we.doneSets) {
      v += effectiveWeight(ex, s, bodyWeight) * s.reps;
    }
  }
  return v;
}

int workoutDoneSets(Workout w) =>
    w.exercises.fold(0, (n, we) => n + we.doneSets.length);

/// Lundi 0 h de la semaine de [d].
DateTime weekStart(DateTime d) {
  final day = DateTime(d.year, d.month, d.day);
  return day.subtract(Duration(days: day.weekday - 1));
}

/// Nombre de semaines consécutives (jusqu'à la semaine en cours ou la
/// précédente) avec au moins une séance.
int weekStreak(List<Workout> workouts, DateTime now) {
  final weeks = <DateTime>{
    for (final w in workouts)
      if (!w.inProgress) weekStart(w.start),
  };
  var cur = weekStart(now);
  if (!weeks.contains(cur)) cur = cur.subtract(const Duration(days: 7));
  var n = 0;
  while (weeks.contains(cur)) {
    n++;
    cur = DateTime(cur.year, cur.month, cur.day - 7);
  }
  return n;
}

int workoutsThisWeek(List<Workout> workouts, DateTime now) {
  final start = weekStart(now);
  return workouts
      .where((w) => !w.inProgress && !w.start.isBefore(start))
      .length;
}

/// Prochaine séance type proposée : celle qui suit (dans l'ordre des séances
/// types) la dernière faite.
WorkoutTemplate? nextTemplate(
  List<WorkoutTemplate> templates,
  List<Workout> workouts,
) {
  if (templates.isEmpty) return null;
  final sorted = [...templates]
    ..sort((a, b) => a.position.compareTo(b.position));
  for (final w in workouts) {
    if (w.inProgress || w.templateId == null) continue;
    final i = sorted.indexWhere((t) => t.id == w.templateId);
    if (i >= 0) return sorted[(i + 1) % sorted.length];
  }
  return sorted.first;
}

/// Poids du corps le plus récent connu à la date [at] (ou le plus ancien
/// enregistré si aucun avant).
double? bodyWeightAt(List<BodyWeight> list, DateTime at) {
  if (list.isEmpty) return null;
  BodyWeight? best;
  for (final b in list) {
    if (!b.date.isAfter(at)) best = b;
  }
  return (best ?? list.first).kg;
}
