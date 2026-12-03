# Data-Source Assessment — 日本鉄道 v1.0.0

Researched December 2026. Licences change, especially ODPT "Challenge" datasets, so re-check each source before every release.
The machine-readable copy of this table is `packages/tetsudo_core/lib/src/providers/provider_catalog.dart`. That copy feeds the in-app **Coverage Matrix** screen.

## Summary verdict

| Need | Free, legitimate source that works today | Gap |
|---|---|---|
| Nationwide stations and lines (names, operator, geometry) | **MLIT 国土数値情報 N02 (鉄道)**: covers every passenger railway and tram line in Japan. The 2025-reference edition was published April–May 2026. | No readings, station codes or timetables |
| Kana readings, English names, station codes | **Wikidata** (CC0), matched to N02 by name and distance | Coverage is uneven. Missing readings show as "reading unavailable", never guessed |
| Map geometry | N02 line geometry, drawn by the app's own renderer. **OpenFreeMap** is an optional basemap (no key, no limits stated). | — |
| Timetables, Tokyo area | **ODPT**: Toei (CC BY 4.0, no token) and Tokyo Metro (ODPT Basic Licence, free token). The ODPT-era API also lists Rinkai Line, Tsukuba Express, Tama Monorail, Yurikamome and Yokohama Municipal. | **JR East timetable, train location and GTFS-RT on ODPT are marked "Challenge 2026 only".** Per §21-J these are **excluded** |
| Timetables, other regions | **GTFS-JP feeds** from the GTFS Data Repository (some regional railways and trams, e.g. Toyama Chitetsu city trams) | Many rail feeds carry no stated licence → treated as *not redistributable* (import-on-device only) |
| **JR Hokkaidō timetables** | **None found.** JR Hokkaidō's own search is supplied by 交通新聞社 under commercial terms. An independent December 2026 survey found 0 JR Hokkaidō or Sapporo subway datasets on ODPT and in the GTFS repository | **Priority corridor (New Chitose Airport – Sapporo – Otaru) has no free timetable source.** The app shows "Timetable unavailable" and links to the official pages |
| Live delays, Tokyo | ODPT train-status for Toei (CC BY) and Tokyo Metro (Basic Licence, GTFS-RT Alert also available) | JR East status is Challenge-only → excluded |
| Live delays, Hokkaidō | None machine-readable under an open licence. JR Hokkaidō publishes 列車運行情報 and 列車走行位置 web pages only | App links to them and never scrapes (§21-I) |
| Fares | GTFS `fare_attributes` / `fare_rules` where a feed has them. ODPT railway fares for Toei and Tokyo Metro | JR fares (distance-based tables, surcharges) have no open dataset → "Fare unavailable", with links |
| Weather and earthquakes | JMA public pages and XML feeds (government content, attribution required) | Shown separately from rail status (§21-H) |

## Per-source detail

### A. ODPT — 公共交通オープンデータセンター
* Free developer registration at https://developer.odpt.org/ issues a `consumerKey`.
* Three licence tiers appear in the CKAN catalogue (https://ckan.odpt.org/):
  1. **CC BY 4.0**, e.g. Toei train status. Attribution string: "Bureau of Transportation, Tokyo Metropolitan Government / Association for Open Data of Public Transportation".
  2. **公共交通オープンデータ基本ライセンス (Basic Licence)**, e.g. Tokyo Metro GTFS-RT alerts at `https://api.odpt.org/api/v4/gtfs/realtime/tokyometro_odpt_train_alert?acl:consumerKey=…`. Requires a token and display obligations.
  3. **公共交通オープンデータチャレンジ限定ライセンス**: JR East timetable, location and realtime (Kantō lines only, no Shinkansen), plus Tōkyū, Tōbu, Keiō, Seibu and Keikyū status. Tied to entering the Challenge, so **not used**.
* The app's ODPT provider has an allow-list of operators whose licence is tier 1 or 2. Adding an operator is a one-line change once its licence changes.
* **Offline Downloads → ODPT timetables** fetches stations, railways (with station order and official line colours) and train timetables per railway. It converts them on the device and stores them as a personal pack that expires after 14 days.
* Caching: the app caches ODPT responses only for the in-session TTL, and offline packs never redistribute Basic-Licence data. Each user fetches with their own key.

### B. GTFS / GTFS-RT / GTFS-JP
* MLIT published GTFS-JP spec v4.0 in March 2026. The importer reads standard GTFS plus GTFS-JP extensions (`agency_jp.txt`, `office_jp.txt`, `translations.txt`).
* Repository API pattern: `https://api.gtfs-data.jp/v2/organizations/{org}/feeds/{feed}/files/feed.zip`.
* Most repository feeds are buses. Rail feeds exist for a minority of regional operators and trams.
* Feeds with no stated licence can be imported on the user's own device ("personal import") and are never added to shared packs.

### C. TERAREN Station & Railway API
* Free, no authentication. Data is derived from MLIT N02, operator websites and GSI.
* **Licence, rate limits and redistribution terms are not published.** Used only as an *optional online lookup* (nearby stations and search fallback). Results are never cached into packs.

### D. 駅データ.jp (ekidata)
* Has a free tier (registration) and a paid tier. Last updated 2026-09-14.
* Terms of reuse inside a redistributed app were not confirmed. **Not bundled.** A `--ekidata` input path exists in the build tool for users who accept its terms personally.

### E. OpenStreetMap / OpenFreeMap / OpenRailwayMap
* OSM data is ODbL, so attribution and share-alike apply to derived databases.
* The app **never** uses `tile.openstreetmap.org` (its tile policy forbids heavy app use).
* OpenFreeMap's public instance needs no registration or keys and states no request limits. It serves vector tiles. The optional basemap is off by default.
* OpenRailwayMap's API allows only small-scale, non-commercial use. Not used.

### F. MLIT National Land Numerical Information — N02
* Covers every passenger railway and tram line nationwide, with railway class, operator type, line name and operating company. Stations are modelled as line segments.
* Use terms are set by the 国土情報利用約款. Credit "国土数値情報（鉄道データ）（国土交通省）" and state that the data was processed.
* Data is a yearly snapshot: newly opened or closed lines lag by up to about a year. The pack records the N02 edition and flags it OUTDATED after 18 months.

### G. Wikidata
* CC0. The build tool queries per prefecture to avoid SPARQL timeouts.
* Kana reading uses `P1814`. Station codes use `P296`.
* Readings are cross-checked: when a Wikidata reading conflicts with an operator-supplied reading (from ODPT or GTFS translations), the operator reading wins and the conflict is logged.

### H. Japan Meteorological Agency
* Public XML feeds (`https://www.data.jma.go.jp/developer/xml/feed/`) under the government standard terms. Credit "出典：気象庁ホームページ".
* Shown in its own **Weather** panel. Never converted into a train status.

### I. Official operator websites
* Linked only, never scraped (no automated retrieval permission found for JR Hokkaidō, JR Central, JR West, JR Shikoku or JR Kyūshū).
* Link table: `app/lib/services/official_links.dart`.

## Hokkaidō priority — what you will actually get in v1.0.0

| Feature | New Chitose Airport – Sapporo – Otaru |
|---|---|
| Station names, kanji / kana / rōmaji | ✅ from N02 + Wikidata, after you run the data build |
| Line geometry on the map | ✅ N02 |
| Nearest station (GPS, on-device) | ✅ |
| Timetable, route search, first/last train | ❌ **No free source**. Works automatically once a legitimately licensed GTFS feed is imported (Settings → Data → Import GTFS) |
| Live delays | ❌ link to JR Hokkaidō 列車運行情報 |
| Fares | ❌ "Fare unavailable" + link |
| Ticketed Passenger GPS progress | ✅ on line geometry. ETA is marked UNAVAILABLE without a timetable |

This is the honest state of free data. Requests to JR Hokkaidō (via ODPT membership) and the Sapporo City Transportation Bureau to publish GTFS would close most of the gap without any code change.
