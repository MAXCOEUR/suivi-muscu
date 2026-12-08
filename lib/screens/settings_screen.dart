import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/backup.dart';
import '../fit/garmin_export.dart';
import '../format.dart';
import '../scope.dart';
import '../services/export_file.dart';
import '../widgets/common.dart';
import 'exercise_form_screen.dart';
import 'keep_import_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  String _stamp() {
    final n = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${n.year}-${two(n.month)}-${two(n.day)}';
  }

  Future<void> _export(BuildContext context, {required bool csv}) async {
    final state = AppScope.read(context);
    final content = csv ? state.exportCsv() : state.exportJson();
    // BOM pour qu'Excel lise bien les accents du CSV.
    final bytes = Uint8List.fromList(
      csv ? [0xEF, 0xBB, 0xBF, ...utf8.encode(content)] : utf8.encode(content),
    );
    await exportFiles(
      context,
      files: [('suivi-muscu-${_stamp()}.${csv ? 'csv' : 'json'}', bytes)],
      mime: csv ? 'text/csv' : 'application/json',
      subject: 'Sauvegarde Suivi Muscu',
    );
  }

  Future<void> _exportGarmin(BuildContext context) async {
    final state = AppScope.read(context);
    if (state.workouts.isEmpty) {
      toast(context, 'Aucune séance à exporter');
      return;
    }
    final choice = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (label, days) in [
              ('7 derniers jours', 7),
              ('30 derniers jours', 30),
              ('Toutes les séances', 0),
            ])
              ListTile(
                title: Text(label),
                onTap: () => Navigator.pop(ctx, days),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    final since = DateTime.now().subtract(Duration(days: choice));
    final list = state.workouts
        .where((w) => choice == 0 || w.start.isAfter(since))
        .toList();
    if (list.isEmpty) {
      toast(context, 'Aucune séance sur cette période');
      return;
    }
    final byId = state.exerciseById;
    await exportFiles(
      context,
      files: [
        for (final w in list)
          (fitFileName('muscu', w.start, w.name), buildActivityFit(w, byId)),
      ],
      mime: 'application/vnd.ant.fit',
      subject: 'Séances de musculation (.fit)',
      help: garminActivityHelp,
    );
  }

  Future<void> _import(BuildContext context) async {
    final state = AppScope.read(context);
    try {
      final file = await FilePicker.pickFile(
        dialogTitle: 'Choisir une sauvegarde .json',
      );
      if (file == null) return;
      final text = utf8.decode(await file.readAsBytes(), allowMalformed: true);
      final data = Backup.decode(text);
      if (!context.mounted) return;
      final nW = data.workouts.length, nE = data.exercises.length;
      final mode = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Importer la sauvegarde'),
          content: Text(
            'Le fichier contient $nW séance${nW > 1 ? 's' : ''}, $nE exercice${nE > 1 ? 's' : ''} et ${data.templates.length} séance(s) type.\n\n'
            '« Remplacer » efface les données actuelles.\n« Ajouter » les garde et ajoute celles du fichier.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Annuler'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'merge'),
              child: const Text('Ajouter'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'replace'),
              child: const Text('Remplacer'),
            ),
          ],
        ),
      );
      if (mode == null) return;
      await state.importBackup(data, merge: mode == 'merge');
      if (context.mounted) toast(context, 'Import terminé');
    } on FormatException catch (e) {
      if (context.mounted) toast(context, e.message);
    } catch (e) {
      if (context.mounted) toast(context, 'Import impossible : $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.settings;
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Réglages')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 32 + bottomInset(context)),
        children: [
          const SectionTitle('Apparence'),
          SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(
                value: ThemeMode.dark,
                icon: Icon(Icons.dark_mode),
                label: Text('Sombre'),
              ),
              ButtonSegment(
                value: ThemeMode.light,
                icon: Icon(Icons.light_mode),
                label: Text('Clair'),
              ),
              ButtonSegment(
                value: ThemeMode.system,
                icon: Icon(Icons.phone_android),
                label: Text('Auto'),
              ),
            ],
            selected: {s.themeMode},
            onSelectionChanged: (v) =>
                state.updateSettings(s.copyWith(themeMode: v.first)),
          ),
          const SectionTitle('Séance'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.timer_outlined),
                  title: const Text('Repos par défaut'),
                  subtitle: const Text('Pour les nouveaux exercices'),
                  trailing: Text(fmtRest(s.defaultRestSeconds)),
                  onTap: () async {
                    final v = await pickRest(context, s.defaultRestSeconds);
                    if (v != null) {
                      state.updateSettings(s.copyWith(defaultRestSeconds: v));
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.exposure_plus_1),
                  title: const Text('Pas de charge par défaut'),
                  subtitle: const Text('Pour les nouveaux exercices'),
                  trailing: Text(fmtKg(s.defaultIncrement)),
                  onTap: () async {
                    final v = await askNumber(
                      context,
                      title: 'Pas de charge',
                      initial: s.defaultIncrement,
                      suffix: 'kg',
                    );
                    if (v != null && v > 0) {
                      state.updateSettings(s.copyWith(defaultIncrement: v));
                    }
                  },
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.play_circle_outline),
                  title: const Text('Lancer le repos automatiquement'),
                  subtitle: const Text('Dès qu’une série est validée'),
                  value: s.autoStartRest,
                  onChanged: (v) =>
                      state.updateSettings(s.copyWith(autoStartRest: v)),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.notifications_active_outlined),
                  title: const Text('Notifications de repos'),
                  subtitle: const Text(
                    'Compte à rebours sur l’écran verrouillé et alerte à la fin',
                  ),
                  value: s.restNotification,
                  onChanged: (v) =>
                      state.updateSettings(s.copyWith(restNotification: v)),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.light_mode_outlined),
                  title: const Text('Garder l’écran allumé'),
                  subtitle: const Text('Pendant la séance en cours'),
                  value: s.keepScreenOn,
                  onChanged: (v) =>
                      state.updateSettings(s.copyWith(keepScreenOn: v)),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.vibration),
                  title: const Text('Vibrer à la fin du repos'),
                  value: s.vibrate,
                  onChanged: (v) =>
                      state.updateSettings(s.copyWith(vibrate: v)),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.trending_up),
                  title: const Text('Conseil de progression'),
                  subtitle: const Text(
                    'Affiche « +2,5 kg » quand l’objectif a été atteint la dernière fois. La charge reste celle d’avant.',
                  ),
                  value: s.suggestProgress,
                  onChanged: (v) =>
                      state.updateSettings(s.copyWith(suggestProgress: v)),
                ),
              ],
            ),
          ),
          const SectionTitle('Données'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.backup_outlined),
                  title: const Text('Exporter une sauvegarde'),
                  subtitle: const Text('Fichier .json complet, réimportable'),
                  onTap: () => _export(context, csv: false),
                ),
                ListTile(
                  leading: const Icon(Icons.restore),
                  title: const Text('Importer une sauvegarde'),
                  subtitle: const Text('Depuis un fichier .json'),
                  onTap: () => _import(context),
                ),
                ListTile(
                  leading: const Icon(Icons.table_chart_outlined),
                  title: const Text('Exporter en CSV'),
                  subtitle: const Text('Une ligne par série, pour un tableur'),
                  onTap: () => _export(context, csv: true),
                ),
                ListTile(
                  leading: const Icon(Icons.watch_outlined),
                  title: const Text('Exporter pour Garmin Connect'),
                  subtitle: const Text(
                    'Séances en fichiers .fit (activité musculation)',
                  ),
                  onTap: () => _exportGarmin(context),
                ),
                ListTile(
                  leading: const Icon(Icons.sticky_note_2_outlined),
                  title: const Text('Importer une note Keep'),
                  subtitle: const Text(
                    'Séances, exercices et charges depuis du texte',
                  ),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const KeepImportScreen()),
                  ),
                ),
              ],
            ),
          ),
          const SectionTitle('À propos'),
          Card(
            child: ListTile(
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.asset('assets/icon.png', width: 40, height: 40),
              ),
              title: const Text('Suivi Muscu'),
              subtitle: Text(
                '${state.workouts.length} séances · ${state.exercises.length} exercices\n'
                'Données 100 % sur ce téléphone, sans compte ni connexion.',
              ),
              isThreeLine: true,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Pense à exporter une sauvegarde de temps en temps (Drive, e-mail…) : '
            'désinstaller l’app efface ses données.',
            style: t.textTheme.bodySmall?.copyWith(
              color: t.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
