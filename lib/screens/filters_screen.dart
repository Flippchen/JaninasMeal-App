import 'package:flutter/material.dart';

import '../data/meal_store.dart';

class FiltersScreen extends StatelessWidget {
  const FiltersScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const FiltersScreen()));

  @override
  Widget build(BuildContext context) {
    final store = MealStoreScope.of(context);
    final f = store.filters;
    final theme = Theme.of(context);
    Widget tile(String title, String subtitle, IconData icon, bool value,
            MealFilters Function(bool) update) =>
        SwitchListTile(
          secondary: Icon(icon),
          title: Text(title),
          subtitle: Text(subtitle),
          value: value,
          onChanged: (v) => store.setFilters(update(v)),
        );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Filter'),
        actions: [
          if (f.activeCount > 0)
            TextButton(
              onPressed: () => store.setFilters(MealFilters.none),
              child: const Text('Zurücksetzen'),
            ),
        ],
      ),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Text(
              'Zeige nur Rezepte, die zu deiner Ernährung passen. '
              'Änderungen werden sofort gespeichert.',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
          tile('Glutenfrei', 'Nur glutenfreie Rezepte anzeigen', Icons.grain, f.glutenFree,
              (v) => f.copyWith(glutenFree: v)),
          tile('Laktosefrei', 'Nur laktosefreie Rezepte anzeigen', Icons.local_drink_outlined,
              f.lactoseFree, (v) => f.copyWith(lactoseFree: v)),
          tile('Vegetarisch', 'Nur vegetarische Rezepte anzeigen', Icons.eco_outlined,
              f.vegetarian, (v) => f.copyWith(vegetarian: v)),
          tile('Vegan', 'Nur vegane Rezepte anzeigen', Icons.eco, f.vegan,
              (v) => f.copyWith(vegan: v)),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              '${store.visibleMeals.length} von ${store.allMeals.length} Rezepten werden angezeigt.',
              style: theme.textTheme.labelLarge,
            ),
          ),
        ],
      ),
    );
  }
}
