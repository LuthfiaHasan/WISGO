import 'dart:typed_data';
import '../../../../core/config/mapbox_config.dart';

final Map<String, Uint8List> _webTileCache = <String, Uint8List>{};

String _key(int z, int x, int y) =>
    '${MapboxConfig.cacheNamespace}_${z}_${x}_$y';

Future<void> writeTileImpl(int z, int x, int y, Uint8List bytes) async {
  _webTileCache[_key(z, x, y)] = bytes;
}

Future<Uint8List?> readTileImpl(int z, int x, int y) async {
  return _webTileCache[_key(z, x, y)];
}

Future<bool> hasTileImpl(int z, int x, int y) async {
  return _webTileCache.containsKey(_key(z, x, y));
}

Future<({int tileCount, int totalBytes})> getStatsImpl() async {
  int total = 0;
  for (final v in _webTileCache.values) {
    total += v.lengthInBytes;
  }
  return (tileCount: _webTileCache.length, totalBytes: total);
}

Future<void> clearAllImpl() async {
  _webTileCache.clear();
}
