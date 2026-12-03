/// Modular provider architecture (§22). Providers are injected with a tiny
/// HTTP function so this package stays free of platform dependencies.
library;

import 'dart:typed_data';

import '../model/network.dart';
import '../routing/live.dart';

enum Capability {
  stations('駅情報', 'Stations'),
  operators('事業者', 'Operators'),
  lines('路線', 'Lines'),
  timetable('時刻表', 'Timetables'),
  liveLocation('列車位置', 'Live train locations'),
  disruptions('運行情報', 'Delays & disruptions'),
  fares('運賃', 'Fares'),
  maps('地図', 'Maps'),
  facilities('駅設備', 'Station facilities'),
  weather('気象', 'Weather');

  final String ja, en;
  const Capability(this.ja, this.en);
}

enum CachePolicy {
  none('キャッシュ不可', 'Do not cache'),
  session('一時キャッシュのみ', 'Short-term cache only'),
  offline('オフライン保存可', 'Offline storage permitted');

  final String ja, en;
  const CachePolicy(this.ja, this.en);
}

enum ProviderState { active, optional, excluded }

class CoverageCell {
  final String scope; // operator name or region
  final Capability capability;
  final bool available;
  final String? note;
  const CoverageCell(this.scope, this.capability, this.available, [this.note]);
}

class ProviderDescriptor {
  final String id;
  final String nameJa, nameEn;
  final String url;
  final String licence;
  final String attribution;
  final bool requiresKey;
  final String? keyRegistrationUrl;
  final CachePolicy cache;
  final bool redistributable;
  final Duration minRequestInterval;
  final Set<Capability> capabilities;
  final List<CoverageCell> coverage;
  final ProviderState state;
  final String? stateReason;

  const ProviderDescriptor({
    required this.id,
    required this.nameJa,
    required this.nameEn,
    required this.url,
    required this.licence,
    required this.attribution,
    this.requiresKey = false,
    this.keyRegistrationUrl,
    this.cache = CachePolicy.session,
    this.redistributable = false,
    this.minRequestInterval = const Duration(seconds: 60),
    required this.capabilities,
    this.coverage = const [],
    this.state = ProviderState.active,
    this.stateReason,
  });
}

class HttpResult {
  final int status;
  final Uint8List body;
  final Map<String, String> headers;
  const HttpResult(this.status, this.body, [this.headers = const {}]);
  bool get ok => status >= 200 && status < 300;
}

typedef HttpGet = Future<HttpResult> Function(Uri uri, {Map<String, String>? headers});

/// Enforces each provider's permitted request rate (§13, §22).
class RateLimiter {
  final Duration minInterval;
  DateTime? _last;
  RateLimiter(this.minInterval);

  bool get canRequest => _last == null || DateTime.now().difference(_last!) >= minInterval;
  Duration get waitTime =>
      _last == null ? Duration.zero : minInterval - DateTime.now().difference(_last!);

  Future<T> run<T>(Future<T> Function() f) async {
    final w = waitTime;
    if (w > Duration.zero) await Future<void>.delayed(w);
    _last = DateTime.now();
    return f();
  }
}

class ProviderError implements Exception {
  final String providerId;
  final String message;
  ProviderError(this.providerId, this.message);
  @override
  String toString() => '$providerId: $message';
}

abstract class RailProvider {
  ProviderDescriptor get descriptor;
}

abstract class LiveStatusProvider implements RailProvider {
  Future<List<LineStatus>> fetchLineStatus();
}

abstract class RealtimeTripProvider implements RailProvider {
  Future<LiveSnapshot> fetchTrips();
}

abstract class StationLookupProvider implements RailProvider {
  Future<List<Station>> nearby(LatLng p, {int radiusM = 1000});
}

/// Runs providers in priority order, falling back on failure, and merges
/// results. Failures are collected, never thrown to the UI (§22).
class ProviderRegistry {
  final List<RailProvider> providers = [];
  final Map<String, RateLimiter> _limits = {};
  final List<ProviderError> lastErrors = [];

  void register(RailProvider p) {
    providers.add(p);
    _limits[p.descriptor.id] = RateLimiter(p.descriptor.minRequestInterval);
  }

  Iterable<T> of<T extends RailProvider>() => providers.whereType<T>();

  Future<List<LineStatus>> lineStatus() async {
    lastErrors.clear();
    final out = <LineStatus>[];
    for (final p in of<LiveStatusProvider>()) {
      final lim = _limits[p.descriptor.id]!;
      if (!lim.canRequest) continue;
      try {
        out.addAll(await lim.run(p.fetchLineStatus).timeout(const Duration(seconds: 20)));
      } catch (e) {
        lastErrors.add(ProviderError(p.descriptor.id, '$e'));
      }
    }
    return out;
  }

  Future<LiveSnapshot> trips() async {
    final trips = <String, TripLive>{};
    for (final p in of<RealtimeTripProvider>()) {
      final lim = _limits[p.descriptor.id]!;
      if (!lim.canRequest) continue;
      try {
        final s = await lim.run(p.fetchTrips).timeout(const Duration(seconds: 20));
        trips.addAll(s.trips);
      } catch (e) {
        lastErrors.add(ProviderError(p.descriptor.id, '$e'));
      }
    }
    return LiveSnapshot(trips: trips, fetchedAt: DateTime.now().toUtc());
  }
}
