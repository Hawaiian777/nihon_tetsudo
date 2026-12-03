/// Normalised in-memory timetable used by the router, boards and tickets.
library;

import '../time/jst.dart';
import 'category.dart';
import 'network.dart';
import 'status.dart';

class TripStop {
  final String stationId;
  final int arr; // service seconds
  final int dep;
  final bool canBoard;
  final bool canAlight;
  final String? platform;
  /// Distance along the trip in metres (GTFS shape_dist_traveled), if known.
  final double? distM;

  const TripStop({
    required this.stationId,
    required this.arr,
    required this.dep,
    this.canBoard = true,
    this.canAlight = true,
    this.platform,
    this.distM,
  });

  TripStop copyWith({int? arr, int? dep}) => TripStop(
      stationId: stationId, arr: arr ?? this.arr, dep: dep ?? this.dep,
      canBoard: canBoard, canAlight: canAlight, platform: platform, distM: distM);

  List<Object?> toJson() =>
      [stationId, arr, dep, (canBoard ? 1 : 0) | (canAlight ? 2 : 0), platform, distM];
  factory TripStop.fromJson(List j) => TripStop(
        stationId: j[0] as String,
        arr: j[1] as int,
        dep: j[2] as int,
        canBoard: ((j[3] as int) & 1) != 0,
        canAlight: ((j[3] as int) & 2) != 0,
        platform: j[4] as String?,
        distM: (j.length > 5 && j[5] != null) ? (j[5] as num).toDouble() : null,
      );
}

/// One train run. Trips linked by GTFS `block_id` where passengers stay on board
/// (through-running, 直通運転) are merged into a single [TimetableTrip] whose
/// [segments] record each original trip/line/operator.
class TimetableTrip {
  final String id;
  final String serviceId;
  final String headsign;
  final String shortName; // e.g. 「特急ライラック3号」 or train number
  final String? trainNumber;
  final TrainCategory category;
  final Set<TrainCategory> tags;
  final NamedService? named;
  final List<TripStop> stops;
  final List<TripSegment> segments;
  final String? shapeId;

  const TimetableTrip({
    required this.id,
    required this.serviceId,
    required this.headsign,
    required this.shortName,
    this.trainNumber,
    required this.category,
    required this.tags,
    this.named,
    required this.stops,
    required this.segments,
    this.shapeId,
  });

  bool get isThroughRunning => segments.length > 1;
  String get operatorId => segments.first.operatorId;
  String get lineId => segments.first.lineId;

  /// Segment covering stop index [i].
  TripSegment segmentAt(int i) {
    var s = segments.first;
    for (final seg in segments) {
      if (seg.firstStopIndex <= i) s = seg;
    }
    return s;
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'svc': serviceId,
        'hs': headsign,
        'sn': shortName,
        if (trainNumber != null) 'no': trainNumber,
        'cat': category.name,
        'tags': tags.map((t) => t.name).toList(),
        if (named != null) 'nm': [named!.name, named!.number],
        'st': [for (final s in stops) s.toJson()],
        'seg': [for (final s in segments) s.toJson()],
        if (shapeId != null) 'sh': shapeId,
      };

  factory TimetableTrip.fromJson(Map<String, Object?> j) => TimetableTrip(
        id: j['id'] as String,
        serviceId: j['svc'] as String,
        headsign: j['hs'] as String? ?? '',
        shortName: j['sn'] as String? ?? '',
        trainNumber: j['no'] as String?,
        category: TrainCategory.byName(j['cat'] as String) ?? TrainCategory.local,
        tags: {
          for (final t in (j['tags'] as List? ?? const []))
            if (TrainCategory.byName(t as String) != null) TrainCategory.byName(t)!
        },
        named: j['nm'] != null
            ? NamedService((j['nm'] as List)[0] as String, (j['nm'] as List)[1] as int?)
            : null,
        stops: [for (final s in j['st'] as List) TripStop.fromJson(s as List)],
        segments: [
          for (final s in j['seg'] as List)
            TripSegment.fromJson((s as Map).cast<String, Object?>())
        ],
        shapeId: j['sh'] as String?,
      );
}

class TripSegment {
  final String originalTripId;
  final String operatorId;
  final String lineId;
  final int firstStopIndex;
  const TripSegment(this.originalTripId, this.operatorId, this.lineId, this.firstStopIndex);
  Map<String, Object?> toJson() =>
      {'t': originalTripId, 'o': operatorId, 'l': lineId, 'i': firstStopIndex};
  factory TripSegment.fromJson(Map<String, Object?> j) => TripSegment(
      j['t'] as String, j['o'] as String, j['l'] as String, j['i'] as int);
}

class CalendarRule {
  final List<bool> days; // index 0 = Monday
  final JstDate start, end;
  const CalendarRule(this.days, this.start, this.end);
  Map<String, Object?> toJson() =>
      {'d': days.map((b) => b ? 1 : 0).join(), 's': start.gtfs, 'e': end.gtfs};
  factory CalendarRule.fromJson(Map<String, Object?> j) => CalendarRule(
        [for (final c in (j['d'] as String).split('')) c == '1'],
        JstDate.parseGtfs(j['s'] as String),
        JstDate.parseGtfs(j['e'] as String),
      );
}

/// GTFS calendar + calendar_dates semantics.
class ServiceCalendar {
  final Map<String, CalendarRule> rules;
  /// serviceId → date → 1 (added) / 2 (removed)
  final Map<String, Map<JstDate, int>> exceptions;
  const ServiceCalendar(this.rules, this.exceptions);

  bool isActive(String serviceId, JstDate date) {
    final ex = exceptions[serviceId]?[date];
    if (ex == 1) return true;
    if (ex == 2) return false;
    final r = rules[serviceId];
    if (r == null) return false;
    if (date.compareTo(r.start) < 0 || date.compareTo(r.end) > 0) return false;
    return r.days[date.weekday - 1];
  }

  /// First and last dates any service runs (for dataset validity, §20).
  (JstDate?, JstDate?) get coverage {
    JstDate? a, b;
    void see(JstDate d) {
      if (a == null || d.compareTo(a!) < 0) a = d;
      if (b == null || d.compareTo(b!) > 0) b = d;
    }

    for (final r in rules.values) {
      see(r.start);
      see(r.end);
    }
    for (final m in exceptions.values) {
      for (final e in m.entries) {
        if (e.value == 1) see(e.key);
      }
    }
    return (a, b);
  }

  Map<String, Object?> toJson() => {
        'r': {for (final e in rules.entries) e.key: e.value.toJson()},
        'x': {
          for (final e in exceptions.entries)
            e.key: {for (final d in e.value.entries) d.key.gtfs: d.value}
        },
      };

  factory ServiceCalendar.fromJson(Map<String, Object?> j) => ServiceCalendar(
        {
          for (final e in (j['r'] as Map).entries)
            e.key as String: CalendarRule.fromJson((e.value as Map).cast<String, Object?>())
        },
        {
          for (final e in (j['x'] as Map).entries)
            e.key as String: {
              for (final d in (e.value as Map).entries)
                JstDate.parseGtfs(d.key as String): d.value as int
            }
        },
      );
}

/// A footpath / transfer between two stations (or within one station).
class Footpath {
  final String from, to;
  final int seconds;
  const Footpath(this.from, this.to, this.seconds);
}

/// Published fares (GTFS fare_attributes + fare_rules, origin/destination zones).
class FareTable {
  /// stationId → zoneId
  final Map<String, String> zoneOf;
  /// "originZone>destZone" (optionally prefixed "route|") → price in yen
  final Map<String, int> prices;
  const FareTable(this.zoneOf, this.prices);
  static const empty = FareTable({}, {});

  int? lookup(String fromStation, String toStation, {String? lineId}) {
    final a = zoneOf[fromStation], b = zoneOf[toStation];
    if (a == null || b == null) return null;
    if (lineId != null) {
      final p = prices['$lineId|$a>$b'];
      if (p != null) return p;
    }
    return prices['$a>$b'];
  }

  Map<String, Object?> toJson() => {'z': zoneOf, 'p': prices};
  factory FareTable.fromJson(Map<String, Object?> j) => FareTable(
        (j['z'] as Map).cast<String, String>(),
        (j['p'] as Map).map((k, v) => MapEntry(k as String, v as int)),
      );
}

class Timetable {
  final String id; // feed id
  final List<TimetableTrip> trips;
  final ServiceCalendar calendar;
  final List<Footpath> footpaths;
  final Map<String, int> minTransferSec; // per station
  final FareTable fares;
  final Map<String, List<LatLng>> shapes;
  final Provenance source;
  final bool redistributable;

  const Timetable({
    required this.id,
    required this.trips,
    required this.calendar,
    this.footpaths = const [],
    this.minTransferSec = const {},
    this.fares = FareTable.empty,
    this.shapes = const {},
    required this.source,
    this.redistributable = false,
  });

  /// Rewrites station ids (after cross-provider station merging, §22).
  Timetable remap(Map<String, String> alias) {
    if (alias.isEmpty) return this;
    String m(String s) => alias[s] ?? s;
    return Timetable(
      id: id,
      trips: [
        for (final t in trips)
          TimetableTrip(
            id: t.id, serviceId: t.serviceId, headsign: t.headsign, shortName: t.shortName,
            trainNumber: t.trainNumber, category: t.category, tags: t.tags, named: t.named,
            stops: [
              for (final s in t.stops)
                TripStop(stationId: m(s.stationId), arr: s.arr, dep: s.dep, canBoard: s.canBoard,
                    canAlight: s.canAlight, platform: s.platform, distM: s.distM)
            ],
            segments: t.segments, shapeId: t.shapeId,
          )
      ],
      calendar: calendar,
      footpaths: [for (final f in footpaths) Footpath(m(f.from), m(f.to), f.seconds)],
      minTransferSec: {for (final e in minTransferSec.entries) m(e.key): e.value},
      fares: FareTable({for (final e in fares.zoneOf.entries) m(e.key): e.value}, fares.prices),
      shapes: shapes,
      source: source,
      redistributable: redistributable,
    );
  }

  Set<String> get stationIds => {
        for (final t in trips)
          for (final s in t.stops) s.stationId
      };

  /// Merges several timetables (each feed keeps its own calendar namespace).
  static Timetable merge(String id, List<Timetable> parts) {
    if (parts.length == 1) return parts.first;
    final trips = <TimetableTrip>[];
    final rules = <String, CalendarRule>{};
    final ex = <String, Map<JstDate, int>>{};
    final fps = <Footpath>[];
    final mt = <String, int>{};
    final zones = <String, String>{};
    final prices = <String, int>{};
    final shapes = <String, List<LatLng>>{};
    for (final p in parts) {
      String ns(String s) => '${p.id}::$s';
      for (final t in p.trips) {
        trips.add(TimetableTrip(
          id: ns(t.id), serviceId: ns(t.serviceId), headsign: t.headsign,
          shortName: t.shortName, trainNumber: t.trainNumber, category: t.category,
          tags: t.tags, named: t.named, stops: t.stops, segments: t.segments,
          shapeId: t.shapeId == null ? null : ns(t.shapeId!),
        ));
      }
      p.calendar.rules.forEach((k, v) => rules[ns(k)] = v);
      p.calendar.exceptions.forEach((k, v) => ex[ns(k)] = v);
      fps.addAll(p.footpaths);
      mt.addAll(p.minTransferSec);
      zones.addAll(p.fares.zoneOf.map((k, v) => MapEntry(k, ns(v))));
      p.fares.prices.forEach((k, v) {
        final bar = k.indexOf('|');
        final route = bar >= 0 ? '${k.substring(0, bar)}|' : '';
        final od = (bar >= 0 ? k.substring(bar + 1) : k).split('>');
        prices['$route${ns(od[0])}>${ns(od[1])}'] = v;
      });
      p.shapes.forEach((k, v) => shapes[ns(k)] = v);
    }
    return Timetable(
      id: id,
      trips: trips,
      calendar: ServiceCalendar(rules, ex),
      footpaths: fps,
      minTransferSec: mt,
      fares: FareTable(zones, prices),
      shapes: shapes,
      source: Provenance(
          providerId: 'merged',
          attribution: parts.map((p) => p.source.attribution).toSet().join(' / ')),
      redistributable: parts.every((p) => p.redistributable),
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'trips': [for (final t in trips) t.toJson()],
        'cal': calendar.toJson(),
        'fp': [for (final f in footpaths) [f.from, f.to, f.seconds]],
        'mt': minTransferSec,
        'fare': fares.toJson(),
        'shp': {for (final e in shapes.entries) e.key: [for (final p in e.value) p.toJson()]},
        'src': source.toJson(),
        'redist': redistributable,
      };

  factory Timetable.fromJson(Map<String, Object?> j) => Timetable(
        id: j['id'] as String,
        trips: [
          for (final t in j['trips'] as List)
            TimetableTrip.fromJson((t as Map).cast<String, Object?>())
        ],
        calendar: ServiceCalendar.fromJson((j['cal'] as Map).cast<String, Object?>()),
        footpaths: [
          for (final f in (j['fp'] as List? ?? const []))
            Footpath((f as List)[0] as String, f[1] as String, f[2] as int)
        ],
        minTransferSec: ((j['mt'] as Map?) ?? const {}).map((k, v) => MapEntry(k as String, v as int)),
        fares: j['fare'] != null
            ? FareTable.fromJson((j['fare'] as Map).cast<String, Object?>())
            : FareTable.empty,
        shapes: {
          for (final e in ((j['shp'] as Map?) ?? const {}).entries)
            e.key as String: [for (final p in e.value as List) LatLng.fromJson(p)!]
        },
        source: Provenance.fromJson((j['src'] as Map).cast<String, Object?>()),
        redistributable: j['redist'] as bool? ?? false,
      );
}
