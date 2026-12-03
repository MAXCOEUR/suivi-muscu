import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../logic/stats.dart';
import '../scope.dart';
import '../screens/workout_screen.dart';
import '../theme.dart';

/// Bandeau « Séance en cours » affiché au-dessus de la barre de navigation
/// sur tous les onglets, avec le repos restant. Un tap reprend la séance.
class ActiveWorkoutBanner extends StatefulWidget {
  const ActiveWorkoutBanner({super.key});

  @override
  State<ActiveWorkoutBanner> createState() => _ActiveWorkoutBannerState();
}

class _ActiveWorkoutBannerState extends State<ActiveWorkoutBanner> {
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final w = state.active;
    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
      child: w == null
          ? const SizedBox(width: double.infinity)
          : Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const WorkoutScreen()),
                ),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                  decoration: const BoxDecoration(gradient: Brand.heroGradient),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.fitness_center,
                        color: Colors.white,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${w.name} · ${fmtDuration(w.duration)} · ${workoutDoneSets(w)} séries',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      ListenableBuilder(
                        listenable: state.restTimer,
                        builder: (_, _) => state.restTimer.running
                            ? Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black26,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  'Repos ${fmtClock(state.restTimer.remainingSeconds)}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              )
                            : const SizedBox(),
                      ),
                      const Icon(Icons.chevron_right, color: Colors.white),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
