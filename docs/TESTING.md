# Testing & quality control

## Automated
| Suite | Where | What it covers |
|---|---|---|
| Engine (42 tests) | `packages/tetsudo_core/test/core_test.dart` | GTFS times past 24:00, JST, 2026 holidays (振替休日 5/6, 国民の休日 9/22), kana/rōmaji, multi-script and code search, nearest station, category classification (特別快速/新快速/快速急行), named services, through-running, platforms, pack round-trip, **packs produced by the Python tool**, earliest arrival with minimum transfer, category exclusion, direct-vs-category independence, local-only, named-only (ライラック), zero-transfer through-running, previous-day trips after midnight, calendar exceptions, arrive-by, sorting, last train after midnight, last train needing a transfer, coverage warnings, delay → broken connection → reroute, no-data ≠ on-time, connection ratings, published/estimated/unavailable fares, GTFS-RT decoding (negative delays, cancellations, alerts, positions), ODPT status/timetable (midnight wrap, nextTrainTimetable chaining, weekday/holiday calendars), ticket references, progression without invented pass times, GPS vs timetable progress, ticket JSON, stamps, ICS UTC conversion, JMA parsing, N02↔GTFS station merging |
| Data tools | `tools/test_build_dataset.py` | N02 grouping, Wikidata matching, 駅/えき suffix handling, conflicting readings left unset, region packs |
| App (6 tests) | `app/test/app_test.dart` | Settings round-trip and migration, black background for all neon presets, shell renders with no data, status badges always show text |

All fixtures use **fictional** stations (甲駅, 乙駅 …). They are never bundled into the app.

## Real-world scenarios (§33)
| Scenario | Free data available? | Expected result in v1.0.0 |
|---|---|---|
| New Chitose Airport → Otaru | Stations/lines ✔, timetable ✘ (JR Hokkaidō) | Stations, map and GPS work; route search shows *Timetable unavailable* + official link |
| Otaru → Sapporo | same | same |
| Sapporo → Hakodate | same | same |
| New Chitose Airport → Asahikawa | same | same |
| Narita Airport → Tokyo | JR East / Keisei timetables not open | *Timetable unavailable* |
| Haneda Airport → Shinjuku | Keikyū / JR East not open; Tokyo Monorail not in ODPT open set | *Timetable unavailable* |
| Tokyo → Osaka by Shinkansen | JR Central not open | *Timetable unavailable* |
| Tokyo → Osaka without Shinkansen | JR East/Central/West not open | *Timetable unavailable* |
| Kansai Airport → Kyoto | JR West / Nankai not open | *Timetable unavailable* |
| Tokyo → sleeper destinations | JR West / JR Central not open | Sleeper tab links to official reservations |
| Toei / Tokyo Metro journeys | ✔ (ODPT CC BY / Basic Licence) | Full routing after Offline Downloads → ODPT timetables (Tokyo Metro needs a free key) |

Per §33, unsupported scenarios are documented rather than filled with substitute timetables. Each becomes testable as soon as a licensed GTFS feed for that operator is imported.

## Manual checklist before a release
Screen rotation on phone and tablet · Compact through Gigantic sizes · every neon preset plus rainbow · airplane mode (OFFLINE badges, no crashes) · ODPT key missing, invalid and valid · location denied · Passenger Mode in a tunnel (switches to ESTIMATED) · backup → reinstall → restore.
