import 'package:flutter/material.dart';
import 'package:tetsudo_core/tetsudo_core.dart';

import '../services/official_links.dart';
import '../services/platform_services.dart';
import '../state/app_state.dart';
import '../theme/neon_theme.dart';
import '../widgets/common.dart';
import '../widgets/station_name.dart';
import '../widgets/station_picker.dart';
import 'board_screen.dart';
import 'route_search_screen.dart';
import 'station_screen.dart';

enum TrainsTab { filter, named, shinkansen, airport, sleeper }

/// Train categories, named services, Shinkansen, Airport and Sleeper hubs (§5, §16, §25).
class TrainsScreen extends StatelessWidget {
  final TrainsTab initialTab;
  final bool embedded;
  const TrainsScreen({super.key, this.initialTab = TrainsTab.filter, this.embedded = false});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final tabs = [
      Tab(text: app.pick('種別フィルター', 'Categories')),
      Tab(text: app.pick('列車愛称', 'Named trains')),
      Tab(text: app.pick('新幹線', 'Shinkansen')),
      Tab(text: app.pick('空港', 'Airport')),
      Tab(text: app.pick('寝台・夜行', 'Sleeper')),
    ];
    final body = TabBarView(children: const [_FilterTab(), _NamedTab(), _ShinkansenTab(), _AirportTab(), _SleeperTab()]);
    final bar = TabBar(isScrollable: true, tabs: tabs);
    return DefaultTabController(
      length: 5,
      initialIndex: initialTab.index,
      child: embedded
          ? Column(children: [bar, Expanded(child: body)])
          : Scaffold(appBar: AppBar(title: Text(app.t('categories')), bottom: bar), body: body),
    );
  }
}

class _FilterTab extends StatelessWidget {
  const _FilterTab();
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final f = app.settings.filter;
    void set(ServiceFilter nf) => app.updateSettings(app.settings.copyWith(filter: nf));
    return ListView(padding: const EdgeInsets.all(12), children: [
      SegmentedButton<FilterMode>(
        segments: [
          ButtonSegment(value: FilterMode.all, label: Text(app.pick('すべて', 'All'))),
          ButtonSegment(value: FilterMode.include, label: Text(app.pick('含める', 'Include'))),
          ButtonSegment(value: FilterMode.exclude, label: Text(app.pick('除外', 'Exclude'))),
          ButtonSegment(value: FilterMode.only, label: Text(app.pick('のみ', 'Only'))),
        ],
        selected: {f.mode},
        onSelectionChanged: (s) => set(f.copyWith(mode: s.first)),
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 8, children: [
        TextButton(onPressed: () => set(f.copyWith(categories: TrainCategory.values.toSet())), child: Text(app.pick('全選択', 'Select all'))),
        TextButton(onPressed: () => set(f.copyWith(categories: {})), child: Text(app.pick('全解除', 'Deselect all'))),
        TextButton(onPressed: () => set(ServiceFilter.none), child: Text(app.pick('初期化', 'Reset to default'))),
        TextButton(
          onPressed: () async {
            final name = await _askName(context, app);
            if (name != null && name.isNotEmpty) {
              await app.updateSettings(app.settings.copyWith(savedFilters: {...app.settings.savedFilters, name: f}));
            }
          },
          child: Text(app.pick('組み合わせを保存', 'Save combination')),
        ),
      ]),
      for (final c in TrainCategory.values)
        CheckboxListTile(
          dense: true,
          value: f.categories.contains(c),
          title: Text('${c.ja}  ${c.en}'),
          onChanged: (v) => set(f.copyWith(
              mode: f.mode == FilterMode.all ? FilterMode.only : f.mode,
              categories: v! ? {...f.categories, c} : ({...f.categories}..remove(c)))),
        ),
      if (app.settings.savedFilters.isNotEmpty) ...[
        SectionTitle('保存したフィルター', 'Saved filters'),
        for (final e in app.settings.savedFilters.entries)
          ListTile(
            title: Text(e.key),
            subtitle: Text('${e.value.mode.name}: ${e.value.categories.map((c) => c.ja).join('・')}'
                '${e.value.namedServices.isEmpty ? '' : ' / ${e.value.namedServices.join('・')}'}'),
            onTap: () => set(e.value),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () => app.updateSettings(
                  app.settings.copyWith(savedFilters: {...app.settings.savedFilters}..remove(e.key))),
            ),
          ),
      ],
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          app.pick('種別名は事業者ごとに異なります（例：快速急行は急行として扱います）。', 'Terminology differs by operator (e.g. 快速急行 is treated as Express).'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    ]);
  }

  Future<String?> _askName(BuildContext context, AppState app) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(app.pick('名前', 'Name')),
        content: TextField(controller: c, autofocus: true),
        actions: [TextButton(onPressed: () => Navigator.pop(context, c.text), child: Text(app.t('save')))],
      ),
    );
  }
}

Map<String, Set<TrainCategory>> _namedServices(AppState app) {
  final out = <String, Set<TrainCategory>>{};
  for (final t in app.timetable?.trips ?? const <TimetableTrip>[]) {
    if (t.named != null) out.putIfAbsent(t.named!.name, () => {}).addAll(t.tags);
  }
  return out;
}

/// Named services are discovered from installed timetable data, not hard-coded.
class _NamedTab extends StatelessWidget {
  const _NamedTab();
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final named = _namedServices(app);
    final sel = app.settings.filter.namedServices;
    void set(Set<String> s) => app.updateSettings(app.settings.copyWith(filter: app.settings.filter.copyWith(namedServices: s)));
    if (named.isEmpty) {
      return EmptyState(Icons.train, app.pick('列車愛称データなし', 'No named services in installed data'),
          app.pick('時刻表データを導入すると、ここに列車愛称が表示されます。', 'Named trains appear here once timetable data is installed.'));
    }
    final names = named.keys.toList()..sort();
    return ListView(padding: const EdgeInsets.all(12), children: [
      Text(app.pick('選択した愛称の列車だけを検索・表示します（同じ種別の他の列車は除外）。',
          'Only the selected named services are searched and shown (other trains of the same category are excluded).')),
      if (sel.isNotEmpty) TextButton(onPressed: () => set({}), child: Text(app.pick('解除', 'Clear'))),
      for (final n in names)
        CheckboxListTile(
          value: sel.contains(n),
          title: Text(n),
          subtitle: Text(named[n]!.map((c) => c.ja).join('・')),
          secondary: IconButton(
            icon: Icon(app.settings.favouriteServices.contains(n) ? Icons.star : Icons.star_border),
            onPressed: () {
              final f = [...app.settings.favouriteServices];
              if (!f.remove(n)) f.add(n);
              app.updateSettings(app.settings.copyWith(favouriteServices: f));
            },
          ),
          onChanged: (v) => set(v! ? {...sel, n} : ({...sel}..remove(n))),
        ),
    ]);
  }
}

class _ShinkansenTab extends StatelessWidget {
  const _ShinkansenTab();
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final named = _namedServices(app).entries.where((e) => e.value.contains(TrainCategory.shinkansen)).map((e) => e.key).toList()..sort();
    final stations = app.stations.stations.where((s) => s.lineIds.any((l) => app.lineName(l).contains('新幹線'))).toList();
    return ListView(padding: const EdgeInsets.all(12), children: [
      FilledButton.icon(
        icon: const Icon(Icons.speed),
        label: Text(app.pick('新幹線のみで経路検索', 'Search Shinkansen-only routes')),
        onPressed: () {
          app.draft.update((d) => d.presets
            ..clear()
            ..add(SearchPreset.shinkansenOnly));
          Navigator.push(context, MaterialPageRoute(builder: (_) => const RouteSearchScreen()));
        },
      ),
      if (named.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(app.pick('導入済みデータに新幹線の時刻表はありません。JR各社は無料の公開時刻表データを提供していません。',
              'No Shinkansen timetable in installed data. JR companies do not publish free open timetable data.')),
        )
      else ...[
        SectionTitle('列車', 'Services'),
        Wrap(spacing: 6, children: [for (final n in named) Chip(label: Text(n))]),
      ],
      SectionTitle('新幹線の駅', 'Shinkansen stations'),
      for (final s in stations.take(200))
        ListTile(
          title: StationNameView(s.id, size: 16),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StationScreen(stationId: s.id))),
        ),
      for (final k in ['jr-hokkaido', 'jr-east', 'jr-central', 'jr-west', 'jr-kyushu'])
        if (officialLinks[k]?.reservation != null)
          ListTile(
            leading: const Icon(Icons.open_in_new),
            title: Text('${officialLinks[k]!.nameJa} ${app.pick('予約', 'reservations')}'),
            onTap: () => openUrl(officialLinks[k]!.reservation!),
          ),
    ]);
  }
}

/// Airport railway mode (§25).
class _AirportTab extends StatefulWidget {
  const _AirportTab();
  @override
  State<_AirportTab> createState() => _AirportTabState();
}

class _AirportTabState extends State<_AirportTab> {
  static const airports = [
    ('新千歳空港', 'New Chitose Airport', ['新千歳空港']),
    ('羽田空港', 'Haneda Airport', ['羽田空港第1・第2ターミナル', '羽田空港第3ターミナル', '羽田空港']),
    ('成田空港', 'Narita Airport', ['成田空港', '空港第2ビル']),
    ('関西国際空港', 'Kansai International Airport', ['関西空港']),
    ('中部国際空港', 'Chūbu Centrair', ['中部国際空港']),
    ('福岡空港', 'Fukuoka Airport', ['福岡空港']),
  ];
  int _airport = 0;
  TimeOfDay? _flight;
  int _allowance = 40;
  String? _dest;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final a = airports[_airport];
    final stationIds = [
      for (final name in a.$3)
        ...app.stations.search(name, limit: 3).where((h) => normalizeStationName(h.station.name.kanji) == name).map((h) => h.station.id)
    ];
    return ListView(padding: const EdgeInsets.all(12), children: [
      DropdownButton<int>(
        value: _airport,
        isExpanded: true,
        items: [for (var i = 0; i < airports.length; i++) DropdownMenuItem(value: i, child: Text('${airports[i].$1}  ${airports[i].$2}'))],
        onChanged: (v) => setState(() => _airport = v!),
      ),
      if (stationIds.isEmpty)
        Text(app.pick('この空港の駅はまだ導入データにありません', 'Airport station not in installed data yet'))
      else
        for (final id in stationIds)
          NeonCard(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BoardScreen(stationId: id))),
            child: Row(children: [
              const Icon(Icons.flight_land),
              const SizedBox(width: 8),
              Expanded(child: StationNameView(id, size: 18)),
              const Icon(Icons.departure_board),
            ]),
          ),
      SectionTitle('到着便から乗れる列車', 'Trains after your flight'),
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            icon: const Icon(Icons.flight),
            label: Text(_flight == null ? app.pick('到着予定時刻', 'Flight arrival time') : _flight!.format(context)),
            onPressed: () async {
              final t = await showTimePicker(context: context, initialTime: TimeOfDay.now());
              if (t != null) setState(() => _flight = t);
            },
          ),
        ),
      ]),
      Row(children: [
        Expanded(child: Text(app.pick('入国・税関・手荷物の余裕: $_allowance分', 'Immigration/customs/baggage allowance: $_allowance min'))),
        IconButton(icon: const Icon(Icons.remove), onPressed: () => setState(() => _allowance = (_allowance - 5).clamp(0, 180))),
        IconButton(icon: const Icon(Icons.add), onPressed: () => setState(() => _allowance = (_allowance + 5).clamp(0, 180))),
      ]),
      OutlinedButton.icon(
        icon: const Icon(Icons.place),
        label: Text(_dest == null ? app.t('to') : app.stationName(_dest!)),
        onPressed: () async {
          final id = await pickStation(context);
          if (id != null) setState(() => _dest = id);
        },
      ),
      const SizedBox(height: 6),
      FilledButton(
        onPressed: (_flight == null || _dest == null || stationIds.isEmpty)
            ? null
            : () {
                final t = _flight!.hour * 3600 + _flight!.minute * 60 + _allowance * 60;
                app.draft.update((d) {
                  d.from = stationIds.first;
                  d.to = _dest;
                  d.mode = SearchMode.departAt;
                  d.date = JstDate.today();
                  d.timeSec = t;
                });
                Navigator.push(context, MaterialPageRoute(builder: (_) => const RouteResultsScreen()));
              },
        child: Text(app.pick('乗れる列車を探す', 'Find reachable trains')),
      ),
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: stationIds.isEmpty
            ? null
            : () {
                app.draft.update((d) {
                  d.from = stationIds.first;
                  d.presets
                    ..clear()
                    ..add(SearchPreset.airportOnly);
                });
                Navigator.push(context, MaterialPageRoute(builder: (_) => const RouteSearchScreen()));
              },
        child: Text(app.pick('空港連絡列車のみで検索', 'Airport trains only')),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(app.pick('ターミナル情報・予約要否は各空港・鉄道会社の公式情報をご確認ください。',
            'Check terminal details and reservation requirements on the official airport/operator sites.'),
            style: Theme.of(context).textTheme.bodySmall),
      ),
    ]);
  }
}

/// Overnight trains (§16). Only services present in installed, current data
/// are listed — nothing historical or invented.
class _SleeperTab extends StatelessWidget {
  const _SleeperTab();
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final trips = (app.timetable?.trips ?? const <TimetableTrip>[])
        .where((t) => t.tags.contains(TrainCategory.sleeper) || t.tags.contains(TrainCategory.overnight))
        .toList();
    final n = Neon(app.settings);
    return ListView(padding: const EdgeInsets.all(12), children: [
      if (trips.isEmpty) ...[
        EmptyState(Icons.bedtime_outlined, app.pick('寝台列車の時刻表データなし', 'No sleeper timetable data installed'),
            app.pick('サンライズ瀬戸・出雲などはJR西日本・JR東海の公式サイトでご確認ください。',
                'For services such as Sunrise Seto / Izumo, check the official JR West / JR Central sites.')),
        ListTile(
          leading: const Icon(Icons.open_in_new),
          title: Text(app.pick('JR西日本（予約 e5489）', 'JR West reservations (e5489)')),
          onTap: () => openUrl(officialLinks['jr-west']!.reservation!),
        ),
      ] else
        for (final t in trips)
          NeonCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t.named?.toString() ?? t.shortName, style: TextStyle(fontSize: 18 * n.scale, fontWeight: FontWeight.bold)),
              Text('${app.stationName(t.stops.first.stationId)} ${ServiceTime.hhmm(t.stops.first.dep)} → '
                  '${app.stationName(t.stops.last.stationId)} ${ServiceTime.hhmm(t.stops.last.arr)}'
                  '${t.stops.last.arr >= 86400 ? app.pick('（翌日）', ' (next day)') : ''}'),
              Text(app.pick('寝台・座席の種類と料金：データなし（公式サイトで確認）', 'Accommodation types & charges: no data (check official site)'),
                  style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
    ]);
  }
}
