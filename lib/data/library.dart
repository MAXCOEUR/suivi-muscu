import 'models.dart';

/// Exercices au poids du corps prêts à l'emploi (street workout, extérieur).
const bodyweightLibrary = <Exercise>[
  Exercise(
    name: 'Tractions',
    muscle: 'Dos',
    loadType: LoadType.bodyweight,
    restSeconds: 120,
  ),
  Exercise(
    name: 'Tractions supination',
    muscle: 'Biceps',
    loadType: LoadType.bodyweight,
    restSeconds: 120,
  ),
  Exercise(
    name: 'Muscle-up',
    muscle: 'Dos',
    loadType: LoadType.bodyweight,
    restSeconds: 150,
  ),
  Exercise(
    name: 'Rowing australien',
    muscle: 'Dos',
    loadType: LoadType.bodyweight,
  ),
  Exercise(
    name: 'Dips',
    muscle: 'Triceps',
    loadType: LoadType.bodyweight,
    restSeconds: 120,
  ),
  Exercise(name: 'Pompes', muscle: 'Pectoraux', loadType: LoadType.bodyweight),
  Exercise(
    name: 'Pompes diamant',
    muscle: 'Triceps',
    loadType: LoadType.bodyweight,
  ),
  Exercise(
    name: 'Pompes déclinées',
    muscle: 'Pectoraux',
    loadType: LoadType.bodyweight,
  ),
  Exercise(
    name: 'Pompes pike',
    muscle: 'Épaules',
    loadType: LoadType.bodyweight,
  ),
  Exercise(
    name: 'Squats PDC',
    muscle: 'Jambes',
    loadType: LoadType.bodyweight,
    restSeconds: 60,
  ),
  Exercise(
    name: 'Fentes marchées',
    muscle: 'Jambes',
    loadType: LoadType.bodyweight,
    restSeconds: 60,
  ),
  Exercise(
    name: 'Pistol squat',
    muscle: 'Jambes',
    loadType: LoadType.bodyweight,
  ),
  Exercise(
    name: 'Squats sautés',
    muscle: 'Jambes',
    loadType: LoadType.bodyweight,
    restSeconds: 60,
  ),
  Exercise(
    name: 'Burpees',
    muscle: 'Autre',
    loadType: LoadType.bodyweight,
    restSeconds: 60,
  ),
  Exercise(
    name: 'Relevé de jambes suspendu',
    muscle: 'Abdos',
    loadType: LoadType.bodyweight,
    restSeconds: 60,
  ),
  Exercise(
    name: 'Gainage planche',
    muscle: 'Abdos',
    loadType: LoadType.bodyweight,
    restSeconds: 60,
    timed: true,
  ),
  Exercise(
    name: 'Gainage latéral',
    muscle: 'Abdos',
    loadType: LoadType.bodyweight,
    restSeconds: 45,
    timed: true,
  ),
  Exercise(
    name: 'Hollow hold',
    muscle: 'Abdos',
    loadType: LoadType.bodyweight,
    restSeconds: 60,
    timed: true,
  ),
  Exercise(
    name: 'L-sit',
    muscle: 'Abdos',
    loadType: LoadType.bodyweight,
    restSeconds: 90,
    timed: true,
  ),
  Exercise(
    name: 'Chaise contre le mur',
    muscle: 'Jambes',
    loadType: LoadType.bodyweight,
    restSeconds: 60,
    timed: true,
  ),
  Exercise(
    name: 'Suspension à la barre',
    muscle: 'Avant-bras',
    loadType: LoadType.bodyweight,
    restSeconds: 90,
    timed: true,
  ),
];

/// Séance type « Street workout » : (exercice, séries, reps ou secondes).
const streetWorkoutName = 'Street workout';
const streetWorkoutItems = <(String, int, int)>[
  ('Tractions', 4, 8),
  ('Dips', 4, 10),
  ('Pompes', 3, 15),
  ('Rowing australien', 3, 12),
  ('Squats PDC', 3, 20),
  ('Relevé de jambes suspendu', 3, 10),
  ('Gainage planche', 3, 45),
];
