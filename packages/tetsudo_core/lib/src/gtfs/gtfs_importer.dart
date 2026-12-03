/// Reusable GTFS / GTFS-JP import engine (§21-B). Takes the text of each file
/// in a feed (the app unzips; this package stays dependency-free) and produces
/// normalised [Station]s, [Operator]s, [Line]s and a [Timetable].
library;

import '../model/category.dart';
import '../model/network.dart';
import '../model/status.dart';
import '../model/timetable.dart';
import '../search/kana.dart';
import '../time/jst.dart';
import '../time/service_time.dart';
import 'csv.dart';

/// Maps a GTFS stop (after parent-station resolution) to an existing canonical
/// station id, or returns null to create a new station.
typedef StationResolver = String? Function(String name, LatLng? location);

class GtfsImportResult {
  final Timetable timetable;
  final List<Station> stations;
  final List<Operator> operators;
  final List<Line> lines;
  final List<String> warnings;
  /// GTFS stop_id → canonical station id (needed to match GTFS-RT updates).
  final Map<String, String> stopToStation;
  GtfsImportResult(this.timetable, this.stations, this.operators, this.lines, this.warnings,
      this.stopToStation);
}

class GtfsImporter {
  final CategoryClassifier classifier;
  /// Maximum gap allowed when chaining block_id trips into one through-running train.
  final int maxThroughGapSec;
  /// Only rail-like route types are imported unless [includeBuses] is true.
  final bool includeBuses;

  const GtfsImporter({
    this.classifier = const CategoryClassifier(),
    this.maxThroughGapSec = 30 * 60,
    this.includeBuses = false,
  });

  static bool isRailRouteType(int t) =>
      t == 0 || t == 1 || t == 2 || t == 5 || t == 7 || t == 12 ||
      (t >= 100 && t < 200) || (t >= 400 && t < 500) || (t >= 900 && t < 1000) ||
      t == 1400;

  GtfsImportResult import(
    Map<String, String> files, {
    required String feedId,
    required String attribution,
    String? licence,
    bool redistributable = false,
    StationResolver? resolver,
    DateTime? fetchedAt,
  }) {
    final warnings = <String>[];
    CsvTable table(String name, {bool required = false}) {
      final t = files[name];
      if (t == null) {
        if (required) throw FormatException('GTFS feed missing $name');
        return CsvTable(const [], const []);
      }
      return CsvTable.parse(t);
    }

    // ---- translations (GTFS-JP: ja-Hrkt kana, en) ----
    final kanaByName = <String, String>{};
    final enByName = <String, String>{};
    final kanaByStop = <String, String>{};
    final enByStop = <String, String>{};
    for (final r in table('translations.txt').records()) {
      final lang = (r['language'] ?? r['lang'] ?? '').toLowerCase();
      final tr = r['translation'] ?? '';
      if (tr.isEmpty) continue;
      // Old GTFS-JP format: trans_id, lang, translation (trans_id = original text).
      final fieldValue = r['field_value'] ?? r['trans_id'] ?? '';
      final recordId = r['record_id'] ?? '';
      final isStopTable = (r['table_name'] ?? 'stops') == 'stops';
      if (!isStopTable) continue;
      if (lang == 'ja-hrkt') {
        if (fieldValue.isNotEmpty) kanaByName[fieldValue] = Kana.toHiragana(tr);
        if (recordId.isNotEmpty) kanaByStop[recordId] = Kana.toHiragana(tr);
      } else if (lang == 'en') {
        if (fieldValue.isNotEmpty) enByName[fieldValue] = tr;
        if (recordId.isNotEmpty) enByStop[recordId] = tr;
      }
    }

    // ---- agencies ----
    final operators = <Operator>[];
    String? defaultAgency;
    for (final r in table('agency.txt', required: true).records()) {
      final id = '$feedId:${r['agency_id']?.isNotEmpty == true ? r['agency_id'] : 'default'}';
      defaultAgency ??= id;
      operators.add(Operator(
        id: id,
        nameJa: r['agency_name'] ?? id,
        url: r['agency_url'],
      ));
    }

    // ---- stops → stations ----
    final stopRecs = {for (final r in table('stops.txt', required: true).records()) r['stop_id']!: r};
    final stopToStation = <String, String>{};
    final platformOf = <String, String>{};
    final zoneOf = <String, String>{};
    final stations = <String, Station>{};
    for (final r in stopRecs.values) {
      final stopId = r['stop_id']!;
      final locType = int.tryParse(r['location_type'] ?? '') ?? 0;
      if (locType >= 2) continue; // entrances, nodes, boarding areas
      final parent = r['parent_station'] ?? '';
      final rootId = (locType == 0 && parent.isNotEmpty && stopRecs.containsKey(parent)) ? parent : stopId;
      final root = stopRecs[rootId]!;
      final name = root['stop_name'] ?? rootId;
      final lat = double.tryParse(root['stop_lat'] ?? ''), lon = double.tryParse(root['stop_lon'] ?? '');
      final loc = (lat != null && lon != null) ? LatLng(lat, lon) : null;
      final canonical = resolver?.call(name, loc) ?? '$feedId:$rootId';
      stopToStation[stopId] = canonical;
      final pc = r['platform_code'] ?? '';
      if (pc.isNotEmpty) platformOf[stopId] = pc;
      final z = r['zone_id'] ?? '';
      if (z.isNotEmpty) zoneOf[canonical] = z;
      if (!stations.containsKey(canonical) && canonical.startsWith('$feedId:')) {
        final kana = kanaByStop[rootId] ?? kanaByName[name];
        final en = enByStop[rootId] ?? enByName[name];
        stations[canonical] = Station(
          id: canonical,
          name: StationName(
            kanji: name,
            kana: kana,
            kanaQuality: kana != null ? ReadingQuality.verified : ReadingQuality.missing,
            romaji: kana != null ? Kana.toRomaji(kana) : null,
            romajiQuality: kana != null ? ReadingQuality.derived : ReadingQuality.missing,
            english: en,
          ),
          location: loc,
          codes: [if ((root['stop_code'] ?? '').isNotEmpty) root['stop_code']!],
        );
      }
    }

    // ---- routes → lines ----
    final routes = <String, Map<String, String>>{};
    final lines = <String, Line>{};
    for (final r in table('routes.txt', required: true).records()) {
      final type = int.tryParse(r['route_type'] ?? '') ?? 2;
      if (!includeBuses && !isRailRouteType(type)) continue;
      final rid = r['route_id']!;
      routes[rid] = r;
      final agency = (r['agency_id'] ?? '').isNotEmpty ? '$feedId:${r['agency_id']}' : defaultAgency!;
      final color = int.tryParse(r['route_color'] ?? '', radix: 16);
      final nameJa = (r['route_long_name'] ?? '').isNotEmpty ? r['route_long_name']! : (r['route_short_name'] ?? rid);
      lines['$feedId:$rid'] = Line(
        id: '$feedId:$rid',
        operatorId: agency,
        nameJa: nameJa,
        colorArgb: color != null && (r['route_color'] ?? '').length == 6 ? 0xFF000000 | color : null,
      );
    }
    if (routes.isEmpty) warnings.add('No rail routes in feed $feedId');

    // ---- calendar ----
    final rules = <String, CalendarRule>{};
    for (final r in table('calendar.txt').records()) {
      const k = ['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday'];
      rules[r['service_id']!] = CalendarRule(
        [for (final d in k) r[d] == '1'],
        JstDate.parseGtfs(r['start_date']!),
        JstDate.parseGtfs(r['end_date']!),
      );
    }
    final ex = <String, Map<JstDate, int>>{};
    for (final r in table('calendar_dates.txt').records()) {
      ex.putIfAbsent(r['service_id']!, () => {})[JstDate.parseGtfs(r['date']!)] =
          int.parse(r['exception_type']!);
    }

    // ---- stop_times (grouped by trip) ----
    final stByTrip = <String, List<(int, TripStop)>>{};
    for (final r in table('stop_times.txt', required: true).records()) {
      final sid = stopToStation[r['stop_id']];
      if (sid == null) continue;
      var arr = ServiceTime.parse(r['arrival_time']);
      var dep = ServiceTime.parse(r['departure_time']);
      // Untimed stops: never invent times (§10). Skip them for routing.
      if (arr == null && dep == null) continue;
      arr ??= dep;
      dep ??= arr;
      final seq = int.parse(r['stop_sequence']!);
      stByTrip.putIfAbsent(r['trip_id']!, () => []).add((
        seq,
        TripStop(
          stationId: sid,
          arr: arr!,
          dep: dep!,
          canBoard: (r['pickup_type'] ?? '') != '1',
          canAlight: (r['drop_off_type'] ?? '') != '1',
          platform: platformOf[r['stop_id']],
          distM: double.tryParse(r['shape_dist_traveled'] ?? ''),
        )
      ));
    }

    // ---- trips ----
    final raw = <_RawTrip>[];
    for (final r in table('trips.txt', required: true).records()) {
      final route = routes[r['route_id']];
      if (route == null) continue;
      final st = stByTrip[r['trip_id']];
      if (st == null || st.length < 2) continue;
      st.sort((a, b) => a.$1.compareTo(b.$1));
      final stops = [for (final e in st) e.$2];
      final line = lines['$feedId:${r['route_id']}']!;
      final cls = classifier.classify(
        routeType: int.tryParse(route['route_type'] ?? '') ?? 2,
        operatorId: line.operatorId,
        routeName: line.nameJa,
        tripName: r['trip_short_name'] ?? '',
        headsign: r['trip_headsign'] ?? '',
      );
      raw.add(_RawTrip(
        id: r['trip_id']!,
        serviceId: r['service_id']!,
        blockId: (r['block_id'] ?? '').isEmpty ? null : r['block_id'],
        headsign: (r['trip_headsign'] ?? '').isNotEmpty ? r['trip_headsign']! : '',
        shortName: r['trip_short_name'] ?? '',
        lineId: line.id,
        operatorId: line.operatorId,
        cls: cls,
        stops: stops,
        shapeId: (r['shape_id'] ?? '').isEmpty ? null : r['shape_id'],
      ));
    }

    final trips = _mergeBlocks(raw, stations, warnings);

    // Headsign fallback: last stop name (data-derived, not invented).
    final finalTrips = [
      for (final t in trips)
        if (t.headsign.isNotEmpty)
          t
        else
          TimetableTrip(
            id: t.id, serviceId: t.serviceId,
            headsign: stations[t.stops.last.stationId]?.name.kanji ?? '',
            shortName: t.shortName, trainNumber: t.trainNumber, category: t.category,
            tags: t.tags, named: t.named, stops: t.stops, segments: t.segments, shapeId: t.shapeId)
    ];

    // ---- station line/operator membership ----
    final stLines = <String, Set<String>>{};
    final stOps = <String, Set<String>>{};
    for (final t in finalTrips) {
      for (var i = 0; i < t.stops.length; i++) {
        final seg = t.segmentAt(i);
        stLines.putIfAbsent(t.stops[i].stationId, () => {}).add(seg.lineId);
        stOps.putIfAbsent(t.stops[i].stationId, () => {}).add(seg.operatorId);
      }
    }
    // Line station order = stops of the longest trip on that line.
    final longest = <String, TimetableTrip>{};
    for (final t in finalTrips) {
      final cur = longest[t.lineId];
      if (cur == null || t.stops.length > cur.stops.length) longest[t.lineId] = t;
    }
    for (final e in longest.entries) {
      final l = lines[e.key];
      if (l == null) continue;
      lines[e.key] = Line(
        id: l.id, operatorId: l.operatorId, nameJa: l.nameJa, nameEn: l.nameEn,
        colorArgb: l.colorArgb,
        stationIds: [for (final s in e.value.stops) s.stationId],
        geometry: l.geometry,
      );
    }
    final outStations = [
      for (final s in stations.values)
        Station(
          id: s.id, name: s.name, location: s.location, codes: s.codes,
          lineIds: (stLines[s.id] ?? const <String>{}).toList(),
          operatorIds: (stOps[s.id] ?? const <String>{}).toList(),
        )
    ];

    // ---- transfers ----
    final footpaths = <Footpath>[];
    final minTransfer = <String, int>{};
    for (final r in table('transfers.txt').records()) {
      final a = stopToStation[r['from_stop_id']], b = stopToStation[r['to_stop_id']];
      if (a == null || b == null) continue;
      final type = int.tryParse(r['transfer_type'] ?? '') ?? 0;
      final secs = int.tryParse(r['min_transfer_time'] ?? '');
      if (type == 3) continue; // transfer not possible
      if (a == b) {
        if (secs != null) minTransfer[a] = secs;
      } else {
        footpaths.add(Footpath(a, b, secs ?? 300));
      }
    }

    // ---- fares ----
    final fareAttr = <String, int>{};
    for (final r in table('fare_attributes.txt').records()) {
      final cur = r['currency_type'] ?? 'JPY';
      final p = double.tryParse(r['price'] ?? '');
      if (p == null || cur != 'JPY') continue;
      fareAttr[r['fare_id']!] = p.round();
    }
    final prices = <String, int>{};
    for (final r in table('fare_rules.txt').records()) {
      final price = fareAttr[r['fare_id']];
      final o = r['origin_id'] ?? '', d = r['destination_id'] ?? '';
      if (price == null || o.isEmpty || d.isEmpty) continue;
      final route = (r['route_id'] ?? '').isEmpty ? '' : '$feedId:${r['route_id']}|';
      prices['$route$o>$d'] = price;
    }

    // ---- shapes ----
    final shapePts = <String, List<(int, LatLng)>>{};
    for (final r in table('shapes.txt').records()) {
      final lat = double.tryParse(r['shape_pt_lat'] ?? ''), lon = double.tryParse(r['shape_pt_lon'] ?? '');
      if (lat == null || lon == null) continue;
      shapePts.putIfAbsent(r['shape_id']!, () => []).add((int.parse(r['shape_pt_sequence']!), LatLng(lat, lon)));
    }
    final shapes = {
      for (final e in shapePts.entries)
        e.key: [for (final p in (e.value..sort((a, b) => a.$1.compareTo(b.$1)))) p.$2]
    };

    final tt = Timetable(
      id: feedId,
      trips: finalTrips,
      calendar: ServiceCalendar(rules, ex),
      footpaths: footpaths,
      minTransferSec: minTransfer,
      fares: FareTable(zoneOf, prices),
      shapes: shapes,
      source: Provenance(
        providerId: 'gtfs:$feedId',
        attribution: attribution,
        licence: licence,
        fetchedAt: fetchedAt,
      ),
      redistributable: redistributable,
    );
    return GtfsImportResult(tt, outStations, operators, lines.values.toList(), warnings, stopToStation);
  }

  /// Chains trips sharing (service, block) where the next trip starts at the
  /// station the previous ended, within [maxThroughGapSec] — passengers stay on
  /// the train (直通運転), so routing must not count it as a transfer (§30).
  List<TimetableTrip> _mergeBlocks(
      List<_RawTrip> raw, Map<String, Station> stations, List<String> warnings) {
    final out = <TimetableTrip>[];
    final byBlock = <String, List<_RawTrip>>{};
    for (final t in raw) {
      if (t.blockId == null) {
        out.add(t.build([t]));
      } else {
        byBlock.putIfAbsent('${t.serviceId}\u0000${t.blockId}', () => []).add(t);
      }
    }
    for (final group in byBlock.values) {
      group.sort((a, b) => a.stops.first.dep.compareTo(b.stops.first.dep));
      var chain = <_RawTrip>[group.first];
      for (final t in group.skip(1)) {
        final prev = chain.last;
        final gap = t.stops.first.dep - prev.stops.last.arr;
        if (prev.stops.last.stationId == t.stops.first.stationId &&
            gap >= 0 &&
            gap <= maxThroughGapSec) {
          chain.add(t);
        } else {
          out.add(chain.first.build(chain));
          chain = [t];
        }
      }
      out.add(chain.first.build(chain));
    }
    return out;
  }
}

class _RawTrip {
  final String id, serviceId, headsign, shortName, lineId, operatorId;
  final String? blockId, shapeId;
  final ClassifiedService cls;
  final List<TripStop> stops;
  _RawTrip({
    required this.id,
    required this.serviceId,
    required this.blockId,
    required this.headsign,
    required this.shortName,
    required this.lineId,
    required this.operatorId,
    required this.cls,
    required this.stops,
    required this.shapeId,
  });

  TimetableTrip build(List<_RawTrip> chain) {
    final stops = <TripStop>[];
    final segs = <TripSegment>[];
    for (final t in chain) {
      if (stops.isEmpty) {
        segs.add(TripSegment(t.id, t.operatorId, t.lineId, 0));
        stops.addAll(t.stops);
      } else {
        // Join: keep arrival of previous trip, departure of the next one.
        final joinIdx = stops.length - 1;
        stops[joinIdx] = TripStop(
          stationId: stops[joinIdx].stationId,
          arr: stops[joinIdx].arr,
          dep: t.stops.first.dep,
          canBoard: t.stops.first.canBoard,
          canAlight: stops[joinIdx].canAlight,
          platform: stops[joinIdx].platform ?? t.stops.first.platform,
        );
        segs.add(TripSegment(t.id, t.operatorId, t.lineId, joinIdx));
        stops.addAll(t.stops.skip(1));
      }
    }
    final last = chain.last;
    final tags = {for (final t in chain) ...t.cls.tags};
    final numMatch = RegExp(r'^[0-9]+[A-Z]?$').hasMatch(shortName.trim());
    return TimetableTrip(
      id: chain.length == 1 ? id : chain.map((t) => t.id).join('+'),
      serviceId: serviceId,
      headsign: last.headsign.isNotEmpty ? last.headsign : headsign,
      shortName: shortName,
      trainNumber: numMatch ? shortName.trim() : null,
      category: cls.primary,
      tags: tags,
      named: cls.named,
      stops: stops,
      segments: segs,
      shapeId: chain.length == 1 ? shapeId : null,
    );
  }
}
