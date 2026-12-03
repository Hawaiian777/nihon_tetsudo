import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tetsudo_core/tetsudo_core.dart';

import '../services/official_links.dart';
import '../services/platform_services.dart';
import '../state/app_state.dart';
import '../state/settings.dart';
import '../theme/neon_theme.dart';
import '../widgets/common.dart';
import '../widgets/station_name.dart';
import '../widgets/station_picker.dart';
import 'trip_screen.dart';

enum BoardMode { departures, arrivals, both }

/// Departure / arrival board styled like a modern Japanese station display (§9).
class BoardScreen extends StatefulWidget {
  final BoardMode mode;
  final String? stationId;
  const BoardScreen({super.key, this.mode = BoardMode.departures, this.stationId});
  @override
  State<BoardScreen> createState() => _BoardScreenState();
}

class _BoardScreenState extends State<BoardScreen> {
  late BoardMode _mode = widget.mode;
  String? _station;
  bool _autoScroll = true;
  Timer? _refresh, _scroll;
  final _sc = ScrollController();
  JstDate? _date;
  int _offsetHours = 0;

  @override
  void initState() {
    super.initState();
    _station = widget.stationId;
    _refresh = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
    _scroll = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!_autoScroll || !_sc.hasClients) return;
      final max = _sc.position.maxScrollExtent;
      final next = _sc.offset + 64 > max ? 0.0 : _sc.offset + 64;
      _sc.animateTo(next, duration: const Duration(milliseconds: 700), curve: Curves.easeInOut);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.of(context);
    _station ??= app.settings.homeStationId ?? app.settings.favouriteStations.firstOrNull;
    app.liveWanted = true;
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _scroll?.cancel();
    _sc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final n = Neon(app.settings);
    final date = _date ?? JstDate.today();
    final from = (_date == null ? serviceSecondsNow(date) : 4 * 3600) + _offsetHours * 3600;
    final st = _station;

    Widget content;
    if (st == null) {
      content = EmptyState(Icons.departure_board, app.pick('駅を選択してください', 'Choose a station'), '');
    } else if (!app.hasTimetableFor(st)) {
      final opName = app.station(st)?.operatorIds.map(app.operatorName).firstOrNull;
      final links = opName == null ? null : linksForOperatorName(opName);
      content = ListView(padding: const EdgeInsets.all(12), children: [
        CoverageNotice(operatorName: links?.nameJa, onOpen: links == null ? null : () => openUrl(links.timetable ?? links.home)),
      ]);
    } else {
      final net = app.planner!.network(date);
      final to = from + 4 * 3600;
      final deps = _mode != BoardMode.arrivals ? net.departuresAt(st, from - 60, to) : <RideLeg>[];
      final arrs = _mode != BoardMode.departures ? net.arrivalsAt(st, from - 60, to) : <RideLeg>[];
      content = ListView(controller: _sc, padding: const EdgeInsets.all(10), children: [
        if (deps.isNotEmpty) _BoardTable(title: app.t('departures'), legs: deps, departures: true),
        if (arrs.isNotEmpty) _BoardTable(title: app.t('arrivals'), legs: arrs, departures: false),
        if (deps.isEmpty && arrs.isEmpty)
          EmptyState(Icons.hourglass_empty, app.pick('この時間帯の列車はありません', 'No trains in this period'), ''),
        const SizedBox(height: 6),
        Text(app.t('noDelayInfoNotNormal'), style: Theme.of(context).textTheme.bodySmall),
        SourceLine(app.timetable?.source),
      ]);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(app.pick('発車案内', 'Station board')),
        actions: [
          IconButton(
            tooltip: app.pick('自動スクロール', 'Auto-scroll'),
            icon: Icon(_autoScroll ? Icons.pause_circle_outline : Icons.play_circle_outline),
            onPressed: () => setState(() => _autoScroll = !_autoScroll),
          ),
          IconButton(icon: const Icon(Icons.refresh), onPressed: () async {
            await app.refreshLive();
            if (mounted) setState(() {});
          }),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
          child: NeonCard(
            onTap: () async {
              final id = await pickStation(context);
              if (id != null) setState(() => _station = id);
            },
            child: Row(children: [
              Expanded(child: st == null ? Text(app.t('search')) : StationNameView(st, size: 24, speak: true)),
              Icon(Icons.edit_location_alt, color: n.border),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            SegmentedButton<BoardMode>(
              segments: [
                ButtonSegment(value: BoardMode.departures, label: Text(app.t('departures'))),
                ButtonSegment(value: BoardMode.arrivals, label: Text(app.t('arrivals'))),
                ButtonSegment(value: BoardMode.both, label: Text(app.t('both'))),
              ],
              selected: {_mode},
              onSelectionChanged: (s) => setState(() => _mode = s.first),
            ),
            IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => _offsetHours -= 1)),
            Text(_offsetHours == 0 ? app.pick('現在', 'Now') : '${_offsetHours > 0 ? '+' : ''}${_offsetHours}h'),
            IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => _offsetHours += 1)),
            OutlinedButton(
              onPressed: () async {
                final now = DateTime.now();
                final p = await showDatePicker(
                    context: context, initialDate: now, firstDate: now.subtract(const Duration(days: 1)),
                    lastDate: now.add(const Duration(days: 365)));
                if (p != null) {
                  setState(() {
                    _date = JstDate(p.year, p.month, p.day);
                    _offsetHours = 0;
                  });
                }
              },
              child: Text(() {
                final d = _date ?? JstDate.today();
                final tp = JpHolidays.dayType(d);
                return '${d.month}/${d.day}（${d.weekdayJa}）${app.settings.ja ? tp.ja : tp.en}';
              }()),
            ),
          ]),
        ),
        Expanded(child: content),
      ]),
    );
  }
}

class _BoardTable extends StatelessWidget {
  final String title;
  final List<RideLeg> legs;
  final bool departures;
  const _BoardTable({required this.title, required this.legs, required this.departures});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final n = Neon(app.settings);
    const amber = Color(0xFFFFB000);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: n.box(),
      child: Column(children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: n.border))),
          child: Text(title, style: TextStyle(color: n.border, fontWeight: FontWeight.bold, letterSpacing: 2)),
        ),
        for (final l in legs.take(40))
          InkWell(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TripScreen(trip: l.trip, focusIndex: l.boardIndex))),
            child: _row(context, app, n, amber, app.live.hasAny ? app.live.apply(Journey(JstDate.today(), [l])).rides.first : l),
          ),
      ]),
    );
  }

  Widget _row(BuildContext context, AppState app, Neon n, Color amber, RideLeg l) {
    final t = departures ? l.departure : l.arrival;
    final delay = departures ? l.liveDepartureDelaySec : (l.liveArrivalDelaySec ?? l.liveDepartureDelaySec);
    final catColor = l.trip.tags.contains(TrainCategory.limitedExpress) || l.trip.tags.contains(TrainCategory.shinkansen)
        ? n.status(DataStatus.cancelled)
        : l.trip.category == TrainCategory.local || l.trip.category == TrainCategory.allStations || l.trip.category == TrainCategory.subway
            ? n.text
            : n.of(ColorKey.selected);
    final platform = departures ? l.departurePlatform : l.arrivalPlatform;
    final other = departures
        ? (l.trip.headsign.isNotEmpty ? l.trip.headsign : app.stationName(l.trip.stops.last.stationId))
        : app.stationName(l.trip.stops.first.stationId);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      child: Row(children: [
        SizedBox(width: 60 * n.scale, child: TimeText(t, role: departures ? ColorKey.departureTimes : ColorKey.arrivalTimes)),
        Container(
          width: 64 * n.scale,
          padding: const EdgeInsets.symmetric(vertical: 2),
          alignment: Alignment.center,
          decoration: BoxDecoration(border: Border.all(color: catColor), borderRadius: BorderRadius.circular(4)),
          child: Text(l.trip.category.ja, style: TextStyle(color: catColor, fontSize: 12 * n.scale, fontWeight: FontWeight.bold)),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(departures ? '$other${other.isNotEmpty ? app.t('bound') : ''}' : '${app.pick('始発', 'from')} $other',
                style: TextStyle(color: amber, fontSize: 16 * n.scale, fontWeight: FontWeight.bold)),
            if (l.trip.named != null || l.trip.trainNumber != null)
              Text([if (l.trip.named != null) l.trip.named.toString(), if (l.trip.trainNumber != null) l.trip.trainNumber!].join(' '),
                  style: TextStyle(color: n.dim, fontSize: 11 * n.scale)),
          ]),
        ),
        if (platform != null)
          Text(app.settings.ja ? '$platform番線' : 'P$platform', style: TextStyle(color: n.border, fontSize: 13 * n.scale)),
        const SizedBox(width: 8),
        if (l.cancelled)
          const StatusBadge(DataStatus.cancelled, compact: true)
        else if (delay != null && delay >= 60)
          StatusBadge(DataStatus.delayed, compact: true, detail: '+${delay ~/ 60}${app.pick('分', 'm')}')
        else if (delay != null)
          const StatusBadge(DataStatus.live, compact: true)
        else
          const StatusBadge(DataStatus.scheduled, compact: true),
      ]),
    );
  }
}
