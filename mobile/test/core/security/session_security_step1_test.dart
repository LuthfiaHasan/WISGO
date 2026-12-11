import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_client.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/core/security/secure_token_storage.dart';
import 'package:rancakin_mobile/features/auth/services/auth_session.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _makeUnsignedTestJwt({required int expUnixSeconds}) {
  final header = base64Url
      .encode(utf8.encode(jsonEncode({'alg': 'HS256', 'typ': 'JWT'})))
      .replaceAll('=', '');
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({'sub': 'usr-real-99', 'exp': expUnixSeconds})))
      .replaceAll('=', '');
  const sig = 'a1b2c3d4e5f6g7h8i9j0k1l2m3n4o5p6q7r8s9t0';
  return '$header.$payload.$sig';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SecureTokenStorage.useMemoryFallbackForTests = true;
    SecureTokenStorage.resetTestMemory();
    ApiClient.testHttpClient = null;
    AuthSession.instance.setGuestMode();
    ApiConfig.clearAuth();
  });

  tearDown(() {
    ApiClient.testHttpClient = null;
    SecureTokenStorage.resetTestMemory();
    AuthSession.instance.setGuestMode();
    ApiConfig.clearAuth();
  });

  group('Langkah 1 Mobile — Keamanan Sesi, Brankas Token, & Server Sign Out', () {
    test('Mode Tamu tidak lagi memakai fallback usr-001', () {
      expect(ApiConfig.isAuthenticated, isFalse);
      expect(ApiConfig.currentUserId, isEmpty);
      expect(ApiConfig.currentUserRole, 'guest');
    });

    test('Token palsu lokal ditolak keras oleh ApiConfig dan AuthSession', () {
      ApiConfig.setAuthSession(
        token: 'wisgo-otp-session-1700000000000',
        user: const UserProfile(
          id: 'usr-fake',
          phoneNumber: '+628120000000',
          fullName: 'Fake User',
          role: 'tourist',
        ),
      );
      expect(ApiConfig.isAuthenticated, isFalse);
      expect(ApiConfig.authToken, isNull);
      expect(ApiConfig.currentUserId, isEmpty);

      // Memanggil setAuthenticatedUser tanpa token asli tidak membuat token tiruan
      AuthSession.instance.setAuthenticatedUser(
        name: 'Tanpa Token',
        phone: '+628120000001',
      );
      expect(AuthSession.instance.isGuest, isTrue);
      expect(ApiConfig.authToken, isNull);
    });

    test('Token JWT disimpan di SecureTokenStorage, bukan di SharedPreferences polos', () async {
      final validJwt = _makeUnsignedTestJwt(
        expUnixSeconds:
            DateTime.now().add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000,
      );
      ApiConfig.setAuthSession(
        token: validJwt,
        user: const UserProfile(
          id: 'usr-real-99',
          phoneNumber: '+628123456789',
          fullName: 'Aulia Minang',
          role: 'tourist',
          isProfileComplete: true,
        ),
      );
      AuthSession.instance.syncFromApiUser(ApiConfig.currentUser!);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final prefs = await SharedPreferences.getInstance();
      final storedJson = prefs.getString('wisgo_session_profile_json') ?? '';
      expect(storedJson.contains(validJwt), isFalse);
      expect(storedJson.contains('authToken'), isFalse);

      final secureToken = await SecureTokenStorage.readAuthToken();
      expect(secureToken, validJwt);

      // Simulasi cold start -> pulihkan sesi dari brankas terenkripsi
      ApiConfig.clearAuth();
      final restored = await AuthSession.instance.restorePersistedSession();
      expect(restored, isTrue);
      expect(ApiConfig.isAuthenticated, isTrue);
      expect(ApiConfig.authToken, validJwt);
      expect(ApiConfig.currentUserId, 'usr-real-99');
    });

    test('Migrasi otomatis token lama dari SharedPreferences ke SecureTokenStorage', () async {
      final legacyJwt = _makeUnsignedTestJwt(
        expUnixSeconds:
            DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000,
      );
      SharedPreferences.setMockInitialValues(<String, Object>{
        'wisgo_session_logged_in': true,
        'wisgo_session_profile_json': jsonEncode(<String, dynamic>{
          'authToken': legacyJwt,
          'userId': 'usr-legacy-1',
          'name': 'Budi Legacy',
          'phone': '+628111111111',
          'role': 'tourist',
        }),
      });

      final restored = await AuthSession.instance.restorePersistedSession();
      expect(restored, isTrue);
      expect(await SecureTokenStorage.readAuthToken(), legacyJwt);

      // Pastikan versi teks biasa di SharedPreferences sudah dihapus
      final prefs = await SharedPreferences.getInstance();
      final migratedJson = prefs.getString('wisgo_session_profile_json') ?? '';
      expect(migratedJson.contains('authToken'), isFalse);
      expect(migratedJson.contains(legacyJwt), isFalse);
    });

    test('JWT yang sudah kedaluwarsa ditolak saat restorePersistedSession', () async {
      final expiredJwt = _makeUnsignedTestJwt(
        expUnixSeconds:
            DateTime.now().subtract(const Duration(minutes: 5)).millisecondsSinceEpoch ~/ 1000,
      );
      await SecureTokenStorage.writeAuthToken(expiredJwt);
      SharedPreferences.setMockInitialValues(<String, Object>{
        'wisgo_session_logged_in': true,
        'wisgo_session_profile_json': jsonEncode(<String, dynamic>{
          'userId': 'usr-expired-1',
          'name': 'User Expired',
        }),
      });

      final restored = await AuthSession.instance.restorePersistedSession();
      expect(restored, isFalse);
      expect(ApiConfig.isAuthenticated, isFalse);
      expect(await SecureTokenStorage.readAuthToken(), isNull);
    });

    test('Server Sign Out memanggil POST /auth/logout dan /auth/logout-all lalu menghapus brankas', () async {
      final calledPaths = <String>[];
      final authHeaders = <String?>[];
      ApiClient.testHttpClient = MockClient((req) async {
        calledPaths.add(req.url.path);
        authHeaders.add(req.headers['Authorization']);
        return http.Response(
          jsonEncode({'status': 'success', 'message': 'Logged out'}),
          200,
        );
      });

      final jwt1 = _makeUnsignedTestJwt(
        expUnixSeconds:
            DateTime.now().add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000,
      );
      ApiConfig.setAuthSession(
        token: jwt1,
        user: const UserProfile(
          id: 'usr-logout-1',
          phoneNumber: '+628123456789',
          fullName: 'Penguji Logout',
          role: 'tourist',
        ),
      );
      AuthSession.instance.syncFromApiUser(ApiConfig.currentUser!);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      // 1. Keluar dari HP ini saja
      await AuthSession.instance.logoutFromServer(allDevices: false);
      expect(calledPaths, contains('/api/v1/auth/logout'));
      expect(authHeaders.last, 'Bearer $jwt1');
      expect(AuthSession.instance.isGuest, isTrue);
      expect(ApiConfig.isAuthenticated, isFalse);
      expect(await SecureTokenStorage.readAuthToken(), isNull);

      // 2. Keluar dari semua perangkat
      ApiConfig.setAuthSession(
        token: jwt1,
        user: const UserProfile(
          id: 'usr-logout-1',
          phoneNumber: '+628123456789',
          fullName: 'Penguji Logout',
          role: 'tourist',
        ),
      );
      AuthSession.instance.syncFromApiUser(ApiConfig.currentUser!);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      await AuthSession.instance.logoutFromServer(allDevices: true);
      expect(calledPaths, contains('/api/v1/auth/logout-all'));
      expect(AuthSession.instance.isGuest, isTrue);
      expect(await SecureTokenStorage.readAuthToken(), isNull);
    });

    test('HTTP 401 otomatis memicu auto-logout ke Mode Tamu', () async {
      final validJwt = _makeUnsignedTestJwt(
        expUnixSeconds:
            DateTime.now().add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000,
      );
      ApiConfig.setAuthSession(
        token: validJwt,
        user: const UserProfile(
          id: 'usr-401',
          phoneNumber: '+628123456789',
          fullName: 'Sesi Dicabut',
          role: 'tourist',
        ),
      );
      AuthSession.instance.syncFromApiUser(ApiConfig.currentUser!);

      ApiClient.testHttpClient = MockClient((req) async {
        return http.Response(
          jsonEncode({'status': 'error', 'message': 'Sesi telah dicabut'}),
          401,
        );
      });

      final res = await ApiClient.get('/auth/me');
      expect(res.statusCode, 401);
      expect(ApiConfig.isAuthenticated, isFalse);
      expect(AuthSession.instance.isGuest, isTrue);
    });
  });
}
