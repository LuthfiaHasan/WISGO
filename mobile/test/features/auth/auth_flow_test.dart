import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_client.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/core/services/api_service.dart';
import 'package:rancakin_mobile/features/auth/presentation/screens/complete_profile_screen.dart';
import 'package:rancakin_mobile/features/auth/presentation/screens/edit_profile_screen.dart';
import 'package:rancakin_mobile/features/auth/presentation/screens/login_screen.dart';
import 'package:rancakin_mobile/features/auth/presentation/screens/otp_verification_screen.dart';
import 'package:rancakin_mobile/features/auth/services/auth_session.dart';
import 'package:rancakin_mobile/features/saved/presentation/screens/saved_places_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiConfig.clearAuth();
    AuthSession.instance.setGuestMode();
    ApiClient.testHttpClient = null;
  });

  tearDown(() {
    ApiClient.testHttpClient = null;
    ApiConfig.clearAuth();
  });

  group('Auth Flow UI & Session Reactivity Tests', () {
    testWidgets('LoginScreen should display compact FE header, phone input, and submit button', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: LoginScreen(),
        ),
      );

      expect(find.text('Masuk ke Akun'), findsNothing);
      expect(find.text('Kirim Kode OTP 4 Digit'), findsOneWidget);
      expect(find.text('Kembali'), findsWidgets);
      expect(find.text('812-7578-953'), findsNothing);
      expect(find.text('Lanjutkan dengan Google'), findsOneWidget);
      expect(find.text('Lanjutkan dengan Apple'), findsOneWidget);
    });

    testWidgets('OtpVerificationScreen displays FE title, dynamic devOtpCode banner, and allows manual or autofill input', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: OtpVerificationScreen(
            phoneNumber: '+62 812-7578-953',
            canonicalPhone: '628127578953',
            devOtpCode: '2486',
          ),
        ),
      );

      // Verify FE header and phone
      expect(find.text('Verifikasi Kode OTP'), findsOneWidget);
      expect(find.text('+62 812-7578-953'), findsOneWidget);

      // Wait for simulated WhatsApp banner slide-in (only appears when devOtpCode != null)
      await tester.pump(const Duration(milliseconds: 650));
      await tester.pumpAndSettle();
      expect(find.text('Kode OTP Anda: 2486'), findsOneWidget);
      expect(find.text('Isi Otomatis'), findsOneWidget);

      // Tap 'Isi Otomatis' to populate the 4 OTP slots
      await tester.tap(find.text('Isi Otomatis'));
      await tester.pumpAndSettle();

      // Digits 2, 4, 8, 6 should be present
      expect(find.text('2'), findsWidgets);
      expect(find.text('4'), findsWidgets);
      expect(find.text('8'), findsWidgets);
      expect(find.text('6'), findsWidgets);

      // Verify action button is enabled and displays label
      final verifyBtn = find.widgetWithText(ElevatedButton, 'Verifikasi & Masuk Aplikasi');
      expect(verifyBtn, findsOneWidget);
      expect(tester.widget<ElevatedButton>(verifyBtn).onPressed, isNotNull);
    });

    testWidgets('OtpVerificationScreen hides devOtpCode banner and autofill when release mode is simulated', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: OtpVerificationScreen(
            phoneNumber: '+62 812-7578-953',
            canonicalPhone: '628127578953',
            devOtpCode: '2486',
            allowDevOtpAssistOverride: false,
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();

      expect(find.text('Kode OTP Anda: 2486'), findsNothing);
      expect(find.text('Isi Otomatis'), findsNothing);
      expect(find.text('Gunakan Kode'), findsNothing);
    });

    testWidgets('ApiConfig and ApiService session management reacts dynamically to auth changes', (tester) async {
      // Start in Unauthenticated / Guest state
      ApiConfig.clearAuth();
      expect(ApiConfig.isAuthenticated, isFalse);
      expect(ApiConfig.currentUser, isNull);

      UserProfile? observedUser;
      void listener() {
        observedUser = ApiConfig.currentUser;
      }

      ApiConfig.authNotifier.addListener(listener);

      // Authenticate via setAuthSession
      const mockProfile = UserProfile(
        id: 'usr-minang-007',
        phoneNumber: '628127578953',
        fullName: 'Bujang Ranah Minang',
        role: 'tourist',
      );
      ApiConfig.setAuthSession(
        token: 'mock-jwt-token-12345',
        user: mockProfile,
      );

      expect(ApiConfig.isAuthenticated, isTrue);
      expect(ApiConfig.authToken, 'mock-jwt-token-12345');
      expect(ApiConfig.currentUser?.fullName, 'Bujang Ranah Minang');
      expect(observedUser?.fullName, 'Bujang Ranah Minang');

      // Logout via ApiService
      ApiService.logout();
      expect(ApiConfig.isAuthenticated, isFalse);
      expect(ApiConfig.authToken, isNull);
      expect(ApiConfig.currentUser, isNull);
      expect(observedUser, isNull);

      ApiConfig.authNotifier.removeListener(listener);
    });

    testWidgets('Brand-new user after OTP routes to CompleteProfileScreen and completes pushed login cleanly', (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1200));
      bool? loginResult;

      ApiClient.testHttpClient = MockClient((request) async {
        if (request.method == 'POST' && request.url.path == '/api/v1/auth/request-otp') {
          return http.Response(
            jsonEncode({
              'status': 'success',
              'message': 'OTP dikirim',
              'data': {'phone_number': '6281200001111', 'otp_code_dev': '5678', 'expires_in': 300},
            }),
            200,
          );
        }
        if (request.method == 'POST' && request.url.path == '/api/v1/auth/verify-otp') {
          return http.Response(
            jsonEncode({
              'status': 'success',
              'message': 'OK',
              'data': {
                'token': 'jwt-new-user-001',
                'user': {
                  'id': 'usr-new-001',
                  'phone_number': '6281200001111',
                  'full_name': 'Wisatawan Ranah Minang',
                  'role': 'tourist',
                },
              },
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'status': 'success', 'data': <String, dynamic>{}}), 200);
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  loginResult = await Navigator.of(ctx).push<bool>(
                    MaterialPageRoute<bool>(builder: (_) => const LoginScreen()),
                  );
                },
                child: const Text('Buka Login'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Buka Login'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, '8127578953');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kirim Kode OTP 4 Digit'));
      await tester.pumpAndSettle();

      expect(find.byType(OtpVerificationScreen), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 650));
      await tester.pumpAndSettle();
      expect(find.text('Kode OTP Anda: 5678'), findsOneWidget);

      await tester.tap(find.text('Gunakan Kode'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Verifikasi & Masuk Aplikasi'));
      await tester.pumpAndSettle();

      expect(find.byType(CompleteProfileScreen), findsOneWidget);
      expect(find.text('Lengkapi Profil'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'Latifa Keysha');
      await tester.pump();
      final saveBtn = find.text('Simpan & Mulai Jelajah');
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(loginResult, isTrue);
      expect(AuthSession.instance.userName, 'Latifa Keysha');
      expect(AuthSession.instance.isProfileComplete, isTrue);
    });

    test('restorePersistedSession restores authToken, userId, and profile fields from SharedPreferences', () async {
      AuthSession.instance.syncFromApiUser(
        UserProfile(
          id: 'usr-persist-01',
          phoneNumber: '+628123456789',
          fullName: 'Siti Nurbaya',
          role: 'tourist',
          origin: 'Bukittinggi, Sumatera Barat',
          email: 'siti@wisgo.id',
          emergencyContactName: 'Bundo Kanduang',
          emergencyContactPhone: '081200009999',
          isProfileComplete: true,
        ),
        isProfileComplete: true,
      );
      ApiConfig.setAuthSession(
        token: 'jwt-persisted-xyz',
        user: UserProfile(
          id: 'usr-persist-01',
          phoneNumber: '+628123456789',
          fullName: 'Siti Nurbaya',
          role: 'tourist',
          origin: 'Bukittinggi, Sumatera Barat',
          email: 'siti@wisgo.id',
          emergencyContactName: 'Bundo Kanduang',
          emergencyContactPhone: '081200009999',
          isProfileComplete: true,
        ),
      );
      AuthSession.instance.setAuthenticatedUser(
        name: 'Siti Nurbaya',
        phone: '+628123456789',
        email: 'siti@wisgo.id',
        origin: 'Bukittinggi, Sumatera Barat',
        emergencyContactName: 'Bundo Kanduang',
        emergencyContactPhone: '081200009999',
        isProfileComplete: true,
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // Simulasikan cold start (memory session bersih, SharedPreferences tetap ada)
      ApiConfig.clearAuth();
      final restored = await AuthSession.instance.restorePersistedSession();

      expect(restored, isTrue);
      expect(ApiConfig.isAuthenticated, isTrue);
      expect(ApiConfig.authToken, 'jwt-persisted-xyz');
      expect(ApiConfig.currentUser?.id, 'usr-persist-01');
      expect(ApiConfig.currentUser?.origin, 'Bukittinggi, Sumatera Barat');
      expect(ApiConfig.currentUser?.email, 'siti@wisgo.id');
      expect(ApiConfig.currentUser?.emergencyContactName, 'Bundo Kanduang');
      expect(ApiConfig.currentUser?.emergencyContactPhone, '081200009999');
      expect(ApiConfig.currentUser?.isProfileComplete, isTrue);
    });

    test('refreshSessionFromServer updates profile on 200, keeps cache on 503, and clears session on 401', () async {
      ApiConfig.setAuthSession(
        token: 'jwt-valid-01',
        user: UserProfile(
          id: 'usr-refresh-01',
          phoneNumber: '+628111222333',
          fullName: 'Wisatawan WISGO',
          role: 'tourist',
          isProfileComplete: false,
        ),
      );
      AuthSession.instance.syncFromApiUser(
        ApiConfig.currentUser!,
        isProfileComplete: false,
      );

      // 1. 200 OK memperbarui data profil & isProfileComplete dari server
      ApiClient.testHttpClient = MockClient((request) async {
        expect(request.url.path, '/api/v1/auth/me');
        expect(request.headers['Authorization'], 'Bearer jwt-valid-01');
        return http.Response(
          jsonEncode({
            'status': 'success',
            'data': {
              'id': 'usr-refresh-01',
              'phone_number': '+628111222333',
              'full_name': 'Rajo Alam',
              'role': 'tourist',
              'origin': 'Payakumbuh, Sumatera Barat',
              'email': 'rajo@wisgo.id',
              'emergency_contact_name': 'Datuak',
              'emergency_contact_phone': '081233344455',
              'is_profile_complete': true,
            },
          }),
          200,
        );
      });

      await AuthSession.instance.refreshSessionFromServer();
      expect(AuthSession.instance.isGuest, isFalse);
      expect(AuthSession.instance.userName, 'Rajo Alam');
      expect(AuthSession.instance.userOrigin, 'Payakumbuh, Sumatera Barat');
      expect(AuthSession.instance.isProfileComplete, isTrue);

      // 2. 503 error tetap mempertahankan sesi lokal
      ApiClient.testHttpClient = MockClient((_) async => http.Response('Service Unavailable', 503));
      await AuthSession.instance.refreshSessionFromServer();
      expect(AuthSession.instance.isGuest, isFalse);
      expect(AuthSession.instance.userName, 'Rajo Alam');

      // 3. 401 Unauthorized mengosongkan sesi menjadi tamu
      ApiClient.testHttpClient = MockClient((_) async => http.Response('{"message":"unauthorized"}', 401));
      await AuthSession.instance.refreshSessionFromServer();
      expect(AuthSession.instance.isGuest, isTrue);
      expect(ApiConfig.isAuthenticated, isFalse);
    });

    testWidgets(
      'CompleteProfileScreen stays on screen on 400 error and persists via PUT /auth/profile on 200',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 932));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        ApiConfig.setAuthSession(
          token: 'jwt-profile-test',
          user: UserProfile(
            id: 'usr-cp-01',
            phoneNumber: '628127578953',
            fullName: 'Wisatawan WISGO',
            role: 'tourist',
            isProfileComplete: false,
          ),
        );
        AuthSession.instance.syncFromApiUser(
          ApiConfig.currentUser!,
          isProfileComplete: false,
        );

        Map<String, dynamic>? capturedBody;
        int putCount = 0;
        ApiClient.testHttpClient = MockClient((request) async {
          if (request.method == 'PUT' && request.url.path == '/api/v1/auth/profile') {
            putCount++;
            capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
            if (putCount == 1) {
              return http.Response(
                jsonEncode({'status': 'error', 'message': 'Nama lengkap wajib diisi valid'}),
                400,
              );
            }
            return http.Response(
              jsonEncode({'status': 'success', 'message': 'Profil disimpan', 'data': <String, dynamic>{}}),
              200,
            );
          }
          return http.Response(jsonEncode({'status': 'success', 'data': <String, dynamic>{}}), 200);
        });

        bool? result;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    result = await Navigator.of(context).push<bool>(
                      MaterialPageRoute(
                        builder: (_) => const CompleteProfileScreen(
                          phoneNumber: '628127578953',
                          returnResultOnFinish: true,
                        ),
                      ),
                    );
                  },
                  child: const Text('Buka Lengkapi'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Buka Lengkapi'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).first, 'Budi Santoso');
        await tester.pump();

        // Tap pertama -> backend 400 -> tetap di halaman & tampilkan error
        final saveBtn = find.text('Simpan & Mulai Jelajah');
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(putCount, 1);
        expect(find.byType(CompleteProfileScreen), findsOneWidget);
        expect(find.textContaining('Nama lengkap wajib diisi valid'), findsOneWidget);
        expect(AuthSession.instance.isProfileComplete, isFalse);
        expect(result, isNull);

        // Tap kedua -> backend 200 dengan data kosong fallback -> pop true & complete
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(putCount, 2);
        expect(capturedBody?['full_name'], 'Budi Santoso');
        expect(capturedBody?['is_profile_complete'], isTrue);
        expect(result, isTrue);
        expect(AuthSession.instance.isProfileComplete, isTrue);
        expect(AuthSession.instance.userName, 'Budi Santoso');
      },
    );

    testWidgets(
      'OtpVerificationScreen respects is_profile_complete false vs true from backend',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        bool returnCompleteFlag = false;
        ApiClient.testHttpClient = MockClient((request) async {
          if (request.method == 'POST' && request.url.path == '/api/v1/auth/verify-otp') {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'OK',
                'data': {
                  'token': 'jwt-otp-flag-test',
                  'is_new_user': false,
                  'is_profile_complete': returnCompleteFlag,
                  'user': {
                    'id': 'usr-flag-01',
                    'phone_number': '628127578953',
                    'full_name': returnCompleteFlag ? 'Siti Rahma' : 'Nama Sementara',
                    'role': 'tourist',
                    'origin': returnCompleteFlag ? 'Agam, Sumatera Barat' : '',
                    'email': returnCompleteFlag ? 'siti@wisgo.id' : '',
                    'emergency_contact_name': returnCompleteFlag ? 'Amak' : '',
                    'emergency_contact_phone': returnCompleteFlag ? '081277778888' : '',
                    'is_profile_complete': returnCompleteFlag,
                  },
                },
              }),
              200,
            );
          }
          return http.Response(jsonEncode({'status': 'success', 'data': <dynamic>[]}), 200);
        });

        // Kasus 1: is_profile_complete: false -> wajib ke CompleteProfileScreen
        await tester.pumpWidget(
          const MaterialApp(
            home: OtpVerificationScreen(
              phoneNumber: '+62 812-7578-953',
              devOtpCode: '2486',
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 650));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Gunakan Kode'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Verifikasi & Masuk Aplikasi'));
        await tester.pumpAndSettle();

        expect(find.byType(CompleteProfileScreen), findsOneWidget);
        expect(AuthSession.instance.isProfileComplete, isFalse);

        // Kasus 2: is_profile_complete: true -> lewati CompleteProfileScreen & sinkron field lengkap
        returnCompleteFlag = true;
        AuthSession.instance.setGuestMode();
        await tester.pumpWidget(
          const MaterialApp(
            key: ValueKey('otp-case-2'),
            home: OtpVerificationScreen(
              phoneNumber: '+62 812-7578-953',
              devOtpCode: '2486',
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 650));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Gunakan Kode'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Verifikasi & Masuk Aplikasi'));
        await tester.pumpAndSettle();

        expect(find.byType(CompleteProfileScreen), findsNothing);
        expect(find.byType(SavedPlacesScreen), findsOneWidget);
        expect(AuthSession.instance.isProfileComplete, isTrue);
        expect(AuthSession.instance.userName, 'Siti Rahma');
        expect(AuthSession.instance.userOrigin, 'Agam, Sumatera Barat');
        expect(AuthSession.instance.emergencyContactName, 'Amak');
      },
    );

    testWidgets(
      'EditProfileScreen stays on screen on 400 error and persists via PUT /auth/profile on 200',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 932));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        const initialUser = UserProfile(
          id: 'usr-edit-01',
          phoneNumber: '+62 812-7578-953',
          fullName: 'Rina Lama',
          role: 'tourist',
          origin: 'Kota Padang, Sumatera Barat',
          email: 'rina@wisgo.id',
          isProfileComplete: true,
        );
        ApiConfig.setAuthSession(token: 'jwt-edit-01', user: initialUser);
        AuthSession.instance.syncFromApiUser(initialUser, isProfileComplete: true);

        Map<String, dynamic>? capturedBody;
        int putCount = 0;
        ApiClient.testHttpClient = MockClient((request) async {
          if (request.method == 'PUT' && request.url.path == '/api/v1/auth/profile') {
            putCount++;
            capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
            if (putCount == 1) {
              return http.Response(
                jsonEncode({'status': 'error', 'message': 'Format email tidak valid'}),
                400,
              );
            }
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'Profil diperbarui',
                'data': {
                  'id': 'usr-edit-01',
                  'phone_number': '+62 812-7578-953',
                  'full_name': 'Rina Baru',
                  'role': 'tourist',
                  'origin': capturedBody?['origin'] ?? 'Kota Padang, Sumatera Barat',
                  'email': 'rina@wisgo.id',
                  'is_profile_complete': true,
                },
              }),
              200,
            );
          }
          return http.Response(jsonEncode({'status': 'success', 'data': <String, dynamic>{}}), 200);
        });

        bool? editResult;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    editResult = await Navigator.of(context).push<bool>(
                      MaterialPageRoute<bool>(
                        builder: (_) => const EditProfileScreen(
                          initialName: 'Rina Lama',
                          initialPhone: '+62 812-7578-953',
                        ),
                      ),
                    );
                  },
                  child: const Text('Buka Edit Profil'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Buka Edit Profil'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).first, 'Rina Baru');
        await tester.pump();

        // Tap pertama -> 400 error -> tetap di layar, tampilkan pesan error, session tidak berubah
        await tester.tap(find.text('Simpan'));
        await tester.pumpAndSettle();

        expect(putCount, 1);
        expect(find.byType(EditProfileScreen), findsOneWidget);
        expect(find.textContaining('Format email tidak valid'), findsOneWidget);
        expect(AuthSession.instance.userName, 'Rina Lama');
        expect(editResult, isNull);

        // Tap kedua -> 200 OK -> simpan ke backend, update AuthSession, pop true
        await tester.tap(find.text('Simpan'));
        await tester.pumpAndSettle();

        expect(putCount, 2);
        expect(capturedBody?['full_name'], 'Rina Baru');
        expect(capturedBody?['phone_number'], isNotNull);
        expect(capturedBody?['is_profile_complete'], isTrue);
        expect(editResult, isTrue);
        expect(AuthSession.instance.userName, 'Rina Baru');
      },
    );

    test(
      'Avatar state is cleared on logout and isolated across different accounts',
      () {
        ApiConfig.useLocalhost();

        // 1. Akun A login & unggah foto lokal + URL server
        ApiConfig.setAuthSession(
          token: 'jwt-akun-a',
          user: const UserProfile(
            id: 'usr-akun-a',
            phoneNumber: '6281200000001',
            fullName: 'Akun A',
            role: 'tourist',
          ),
        );
        AuthSession.instance.syncFromApiUser(ApiConfig.currentUser!);
        AuthSession.instance.updateProfile(
          avatarBytes: Uint8List.fromList([0x89, 0x50, 0x4E, 0x47]),
          avatarUrl: '/uploads/avatars/avatar_a.png',
        );
        expect(AuthSession.instance.usesCustomPhoto, isTrue);
        expect(
          AuthSession.instance.avatarUrl,
          'http://localhost:8080/uploads/avatars/avatar_a.png',
        );

        // 2. Logout -> seluruh state avatar wajib bersih
        AuthSession.instance.setGuestMode();
        expect(AuthSession.instance.avatarBytes, isNull);
        expect(AuthSession.instance.avatarUrl, isNull);
        expect(AuthSession.instance.usesDefault3DAvatar, isTrue);

        // 3. Akun B login tanpa foto profil -> tidak mewarisi foto Akun A
        ApiConfig.setAuthSession(
          token: 'jwt-akun-b',
          user: const UserProfile(
            id: 'usr-akun-b',
            phoneNumber: '6281200000002',
            fullName: 'Akun B',
            role: 'tourist',
          ),
        );
        AuthSession.instance.syncFromApiUser(ApiConfig.currentUser!);
        expect(AuthSession.instance.avatarBytes, isNull);
        expect(AuthSession.instance.avatarUrl, isNull);
        expect(AuthSession.instance.usesDefault3DAvatar, isTrue);

        // 4. Akun A login kembali -> avatarUrl dari backend langsung pulih
        ApiConfig.setAuthSession(
          token: 'jwt-akun-a-2',
          user: const UserProfile(
            id: 'usr-akun-a',
            phoneNumber: '6281200000001',
            fullName: 'Akun A',
            role: 'tourist',
            avatarUrl: '/uploads/avatars/avatar_a.png',
          ),
        );
        AuthSession.instance.syncFromApiUser(ApiConfig.currentUser!);
        expect(AuthSession.instance.usesCustomPhoto, isTrue);
        expect(
          AuthSession.instance.avatarUrl,
          'http://localhost:8080/uploads/avatars/avatar_a.png',
        );
      },
    );

    testWidgets(
      'CompleteProfileScreen region picker selects Province & City at 360px and persists origin',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 780));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        Map<String, dynamic>? capturedBody;
        ApiClient.testHttpClient = MockClient((request) async {
          if (request.method == 'PUT' && request.url.path == '/api/v1/auth/profile') {
            capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'status': 'success',
                'data': {
                  'id': 'u-region-1',
                  'phone_number': '+628127578953',
                  'full_name': capturedBody?['full_name'],
                  'origin': capturedBody?['origin'],
                  'is_profile_complete': true,
                },
              }),
              200,
            );
          }
          return http.Response(jsonEncode({'status': 'success', 'data': <String, dynamic>{}}), 200);
        });

        bool? result;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    result = await Navigator.of(context).push<bool>(
                      MaterialPageRoute(
                        builder: (_) => const CompleteProfileScreen(
                          phoneNumber: '+62 812-7578-953',
                          returnResultOnFinish: true,
                        ),
                      ),
                    );
                  },
                  child: const Text('Buka Lengkapi'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Buka Lengkapi'));
        await tester.pumpAndSettle();

        expect(find.text('Wilayah Asal'), findsOneWidget);
        expect(find.text('Sumatera Barat'), findsOneWidget);
        expect(find.text('Kota Padang'), findsOneWidget);

        // Pilih Kota Bukittinggi di Sumatera Barat
        await tester.tap(find.text('Kota Padang'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Pilih Kota / Kabupaten'), findsOneWidget);
        await tester.tap(find.text('Kota Bukittinggi'));
        await tester.pumpAndSettle();
        expect(find.text('Kota Bukittinggi'), findsOneWidget);

        // Ganti Provinsi ke Riau -> daftar kota otomatis ikut berubah
        await tester.tap(find.text('Sumatera Barat'));
        await tester.pumpAndSettle();
        expect(find.text('Pilih Provinsi'), findsOneWidget);
        await tester.enterText(find.byType(TextField).last, 'Riau');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Riau').last);
        await tester.pumpAndSettle();

        expect(find.text('Riau'), findsOneWidget);
        expect(find.text('Kota Bukittinggi'), findsNothing);

        // Isi nama lalu simpan
        await tester.enterText(find.byType(TextField).first, 'Tifa Wisatawan');
        await tester.pump();
        final saveBtn = find.text('Simpan & Mulai Jelajah');
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(result, isTrue);
        expect(capturedBody?['full_name'], 'Tifa Wisatawan');
        expect((capturedBody?['origin'] as String), endsWith(', Riau'));
        expect(AuthSession.instance.provinceName, 'Riau');
      },
    );

    testWidgets(
      'LoginScreen Google OAuth cancel keeps user on LoginScreen in guest mode without error',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: LoginScreen(
              googleIdTokenProvider: () async => null,
            ),
          ),
        );

        final googleBtn = find.text('Lanjutkan dengan Google');
        await tester.ensureVisible(googleBtn);
        await tester.tap(googleBtn);
        await tester.pumpAndSettle();

        expect(AuthSession.instance.isGuest, isTrue);
        expect(find.text('Lanjutkan dengan Google'), findsOneWidget);
      },
    );

    testWidgets(
      'Google sign-in requires a valid mobile number before completing the profile',
      (tester) async {
        const fakeSignedJwt =
            'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ1c3ItZ29vZ2xlLTEiLCJleHAiOjQ3MDAwMDAwMDB9.abcdefghijklmnopqrstuvwxyz0123456789ABCDEF';
        Map<String, dynamic>? capturedProfileBody;

        ApiClient.testHttpClient = MockClient((request) async {
          if (request.url.path.endsWith('/auth/google') &&
              request.method == 'POST') {
            final reqBody = jsonDecode(request.body) as Map<String, dynamic>;
            expect(reqBody['id_token'], 'mock-google-rs256-id-token');
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'Login Google berhasil',
                'data': {
                  'token': fakeSignedJwt,
                  'refresh_token': 'ref-token-123',
                  'expires_in': 1800,
                  'is_new_user': true,
                  'is_profile_complete': false,
                  'user': {
                    'id': 'usr-google-1',
                    'phone_number': '',
                    'full_name': 'Rina Minang',
                    'email': 'rina.minang@gmail.com',
                    'role': 'tourist',
                    'is_profile_complete': false,
                  },
                },
              }),
              200,
            );
          }
          if (request.url.path.endsWith('/auth/profile') &&
              request.method == 'PUT') {
            capturedProfileBody =
                jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'status': 'success',
                'data': {
                  'id': 'usr-google-1',
                  'phone_number': '6281288889999',
                  'full_name': capturedProfileBody?['full_name'],
                  'email': capturedProfileBody?['email'],
                  'origin': capturedProfileBody?['origin'],
                  'role': 'tourist',
                  'is_profile_complete': true,
                },
              }),
              200,
            );
          }
          return http.Response(
            jsonEncode({'status': 'success', 'data': <String, dynamic>{}}),
            200,
          );
        });

        bool? loginResult;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    loginResult = await Navigator.of(context).push<bool>(
                      MaterialPageRoute(
                        builder: (_) => LoginScreen(
                          googleIdTokenProvider: () async =>
                              'mock-google-rs256-id-token',
                        ),
                      ),
                    );
                  },
                  child: const Text('Buka Login'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Buka Login'));
        await tester.pumpAndSettle();

        final googleBtn = find.text('Lanjutkan dengan Google');
        await tester.ensureVisible(googleBtn);
        await tester.tap(googleBtn);
        await tester.pumpAndSettle();

        // Harus mendarat di CompleteProfileScreen dengan badge Google & nama pre-filled
        expect(find.text('Lengkapi Profil'), findsOneWidget);
        expect(find.text('Google Terverifikasi'), findsOneWidget);
        expect(find.text('rina.minang@gmail.com'), findsWidgets);
        expect(find.text('Nomor WhatsApp (+62)'), findsOneWidget);
        expect(find.text('Wajib'), findsOneWidget);
        expect(find.text('Lewati dulu'), findsNothing);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(CompleteProfileScreen), findsOneWidget);

        final saveBtn = find.text('Simpan & Mulai Jelajah');
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();
        expect(find.text('Nomor HP wajib diisi.'), findsOneWidget);
        expect(capturedProfileBody, isNull);

        final phoneField = find.byType(TextField).at(2);
        await tester.ensureVisible(phoneField);
        await tester.enterText(phoneField, '07123456789');
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();
        expect(find.text('Masukkan nomor HP Indonesia yang valid.'), findsOneWidget);
        expect(capturedProfileBody, isNull);

        await tester.ensureVisible(phoneField);
        await tester.enterText(phoneField, '+62 812-8888-9999');
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(loginResult, isTrue);
        expect(capturedProfileBody?['full_name'], 'Rina Minang');
        expect(capturedProfileBody?['phone_number'], '6281288889999');
        expect(AuthSession.instance.isGuest, isFalse);
        expect(AuthSession.instance.userPhone, '6281288889999');
      },
    );

    testWidgets(
      'LoginScreen Google OAuth surfaces 409 Conflict error clearly and remains guest',
      (tester) async {
        ApiClient.testHttpClient = MockClient((request) async {
          if (request.url.path.endsWith('/auth/google') &&
              request.method == 'POST') {
            return http.Response(
              jsonEncode({
                'status': 'error',
                'message':
                    'email Google ini sudah terdaftar pada akun WhatsApp lain.',
              }),
              409,
            );
          }
          return http.Response(
            jsonEncode({'status': 'error', 'message': 'not found'}),
            404,
          );
        });

        await tester.pumpWidget(
          MaterialApp(
            home: LoginScreen(
              googleIdTokenProvider: () async => 'conflict-google-id-token',
            ),
          ),
        );

        final googleBtn = find.text('Lanjutkan dengan Google');
        await tester.ensureVisible(googleBtn);
        await tester.tap(googleBtn);
        await tester.pumpAndSettle();

        expect(AuthSession.instance.isGuest, isTrue);
        expect(
          find.textContaining('sudah terdaftar pada akun WhatsApp lain'),
          findsWidgets,
        );
      },
    );
  });
}
