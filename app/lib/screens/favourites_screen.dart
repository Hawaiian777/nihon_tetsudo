import 'package:flutter/material.dart';
import 'package:tetsudo_core/tetsudo_core.dart';

import '../state/app_state.dart';
import '../widgets/common.dart';
import '../widgets/journey_card.dart';
import '../widgets/station_name.dart';
import 'journey_detail_screen.dart';
import 'route_search_screen.dart';
import 'station_screen.dart';

/// Favourites, planned journeys and history (§18, §27).
class FavouritesScreen extends StatelessWidget {
  final int initialTab;
  final bool embedded;
  const FavouritesScreen({super.key, this.initialTab = 0, this.embedded = false});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final bar = TabBar(tabs: [
      Tab(text: app.pick('お気に入り', 'Favourites')),
      Tab(text: app.pick('予定', 'Planned')),
      Tab(text: app.pick('履歴', 'History')),
    ]);
    const body = TabBarView(children: [_FavTab(), _JourneyList(history: false), _JourneyList(history: true)]);
    return DefaultTabController(
      length: 3,
      initialIndex: initialTab,
      child: embedded
          ? Column(children: [bar, const Expanded(child: body)])
          : Scaffold(appBar: AppBar(title: Text(app.t('favourites')), bottom: bar), body: body),
    );
  }
}

class _FavTab extends StatelessWidget {
  const _FavTab();
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.settings;
    return ListView(padding: const EdgeInsets.all(12), children: [
      SectionTitle('自宅の駅', 'Home station'),
      if (s.homeStationId != null)
        NeonCard(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StationScreen(stationId: s.homeStationId!))),
          child: Row(children: [const Icon(Icons.home), const SizedBox(width: 8), Expanded(child: StationNameView(s.homeStationId!, size: 18))]),
        )
      else
        Text(app.pick('駅のページから「自宅の駅に設定」できます', 'Set it from any station page'), style: Theme.of(context).textTheme.bodySmall),
      SectionTitle('お気に入りの駅', 'Favourite stations'),
      if (s.favouriteStations.isEmpty) Text('—', style: Theme.of(context).textTheme.bodySmall),
      ReorderableListView(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        buildDefaultDragHandles: true,
        onReorder: (a, b) {
          final l = [...s.favouriteStations];
          final x = l.removeAt(a);
          l.insert(b > a ? b - 1 : b, x);
          app.updateSettings(s.copyWith(favouriteStations: l));
        },
        children: [
          for (final id in s.favouriteStations)
            ListTile(
              key: ValueKey(id),
              title: StationNameView(id, size: 16),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StationScreen(stationId: id))),
              trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => app.toggleFavouriteStation(id)),
            ),
        ],
      ),
      SectionTitle('よく使う経路', 'Frequent routes'),
      for (final r in app.routes)
        ListTile(
          title: Text(r.name),
          subtitle: Text('${r.uses}×'),
          onTap: () {
            app.draft.update((d) {
              d.from = r.fromId;
              d.to = r.toId;
            });
            Navigator.push(context, MaterialPageRoute(builder: (_) => const RouteResultsScreen()));
          },
          trailing: IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () {
              app.routes.remove(r);
              app.persistRoutes();
            },
          ),
        ),
      if (s.favouriteServices.isNotEmpty) ...[
        SectionTitle('お気に入りの列車', 'Favourite services'),
        Wrap(spacing: 6, children: [for (final n in s.favouriteServices) Chip(label: Text(n))]),
      ],
    ]);
  }
}

class _JourneyList extends StatefulWidget {
  final bool history;
  const _JourneyList({required this.history});
  @override
  State<_JourneyList> createState() => _JourneyListState();
}

class _JourneyListState extends State<_JourneyList> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final src = widget.history ? app.history : app.journeys;
    final items = src.where((j) => _q.isEmpty || j.name.contains(_q) || Kana.searchKey(j.name).contains(Kana.searchKey(_q))).toList();
    Future<void> persist() => widget.history ? app.persistHistory() : app.persistJourneys();
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: TextField(
          decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: app.t('search')),
          onChanged: (v) => setState(() => _q = v),
        ),
      ),
      if (widget.history && !app.settings.keepHistory)
        Text(app.pick('履歴の保存はオフです', 'History is turned off'), style: Theme.of(context).textTheme.bodySmall),
      Expanded(
        child: ReorderableListView(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          onReorder: (a, b) {
            if (_q.isNotEmpty) return;
            final x = src.removeAt(a);
            src.insert(b > a ? b - 1 : b, x);
            persist();
          },
          children: [
            for (final s in items)
              Dismissible(
                key: ValueKey(s.id),
                direction: DismissDirection.endToStart,
                background: Container(alignment: Alignment.centerRight, padding: const EdgeInsets.all(16), child: const Icon(Icons.delete)),
                onDismissed: (_) {
                  src.remove(s);
                  persist();
                },
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(s.name, style: const TextStyle(fontWeight: FontWeight.bold))),
                    Text('${s.journey.serviceDate.iso}（${s.journey.serviceDate.weekdayJa}）'),
                    IconButton(
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      onPressed: () async {
                        final c = TextEditingController(text: s.name);
                        final v = await showDialog<String>(
                          context: context,
                          builder: (_) => AlertDialog(
                            content: TextField(controller: c),
                            actions: [TextButton(onPressed: () => Navigator.pop(context, c.text), child: Text(app.t('save')))],
                          ),
                        );
                        if (v != null && v.isNotEmpty) {
                          s.name = v;
                          await persist();
                        }
                      },
                    ),
                  ]),
                  JourneyCard(s.journey,
                      onTap: () => openJourney(context, s.journey)),
                ]),
              ),
          ],
        ),
      ),
    ]);
  }
}
