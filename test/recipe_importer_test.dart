import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meal_app_flutter/data/recipe_importer.dart';

String page(Object ldJson, {String head = ''}) => '''
<!doctype html><html><head>$head
<script type="application/ld+json">${jsonEncode(ldJson)}</script>
</head><body><h1>Seite</h1></body></html>''';

final zjUri = Uri.parse('https://www.zuckerjagdwurst.com/de/rezepte/test-rezept');
final otherUri = Uri.parse('https://example.org/rezept/42');

void main() {
  group('JSON-LD', () {
    test('Zucker & Jagdwurst structure (Recipe at top level)', () {
      final html = page({
        '@context': 'https://schema.org',
        '@type': 'Recipe',
        'name': 'Spitzkohl aus dem Ofen mit Püree',
        'image': ['https://assets.example.com/a.jpg', 'https://assets.example.com/b.jpg'],
        'totalTime': 'PT80M',
        'recipeIngredient': ['Für den Kohl:', '1 Spitzkohl', '4 EL Olivenöl', '0.5 TL Chili'],
        'recipeInstructions': [
          {'@type': 'HowToStep', 'text': 'Den Ofen vorheizen.'},
          {'@type': 'HowToStep', 'text': 'Kohl &amp; Zwiebeln   schneiden.'},
        ],
      });
      final r = parseRecipeHtml(html, zjUri)!;
      expect(r.title, 'Spitzkohl aus dem Ofen mit Püree');
      expect(r.imageUrl, 'https://assets.example.com/a.jpg');
      expect(r.duration, 80);
      expect(r.ingredients, ['Für den Kohl:', '1 Spitzkohl', '4 EL Olivenöl', '0.5 TL Chili']);
      expect(r.steps, ['Den Ofen vorheizen.', 'Kohl & Zwiebeln schneiden.']);
      expect(r.categories, ['c12']);
      expect(r.isVegan, isTrue);
      expect(r.isVegetarian, isTrue);
      expect(r.isLactoseFree, isTrue);
    });

    test('@graph, sections, prep+cook time, diets, relative image', () {
      final html = page({
        '@context': 'https://schema.org',
        '@graph': [
          {'@type': 'WebPage', 'name': 'Nicht das Rezept'},
          {
            '@type': ['Recipe', 'NewsArticle'],
            'name': 'Käsespätzle',
            'image': {'@type': 'ImageObject', 'url': '/img/spaetzle.jpg'},
            'prepTime': 'PT20M',
            'cookTime': 'PT1H',
            'suitableForDiet': 'https://schema.org/VegetarianDiet',
            'recipeIngredient': ['500 g Mehl', ' ', '5 Eier'],
            'recipeInstructions': [
              {
                '@type': 'HowToSection',
                'name': 'Teig',
                'itemListElement': [
                  {'@type': 'HowToStep', 'text': 'Mehl und Eier verrühren.'},
                ],
              },
              {
                '@type': 'HowToSection',
                'name': 'Fertigstellen',
                'itemListElement': [
                  {'@type': 'HowToStep', 'text': '<p>Käse unterheben.</p>'},
                ],
              },
            ],
          },
        ],
      });
      final r = parseRecipeHtml(html, otherUri)!;
      expect(r.title, 'Käsespätzle');
      expect(r.imageUrl, 'https://example.org/img/spaetzle.jpg');
      expect(r.duration, 80);
      expect(r.ingredients, ['500 g Mehl', '5 Eier']);
      expect(r.steps, ['Mehl und Eier verrühren.', 'Käse unterheben.']);
      expect(r.categories, isEmpty);
      expect(r.isVegetarian, isTrue);
      expect(r.isVegan, isFalse);
    });

    test('instructions as one string, og:image fallback', () {
      final html = page(
        [
          {'@type': 'Organization', 'name': 'X'},
          {
            '@type': 'Recipe',
            'name': 'Tee',
            'recipeInstructions': 'Wasser kochen.\nTeebeutel rein.\n\nZiehen lassen.',
          },
        ],
        head: '<meta property="og:image" content="https://example.org/og.jpg">',
      );
      final r = parseRecipeHtml(html, otherUri)!;
      expect(r.steps, ['Wasser kochen.', 'Teebeutel rein.', 'Ziehen lassen.']);
      expect(r.imageUrl, 'https://example.org/og.jpg');
      expect(r.duration, 0);
    });

    test('broken JSON-LD blocks are skipped', () {
      const html = '<script type="application/ld+json">{ kaputt </script>'
          '<script type="application/ld+json">{"@type":"Recipe","name":"OK"}</script>';
      expect(parseRecipeHtml(html, otherUri)!.title, 'OK');
    });

    test('pages without recipe return null', () {
      expect(parseRecipeHtml('<html><body>Hallo</body></html>', otherUri), isNull);
      expect(parseRecipeHtml(page({'@type': 'Article', 'name': 'News'}), otherUri), isNull);
    });
  });

  test('old Zucker & Jagdwurst markup still works as fallback', () {
    const html = '''
<span class="border-module--text--yNYGU">Erdnussbutter-Kuchen</span>
<div class="header-module--image--Sfehh"><picture><img data-src="https://x.de/k.jpg"></picture></div>
<div class="card-module--infos--GVz7U"><div>4 Stück</div><div>15 Min + 45 Min</div></div>
<div class="card-module--ingredients--QK-on"><ul><li>200 g Mehl</li><li>Erdnussbutter</li></ul></div>
<div class="card-module--instructions--eTJjd"><ol><li>Mischen</li><li>Backen</li></ol></div>''';
    final r = parseRecipeHtml(html, Uri.parse('https://www.zuckerundjagdwurst.de/rezepte/x'))!;
    expect(r.title, 'Erdnussbutter-Kuchen');
    expect(r.imageUrl, 'https://x.de/k.jpg');
    expect(r.duration, 60);
    expect(r.ingredients, ['200 g Mehl', 'Erdnussbutter']);
    expect(r.steps, ['Mischen', 'Backen']);
    expect(r.categories, ['c12']);
  });

  test('ISO-8601 durations', () {
    expect(parseIsoDurationMinutes('PT1H30M'), 90);
    expect(parseIsoDurationMinutes('PT45M'), 45);
    expect(parseIsoDurationMinutes('P0DT0H20M'), 20);
    expect(parseIsoDurationMinutes('P1D'), 1440);
    expect(parseIsoDurationMinutes('PT10M40S'), 11);
    expect(parseIsoDurationMinutes('20 Minuten'), 0);
    expect(parseIsoDurationMinutes(null), 0);
  });

  test('URL input parsing', () {
    expect(parseRecipeUrl('  https://example.org/a  ').toString(), 'https://example.org/a');
    expect(parseRecipeUrl('www.example.org/a').toString(), 'https://www.example.org/a');
    expect(parseRecipeUrl('Schau mal: https://example.org/r?id=1 lecker!').toString(),
        'https://example.org/r?id=1');
    expect(parseRecipeUrl(''), isNull);
    expect(parseRecipeUrl('kein link'), isNull);
    expect(parseRecipeUrl('ftp://example.org/a'), isNull);
  });

  group('fetchRecipe', () {
    test('decodes UTF-8 even without charset header', () async {
      final body = utf8.encode(page({'@type': 'Recipe', 'name': 'Grießbrei mit Äpfeln'}));
      final client = MockClient((_) async => http.Response.bytes(body, 200,
          headers: {'content-type': 'text/html'}));
      final r = await fetchRecipe(otherUri, client: client);
      expect(r.title, 'Grießbrei mit Äpfeln');
    });

    test('reports HTTP errors and missing recipes', () async {
      final notFound = MockClient((_) async => http.Response('nope', 404));
      expect(fetchRecipe(otherUri, client: notFound), throwsA(isA<RecipeImportException>()));
      final noRecipe = MockClient((_) async => http.Response('<html></html>', 200));
      expect(fetchRecipe(otherUri, client: noRecipe), throwsA(isA<RecipeImportException>()));
      final offline = MockClient((_) async => throw http.ClientException('offline'));
      expect(fetchRecipe(otherUri, client: offline), throwsA(isA<RecipeImportException>()));
    });
  });

  test('imported recipe converts to a meal', () {
    const r = ImportedRecipe(title: 'A', ingredients: ['x'], duration: 5, isVegan: true);
    final meal = r.toMeal('id1');
    expect(meal.id, 'id1');
    expect(meal.duration, 5);
    expect(meal.isVegan, isTrue);
    expect(meal.imageUrl, isNull);
  });
}
