import 'package:flutter/material.dart';

import '../data/meal_store.dart';
import '../models/meal.dart';
import '../screens/filters_screen.dart';
import 'meal_card.dart';

/// A list of recipe cards with a hint when dietary filters hide recipes.
class MealList extends StatelessWidget {
  const MealList({
    super.key,
    required this.meals,
    this.hiddenByFilters = 0,
    required this.empty,
    this.header,
  });

  final List<Meal> meals;
  final int hiddenByFilters;
  final Widget empty;
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final showFilterHint = hiddenByFilters > 0;
    if (meals.isEmpty && !showFilterHint && header == null) return empty;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 96 + bottomInset),
      children: [
        ?header,
        if (showFilterHint) FilterHint(hidden: hiddenByFilters),
        if (meals.isEmpty)
          SizedBox(height: 360, child: empty)
        else
          for (final meal in meals)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: MealCard(key: ValueKey(meal.id), meal: meal),
            ),
      ],
    );
  }
}

class FilterHint extends StatelessWidget {
  const FilterHint({super.key, required this.hidden});
  final int hidden;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final store = MealStoreScope.read(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => FiltersScreen.open(context),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
            child: Row(
              children: [
                Icon(Icons.filter_alt, color: scheme.onSecondaryContainer),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    hidden == 1
                        ? '1 Rezept durch Filter ausgeblendet'
                        : '$hidden Rezepte durch Filter ausgeblendet',
                    style: TextStyle(color: scheme.onSecondaryContainer),
                  ),
                ),
                TextButton(
                  onPressed: () => store.setFilters(MealFilters.none),
                  child: const Text('Aufheben'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
