import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:meal_app_flutter/models/meal.dart';

import 'helpers.dart';

void main() {
  group('Meal JSON', () {
    test('round-trips the legacy 1.8.1 format unchanged', () {
      final legacy = legacyMealJson('-12345', 'Lasagne',
          complexity: 'Complexity.hard', affordability: 'Affordability.pricey', vegan: true);
      final meal = Meal.fromJson(legacy);
      expect(meal.complexity, Complexity.hard);
      expect(meal.affordability, Affordability.pricey);
      expect(meal.isVegan, isTrue);
      expect(meal.toJson(), legacy);
    });

    test('bundled example recipes parse and re-encode identically', () {
      final raw = jsonDecode(File('assets/meals.json').readAsStringSync()) as List;
      expect(raw, isNotEmpty);
      for (final entry in raw) {
        final meal = Meal.fromJson(entry as Map<String, dynamic>);
        expect(meal.toJson(), entry);
        parseLikeVersion181(meal.toJson());
      }
    });

    test('is lenient with odd or missing values', () {
      final meal = Meal.fromJson({
        'id': 42,
        'duration': '15',
        'complexity': 'challenging',
        'affordability': 'Affordability.unknown',
        'categories': ['c1', null],
        'imageUrl': '',
      });
      expect(meal.id, '42');
      expect(meal.title, '');
      expect(meal.duration, 15);
      expect(meal.complexity, Complexity.challenging);
      expect(meal.affordability, Affordability.affordable);
      expect(meal.categories, ['c1']);
      expect(meal.ingredients, isEmpty);
      expect(meal.imageUrl, isNull);
      expect(meal.isVegan, isFalse);
      parseLikeVersion181(meal.toJson());
    });

    test('rejects entries without id', () {
      expect(() => Meal.fromJson({'title': 'x'}), throwsFormatException);
    });

    test('double durations are rounded', () {
      expect(Meal.fromJson({'id': 'a', 'duration': 12.6}).duration, 13);
    });

    test('plain text export', () {
      final meal = Meal.fromJson(legacyMealJson('a', 'Pasta'));
      expect(meal.toPlainText(), contains('Pasta'));
      expect(meal.toPlainText(), contains('• 1 Zwiebel'));
      expect(meal.toPlainText(), contains('2. Essen'));
    });
  });
}
