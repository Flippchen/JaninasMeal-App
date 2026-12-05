import 'package:flutter/material.dart';

import '../data/categories.dart';
import '../data/meal_store.dart';
import '../models/category.dart';
import '../models/meal.dart';
import '../theme.dart';
import '../widgets/app_drawer.dart';
import '../widgets/empty_state.dart';
import '../widgets/meal_list.dart';
import 'category_meals_screen.dart';
import 'edit_meal_screen.dart';
import 'filters_screen.dart';

enum RecipeSort { added, name, duration }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  final _search = TextEditingController();
  bool _searching = false;
  RecipeSort _sort = RecipeSort.added;
  bool _corruptNoticeDismissed = false;

  static const _titles = ['Kategorien', 'Alle Rezepte', 'Meine Favoriten'];

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _setTab(int index) {
    setState(() {
      _tab = index;
      if (index != 1) {
        _searching = false;
        _search.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = MealStoreScope.of(context);
    final activeFilters = store.filters.activeCount;
    return PopScope(
      canPop: _tab == 0 && !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_searching) {
          setState(() {
            _searching = false;
            _search.clear();
          });
        } else {
          _setTab(0);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: _searching
              ? TextField(
                  controller: _search,
                  autofocus: true,
                  onChanged: (_) => setState(() {}),
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(
                    hintText: 'Rezept oder Zutat suchen…',
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                )
              : Text(_titles[_tab]),
          actions: [
            if (_tab == 1)
              IconButton(
                tooltip: _searching ? 'Suche schließen' : 'Suchen',
                icon: Icon(_searching ? Icons.close : Icons.search),
                onPressed: () => setState(() {
                  _searching = !_searching;
                  if (!_searching) _search.clear();
                }),
              ),
            if (_tab == 1 && !_searching)
              PopupMenuButton<RecipeSort>(
                tooltip: 'Sortieren',
                icon: const Icon(Icons.sort),
                initialValue: _sort,
                onSelected: (s) => setState(() => _sort = s),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: RecipeSort.added, child: Text('Zuletzt hinzugefügt')),
                  PopupMenuItem(value: RecipeSort.name, child: Text('Name (A–Z)')),
                  PopupMenuItem(value: RecipeSort.duration, child: Text('Dauer')),
                ],
              ),
            if (!_searching)
              IconButton(
                tooltip: 'Filter',
                onPressed: () => FiltersScreen.open(context),
                icon: Badge(
                  isLabelVisible: activeFilters > 0,
                  label: Text('$activeFilters'),
                  child: const Icon(Icons.tune),
                ),
              ),
          ],
        ),
        drawer: store.canWrite ? const AppDrawer() : null,
        body: !store.canWrite
            ? const EmptyState(
                icon: Icons.error_outline,
                title: 'Rezepte konnten nicht geladen werden',
                message: 'Damit nichts verloren geht, sind Änderungen gesperrt. '
                    'Bitte starte die App neu.',
              )
            : Column(
                children: [
                  if (store.hadCorruptFile && !_corruptNoticeDismissed)
                    _CorruptNotice(onDismiss: () => setState(() => _corruptNoticeDismissed = true)),
                  Expanded(
                    child: switch (_tab) {
                      0 => const _CategoriesTab(),
                      1 => _RecipesTab(query: _search.text, sort: _sort),
                      _ => const _FavouritesTab(),
                    },
                  ),
                ],
              ),
        floatingActionButton: _tab == 2 || !store.canWrite
            ? null
            : FloatingActionButton.extended(
                heroTag: 'new-recipe',
                onPressed: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const EditMealScreen())),
                icon: const Icon(Icons.add),
                label: const Text('Neues Rezept'),
              ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: _setTab,
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.grid_view_outlined),
                selectedIcon: Icon(Icons.grid_view_rounded),
                label: 'Kategorien'),
            NavigationDestination(
                icon: Icon(Icons.menu_book_outlined),
                selectedIcon: Icon(Icons.menu_book),
                label: 'Rezepte'),
            NavigationDestination(
                icon: Icon(Icons.favorite_border),
                selectedIcon: Icon(Icons.favorite),
                label: 'Favoriten'),
          ],
        ),
      ),
    );
  }
}

class _CategoriesTab extends StatelessWidget {
  const _CategoriesTab();

  @override
  Widget build(BuildContext context) {
    final store = MealStoreScope.of(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return GridView(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 96 + bottomInset),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 220,
        childAspectRatio: 1.35,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
      ),
      children: [
        for (final category in kCategories)
          _CategoryTile(category: category, count: store.countInCategory(category.id)),
      ],
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({required this.category, required this.count});
  final Category category;
  final int count;

  @override
  Widget build(BuildContext context) {
    final fg = onColor(category.color);
    final theme = Theme.of(context);
    return Material(
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [category.color.withValues(alpha: 0.75), category.color],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: InkWell(
          onTap: () => CategoryMealsScreen.open(context, category),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    category.title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: fg,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  count == 1 ? '1 Rezept' : '$count Rezepte',
                  style: theme.textTheme.labelLarge?.copyWith(color: fg.withValues(alpha: 0.85)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Matches title or ingredients against a free-text query (case-insensitive).
bool matchesQuery(Meal meal, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  return q.split(RegExp(r'\s+')).every((word) =>
      meal.title.toLowerCase().contains(word) ||
      meal.ingredients.any((i) => i.toLowerCase().contains(word)));
}

class _RecipesTab extends StatelessWidget {
  const _RecipesTab({required this.query, required this.sort});
  final String query;
  final RecipeSort sort;

  @override
  Widget build(BuildContext context) {
    final store = MealStoreScope.of(context);
    final visible = store.visibleMeals;
    var meals = visible.where((m) => matchesQuery(m, query)).toList();
    switch (sort) {
      case RecipeSort.added:
        meals = meals.reversed.toList();
      case RecipeSort.name:
        meals.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      case RecipeSort.duration:
        meals.sort((a, b) => a.duration.compareTo(b.duration));
    }
    final hidden = store.allMeals.where((m) => matchesQuery(m, query)).length -
        visible.where((m) => matchesQuery(m, query)).length;
    return MealList(
      meals: meals,
      hiddenByFilters: hidden,
      empty: query.isNotEmpty
          ? EmptyState(
              icon: Icons.search_off,
              title: 'Nichts gefunden',
              message: 'Kein Rezept passt zu „$query“.',
            )
          : EmptyState(
              icon: Icons.menu_book_outlined,
              title: 'Noch keine Rezepte',
              message: 'Lege dein erstes Rezept an oder importiere eines aus dem Internet.',
              action: FilledButton.icon(
                onPressed: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const EditMealScreen())),
                icon: const Icon(Icons.add),
                label: const Text('Rezept anlegen'),
              ),
            ),
    );
  }
}

class _FavouritesTab extends StatelessWidget {
  const _FavouritesTab();

  @override
  Widget build(BuildContext context) {
    final store = MealStoreScope.of(context);
    final favourites = store.favourites;
    final meals = favourites.where(store.filters.matches).toList();
    return MealList(
      meals: meals,
      hiddenByFilters: favourites.length - meals.length,
      empty: const EmptyState(
        icon: Icons.favorite_border,
        title: 'Noch keine Favoriten',
        message: 'Tippe bei einem Rezept auf das Herz, um es hier zu speichern.',
      ),
    );
  }
}

class _CorruptNotice extends StatelessWidget {
  const _CorruptNotice({required this.onDismiss});
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
        child: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: scheme.onErrorContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Eine Datendatei war beschädigt und konnte nicht vollständig gelesen werden. '
                'Eine Kopie wurde aufbewahrt. Über „Rezepte wiederherstellen“ kannst du eine '
                'Sicherung laden.',
                style: TextStyle(color: scheme.onErrorContainer),
              ),
            ),
            IconButton(
              tooltip: 'Ausblenden',
              onPressed: onDismiss,
              icon: Icon(Icons.close, color: scheme.onErrorContainer),
            ),
          ],
        ),
      ),
    );
  }
}
