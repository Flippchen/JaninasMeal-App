import 'package:flutter/material.dart';

import '../data/meal_store.dart';
import '../models/meal.dart';
import '../screens/meal_detail_screen.dart';
import 'meal_image.dart';

class MealCard extends StatelessWidget {
  const MealCard({super.key, required this.meal});

  final Meal meal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final store = MealStoreScope.of(context);
    final favourite = store.isFavourite(meal.id);
    return Card(
      child: InkWell(
        onTap: () => MealDetailScreen.open(context, meal.id),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 190,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Hero(tag: 'meal-image-${meal.id}', child: MealImage(meal: meal)),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0.45, 1],
                        colors: [Colors.transparent, Colors.black87],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 16,
                    right: 56,
                    bottom: 12,
                    child: Text(
                      meal.title.isEmpty ? 'Ohne Titel' : meal.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Positioned(
                    right: 4,
                    bottom: 4,
                    child: IconButton(
                      tooltip: favourite ? 'Aus Favoriten entfernen' : 'Zu Favoriten hinzufügen',
                      onPressed: () => MealStoreScope.read(context).toggleFavourite(meal.id),
                      icon: Icon(
                        favourite ? Icons.favorite : Icons.favorite_border,
                        color: favourite ? Colors.pinkAccent : Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: MealInfoRow(meal: meal, dense: true),
            ),
          ],
        ),
      ),
    );
  }
}

/// Duration, difficulty, price and diet badges.
class MealInfoRow extends StatelessWidget {
  const MealInfoRow({super.key, required this.meal, this.dense = false, this.showDiet = true});

  final Meal meal;
  final bool dense;

  /// The detail screen shows diets as chips instead.
  final bool showDiet;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget item(IconData icon, String text, {Color? color}) => Padding(
          padding: const EdgeInsets.only(right: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: dense ? 17 : 20, color: color ?? scheme.primary),
              const SizedBox(width: 4),
              Text(text, style: dense ? null : Theme.of(context).textTheme.titleSmall),
            ],
          ),
        );
    return Wrap(
      runSpacing: 6,
      children: [
        item(Icons.schedule, meal.duration > 0 ? '${meal.duration} min' : '– min'),
        item(Icons.signal_cellular_alt, meal.complexity.label),
        item(Icons.euro, meal.affordability.label),
        if (showDiet && meal.isVegan)
          item(Icons.eco, 'Vegan', color: Colors.green)
        else if (showDiet && meal.isVegetarian)
          item(Icons.eco_outlined, 'Vegetarisch', color: Colors.green),
      ],
    );
  }
}
