import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_client.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/features/gamification/services/gamification_service.dart';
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

    testWidgets('8. TripPlannerDetailSheet puts Barang Bawaan in middle and Persiapan last (info-only for participant)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final trip = kMockOpenTrips.first;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TripPlannerDetailSheet(
              trip: trip,
              isOrganizerMode: false,
              isJoinedParticipant: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verifikasi urutan tab: Jadwal (0), Barang Bawaan (1/tengah), Persiapan (2/terakhir)
      final tabTexts = tester
          .widgetList<Tab>(find.byType(Tab))
          .map((t) => t.text ?? '')
          .toList();
      expect(tabTexts.length, 3);
      expect(tabTexts[0].startsWith('Jadwal'), isTrue);
      expect(tabTexts[1].startsWith('Barang Bawaan'), isTrue);
      expect(tabTexts[2].startsWith('Persiapan'), isTrue);

      // Buka tab terakhir (Persiapan) sebagai peserta -> hanya tampilan informasi, tanpa Checkbox
      await tester.tap(find.text(tabTexts[2]));
      await tester.pumpAndSettle();

      expect(find.text('PERSIAPAN PENYELENGGARA'), findsOneWidget);
      expect(
        find.text('Bagian persiapan disusun oleh penyelenggara sebagai tampilan informasi untuk peserta Trip Go.'),
        findsOneWidget,
      );
      expect(find.text('Tambah Item'), findsNothing);
      expect(find.byType(CheckboxListTile), findsNothing);
    });

    test('8. GamificationService.syncTripsFromBackend loads live /gamification/trips and resolves cover URL', () async {
      final service = GamificationService.instance;
      addTearDown(() {
        service.tripsFetcherOverride = null;
        ApiConfig.clearAuth();
      });

      ApiConfig.setAuthSession(
        token: 'hdr.eyJzdWIiOiJ1c3ItdHJpcHMtMSJ9.valid_hmac_signature_more_than_32_chars_long',
        user: const UserProfile(
          id: 'usr-trips-1',
          phoneNumber: '6281200001111',
          fullName: 'Uda Wisata',
          role: 'tourist',
        ),
      );

      service.tripsFetcherOverride = ({String? userId}) async {
        expect(userId, 'usr-trips-1');
        return ApiResponse<dynamic>.success(
          message: 'OK',
          data: {
            'user_id': 'usr-trips-1',
            'summary': {
              'visited_count': 1,
              'total_destinations': 29,
              'level': 2,
              'level_title': 'Explorer',
              'total_xp': 350,
            },
            'trips': [
              {
                'id': 'sv-001',
                'destination_id': 'dest-001',
                'destination_name': 'Lembah Harau',
                'city_regency': 'Kab. Lima Puluh Kota',
                'category': 'Alam & Geopark',
                'visited_at': '2026-12-16T08:00:00Z',
                'cover_image': '/api/v1/uploads/destinations/harau.jpg',
                'source': 'GPS_CHECKIN',
                'story_notes': 'Check-in GPS terverifikasi di Lembah Harau.',
                'badge_title': 'Lencana Geopark Lembah Harau',
              },
            ],
          },
        );
      };

      await service.syncTripsFromBackend();

      expect(service.userTrips.length, 1);
      expect(service.userTrips.first.destinationId, 'dest-001');
      expect(
        service.userTrips.first.coverPhotoUrl,
        endsWith('/api/v1/uploads/destinations/harau.jpg'),
      );
      expect(service.tripsSummary.visitedCount, 1);
      expect(service.tripsSummary.totalDestinations, 29);
      expect(service.tripsSummary.totalXp, 350);
      expect(service.tripsSummary.levelTitle, 'Explorer');

      // Saat logout / Mode Tamu -> daftar Jejak WISGO otomatis kosong
      ApiConfig.clearAuth();
      await service.syncTripsFromBackend();
      expect(service.userTrips, isEmpty);
      expect(service.tripsSummary.visitedCount, 0);
    });
  });
}
