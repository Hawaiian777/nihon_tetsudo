# Version history

## 1.0.0 — 2026-12-03 (initial source release)

### Engine (`tetsudo_core`)
- GTFS / GTFS-JP importer: parent stations, platforms, translations (ja-Hrkt, en), calendars and exceptions, transfers, fares, shapes, and block_id through-running merge.
- RAPTOR router with service-day crossing, FIFO pattern splitting, per-station minimum transfer times, category, named-service and operator filters, and via stations.
- Search modes: depart now/at, arrive by, first train, last train (binary-searched latest feasible departure that reaches the destination).
- Presets: direct only, local only, Shinkansen only/excluded, avoid surcharges, airport only, sleeper only.
- Seven sorting criteria and fastest/cheapest/simplest highlights.
- Live overlay, connection ratings, automatic rerouting with the original preserved.
- ODPT status and timetable converter (allow-listed licences only), dependency-free GTFS-RT decoder, JMA warnings.
- Fare calculator (published, estimated or unavailable), IC-area compatibility notes.
- JST time, GTFS times past 24:00, Japanese holidays incl. 振替休日 / 国民の休日.
- Station search across kanji, kana, rōmaji, English and codes, nearest station, cross-provider station merging.
- Ticketed Passenger logic: references, station progression, GPS/timetable progress tracker, stamps, statistics.
- ICS, Google Calendar and text export.

### App
- Absolute-black neon UI: 16 independently colourable elements, status colours, rainbow mode, glow, border, brightness and animation controls, five interface sizes plus a quick size control.
- Home, route search and results with comparison, journey details, first/last train, departure/arrival boards, train details, station pages, nearby stations, map, delays and weather, categories and named services, Shinkansen, airport mode (flight-arrival planner), sleeper, favourites/planned/history, offline downloads and GTFS import, settings, coverage matrix, privacy page, backup and restore.
- **旅のきっぷ The Ticketed Passenger:** nine ticket styles, seasonal particles, original cartoon trains, station filters, multi-train master ticket with transfer strips, Passenger Mode with GPS progress, reminders, arrival alarm, low-battery mode, keep-awake, ご乗車ありがとうございます！ animation and original chime, PNG/PDF/print export with personal info hidden, きっぷコレクション with stamps and statistics.

### Tooling
- `build_dataset.py` (N02 + Wikidata → SQLite + regional packs + build report), `gtfs_to_pack`, platform bootstrap and patch scripts, Windows installer, CI/build/data workflows.

### Known limitations
See `docs/LIMITATIONS.md`. Notably, this release has not yet been compiled. CI performs the first build.
