import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tetsudo_core/tetsudo_core.dart';

import '../main.dart' show openMenu, menuIcon;
import '../services/platform_services.dart';
import '../l10n/strings.dart';
import '../state/app_state.dart';
import '../state/settings.dart';
import '../theme/neon_theme.dart';
import '../widgets/common.dart';
import 'route_search_screen.dart';
import 'station_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Timer _t;
  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 15), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  Future<void> _voice(AppState app) async {
    await app.voice.listen(
      localeId: speechLocales[app.settings.language] ?? 'en_US',
      onResult: (words, done) {
        if (!done || !mounted) return;
        _applyCommand(app, VoiceCommand.parse(words));
      },
    );
  }

  void _applyCommand(AppState app, VoiceCommand c) {
    final d = app.draft;
    String? find(String? q) => q == null ? null : app.stations.search(q, limit: 1).firstOrNull?.station.id;
    if (c.takeMeHome) {
      _takeMeHome(app);
      return;
    }
    if (c.departures && c.namedService != null) {
      app.updateSettings(app.settings.copyWith(
          filter: app.settings.filter.copyWith(namedServices: {c.namedService!})));
      openMenu(context, MenuItem.departures);
      return;
    }
    d.update((d) {
      d.from = find(c.from) ?? d.from;
      d.to = find(c.to) ?? d.to;
      d.directOnly = c.direct;
      d.mode = c.lastTrain ? SearchMode.lastTrain : c.firstTrain ? SearchMode.firstTrain : SearchMode.departNow;
      if (c.noShinkansen) d.presets.add(SearchPreset.excludeShinkansen);
      if (c.cheapest) d.sort = JourneySort.cheapest;
    });
    if (d.ready) Navigator.push(context, MaterialPageRoute(builder: (_) => const RouteResultsScreen()));
  }

  Future<void> _takeMeHome(AppState app) async {
    final home = app.settings.homeStationId;
    if (home == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(app.pick('設定で自宅の駅を登録してください', 'Set a Home Station in Settings first'))));
      return;
    }
    final fix = await app.location.current();
    final near = fix == null ? null : app.stations.nearest(fix.position, limit: 1).firstOrNull;
    app.draft.update((d) {
      d.from = near?.station.id ?? d.from;
      d.to = home;
      d.mode = SearchMode.departNow;
    });
    if (!mounted) return;
    if (app.draft.ready) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const RouteResultsScreen()));
    } else {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const RouteSearchScreen()));
    }
  }

  Future<void> _nearest(AppState app) async {
    final fix = await app.location.current();
    if (!mounted) return;
    if (fix == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(app.pick('位置情報を取得できません', 'Location unavailable'))));
      return;
    }
    final n = app.stations.nearest(fix.position, limit: 1).firstOrNull;
    if (n != null) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => StationScreen(stationId: n.station.id)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final n = Neon(app.settings);
    final now = nowJst();
    final today = JstDate.fromDateTime(now);
    final holiday = JpHolidays.nameOf(today);
    final alerts = app.lineStatuses
        .where((s) => s.condition != LineCondition.normal && s.condition != LineCondition.unknown)
        .take(3)
        .toList();

    return RefreshIndicator(
      onRefresh: app.refreshLive,
      child: ListView(padding: const EdgeInsets.fromLTRB(14, 8, 14, 24), children: [
        // ---- clock & date
        NeonCard(
          child: Row(children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
                  style: TextStyle(fontSize: 42 * n.scale, fontWeight: FontWeight.w900, color: n.of(ColorKey.clocks),
                      shadows: [Shadow(color: n.of(ColorKey.clocks), blurRadius: 14 * app.settings.glow)])),
              Text('日本標準時 JST', style: Theme.of(context).textTheme.bodySmall),
            ]),
            const Spacer(),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('${today.month}月${today.day}日（${today.weekdayJa}）',
                  style: TextStyle(fontSize: 20 * n.scale, fontWeight: FontWeight.bold)),
              Text(wareki(today), style: Theme.of(context).textTheme.bodySmall),
              if (holiday != null) Text(holiday, style: TextStyle(color: n.status(DataStatus.cancelled))),
              Text(app.settings.ja ? JpHolidays.dayType(today).ja : JpHolidays.dayType(today).en,
                  style: Theme.of(context).textTheme.bodySmall),
            ]),
          ]),
        ),

        if (!app.loading && !app.hasStations)
          NeonCard(
            onTap: () => openMenu(context, MenuItem.offline),
            child: ListTile(
              leading: const Icon(Icons.download_for_offline_outlined),
              title: Text(app.t('noData')),
              subtitle: Text(app.t('noDataDetail')),
            ),
          ),
        if (app.loading) const LinearProgressIndicator(),

        // ---- route search form (compact)
        const SearchForm(compact: true),

        // ---- quick actions
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          _Quick(Icons.home, app.t('takeMeHome'), () => _takeMeHome(app)),
          _Quick(Icons.near_me, app.t('nearestStation'), () => _nearest(app)),
          _Quick(Icons.wb_twilight, app.t('firstTrain'), () => openMenu(context, MenuItem.firstTrain)),
          _Quick(Icons.nightlight_round, app.t('lastTrain'), () => openMenu(context, MenuItem.lastTrain)),
          _Quick(Icons.mic, app.pick('音声', 'Voice'), () => _voice(app)),
          for (final m in app.settings.shortcuts)
            if (m != MenuItem.lastTrain && m != MenuItem.firstTrain)
              _Quick(menuIcon(m), app.settings.ja ? m.ja : m.en, () => openMenu(context, m)),
        ]),

        // ---- saved destinations
        if (app.routes.isNotEmpty) ...[
          SectionTitle('保存した行き先', 'Saved destinations'),
          for (final r in app.routes.take(5))
            NeonCard(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              onTap: () {
                app.draft.update((d) {
                  d.from = r.fromId;
                  d.to = r.toId;
                  d.mode = SearchMode.departNow;
                });
                Navigator.push(context, MaterialPageRoute(builder: (_) => const RouteResultsScreen()));
              },
              child: ListTile(
                dense: true,
                leading: const Icon(Icons.bookmark_outline),
                title: Text('${app.stationName(r.fromId)} → ${app.stationName(r.toId)}'),
                trailing: const Icon(Icons.chevron_right),
              ),
            ),
        ],

        // ---- relevant disruptions
        SectionTitle('運行情報', 'Disruptions',
            trailing: TextButton(
                onPressed: () => openMenu(context, MenuItem.disruptions), child: Text(app.pick('すべて', 'All')))),
        if (!app.settings.liveData)
          Text(app.pick('ライブ情報はオフです', 'Live data is turned off'), style: Theme.of(context).textTheme.bodySmall)
        else if (app.lastLiveFetch == null)
          Text(app.pick('下に引いて更新', 'Pull down to refresh'), style: Theme.of(context).textTheme.bodySmall)
        else if (alerts.isEmpty)
          Text(app.t('noDelayInfoNotNormal'), style: Theme.of(context).textTheme.bodySmall)
        else
          for (final a in alerts)
            NeonCard(
              color: n.status(a.condition.status),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  StatusBadge(a.effectiveStatus(DateTime.now().toUtc()), compact: true),
                  const SizedBox(width: 8),
                  Expanded(child: Text(app.lineName(a.lineId), style: const TextStyle(fontWeight: FontWeight.bold))),
                ]),
                const SizedBox(height: 4),
                Text(a.textJa, maxLines: 3, overflow: TextOverflow.ellipsis),
              ]),
            ),
        if (app.weatherNotices.isNotEmpty) ...[
          SectionTitle('気象情報（運行情報とは別）', 'Weather (separate from rail status)'),
          for (final w in app.weatherNotices.take(2))
            NeonCard(
              color: n.status(DataStatus.estimated),
              child: Text('${w.title}\n${w.summary}', maxLines: 4, overflow: TextOverflow.ellipsis),
            ),
        ],
      ]),
    );
  }
}

class _Quick extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _Quick(this.icon, this.label, this.onTap);
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(onPressed: onTap, icon: Icon(icon), label: Text(label));
}
