# Changelog

## 1.9.0 (19)

Release notes for Google Play (de-DE, max. 500 characters):

> Neues Design, schneller und zuverlässiger!
> • Neue Startseite mit Kategorien, allen Rezepten und Favoriten
> • Suche nach Rezepten und Zutaten, Sortierung
> • Zutaten und Schritte beim Kochen abhaken
> • Neuer Rezept-Editor: Zutaten mehrfach einfügen, sortieren, Foto per Kamera
> • Internet-Import funktioniert wieder (Zucker & Jagdwurst und viele weitere Seiten)
> • Sicherungen überall speichern und wiederherstellen, auch zusammenführen
> • Dunkles Design
> • Viele Fehlerbehebungen

Technical:
- Targets Android 16 (API 36), compileSdk 36, AGP 8.9.1, Gradle 8.11.1, Kotlin 2.1.0.
- Same storage locations and JSON format as 1.8.x; original files are backed up once
  (`meals.json.pre-1.9.bak`, `fav.json.pre-1.9.bak`) before the first write.
- Recipes sharing an id (title-hash collision in older versions) get unique ids.
- Removed unused storage permissions.
