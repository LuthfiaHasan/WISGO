import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/features/fair_price/data/models/fair_price_tariff_model.dart';
import 'package:rancakin_mobile/features/saved/presentation/screens/saved_places_screen.dart';

void main() {
  tearDown(() {
    ApiConfig.clearAuth();
  });

  group('Saved Places Strict Auth Gate (Opsi 2)', () {
    testWidgets('Guest opening Saved Places modal sees locked state with 0 dummy items', (tester) async {
      ApiConfig.clearAuth();
      await tester.binding.setSurfaceSize(const Size(430, 932));

      await tester.pumpWidget(
        const MaterialApp(
          home: SavedPlacesScreen(
            initialTabIndex: 0,
            initialOfflineMode: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Mode Tamu: titik merah di ikon Simpan tidak boleh tampil
      expect(find.byKey(const Key('saved_icon_badge_dot')), findsNothing);

      // Buka modal Semua Layanan -> lalu Destinasi Tersimpan dari tombol kategori "Simpan"
      await tester.tap(find.text('Lainnya'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('saved_places_guest_locked')), findsOneWidget);
      expect(find.text('Simpan Destinasi Favorit Anda'), findsOneWidget);
      expect(find.byKey(const Key('btn_saved_modal_login')), findsOneWidget);
      expect(find.text('Destinasi Tersimpan (4)'), findsNothing);
    });

    testWidgets('Guest tapping bookmark triggers AuthGuard dialog', (tester) async {
      ApiConfig.clearAuth();
      await tester.binding.setSurfaceSize(const Size(430, 932));

      await tester.pumpWidget(
        MaterialApp(
          home: SavedPlacesScreen(
            initialTabIndex: 0,
            initialOfflineMode: true,
            initialDestinationsForTest: kAllSumbarDestinations,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Ketuk ikon bookmark di kartu rekomendasi terdekat
      final bookmarkIcon = find.byIcon(Icons.bookmark_border_rounded).first;
      await tester.ensureVisible(bookmarkIcon);
      await tester.pumpAndSettle();
      await tester.tap(bookmarkIcon);
      await tester.pumpAndSettle();

      // AuthGuard dialog wajib muncul
      expect(find.text('Masuk Terlebih Dahulu'), findsOneWidget);
      expect(find.textContaining('Simpan Destinasi Favorit'), findsOneWidget);
    });

    testWidgets('Authenticated user can bookmark, see saved count, and logout hides local view', (tester) async {
      ApiConfig.setAuthSession(
        token: 'jwt-test-saved',
        user: const UserProfile(
          id: 'usr-test-01',
          fullName: 'Budi Santoso',
          phoneNumber: '+628123456789',
          role: 'wisatawan',
        ),
      );
      await tester.binding.setSurfaceSize(const Size(430, 932));

      await tester.pumpWidget(
        MaterialApp(
          home: SavedPlacesScreen(
            initialTabIndex: 0,
            initialOfflineMode: true,
            initialDestinationsForTest: kAllSumbarDestinations,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Simpan 1 destinasi
      final bookmarkIcon = find.byIcon(Icons.bookmark_border_rounded).first;
      await tester.ensureVisible(bookmarkIcon);
      await tester.pumpAndSettle();
      await tester.tap(bookmarkIcon);
      await tester.pumpAndSettle();

      // Tidak boleh ada AuthGuard dialog
      expect(find.text('Masuk Terlebih Dahulu'), findsNothing);

      // Scroll kembali ke atas agar tombol kategori "Simpan" tidak tertutup SliverAppBar
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
      await tester.pumpAndSettle();

      // Buka panel "Lainnya" agar ikon kategori "Simpan" & titik merah indikator terlihat
      await tester.tap(find.text('Lainnya'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Simpan'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();

      // Titik merah indikator wajib muncul saat user login & punya >= 1 simpanan
      expect(find.byKey(const Key('saved_icon_badge_dot')), findsOneWidget);

      // Buka modal Destinasi Tersimpan -> harus menampilkan (1)
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('Destinasi Tersimpan (1)'), findsOneWidget);
      expect(find.byKey(const Key('saved_places_guest_locked')), findsNothing);

      // Ketuk ikon bookmark di dalam modal -> kartu langsung hilang & berubah ke (0)
      await tester.tap(find.byIcon(Icons.bookmark_rounded).last);
      await tester.pumpAndSettle();
      expect(find.text('Destinasi Tersimpan (0)'), findsOneWidget);
      expect(find.text('Belum Ada Destinasi Disimpan'), findsOneWidget);

      // Tutup modal -> titik merah di ikon Simpan otomatis hilang karena 0 tersimpan
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('saved_icon_badge_dot')), findsNothing);

      // Simpan lagi 1 destinasi untuk menguji logout
      final bookmarkIconAgain = find.byIcon(Icons.bookmark_border_rounded).first;
      await tester.ensureVisible(bookmarkIconAgain);
      await tester.pumpAndSettle();
      await tester.tap(bookmarkIconAgain);
      await tester.pumpAndSettle();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lainnya'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Simpan'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('saved_icon_badge_dot')), findsOneWidget);

      // Logout -> titik merah hilang otomatis & tampilan lokal kembali ke locked state Mode Tamu
      ApiConfig.clearAuth();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('saved_icon_badge_dot')), findsNothing);

      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('saved_places_guest_locked')), findsOneWidget);
      expect(find.text('Destinasi Tersimpan (1)'), findsNothing);
    });
  });
}
