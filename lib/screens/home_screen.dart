import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/library.dart';
import '../data/models.dart';
import '../fit/garmin_export.dart';
import '../format.dart';
import '../logic/stats.dart';
import '../scope.dart';
import '../services/export_file.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'keep_import_screen.dart';
import 'summary_screen.dart';
import 'template_screen.dart';
import 'workout_screen.dart';

class HomeScreen extends StatelessWidget {
  final ValueChanged<int> onOpenTab;
  const HomeScreen({super.key, required this.onOpenTab});

  static Future<void> start(
    BuildContext context, {
    WorkoutTemplate? template,
  }) async {
    final state = AppScope.read(context);
    if (state.active != null) {
      if (template != null && state.active!.templateId != template.id) {
        toast(context, 'Une séance est déjà en cours : termine-la d’abord');
      }
    } else {
      await state.startWorkout(template: template);
    }
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const WorkoutScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = Theme.of(context);
    final now = DateTime.now();
    final next = state.suggestedTemplate;
    final empty = state.templates.isEmpty && state.workouts.isEmpty;
    final lastWorkout = state.workouts.firstOrNull;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 32 + bottomInset(context)),
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.asset('assets/icon.png', width: 36, height: 36),
                ),
                const SizedBox(width: 10),
                Text(
                  'Suivi Muscu',
                  style: t.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (state.active != null)
              _ActiveCard(workout: state.active!)
            else if (empty)
              const _WelcomeCard()
            else
              _NextCard(template: next, state: state),
            if (!empty) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: StatTile(
                      label: 'cette semaine',
                      value: '${workoutsThisWeek(state.workouts, now)}',
                      icon: Icons.event_available,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: StatTile(
                      label: 'semaines d’affilée',
                      value: '${weekStreak(state.workouts, now)}',
                      icon: Icons.local_fire_department,
                      color: Brand.red,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: StatTile(
                      label: 'séances au total',
                      value: '${state.workouts.length}',
                      icon: Icons.fitness_center,
                    ),
                  ),
                ],
              ),
            ],
            SectionTitle(
              'Mes séances types',
              trailing: TextButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const TemplateScreen()),
                ),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Nouvelle'),
              ),
            ),
            if (state.templates.isEmpty)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.playlist_add),
                  title: const Text('Crée ta première séance type'),
                  subtitle: const Text('Ex. « Dos biceps » avec ses exercices'),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const TemplateScreen()),
                  ),
                ),
              ),
            for (final (i, tpl) in state.templates.indexed)
              _TemplateTile(
                template: tpl,
                index: i,
                state: state,
                suggested: tpl.id == next?.id && state.active == null,
              ),
            if (!state.templates.any((t) => t.name == streetWorkoutName))
              Card(
                child: ListTile(
                  leading: const Icon(Icons.park_outlined),
                  title: const Text('Ajouter « Street workout »'),
                  subtitle: const Text(
                    'Tractions, dips, pompes, gainage… au poids du corps',
                  ),
                  trailing: const Icon(Icons.add_circle_outline),
                  onTap: () async {
                    await AppScope.read(context).addStreetWorkout();
                    if (context.mounted) {
                      toast(context, 'Séance « Street workout » ajoutée');
                    }
                  },
                ),
              ),
            const SizedBox(height: 4),
            OutlinedButton.icon(
              onPressed: () => start(context),
              icon: const Icon(Icons.bolt),
              label: const Text('Séance libre'),
            ),
            if (lastWorkout != null) ...[
              SectionTitle(
                'Dernière séance',
                trailing: TextButton(
                  onPressed: () => onOpenTab(1),
                  child: const Text('Historique'),
                ),
              ),
              Card(
                child: ListTile(
                  title: Text(
                    lastWorkout.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    '${_cap(fmtAgo(lastWorkout.start))} · ${fmtDuration(lastWorkout.duration)} · ${workoutDoneSets(lastWorkout)} séries',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => SummaryScreen(workoutId: lastWorkout.id!),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

class _ActiveCard extends StatelessWidget {
  final Workout workout;
  const _ActiveCard({required this.workout});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final done = workoutDoneSets(workout);
    return _Hero(
      heroTag: 'workout-title',
      overline: 'SÉANCE EN COURS',
      title: workout.name,
      subtitle:
          'Depuis ${fmtDuration(workout.duration)} · $done série${done > 1 ? 's' : ''} validée${done > 1 ? 's' : ''}',
      button: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: Brand.red,
        ),
        onPressed: () => HomeScreen.start(context),
        icon: const Icon(Icons.play_arrow),
        label: Text(
          'Reprendre',
          style: t.textTheme.titleMedium?.copyWith(
            color: Brand.red,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class _NextCard extends StatelessWidget {
  final WorkoutTemplate? template;
  final AppState state;
  const _NextCard({required this.template, required this.state});

  @override
  Widget build(BuildContext context) {
    final tpl = template;
    final last = tpl == null
        ? null
        : state.workouts.where((w) => w.templateId == tpl.id).firstOrNull;
    final names = tpl == null
        ? ''
        : tpl.items
              .map((i) => state.exercise(i.exerciseId)?.name)
              .whereType<String>()
              .join(' · ');
    return _Hero(
      heroTag: 'workout-title',
      overline: tpl == null ? 'PRÊT ?' : 'PROCHAINE SÉANCE',
      title: tpl?.name ?? 'Séance libre',
      subtitle: [
        if (names.isNotEmpty) names,
        if (last != null) 'Dernière fois ${fmtAgo(last.start)}',
      ].join('\n'),
      button: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: Brand.red,
        ),
        onPressed: () => HomeScreen.start(context, template: tpl),
        icon: const Icon(Icons.play_arrow),
        label: Text(
          'Démarrer',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(color: Brand.red, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}

class _WelcomeCard extends StatelessWidget {
  const _WelcomeCard();

  @override
  Widget build(BuildContext context) {
    return _Hero(
      overline: 'BIENVENUE',
      title: 'On commence ?',
      subtitle: 'Importe ta note Google Keep pour retrouver tes séances et tes charges, ou crée ta première séance type.',
      button: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: Brand.red,
            ),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const KeepImportScreen()),
            ),
            icon: const Icon(Icons.content_paste),
            label: const Text('Importer ma note'),
          ),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Colors.white70),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            ),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const TemplateScreen()),
            ),
            child: const Text('Créer une séance type'),
          ),
        ],
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  final String overline;
  final String title;
  final String subtitle;
  final Widget button;
  final String? heroTag;
  const _Hero({
    this.heroTag,
    required this.overline,
    required this.title,
    required this.subtitle,
    required this.button,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: Brand.heroGradient,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Brand.red.withValues(alpha: 0.30),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            overline,
            style: const TextStyle(
              color: Colors.white70,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 4),
          Hero(
            tag: heroTag ?? 'hero-$title',
            child: Material(
              type: MaterialType.transparency,
              child: Text(
                title,
                style: t.textTheme.headlineMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
          if (subtitle.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: const TextStyle(color: Colors.white, height: 1.35),
            ),
          ],
          const SizedBox(height: 16),
          button,
        ],
      ),
    );
  }
}

class _TemplateTile extends StatelessWidget {
  final WorkoutTemplate template;
  final int index;
  final AppState state;
  final bool suggested;
  const _TemplateTile({
    required this.template,
    required this.index,
    required this.state,
    required this.suggested,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final last = state.workouts
        .where((w) => w.templateId == template.id)
        .firstOrNull;
    final n = template.items.length;
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
        leading: CircleAvatar(
          backgroundColor: suggested
              ? t.colorScheme.primary
              : t.colorScheme.surfaceContainerHighest,
          foregroundColor: suggested
              ? t.colorScheme.onPrimary
              : t.colorScheme.onSurface,
          child: Text(
            template.name.isEmpty ? '?' : template.name[0].toUpperCase(),
            style: const TextStyle(fontWeight: FontWeight.w900),
          ),
        ),
        title: Text(
          template.name,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          '$n exercice${n > 1 ? 's' : ''}${last == null ? '' : ' · ${fmtAgo(last.start)}'}',
        ),
        onTap: () => HomeScreen.start(context, template: template),
        trailing: PopupMenuButton<String>(
          onSelected: (a) async {
            switch (a) {
              case 'start':
                await HomeScreen.start(context, template: template);
              case 'edit':
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => TemplateScreen(template: template),
                  ),
                );
              case 'garmin':
                final byId = state.exerciseById;
                await exportFiles(
                  context,
                  files: [
                    (
                      fitFileName('entrainement', null, template.name),
                      buildWorkoutFit(
                        template,
                        byId,
                        lastWeight: (id) {
                          final last = state.lastFor(id);
                          if (last == null) return null;
                          return last.entry.doneSets
                              .map((s) => s.weight)
                              .reduce((a, b) => a > b ? a : b);
                        },
                      ),
                    ),
                  ],
                  mime: 'application/vnd.ant.fit',
                  subject: 'Entraînement ${template.name} (.fit)',
                  help: garminWorkoutHelp,
                );
              case 'up':
              case 'down':
                final list = [...state.templates];
                final j = a == 'up' ? index - 1 : index + 1;
                if (j < 0 || j >= list.length) return;
                final it = list.removeAt(index);
                list.insert(j, it);
                await state.reorderTemplates(list);
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'start', child: Text('Démarrer')),
            const PopupMenuItem(value: 'edit', child: Text('Modifier')),
            const PopupMenuItem(
              value: 'garmin',
              child: Text('Envoyer à la montre (.fit)'),
            ),
            if (index > 0)
              const PopupMenuItem(value: 'up', child: Text('Monter')),
            if (index < state.templates.length - 1)
              const PopupMenuItem(value: 'down', child: Text('Descendre')),
          ],
        ),
      ),
    );
  }
}
