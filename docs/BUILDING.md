# Building 日本鉄道

## Prerequisites

| Target | Needs |
|---|---|
| Engine tests | Dart SDK ≥ 3.4 |
| All app targets | Flutter stable ≥ 3.32, Python 3 + Pillow (icons) |
| Android APK | Android SDK + JDK 17 |
| Windows EXE | Windows 10/11, Visual Studio 2022 with "Desktop development with C++"; Inno Setup 6 for the installer |
| iOS / iPadOS | macOS, Xcode, CocoaPods; **Apple Developer account** to install on devices or publish |
| Web / PWA | Any machine with Flutter |

## 1. Generate platform folders

The repo keeps only `app/lib`, assets and tests. Platform folders come from `flutter create` and are then patched (permissions, icons, PWA manifest, Android desugaring):

```bash
tools/bootstrap_platforms.sh
```

Re-run it after upgrading Flutter. Don't hand-edit `app/android`, `app/ios`, `app/windows` or `app/web`; change `tools/patch_platforms.py` instead.

## 2. Build

```bash
cd app
flutter build apk --release --dart-define=DATA_BASE_URL=https://github.com/<you>/<repo>/releases/download/data-latest/
flutter build windows --release --dart-define=DATA_BASE_URL=…
flutter build ios --release            # needs signing, see below
flutter build web --release --base-href /<repo>/
```

`DATA_BASE_URL` tells the app where `packs.json` lives. Without it, native builds can only use bundled or imported data. The web build fetches `./data/` from its own origin.

### Bundling a region for offline-first installs

```bash
tools/fetch_bundled_packs.sh https://github.com/<you>/<repo>/releases/download/data-latest/ hokkaido
```

This copies the pack into `app/assets/data/`, where it is marked "bundled" in the app.

### Android signing

CI signs with the Flutter **debug key**. That is fine for sideloading but not for Google Play. For a release key:
1. `keytool -genkey -v -keystore release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias nihon`
2. Add a `signingConfigs.release` block to `app/android/app/build.gradle.kts` that reads `key.properties` (see flutter.dev/deployment/android). Then make it part of `patch_platforms.py` so it survives regeneration.
3. **Never commit** the keystore or `key.properties` (both are in `.gitignore`).

### iOS / iPadOS

`build.yml` produces an **unsigned** `Runner.app` zip. That proves the project compiles, but it cannot be installed. To install:
1. Open `app/ios/Runner.xcworkspace` in Xcode, set your Team and a unique bundle id (default `jp.nihontetsudo.nihonTetsudo`).
2. Run on a device, or use *Product → Archive* for TestFlight or the App Store (paid Apple Developer Program).

### Windows installer

```powershell
iscc /DAppVersion=1.0.0 tools\windows\installer.iss   # → dist\NihonTetsudo-1.0.0-windows-setup.exe
```

The EXE is unsigned, so Windows SmartScreen will warn. Code-signing certificates are a paid option.

## 3. CI workflows

| Workflow | Trigger | Produces |
|---|---|---|
| `ci.yml` | push / PR | engine tests, data-tool tests, `flutter analyze`, `flutter test` |
| `build.yml` | tag `v*` or manual | APK, Windows ZIP + installer, unsigned iOS zip, PWA (GitHub Pages) and a GitHub Release |
| `data.yml` | manual (N02 URL) + monthly | `data-latest` release: packs, SQLite, build report |

To enable GitHub Pages: *Settings → Pages → Source: GitHub Actions*.

## 4. Data build (local)

```bash
# Download N02 (鉄道) GeoJSON from https://nlftp.mlit.go.jp/ksj/ (latest edition), unzip, then:
python3 tools/build_dataset.py \
  --n02-stations N02-25_Station.geojson --n02-sections N02-25_RailroadSection.geojson \
  --n02-edition N02-25 --wikidata-cache work/wikidata.json --fetch-wikidata --out dist/data
# Timetable pack from a redistributable GTFS feed:
cd packages/tetsudo_core && dart run bin/gtfs_to_pack.dart --dir feed/ --id myfeed \
  --attribution "Publisher (CC BY 4.0)" --licence "CC BY 4.0" --redistributable --out ../../dist/data/pack-gtfs-myfeed.json.gz
```
