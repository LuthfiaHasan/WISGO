import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_client.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/features/auth/presentation/screens/login_screen.dart';
import 'package:rancakin_mobile/features/auth/services/auth_session.dart';
import 'package:rancakin_mobile/features/fair_price/data/models/fair_price_tariff_model.dart';
import 'package:rancakin_mobile/features/saved/presentation/screens/saved_places_screen.dart';
import 'package:rancakin_mobile/features/saved/services/destination_review_store.dart';

void main() {
  testWidgets('Peta uses destination-focused headings on a phone', (tester) async {
    AuthSession.instance.setGuestMode();
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        home: SavedPlacesScreen(
          initialTabIndex: 3,
          initialLoading: false,
          initialOfflineMode: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('EKSPLORASI DESTINASI'), findsOneWidget);
    expect(find.text('Peta Wisata'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SavedPlacesScreen displays facilities on initial card without fee table', (tester) async {
    AuthSession.instance.setGuestMode();
    await tester.binding.setSurfaceSize(const Size(430, 932));

    await tester.pumpWidget(
      MaterialApp(
        home: SavedPlacesScreen(
          initialTabIndex: 0, // Explore feed
          initialLoading: false,
          initialOfflineMode: false,
          initialDestinationsForTest: kAllSumbarDestinations,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Initial Beranda shows clean header + showcase sections
    expect(find.text('Jelajah Wisata'), findsOneWidget);
    expect(find.text('Kategori Layanan'), findsOneWidget);
    expect(find.text('Rekomendasi Terdekat'), findsOneWidget);
    expect(find.textContaining('Tiket: Rp'), findsNothing);

    // Scroll down to verify the destination cards
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1150));
    await tester.pumpAndSettle();
    expect(find.text('Panorama 360°'), findsWidgets);
    expect(find.text('Detail'), findsWidgets);

    // Scroll back up to Search Bar
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 1150));
    await tester.pumpAndSettle();

    // Initial card must NOT have the fee list directly visible
    expect(find.text('RINCIAN BIAYA RESMI (VERTIKAL)'), findsNothing);

    // 2. Search Bar is present and functional
    final searchFinder = find.byType(TextField);
    expect(searchFinder, findsOneWidget);

    await tester.enterText(searchFinder, 'Harau');
    await tester.pumpAndSettle();

    expect(find.text('Lembah Harau & Air Terjun Sarasah Bunta'), findsOneWidget);

    // 3. Sort button opens bottom sheet and allows selecting Jarak Terdekat (GPS)
    expect(find.text('Urutkan'), findsOneWidget);
    await tester.tap(find.text('Urutkan'));
    await tester.pumpAndSettle();
    expect(find.text('Jarak Terdekat (GPS)'), findsOneWidget);
    await tester.tap(find.text('Jarak Terdekat (GPS)'));
    await tester.pumpAndSettle();
    expect(find.text('Terdekat'), findsOneWidget);

    // 4. Tap 'Detail' on Lembah Harau to navigate directly to DestinationDetailScreen (no pop-up sheet)
    final detailButtonFinder = find.widgetWithText(ElevatedButton, 'Detail').first;
    await tester.ensureVisible(detailButtonFinder);
    await tester.pumpAndSettle();
    await tester.tap(detailButtonFinder);
    await tester.pumpAndSettle();

    // Verify we landed directly on clean 2-tab guide screen (no WA Vendor button)
    expect(find.text('Pesan via WhatsApp Vendor'), findsNothing);
    expect(find.text('Panduan'), findsOneWidget);
    expect(find.text('Tarif & Fasilitas'), findsNothing);
    expect(find.text('Kesiapan Medan Lapangan'), findsOneWidget);
    expect(find.text('Fasilitas di Kawasan Wisata'), findsOneWidget);

    // Switch to Ulasan tab: verify locked before visit/Open Trip, then unlocked after Open Trip completion
    await tester.tap(find.textContaining('Ulasan ('));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ulasan Terkunci'), findsOneWidget);
    expect(find.text('Tambah Ulasan'), findsNothing);

    AuthSession.instance.setAuthenticatedUser(
      name: 'Wisatawan Uji',
      phone: '081234567890',
      isProfileComplete: true,
      authToken: 'test-jwt-redesign-1',
    );
    DestinationReviewStore.instance
        .unlockFromCompletedOpenTrip('Air Terjun Lubuk Hitam');
    await tester.pumpAndSettle();
    // Re-open Ulasan tab or rebuild to see unlocked state
    await tester.tap(find.text('Panduan'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Ulasan ('));
    await tester.pumpAndSettle();
    expect(find.text('Tambah Ulasan'), findsOneWidget);

    ApiClient.testHttpClient = MockClient((request) async {
      if (request.method == 'POST' && request.url.path.contains('/reviews')) {
        final payload = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'status': 'success',
            'message': 'OK',
            'data': {
              'review': {
                'id': 'rev-redesign-1',
                'destination_id': 'dest-001',
                'destination_name': 'Ngarai Sianok',
                'user_id': payload['user_id'] ?? 'usr-redesign-1',
                'user_name': payload['user_name'] ?? 'Ahmad Fauzi',
                'author_badge': 'Wisatawan WISGO',
                'rating': payload['rating'] ?? 5,
                'review_comment': payload['review_comment'] ?? '',
                'tags': payload['tags'] ?? <String>[],
                'helpful_count': 0,
                'is_gps_verified': false,
                'is_important': false,
                'created_at': DateTime.now().toIso8601String(),
              },
            },
          }),
          201,
        );
      }
      return http.Response('{}', 404);
    });
    ApiConfig.setAuthSession(
      token: 'jwt-test-redesign',
      user: const UserProfile(
        id: 'usr-redesign-1',
        phoneNumber: '628127578953',
        fullName: 'Ahmad Fauzi',
        role: 'tourist',
        isProfileComplete: true,
      ),
    );

    await tester.tap(find.text('Tambah Ulasan'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsWidgets);

    await tester.enterText(
      find.byType(TextField).last,
      'Sangat asri, pemandangan indah, dan tarif parkir transparan!',
    );
    await tester.tap(find.text('Kirim Ulasan ke WISGO'));
    await tester.pumpAndSettle();
    expect(
      find.text('"Sangat asri, pemandangan indah, dan tarif parkir transparan!"'),
      findsOneWidget,
    );
    ApiClient.testHttpClient = null;
    ApiConfig.clearAuth();
  });

  testWidgets('Usul Wisata modal opens and renders without unbounded layout error', (tester) async {
    AuthSession.instance.setAuthenticatedUser(
      name: 'Tester WISGO',
      phone: '+62 812-0000-0000',
      authToken: 'test-jwt-redesign-2',
    );
    await tester.binding.setSurfaceSize(const Size(430, 932));
    ApiConfig.setAuthSession(
      token: 'test-token',
      user: const UserProfile(
        id: 'usr-test-1',
        phoneNumber: '+62 812-0000-0001',
        fullName: 'Tester Wisata',
        role: 'tourist',
      ),
    );
    addTearDown(ApiConfig.clearAuth);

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

    expect(find.text('Usul Wisata'), findsOneWidget);
    await tester.tap(find.text('Usul Wisata'));
    await tester.pumpAndSettle();

    expect(find.text('Usul Destinasi'), findsOneWidget);
    expect(find.byKey(const Key('tab_riwayat_usulan')), findsOneWidget);
    expect(find.text('Isi Contoh Narasi'), findsNothing);
  });

  testWidgets('Guest tapping Usul Wisata triggers AuthGuard and can navigate to LoginScreen instead of opening UsulDestinasiSheet', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    ApiConfig.clearAuth();
    AuthSession.instance.setGuestMode();
    addTearDown(ApiConfig.clearAuth);
    expect(ApiConfig.isAuthenticated, isFalse);

    await tester.pumpWidget(
      const MaterialApp(
        home: SavedPlacesScreen(
          initialTabIndex: 0,
          initialLoading: false,
          initialOfflineMode: false,
          isGuest: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Usul Wisata'), findsOneWidget);
    await tester.tap(find.text('Usul Wisata'));
    await tester.pumpAndSettle();

    // Tamu boleh membuka sheet untuk "Simpan Titik Ini" offline, lalu AuthGuard memblokir saat kirim usulan
    expect(find.text('Usul Destinasi'), findsOneWidget);
    final submitBtn = find.byKey(const Key('btn_submit_proposal'));
    await tester.scrollUntilVisible(
      submitBtn,
      250,
      scrollable: find.descendant(
        of: find.byKey(const Key('usul_form_scroll')),
        matching: find.byType(Scrollable),
      ).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(submitBtn);
    await tester.pumpAndSettle();

    expect(find.text('Masuk Terlebih Dahulu'), findsOneWidget);
    expect(find.text('Masuk / Daftar Akun WISGO'), findsOneWidget);

    await tester.tap(find.byKey(const Key('btn_auth_guard_login')));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets(
    'SavedPlacesScreen logout flow clears auth session atomically, transitions to Guest Mode, and shows SnackBar',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1000));
      addTearDown(() => ApiConfig.clearAuth());

      const mockUser = UserProfile(
        id: 'usr-fauzi-01',
        phoneNumber: '+62 812-7578-953',
        fullName: 'Ahmad Fauzi',
        role: 'Wisatawan Nusantara',
      );
      ApiClient.testHttpClient = MockClient((request) async {
      if (request.method == 'POST' && request.url.path.contains('/reviews')) {
        final payload = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'status': 'success',
            'message': 'OK',
            'data': {
              'review': {
                'id': 'rev-redesign-1',
                'destination_id': 'dest-001',
                'destination_name': 'Ngarai Sianok',
                'user_id': payload['user_id'] ?? 'usr-redesign-1',
                'user_name': payload['user_name'] ?? 'Ahmad Fauzi',
                'author_badge': 'Wisatawan WISGO',
                'rating': payload['rating'] ?? 5,
                'review_comment': payload['review_comment'] ?? '',
                'tags': payload['tags'] ?? <String>[],
                'helpful_count': 0,
                'is_gps_verified': false,
                'is_important': false,
                'created_at': DateTime.now().toIso8601String(),
              },
            },
          }),
          201,
        );
      }
      return http.Response('{}', 404);
    });
    ApiConfig.setAuthSession(
        token: 'mock-jwt-token-active-999',
        user: mockUser,
      );
      expect(ApiConfig.isAuthenticated, isTrue);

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

      expect(find.byType(SavedPlacesScreen), findsOneWidget);
      expect(find.text('Ahmad Fauzi'), findsOneWidget);
      expect(find.text('Terverifikasi'), findsOneWidget);

      final logoutButtonFinder = find.text('Keluar dari Akun');
      await tester.scrollUntilVisible(
        logoutButtonFinder,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(logoutButtonFinder, findsOneWidget);

      await tester.tap(logoutButtonFinder);
      await tester.pumpAndSettle();
      expect(find.text('Keluar dari Akun WISGO?'), findsOneWidget);

      final confirmLogoutButton = find.text('Ya, Keluar');
      await tester.tap(confirmLogoutButton);
      await tester.pumpAndSettle();

      expect(ApiConfig.isAuthenticated, isFalse);
      expect(ApiConfig.authToken, isNull);
      expect(ApiConfig.currentUser, isNull);

      expect(find.byType(SnackBar), findsOneWidget);
      expect(
        find.text('Berhasil keluar dari akun. Anda kini dalam Mode Tamu.'),
        findsOneWidget,
      );
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(
        find.byType(SavedPlacesScreen, skipOffstage: false),
        findsOneWidget,
      );

      await tester.tap(find.text('Kembali').first);
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsNothing);
      expect(find.byType(SavedPlacesScreen), findsOneWidget);
      expect(find.text('Jelajah Wisata'), findsOneWidget);
      expect(find.text('Terverifikasi'), findsNothing);
    },
  );

  testWidgets('SavedPlacesScreen renders Base64 Data URI cover_image from backend as MemoryImage', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));
    const pngBase64 =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';

    ApiClient.testHttpClient = MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '/api/v1/destinations') {
        return http.Response(
          jsonEncode([
            {
              'id': 'dest-base64-1',
              'slug': 'dest-base64-1',
              'name': 'Puncak Bukik Base64',
              'category': 'Alam & Geopark',
              'city_regency': 'Kab. Agam',
              'description': 'Destinasi uji sampul Base64 dari CMS admin.',
              'cover_image': pngBase64,
              'estimated_cost': 15000,
              'distance_km': 42.0,
              'travel_time_min': 65,
            },
          ]),
          200,
        );
      }
      return http.Response('[]', 200);
    });
    addTearDown(() => ApiClient.testHttpClient = null);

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

    expect(find.text('Puncak Bukik Base64'), findsWidgets);
    final memoryImages = find.byWidgetPredicate(
      (w) => w is Image && w.image is MemoryImage,
    );
    expect(memoryImages, findsWidgets);
  });

  testWidgets('Guest mode triggers AuthGuard login popup on Usul Wisata', (tester) async {
    AuthSession.instance.setGuestMode();
    await tester.binding.setSurfaceSize(const Size(430, 932));

    await tester.pumpWidget(
      const MaterialApp(
        home: SavedPlacesScreen(
          initialTabIndex: 0,
          initialLoading: false,
          initialOfflineMode: false,
          isGuest: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Usul Wisata'));
    await tester.pumpAndSettle();

    final submitBtn = find.byKey(const Key('btn_submit_proposal'));
    await tester.scrollUntilVisible(
      submitBtn,
      250,
      scrollable: find.descendant(
        of: find.byKey(const Key('usul_form_scroll')),
        matching: find.byType(Scrollable),
      ).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(submitBtn);
    await tester.pumpAndSettle();

    expect(find.text('Masuk Terlebih Dahulu'), findsOneWidget);
    expect(find.text('Masuk / Daftar Akun WISGO'), findsOneWidget);
    expect(find.byKey(const Key('btn_auth_guard_login')), findsOneWidget);
  });
}
