import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/meal.dart';
import 'meal_storage.dart';

/// Dietary filters. Persisted in SharedPreferences under `filters` as a list of
/// four "true"/"false" strings in the order gluten, lactose, vegetarian, vegan
/// (same as previous app versions).
@immutable
class MealFilters {
  final bool glutenFree, lactoseFree, vegetarian, vegan;

  const MealFilters({
    this.glutenFree = false,
    this.lactoseFree = false,
    this.vegetarian = false,
    this.vegan = false,
  });

  static const none = MealFilters();

  int get activeCount => [glutenFree, lactoseFree, vegetarian, vegan].where((b) => b).length;

  bool matches(Meal meal) {
    if (glutenFree && !meal.isGlutenFree) return false;
    if (lactoseFree && !meal.isLactoseFree) return false;
    if (vegetarian && !meal.isVegetarian) return false;
    if (vegan && !meal.isVegan) return false;
    return true;
  }

  List<String> toPrefs() =>
      [glutenFree, lactoseFree, vegetarian, vegan].map((b) => b.toString()).toList();

  factory MealFilters.fromPrefs(List<String>? values) {
    bool at(int i) => values != null && values.length > i && values[i] == 'true';
    return MealFilters(glutenFree: at(0), lactoseFree: at(1), vegetarian: at(2), vegan: at(3));
  }

  MealFilters copyWith({bool? glutenFree, bool? lactoseFree, bool? vegetarian, bool? vegan}) {
    return MealFilters(
      glutenFree: glutenFree ?? this.glutenFree,
      lactoseFree: lactoseFree ?? this.lactoseFree,
      vegetarian: vegetarian ?? this.vegetarian,
      vegan: vegan ?? this.vegan,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is MealFilters &&
      other.glutenFree == glutenFree &&
      other.lactoseFree == lactoseFree &&
      other.vegetarian == vegetarian &&
      other.vegan == vegan;

  @override
  int get hashCode => Object.hash(glutenFree, lactoseFree, vegetarian, vegan);
}

enum ImportMode { merge, replace }

class ImportResult {
  final int added, updated, total;
  const ImportResult({required this.added, required this.updated, required this.total});
}

/// Single source of truth for recipes, favourites, filters and onboarding.
class MealStore extends ChangeNotifier {
  MealStore(this._storage, this._prefs);

  static const _prefsFilters = 'filters';
  static const _prefsIsInit = 'isInit';

  final MealStorage _storage;
  final SharedPreferences _prefs;

  MealStorage get storage => _storage;

  List<Meal> _meals = [];
  List<Object?> _unparsedMeals = [];

  /// Favourite ids in the order they were added.
  List<String> _favouriteIds = [];

  /// Favourites whose recipe is no longer in meals.json (e.g. after an older
  /// version replaced all recipes by importing a backup). They used to stay
  /// visible on the favourites tab, so they still do.
  final Map<String, Meal> _orphanFavourites = {};
  List<Object?> _unparsedFavourites = [];

  MealFilters _filters = MealFilters.none;
  bool _loaded = false;
  Object? _loadError;

  bool _hadCorruptFile = false;

  bool get isLoaded => _loaded;
  Object? get loadError => _loadError;

  /// False if loading failed: then nothing may be written, otherwise the
  /// recipes on disk could be overwritten with an incomplete list.
  bool get canWrite => _loaded && _loadError == null;

  /// A data file could not be read and was copied aside (`*.corrupt-<time>`).
  bool get hadCorruptFile => _hadCorruptFile;
  bool get hasSeenIntro => _prefs.getBool(_prefsIsInit) ?? false;
  MealFilters get filters => _filters;

  /// All recipes in storage order, ignoring filters.
  List<Meal> get allMeals => List.unmodifiable(_meals);

  /// Recipes that pass the active dietary filters.
  List<Meal> get visibleMeals => _meals.where(_filters.matches).toList();

  List<Meal> visibleMealsInCategory(String categoryId) =>
      visibleMeals.where((m) => m.categories.contains(categoryId)).toList();

  int countInCategory(String categoryId) =>
      _meals.where((m) => _filters.matches(m) && m.categories.contains(categoryId)).length;

  List<Meal> get favourites {
    final byId = {for (final m in _meals) m.id: m};
    return [
      for (final id in _favouriteIds) ?(byId[id] ?? _orphanFavourites[id]),
    ];
  }

  bool isFavourite(String id) => _favouriteIds.contains(id);

  Meal? mealById(String id) {
    for (final m in _meals) {
      if (m.id == id) return m;
    }
    return _orphanFavourites[id];
  }

  // ------------------------------------------------------------------ load

  Future<void> load() async {
    try {
      await _storage.backupLegacyDataOnce();
      final mealsResult = await _storage.readMeals();
      final favResult = await _storage.readFavourites();
      _hadCorruptFile = mealsResult.corrupt || favResult.corrupt;
      _meals = mealsResult.meals;
      _unparsedMeals = mealsResult.unparsed;
      _unparsedFavourites = favResult.unparsed;

      final dedupChanged = await _splitDuplicateIds(_meals);

      final mealIds = _meals.map((m) => m.id).toSet();
      _favouriteIds = [];
      _orphanFavourites.clear();
      for (final fav in favResult.meals) {
        if (_favouriteIds.contains(fav.id)) continue;
        _favouriteIds.add(fav.id);
        if (!mealIds.contains(fav.id)) _orphanFavourites[fav.id] = fav;
      }
      _filters = MealFilters.fromPrefs(_prefs.getStringList(_prefsFilters));

      if (dedupChanged) await _saveMeals();
      _loadError = null;
    } catch (e, st) {
      debugPrint('Loading recipes failed: $e\n$st');
      _loadError = e;
    }
    _loaded = true;
    notifyListeners();
  }

  /// Old versions derived ids from the title's hash, so two recipes with the
  /// same title shared an id - editing one overwrote the other. Gives every
  /// duplicate after the first the id `<id>_<n>` (and a copy of the picture).
  /// Deterministic, so a backup containing the same recipes gets the same ids.
  Future<bool> _splitDuplicateIds(List<Meal> meals) async {
    final seen = <String>{};
    final taken = meals.map((m) => m.id).toSet();
    var changed = false;
    for (var i = 0; i < meals.length; i++) {
      final meal = meals[i];
      if (seen.add(meal.id)) continue;
      var n = 2;
      while (taken.contains('${meal.id}_$n')) {
        n++;
      }
      final newId = '${meal.id}_$n';
      taken.add(newId);
      seen.add(newId);
      if (!meal.hasNetworkImage) await _storage.copyImage(meal.id, newId);
      meals[i] = meal.copyWith(id: newId);
      changed = true;
    }
    return changed;
  }

  void _ensureWritable() {
    if (!canWrite) {
      throw StateError('Rezepte konnten nicht geladen werden – Änderungen sind gesperrt.');
    }
  }

  // ------------------------------------------------------------ onboarding

  Future<void> completeIntro() async {
    await _prefs.setBool(_prefsIsInit, true);
    notifyListeners();
  }

  // --------------------------------------------------------------- filters

  Future<void> setFilters(MealFilters filters) async {
    if (filters == _filters || !canWrite) return;
    _filters = filters;
    notifyListeners();
    await _prefs.setStringList(_prefsFilters, filters.toPrefs());
  }

  // ----------------------------------------------------------------- CRUD

  /// A fresh id that can never collide with existing recipes.
  String newId() {
    final ids = {..._meals.map((m) => m.id), ..._favouriteIds};
    var candidate = 'r${DateTime.now().microsecondsSinceEpoch}';
    while (ids.contains(candidate)) {
      candidate = '${candidate}x';
    }
    return candidate;
  }

  /// Inserts or updates [meal].
  ///
  /// [image] replaces the local picture; [removeImage] deletes it. A local
  /// picture is only used when the meal has no image URL.
  Future<void> saveMeal(Meal meal, {Uint8List? image, bool removeImage = false}) async {
    _ensureWritable();
    final previousMeals = List.of(_meals);
    final previousOrphans = Map.of(_orphanFavourites);
    if (image != null) {
      await _storage.saveImage(meal.id, image);
      evictImage(meal.id);
    } else if (removeImage) {
      await _storage.deleteImage(meal.id);
      evictImage(meal.id);
    }

    final index = _meals.indexWhere((m) => m.id == meal.id);
    if (index >= 0) {
      _meals[index] = meal;
    } else {
      _meals.add(meal);
    }
    _orphanFavourites.remove(meal.id);
    notifyListeners();
    try {
      await _saveMeals();
      if (isFavourite(meal.id)) await _saveFavourites();
    } catch (_) {
      _meals = previousMeals;
      _orphanFavourites
        ..clear()
        ..addAll(previousOrphans);
      notifyListeners();
      rethrow;
    }
  }

  Future<void> deleteMeal(String id) async {
    _ensureWritable();
    _meals.removeWhere((m) => m.id == id);
    final wasFavourite = _favouriteIds.remove(id);
    _orphanFavourites.remove(id);
    notifyListeners();
    await _saveMeals();
    if (wasFavourite) await _saveFavourites();
    await _storage.deleteImage(id);
    evictImage(id);
  }

  Future<void> toggleFavourite(String id) async {
    if (!canWrite) return;
    if (!_favouriteIds.remove(id)) {
      if (mealById(id) == null) return;
      _favouriteIds.add(id);
    } else {
      _orphanFavourites.remove(id);
    }
    notifyListeners();
    await _saveFavourites();
  }

  Future<void> _saveMeals() => _storage.writeMeals(_meals, _unparsedMeals);

  Future<void> _saveFavourites() =>
      _storage.writeFavourites(favourites, _unparsedFavourites);

  // ---------------------------------------------------------------- images

  /// Bumped whenever a local picture changes so image widgets reload it.
  final Map<String, int> _imageVersions = {};
  int imageVersion(String id) => _imageVersions[id] ?? 0;

  void evictImage(String id) {
    _imageVersions[id] = imageVersion(id) + 1;
    FileImage(_storage.imageFile(id)).evict();
  }

  // -------------------------------------------------------- backup/restore

  String exportJson() => encodeMealList(_meals, _unparsedMeals);

  /// Parses backup contents without changing anything.
  /// Throws [FormatException] if the file is not a recipe backup.
  static List<Meal> parseBackup(String contents) {
    final result = parseMealList(contents);
    if (result.corrupt) {
      throw const FormatException('Die Datei ist keine gültige Rezept-Sicherung.');
    }
    if (result.meals.isEmpty) {
      throw const FormatException('In der Datei wurden keine Rezepte gefunden.');
    }
    return result.meals;
  }

  /// Imports [incoming]. In merge mode existing recipes are kept and recipes
  /// with the same id are updated. Before importing, a safety backup of the
  /// current recipes is written to the backup folder.
  Future<ImportResult> importMeals(List<Meal> incoming, ImportMode mode) async {
    _ensureWritable();
    if (_meals.isNotEmpty) {
      final stamp = DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first;
      await _storage.writeBackup('auto-sicherung-$stamp.json', exportJson());
    }
    // Old backups may contain several recipes with the same id: keep all.
    final incomingList = List.of(incoming);
    await _splitDuplicateIds(incomingList);
    var added = 0, updated = 0;
    final existing = {for (final m in _meals) m.id};
    final deduped = <String, Meal>{for (final m in incomingList) m.id: m};
    if (mode == ImportMode.replace) {
      // Favourites of recipes that are not in the backup stay visible.
      for (final id in _favouriteIds) {
        final current = mealById(id);
        if (!deduped.containsKey(id) && current != null) _orphanFavourites[id] = current;
      }
      _meals = deduped.values.toList();
      _unparsedMeals = [];
      added = _meals.where((m) => !existing.contains(m.id)).length;
      updated = _meals.length - added;
    } else {
      for (final meal in deduped.values) {
        final index = _meals.indexWhere((m) => m.id == meal.id);
        if (index >= 0) {
          _meals[index] = meal;
          updated++;
        } else {
          _meals.add(meal);
          added++;
        }
      }
    }
    for (final m in _meals) {
      _orphanFavourites.remove(m.id);
    }
    notifyListeners();
    await _saveMeals();
    await _saveFavourites();
    return ImportResult(added: added, updated: updated, total: deduped.length);
  }

  /// Decodes raw bytes of a backup file (UTF-8, tolerating a BOM).
  static String decodeBackupBytes(List<int> bytes) {
    var text = utf8.decode(bytes, allowMalformed: true);
    if (text.startsWith('﻿')) text = text.substring(1);
    return text;
  }
}

/// Makes the [MealStore] available to the widget tree.
class MealStoreScope extends InheritedNotifier<MealStore> {
  const MealStoreScope({super.key, required MealStore store, required super.child})
      : super(notifier: store);

  /// Returns the store and rebuilds [context] when it changes.
  static MealStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MealStoreScope>()!.notifier!;

  /// Returns the store without subscribing to changes (for callbacks).
  static MealStore read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<MealStoreScope>()!.notifier!;
}
