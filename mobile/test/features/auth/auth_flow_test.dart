import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/core/services/api_service.dart';
import 'package:rancakin_mobile/features/auth/presentation/screens/login_screen.dart';
import 'package:rancakin_mobile/features/auth/presentation/screens/otp_verification_screen.dart';

void main() {
  setUp(() {
    ApiConfig.clearAuth();
  });

  group('Auth Flow UI & Session Reactivity Tests', () {
    testWidgets('LoginScreen should display title, phone input, and submit button', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: LoginScreen(),
        ),
      );

      expect(find.text('Masuk ke Akun'), findsOneWidget);
      expect(find.text('Kirim Kode OTP WhatsApp'), findsOneWidget);
      expect(find.text('Kembali'), findsWidgets);
      expect(find.text('812-7578-953'), findsOneWidget);
      expect(find.text('Lanjutkan dengan Google'), findsOneWidget);
      expect(find.text('Lanjutkan dengan Apple'), findsOneWidget);
    });

    testWidgets('OtpVerificationScreen displays phone, allows manual numpad input, and disables autofill button', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: OtpVerificationScreen(
            phoneNumber: '+62 812-7578-953',
            canonicalPhone: '628127578953',
            devOtpCode: '2486',
          ),
        ),
      );

      // Verify header and phone
      expect(find.text('Masukkan Kode OTP'), findsOneWidget);
      expect(find.text('+62 812-7578-953'), findsOneWidget);

      // Enforce manual mode: 'Isi Otomatis' must not exist
      expect(find.text('Isi Otomatis'), findsNothing);

      // Enter digits manually using the 4 native-keyboard TextFormField slots
      final otpFields = find.byType(TextFormField);
      expect(otpFields, findsNWidgets(4));
      await tester.enterText(otpFields.at(0), '2');
      await tester.pump();
      await tester.enterText(otpFields.at(1), '4');
      await tester.pump();
      await tester.enterText(otpFields.at(2), '8');
      await tester.pump();
      await tester.enterText(otpFields.at(3), '6');
      await tester.pump();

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
  });
}
