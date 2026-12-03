import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Color;

import 'package:archive/archive.dart';
import 'package:battery_plus/battery_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:speech_to_text/speech_to_text.dart';
import 'package:tetsudo_core/tetsudo_core.dart';
import 'package:url_launcher/url_launcher.dart';

/// HttpGet adapter for tetsudo_core providers.
Future<HttpResult> httpGet(Uri uri, {Map<String, String>? headers}) async {
  final r = await http.get(uri, headers: {
    'User-Agent': 'NihonTetsudo/1.0 (open-source railway app)',
    ...?headers,
  }).timeout(const Duration(seconds: 25));
  return HttpResult(r.statusCode, r.bodyBytes, r.headers);
}

Future<void> openUrl(String url) async {
  final u = Uri.tryParse(url);
  if (u == null) return;
  await launchUrl(u, mode: LaunchMode.externalApplication);
}

/// API credentials live in the platform keystore, never in source (§30, §31).
class Credentials {
  static const _s = FlutterSecureStorage();
  static Future<String?> odptKey() async {
    try {
      return await _s.read(key: 'odpt.consumerKey');
    } catch (_) {
      return null;
    }
  }

  static Future<void> setOdptKey(String? v) async {
    if (v == null || v.trim().isEmpty) {
      await _s.delete(key: 'odpt.consumerKey');
    } else {
      await _s.write(key: 'odpt.consumerKey', value: v.trim());
    }
  }
}

enum GpsState { off, denied, searching, ok, unavailable }

/// Optional, on-device location (§24, §31). Coordinates never leave the device.
class LocationService {
  GpsState state = GpsState.off;
  StreamSubscription<Position>? _sub;
  final _controller = StreamController<GpsFix>.broadcast();
  Stream<GpsFix> get fixes => _controller.stream;
  GpsFix? last;

  Future<bool> ensurePermission() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        state = GpsState.unavailable;
        return false;
      }
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      if (p == LocationPermission.denied || p == LocationPermission.deniedForever) {
        state = GpsState.denied;
        return false;
      }
      return true;
    } catch (_) {
      state = GpsState.unavailable;
      return false;
    }
  }

  Future<GpsFix?> current() async {
    if (!await ensurePermission()) return null;
    state = GpsState.searching;
    try {
      final p = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.high))
          .timeout(const Duration(seconds: 20));
      state = GpsState.ok;
      return last = _fix(p);
    } catch (_) {
      state = GpsState.unavailable;
      return null;
    }
  }

  GpsFix _fix(Position p) =>
      GpsFix(LatLng(p.latitude, p.longitude), p.accuracy, p.timestamp.toUtc());

  /// Continuous tracking for Passenger Mode; [lowPower] widens the interval.
  Future<bool> startTracking({bool lowPower = false}) async {
    if (!await ensurePermission()) return false;
    await _sub?.cancel();
    _sub = Geolocator.getPositionStream(
      locationSettings: LocationSettings(
        accuracy: lowPower ? LocationAccuracy.medium : LocationAccuracy.high,
        distanceFilter: lowPower ? 200 : 25,
      ),
    ).listen((p) {
      state = GpsState.ok;
      last = _fix(p);
      _controller.add(last!);
    }, onError: (_) => state = GpsState.unavailable);
    state = GpsState.searching;
    return true;
  }

  Future<void> stopTracking() async {
    await _sub?.cancel();
    _sub = null;
    state = GpsState.off;
  }
}

/// Device text-to-speech and speech recognition — no paid voice APIs (§26).
class VoiceService {
  final FlutterTts _tts = FlutterTts();
  final SpeechToText _stt = SpeechToText();
  bool _sttReady = false;

  Future<void> speakJapanese(String text) async {
    try {
      await _tts.setLanguage('ja-JP');
      await _tts.setSpeechRate(0.45);
      await _tts.speak(text);
    } catch (_) {}
  }

  Future<bool> get canListen async {
    try {
      _sttReady = _sttReady || await _stt.initialize();
      return _sttReady;
    } catch (_) {
      return false;
    }
  }

  Future<void> listen({required String localeId, required void Function(String words, bool done) onResult}) async {
    if (!await canListen) return;
    await _stt.listen(
      localeId: localeId,
      onResult: (r) => onResult(r.recognizedWords, r.finalResult),
      listenFor: const Duration(seconds: 12),
    );
  }

  Future<void> stop() async {
    try {
      await _stt.stop();
    } catch (_) {}
  }
}

/// Parsed voice / text command (§26 examples).
class VoiceCommand {
  final String? from, to;
  final bool lastTrain, firstTrain, direct, cheapest, noShinkansen, takeMeHome, departures;
  final String? namedService;
  const VoiceCommand({
    this.from,
    this.to,
    this.lastTrain = false,
    this.firstTrain = false,
    this.direct = false,
    this.cheapest = false,
    this.noShinkansen = false,
    this.takeMeHome = false,
    this.departures = false,
    this.namedService,
  });

  static VoiceCommand parse(String raw) {
    final s = raw.trim();
    final l = s.toLowerCase();
    String? from, to;
    final en = RegExp(r'from (.+?) to (.+?)(?: without| by|$)').firstMatch(l);
    if (en != null) {
      from = en.group(1);
      to = en.group(2);
    } else {
      final ja = RegExp(r'(.+?)から(.+?)(まで|へ|に|の|$)').firstMatch(s);
      if (ja != null) {
        from = ja.group(1);
        to = ja.group(2);
      } else {
        final toOnly = RegExp(r'(?:to|trains to) ([a-zō-]+)').firstMatch(l) ??
            RegExp(r'(.+?)(?:まで|へ|行き)').firstMatch(s);
        to = toOnly?.group(1);
      }
    }
    final named = RegExp(r'show (.+?) departures').firstMatch(l)?.group(1) ??
        RegExp(r'(.+?)の(?:発車|時刻)').firstMatch(s)?.group(1);
    return VoiceCommand(
      from: from?.trim(),
      to: to?.trim(),
      lastTrain: l.contains('last train') || s.contains('終電'),
      firstTrain: l.contains('first train') || s.contains('始発'),
      direct: l.contains('direct') || s.contains('直通'),
      cheapest: l.contains('cheapest') || s.contains('安い'),
      noShinkansen: l.contains('without using shinkansen') || l.contains('without shinkansen') || s.contains('新幹線を使わ'),
      takeMeHome: l.contains('take me home') || s.contains('帰る') || s.contains('家に'),
      departures: l.contains('departures') || s.contains('発車'),
      namedService: named?.trim(),
    );
  }
}

enum NotificationKind {
  departure, delay, cancellation, platform, transfer, approaching, lastTrain, missed, alternative, suspension, weather
}

/// Local notifications. Scheduled reminders use in-app timers while the app
/// runs; background delivery depends on the OS and is communicated in the UI
/// (§19 fallback requirement).
class NotificationService {
  final FlutterLocalNotificationsPlugin _p = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  final List<Timer> _timers = [];
  bool get supported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS);

  Future<void> init() async {
    if (!supported) return;
    try {
      await _p.initialize(const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
        macOS: DarwinInitializationSettings(),
      ));
      await _p
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      _ready = true;
    } catch (e) {
      debugPrint('notifications unavailable: $e');
    }
  }

  Future<void> show(NotificationKind kind, String title, String body,
      {int accentArgb = 0xFF39FF14, bool sound = true, bool vibrate = true}) async {
    if (!_ready) return;
    await _p.show(
      kind.index * 1000 + DateTime.now().second,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          'rail_${kind.name}', 'Railway ${kind.name}',
          importance: kind == NotificationKind.approaching ? Importance.max : Importance.high,
          priority: Priority.high,
          color: Color(accentArgb),
          playSound: sound,
          enableVibration: vibrate,
        ),
        iOS: DarwinNotificationDetails(presentSound: sound),
      ),
    );
  }

  /// Schedules an in-app reminder [before] the given instant.
  void remind(DateTime atUtc, Duration before, void Function() fire) {
    final delay = atUtc.subtract(before).difference(DateTime.now().toUtc());
    if (delay.isNegative) return;
    _timers.add(Timer(delay, fire));
  }

  void cancelAll() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
  }
}

/// Battery level for Passenger Mode's low-battery monitoring (§37.7).
class BatteryService {
  final Battery _b = Battery();
  Future<int?> level() async {
    try {
      return await _b.batteryLevel;
    } catch (_) {
      return null;
    }
  }
}

/// Lets the user pick a GTFS zip and returns its text files (§20, §21-B).
Future<(String name, Map<String, String> files)?> pickGtfsZip() async {
  final res = await FilePicker.platform.pickFiles(
      type: FileType.custom, allowedExtensions: ['zip'], withData: true);
  final f = res?.files.singleOrNull;
  if (f == null || f.bytes == null) return null;
  return (f.name, await compute(unzipGtfs, f.bytes!));
}

Map<String, String> unzipGtfs(Uint8List bytes) {
  if (bytes.length > 300 * 1024 * 1024) throw const FormatException('ZIP too large');
  final arc = ZipDecoder().decodeBytes(bytes);
  final out = <String, String>{};
  var total = 0;
  for (final f in arc.files) {
    if (!f.isFile) continue;
    final name = f.name.split('/').last;
    if (!name.endsWith('.txt')) continue;
    final data = f.content as List<int>;
    total += data.length;
    if (total > 1500 * 1024 * 1024) throw const FormatException('Feed too large when unpacked');
    out[name] = utf8.decode(data, allowMalformed: true);
  }
  if (!out.containsKey('stops.txt') || !out.containsKey('stop_times.txt')) {
    throw const FormatException('Not a GTFS feed (stops.txt / stop_times.txt missing)');
  }
  return out;
}

/// Picks any file's bytes (backup restore).
Future<Uint8List?> pickFileBytes(List<String> extensions) async {
  final res = await FilePicker.platform.pickFiles(
      type: FileType.custom, allowedExtensions: extensions, withData: true);
  return res?.files.singleOrNull?.bytes;
}
