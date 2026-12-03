#!/usr/bin/env python3
"""Applies 日本鉄道 settings to the platform folders that `flutter create`
generates (permissions, names, icons, PWA manifest, Android desugaring).

Run from the repository root after:
  cd app && flutter create . --platforms=android,ios,windows,web --org jp.nihontetsudo --project-name nihon_tetsudo
Idempotent: safe to run repeatedly. Requires Pillow for icon generation.
"""
import json
import os
import re
import sys

APP = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "app")
ICON = os.path.join(APP, "assets", "icon", "icon.png")
ICON_FG = os.path.join(APP, "assets", "icon", "icon_foreground.png")
ICON_MASK = os.path.join(APP, "assets", "icon", "icon_maskable.png")
NEON = "#39FF14"

try:
    from PIL import Image
except ImportError:  # pragma: no cover
    Image = None
    print("Pillow not installed — icons skipped (pip install pillow)", file=sys.stderr)


def read(p):
    with open(p, encoding="utf-8") as f:
        return f.read()


def write(p, s):
    with open(p, "w", encoding="utf-8") as f:
        f.write(s)


def resize(src, dst, size, bg=None):
    if Image is None:
        return
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    im = Image.open(src).convert("RGBA").resize((size, size), Image.LANCZOS)
    if bg is not None:
        base = Image.new("RGBA", im.size, bg)
        base.paste(im, (0, 0), im)
        im = base.convert("RGB")
    im.save(dst)


# ------------------------------------------------------------------ Android
def android():
    man = os.path.join(APP, "android", "app", "src", "main", "AndroidManifest.xml")
    if not os.path.exists(man):
        return
    s = read(man)
    perms = ["INTERNET", "ACCESS_FINE_LOCATION", "ACCESS_COARSE_LOCATION", "POST_NOTIFICATIONS",
             "RECORD_AUDIO", "WAKE_LOCK", "VIBRATE", "ACCESS_NETWORK_STATE"]
    for p in perms:
        tag = f'<uses-permission android:name="android.permission.{p}"/>'
        if tag not in s:
            s = s.replace("<application", f"{tag}\n    <application", 1)
    s = re.sub(r'android:label="[^"]*"', 'android:label="日本鉄道"', s, count=1)
    queries = """
    <queries>
        <intent><action android:name="android.speech.RecognitionService"/></intent>
        <intent><action android:name="android.intent.action.TTS_SERVICE"/></intent>
        <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="https"/></intent>
    </queries>"""
    if "android.speech.RecognitionService" not in s:
        if "<queries>" in s:
            s = s.replace("<queries>", "<queries>" + queries.strip()[len("<queries>"):-len("</queries>")], 1)
        else:
            s = s.replace("</manifest>", queries + "\n</manifest>")
    write(man, s)

    # Core library desugaring (flutter_local_notifications) + minSdk 23.
    for name in ("build.gradle.kts", "build.gradle"):
        g = os.path.join(APP, "android", "app", name)
        if not os.path.exists(g):
            continue
        s = read(g)
        kts = name.endswith(".kts")
        if "oreLibraryDesugaringEnabled" not in s:
            s = re.sub(r"compileOptions\s*\{",
                       "compileOptions {\n        " + ("isCoreLibraryDesugaringEnabled = true" if kts else "coreLibraryDesugaringEnabled true"),
                       s, count=1)
        if "desugar_jdk_libs" not in s:
            dep = ('    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")' if kts
                   else "    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'")
            if re.search(r"^dependencies\s*\{", s, re.M):
                s = re.sub(r"^dependencies\s*\{", "dependencies {\n" + dep, s, count=1, flags=re.M)
            else:
                s += "\ndependencies {\n" + dep + "\n}\n"
        s = re.sub(r"minSdk\s*=\s*flutter\.minSdkVersion", "minSdk = 23", s)
        s = re.sub(r"minSdkVersion\s+flutter\.minSdkVersion", "minSdkVersion 23", s)
        write(g, s)

    # Some plugins (e.g. file_picker) still declare compileSdk 34, but newer
    # AndroidX libraries require ≥ 36 ("checkReleaseAarMetadata" failure).
    # Force a modern compileSdk on every plugin module. Registered *before*
    # Flutter's evaluationDependsOn(":app") so it runs ahead of AGP finalising.
    for name in ("build.gradle.kts", "build.gradle"):
        g = os.path.join(APP, "android", name)
        if not os.path.exists(g):
            continue
        s = read(g)
        if "NIHON_TETSUDO_COMPILE_SDK" in s:
            continue
        if name.endswith(".kts"):
            block = """// NIHON_TETSUDO_COMPILE_SDK: force compileSdk 36 on plugin modules
subprojects {
    val forceCompileSdk: Project.() -> Unit = {
        extensions.findByName("android")?.let { ext ->
            val ok = runCatching {
                ext.javaClass.getMethod("setCompileSdk", java.lang.Integer::class.java).invoke(ext, 36)
            }.isSuccess
            if (!ok) runCatching {
                ext.javaClass.getMethod("compileSdkVersion", Int::class.javaPrimitiveType).invoke(ext, 36)
            }
        }
    }
    if (state.executed) forceCompileSdk() else afterEvaluate { forceCompileSdk() }
}

"""
        else:
            block = """// NIHON_TETSUDO_COMPILE_SDK: force compileSdk 36 on plugin modules
subprojects { p ->
    def force = {
        def a = p.extensions.findByName("android")
        if (a != null) {
            try { a.compileSdk = 36 } catch (ignored) { try { a.compileSdkVersion(36) } catch (ignored2) {} }
        }
    }
    if (p.state.executed) { force() } else { p.afterEvaluate { force() } }
}

"""
        i = s.find("evaluationDependsOn")
        if i >= 0:
            start = s.rfind("subprojects", 0, i)
            s = s[:start] + block + s[start:]
        else:
            s = s + "\n" + block
        write(g, s)

    res = os.path.join(APP, "android", "app", "src", "main", "res")
    for d, px in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
        resize(ICON, os.path.join(res, f"mipmap-{d}", "ic_launcher.png"), px)
        resize(ICON_FG, os.path.join(res, f"mipmap-{d}", "ic_launcher_foreground.png"), int(px * 2.25))
    adaptive = os.path.join(res, "mipmap-anydpi-v26", "ic_launcher.xml")
    os.makedirs(os.path.dirname(adaptive), exist_ok=True)
    write(adaptive, """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@android:color/black"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
""")


# ---------------------------------------------------------------------- iOS
def ios():
    plist = os.path.join(APP, "ios", "Runner", "Info.plist")
    if not os.path.exists(plist):
        return
    s = read(plist)
    entries = {
        "NSLocationWhenInUseUsageDescription": "最寄り駅の検索と乗車中の進捗表示に使用します（端末内のみ）。Used on-device for nearest stations and journey progress.",
        "NSMicrophoneUsageDescription": "音声で駅名を検索するために使用します。Used for voice station search.",
        "NSSpeechRecognitionUsageDescription": "音声検索に端末の音声認識を使用します。Uses on-device speech recognition for voice search.",
    }
    for k, v in entries.items():
        if k not in s:
            s = s.replace("<dict>", f"<dict>\n\t<key>{k}</key>\n\t<string>{v}</string>", 1)
    s = re.sub(r"(<key>CFBundleDisplayName</key>\s*<string>)[^<]*(</string>)", r"\g<1>日本鉄道\g<2>", s)
    write(plist, s)
    iconset = os.path.join(APP, "ios", "Runner", "Assets.xcassets", "AppIcon.appiconset")
    cj = os.path.join(iconset, "Contents.json")
    if os.path.exists(cj) and Image is not None:
        for img in json.loads(read(cj)).get("images", []):
            fn = img.get("filename")
            if not fn:
                continue
            base = float(img["size"].split("x")[0])
            scale = int(img.get("scale", "1x").rstrip("x"))
            resize(ICON, os.path.join(iconset, fn), int(round(base * scale)), bg=(0, 0, 0, 255))


# ---------------------------------------------------------------------- Web
def web():
    mf = os.path.join(APP, "web", "manifest.json")
    if not os.path.exists(mf):
        return
    m = json.loads(read(mf))
    m.update({
        "name": "日本鉄道 にほんてつどう Nihon Tetsudō",
        "short_name": "日本鉄道",
        "description": "Japan Railway Navigator — free, open data, offline-capable.",
        "background_color": "#000000",
        "theme_color": NEON,
        "orientation": "any",
        "lang": "ja",
    })
    m["icons"] = [
        {"src": "icons/Icon-192.png", "sizes": "192x192", "type": "image/png"},
        {"src": "icons/Icon-512.png", "sizes": "512x512", "type": "image/png"},
        {"src": "icons/Icon-maskable-192.png", "sizes": "192x192", "type": "image/png", "purpose": "maskable"},
        {"src": "icons/Icon-maskable-512.png", "sizes": "512x512", "type": "image/png", "purpose": "maskable"},
    ]
    write(mf, json.dumps(m, ensure_ascii=False, indent=2))
    icons = os.path.join(APP, "web", "icons")
    for sz in (192, 512):
        resize(ICON, os.path.join(icons, f"Icon-{sz}.png"), sz)
        resize(ICON_MASK, os.path.join(icons, f"Icon-maskable-{sz}.png"), sz)
    resize(ICON, os.path.join(APP, "web", "favicon.png"), 32)
    idx = os.path.join(APP, "web", "index.html")
    s = read(idx)
    s = re.sub(r"<title>.*?</title>", "<title>日本鉄道 Nihon Tetsudō</title>", s, flags=re.S)
    if 'name="theme-color"' not in s:
        s = s.replace("<head>", f'<head>\n  <meta name="theme-color" content="{NEON}">', 1)
    if "background:#000" not in s:
        s = s.replace("</head>", "  <style>html,body{background:#000}</style>\n</head>", 1)
    write(idx, s)


# ------------------------------------------------------------------ Windows
def windows():
    ico = os.path.join(APP, "windows", "runner", "resources", "app_icon.ico")
    if os.path.exists(os.path.dirname(ico)) and Image is not None:
        Image.open(ICON).convert("RGBA").save(ico, sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
    rc = os.path.join(APP, "windows", "runner", "Runner.rc")
    if os.path.exists(rc):
        s = read(rc)
        s = re.sub(r'VALUE "FileDescription", "[^"]*"', 'VALUE "FileDescription", "Nihon Tetsudo - Japan Railway Navigator"', s)
        s = re.sub(r'VALUE "ProductName", "[^"]*"', 'VALUE "ProductName", "Nihon Tetsudo"', s)
        write(rc, s)
    main = os.path.join(APP, "windows", "runner", "main.cpp")
    if os.path.exists(main):
        s = read(main)
        s = re.sub(r'window\.Create\(L"[^"]*"', lambda _: 'window.Create(L"\\u65E5\\u672C\\u9244\\u9053 Nihon Tetsudo"', s)
        write(main, s)


if __name__ == "__main__":
    android()
    ios()
    web()
    windows()
    print("platform patches applied")
