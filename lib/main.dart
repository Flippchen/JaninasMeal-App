import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/meal_storage.dart';
import 'data/meal_store.dart';
import 'screens/home_screen.dart';
import 'screens/intro_screen.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  final documents = await getApplicationDocumentsDirectory();
  // Same folder as previous versions used for pictures and backups. The
  // fallback (no external storage) keeps them apart from the data files.
  Directory? images;
  try {
    images = await getExternalStorageDirectory();
  } on UnsupportedError {
    images = null;
  }
  images ??= Directory('${documents.path}/external');
  final storage = MealStorage(
    documentsDir: documents,
    imagesDir: images,
    loadSeed: () => rootBundle.loadString('assets/meals.json'),
  );
  final store = MealStore(storage, await SharedPreferences.getInstance());
  await store.load();
  runApp(MealsApp(store: store));
}

class MealsApp extends StatelessWidget {
  const MealsApp({super.key, required this.store});

  final MealStore store;

  @override
  Widget build(BuildContext context) {
    return MealStoreScope(
      store: store,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Janinas Kochbuch',
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        locale: const Locale('de'),
        supportedLocales: const [Locale('de')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const _Root(),
      ),
    );
  }
}

class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final store = MealStoreScope.of(context);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      child: store.hasSeenIntro ? const HomeScreen() : const IntroScreen(),
    );
  }
}
