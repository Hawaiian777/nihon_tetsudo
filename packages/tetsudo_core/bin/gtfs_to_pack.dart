// Converts an unzipped, legitimately licensed GTFS/GTFS-JP feed into an
// offline timetable pack (format 1).
//
//   dart run tetsudo_core:gtfs_to_pack --dir feed/ --id toyama-tram \
//     --attribution "富山地方鉄道 (CC BY 4.0)" --licence "CC BY 4.0" \
//     --redistributable --out dist/data/pack-gtfs-toyama-tram.json.gz
//
// Only pass --redistributable when the feed's licence allows redistribution.
import 'dart:convert';
import 'dart:io';

import 'package:tetsudo_core/tetsudo_core.dart';

void main(List<String> args) {
  final a = _parse(args);
  final dir = a['dir'];
  final id = a['id'];
  final out = a['out'];
  if (dir == null || id == null || out == null) {
    stderr.writeln('usage: gtfs_to_pack --dir <gtfs dir> --id <feed id> --out <file.json.gz> '
        '[--attribution TEXT] [--licence TEXT] [--redistributable] [--valid-days N]');
    exit(64);
  }
  final files = <String, String>{};
  for (final f in Directory(dir).listSync().whereType<File>()) {
    final name = f.uri.pathSegments.last;
    if (!name.endsWith('.txt')) continue;
    if (f.lengthSync() > 2 * 1024 * 1024 * 1024) {
      stderr.writeln('Refusing oversized file $name');
      exit(65);
    }
    files[name] = f.readAsStringSync();
  }
  final redist = a.containsKey('redistributable');
  final res = const GtfsImporter().import(files,
      feedId: id,
      attribution: a['attribution'] ?? id,
      licence: a['licence'],
      redistributable: redist,
      fetchedAt: DateTime.now().toUtc());
  final (from, to) = res.timetable.calendar.coverage;
  final validDays = int.tryParse(a['valid-days'] ?? '');
  final pack = DataPack(
    meta: PackMeta(
      id: 'gtfs-$id',
      titleJa: '時刻表: $id',
      titleEn: 'Timetable: $id',
      version: DateTime.now().toUtc().toIso8601String().substring(0, 10).replaceAll('-', '.'),
      builtAt: DateTime.now().toUtc(),
      validUntil: validDays != null ? JstDate.today().addDays(validDays) : to,
      sources: [res.timetable.source],
      redistributable: redist,
    ),
    operators: res.operators,
    lines: res.lines,
    stations: res.stations,
    timetable: res.timetable,
  );
  final bytes = gzip.encode(utf8.encode(jsonEncode(pack.toJson())));
  File(out).writeAsBytesSync(bytes);
  stdout.writeln('Wrote $out: ${res.stations.length} stations, ${res.timetable.trips.length} trains, '
      'service ${from?.iso ?? '?'} → ${to?.iso ?? '?'}, ${bytes.length ~/ 1024} KiB');
  for (final w in res.warnings) {
    stdout.writeln('warning: $w');
  }
}

Map<String, String> _parse(List<String> args) {
  final m = <String, String>{};
  for (var i = 0; i < args.length; i++) {
    final k = args[i];
    if (!k.startsWith('--')) continue;
    final key = k.substring(2);
    if (i + 1 < args.length && !args[i + 1].startsWith('--')) {
      m[key] = args[++i];
    } else {
      m[key] = 'true';
    }
  }
  return m;
}
