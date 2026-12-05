import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../data/categories.dart';
import '../data/meal_store.dart';
import '../models/meal.dart';
import '../widgets/meal_image.dart';
import 'meal_detail_screen.dart';

/// Creates a new recipe or edits an existing one.
///
/// Pass an existing [meal] to edit it. A [meal] that is not stored yet (e.g.
/// from the internet import) pre-fills the form for a new recipe.
class EditMealScreen extends StatefulWidget {
  const EditMealScreen({super.key, this.meal, this.initialCategories});

  final Meal? meal;
  final List<String>? initialCategories;

  @override
  State<EditMealScreen> createState() => _EditMealScreenState();
}

class _Entry {
  _Entry(String text) : controller = TextEditingController(text: text);
  final TextEditingController controller;
  final Key key = UniqueKey();
}

class _EditMealScreenState extends State<EditMealScreen> {
  final _formKey = GlobalKey<FormState>();
  late final MealStore _store;
  late final bool _isEdit;
  late final String _id;

  final _title = TextEditingController();
  final _duration = TextEditingController();
  final _imageUrl = TextEditingController();
  final _ingredients = <_Entry>[];
  final _steps = <_Entry>[];
  final _categories = <String>{};
  var _complexity = Complexity.simple;
  var _affordability = Affordability.affordable;
  var _glutenFree = false, _lactoseFree = false, _vegetarian = false, _vegan = false;

  Uint8List? _pickedImage;
  bool _hasLocalImage = false;
  bool _removeLocalImage = false;
  bool _saving = false;
  late String _initialSnapshot;

  @override
  void initState() {
    super.initState();
    _store = MealStoreScope.read(context);
    final meal = widget.meal;
    _isEdit = meal != null && _store.allMeals.any((m) => m.id == meal.id) ||
        (meal != null && _store.isFavourite(meal.id));
    _id = _isEdit ? meal!.id : _store.newId();

    if (meal != null) {
      _title.text = meal.title;
      _duration.text = meal.duration > 0 ? '${meal.duration}' : '';
      _imageUrl.text = meal.imageUrl ?? '';
      _ingredients.addAll(meal.ingredients.map(_Entry.new));
      _steps.addAll(meal.steps.map(_Entry.new));
      _categories.addAll(meal.categories);
      _complexity = meal.complexity;
      _affordability = meal.affordability;
      _glutenFree = meal.isGlutenFree;
      _lactoseFree = meal.isLactoseFree;
      _vegetarian = meal.isVegetarian;
      _vegan = meal.isVegan;
    }
    _categories.addAll(widget.initialCategories ?? const []);
    if (_ingredients.isEmpty) _ingredients.add(_Entry(''));
    if (_steps.isEmpty) _steps.add(_Entry(''));
    _initialSnapshot = _snapshot();

    if (_isEdit) {
      _store.storage.hasImage(_id).then((exists) {
        if (mounted) setState(() => _hasLocalImage = exists);
      });
    }
  }

  @override
  void dispose() {
    for (final c in [_title, _duration, _imageUrl]) {
      c.dispose();
    }
    for (final e in [..._ingredients, ..._steps]) {
      e.controller.dispose();
    }
    super.dispose();
  }

  List<String> _texts(List<_Entry> entries) => entries
      .map((e) => e.controller.text.trim())
      .where((t) => t.isNotEmpty)
      .toList();

  Meal _draft() {
    final url = _imageUrl.text.trim();
    return Meal(
      id: _id,
      title: _title.text.trim(),
      imageUrl: url.isEmpty ? null : url,
      categories: kCategories.map((c) => c.id).where(_categories.contains).toList()
        ..addAll(_categories.where((id) => categoryById(id) == null)),
      ingredients: _texts(_ingredients),
      steps: _texts(_steps),
      duration: int.tryParse(_duration.text.trim()) ?? 0,
      complexity: _complexity,
      affordability: _affordability,
      isGlutenFree: _glutenFree,
      isLactoseFree: _lactoseFree,
      isVegan: _vegan,
      isVegetarian: _vegetarian,
    );
  }

  String _snapshot() => jsonEncode(_draft().toJson());

  bool get _dirty =>
      _pickedImage != null || _removeLocalImage || _snapshot() != _initialSnapshot;

  // ------------------------------------------------------------------ image

  Future<void> _pickImage(ImageSource source) async {
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      setState(() {
        _pickedImage = bytes;
        _imageUrl.clear();
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Bild konnte nicht geladen werden: $e')));
    }
  }

  void _removeImage() {
    setState(() {
      _pickedImage = null;
      _imageUrl.clear();
      if (_hasLocalImage) _removeLocalImage = true;
    });
  }

  bool get _showsAnyImage =>
      _pickedImage != null ||
      _imageUrl.text.trim().isNotEmpty ||
      (_hasLocalImage && !_removeLocalImage);

  // ------------------------------------------------------------------- save

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final meal = _draft();
    try {
      await _store.saveMeal(
        meal,
        image: meal.hasNetworkImage ? null : _pickedImage,
        removeImage: _removeLocalImage && _pickedImage == null,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Speichern fehlgeschlagen: $e')));
      return;
    }
    if (!mounted) return;
    _initialSnapshot = _snapshot();
    _pickedImage = null;
    _removeLocalImage = false;
    final messenger = ScaffoldMessenger.of(context);
    if (_isEdit) {
      Navigator.of(context).pop();
      messenger.showSnackBar(const SnackBar(content: Text('Änderungen gespeichert')));
    } else {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => MealDetailScreen(mealId: meal.id)),
      );
      messenger.showSnackBar(const SnackBar(content: Text('Rezept erstellt')));
    }
  }

  Future<bool> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Änderungen verwerfen?'),
        content: const Text('Deine Eingaben wurden noch nicht gespeichert.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false), child: const Text('Weiter bearbeiten')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Verwerfen')),
        ],
      ),
    );
    return discard ?? false;
  }

  // -------------------------------------------------------------- list edit

  Future<void> _pasteLines(List<_Entry> target, String what) async {
    final controller = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$what einfügen'),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 5,
          maxLines: 12,
          decoration: const InputDecoration(hintText: 'Eine Zeile pro Eintrag'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Abbrechen')),
          FilledButton(
              onPressed: () => Navigator.pop(context, controller.text),
              child: const Text('Übernehmen')),
        ],
      ),
    );
    controller.dispose();
    if (text == null) return;
    final lines = splitPastedLines(text);
    if (lines.isEmpty) return;
    setState(() {
      target.removeWhere((e) {
        final empty = e.controller.text.trim().isEmpty;
        if (empty) e.controller.dispose();
        return empty;
      });
      target.addAll(lines.map(_Entry.new));
    });
  }

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (!_dirty || await _confirmDiscard()) navigator.pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isEdit ? 'Rezept bearbeiten' : 'Neues Rezept'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox.square(
                        dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.check),
                label: const Text('Speichern'),
              ),
            ),
          ],
        ),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 32 + MediaQuery.paddingOf(context).bottom),
            children: [
              _imageCard(theme),
              const SizedBox(height: 16),
              TextFormField(
                controller: _title,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Titel *'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Bitte gib einen Titel ein' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _duration,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Dauer',
                  suffixText: 'Minuten',
                  prefixIcon: Icon(Icons.schedule),
                ),
              ),
              const SizedBox(height: 20),
              _label(theme, 'Schwierigkeit'),
              SegmentedButton<Complexity>(
                showSelectedIcon: false,
                segments: [
                  for (final c in Complexity.values) ButtonSegment(value: c, label: Text(c.label)),
                ],
                selected: {_complexity},
                onSelectionChanged: (s) => setState(() => _complexity = s.first),
              ),
              const SizedBox(height: 16),
              _label(theme, 'Preis'),
              SegmentedButton<Affordability>(
                showSelectedIcon: false,
                segments: [
                  for (final a in Affordability.values)
                    ButtonSegment(value: a, label: Text(a.label)),
                ],
                selected: {_affordability},
                onSelectionChanged: (s) => setState(() => _affordability = s.first),
              ),
              const SizedBox(height: 24),
              _listEditor(theme, 'Zutaten', 'Zutat', _ingredients, numbered: false),
              const SizedBox(height: 24),
              _listEditor(theme, 'Zubereitung', 'Schritt', _steps, numbered: true),
              const SizedBox(height: 24),
              _label(theme, 'Kategorien'),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final c in kCategories)
                    FilterChip(
                      label: Text(c.title),
                      selected: _categories.contains(c.id),
                      selectedColor: c.color.withValues(alpha: 0.35),
                      onSelected: (v) =>
                          setState(() => v ? _categories.add(c.id) : _categories.remove(c.id)),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              _label(theme, 'Ernährung'),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  FilterChip(
                    label: const Text('Glutenfrei'),
                    selected: _glutenFree,
                    onSelected: (v) => setState(() => _glutenFree = v),
                  ),
                  FilterChip(
                    label: const Text('Laktosefrei'),
                    selected: _lactoseFree,
                    onSelected: (v) => setState(() => _lactoseFree = v),
                  ),
                  FilterChip(
                    label: const Text('Vegetarisch'),
                    selected: _vegetarian,
                    onSelected: (v) => setState(() {
                      _vegetarian = v;
                      if (!v) _vegan = false;
                    }),
                  ),
                  FilterChip(
                    label: const Text('Vegan'),
                    selected: _vegan,
                    onSelected: (v) => setState(() {
                      _vegan = v;
                      if (v) _vegetarian = true;
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 32),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                icon: const Icon(Icons.check),
                label: Text(_isEdit ? 'Änderungen speichern' : 'Rezept speichern'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(ThemeData theme, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
      );

  Widget _imageCard(ThemeData theme) {
    final url = _imageUrl.text.trim();
    Widget preview;
    if (_pickedImage != null) {
      preview = Image.memory(_pickedImage!, fit: BoxFit.cover, width: double.infinity);
    } else if (url.isNotEmpty) {
      preview = Image.network(
        url,
        fit: BoxFit.cover,
        width: double.infinity,
        errorBuilder: (_, _, _) => const Center(child: Text('Bild-URL kann nicht geladen werden')),
      );
    } else if (_hasLocalImage && !_removeLocalImage) {
      preview = MealImage(meal: _draft());
    } else {
      preview = Stack(
        fit: StackFit.expand,
        children: [
          const Opacity(opacity: 0.35, child: MealImagePlaceholder()),
          Center(
            child: Text('Kein Bild – es wird ein Standardbild verwendet',
                textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
          ),
        ],
      );
    }
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: 190, child: preview),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () => _pickImage(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Galerie'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => _pickImage(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Kamera'),
                ),
                if (_showsAnyImage)
                  TextButton.icon(
                    onPressed: _removeImage,
                    icon: const Icon(Icons.hide_image_outlined),
                    label: const Text('Entfernen'),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: TextField(
              controller: _imageUrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'oder Bild-URL',
                prefixIcon: Icon(Icons.link),
                isDense: true,
              ),
              onChanged: (v) => setState(() {
                if (v.trim().isNotEmpty) _pickedImage = null;
              }),
            ),
          ),
        ],
      ),
    );
  }

  Widget _listEditor(ThemeData theme, String title, String item, List<_Entry> entries,
      {required bool numbered}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: _label(theme, title)),
            TextButton.icon(
              onPressed: () => _pasteLines(entries, title),
              icon: const Icon(Icons.playlist_add, size: 20),
              label: const Text('Mehrere einfügen'),
            ),
          ],
        ),
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: entries.length,
          onReorder: (from, to) => setState(() {
            if (to > from) to--;
            entries.insert(to, entries.removeAt(from));
          }),
          itemBuilder: (context, i) {
            final entry = entries[i];
            return Padding(
              key: entry.key,
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ReorderableDragStartListener(
                    index: i,
                    child: const Padding(
                      padding: EdgeInsets.fromLTRB(0, 14, 8, 14),
                      child: Icon(Icons.drag_indicator),
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      controller: entry.controller,
                      minLines: 1,
                      maxLines: numbered ? 6 : 2,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: numbered ? '$item ${i + 1}' : 'z. B. 200 g Mehl',
                        prefixText: numbered ? '${i + 1}.  ' : null,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '$item entfernen',
                    onPressed: () => setState(() {
                      entries.removeAt(i).controller.dispose();
                    }),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                ],
              ),
            );
          },
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () => setState(() => entries.add(_Entry(''))),
            icon: const Icon(Icons.add),
            label: Text('$item hinzufügen'),
          ),
        ),
      ],
    );
  }
}

/// Splits pasted text into entries, dropping bullets and numbering.
List<String> splitPastedLines(String text) {
  return text
      .split(RegExp(r'\r?\n'))
      .map((l) => l.replaceFirst(RegExp(r'^\s*(?:[-*•·]|\d+[.)])\s*'), '').trim())
      .where((l) => l.isNotEmpty)
      .toList();
}
