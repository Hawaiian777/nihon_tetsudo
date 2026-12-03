import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'screens/board_screen.dart';
import 'screens/delays_screen.dart';
import 'screens/favourites_screen.dart';
import 'screens/first_last_screen.dart';
import 'screens/home_screen.dart';
import 'screens/map_screen.dart';
import 'screens/offline_screen.dart';
import 'screens/route_search_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/station_screen.dart';
import 'screens/trains_screen.dart';
import 'state/app_state.dart';
import 'state/settings.dart';
import 'theme/neon_theme.dart';
import 'ticket/ticket_collection_screen.dart';
import 'widgets/station_picker.dart';
import 'widgets/status_bar.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState();
  runApp(AppScope(state: state, child: const NihonTetsudoApp()));
  unawaited(state.init());
}

class NihonTetsudoApp extends StatefulWidget {
  const NihonTetsudoApp({super.key});
  @override
  State<NihonTetsudoApp> createState() => _NihonTetsudoAppState();
}

class _NihonTetsudoAppState extends State<NihonTetsudoApp> {
  Timer? _rainbowTimer;
  double _phase = 0;

  /// Rainbow mode cycles hues ~5×/s — only while enabled (battery, §37.8).
  void _syncRainbow(bool on) {
    if (on && _rainbowTimer == null) {
      _rainbowTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
        setState(() => _phase = (_phase + 0.2 / 12) % 1);
      });
    } else if (!on && _rainbowTimer != null) {
      _rainbowTimer!.cancel();
      _rainbowTimer = null;
    }
  }

  @override
  void dispose() {
    _rainbowTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    _syncRainbow(app.settings.rainbow);
    final neon = Neon(app.settings, rainbowPhase: app.settings.rainbow ? _phase : 0);
    return MaterialApp(
      title: '日本鉄道 Nihon Tetsudō',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(neon),
      locale: app.settings.language == 'zh-Hant'
          ? const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant')
          : Locale(app.settings.language),
      supportedLocales: const [
        Locale('en'),
        Locale('ja'),
        Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
        Locale('ko'),
        Locale('vi'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const Shell(),
    );
  }
}

/// Opens any main-menu section (§28).
void openMenu(BuildContext context, MenuItem m) {
  Widget page;
  switch (m) {
    case MenuItem.home:
      Navigator.of(context).popUntil((r) => r.isFirst);
      return;
    case MenuItem.routeSearch:
      page = const RouteSearchScreen();
    case MenuItem.firstTrain:
      page = const FirstLastScreen(first: true);
    case MenuItem.lastTrain:
      page = const FirstLastScreen(first: false);
    case MenuItem.departures:
      page = const BoardScreen(mode: BoardMode.departures);
    case MenuItem.arrivals:
      page = const BoardScreen(mode: BoardMode.arrivals);
    case MenuItem.map:
      page = const MapScreen();
    case MenuItem.disruptions:
      page = const DelaysScreen();
    case MenuItem.categories:
      page = const TrainsScreen();
    case MenuItem.shinkansen:
      page = const TrainsScreen(initialTab: TrainsTab.shinkansen);
    case MenuItem.airport:
      page = const TrainsScreen(initialTab: TrainsTab.airport);
    case MenuItem.sleeper:
      page = const TrainsScreen(initialTab: TrainsTab.sleeper);
    case MenuItem.stations:
      pickStation(context).then((id) {
        if (id != null && context.mounted) {
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => StationScreen(stationId: id)));
        }
      });
      return;
    case MenuItem.nearby:
      page = const NearbyScreen();
    case MenuItem.favourites:
      page = const FavouritesScreen();
    case MenuItem.planned:
      page = const FavouritesScreen(initialTab: 1);
    case MenuItem.history:
      page = const FavouritesScreen(initialTab: 2);
    case MenuItem.tickets:
      page = const TicketCollectionScreen();
    case MenuItem.offline:
      page = const OfflineScreen();
    case MenuItem.settings:
      page = const SettingsScreen();
  }
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
}

IconData menuIcon(MenuItem m) => switch (m) {
      MenuItem.home => Icons.home_outlined,
      MenuItem.routeSearch => Icons.alt_route,
      MenuItem.firstTrain => Icons.wb_twilight,
      MenuItem.lastTrain => Icons.nightlight_round,
      MenuItem.departures => Icons.departure_board,
      MenuItem.arrivals => Icons.login,
      MenuItem.map => Icons.map_outlined,
      MenuItem.disruptions => Icons.warning_amber,
      MenuItem.categories => Icons.filter_alt_outlined,
      MenuItem.shinkansen => Icons.speed,
      MenuItem.airport => Icons.flight,
      MenuItem.sleeper => Icons.bedtime_outlined,
      MenuItem.stations => Icons.place_outlined,
      MenuItem.nearby => Icons.near_me_outlined,
      MenuItem.favourites => Icons.star_border,
      MenuItem.planned => Icons.event_note,
      MenuItem.history => Icons.history,
      MenuItem.tickets => Icons.confirmation_number_outlined,
      MenuItem.offline => Icons.download_for_offline_outlined,
      MenuItem.settings => Icons.settings_outlined,
    };

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;

  static const _tabs = [MenuItem.home, MenuItem.categories, MenuItem.map, MenuItem.disruptions, MenuItem.favourites];

  Widget _page(int i) => switch (i) {
        0 => const HomeScreen(),
        1 => const TrainsScreen(embedded: true),
        2 => const MapScreen(embedded: true),
        3 => const DelaysScreen(embedded: true),
        _ => const FavouritesScreen(embedded: true),
      };

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.settings;
    final wide = MediaQuery.sizeOf(context).width >= 840;
    final menu = [for (final m in s.menuOrder) if (!s.hiddenMenu.contains(m)) m];
    final labels = [app.t('home'), app.t('trains'), app.t('map'), app.t('delays'), app.t('favourites')];
    final icons = [Icons.home_outlined, Icons.train_outlined, Icons.map_outlined, Icons.warning_amber, Icons.star_border];

    final body = Column(children: [
      const NeonStatusBar(),
      Expanded(child: IndexedStack(index: _tab, children: [for (var i = 0; i < 5; i++) _page(i)])),
    ]);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        title: const _AppTitle(),
        actions: [
          IconButton(
            tooltip: app.t('search'),
            icon: const Icon(Icons.search),
            onPressed: () => openMenu(context, MenuItem.stations),
          ),
          PopupMenuButton<UiSize>(
            tooltip: app.t('size'),
            icon: const Icon(Icons.format_size),
            onSelected: (v) => app.updateSettings(s.copyWith(size: v)),
            itemBuilder: (_) => [
              for (final u in UiSize.values)
                CheckedPopupMenuItem(value: u, checked: u == s.size, child: Text(s.ja ? u.ja : u.en)),
            ],
          ),
        ],
      ),
      drawer: wide && s.sideNav ? null : Drawer(child: _MenuList(menu)),
      body: wide && s.sideNav
          ? Row(children: [
              SizedBox(width: 230, child: _MenuList(menu, onTab: (i) => setState(() => _tab = i))),
              VerticalDivider(width: 1, color: Neon(s).border),
              Expanded(child: body),
            ])
          : body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) {
          setState(() => _tab = i);
          app.liveWanted = i == 3;
        },
        destinations: [
          for (var i = 0; i < 5; i++) NavigationDestination(icon: Icon(icons[i]), label: labels[i]),
        ],
      ),
    );
  }
}

class _AppTitle extends StatelessWidget {
  const _AppTitle();
  @override
  Widget build(BuildContext context) {
    final n = Neon(AppScope.of(context).settings);
    return Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
      Text('日本鉄道',
          style: TextStyle(fontSize: 22 * n.scale, fontWeight: FontWeight.w900, color: n.border,
              shadows: [Shadow(color: n.border, blurRadius: 12 * n.s.glow)])),
      const SizedBox(width: 6),
      Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('にほんてつどう', style: TextStyle(fontSize: 10 * n.scale, color: n.text)),
          Text('Nihon Tetsudō', style: TextStyle(fontSize: 8 * n.scale, color: n.dim)),
        ]),
      ),
    ]);
  }
}

class _MenuList extends StatelessWidget {
  final List<MenuItem> items;
  final void Function(int tab)? onTab;
  const _MenuList(this.items, {this.onTab});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return SafeArea(
      child: ListView(children: [
        const Padding(padding: EdgeInsets.all(16), child: _AppTitle()),
        for (final m in items)
          ListTile(
            leading: Icon(menuIcon(m)),
            title: Text(app.settings.ja ? m.ja : m.en),
            onTap: () {
              if (Scaffold.maybeOf(context)?.isDrawerOpen ?? false) Navigator.pop(context);
              final tab = _ShellState._tabs.indexOf(m);
              if (tab >= 0 && onTab != null) {
                onTab!(tab);
              } else {
                openMenu(context, m);
              }
            },
          ),
      ]),
    );
  }
}
