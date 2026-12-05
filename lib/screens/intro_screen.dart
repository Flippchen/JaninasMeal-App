import 'package:flutter/material.dart';

import '../data/meal_store.dart';

class _IntroPage {
  final IconData icon;
  final String title, text;
  const _IntroPage(this.icon, this.title, this.text);
}

const _pages = [
  _IntroPage(Icons.restaurant_menu, 'Janinas Kochbuch',
      'Eine einfache App, um deine Rezepte zu digitalisieren und neue Rezepte zu entdecken.'),
  _IntroPage(Icons.auto_awesome, 'Was kannst du machen?',
      'Erstelle Rezepte mit eigenem Foto, bearbeite und sortiere sie in Kategorien, '
          'filtere nach deiner Ernährung und importiere Rezepte direkt aus dem Internet.'),
  _IntroPage(Icons.favorite, 'Deine ersten Schritte',
      'Erstelle ein Rezept, koche es nach und genieße das Essen.\n\nHab viel Spaß! 🎉'),
];

/// Onboarding shown on the very first start (and from the drawer).
class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key, this.replay = false});

  /// True when opened from the menu: finishing just closes the screen.
  final bool replay;

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> {
  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    if (widget.replay) {
      Navigator.of(context).pop();
    } else {
      await MealStoreScope.read(context).completeIntro();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final last = _page == _pages.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: AnimatedOpacity(
                opacity: last ? 0 : 1,
                duration: const Duration(milliseconds: 200),
                child: TextButton(
                  onPressed: last ? null : _finish,
                  child: const Text('Überspringen'),
                ),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _pages.length,
                onPageChanged: (p) => setState(() => _page = p),
                itemBuilder: (context, i) {
                  final page = _pages[i];
                  return SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
                    child: Column(
                      children: [
                        Container(
                          width: 160,
                          height: 160,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: [scheme.primaryContainer, scheme.tertiaryContainer],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                          child: Icon(page.icon, size: 80, color: scheme.primary),
                        ),
                        const SizedBox(height: 40),
                        Text(
                          page.title,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: scheme.primary,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(page.text,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleMedium?.copyWith(height: 1.5)),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: Row(
                children: [
                  for (var i = 0; i < _pages.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.only(right: 6),
                      width: i == _page ? 24 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: i == _page ? scheme.primary : scheme.outlineVariant,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  const Spacer(),
                  FilledButton(
                    onPressed: last
                        ? _finish
                        : () => _controller.nextPage(
                            duration: const Duration(milliseconds: 300), curve: Curves.easeOut),
                    child: Text(last ? 'Los geht\'s' : 'Weiter'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
