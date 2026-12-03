#!/usr/bin/env bash
# Generates the platform folders (android/ ios/ windows/ web/) with
# `flutter create`, then applies 日本鉄道 patches (permissions, icons, PWA).
# Safe to re-run. Usage: tools/bootstrap_platforms.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT/app"
flutter create . --platforms=android,ios,windows,web --org jp.nihontetsudo --project-name nihon_tetsudo --no-overwrite
python3 -m pip install --quiet pillow 2>/dev/null || python3 -m pip install --quiet --break-system-packages pillow || true
python3 "$ROOT/tools/patch_platforms.py"
# flutter create adds a counter-app widget test; ours lives in test/app_test.dart.
rm -f "$ROOT/app/test/widget_test.dart"
echo "Platform folders ready."
