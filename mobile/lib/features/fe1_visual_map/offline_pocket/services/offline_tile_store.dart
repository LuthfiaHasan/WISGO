import 'dart:typed_data';
import 'offline_tile_store_web.dart'
    if (dart.library.io) 'offline_tile_store_io.dart' as impl;

/// Abstraksi penyimpanan ubin peta OSM lintas platform:
/// - Android / iOS / Desktop: simpan permanen di folder dokumen aplikasi (`path_provider`).
/// - Web: simpan di cache memori sesi agar tetap berjalan mulus tanpa error `dart:io`.
abstract class OfflineTileStore {
  static Future<void> writeTile(
    int z,
    int x,
    int y,
    Uint8List bytes, {
    String styleKey = 'medan',
  }) =>
      impl.writeTileImpl(z, x, y, bytes, styleKey: styleKey);

  static Future<Uint8List?> readTile(
    int z,
    int x,
    int y, {
    String styleKey = 'medan',
  }) =>
      impl.readTileImpl(z, x, y, styleKey: styleKey);

  static Future<bool> hasTile(
    int z,
    int x,
    int y, {
    String styleKey = 'medan',
  }) =>
      impl.hasTileImpl(z, x, y, styleKey: styleKey);

  static Future<({int tileCount, int totalBytes})> getStats() =>
      impl.getStatsImpl();

  static Future<void> clearAll() => impl.clearAllImpl();
}
