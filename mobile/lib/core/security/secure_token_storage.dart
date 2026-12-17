import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Brankas penyimpanan token autentikasi (JWT) terenkripsi di level sistem operasi
/// (Android Keystore / EncryptedSharedPreferences & iOS Keychain).
///
/// Menyediakan fallback in-memory yang aman khusus lingkungan unit/widget test
/// ketika plugin platform native tidak tersedia.
class SecureTokenStorage {
  SecureTokenStorage._();

  static const String _authTokenKey = 'wisgo_secure_auth_jwt_v1';

  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(
      encryptedSharedPreferences: true,
    ),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  /// Opsional override memori khusus pengujian (widget/unit test) agar tidak
  /// membutuhkan platform channel native.
  @visibleForTesting
  static bool useMemoryFallbackForTests = false;

  static final Map<String, String> _memoryFallback = <String, String>{};

  static Future<String?> readAuthToken() async {
    if (useMemoryFallbackForTests) {
      return _memoryFallback[_authTokenKey];
    }
    try {
      final token = await _storage.read(key: _authTokenKey);
      if (token != null && token.trim().isNotEmpty) {
        return token.trim();
      }
      return _memoryFallback[_authTokenKey];
    } on MissingPluginException {
      return _memoryFallback[_authTokenKey];
    } on PlatformException {
      return _memoryFallback[_authTokenKey];
    } catch (_) {
      return _memoryFallback[_authTokenKey];
    }
  }

  static Future<void> writeAuthToken(String? token) async {
    final cleaned = token?.trim() ?? '';
    if (cleaned.isEmpty) {
      await deleteAuthToken();
      return;
    }

    _memoryFallback[_authTokenKey] = cleaned;
    if (useMemoryFallbackForTests) return;

    try {
      await _storage.write(key: _authTokenKey, value: cleaned);
    } on MissingPluginException {
      // Aman di lingkungan unit/widget test tanpa plugin native
    } on PlatformException {
      // Fallback memori tetap aktif selama sesi berjalan
    } catch (_) {
      // Jangan sampai kegagalan keystore menghentikan alur UI
    }
  }

  static Future<void> deleteAuthToken() async {
    _memoryFallback.remove(_authTokenKey);
    if (useMemoryFallbackForTests) return;

    try {
      await _storage.delete(key: _authTokenKey);
    } on MissingPluginException {
      // Aman di lingkungan unit/widget test
    } on PlatformException {
      // Abaikan jika keystore tidak tersedia di lingkungan test
    } catch (_) {}
  }

  @visibleForTesting
  static void resetTestMemory() {
    _memoryFallback.clear();
  }
}
