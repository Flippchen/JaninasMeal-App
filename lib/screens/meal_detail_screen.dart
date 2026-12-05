import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/categories.dart';
import '../data/meal_store.dart';
import '../models/category.dart';
import '../models/meal.dart';
import '../theme.dart';
import '../widgets/meal_card.dart';
import '../widgets/meal_image.dart';
import 'category_meals_screen.dart';
import 'edit_meal_screen.dart';

class MealDetailScreen extends StatefulWidget {
  const MealDetailScreen({super.key, required this.mealId});

  final String mealId;

  static Future<void> open(BuildContext context, String mealId) {
    return Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => MealDetailScreen(mealId: mealId)),
    );
  }

  @override
  State<MealDetailScreen> createState() => _MealDetailScreenState();
}

enum _MenuAction { copy, delete }

class _MealDetailScreenState extends State<MealDetailScreen> {
  /// Ingredients/steps ticked off while cooking (not saved).
  final _doneIngredients = <int>{};
  final _doneSteps = <int>{};

  Future<void> _edit(Meal meal) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => EditMealScreen(meal: meal)),
    );
  }

  Future<void> _delete(Meal meal) async {
    final store = MealStoreScope.read(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.delete_outline),
        title: const Text('Rezept löschen?'),
        content: Text('„${meal.title}“ wird unwiderruflich gelöscht.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Abbrechen')),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Löschen'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    await store.deleteMeal(meal.id);
    messenger.showSnackBar(SnackBar(content: Text('„${meal.title}“ wurde gelöscht')));
  }

  Future<void> _copy(Meal meal) async {
    await Clipboard.setData(ClipboardData(text: meal.toPlainText()));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Rezept in die Zwischenablage kopiert')));
  }

  @override
  Widget build(BuildContext context) {
    final store = MealStoreScope.of(context);
    final meal = store.mealById(widget.mealId);
    if (meal == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: Text('Rezept nicht gefunden')));
    }
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final favourite = store.isFavourite(meal.id);
    final categories = meal.categories.map(categoryById).whereType<Category>().toList();
    final diets = [
      if (meal.isVegan) 'Vegan',
      if (meal.isVegetarian && !meal.isVegan) 'Vegetarisch',
      if (meal.isGlutenFree) 'Glutenfrei',
      if (meal.isLactoseFree) 'Laktosefrei',
    ];

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 300,
            pinned: true,
            stretch: true,
            foregroundColor: Colors.white,
            backgroundColor: scheme.primary,
            iconTheme: const IconThemeData(color: Colors.white),
            actions: [
              IconButton(
                tooltip: 'Bearbeiten',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _edit(meal),
              ),
              PopupMenuButton<_MenuAction>(
                tooltip: 'Weitere Aktionen',
                iconColor: Colors.white,
                onSelected: (a) => switch (a) {
                  _MenuAction.copy => _copy(meal),
                  _MenuAction.delete => _delete(meal),
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: _MenuAction.copy,
                    child: ListTile(leading: Icon(Icons.copy), title: Text('Als Text kopieren')),
                  ),
                  PopupMenuItem(
                    value: _MenuAction.delete,
                    child: ListTile(leading: Icon(Icons.delete_outline), title: Text('Löschen')),
                  ),
                ],
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              titlePadding: const EdgeInsetsDirectional.only(start: 56, bottom: 14, end: 96),
              title: Text(
                meal.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
              ),
              background: Stack(
                fit: StackFit.expand,
                children: [
                  Hero(tag: 'meal-image-${meal.id}', child: MealImage(meal: meal)),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0, 0.3, 0.6, 1],
                        colors: [Colors.black54, Colors.transparent, Colors.transparent, Colors.black87],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 100 + MediaQuery.paddingOf(context).bottom),
            sliver: SliverList.list(
              children: [
                MealInfoRow(meal: meal, showDiet: false),
                if (diets.isNotEmpty || categories.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final d in diets)
                        Chip(
                          avatar: const Icon(Icons.check_circle, size: 18, color: Colors.green),
                          label: Text(d),
                        ),
                      for (final c in categories)
                        ActionChip(
                          backgroundColor: c.color.withValues(alpha: 0.25),
                          side: BorderSide.none,
                          label: Text(c.title),
                          onPressed: () => CategoryMealsScreen.open(context, c),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 20),
                _Section(
                  title: 'Zutaten',
                  trailing: meal.ingredients.isEmpty ? null : '${meal.ingredients.length}',
                  child: meal.ingredients.isEmpty
                      ? const _Placeholder('Keine Zutaten eingetragen')
                      : Column(
                          children: [
                            for (var i = 0; i < meal.ingredients.length; i++)
                              CheckboxListTile(
                                dense: true,
                                controlAffinity: ListTileControlAffinity.leading,
                                value: _doneIngredients.contains(i),
                                onChanged: (_) => setState(() => _doneIngredients.contains(i)
                                    ? _doneIngredients.remove(i)
                                    : _doneIngredients.add(i)),
                                title: Text(
                                  meal.ingredients[i],
                                  style: theme.textTheme.bodyLarge?.copyWith(
                                    decoration: _doneIngredients.contains(i)
                                        ? TextDecoration.lineThrough
                                        : null,
                                    color: _doneIngredients.contains(i)
                                        ? scheme.onSurfaceVariant
                                        : null,
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),
                const SizedBox(height: 16),
                _Section(
                  title: 'Zubereitung',
                  trailing: meal.steps.isEmpty ? null : '${meal.steps.length} Schritte',
                  child: meal.steps.isEmpty
                      ? const _Placeholder('Keine Schritte eingetragen')
                      : Column(
                          children: [
                            for (var i = 0; i < meal.steps.length; i++)
                              _StepTile(
                                index: i,
                                text: meal.steps[i],
                                done: _doneSteps.contains(i),
                                onTap: () => setState(() => _doneSteps.contains(i)
                                    ? _doneSteps.remove(i)
                                    : _doneSteps.add(i)),
                              ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'favourite',
        tooltip: favourite ? 'Aus Favoriten entfernen' : 'Zu Favoriten hinzufügen',
        onPressed: () => store.toggleFavourite(meal.id),
        child: Icon(favourite ? Icons.favorite : Icons.favorite_border),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.trailing});
  final String title;
  final String? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(title,
                        style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                  ),
                  if (trailing != null)
                    Text(trailing!,
                        style: theme.textTheme.labelLarge
                            ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                ],
              ),
            ),
            const SizedBox(height: 8),
            child,
          ],
        ),
      ),
    );
  }
}

class _StepTile extends StatelessWidget {
  const _StepTile({required this.index, required this.text, required this.done, required this.onTap});
  final int index;
  final String text;
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bg = done ? scheme.surfaceContainerHighest : scheme.primary;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 15,
              backgroundColor: bg,
              child: done
                  ? Icon(Icons.check, size: 18, color: scheme.onSurfaceVariant)
                  : Text('${index + 1}',
                      style: TextStyle(color: onColor(bg), fontWeight: FontWeight.bold)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                text,
                style: theme.textTheme.bodyLarge?.copyWith(
                  height: 1.4,
                  color: done ? scheme.onSurfaceVariant : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Text(text,
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
    );
  }
}
