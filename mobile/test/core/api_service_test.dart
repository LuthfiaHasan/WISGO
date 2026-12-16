import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/core/network/api_client.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/services/api_service.dart';

void main() {
  group('ApiConfig Tests', () {
    test('Default configuration should be localhost:8080/api/v1', () {
      ApiConfig.useLocalhost();
      expect(ApiConfig.baseUrl, equals('http://localhost:8080/api/v1'));
      expect(ApiConfig.isAuthenticated, isFalse);
    });

    test('Switching environments should update baseUrl properly', () {
      ApiConfig.useAndroidEmulator();
      expect(ApiConfig.baseUrl, equals('http://10.0.2.2:8080/api/v1'));

      ApiConfig.useCloudflareTunnel('wisgo-demo.trycloudflare.com');
      expect(ApiConfig.baseUrl, equals('https://wisgo-demo.trycloudflare.com/api/v1'));

      ApiConfig.useProduction('wisgo-api.onrender.com');
      expect(ApiConfig.baseUrl, equals('https://wisgo-api.onrender.com/api/v1'));
    });

    test('Auth token storage should reflect authentication state', () {
      ApiConfig.setAuthToken('sample-jwt-token-2026');
      expect(ApiConfig.isAuthenticated, isTrue);
      expect(ApiConfig.authToken, equals('sample-jwt-token-2026'));

      ApiConfig.setAuthToken(null);
      expect(ApiConfig.isAuthenticated, isFalse);
    });

    test('Atomic setAuthSession and authNotifier should notify listeners', () {
      UserProfile? notifiedUser;
      void listener() {
        notifiedUser = ApiConfig.authNotifier.value;
      }

      ApiConfig.authNotifier.addListener(listener);

      const user = UserProfile(
        id: 'usr-999',
        phoneNumber: '628127578953',
        fullName: 'Luthfia Hasan',
        role: 'tourist',
      );

      ApiConfig.setAuthSession(token: 'jwt-token-abc', user: user);

      expect(ApiConfig.isAuthenticated, isTrue);
      expect(ApiConfig.currentUser?.id, equals('usr-999'));
      expect(ApiConfig.currentUserName, equals('Luthfia Hasan'));
      expect(ApiConfig.currentUserPhone, equals('628127578953'));
      expect(notifiedUser?.fullName, equals('Luthfia Hasan'));

      ApiConfig.clearAuth();
      expect(ApiConfig.isAuthenticated, isFalse);
      expect(ApiConfig.currentUser, isNull);
      expect(notifiedUser, isNull);

      ApiConfig.authNotifier.removeListener(listener);
    });
  });

  group('UserProfile Model Tests', () {
    test('fromJson and initials extraction', () {
      final json = {
        'id': 'usr-123',
        'phone_number': '6281211112222',
        'full_name': 'Siti Rahma',
        'role': 'tourist',
      };

      final profile = UserProfile.fromJson(json);
      expect(profile.id, equals('usr-123'));
      expect(profile.phoneNumber, equals('6281211112222'));
      expect(profile.fullName, equals('Siti Rahma'));
      expect(profile.initials, equals('SR'));

      const singleName = UserProfile(id: '1', phoneNumber: '62', fullName: 'Padang');
      expect(singleName.initials, equals('PA'));

      const blank = UserProfile(id: '2', phoneNumber: '62', fullName: '');
      expect(blank.initials, equals('W'));
    });
  });

  group('ApiResponse Model Tests', () {
    test('ApiResponse success and error factory constructors', () {
      final success = ApiResponse.success(
        message: 'Data berhasil diambil',
        data: {'total': 20},
      );
      expect(success.isSuccess, isTrue);
      expect(success.status, equals('success'));
      expect(success.statusCode, equals(200));

      final error = ApiResponse.error(
        message: 'Tiket QR tidak valid',
        statusCode: 400,
      );
      expect(error.isSuccess, isFalse);
      expect(error.status, equals('error'));
      expect(error.statusCode, equals(400));
    });
  });

  group('UserProfile & ApiService Profile Persistence Tests', () {
    tearDown(() {
      ApiClient.testHttpClient = null;
      ApiConfig.clearAuth();
    });

    test('UserProfile.fromJson parses full profile fields and defaults isProfileComplete to false', () {
      final complete = UserProfile.fromJson({
        'id': 'usr-01',
        'phone_number': '6281275789530',
        'full_name': 'Uda Rancak',
        'role': 'tourist',
        'origin': 'Kota Bukittinggi, Sumatera Barat',
        'email': 'uda@rancak.in',
        'emergency_contact_name': 'Uni Siti',
        'emergency_contact_phone': '+62 812-3456-7890',
        'is_profile_complete': true,
      });

      expect(complete.origin, equals('Kota Bukittinggi, Sumatera Barat'));
      expect(complete.email, equals('uda@rancak.in'));
      expect(complete.emergencyContactName, equals('Uni Siti'));
      expect(complete.emergencyContactPhone, equals('+62 812-3456-7890'));
      expect(complete.isProfileComplete, isTrue);

      final incomplete = UserProfile.fromJson({
        'id': 'usr-02',
        'phone_number': '6281999',
        'full_name': 'Wisatawan Ranah Minang',
      });
      expect(incomplete.isProfileComplete, isFalse);
      expect(incomplete.origin, isEmpty);
      expect(incomplete.email, isEmpty);
    });

    test('ApiService.verifyOtp tracks flags and updateProfile PUTs to /auth/profile', () async {
      Map<String, dynamic>? capturedPutBody;
      String? capturedAuthHeader;

      ApiClient.testHttpClient = MockClient((request) async {
        if (request.method == 'POST' && request.url.path == '/api/v1/auth/verify-otp') {
          return http.Response(
            jsonEncode({
              'status': 'success',
              'message': 'OK',
              'data': {
                'token': 'jwt-hs256-test',
                'is_new_user': true,
                'is_profile_complete': false,
                'user': {
                  'id': 'usr-new-99',
                  'phone_number': '6281275789530',
                  'full_name': 'Wisatawan Ranah Minang',
                  'role': 'tourist',
                  'is_profile_complete': false,
                },
              },
            }),
            200,
          );
        }
        if (request.method == 'PUT' && request.url.path == '/api/v1/auth/profile') {
          capturedAuthHeader = request.headers['Authorization'];
          capturedPutBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'status': 'success',
              'message': 'Profil diperbarui',
              'data': {
                'id': 'usr-new-99',
                'phone_number': '6281275789530',
                'full_name': 'Uda Rancak',
                'role': 'tourist',
                'origin': 'Kota Bukittinggi',
                'email': 'uda@rancak.in',
                'emergency_contact_name': 'Uni Siti',
                'emergency_contact_phone': '+62 812-3456-7890',
                'is_profile_complete': true,
              },
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'status': 'error'}), 404);
      });

      final verifyResp = await ApiService.verifyOtp(
        phoneNumber: '6281275789530',
        otpCode: '1234',
      );
      expect(verifyResp.isSuccess, isTrue);
      expect(ApiService.lastVerifyIsNewUser, isTrue);
      expect(ApiService.lastVerifyProfileComplete, isFalse);

      final updateResp = await ApiService.updateProfile(
        fullName: 'Uda Rancak',
        origin: 'Kota Bukittinggi',
        email: 'uda@rancak.in',
        emergencyContactName: 'Uni Siti',
        emergencyContactPhone: '+62 812-3456-7890',
      );

      expect(updateResp.isSuccess, isTrue);
      expect(capturedAuthHeader, equals('Bearer jwt-hs256-test'));
      expect(capturedPutBody?['full_name'], equals('Uda Rancak'));
      expect(capturedPutBody?['is_profile_complete'], isTrue);
      expect(ApiConfig.currentUser?.fullName, equals('Uda Rancak'));
      expect(ApiConfig.currentUser?.origin, equals('Kota Bukittinggi'));
      expect(ApiConfig.currentUser?.isProfileComplete, isTrue);
    });

    test('ApiService.checkHealth calls root /health (not /api/v1/health) without Authorization header', () async {
      Uri? capturedUri;
      String? capturedAuthHeader;

      ApiConfig.useProduction('api.wisgo.id');
      ApiConfig.setAuthToken('jwt-secret-token');

      ApiClient.testHttpClient = MockClient((request) async {
        capturedUri = request.url;
        capturedAuthHeader = request.headers['Authorization'];
        return http.Response(
          jsonEncode({'status': 'ok', 'database': 'connected'}),
          200,
        );
      });

      final resp = await ApiService.checkHealth();
      expect(resp.isSuccess, isTrue);
      expect(capturedUri?.toString(), equals('https://api.wisgo.id/health'));
      expect(capturedAuthHeader, isNull);

      ApiConfig.useLocalhost();
    });

    test('ApiService.checkHealth returns friendly error without leaking raw exception', () async {
      ApiConfig.useLocalhost();
      ApiClient.testHttpClient = MockClient((request) async {
        throw Exception('SocketException: 192.168.1.30:8080 refused');
      });

      final resp = await ApiService.checkHealth();
      expect(resp.isSuccess, isFalse);
      expect(resp.message.contains('192.168.1.30'), isFalse);
      expect(resp.message.contains('SocketException'), isFalse);
    });
  });
}
