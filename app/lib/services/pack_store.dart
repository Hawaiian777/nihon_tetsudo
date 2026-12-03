import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tetsudo_core/tetsudo_core.dart';

import 'file_store.dart';

/// Where the data packs built by CI are published. Override at build time:
///   flutter build apk --dart-define=DATA_BASE_URL=https://github.com/<you>/<repo>/releases/download/data-latest/
const String dataBaseUrl = String.fromEnvironment('DATA_BASE_URL', defaultValue: '');

/// Entry from packs.json (remote) or an installed pack record.
class PackInfo {
  final String id, file, titleJa, titleEn, version;
  final String? region, sha256, validUntil, source; // source: download | import | bundled
  final int bytes;
  final DateTime? installedAt;
  final bool redistributable;
  const PackInfo({
    required this.id,
    required this.file,
    required this.titleJa,
    required this.titleEn,
    required this.version,
    this.region,
    this.sha256,
    this.validUntil,
    this.source,
    this.bytes = 0,
    this.installedAt,
    this.redistributable = true,
  });

  bool get isExpired =>
      validUntil != null && JstDate.today().compareTo(JstDate.parseIso(validUntil!)) > 0;

  Map<String, Object?> toJson() => {
        'id': id, 'file': file, 'ja': titleJa, 'en': titleEn, 'version': version, 'region': region,
        'sha256': sha256, 'validUntil': validUntil, 'source': source, 'bytes': bytes,
        'installed': installedAt?.toIso8601String(), 'redist': redistributable,
      };

  factory PackInfo.fromJson(Map<String, Object?> j) => PackInfo(
        id: j['id'] as String,
        file: j['file'] as String,
        titleJa: j['ja'] as String? ?? j['id'] as String,
        titleEn: j['en'] as String? ?? j['id'] as String,
        version: j['version'] as String? ?? '?',
        region: j['region'] as String?,
        sha256: j['sha256'] as String?,
        validUntil: j['validUntil'] as String?,
        source: j['source'] as String?,
        bytes: (j['bytes'] as num?)?.toInt() ?? 0,
        installedAt: j['installed'] != null ? DateTime.tryParse(j['installed'] as String) : null,
        redistributable: j['redist'] as bool? ?? true,
      );
}

DataPack decodePackBytes(Uint8List gz) {
  if (gz.length > 400 * 1024 * 1024) throw const FormatException('Pack too large');
  final raw = gz.length > 2 && gz[0] == 0x1f && gz[1] == 0x8b ? GZipDecoder().decodeBytes(gz) : gz;
  return DataPack.fromJson((jsonDecode(utf8.decode(raw)) as Map).cast<String, Object?>());
}

Uint8List encodePackBytes(DataPack p) =>
    Uint8List.fromList(GZipEncoder().encode(utf8.encode(jsonEncode(p.toJson())))!);

class PackStore {
  final FileStore files = FileStore.create();
  static const _key = 'installedPacks.v1';
  List<PackInfo> installed = [];

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw != null) {
      installed = [
        for (final e in jsonDecode(raw) as List) PackInfo.fromJson((e as Map).cast<String, Object?>())
      ];
    }
    // Bundled packs (CI may embed e.g. Hokkaidō for out-of-the-box offline use).
    try {
      final idx = jsonDecode(await rootBundle.loadString('assets/data/packs.json')) as Map;
      for (final p in (idx['packs'] as List? ?? const [])) {
        final info = PackInfo.fromJson((p as Map).cast<String, Object?>());
        if (!installed.any((i) => i.id == info.id)) {
          installed.add(PackInfo(
            id: info.id, file: info.file, titleJa: info.titleJa, titleEn: info.titleEn,
            version: info.version, region: info.region, sha256: info.sha256,
            validUntil: info.validUntil, bytes: info.bytes, source: 'bundled',
          ));
        }
      }
    } catch (_) {
      // No bundled packs in this build.
    }
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode([for (final p in installed) p.toJson()]));
  }

  Future<Uint8List?> bytesOf(PackInfo p) async {
    if (p.source == 'bundled') {
      final d = await rootBundle.load('assets/data/${p.file}');
      return d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes);
    }
    return files.read(p.file);
  }

  Future<List<DataPack>> loadAll() async {
    final out = <DataPack>[];
    for (final p in installed) {
      final b = await bytesOf(p);
      if (b == null) continue;
      try {
        out.add(await compute(decodePackBytes, b));
      } catch (e) {
        debugPrint('Pack ${p.id} failed to load: $e');
      }
    }
    return out;
  }

  Uri? get _base {
    if (dataBaseUrl.isNotEmpty) return Uri.parse(dataBaseUrl);
    if (kIsWeb) return Uri.base.resolve('data/');
    return null;
  }

  bool get hasRemote => _base != null;

  /// Remote catalogue (packs.json) — no network call unless the user asks.
  Future<List<PackInfo>> remoteIndex() async {
    final base = _base;
    if (base == null) return const [];
    final r = await http.get(base.resolve('packs.json')).timeout(const Duration(seconds: 30));
    if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
    final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
    return [for (final p in j['packs'] as List) PackInfo.fromJson((p as Map).cast<String, Object?>())];
  }

  /// Downloads, verifies (SHA-256 + structure) and installs a pack (§31).
  Future<void> download(PackInfo p, {void Function(double)? progress}) async {
    final base = _base!;
    final req = http.Request('GET', base.resolve(p.file));
    final resp = await http.Client().send(req).timeout(const Duration(minutes: 2));
    if (resp.statusCode != 200) throw Exception('HTTP ${resp.statusCode}');
    final total = resp.contentLength ?? p.bytes;
    final chunks = BytesBuilder(copy: false);
    await for (final c in resp.stream) {
      chunks.add(c);
      if (chunks.length > 400 * 1024 * 1024) throw Exception('Download too large');
      if (total > 0) progress?.call(chunks.length / total);
    }
    final bytes = chunks.takeBytes();
    if (p.sha256 != null && sha256.convert(bytes).toString() != p.sha256) {
      throw Exception('Checksum mismatch — download rejected');
    }
    await compute(decodePackBytes, bytes); // validate before replacing
    await files.write(p.file, bytes);
    installed.removeWhere((i) => i.id == p.id);
    installed.add(PackInfo(
      id: p.id, file: p.file, titleJa: p.titleJa, titleEn: p.titleEn, version: p.version,
      region: p.region, sha256: p.sha256, validUntil: p.validUntil, bytes: bytes.length,
      source: 'download', installedAt: DateTime.now(),
    ));
    await _persist();
  }

  Future<void> installLocal(DataPack pack) async {
    final bytes = encodePackBytes(pack);
    final file = 'pack-${pack.meta.id.replaceAll(':', '-')}.json.gz';
    await files.write(file, bytes);
    installed.removeWhere((i) => i.id == pack.meta.id);
    installed.add(PackInfo(
      id: pack.meta.id, file: file, titleJa: pack.meta.titleJa, titleEn: pack.meta.titleEn,
      version: pack.meta.version, validUntil: pack.meta.validUntil?.iso, bytes: bytes.length,
      source: 'import', installedAt: DateTime.now(), redistributable: pack.meta.redistributable,
    ));
    await _persist();
  }

  Future<void> remove(PackInfo p) async {
    if (p.source != 'bundled') await files.delete(p.file);
    installed.removeWhere((i) => i.id == p.id);
    await _persist();
  }

  /// Removes packs past their validity date (§20).
  Future<int> removeExpired() async {
    final old = installed.where((p) => p.isExpired && p.source != 'bundled').toList();
    for (final p in old) {
      await remove(p);
    }
    return old.length;
  }
}
