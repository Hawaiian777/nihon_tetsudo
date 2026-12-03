# Architecture

```
                ┌──────────────── app (Flutter) ────────────────┐
 Screens ──▶ AppState (ChangeNotifier) ──▶ PackStore / FileStore (offline packs)
   │              │                       LocationService (geolocator, on-device)
   │              │                       Voice (device STT/TTS), Notifications
   │              ▼                       Credentials (secure storage)
   │        tetsudo_core (pure Dart)
   │          ├─ model/     Station, Line, Operator, Timetable, DataPack, DataStatus, Provenance
   │          ├─ gtfs/      CSV + GtfsImporter (GTFS / GTFS-JP, block_id through-running)
   │          ├─ routing/   RaptorNetwork, JourneyPlanner, TransferMonitor, live overlay, codec
   │          ├─ providers/ ProviderRegistry, ODPT, GTFS-RT decoder, JMA, catalogue
   │          ├─ fares/     FareCalculator, IC compatibility
   │          ├─ search/    Kana/rōmaji, StationIndex, StationMerger
   │          ├─ ticket/    PersonalTicket, progression, ProgressTracker, StampBook
   │          └─ time/      JST, service time, Japanese holidays
   └── Ticket UI: TicketScreen + PassengerController + original CustomPainter art
```

## Why these choices
* **Flutter, one codebase.** It targets Android, Windows, iOS, iPadOS and Web as required.
* **Engine in a separate pure-Dart package.** It is testable with `dart test` without devices, reusable from CLI tools (`bin/gtfs_to_pack.dart`), and independent of any UI.
* **flutter_map instead of MapLibre GL.** `maplibre_gl` has no Windows support, which is a hard requirement. We draw N02 geometry ourselves on black, so no tile server is needed. A raster basemap is optional, and vector tiles (OpenFreeMap) are on the roadmap.
* **SQLite in the data pipeline, JSON packs in the app.** `tools/build_dataset.py` produces the canonical SQLite database (`tools/schema.sql`). The app consumes gzip-JSON packs exported from it and loads them into in-memory indexes. RAPTOR needs everything in memory anyway, and this behaves identically on the web, where native SQLite is awkward.
* **No backend.** Everything runs on the device. Data is distributed as static files on GitHub Releases or Pages, so it costs nothing.

## Time model
* All railway times are **service seconds** relative to the service day's midnight, kept above 24:00 (GTFS `25:15:00` = 90 900).
* JST is a fixed UTC+9 (no DST), independent of the device time zone.
* When routing on date D, trips from D−1 that run past midnight are shifted by −24 h and trips from D+1 by +24 h. So a 23:50 query sees both the 24:20 train and the next morning's first train.
* Holidays are computed algorithmically (振替休日 and 国民の休日 included) to select ODPT weekday/holiday calendars.

## Routing
* **RAPTOR** (Delling, Pajor, Werneck 2012). Each round corresponds to one more train ridden, which yields the Pareto set {arrival × transfers}.
* Trips are grouped into patterns and split into FIFO sub-patterns so that binary search on departures is valid.
* Minimum transfer time comes from GTFS `transfers.txt` or a default, plus a user override and an extra allowance for large stations.
* **Through-running** (直通運転): GTFS `block_id` chains, or ODPT `nextTrainTimetable`, are merged into one train at import, so staying on board is never counted as a transfer.
* **Last train / arrive-by:** reachability is monotone in departure time, so the latest feasible departure is found by binary search over the candidate departures. Each probe is a full RAPTOR run with an arrival bound, which guarantees the destination is actually reached.
* **Alternatives:** RAPTOR is re-run departing one minute after the previous best journey.
* **Rerouting:** the live overlay applies delays. `TransferMonitor` rates each connection (comfortable / tight / at risk / impossible) and re-plans from the last reachable point. The original journey is preserved.

## Data provenance
Each value can carry a `Provenance` (provider, attribution, fetch time, validity) and a `DataStatus`. Expired live data is downgraded to OUTDATED. Packs carry `validUntil`, and expired packs are flagged or removed.

## Offline packs (format 1)
```json
{ "meta": {"id","ja","en","region","version","built","validUntil","sources":[…],"format":1,"redist"},
  "operators": [{"id","ja","en?","url?","ic?"}],
  "lines": [{"id","op","ja","c?","s":[stationIds],"g":[[[lat,lon],…]]}],
  "stations": [{"id","n":{"k","h?","r?","e?","hq","rq"},"ll":[lat,lon],"l","o","c?","p?","rg","wd?"}],
  "timetable": { … optional, see Timetable.toJson … } }
```
Downloads are SHA-256 verified against `packs.json`, structurally validated, size-capped, and written atomically.
