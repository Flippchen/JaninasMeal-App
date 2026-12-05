import 'dart:convert';
import 'dart:io';

import 'package:meal_app_flutter/data/meal_storage.dart';
import 'package:meal_app_flutter/data/meal_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A meal exactly as version 1.8.1 wrote it to meals.json.
Map<String, dynamic> legacyMealJson(String id, String title,
        {String? imageUrl,
        List<String> categories = const ['c2'],
        bool vegan = false,
        bool vegetarian = false,
        bool glutenFree = false,
        bool lactoseFree = false,
        String complexity = 'Complexity.simple',
        String affordability = 'Affordability.affordable',
        int duration = 20}) =>
    {
      'id': id,
      'title': title,
      'imageUrl': imageUrl,
      'categories': categories,
      'ingredients': ['1 Zwiebel', '200 g Nudeln'],
      'steps': ['Kochen', 'Essen'],
      'duration': duration,
      'complexity': complexity,
      'affordability': affordability,
      'isGlutenFree': glutenFree,
      'isLactoseFree': lactoseFree,
      'isVegan': vegan,
      'isVegetarian': vegetarian,
    };

class TestEnv {
  TestEnv(this.root)
      : docs = Directory('${root.path}/docs')..createSync(recursive: true),
        external = Directory('${root.path}/external')..createSync(recursive: true);

  final Directory root, docs, external;

  static TestEnv create() => TestEnv(Directory.systemTemp.createTempSync('meals_test_'));

  void dispose() => root.deleteSync(recursive: true);

  File get mealsFile => File('${docs.path}/meals.json');
  File get favFile => File('${docs.path}/fav.json');

  void writeLegacyMeals(List<Map<String, dynamic>> meals) =>
      mealsFile.writeAsStringSync(jsonEncode(meals));

  /// 1.8.1 wrote favourites as `[${objects.join(",")}]` of full meal JSON.
  void writeLegacyFavourites(List<Map<String, dynamic>> meals) =>
      favFile.writeAsStringSync('[${meals.map(jsonEncode).join(",")}]');

  List<dynamic> readMealsJson() => jsonDecode(mealsFile.readAsStringSync()) as List;
  List<dynamic> readFavJson() => jsonDecode(favFile.readAsStringSync()) as List;

  MealStorage storage({String seed = '[]'}) => MealStorage(
        documentsDir: docs,
        imagesDir: external,
        loadSeed: () async => seed,
      );

  Future<MealStore> store({Map<String, Object> prefs = const {}, String seed = '[]'}) async {
    SharedPreferences.setMockInitialValues(prefs);
    final s = MealStore(storage(seed: seed), await SharedPreferences.getInstance());
    await s.load();
    return s;
  }
}

/// Mirrors Meal.fromJson of version 1.8.1 (strict casts, enum via toString).
/// Data written by the new version must still be readable by it, so that the
/// files stay compatible in both directions.
void parseLikeVersion181(Map<String, dynamic> decode) {
  decode['id'] as String;
  decode['title'] as String;
  decode['imageUrl'] as String?;
  (decode['categories'] as List).map((item) => item as String).toList();
  (decode['ingredients'] as List).map((item) => item as String).toList();
  (decode['steps'] as List).map((item) => item as String).toList();
  decode['duration'] as int;
  const complexities = ['Complexity.simple', 'Complexity.challenging', 'Complexity.hard'];
  const prices = ['Affordability.affordable', 'Affordability.pricey', 'Affordability.luxurious'];
  if (!complexities.contains(decode['complexity'])) throw StateError('complexity');
  if (!prices.contains(decode['affordability'])) throw StateError('affordability');
  decode['isGlutenFree'] as bool;
  decode['isLactoseFree'] as bool;
  decode['isVegan'] as bool;
  decode['isVegetarian'] as bool;
}
