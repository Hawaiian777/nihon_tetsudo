# Known limitations & future improvements — v1.0.0

## Build and verification state
* **Not yet compiled.** The Dart and Flutter sources were written without an SDK available. The first `ci.yml` run is the first real compile. Expect a few rounds of analyzer fixes. Plugin APIs were targeted at the versions pinned in `pubspec.yaml`.
* The 42 engine tests and 6 app tests were checked by hand against the fixture but **have not been executed**. The Python data tools *were* executed and tested.
* **No APK, EXE, iOS build or PWA exists yet.** `build.yml` produces them on GitHub. iOS output is unsigned until an Apple Developer account is configured. Windows binaries are unsigned (SmartScreen warning).

## Data coverage (free sources only — see DATA_SOURCES.md)
* **JR Hokkaidō, JR Central, JR West, JR Shikoku, JR Kyūshū, Sapporo subway:** no open timetable, fare or live data. Station, line, map and GPS features work. Routing works only after importing a licensed GTFS feed.
* **JR East:** ODPT data is Challenge-only and excluded.
* **Fares:** only where a GTFS feed publishes them. JR distance fares and Limited Express, Shinkansen, Green, Gran Class and sleeper charges show *Fare unavailable*.
* **Station facilities** (exits, elevators, lockers, platforms): no free licensed dataset. Official links are shown instead.
* **Sleeper trains:** listed only if present in installed data. No hard-coded services.
* **Readings:** Wikidata coverage is uneven, and missing readings show *reading unavailable*. Rōmaji derived from verified kana is labelled *derived* and has no word breaks.
* **N02** is an annual snapshot, so new lines or stations can lag by up to about a year.
* **Live train positions:** no free operator provides them today (JR East's are Challenge-only). The map shows only timetable ESTIMATED positions, clearly labelled.

## Functional gaps
* **Notifications:** reminders use in-app timers. They fire while the app is running, and background delivery depends on the OS. Windows and web show alerts in-app only. True background location for Passenger Mode needs platform background-mode configuration (iOS `UIBackgroundModes`, Android foreground service) — planned.
* **Arrive-by alternatives:** the latest-departure journey is reliable. Additional earlier alternatives may repeat or be omitted.
* **GTFS import runs on the UI thread.** Very large feeds (over 100 MB) can freeze the app for a while. Planned: a background isolate.
* **Web:** imported data lasts only for the session (no persistent large-file storage yet). Bundled packs are cached by the PWA service worker. Japanese glyphs need network access the first time unless the OS provides fonts.
* **Vector basemap** (OpenFreeMap/MapLibre styles) is not yet integrated. Only an optional raster URL is supported.
* **Cross-device sync** is by manual backup and restore file only (no cloud, by design).
* **Languages:** Japanese and English UI. Traditional Chinese, Korean and Vietnamese can be added in `app/lib/l10n/strings.dart`.
* **Walking routes** are straight-line × 1.3 estimates (always marked ESTIMATED). No pedestrian network is included.
* Printing PDFs fetches the Noto Sans JP font online on first use.

## Roadmap
1. Fix-up pass after the first CI compile; widget tests for each screen.
2. Background isolate for import and pack decoding of nationwide timetables.
3. Background location and scheduled OS notifications for Passenger Mode.
4. Vector basemap via OpenFreeMap.
5. More providers as operators open data (watch ODPT licence changes, MLIT GTFS-JP v4 adoption).
6. Ask JR Hokkaidō and the Sapporo City Transportation Bureau about publishing GTFS.
