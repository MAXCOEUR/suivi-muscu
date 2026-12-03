import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../widgets/common.dart';

/// Propose d'enregistrer le fichier (sélecteur Android) ou de le partager.
Future<void> exportFiles(
  BuildContext context, {
  required List<(String name, Uint8List bytes)> files,
  required String mime,
  required String subject,
  Widget? help,
}) async {
  final how = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (help != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: help,
            ),
          if (files.length == 1)
            ListTile(
              leading: const Icon(Icons.save_alt),
              title: const Text('Enregistrer dans un fichier'),
              subtitle: Text(files.single.$1),
              onTap: () => Navigator.pop(ctx, 'save'),
            ),
          ListTile(
            leading: const Icon(Icons.share),
            title: Text(
              files.length == 1
                  ? 'Partager'
                  : 'Partager les ${files.length} fichiers',
            ),
            subtitle: const Text('Drive, e-mail, messagerie…'),
            onTap: () => Navigator.pop(ctx, 'share'),
          ),
        ],
      ),
    ),
  );
  if (how == null || !context.mounted) return;
  try {
    if (how == 'save') {
      final (name, bytes) = files.single;
      final uri = await FilePicker.saveFile(
        fileName: name,
        bytes: bytes,
        mimeType: mime,
        dialogTitle: 'Enregistrer',
      );
      if (uri != null && context.mounted) toast(context, 'Fichier enregistré');
    } else {
      await SharePlus.instance.share(
        ShareParams(
          files: [
            for (final (n, b) in files)
              XFile.fromData(b, name: n, mimeType: mime),
          ],
          fileNameOverrides: [for (final (n, _) in files) n],
          subject: subject,
        ),
      );
    }
  } catch (e) {
    if (context.mounted) toast(context, 'Export impossible : $e');
  }
}

/// Explication de l'import dans Garmin Connect.
const garminActivityHelp = Text(
  'Import dans Garmin Connect : sur ordinateur, connect.garmin.com → icône ☁︎ '
  '« Importer des données » → choisis le fichier .fit. L’appli mobile Garmin '
  'ne sait pas importer de fichier : enregistre-le (Drive, e-mail…) pour '
  'l’ouvrir depuis un ordinateur.',
);

const garminWorkoutHelp = Text(
  'Entraînement pour la montre : branche la montre en USB et copie le fichier '
  '.fit dans le dossier GARMIN/NewFiles. Il apparaîtra dans '
  'Entraînements après débranchement (selon le modèle de montre).',
);
