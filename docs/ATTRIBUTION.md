# Source attribution & licensing

The app shows this information under **Settings → Privacy & licences**, and on every data card ("Source: … · updated hh:mm").

| Source | Licence / terms | Required attribution | Used for | Cached offline? |
|---|---|---|---|---|
| 国土数値情報 鉄道データ (N02), MLIT | 国土情報利用約款 | 「国土数値情報（鉄道データ）」（国土交通省）を加工して作成 | Stations, lines, operators, geometry | Yes (packs) |
| Wikidata | CC0 1.0 | (courtesy) Wikidata | Kana readings, English names, station codes, prefecture | Yes |
| ODPT — Toei | CC BY 4.0 | 東京都交通局・公共交通オープンデータ協議会 | Timetables, status | Session only |
| ODPT — Tokyo Metro & other Basic-Licence operators | 公共交通オープンデータ基本ライセンス | Per operator + 公共交通オープンデータ協議会 | Timetables, status | Session only (no redistribution) |
| GTFS feeds (per feed) | As stated by publisher | As stated | Timetables, fares | Public packs only if redistributable |
| User-imported GTFS | User's own terms | As entered | Timetables | On that device only |
| JMA 気象庁 | 政府標準利用規約 (PDL 1.0 compatible) | 出典：気象庁ホームページ | Weather warnings | Session only |
| OpenStreetMap (optional basemap) | ODbL | © OpenStreetMap contributors | Basemap | Per tile provider's policy |

## Original assets

* **App icon, cartoon trains, ticket artwork and stamps** were drawn in code or SVG for this project. They are original, based on no livery, mascot or official design, and are covered by the code licence.
* **Arrival chime** (`app/assets/sounds/arrival_chime.wav`) is an original arpeggio synthesised for this project.
* **Commemorative stamps** are personal souvenirs. They are labelled as not official 駅スタンプ.

## Third-party code

The Flutter packages listed in `app/pubspec.yaml` keep their own licences, viewable in-app via *About → Licences*.
