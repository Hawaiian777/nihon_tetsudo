# API configuration & free developer registration

No paid API, subscription or credit card is needed anywhere. All keys are optional; without them the app still works with offline data.

## ODPT — 公共交通オープンデータセンター (free)

Enables Tokyo Metro and other **Basic-Licence** operators' live status. Toei data is CC BY 4.0 and works without a key.

1. Go to https://developer.odpt.org/ and create a developer account (free; e-mail verification).
2. Accept the terms. Your **consumer key (アクセストークン)** is shown on the account page.
3. In the app: **Settings → Data & privacy → ODPT API key**. The key is stored in the device keystore (Android Keystore, iOS Keychain, Windows Credential Locker, or browser storage on web). It is never stored in source code or sent anywhere but `api.odpt.org`.
4. Each user registers their own key. Do **not** embed a shared key in public builds; the ODPT terms make the key holder responsible.

**Datasets deliberately not used:** anything labelled *公共交通オープンデータチャレンジ限定* (Challenge-only), for example JR East timetables, train locations and GTFS-RT. These are tied to entering the yearly Challenge and expire. When an operator moves to the Basic Licence or CC BY, add it to `odptAllowedOperators` in `packages/tetsudo_core/lib/src/providers/odpt.dart`.

## Wikidata (no key)

Used only by `tools/build_dataset.py` at build time. The tool sends a descriptive User-Agent, queries one prefecture at a time and sleeps between queries, per Wikidata's query-service etiquette.

## JMA 気象庁 (no key)

The app reads the public Atom feed `https://www.data.jma.go.jp/developer/xml/feed/extra.xml`, at most every 5 minutes. Attribution: 「出典：気象庁ホームページ」.

## Map tiles (no key; optional)

The map draws railway geometry itself on black, so no tile service is needed. You can set a **raster** tile URL under Settings → Basemap. Only use services whose terms allow app use. `tile.openstreetmap.org` is blocked by the app because its policy forbids heavy app use. OpenFreeMap (no key, no stated request limits) serves *vector* tiles; vector support is on the roadmap.

## TERAREN Station & Railway API (no key; optional)

Off by default (Settings → *online station lookup*). Its licence, caching and redistribution terms are not published, so results are never cached or bundled.
