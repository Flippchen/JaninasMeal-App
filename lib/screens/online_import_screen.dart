import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/meal_store.dart';
import '../data/recipe_importer.dart';
import 'edit_meal_screen.dart';

class OnlineImportScreen extends StatefulWidget {
  const OnlineImportScreen({super.key});

  @override
  State<OnlineImportScreen> createState() => _OnlineImportScreenState();
}

class _OnlineImportScreenState extends State<OnlineImportScreen> {
  final _url = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null) setState(() => _url.text = data!.text!.trim());
  }

  Future<void> _import() async {
    FocusScope.of(context).unfocus();
    final uri = parseRecipeUrl(_url.text);
    if (uri == null) {
      setState(() => _error = 'Bitte gib eine gültige Internetadresse ein.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final recipe = await fetchRecipe(uri);
      if (!mounted) return;
      final store = MealStoreScope.read(context);
      setState(() => _loading = false);
      await Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => EditMealScreen(meal: recipe.toMeal(store.newId())),
      ));
    } on RecipeImportException catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Rezept aus dem Internet')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Icon(Icons.travel_explore, size: 64, color: theme.colorScheme.primary),
          const SizedBox(height: 16),
          Text('Rezept importieren',
              style: theme.textTheme.headlineSmall, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(
            'Füge den Link zu einem Rezept ein, z. B. von Zucker & Jagdwurst oder '
            'anderen Rezeptseiten. Du kannst das Rezept vor dem Speichern noch anpassen.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _url,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.go,
            onSubmitted: (_) => _import(),
            enabled: !_loading,
            decoration: InputDecoration(
              labelText: 'Link zum Rezept',
              hintText: 'https://www.zuckerjagdwurst.com/de/rezepte/…',
              prefixIcon: const Icon(Icons.link),
              errorText: _error,
              errorMaxLines: 3,
              suffixIcon: IconButton(
                tooltip: 'Einfügen',
                icon: const Icon(Icons.content_paste),
                onPressed: _loading ? null : _paste,
              ),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _loading ? null : _import,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            icon: _loading
                ? const SizedBox.square(
                    dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.download),
            label: Text(_loading ? 'Lade Rezept…' : 'Rezept laden'),
          ),
        ],
      ),
    );
  }
}
