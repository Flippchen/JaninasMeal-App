import 'dart:convert';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;

import '../models/meal.dart';

class RecipeImportException implements Exception {
  final String message;
  const RecipeImportException(this.message);
  @override
  String toString() => message;
}

/// A recipe read from a web page, not yet saved.
class ImportedRecipe {
  final String title;
  final String? imageUrl;
  final List<String> ingredients, steps, categories;
  final int duration;
  final bool isVegan, isVegetarian, isGlutenFree, isLactoseFree;

  const ImportedRecipe({
    required this.title,
    this.imageUrl,
    this.ingredients = const [],
    this.steps = const [],
    this.categories = const [],
    this.duration = 0,
    this.isVegan = false,
    this.isVegetarian = false,
    this.isGlutenFree = false,
    this.isLactoseFree = false,
  });

  Meal toMeal(String id) => Meal(
        id: id,
        title: title,
        imageUrl: imageUrl,
        categories: categories,
        ingredients: ingredients,
        steps: steps,
        duration: duration,
        complexity: Complexity.simple,
        affordability: Affordability.affordable,
        isGlutenFree: isGlutenFree,
        isLactoseFree: isLactoseFree,
        isVegan: isVegan,
        isVegetarian: isVegetarian,
      );
}

/// Normalises user input into an http(s) URL, or returns null.
Uri? parseRecipeUrl(String input) {
  var text = input.trim();
  if (text.isEmpty) return null;
  // Allow pasting a whole share text that contains the link.
  final match = RegExp(r'https?://\S+').firstMatch(text);
  if (match != null) {
    text = match.group(0)!;
  } else if (!text.contains('://')) {
    text = 'https://$text';
  }
  final uri = Uri.tryParse(text);
  if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https') || !uri.host.contains('.')) {
    return null;
  }
  return uri;
}

bool _isZuckerJagdwurst(Uri uri) =>
    uri.host.contains('zuckerjagdwurst') || uri.host.contains('zuckerundjagdwurst');

/// Downloads [url] and extracts a recipe.
Future<ImportedRecipe> fetchRecipe(Uri url, {http.Client? client}) async {
  final c = client ?? http.Client();
  http.Response response;
  try {
    response = await c.get(url, headers: {
      'User-Agent': 'Mozilla/5.0 (Linux; Android 16) AppleWebKit/537.36 '
          '(KHTML, like Gecko) Chrome/130.0 Mobile Safari/537.36',
      'Accept': 'text/html,application/xhtml+xml',
      'Accept-Language': 'de-DE,de;q=0.9,en;q=0.8',
    }).timeout(const Duration(seconds: 20));
  } catch (_) {
    throw const RecipeImportException(
        'Die Seite konnte nicht geladen werden. Bitte prüfe deine Internetverbindung.');
  } finally {
    if (client == null) c.close();
  }
  if (response.statusCode != 200) {
    throw RecipeImportException('Die Seite antwortet mit Fehler ${response.statusCode}.');
  }
  // Decode as UTF-8 (the default latin1 fallback garbles umlauts).
  final body = utf8.decode(response.bodyBytes, allowMalformed: true);
  final recipe = parseRecipeHtml(body, url);
  if (recipe == null) {
    throw const RecipeImportException('Auf dieser Seite wurde kein Rezept gefunden.');
  }
  return recipe;
}

/// Extracts a recipe from an HTML document. Prefers schema.org JSON-LD data
/// (used by most recipe sites), falling back to the old Zucker & Jagdwurst
/// markup. Returns null if nothing recipe-like was found.
ImportedRecipe? parseRecipeHtml(String html, Uri source) {
  final document = html_parser.parse(html);
  final recipe = _fromJsonLd(document) ?? _fromLegacyMarkup(document);
  if (recipe == null) return null;

  final zj = _isZuckerJagdwurst(source);
  final image = recipe.imageUrl ?? _metaContent(document, 'og:image');
  return ImportedRecipe(
    title: recipe.title,
    imageUrl: image == null ? null : source.resolve(image).toString(),
    ingredients: recipe.ingredients,
    steps: recipe.steps,
    duration: recipe.duration,
    categories: zj ? const ['c12'] : const [],
    // Zucker & Jagdwurst is a vegan food blog.
    isVegan: recipe.isVegan || zj,
    isVegetarian: recipe.isVegetarian || recipe.isVegan || zj,
    isGlutenFree: recipe.isGlutenFree,
    isLactoseFree: recipe.isLactoseFree || recipe.isVegan || zj,
  );
}

// ------------------------------------------------------------------ JSON-LD

ImportedRecipe? _fromJsonLd(dom.Document document) {
  for (final script in document.querySelectorAll('script[type="application/ld+json"]')) {
    Object? data;
    try {
      data = json.decode(script.text);
    } catch (_) {
      continue;
    }
    final node = _findRecipeNode(data);
    if (node == null) continue;
    final title = _clean(_firstString(node['name']) ?? '');
    if (title.isEmpty) continue;

    final diets = _strings(node['suitableForDiet']).map((d) => d.toLowerCase()).toList();
    bool diet(String name) => diets.any((d) => d.contains(name));

    var duration = parseIsoDurationMinutes(_firstString(node['totalTime']));
    if (duration == 0) {
      duration = parseIsoDurationMinutes(_firstString(node['prepTime'])) +
          parseIsoDurationMinutes(_firstString(node['cookTime']));
    }

    return ImportedRecipe(
      title: title,
      imageUrl: _imageUrl(node['image']),
      ingredients: _strings(node['recipeIngredient'] ?? node['ingredients'])
          .map(_clean)
          .where((s) => s.isNotEmpty)
          .toList(),
      steps: _instructions(node['recipeInstructions']),
      duration: duration,
      isVegan: diet('vegandiet'),
      isVegetarian: diet('vegetariandiet'),
      isGlutenFree: diet('glutenfreediet'),
      isLactoseFree: diet('lowlactosediet'),
    );
  }
  return null;
}

Map<String, dynamic>? _findRecipeNode(Object? data) {
  if (data is List) {
    for (final item in data) {
      final found = _findRecipeNode(item);
      if (found != null) return found;
    }
  } else if (data is Map) {
    final type = data['@type'];
    final isRecipe = type == 'Recipe' || (type is List && type.contains('Recipe'));
    if (isRecipe) return Map<String, dynamic>.from(data);
    for (final key in ['@graph', 'mainEntity', 'itemListElement']) {
      final found = _findRecipeNode(data[key]);
      if (found != null) return found;
    }
  }
  return null;
}

String? _imageUrl(Object? image) {
  if (image is String) return image.isEmpty ? null : image;
  if (image is List && image.isNotEmpty) return _imageUrl(image.first);
  if (image is Map) return _imageUrl(image['url'] ?? image['contentUrl']);
  return null;
}

List<String> _instructions(Object? value) {
  final steps = <String>[];
  void walk(Object? v) {
    if (v is String) {
      // A single string may contain several steps separated by line breaks.
      steps.addAll(v.split(RegExp(r'\n+')).map(_clean).where((s) => s.isNotEmpty));
    } else if (v is List) {
      v.forEach(walk);
    } else if (v is Map) {
      if (v['itemListElement'] != null) {
        walk(v['itemListElement']);
      } else {
        walk(v['text'] ?? v['name']);
      }
    }
  }

  walk(value);
  return steps;
}

/// Parses ISO-8601 durations such as `PT1H30M` or `P0DT45M` to minutes.
int parseIsoDurationMinutes(String? value) {
  if (value == null) return 0;
  final m = RegExp(r'^P(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$', caseSensitive: false)
      .firstMatch(value.trim());
  if (m == null) return 0;
  int g(int i) => int.tryParse(m.group(i) ?? '') ?? 0;
  return g(1) * 24 * 60 + g(2) * 60 + g(3) + (g(4) >= 30 ? 1 : 0);
}

// ------------------------------------------------------- legacy Z&J markup

ImportedRecipe? _fromLegacyMarkup(dom.Document document) {
  final title = document.querySelector('span.border-module--text--yNYGU')?.text.trim();
  final ingredients = document
      .querySelectorAll('div.card-module--ingredients--QK-on li')
      .map((e) => _clean(e.text))
      .where((s) => s.isNotEmpty)
      .toList();
  final steps = document
      .querySelectorAll('div.card-module--instructions--eTJjd li')
      .map((e) => _clean(e.text))
      .where((s) => s.isNotEmpty)
      .toList();
  if (title == null || title.isEmpty || (ingredients.isEmpty && steps.isEmpty)) return null;
  final image = document
      .querySelector('div.header-module--image--Sfehh picture img')
      ?.attributes['data-src'];
  final infos = document.querySelectorAll('div.card-module--infos--GVz7U div');
  var duration = 0;
  if (infos.length > 1) {
    for (final m in RegExp(r'\d+').allMatches(infos[1].text)) {
      duration += int.parse(m.group(0)!);
    }
  }
  return ImportedRecipe(
    title: title,
    imageUrl: image,
    ingredients: ingredients,
    steps: steps,
    duration: duration,
  );
}

// ------------------------------------------------------------------ helpers

String? _metaContent(dom.Document document, String property) {
  final el = document.querySelector('meta[property="$property"]') ??
      document.querySelector('meta[name="$property"]');
  final content = el?.attributes['content'];
  return content == null || content.isEmpty ? null : content;
}

String? _firstString(Object? v) {
  if (v is String) return v;
  if (v is num) return v.toString();
  if (v is List && v.isNotEmpty) return _firstString(v.first);
  return null;
}

List<String> _strings(Object? v) {
  if (v is String) return [v];
  if (v is List) return v.map(_firstString).whereType<String>().toList();
  return const [];
}

/// Decodes HTML entities, strips tags and collapses whitespace.
String _clean(String input) {
  var text = input;
  if (text.contains('<') || text.contains('&')) {
    text = html_parser.parseFragment(text).text ?? text;
  }
  return text.replaceAll(RegExp(r'\s+'), ' ').trim();
}
