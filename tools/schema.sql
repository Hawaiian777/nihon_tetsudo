-- 日本鉄道 railway database schema (format 1).
-- Canonical store produced by tools/build_dataset.py; offline packs
-- (pack-*.json.gz) are exported from it for the app.

PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS meta (
  key   TEXT PRIMARY KEY,
  value TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS sources (
  id          TEXT PRIMARY KEY,          -- 'n02', 'wikidata', 'gtfs:<feed>' …
  attribution TEXT NOT NULL,
  licence     TEXT,
  fetched_at  TEXT,                      -- ISO 8601 UTC
  edition     TEXT,                      -- e.g. 'N02-25'
  redistributable INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS operators (
  id       TEXT PRIMARY KEY,
  name_ja  TEXT NOT NULL,
  name_en  TEXT,
  kind     INTEGER,                      -- N02_002: 1 新幹線 2 JR在来線 3 公営 4 民営 5 第三セクター
  url      TEXT,
  ic_area  TEXT,
  source   TEXT REFERENCES sources(id)
);

CREATE TABLE IF NOT EXISTS lines (
  id          TEXT PRIMARY KEY,
  operator_id TEXT NOT NULL REFERENCES operators(id),
  name_ja     TEXT NOT NULL,
  name_en     TEXT,
  color_argb  INTEGER,
  rail_class  INTEGER,                   -- N02_001
  source      TEXT REFERENCES sources(id)
);

CREATE TABLE IF NOT EXISTS line_geometry (
  line_id TEXT NOT NULL REFERENCES lines(id),
  seq     INTEGER NOT NULL,
  coords  TEXT NOT NULL,                 -- JSON [[lat,lon],…]
  PRIMARY KEY (line_id, seq)
);

CREATE TABLE IF NOT EXISTS stations (
  id            TEXT PRIMARY KEY,
  name_kanji    TEXT NOT NULL,
  name_kana     TEXT,
  kana_quality  INTEGER NOT NULL DEFAULT 2,   -- 0 verified, 1 derived, 2 missing
  name_romaji   TEXT,
  romaji_quality INTEGER NOT NULL DEFAULT 2,
  name_en       TEXT,
  lat           REAL,
  lon           REAL,
  prefecture    INTEGER,                      -- JIS X 0401
  region        TEXT,
  wikidata      TEXT,
  official_url  TEXT,
  source        TEXT REFERENCES sources(id)
);
CREATE INDEX IF NOT EXISTS idx_stations_name ON stations(name_kanji);
CREATE INDEX IF NOT EXISTS idx_stations_kana ON stations(name_kana);
CREATE INDEX IF NOT EXISTS idx_stations_geo  ON stations(lat, lon);

CREATE TABLE IF NOT EXISTS station_codes (
  station_id TEXT NOT NULL REFERENCES stations(id),
  code       TEXT NOT NULL,
  PRIMARY KEY (station_id, code)
);

CREATE TABLE IF NOT EXISTS station_lines (
  station_id TEXT NOT NULL REFERENCES stations(id),
  line_id    TEXT NOT NULL REFERENCES lines(id),
  PRIMARY KEY (station_id, line_id)
);

-- Timetables (filled from licensed GTFS via bin/gtfs_to_pack.dart or imports)
CREATE TABLE IF NOT EXISTS trips (
  id          TEXT PRIMARY KEY,
  feed        TEXT NOT NULL REFERENCES sources(id),
  service_id  TEXT NOT NULL,
  short_name  TEXT,
  headsign    TEXT,
  category    TEXT NOT NULL,
  tags        TEXT,                        -- JSON array
  named       TEXT,
  json        TEXT NOT NULL                -- full TimetableTrip JSON
);

CREATE TABLE IF NOT EXISTS stop_times (
  trip_id    TEXT NOT NULL REFERENCES trips(id),
  seq        INTEGER NOT NULL,
  station_id TEXT NOT NULL,
  arr        INTEGER NOT NULL,             -- service seconds (may exceed 86400)
  dep        INTEGER NOT NULL,
  platform   TEXT,
  PRIMARY KEY (trip_id, seq)
);
CREATE INDEX IF NOT EXISTS idx_stop_times_station ON stop_times(station_id, dep);

CREATE TABLE IF NOT EXISTS conflicts (
  kind    TEXT NOT NULL,
  detail  TEXT NOT NULL
);
