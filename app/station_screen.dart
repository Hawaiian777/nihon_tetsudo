import 'package:flutter/material.dart';
import 'package:tetsudo_core/tetsudo_core.dart';

import '../services/official_links.dart';
import '../services/platform_services.dart';
import '../state/app_state.dart';
import '../theme/neon_theme.dart';
import '../widgets/common.dart';
import '../widgets/station_name.dart';
import 'board_screen.dart';
import 'map_screen.dart';
import 'route_search_screen.dart';

/// Station information page (§17).
class StationScreen extends StatelessWidget {
  final String stationId;
  const StationScreen({super.key, required this.stationId});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final n = Neon(app.settings);
    final s = app.station(stationId);
    if (s == null) return Scaffold(appBar: AppBar(), body: const SizedBox.shrink());
    final fav = app.settings.favouriteStations.contains(s.id);
    final isHome = app.settings.homeStationId == s.id;
    final opNames = {for (final o in s.operatorIds) app.operatorName(o)};
    final links = [for (final o in opNames) linksForOperatorName(o)].whereType<OfficialLinks>().toSet();
    final nearby = s.location == null
        ? const <StationHit>[]
        : app.stations.nearest(s.location!, limit: 6, maxM: 800).where((h) => h.station.id != s.id).toList();
    Widget info(String ja, String en, String? v) => ListTile(
          dense: true,
          title: Text(app.pick(ja, en)),
          subtitle: Text(v ?? app.pick('情報なし', 'No information'), style: TextStyle(color: v == null ? n.dim : null)),
        );

    return Scaffold(
      appBar: AppBar(
        title: Text(s.name.kanji),
        actions: [
          IconButton(
            icon: Icon(fav ? Icons.star : Icons.star_border),
            onPressed: () => app.toggleFavouriteStation(s.id),
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        NeonCard(child: StationNameView(s.id, size: 34, speak: true)),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(
            icon: const Icon(Icons.departure_board),
            label: Text(app.t('departures')),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BoardScreen(stationId: s.id))),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.trip_origin),
            label: Text(app.pick('ここから出発', 'Depart from here')),
            onPressed: () {
              app.draft.update((d) => d.from = s.id);
              Navigator.push(context, MaterialPageRoute(builder: (_) => const RouteSearchScreen()));
            },
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.place),
            label: Text(app.pick('ここへ行く', 'Go here')),
            onPressed: () {
              app.draft.update((d) => d.to = s.id);
              Navigator.push(context, MaterialPageRoute(builder: (_) => const RouteSearchScreen()));
            },
          ),
          OutlinedButton.icon(
            icon: Icon(isHome ? Icons.home : Icons.home_outlined),
            label: Text(isHome ? app.pick('自宅の駅', 'Home station') : app.pick('自宅の駅に設定', 'Set as Home')),
            onPressed: () => app.updateSettings(
                isHome ? app.settings.copyWith(clearHome: true) : app.settings.copyWith(homeStationId: s.id)),
          ),
          if (s.location != null)
            OutlinedButton.icon(
              icon: const Icon(Icons.map_outlined),
              label: Text(app.t('map')),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MapScreen(focusStation: s.id))),
            ),
        ]),
        if (!app.hasTimetableFor(s.id)) ...[
          const SizedBox(height: 8),
          CoverageNotice(
            operatorName: links.firstOrNull?.nameJa,
            onOpen: links.isEmpty ? null : () => openUrl(links.first.timetable ?? links.first.home),
          ),
        ],
        SectionTitle('路線', 'Lines'),
        NeonCard(
          child: Column(children: [
            for (final l in s.lineIds)
              ListTile(
                dense: true,
                leading: Container(width: 14, height: 14, decoration: BoxDecoration(color: lineColor(app, l), shape: BoxShape.circle)),
                title: Text(app.lineName(l)),
                subtitle: Text(app.operatorName(app.lines[l]?.operatorId ?? '')),
              ),
          ]),
        ),
        SectionTitle('駅情報', 'Station information'),
        NeonCard(
          child: Column(children: [
            info('駅番号', 'Station code', s.codes.isEmpty ? null : s.codes.join(', ')),
            info('都道府県', 'Prefecture', s.prefecture == null ? null : prefectureNamesJa[s.prefecture!]),
            info('座標', 'Coordinates',
                s.location == null ? null : '${s.location!.lat.toStringAsFixed(5)}, ${s.location!.lon.toStringAsFixed(5)}'),
            info('ICカード', 'IC card area', {for (final o in s.operatorIds) app.operators[o]?.icArea}.whereType<String>().join(', ').ifEmpty()),
            info('住所', 'Address', null),
            info('番線', 'Platforms', null),
            info('出口・構内図・エレベーター・エスカレーター・トイレ・コインロッカー・きっぷ売り場',
                'Exits, maps, elevators, escalators, restrooms, lockers, ticket offices', null),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                  app.pick('自由に利用できる駅構内データがないため、公式の駅構内図をご確認ください。',
                      'No freely licensed station-layout data — please use the official station map.'),
                  style: Theme.of(context).textTheme.bodySmall),
            ),
            for (final l in links)
              ListTile(
                dense: true,
                leading: const Icon(Icons.open_in_new),
                title: Text('${l.nameJa} ${app.pick('公式サイト', 'official site')}'),
                onTap: () => openUrl(l.home),
              ),
            if (s.wikidataId != null)
              ListTile(
                dense: true,
                leading: const Icon(Icons.link),
                title: Text('Wikidata ${s.wikidataId}'),
                onTap: () => openUrl('https://www.wikidata.org/wiki/${s.wikidataId}'),
              ),
          ]),
        ),
        if (nearby.isNotEmpty) ...[
          SectionTitle('近くの駅（乗換候補）', 'Nearby stations'),
          for (final h in nearby)
            NeonCard(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StationScreen(stationId: h.station.id))),
              child: Row(children: [
                Expanded(child: StationNameView(h.station.id, size: 16)),
                Text('${h.distanceM!.round()} m · ${app.pick('徒歩約', 'walk ≈')}${(estimatedWalkSeconds(h.distanceM!) / 60).ceil()}${app.pick('分', ' min')}'),
              ]),
            ),
        ],
      ]),
    );
  }
}

extension on String {
  String? ifEmpty() => isEmpty ? null : this;
}

/// Nearest stations with optional filters (§24). Location is used on-device only.
class NearbyScreen extends StatefulWidget {
  const NearbyScreen({super.key});
  @override
  State<NearbyScreen> createState() => _NearbyScreenState();
}

class _NearbyScreenState extends State<NearbyScreen> {
  GpsFix? _fix;
  String _filter = 'all';
  bool _busy = false;

  Future<void> _locate(AppState app) async {
    setState(() => _busy = true);
    _fix = await app.location.current();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    bool where(Station s) {
      final ops = s.operatorIds.map(app.operatorName).join();
      switch (_filter) {
        case 'jr':
          return ops.contains('旅客鉄道') || ops.contains('JR');
        case 'subway':
          return s.lineIds.any((l) => app.lineName(l).contains('地下鉄') || app.lineName(l).contains('線')) &&
              (ops.contains('交通局') || ops.contains('メトロ') || ops.contains('地下'));
        case 'shinkansen':
          return s.lineIds.any((l) => app.lineName(l).contains('新幹線'));
        default:
          return true;
      }
    }

    final hits = _fix == null ? const <StationHit>[] : app.stations.nearest(_fix!.position, limit: 15, where: where);
    return Scaffold(
      appBar: AppBar(title: Text(app.pick('近くの駅', 'Nearby stations'))),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Text(app.pick('位置情報は端末内でのみ使用し、外部に送信しません。', 'Your location is used on this device only and is never sent anywhere.'),
            style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        FilledButton.icon(
          icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.my_location),
          label: Text(app.t('nearestStation')),
          onPressed: _busy ? null : () => _locate(app),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 6, children: [
          for (final f in [('all', 'すべて', 'All'), ('jr', 'JR', 'JR'), ('subway', '地下鉄', 'Subway'), ('shinkansen', '新幹線', 'Shinkansen')])
            ChoiceChip(label: Text(app.pick(f.$2, f.$3)), selected: _filter == f.$1, onSelected: (_) => setState(() => _filter = f.$1)),
        ]),
        if (_fix == null && !_busy && app.location.state != GpsState.off)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(app.pick('位置情報を取得できませんでした（${app.location.state.name}）', 'Could not get location (${app.location.state.name})')),
          ),
        for (final h in hits)
          NeonCard(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StationScreen(stationId: h.station.id))),
            child: Row(children: [
              Expanded(child: StationNameView(h.station.id, size: 18)),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(h.distanceM! >= 1000 ? '${(h.distanceM! / 1000).toStringAsFixed(1)} km' : '${h.distanceM!.round()} m'),
                Text('${app.pick('徒歩約', '≈')}${(estimatedWalkSeconds(h.distanceM!) / 60).ceil()}${app.pick('分', ' min walk')}',
                    style: Theme.of(context).textTheme.bodySmall),
                const StatusBadge(DataStatus.estimated, compact: true),
              ]),
            ]),
          ),
      ]),
    );
  }
}
