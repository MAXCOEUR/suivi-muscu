import 'package:material_ui/material_ui.dart';

import '../data/library.dart';
import '../data/models.dart';
import '../fit/garmin_export.dart';
import '../format.dart';
import '../logic/keep_parser.dart';
import '../scope.dart';
import '../widgets/common.dart';

/// Création / modification d'un exercice. Renvoie l'exercice enregistré.
class ExerciseFormScreen extends StatefulWidget {
  final Exercise? exercise;
  final String initialName;
  const ExerciseFormScreen({super.key, this.exercise, this.initialName = ''});

  @override
  State<ExerciseFormScreen> createState() => _ExerciseFormScreenState();
}

class _ExerciseFormScreenState extends State<ExerciseFormScreen> {
  late final TextEditingController _name;
  late final TextEditingController _note;
  late String _muscle;
  late LoadType _load;
  late double _increment;
  late int _rest;
  int? _garmin;
  late bool _timed;
  bool _init = false;

  @override
  void initState() {
    super.initState();
    final e = widget.exercise;
    _name = TextEditingController(text: e?.name ?? widget.initialName);
    _note = TextEditingController(text: e?.note ?? '');
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final s = AppScope.read(context).settings;
    final e = widget.exercise;
    _muscle =
        e?.muscle ??
        (widget.initialName.isEmpty
            ? 'Autre'
            : guessMuscle(widget.initialName));
    _load =
        e?.loadType ??
        (widget.initialName.isEmpty
            ? LoadType.machine
            : guessLoadType(widget.initialName, 1));
    _increment = e?.increment ?? s.defaultIncrement;
    _rest = e?.restSeconds ?? s.defaultRestSeconds;
    _garmin = e?.garminCategory;
    _timed = e?.timed ?? guessTimed(widget.initialName);
  }

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      toast(context, 'Donne un nom à l’exercice');
      return;
    }
    final state = AppScope.read(context);
    final dup = state.exercises.any(
      (e) =>
          e.id != widget.exercise?.id &&
          e.name.toLowerCase() == name.toLowerCase(),
    );
    if (dup) {
      toast(context, 'Un exercice porte déjà ce nom');
      return;
    }
    final saved = await state.saveExercise(
      (widget.exercise ?? Exercise(name: name)).copyWith(
        name: name,
        muscle: _muscle,
        loadType: _load,
        increment: _increment,
        restSeconds: _rest,
        note: _note.text.trim(),
        garminCategory: _garmin,
        clearGarminCategory: _garmin == null,
        timed: _timed,
      ),
    );
    if (mounted) Navigator.pop(context, saved);
  }

  Future<void> _delete() async {
    final state = AppScope.read(context);
    final e = widget.exercise!;
    if (state.exerciseUsed(e.id!)) {
      final ok = await confirm(
        context,
        title: 'Archiver « ${e.name} » ?',
        message: 'Cet exercice apparaît dans ton historique : il sera masqué des listes mais son historique est conservé.',
        ok: 'Archiver',
      );
      if (!ok) return;
      await state.saveExercise(e.copyWith(archived: true));
    } else {
      final ok = await confirm(
        context,
        title: 'Supprimer « ${e.name} » ?',
        ok: 'Supprimer',
        destructive: true,
      );
      if (!ok) return;
      await state.deleteExercise(e.id!);
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.exercise;
    return Scaffold(
      appBar: AppBar(
        title: Text(e == null ? 'Nouvel exercice' : 'Modifier l’exercice'),
        actions: [
          if (e != null && e.archived)
            TextButton(
              onPressed: () async {
                await AppScope.read(context)
                    .saveExercise(e.copyWith(archived: false));
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Désarchiver'),
            ),
          if (e != null && !e.archived)
            IconButton(
              tooltip: 'Supprimer',
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset(context)),
        children: [
          TextField(
            controller: _name,
            autofocus: e == null && widget.initialName.isEmpty,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Nom'),
          ),
          const SectionTitle('Groupe musculaire'),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final m in muscleGroups)
                ChoiceChip(
                  label: Text(m),
                  selected: _muscle == m,
                  onSelected: (_) => setState(() => _muscle = m),
                ),
            ],
          ),
          const SectionTitle('Type de charge'),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final t in LoadType.values)
                ChoiceChip(
                  label: Text(t.label),
                  selected: _load == t,
                  onSelected: (_) => setState(() => _load = t),
                ),
            ],
          ),
          if (_load == LoadType.bodyweight)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Charge facultative : un lest (+) ou une assistance élastique/machine (−). 0 = poids du corps seul. La progression propose +1 rep.',
              ),
            ),
          const SectionTitle('Mesure'),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: false,
                icon: Icon(Icons.repeat),
                label: Text('Répétitions'),
              ),
              ButtonSegment(
                value: true,
                icon: Icon(Icons.timer_outlined),
                label: Text('Durée'),
              ),
            ],
            selected: {_timed},
            onSelectionChanged: (s) => setState(() => _timed = s.first),
          ),
          if (_timed)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Pour le gainage, la chaise, la suspension… Chaque série se chronomètre directement dans la séance. La progression propose +5 s.',
              ),
            ),
          const SectionTitle('Réglages'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.exposure_plus_1),
                  title: const Text('Pas de charge'),
                  subtitle: const Text(
                    'Pour les boutons +/− et la progression',
                  ),
                  trailing: Text(fmtKg(_increment)),
                  onTap: () async {
                    final v = await askNumber(
                      context,
                      title: 'Pas de charge',
                      initial: _increment,
                      suffix: 'kg',
                    );
                    if (v != null && v > 0) setState(() => _increment = v);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.timer_outlined),
                  title: const Text('Temps de repos'),
                  trailing: Text(fmtRest(_rest)),
                  onTap: () async {
                    final v = await pickRest(context, _rest);
                    if (v != null) setState(() => _rest = v);
                  },
                ),
                Builder(
                  builder: (context) {
                    final auto = guessGarminExercise(
                      Exercise(name: _name.text.trim(), muscle: _muscle),
                    ).category;
                    return ListTile(
                      leading: const Icon(Icons.watch_outlined),
                      title: const Text('Exercice Garmin'),
                      subtitle: Text(
                        _garmin == null
                            ? 'Auto : ${garminCategories[auto] ?? 'Inconnu'}'
                            : garminCategories[_garmin] ?? '?',
                      ),
                      onTap: () async {
                        final v = await showModalBottomSheet<int>(
                          context: context,
                          showDragHandle: true,
                          isScrollControlled: true,
                          builder: (ctx) => SafeArea(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight: MediaQuery.of(ctx).size.height * 0.7,
                              ),
                              child: ListView(
                                shrinkWrap: true,
                                children: [
                                  ListTile(
                                    leading: Icon(
                                      _garmin == null
                                          ? Icons.radio_button_checked
                                          : Icons.radio_button_off,
                                    ),
                                    title: Text(
                                      'Automatique (${garminCategories[auto] ?? 'Inconnu'})',
                                    ),
                                    onTap: () => Navigator.pop(ctx, -1),
                                  ),
                                  for (final e
                                      in (garminCategories.entries.toList()
                                        ..sort(
                                          (a, b) => a.value.compareTo(b.value),
                                        )))
                                    ListTile(
                                      leading: Icon(
                                        _garmin == e.key
                                            ? Icons.radio_button_checked
                                            : Icons.radio_button_off,
                                      ),
                                      title: Text(e.value),
                                      onTap: () => Navigator.pop(ctx, e.key),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                        if (v != null) {
                          setState(() => _garmin = v < 0 ? null : v);
                        }
                      },
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Note (réglage du siège, prise…)',
            ),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check),
            label: const Text('Enregistrer'),
          ),
        ],
      ),
    );
  }
}

/// Choix d'un temps de repos.
Future<int?> pickRest(BuildContext context, int current) {
  const options = [30, 45, 60, 75, 90, 120, 150, 180, 240, 300];
  return showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Temps de repos', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in options)
                  ChoiceChip(
                    label: Text(fmtRest(s)),
                    selected: s == current,
                    onSelected: (_) => Navigator.pop(ctx, s),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

/// Liste de choix d'un exercice, avec recherche et création rapide.
class ExercisePickerScreen extends StatefulWidget {
  final Set<int> exclude;
  const ExercisePickerScreen({super.key, this.exclude = const {}});

  @override
  State<ExercisePickerScreen> createState() => _ExercisePickerScreenState();
}

class _ExercisePickerScreenState extends State<ExercisePickerScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final q = _q.trim().toLowerCase();
    final list = state.activeExercises
        .where((e) => q.isEmpty || e.name.toLowerCase().contains(q))
        .toList();
    final byMuscle = <String, List<Exercise>>{};
    for (final e in list) {
      (byMuscle[e.muscle] ??= []).add(e);
    }
    final muscles = [
      for (final m in muscleGroups)
        if (byMuscle.containsKey(m)) m,
      for (final m in byMuscle.keys)
        if (!muscleGroups.contains(m)) m,
    ];
    final exact = state.exercises.any((e) => e.name.toLowerCase() == q);
    final known = {for (final e in state.exercises) e.name.toLowerCase()};
    final library = [
      for (final e in bodyweightLibrary)
        if (!known.contains(e.name.toLowerCase()) &&
            (q.isEmpty || e.name.toLowerCase().contains(q)))
          e,
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Ajouter un exercice')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              autofocus: state.exercises.isEmpty,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Rechercher ou créer…',
              ),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.only(bottom: 24 + bottomInset(context)),
              children: [
                if (!exact)
                  ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Theme.of(context).colorScheme.primary,
                      foregroundColor: Theme.of(context).colorScheme.onPrimary,
                      child: const Icon(Icons.add),
                    ),
                    title: Text(
                      _q.trim().isEmpty
                          ? 'Nouvel exercice'
                          : 'Créer « ${_q.trim()} »',
                    ),
                    onTap: () async {
                      final e = await Navigator.push<Exercise>(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              ExerciseFormScreen(initialName: _q.trim()),
                        ),
                      );
                      if (e != null && context.mounted) {
                        Navigator.pop(context, e);
                      }
                    },
                  ),
                for (final m in muscles) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: SectionTitle(m),
                  ),
                  for (final e in byMuscle[m]!)
                    ListTile(
                      enabled: !widget.exclude.contains(e.id),
                      title: Text(e.name),
                      subtitle: Text(e.loadType.label),
                      trailing: widget.exclude.contains(e.id)
                          ? const Text('Déjà dans la séance')
                          : const Icon(Icons.add_circle_outline),
                      onTap: () => Navigator.pop(context, e),
                    ),
                ],
                if (library.isNotEmpty) ...[
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: SectionTitle('Bibliothèque poids du corps'),
                  ),
                  for (final e in library)
                    ListTile(
                      leading: Icon(
                        e.timed ? Icons.timer_outlined : Icons.park_outlined,
                      ),
                      title: Text(e.name),
                      subtitle: Text(
                        '${e.muscle} · ${e.timed ? 'chronométré' : 'répétitions'}',
                      ),
                      trailing: const Icon(Icons.add_circle_outline),
                      onTap: () async {
                        final saved = await AppScope.read(context)
                            .saveExercise(e);
                        if (context.mounted) Navigator.pop(context, saved);
                      },
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
