/// Live overlay, transfer monitoring and automatic rerouting (§13, §14).
library;

import '../model/status.dart';
import '../model/timetable.dart';
import '../time/jst.dart';
import 'journey.dart';
import 'planner.dart';
import 'raptor.dart';

class TripLive {
  final int? delaySec; // whole-trip delay
  final Map<String, int> stopDelaySec; // stationId → delay at that stop
  final bool cancelled;
  final Set<String> skippedStations;
  final Map<String, String> platformChanges; // stationId → new platform
  final DateTime? updatedAt;
  const TripLive({
    this.delaySec,
    this.stopDelaySec = const {},
    this.cancelled = false,
    this.skippedStations = const {},
    this.platformChanges = const {},
    this.updatedAt,
  });

  int? delayAt(String stationId) => stopDelaySec[stationId] ?? delaySec;
}

enum LineCondition {
  normal('平常運転', 'Normal service'),
  delayed('遅延', 'Delays'),
  suspended('運転見合わせ', 'Suspended'),
  partial('一部運休', 'Partial service'),
  reduced('本数削減', 'Reduced service'),
  unknown('情報なし', 'No information');

  final String ja, en;
  const LineCondition(this.ja, this.en);

  DataStatus get status => switch (this) {
        LineCondition.normal => DataStatus.live,
        LineCondition.delayed => DataStatus.delayed,
        LineCondition.suspended => DataStatus.suspended,
        LineCondition.partial => DataStatus.cancelled,
        LineCondition.reduced => DataStatus.delayed,
        LineCondition.unknown => DataStatus.unavailable,
      };
}

enum DisruptionCause {
  accident('人身事故・事故', 'Accident'),
  signal('信号故障', 'Signal failure'),
  power('停電・架線', 'Electrical failure'),
  equipment('車両・設備故障', 'Equipment problem'),
  snow('雪', 'Snow'),
  typhoon('台風・強風', 'Typhoon / strong wind'),
  rain('大雨', 'Heavy rain'),
  earthquake('地震', 'Earthquake'),
  maintenance('工事', 'Maintenance'),
  other('その他', 'Other');

  final String ja, en;
  const DisruptionCause(this.ja, this.en);

  /// Keyword classification of an operator's original Japanese text.
  static DisruptionCause classify(String ja) {
    if (ja.contains('人身') || ja.contains('事故') || ja.contains('衝突')) return accident;
    if (ja.contains('信号')) return signal;
    if (ja.contains('停電') || ja.contains('架線') || ja.contains('電力')) return power;
    if (ja.contains('車両') || ja.contains('故障') || ja.contains('点検')) return equipment;
    if (ja.contains('雪') || ja.contains('除雪') || ja.contains('吹雪')) return snow;
    if (ja.contains('台風') || ja.contains('強風') || ja.contains('風')) return typhoon;
    if (ja.contains('大雨') || ja.contains('雨量')) return rain;
    if (ja.contains('地震')) return earthquake;
    if (ja.contains('工事') || ja.contains('保守')) return maintenance;
    return other;
  }
}

/// A line-level status announcement. Original Japanese text is always kept (§13).
class LineStatus {
  final String lineId;
  final String operatorId;
  final LineCondition condition;
  final String textJa;
  final String? textEn;
  final DisruptionCause? cause;
  final List<String> affectedStations;
  final Provenance source;
  final DateTime? validUntil;

  const LineStatus({
    required this.lineId,
    required this.operatorId,
    required this.condition,
    required this.textJa,
    this.textEn,
    this.cause,
    this.affectedStations = const [],
    required this.source,
    this.validUntil,
  });

  /// Status shown to the user, downgraded when the information has expired.
  DataStatus effectiveStatus(DateTime nowUtc) {
    if (validUntil != null && nowUtc.isAfter(validUntil!)) return DataStatus.outdated;
    if (source.fetchedAt != null && nowUtc.difference(source.fetchedAt!).inMinutes > 15) {
      return DataStatus.outdated;
    }
    return condition.status;
  }
}

class LiveSnapshot {
  /// Keyed by *original* GTFS/ODPT trip id (segment ids of merged trips).
  final Map<String, TripLive> trips;
  final Map<String, LineStatus> lines;
  final DateTime fetchedAt;
  const LiveSnapshot({this.trips = const {}, this.lines = const {}, required this.fetchedAt});
  static final empty = LiveSnapshot(fetchedAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true));

  bool get hasAny => trips.isNotEmpty || lines.isNotEmpty;

  TripLive? forTrip(TimetableTrip t) {
    for (final seg in t.segments) {
      final id = seg.originalTripId;
      final l = trips[id] ?? trips[id.contains('::') ? id.split('::').last : id];
      if (l != null) return l;
    }
    return null;
  }

  /// Applies delays/cancellations to every ride leg. Never assumes "on time"
  /// when there is no data: such legs stay SCHEDULED (§23).
  Journey apply(Journey j) {
    final legs = <Leg>[
      for (final l in j.legs)
        if (l is RideLeg) _applyLeg(l) else l
    ];
    return j.copyWith(legs: legs);
  }

  RideLeg _applyLeg(RideLeg l) {
    final live = forTrip(l.trip);
    if (live == null) return l;
    return l.withLive(
      depDelay: live.delayAt(l.fromStation),
      arrDelay: live.delayAt(l.toStation),
      cancelled: live.cancelled ||
          live.skippedStations.contains(l.fromStation) ||
          live.skippedStations.contains(l.toStation),
    );
  }
}

enum RerouteKind {
  waitNextTrain('次の列車を待つ', 'Wait for the next train'),
  changeLine('別の路線に乗換', 'Change railway lines'),
  changeOperator('別の会社線を利用', 'Change railway operators'),
  viaOtherStation('別の駅を経由', 'Travel via an alternative station'),
  nextConnection('次の接続', 'Next available connection');

  final String ja, en;
  const RerouteKind(this.ja, this.en);
}

class RerouteOption {
  final RerouteKind kind;
  final Journey journey; // full journey: kept legs + new legs
  const RerouteOption(this.kind, this.journey);
}

class RerouteResult {
  final Journey original;
  final Journey live;
  final List<Connection> brokenConnections;
  final List<RerouteOption> options;
  final bool reachableTonight;
  const RerouteResult(this.original, this.live, this.brokenConnections, this.options, this.reachableTonight);
}

/// Monitors a planned journey against live data and proposes alternatives.
class TransferMonitor {
  final JourneyPlanner planner;
  final int comfortableSec, riskSec;
  TransferMonitor(this.planner, {this.comfortableSec = 300, this.riskSec = 60});

  List<(Connection, ConnectionRating)> rate(Journey j, RaptorNetwork net) => [
        for (final c in j.connections(net.minTransferById))
          (c, c.rate(comfortableSec: comfortableSec, riskSec: riskSec))
      ];

  RerouteResult evaluate(Journey original, LiveSnapshot live) {
    final net = planner.network(original.serviceDate);
    final j = live.apply(original);
    final rated = rate(j, net);
    final broken = [
      for (final (c, r) in rated)
        if (r == ConnectionRating.impossible) c
    ];
    final firstCancelled = j.rides.indexWhere((r) => r.cancelled);
    if (broken.isEmpty && firstCancelled < 0) {
      return RerouteResult(original, j, const [], const [], true);
    }

    // Replan from the last point we can still reach as planned.
    late String fromStation;
    late int fromTime;
    final keep = <Leg>[];
    if (broken.isNotEmpty) {
      final c = broken.first;
      for (final l in j.legs) {
        keep.add(l);
        if (identical(l, c.from)) break;
      }
      fromStation = c.stationId;
      fromTime = c.from.expectedArrival;
    } else {
      final cancelledLeg = j.rides[firstCancelled];
      for (final l in j.legs) {
        if (identical(l, cancelledLeg)) break;
        keep.add(l);
      }
      fromStation = cancelledLeg.fromStation;
      fromTime = keep.isEmpty ? cancelledLeg.departure : keep.last.arrival;
    }
    final readyAt = keep.isEmpty ? fromTime : fromTime + (net.minTransferById[fromStation] ?? net.defaultMinTransfer);

    final res = planner.search(SearchRequest(
      origins: [fromStation],
      destinations: [original.destinationId],
      date: original.serviceDate,
      timeSec: readyAt,
      alternatives: 4,
    ));

    final originalOps = {for (final r in original.rides) r.trip.operatorId};
    final originalLines = {for (final r in original.rides) r.trip.lineId};
    final originalStations = {for (final r in original.rides) ...r.ridden.map((s) => s.stationId)};
    final options = <RerouteOption>[];
    for (final alt in res.journeys) {
      final altLive = live.apply(alt);
      if (altLive.rides.any((r) => r.cancelled)) continue;
      final full = Journey(original.serviceDate, [...keep, ...altLive.legs],
          minTransferDefault: original.minTransferDefault);
      final ops = {for (final r in alt.rides) r.trip.operatorId};
      final lines = {for (final r in alt.rides) r.trip.lineId};
      final stations = {for (final r in alt.rides) ...r.ridden.map((s) => s.stationId)};
      RerouteKind kind;
      if (lines.difference(originalLines).isEmpty && alt.rides.length <= original.rides.length) {
        kind = RerouteKind.waitNextTrain;
      } else if (ops.difference(originalOps).isNotEmpty) {
        kind = RerouteKind.changeOperator;
      } else if (stations.difference(originalStations).length > 1) {
        kind = RerouteKind.viaOtherStation;
      } else if (lines.difference(originalLines).isNotEmpty) {
        kind = RerouteKind.changeLine;
      } else {
        kind = RerouteKind.nextConnection;
      }
      options.add(RerouteOption(kind, full));
    }
    final tonight = options.any((o) => o.journey.arrival <= planner.nightCutoff);
    return RerouteResult(original, j, broken, options, tonight);
  }
}

/// Picks the platform to show: live change if reported, else scheduled.
Sourced<String> platformFor(RideLeg leg, String stationId, TripLive? live, Provenance? liveSrc) {
  final changed = live?.platformChanges[stationId];
  if (changed != null) return Sourced(changed, DataStatus.live, liveSrc);
  final i = leg.trip.stops.indexWhere((s) => s.stationId == stationId);
  final p = i >= 0 ? leg.trip.stops[i].platform : null;
  return p == null ? const Sourced.unavailable() : Sourced(p, DataStatus.scheduled);
}

/// Convenience: JST "now" in service seconds for a given service date.
int serviceSecondsNow(JstDate serviceDate, [DateTime? instant]) {
  final now = nowJst(instant);
  final today = JstDate.fromDateTime(now);
  final secs = now.hour * 3600 + now.minute * 60 + now.second;
  return secs + serviceDate.daysUntil(today) * 86400;
}
