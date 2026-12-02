import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/features/trip_planner/models/open_trip_model.dart';
import 'package:rancakin_mobile/features/trip_planner/models/travel_experience_model.dart';
import 'package:rancakin_mobile/features/trip_planner/models/weather_model.dart';
import 'package:rancakin_mobile/features/trip_planner/models/ground_condition_model.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/travel_share_card_sheet.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/travel_experience_sheet.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/trip_planner_detail_sheet.dart';

void main() {
  group('Travel Experience & 5 Fitur Utama Tests', () {
    test('1. TravelExperience model stores Jejak WISGO metadata, checkpoints and badges', () {
      final exp = kSampleTravelExperiences.first;
      expect(exp.title, contains('Lembah Harau'));
      expect(exp.destinationName, 'Lembah Harau');
      expect(exp.cityRegency, contains('Lima Puluh Kota'));
      expect(exp.stampNumber, 4);
      expect(exp.levelTitle, 'Panjelajah Nagari');
      expect(exp.checkpoints.length, 4);
      expect(exp.completedCheckpointsCount, 4);
      expect(exp.achievements.isNotEmpty, true);
      expect(exp.promoQrUrl, isNotEmpty);
    });

    test('2. Kategori Perjalanan maps destinations into 5 standard clusters', () {
      expect(
        determineCategoryForDestination('Lembah Harau & Sarasah Bunta'),
        'Alam & Geopark',
      );
      expect(
        determineCategoryForDestination('Kawasan Mandeh Snorkeling & Pulau'),
        'Alam & Geopark',
      );
      expect(
        determineCategoryForDestination('Istano Basa Pagaruyung & Cagar Budaya'),
        'Budaya & Nagari',
      );
      expect(
        determineCategoryForDestination('Desa Wisata Pariangan & Tenun'),
        'Budaya & Nagari',
      );
      expect(
        determineCategoryForDestination('Pasar Kuliner Kapau & Kebun Teh'),
        'Kuliner',
      );
    });

    test('3. Informasi Cuaca returns real-time data and trip warnings for destinations', () {
      final weatherHarau = DestinationWeather.getForDestination('Lembah Harau');
      expect(weatherHarau.currentTemp, greaterThan(0));
      expect(weatherHarau.hourlyForecast.length, 4);
      expect(weatherHarau.tripAlert.practicalAdvice.isNotEmpty, true);

      final weatherMandeh = DestinationWeather.getForDestination('Kawasan Mandeh');
      expect(weatherMandeh.cityName, contains('Pesisir Selatan'));
      expect(weatherMandeh.currentCondition, isNotEmpty);
    });

    test('4. GroundCondition minimum character threshold is 30 characters', () {
      expect(kMinGroundReportChars, 30);
      const shortText = 'Air terjun bagus.';
      expect(shortText.length < kMinGroundReportChars, true);

      final sample = kSampleGroundReports.first;
      expect(sample.freeformContent.length >= kMinGroundReportChars, true);
      expect(sample.tags.isNotEmpty, true);
    });

    testWidgets('5. TravelShareCardSheet renders Jejak WISGO sticker and full card modes', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final exp = kSampleTravelExperiences.first;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TravelShareCardSheet(experience: exp),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Jejak WISGO'), findsWidgets);
      expect(find.text('Stiker & Kartu'), findsOneWidget);
      expect(find.text('Jejak Petualanganku'), findsOneWidget);
      expect(find.text('Stiker Transparan (PNG)'), findsOneWidget);
      expect(find.text('Kartu Penuh'), findsOneWidget);
      expect(find.text('Ganti Foto Sendiri'), findsOneWidget);
      expect(find.text('Nama Lokasi'), findsOneWidget);
      expect(find.text('Jelajahi tanpa sinyal di WISGO'), findsOneWidget);
      expect(find.text('IG Story'), findsOneWidget);
      expect(find.text('TikTok'), findsOneWidget);
      expect(find.text('WhatsApp Status'), findsOneWidget);
      expect(find.byType(CustomPaint), findsWidgets);

      // Pindah ke mode Stiker Transparan (PNG)
      await tester.tap(find.text('Stiker Transparan (PNG)'));
      await tester.pumpAndSettle();
      expect(find.text('DESTINASI'), findsOneWidget);
      expect(find.text('JEJAK SUMBAR'), findsOneWidget);
      expect(find.text('GELAR'), findsOneWidget);
      expect(find.text('WISGO'), findsOneWidget);
      expect(find.text('Dijelajahi bersama WISGO'), findsOneWidget);
    });

    testWidgets('6. TravelExperienceDetailSheet renders checkpoint timeline and Jejak WISGO info', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final exp = kSampleTravelExperiences.first;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TravelExperienceDetailSheet(experience: exp),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Jejak WISGO'), findsOneWidget);
      expect(find.text('Check Point Kunjungan'), findsOneWidget);
      expect(find.text('Gerbang Nagari & Pos Registrasi Pokdarwis Harau'), findsOneWidget);
      expect(find.text('Buka Stiker & Kartu Jejak WISGO'), findsOneWidget);
    });

    testWidgets('7. TripPlannerDetailSheet renders manual rundown and add rundown button for Host', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        ApiConfig.clearAuth();
      });

      ApiConfig.setAuthSession(
        token: 'jwt-host-test',
        user: const UserProfile(
          id: 'host-001',
          phoneNumber: '081234567890',
          fullName: 'Host Harau',
        ),
      );

      final base = kMockOpenTrips.first;
      final trip = OpenTripItem(
        id: base.id,
        hostUserId: 'host-001',
        title: base.title,
        singleDestination: base.singleDestination,
        coverUrl: base.coverUrl,
        departureDate: base.departureDate,
        returnDate: base.returnDate,
        departureTime: base.departureTime,
        duration: base.duration,
        meetingPointName: base.meetingPointName,
        meetingPointAddress: base.meetingPointAddress,
        meetingPointLat: base.meetingPointLat,
        meetingPointLng: base.meetingPointLng,
        googleMapsUrl: base.googleMapsUrl,
        pricePerPerson: base.pricePerPerson,
        quotaMax: base.quotaMax,
        quotaFilled: base.quotaFilled,
        organizer: base.organizer,
        offlineRules: base.offlineRules,
        itinerary: List<TripItineraryStep>.from(base.itinerary),
        readinessChecklist: base.readinessChecklist,
        jobdeskList: base.jobdeskList,
        packingList: base.packingList,
        messages: base.messages,
        whatsappGroupLink: base.whatsappGroupLink,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TripPlannerDetailSheet(trip: trip, isOrganizerMode: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('RUNDOWN PERJALANAN'), findsOneWidget);
      expect(find.text('Tambah Jam & Kegiatan Rundown'), findsOneWidget);
      expect(find.text(trip.itinerary.first.activity), findsOneWidget);
      expect(find.textContaining('(MANUAL)'), findsNothing);
    });

    test('8. TripReadinessItem.fromBackendJson and toBackendJson handle fields, fallbacks, and contract payload', () {
      expect(
        kReadinessCategories,
        equals(const ['Transportasi', 'Perizinan', 'Akomodasi', 'Logistik', 'Keamanan']),
      );

      final parsed = TripReadinessItem.fromBackendJson({
        'id': 'rdy-101',
        'title': 'Booking Hiace 14 Seat',
        'description': 'DP lunas ke PO Padang',
        'category': 'Transportasi',
        'is_done': true,
      });
      expect(parsed.id, 'rdy-101');
      expect(parsed.title, 'Booking Hiace 14 Seat');
      expect(parsed.description, 'DP lunas ke PO Padang');
      expect(parsed.category, 'Transportasi');
      expect(parsed.isDone, isTrue);

      final fallbackItem = TripReadinessItem.fromBackendJson({
        'id': 'rdy-102',
        'title': 'Air Mineral & P3K',
        'description': '',
        'category': '',
        'is_done': 'yes',
      });
      expect(fallbackItem.category, 'Logistik');
      expect(fallbackItem.isDone, isFalse);

      final nullDoneItem = TripReadinessItem.fromBackendJson({
        'id': 'rdy-103',
        'title': 'Cek Cuaca',
        'category': 'KategoriAsing',
        'is_done': null,
      });
      expect(nullDoneItem.category, 'Logistik');
      expect(nullDoneItem.isDone, isFalse);

      final stringBoolItem = TripReadinessItem.fromBackendJson({
        'id': 'rdy-104',
        'title': 'Briefing Keselamatan',
        'category': 'Keamanan',
        'is_done': 'true',
      });
      expect(stringBoolItem.isDone, isFalse);

      final jsonPayload = parsed.toBackendJson(sortOrder: 0);
      expect(
        jsonPayload,
        equals({
          'id': 'rdy-101',
          'title': 'Booking Hiace 14 Seat',
          'description': 'DP lunas ke PO Padang',
          'category': 'Transportasi',
          'is_done': true,
          'sort_order': 0,
        }),
      );

      final liveTrip = OpenTripItem.fromBackendJson({
        'id': 'st-live-99',
        'user_id': 'usr-host-99',
        'title': 'Trip Live Harau',
        'destination_route': 'Lembah Harau',
        'available_seats': 4,
        'cost_per_person': 90000,
      });
      expect(liveTrip.readinessChecklist, isEmpty);
      expect(liveTrip.packingList, isEmpty);
    });

    test('9. MasterCategoryOption, TripPackingItem, PackingConfirmationProof, and ParticipantPackingSummary JSON', () {
      final cat = MasterCategoryOption.fromJson({
        'id': 'cat_pck_pakaian',
        'slug': 'pakaian-alas-kaki',
        'name': 'Pakaian & Alas Kaki',
        'module_type': 'trip_packing',
        'sort_order': 1,
      });
      expect(cat.id, 'cat_pck_pakaian');
      expect(cat.name, 'Pakaian & Alas Kaki');

      final pack = TripPackingItem.fromBackendJson({
        'id': 'pck-1',
        'item_name': 'Sepatu Trekking',
        'category_id': 'cat_pck_pakaian',
        'category': 'Pakaian & Alas Kaki',
        'notes': 'Antiselip',
        'is_required': true,
      }, isPacked: true);
      expect(pack.isRequired, isTrue);
      expect(pack.isPacked, isTrue);
      expect(pack.toBackendJson(sortOrder: 0)['is_required'], isTrue);

      final proof = PackingConfirmationProof.fromJson({
        'trip_id': 'st-001',
        'user_id': 'u-1',
        'full_name': 'Budi',
        'status': 'confirmed',
        'disclaimer_text': 'Siap',
        'confirmed_at': '2026-11-25T15:00:00Z',
      });
      expect(proof.status, 'CONFIRMED');

      final summary = ParticipantPackingSummary.fromJson({
        'user_id': 'u-1',
        'full_name': 'Budi',
        'checked_required': 2,
        'total_required': 2,
        'status': 'CONFIRMED',
      });
      expect(summary.checkedRequired, 2);
      expect(summary.status, 'CONFIRMED');
    });

    testWidgets('10. Tab Kesiapan Trip enforces Host-Only CRUD vs Peserta Read-Only', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        ApiConfig.clearAuth();
      });

      OpenTripItem buildTrip() {
        final base = kMockOpenTrips.first;
        return OpenTripItem(
          id: 'TRIP-RDY-TEST',
          hostUserId: 'host-001',
          title: base.title,
          singleDestination: base.singleDestination,
          coverUrl: base.coverUrl,
          departureDate: base.departureDate,
          returnDate: base.returnDate,
          departureTime: base.departureTime,
          duration: base.duration,
          meetingPointName: base.meetingPointName,
          meetingPointAddress: base.meetingPointAddress,
          meetingPointLat: base.meetingPointLat,
          meetingPointLng: base.meetingPointLng,
          googleMapsUrl: base.googleMapsUrl,
          pricePerPerson: base.pricePerPerson,
          quotaMax: base.quotaMax,
          quotaFilled: base.quotaFilled,
          organizer: base.organizer,
          offlineRules: base.offlineRules,
          itinerary: List<TripItineraryStep>.from(base.itinerary),
          readinessChecklist: [
            TripReadinessItem(
              id: 'r1',
              title: 'Armada Hiace Siap',
              description: 'Vendor nagari',
              category: 'Transportasi',
              isDone: false,
            ),
          ],
          jobdeskList: base.jobdeskList,
          packingList: <TripPackingItem>[],
          messages: base.messages,
          whatsappGroupLink: base.whatsappGroupLink,
        );
      }

      // A. Mode Host: tab bernama "Kesiapan Trip", tombol tambah & checkbox tampil
      ApiConfig.setAuthSession(
        token: 'jwt-host',
        user: const UserProfile(id: 'host-001', phoneNumber: '0812', fullName: 'Host'),
      );
      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: TripPlannerDetailSheet(trip: buildTrip()))),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Kesiapan Trip'), findsOneWidget);
      expect(find.textContaining('Checklist Trip'), findsNothing);
      await tester.tap(find.textContaining('Kesiapan Trip'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('btn_host_add_readiness')), findsOneWidget);
      expect(find.byType(CheckboxListTile), findsOneWidget);
      expect(find.text('Ubah'), findsOneWidget);
      expect(find.text('Hapus'), findsOneWidget);
      expect(find.text('0% Siap'), findsOneWidget);

      // Toggle checkbox -> 100% Siap
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      expect(find.text('100% Siap'), findsOneWidget);

      // Tambah item baru via dialog Host (judul + deskripsi + kategori)
      await tester.tap(find.byKey(const Key('btn_host_add_readiness')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('field_readiness_title')),
        'Izin Masuk Pokdarwis Harau',
      );
      await tester.enterText(
        find.byKey(const Key('field_readiness_description')),
        'Surat izin rombongan resmi nagari',
      );
      await tester.tap(find.byKey(const Key('dropdown_readiness_category')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Perizinan').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn_save_readiness_item')));
      await tester.pumpAndSettle();

      expect(find.text('Izin Masuk Pokdarwis Harau'), findsOneWidget);
      expect(find.textContaining('Perizinan • Surat izin rombongan resmi nagari'), findsOneWidget);
      expect(find.text('50% Siap'), findsOneWidget);

      // B. Mode Peserta (Non-Host): read-only, tidak ada tombol tambah & checkbox
      ApiConfig.setAuthSession(
        token: 'jwt-peserta',
        user: const UserProfile(id: 'peserta-001', phoneNumber: '0813', fullName: 'Budi'),
      );
      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: TripPlannerDetailSheet(trip: buildTrip(), isJoined: true))),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('Kesiapan Trip'));
      await tester.pumpAndSettle();

      expect(find.text('Kesiapan Kebutuhan Perjalanan'), findsOneWidget);
      expect(find.byKey(const Key('btn_host_add_readiness')), findsNothing);
      expect(find.byType(Checkbox), findsNothing);
      expect(find.byType(CheckboxListTile), findsNothing);
      expect(find.text('Ubah'), findsNothing);
      expect(find.text('Hapus'), findsNothing);
      expect(find.byKey(const Key('banner_readiness_readonly')), findsOneWidget);

      // C. Mode Tamu / Guest (belum login): juga murni read-only
      ApiConfig.clearAuth();
      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: TripPlannerDetailSheet(trip: buildTrip()))),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('Kesiapan Trip'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('btn_host_add_readiness')), findsNothing);
      expect(find.byType(Checkbox), findsNothing);
      expect(find.byType(CheckboxListTile), findsNothing);
      expect(find.byKey(const Key('banner_readiness_readonly')), findsOneWidget);
    });

    testWidgets('11. Tab Barang Bawaan enforces Host CRUD+Recap, Peserta Checklist+Confirm Proof, Guest Read-Only', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        ApiConfig.clearAuth();
      });

      OpenTripItem buildTrip() {
        final base = kMockOpenTrips.first;
        return OpenTripItem(
          id: 'TRIP-PCK-TEST',
          hostUserId: 'host-001',
          title: base.title,
          singleDestination: base.singleDestination,
          coverUrl: base.coverUrl,
          departureDate: base.departureDate,
          returnDate: base.returnDate,
          departureTime: base.departureTime,
          duration: base.duration,
          meetingPointName: base.meetingPointName,
          meetingPointAddress: base.meetingPointAddress,
          meetingPointLat: base.meetingPointLat,
          meetingPointLng: base.meetingPointLng,
          googleMapsUrl: base.googleMapsUrl,
          pricePerPerson: base.pricePerPerson,
          quotaMax: base.quotaMax,
          quotaFilled: base.quotaFilled,
          organizer: base.organizer,
          offlineRules: base.offlineRules,
          itinerary: List<TripItineraryStep>.from(base.itinerary),
          readinessChecklist: <TripReadinessItem>[],
          jobdeskList: base.jobdeskList,
          packingList: [
            TripPackingItem(
              id: 'p1',
              category: 'Pakaian & Alas Kaki',
              itemName: 'Sepatu Trekking',
              notes: 'Antiselip',
              isRequired: true,
              isPacked: false,
            ),
          ],
          messages: base.messages,
          whatsappGroupLink: base.whatsappGroupLink,
        );
      }

      final packingTab = find.descendant(
        of: find.byType(TabBar),
        matching: find.textContaining('Barang Bawaan'),
      );

      // A. Host view: tombol tambah + panel rekap peserta
      ApiConfig.setAuthSession(
        token: 'jwt-host',
        user: const UserProfile(id: 'host-001', phoneNumber: '0812', fullName: 'Host'),
      );
      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: TripPlannerDetailSheet(trip: buildTrip()))),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(packingTab);
      await tester.pumpAndSettle();
      await tester.tap(packingTab);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('btn_host_add_packing')), findsOneWidget);
      expect(find.byKey(const Key('section_host_packing_recap')), findsOneWidget);

      // B. Peserta Terdaftar: centang Wajib -> tombol Konfirmasi aktif -> tekan -> banner bukti tampil
      ApiConfig.setAuthSession(
        token: 'jwt-peserta',
        user: const UserProfile(id: 'peserta-001', phoneNumber: '0813', fullName: 'Budi'),
      );
      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: TripPlannerDetailSheet(trip: buildTrip(), isJoined: true))),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(packingTab);
      await tester.pumpAndSettle();
      await tester.tap(packingTab);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('btn_host_add_packing')), findsNothing);
      final confirmBtnBefore = tester.widget<ElevatedButton>(
        find.byKey(const Key('btn_participant_confirm_packing')),
      );
      expect(confirmBtnBefore.onPressed, isNull);

      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();

      final confirmBtnAfter = tester.widget<ElevatedButton>(
        find.byKey(const Key('btn_participant_confirm_packing')),
      );
      expect(confirmBtnAfter.onPressed, isNotNull);

      await tester.tap(find.byKey(const Key('btn_participant_confirm_packing')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('banner_packing_confirmed_proof')), findsOneWidget);

      // C. Pengunjung (belum gabung): read-only, tanpa checkbox & tanpa tombol konfirmasi
      ApiConfig.clearAuth();
      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: TripPlannerDetailSheet(trip: buildTrip(), isJoined: false))),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(packingTab);
      await tester.pumpAndSettle();
      await tester.tap(packingTab);
      await tester.pumpAndSettle();

      expect(find.byType(CheckboxListTile), findsNothing);
      expect(find.byKey(const Key('btn_participant_confirm_packing')), findsNothing);
      expect(find.byKey(const Key('banner_packing_guest_readonly')), findsOneWidget);
    });

    testWidgets('12. Tab Kesiapan Trip supports category filter chips and Host reorder up/down', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        ApiConfig.clearAuth();
      });

      ApiConfig.setAuthSession(
        token: 'jwt-host',
        user: const UserProfile(id: 'host-001', phoneNumber: '0812', fullName: 'Host'),
      );

      final base = kMockOpenTrips.first;
      final trip = OpenTripItem(
        id: 'TRIP-RDY-POLISH',
        hostUserId: 'host-001',
        title: base.title,
        singleDestination: base.singleDestination,
        coverUrl: base.coverUrl,
        departureDate: base.departureDate,
        returnDate: base.returnDate,
        departureTime: base.departureTime,
        duration: base.duration,
        meetingPointName: base.meetingPointName,
        meetingPointAddress: base.meetingPointAddress,
        meetingPointLat: base.meetingPointLat,
        meetingPointLng: base.meetingPointLng,
        googleMapsUrl: base.googleMapsUrl,
        pricePerPerson: base.pricePerPerson,
        quotaMax: base.quotaMax,
        quotaFilled: base.quotaFilled,
        organizer: base.organizer,
        offlineRules: base.offlineRules,
        itinerary: List<TripItineraryStep>.from(base.itinerary),
        readinessChecklist: [
          TripReadinessItem(
            id: 'r1',
            title: 'Armada Hiace',
            description: 'Vendor',
            category: 'Transportasi',
            isDone: false,
          ),
          TripReadinessItem(
            id: 'r2',
            title: 'Cek Cuaca BMKG',
            description: 'Radar Sumbar',
            category: 'Keamanan',
            isDone: false,
          ),
        ],
        jobdeskList: base.jobdeskList,
        packingList: <TripPackingItem>[],
        messages: base.messages,
        whatsappGroupLink: base.whatsappGroupLink,
      );

      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: TripPlannerDetailSheet(trip: trip))),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('Kesiapan Trip'));
      await tester.pumpAndSettle();

      // Reorder: tekan tombol turun pada item indeks 0 -> urutan bertukar
      expect(trip.readinessChecklist.first.id, 'r1');
      await tester.tap(find.byKey(const Key('btn_readiness_down_0')));
      await tester.pumpAndSettle();
      expect(trip.readinessChecklist.first.id, 'r2');

      // Filter chip kategori: pilih 'Transportasi' -> hanya 'Armada Hiace' tampil
      await tester.tap(find.byKey(const Key('chip_readiness_filter_Transportasi')));
      await tester.pumpAndSettle();
      expect(find.text('Armada Hiace'), findsOneWidget);
      expect(find.text('Cek Cuaca BMKG'), findsNothing);
    });

    testWidgets('13. Tab Kesiapan Trip supports rapid double-tap, delete confirmation dialog, and RefreshIndicator', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        ApiConfig.clearAuth();
      });

      ApiConfig.setAuthSession(
        token: 'jwt-host',
        user: const UserProfile(id: 'host-001', phoneNumber: '0812', fullName: 'Host'),
      );

      final base = kMockOpenTrips.first;
      final trip = OpenTripItem(
        id: 'TRIP-RDY-HARDEN',
        hostUserId: 'host-001',
        title: base.title,
        singleDestination: base.singleDestination,
        coverUrl: base.coverUrl,
        departureDate: base.departureDate,
        returnDate: base.returnDate,
        departureTime: base.departureTime,
        duration: base.duration,
        meetingPointName: base.meetingPointName,
        meetingPointAddress: base.meetingPointAddress,
        meetingPointLat: base.meetingPointLat,
        meetingPointLng: base.meetingPointLng,
        googleMapsUrl: base.googleMapsUrl,
        pricePerPerson: base.pricePerPerson,
        quotaMax: base.quotaMax,
        quotaFilled: base.quotaFilled,
        organizer: base.organizer,
        offlineRules: base.offlineRules,
        itinerary: List<TripItineraryStep>.from(base.itinerary),
        readinessChecklist: [
          TripReadinessItem(
            id: 'r1',
            title: 'Armada Hiace',
            description: 'Vendor',
            category: 'Transportasi',
            isDone: false,
          ),
          TripReadinessItem(
            id: 'r2',
            title: 'Cek Cuaca BMKG',
            description: 'Radar Sumbar',
            category: 'Keamanan',
            isDone: false,
          ),
        ],
        jobdeskList: base.jobdeskList,
        packingList: <TripPackingItem>[],
        messages: base.messages,
        whatsappGroupLink: base.whatsappGroupLink,
      );

      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: TripPlannerDetailSheet(trip: trip))),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('Kesiapan Trip'));
      await tester.pumpAndSettle();

      // RefreshIndicator tersedia
      expect(find.byType(RefreshIndicator), findsOneWidget);

      // Rapid double-tap dua checkbox berbeda tanpa jeda -> keduanya tetap true
      final checkboxes = find.byType(CheckboxListTile);
      await tester.tap(checkboxes.at(0));
      await tester.tap(checkboxes.at(1));
      await tester.pumpAndSettle();
      expect(trip.readinessChecklist[0].isDone, isTrue);
      expect(trip.readinessChecklist[1].isDone, isTrue);

      // Klik Hapus -> dialog konfirmasi muncul -> Batal mempertahankan item
      await tester.tap(find.byKey(const Key('btn_readiness_delete_0')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dialog_confirm_delete_readiness')), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_cancel_delete_readiness')));
      await tester.pumpAndSettle();
      expect(trip.readinessChecklist.length, 2);

      // Klik Hapus lagi -> Konfirmasi Hapus -> item terhapus
      await tester.tap(find.byKey(const Key('btn_readiness_delete_0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn_confirm_delete_readiness')));
      await tester.pumpAndSettle();
      expect(trip.readinessChecklist.length, 1);
    });
  });
}
