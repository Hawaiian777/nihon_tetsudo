import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tetsudo_core/tetsudo_core.dart';

import '../l10n/strings.dart';
import '../services/official_links.dart';
import '../services/pack_store.dart';
import '../services/platform_services.dart';
import 'search_draft.dart';
import 'settings.dart';

class SavedJourney {
  final String id;
  String name;
  final Journey journey;
  final DateTime created;
  SavedJourney(this.id, this.name, this.journey, this.created);
  Map<String, Object?> toJson() =>
      {'id': id, 'name': name, 'j': JourneyCodec.encode(journey), 'c': created.toIso8601String()};
  factory SavedJourney.fromJson(Map<String, Object?> m) => SavedJourney(
      m['id'] as String, m['name'] as String,
      JourneyCodec.decode((m['j'] as Map).cast<String, Object?>()), DateTime.parse(m['c'] as String));
}

class SavedRoute {
  final String fromId, toId;
  String name;
  int uses;
  SavedRoute(this.fromId, this.toId, this.name, [this.uses = 0]);
  Map<String, Object?> toJson() => {'f': fromId, 't': toId, 'n': name, 'u': uses};
  factory SavedRoute.fromJson(Map<String, Object?> m) =>
      SavedRoute(m['f'] as String, m['t'] as String, m['n'] as String, m['u'] as int? ?? 0);
}

/// Single source of truth for the app (simple ChangeNotifier; no framework).
class AppState extends ChangeNotifier {
  Settings settings = const Settings();
  final PackStore packs = PackStore();
  final LocationService location = LocationService();
  final VoiceService voice = VoiceService();
  final NotificationService notifier = NotificationService();
  final BatteryService battery = BatteryService();
  final SearchDraft draft = SearchDraft();

  // ---- network data
  List<DataPack> loadedPacks = [];
  StationIndex stations = StationIndex(const []);
  Map<String, Line> lines = {};
  Map<String, Operator> operators = {};
  Timetable? timetable;
  JourneyPlanner? planner;
  List<String> mergeConflicts = [];
  bool loading = true;
  String? loadError;

  // ---- live
  final ProviderRegistry registry = ProviderRegistry();
  JmaWeatherProvider? weather;
  List<LineStatus> lineStatuses = [];
  List<WeatherNotice> weatherNotices = [];
  LiveSnapshot live = LiveSnapshot.empty;
  DateTime? lastLiveFetch;
  bool? online; // null = unknown
  Timer? _liveTimer;

  // ---- user data
  List<SavedJourney> journeys = [];
  List<SavedJourney> history = [];
  List<SavedRoute> routes = [];
  List<PersonalTicket> tickets = [];
  bool monitoring = false; // Passenger Mode active

  String t(String key) => translate(settings.language, key);
  String pick(String ja, String en) => settings.ja ? ja : en;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final raw = prefs.getString('settings.v1');
      if (raw != null) settings = Settings.fromJson((jsonDecode(raw) as Map).cast<String, Object?>());
    } catch (e) {
      debugPrint('settings reset: $e');
    }
    List<T> list<T>(String key, T Function(Map<String, Object?>) f) {
      try {
        final raw = prefs.getString(key);
        if (raw == null) return [];
        return [for (final e in jsonDecode(raw) as List) f((e as Map).cast<String, Object?>())];
      } catch (e) {
        debugPrint('$key unreadable: $e');
        return [];
      }
    }

    journeys = list('journeys.v1', SavedJourney.fromJson);
    history = list('history.v1', SavedJourney.fromJson);
    routes = list('routes.v1', SavedRoute.fromJson);
    tickets = list('tickets.v1', PersonalTicket.fromJson);
    await notifier.init();
    await reloadData();
    await configureLive();
  }

  // ------------------------------------------------------------ data packs
  Future<void> reloadData() async {
    loading = true;
    notifyListeners();
    try {
      await packs.load();
      if (settings.autoUpdateData) await packs.removeExpired();
      loadedPacks = await packs.loadAll();
      _buildNetwork();
      loadError = null;
    } catch (e) {
      loadError = '$e';
    }
    loading = false;
    notifyListeners();
  }

  void _buildNetwork() {
    // Station-only packs (N02/Wikidata) first so they become canonical ids.
    final ordered = [...loadedPacks]..sort((a, b) => (a.timetable == null ? 0 : 1).compareTo(b.timetable == null ? 0 : 1));
    final merger = StationMerger();
    final (merged, alias) = merger.merge([for (final p in ordered) p.stations]);
    mergeConflicts = merger.conflicts;
    lines = {for (final p in ordered) for (final l in p.lines) l.id: l};
    operators = {
      for (final p in ordered)
        for (final o in p.operators)
          o.id: Operator(id: o.id, nameJa: o.nameJa, nameEn: o.nameEn, url: o.url,
              icArea: o.icArea ?? icAreaForOperatorName(o.nameJa))
    };
    stations = StationIndex(merged);
    final tts = [for (final p in ordered) if (p.timetable != null) p.timetable!.remap(alias)];
    timetable = tts.isEmpty ? null : Timetable.merge('all', tts);
    _rebuildPlanner();
  }

  void _rebuildPlanner() {
    final tt = timetable;
    if (tt == null) {
      planner = null;
      return;
    }
    planner = JourneyPlanner(
      tt,
      defaults: RouterOptions(
        defaultMinTransferSec: 120,
        userMinTransferSec: settings.minTransferMin * 60,
        bigStationExtraSec: settings.bigStationExtraMin * 60,
        maxWalkSec: settings.maxWalkMin * 60,
        filter: settings.filter,
      ),
      stationLineCount: {for (final s in stations.stations) s.id: s.lineIds.length},
    );
  }

  bool get hasTimetables => planner != null;
  bool get hasStations => stations.stations.isNotEmpty;

  bool hasTimetableFor(String stationId) => planner?.coveredStations.contains(stationId) ?? false;

  Station? station(String? id) => id == null ? null : stations.byId[id];

  String stationName(String id) {
    final s = station(id);
    if (s == null) return id.split(':').last;
    if (!settings.ja && s.name.romaji != null) return s.name.romaji!;
    return s.name.kanji;
  }

  String operatorName(String id) {
    final o = operators[id];
    if (o == null) return id.split(':').last;
    return settings.ja ? o.nameJa : (o.nameEn ?? o.nameJa);
  }

  String lineName(String id) {
    final l = lines[id];
    return l == null ? id.split(':').last : (settings.ja ? l.nameJa : (l.nameEn ?? l.nameJa));
  }

  // ------------------------------------------------------------ settings
  Future<void> updateSettings(Settings s) async {
    final needPlanner = s.minTransferMin != settings.minTransferMin ||
        s.bigStationExtraMin != settings.bigStationExtraMin ||
        s.maxWalkMin != settings.maxWalkMin ||
        s.filter.toJson().toString() != settings.filter.toJson().toString();
    final needLive = s.liveData != settings.liveData;
    settings = s;
    if (needPlanner) _rebuildPlanner();
    if (needLive) await configureLive();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('settings.v1', jsonEncode(s.toJson()));
  }

  Future<void> toggleFavouriteStation(String id) async {
    final f = [...settings.favouriteStations];
    if (f.contains(id)) {
      f.remove(id);
    } else {
      f.add(id);
    }
    await updateSettings(settings.copyWith(favouriteStations: f));
  }

  // ------------------------------------------------------------ live
  Future<void> configureLive() async {
    _liveTimer?.cancel();
    registry.providers.clear();
    if (!settings.liveData) {
      lineStatuses = [];
      live = LiveSnapshot.empty;
      notifyListeners();
      return;
    }
    final key = await Credentials.odptKey();
    registry.register(OdptStatusProvider(OdptClient(httpGet, consumerKey: key)));
    weather = JmaWeatherProvider(httpGet);
    _liveTimer = Timer.periodic(const Duration(minutes: 3), (_) {
      if (monitoring || _liveWanted) refreshLive();
    });
  }

  bool _liveWanted = false;
  set liveWanted(bool v) {
    _liveWanted = v;
    if (v && (lastLiveFetch == null || DateTime.now().difference(lastLiveFetch!).inMinutes >= 2)) {
      refreshLive();
    }
  }

  Future<void> refreshLive() async {
    if (!settings.liveData) return;
    try {
      lineStatuses = await registry.lineStatus();
      final snap = await registry.trips();
      live = snap;
      online = registry.lastErrors.length < registry.providers.length || registry.providers.isEmpty;
      lastLiveFetch = DateTime.now();
    } catch (_) {
      online = false;
    }
    try {
      weatherNotices = await weather?.warnings() ?? [];
    } catch (_) {}
    notifyListeners();
  }

  int get activeAlerts => lineStatuses
      .where((s) => s.condition != LineCondition.normal && s.condition != LineCondition.unknown)
      .length;

  // ------------------------------------------------------------ journeys
  Future<void> _saveList(String key, List<Object?> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, jsonEncode(items));
  }

  Future<void> saveJourney(Journey j, {String? name}) async {
    journeys.insert(0, SavedJourney(DateTime.now().microsecondsSinceEpoch.toString(),
        name ?? '${stationName(j.originId)} → ${stationName(j.destinationId)}', j, DateTime.now()));
    await _saveList('journeys.v1', [for (final s in journeys) s.toJson()]);
    notifyListeners();
  }

  Future<void> persistJourneys() async {
    await _saveList('journeys.v1', [for (final s in journeys) s.toJson()]);
    notifyListeners();
  }

  Future<void> addHistory(Journey j) async {
    if (!settings.keepHistory) return;
    history.insert(0, SavedJourney(DateTime.now().microsecondsSinceEpoch.toString(),
        '${stationName(j.originId)} → ${stationName(j.destinationId)}', j, DateTime.now()));
    if (history.length > 300) history = history.sublist(0, 300);
    await _saveList('history.v1', [for (final s in history) s.toJson()]);
    notifyListeners();
  }

  Future<void> persistHistory() async {
    await _saveList('history.v1', [for (final s in history) s.toJson()]);
    notifyListeners();
  }

  Future<void> rememberRoute(String from, String to) async {
    final r = routes.where((r) => r.fromId == from && r.toId == to).firstOrNull;
    if (r != null) {
      r.uses++;
    } else {
      routes.add(SavedRoute(from, to, '${stationName(from)} → ${stationName(to)}', 1));
    }
    routes.sort((a, b) => b.uses.compareTo(a.uses));
    await _saveList('routes.v1', [for (final r in routes) r.toJson()]);
  }

  Future<void> persistRoutes() async {
    await _saveList('routes.v1', [for (final r in routes) r.toJson()]);
    notifyListeners();
  }

  // ------------------------------------------------------------ tickets
  Future<PersonalTicket> createTicket(Journey j) async {
    final t = PersonalTicket.create(j, passengerName: settings.passengerName);
    if (settings.ticket.forcedStyle != null) t.style = settings.ticket.forcedStyle!;
    tickets.insert(0, t);
    await persistTickets();
    return t;
  }

  Future<void> persistTickets() async {
    await _saveList('tickets.v1', [for (final t in tickets) t.toJson()]);
    notifyListeners();
  }

  // ------------------------------------------------------------ fares
  FareBreakdown fareFor(Journey j) =>
      FareCalculator(timetable?.fares ?? FareTable.empty, source: timetable?.source).calculate(j);

  int? fareValue(Journey j) => fareFor(j).total.value;

  // ------------------------------------------------------------ backup
  Map<String, Object?> exportBackup() => {
        'app': 'nihon_tetsudo',
        'format': 1,
        'exported': DateTime.now().toUtc().toIso8601String(),
        'settings': settings.toJson(),
        'journeys': [for (final s in journeys) s.toJson()],
        'history': [for (final s in history) s.toJson()],
        'routes': [for (final r in routes) r.toJson()],
        'tickets': [for (final t in tickets) t.toJson()],
      };

  /// Imports a backup; merges by id so nothing existing is erased (§32).
  Future<void> importBackup(Map<String, Object?> b) async {
    if (b['app'] != 'nihon_tetsudo') throw const FormatException('Not a 日本鉄道 backup');
    if (b['settings'] != null) {
      await updateSettings(Settings.fromJson((b['settings'] as Map).cast<String, Object?>()));
    }
    List<Map<String, Object?>> maps(String k) =>
        [for (final e in (b[k] as List? ?? const [])) (e as Map).cast<String, Object?>()];
    for (final m in maps('journeys')) {
      final s = SavedJourney.fromJson(m);
      if (!journeys.any((x) => x.id == s.id)) journeys.add(s);
    }
    for (final m in maps('history')) {
      final s = SavedJourney.fromJson(m);
      if (!history.any((x) => x.id == s.id)) history.add(s);
    }
    for (final m in maps('routes')) {
      final r = SavedRoute.fromJson(m);
      if (!routes.any((x) => x.fromId == r.fromId && x.toId == r.toId)) routes.add(r);
    }
    for (final m in maps('tickets')) {
      final t = PersonalTicket.fromJson(m);
      if (!tickets.any((x) => x.reference == t.reference)) tickets.add(t);
    }
    await persistJourneys();
    await persistHistory();
    await persistRoutes();
    await persistTickets();
  }

  /// Automatic local backup snapshot (kept separately from live data).
  Future<void> autoBackup() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('backup.auto', jsonEncode(exportBackup()));
    await prefs.setString('backup.auto.at', DateTime.now().toIso8601String());
  }

  @override
  void dispose() {
    _liveTimer?.cancel();
    super.dispose();
  }
}

/// Exposes [AppState] to the widget tree.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  static AppState read(BuildContext context) =>
      (context.getElementForInheritedWidgetOfExactType<AppScope>()!.widget as AppScope).notifier!;
}
