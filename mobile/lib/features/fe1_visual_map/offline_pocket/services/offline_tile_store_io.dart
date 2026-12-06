import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import '../../../../core/config/mapbox_config.dart';

Directory? _cachedDir;
final Map<String, Uint8List> _memHotCache = <String, Uint8List>{};

Future<Directory?> _getTileDir() async {
  if (_cachedDir != null) return _cachedDir;
  try {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}wisgo_map_tiles_v2');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _cachedDir = dir;
    return dir;
  } catch (_) {
    // Fallback aman saat unit test (MissingPluginException)
    return null;
  }
}

String _key(int z, int x, int y, String styleKey) =>
    '${styleKey}_${z}_${x}_$y.png';

String _legacyKey(int z, int x, int y) => '${z}_${x}_$y.png';

Future<void> writeTileImpl(
  int z,
  int x,
  int y,
  Uint8List bytes, {
  String styleKey = 'medan',
}) async {
  final k = _key(z, x, y, styleKey);
  _memHotCache[k] = bytes;
  final dir = await _getTileDir();
  if (dir == null) return;
  try {
    final file = File('${dir.path}${Platform.pathSeparator}$k');
    await file.writeAsBytes(bytes, flush: false);
  } catch (_) {}
}

Future<Uint8List?> readTileImpl(
  int z,
  int x,
  int y, {
  String styleKey = 'medan',
}) async {
  final k = _key(z, x, y, styleKey);
  final inMem = _memHotCache[k];
  if (inMem != null) return inMem;

  final dir = await _getTileDir();
  if (dir == null) return null;
  try {
    final file = File('${dir.path}${Platform.pathSeparator}$k');
    if (await file.exists()) {
      final bytes = await file.readAsBytes();
      if (bytes.isNotEmpty) {
        if (_memHotCache.length < 300) {
          _memHotCache[k] = bytes;
        }
        return bytes;
      }
    }
    if (styleKey == 'medan') {
      final legacyFile =
          File('${dir.path}${Platform.pathSeparator}${_legacyKey(z, x, y)}');
      if (await legacyFile.exists()) {
        final bytes = await legacyFile.readAsBytes();
        if (bytes.isNotEmpty) {
          if (_memHotCache.length < 300) {
            _memHotCache[k] = bytes;
          }
          return bytes;
        }
      }
    }
  } catch (_) {}
  return null;
}

Future<bool> hasTileImpl(
  int z,
  int x,
  int y, {
  String styleKey = 'medan',
}) async {
  final k = _key(z, x, y, styleKey);
  if (_memHotCache.containsKey(k)) return true;
  final dir = await _getTileDir();
  if (dir == null) return false;
  try {
    if (await File('${dir.path}${Platform.pathSeparator}$k').exists()) {
      return true;
    }
    if (styleKey == 'medan') {
      return await File(
        '${dir.path}${Platform.pathSeparator}${_legacyKey(z, x, y)}',
      ).exists();
    }
    return false;
  } catch (_) {
    return false;
  }
}

Future<({int tileCount, int totalBytes})> getStatsImpl() async {
  final dir = await _getTileDir();
  if (dir == null) {
    int total = 0;
    for (final v in _memHotCache.values) {
      total += v.lengthInBytes;
    }
    return (tileCount: _memHotCache.length, totalBytes: total);
  }
  try {
    int count = 0;
    int bytes = 0;
    await for (final entity in dir.list()) {
      if (entity is File && entity.path.endsWith('.png')) {
        count++;
        bytes += await entity.length();
      }
    }
    return (tileCount: count, totalBytes: bytes);
  } catch (_) {
    return (tileCount: 0, totalBytes: 0);
  }
}

Future<void> clearAllImpl() async {
  _memHotCache.clear();
  final dir = await _getTileDir();
  if (dir == null) return;
  try {
    if (await dir.exists()) {
      await dir.delete(recursive: true);
      await dir.create(recursive: true);
    }
  } catch (_) {}
}
