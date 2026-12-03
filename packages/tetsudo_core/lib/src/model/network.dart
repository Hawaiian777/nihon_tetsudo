/// Normalised network model shared by every provider (§22).
library;

import 'dart:math' as math;

enum Region {
  hokkaido('北海道', 'Hokkaidō'),
  tohoku('東北', 'Tōhoku'),
  kanto('関東', 'Kantō'),
  chubu('中部', 'Chūbu'),
  kansai('関西', 'Kansai'),
  chugoku('中国', 'Chūgoku'),
  shikoku('四国', 'Shikoku'),
  kyushu('九州', 'Kyūshū'),
  unknown('不明', 'Unknown');

  final String ja, en;
  const Region(this.ja, this.en);

  static Region byName(String? n) =>
      values.firstWhere((r) => r.name == n, orElse: () => unknown);

  /// Prefecture code (JIS X 0401, 1–47) → region.
  static Region ofPrefecture(int code) {
    if (code == 1) return hokkaido;
    if (code <= 7) return tohoku;
    if (code <= 14) return kanto;
    if (code <= 23) return chubu;
    if (code <= 30) return kansai;
    if (code <= 35) return chugoku;
    if (code <= 39) return shikoku;
    if (code <= 47) return kyushu;
    return unknown;
  }
}

const List<String> prefectureNamesJa = [
  '', '北海道', '青森県', '岩手県', '宮城県', '秋田県', '山形県', '福島県', '茨城県', '栃木県',
  '群馬県', '埼玉県', '千葉県', '東京都', '神奈川県', '新潟県', '富山県', '石川県', '福井県',
  '山梨県', '長野県', '岐阜県', '静岡県', '愛知県', '三重県', '滋賀県', '京都府', '大阪府',
  '兵庫県', '奈良県', '和歌山県', '鳥取県', '島根県', '岡山県', '広島県', '山口県', '徳島県',
  '香川県', '愛媛県', '高知県', '福岡県', '佐賀県', '長崎県', '熊本県', '大分県', '宮崎県',
  '鹿児島県', '沖縄県',
];

class LatLng {
  final double lat, lon;
  const LatLng(this.lat, this.lon);

  /// Great-circle distance in metres.
  double distanceTo(LatLng o) {
    const r = 6371008.8;
    final p1 = lat * math.pi / 180, p2 = o.lat * math.pi / 180;
    final dp = (o.lat - lat) * math.pi / 180, dl = (o.lon - lon) * math.pi / 180;
    final a = math.sin(dp / 2) * math.sin(dp / 2) +
        math.cos(p1) * math.cos(p2) * math.sin(dl / 2) * math.sin(dl / 2);
    return 2 * r * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  List<double> toJson() => [lat, lon];
  static LatLng? fromJson(Object? j) =>
      j is List && j.length == 2 ? LatLng((j[0] as num).toDouble(), (j[1] as num).toDouble()) : null;
}

/// How trustworthy a reading is. Only [verified] readings are shown without
/// a marker; [derived] (e.g. rōmaji transliterated from verified kana) is
/// shown with a small "derived" hint; [missing] shows "reading unavailable".
enum ReadingQuality { verified, derived, missing }

class StationName {
  final String kanji;
  final String? kana; // hiragana
  final String? romaji; // Hepburn with macrons
  final String? english;
  final ReadingQuality kanaQuality;
  final ReadingQuality romajiQuality;

  const StationName({
    required this.kanji,
    this.kana,
    this.romaji,
    this.english,
    this.kanaQuality = ReadingQuality.missing,
    this.romajiQuality = ReadingQuality.missing,
  });

  Map<String, Object?> toJson() => {
        'k': kanji,
        if (kana != null) 'h': kana,
        if (romaji != null) 'r': romaji,
        if (english != null) 'e': english,
        'hq': kanaQuality.index,
        'rq': romajiQuality.index,
      };

  factory StationName.fromJson(Map<String, Object?> j) => StationName(
        kanji: j['k'] as String,
        kana: j['h'] as String?,
        romaji: j['r'] as String?,
        english: j['e'] as String?,
        kanaQuality: ReadingQuality.values[(j['hq'] as int?) ?? 2],
        romajiQuality: ReadingQuality.values[(j['rq'] as int?) ?? 2],
      );
}

class Operator {
  final String id;
  final String nameJa;
  final String? nameEn;
  final String? url;
  final String? icArea; // e.g. 'Kitaca', 'Suica'
  const Operator({required this.id, required this.nameJa, this.nameEn, this.url, this.icArea});

  Map<String, Object?> toJson() =>
      {'id': id, 'ja': nameJa, if (nameEn != null) 'en': nameEn, if (url != null) 'url': url, if (icArea != null) 'ic': icArea};
  factory Operator.fromJson(Map<String, Object?> j) => Operator(
      id: j['id'] as String, nameJa: j['ja'] as String, nameEn: j['en'] as String?,
      url: j['url'] as String?, icArea: j['ic'] as String?);
}

class Line {
  final String id;
  final String operatorId;
  final String nameJa;
  final String? nameEn;
  final int? colorArgb; // official line colour if known
  /// Ordered station ids along the line (may be empty if unknown).
  final List<String> stationIds;
  /// Polylines for drawing (N02 geometry). Each list is one segment.
  final List<List<LatLng>> geometry;

  const Line({
    required this.id,
    required this.operatorId,
    required this.nameJa,
    this.nameEn,
    this.colorArgb,
    this.stationIds = const [],
    this.geometry = const [],
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'op': operatorId,
        'ja': nameJa,
        if (nameEn != null) 'en': nameEn,
        if (colorArgb != null) 'c': colorArgb,
        's': stationIds,
        'g': [for (final seg in geometry) [for (final p in seg) p.toJson()]],
      };

  factory Line.fromJson(Map<String, Object?> j) => Line(
        id: j['id'] as String,
        operatorId: j['op'] as String,
        nameJa: j['ja'] as String,
        nameEn: j['en'] as String?,
        colorArgb: j['c'] as int?,
        stationIds: [for (final s in (j['s'] as List? ?? const [])) s as String],
        geometry: [
          for (final seg in (j['g'] as List? ?? const []))
            [for (final p in seg as List) LatLng.fromJson(p)!]
        ],
      );
}

class Station {
  final String id;
  final StationName name;
  final LatLng? location;
  final List<String> lineIds;
  final List<String> operatorIds;
  final List<String> codes; // station numbering, e.g. ['S15']
  final int? prefecture; // 1–47
  final Region region;
  /// Minimum transfer time within this station, seconds (GTFS transfers or default).
  final int? minTransferSec;
  final String? wikidataId;
  final String? officialUrl;

  const Station({
    required this.id,
    required this.name,
    this.location,
    this.lineIds = const [],
    this.operatorIds = const [],
    this.codes = const [],
    this.prefecture,
    this.region = Region.unknown,
    this.minTransferSec,
    this.wikidataId,
    this.officialUrl,
  });

  bool get isShinkansen => lineIds.any((l) => l.contains('Shinkansen') || l.contains('新幹線'));

  Map<String, Object?> toJson() => {
        'id': id,
        'n': name.toJson(),
        if (location != null) 'll': location!.toJson(),
        'l': lineIds,
        'o': operatorIds,
        if (codes.isNotEmpty) 'c': codes,
        if (prefecture != null) 'p': prefecture,
        'rg': region.name,
        if (minTransferSec != null) 'mt': minTransferSec,
        if (wikidataId != null) 'wd': wikidataId,
        if (officialUrl != null) 'url': officialUrl,
      };

  factory Station.fromJson(Map<String, Object?> j) => Station(
        id: j['id'] as String,
        name: StationName.fromJson((j['n'] as Map).cast<String, Object?>()),
        location: LatLng.fromJson(j['ll']),
        lineIds: [for (final s in (j['l'] as List? ?? const [])) s as String],
        operatorIds: [for (final s in (j['o'] as List? ?? const [])) s as String],
        codes: [for (final s in (j['c'] as List? ?? const [])) s as String],
        prefecture: j['p'] as int?,
        region: Region.byName(j['rg'] as String?),
        minTransferSec: j['mt'] as int?,
        wikidataId: j['wd'] as String?,
        officialUrl: j['url'] as String?,
      );
}
