import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/meal.dart';

/// Result of reading a list of meals from JSON.
class MealListParseResult {
  final List<Meal> meals;

  /// Entries that could not be parsed. They are kept verbatim and written back
  /// on every save so that nothing a newer/older app version wrote gets lost.
  final List<Object?> unparsed;

  /// True if the whole document was not valid JSON (or not a list).
  final bool corrupt;

  const MealListParseResult(this.meals, this.unparsed, {this.corrupt = false});
}

/// Parses the JSON array format used by meals.json, fav.json and backups.
MealListParseResult parseMealList(String contents) {
  if (contents.trim().isEmpty) return const MealListParseResult([], []);
  Object? decoded;
  try {
    decoded = json.decode(contents);
  } on FormatException {
    return const MealListParseResult([], [], corrupt: true);
  }
  if (decoded is! List) return const MealListParseResult([], [], corrupt: true);
  final meals = <Meal>[];
  final unparsed = <Object?>[];
  for (final entry in decoded) {
    try {
      meals.add(Meal.fromJson(Map<String, dynamic>.from(entry as Map)));
    } catch (_) {
      unparsed.add(entry);
    }
  }
  return MealListParseResult(meals, unparsed);
}

String encodeMealList(Iterable<Meal> meals, [List<Object?> extra = const []]) {
  return json.encode([...meals.map((m) => m.toJson()), ...extra]);
}

/// File-level persistence. Uses exactly the same locations as all previous
/// app versions:
///  * `<documents>/meals.json` - all recipes
///  * `<documents>/fav.json`   - favourite recipes (full copies, legacy format)
///  * `<images>/<id>.jpg`      - locally picked recipe pictures
///  * `<images>/*.json`        - backups (the "external" app folder)
class MealStorage {
  MealStorage({
    required this.documentsDir,
    required this.imagesDir,
    required this.loadSeed,
  });

  final Directory documentsDir;

  /// The external app-specific folder (falls back to [documentsDir]).
  final Directory imagesDir;

  /// Loads the bundled example recipes for the very first start.
  final Future<String> Function() loadSeed;

  File get mealsFile => File('${documentsDir.path}/meals.json');
  File get favouritesFile => File('${documentsDir.path}/fav.json');
  File get backupMarker => File('${documentsDir.path}/.pre-1.9-backup-done');

  File imageFile(String id) => File('${imagesDir.path}/${_safeName(id)}.jpg');

  Future<void> _writeQueue = Future.value();

  /// Serialises writes so two quick saves can never interleave.
  Future<void> _enqueue(Future<void> Function() op) {
    final next = _writeQueue.then((_) => op());
    _writeQueue = next.catchError((Object e) => debugPrint('Write failed: $e'));
    return next;
  }

  /// Writes atomically: a crash mid-write never leaves a half-written file.
  Future<void> _atomicWrite(File file, String contents) async {
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(contents, flush: true);
    await tmp.rename(file.path);
  }

  /// Copies the legacy data files once before this version writes anything.
  Future<void> backupLegacyDataOnce() async {
    if (await backupMarker.exists()) return;
    for (final f in [mealsFile, favouritesFile]) {
      if (await f.exists()) {
        await f.copy('${f.path}.pre-1.9.bak');
      }
    }
    await backupMarker.writeAsString(DateTime.now().toIso8601String());
  }

  Future<MealListParseResult> readMeals() async {
    final file = mealsFile;
    if (!await file.exists()) {
      final seed = await loadSeed();
      await _enqueue(() => _atomicWrite(file, seed));
      return parseMealList(seed);
    }
    final result = parseMealList(await _readText(file));
    if (result.corrupt) await _preserveCorrupt(file);
    return result;
  }

  Future<MealListParseResult> readFavourites() async {
    final file = favouritesFile;
    if (!await file.exists()) return const MealListParseResult([], []);
    final result = parseMealList(await _readText(file));
    if (result.corrupt) await _preserveCorrupt(file);
    return result;
  }

  Future<void> writeMeals(List<Meal> meals, [List<Object?> extra = const []]) {
    final contents = encodeMealList(meals, extra);
    return _enqueue(() => _atomicWrite(mealsFile, contents));
  }

  Future<void> writeFavourites(List<Meal> meals, [List<Object?> extra = const []]) {
    final contents = encodeMealList(meals, extra);
    return _enqueue(() => _atomicWrite(favouritesFile, contents));
  }

  /// Reads text without throwing on invalid UTF-8 (e.g. a file cut off in
  /// the middle of an umlaut); such a file then simply fails to parse.
  static Future<String> _readText(File file) async =>
      utf8.decode(await file.readAsBytes(), allowMalformed: true);

  Future<void> _preserveCorrupt(File file) async {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    await file.copy('${file.path}.corrupt-$stamp');
  }

  // ---------------------------------------------------------------- images

  Future<bool> hasImage(String id) => imageFile(id).exists();

  Future<void> saveImage(String id, Uint8List bytes) async {
    final file = imageFile(id);
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(file.path);
  }

  Future<void> copyImage(String fromId, String toId) async {
    final from = imageFile(fromId);
    final to = imageFile(toId);
    if (await from.exists() && !await to.exists()) await from.copy(to.path);
  }

  Future<void> deleteImage(String id) async {
    final file = imageFile(id);
    if (await file.exists()) await file.delete();
  }

  // --------------------------------------------------------------- backups

  /// Backups live in the external app folder, like in previous versions, so
  /// files exported by older versions keep showing up.
  Future<List<File>> listBackups() async {
    if (!await imagesDir.exists()) return [];
    final files = await imagesDir
        .list()
        .where((e) =>
            e is File &&
            e.path.toLowerCase().endsWith('.json') &&
            !_reservedNames.contains(e.uri.pathSegments.last.toLowerCase()))
        .cast<File>()
        .toList();
    files.sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
    return files;
  }

  Future<File> writeBackup(String fileName, String contents) async {
    await imagesDir.create(recursive: true);
    var name = _safeName(fileName);
    if (_reservedNames.contains(name.toLowerCase())) name = 'sicherung-$name';
    final file = File('${imagesDir.path}/$name');
    await file.writeAsString(contents, flush: true);
    return file;
  }

  static const _reservedNames = {'meals.json', 'fav.json'};

  static String _safeName(String name) => name.replaceAll(RegExp(r'[/\\]'), '_');
}
