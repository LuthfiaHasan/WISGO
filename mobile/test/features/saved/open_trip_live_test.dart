import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/features/fair_price/data/models/fair_price_tariff_model.dart';
import 'package:rancakin_mobile/features/saved/presentation/screens/saved_places_screen.dart';

void main() {
  setUp(() {
    ApiConfig.clearAuth();
  });

  tearDown(() {
    ApiConfig.clearAuth();
  });

  group('Open Trip Live Integration & Guest Mode Access Tests', () {
    testWidgets(
      'Guest mode can view Open Trip board read-only, but tapping Buat Open Trip or Gabung triggers AuthGuard',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1000));
        expect(ApiConfig.isAuthenticated, isFalse);

        await tester.pumpWidget(
          const MaterialApp(
            home: SavedPlacesScreen(
              initialTabIndex: 1,
              initialLoading: false,
              initialOfflineMode: true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Verifikasi papan Open Trip tampil (read-only) untuk Mode Tamu
        expect(find.text('Open Trip Sumbar'), findsOneWidget);
        expect(find.text('Eksplor Harau & Batang Tabik'), findsOneWidget);
        expect(find.text('Island Hopping Mandeh & Snorkeling'), findsOneWidget);

        // 2. Ketuk tombol "+ Buat Open Trip" -> wajib memicu AuthGuard
        final createBtn = find.byKey(const Key('btn_create_open_trip'));
        await tester.ensureVisible(createBtn);
        await tester.pumpAndSettle();
        await tester.tap(createBtn);
        await tester.pumpAndSettle();

        expect(find.text('Masuk Terlebih Dahulu'), findsOneWidget);
        expect(find.textContaining('Buat Open Trip'), findsWidgets);

        // Tutup AuthGuard dengan "Lanjutkan sebagai Tamu"
        await tester.tap(find.byKey(const Key('btn_auth_guard_guest')));
        await tester.pumpAndSettle();
        expect(find.text('Masuk Terlebih Dahulu'), findsNothing);

        // 3. Ketuk tombol "Gabung" di kartu Open Trip -> wajib memicu AuthGuard
        final joinBtn = find.byKey(const Key('btn_join_open_trip_local-trip-1'));
        await tester.ensureVisible(joinBtn);
        await tester.pumpAndSettle();
        await tester.tap(joinBtn);
        await tester.pumpAndSettle();

        expect(find.text('Masuk Terlebih Dahulu'), findsOneWidget);
        expect(find.textContaining('Gabung Open Trip'), findsWidgets);
      },
    );

    testWidgets(
      'Authenticated user can open Buat Open Trip form, pick 1 destination from dropdown, category auto-locks to BE-1 destination, and submit adds trip to UI',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1100));

        const mockUser = UserProfile(
          id: 'usr-open-trip-01',
          phoneNumber: '+62 812-7578-953',
          fullName: 'Rani Minang',
          role: 'Wisatawan Nusantara',
        );
        ApiConfig.setAuthSession(
          token: 'mock-jwt-open-trip',
          user: mockUser,
        );
        expect(ApiConfig.isAuthenticated, isTrue);

        await tester.pumpWidget(
          const MaterialApp(
            home: SavedPlacesScreen(
              initialTabIndex: 1,
              initialLoading: false,
              initialOfflineMode: true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Ketuk tombol "+ Buat Open Trip" -> langsung membuka form (tanpa AuthGuard)
        final createBtn = find.byKey(const Key('btn_create_open_trip'));
        await tester.ensureVisible(createBtn);
        await tester.pumpAndSettle();
        await tester.tap(createBtn);
        await tester.pumpAndSettle();

        expect(find.text('Masuk Terlebih Dahulu'), findsNothing);
        expect(find.text('Buat Jadwal Open Trip'), findsOneWidget);

        // 2. Verifikasi kategori awal terkunci otomatis mengikuti destinasi pertama
        final firstDest = kAllSumbarDestinations.first;
        final secondDest = kAllSumbarDestinations.firstWhere(
          (d) => d.natureType != firstDest.natureType,
        );

        final lockedCategoryFinder =
            find.byKey(const Key('locked_open_trip_category'));
        expect(lockedCategoryFinder, findsOneWidget);
        expect(
          find.descendant(
            of: lockedCategoryFinder,
            matching: find.text(firstDest.natureType),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: lockedCategoryFinder,
            matching: find.byIcon(Icons.lock_outline_rounded),
          ),
          findsOneWidget,
        );
        // Pastikan kategori read-only (bukan TextField yang bisa diketik manual)
        expect(
          find.descendant(
            of: lockedCategoryFinder,
            matching: find.byType(TextField),
          ),
          findsNothing,
        );

        // 3. Ubah destinasi lewat dropdown -> kategori otomatis berubah & terkunci
        await tester.tap(find.byKey(const Key('dropdown_open_trip_destination')));
        await tester.pumpAndSettle();

        final secondItemText = '${secondDest.title} (${secondDest.subRegion})';
        await tester.tap(find.text(secondItemText).last);
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: lockedCategoryFinder,
            matching: find.text(secondDest.natureType),
          ),
          findsOneWidget,
        );

        // 4. Isi judul & submit -> trip baru langsung tampil di daftar Open Trip UI
        await tester.enterText(
          find.byKey(const Key('input_open_trip_title')),
          'Barengan Sunset Gunung Padang',
        );
        await tester.pumpAndSettle();

        final submitBtn = find.byKey(const Key('btn_submit_open_trip'));
        await tester.ensureVisible(submitBtn);
        await tester.pumpAndSettle();
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();

        expect(find.text('Buat Jadwal Open Trip'), findsNothing);
        expect(find.text('Barengan Sunset Gunung Padang'), findsOneWidget);
      },
    );

    testWidgets(
      'Authenticated user joining an Open Trip decrements available seats by 1 and shows Terdaftar badge',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1100));

        const mockUser = UserProfile(
          id: 'usr-joiner-02',
          phoneNumber: '+62 813-1111-2222',
          fullName: 'Budi Minang',
          role: 'Wisatawan Nusantara',
        );
        ApiConfig.setAuthSession(
          token: 'mock-jwt-joiner',
          user: mockUser,
        );

        await tester.pumpWidget(
          const MaterialApp(
            home: SavedPlacesScreen(
              initialTabIndex: 1,
              initialLoading: false,
              initialOfflineMode: true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Awalnya local-trip-1 memiliki 6 kursi tersedia
        expect(find.textContaining('Kuota: 6 kursi'), findsOneWidget);
        final joinBtn = find.byKey(const Key('btn_join_open_trip_local-trip-1'));
        expect(joinBtn, findsOneWidget);

        // Ketuk "Gabung" -> dialog konfirmasi muncul (tanpa AuthGuard)
        await tester.ensureVisible(joinBtn);
        await tester.pumpAndSettle();
        await tester.tap(joinBtn);
        await tester.pumpAndSettle();

        expect(find.text('Masuk Terlebih Dahulu'), findsNothing);
        expect(find.text('Minta Bergabung'), findsOneWidget);

        // Konfirmasi "Minta Bergabung"
        await tester.tap(find.text('Minta Bergabung'));
        await tester.pumpAndSettle();

        // Sisa kursi berkurang 1 (6 -> 5) & tombol berubah menjadi badge "Terdaftar ✓"
        expect(find.textContaining('Kuota: 5 kursi'), findsWidgets);
        expect(find.byKey(const Key('btn_join_open_trip_local-trip-1')), findsNothing);
        final joinedBadge =
            find.byKey(const Key('badge_joined_open_trip_local-trip-1'));
        expect(joinedBadge, findsOneWidget);
        expect(
          find.descendant(of: joinedBadge, matching: find.text('Terdaftar ✓')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Host sees Hapus button on newly created Open Trip and confirming delete removes it from board',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1100));

        const hostUser = UserProfile(
          id: 'usr-host-03',
          phoneNumber: '+62 812-9999-8888',
          fullName: 'Siti Host',
          role: 'Wisatawan Nusantara',
        );
        ApiConfig.setAuthSession(
          token: 'mock-jwt-host',
          user: hostUser,
        );

        await tester.pumpWidget(
          const MaterialApp(
            home: SavedPlacesScreen(
              initialTabIndex: 1,
              initialLoading: false,
              initialOfflineMode: true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Host membuat Open Trip baru
        final createBtn = find.byKey(const Key('btn_create_open_trip'));
        await tester.ensureVisible(createBtn);
        await tester.pumpAndSettle();
        await tester.tap(createBtn);
        await tester.pumpAndSettle();

        const createdTitle = 'Trip Pribadi Host ke Puncak Lawang';
        await tester.enterText(
          find.byKey(const Key('input_open_trip_title')),
          createdTitle,
        );
        await tester.pumpAndSettle();

        final submitBtn = find.byKey(const Key('btn_submit_open_trip'));
        await tester.ensureVisible(submitBtn);
        await tester.pumpAndSettle();
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();

        expect(find.text(createdTitle), findsOneWidget);

        // 2. Host melihat tombol "Hapus" pada trip miliknya (key: btn_delete_open_trip_...)
        final deleteBtn = find.byWidgetPredicate(
          (widget) =>
              widget.key is ValueKey<String> &&
              (widget.key as ValueKey<String>)
                  .value
                  .startsWith('btn_delete_open_trip_'),
        );
        expect(deleteBtn, findsOneWidget);

        // 3. Ketuk tombol "Hapus" -> muncul dialog konfirmasi "Hapus Open Trip?"
        await tester.ensureVisible(deleteBtn);
        await tester.pumpAndSettle();
        await tester.tap(deleteBtn);
        await tester.pumpAndSettle();

        expect(find.text('Hapus Open Trip?'), findsOneWidget);

        // 4. Konfirmasi hapus -> trip langsung hilang dari papan Open Trip
        await tester.tap(find.byKey(const Key('btn_confirm_delete_open_trip')));
        await tester.pumpAndSettle();

        expect(find.text('Hapus Open Trip?'), findsNothing);
        expect(find.text(createdTitle), findsNothing);
        expect(deleteBtn, findsNothing);
      },
    );
  });
}
