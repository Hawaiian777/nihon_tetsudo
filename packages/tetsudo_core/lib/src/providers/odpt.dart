/// ODPT (公共交通オープンデータセンター) provider (§21-A).
///
/// Only operators whose datasets are under CC BY 4.0 or the ODPT Basic
/// Licence are allow-listed. "Challenge-only" datasets are excluded (§21-J).
library;

import 'dart:convert';

import '../model/category.dart';
import '../model/network.dart';
import '../model/status.dart';
import '../model/timetable.dart';
import '../routing/live.dart';
import '../search/kana.dart';
import '../time/jp_holidays.dart';
import '../time/jst.dart';
import '../time/service_time.dart';
import 'provider.dart';

class OdptOperatorInfo {
  final String odptId; // e.g. odpt.Operator:Toei
  final String nameJa, nameEn;
  final bool needsKey; // Basic Licence data uses the keyed endpoint
  final String licence;
  final String attribution;
  const OdptOperatorInfo(this.odptId, this.nameJa, this.nameEn, this.needsKey, this.licence, this.attribution);
}

/// Allow-list (re-verify each release against https://ckan.odpt.org/).
const List<OdptOperatorInfo> odptAllowedOperators = [
  OdptOperatorInfo('odpt.Operator:Toei', '東京都交通局', 'Toei (Tokyo Metropolitan Bureau of Transportation)', false,
      'CC BY 4.0', '東京都交通局・公共交通オープンデータ協議会'),
  OdptOperatorInfo('odpt.Operator:TokyoMetro', '東京メトロ', 'Tokyo Metro', true,
      '公共交通オープンデータ基本ライセンス', '東京地下鉄株式会社・公共交通オープンデータ協議会'),
  OdptOperatorInfo('odpt.Operator:TWR', '東京臨海高速鉄道', 'Tokyo Waterfront Area Rapid Transit', true,
      '公共交通オープンデータ基本ライセンス', '東京臨海高速鉄道・公共交通オープンデータ協議会'),
  OdptOperatorInfo('odpt.Operator:MIR', '首都圏新都市鉄道', 'Metropolitan Intercity Railway (Tsukuba Express)', true,
      '公共交通オープンデータ基本ライセンス', '首都圏新都市鉄道・公共交通オープンデータ協議会'),
  OdptOperatorInfo('odpt.Operator:TamaMonorail', '多摩都市モノレール', 'Tama Monorail', true,
      '公共交通オープンデータ基本ライセンス', '多摩都市モノレール・公共交通オープンデータ協議会'),
  OdptOperatorInfo('odpt.Operator:Yokohama', '横浜市交通局', 'Yokohama Municipal Subway', true,
      '公共交通オープンデータ基本ライセンス', '横浜市交通局・公共交通オープンデータ協議会'),
];

class OdptClient {
  final HttpGet get;
  final String? consumerKey;
  static const keyedBase = 'https://api.odpt.org/api/v4/';
  static const publicBase = 'https://api-public.odpt.org/api/v4/';
  OdptClient(this.get, {this.consumerKey});

  Future<List<Map<String, Object?>>> query(String type, Map<String, String> params,
      {required bool needsKey}) async {
    if (needsKey && (consumerKey == null || consumerKey!.isEmpty)) {
      throw ProviderError('odpt', 'ODPT consumer key not configured');
    }
    final base = needsKey ? keyedBase : publicBase;
    final qp = {...params, if (needsKey) 'acl:consumerKey': consumerKey!};
    final uri = Uri.parse('$base$type').replace(queryParameters: qp);
    final res = await get(uri);
    if (!res.ok) throw ProviderError('odpt', 'HTTP ${res.status} for $type');
    if (res.body.length > 64 * 1024 * 1024) throw ProviderError('odpt', 'response too large');
    final decoded = jsonDecode(utf8.decode(res.body));
    if (decoded is! List) throw ProviderError('odpt', 'unexpected response for $type');
    return [for (final e in decoded) (e as Map).cast<String, Object?>()];
  }
}

class OdptStatusProvider implements LiveStatusProvider {
  final OdptClient client;
  OdptStatusProvider(this.client);

  @override
  ProviderDescriptor get descriptor => odptDescriptor;

  @override
  Future<List<LineStatus>> fetchLineStatus() async {
    final out = <LineStatus>[];
    for (final op in odptAllowedOperators) {
      if (op.needsKey && client.consumerKey == null) continue;
      final rows = await client.query('odpt:TrainInformation', {'odpt:operator': op.odptId},
          needsKey: op.needsKey);
      out.addAll(rows.map((r) => parseTrainInformation(r, op)));
    }
    return out;
  }

  static String? _lang(Object? v, String lang) =>
      v is Map ? v[lang] as String? : (v is String && lang == 'ja' ? v : null);

  static LineStatus parseTrainInformation(Map<String, Object?> r, OdptOperatorInfo op) {
    final textJa = _lang(r['odpt:trainInformationText'], 'ja') ?? '';
    final textEn = _lang(r['odpt:trainInformationText'], 'en');
    final statusJa = _lang(r['odpt:trainInformationStatus'], 'ja');
    LineCondition cond;
    if (statusJa == null || statusJa.isEmpty) {
      cond = (textJa.contains('平常') || textJa.isEmpty) ? LineCondition.normal : LineCondition.unknown;
    } else if (statusJa.contains('見合わせ') || statusJa.contains('運休') && !statusJa.contains('一部')) {
      cond = LineCondition.suspended;
    } else if (statusJa.contains('一部')) {
      cond = LineCondition.partial;
    } else if (statusJa.contains('遅延') || statusJa.contains('遅れ')) {
      cond = LineCondition.delayed;
    } else if (statusJa.contains('間引') || statusJa.contains('本数')) {
      cond = LineCondition.reduced;
    } else {
      cond = LineCondition.unknown;
    }
    final date = r['dc:date'] as String?;
    final valid = r['dct:valid'] as String?;
    return LineStatus(
      lineId: (r['odpt:railway'] as String?) ?? op.odptId,
      operatorId: op.odptId,
      condition: cond,
      textJa: textJa,
      textEn: textEn,
      cause: cond == LineCondition.normal ? null : DisruptionCause.classify(textJa),
      source: Provenance(
        providerId: 'odpt',
        attribution: op.attribution,
        licence: op.licence,
        fetchedAt: date != null ? DateTime.tryParse(date)?.toUtc() : DateTime.now().toUtc(),
      ),
      validUntil: valid != null ? DateTime.tryParse(valid)?.toUtc() : null,
    );
  }
}

/// Converts ODPT station + train-timetable JSON into the normalised model.
class OdptTimetableConverter {
  final CategoryClassifier classifier;
  const OdptTimetableConverter({this.classifier = const CategoryClassifier()});

  static String _suffix(String id) => id.contains(':') ? id.split(':').last : id;

  List<Station> stations(List<Map<String, Object?>> rows) => [
        for (final r in rows)
          () {
            final title = r['odpt:stationTitle'];
            final ja = (title is Map ? title['ja'] as String? : null) ?? (r['dc:title'] as String? ?? '');
            final en = title is Map ? title['en'] as String? : null;
            final hrkt = title is Map ? title['ja-Hrkt'] as String? : null;
            final lat = (r['geo:lat'] as num?)?.toDouble(), lon = (r['geo:long'] as num?)?.toDouble();
            final kana = hrkt != null ? Kana.toHiragana(hrkt) : null;
            return Station(
              id: r['owl:sameAs'] as String,
              name: StationName(
                kanji: ja,
                kana: kana,
                kanaQuality: kana != null ? ReadingQuality.verified : ReadingQuality.missing,
                romaji: en,
                romajiQuality: en != null ? ReadingQuality.verified : ReadingQuality.missing,
                english: en,
              ),
              location: lat != null && lon != null ? LatLng(lat, lon) : null,
              lineIds: [if (r['odpt:railway'] != null) r['odpt:railway'] as String],
              operatorIds: [if (r['odpt:operator'] != null) r['odpt:operator'] as String],
              codes: [if (r['odpt:stationCode'] != null) r['odpt:stationCode'] as String],
              region: Region.kanto,
            );
          }()
      ];

  /// ODPT calendars (Weekday / SaturdayHoliday / Saturday / Holiday) become
  /// GTFS-style services over [from]..[to], using the Japanese holiday calendar.
  ServiceCalendar calendar(JstDate from, JstDate to) {
    final ex = <String, Map<JstDate, int>>{
      'Weekday': {}, 'SaturdayHoliday': {}, 'Saturday': {}, 'Holiday': {}, 'Sunday': {}
    };
    for (var d = from; d.compareTo(to) <= 0; d = d.addDays(1)) {
      final t = JpHolidays.dayType(d);
      ex['Weekday']![d] = t == DayType.weekday ? 1 : 2;
      ex['SaturdayHoliday']![d] = t != DayType.weekday ? 1 : 2;
      ex['Saturday']![d] = t == DayType.saturday ? 1 : 2;
      ex['Holiday']![d] = t == DayType.sundayHoliday ? 1 : 2;
      ex['Sunday']![d] = t == DayType.sundayHoliday ? 1 : 2;
    }
    return ServiceCalendar(const {}, ex);
  }

  TrainCategory _type(String? trainType) {
    final t = trainType == null ? '' : _suffix(trainType).split('.').last;
    switch (t) {
      case 'Local':
        return TrainCategory.local;
      case 'Rapid':
        return TrainCategory.rapid;
      case 'SpecialRapid':
        return TrainCategory.specialRapid;
      case 'CommuterRapid':
        return TrainCategory.commuterRapid;
      case 'SectionRapid':
        return TrainCategory.sectionRapid;
      case 'SemiExpress':
        return TrainCategory.semiExpress;
      case 'Express':
      case 'RapidExpress':
        return TrainCategory.express;
      case 'LimitedExpress':
      case 'CommuterLimitedExpress':
        return TrainCategory.limitedExpress;
      default:
        return TrainCategory.local;
    }
  }

  Timetable timetable(
    List<Map<String, Object?>> rows, {
    required String feedId,
    required OdptOperatorInfo op,
    required JstDate validFrom,
    required JstDate validTo,
    bool isSubway = true,
  }) {
    final raw = <String, (TimetableTrip, String?)>{};
    for (final r in rows) {
      final id = r['owl:sameAs'] as String;
      final objs = (r['odpt:trainTimetableObject'] as List? ?? const []).cast<Map>();
      final stops = <TripStop>[];
      var prev = -1;
      var dayAdd = 0;
      for (final o in objs) {
        final st = (o['odpt:departureStation'] ?? o['odpt:arrivalStation']) as String?;
        final depS = o['odpt:departureTime'] as String?;
        final arrS = o['odpt:arrivalTime'] as String?;
        if (st == null || (depS == null && arrS == null)) continue;
        var dep = ServiceTime.parse(depS ?? arrS)!;
        var arr = ServiceTime.parse(arrS ?? depS)!;
        // ODPT times wrap at 24:00; restore GTFS-style >24h service time.
        // A train whose first time is before 03:00 belongs to the previous
        // evening's service day.
        if (prev < 0 && dep < 3 * 3600) {
          dayAdd = ServiceTime.day;
        } else if (dep + dayAdd < prev - 6 * 3600) {
          dayAdd += ServiceTime.day;
        }
        dep += dayAdd;
        arr += dayAdd;
        if (arr > dep) arr = dep;
        prev = dep;
        if (stops.isNotEmpty && stops.last.stationId == st) {
          stops[stops.length - 1] = stops.last.copyWith(dep: dep);
          continue;
        }
        stops.add(TripStop(stationId: st, arr: arr, dep: dep));
      }
      if (stops.length < 2) continue;
      final railway = r['odpt:railway'] as String? ?? '';
      final trainName = (r['odpt:trainName'] is List && (r['odpt:trainName'] as List).isNotEmpty)
          ? (((r['odpt:trainName'] as List).first as Map)['ja'] as String? ?? '')
          : '';
      var cat = _type(r['odpt:trainType'] as String?);
      if (isSubway && cat == TrainCategory.local) cat = TrainCategory.subway;
      final cls = classifier.classify(routeType: isSubway ? 1 : 2, operatorId: op.odptId, tripName: trainName);
      final next = r['odpt:nextTrainTimetable'];
      raw[id] = (
        TimetableTrip(
          id: id,
          serviceId: _suffix(r['odpt:calendar'] as String? ?? 'Weekday').split('.').last,
          headsign: '',
          shortName: trainName.isNotEmpty ? trainName : (r['odpt:trainNumber'] as String? ?? ''),
          trainNumber: r['odpt:trainNumber'] as String?,
          category: cat,
          tags: {cat, ...cls.tags},
          named: cls.named,
          stops: stops,
          segments: [TripSegment(id, op.odptId, railway, 0)],
        ),
        next is List && next.isNotEmpty ? next.first as String : null
      );
    }

    // Chain through-running via odpt:nextTrainTimetable when both are known.
    final consumed = <String>{};
    final trips = <TimetableTrip>[];
    final hasPrev = {for (final v in raw.values) if (v.$2 != null) v.$2!};
    for (final e in raw.entries) {
      if (hasPrev.contains(e.key)) continue; // start chains at heads only
      var cur = e.value.$1;
      var nextId = e.value.$2;
      consumed.add(e.key);
      while (nextId != null && raw.containsKey(nextId) && !consumed.contains(nextId)) {
        final n = raw[nextId]!.$1;
        if (n.stops.first.stationId != cur.stops.last.stationId) break;
        consumed.add(nextId);
        final join = cur.stops.length - 1;
        cur = TimetableTrip(
          id: '${cur.id}+${n.id}', serviceId: cur.serviceId, headsign: n.headsign,
          shortName: cur.shortName, trainNumber: cur.trainNumber, category: cur.category,
          tags: {...cur.tags, ...n.tags}, named: cur.named,
          stops: [...cur.stops.sublist(0, join), cur.stops[join].copyWith(dep: n.stops.first.dep), ...n.stops.skip(1)],
          segments: [...cur.segments, TripSegment(n.id, n.operatorId, n.lineId, join)],
        );
        nextId = raw[nextId]!.$2;
      }
      trips.add(cur);
    }
    for (final e in raw.entries) {
      if (!consumed.contains(e.key)) trips.add(e.value.$1);
    }
    return Timetable(
      id: feedId,
      trips: trips,
      calendar: calendar(validFrom, validTo),
      source: Provenance(providerId: 'odpt', attribution: op.attribution, licence: op.licence,
          fetchedAt: DateTime.now().toUtc()),
      redistributable: op.licence.startsWith('CC BY'),
    );
  }
}

const odptDescriptor = ProviderDescriptor(
  id: 'odpt',
  nameJa: '公共交通オープンデータセンター',
  nameEn: 'Public Transportation Open Data Center (ODPT)',
  url: 'https://developer.odpt.org/',
  licence: 'Per dataset: CC BY 4.0 / ODPT Basic Licence (Challenge-only datasets excluded)',
  attribution: '公共交通オープンデータセンター',
  requiresKey: true,
  keyRegistrationUrl: 'https://developer.odpt.org/',
  cache: CachePolicy.session,
  redistributable: false,
  minRequestInterval: Duration(seconds: 60),
  capabilities: {Capability.stations, Capability.timetable, Capability.disruptions, Capability.fares},
);
