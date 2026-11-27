import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/features/auth/presentation/screens/login_screen.dart';
import 'package:rancakin_mobile/features/auth/presentation/screens/otp_verification_screen.dart';
import 'package:rancakin_mobile/features/saved/presentation/screens/saved_places_screen.dart';

void main() {
  setUp(() {
    ApiConfig.clearAuth();
  });

  tearDown(() {
    ApiConfig.clearAuth();
  });

  group('Login -> Logout -> Re-Login Cycle Tests', () {
    testWidgets('Cycle 1: Profile Tab Logout pushes LoginScreen non-destructively and returns gracefully to Beranda', (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1200));

      // 1. Initial State: Authenticated in SavedPlacesScreen on Profile Tab
      const mockUser = UserProfile(
        id: 'usr-fauzi-01',
        phoneNumber: '+62 812-7578-953',
        fullName: 'Ahmad Fauzi',
        role: 'Wisatawan Nusantara',
      );
      ApiConfig.setAuthSession(token: 'mock-token-1', user: mockUser);

      await tester.pumpWidget(
        const MaterialApp(
          home: SavedPlacesScreen(
            initialTabIndex: 4,
            initialLoading: false,
            initialOfflineMode: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ahmad Fauzi'), findsOneWidget);
      expect(find.text('Terverifikasi'), findsOneWidget);

      // 2. Logout -> directly pushes LoginScreen (non-destructive)
      final logoutBtn = find.widgetWithText(TextButton, 'Keluar dari Akun');
      await tester.scrollUntilVisible(logoutBtn, 200, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(logoutBtn);
      await tester.pumpAndSettle();

      final confirmBtn = find.widgetWithText(ElevatedButton, 'Keluar');
      await tester.tap(confirmBtn);
      await tester.pumpAndSettle();

      expect(ApiConfig.isAuthenticated, isFalse);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(SavedPlacesScreen, skipOffstage: false), findsOneWidget);

      // Verify that LoginScreen has canPop == true
      final loginContext = tester.element(find.byType(LoginScreen));
      expect(Navigator.of(loginContext).canPop(), isTrue);

      // 3. Test tapping Kembali pops back to SavedPlacesScreen on Beranda tab
      final kembaliBtn = find.text('Kembali').first;
      expect(kembaliBtn, findsOneWidget);
      await tester.tap(kembaliBtn);
      await tester.pumpAndSettle();

      // We should be back on SavedPlacesScreen (Beranda) without crash
      expect(find.byType(SavedPlacesScreen), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
      expect(find.text('Jelajah Sumbar'), findsOneWidget);
    });

    testWidgets('Cycle 2: Multiple Login -> Logout -> Login cycles remain stable', (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1200));

      await tester.pumpWidget(
        const MaterialApp(
          home: SavedPlacesScreen(
            initialTabIndex: 0,
            initialLoading: false,
            initialOfflineMode: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (int cycle = 1; cycle <= 3; cycle++) {
        // Authenticate
        final profile = UserProfile(
          id: 'usr-00$cycle',
          phoneNumber: '+62 812-7578-95$cycle',
          fullName: 'Wisatawan $cycle',
          role: 'Wisatawan Nusantara',
        );
        ApiConfig.setAuthSession(token: 'token-$cycle', user: profile);
        await tester.pumpAndSettle();

        expect(ApiConfig.isAuthenticated, isTrue);

        // Navigate to Profile tab via bottom bar
        await tester.tap(find.text('Profil'));
        await tester.pumpAndSettle();

        // Scroll back to top of Profile ListView in case prior cycle scrolled down
        await tester.scrollUntilVisible(
          find.text('Wisatawan $cycle'),
          -300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(find.text('Wisatawan $cycle'), findsOneWidget);
        expect(find.text('Terverifikasi'), findsOneWidget);

        // Logout -> pushes LoginScreen
        final logoutBtn = find.widgetWithText(TextButton, 'Keluar dari Akun');
        await tester.scrollUntilVisible(logoutBtn, 200, scrollable: find.byType(Scrollable).first);
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -150));
        await tester.pumpAndSettle();
        await tester.tap(logoutBtn);
        await tester.pumpAndSettle();

        final confirmBtn = find.widgetWithText(ElevatedButton, 'Keluar');
        await tester.tap(confirmBtn);
        await tester.pumpAndSettle();

        expect(ApiConfig.isAuthenticated, isFalse);
        expect(find.byType(LoginScreen), findsOneWidget);

        // Pop LoginScreen back to SavedPlacesScreen (Beranda)
        await tester.tap(find.text('Kembali').first);
        await tester.pumpAndSettle();
        // Wait for the 3-second logout SnackBar to dismiss before starting the next cycle
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();
        expect(find.byType(SavedPlacesScreen), findsOneWidget);
        expect(find.text('Jelajah Sumbar'), findsOneWidget);
      }
    });

    testWidgets('Cycle 3: OtpVerificationScreen pops gracefully back to SavedPlacesScreen on success', (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1200));

      await tester.pumpWidget(
        const MaterialApp(
          home: SavedPlacesScreen(
            initialTabIndex: 0,
            initialLoading: false,
            initialOfflineMode: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open LoginScreen by tapping locked Profil tab as guest
      await tester.tap(find.text('Profil'));
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);

      // Push OtpVerificationScreen
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      nav.push<bool>(
        MaterialPageRoute(
          builder: (_) => const OtpVerificationScreen(
            phoneNumber: '+62 812-7578-953',
            canonicalPhone: '628127578953',
            devOtpCode: '2486',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(OtpVerificationScreen), findsOneWidget);

      // Verify canPop is true on OtpVerificationScreen
      final otpContext = tester.element(find.byType(OtpVerificationScreen));
      expect(Navigator.of(otpContext).canPop(), isTrue);

      // Simulate authentication session & graceful pop
      const profile = UserProfile(
        id: 'usr-fauzi-01',
        phoneNumber: '+62 812-7578-953',
        fullName: 'Ahmad Fauzi',
        role: 'Wisatawan Nusantara',
      );
      ApiConfig.setAuthSession(token: 'active-jwt-token-777', user: profile);

      Navigator.of(otpContext).pop(true);
      await tester.pumpAndSettle();

      // Now at LoginScreen, which also pops if canPop is true
      if (find.byType(LoginScreen).evaluate().isNotEmpty) {
        final loginCtx = tester.element(find.byType(LoginScreen));
        Navigator.of(loginCtx).pop(true);
        await tester.pumpAndSettle();
      }

      // Assert we are back on SavedPlacesScreen and authenticated!
      expect(find.byType(SavedPlacesScreen), findsOneWidget);
      expect(ApiConfig.isAuthenticated, isTrue);

      // Tap Profil tab now that we are authenticated
      await tester.tap(find.text('Profil'));
      await tester.pumpAndSettle();
      expect(find.text('Ahmad Fauzi'), findsOneWidget);
      expect(find.text('Terverifikasi'), findsOneWidget);
    });
  });
}
