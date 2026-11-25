import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/features/auth/presentation/screens/login_screen.dart';
import 'package:rancakin_mobile/features/saved/presentation/screens/saved_places_screen.dart';

void main() {
  setUp(() {
    ApiConfig.clearAuth();
  });

  tearDown(() {
    ApiConfig.clearAuth();
  });

  group('Flutter Logout Flow & Guest Mode Transition Tests', () {
    testWidgets(
      'Clicking Keluar in confirmation dialog clears session, moves background tab to Beranda, displays SnackBar, and pushes LoginScreen non-destructively',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1000));

        // 1. Inisialisasi sesi autentikasi awal (Authenticated State)
        const mockUser = UserProfile(
          id: 'usr-fauzi-01',
          phoneNumber: '+62 812-7578-953',
          fullName: 'Ahmad Fauzi',
          role: 'Wisatawan Nusantara',
        );
        ApiConfig.setAuthSession(
          token: 'mock-jwt-token-active-999',
          user: mockUser,
        );
        expect(ApiConfig.isAuthenticated, isTrue);
        expect(ApiConfig.authToken, 'mock-jwt-token-active-999');

        // 2. Render SavedPlacesScreen pada tab Profile (index 4)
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

        // 3. Verifikasi kondisi awal profil terotentikasi
        expect(find.byType(SavedPlacesScreen), findsOneWidget);
        expect(find.text('Ahmad Fauzi'), findsOneWidget);
        expect(find.text('Terverifikasi'), findsOneWidget);
        expect(find.text('Wisatawan Nusantara'), findsWidgets);
        expect(find.text('OTP WhatsApp'), findsOneWidget);

        // Scroll ke bawah untuk memastikan tombol "Keluar dari Akun" terlihat
        final logoutButtonFinder = find.widgetWithText(TextButton, 'Keluar dari Akun');
        await tester.scrollUntilVisible(
          logoutButtonFinder,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(logoutButtonFinder, findsOneWidget);
        expect(find.text('Masuk ke Akun WISGO'), findsNothing);

        // 4. Klik tombol "Keluar dari Akun" untuk membuka dialog konfirmasi
        await tester.tap(logoutButtonFinder);
        await tester.pumpAndSettle();

        // Verifikasi dialog konfirmasi muncul dengan opsi Batal dan Keluar
        expect(find.byType(Dialog), findsOneWidget);
        expect(find.text('Keluar dari Akun?'), findsOneWidget);
        expect(
          find.text('Anda akan kembali ke halaman awal WISGO dan perlu verifikasi WhatsApp OTP untuk masuk kembali.'),
          findsOneWidget,
        );
        expect(find.widgetWithText(OutlinedButton, 'Batal'), findsOneWidget);
        final confirmLogoutButton = find.widgetWithText(ElevatedButton, 'Keluar');
        expect(confirmLogoutButton, findsOneWidget);

        // 5. Klik tombol "Keluar" pada dialog konfirmasi
        await tester.tap(confirmLogoutButton);
        await tester.pumpAndSettle(); // Selesaikan transisi LoginScreen & tampilkan SnackBar

        // 6. Verifikasi Pembersihan Sesi Autentikasi secara atomik
        expect(ApiConfig.isAuthenticated, isFalse);
        expect(ApiConfig.authToken, isNull);
        expect(ApiConfig.currentUser, isNull);

        // 7. Verifikasi SnackBar berhasil ditampilkan dengan teks yang tepat
        expect(find.byType(SnackBar), findsOneWidget);
        expect(
          find.text('Berhasil keluar dari akun. Anda kini dalam Mode Tamu.'),
          findsOneWidget,
        );

        // 8. Verifikasi LoginScreen langsung tampil secara non-destruktif
        //    dan SavedPlacesScreen tetap ter-mount di stack bawah
        expect(find.byType(Dialog), findsNothing);
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.text('Masuk ke Akun'), findsOneWidget);
        expect(
          find.byType(SavedPlacesScreen, skipOffstage: false),
          findsOneWidget,
        );
        final loginContext = tester.element(find.byType(LoginScreen));
        expect(Navigator.of(loginContext).canPop(), isTrue);

        // 9. Kembali dari LoginScreen ke SavedPlacesScreen -> tab latar belakang sudah di Beranda (index 0)
        await tester.tap(find.text('Kembali'));
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsNothing);
        expect(find.byType(SavedPlacesScreen), findsOneWidget);
        expect(find.text('Jelajah Sumbar'), findsOneWidget);
        expect(find.text('Terverifikasi'), findsNothing);
      },
    );

    testWidgets(
      'Guest tapping Profil tab in bottom navigation bar goes directly to LoginScreen without AuthGuard modal, and returns to Beranda',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1000));
        expect(ApiConfig.isAuthenticated, isFalse);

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

        expect(find.text('Jelajah Sumbar'), findsOneWidget);

        // Ketuk tab Profil di bottom navigation bar
        await tester.tap(find.text('Profil'));
        await tester.pumpAndSettle();

        // Langsung ke LoginScreen tanpa modal AuthGuard
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.text('Masuk dengan WhatsApp'), findsNothing);

        // Kembali ke SavedPlacesScreen -> tetap di tab Beranda
        await tester.tap(find.text('Kembali'));
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsNothing);
        expect(find.byType(SavedPlacesScreen), findsOneWidget);
        expect(find.text('Jelajah Sumbar'), findsOneWidget);
      },
    );

    testWidgets(
      'Opening SavedPlacesScreen(initialTabIndex: 4) while unauthenticated falls back to Beranda (index 0)',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 932));
        expect(ApiConfig.isAuthenticated, isFalse);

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

        // Tab Profil terkunci -> otomatis jatuh ke Beranda
        expect(find.byType(SavedPlacesScreen), findsOneWidget);
        expect(find.text('Jelajah Sumbar'), findsOneWidget);
        expect(find.text('Tamu (Guest)'), findsNothing);
      },
    );

    testWidgets(
      'Clicking Batal in confirmation dialog cancels logout and preserves session',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1000));

        const mockUser = UserProfile(
          id: 'usr-fauzi-01',
          phoneNumber: '+62 812-7578-953',
          fullName: 'Ahmad Fauzi',
          role: 'Wisatawan Nusantara',
        );
        ApiConfig.setAuthSession(
          token: 'active-session-token',
          user: mockUser,
        );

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

        final logoutButtonFinder = find.widgetWithText(TextButton, 'Keluar dari Akun');
        await tester.scrollUntilVisible(
          logoutButtonFinder,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        // Buka dialog
        await tester.tap(logoutButtonFinder);
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsOneWidget);

        // Klik Batal
        await tester.tap(find.widgetWithText(OutlinedButton, 'Batal'));
        await tester.pumpAndSettle();

        // Verifikasi dialog tertutup dan sesi autentikasi tetap aktif
        expect(find.byType(Dialog), findsNothing);
        expect(ApiConfig.isAuthenticated, isTrue);
        expect(ApiConfig.authToken, 'active-session-token');
        expect(find.text('Terverifikasi'), findsOneWidget);
        expect(
          find.text('Berhasil keluar dari akun. Anda kini dalam Mode Tamu.'),
          findsNothing,
        );

        // Scroll kembali ke atas untuk memverifikasi profil tetap utuh
        await tester.scrollUntilVisible(
          find.text('Ahmad Fauzi'),
          -300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Ahmad Fauzi'), findsOneWidget);
      },
    );
  });
}
