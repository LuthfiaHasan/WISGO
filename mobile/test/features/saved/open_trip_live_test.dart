import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/features/fair_price/data/models/fair_price_tariff_model.dart';
import 'package:rancakin_mobile/features/saved/presentation/screens/saved_places_screen.dart';
import 'package:rancakin_mobile/features/trip_planner/models/open_trip_model.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/open_trip_create_sheet.dart';

void main() {
  late int initialHarauQuotaFilled;

  setUp(() {
    ApiConfig.clearAuth();
    initialHarauQuotaFilled = kMockOpenTrips.first.quotaFilled;
  });

  tearDown(() {
    ApiConfig.clearAuth();
    kMockOpenTrips.first.quotaFilled = initialHarauQuotaFilled;
  });

  group('Open Trip Live Integration & Guest Mode Access Tests', () {
    testWidgets(
      'Guest mode can view Open Trip board read-only, but tapping Buat Open Trip or Gabung triggers AuthGuard',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1100));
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

        final mainScrollable = find.byType(Scrollable).first;

        // 1. Verifikasi papan Open Trip / Trip Go tampil (read-only) untuk Mode Tamu
        expect(find.text('Trip Go'), findsWidgets);
        expect(find.text(kMockOpenTrips.first.title), findsOneWidget);

        // 2. Ketuk tombol "Daftar & Bayar" di kartu Open Trip -> wajib memicu AuthGuard
        final joinBtn = find.byKey(Key('btn_join_open_trip_${kMockOpenTrips.first.id}'));
        await tester.scrollUntilVisible(joinBtn, 250, scrollable: mainScrollable);
        await tester.pumpAndSettle();
        await tester.tap(joinBtn);
        await tester.pumpAndSettle();

        expect(find.text('Masuk Terlebih Dahulu'), findsOneWidget);
        expect(find.textContaining('Gabung Open Trip'), findsWidgets);

        // Tutup AuthGuard dengan "Lanjutkan sebagai Tamu"
        await tester.tap(find.byKey(const Key('btn_auth_guard_guest')));
        await tester.pumpAndSettle();
        expect(find.text('Masuk Terlebih Dahulu'), findsNothing);

        // 3. Scroll ke tombol "+ Buat Jadwal Open Trip Baru" -> wajib memicu AuthGuard
        final createBtn = find.byKey(const Key('btn_create_open_trip'));
        await tester.scrollUntilVisible(createBtn, 300, scrollable: mainScrollable);
        await tester.pumpAndSettle();
        await tester.tap(createBtn);
        await tester.pumpAndSettle();

        expect(find.text('Masuk Terlebih Dahulu'), findsOneWidget);
        expect(find.textContaining('Buat Open Trip'), findsWidgets);
      },
    );

    testWidgets(
      'Authenticated user can open Buat Open Trip form, pick 1 destination from dropdown, category auto-locks to BE-1 destination, and submit adds trip to UI',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1200));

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

        // 1. Scroll & ketuk tombol "+ Buat Jadwal Open Trip Baru" -> langsung membuka form (tanpa AuthGuard)
        final createBtn = find.byKey(const Key('btn_create_open_trip'));
        await tester.scrollUntilVisible(
          createBtn,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(createBtn);
        await tester.pumpAndSettle();

        expect(find.text('Masuk Terlebih Dahulu'), findsNothing);
        expect(find.text('PENGAJUAN PENYELENGGARA OPEN TRIP'), findsOneWidget);

        // Langkah 1: Data Diri -> isi Instagram lalu lanjut ke Upload KTP
        final sheetTextFields = find.descendant(
          of: find.byType(OpenTripCreateSheet),
          matching: find.byType(TextField),
        );
        await tester.enterText(sheetTextFields.at(2), '@rani_minang');
        await tester.tap(find.text('Lanjut ke Upload KTP →'));
        await tester.pumpAndSettle();

        // Langkah 2: Upload KTP (stub helper langsung valid) -> lanjut ke Detail Trip
        await tester.tap(find.widgetWithText(OutlinedButton, 'Upload KTP'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Lanjut ke Detail Trip →'));
        await tester.pumpAndSettle();

        // Pastikan level Medium/Easy dipilih lalu isi keterangan pengalaman pada Langkah 3
        await tester.tap(find.widgetWithText(ChoiceChip, 'Easy'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Masukkan pengalaman memandu atau keterangan lisensi'),
          'Pemandu wisata lokal Sumbar 5 tahun',
        );
        await tester.pumpAndSettle();

        // 2. Verifikasi kategori awal terkunci otomatis mengikuti destinasi pertama BE-1
        final firstDest = kAllSumbarDestinations.first;
        final secondDest = kAllSumbarDestinations.firstWhere(
          (d) =>
              determineCategoryForDestination(d.title) !=
              determineCategoryForDestination(firstDest.title),
        );

        final lockedCategoryFinder =
            find.byKey(const Key('locked_open_trip_category'));
        expect(lockedCategoryFinder, findsOneWidget);
        expect(
          find.descendant(
            of: lockedCategoryFinder,
            matching: find.text(determineCategoryForDestination(firstDest.title)),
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

        // 3. Ganti destinasi ke destinasi dengan kategori berbeda -> kategori terkunci otomatis berubah
        await tester.tap(find.byKey(const Key('dropdown_open_trip_destination')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(secondDest.title).last);
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: lockedCategoryFinder,
            matching: find.text(determineCategoryForDestination(secondDest.title)),
          ),
          findsOneWidget,
        );

        // 4. Pastikan level Easy setelah ganti destinasi (agar tidak wajib upload lisensi Hard), isi pengalaman & judul
        await tester.tap(find.widgetWithText(ChoiceChip, 'Easy'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Masukkan pengalaman memandu atau keterangan lisensi'),
          'Pemandu wisata lokal Sumbar 5 tahun',
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('input_open_trip_title')),
          'Barengan Sunset Gunung Padang',
        );
        await tester.pumpAndSettle();

        final submitBtn = find.byKey(const Key('btn_submit_open_trip'));
        await tester.scrollUntilVisible(
          submitBtn,
          300,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();

        // Sebelum checkbox perjanjian Host dicentang, tombol publikasi wajib non-aktif
        expect(tester.widget<ElevatedButton>(submitBtn).onPressed, isNull);
        final agreeBox = find.byKey(const Key('checkbox_host_agreement'));
        await tester.ensureVisible(agreeBox);
        await tester.tap(agreeBox);
        await tester.pumpAndSettle();
        expect(tester.widget<ElevatedButton>(submitBtn).onPressed, isNotNull);

        await tester.ensureVisible(submitBtn);
        await tester.pumpAndSettle();
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();

        expect(find.text('PENGAJUAN PENYELENGGARA OPEN TRIP'), findsNothing);

        // Scroll ke atas papan Open Trip untuk memastikan trip baru muncul di posisi teratas
        await tester.scrollUntilVisible(
          find.text('Barengan Sunset Gunung Padang'),
          -350,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Barengan Sunset Gunung Padang'), findsOneWidget);
      },
    );

    testWidgets(
      'Authenticated user joining an Open Trip decrements available seats by 1 and shows Terdaftar badge',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1200));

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

        final targetTrip = kMockOpenTrips.first;
        final initialAvailable = targetTrip.quotaMax - targetTrip.quotaFilled;
        expect(
          find.text('Sisa $initialAvailable Kursi'),
          findsWidgets,
        );

        final joinBtn = find.byKey(Key('btn_join_open_trip_${targetTrip.id}'));
        await tester.scrollUntilVisible(
          joinBtn,
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        // Ketuk "Daftar & Bayar" -> setujui TripGoAgreementDialog -> membuka modal Escrow Payment
        await tester.tap(joinBtn);
        await tester.pumpAndSettle();
        if (find.text('Setuju & Lanjutkan').evaluate().isNotEmpty) {
          await tester.tap(find.byType(Checkbox).first);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Setuju & Lanjutkan'));
          await tester.pumpAndSettle();
        }

        expect(find.text('Masuk Terlebih Dahulu'), findsNothing);
        expect(find.text('TRANSAKSI SISTEM RESMI WISGO'), findsOneWidget);
        expect(
          find.byKey(const Key('open_trip_payment_standards_card')),
          findsOneWidget,
        );

        // Ketuk tombol Bayar di sheet pembayaran -> menuju Step 2 (Simulator Konfirmasi Pembayaran)
        final payBtn = find.textContaining('Bayar Rp');
        await tester.scrollUntilVisible(
          payBtn,
          250,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(payBtn);
        await tester.pumpAndSettle();

        // Step 2: Simulator Konfirmasi Pembayaran -> ketuk tombol konfirmasi Escrow
        final confirmBtn = find.byKey(const Key('btn_confirm_escrow_payment'));
        await tester.scrollUntilVisible(
          confirmBtn,
          250,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        expect(confirmBtn, findsOneWidget);
        await tester.tap(confirmBtn);
        await tester.pumpAndSettle();

        // Step 3: Struk Resmi menampilkan ESCROW_LOCKED & kode E-Ticket QR
        expect(find.text('TRANSAKSI WISGO BERHASIL!'), findsOneWidget);
        expect(find.text('ESCROW_LOCKED'), findsOneWidget);
        expect(find.byKey(const Key('txt_escrow_qr_ticket')), findsOneWidget);

        // Tutup receipt e-Tiket
        final finishBtn = find.text('Simpan e-Tiket & Selesai');
        await tester.scrollUntilVisible(
          finishBtn,
          250,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(finishBtn);
        await tester.pumpAndSettle();

        // Sisa kursi berkurang 1 & tombol berubah menjadi tombol interaktif "Lihat E-Ticket ✓"
        expect(
          find.text('Terdaftar'),
          findsWidgets,
        );
        expect(targetTrip.quotaFilled, initialHarauQuotaFilled + 1);
        expect(find.byKey(Key('btn_join_open_trip_${targetTrip.id}')), findsNothing);
        final joinedBadge =
            find.byKey(Key('badge_joined_open_trip_${targetTrip.id}'));
        expect(joinedBadge, findsOneWidget);
        expect(
          find.descendant(of: joinedBadge, matching: find.text('Lihat E-Ticket ✓')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Host sees Hapus button on newly created Open Trip and confirming delete removes it from board',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1200));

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

        // Verifikasi tombol Panduan di header membuka Panduan Resmi Trip Go WISGO
        await tester.tap(find.text('Panduan'));
        await tester.pumpAndSettle();
        expect(find.text('PANDUAN TRIP GO'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.close_rounded).last);
        await tester.pumpAndSettle();

        // 1. Host membuka form Buat Open Trip
        final createBtn = find.byKey(const Key('btn_create_open_trip'));
        await tester.scrollUntilVisible(
          createBtn,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(createBtn);
        await tester.pumpAndSettle();

        // Langkah 1 & 2 wizard penyelenggara -> menuju Langkah 3 Detail Trip
        final sheetTextFields = find.descendant(
          of: find.byType(OpenTripCreateSheet),
          matching: find.byType(TextField),
        );
        await tester.enterText(sheetTextFields.at(2), '@host_lawang');
        await tester.tap(find.text('Lanjut ke Upload KTP →'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(OutlinedButton, 'Upload KTP'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Lanjut ke Detail Trip →'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ChoiceChip, 'Easy'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Masukkan pengalaman memandu atau keterangan lisensi'),
          'Pemandu Puncak Lawang berpengalaman',
        );
        await tester.pumpAndSettle();

        const createdTitle = 'Trip Pribadi Host ke Puncak Lawang';
        final titleField = find.byKey(const Key('input_open_trip_title'));
        await tester.scrollUntilVisible(
          titleField,
          250,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.enterText(titleField, createdTitle);
        await tester.pumpAndSettle();

        final submitBtn = find.byKey(const Key('btn_submit_open_trip'));
        await tester.scrollUntilVisible(
          submitBtn,
          300,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();

        // Sebelum checkbox perjanjian Host dicentang, tombol publikasi wajib non-aktif
        expect(tester.widget<ElevatedButton>(submitBtn).onPressed, isNull);
        final agreeBox = find.byKey(const Key('checkbox_host_agreement'));
        await tester.ensureVisible(agreeBox);
        await tester.tap(agreeBox);
        await tester.pumpAndSettle();
        expect(tester.widget<ElevatedButton>(submitBtn).onPressed, isNotNull);

        await tester.ensureVisible(submitBtn);
        await tester.pumpAndSettle();
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();

        expect(find.text('PENGAJUAN PENYELENGGARA OPEN TRIP'), findsNothing);

        // Scroll ke atas papan Open Trip untuk melihat trip baru milik Host
        await tester.scrollUntilVisible(
          find.text(createdTitle),
          -350,
          scrollable: find.byType(Scrollable).first,
        );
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
        await tester.scrollUntilVisible(
          deleteBtn,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(deleteBtn, findsOneWidget);

        // 3. Ketuk tombol "Hapus" -> muncul dialog konfirmasi "Hapus Open Trip?"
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

    test(
      'OpenTripItem.fromBackendJson preserves custom dynamic category from backend DB and falls back only when empty',
      () {
        final dynamicCatTrip = OpenTripItem.fromBackendJson({
          'id': 'st-dyn-1',
          'user_id': 'usr-host-1',
          'title': 'Ekowisata Bahari Mentawai',
          'destination_route': 'Pulau Sipora',
          'category': 'Ekowisata Bahari',
          'available_seats': 5,
          'cost_per_person': 350000,
          'departure_date': '2026-12-20T07:00:00Z',
        });
        expect(dynamicCatTrip.category, 'Ekowisata Bahari');

        final emptyCatTrip = OpenTripItem.fromBackendJson({
          'id': 'st-dyn-2',
          'user_id': 'usr-host-1',
          'title': 'Trip Masjid Raya',
          'destination_route': 'Masjid Raya Sumatera Barat',
          'category': '   ',
          'available_seats': 5,
          'cost_per_person': 100000,
          'departure_date': '2026-12-20T07:00:00Z',
        });
        expect(emptyCatTrip.category, 'Religi');
      },
    );

    testWidgets(
      'Open Trip category chips load dynamically from backend callback and hide default checkmark icon',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1100));

        await tester.pumpWidget(
          MaterialApp(
            home: SavedPlacesScreen(
              initialTabIndex: 1,
              initialLoading: false,
              initialOfflineMode: false,
              onLoadOpenTripCategories: () async => const [
                'Alam & Geopark',
                'Ekowisata Bahari',
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.widgetWithText(FilterChip, 'Semua'), findsOneWidget);
        expect(find.widgetWithText(FilterChip, 'Alam & Geopark'), findsOneWidget);
        expect(find.widgetWithText(FilterChip, 'Ekowisata Bahari'), findsOneWidget);
        expect(find.widgetWithText(FilterChip, 'Kuliner'), findsNothing);

        final chips = tester.widgetList<FilterChip>(find.byType(FilterChip));
        for (final chip in chips) {
          expect(chip.showCheckmark, isFalse);
        }

        await tester.tap(find.widgetWithText(FilterChip, 'Ekowisata Bahari'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Belum ada Trip Go untuk'), findsOneWidget);

        await tester.tap(find.widgetWithText(FilterChip, 'Semua'));
        await tester.pumpAndSettle();
        expect(find.text(kMockOpenTrips.first.title), findsOneWidget);
      },
    );

    testWidgets(
      'Open Trip category chips fall back cleanly to 5 canonical clusters without checkmark when offline',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1100));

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

        expect(find.widgetWithText(FilterChip, 'Semua'), findsOneWidget);
        final chipListScrollable = find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.right,
        );
        for (final cluster in kStandardTravelCategories) {
          await tester.scrollUntilVisible(
            find.widgetWithText(FilterChip, cluster.name),
            120,
            scrollable: chipListScrollable.first,
          );
          await tester.pumpAndSettle();
          expect(find.widgetWithText(FilterChip, cluster.name), findsOneWidget);
        }

        final chips = tester.widgetList<FilterChip>(find.byType(FilterChip));
        for (final chip in chips) {
          expect(chip.showCheckmark, isFalse);
        }
      },
    );
  });
}
