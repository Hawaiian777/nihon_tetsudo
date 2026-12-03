import 'package:tetsudo_core/tetsudo_core.dart';

/// Independently colourable interface elements (§3).
enum ColorKey {
  borders('枠線', 'Borders', 0xFF39FF14),
  menuIcons('メニューアイコン', 'Menu icons', 0xFF39FF14),
  menuText('メニュー文字', 'Menu text', 0xFFFFFFFF),
  stationNames('駅名', 'Station names', 0xFFFFFFFF),
  railwayLines('路線', 'Railway lines', 0xFF39FF14),
  departureTimes('発車時刻', 'Departure times', 0xFF39FF14),
  arrivalTimes('到着時刻', 'Arrival times', 0xFF00FFFF),
  clocks('時計', 'Clocks', 0xFF39FF14),
  notifications('通知', 'Notification indicators', 0xFFFF6EC7),
  statusBar('ステータスバー', 'Status bar', 0xFF39FF14),
  routeInfo('経路情報', 'Route information', 0xFFE0E0E0),
  selected('選択中', 'Selected items', 0xFF00FFFF),
  buttons('ボタン', 'Buttons', 0xFF39FF14),
  fastest('最速', 'Fastest highlight', 0xFF39FF14),
  cheapest('最安', 'Cheapest highlight', 0xFFFFFF33),
  simplest('乗換最少', 'Simplest highlight', 0xFF00FFFF);

  final String ja, en;
  final int defaultArgb;
  const ColorKey(this.ja, this.en, this.defaultArgb);
}

/// The neon spectrum offered as presets (§3).
const Map<String, int> neonPresets = {
  'Neon green': 0xFF39FF14,
  'Neon red': 0xFFFF3131,
  'Neon orange': 0xFFFF9933,
  'Neon yellow': 0xFFFFFF33,
  'Neon blue': 0xFF1F51FF,
  'Neon cyan': 0xFF00FFFF,
  'Neon turquoise': 0xFF08E8DE,
  'Neon purple': 0xFFBC13FE,
  'Neon violet': 0xFF8F00FF,
  'Neon pink': 0xFFFF6EC7,
  'Neon magenta': 0xFFFF00FF,
  'White': 0xFFFFFFFF,
};

enum UiSize {
  compact('コンパクト', 'Compact', 0.85),
  standard('標準', 'Standard', 1.0),
  large('大', 'Large', 1.2),
  extraLarge('特大', 'Extra Large', 1.45),
  gigantic('超特大', 'Gigantic', 1.8);

  final String ja, en;
  final double scale;
  const UiSize(this.ja, this.en, this.scale);
}

enum StatusBarMode { expanded, minimized, hidden }

/// Main menu sections (§28).
enum MenuItem {
  home('ホーム', 'Home'),
  routeSearch('経路検索', 'Route Search'),
  firstTrain('始発', 'First Train'),
  lastTrain('終電', 'Last Train'),
  departures('発車案内', 'Departure Boards'),
  arrivals('到着案内', 'Arrival Boards'),
  map('路線図', 'Railway Map'),
  disruptions('運行情報', 'Live Disruptions'),
  categories('列車種別', 'Train Categories'),
  shinkansen('新幹線', 'Shinkansen'),
  airport('空港アクセス', 'Airport Trains'),
  sleeper('寝台列車', 'Sleeper Trains'),
  stations('駅', 'Stations'),
  nearby('近くの駅', 'Nearby Stations'),
  favourites('お気に入り', 'Favourites'),
  planned('予定の旅程', 'Planned Journeys'),
  history('履歴', 'Journey History'),
  tickets('きっぷコレクション', 'Ticket Collection'),
  offline('オフラインデータ', 'Offline Downloads'),
  settings('設定', 'Settings');

  final String ja, en;
  const MenuItem(this.ja, this.en);
}

class NotificationPrefs {
  final Set<String> enabled; // keys from NotificationKind.name
  final List<int> reminderMinutes;
  final bool sound, vibration;
  const NotificationPrefs({
    this.enabled = const {
      'departure', 'delay', 'cancellation', 'platform', 'transfer', 'approaching',
      'lastTrain', 'missed', 'alternative', 'suspension', 'weather'
    },
    this.reminderMinutes = const [10],
    this.sound = true,
    this.vibration = true,
  });

  Map<String, Object?> toJson() =>
      {'e': enabled.toList(), 'r': reminderMinutes, 's': sound, 'v': vibration};
  factory NotificationPrefs.fromJson(Map<String, Object?> j) => NotificationPrefs(
        enabled: {for (final e in (j['e'] as List? ?? const [])) e as String},
        reminderMinutes: [for (final e in (j['r'] as List? ?? const [10])) e as int],
        sound: j['s'] as bool? ?? true,
        vibration: j['v'] as bool? ?? true,
      );
}

class TicketPrefs {
  final TicketStyle? forcedStyle;
  final bool animations, decorations, landscape, useAsJourneyScreen, keepAwake;
  final double animationSpeed; // 0.25 .. 2
  final double jaSize, kanaSize, romajiSize; // multipliers
  final String completionIcon; // 'check' | 'stamp' | 'star' | 'sakura'
  final String density; // 'compact' | 'normal' | 'detailed'
  const TicketPrefs({
    this.forcedStyle,
    this.animations = true,
    this.decorations = true,
    this.landscape = false,
    this.useAsJourneyScreen = false,
    this.keepAwake = false,
    this.animationSpeed = 1,
    this.jaSize = 1,
    this.kanaSize = 1,
    this.romajiSize = 1,
    this.completionIcon = 'check',
    this.density = 'normal',
  });

  TicketPrefs copyWith({
    TicketStyle? forcedStyle,
    bool clearStyle = false,
    bool? animations,
    bool? decorations,
    bool? landscape,
    bool? useAsJourneyScreen,
    bool? keepAwake,
    double? animationSpeed,
    double? jaSize,
    double? kanaSize,
    double? romajiSize,
    String? completionIcon,
    String? density,
  }) =>
      TicketPrefs(
        forcedStyle: clearStyle ? null : (forcedStyle ?? this.forcedStyle),
        animations: animations ?? this.animations,
        decorations: decorations ?? this.decorations,
        landscape: landscape ?? this.landscape,
        useAsJourneyScreen: useAsJourneyScreen ?? this.useAsJourneyScreen,
        keepAwake: keepAwake ?? this.keepAwake,
        animationSpeed: animationSpeed ?? this.animationSpeed,
        jaSize: jaSize ?? this.jaSize,
        kanaSize: kanaSize ?? this.kanaSize,
        romajiSize: romajiSize ?? this.romajiSize,
        completionIcon: completionIcon ?? this.completionIcon,
        density: density ?? this.density,
      );

  Map<String, Object?> toJson() => {
        'style': forcedStyle?.name,
        'anim': animations,
        'deco': decorations,
        'land': landscape,
        'primary': useAsJourneyScreen,
        'awake': keepAwake,
        'speed': animationSpeed,
        'ja': jaSize,
        'kana': kanaSize,
        'romaji': romajiSize,
        'icon': completionIcon,
        'density': density,
      };

  factory TicketPrefs.fromJson(Map<String, Object?> j) => TicketPrefs(
        forcedStyle: TicketStyle.values.where((s) => s.name == j['style']).firstOrNull,
        animations: j['anim'] as bool? ?? true,
        decorations: j['deco'] as bool? ?? true,
        landscape: j['land'] as bool? ?? false,
        useAsJourneyScreen: j['primary'] as bool? ?? false,
        keepAwake: j['awake'] as bool? ?? false,
        animationSpeed: (j['speed'] as num?)?.toDouble() ?? 1,
        jaSize: (j['ja'] as num?)?.toDouble() ?? 1,
        kanaSize: (j['kana'] as num?)?.toDouble() ?? 1,
        romajiSize: (j['romaji'] as num?)?.toDouble() ?? 1,
        completionIcon: j['icon'] as String? ?? 'check',
        density: j['density'] as String? ?? 'normal',
      );
}

/// All user settings. Immutable; updated with [copyWith] and persisted as JSON.
class Settings {
  final String language; // 'en' | 'ja' | 'zh-Hant' | 'ko' | 'vi'
  final UiSize size;
  final Map<ColorKey, int> colors;
  final Map<DataStatus, int> statusColors;
  final bool rainbow;
  final double glow, borderWidth, brightness, animation;
  final bool showKanji, showKana, showRomaji, showEnglish;
  final bool officialLineColors;
  final int minTransferMin;
  final int bigStationExtraMin;
  final int maxWalkMin;
  final String? homeStationId;
  final ServiceFilter filter;
  final Map<String, ServiceFilter> savedFilters;
  final List<MenuItem> menuOrder;
  final Set<MenuItem> hiddenMenu;
  final List<MenuItem> shortcuts;
  final StatusBarMode statusBar;
  final bool sideNav;
  final NotificationPrefs notifications;
  final TicketPrefs ticket;
  final String? passengerName;
  final bool wifiOnlyDownloads, autoUpdateData, liveData, onlineStationLookup, keepHistory;
  final String basemapUrl; // optional raster tile template, empty = off
  final List<String> favouriteStations, favouriteLines, favouriteServices, preferredOperators;
  final Set<TrainCategory> preferredCategories;

  const Settings({
    this.language = 'en',
    this.size = UiSize.standard,
    this.colors = const {},
    this.statusColors = const {},
    this.rainbow = false,
    this.glow = 0.6,
    this.borderWidth = 1.5,
    this.brightness = 1.0,
    this.animation = 0.7,
    this.showKanji = true,
    this.showKana = true,
    this.showRomaji = true,
    this.showEnglish = false,
    this.officialLineColors = true,
    this.minTransferMin = 2,
    this.bigStationExtraMin = 3,
    this.maxWalkMin = 15,
    this.homeStationId,
    this.filter = ServiceFilter.none,
    this.savedFilters = const {},
    this.menuOrder = MenuItem.values,
    this.hiddenMenu = const {},
    this.shortcuts = const [MenuItem.routeSearch, MenuItem.lastTrain, MenuItem.nearby, MenuItem.tickets],
    this.statusBar = StatusBarMode.expanded,
    this.sideNav = true,
    this.notifications = const NotificationPrefs(),
    this.ticket = const TicketPrefs(),
    this.passengerName,
    this.wifiOnlyDownloads = true,
    this.autoUpdateData = true,
    this.liveData = true,
    this.onlineStationLookup = false,
    this.keepHistory = true,
    this.basemapUrl = '',
    this.favouriteStations = const [],
    this.favouriteLines = const [],
    this.favouriteServices = const [],
    this.preferredOperators = const [],
    this.preferredCategories = const {},
  });

  int color(ColorKey k) => colors[k] ?? k.defaultArgb;
  int statusColor(DataStatus s) => statusColors[s] ?? s.defaultArgb;
  bool get ja => language == 'ja';

  Settings copyWith({
    String? language,
    UiSize? size,
    Map<ColorKey, int>? colors,
    Map<DataStatus, int>? statusColors,
    bool? rainbow,
    double? glow,
    double? borderWidth,
    double? brightness,
    double? animation,
    bool? showKanji,
    bool? showKana,
    bool? showRomaji,
    bool? showEnglish,
    bool? officialLineColors,
    int? minTransferMin,
    int? bigStationExtraMin,
    int? maxWalkMin,
    String? homeStationId,
    bool clearHome = false,
    ServiceFilter? filter,
    Map<String, ServiceFilter>? savedFilters,
    List<MenuItem>? menuOrder,
    Set<MenuItem>? hiddenMenu,
    List<MenuItem>? shortcuts,
    StatusBarMode? statusBar,
    bool? sideNav,
    NotificationPrefs? notifications,
    TicketPrefs? ticket,
    String? passengerName,
    bool? wifiOnlyDownloads,
    bool? autoUpdateData,
    bool? liveData,
    bool? onlineStationLookup,
    bool? keepHistory,
    String? basemapUrl,
    List<String>? favouriteStations,
    List<String>? favouriteLines,
    List<String>? favouriteServices,
    List<String>? preferredOperators,
    Set<TrainCategory>? preferredCategories,
  }) =>
      Settings(
        language: language ?? this.language,
        size: size ?? this.size,
        colors: colors ?? this.colors,
        statusColors: statusColors ?? this.statusColors,
        rainbow: rainbow ?? this.rainbow,
        glow: glow ?? this.glow,
        borderWidth: borderWidth ?? this.borderWidth,
        brightness: brightness ?? this.brightness,
        animation: animation ?? this.animation,
        showKanji: showKanji ?? this.showKanji,
        showKana: showKana ?? this.showKana,
        showRomaji: showRomaji ?? this.showRomaji,
        showEnglish: showEnglish ?? this.showEnglish,
        officialLineColors: officialLineColors ?? this.officialLineColors,
        minTransferMin: minTransferMin ?? this.minTransferMin,
        bigStationExtraMin: bigStationExtraMin ?? this.bigStationExtraMin,
        maxWalkMin: maxWalkMin ?? this.maxWalkMin,
        homeStationId: clearHome ? null : (homeStationId ?? this.homeStationId),
        filter: filter ?? this.filter,
        savedFilters: savedFilters ?? this.savedFilters,
        menuOrder: menuOrder ?? this.menuOrder,
        hiddenMenu: hiddenMenu ?? this.hiddenMenu,
        shortcuts: shortcuts ?? this.shortcuts,
        statusBar: statusBar ?? this.statusBar,
        sideNav: sideNav ?? this.sideNav,
        notifications: notifications ?? this.notifications,
        ticket: ticket ?? this.ticket,
        passengerName: passengerName ?? this.passengerName,
        wifiOnlyDownloads: wifiOnlyDownloads ?? this.wifiOnlyDownloads,
        autoUpdateData: autoUpdateData ?? this.autoUpdateData,
        liveData: liveData ?? this.liveData,
        onlineStationLookup: onlineStationLookup ?? this.onlineStationLookup,
        keepHistory: keepHistory ?? this.keepHistory,
        basemapUrl: basemapUrl ?? this.basemapUrl,
        favouriteStations: favouriteStations ?? this.favouriteStations,
        favouriteLines: favouriteLines ?? this.favouriteLines,
        favouriteServices: favouriteServices ?? this.favouriteServices,
        preferredOperators: preferredOperators ?? this.preferredOperators,
        preferredCategories: preferredCategories ?? this.preferredCategories,
      );

  Map<String, Object?> toJson() => {
        'v': 1,
        'lang': language,
        'size': size.name,
        'colors': {for (final e in colors.entries) e.key.name: e.value},
        'status': {for (final e in statusColors.entries) e.key.name: e.value},
        'rainbow': rainbow,
        'glow': glow,
        'border': borderWidth,
        'bright': brightness,
        'anim': animation,
        'names': [showKanji, showKana, showRomaji, showEnglish],
        'officialColors': officialLineColors,
        'minXfer': minTransferMin,
        'bigXfer': bigStationExtraMin,
        'walk': maxWalkMin,
        'home': homeStationId,
        'filter': filter.toJson(),
        'savedFilters': {for (final e in savedFilters.entries) e.key: e.value.toJson()},
        'menu': menuOrder.map((m) => m.name).toList(),
        'hidden': hiddenMenu.map((m) => m.name).toList(),
        'shortcuts': shortcuts.map((m) => m.name).toList(),
        'statusBar': statusBar.name,
        'sideNav': sideNav,
        'notif': notifications.toJson(),
        'ticket': ticket.toJson(),
        'passenger': passengerName,
        'wifiOnly': wifiOnlyDownloads,
        'autoUpdate': autoUpdateData,
        'live': liveData,
        'onlineLookup': onlineStationLookup,
        'history': keepHistory,
        'basemap': basemapUrl,
        'favStations': favouriteStations,
        'favLines': favouriteLines,
        'favServices': favouriteServices,
        'prefOps': preferredOperators,
        'prefCats': preferredCategories.map((c) => c.name).toList(),
      };

  static T _enum<T extends Enum>(List<T> values, Object? name, T fallback) =>
      values.where((v) => v.name == name).firstOrNull ?? fallback;

  factory Settings.fromJson(Map<String, Object?> j) {
    List<MenuItem> menus(Object? l, List<MenuItem> fb) {
      if (l is! List) return fb;
      final out = <MenuItem>[
        for (final n in l) ...MenuItem.values.where((m) => m.name == n)
      ];
      // New menu items added in later versions are appended (safe migration, §32).
      for (final m in fb) {
        if (!out.contains(m) && identical(fb, MenuItem.values)) out.add(m);
      }
      return out;
    }

    final names = (j['names'] as List?)?.cast<bool>() ?? const [true, true, true, false];
    return Settings(
      language: j['lang'] as String? ?? 'en',
      size: _enum(UiSize.values, j['size'], UiSize.standard),
      colors: {
        for (final e in ((j['colors'] as Map?) ?? const {}).entries)
          for (final k in ColorKey.values.where((k) => k.name == e.key)) k: e.value as int
      },
      statusColors: {
        for (final e in ((j['status'] as Map?) ?? const {}).entries)
          for (final s in DataStatus.values.where((s) => s.name == e.key)) s: e.value as int
      },
      rainbow: j['rainbow'] as bool? ?? false,
      glow: (j['glow'] as num?)?.toDouble() ?? 0.6,
      borderWidth: (j['border'] as num?)?.toDouble() ?? 1.5,
      brightness: (j['bright'] as num?)?.toDouble() ?? 1.0,
      animation: (j['anim'] as num?)?.toDouble() ?? 0.7,
      showKanji: names[0],
      showKana: names[1],
      showRomaji: names[2],
      showEnglish: names[3],
      officialLineColors: j['officialColors'] as bool? ?? true,
      minTransferMin: j['minXfer'] as int? ?? 2,
      bigStationExtraMin: j['bigXfer'] as int? ?? 3,
      maxWalkMin: j['walk'] as int? ?? 15,
      homeStationId: j['home'] as String?,
      filter: j['filter'] != null
          ? ServiceFilter.fromJson((j['filter'] as Map).cast<String, Object?>())
          : ServiceFilter.none,
      savedFilters: {
        for (final e in ((j['savedFilters'] as Map?) ?? const {}).entries)
          e.key as String: ServiceFilter.fromJson((e.value as Map).cast<String, Object?>())
      },
      menuOrder: menus(j['menu'], MenuItem.values),
      hiddenMenu: menus(j['hidden'], const []).toSet(),
      shortcuts: menus(j['shortcuts'], const [MenuItem.routeSearch, MenuItem.lastTrain]),
      statusBar: _enum(StatusBarMode.values, j['statusBar'], StatusBarMode.expanded),
      sideNav: j['sideNav'] as bool? ?? true,
      notifications: j['notif'] != null
          ? NotificationPrefs.fromJson((j['notif'] as Map).cast<String, Object?>())
          : const NotificationPrefs(),
      ticket: j['ticket'] != null
          ? TicketPrefs.fromJson((j['ticket'] as Map).cast<String, Object?>())
          : const TicketPrefs(),
      passengerName: j['passenger'] as String?,
      wifiOnlyDownloads: j['wifiOnly'] as bool? ?? true,
      autoUpdateData: j['autoUpdate'] as bool? ?? true,
      liveData: j['live'] as bool? ?? true,
      onlineStationLookup: j['onlineLookup'] as bool? ?? false,
      keepHistory: j['history'] as bool? ?? true,
      basemapUrl: j['basemap'] as String? ?? '',
      favouriteStations: [for (final s in (j['favStations'] as List? ?? const [])) s as String],
      favouriteLines: [for (final s in (j['favLines'] as List? ?? const [])) s as String],
      favouriteServices: [for (final s in (j['favServices'] as List? ?? const [])) s as String],
      preferredOperators: [for (final s in (j['prefOps'] as List? ?? const [])) s as String],
      preferredCategories: {
        for (final n in (j['prefCats'] as List? ?? const []))
          if (TrainCategory.byName(n as String) != null) TrainCategory.byName(n)!
      },
    );
  }
}
