import 'package:flutter/material.dart';

import '../screens/backup_screen.dart';
import '../screens/edit_meal_screen.dart';
import '../screens/filters_screen.dart';
import '../screens/intro_screen.dart';
import '../screens/online_import_screen.dart';

class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  void _go(BuildContext context, Widget Function() screen) {
    Navigator.of(context)
      ..pop()
      ..push(MaterialPageRoute(builder: (_) => screen()));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return NavigationDrawer(
      children: [
        GestureDetector(
          onLongPress: () => _showLoveDialog(context),
          child: Container(
            margin: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(
                colors: [Color(0xFFFFC107), Color(0xFFFF8F00)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.restaurant, size: 36, color: Colors.white),
                const SizedBox(height: 12),
                Text(
                  'Essen macht glücklich!',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text('Janinas Kochbuch',
                    style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white)),
              ],
            ),
          ),
        ),
        _tile(context, Icons.add_circle_outline, 'Neues Rezept',
            () => _go(context, () => const EditMealScreen())),
        _tile(context, Icons.travel_explore, 'Rezept aus dem Internet',
            () => _go(context, () => const OnlineImportScreen())),
        _tile(context, Icons.tune, 'Filter', () => _go(context, () => const FiltersScreen())),
        const Padding(padding: EdgeInsets.symmetric(horizontal: 28), child: Divider()),
        _tile(context, Icons.save_alt, 'Rezepte sichern',
            () => _go(context, () => const BackupScreen(initialTab: 0))),
        _tile(context, Icons.settings_backup_restore, 'Rezepte wiederherstellen',
            () => _go(context, () => const BackupScreen(initialTab: 1))),
        const Padding(padding: EdgeInsets.symmetric(horizontal: 28), child: Divider()),
        _tile(context, Icons.info_outline, 'Einführung anzeigen',
            () => _go(context, () => const IntroScreen(replay: true))),
      ],
    );
  }

  Widget _tile(BuildContext context, IconData icon, String title, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        shape: const StadiumBorder(),
        onTap: onTap,
      ),
    );
  }

  void _showLoveDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      barrierColor: const Color(0xCC9038DC),
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF851E2D),
        title: const Text('Ich liebe dich ❤️', style: TextStyle(color: Color(0xFFDCCBE3))),
        content: const Text(
          'Bebi, du bist der wundervollste Mensch, den ich kenne.\n'
          'Ich bin so froh, dich in meinem Leben zu haben\n'
          'Ich liebe dich für immer❤️',
          style: TextStyle(color: Color(0xFFDCCBE3)),
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(backgroundColor: const Color(0xFF38313F)),
            onPressed: () => Navigator.pop(context),
            child: const Text('❤️'),
          ),
        ],
      ),
    );
  }
}
