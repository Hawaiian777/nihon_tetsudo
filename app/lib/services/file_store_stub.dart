import 'dart:typed_data';

import 'file_store.dart';

FileStore createStore() => _MemoryStore();

class _MemoryStore implements FileStore {
  final Map<String, Uint8List> _m = {};
  @override
  bool get persistent => false;
  @override
  Future<Uint8List?> read(String name) async => _m[name];
  @override
  Future<void> write(String name, Uint8List bytes) async => _m[name] = bytes;
  @override
  Future<void> delete(String name) async => _m.remove(name);
  @override
  Future<Map<String, int>> sizes() async => {for (final e in _m.entries) e.key: e.value.length};
}
