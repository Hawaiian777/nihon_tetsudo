/// Provider catalogue and coverage matrix (§21, §22). Mirrors docs/DATA_SOURCES.md.
library;

import 'dart:convert';

import '../model/status.dart';
import '../routing/live.dart';
import 'gtfs_rt.dart';
import 'odpt.dart';
import 'provider.dart';

const List<ProviderDescriptor> providerCatalog = [
  ProviderDescriptor(
    id: 'n02',
    nameJa: '国土数値情報（鉄道データ）N02',
    nameEn: 'MLIT National Land Numerical Information — Railways (N02)',
    url: 'https://nlftp.mlit.go.jp/ksj/',
    licence: '国土情報利用約款 (attribution; commercial use permitted)',
    attribution: '「国土数値情報（鉄道データ）」（国土交通省）を加工して作成',
    cache: CachePolicy.offline,
    redistributable: true,
    minRequestInterval: Duration(days: 1),
    capabilities: {Capability.stations, Capability.lines, Capability.operators, Capability.maps},
    coverage: [
      CoverageCell('全国 / Nationwide', Capability.stations, true, 'Names only — no readings'),
      CoverageCell('全国 / Nationwide', Capability.lines, true),
      CoverageCell('全国 / Nationwide', Capability.maps, true, 'Line geometry'),
    ],
  ),
  ProviderDescriptor(
    id: 'wikidata',
    nameJa: 'ウィキデータ',
    nameEn: 'Wikidata',
    url: 'https://www.wikidata.org/',
    licence: 'CC0 1.0',
    attribution: 'Wikidata (CC0)',
    cache: CachePolicy.offline,
    redistributable: true,
    minRequestInterval: Duration(seconds: 5),
    capabilities: {Capability.stations},
    coverage: [
      CoverageCell('全国 / Nationwide', Capability.stations, true, 'Kana (P1814), English, station codes (P296) — uneven'),
    ],
  ),
  ProviderDescriptor(
    id: 'odpt',
    nameJa: '公共交通オープンデータセンター',
    nameEn: 'ODPT',
    url: 'https://developer.odpt.org/',
    licence: 'CC BY 4.0 / ODPT Basic Licence (per dataset)',
    attribution: '公共交通オープンデータセンター',
    requiresKey: true,
    keyRegistrationUrl: 'https://developer.odpt.org/',
    capabilities: {Capability.timetable, Capability.disruptions, Capability.fares, Capability.stations},
    coverage: [
      CoverageCell('都営 Toei', Capability.timetable, true, 'CC BY 4.0'),
      CoverageCell('都営 Toei', Capability.disruptions, true, 'CC BY 4.0'),
      CoverageCell('東京メトロ Tokyo Metro', Capability.timetable, true, 'Basic Licence, key'),
      CoverageCell('東京メトロ Tokyo Metro', Capability.disruptions, true, 'Basic Licence, key'),
      CoverageCell('JR東日本 JR East', Capability.timetable, false, 'Challenge-only licence — excluded'),
      CoverageCell('JR東日本 JR East', Capability.liveLocation, false, 'Challenge-only licence — excluded'),
      CoverageCell('JR東日本 JR East', Capability.disruptions, false, 'Challenge-only licence — excluded'),
    ],
  ),
  ProviderDescriptor(
    id: 'gtfs-jp',
    nameJa: 'GTFSデータリポジトリ',
    nameEn: 'GTFS Data Repository (GTFS-JP)',
    url: 'https://gtfs-data.jp/',
    licence: 'Per feed (often CC BY 4.0; some feeds state none)',
    attribution: 'Per feed',
    cache: CachePolicy.offline,
    capabilities: {Capability.timetable, Capability.fares, Capability.stations},
    coverage: [
      CoverageCell('一部の地方鉄道・路面電車 Some regional rail & trams', Capability.timetable, true,
          'Feeds without a stated licence: personal import only'),
    ],
  ),
  ProviderDescriptor(
    id: 'user-gtfs',
    nameJa: 'ユーザー取込GTFS',
    nameEn: 'User-imported GTFS',
    url: '',
    licence: 'Supplied by the user under their own terms; never redistributed',
    attribution: 'User import',
    cache: CachePolicy.offline,
    capabilities: {Capability.timetable, Capability.fares, Capability.stations},
    state: ProviderState.optional,
  ),
  ProviderDescriptor(
    id: 'teraren',
    nameJa: 'Station & Railway API (TERAREN)',
    nameEn: 'TERAREN Station & Railway API',
    url: 'https://train.teraren.com/',
    licence: 'Not published — online lookup only, no caching',
    attribution: 'TERAREN',
    cache: CachePolicy.none,
    minRequestInterval: Duration(seconds: 2),
    capabilities: {Capability.stations},
    state: ProviderState.optional,
    stateReason: 'Terms for caching/redistribution not published',
  ),
  ProviderDescriptor(
    id: 'ekidata',
    nameJa: '駅データ.jp',
    nameEn: 'Ekidata',
    url: 'https://ekidata.jp/',
    licence: 'Registration; reuse terms for redistribution unconfirmed',
    attribution: '駅データ.jp',
    cache: CachePolicy.offline,
    capabilities: {Capability.stations, Capability.lines},
    state: ProviderState.optional,
    stateReason: 'Not bundled; build-tool input for users who accept its terms',
  ),
  ProviderDescriptor(
    id: 'openfreemap',
    nameJa: 'OpenFreeMap',
    nameEn: 'OpenFreeMap (OpenStreetMap data)',
    url: 'https://openfreemap.org/',
    licence: 'Service free, no key; map data © OpenStreetMap contributors (ODbL)',
    attribution: '© OpenStreetMap contributors, OpenFreeMap',
    cache: CachePolicy.session,
    capabilities: {Capability.maps},
    state: ProviderState.optional,
    stateReason: 'Optional basemap, off by default',
  ),
  ProviderDescriptor(
    id: 'jma',
    nameJa: '気象庁',
    nameEn: 'Japan Meteorological Agency',
    url: 'https://www.data.jma.go.jp/developer/xml/feed/',
    licence: '政府標準利用規約 / PDL 1.0 compatible (attribution)',
    attribution: '出典：気象庁ホームページ',
    minRequestInterval: Duration(minutes: 5),
    capabilities: {Capability.weather},
  ),
  ProviderDescriptor(
    id: 'jr-hokkaido',
    nameJa: 'JR北海道',
    nameEn: 'JR Hokkaidō',
    url: 'https://www.jrhokkaido.co.jp/',
    licence: 'No open data found (Dec 2026)',
    attribution: 'JR北海道',
    cache: CachePolicy.none,
    capabilities: {},
    coverage: [
      CoverageCell('JR北海道', Capability.timetable, false, 'No free licensed source — link only'),
      CoverageCell('JR北海道', Capability.disruptions, false, 'Official web page — link only'),
      CoverageCell('JR北海道', Capability.liveLocation, false, 'Official web page — link only'),
      CoverageCell('JR北海道', Capability.fares, false, 'Link only'),
    ],
    state: ProviderState.excluded,
    stateReason: 'Machine-readable data not published under an open licence',
  ),
  ProviderDescriptor(
    id: 'sapporo-subway',
    nameJa: '札幌市交通局',
    nameEn: 'Sapporo City Transportation Bureau',
    url: 'https://www.city.sapporo.jp/st/',
    licence: 'No open timetable data found (Dec 2026)',
    attribution: '札幌市交通局',
    cache: CachePolicy.none,
    capabilities: {},
    coverage: [
      CoverageCell('札幌市営地下鉄', Capability.timetable, false, 'Link to official station timetables'),
    ],
    state: ProviderState.excluded,
    stateReason: 'No GTFS or API found',
  ),
  odptDescriptor,
];

/// Generic GTFS-RT provider (operators publishing open GTFS-RT feeds).
class GtfsRtProvider implements RealtimeTripProvider, LiveStatusProvider {
  final HttpGet get;
  final Uri tripUpdatesUrl;
  final Uri? alertsUrl;
  @override
  final ProviderDescriptor descriptor;
  final String operatorId;
  /// GTFS stop_id → canonical station id (from the matching static feed import).
  final Map<String, String> stopToStation;

  GtfsRtProvider(this.get, this.descriptor,
      {required this.tripUpdatesUrl, this.alertsUrl, required this.operatorId,
      this.stopToStation = const {}});

  String _st(String stopId) => stopToStation[stopId] ?? stopId;

  @override
  Future<LiveSnapshot> fetchTrips() async {
    final res = await get(tripUpdatesUrl);
    if (!res.ok) throw ProviderError(descriptor.id, 'HTTP ${res.status}');
    final f = GtfsRtFeed.decode(res.body);
    final out = <String, TripLive>{};
    for (final u in f.tripUpdates) {
      if (u.tripId == null) continue;
      out[u.tripId!] = TripLive(
        delaySec: u.delay ??
            (u.stops.isNotEmpty ? (u.stops.first.departureDelay ?? u.stops.first.arrivalDelay) : null),
        stopDelaySec: {
          for (final s in u.stops)
            if (s.stopId != null && (s.arrivalDelay ?? s.departureDelay) != null)
              _st(s.stopId!): (s.arrivalDelay ?? s.departureDelay)!
        },
        cancelled: u.cancelled,
        skippedStations: {for (final s in u.stops) if (s.skipped && s.stopId != null) _st(s.stopId!)},
        updatedAt: u.timestamp != null
            ? DateTime.fromMillisecondsSinceEpoch(u.timestamp! * 1000, isUtc: true)
            : null,
      );
    }
    return LiveSnapshot(trips: out, fetchedAt: DateTime.now().toUtc());
  }

  @override
  Future<List<LineStatus>> fetchLineStatus() async {
    if (alertsUrl == null) return const [];
    final res = await get(alertsUrl!);
    if (!res.ok) throw ProviderError(descriptor.id, 'HTTP ${res.status}');
    final f = GtfsRtFeed.decode(res.body);
    final out = <LineStatus>[];
    for (final a in f.alerts) {
      final ja = a.header['ja'] ?? a.header[''] ?? a.description['ja'] ?? '';
      final desc = a.description['ja'] ?? a.description[''] ?? '';
      final text = desc.isEmpty ? ja : '$ja\n$desc';
      // GTFS-RT effect: 1 NO_SERVICE, 2 REDUCED, 3 SIGNIFICANT_DELAYS
      final cond = switch (a.effect) {
        1 => LineCondition.suspended,
        2 => LineCondition.reduced,
        3 => LineCondition.delayed,
        _ => LineCondition.unknown,
      };
      for (final route in a.routeIds.isEmpty ? [''] : a.routeIds) {
        out.add(LineStatus(
          lineId: route,
          operatorId: operatorId,
          condition: cond,
          textJa: text,
          textEn: a.header['en'],
          cause: DisruptionCause.classify(text),
          affectedStations: [for (final id in a.stopIds) _st(id)],
          source: Provenance(providerId: descriptor.id, attribution: descriptor.attribution,
              licence: descriptor.licence, fetchedAt: DateTime.now().toUtc()),
          validUntil: a.activePeriods.isNotEmpty && a.activePeriods.first.$2 != null
              ? DateTime.fromMillisecondsSinceEpoch(a.activePeriods.first.$2! * 1000, isUtc: true)
              : null,
        ));
      }
    }
    return out;
  }
}

/// JMA weather warnings — displayed separately from railway status (§21-H).
class WeatherNotice {
  final String title;
  final String summary;
  final DateTime? updated;
  final String? link;
  const WeatherNotice(this.title, this.summary, this.updated, this.link);
}

class JmaWeatherProvider {
  final HttpGet get;
  static final feedUrl = Uri.parse('https://www.data.jma.go.jp/developer/xml/feed/extra.xml');
  final RateLimiter limiter = RateLimiter(const Duration(minutes: 5));
  JmaWeatherProvider(this.get);

  /// [prefectureFilter] e.g. '北海道'. Atom parsed with tolerant regexes.
  Future<List<WeatherNotice>> warnings({String? prefectureFilter}) async {
    final res = await limiter.run(() => get(feedUrl));
    if (!res.ok) throw ProviderError('jma', 'HTTP ${res.status}');
    return parseAtom(utf8.decode(res.body, allowMalformed: true), prefectureFilter: prefectureFilter);
  }

  static List<WeatherNotice> parseAtom(String xml, {String? prefectureFilter}) {
    final out = <WeatherNotice>[];
    final entry = RegExp(r'<entry>([\s\S]*?)</entry>');
    String? tag(String body, String t) {
      final m = RegExp('<$t[^>]*>([\\s\\S]*?)</$t>').firstMatch(body);
      return m?.group(1)?.trim();
    }

    for (final m in entry.allMatches(xml)) {
      final b = m.group(1)!;
      final title = tag(b, 'title') ?? '';
      final content = tag(b, 'content') ?? '';
      if (!title.contains('警報') && !title.contains('注意報') && !title.contains('地震') && !title.contains('台風')) {
        continue;
      }
      if (prefectureFilter != null && !content.contains(prefectureFilter) && !title.contains(prefectureFilter)) {
        continue;
      }
      final link = RegExp(r'<link[^>]*href="([^"]+)"').firstMatch(b)?.group(1);
      out.add(WeatherNotice(title, content, DateTime.tryParse(tag(b, 'updated') ?? ''), link));
    }
    return out;
  }
}
