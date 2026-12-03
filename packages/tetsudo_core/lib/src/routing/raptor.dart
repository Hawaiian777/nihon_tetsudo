/// RAPTOR (Round-bAsed Public Transit Optimized Router; Delling et al. 2012)
/// over the normalised [Timetable], fully on-device (§30).
///
/// * One round per train ridden, so round k ⇒ k-1 transfers; this yields the
///   Pareto set {arrival time × transfers} directly.
/// * Through-running trains were merged at import, so staying on board never
///   counts as a transfer.
/// * Service days crossing midnight: trips from the previous service day are
///   shifted by −24h and next-day trips by +24h, so a query at 23:50 sees the
///   24:20 train of the same service day and the 05:30 first train of the next.
library;

import '../model/category.dart';
import '../model/timetable.dart';
import '../time/jst.dart';
import '../time/service_time.dart';
import 'journey.dart';

class RouterOptions {
  final int maxTransfers;
  final int defaultMinTransferSec;
  /// User override (e.g. "I need 5 minutes everywhere"); max with station value.
  final int? userMinTransferSec;
  /// Extra transfer time for big stations (≥ [bigStationLines] lines).
  final int bigStationExtraSec;
  final int bigStationLines;
  final int maxWalkSec;
  final ServiceFilter filter;
  /// Extra per-trip predicate (e.g. "local trains only", operator restrictions).
  final bool Function(TimetableTrip)? tripPredicate;
  /// Stop searching this many seconds after departure.
  final int horizonSec;

  const RouterOptions({
    this.maxTransfers = 5,
    this.defaultMinTransferSec = 120,
    this.userMinTransferSec,
    this.bigStationExtraSec = 0,
    this.bigStationLines = 6,
    this.maxWalkSec = 15 * 60,
    this.filter = ServiceFilter.none,
    this.tripPredicate,
    this.horizonSec = 30 * 3600,
  });

  RouterOptions copyWith({int? maxTransfers, ServiceFilter? filter,
          bool Function(TimetableTrip)? tripPredicate, int? horizonSec}) =>
      RouterOptions(
        maxTransfers: maxTransfers ?? this.maxTransfers,
        defaultMinTransferSec: defaultMinTransferSec,
        userMinTransferSec: userMinTransferSec,
        bigStationExtraSec: bigStationExtraSec,
        bigStationLines: bigStationLines,
        maxWalkSec: maxWalkSec,
        filter: filter ?? this.filter,
        tripPredicate: tripPredicate ?? this.tripPredicate,
        horizonSec: horizonSec ?? this.horizonSec,
      );
}

/// A trip instance on a specific service date with its time shift.
class _TripRun {
  final TimetableTrip trip;
  final int shift; // seconds added to every stop time (−86400, 0, +86400)
  _TripRun(this.trip, this.shift);
  int dep(int i) => trip.stops[i].dep + shift;
  int arr(int i) => trip.stops[i].arr + shift;
}

class _Pattern {
  final List<int> stops; // station indices
  final List<bool> board, alight;
  final List<_TripRun> runs = []; // sorted, FIFO at every stop
  _Pattern(this.stops, this.board, this.alight);

  /// Earliest run with dep at [pos] ≥ [t] (binary search; runs are FIFO).
  int earliest(int pos, int t) {
    var lo = 0, hi = runs.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (runs[mid].dep(pos) < t) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo < runs.length ? lo : -1;
  }
}

sealed class _Label {
  int get time;
}

class _Origin extends _Label {
  @override
  final int time;
  final int stop;
  _Origin(this.stop, this.time);
}

class _Ride extends _Label {
  final _TripRun run;
  final int boardPos, alightPos; // positions in trip.stops
  final _Label prev;
  @override
  final int time;
  _Ride(this.run, this.boardPos, this.alightPos, this.prev, this.time);
}

class _Walk extends _Label {
  final int from, to, secs;
  final _Label prev;
  @override
  final int time;
  _Walk(this.from, this.to, this.secs, this.prev, this.time);
}

/// Pre-built per-date routing structure. Build once per (date, filter) and
/// reuse for many queries.
class RaptorNetwork {
  final JstDate date;
  final List<String> stationIds;
  final Map<String, int> index;
  final List<_Pattern> _patterns;
  final List<List<(int, int)>> _stopPatterns; // station → (pattern, pos)
  final List<List<(int, int)>> _foot; // station → (to, secs)
  final List<int> _minTransfer;
  final Map<String, int> minTransferById;
  final int defaultMinTransfer;

  RaptorNetwork._(this.date, this.stationIds, this.index, this._patterns,
      this._stopPatterns, this._foot, this._minTransfer, this.minTransferById,
      this.defaultMinTransfer);

  int get patternCount => _patterns.length;
  int get runCount => _patterns.fold(0, (a, p) => a + p.runs.length);

  factory RaptorNetwork.build(Timetable tt, JstDate date, RouterOptions opt,
      {Map<String, int> stationLineCount = const {}}) {
    final ids = <String>[];
    final index = <String, int>{};
    int idx(String s) => index.putIfAbsent(s, () {
          ids.add(s);
          return ids.length - 1;
        });

    bool allowed(TimetableTrip t) =>
        opt.filter.allows(tags: t.tags, named: t.named, operatorId: t.operatorId) &&
        (opt.tripPredicate?.call(t) ?? true);

    final runs = <_TripRun>[];
    final prev = date.addDays(-1), next = date.addDays(1);
    for (final t in tt.trips) {
      if (!allowed(t)) continue;
      if (tt.calendar.isActive(t.serviceId, date)) runs.add(_TripRun(t, 0));
      // Previous-day trips still running after midnight.
      if (t.stops.last.arr >= ServiceTime.day && tt.calendar.isActive(t.serviceId, prev)) {
        runs.add(_TripRun(t, -ServiceTime.day));
      }
      if (tt.calendar.isActive(t.serviceId, next)) {
        runs.add(_TripRun(t, ServiceTime.day));
      }
    }

    // Group runs into patterns by stop sequence + boarding flags.
    final byKey = <String, List<_TripRun>>{};
    for (final r in runs) {
      final k = r.trip.stops
          .map((s) => '${s.stationId}${s.canBoard ? '' : '!b'}${s.canAlight ? '' : '!a'}')
          .join('\u0001');
      byKey.putIfAbsent(k, () => []).add(r);
    }
    final patterns = <_Pattern>[];
    for (final group in byKey.values) {
      group.sort((a, b) => a.dep(0).compareTo(b.dep(0)));
      // Split into FIFO (non-overtaking) sub-patterns.
      final subs = <List<_TripRun>>[];
      for (final r in group) {
        List<_TripRun>? target;
        for (final s in subs) {
          final last = s.last;
          var ok = true;
          for (var i = 0; i < r.trip.stops.length; i++) {
            if (r.dep(i) < last.dep(i) || r.arr(i) < last.arr(i)) {
              ok = false;
              break;
            }
          }
          if (ok) {
            target = s;
            break;
          }
        }
        if (target == null) {
          subs.add([r]);
        } else {
          target.add(r);
        }
      }
      final st = group.first.trip.stops;
      for (final s in subs) {
        final p = _Pattern(
          [for (final x in st) idx(x.stationId)],
          [for (final x in st) x.canBoard],
          [for (final x in st) x.canAlight],
        );
        p.runs.addAll(s);
        patterns.add(p);
      }
    }

    // Footpaths can introduce stations that no active trip serves.
    for (final f in tt.footpaths) {
      idx(f.from);
      idx(f.to);
    }
    final stopPatterns = List.generate(ids.length, (_) => <(int, int)>[]);
    for (var pi = 0; pi < patterns.length; pi++) {
      final p = patterns[pi];
      for (var pos = 0; pos < p.stops.length; pos++) {
        stopPatterns[p.stops[pos]].add((pi, pos));
      }
    }
    final foot = List.generate(ids.length, (_) => <(int, int)>[]);
    for (final f in tt.footpaths) {
      if (f.seconds > opt.maxWalkSec) continue;
      foot[index[f.from]!].add((index[f.to]!, f.seconds));
    }
    final mt = List<int>.generate(ids.length, (i) {
      var m = tt.minTransferSec[ids[i]] ?? opt.defaultMinTransferSec;
      if ((stationLineCount[ids[i]] ?? 0) >= opt.bigStationLines) m += opt.bigStationExtraSec;
      if (opt.userMinTransferSec != null && opt.userMinTransferSec! > m) m = opt.userMinTransferSec!;
      return m;
    });
    return RaptorNetwork._(date, ids, index, patterns, stopPatterns, foot, mt,
        {for (var i = 0; i < ids.length; i++) ids[i]: mt[i]}, opt.defaultMinTransferSec);
  }

  /// All boardable departure times (ascending, unique) from [stations] in [from, to].
  List<int> departuresFrom(Iterable<String> stations, int from, int to) {
    final out = <int>{};
    for (final s in stations) {
      final si = index[s];
      if (si == null) continue;
      for (final (pi, pos) in _stopPatterns[si]) {
        final p = _patterns[pi];
        if (!p.board[pos] || pos == p.stops.length - 1) continue;
        for (final r in p.runs) {
          final d = r.dep(pos);
          if (d >= from && d <= to) out.add(d);
        }
      }
    }
    return out.toList()..sort();
  }

  /// Earliest-arrival Pareto search. Returns at most one journey per number
  /// of transfers, each strictly faster than all journeys with fewer transfers.
  List<Journey> route({
    required List<String> origins,
    required List<String> destinations,
    required int departAt,
    int maxTransfers = 5,
    int horizonSec = 30 * 3600,
    int? arriveBy,
  }) {
    final n = stationIds.length;
    const inf = 1 << 40;
    final orig = [for (final o in origins) if (index[o] != null) index[o]!];
    final dest = {for (final d in destinations) if (index[d] != null) index[d]!};
    if (orig.isEmpty || dest.isEmpty) return const [];
    final limit = arriveBy ?? (departAt + horizonSec);

    final rounds = maxTransfers + 1;
    final labels = <List<_Label?>>[List<_Label?>.filled(n, null)];
    final best = List<int>.filled(n, inf);
    var bestTarget = inf;
    var marked = <int>{};
    for (final o in orig) {
      final l = _Origin(o, departAt);
      labels[0][o] = l;
      best[o] = departAt;
      marked.add(o);
    }
    // Footpaths from origins (walk to a nearby station first).
    for (final o in orig) {
      for (final (to, secs) in _foot[o]) {
        final t = departAt + secs;
        if (t < best[to]) {
          labels[0][to] = _Walk(o, to, secs, labels[0][o]!, t);
          best[to] = t;
          marked.add(to);
        }
      }
    }

    for (var k = 1; k <= rounds && marked.isNotEmpty; k++) {
      final prevL = labels[k - 1];
      final cur = List<_Label?>.of(prevL);
      labels.add(cur);

      final queue = <int, int>{};
      for (final s in marked) {
        for (final (pi, pos) in _stopPatterns[s]) {
          final q = queue[pi];
          if (q == null || pos < q) queue[pi] = pos;
        }
      }
      final improved = <int>{};

      for (final e in queue.entries) {
        final p = _patterns[e.key];
        int runIdx = -1;
        int boardPos = -1;
        _Label? boardLabel;
        for (var pos = e.value; pos < p.stops.length; pos++) {
          final s = p.stops[pos];
          if (runIdx >= 0 && p.alight[pos]) {
            final arr = p.runs[runIdx].arr(pos);
            final bound = best[s] < bestTarget ? best[s] : bestTarget;
            if (arr < bound && arr <= limit) {
              cur[s] = _Ride(p.runs[runIdx], boardPos, pos, boardLabel!, arr);
              best[s] = arr;
              improved.add(s);
              if (dest.contains(s) && arr < bestTarget) bestTarget = arr;
            }
          }
          final pl = prevL[s];
          if (pl != null && p.board[pos] && pos < p.stops.length - 1) {
            final ready = pl.time + (pl is _Ride ? _minTransfer[s] : 0);
            if (runIdx < 0 || ready <= p.runs[runIdx].dep(pos)) {
              final r = p.earliest(pos, ready);
              if (r >= 0 && (runIdx < 0 || r < runIdx || runIdx == r)) {
                if (runIdx != r) {
                  runIdx = r;
                  boardPos = pos;
                  boardLabel = pl;
                }
              }
            }
          }
        }
      }

      // Footpaths from stations improved by a ride this round.
      final walkMarked = <int>{};
      for (final s in improved) {
        final from = cur[s]!;
        for (final (to, secs) in _foot[s]) {
          final t = from.time + secs;
          if (t < best[to] && t <= limit) {
            cur[to] = _Walk(s, to, secs, from, t);
            best[to] = t;
            walkMarked.add(to);
            if (dest.contains(to) && t < bestTarget) bestTarget = t;
          }
        }
      }
      marked = {...improved, ...walkMarked};
    }

    // Extract Pareto journeys: for each round, best destination label.
    final out = <Journey>[];
    var bestSoFar = inf;
    for (var k = 1; k < labels.length; k++) {
      _Label? bestL;
      for (final d in dest) {
        final l = labels[k][d];
        if (l == null || l is _Origin) continue;
        if (bestL == null || l.time < bestL.time) bestL = l;
      }
      if (bestL == null || bestL.time >= bestSoFar) continue;
      // Labels inherited from earlier rounds have equal time and were skipped above.
      bestSoFar = bestL.time;
      out.add(_reconstruct(bestL));
    }
    return out;
  }

  Journey _reconstruct(_Label l) {
    final legs = <Leg>[];
    var cur = l;
    while (true) {
      switch (cur) {
        case _Origin():
          return Journey(date, legs.reversed.toList(), minTransferDefault: defaultMinTransfer);
        case _Ride(:final run, :final boardPos, :final alightPos, :final prev):
          legs.add(_shiftedRide(run, boardPos, alightPos));
          cur = prev;
        case _Walk(:final from, :final to, :final secs, :final prev):
          legs.add(WalkLeg(stationIds[from], stationIds[to], prev.time, secs));
          cur = prev;
      }
    }
  }

  /// Ride legs carry the trip with times already shifted into this date's frame.
  RideLeg _shiftedRide(_TripRun run, int b, int a) {
    if (run.shift == 0) return RideLeg(run.trip, b, a);
    final t = run.trip;
    return RideLeg(
      TimetableTrip(
        id: t.id, serviceId: t.serviceId, headsign: t.headsign, shortName: t.shortName,
        trainNumber: t.trainNumber, category: t.category, tags: t.tags, named: t.named,
        stops: [for (final s in t.stops) s.copyWith(arr: s.arr + run.shift, dep: s.dep + run.shift)],
        segments: t.segments, shapeId: t.shapeId,
      ),
      b,
      a,
    );
  }

  /// Station departure board: every run boarding at [stationId] in [from, to].
  List<RideLeg> departuresAt(String stationId, int from, int to) {
    final si = index[stationId];
    if (si == null) return const [];
    final out = <RideLeg>[];
    for (final (pi, pos) in _stopPatterns[si]) {
      final p = _patterns[pi];
      if (!p.board[pos] || pos == p.stops.length - 1) continue;
      for (final r in p.runs) {
        final d = r.dep(pos);
        if (d >= from && d <= to) out.add(_shiftedRide(r, pos, r.trip.stops.length - 1));
      }
    }
    out.sort((a, b) => a.departure.compareTo(b.departure));
    return out;
  }

  /// Arrival board: runs alighting at [stationId] in [from, to].
  List<RideLeg> arrivalsAt(String stationId, int from, int to) {
    final si = index[stationId];
    if (si == null) return const [];
    final out = <RideLeg>[];
    for (final (pi, pos) in _stopPatterns[si]) {
      final p = _patterns[pi];
      if (!p.alight[pos] || pos == 0) continue;
      for (final r in p.runs) {
        final a = r.arr(pos);
        if (a >= from && a <= to) out.add(_shiftedRide(r, 0, pos));
      }
    }
    out.sort((a, b) => a.arrival.compareTo(b.arrival));
    return out;
  }
}
