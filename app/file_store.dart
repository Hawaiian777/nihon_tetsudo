import 'dart:typed_data';

import 'file_store_stub.dart' if (dart.library.io) 'file_store_io.dart' as impl;

/// Binary storage for offline packs. Native: app-support directory.
/// Web: in-memory for the session (bundled packs are served with the PWA and
/// cached by its service worker instead).
abstract class FileStore {
  Future<Uint8List?> read(String name);
  Future<void> write(String name, Uint8List bytes);
  Future<void> delete(String name);
  Future<Map<String, int>> sizes();
  bool get persistent;

  static FileStore create() => impl.createStore();
}
