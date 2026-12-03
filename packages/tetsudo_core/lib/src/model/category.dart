/// Railway service categories (§5), with operator-specific terminology mapping.
library;

enum TrainCategory {
  shinkansen('新幹線', 'Shinkansen'),
  limitedExpress('特急', 'Limited Express'),
  express('急行', 'Express'),
  rapid('快速', 'Rapid'),
  specialRapid('特別快速', 'Special Rapid'),
  newRapid('新快速', 'Special Rapid Service'),
  commuterRapid('通勤快速', 'Commuter Rapid'),
  semiExpress('準急', 'Semi-Express'),
  sectionRapid('区間快速', 'Section Rapid'),
  local('普通', 'Local'),
  allStations('各駅停車', 'All-Stations Service'),
  sleeper('寝台列車', 'Sleeper Train'),
  overnight('夜行列車', 'Overnight Train'),
  sightseeing('観光列車', 'Sightseeing Train'),
  subway('地下鉄', 'Subway'),
  monorail('モノレール', 'Monorail'),
  tram('路面電車', 'Tram'),
  airport('空港連絡列車', 'Airport Railway Service');

  final String ja, en;
  const TrainCategory(this.ja, this.en);

  static TrainCategory? byName(String n) {
    for (final c in values) {
      if (c.name == n) return c;
    }
    return null;
  }

  /// Categories that never charge a surcharge by themselves.
  bool get isStoppingService =>
      this == local || this == allStations || this == subway || this == tram;
}

/// Classifies a trip into one *primary* category plus *tags* (a trip can be
/// both 特急 and 寝台列車, or 快速 and 空港連絡列車).
///
/// Order matters: longer, more specific terms are tested first so that
/// 特別快速 is not mistaken for 快速, 快速急行 (Kintetsu) maps to Express, etc.
class CategoryClassifier {
  /// Operator-specific overrides: operatorId → {raw term → category}.
  /// Lets e.g. Keikyū's エアポート急行 or Odakyū's 快速急行 map correctly.
  final Map<String, Map<String, TrainCategory>> operatorOverrides;

  const CategoryClassifier({this.operatorOverrides = const {}});

  static const List<(String, TrainCategory)> _terms = [
    ('新幹線', TrainCategory.shinkansen),
    ('寝台特急', TrainCategory.limitedExpress),
    ('特別快速', TrainCategory.specialRapid),
    ('新快速', TrainCategory.newRapid),
    ('通勤快速', TrainCategory.commuterRapid),
    ('区間快速', TrainCategory.sectionRapid),
    ('快速急行', TrainCategory.express),
    ('通勤特急', TrainCategory.limitedExpress),
    ('快速特急', TrainCategory.limitedExpress),
    ('特急', TrainCategory.limitedExpress),
    ('準急', TrainCategory.semiExpress),
    ('急行', TrainCategory.express),
    ('快速', TrainCategory.rapid),
    ('各駅停車', TrainCategory.allStations),
    ('各停', TrainCategory.allStations),
    ('普通', TrainCategory.local),
    ('Limited Express', TrainCategory.limitedExpress),
    ('Special Rapid', TrainCategory.specialRapid),
    ('Rapid', TrainCategory.rapid),
    ('Express', TrainCategory.express),
    ('Local', TrainCategory.local),
  ];

  /// [routeType] is the GTFS route_type (basic or extended).
  ClassifiedService classify({
    required int routeType,
    String operatorId = '',
    String routeName = '',
    String tripName = '',
    String headsign = '',
  }) {
    final text = '$tripName $routeName $headsign';
    final tags = <TrainCategory>{};
    TrainCategory? primary;

    final overrides = operatorOverrides[operatorId];
    if (overrides != null) {
      for (final e in overrides.entries) {
        if (text.contains(e.key)) {
          primary = e.value;
          break;
        }
      }
    }

    // GTFS route_type (incl. extended "Hierarchical Vehicle Types").
    switch (routeType) {
      case 0:
      case 900:
      case 901:
      case 902:
        primary ??= TrainCategory.tram;
      case 1:
      case 401:
      case 402:
        primary ??= TrainCategory.subway;
      case 12:
      case 405:
        primary ??= TrainCategory.monorail;
      case 101:
        primary ??= TrainCategory.shinkansen;
      case 105:
        tags.add(TrainCategory.sleeper);
        tags.add(TrainCategory.overnight);
      case 107:
        tags.add(TrainCategory.sightseeing);
    }

    if (primary == null) {
      for (final (term, cat) in _terms) {
        if (text.contains(term)) {
          primary = cat;
          break;
        }
      }
    }
    primary ??= TrainCategory.local;

    if (text.contains('寝台') || text.contains('サンライズ')) {
      tags.add(TrainCategory.sleeper);
      tags.add(TrainCategory.overnight);
    }
    if (text.contains('夜行')) tags.add(TrainCategory.overnight);
    if (text.contains('エアポート') ||
        text.contains('空港') ||
        text.contains('スカイライナー') ||
        text.contains('成田エクスプレス') ||
        text.contains('はるか') ||
        text.contains('ラピート') ||
        text.contains('ミュースカイ')) {
      tags.add(TrainCategory.airport);
    }
    if (text.contains('SL') || text.contains('観光') || text.contains('トロッコ')) {
      tags.add(TrainCategory.sightseeing);
    }
    tags.add(primary);
    return ClassifiedService(primary, tags, NamedService.extract(tripName, routeName));
  }
}

class ClassifiedService {
  final TrainCategory primary;
  final Set<TrainCategory> tags;
  final NamedService? named;
  const ClassifiedService(this.primary, this.tags, this.named);
}

/// A named train service (列車愛称), e.g. 「ライラック」「快速エアポート」.
class NamedService {
  /// Canonical name without category prefix or number, e.g. `ライラック`.
  final String name;
  /// Train number within the name series (`ライラック3号` → 3), if present.
  final int? number;
  const NamedService(this.name, this.number);

  static final _numberRe = RegExp(r'(\d+)号');
  static final _prefixRe = RegExp(
      r'^(寝台特急|特急|急行|快速|特別快速|新快速|区間快速|通勤快速|準急|普通|Limited Express|Rapid)\s*');

  /// Extracts a named service from GTFS trip_short_name / route name, or
  /// returns null for unnamed (plain 普通/快速) trains.
  static NamedService? extract(String tripName, String routeName) {
    for (final raw in [tripName, routeName]) {
      var s = raw.trim();
      if (s.isEmpty) continue;
      final m = _numberRe.firstMatch(s);
      final num = m != null ? int.tryParse(m.group(1)!) : null;
      if (m != null) s = s.substring(0, m.start);
      final hadPrefix = _prefixRe.hasMatch(s);
      final stripped = s.replaceFirst(_prefixRe, '').trim();
      // 「快速エアポート」 is itself a well-known named service.
      final name = (raw.contains('快速エアポート')) ? '快速エアポート' : stripped;
      if (name.isEmpty) continue;
      if (!hadPrefix && num == null && name == routeName.trim()) {
        // A plain line name like 「函館本線」 is not a named train.
        if (name.endsWith('線')) continue;
      }
      if (name.endsWith('線') || name == '普通' || name == '各駅停車') continue;
      return NamedService(name, num);
    }
    return null;
  }

  @override
  String toString() => number == null ? name : '$name$number号';
}

/// Category filter with include/exclude/only semantics and named-service
/// isolation (§5). Pure value object — persisted as JSON by the app.
class ServiceFilter {
  final FilterMode mode;
  final Set<TrainCategory> categories;
  /// When non-empty, only these named services are allowed (e.g. {'成田エクスプレス'}).
  final Set<String> namedServices;
  final Set<String> excludedOperators;

  const ServiceFilter({
    this.mode = FilterMode.all,
    this.categories = const {},
    this.namedServices = const {},
    this.excludedOperators = const {},
  });

  static const ServiceFilter none = ServiceFilter();

  bool allows({
    required Set<TrainCategory> tags,
    required NamedService? named,
    required String operatorId,
  }) {
    if (excludedOperators.contains(operatorId)) return false;
    if (namedServices.isNotEmpty) {
      if (named == null || !namedServices.contains(named.name)) return false;
    }
    switch (mode) {
      case FilterMode.all:
        return true;
      case FilterMode.include:
      case FilterMode.only:
        return tags.any(categories.contains);
      case FilterMode.exclude:
        return !tags.any(categories.contains);
    }
  }

  ServiceFilter copyWith({
    FilterMode? mode,
    Set<TrainCategory>? categories,
    Set<String>? namedServices,
    Set<String>? excludedOperators,
  }) =>
      ServiceFilter(
        mode: mode ?? this.mode,
        categories: categories ?? this.categories,
        namedServices: namedServices ?? this.namedServices,
        excludedOperators: excludedOperators ?? this.excludedOperators,
      );

  Map<String, Object?> toJson() => {
        'mode': mode.name,
        'categories': categories.map((c) => c.name).toList(),
        'named': namedServices.toList(),
        'exOps': excludedOperators.toList(),
      };

  factory ServiceFilter.fromJson(Map<String, Object?> j) => ServiceFilter(
        mode: FilterMode.values.firstWhere((m) => m.name == j['mode'],
            orElse: () => FilterMode.all),
        categories: {
          for (final n in (j['categories'] as List? ?? const []))
            if (TrainCategory.byName(n as String) != null) TrainCategory.byName(n)!
        },
        namedServices: {for (final n in (j['named'] as List? ?? const [])) n as String},
        excludedOperators: {for (final n in (j['exOps'] as List? ?? const [])) n as String},
      );
}

/// `include` and `only` behave the same for filtering trips; they differ in
/// UI intent (include = "these as well", only = "nothing else").
enum FilterMode { all, include, exclude, only }
