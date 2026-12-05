import 'package:flutter/material.dart';

import '../data/meal_store.dart';
import '../models/category.dart';
import '../widgets/empty_state.dart';
import '../widgets/meal_list.dart';
import 'edit_meal_screen.dart';

class CategoryMealsScreen extends StatelessWidget {
  const CategoryMealsScreen({super.key, required this.category});

  final Category category;

  static Future<void> open(BuildContext context, Category category) {
    return Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => CategoryMealsScreen(category: category)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = MealStoreScope.of(context);
    final meals = store.visibleMealsInCategory(category.id).reversed.toList();
    final all = store.allMeals.where((m) => m.categories.contains(category.id)).length;
    return Scaffold(
      appBar: AppBar(title: Text(category.title)),
      body: MealList(
        meals: meals,
        hiddenByFilters: all - meals.length,
        empty: EmptyState(
          icon: Icons.no_food_outlined,
          title: 'Keine Rezepte in dieser Kategorie',
          action: FilledButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => EditMealScreen(initialCategories: [category.id]),
            )),
            icon: const Icon(Icons.add),
            label: const Text('Rezept anlegen'),
          ),
        ),
      ),
    );
  }
}
