/// The Ticketed Passenger — 旅のきっぷ (§37). Platform-independent logic:
/// ticket model, station progression, GPS/timetable progress tracking,
/// stamps and statistics. Rendering lives in the app.
library;

import 'dart:math' as math;

import '../model/category.dart';
import '../model/network.dart';
import '../model/status.dart';
import '../model/timetable.dart';
import '../routing/journey.dart';
import '../routing/journey_codec.dart';
import '../time/jst.dart';

enum TicketStyle {
  traditional('昔ながら', 'Traditional'),
  kawaii('かわいい', 'Cute Kawaii'),
  neon('ネオン', 'Modern neon'),
  shinkansen('新幹線', 'Shinkansen'),
  sleeper('寝台', 'Sleeper train'),
  airport('空港', 'Airport railway'),
  vintage('レトロ', 'Vintage'),
  seasonal('季節', 'Seasonal'),
  minimalist('シンプル', 'Minimalist');

  final String ja, en;
  const TicketStyle(this.ja, this.en);

  /// Suggested style from the journey's services.
  static TicketStyle suggest(Journey j) {
    final tags = {for (final r in j.rides) ...r.trip.tags};
    if (tags.contains(TrainCategory.sleeper)) return sleeper;
    if (tags.contains(TrainCategory.shinkansen)) return shinkansen;
    if (tags.contains(TrainCategory.airport)) return airport;
    return neon;
  }
}

enum Season { spring, summer, autumn, winter }

Season seasonOf(JstDate d) => switch (d.month) {
      3 || 4 || 5 => Season.spring,
      6 || 7 || 8 => Season.summer,
      9 || 10 || 11 => Season.autumn,
      _ => Season.winter,
    };

enum TicketState { planned, active, paused, completed }

/// Cartoon train look derived from the service type (§37.8).
enum CartoonTrain { shinkansen, commuter, limitedExpress, airportExpress, sleeper, subway, monorail, tram, steam }

CartoonTrain cartoonFor(TimetableTrip t) {
  final tags = t.tags;
  if (tags.contains(TrainCategory.shinkansen)) return CartoonTrain.shinkansen;
  if (tags.contains(TrainCategory.sleeper)) return CartoonTrain.sleeper;
  if (tags.contains(TrainCategory.sightseeing) && t.shortName.contains('SL')) return CartoonTrain.steam;
  if (tags.contains(TrainCategory.airport)) return CartoonTrain.airportExpress;
  if (tags.contains(TrainCategory.monorail)) return CartoonTrain.monorail;
  if (tags.contains(TrainCategory.tram)) return CartoonTrain.tram;
  if (tags.contains(TrainCategory.subway)) return CartoonTrain.subway;
  if (tags.contains(TrainCategory.limitedExpress) || tags.contains(TrainCategory.express)) {
    return CartoonTrain.limitedExpress;
  }
  return CartoonTrain.commuter;
}

/// Personal itinerary reference — deliberately *not* formatted like any
/// railway reservation or validation code (§37.12).
String itineraryReference(Journey j, DateTime createdUtc) {
  var h = 0x811C9DC5;
  for (final c in '${j.signature}|${createdUtc.millisecondsSinceEpoch}'.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0xFFFFFFFF;
  }
  const alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  final b = StringBuffer();
  for (var i = 0; i < 6; i++) {
    b.write(alphabet[h % alphabet.length]);
    h ~/= alphabet.length;
  }
  return 'MY-${j.serviceDate.gtfs.substring(2)}-$b';
}

const String notValidForBoardingEn = 'Personal Railway Itinerary — Not Valid for Boarding';
const String notValidForBoardingJa = '個人用旅程メモ — 乗車券としては使用できません';

class PersonalTicket {
  final String reference;
  final DateTime createdAt;
  final Journey journey;
  final Journey? originalJourney; // kept when rerouted (§37.5)
  String? passengerName;
  TicketStyle style;
  TicketState state;
  DateTime? startedAt, completedAt;
  int? actualFareYen;
  String notes;
  final List<String> photoPaths;
  final Set<int> completedStops; // indices into [stationProgression]

  PersonalTicket({
    required this.reference,
    required this.createdAt,
    required this.journey,
    this.originalJourney,
    this.passengerName,
    this.style = TicketStyle.neon,
    this.state = TicketState.planned,
    this.startedAt,
    this.completedAt,
    this.actualFareYen,
    this.notes = '',
    List<String>? photoPaths,
    Set<int>? completedStops,
  })  : photoPaths = photoPaths ?? [],
        completedStops = completedStops ?? {};

  factory PersonalTicket.create(Journey j, {String? passengerName, DateTime? now}) {
    final t = (now ?? DateTime.now()).toUtc();
    return PersonalTicket(
      reference: itineraryReference(j, t),
      createdAt: t,
      journey: j,
      passengerName: passengerName,
      style: TicketStyle.suggest(j),
    );
  }

  PersonalTicket rerouted(Journey newJourney) => PersonalTicket(
        reference: reference,
        createdAt: createdAt,
        journey: newJourney,
        originalJourney: originalJourney ?? journey,
        passengerName: passengerName,
        style: style,
        state: state,
        startedAt: startedAt,
        actualFareYen: actualFareYen,
        notes: notes,
        photoPaths: photoPaths,
      );

  Map<String, Object?> toJson() => {
        'ref': reference,
        'created': createdAt.toIso8601String(),
        'journey': JourneyCodec.encode(journey),
        if (originalJourney != null) 'orig': JourneyCodec.encode(originalJourney!),
        'name': passengerName,
        'style': style.name,
        'state': state.name,
        'started': startedAt?.toIso8601String(),
        'completed': completedAt?.toIso8601String(),
        'fare': actualFareYen,
        'notes': notes,
        'photos': photoPaths,
        'done': completedStops.toList(),
      };

  factory PersonalTicket.fromJson(Map<String, Object?> j) => PersonalTicket(
        reference: j['ref'] as String,
        createdAt: DateTime.parse(j['created'] as String),
        journey: JourneyCodec.decode((j['journey'] as Map).cast<String, Object?>()),
        originalJourney:
            j['orig'] != null ? JourneyCodec.decode((j['orig'] as Map).cast<String, Object?>()) : null,
        passengerName: j['name'] as String?,
        style: TicketStyle.values.firstWhere((s) => s.name == j['style'], orElse: () => TicketStyle.neon),
        state: TicketState.values.firstWhere((s) => s.name == j['state'], orElse: () => TicketState.planned),
        startedAt: j['started'] != null ? DateTime.parse(j['started'] as String) : null,
        completedAt: j['completed'] != null ? DateTime.parse(j['completed'] as String) : null,
        actualFareYen: j['fare'] as int?,
        notes: j['notes'] as String? ?? '',
        photoPaths: [for (final p in (j['photos'] as List? ?? const [])) p as String],
        completedStops: {for (final i in (j['done'] as List? ?? const [])) i as int},
      );
}

enum StopRole { departure, stop, pass, transfer, destination }

/// One row in the ticket's station progression (§37.3).
class ProgressStop {
  final String stationId;
  final StopRole role;
  final int? scheduledArr, scheduledDep; // null for pass-through w/o data
  final String? platform;
  final int legIndex;
  const ProgressStop(this.stationId, this.role, this.scheduledArr, this.scheduledDep, this.platform, this.legIndex);
}

/// Builds the full station progression. Pass-through stations are only
/// included when [lineStationOrder] supplies them, and never get invented
/// times (§10, §37.3).
List<ProgressStop> stationProgression(Journey j, {List<String> Function(String lineId)? lineStationOrder}) {
  final out = <ProgressStop>[];
  final rides = j.rides;
  for (var li = 0; li < rides.length; li++) {
    final r = rides[li];
    final ridden = r.ridden;
    for (var i = 0; i < ridden.length; i++) {
      final s = ridden[i];
      final isFirst = li == 0 && i == 0;
      final isLast = li == rides.length - 1 && i == ridden.length - 1;
      final isTransfer = !isFirst && !isLast && (i == 0 || i == ridden.length - 1);
      if (li > 0 && i == 0 && out.isNotEmpty && out.last.stationId == s.stationId) {
        // Merge alight/board rows at a transfer station.
        final prev = out.removeLast();
        out.add(ProgressStop(s.stationId, StopRole.transfer, prev.scheduledArr, s.dep, s.platform, li));
        continue;
      }
      out.add(ProgressStop(
        s.stationId,
        isFirst ? StopRole.departure : isLast ? StopRole.destination : isTransfer ? StopRole.transfer : StopRole.stop,
        isFirst ? null : s.arr,
        isLast ? null : s.dep,
        s.platform,
        li,
      ));
      // Insert pass-through stations between this and the next stop.
      if (lineStationOrder != null && i < ridden.length - 1) {
        final order = lineStationOrder(r.trip.segmentAt(r.boardIndex + i).lineId);
        final a = order.indexOf(s.stationId), b = order.indexOf(ridden[i + 1].stationId);
        if (a >= 0 && b >= 0 && (b - a).abs() > 1) {
          final step = b > a ? 1 : -1;
          for (var k = a + step; k != b; k += step) {
            out.add(ProgressStop(order[k], StopRole.pass, null, null, null, li));
          }
        }
      }
    }
  }
  return out;
}

enum ProgressSource {
  passengerGps('あなたのGPS位置', 'Passenger GPS location', DataStatus.live),
  officialLive('公式の列車位置', 'Official live train location', DataStatus.live),
  timetableEstimated('時刻表から推定', 'Timetable-estimated', DataStatus.estimated),
  lastKnown('最後に確認した位置', 'Last known location', DataStatus.outdated),
  gpsUnavailable('GPS利用不可', 'GPS unavailable', DataStatus.unavailable);

  final String ja, en;
  final DataStatus status;
  const ProgressSource(this.ja, this.en, this.status);
}

class GpsFix {
  final LatLng position;
  final double accuracyM;
  final DateTime timeUtc;
  const GpsFix(this.position, this.accuracyM, this.timeUtc);
}

class ProgressState {
  final ProgressSource source;
  final double fraction; // 0..1 of the whole journey
  final double? doneM, totalM;
  final int lastPassedStop; // index into progression, -1 before departure
  final int? nextStop;
  final int? etaSec; // expected arrival (service seconds) at destination
  final int? remainingSec;
  final bool arrived;
  const ProgressState({
    required this.source,
    required this.fraction,
    this.doneM,
    this.totalM,
    required this.lastPassedStop,
    this.nextStop,
    this.etaSec,
    this.remainingSec,
    this.arrived = false,
  });
}

/// Projects GPS fixes onto the planned route (or interpolates the timetable
/// when GPS is unavailable — e.g. in tunnels) to drive the cartoon train.
class ProgressTracker {
  final Journey journey;
  final List<ProgressStop> stops;
  final List<LatLng> _poly = [];
  final List<double> _cum = [];
  final List<double?> _stopDist = [];
  final double maxOffRouteM;
  double _bestDone = 0;
  DateTime? _lastGpsAt;

  /// When GPS last matched the route (for the "last known" indicator).
  DateTime? get lastGpsAt => _lastGpsAt;

  ProgressTracker(this.journey, this.stops, Map<String, LatLng> stationLocations,
      {List<List<LatLng>> Function(RideLeg leg)? shapeFor, this.maxOffRouteM = 350}) {
    // Polyline: GTFS shape between board/alight if given, else straight
    // segments between stop coordinates (approximate, still useful for %).
    for (final r in journey.rides) {
      final shape = shapeFor?.call(r);
      if (shape != null && shape.isNotEmpty) {
        for (final seg in shape) {
          _poly.addAll(seg);
        }
      } else {
        for (final s in r.ridden) {
          final p = stationLocations[s.stationId];
          if (p != null) _poly.add(p);
        }
      }
    }
    var acc = 0.0;
    for (var i = 0; i < _poly.length; i++) {
      if (i > 0) acc += _poly[i - 1].distanceTo(_poly[i]);
      _cum.add(acc);
    }
    for (final s in stops) {
      final p = stationLocations[s.stationId];
      _stopDist.add(p == null || _poly.length < 2 ? null : _project(p).$1);
    }
    // Enforce monotone milestones (projection noise near loops).
    double last = 0;
    for (var i = 0; i < _stopDist.length; i++) {
      final d = _stopDist[i];
      if (d != null) {
        if (d < last) _stopDist[i] = last;
        last = _stopDist[i]!;
      }
    }
  }

  double? get totalM => _cum.isEmpty ? null : _cum.last;

  /// (distance along route, perpendicular offset) for point [p].
  (double, double) _project(LatLng p) {
    var bestAlong = 0.0, bestOff = double.infinity;
    for (var i = 0; i < _poly.length - 1; i++) {
      final a = _poly[i], b = _poly[i + 1];
      // Local equirectangular projection (metres) — fine at segment scale.
      final kx = 111320 * math.cos(a.lat * math.pi / 180), ky = 110540.0;
      final bx = (b.lon - a.lon) * kx, by = (b.lat - a.lat) * ky;
      final px = (p.lon - a.lon) * kx, py = (p.lat - a.lat) * ky;
      final len2 = bx * bx + by * by;
      final t = len2 == 0 ? 0.0 : ((px * bx + py * by) / len2).clamp(0.0, 1.0);
      final dx = px - t * bx, dy = py - t * by;
      final off = math.sqrt(dx * dx + dy * dy);
      if (off < bestOff) {
        bestOff = off;
        bestAlong = _cum[i] + t * math.sqrt(len2);
      }
    }
    return (bestAlong, bestOff);
  }

  /// Service-seconds of the scheduled (plus live delay) time at stop row [i].
  int? _timeAt(int i) {
    final s = stops[i];
    final base = s.scheduledArr ?? s.scheduledDep;
    if (base == null) return null;
    final leg = journey.rides[s.legIndex];
    final delay = leg.liveArrivalDelaySec ?? leg.liveDepartureDelaySec ?? 0;
    return base + delay;
  }

  ProgressState update({required int nowSec, GpsFix? gps, bool officialLive = false}) {
    final total = totalM;
    ProgressSource source;
    double? done;

    if (gps != null && total != null && total > 0 && gps.accuracyM < 500) {
      final (along, off) = _project(gps.position);
      if (off <= maxOffRouteM + gps.accuracyM) {
        // Ignore small backwards jitter, accept genuine progress.
        if (along >= _bestDone - 300) _bestDone = math.max(_bestDone, along);
        done = _bestDone;
        source = ProgressSource.passengerGps;
        _lastGpsAt = gps.timeUtc;
      } else {
        source = ProgressSource.timetableEstimated;
      }
    } else {
      // No usable fix (tunnel, underground, permission off): fall back to the
      // timetable and say so (§37.4).
      source = ProgressSource.timetableEstimated;
    }
    if (officialLive && source != ProgressSource.passengerGps) source = ProgressSource.officialLive;

    // Timetable interpolation between timed stops.
    if (done == null) {
      done = _estimateFromTimetable(nowSec);
      if (done == null) {
        source = ProgressSource.gpsUnavailable;
      } else {
        // Don't move backwards relative to the last GPS-confirmed point.
        done = math.max(done, _bestDone);
      }
    }

    var lastPassed = -1;
    if (done != null) {
      for (var i = 0; i < stops.length; i++) {
        final d = _stopDist[i];
        if (d != null && d <= done + 150) lastPassed = i;
      }
    } else {
      for (var i = 0; i < stops.length; i++) {
        final t = _timeAt(i);
        if (t != null && t <= nowSec) lastPassed = i;
      }
    }
    final arrived = lastPassed == stops.length - 1;
    final eta = _timeAt(stops.length - 1);
    final fraction = total != null && total > 0 && done != null
        ? (done / total).clamp(0.0, 1.0)
        : (stops.length > 1 ? (lastPassed + 1) / stops.length : 0.0);
    int? nextStop;
    for (var i = lastPassed + 1; i < stops.length; i++) {
      if (stops[i].role != StopRole.pass) {
        nextStop = i;
        break;
      }
    }
    return ProgressState(
      source: source,
      fraction: fraction.toDouble(),
      doneM: done,
      totalM: total,
      lastPassedStop: lastPassed,
      nextStop: nextStop,
      etaSec: eta,
      remainingSec: eta == null ? null : math.max(0, eta - nowSec),
      arrived: arrived,
    );
  }

  double? _estimateFromTimetable(int nowSec) {
    int? prevI, nextI;
    for (var i = 0; i < stops.length; i++) {
      final t = _timeAt(i);
      if (t == null || _stopDist[i] == null) continue;
      if (t <= nowSec) {
        prevI = i;
      } else {
        nextI = i;
        break;
      }
    }
    if (prevI == null) return nextI == null ? null : 0;
    if (nextI == null) return _stopDist[prevI];
    final t0 = _timeAt(prevI)!, t1 = _timeAt(nextI)!;
    final d0 = _stopDist[prevI]!, d1 = _stopDist[nextI]!;
    if (t1 <= t0) return d0;
    return d0 + (d1 - d0) * (nowSec - t0) / (t1 - t0);
  }
}

/// Original commemorative stamps (駅スタンプ-inspired, not official) (§37.9).
enum StampKind { station, line, operator, shinkansen, airport, sleeper, prefecture, journey }

class Stamp {
  final StampKind kind;
  final String key; // station id, line id, prefecture code …
  final String label;
  final DateTime firstCollected;
  const Stamp(this.kind, this.key, this.label, this.firstCollected);
}

class TravelStats {
  final int journeys;
  final double distanceM; // only journeys with known distance
  final int seconds;
  final int spendYen; // manual or estimated
  final int stations, lines, prefectures;
  const TravelStats(this.journeys, this.distanceM, this.seconds, this.spendYen, this.stations, this.lines,
      this.prefectures);
}

class StampBook {
  final List<Stamp> stamps;
  final TravelStats stats;
  StampBook(this.stamps, this.stats);

  factory StampBook.from(Iterable<PersonalTicket> tickets, Map<String, Station> stationsById,
      {int? Function(PersonalTicket)? estimatedFare}) {
    final seen = <String, Stamp>{};
    void add(StampKind k, String key, String label, DateTime t) {
      final id = '${k.name}:$key';
      final cur = seen[id];
      if (cur == null || t.isBefore(cur.firstCollected)) seen[id] = Stamp(k, key, label, t);
    }

    var n = 0, secs = 0, spend = 0;
    var dist = 0.0;
    final stations = <String>{}, lines = <String>{}, prefs = <int>{};
    for (final t in tickets.where((t) => t.state == TicketState.completed)) {
      final when = t.completedAt ?? t.createdAt;
      n++;
      secs += t.journey.duration;
      dist += t.journey.distanceM ?? 0;
      spend += t.actualFareYen ?? estimatedFare?.call(t) ?? 0;
      add(StampKind.journey, t.reference, t.reference, when);
      for (final r in t.journey.rides) {
        for (final s in r.ridden) {
          stations.add(s.stationId);
          final st = stationsById[s.stationId];
          add(StampKind.station, s.stationId, st?.name.kanji ?? s.stationId, when);
          if (st?.prefecture != null) {
            prefs.add(st!.prefecture!);
            add(StampKind.prefecture, '${st.prefecture}', prefectureNamesJa[st.prefecture!], when);
          }
        }
        for (final seg in r.trip.segments) {
          lines.add(seg.lineId);
          add(StampKind.line, seg.lineId, seg.lineId, when);
          add(StampKind.operator, seg.operatorId, seg.operatorId, when);
        }
        if (r.trip.tags.contains(TrainCategory.shinkansen)) add(StampKind.shinkansen, r.trip.shortName, r.trip.shortName, when);
        if (r.trip.tags.contains(TrainCategory.airport)) add(StampKind.airport, r.trip.shortName, r.trip.shortName, when);
        if (r.trip.tags.contains(TrainCategory.sleeper)) add(StampKind.sleeper, r.trip.shortName, r.trip.shortName, when);
      }
    }
    final list = seen.values.toList()..sort((a, b) => a.firstCollected.compareTo(b.firstCollected));
    return StampBook(list, TravelStats(n, dist, secs, spend, stations.length, lines.length, prefs.length));
  }
}
