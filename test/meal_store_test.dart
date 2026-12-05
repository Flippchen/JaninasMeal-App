import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:meal_app_flutter/data/meal_storage.dart';
import 'package:meal_app_flutter/data/meal_store.dart';
import 'package:meal_app_flutter/models/meal.dart';

import 'helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late TestEnv env;

  setUp(() => env = TestEnv.create());
  tearDown(() => env.dispose());

  group('first start', () {
    test('seeds meals.json from the bundled recipes', () async {
      final seed = File('assets/meals.json').readAsStringSync();
      final store = await env.store(seed: seed);
      expect(store.allMeals, isNotEmpty);
      expect(env.mealsFile.readAsStringSync(), seed);
      expect(store.hasSeenIntro, isFalse);
      expect(store.favourites, isEmpty);
    });

    test('intro completion is stored under the legacy isInit key', () async {
      final store = await env.store();
      await store.completeIntro();
      final again = await env.store(prefs: {'isInit': true});
      expect(again.hasSeenIntro, isTrue);
    });
  });

  group('upgrade from 1.8.1 data', () {
    test('loads recipes, favourites and filters written by the old version', () async {
      env.writeLegacyMeals([
        legacyMealJson('m1', 'Spaghetti', vegan: true, vegetarian: true),
        legacyMealJson('-98765', 'Omas Kuchen', categories: ['c4']),
      ]);
      env.writeLegacyFavourites([legacyMealJson('-98765', 'Omas Kuchen', categories: ['c4'])]);
      final store = await env.store(prefs: {
        'isInit': true,
        'filters': ['false', 'false', 'false', 'true'],
      });

      expect(store.allMeals.map((m) => m.title), ['Spaghetti', 'Omas Kuchen']);
      expect(store.hasSeenIntro, isTrue);
      expect(store.filters.vegan, isTrue);
      expect(store.visibleMeals.map((m) => m.id), ['m1']);
      expect(store.isFavourite('-98765'), isTrue);
      expect(store.favourites.single.title, 'Omas Kuchen');
    });

    test('backs up the original files once, before writing anything', () async {
      env.writeLegacyMeals([legacyMealJson('a', 'A')]);
      env.writeLegacyFavourites([legacyMealJson('a', 'A')]);
      final originalMeals = env.mealsFile.readAsStringSync();
      final originalFav = env.favFile.readAsStringSync();

      final store = await env.store();
      await store.deleteMeal('a');

      expect(File('${env.mealsFile.path}.pre-1.9.bak').readAsStringSync(), originalMeals);
      expect(File('${env.favFile.path}.pre-1.9.bak').readAsStringSync(), originalFav);

      // A second start does not overwrite the backup.
      await env.store();
      expect(File('${env.mealsFile.path}.pre-1.9.bak').readAsStringSync(), originalMeals);
    });

    test('an empty fav.json (as created by 1.8.1) is fine', () async {
      env.writeLegacyMeals([legacyMealJson('a', 'A')]);
      env.favFile.writeAsStringSync('');
      final store = await env.store();
      expect(store.favourites, isEmpty);
      expect(store.loadError, isNull);
    });

    test('an empty meals.json does not crash', () async {
      env.mealsFile.writeAsStringSync('');
      final store = await env.store();
      expect(store.allMeals, isEmpty);
      expect(store.loadError, isNull);
    });

    test('favourites show the current version of an edited recipe', () async {
      env.writeLegacyMeals([legacyMealJson('a', 'Neuer Titel')]);
      env.writeLegacyFavourites([legacyMealJson('a', 'Alter Titel')]);
      final store = await env.store();
      expect(store.favourites.single.title, 'Neuer Titel');
    });

    test('favourites whose recipe is gone stay visible and are kept on save', () async {
      env.writeLegacyMeals([legacyMealJson('a', 'A')]);
      env.writeLegacyFavourites([legacyMealJson('gone', 'Verwaist')]);
      final store = await env.store();
      expect(store.favourites.single.title, 'Verwaist');
      expect(store.mealById('gone'), isNotNull);

      await store.toggleFavourite('a');
      expect(env.readFavJson().map((m) => m['id']), ['gone', 'a']);
    });

    test('duplicate ids from title hashing are split, pictures copied', () async {
      env.writeLegacyMeals([
        legacyMealJson('111', 'Suppe'),
        legacyMealJson('111', 'Suppe'),
        legacyMealJson('222', 'Brot', imageUrl: 'https://example.com/x.jpg'),
        legacyMealJson('222', 'Brot', imageUrl: 'https://example.com/x.jpg'),
      ]);
      File('${env.external.path}/111.jpg').writeAsBytesSync([1, 2, 3]);
      final store = await env.store();

      expect(store.allMeals.map((m) => m.id), ['111', '111_2', '222', '222_2']);
      expect(File('${env.external.path}/111_2.jpg').readAsBytesSync(), [1, 2, 3]);
      expect(File('${env.external.path}/222_2.jpg').existsSync(), isFalse);
      expect(env.readMealsJson().map((m) => m['id']), ['111', '111_2', '222', '222_2']);
    });

    test('entries that cannot be parsed are preserved verbatim', () async {
      env.mealsFile.writeAsStringSync(jsonEncode([
        legacyMealJson('a', 'A'),
        {'title': 'kaputt ohne id', 'extra': 1},
      ]));
      final store = await env.store();
      expect(store.allMeals.length, 1);
      await store.saveMeal(store.allMeals.single.copyWith(title: 'A2'));
      final written = env.readMealsJson();
      expect(written.length, 2);
      expect(written[1], {'title': 'kaputt ohne id', 'extra': 1});
    });

    test('a corrupt meals.json is copied aside before anything else happens', () async {
      env.mealsFile.writeAsStringSync('[{"id": "a", "title": "A"');
      final store = await env.store();
      expect(store.allMeals, isEmpty);
      final corrupt = env.docs.listSync().whereType<File>().where((f) => f.path.contains('.corrupt-'));
      expect(corrupt.single.readAsStringSync(), '[{"id": "a", "title": "A"');
    });

    test('filters from old prefs, including missing/short lists', () async {
      expect(MealFilters.fromPrefs(null), MealFilters.none);
      expect(MealFilters.fromPrefs(['true']), const MealFilters(glutenFree: true));
      expect(
        MealFilters.fromPrefs(['false', 'true', 'true', 'false']),
        const MealFilters(lactoseFree: true, vegetarian: true),
      );
      expect(const MealFilters(vegan: true).toPrefs(), ['false', 'false', 'false', 'true']);
    });
  });

  group('editing', () {
    test('everything written stays readable by version 1.8.1', () async {
      env.writeLegacyMeals([legacyMealJson('a', 'A')]);
      final store = await env.store();
      final meal = Meal.fromJson(legacyMealJson(store.newId(), 'Neu'))
          .copyWith(complexity: Complexity.challenging, imageUrl: () => null);
      await store.saveMeal(meal);
      await store.toggleFavourite(meal.id);
      for (final m in [...env.readMealsJson(), ...env.readFavJson()]) {
        parseLikeVersion181(m as Map<String, dynamic>);
      }
      expect(env.readMealsJson().last['complexity'], 'Complexity.challenging');
    });

    test('new ids are unique', () async {
      final store = await env.store();
      final ids = <String>{};
      for (var i = 0; i < 20; i++) {
        final id = store.newId();
        expect(ids.add(id), isTrue);
        await store.saveMeal(Meal.fromJson(legacyMealJson(id, 'Gleicher Titel')));
      }
      expect(store.allMeals.length, 20);
    });

    test('updating a favourite updates fav.json too', () async {
      env.writeLegacyMeals([legacyMealJson('a', 'A')]);
      final store = await env.store();
      await store.toggleFavourite('a');
      await store.saveMeal(store.mealById('a')!.copyWith(title: 'B'));
      expect(env.readFavJson().single['title'], 'B');
      expect(env.readMealsJson().single['title'], 'B');
    });

    test('pictures are saved as <id>.jpg and removed with the recipe', () async {
      final store = await env.store();
      final meal = Meal.fromJson(legacyMealJson('p1', 'Mit Bild'));
      await store.saveMeal(meal, image: Uint8List.fromList([9, 9]));
      final file = File('${env.external.path}/p1.jpg');
      expect(file.readAsBytesSync(), [9, 9]);

      await store.saveMeal(meal, removeImage: true);
      expect(file.existsSync(), isFalse);

      await store.saveMeal(meal, image: Uint8List.fromList([1]));
      await store.toggleFavourite('p1');
      await store.deleteMeal('p1');
      expect(file.existsSync(), isFalse);
      expect(store.allMeals, isEmpty);
      expect(env.readFavJson(), isEmpty);
    });

    test('no temp files are left behind', () async {
      final store = await env.store();
      await Future.wait([
        for (var i = 0; i < 10; i++)
          store.saveMeal(Meal.fromJson(legacyMealJson('id$i', 'R$i'))),
      ]);
      expect(env.readMealsJson().length, 10);
      expect(env.docs.listSync().where((f) => f.path.endsWith('.tmp')), isEmpty);
    });

    test('toggle favourite', () async {
      env.writeLegacyMeals([legacyMealJson('a', 'A')]);
      final store = await env.store();
      await store.toggleFavourite('a');
      expect(store.isFavourite('a'), isTrue);
      await store.toggleFavourite('a');
      expect(store.isFavourite('a'), isFalse);
      expect(env.readFavJson(), isEmpty);
      await store.toggleFavourite('does-not-exist');
      expect(store.favourites, isEmpty);
    });

    test('category counts respect filters', () async {
      env.writeLegacyMeals([
        legacyMealJson('a', 'A', categories: ['c2'], vegan: true),
        legacyMealJson('b', 'B', categories: ['c2', 'c5']),
      ]);
      final store = await env.store();
      expect(store.countInCategory('c2'), 2);
      await store.setFilters(const MealFilters(vegan: true));
      expect(store.countInCategory('c2'), 1);
      expect(store.countInCategory('c5'), 0);
    });
  });

  group('safety (review findings)', () {
    test('old backups with duplicate ids keep every recipe (replace)', () async {
      env.writeLegacyMeals([legacyMealJson('x', 'X')]);
      final store = await env.store();
      final backup = MealStore.parseBackup(jsonEncode([
        legacyMealJson('42', 'Pfannkuchen A'),
        legacyMealJson('42', 'Pfannkuchen B'),
      ]));
      final r = await store.importMeals(backup, ImportMode.replace);
      expect(r.total, 2);
      expect(store.allMeals.map((m) => m.title), ['Pfannkuchen A', 'Pfannkuchen B']);
      expect(store.allMeals.map((m) => m.id), ['42', '42_2']);
    });

    test('merging an old backup after the id migration overwrites nothing wrongly', () async {
      env.writeLegacyMeals([legacyMealJson('42', 'A'), legacyMealJson('42', 'B')]);
      final store = await env.store();
      expect(store.allMeals.map((m) => m.id), ['42', '42_2']);
      final backup = MealStore.parseBackup(
          jsonEncode([legacyMealJson('42', 'A'), legacyMealJson('42', 'B')]));
      await store.importMeals(backup, ImportMode.merge);
      expect(store.allMeals.map((m) => '${m.id}:${m.title}'), ['42:A', '42_2:B']);
    });

    test('merge also writes a safety backup first', () async {
      env.writeLegacyMeals([legacyMealJson('a', 'A')]);
      final store = await env.store();
      await store.importMeals([Meal.fromJson(legacyMealJson('b', 'B'))], ImportMode.merge);
      final backups = await store.storage.listBackups();
      expect(backups.single.path, contains('auto-sicherung-'));
    });

    test('fav.json cut off inside an umlaut is preserved, recipes stay writable', () async {
      env.writeLegacyMeals([legacyMealJson('a', 'A')]);
      final bytes = utf8.encode('[{"id":"a","title":"Kä');
      env.favFile.writeAsBytesSync(bytes.sublist(0, bytes.length - 1));
      final store = await env.store();
      expect(store.loadError, isNull);
      expect(store.hadCorruptFile, isTrue);
      expect(store.allMeals.single.title, 'A');
      final copies = env.docs.listSync().where((f) => f.path.contains('fav.json.corrupt-'));
      expect(copies, hasLength(1));
    });

    test('when loading fails, nothing can be written', () async {
      env.writeLegacyMeals([legacyMealJson('a', 'A')]);
      // A directory where meals.json should be makes reading throw.
      env.mealsFile.deleteSync();
      Directory(env.mealsFile.path).createSync();
      final store = await env.store();
      expect(store.loadError, isNotNull);
      expect(store.canWrite, isFalse);
      expect(() => store.saveMeal(Meal.fromJson(legacyMealJson('n', 'Neu'))),
          throwsStateError);
      expect(() => store.deleteMeal('a'), throwsStateError);
      expect(() => store.importMeals([], ImportMode.replace), throwsStateError);
      await store.toggleFavourite('a');
      await store.setFilters(const MealFilters(vegan: true));
      expect(store.filters, MealFilters.none);
      expect(Directory(env.mealsFile.path).existsSync(), isTrue);
    });

    test('a failed write rolls the in-memory change back', () async {
      env.writeLegacyMeals([legacyMealJson('a', 'A')]);
      final store = await env.store();
      // Make the next write fail: block the temp file path with a directory.
      Directory('${env.mealsFile.path}.tmp').createSync();
      await expectLater(
          store.saveMeal(store.mealById('a')!.copyWith(title: 'B')), throwsA(anything));
      expect(store.mealById('a')!.title, 'A');
      expect(env.readMealsJson().single['title'], 'A');
    });

    test('backups can never overwrite or list the data files', () async {
      final storage = env.storage();
      // Simulate the no-external-storage fallback where both share a folder.
      final shared = MealStorage(
          documentsDir: env.docs, imagesDir: env.docs, loadSeed: () async => '[]');
      env.writeLegacyMeals([legacyMealJson('a', 'A')]);
      env.writeLegacyFavourites([legacyMealJson('a', 'A')]);
      final favBefore = env.favFile.readAsStringSync();
      final written = await shared.writeBackup('fav.json', '[]');
      expect(written.path, endsWith('sicherung-fav.json'));
      expect(env.favFile.readAsStringSync(), favBefore);
      final listed = (await shared.listBackups()).map((f) => f.uri.pathSegments.last);
      expect(listed, isNot(contains('meals.json')));
      expect(listed, isNot(contains('fav.json')));
      expect(storage, isNotNull);
    });

    test('pictures are written atomically (no temp file left)', () async {
      final store = await env.store();
      await store.saveMeal(Meal.fromJson(legacyMealJson('p', 'P')),
          image: Uint8List.fromList([1, 2]));
      expect(env.external.listSync().map((f) => f.uri.pathSegments.last), ['p.jpg']);
    });
  });

  group('backup & restore', () {
    test('export produces the legacy backup format', () async {
      env.writeLegacyMeals([legacyMealJson('a', 'A'), legacyMealJson('b', 'B')]);
      final store = await env.store();
      final exported = jsonDecode(store.exportJson()) as List;
      expect(exported, [legacyMealJson('a', 'A'), legacyMealJson('b', 'B')]);
    });

    test('old backups (written by 1.8.1) can be parsed', () {
      final backup = '[${[legacyMealJson('a', 'A')].map(jsonEncode).join(',')}]';
      expect(MealStore.parseBackup(backup).single.title, 'A');
      expect(MealStore.decodeBackupBytes([0xEF, 0xBB, 0xBF, ...utf8.encode('[]')]), '[]');
    });

    test('invalid backups are rejected without touching data', () async {
      env.writeLegacyMeals([legacyMealJson('a', 'A')]);
      final before = env.mealsFile.readAsStringSync();
      expect(() => MealStore.parseBackup('not json'), throwsFormatException);
      expect(() => MealStore.parseBackup('{"a": 1}'), throwsFormatException);
      expect(() => MealStore.parseBackup('[]'), throwsFormatException);
      expect(env.mealsFile.readAsStringSync(), before);
    });

    test('merge keeps existing recipes and updates matching ids', () async {
      env.writeLegacyMeals([legacyMealJson('a', 'A'), legacyMealJson('b', 'B')]);
      final store = await env.store();
      final result = await store.importMeals([
        Meal.fromJson(legacyMealJson('b', 'B neu')),
        Meal.fromJson(legacyMealJson('c', 'C')),
      ], ImportMode.merge);
      expect(result.added, 1);
      expect(result.updated, 1);
      expect(store.allMeals.map((m) => m.title), ['A', 'B neu', 'C']);
      expect(env.readMealsJson().length, 3);
    });

    test('replace writes a safety backup and keeps favourites visible', () async {
      env.writeLegacyMeals([legacyMealJson('a', 'A'), legacyMealJson('b', 'B')]);
      env.writeLegacyFavourites([legacyMealJson('a', 'A')]);
      final store = await env.store();
      await store.importMeals([Meal.fromJson(legacyMealJson('c', 'C'))], ImportMode.replace);

      expect(store.allMeals.map((m) => m.id), ['c']);
      expect(store.favourites.single.id, 'a');
      expect(env.readFavJson().single['id'], 'a');
      final backups = await store.storage.listBackups();
      expect(backups.single.path, contains('auto-sicherung-'));
      expect((jsonDecode(backups.single.readAsStringSync()) as List).length, 2);
    });

    test('backups exported to the app folder by 1.8.1 are listed', () async {
      File('${env.external.path}/meineRezepte.json').writeAsStringSync('[]');
      File('${env.external.path}/123.jpg').writeAsBytesSync([1]);
      final store = await env.store();
      final list = await store.storage.listBackups();
      expect(list.map((f) => f.uri.pathSegments.last), ['meineRezepte.json']);
    });
  });
}
