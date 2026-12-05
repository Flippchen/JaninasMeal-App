import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../data/meal_store.dart';
import '../models/meal.dart';

/// Export (backup) and import (restore) of all recipes.
class BackupScreen extends StatelessWidget {
  const BackupScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      initialIndex: initialTab,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Sichern & Wiederherstellen'),
          bottom: const TabBar(tabs: [
            Tab(icon: Icon(Icons.save_alt), text: 'Sichern'),
            Tab(icon: Icon(Icons.settings_backup_restore), text: 'Wiederherstellen'),
          ]),
        ),
        body: const TabBarView(children: [_ExportTab(), _ImportTab()]),
      ),
    );
  }
}

String _two(int n) => n.toString().padLeft(2, '0');

String _recipes(int n) => n == 1 ? '1 Rezept' : '$n Rezepte';

String defaultBackupName(DateTime now) =>
    'rezepte-${now.year}-${_two(now.month)}-${_two(now.day)}';

class _ExportTab extends StatefulWidget {
  const _ExportTab();

  @override
  State<_ExportTab> createState() => _ExportTabState();
}

class _ExportTabState extends State<_ExportTab> {
  late final _name = TextEditingController(text: defaultBackupName(DateTime.now()));
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String get _fileName {
    var name = _name.text.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    if (name.isEmpty) name = defaultBackupName(DateTime.now());
    return name.toLowerCase().endsWith('.json') ? name : '$name.json';
  }

  Future<void> _export() async {
    final store = MealStoreScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final contents = store.exportJson();
      // Always keep a copy in the app folder (where earlier versions saved).
      await store.storage.writeBackup(_fileName, contents);
      // Let the user store it anywhere (Downloads, Google Drive, …).
      final path = await FilePicker.saveFile(
        dialogTitle: 'Sicherung speichern',
        fileName: _fileName,
        bytes: Uint8List.fromList(utf8.encode(contents)),
      );
      messenger.showSnackBar(SnackBar(
        content: Text(path == null
            ? 'Sicherung in der App gespeichert'
            : '${_recipes(store.allMeals.length)} gesichert'),
      ));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Sichern fehlgeschlagen: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final store = MealStoreScope.of(context);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Sichere deine Rezepte', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(
          'Alle ${store.allMeals.length} Rezepte werden in einer Datei gespeichert. '
          'Lege sie z. B. in deinen Downloads oder in Google Drive ab, damit du sie '
          'auf einem neuen Handy wiederherstellen kannst. Eigene Fotos sind nicht '
          'enthalten.',
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 24),
        TextField(
          controller: _name,
          decoration: const InputDecoration(
            labelText: 'Dateiname',
            suffixText: '.json',
            prefixIcon: Icon(Icons.description_outlined),
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _busy ? null : _export,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          icon: const Icon(Icons.save_alt),
          label: const Text('Sicherung erstellen'),
        ),
      ],
    );
  }
}

class _ImportTab extends StatefulWidget {
  const _ImportTab();

  @override
  State<_ImportTab> createState() => _ImportTabState();
}

class _ImportTabState extends State<_ImportTab> {
  late Future<List<File>> _backups;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _backups = MealStoreScope.read(context).storage.listBackups();
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.pickFiles(
      dialogTitle: 'Sicherung auswählen',
      type: FileType.any,
      withData: true,
    );
    final file = result?.files.single;
    if (file == null) return;
    List<int>? bytes = file.bytes;
    if (bytes == null && file.path != null) bytes = await File(file.path!).readAsBytes();
    if (bytes == null) return;
    await _restore(MealStore.decodeBackupBytes(bytes), file.name);
  }

  Future<void> _restoreFile(File file) async {
    await _restore(MealStore.decodeBackupBytes(await file.readAsBytes()),
        file.uri.pathSegments.last);
  }

  Future<void> _restore(String contents, String name) async {
    final store = MealStoreScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    List<Meal> meals;
    try {
      meals = MealStore.parseBackup(contents);
    } on FormatException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (!mounted) return;
    final mode = await showDialog<ImportMode>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.settings_backup_restore),
        title: Text('${_recipes(meals.length)} gefunden'),
        content: Text(
          '„$name“\n\n'
          'Zusammenführen: Deine aktuellen Rezepte bleiben erhalten, Rezepte aus der '
          'Sicherung werden hinzugefügt bzw. aktualisiert.\n\n'
          'Ersetzen: Alle aktuellen Rezepte werden durch die Sicherung ersetzt. '
          'Vorher wird automatisch eine Sicherung deiner aktuellen Rezepte angelegt.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Abbrechen')),
          TextButton(
              onPressed: () => Navigator.pop(context, ImportMode.replace),
              child: const Text('Ersetzen')),
          FilledButton(
              onPressed: () => Navigator.pop(context, ImportMode.merge),
              child: const Text('Zusammenführen')),
        ],
      ),
    );
    if (mode == null) return;
    setState(() => _busy = true);
    try {
      final r = await store.importMeals(meals, mode);
      messenger.showSnackBar(SnackBar(
        content: Text('${_recipes(r.added)} hinzugefügt, ${r.updated} aktualisiert'),
      ));
      if (mounted) setState(() => _backups = store.storage.listBackups());
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Wiederherstellen fehlgeschlagen: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Rezepte wiederherstellen', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(
          'Wähle eine Sicherungsdatei (.json) aus. Du entscheidest danach, ob die '
          'Rezepte zusammengeführt oder ersetzt werden.',
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _busy ? null : _pickFile,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          icon: const Icon(Icons.folder_open),
          label: const Text('Datei auswählen'),
        ),
        const SizedBox(height: 28),
        Text('In der App gespeicherte Sicherungen', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        FutureBuilder<List<File>>(
          future: _backups,
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final files = snapshot.data!;
            if (files.isEmpty) {
              return Text('Keine vorhanden.',
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant));
            }
            return Card(
              child: Column(
                children: [
                  for (final f in files)
                    ListTile(
                      leading: const Icon(Icons.description_outlined),
                      title: Text(f.uri.pathSegments.last),
                      subtitle: Text(_formatDate(f.statSync().modified)),
                      trailing: const Icon(Icons.chevron_right),
                      enabled: !_busy,
                      onTap: () => _restoreFile(f),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  static String _formatDate(DateTime d) =>
      '${_two(d.day)}.${_two(d.month)}.${d.year}, ${_two(d.hour)}:${_two(d.minute)} Uhr';
}
