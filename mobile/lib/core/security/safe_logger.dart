import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Pencatat log error aman untuk aplikasi Mobile WISGO:
/// 1. Menyensor informasi sensitif (JWT, Bearer token, IP privat, URL internal, nomor HP).
/// 2. Mengenkripsi catatan error diagnostik lokal memakai kriptografi `crypto`
///    (enkripsi stream SHA-256 CTR + tag integritas HMAC-SHA256) dengan kunci acak 256-bit
///    yang disimpan di brankas sistem (`flutter_secure_storage`).
/// 3. Tidak pernah mencetak log mentah di build rilis.
class SafeLogger {
  SafeLogger._();

  static const String _keyStorageName = 'wisgo_secure_log_key_v1';
  static const String _prefsEncryptedLogsKey = 'wisgo_encrypted_error_logs_v1';
  static const int _maxStoredEntries = 50;

  static const FlutterSecureStorage _keyStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  @visibleForTesting
  static bool useMemoryKeyForTests = false;
  static Uint8List? _cachedKeyBytes;

  static final RegExp _jwtRegex =
      RegExp(r'eyJ[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+');
  static final RegExp _bearerRegex =
      RegExp(r'Bearer\s+[A-Za-z0-9._\-~+/]+=*', caseSensitive: false);
  static final RegExp _privateIpRegex = RegExp(
    r'\b(?:10\.\d{1,3}\.\d{1,3}\.\d{1,3}|192\.168\.\d{1,3}\.\d{1,3}|172\.(?:1[6-9]|2\d|3[01])\.\d{1,3}\.\d{1,3}|127\.0\.0\.1|localhost)(?::\d+)?\b',
    caseSensitive: false,
  );
  static final RegExp _urlRegex = RegExp(r'https?://[^\s)\]}"]+');
  static final RegExp _phoneRegex = RegExp(r'(?:\+62|62|08)\d{7,12}');

  /// Sensor data sensitif dari string error sebelum disimpan atau dicetak saat debug.
  static String redactSensitiveText(String raw) {
    var out = raw.replaceAll('\r', ' ').replaceAll('\n', ' ');
    out = out.replaceAll(_bearerRegex, 'Bearer [REDACTED]');
    out = out.replaceAll(_jwtRegex, '[JWT_REDACTED]');
    out = out.replaceAll(_urlRegex, '[URL_REDACTED]');
    out = out.replaceAll(_privateIpRegex, '[HOST_REDACTED]');
    out = out.replaceAll(_phoneRegex, '[PHONE_REDACTED]');
    out = out.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (out.length > 260) {
      out = '${out.substring(0, 260)}...';
    }
    return out;
  }

  /// Ambil atau buat kunci rahasia acak 32-byte (256-bit) di brankas terenkripsi HP.
  static Future<Uint8List> _getOrCreateKey() async {
    if (_cachedKeyBytes != null && _cachedKeyBytes!.length == 32) {
      return _cachedKeyBytes!;
    }

    if (!useMemoryKeyForTests) {
      try {
        final stored = await _keyStorage.read(key: _keyStorageName);
        if (stored != null && stored.isNotEmpty) {
          final decoded = base64Url.decode(stored);
          if (decoded.length == 32) {
            _cachedKeyBytes = Uint8List.fromList(decoded);
            return _cachedKeyBytes!;
          }
        }
      } on MissingPluginException {
        // Fallback aman di lingkungan test
      } on PlatformException {
        // Fallback aman jika keystore belum siap
      } catch (_) {}
    }

    final rng = Random.secure();
    final fresh = Uint8List.fromList(
      List<int>.generate(32, (_) => rng.nextInt(256)),
    );
    _cachedKeyBytes = fresh;

    if (!useMemoryKeyForTests) {
      try {
        await _keyStorage.write(
          key: _keyStorageName,
          value: base64Url.encode(fresh),
        );
      } catch (_) {}
    }
    return fresh;
  }

  /// Turunkan blok keystream 32-byte memakai SHA-256(encKey || nonce || counter).
  static Uint8List _deriveKeystreamBlock(
    List<int> encKey,
    List<int> nonce,
    int counter,
  ) {
    final counterBytes = ByteData(4)..setUint32(0, counter, Endian.big);
    final input = <int>[
      ...encKey,
      ...nonce,
      ...counterBytes.buffer.asUint8List(),
    ];
    return Uint8List.fromList(sha256.convert(input).bytes);
  }

  /// Enkripsi terautentikasi (`v1.<nonce>.<ciphertext>.<hmac>`) memakai package `crypto`:
  /// - Memisahkan sub-kunci enkripsi & sub-kunci MAC lewat SHA-256 domain separation.
  /// - Menggunakan nonce acak 16-byte per entri sehingga pesan sama menghasilkan ciphertext berbeda.
  static String encryptLogEntry(String plainText, List<int> masterKeyBytes) {
    final encKey = sha256.convert(<int>[...masterKeyBytes, 0x01, 0x45]).bytes;
    final macKey = sha256.convert(<int>[...masterKeyBytes, 0x02, 0x4D]).bytes;

    final rng = Random.secure();
    final nonce = Uint8List.fromList(
      List<int>.generate(16, (_) => rng.nextInt(256)),
    );
    final plainBytes = utf8.encode(plainText);
    final cipherBytes = Uint8List(plainBytes.length);

    var offset = 0;
    var counter = 0;
    while (offset < plainBytes.length) {
      final block = _deriveKeystreamBlock(encKey, nonce, counter);
      final chunkLen = min(block.length, plainBytes.length - offset);
      for (var i = 0; i < chunkLen; i++) {
        cipherBytes[offset + i] = plainBytes[offset + i] ^ block[i];
      }
      offset += chunkLen;
      counter++;
    }

    final hmac = Hmac(sha256, macKey);
    final macDigest = hmac.convert(<int>[...nonce, ...cipherBytes]).bytes;

    return 'v1.${base64Url.encode(nonce)}.${base64Url.encode(cipherBytes)}.${base64Url.encode(macDigest)}';
  }

  /// Dekripsi & verifikasi keaslian entri log terenkripsi.
  /// Mengembalikan `null` jika kunci salah atau isi ciphertext telah diubah/rusak.
  static String? decryptLogEntry(String encryptedEntry, List<int> masterKeyBytes) {
    final parts = encryptedEntry.split('.');
    if (parts.length != 4 || parts[0] != 'v1') return null;
    try {
      final nonce = base64Url.decode(parts[1]);
      final cipherBytes = base64Url.decode(parts[2]);
      final expectedMac = base64Url.decode(parts[3]);

      final encKey = sha256.convert(<int>[...masterKeyBytes, 0x01, 0x45]).bytes;
      final macKey = sha256.convert(<int>[...masterKeyBytes, 0x02, 0x4D]).bytes;

      final computedMac =
          Hmac(sha256, macKey).convert(<int>[...nonce, ...cipherBytes]).bytes;
      if (!_constantTimeEquals(expectedMac, computedMac)) {
        return null;
      }

      final plainBytes = Uint8List(cipherBytes.length);
      var offset = 0;
      var counter = 0;
      while (offset < cipherBytes.length) {
        final block = _deriveKeystreamBlock(encKey, nonce, counter);
        final chunkLen = min(block.length, cipherBytes.length - offset);
        for (var i = 0; i < chunkLen; i++) {
          plainBytes[offset + i] = cipherBytes[offset + i] ^ block[i];
        }
        offset += chunkLen;
        counter++;
      }
      return utf8.decode(plainBytes);
    } catch (_) {
      return null;
    }
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  /// Catat error secara aman: tersensor di console debug, diam di rilis, dan tersimpan
  /// dalam bentuk terenkripsi (HMAC + SHA-256 CTR) di penyimpanan lokal.
  static void recordError(
    String scope,
    Object error, {
    String? contextNote,
  }) {
    final safeScope = scope.trim().isEmpty ? 'App' : scope.trim();
    final safeError = redactSensitiveText(error.toString());
    final safeNote =
        contextNote != null ? redactSensitiveText(contextNote) : null;

    if (kDebugMode) {
      final suffix = safeNote != null && safeNote.isNotEmpty ? ' ($safeNote)' : '';
      debugPrint('[$safeScope]$suffix $safeError');
    }

    unawaited(_appendEncryptedEntry(
      scope: safeScope,
      message: safeError,
      note: safeNote,
    ));
  }

  static Future<void> _appendEncryptedEntry({
    required String scope,
    required String message,
    String? note,
  }) async {
    try {
      final key = await _getOrCreateKey();
      final payload = jsonEncode(<String, dynamic>{
        'ts': DateTime.now().toUtc().toIso8601String(),
        'scope': scope,
        'msg': message,
        if (note != null && note.isNotEmpty) 'note': note,
      });
      final encrypted = encryptLogEntry(payload, key);
      final prefs = await SharedPreferences.getInstance();
      final existing =
          List<String>.from(prefs.getStringList(_prefsEncryptedLogsKey) ?? const <String>[]);
      existing.add(encrypted);
      if (existing.length > _maxStoredEntries) {
        existing.removeRange(0, existing.length - _maxStoredEntries);
      }
      await prefs.setStringList(_prefsEncryptedLogsKey, existing);
    } catch (_) {
      // Logging tidak boleh membuat aplikasi crash
    }
  }

  /// Baca & dekripsi catatan error diagnostik (untuk kebutuhan audit/pengujian).
  static Future<List<Map<String, dynamic>>> readDecryptedLogs() async {
    try {
      final key = await _getOrCreateKey();
      final prefs = await SharedPreferences.getInstance();
      final encryptedList =
          prefs.getStringList(_prefsEncryptedLogsKey) ?? const <String>[];
      final results = <Map<String, dynamic>>[];
      for (final item in encryptedList) {
        final plain = decryptLogEntry(item, key);
        if (plain == null) continue;
        final decoded = jsonDecode(plain);
        if (decoded is Map<String, dynamic>) {
          results.add(decoded);
        }
      }
      return results;
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  static Future<void> clearLogs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefsEncryptedLogsKey);
    } catch (_) {}
  }

  @visibleForTesting
  static void resetForTests() {
    _cachedKeyBytes = null;
  }
}
