import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:tetsudo_core/tetsudo_core.dart' hide LatLng;

import '../state/app_state.dart';
import '../state/settings.dart';
import '../theme/neon_theme.dart';
import '../widgets/common.dart';
import '../widgets/station_name.dart';
import 'station_screen.dart';

/// Nationwide railway map (§12). Draws N02 line geometry on absolute black
/// (no basemap needed); an optional raster basemap can be configured.
/// Timetable-estimated trains are always labelled ESTIMATED, never LIVE.
class MapScreen extends StatefulWidget {
  final bool embedded;
  final String? focusStation;
  final Journey? route;
  const MapScreen({super.key, this.embedded = false, this.focusStation, this.route});
  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final _mc = MapController();
  LatLngBounds? _bounds;
  double _zoom = 6;
  Timer? _debounce;
  Timer? _tick;
  bool _showEstimated = false;
  String? _operatorFilter;
  ll.LatLng? _me;
  final Map<String, (double, double, double, double)> _lineBox = {};

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 20), (_) {
      if (_showEstimated && mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  (double, double, double, double) _box(Line l) => _lineBox.putIfAbsent(l.id, () {
        var a = 90.0, b = 180.0, c = -90.0, d = -180.0;
        for (final seg in l.geometry) {
          for (final p in seg) {
            if (p.lat < a) a = p.lat;
            if (p.lon < b) b = p.lon;
            if (p.lat > c) c = p.lat;
            if (p.lon > d) d = p.lon;
          }
        }
        return (a, b, c, d);
      });

  bool _visible(Line l) {
    final bb = _bounds;
    if (bb == null) return true;
    final (s, w, n, e) = _box(l);
    return !(n < bb.south || s > bb.north || e < bb.west || w > bb.east);
  }

  /// Timetable-based estimated positions of trains running now (§12).
  List<(ll.LatLng, RideLeg)> _estimatedTrains(AppState app) {
    final p = app.planner;
    final bb = _bounds;
    if (p == null || bb == null || _zoom < 9) return const [];
    final today = JstDate.today();
    final now = serviceSecondsNow(today);
    final net = p.network(today);
    final out = <(ll.LatLng, RideLeg)>[];
    for (final s in app.stations.stations) {
      final loc = s.location;
      if (loc == null || !bb.contains(ll.LatLng(loc.lat, loc.lon))) continue;
      for (final leg in net.departuresAt(s.id, now - 30 * 60, now)) {
        final stops = leg.trip.stops;
        for (var i = leg.boardIndex; i < stops.length - 1; i++) {
          if (stops[i].dep <= now && stops[i + 1].arr > now) {
            final a = app.station(stops[i].stationId)?.location, b = app.station(stops[i + 1].stationId)?.location;
            if (a == null || b == null) break;
            final f = (now - stops[i].dep) / (stops[i + 1].arr - stops[i].dep);
            out.add((ll.LatLng(a.lat + (b.lat - a.lat) * f, a.lon + (b.lon - a.lon) * f), leg));
            break;
          }
        }
        if (out.length > 150) return out;
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final n = Neon(app.settings);
    final focus = app.station(widget.focusStation)?.location;
    final disrupted = {
      for (final s in app.lineStatuses)
        if (s.condition != LineCondition.normal && s.condition != LineCondition.unknown) s.lineId
    };
    final ops = {for (final l in app.lines.values) l.operatorId};

    final polylines = <Polyline>[
      for (final l in app.lines.values)
        if ((_operatorFilter == null || l.operatorId == _operatorFilter) && _visible(l))
          for (final seg in l.geometry)
            if (seg.length > 1)
              Polyline(
                points: [for (final p in seg) ll.LatLng(p.lat, p.lon)],
                color: disrupted.contains(l.id) ? n.status(DataStatus.suspended) : lineColor(app, l.id),
                strokeWidth: (_zoom > 11 ? 3.5 : 2) * (disrupted.contains(l.id) ? 1.6 : 1),
              ),
      if (widget.route != null)
        Polyline(
          points: [
            for (final r in widget.route!.rides)
              for (final s in r.ridden)
                if (app.station(s.stationId)?.location != null)
                  ll.LatLng(app.station(s.stationId)!.location!.lat, app.station(s.stationId)!.location!.lon)
          ],
          color: n.of(ColorKey.selected),
          strokeWidth: 6,
        ),
    ];

    final markers = <Marker>[
      if (_zoom >= 10.5 && _bounds != null)
        for (final s in app.stations.stations)
          if (s.location != null &&
              _bounds!.contains(ll.LatLng(s.location!.lat, s.location!.lon)) &&
              (_operatorFilter == null || s.operatorIds.contains(_operatorFilter)))
            Marker(
              point: ll.LatLng(s.location!.lat, s.location!.lon),
              width: _zoom >= 13 ? 120 : 14,
              height: _zoom >= 13 ? 40 : 14,
              child: GestureDetector(
                onTap: () => _stationSheet(context, s.id),
                child: _zoom >= 13
                    ? Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.circle, size: 10, color: n.border),
                        Text(s.name.kanji,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11, color: n.of(ColorKey.stationNames),
                                shadows: const [Shadow(color: Colors.black, blurRadius: 4)])),
                      ])
                    : Icon(Icons.circle, size: 9, color: n.border),
              ),
            ),
      if (_showEstimated)
        for (final (p, leg) in _estimatedTrains(app))
          Marker(
            point: p,
            width: 28,
            height: 28,
            child: Tooltip(
              message: '${leg.trip.category.ja} ${leg.trip.shortName} — ${app.pick('時刻表からの推定位置', 'ESTIMATED from timetable')}',
              child: Icon(Icons.train, size: 22, color: n.status(DataStatus.estimated)),
            ),
          ),
      if (_me != null)
        Marker(point: _me!, width: 24, height: 24, child: Icon(Icons.my_location, color: n.of(ColorKey.selected))),
    ];

    final map = Stack(children: [
      FlutterMap(
        mapController: _mc,
        options: MapOptions(
          initialCenter: focus != null ? ll.LatLng(focus.lat, focus.lon) : const ll.LatLng(43.06, 141.35),
          initialZoom: focus != null ? 14 : 7,
          backgroundColor: absoluteBlack,
          minZoom: 4,
          maxZoom: 18,
          onPositionChanged: (camera, _) {
            _debounce?.cancel();
            _debounce = Timer(const Duration(milliseconds: 250), () {
              if (!mounted) return;
              setState(() {
                _bounds = camera.visibleBounds;
                _zoom = camera.zoom;
              });
            });
          },
        ),
        children: [
          if (app.settings.basemapUrl.isNotEmpty)
            TileLayer(urlTemplate: app.settings.basemapUrl, userAgentPackageName: 'jp.nihontetsudo.app'),
          PolylineLayer(polylines: polylines),
          MarkerLayer(markers: markers),
        ],
      ),
      Positioned(
        left: 8,
        bottom: 8,
        child: Container(
          padding: const EdgeInsets.all(4),
          color: Colors.black54,
          child: Text(
            '路線: 国土数値情報（国土交通省）${app.settings.basemapUrl.isNotEmpty ? ' · 地図: © OpenStreetMap contributors' : ''}',
            style: const TextStyle(fontSize: 9, color: Colors.white70),
          ),
        ),
      ),
      if (_showEstimated)
        Positioned(
          top: 8,
          left: 8,
          child: StatusBadge(DataStatus.estimated, detail: app.pick('列車位置は時刻表からの推定', 'Train positions estimated from timetables')),
        ),
      Positioned(
        right: 8,
        top: 8,
        child: Column(children: [
          FloatingActionButton.small(
            heroTag: 'gps',
            tooltip: app.t('nearestStation'),
            onPressed: () async {
              final f = await app.location.current();
              if (f != null && mounted) {
                setState(() => _me = ll.LatLng(f.position.lat, f.position.lon));
                _mc.move(_me!, 14);
              }
            },
            child: const Icon(Icons.my_location),
          ),
          const SizedBox(height: 6),
          FloatingActionButton.small(
            heroTag: 'est',
            tooltip: app.pick('推定列車位置', 'Estimated trains'),
            onPressed: () => setState(() => _showEstimated = !_showEstimated),
            child: Icon(_showEstimated ? Icons.train : Icons.train_outlined),
          ),
          const SizedBox(height: 6),
          PopupMenuButton<String?>(
            tooltip: app.pick('事業者で絞り込み', 'Filter by operator'),
            icon: const Icon(Icons.filter_alt),
            onSelected: (v) => setState(() => _operatorFilter = v),
            itemBuilder: (_) => [
              PopupMenuItem(value: null, child: Text(app.pick('すべて', 'All operators'))),
              for (final o in ops.take(200)) PopupMenuItem(value: o, child: Text(app.operatorName(o))),
            ],
          ),
        ]),
      ),
    ]);

    if (!app.hasStations) {
      return EmptyState(Icons.map_outlined, app.t('noData'), app.t('noDataDetail'));
    }
    if (widget.embedded) return map;
    return Scaffold(appBar: AppBar(title: Text(app.t('map'))), body: map);
  }

  void _stationSheet(BuildContext context, String id) {
    final app = AppScope.read(context);
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => AppScope(
        state: app,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            StationNameView(id, size: 26, speak: true),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(builder: (_) => StationScreen(stationId: id)));
              },
              child: Text(app.pick('駅の情報', 'Station details')),
            ),
          ]),
        ),
      ),
    );
  }
}
