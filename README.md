<img src="docs/icon.png" width="96" align="right" alt="">

# Suivi Muscu

Application Flutter (Android) **100 % locale** pour suivre ses séances de
musculation. Aucun compte, aucune connexion Internet (l'app ne demande même pas
la permission) : tout est dans une base SQLite sur le téléphone, avec
export / import pour sauvegarder.

## Fonctionnalités

- **Séances types** (« Dos biceps », « Pec triceps »…) avec leurs exercices,
  un objectif séries × reps et un ordre modifiable.
- **Séance en cours** : chaque exercice affiche *« Dernière fois : 37,5 kg ·
  10-10-10-10 »*, les séries sont **pré-remplies** avec les charges de la
  dernière fois ; boutons −/+ (pas réglable par exercice) et validation d'un
  tap ✓. La séance survit à la fermeture de l'app.
- **Suggestion de progression** : si toutes les séries ont atteint l'objectif
  la dernière fois, la charge est proposée à +2,5 kg (ou +1 rep au poids du
  corps).
- **Minuteur de repos** automatique après chaque série validée (durée par
  exercice, −15 / +15 s, passer), compte à rebours visible sur l'écran
  verrouillé (notification), vibration + alerte à la fin.
- **Records personnels** (charge max, 1RM estimé, reps max, meilleur volume)
  et 🏆 sur la série qui bat un record pendant la séance.
- **Bilan de fin de séance** : durée, séries, volume, comparaison avec la
  séance précédente du même type, records battus.
- **Historique** : calendrier du mois, liste des séances, modification,
  suppression, ajout d'une séance oubliée.
- **Progrès** : courbe par exercice (charge max, 1RM estimé, volume, reps
  max) et historique ; exercices archivables.
- **Poids du corps** : courbe et mesures ; pour les dips / tractions, la charge
  saisie est un lest (+) ou une assistance (−), et la progression propose
  +1 rep (ou −2,5 kg d'assistance).
- **Street workout** : bibliothèque d'exercices au poids du corps (tractions,
  dips, pompes, rowing australien, pistol squat, gainage…) et séance type
  « Street workout » prête à l'emploi.
- **Exercices chronométrés** (gainage, chaise, L-sit, suspension…) : la
  durée remplace les reps, chrono intégré par série (3 s pour se placer,
  signal à l'objectif), progression +5 s, export .FIT en durée.
- **Saisie rapide** : pavé numérique avec raccourcis et « Dernière fois »,
  report de la charge sur les séries suivantes, série en cours mise en
  avant, exercices terminés repliés, réordonnancement, annulation,
  bandeau de séance en cours, écran gardé allumé.
- **Accueil** : prochaine séance proposée (alternance des séances types),
  séances de la semaine, semaines d'affilée.
- **Données** : sauvegarde JSON complète (enregistrer dans un fichier ou
  partager vers Drive, e-mail…), import en mode « remplacer » ou « ajouter »,
  export CSV (une ligne par série) et **import d'une note Google Keep**
  (« Low row 35+2.5 x10 x4 », « Dips 0x 6-6-5-4 rep »…).
- **Garmin (.FIT)** : chaque séance s'exporte en activité « Musculation »
  (séries avec exercice Garmin, reps, charge, heure et durée, repos) à
  importer dans Garmin Connect sur le web (*Importer des données*) ; les
  séances types s'exportent en entraînement .FIT à copier dans
  `GARMIN/NewFiles` sur la montre. L'exercice Garmin est deviné depuis le nom
  (modifiable dans la fiche de l'exercice).
- Thème sombre par défaut (clair / auto au choix).

## Captures

| Accueil | Séance | Bilan | Progression |
|---|---|---|---|
| ![](tool/captures/1_accueil.png) | ![](tool/captures/2_seance.png) | ![](tool/captures/3_bilan.png) | ![](tool/captures/5_progression.png) |

| Street workout | Chrono gainage | Bibliothèque |
|---|---|---|
| ![](tool/captures/10_street_workout.png) | ![](tool/captures/11_chrono_gainage.png) | ![](tool/captures/12_bibliotheque.png) |

Régénérer : `flutter test tool/screenshots_test.dart --update-goldens`.

## Installation

Chaque push sur `main` lance GitHub Actions (analyse, tests, build) et publie
l'APK dans une **Release `build-N`**. Sur le téléphone : ouvrir la dernière
release, télécharger `suivi-muscu-N.apk` et l'installer.

### Signature

La CI signe l'APK avec la même clé que *Suivi Linky* si les secrets
`KEYSTORE_BASE64` et `KEYSTORE_PASSWORD` existent dans le dépôt
(Settings → Secrets and variables → Actions). Sans eux, l'APK est signé avec
une clé de debug différente à chaque build : il faudrait alors désinstaller
l'app (et perdre ses données, d'où l'export) avant chaque mise à jour.

## Développement

```
flutter pub get
flutter analyze
flutter test
```

Code : `lib/data` (modèles, SQLite, sauvegarde), `lib/logic` (statistiques,
suggestions, lecture des notes Keep), `lib/screens`, `lib/services`
(réglages, minuteur de repos).
