# CLAUDE.md

Janinas Kochbuch: a German-language Flutter recipe app for Android (Play Store package
`com.flippchen.janinasmealapp`, Dart package `meal_app_flutter`). All UI text is German.

## Commands

The toolchain is pinned to **Flutter 3.32.0 / Dart 3.8** (`~/dev/flutter`, same version in CI).
Don't upgrade the SDK or bump plugins past what that SDK supports without being asked.

```bash
flutter pub get
flutter analyze                 # must report "No issues found!"
flutter test                    # all tests must pass
flutter test test/meal_store_test.dart --plain-name "duplicate"   # single test
flutter build appbundle         # Play upload; signed only if android/key.properties exists
flutter build apk --release
```

## Architecture

- `lib/main.dart`: resolves the directories, loads `MealStore` *before* `runApp`, and shows the intro or `HomeScreen`.
- `lib/models/meal.dart`: `Meal` with a lenient `fromJson` and a legacy-format `toJson`.
- `lib/data/meal_storage.dart`: file I/O only. Atomic writes (tmp + rename) through a serial write queue, tolerant reads, images, backup files.
- `lib/data/meal_store.dart`: `MealStore extends ChangeNotifier` holds all app state: recipes, favourites, filters, import/export. `MealStoreScope` (InheritedNotifier) provides it: `MealStoreScope.of(context)` listens, `.read(context)` doesn't. Don't add a state-management package.
- `lib/data/recipe_importer.dart`: online import. schema.org JSON-LD first, then the legacy Zucker & Jagdwurst CSS selectors.
- `lib/data/categories.dart`: fixed category list (`kCategories`, ids `c1`–`c13`).
- `lib/screens/`, `lib/widgets/`: Material 3 UI. Theme is in `lib/theme.dart` (light + dark).

`lib/meals.json` and `lib/assets/` are unused leftovers. The bundled seed data is `assets/meals.json`.

## Data compatibility: the most important rule

Users upgrade over older versions (1.8.x and earlier). **Never change the on-disk format or locations
in a way that breaks reading old data or lets an older version fail to read new data.**

- Files and locations:
  - `<appDocuments>/meals.json` (all recipes) and `<appDocuments>/fav.json` (favourites stored as **full meal copies**, not ids).
  - Pictures: `<getExternalStorageDirectory()>/<id>.jpg`.
  - Backups: `*.json` in that same external folder (old backups must keep showing up).
- JSON keys stay as they are. Enums are written as `"Complexity.simple"` / `"Affordability.affordable"`. Ids are strings; old ids are title hashes such as `-48213`.
- SharedPreferences keys: `isInit` (bool) and `filters` (string list of 4 `"true"`/`"false"`, order gluten, lactose, vegetarian, vegan).
- Safety mechanisms in place; keep them working:
  - one-time `*.pre-1.9.bak` copies
  - corrupt files preserved as `*.corrupt-<ts>`
  - unparseable entries kept verbatim and written back
  - orphaned favourites kept
  - duplicate ids split to `<id>_2`, also on import
  - writes blocked when loading failed (`MealStore.canWrite`)
  - safety backup before every import
- Any change touching storage needs a test in `test/meal_store_test.dart`. Files written by the new code must still pass `parseLikeVersion181()` in `test/helpers.dart`.

## Testing notes

- `TestEnv` (in `test/helpers.dart`) creates temp directories and mocks SharedPreferences. Use `writeLegacyMeals` / `writeLegacyFavourites` to simulate an upgrade.
- Widget tests do real file I/O. Use the `settle(tester)` helper (runAsync + pump loop), not just `pumpAndSettle`.
- The UI is German, so `tester.pageBack()` doesn't work (it looks for the English tooltip). Use the `back(tester)` helper.
- Don't hit the network in tests. Importer tests parse HTML fixtures.

## Android / release

- compileSdk/targetSdk 36 (Play requirement). AGP 8.9.1, Gradle 8.11.1, Kotlin 2.1.0, Java 17, NDK 27.0.12077973, minSdk = `flutter.minSdkVersion`.
- Only the `INTERNET` permission. Photos use the system photo picker, file access uses SAF via `file_picker`. Don't re-add storage permissions.
- Release signing reads `android/key.properties` and the keystore. Both are gitignored: **never commit them**. Without them, builds fall back to the debug key, which Play rejects.
- For each release:
  - bump `version:` in `pubspec.yaml`; the build number (versionCode) must exceed every build ever uploaded to Play
  - add a `CHANGELOG.md` entry with German Play release notes (max 500 characters)
- Verify a release build: `aapt2 dump badging` (version, targetSdk, permissions) and `zipalign -c -P 16 -v 4` (16 KB page alignment).
- CI (`.github/workflows/flutter.yaml`): analyze, test, build on pushes and PRs to `main`. Signing comes from repository secrets when they are present.

## Conventions

- User-facing strings are German; code, comments and commit messages are English.
- Work on a branch, not directly on `main`.
