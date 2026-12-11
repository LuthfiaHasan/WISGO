import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rancakin_mobile/core/network/api_client.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/features/auth/presentation/screens/login_screen.dart';
import 'package:rancakin_mobile/features/auth/presentation/screens/otp_verification_screen.dart';
import 'package:rancakin_mobile/features/auth/services/auth_session.dart';
import 'package:rancakin_mobile/features/saved/presentation/screens/saved_places_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiConfig.clearAuth();
    AuthSession.instance.setGuestMode();
    ApiConfig.useLocalhost();
    ApiClient.testHttpClient = null;
  });

  tearDown(() {
    ApiClient.testHttpClient = null;
    ApiConfig.clearAuth();
    AuthSession.instance.setGuestMode();
  });

  group('Login -> OTP -> Profile Flow (from SavedPlacesScreen isGuest: true)', () {
    testWidgets(
      'Starting from SavedPlacesScreen(isGuest: true), OTP login immediately shows full Profile data and survives Logout -> Re-Login',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1200));

        ApiClient.testHttpClient = MockClient((request) async {
          if (request.method == 'POST' && request.url.path == '/api/v1/auth/request-otp') {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'OTP dikirim',
                'data': {'phone_number': '628127578953', 'otp_code_dev': '2486', 'expires_in': 300},
              }),
              200,
            );
          }
          if (request.method == 'POST' && request.url.path == '/api/v1/auth/verify-otp') {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'Verifikasi berhasil',
                'data': {
                  'token': 'jwt-wisgo-usr-rina-99999',
                  'user': {
                    'id': 'usr-rina',
                    'phone_number': '628127578953',
                    'full_name': 'Rina Minang',
                    'role': 'tourist',
                  },
                },
              }),
              200,
            );
          }
          if (request.method == 'GET' && request.url.path == '/api/v1/users/saved') {
            return http.Response(
              jsonEncode({'status': 'success', 'message': 'OK', 'data': <dynamic>[]}),
              200,
            );
          }
          return http.Response(
            jsonEncode({'status': 'success', 'message': 'OK', 'data': <String, dynamic>{}}),
            200,
          );
        });

        // 1. Konstruksi identik dengan produksi (SplashScreen / LocationOnboardingScreen)
        await tester.pumpWidget(
          const MaterialApp(
            home: SavedPlacesScreen(
              isGuest: true,
              initialTabIndex: 0,
              initialLoading: false,
              initialOfflineMode: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 2. Ketuk Tab Profil -> buka tampilan Guest Profile -> tekan Masuk untuk ke LoginScreen
        await tester.tap(find.text('Profil'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Masuk / Buat Akun Sekarang'));
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsOneWidget);

        // 3. Ketik nomor WA lalu kirim OTP -> masuk OtpVerificationScreen
        await tester.enterText(find.byType(TextField).first, '8127578953');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Kirim Kode OTP 4 Digit'));
        await tester.pumpAndSettle();
        expect(find.byType(OtpVerificationScreen), findsOneWidget);

        // 4. Input 4 digit OTP lalu verifikasi
        final otpFields = find.byType(TextFormField);
        expect(otpFields, findsNWidgets(4));
        await tester.enterText(otpFields.at(0), '2');
        await tester.enterText(otpFields.at(1), '4');
        await tester.enterText(otpFields.at(2), '8');
        await tester.enterText(otpFields.at(3), '6');
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(ElevatedButton, 'Verifikasi & Masuk Aplikasi'));
        await tester.pumpAndSettle();

        // 5. Otomatis mendarat di SavedPlacesScreen pada Tab Profil dengan data profil utuh!
        expect(find.byType(SavedPlacesScreen), findsOneWidget);
        expect(find.byType(LoginScreen), findsNothing);
        expect(find.text('Rina Minang'), findsOneWidget);
        expect(find.text('Terverifikasi'), findsOneWidget);
        expect(find.text('MODE TAMU'), findsNothing);
        expect(find.text('Masuk untuk Fitur Penuh'), findsNothing);

        // 6. Logout dari Profil -> kembali ke LoginScreen -> login ulang tetap menampilkan profil utuh
        final logoutBtn = find.text('Keluar dari Akun');
        await tester.scrollUntilVisible(
          logoutBtn,
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(logoutBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ya, Keluar'));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();

        expect(ApiConfig.isAuthenticated, isFalse);
        expect(find.byType(LoginScreen), findsOneWidget);

        // Login ulang langsung dari LoginScreen yang terbuka setelah logout
        await tester.enterText(find.byType(TextField).first, '8127578953');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Kirim Kode OTP 4 Digit'));
        await tester.pumpAndSettle();
        final otpFields2 = find.byType(TextFormField);
        await tester.enterText(otpFields2.at(0), '2');
        await tester.enterText(otpFields2.at(1), '4');
        await tester.enterText(otpFields2.at(2), '8');
        await tester.enterText(otpFields2.at(3), '6');
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Verifikasi & Masuk Aplikasi'));
        await tester.pumpAndSettle();

        // Kembali ke Tab Profil -> data profil tetap muncul penuh
        await tester.tap(find.text('Profil'));
        await tester.pumpAndSettle();
        expect(find.text('Rina Minang'), findsOneWidget);
        expect(find.text('Terverifikasi'), findsOneWidget);
      },
    );

    testWidgets(
      'OTP login preserves backend role & avatarUrl and triggers single saved-places fetch',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1200));
        int savedFetchCount = 0;

        ApiClient.testHttpClient = MockClient((request) async {
          if (request.method == 'POST' && request.url.path == '/api/v1/auth/request-otp') {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'OTP dikirim',
                'data': {'phone_number': '628127578953', 'otp_code_dev': '2486', 'expires_in': 300},
              }),
              200,
            );
          }
          if (request.method == 'POST' && request.url.path == '/api/v1/auth/verify-otp') {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'Verifikasi berhasil',
                'data': {
                  'token': 'jwt-wisgo-vendor-usr-mitra-99999',
                  'user': {
                    'id': 'usr-mitra',
                    'phone_number': '628127578953',
                    'full_name': 'Mitra Nagari Harau',
                    'role': 'vendor',
                    'avatar_url': 'https://cdn.rancak.in/avatar/vendor1.png',
                  },
                },
              }),
              200,
            );
          }
          if (request.method == 'GET' && request.url.path == '/api/v1/users/saved') {
            savedFetchCount++;
            return http.Response(
              jsonEncode({'status': 'success', 'message': 'OK', 'data': <dynamic>[]}),
              200,
            );
          }
          return http.Response(
            jsonEncode({'status': 'success', 'message': 'OK', 'data': <String, dynamic>{}}),
            200,
          );
        });

        await tester.pumpWidget(
          const MaterialApp(
            home: SavedPlacesScreen(
              isGuest: true,
              initialTabIndex: 0,
              initialLoading: false,
              initialOfflineMode: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Profil'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Masuk / Buat Akun Sekarang'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first, '8127578953');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Kirim Kode OTP 4 Digit'));
        await tester.pumpAndSettle();

        final otpFields = find.byType(TextFormField);
        await tester.enterText(otpFields.at(0), '2');
        await tester.enterText(otpFields.at(1), '4');
        await tester.enterText(otpFields.at(2), '8');
        await tester.enterText(otpFields.at(3), '6');
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(ElevatedButton, 'Verifikasi & Masuk Aplikasi'));
        await tester.pumpAndSettle();

        expect(ApiConfig.currentUser?.role, 'vendor');
        expect(ApiConfig.currentUser?.avatarUrl, 'https://cdn.rancak.in/avatar/vendor1.png');
        expect(savedFetchCount, 1);
      },
    );

    testWidgets(
      'LoginScreen top bar renders single Kembali button and aligns 8-digit phone error message',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1200));
        await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
        await tester.pumpAndSettle();

        expect(find.text('Kembali'), findsOneWidget);

        await tester.enterText(find.byType(TextField), '81234');
        await tester.tap(find.text('Kirim Kode OTP 4 Digit'));
        await tester.pumpAndSettle();

        expect(find.textContaining('minimal 8 digit'), findsOneWidget);
      },
    );
  });
}
