import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/features/trip_planner/models/open_trip_model.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/open_trip_card.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/open_trip_create_sheet.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/open_trip_detail_sheet.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/trip_group_chat_sheet.dart';
import 'package:rancakin_mobile/features/trip_planner/utils/organizer_media_helper.dart';

final Uint8List _kValidTestPng = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

void main() {
  setUp(() {
    ApiConfig.clearAuth();
    organizerPhotoPickerOverride = ({String defaultFileName = 'foto_ktp.jpg'}) async =>
        PickedPhotoResult(
          name: defaultFileName,
          bytes: _kValidTestPng,
          sizeBytes: _kValidTestPng.length,
        );
  });

  tearDown(() {
    organizerPhotoPickerOverride = null;
  });

  final testTrip = kMockOpenTrips.first.copyWith(
    id: 'st-176390001',
    userId: 'usr-host-01',
    destinationId: 'dest-001',
    title: 'Eksplor Lembah Harau Weekend',
    singleDestination: 'Lembah Harau & Sarasah Bunta',
    category: 'Wisata Alam & Pegunungan',
    departureDate: 'Sabtu, 28 Nov 2026 • 06.00 WIB',
    duration: '2 Hari 1 Malam',
    quotaMax: 8,
    quotaFilled: 6,
    pricePerPerson: 135000,
    contactWa: '081211111111',
  );

  group('Open Trip Detail & Management Tests (BE-2 Contract)', () {
    testWidgets('1. Mengetuk kartu Open Trip membuka Modal Detail dengan info lengkap', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: OpenTripCard(trip: testTrip),
            ),
          ),
        ),
      );

      // Verify card exists
      expect(find.byType(OpenTripCard), findsOneWidget);
      expect(find.text('Eksplor Lembah Harau Weekend'), findsOneWidget);

      // Tap card title to open modal bottom sheet
      await tester.tap(find.text('Eksplor Lembah Harau Weekend').first);
      await tester.pumpAndSettle();

      // Modal bottom sheet should be open
      expect(find.byType(OpenTripDetailSheet), findsOneWidget);

      // Verify complete details displayed inside sheet
      expect(find.text('Eksplor Lembah Harau Weekend'), findsWidgets);
      expect(find.text('Wisata Alam & Pegunungan'), findsWidgets);
      expect(find.text('Lembah Harau & Sarasah Bunta'), findsWidgets);
      expect(find.text('Sabtu, 28 Nov 2026 • 06.00 WIB'), findsWidgets);
      // expect(find.text('081211111111'), findsWidgets);
      expect(find.textContaining('135.000'), findsWidgets);
      expect(find.textContaining('Kuota Tersisa'), findsWidgets);
      expect(find.text('TITIK KUMPUL • GOOGLE MAPS'), findsOneWidget);
      expect(find.text(testTrip.meetingPointName), findsWidgets);
      expect(find.text('Arahkan Maps ↗'), findsOneWidget);
    });

    testWidgets('2. Host melihat daftar peserta, tombol Edit Open Trip, dan tombol Hapus Trip', (tester) async {
      // Authenticate as the host
      ApiConfig.setAuthSession(
        token: 'host-auth-token-999',
        user: const UserProfile(
          id: 'usr-host-01',
          phoneNumber: '628121111111',
          fullName: 'Rahmat Hidayat',
          role: 'organizer',
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OpenTripDetailSheet(trip: testTrip),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Host view requirements:
      // A. Tombol Edit Open Trip harus tampil
      expect(find.text('Edit Trip Go'), findsOneWidget);

      // B. Tombol Hapus Trip harus tampil
      expect(find.text('Hapus Trip'), findsOneWidget);

      // C. Daftar Peserta Bergabung harus tampil untuk Host
      expect(find.textContaining('Daftar Peserta Bergabung'), findsOneWidget);

      // D. Host TIDAK boleh melihat tombol Gabung Open Trip
      expect(find.text('Gabung Trip Go'), findsNothing);
    });

    testWidgets('3. Non-host / Tamu hanya melihat tombol Gabung (tanpa Edit dan tanpa Hapus)', (tester) async {
      // Unauthenticated (Guest)
      ApiConfig.clearAuth();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OpenTripDetailSheet(trip: testTrip),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Non-host requirements:
      // A. Tombol Daftar & Bayar Trip Go harus tampil
      expect(find.text('Daftar & Bayar Trip Go'), findsOneWidget);

      // B. Tombol Edit TIDAK boleh tampil
      expect(find.text('Edit Trip Go'), findsNothing);

      // C. Tombol Hapus TIDAK boleh tampil
      expect(find.text('Hapus Trip'), findsNothing);

      // D. Daftar peserta private host TIDAK boleh tampil
      expect(find.textContaining('Daftar Peserta Bergabung'), findsNothing);
    });

    testWidgets('4. Non-host saat kuota habis menampilkan badge Penuh', (tester) async {
      ApiConfig.clearAuth();

      final fullTrip = testTrip.copyWith(quotaFilled: 8, quotaMax: 8);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OpenTripDetailSheet(trip: fullTrip),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Should display Penuh instead of Gabung
      expect(find.textContaining('Penuh'), findsWidgets);
      expect(find.text('Gabung Trip Go'), findsNothing);
    });

    testWidgets('5. Host mengetuk Edit Open Trip membuka form modal edit lengkap', (tester) async {
      ApiConfig.setAuthSession(
        token: 'host-auth-token-999',
        user: const UserProfile(
          id: 'usr-host-01',
          phoneNumber: '628121111111',
          fullName: 'Rahmat Hidayat',
          role: 'organizer',
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OpenTripDetailSheet(trip: testTrip),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Edit Open Trip
      await tester.tap(find.text('Edit Trip Go'));
      await tester.pumpAndSettle();

      // Verify edit form modal is shown with editable fields
      expect(find.text('Simpan Perubahan'), findsOneWidget);
      expect(find.text('Judul Trip Go'), findsOneWidget);
      expect(find.text('Destinasi Utama'), findsOneWidget);
      expect(find.text('Tanggal & Jam Keberangkatan'), findsOneWidget);
      expect(find.text('Durasi Perjalanan'), findsOneWidget);
      expect(find.text('Tingkat Kesulitan'), findsOneWidget);
      expect(find.text('Sisa Kuota'), findsWidgets);
      expect(find.text('Biaya / Orang (Rp)'), findsOneWidget);
      expect(find.text('Nomor WhatsApp Host'), findsOneWidget);
    });

    testWidgets('6. OpenTripCreateSheet Langkah 2 hanya berisi Upload KTP tanpa Verifikasi Wajah', (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      OpenTripItem? createdTrip;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () {
                  showModalBottomSheet<void>(
                    context: ctx,
                    isScrollControlled: true,
                    builder: (_) => OpenTripCreateSheet(
                      onTripCreated: (trip) => createdTrip = trip,
                    ),
                  );
                },
                child: const Text('Buka Form'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buka Form'));
      await tester.pumpAndSettle();

      // Verifikasi pill Langkah 2
      expect(find.text('2. Upload KTP'), findsOneWidget);
      expect(find.text('2. KTP & Wajah'), findsNothing);

      // Isi Data Diri di Langkah 1
      await tester.enterText(find.byType(TextField).at(0), 'Budi Santoso');
      await tester.enterText(find.byType(TextField).at(1), '081234567890');
      await tester.enterText(find.byType(TextField).at(2), '@budisantoso');
      await tester.enterText(
        find.byKey(const Key('field_host_emergency_phone')),
        '081299998888',
      );
      await tester.pump();
      await tester.ensureVisible(find.text('Lanjut ke Upload KTP →'));
      await tester.tap(find.text('Lanjut ke Upload KTP →'));
      await tester.pumpAndSettle();

      // Di Langkah 2: Upload KTP tampil, Verifikasi/Autentikasi Wajah tidak ada
      expect(find.text('UPLOAD KTP PENYELENGGARA'), findsOneWidget);
      expect(find.text('Upload KTP'), findsWidgets);
      expect(find.text('Verifikasi / Autentikasi Wajah'), findsNothing);
      expect(find.text('Buka Kamera'), findsNothing);

      // Upload KTP lalu lanjut ke Detail Trip
      await tester.tap(find.widgetWithText(OutlinedButton, 'Upload KTP'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Lanjut ke Detail Trip →'));
      await tester.pumpAndSettle();

      expect(find.text('DETAIL TRIP'), findsOneWidget);

      // Uji Drop Down Scroll + Search Tujuan Destinasi (ketik langsung di lokasi)
      final destField = find.byKey(const Key('trip_go_destination_search_field'));
      expect(destField, findsOneWidget);
      expect(find.widgetWithText(TextField, 'Lembah Harau & Sarasah Bunta'), findsOneWidget);
      await tester.ensureVisible(destField);
      await tester.pumpAndSettle();
      await tester.tap(destField);
      await tester.pumpAndSettle();

      await tester.enterText(destField, 'Mandeh');
      await tester.pumpAndSettle();
      final mandehOption = find.text('Kawasan Bahari Mandeh');
      expect(mandehOption, findsOneWidget);
      await tester.ensureVisible(mandehOption);
      await tester.pumpAndSettle();

      await tester.tap(mandehOption);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'Kawasan Bahari Mandeh'), findsOneWidget);
      expect(find.text('PERSIAPAN PENYELENGGARA'), findsOneWidget);

      // Uji pencarian Titik Kumpul Google Maps ('Ganti Titik')
      final gantiTitikBtn = find.text('Ganti Titik');
      await tester.ensureVisible(gantiTitikBtn);
      await tester.pumpAndSettle();
      await tester.tap(gantiTitikBtn);
      await tester.pumpAndSettle();

      expect(find.text('Pilih Titik Kumpul Google Maps'), findsOneWidget);
      final mpSearchField = find.byKey(const Key('meeting_point_search_field'));
      expect(mpSearchField, findsOneWidget);

      await tester.enterText(mpSearchField, 'Pasar Ateh');
      await tester.pumpAndSettle();
      expect(find.text('Pelataran Jam Gadang'), findsOneWidget);
      expect(find.text('Gerbang Utama Istano Basa Pagaruyung'), findsNothing);

      await tester.tap(find.text('Pelataran Jam Gadang'));
      await tester.pumpAndSettle();
      expect(find.text('Pelataran Jam Gadang'), findsWidgets);

      // Uji Tarif Peserta memiliki prefix Rp, hint 0, dan format pemisah ribuan titik (.)
      final submitBtn = find.text('Ajukan Verifikasi Admin');
      await tester.ensureVisible(submitBtn);
      await tester.pumpAndSettle();

      // Klik Ajukan saat tarif kosong -> menampilkan error banner inline di dalam form
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();
      expect(
        find.text('Lengkapi Judul Trip Go dan Tarif Peserta terlebih dahulu.'),
        findsOneWidget,
      );
      expect(createdTrip, isNull);

      final priceField = find.byKey(const Key('trip_go_price_field'));
      expect(priceField, findsOneWidget);
      expect(find.text('Rp'), findsOneWidget);
      await tester.ensureVisible(priceField);
      await tester.pumpAndSettle();
      await tester.enterText(priceField, '150000');
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, '150.000'), findsOneWidget);

      // Klik Ajukan setelah lengkap -> berhasil mengirim pengajuan verifikasi
      await tester.ensureVisible(submitBtn);
      await tester.pumpAndSettle();
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();
      expect(createdTrip, isNotNull);
      expect(createdTrip!.singleDestination, 'Kawasan Bahari Mandeh');
      expect(createdTrip!.pricePerPerson, 150000);
    });

    testWidgets('7. Berbagi Trip Go menampilkan Poster Lokasi & Emas Minang seperti Beranda', (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OpenTripDetailSheet(trip: testTrip),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Bagikan Trip Go'));
      await tester.pumpAndSettle();

      expect(find.text('Bagikan Poster Trip Go'), findsOneWidget);
      expect(find.text('Poster Lokasi'), findsOneWidget);
      expect(find.text('Emas Minang'), findsOneWidget);
      expect(find.text('Simpan'), findsOneWidget);
      expect(find.text('Bagikan sebagai Foto'), findsOneWidget);

      // Pindah ke tab Emas Minang dan pastikan statistik Trip Go tampil
      await tester.tap(find.text('Emas Minang'));
      await tester.pumpAndSettle();
      expect(find.text('WISGO TRIP GO'), findsOneWidget);
      expect(find.text('Biaya / Org'), findsOneWidget);
    });

    testWidgets('8. OpenTripCard mode penyelenggara menampilkan tombol Edit Open Trip dan Detail Sheet memberi akses host', (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      ApiConfig.clearAuth();

      final creatorTrip = testTrip.copyWith(isCreatedByCurrentUser: true);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: OpenTripCard(
                trip: creatorTrip,
                isOrganizerView: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Atur Rencana & Persiapan'), findsOneWidget);
      expect(find.text('Edit Open Trip'), findsOneWidget);
      expect(find.text('Chat Peserta'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OpenTripDetailSheet(trip: creatorTrip),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Edit Trip Go'), findsOneWidget);
      expect(find.text('Hapus Trip'), findsOneWidget);
    });

    testWidgets('9. Peserta terdaftar & lunas melihat E-Tiket di Card & Detail serta Kanal Komunikasi langsung buka Chat', (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      ApiConfig.clearAuth();

      final joinedTrip = testTrip.copyWith(isCurrentUserJoined: true);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: OpenTripCard(trip: joinedTrip),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('E-Tiket'), findsOneWidget);
      expect(find.text('Detail'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OpenTripDetailSheet(trip: joinedTrip),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('E-TIKET RESMI TRIP GO'), findsOneWidget);
      expect(find.text('Lihat E-Tiket & QR Code'), findsOneWidget);
      expect(find.text('Terdaftar & Lunas ✓ • Chat'), findsOneWidget);
      expect(find.text('Daftar & Bayar Trip Go'), findsNothing);
      expect(find.text('Ketuk untuk langsung buka Chat →'), findsOneWidget);

      // Klik Kanal Komunikasi -> langsung membuka ruang chat
      final kanalFinder = find.text('Kanal Komunikasi');
      await tester.ensureVisible(kanalFinder);
      await tester.pumpAndSettle();
      await tester.tap(kanalFinder);
      await tester.pumpAndSettle();
      expect(find.byType(TripGroupChatSheet), findsOneWidget);
    });
  });
}
