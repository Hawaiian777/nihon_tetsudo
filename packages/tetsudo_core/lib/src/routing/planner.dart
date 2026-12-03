/// High-level journey planning: search modes (§6), alternatives (§7),
/// first/last train finder (§8), via stations, warnings.
library;

import '../model/category.dart';
import '../model/timetable.dart';
import '../time/jst.dart';
import '../time/service_time.dart';
import 'journey.dart';
import 'raptor.dart';

enum SearchMode {
  departNow('今すぐ出発', 'Depart now'),
  departAt('出発時刻指定', 'Depart at'),
  arriveBy('到着時刻指定', 'Arrive by'),
  firstTrain('始発', 'First train'),
  lastTrain('終電', 'Last train');

  final String ja, en;
  const SearchMode(this.ja, this.en);
}

/// Quick presets. `directOnly` (no transfers) is independent from the
/// category presets — a direct journey may well be a Limited Express (§6).
enum SearchPreset {
  localOnly('普通列車のみ', 'Local trains only'),
  shinkansenOnly('新幹線のみ', 'Shinkansen only'),
  excludeShinkansen('新幹線を使わない', 'Exclude Shinkansen'),
  avoidSurcharges('特急料金なし', 'Avoid Limited Express surcharges'),
  airportOnly('空港連絡列車のみ', 'Airport trains only'),
  sleeperOnly('寝台列車のみ', 'Sleeper trains only');

  final String ja, en;
  const SearchPreset(this.ja, this.en);

  bool allows(TimetableTrip t) {
    switch (this) {
      case SearchPreset.localOnly:
        return t.category == TrainCategory.local ||
            t.category == TrainCategory.allStations ||
            t.category == TrainCategory.subway ||
            t.category == TrainCategory.tram ||
            t.category == TrainCategory.monorail;
      case SearchPreset.shinkansenOnly:
        return t.tags.contains(TrainCategory.shinkansen);
      case SearchPreset.excludeShinkansen:
        return !t.tags.contains(TrainCategory.shinkansen);
      case SearchPreset.avoidSurcharges:
        return !t.tags.contains(TrainCategory.shinkansen) &&
            !t.tags.contains(TrainCategory.limitedExpress) &&
            !t.tags.contains(TrainCategory.express) &&
            !t.tags.contains(TrainCategory.sleeper);
      case SearchPreset.airportOnly:
        return t.tags.contains(TrainCategory.airport);
      case SearchPreset.sleeperOnly:
        return t.tags.contains(TrainCategory.sleeper);
    }
  }
}

class SearchRequest {
  final List<String> origins; // all station ids representing the origin
  final List<String> destinations;
  final List<List<String>> via;
  final JstDate date;
  final int timeSec; // service seconds; for arriveBy the target arrival
  final SearchMode mode;
  final bool directOnly;
  final Set<SearchPreset> presets;
  final ServiceFilter filter;
  final int maxTransfers;
  final int? minTransferSec;
  final int alternatives;
  final int? maxFareYen;

  const SearchRequest({
    required this.origins,
    required this.destinations,
    this.via = const [],
    required this.date,
    required this.timeSec,
    this.mode = SearchMode.departAt,
    this.directOnly = false,
    this.presets = const {},
    this.filter = ServiceFilter.none,
    this.maxTransfers = 5,
    this.minTransferSec,
    this.alternatives = 5,
    this.maxFareYen,
  });
}

class SearchResult {
  final List<Journey> journeys;
  final List<String> notes; // human-readable coverage notes
  final bool coverageComplete;
  const SearchResult(this.journeys, {this.notes = const [], this.coverageComplete = true});
}

class FirstLastResult {
  final Journey? firstAny, firstDirect;
  final Journey? lastAny, lastDirect, lastShinkansen, lastAirport, lastFiltered;
  final List<JourneyWarning> warnings;
  final bool reliable;
  const FirstLastResult({
    this.firstAny,
    this.firstDirect,
    this.lastAny,
    this.lastDirect,
    this.lastShinkansen,
    this.lastAirport,
    this.lastFiltered,
    this.warnings = const [],
    this.reliable = true,
  });
}

class JourneyPlanner {
  final Timetable timetable;
  final RouterOptions defaults;
  final Map<String, int> stationLineCount;
  /// Stations whose operators have timetable coverage; used to flag gaps.
  final Set<String> coveredStations;
  /// Service-day boundaries (§8, §23).
  final int serviceDayStart; // 03:00 — first trains search from here
  final int nightCutoff; // 27:00 — "tonight" ends here for last-train search

  final Map<String, RaptorNetwork> _cache = {};

  JourneyPlanner(
    this.timetable, {
    this.defaults = const RouterOptions(),
    this.stationLineCount = const {},
    Set<String>? coveredStations,
    this.serviceDayStart = 3 * 3600,
    this.nightCutoff = 27 * 3600,
  }) : coveredStations = coveredStations ?? timetable.stationIds;

  RaptorNetwork network(JstDate date, {ServiceFilter? filter, Set<SearchPreset> presets = const {}, int? minTransferSec}) {
    final f = filter ?? defaults.filter;
    final key = '${date.gtfs}|${f.toJson()}|${presets.map((p) => p.name).toList()..sort()}|$minTransferSec';
    return _cache.putIfAbsent(key, () {
      if (_cache.length > 12) _cache.remove(_cache.keys.first);
      final base = defaults.tripPredicate;
      return RaptorNetwork.build(
        timetable,
        date,
        RouterOptions(
          maxTransfers: defaults.maxTransfers,
          defaultMinTransferSec: defaults.defaultMinTransferSec,
          userMinTransferSec: minTransferSec ?? defaults.userMinTransferSec,
          bigStationExtraSec: defaults.bigStationExtraSec,
          bigStationLines: defaults.bigStationLines,
          maxWalkSec: defaults.maxWalkSec,
          filter: f,
          tripPredicate: (t) => (base?.call(t) ?? true) && presets.every((p) => p.allows(t)),
          horizonSec: defaults.horizonSec,
        ),
        stationLineCount: stationLineCount,
      );
    });
  }

  SearchResult search(SearchRequest r) {
    final notes = <String>[];
    final covered = [...r.origins, ...r.destinations].every(coveredStations.contains);
    if (!covered) {
      notes.add('One or more stations have no timetable data from the installed providers.');
    }
    final net = network(r.date, filter: r.filter, presets: r.presets, minTransferSec: r.minTransferSec);
    final maxT = r.directOnly ? 0 : r.maxTransfers;

    List<Journey> out;
    switch (r.mode) {
      case SearchMode.departNow:
      case SearchMode.departAt:
        out = _alternatives(net, r, r.timeSec, maxT);
      case SearchMode.arriveBy:
        out = _arriveBy(net, r, maxT);
      case SearchMode.firstTrain:
        out = _alternatives(net, r, serviceDayStart, maxT);
      case SearchMode.lastTrain:
        final j = _latest(net, r.origins, r.destinations, r.timeSec, nightCutoff, maxT);
        out = j == null ? const [] : [j];
        if (j == null) notes.add(JourneyWarning.unreachableTonight.en);
    }
    if (r.maxFareYen != null) {
      // Fare filtering is applied by the caller (fares live in the app layer);
      // kept here as a hint so the UI can show "N hidden by price".
    }
    out = [for (final j in out) _withWarnings(j, net, coverageComplete: covered)];
    return SearchResult(out, notes: notes, coverageComplete: covered);
  }

  /// Runs RAPTOR repeatedly, each time departing just after the previous
  /// best journey's first departure, to yield several alternatives.
  List<Journey> _alternatives(RaptorNetwork net, SearchRequest r, int t0, int maxT) {
    final out = <Journey>[];
    final seen = <String>{};
    var t = t0;
    for (var i = 0; i < r.alternatives * 2 && out.length < r.alternatives; i++) {
      final js = _viaRoute(net, r, t, maxT);
      if (js.isEmpty) break;
      var earliestDep = 1 << 40;
      for (final j in js) {
        if (seen.add(j.signature)) out.add(j);
        if (j.departure < earliestDep) earliestDep = j.departure;
      }
      t = earliestDep + 60;
    }
    out.sort((a, b) => a.departure != b.departure
        ? a.departure.compareTo(b.departure)
        : a.arrival.compareTo(b.arrival));
    return out.take(r.alternatives).toList();
  }

  /// Supports intermediate (via) stations by chaining searches.
  List<Journey> _viaRoute(RaptorNetwork net, SearchRequest r, int t, int maxT, {int? arriveBy}) {
    if (r.via.isEmpty) {
      return net.route(origins: r.origins, destinations: r.destinations, departAt: t,
          maxTransfers: maxT, arriveBy: arriveBy);
    }
    final stops = [r.origins, ...r.via, r.destinations];
    final legs = <Leg>[];
    var time = t;
    for (var i = 0; i < stops.length - 1; i++) {
      final js = net.route(origins: stops[i], destinations: stops[i + 1], departAt: time,
          maxTransfers: maxT, arriveBy: i == stops.length - 2 ? arriveBy : null);
      if (js.isEmpty) return const [];
      final j = js.last; // fastest
      legs.addAll(j.legs);
      time = j.arrival + (net.minTransferById[j.destinationId] ?? net.defaultMinTransfer);
    }
    return [Journey(net.date, legs, minTransferDefault: net.defaultMinTransfer)];
  }

  List<Journey> _arriveBy(RaptorNetwork net, SearchRequest r, int maxT) {
    final latest = _latest(net, r.origins, r.destinations, r.timeSec - 6 * 3600, r.timeSec, maxT,
        via: r.via);
    if (latest == null) return const [];
    // Also offer earlier alternatives that still arrive in time.
    final out = <Journey>[latest];
    final seen = {latest.signature};
    var t = latest.departure - 1;
    for (var i = 0; i < r.alternatives - 1; i++) {
      final j = _latest(net, r.origins, r.destinations, r.timeSec - 6 * 3600, r.timeSec, maxT,
          via: r.via, departNoLaterThan: t);
      if (j == null || !seen.add(j.signature)) break;
      out.add(j);
      t = j.departure - 1;
    }
    return out;
  }

  /// Latest departure in [from, …] that still reaches a destination by
  /// [arriveBy]. Reachability is monotone in departure time, so we binary
  /// search the candidate departures (§8: the passenger must actually reach
  /// the final destination, not merely leave the origin).
  Journey? _latest(RaptorNetwork net, List<String> origins, List<String> destinations, int from,
      int arriveBy, int maxT,
      {List<List<String>> via = const [], int? departNoLaterThan}) {
    final deps = net.departuresFrom(origins, from, departNoLaterThan ?? arriveBy);
    if (deps.isEmpty) return null;
    List<Journey> tryAt(int t) {
      final r = SearchRequest(origins: origins, destinations: destinations, via: via,
          date: net.date, timeSec: t);
      return _viaRoute(net, r, t, maxT, arriveBy: arriveBy)
          .where((j) => j.arrival <= arriveBy)
          .toList();
    }

    var lo = 0, hi = deps.length - 1, found = -1;
    List<Journey> foundJs = const [];
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final js = tryAt(deps[mid]);
      if (js.isNotEmpty) {
        found = mid;
        foundJs = js;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    if (found < 0) return null;
    // Prefer the fewest-transfer option among those departing latest.
    foundJs.sort((a, b) {
      final c = b.departure.compareTo(a.departure);
      return c != 0 ? c : a.transfers.compareTo(b.transfers);
    });
    return foundJs.first;
  }

  /// 始発・終電 finder (§8).
  FirstLastResult firstLast({
    required List<String> origins,
    required List<String> destinations,
    required JstDate date,
    int fromSec = 0,
    ServiceFilter? filter,
  }) {
    final net = network(date);
    final covered = [...origins, ...destinations].every(coveredStations.contains);
    Journey? first(int maxT, RaptorNetwork n) {
      final js = n.route(origins: origins, destinations: destinations,
          departAt: serviceDayStart, maxTransfers: maxT);
      return js.isEmpty ? null : js.reduce((a, b) => a.arrival <= b.arrival ? a : b);
    }

    final start = fromSec > serviceDayStart ? fromSec : serviceDayStart;
    final lastAny = _latest(net, origins, destinations, start, nightCutoff, defaults.maxTransfers);
    final lastDirect = _latest(net, origins, destinations, start, nightCutoff, 0);
    final shin = network(date, presets: {SearchPreset.shinkansenOnly});
    final air = network(date, presets: {SearchPreset.airportOnly});
    final lastShin = _latest(shin, origins, destinations, start, nightCutoff, defaults.maxTransfers);
    final lastAir = _latest(air, origins, destinations, start, nightCutoff, defaults.maxTransfers);
    Journey? lastFiltered;
    if (filter != null) {
      final fn = network(date, filter: filter);
      lastFiltered = _latest(fn, origins, destinations, start, nightCutoff, defaults.maxTransfers);
    }
    final warnings = <JourneyWarning>[
      if (lastAny == null) JourneyWarning.unreachableTonight,
      if (!covered) JourneyWarning.incompleteCoverage,
    ];
    Journey? w(Journey? j) => j == null ? null : _withWarnings(j, net, coverageComplete: covered);
    return FirstLastResult(
      firstAny: w(first(defaults.maxTransfers, net)),
      firstDirect: w(first(0, net)),
      lastAny: w(lastAny),
      lastDirect: w(lastDirect),
      lastShinkansen: w(lastShin),
      lastAirport: w(lastAir),
      lastFiltered: w(lastFiltered),
      warnings: warnings,
      reliable: covered,
    );
  }

  Journey _withWarnings(Journey j, RaptorNetwork net, {required bool coverageComplete}) {
    final ws = <JourneyWarning>{...j.warnings};
    final conns = j.connections(net.minTransferById);
    if (conns.any((c) => c.rate() == ConnectionRating.tight || c.rate() == ConnectionRating.atRisk)) {
      ws.add(JourneyWarning.tightConnection);
    }
    if (ServiceTime.isAfterMidnight(j.arrival)) ws.add(JourneyWarning.afterMidnight);
    // Last-connection delay risk: the final connection has < 5 min slack and
    // the next departure of that service would arrive after the cutoff.
    if (conns.isNotEmpty && conns.last.scheduledSlack < 300 && j.arrival > 23 * 3600) {
      ws.add(JourneyWarning.delayRisk);
    }
    if (!coverageComplete) ws.add(JourneyWarning.incompleteCoverage);
    return j.copyWith(warnings: ws.toList());
  }
}
