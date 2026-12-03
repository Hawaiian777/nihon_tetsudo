#!/usr/bin/env python3
"""Builds timetable packs for redistributable GTFS feeds listed in feeds.json
and appends them to <out>/packs.json. Usage: build_gtfs_packs.py feeds.json dist/data"""
import hashlib, io, json, os, subprocess, sys, tempfile, urllib.request, zipfile

feeds_path, out = sys.argv[1], sys.argv[2]
feeds = json.load(open(feeds_path, encoding='utf-8')).get('feeds', [])
idx_path = os.path.join(out, 'packs.json')
idx = json.load(open(idx_path, encoding='utf-8')) if os.path.exists(idx_path) else {'format': 1, 'packs': []}
core = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'packages', 'tetsudo_core')
for f in feeds:
    if not f.get('redistributable'):
        print(f"skip {f['id']}: not marked redistributable"); continue
    data = urllib.request.urlopen(f['url']).read()
    with tempfile.TemporaryDirectory() as d:
        zipfile.ZipFile(io.BytesIO(data)).extractall(d)
        txt_dir = next((r for r, _, fs in os.walk(d) if 'stops.txt' in fs), d)
        dst = os.path.abspath(os.path.join(out, f"pack-gtfs-{f['id']}.json.gz"))
        subprocess.run(['dart', 'run', 'bin/gtfs_to_pack.dart', '--dir', txt_dir, '--id', f['id'],
                        '--attribution', f['attribution'], '--licence', f['licence'], '--redistributable',
                        '--out', dst], cwd=core, check=True)
    b = open(dst, 'rb').read()
    idx['packs'] = [p for p in idx['packs'] if p['id'] != f"gtfs-{f['id']}"] + [{
        'id': f"gtfs-{f['id']}", 'ja': f.get('titleJa', f['id']), 'en': f.get('titleEn', f['id']),
        'file': os.path.basename(dst), 'bytes': len(b), 'sha256': hashlib.sha256(b).hexdigest(),
        'version': idx.get('version', ''), 'region': f.get('region')}]
json.dump(idx, open(idx_path, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
print(f"{len(feeds)} feed(s) processed")
