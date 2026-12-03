#!/usr/bin/env python3
"""Assertions on the fixture build (run by CI after build_dataset.py)."""
import gzip, json, sqlite3, sys
out = sys.argv[1]
db = sqlite3.connect(f"{out}/nihon_tetsudo.sqlite")
rows = {r[0]: r[1:] for r in db.execute("select name_kanji, name_kana, kana_quality, region from stations")}
assert rows['甲'] == ('こう', 0, 'hokkaido'), rows['甲']
assert rows['乙'] == ('おつ', 0, 'hokkaido'), rows['乙']          # 「えき」 suffix stripped, katakana normalised
assert rows['丙'][0] is None and rows['丙'][1] == 2, rows['丙']    # conflicting readings left unset, never guessed
assert db.execute("select count(*) from conflicts").fetchone()[0] == 1
pack = json.load(gzip.open(f"{out}/pack-hokkaido.json.gz"))
assert pack['meta']['format'] == 1 and pack['meta']['sources']
otsu = next(s for s in pack['stations'] if s['n']['k'] == '乙')
assert len(otsu['l']) == 2, "station on two lines merged into one"
idx = json.load(open(f"{out}/packs.json"))
assert {p['id'] for p in idx['packs']} >= {'hokkaido', 'kansai', 'nationwide-stations'}
print("dataset fixture checks passed")
