# Adding a railway data provider

Providers plug in without touching the UI or the router.

## 0. Check the source first (§21-J)
Record the answers in `docs/DATA_SOURCES.md` and in `providerCatalog` (`packages/tetsudo_core/lib/src/providers/catalog.dart`):
genuinely free? key needed? personal/commercial use? request limits? caching allowed? redistribution allowed? coverage? fares? live data? freshness? long-term availability (no promo trials or Challenge-only data)? attribution text?

## 1. Static timetables (GTFS / GTFS-JP)
Nothing to code.
* **Redistributable feed:** add it to `tools/feeds.json`:
  ```json
  {"id": "toyama-tram", "url": "https://…/feed.zip", "attribution": "富山地方鉄道 (CC BY 4.0)",
   "licence": "CC BY 4.0", "redistributable": true, "region": "chubu", "titleJa": "富山市内電車", "titleEn": "Toyama trams"}
  ```
  `data.yml` builds `pack-gtfs-toyama-tram.json.gz` and lists it in `packs.json`.
* **Personal-use feed:** users import it in the app (Offline Downloads → Import GTFS).

Stations are merged with the N02 stations by normalised name within 400 to 600 m, and the timetable is remapped to canonical ids.

## 2. Live status
Implement `LiveStatusProvider` and return `LineStatus` objects. Keep the original Japanese text, set `Provenance(fetchedAt, licence)` and `validUntil`, and set `minRequestInterval` in the descriptor to respect the provider's limits:

```dart
class MyStatusProvider implements LiveStatusProvider {
  final HttpGet get;
  MyStatusProvider(this.get);
  @override
  ProviderDescriptor get descriptor => const ProviderDescriptor(id: 'my', nameJa: '…', nameEn: '…',
      url: '…', licence: 'CC BY 4.0', attribution: '…', capabilities: {Capability.disruptions},
      minRequestInterval: Duration(minutes: 2));
  @override
  Future<List<LineStatus>> fetchLineStatus() async { /* fetch + parse */ }
}
```
Register it in `AppState.configureLive()`. Operators publishing **GTFS-RT** need no code: construct `GtfsRtProvider` with the feed URLs and the `stopToStation` map from the matching static import.

## 3. Realtime trip delays / positions
Implement `RealtimeTripProvider` and return a `LiveSnapshot` keyed by the **original** trip ids. The router, boards, tickets and rerouting pick it up automatically.

## 4. Fares
Fares come from GTFS `fare_attributes`/`fare_rules` automatically. For surcharge tables from a properly licensed source, implement `SurchargeSource` and pass it to `FareCalculator`. Values must carry `DataStatus.scheduled` (published) or `estimated`.

## 5. Tests
Add a fixture (fictional names) under `packages/tetsudo_core/test/fixtures/` and a test asserting parsing, status mapping and provenance. Never commit real API keys.
