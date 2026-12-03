#!/usr/bin/env bash
# Copies published data packs into a build so they work offline / same-origin.
#   tools/fetch_bundled_packs.sh <base-url> <pack-id|all> [dest-dir]
# Default dest is app/assets/data (bundled into native apps as "bundled" packs).
set -euo pipefail
BASE="${1%/}/"; WHICH="$2"; DEST="${3:-$(dirname "$0")/../app/assets/data}"
mkdir -p "$DEST"
curl -fsSL "${BASE}packs.json" -o /tmp/packs.json
python3 - "$WHICH" "$DEST" "$BASE" <<'PY'
import json, sys, urllib.request, hashlib, os
which, dest, base = sys.argv[1], sys.argv[2], sys.argv[3]
idx = json.load(open('/tmp/packs.json'))
keep = [p for p in idx['packs'] if which == 'all' or p['id'] == which]
for p in keep:
    data = urllib.request.urlopen(base + p['file']).read()
    if p.get('sha256') and hashlib.sha256(data).hexdigest() != p['sha256']:
        sys.exit(f"checksum mismatch for {p['file']}")
    open(os.path.join(dest, p['file']), 'wb').write(data)
    print('bundled', p['file'], len(data))
idx['packs'] = keep
json.dump(idx, open(os.path.join(dest, 'packs.json'), 'w'), ensure_ascii=False, indent=1)
PY
