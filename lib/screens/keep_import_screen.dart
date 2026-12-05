import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../format.dart';
import '../logic/keep_parser.dart';
import '../scope.dart';
import '../widgets/common.dart';

/// Import d'une note texte (Google Keep) : séances types, exercices, charges.
class KeepImportScreen extends StatefulWidget {
  const KeepImportScreen({super.key});

  @override
  State<KeepImportScreen> createState() => _KeepImportScreenState();
}

class _KeepImportScreenState extends State<KeepImportScreen> {
  final _ctrl = TextEditingController();
  KeepParseResult _parsed = const KeepParseResult([], []);
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(
      () => setState(() => _parsed = parseKeepNote(_ctrl.text)),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text?.isNotEmpty ?? false) {
      _ctrl.text = data!.text!;
    } else if (mounted) {
      toast(context, 'Le presse-papiers est vide');
    }
  }

  Future<void> _import() async {
    setState(() => _busy = true);
    final state = AppScope.read(context);
    await state.importKeep(_parsed);
    if (!mounted) return;
    toast(
      context,
      '${_parsed.templates.length} séance(s) type et ${_parsed.exerciseCount} exercice(s) importés',
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Importer une note')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 32 + bottomInset(context)),
        children: [
          Text(
            'Copie ta note Keep et colle-la ici. Une ligne sans chiffre = une séance type, '
            'chaque ligne suivante = un exercice, par exemple « Low row 35+2.5 x10 x4 » '
            'ou « Dips 0x 6-6-5-4 rep ».',
            style: t.textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              FilledButton.tonalIcon(
                onPressed: _paste,
                icon: const Icon(Icons.content_paste),
                label: const Text('Coller'),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => _ctrl.text = keepNoteExample,
                child: const Text('Utiliser ma note actuelle'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _ctrl,
            maxLines: 10,
            minLines: 6,
            decoration: const InputDecoration(
              hintText: 'Dos biceps\nLow row 35+2.5 x10 x4\n…',
            ),
          ),
          if (_parsed.templates.isNotEmpty) ...[
            const SectionTitle('Aperçu'),
            for (final tpl in _parsed.templates)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tpl.name,
                        style: t.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      for (final e in tpl.exercises)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: Text(e.name)),
                              Text(
                                '${e.weight == 0 && e.loadType == LoadType.bodyweight ? 'PDC' : fmtKg(e.weight)} · ${e.reps.join('-')}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
          if (_parsed.ignored.isNotEmpty) ...[
            const SectionTitle('Lignes non reconnues'),
            for (final l in _parsed.ignored)
              Text('• $l', style: TextStyle(color: t.colorScheme.error)),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _parsed.templates.isEmpty || _busy ? null : _import,
            icon: const Icon(Icons.download_done),
            label: Text(
              _parsed.templates.isEmpty
                  ? 'Rien à importer'
                  : 'Importer ${_parsed.templates.length} séance(s) type',
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Une première séance sera ajoutée à l’historique avec ces charges, pour que l’app '
            'te les propose dès ta prochaine séance. Les exercices déjà existants (même nom) sont réutilisés.',
            style: t.textTheme.bodySmall?.copyWith(
              color: t.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
