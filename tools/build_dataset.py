#!/usr/bin/env python3
"""
日本鉄道 — nationwide station/line dataset builder.

Inputs (all free, legitimately licensed):
  * MLIT 国土数値情報 N02 鉄道データ — GeoJSON (Station + RailroadSection)
    https://nlftp.mlit.go.jp/ksj/  (国土情報利用約款; attribution required)
  * Wikidata (CC0) — kana readings (P1814), English names, station codes (P296),
    prefecture (via P131* → ISO 3166-2 P300). Fetched per prefecture, cached.

Outputs (in --out):
  * nihon_tetsudo.sqlite            canonical database (tools/schema.sql)
  * pack-<region>.json.gz           offline packs per region (format 1)
  * pack-nationwide-stations.json.gz all stations + lines, no timetables
  * packs.json                      index: id, size, sha256, version, validUntil
  * build-report.md                 coverage + conflicts

Readings are NEVER guessed from kanji. A station with no Wikidata reading
ships with kana_quality = missing and the app shows "reading unavailable".

Standard library only (Python 3.9+).
"""
from __future__ import annotations

import argparse
import datetime as dt
import gzip
import hashlib
import json
import math
import os
import re
import sqlite3
import sys
import time
import urllib.parse
import urllib.request
from collections import defaultdict

HERE = os.path.dirname(os.path.abspath(__file__))
SPARQL = "https://query.wikidata.org/sparql"
UA = "NihonTetsudoDatasetBuilder/1.0 (https://github.com/; open-source railway app)"

N02_KIND = {1: "新幹線", 2: "JR在来線", 3: "公営鉄道", 4: "民営鉄道", 5: "第三セクター"}

REGION_OF_PREF = {}
for code in range(1, 48):
    REGION_OF_PREF[code] = (
        "hokkaido" if code == 1 else
        "tohoku" if code <= 7 else
        "kanto" if code <= 14 else
        "chubu" if code <= 23 else
        "kansai" if code <= 30 else
        "chugoku" if code <= 35 else
        "shikoku" if code <= 39 else
        "kyushu")

REGION_TITLES = {
    "hokkaido": ("北海道", "Hokkaidō"), "tohoku": ("東北", "Tōhoku"), "kanto": ("関東", "Kantō"),
    "chubu": ("中部", "Chūbu"), "kansai": ("関西", "Kansai"), "chugoku": ("中国", "Chūgoku"),
    "shikoku": ("四国", "Shikoku"), "kyushu": ("九州", "Kyūshū"),
}

N02_ATTRIBUTION = "「国土数値情報（鉄道データ）」（国土交通省）を加工して作成"
WD_ATTRIBUTION = "Wikidata (CC0)"


# ---------------------------------------------------------------- helpers
def haversine(a, b):
    r = 6371008.8
    p1, p2 = math.radians(a[0]), math.radians(b[0])
    dp, dl = p2 - p1, math.radians(b[1] - a[1])
    h = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * r * math.atan2(math.sqrt(h), math.sqrt(1 - h))


def hira(s: str) -> str:
    return "".join(chr(ord(c) - 0x60) if 0x30A1 <= ord(c) <= 0x30F6 else c for c in s)


def norm_name(s: str) -> str:
    """N02 names have no 駅 suffix; Wikidata labels usually do, plus
    disambiguators like 「大沼駅 (北海道)」."""
    s = s.strip()
    s = re.sub(r"[（(][^）)]*[）)]$", "", s).strip()
    if s.endswith("駅") and len(s) > 1:
        s = s[:-1]
    return s


def strip_kana_eki(kana: str, label: str) -> str:
    k = hira(kana.strip()).replace(" ", "")
    base = re.sub(r"\s*[（(][^）)]*[）)]$", "", label.strip()).strip()
    if base.endswith("駅") and k.endswith("えき") and len(k) > 2:
        k = k[:-2]
    return k


def strip_en_station(en: str) -> str:
    return re.sub(r"\s+(Station|Stop)$", "", en.strip())


def centroid(coords):
    """coords: list of [lon, lat] (GeoJSON order) → (lat, lon)."""
    if not coords:
        return None
    xs = [c[0] for c in coords]
    ys = [c[1] for c in coords]
    return (sum(ys) / len(ys), sum(xs) / len(xs))


def flatten_lines(geom):
    t = geom.get("type")
    if t == "LineString":
        return [geom["coordinates"]]
    if t == "MultiLineString":
        return list(geom["coordinates"])
    if t == "Point":
        return [[geom["coordinates"]]]
    return []


def simplify(points, tol=0.00008):
    """Douglas–Peucker in degrees (≈ 8 m) to keep packs small."""
    if len(points) < 3:
        return points
    a, b = points[0], points[-1]

    def dist(p):
        ax, ay, bx, by, px, py = a[0], a[1], b[0], b[1], p[0], p[1]
        dx, dy = bx - ax, by - ay
        if dx == 0 and dy == 0:
            return math.hypot(px - ax, py - ay)
        t = max(0, min(1, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)))
        return math.hypot(px - (ax + t * dx), py - (ay + t * dy))

    idx, dmax = 0, 0.0
    for i in range(1, len(points) - 1):
        d = dist(points[i])
        if d > dmax:
            idx, dmax = i, d
    if dmax > tol:
        return simplify(points[: idx + 1], tol)[:-1] + simplify(points[idx:], tol)
    return [a, b]


def load_geojson(path, max_bytes=1_500_000_000):
    if os.path.getsize(path) > max_bytes:
        sys.exit(f"Refusing implausibly large file: {path}")
    opener = gzip.open if path.endswith(".gz") else open
    with opener(path, "rt", encoding="utf-8-sig") as f:
        data = json.load(f)
    if data.get("type") != "FeatureCollection":
        sys.exit(f"{path}: not a GeoJSON FeatureCollection")
    return data["features"]


# ------------------------------------------------------------- wikidata
def sparql(query: str, retries=3):
    url = SPARQL + "?" + urllib.parse.urlencode({"query": query, "format": "json"})
    req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept": "application/sparql-results+json"})
    for attempt in range(retries):
        try:
            with urllib.request.urlopen(req, timeout=180) as r:
                return json.load(r)["results"]["bindings"]
        except Exception as e:  # noqa: BLE001
            wait = 15 * (attempt + 1)
            print(f"  SPARQL error ({e}); retrying in {wait}s", file=sys.stderr)
            time.sleep(wait)
    return None  # caller decides; one slow prefecture must not stop the build


# Light query: at most one subclass step and up to three administrative levels
# (ward → city → prefecture). Unbounded P279*/P131* paths time out for Tokyo.
STATION_QUERY = """
  SELECT ?item ?ja ?kana ?en ?code ?coord WHERE {{
    ?item wdt:P31/wdt:P279? wd:Q55488 ;
          wdt:P131/wdt:P131?/wdt:P131? wd:{qid} .
    ?item rdfs:label ?ja FILTER(lang(?ja) = "ja")
    OPTIONAL {{ ?item wdt:P1814 ?kana }}
    OPTIONAL {{ ?item rdfs:label ?en FILTER(lang(?en) = "en") }}
    OPTIONAL {{ ?item wdt:P296 ?code }}
    OPTIONAL {{ ?item wdt:P625 ?coord }}
  }}"""

# Fallback for very large prefectures: only what matching needs (label + coordinates),
# then readings in a second small query.
STATION_QUERY_MIN = """
  SELECT ?item ?ja ?coord ?kana WHERE {{
    ?item wdt:P31 wd:Q55488 ; wdt:P131/wdt:P131?/wdt:P131? wd:{qid} ; wdt:P625 ?coord .
    ?item rdfs:label ?ja FILTER(lang(?ja) = "ja")
    OPTIONAL {{ ?item wdt:P1814 ?kana }}
  }}"""


def _rows(bindings, code):
    out = []
    for r in bindings:
        coord = r.get("coord", {}).get("value")
        lat = lon = None
        if coord:
            m2 = re.match(r"Point\(([-\d.]+) ([-\d.]+)\)", coord)
            if m2:
                lon, lat = float(m2.group(1)), float(m2.group(2))
        out.append({
            "qid": r["item"]["value"].rsplit("/", 1)[-1],
            "ja": r["ja"]["value"],
            "kana": r.get("kana", {}).get("value"),
            "en": r.get("en", {}).get("value"),
            "code": r.get("code", {}).get("value"),
            "lat": lat, "lon": lon, "pref": code,
        })
    return out


def fetch_wikidata(cache: dict, cache_path=None, refresh=False):
    """Fetches per prefecture, resuming from [cache] ({"13": [rows…]}) and saving
    after every prefecture, so a timeout never loses earlier work."""
    prefs = sparql("""
      SELECT ?pref ?iso WHERE { ?pref wdt:P31 wd:Q50337 ; wdt:P300 ?iso . }""")
    if prefs is None:
        print("  Wikidata unavailable — building without new readings", file=sys.stderr)
        return cache, ["all"]
    failed = []
    todo = []
    for p in prefs:
        m = re.match(r"JP-(\d\d)$", p["iso"]["value"])
        if m:
            todo.append((int(m.group(1)), p["pref"]["value"].rsplit("/", 1)[-1]))
    for code, qid in sorted(todo):
        if not refresh and str(code) in cache:
            continue
        print(f"  Wikidata: prefecture {code:02d} ({qid})", file=sys.stderr)
        b = sparql(STATION_QUERY.format(qid=qid))
        if b is None:
            print(f"  … retrying prefecture {code:02d} with the minimal query", file=sys.stderr)
            b = sparql(STATION_QUERY_MIN.format(qid=qid))
        if b is None:
            failed.append(code)
            continue
        cache[str(code)] = _rows(b, code)
        if cache_path:
            with open(cache_path, "w", encoding="utf-8") as f:
                json.dump(cache, f, ensure_ascii=False)
        time.sleep(3)  # be polite to the public endpoint
    return cache, failed


def group_wikidata(rows):
    """Collapse SPARQL rows (one per optional combination) to one per item."""
    items = {}
    for r in rows:
        it = items.setdefault(r["qid"], {"qid": r["qid"], "ja": r["ja"], "kana": set(), "en": None,
                                         "codes": set(), "lat": r["lat"], "lon": r["lon"], "pref": r["pref"]})
        if r.get("kana"):
            it["kana"].add(r["kana"])
        if r.get("en") and not it["en"]:
            it["en"] = r["en"]
        if r.get("code"):
            it["codes"].add(r["code"])
        if it["lat"] is None and r["lat"] is not None:
            it["lat"], it["lon"] = r["lat"], r["lon"]
    return list(items.values())


# ------------------------------------------------------------------ build
def build(args):
    os.makedirs(args.out, exist_ok=True)
    built = dt.datetime.now(dt.timezone.utc).replace(microsecond=0)
    version = args.version or built.strftime("%Y.%m.%d")
    valid_until = (built + dt.timedelta(days=30 * args.valid_months)).date().isoformat()
    report = [f"# Build report — {version}", ""]

    st_features = load_geojson(args.n02_stations)
    sec_features = load_geojson(args.n02_sections) if args.n02_sections else []
    print(f"N02: {len(st_features)} station segments, {len(sec_features)} rail sections", file=sys.stderr)

    # ---- operators & lines from N02
    operators, lines, line_geom = {}, {}, defaultdict(list)

    def op_id(name):
        return "n02op:" + hashlib.sha1(name.encode()).hexdigest()[:10]

    def line_id(op, name):
        return "n02ln:" + hashlib.sha1(f"{op}|{name}".encode()).hexdigest()[:12]

    def ensure_line(props):
        opn = props.get("N02_004") or "不明"
        ln = props.get("N02_003") or "不明"
        oid = op_id(opn)
        if oid not in operators:
            kind = props.get("N02_002")
            operators[oid] = {"id": oid, "ja": opn, "kind": int(kind) if str(kind).isdigit() else None}
        lid = line_id(oid, ln)
        if lid not in lines:
            rc = props.get("N02_001")
            lines[lid] = {"id": lid, "op": oid, "ja": ln, "rail_class": int(rc) if str(rc).isdigit() else None}
        return lid

    for f in sec_features:
        lid = ensure_line(f.get("properties", {}))
        for seg in flatten_lines(f.get("geometry") or {}):
            pts = simplify([[round(c[0], 5), round(c[1], 5)] for c in seg])
            line_geom[lid].append([[p[1], p[0]] for p in pts])  # → [lat, lon]

    # ---- stations: group N02 segments by group code (N02_005g) or name+line
    groups = {}
    for f in st_features:
        p = f.get("properties", {})
        name = (p.get("N02_005") or "").strip()
        if not name:
            continue
        lid = ensure_line(p)
        coords = [c for seg in flatten_lines(f.get("geometry") or {}) for c in seg]
        c = centroid(coords)
        gkey = p.get("N02_005g") or f"{name}|{lid}"
        g = groups.setdefault(gkey, {"name": name, "lines": set(), "pts": [], "codes": set()})
        g["lines"].add(lid)
        if c:
            g["pts"].append(c)
        if p.get("N02_005c"):
            g["codes"].add(str(p["N02_005c"]))

    # Merge groups with identical name within 400 m (older editions lack N02_005g).
    stations = []
    by_name = defaultdict(list)
    for gkey, g in groups.items():
        loc = (sum(x[0] for x in g["pts"]) / len(g["pts"]), sum(x[1] for x in g["pts"]) / len(g["pts"])) if g["pts"] else None
        merged = False
        for s in by_name[g["name"]]:
            if loc and s["loc"] and haversine(loc, s["loc"]) < 400:
                s["lines"] |= g["lines"]
                s["n02codes"] |= g["codes"]
                merged = True
                break
        if not merged:
            s = {"id": "n02:" + hashlib.sha1(f"{g['name']}|{gkey}".encode()).hexdigest()[:12],
                 "kanji": g["name"], "loc": loc, "lines": set(g["lines"]), "n02codes": set(g["codes"]),
                 "kana": None, "kq": 2, "romaji": None, "rq": 2, "en": None, "codes": set(),
                 "pref": None, "wd": None}
            by_name[g["name"]].append(s)
            stations.append(s)
    report.append(f"- N02 stations (merged): **{len(stations)}**, lines: **{len(lines)}**, operators: **{len(operators)}**")

    # ---- Wikidata enrichment
    cache = {}
    if args.wikidata_cache and os.path.exists(args.wikidata_cache):
        with open(args.wikidata_cache, encoding="utf-8") as f:
            loaded = json.load(f)
        if isinstance(loaded, list):  # old flat format / test fixtures
            for r in loaded:
                cache.setdefault(str(r.get("pref")), []).append(r)
        else:
            cache = loaded
        print(f"Wikidata: {sum(len(v) for v in cache.values())} cached rows", file=sys.stderr)
    failed = []
    if args.fetch_wikidata:
        cache, failed = fetch_wikidata(cache, args.wikidata_cache, refresh=args.refresh_wikidata)
    wd_rows = [r for rows in cache.values() for r in rows]
    items = group_wikidata(wd_rows)
    wd_by_name = defaultdict(list)
    for it in items:
        wd_by_name[norm_name(it["ja"])].append(it)

    matched = with_kana = 0
    conflicts = []
    for s in stations:
        best, bestd = None, 1e18
        for it in wd_by_name.get(s["kanji"], []):
            if it["lat"] is None or s["loc"] is None:
                continue
            d = haversine(s["loc"], (it["lat"], it["lon"]))
            if d < bestd:
                best, bestd = it, d
        if best is None or bestd > args.match_radius:
            continue
        matched += 1
        s["wd"] = best["qid"]
        s["pref"] = best["pref"]
        kanas = {strip_kana_eki(k, best["ja"]) for k in best["kana"]}
        if len(kanas) == 1:
            s["kana"], s["kq"] = kanas.pop(), 0
            with_kana += 1
        elif len(kanas) > 1:
            conflicts.append(("reading", f"{s['kanji']} ({best['qid']}): {sorted(kanas)} — left unset"))
        if best["en"]:
            s["en"] = strip_en_station(best["en"])
            s["romaji"], s["rq"] = s["en"], 0
        s["codes"] |= {c for c in best["codes"] if len(c) <= 8}

    # Prefecture for unmatched stations: copy from the nearest matched station
    # (data-derived, never from guessed boundaries). Max 15 km.
    known = [s for s in stations if s["pref"] and s["loc"]]
    for s in stations:
        if s["pref"] or not s["loc"]:
            continue
        near, nd = None, 15000
        for k in known:
            if abs(k["loc"][0] - s["loc"][0]) > 0.2 or abs(k["loc"][1] - s["loc"][1]) > 0.3:
                continue
            d = haversine(s["loc"], k["loc"])
            if d < nd:
                near, nd = k, d
        if near:
            s["pref"] = near["pref"]

    report.append(f"- Wikidata items: {len(items)}; stations matched: **{matched}** "
                  f"({100 * matched / max(1, len(stations)):.1f}%); verified kana: **{with_kana}**")
    report.append(f"- Stations without a reading (shown as 'reading unavailable'): {len(stations) - with_kana}")
    report.append(f"- Stations without prefecture/region: {sum(1 for s in stations if not s['pref'])}")
    if failed:
        report.append(f"- ⚠ Wikidata timed out for prefecture(s) {failed}: their stations have no readings yet; "
                      "the next run resumes from the cache")

    # ---- SQLite
    db_path = os.path.join(args.out, "nihon_tetsudo.sqlite")
    if os.path.exists(db_path):
        os.remove(db_path)
    db = sqlite3.connect(db_path)
    with open(os.path.join(HERE, "schema.sql"), encoding="utf-8") as f:
        db.executescript(f.read())
    fetched = built.isoformat()
    db.executemany("INSERT INTO sources VALUES (?,?,?,?,?,?)", [
        ("n02", N02_ATTRIBUTION, "国土情報利用約款", fetched, args.n02_edition, 1),
        ("wikidata", WD_ATTRIBUTION, "CC0 1.0", fetched, None, 1),
    ])
    db.executemany("INSERT INTO meta VALUES (?,?)", [
        ("format", "1"), ("version", version), ("built", fetched), ("valid_until", valid_until)])
    db.executemany("INSERT INTO operators(id,name_ja,kind,source) VALUES (?,?,?,'n02')",
                   [(o["id"], o["ja"], o["kind"]) for o in operators.values()])
    db.executemany("INSERT INTO lines(id,operator_id,name_ja,rail_class,source) VALUES (?,?,?,?,'n02')",
                   [(l["id"], l["op"], l["ja"], l["rail_class"]) for l in lines.values()])
    db.executemany("INSERT INTO line_geometry VALUES (?,?,?)",
                   [(lid, i, json.dumps(seg)) for lid, segs in line_geom.items() for i, seg in enumerate(segs)])
    for s in stations:
        db.execute("INSERT INTO stations VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,'n02')", (
            s["id"], s["kanji"], s["kana"], s["kq"], s["romaji"], s["rq"], s["en"],
            s["loc"][0] if s["loc"] else None, s["loc"][1] if s["loc"] else None,
            s["pref"], REGION_OF_PREF.get(s["pref"], "unknown"), s["wd"], None))
        db.executemany("INSERT OR IGNORE INTO station_codes VALUES (?,?)", [(s["id"], c) for c in sorted(s["codes"])])
        db.executemany("INSERT OR IGNORE INTO station_lines VALUES (?,?)", [(s["id"], l) for l in sorted(s["lines"])])
    db.executemany("INSERT INTO conflicts VALUES (?,?)", conflicts)
    db.commit()
    db.close()

    # ---- packs
    def station_json(s):
        n = {"k": s["kanji"], "hq": s["kq"], "rq": s["rq"]}
        if s["kana"]:
            n["h"] = s["kana"]
        if s["romaji"]:
            n["r"] = s["romaji"]
        if s["en"]:
            n["e"] = s["en"]
        j = {"id": s["id"], "n": n, "l": sorted(s["lines"]),
             "o": sorted({lines[l]["op"] for l in s["lines"] if l in lines}),
             "rg": REGION_OF_PREF.get(s["pref"], "unknown")}
        if s["loc"]:
            j["ll"] = [round(s["loc"][0], 6), round(s["loc"][1], 6)]
        if s["codes"]:
            j["c"] = sorted(s["codes"])
        if s["pref"]:
            j["p"] = s["pref"]
        if s["wd"]:
            j["wd"] = s["wd"]
        return j

    def line_json(lid):
        l = lines[lid]
        return {"id": lid, "op": l["op"], "ja": l["ja"], "s": [], "g": line_geom.get(lid, [])}

    def op_json(oid):
        return {"id": oid, "ja": operators[oid]["ja"]}

    sources = [
        {"p": "n02", "a": N02_ATTRIBUTION, "f": fetched, "l": "国土情報利用約款"},
        {"p": "wikidata", "a": WD_ATTRIBUTION, "f": fetched, "l": "CC0 1.0"},
    ]

    def write_pack(pid, ja, en, region, sts):
        lids = sorted({l for s in sts for l in s["lines"] if l in lines})
        oids = sorted({lines[l]["op"] for l in lids})
        pack = {
            "meta": {"id": pid, "ja": ja, "en": en, **({"region": region} if region else {}),
                     "version": version, "built": fetched, "validUntil": valid_until,
                     "sources": sources, "format": 1, "redist": True},
            "operators": [op_json(o) for o in oids],
            "lines": [line_json(l) for l in lids],
            "stations": [station_json(s) for s in sts],
        }
        raw = json.dumps(pack, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
        path = os.path.join(args.out, f"pack-{pid}.json.gz")
        with gzip.open(path, "wb", compresslevel=9) as f:
            f.write(raw)
        data = open(path, "rb").read()
        return {"id": pid, "ja": ja, "en": en, "region": region, "file": os.path.basename(path),
                "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest(), "stations": len(sts),
                "version": version, "validUntil": valid_until}

    index = []
    by_region = defaultdict(list)
    for s in stations:
        by_region[REGION_OF_PREF.get(s["pref"], "unknown")].append(s)
    for rid, (ja, en) in REGION_TITLES.items():
        if by_region.get(rid):
            index.append(write_pack(rid, f"{ja}の駅・路線", f"{en} stations & lines", rid, by_region[rid]))
    index.append(write_pack("nationwide-stations", "全国の駅・路線", "Nationwide stations & lines", None, stations))
    with open(os.path.join(args.out, "packs.json"), "w", encoding="utf-8") as f:
        json.dump({"format": 1, "version": version, "packs": index}, f, ensure_ascii=False, indent=1)

    report.append("")
    report.append("| Pack | Stations | Size |")
    report.append("|---|---:|---:|")
    for p in index:
        report.append(f"| {p['id']} | {p['stations']} | {p['bytes'] / 1024:.0f} KiB |")
    if conflicts:
        report.append("")
        report.append(f"## Conflicts ({len(conflicts)}) — left unset, not guessed")
        report += [f"- {k}: {d}" for k, d in conflicts[:200]]
    with open(os.path.join(args.out, "build-report.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(report) + "\n")
    print("\n".join(report), file=sys.stderr)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--n02-stations", required=True, help="N02 *_Station.geojson (or .geojson.gz)")
    ap.add_argument("--n02-sections", help="N02 *_RailroadSection.geojson (line geometry)")
    ap.add_argument("--n02-edition", default="N02", help="edition label, e.g. N02-25")
    ap.add_argument("--wikidata-cache", help="JSON cache of Wikidata rows (read, or written after fetch)")
    ap.add_argument("--fetch-wikidata", action="store_true", help="query Wikidata (network)")
    ap.add_argument("--refresh-wikidata", action="store_true", help="ignore cache and re-fetch")
    ap.add_argument("--match-radius", type=float, default=1500, help="N02↔Wikidata max distance (m)")
    ap.add_argument("--valid-months", type=int, default=18, help="pack validity before OUTDATED")
    ap.add_argument("--version", help="dataset version label (default: YYYY.MM.DD)")
    ap.add_argument("--out", default="dist/data")
    build(ap.parse_args())


if __name__ == "__main__":
    main()
