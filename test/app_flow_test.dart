import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_app_flutter/data/meal_store.dart';
import 'package:meal_app_flutter/main.dart';
import 'package:meal_app_flutter/screens/edit_meal_screen.dart';

import 'helpers.dart';

void main() {
  late TestEnv env;

  setUp(() => env = TestEnv.create());
  tearDown(() => env.dispose());

  /// Taps the app bar back button (pageBack() only knows the English tooltip).
  Future<void> back(WidgetTester tester) async {
    await tester.tap(find.byType(BackButton).last);
    await tester.pumpAndSettle();
  }

  /// Lets real file IO finish, then renders.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Future<MealStore> pumpApp(WidgetTester tester, {Map<String, Object> prefs = const {'isInit': true}}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final store = (await tester.runAsync(() => env.store(prefs: prefs)))!;
    await tester.pumpWidget(MealsApp(store: store));
    await tester.pumpAndSettle();
    return store;
  }

  testWidgets('first start shows intro, then home', (tester) async {
    final store = await pumpApp(tester, prefs: {});
    expect(find.text('Janinas Kochbuch'), findsOneWidget);
    await tester.tap(find.text('Weiter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Weiter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Los geht\'s'));
    await settle(tester);
    expect(store.hasSeenIntro, isTrue);
    expect(find.text('Kategorien'), findsWidgets);
    expect(find.text('Nudeln'), findsOneWidget);
  });

  testWidgets('legacy data shows up in categories, list, favourites and detail', (tester) async {
    env.writeLegacyMeals([
      legacyMealJson('m1', 'Spaghetti Napoli', categories: ['c2', 'c1'], vegan: true, vegetarian: true),
      legacyMealJson('m2', 'Kartoffelauflauf', categories: ['c5']),
    ]);
    env.writeLegacyFavourites([legacyMealJson('m2', 'Kartoffelauflauf', categories: ['c5'])]);
    await pumpApp(tester);

    // Category tile with count.
    expect(find.text('Nudeln'), findsOneWidget);
    expect(find.text('1 Rezept'), findsWidgets);
    await tester.tap(find.text('Nudeln'));
    await tester.pumpAndSettle();
    expect(find.text('Spaghetti Napoli'), findsOneWidget);
    expect(find.text('Kartoffelauflauf'), findsNothing);

    // Detail screen.
    await tester.tap(find.text('Spaghetti Napoli'));
    await tester.pumpAndSettle();
    expect(find.text('Zutaten'), findsOneWidget);
    expect(find.text('1 Zwiebel'), findsOneWidget);
    expect(find.text('Vegan'), findsWidgets);
    await tester.tap(find.byTooltip('Zu Favoriten hinzufügen').last);
    await settle(tester);
    expect(find.byTooltip('Aus Favoriten entfernen'), findsWidgets);
    expect(env.readFavJson().map((m) => m['id']), ['m2', 'm1']);

    // Favourites tab.
    await back(tester);
    await back(tester);
    await tester.tap(find.text('Favoriten'));
    await tester.pumpAndSettle();
    expect(find.text('Kartoffelauflauf'), findsOneWidget);
    expect(find.text('Spaghetti Napoli'), findsOneWidget);
  });

  testWidgets('search and filters on the recipe tab', (tester) async {
    env.writeLegacyMeals([
      legacyMealJson('a', 'Linsensuppe', vegan: true, vegetarian: true),
      legacyMealJson('b', 'Gulasch'),
    ]);
    final store = await pumpApp(tester);
    await tester.tap(find.text('Rezepte'));
    await tester.pumpAndSettle();
    expect(find.text('Linsensuppe'), findsOneWidget);
    expect(find.text('Gulasch'), findsOneWidget);

    await tester.tap(find.byTooltip('Suchen'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'linsen');
    await tester.pumpAndSettle();
    expect(find.text('Linsensuppe'), findsOneWidget);
    expect(find.text('Gulasch'), findsNothing);
    await tester.enterText(find.byType(TextField), 'pizza');
    await tester.pumpAndSettle();
    expect(find.text('Linsensuppe'), findsNothing);
    expect(find.text('Gulasch'), findsNothing);
    await tester.tap(find.byTooltip('Suche schließen'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Filter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vegan'));
    await settle(tester);
    expect(store.filters.vegan, isTrue);
    await back(tester);
    expect(find.text('Gulasch'), findsNothing);
    expect(find.text('1 Rezept durch Filter ausgeblendet'), findsOneWidget);
    await tester.tap(find.text('Aufheben'));
    await settle(tester);
    expect(find.text('Gulasch'), findsOneWidget);
  });

  testWidgets('create a recipe with validation, then edit and delete it', (tester) async {
    env.writeLegacyMeals([]);
    final store = await pumpApp(tester);

    await tester.tap(find.text('Neues Rezept'));
    await tester.pumpAndSettle();
    expect(find.byType(EditMealScreen), findsOneWidget);

    // Title is required.
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(find.text('Bitte gib einen Titel ein'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Titel *'), 'Pfannkuchen');
    await tester.enterText(find.widgetWithText(TextFormField, 'Dauer'), '25');
    await tester.enterText(find.widgetWithText(TextField, 'z. B. 200 g Mehl'), '250 g Mehl');
    final stepField = find.widgetWithText(TextField, 'Schritt 1');
    await tester.scrollUntilVisible(stepField, 200, scrollable: find.byType(Scrollable).first);
    await tester.enterText(stepField, 'Teig rühren');
    await tester.scrollUntilVisible(find.text('Frühstück'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Frühstück'));
    await tester.tap(find.text('Vegan'));
    await tester.pump();
    await tester.tap(find.text('Speichern'));
    await settle(tester);

    final saved = store.allMeals.single;
    expect(saved.title, 'Pfannkuchen');
    expect(saved.duration, 25);
    expect(saved.ingredients, ['250 g Mehl']);
    expect(saved.steps, ['Teig rühren']);
    expect(saved.categories, ['c7']);
    expect(saved.isVegan && saved.isVegetarian, isTrue);
    parseLikeVersion181(env.readMealsJson().single as Map<String, dynamic>);

    // We land on the detail screen.
    expect(find.text('Zubereitung'), findsOneWidget);
    expect(find.text('Teig rühren'), findsOneWidget);

    // Edit.
    await tester.tap(find.byTooltip('Bearbeiten'));
    await tester.pumpAndSettle();
    expect(find.text('Rezept bearbeiten'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Titel *'), 'Omas Pfannkuchen');
    await tester.tap(find.text('Speichern'));
    await settle(tester);
    expect(store.allMeals.single.title, 'Omas Pfannkuchen');
    expect(store.allMeals.single.id, saved.id);
    expect(find.text('Omas Pfannkuchen'), findsWidgets);

    // Delete.
    await tester.tap(find.byTooltip('Weitere Aktionen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Löschen'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Löschen'));
    await settle(tester);
    expect(store.allMeals, isEmpty);
    expect(env.readMealsJson(), isEmpty);
  });

  testWidgets('leaving the editor with changes asks before discarding', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Neues Rezept'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Titel *'), 'Halb fertig');
    await back(tester);
    expect(find.text('Änderungen verwerfen?'), findsOneWidget);
    await tester.tap(find.text('Weiter bearbeiten'));
    await tester.pumpAndSettle();
    expect(find.byType(EditMealScreen), findsOneWidget);
    await back(tester);
    await tester.tap(find.text('Verwerfen'));
    await tester.pumpAndSettle();
    expect(find.byType(EditMealScreen), findsNothing);
  });

  test('pasted lines are split and cleaned', () {
    expect(splitPastedLines('- 200 g Mehl\n• 2 Eier\n\n3) Milch\n1. Salz\r\nZucker  '),
        ['200 g Mehl', '2 Eier', 'Milch', 'Salz', 'Zucker']);
  });
}
