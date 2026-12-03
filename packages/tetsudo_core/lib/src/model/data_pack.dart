/// Offline data pack format (§20). Produced by tools/build_dataset.py (from
/// N02 + Wikidata + licensed GTFS) or by on-device GTFS import.
library;

import '../time/jst.dart';
import 'network.dart';
import 'status.dart';
import 'timetable.dart';

class PackMeta {
  final String id; // e.g. 'hokkaido', 'nationwide-stations', 'user:feed1'
  final String titleJa, titleEn;
  final Region? region;
  final String version; // e.g. '2026.12.03'
  final DateTime builtAt;
  final JstDate? validUntil; // dataset expiration
  final List<Provenance> sources;
  final int formatVersion;
  final bool redistributable;

  const PackMeta({
    required this.id,
    required this.titleJa,
    required this.titleEn,
    this.region,
    required this.version,
    required this.builtAt,
    this.validUntil,
    this.sources = const [],
    this.formatVersion = 1,
    this.redistributable = false,
  });

  bool isExpired(JstDate today) => validUntil != null && today.compareTo(validUntil!) > 0;

  Map<String, Object?> toJson() => {
        'id': id,
        'ja': titleJa,
        'en': titleEn,
        if (region != null) 'region': region!.name,
        'version': version,
        'built': builtAt.toIso8601String(),
        if (validUntil != null) 'validUntil': validUntil!.iso,
        'sources': [for (final s in sources) s.toJson()],
        'format': formatVersion,
        'redist': redistributable,
      };

  factory PackMeta.fromJson(Map<String, Object?> j) => PackMeta(
        id: j['id'] as String,
        titleJa: j['ja'] as String? ?? '',
        titleEn: j['en'] as String? ?? '',
        region: j['region'] != null ? Region.byName(j['region'] as String) : null,
        version: j['version'] as String? ?? '0',
        builtAt: DateTime.parse(j['built'] as String),
        validUntil: j['validUntil'] != null ? JstDate.parseIso(j['validUntil'] as String) : null,
        sources: [
          for (final s in (j['sources'] as List? ?? const []))
            Provenance.fromJson((s as Map).cast<String, Object?>())
        ],
        formatVersion: j['format'] as int? ?? 1,
        redistributable: j['redist'] as bool? ?? false,
      );
}

class DataPack {
  static const int supportedFormat = 1;
  final PackMeta meta;
  final List<Operator> operators;
  final List<Line> lines;
  final List<Station> stations;
  final Timetable? timetable;

  const DataPack({
    required this.meta,
    this.operators = const [],
    this.lines = const [],
    this.stations = const [],
    this.timetable,
  });

  Map<String, Object?> toJson() => {
        'meta': meta.toJson(),
        'operators': [for (final o in operators) o.toJson()],
        'lines': [for (final l in lines) l.toJson()],
        'stations': [for (final s in stations) s.toJson()],
        if (timetable != null) 'timetable': timetable!.toJson(),
      };

  /// Validates structure before accepting a downloaded pack (§31).
  factory DataPack.fromJson(Map<String, Object?> j) {
    final meta = PackMeta.fromJson((j['meta'] as Map).cast<String, Object?>());
    if (meta.formatVersion > supportedFormat) {
      throw FormatException('Pack format ${meta.formatVersion} is newer than this app supports');
    }
    final stations = [
      for (final s in (j['stations'] as List? ?? const []))
        Station.fromJson((s as Map).cast<String, Object?>())
    ];
    if (stations.length > 200000) throw const FormatException('Pack has implausibly many stations');
    return DataPack(
      meta: meta,
      operators: [
        for (final o in (j['operators'] as List? ?? const []))
          Operator.fromJson((o as Map).cast<String, Object?>())
      ],
      lines: [
        for (final l in (j['lines'] as List? ?? const []))
          Line.fromJson((l as Map).cast<String, Object?>())
      ],
      stations: stations,
      timetable: j['timetable'] != null
          ? Timetable.fromJson((j['timetable'] as Map).cast<String, Object?>())
          : null,
    );
  }
}
