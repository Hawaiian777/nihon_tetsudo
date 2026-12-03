import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'file_store.dart';

FileStore createStore() => _IoStore();

class _IoStore implements FileStore {
  Directory? _dir;

  Future<Directory> _d() async {
    if (_dir != null) return _dir!;
    final base = await getApplicationSupportDirectory();
    final d = Directory('${base.path}${Platform.pathSeparator}packs');
    if (!d.existsSync()) d.createSync(recursive: true);
    return _dir = d;
  }

  String _safe(String name) => name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');

  @override
  bool get persistent => true;

  @override
  Future<Uint8List?> read(String name) async {
    final f = File('${(await _d()).path}${Platform.pathSeparator}${_safe(name)}');
    return f.existsSync() ? f.readAsBytes() : null;
  }

  @override
  Future<void> write(String name, Uint8List bytes) async {
    final d = await _d();
    final tmp = File('${d.path}${Platform.pathSeparator}${_safe(name)}.part');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename('${d.path}${Platform.pathSeparator}${_safe(name)}'); // atomic replace
  }

  @override
  Future<void> delete(String name) async {
    final f = File('${(await _d()).path}${Platform.pathSeparator}${_safe(name)}');
    if (f.existsSync()) await f.delete();
  }

  @override
  Future<Map<String, int>> sizes() async {
    final d = await _d();
    return {
      for (final f in d.listSync().whereType<File>())
        f.uri.pathSegments.last: f.lengthSync()
    };
  }
}
