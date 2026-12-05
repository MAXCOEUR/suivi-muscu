import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../scope.dart';
import '../widgets/common.dart';
import 'exercise_form_screen.dart';

/// Création / modification d'une séance type.
class TemplateScreen extends StatefulWidget {
  final WorkoutTemplate? template;
  const TemplateScreen({super.key, this.template});

  @override
  State<TemplateScreen> createState() => _TemplateScreenState();
}

class _TemplateScreenState extends State<TemplateScreen> {
  late final TextEditingController _name = TextEditingController(
    text: widget.template?.name ?? '',
  );
  late List<TemplateItem> _items = [...?widget.template?.items];

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final ex = await Navigator.push<Exercise>(
      context,
      MaterialPageRoute(
        builder: (_) => ExercisePickerScreen(
          exclude: {for (final i in _items) i.exerciseId},
        ),
      ),
    );
    if (ex == null || !mounted) return;
    final last = AppScope.read(context).lastFor(ex.id!);
    setState(
      () => _items = [
        ..._items,
        TemplateItem(
          exerciseId: ex.id!,
          targetSets: last?.entry.doneSets.length ?? (ex.timed ? 3 : 4),
          targetReps: last == null
              ? (ex.timed ? 30 : 10)
              : (last.entry.targetReps > 0
                    ? last.entry.targetReps
                    : last.entry.doneSets.first.reps),
        ),
      ],
    );
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      toast(context, 'Donne un nom à la séance (ex. « Dos biceps »)');
      return;
    }
    await AppScope.read(context).saveTemplate(
      (widget.template ?? WorkoutTemplate(name: name)).copyWith(
        name: name,
        items: _items,
      ),
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.template == null ? 'Nouvelle séance type' : 'Séance type',
        ),
        actions: [
          if (widget.template != null)
            IconButton(
              tooltip: 'Supprimer',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final ok = await confirm(
                  context,
                  title: 'Supprimer « ${widget.template!.name} » ?',
                  message: 'L’historique des séances est conservé.',
                  ok: 'Supprimer',
                  destructive: true,
                );
                if (!ok || !context.mounted) return;
                await AppScope.read(context)
                    .deleteTemplate(widget.template!.id!);
                if (context.mounted) Navigator.pop(context);
              },
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _save,
        icon: const Icon(Icons.check),
        label: const Text('Enregistrer'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _name,
              autofocus: widget.template == null,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Nom',
                hintText: 'Dos biceps, Pec triceps, Jambes…',
              ),
            ),
          ),
          if (_items.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                'Maintiens ⠿ pour réordonner · objectif séries × reps',
                style: t.textTheme.bodySmall?.copyWith(
                  color: t.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          Expanded(
            child: ReorderableListView.builder(
              padding: EdgeInsets.fromLTRB(
                12,
                8,
                12,
                120 + bottomInset(context),
              ),
              itemCount: _items.length,
              onReorderItem: (a, b) => setState(() {
                final it = _items.removeAt(a);
                _items.insert(b, it);
              }),
              footer: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton.icon(
                  onPressed: _add,
                  icon: const Icon(Icons.add),
                  label: const Text('Ajouter un exercice'),
                ),
              ),
              itemBuilder: (context, i) {
                final it = _items[i];
                final ex = state.exercise(it.exerciseId);
                final timed = ex?.timed ?? false;
                final step = timed ? 5 : 1;
                void set(TemplateItem n) => setState(() => _items[i] = n);
                return Card(
                  key: ValueKey(it.exerciseId),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            ReorderableDragStartListener(
                              index: i,
                              child: const Padding(
                                padding: EdgeInsets.all(8),
                                child: Icon(Icons.drag_indicator),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                ex?.name ?? '?',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Retirer',
                              icon: const Icon(Icons.close, size: 20),
                              onPressed: () =>
                                  setState(() => _items.removeAt(i)),
                            ),
                          ],
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            NumberStepper(
                              dense: true,
                              display: '${it.targetSets}',
                              onMinus: () => set(
                                it.copyWith(
                                  targetSets: (it.targetSets - 1).clamp(1, 20),
                                ),
                              ),
                              onPlus: () => set(
                                it.copyWith(
                                  targetSets: (it.targetSets + 1).clamp(1, 20),
                                ),
                              ),
                              onTap: () async {
                                final v = await askNumber(
                                  context,
                                  title: 'Séries',
                                  initial: it.targetSets.toDouble(),
                                  decimal: false,
                                );
                                if (v != null && v >= 1) {
                                  set(it.copyWith(targetSets: v.round()));
                                }
                              },
                            ),
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 6),
                              child: Text('séries  ×'),
                            ),
                            NumberStepper(
                              dense: true,
                              display: '${it.targetReps}',
                              onMinus: () => set(
                                it.copyWith(
                                  targetReps: (it.targetReps - step).clamp(
                                    1,
                                    3600,
                                  ),
                                ),
                              ),
                              onPlus: () => set(
                                it.copyWith(
                                  targetReps: (it.targetReps + step).clamp(
                                    1,
                                    3600,
                                  ),
                                ),
                              ),
                              onTap: () async {
                                final v = await askNumber(
                                  context,
                                  title: timed ? 'Durée (s)' : 'Reps',
                                  initial: it.targetReps.toDouble(),
                                  decimal: false,
                                );
                                if (v != null && v >= 1) {
                                  set(it.copyWith(targetReps: v.round()));
                                }
                              },
                            ),
                            Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: Text(timed ? 's' : 'reps'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
