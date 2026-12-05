enum Complexity { simple, challenging, hard }

enum Affordability { affordable, pricey, luxurious }

extension ComplexityLabel on Complexity {
  String get label => switch (this) {
        Complexity.simple => 'Einfach',
        Complexity.challenging => 'Mittel',
        Complexity.hard => 'Schwer',
      };
}

extension AffordabilityLabel on Affordability {
  String get label => switch (this) {
        Affordability.affordable => 'Günstig',
        Affordability.pricey => 'Teuer',
        Affordability.luxurious => 'Luxuriös',
      };
}

/// A recipe.
///
/// The JSON format produced by [toJson] is the on-disk format used by every
/// version of the app (meals.json, fav.json and exported backups). It must stay
/// backwards compatible: enum values are stored as `"Complexity.simple"` etc.
class Meal {
  final String id, title;
  final String? imageUrl;
  final List<String> categories, ingredients, steps;
  final int duration;
  final Complexity complexity;
  final bool isGlutenFree, isLactoseFree, isVegan, isVegetarian;
  final Affordability affordability;

  const Meal({
    required this.affordability,
    required this.categories,
    required this.complexity,
    required this.duration,
    required this.id,
    this.imageUrl,
    required this.ingredients,
    required this.isGlutenFree,
    required this.isLactoseFree,
    required this.isVegetarian,
    required this.isVegan,
    required this.steps,
    required this.title,
  });

  /// True when the recipe uses an image from the internet; otherwise its
  /// picture (if any) lives on the device as `<id>.jpg`.
  bool get hasNetworkImage => imageUrl != null && imageUrl!.trim().isNotEmpty;

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'imageUrl': imageUrl,
      'categories': categories,
      'ingredients': ingredients,
      'steps': steps,
      'duration': duration,
      'complexity': 'Complexity.${complexity.name}',
      'affordability': 'Affordability.${affordability.name}',
      'isGlutenFree': isGlutenFree,
      'isLactoseFree': isLactoseFree,
      'isVegan': isVegan,
      'isVegetarian': isVegetarian,
    };
  }

  /// Parses a meal leniently: missing or malformed optional fields fall back to
  /// sensible defaults so a single odd value never makes a recipe disappear.
  /// Throws [FormatException] only if there is no usable id.
  factory Meal.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    if (rawId == null || rawId.toString().isEmpty) {
      throw const FormatException('Meal without id');
    }
    final rawImage = json['imageUrl'];
    return Meal(
      id: rawId.toString(),
      title: json['title']?.toString() ?? '',
      imageUrl: rawImage is String && rawImage.trim().isNotEmpty ? rawImage : null,
      categories: _stringList(json['categories']),
      ingredients: _stringList(json['ingredients']),
      steps: _stringList(json['steps']),
      duration: _int(json['duration']),
      complexity: _enum(Complexity.values, json['complexity'], Complexity.simple),
      affordability:
          _enum(Affordability.values, json['affordability'], Affordability.affordable),
      isGlutenFree: json['isGlutenFree'] == true,
      isLactoseFree: json['isLactoseFree'] == true,
      isVegan: json['isVegan'] == true,
      isVegetarian: json['isVegetarian'] == true,
    );
  }

  Meal copyWith({
    String? id,
    String? title,
    String? Function()? imageUrl,
    List<String>? categories,
    List<String>? ingredients,
    List<String>? steps,
    int? duration,
    Complexity? complexity,
    Affordability? affordability,
    bool? isGlutenFree,
    bool? isLactoseFree,
    bool? isVegan,
    bool? isVegetarian,
  }) {
    return Meal(
      id: id ?? this.id,
      title: title ?? this.title,
      imageUrl: imageUrl != null ? imageUrl() : this.imageUrl,
      categories: categories ?? this.categories,
      ingredients: ingredients ?? this.ingredients,
      steps: steps ?? this.steps,
      duration: duration ?? this.duration,
      complexity: complexity ?? this.complexity,
      affordability: affordability ?? this.affordability,
      isGlutenFree: isGlutenFree ?? this.isGlutenFree,
      isLactoseFree: isLactoseFree ?? this.isLactoseFree,
      isVegan: isVegan ?? this.isVegan,
      isVegetarian: isVegetarian ?? this.isVegetarian,
    );
  }

  /// Plain-text version, e.g. for copying a recipe to the clipboard.
  String toPlainText() {
    final buffer = StringBuffer()..writeln(title);
    if (duration > 0) buffer.writeln('Dauer: $duration min');
    if (ingredients.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln('Zutaten:');
      for (final i in ingredients) {
        buffer.writeln('• $i');
      }
    }
    if (steps.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln('Zubereitung:');
      for (var i = 0; i < steps.length; i++) {
        buffer.writeln('${i + 1}. ${steps[i]}');
      }
    }
    return buffer.toString().trimRight();
  }

  @override
  String toString() => 'Meal($id, $title)';

  static List<String> _stringList(Object? value) {
    if (value is List) {
      return value.where((e) => e != null).map((e) => e.toString()).toList();
    }
    return <String>[];
  }

  static int _int(Object? value) {
    if (value is int) return value;
    if (value is num) return value.round();
    if (value is String) return int.tryParse(value.trim()) ?? 0;
    return 0;
  }

  static T _enum<T extends Enum>(List<T> values, Object? raw, T fallback) {
    if (raw is! String) return fallback;
    final name = raw.contains('.') ? raw.split('.').last : raw;
    for (final v in values) {
      if (v.name == name) return v;
    }
    return fallback;
  }
}
