/// Journey result types shared by router, comparison, tickets and monitoring.
library;

import '../model/category.dart';
import '../model/status.dart';
import '../model/timetable.dart';
import '../time/jst.dart';
import '../time/service_time.dart';

sealed class Leg {
  String get fromStation;
  String get toStation;
  int get departure; // service seconds relative to Journey.serviceDate
  int get arrival;
}

class RideLeg extends Leg {
  final TimetableTrip trip;
  final int boardIndex; // index in trip.stops
  final int alightIndex;
  /// Live overlay values (null = no live info).
  final int? liveDepartureDelaySec;
  final int? liveArrivalDelaySec;
  final bool cancelled;

  RideLeg(this.trip, this.boardIndex, this.alightIndex,
      {this.liveDepartureDelaySec, this.liveArrivalDelaySec, this.cancelled = false});

  @override
  String get fromStation => trip.stops[boardIndex].stationId;
  @override
  String get toStation => trip.stops[alightIndex].stationId;
  @override
  int get departure => trip.stops[boardIndex].dep;
  @override
  int get arrival => trip.stops[alightIndex].arr;

  int get expectedDeparture => departure + (liveDepartureDelaySec ?? 0);
  int get expectedArrival => arrival + (liveArrivalDelaySec ?? liveDepartureDelaySec ?? 0);

  List<TripStop> get ridden => trip.stops.sublist(boardIndex, alightIndex + 1);
  String? get departurePlatform => trip.stops[boardIndex].platform;
  String? get arrivalPlatform => trip.stops[alightIndex].platform;

  /// Distance from shape_dist_traveled, if the feed supplies it.
  double? get distanceM {
    final a = trip.stops[boardIndex].distM, b = trip.stops[alightIndex].distM;
    return (a != null && b != null) ? (b - a).abs() : null;
  }

  DataStatus get status {
    if (cancelled) return DataStatus.cancelled;
    final d = liveArrivalDelaySec ?? liveDepartureDelaySec;
    if (d == null) return DataStatus.scheduled;
    return d >= 60 ? DataStatus.delayed : DataStatus.live;
  }

  RideLeg withLive({int? depDelay, int? arrDelay, bool? cancelled}) => RideLeg(
      trip, boardIndex, alightIndex,
      liveDepartureDelaySec: depDelay ?? liveDepartureDelaySec,
      liveArrivalDelaySec: arrDelay ?? liveArrivalDelaySec,
      cancelled: cancelled ?? this.cancelled);
}

class WalkLeg extends Leg {
  @override
  final String fromStation;
  @override
  final String toStation;
  @override
  final int departure;
  final int seconds;
  WalkLeg(this.fromStation, this.toStation, this.departure, this.seconds);
  @override
  int get arrival => departure + seconds;
}

enum ConnectionRating {
  comfortable('余裕あり', 'Comfortable'),
  tight('乗換注意', 'Tight'),
  atRisk('乗換危険', 'At risk'),
  impossible('乗換不可', 'No longer possible');

  final String ja, en;
  const ConnectionRating(this.ja, this.en);
}

class Connection {
  final String stationId;
  final RideLeg from;
  final RideLeg to;
  final int walkSec; // between stations, 0 if same station
  final int requiredSec; // min transfer time used
  Connection(this.stationId, this.from, this.to, this.walkSec, this.requiredSec);

  int get scheduledSlack => to.departure - from.arrival - walkSec - requiredSec;
  int get expectedSlack => to.expectedDeparture - from.expectedArrival - walkSec - requiredSec;
  int get availableSec => to.expectedDeparture - from.expectedArrival;

  ConnectionRating rate({int comfortableSec = 300, int riskSec = 60}) {
    final s = expectedSlack;
    if (to.cancelled || from.cancelled || s < 0) return ConnectionRating.impossible;
    if (s < riskSec) return ConnectionRating.atRisk;
    if (s < comfortableSec) return ConnectionRating.tight;
    return ConnectionRating.comfortable;
  }
}

enum JourneyWarning {
  tightConnection('乗換時間が短い', 'A connection is particularly tight'),
  afterMidnight('到着が深夜0時以降', 'Arrives after midnight'),
  delayRisk('遅延で最終接続を逃すおそれ', 'A delay could cause the final connection to be missed'),
  incompleteCoverage('時刻表データが不完全', 'Timetable coverage is incomplete — cannot be fully confirmed'),
  unreachableTonight('本日中に到着できません', 'Destination cannot be reached tonight');

  final String ja, en;
  const JourneyWarning(this.ja, this.en);
}

class Journey {
  final JstDate serviceDate;
  final List<Leg> legs;
  final List<JourneyWarning> warnings;
  final int minTransferDefault;

  Journey(this.serviceDate, this.legs, {this.warnings = const [], this.minTransferDefault = 120});

  int get departure => legs.first.departure;
  int get arrival => legs.last.arrival;
  int get duration => arrival - departure;
  List<RideLeg> get rides => legs.whereType<RideLeg>().toList();
  int get transfers => rides.length - 1 < 0 ? 0 : rides.length - 1;
  int get walkSeconds => legs.whereType<WalkLeg>().fold(0, (a, w) => a + w.seconds);
  bool get isDirect => rides.length == 1;
  bool get usesShinkansen => rides.any((r) => r.trip.tags.contains(TrainCategory.shinkansen));
  bool get usesSurchargeService => rides.any((r) =>
      r.trip.tags.contains(TrainCategory.limitedExpress) || r.trip.tags.contains(TrainCategory.shinkansen));
  String get originId => legs.first.fromStation;
  String get destinationId => legs.last.toStation;

  int get expectedArrival {
    final l = legs.last;
    return l is RideLeg ? l.expectedArrival : l.arrival;
  }

  double? get distanceM {
    var t = 0.0;
    for (final r in rides) {
      final d = r.distanceM;
      if (d == null) return null;
      t += d;
    }
    return t;
  }

  List<Connection> connections(Map<String, int> minTransfer) {
    final out = <Connection>[];
    RideLeg? prev;
    var walk = 0;
    for (final l in legs) {
      if (l is WalkLeg) {
        walk += l.seconds;
      } else if (l is RideLeg) {
        if (prev != null) {
          final st = prev.toStation;
          out.add(Connection(st, prev, l, walk,
              walk > 0 ? 0 : (minTransfer[st] ?? minTransferDefault)));
        }
        prev = l;
        walk = 0;
      }
    }
    return out;
  }

  /// Stable identity used to de-duplicate alternatives and to key tickets.
  String get signature => rides
      .map((r) => '${r.trip.id}@${r.boardIndex}-${r.alightIndex}')
      .join('|');

  String summary() =>
      '${ServiceTime.hhmm(departure)}→${ServiceTime.hhmm(arrival)} '
      '(${ServiceTime.duration(duration)}, $transfers transfers)';

  Journey copyWith({List<Leg>? legs, List<JourneyWarning>? warnings}) => Journey(
      serviceDate, legs ?? this.legs,
      warnings: warnings ?? this.warnings, minTransferDefault: minTransferDefault);
}

/// Sorting / comparison criteria (§7).
enum JourneySort {
  fastest('所要時間順', 'Fastest'),
  earliestArrival('到着順', 'Earliest arrival'),
  latestDeparture('出発が遅い順', 'Latest departure'),
  cheapest('運賃順', 'Cheapest'),
  fewestTransfers('乗換回数順', 'Fewest transfers'),
  leastWalking('徒歩が少ない順', 'Least walking'),
  longestTransfer('乗換に余裕', 'Longest transfer time');

  final String ja, en;
  const JourneySort(this.ja, this.en);
}

/// Sorts journeys. [fareOf] returns null when the fare is unavailable; those
/// sort last for [JourneySort.cheapest] rather than being treated as ¥0.
List<Journey> sortJourneys(List<Journey> js, JourneySort by,
    {int? Function(Journey)? fareOf, Map<String, int> minTransfer = const {}}) {
  int minSlack(Journey j) {
    final c = j.connections(minTransfer);
    if (c.isEmpty) return 1 << 30;
    return c.map((x) => x.availableSec).reduce((a, b) => a < b ? a : b);
  }

  final list = List.of(js);
  int cmp(Journey a, Journey b) {
    switch (by) {
      case JourneySort.fastest:
        return a.duration.compareTo(b.duration);
      case JourneySort.earliestArrival:
        return a.expectedArrival.compareTo(b.expectedArrival);
      case JourneySort.latestDeparture:
        return b.departure.compareTo(a.departure);
      case JourneySort.cheapest:
        final fa = fareOf?.call(a), fb = fareOf?.call(b);
        if (fa == null && fb == null) return 0;
        if (fa == null) return 1;
        if (fb == null) return -1;
        return fa.compareTo(fb);
      case JourneySort.fewestTransfers:
        return a.transfers.compareTo(b.transfers);
      case JourneySort.leastWalking:
        return a.walkSeconds.compareTo(b.walkSeconds);
      case JourneySort.longestTransfer:
        return minSlack(b).compareTo(minSlack(a));
    }
  }

  list.sort((a, b) {
    final c = cmp(a, b);
    return c != 0 ? c : a.expectedArrival.compareTo(b.expectedArrival);
  });
  return list;
}

/// Picks the fastest, cheapest and simplest journeys for highlighting (§7).
class JourneyHighlights {
  final Journey? fastest, cheapest, simplest;
  JourneyHighlights(List<Journey> js, {int? Function(Journey)? fareOf})
      : fastest = js.isEmpty ? null : sortJourneys(js, JourneySort.fastest).first,
        cheapest = (js.isEmpty || fareOf == null || js.every((j) => fareOf(j) == null))
            ? null
            : sortJourneys(js, JourneySort.cheapest, fareOf: fareOf).first,
        simplest = js.isEmpty
            ? null
            : (List.of(js)
                  ..sort((a, b) {
                    final c = a.transfers.compareTo(b.transfers);
                    return c != 0 ? c : a.walkSeconds.compareTo(b.walkSeconds);
                  }))
                .first;
}
