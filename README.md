# 日本鉄道
### にほんてつどう
*Nihon Tetsudō — Japan Railway Navigator* · **v1.0.0**

A cross-platform (Android, Windows, iPhone/iPad, Web/PWA) Japanese railway navigator. It is built only on **free, legitimately licensed data**, with **on-device routing**, **offline packs**, a fully customisable **absolute-black + neon** interface, and the signature feature **旅のきっぷ — The Ticketed Passenger**.

> **Honesty first.** The app never invents schedules, fares, platforms, positions or disruptions. Anything it cannot source legitimately is shown as **UNAVAILABLE** with a link to the official page. See [`docs/DATA_SOURCES.md`](docs/DATA_SOURCES.md) for what free data actually exists. In short: nationwide stations and lines are covered. Timetables and live status exist for Tokyo-area operators (Toei, Tokyo Metro and others). **JR Hokkaidō publishes no open timetable or live data**, so the New Chitose Airport – Sapporo – Otaru corridor has station, map and GPS features but no timetable routing unless you import a licensed GTFS feed.

## Repository layout

```
packages/tetsudo_core/   Pure-Dart engine (no Flutter): GTFS/GTFS-JP import, RAPTOR routing,
                         JST service-day time (24:30, 25:15…), Japanese holidays, category &
                         named-service filters, first/last train, live overlay & rerouting,
                         fares/IC, GTFS-RT decoder, ODPT & JMA providers, ticket progress logic.
app/                     Flutter app (UI, platform services, Ticketed Passenger).
tools/                   build_dataset.py (N02 + Wikidata → SQLite + packs), schema.sql,
                         platform bootstrap/patch scripts, Windows installer script.
.github/workflows/       ci.yml (tests), build.yml (APK/EXE/iOS/PWA), data.yml (data packs).
docs/                    Data assessment, building, API setup, attribution, user guide,
                         architecture, providers guide, limitations.
```

## Quick start

```bash
# 1. Engine tests (needs the Dart SDK ≥ 3.4)
cd packages/tetsudo_core && dart pub get && dart test

# 2. App (needs Flutter stable ≥ 3.32)
cd ../.. && tools/bootstrap_platforms.sh      # generates android/ ios/ windows/ web/
cd app && flutter run                          # or: flutter build apk | windows | web | ios
```

The app starts empty: it ships no invented timetables. To get data, choose one of:
* **CI (recommended):** run the *Build railway data packs* workflow (Actions tab) with the N02 download URL. Packs publish to a `data-latest` release, and builds point to it automatically.
* **Locally:** `python3 tools/build_dataset.py --n02-stations … --fetch-wikidata --out dist/data`, then serve `dist/data/` and build the app with `--dart-define=DATA_BASE_URL=<url>/`.
* **In the app:** Offline Downloads → *Import GTFS* for any feed you are licensed to use.

Full instructions: [`docs/BUILDING.md`](docs/BUILDING.md) · API keys: [`docs/API_SETUP.md`](docs/API_SETUP.md)

## Build status of this release

The source was written in an environment **without the Flutter/Dart SDK**. So for v1.0.0:
* the Python data tooling was **run and tested** (fixture build + assertions);
* the Dart engine tests and the Flutter app have **not yet been compiled or run**. CI (`ci.yml`) is the first compile;
* **no APK, EXE, iOS build or PWA has been produced yet.** `build.yml` builds them on GitHub when you push a `v*` tag.

See [`docs/LIMITATIONS.md`](docs/LIMITATIONS.md) for everything known to be missing.

## Licence

Code: MIT ([`LICENSE`](LICENSE)). Data: each source's own licence ([`docs/ATTRIBUTION.md`](docs/ATTRIBUTION.md)).
