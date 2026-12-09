import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_client.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/core/services/api_service.dart';
import 'package:rancakin_mobile/core/widgets/auth_guard_dialog.dart';
import 'package:rancakin_mobile/core/widgets/wisgo_destination_image.dart';
import 'package:rancakin_mobile/features/auth/services/auth_session.dart';
import 'package:rancakin_mobile/features/fair_price/data/models/fair_price_tariff_model.dart';
import 'package:rancakin_mobile/features/trip_planner/models/open_trip_model.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/open_trip_card.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/open_trip_create_sheet.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/open_trip_organizer_hub_sheet.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/open_trip_payment_sheet.dart';
import 'package:rancakin_mobile/features/trip_planner/services/trip_eticket_store.dart';
import 'package:rancakin_mobile/features/trip_planner/utils/organizer_media_helper.dart';

final Uint8List _kValidTestKtpPng = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiClient.testHttpClient = null;
    ApiConfig.clearAuth();
    organizerPhotoPickerOverride = ({String defaultFileName = 'foto_ktp.jpg'}) async =>
        PickedPhotoResult(
          name: defaultFileName,
          bytes: _kValidTestKtpPng,
          sizeBytes: _kValidTestKtpPng.length,
        );
  });

  tearDown(() {
    ApiClient.testHttpClient = null;
    ApiConfig.clearAuth();
    organizerPhotoPickerOverride = null;
  });

  Future<void> fillWizardAndSubmit(WidgetTester tester) async {
    // Step 1: Data Diri
    final step1Fields = find.byType(TextField);
    await tester.enterText(step1Fields.at(0), 'Rahmat Hidayat');
    await tester.enterText(step1Fields.at(1), '08127578953');
    await tester.enterText(step1Fields.at(2), '@rahmathidayat');
    await tester.enterText(
      find.byKey(const Key('field_host_emergency_phone')),
      '081299998888',
    );
    await tester.pump();
    await tester.ensureVisible(find.text('Lanjut ke Upload KTP →'));
    await tester.tap(find.text('Lanjut ke Upload KTP →'));
    await tester.pumpAndSettle();

    // Step 2: Upload KTP (stub returns dummy result)
    await tester.tap(find.widgetWithText(OutlinedButton, 'Upload KTP'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lanjut ke Detail Trip →'));
    await tester.pumpAndSettle();

    // Step 3: Detail Trip
    // Indeks TextField di origin/dev: 0=Pengalaman, 1=Cari Destinasi, 2=Judul, 3=Tarif, 4=Kuota
    final step3Fields = find.byType(TextField);
    await tester.enterText(step3Fields.at(0), '5 tahun pemandu bersertifikat');
    await tester.enterText(step3Fields.at(3), '125000');
    await tester.enterText(step3Fields.at(4), '8');
    await tester.pump();

    final submitBtn = find.text('Ajukan Verifikasi Admin');
    await tester.ensureVisible(submitBtn);
    await tester.pumpAndSettle();
    await tester.tap(submitBtn);
    await tester.pumpAndSettle();
  }

  group('Stage 2 — Organizer Create & AuthGuard on FE UI', () {
    testWidgets(
      'Guest tapping Buat Open Trip in OpenTripOrganizerHubSheet shows AuthGuardDialog',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: OpenTripOrganizerHubSheet(
                allTrips: const <OpenTripItem>[],
                isOfflineMode: false,
                onTripCreated: (_) {},
                onTripsChanged: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Guest tidak boleh melihat status menyesatkan "Belum Mengajukan" atau "(0)"
        expect(find.text('MODE TAMU'), findsOneWidget);
        expect(find.text('Kelola atau Buat Open Trip'), findsOneWidget);
        expect(find.text('Belum Mengajukan'), findsNothing);
        expect(find.textContaining('Daftar Open Trip yang Anda Kelola'), findsNothing);

        await tester.tap(find.text('Masuk untuk Kelola / Buat Open Trip'));
        await tester.pumpAndSettle();

        expect(find.byType(AuthGuardDialog), findsOneWidget);
        expect(find.byType(OpenTripCreateSheet), findsNothing);
      },
    );

    testWidgets(
      'Authenticated create calls POST /community/shared-trips and maps srv-trip-99 on 201',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 1200));
        ApiConfig.setAuthSession(
          token: 'jwt-stage2-host',
          user: const UserProfile(
            id: 'usr-host-88',
            phoneNumber: '628127578953',
            fullName: 'Rahmat Hidayat',
            role: 'tourist',
          ),
        );

        Map<String, dynamic>? capturedBody;
        int kycUploadCount = 0;
        ApiClient.testHttpClient = MockClient((request) async {
          if (request.method == 'POST' &&
              request.url.path == '/api/v1/community/open-trip/kyc/upload') {
            kycUploadCount++;
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'OK',
                'data': {'url': '/uploads/kyc/ktp_host.jpg', 'doc_type': 'ktp'},
              }),
              201,
            );
          }
          if (request.method == 'POST' &&
              request.url.path == '/api/v1/community/shared-trips') {
            capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'Open Trip berhasil dibuat',
                'data': {
                  'trip': {
                    'id': 'srv-trip-99',
                    'user_id': 'usr-host-88',
                    'title': 'Eksplorasi Lembah Harau & Sarasah Bunta',
                    'destination_route': 'Lembah Harau & Sarasah Bunta',
                    'category': 'Alam & Geopark',
                    'available_seats': 8,
                    'cost_per_person': 125000,
                    'contact_wa': '08127578953',
                  },
                },
              }),
              201,
            );
          }
          return http.Response('{}', 404);
        });

        OpenTripItem? createdTrip;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      showModalBottomSheet<void>(
                        context: ctx,
                        isScrollControlled: true,
                        builder: (_) => OpenTripCreateSheet(
                          isOfflineMode: false,
                          onTripCreated: (t) => createdTrip = t,
                        ),
                      );
                    },
                    child: const Text('Buka Create'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Buka Create'));
        await tester.pumpAndSettle();

        await fillWizardAndSubmit(tester);

        expect(kycUploadCount, 1);
        expect(capturedBody, isNotNull);
        expect(capturedBody!['ktp_photo_url'], '/uploads/kyc/ktp_host.jpg');
        expect(capturedBody!['destination_route'], 'Lembah Harau & Sarasah Bunta');
        expect(createdTrip, isNotNull);
        expect(createdTrip!.id, 'srv-trip-99');
        expect(createdTrip!.isLive, isTrue);
        expect(createdTrip!.isCreatedByCurrentUser, isTrue);
        expect(find.byType(OpenTripCreateSheet), findsNothing);
      },
    );

    testWidgets(
      'Create returns 4xx error keeps sheet open and displays server SnackBar message',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 1200));
        ApiConfig.setAuthSession(
          token: 'jwt-stage2-host',
          user: const UserProfile(
            id: 'usr-host-88',
            phoneNumber: '628127578953',
            fullName: 'Rahmat Hidayat',
            role: 'tourist',
          ),
        );

        ApiClient.testHttpClient = MockClient((request) async {
          if (request.method == 'POST' &&
              request.url.path == '/api/v1/community/open-trip/kyc/upload') {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'OK',
                'data': {'url': '/uploads/kyc/ktp_host.jpg', 'doc_type': 'ktp'},
              }),
              201,
            );
          }
          if (request.method == 'POST' &&
              request.url.path == '/api/v1/community/shared-trips') {
            return http.Response(
              jsonEncode({
                'status': 'error',
                'message': 'Kuota maksimal melebihi kapasitas aman destinasi',
              }),
              400,
            );
          }
          return http.Response('{}', 404);
        });

        OpenTripItem? createdTrip;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      showModalBottomSheet<void>(
                        context: ctx,
                        isScrollControlled: true,
                        builder: (_) => OpenTripCreateSheet(
                          isOfflineMode: false,
                          onTripCreated: (t) => createdTrip = t,
                        ),
                      );
                    },
                    child: const Text('Buka Create'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Buka Create'));
        await tester.pumpAndSettle();

        await fillWizardAndSubmit(tester);

        expect(createdTrip, isNull);
        expect(find.byType(OpenTripCreateSheet), findsOneWidget);
        expect(
          find.text('Kuota maksimal melebihi kapasitas aman destinasi'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Create persists Step-3 rundown steps to PUT /community/shared-trips/:id/rundown (Important #3)',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        ApiConfig.setAuthSession(
          token: 'jwt-stage2-host',
          user: const UserProfile(
            id: 'usr-host-88',
            phoneNumber: '628127578953',
            fullName: 'Rahmat Hidayat',
            role: 'tourist',
          ),
        );

        Map<String, dynamic>? capturedCreateBody;
        Map<String, dynamic>? capturedRundownBody;
        Map<String, dynamic>? capturedReadinessBody;
        ApiClient.testHttpClient = MockClient((request) async {
          if (request.method == 'POST' &&
              request.url.path == '/api/v1/community/open-trip/kyc/upload') {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'OK',
                'data': {'url': '/uploads/kyc/ktp_host.jpg', 'doc_type': 'ktp'},
              }),
              201,
            );
          }
          if (request.method == 'POST' &&
              request.url.path == '/api/v1/community/shared-trips') {
            capturedCreateBody = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'Open Trip berhasil dibuat',
                'data': {
                  'trip': {
                    'id': 'srv-trip-99',
                    'user_id': 'usr-host-88',
                    'title': 'Eksplorasi Lembah Harau & Sarasah Bunta',
                    'destination_route': 'Lembah Harau & Sarasah Bunta',
                    'category': 'Alam & Geopark',
                    'available_seats': 8,
                    'cost_per_person': 125000,
                    'contact_wa': '08127578953',
                    'verification_status': 'PENDING_ADMIN',
                  },
                },
              }),
              201,
            );
          }
          if (request.method == 'PUT' &&
              request.url.path == '/api/v1/community/shared-trips/srv-trip-99/rundown') {
            capturedRundownBody = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'status': 'success',
                'data': {'rundown': capturedRundownBody!['rundown']},
              }),
              200,
            );
          }
          if (request.method == 'PUT' &&
              request.url.path == '/api/v1/community/shared-trips/srv-trip-99/readiness') {
            capturedReadinessBody = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'status': 'success',
                'data': {'items': capturedReadinessBody!['items']},
              }),
              200,
            );
          }
          return http.Response('{}', 404);
        });

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      showModalBottomSheet<void>(
                        context: ctx,
                        isScrollControlled: true,
                        builder: (_) => OpenTripCreateSheet(
                          isOfflineMode: false,
                          onTripCreated: (_) {},
                        ),
                      );
                    },
                    child: const Text('Buka Create'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Buka Create'));
        await tester.pumpAndSettle();

        await fillWizardAndSubmit(tester);

        expect(capturedCreateBody, isNotNull);
        expect(capturedCreateBody!['meeting_point_name'], isNotEmpty);
        expect(capturedCreateBody!['difficulty_level'], 'Medium');
        expect(capturedCreateBody!['includes'], isA<List<dynamic>>());
        expect(capturedCreateBody!['offline_rules'], isA<List<dynamic>>());
        expect(capturedCreateBody!['host_name'], 'Rahmat Hidayat');
        expect(capturedCreateBody!['host_social_media'], '@rahmathidayat');

        expect(capturedRundownBody, isNotNull);
        final list = capturedRundownBody!['rundown'] as List<dynamic>;
        expect(list.length, greaterThanOrEqualTo(4));
        expect(
          (list.first as Map<String, dynamic>)['activity'],
          contains('Kumpul di Meeting Point'),
        );

        expect(capturedReadinessBody, isNotNull);
        final readinessList = capturedReadinessBody!['items'] as List<dynamic>;
        expect(readinessList.length, greaterThanOrEqualTo(1));
      },
    );

    test(
      'OpenTripItem.fromBackendJson parses extended create fields and defaults legacy status to approved',
      () {
        final pendingItem = OpenTripItem.fromBackendJson({
          'id': 'st-ext-1',
          'user_id': 'usr-host-1',
          'title': 'Eksplorasi Air Terjun Nyarai',
          'destination_route': 'Air Terjun Nyarai',
          'category': 'Alam & Geopark',
          'available_seats': 10,
          'cost_per_person': 175000,
          'contact_wa': '08127578953',
          'meeting_point_name': 'Posko Ekowisata Nyarai',
          'meeting_point_address': 'Lubuk Alung, Padang Pariaman',
          'meeting_point_lat': -0.6612,
          'meeting_point_lng': 100.3125,
          'google_maps_url': 'https://maps.google.com/?q=-0.6612,100.3125',
          'duration': '2 Hari 1 Malam',
          'difficulty_level': 'Hard',
          'includes': ['Tiket masuk', 'Pemandu lokal'],
          'excludes': ['Makan malam'],
          'offline_rules': [
            {
              'title': 'Wajib Sepatu Tracking',
              'rule_description': 'Jalur licin saat hujan.',
              'icon_code': 'hiking',
            },
          ],
          'verification_status': 'PENDING_ADMIN',
          'host_name': 'Budi Santoso',
          'host_social_media': '@budi_nyarai',
          'host_experience': '5 Tahun Pemandu Hutan',
        });

        expect(pendingItem.meetingPointName, 'Posko Ekowisata Nyarai');
        expect(pendingItem.meetingPointLat, closeTo(-0.6612, 0.0001));
        expect(pendingItem.difficultyLevel, 'Hard');
        expect(pendingItem.duration, '2 Hari 1 Malam');
        expect(pendingItem.includes, ['Tiket masuk', 'Pemandu lokal']);
        expect(pendingItem.excludes, ['Makan malam']);
        expect(pendingItem.offlineRules.first.title, 'Wajib Sepatu Tracking');
        expect(pendingItem.verificationStatus, TripVerificationStatus.pendingAdmin);
        expect(pendingItem.organizer.isVerified, isFalse);
        expect(pendingItem.organizer.name, 'Budi Santoso');
        expect(pendingItem.organizer.socialMedia, '@budi_nyarai');

        final legacyItem = OpenTripItem.fromBackendJson({
          'id': 'st-legacy-1',
          'user_id': 'usr-host-2',
          'title': 'Legacy Trip',
          'destination_route': 'Lembah Harau',
          'available_seats': 6,
          'cost_per_person': 100000,
        });
        expect(legacyItem.verificationStatus, TripVerificationStatus.approved);
        expect(legacyItem.organizer.isVerified, isTrue);
      },
    );

    test(
      'ApiService.uploadOpenTripKycDocument sends multipart request and parses returned url',
      () async {
        ApiConfig.setAuthSession(
          token: 'jwt-stage2-host',
          user: const UserProfile(
            id: 'usr-host-88',
            phoneNumber: '628127578953',
            fullName: 'Rahmat Hidayat',
            role: 'tourist',
          ),
        );

        String? capturedPath;
        String? capturedAuth;
        String? capturedBodyText;
        ApiClient.testHttpClient = MockClient((request) async {
          capturedPath = request.url.path;
          capturedAuth = request.headers['Authorization'];
          capturedBodyText = latin1.decode(request.bodyBytes);
          return http.Response(
            jsonEncode({
              'status': 'success',
              'message': 'Dokumen KYC berhasil diunggah',
              'data': {
                'doc_type': 'ktp',
                'storage_provider': 'supabase_storage',
                'url': 'https://example.supabase.co/storage/v1/object/open-trip-kyc/ktp_1.jpg',
              },
            }),
            201,
          );
        });

        final res = await ApiService.uploadOpenTripKycDocument(
          bytes: const [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10],
          fileName: 'ktp_host.jpg',
          docType: 'ktp',
        );

        expect(res.isSuccess, isTrue);
        expect(capturedPath, '/api/v1/community/open-trip/kyc/upload');
        expect(capturedAuth, 'Bearer jwt-stage2-host');
        expect(capturedBodyText, contains('name="doc_type"'));
        expect(capturedBodyText, contains('ktp'));
        expect(
          (res.data as Map<String, dynamic>)['url'],
          'https://example.supabase.co/storage/v1/object/open-trip-kyc/ktp_1.jpg',
        );
      },
    );

    testWidgets(
      'Verified organizer hub hides 5-step onboarding stepper, shows compact verified card, and updates CTA text',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 932));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final approvedTrip = OpenTripItem(
          id: 'trip-approved-1',
          title: 'Eksplorasi Danau Kembar',
          singleDestination: 'Danau Kembar',
          destinationId: 'dest-danau-kembar',
          category: 'Alam & Geopark',
          coverUrl: 'assets/images/gambar_asli/03_lembah_harau_sarasah_bunta.jpg',
          departureDate: '18 Des 2026',
          returnDate: '18 Des 2026',
          departureTime: '06.30 WIB',
          duration: '1 Hari (Day Trip)',
          meetingPointName: 'Pelataran Alahan Panjang',
          meetingPointAddress: 'Solok, Sumatera Barat',
          meetingPointLat: -1.0731,
          meetingPointLng: 100.7812,
          googleMapsUrl: 'https://maps.google.com/?q=-1.0731,100.7812',
          pricePerPerson: 150000,
          quotaMax: 10,
          quotaFilled: 2,
          verificationStatus: TripVerificationStatus.approved,
          isCreatedByCurrentUser: true,
          organizer: const VerifiedOrganizer(
            id: 'usr-host-1',
            name: 'Budi Host',
            licenseNumber: 'LIC-01',
            phone: '08127578953',
            organizationName: 'WISGO Host',
          ),
          includes: const ['Tiket masuk'],
          excludes: const ['Pengeluaran pribadi'],
          offlineRules: const [],
          itinerary: const [],
          readinessChecklist: const [],
          jobdeskList: const [],
          packingList: const [],
          messages: const [],
        );

        ApiConfig.setAuthSession(
          token: 'jwt-verified-host',
          user: const UserProfile(
            id: 'usr-host-verified',
            phoneNumber: '628127578953',
            fullName: 'Rahmat Hidayat',
            role: 'tourist',
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: OpenTripOrganizerHubSheet(
                allTrips: [approvedTrip],
                isOfflineMode: false,
                onTripCreated: (_) {},
                onTripsChanged: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Penyelenggara Terverifikasi ✓'), findsOneWidget);
        expect(
          find.textContaining('Setiap Open Trip baru tetap ditinjau Admin'),
          findsOneWidget,
        );
        expect(find.text('Buat Open Trip Baru'), findsOneWidget);
        expect(find.text('Buat Open Trip & Ajukan Verifikasi'), findsNothing);
        // Stepper 5 langkah harus hilang setelah terverifikasi
        expect(find.text('Data Diri'), findsNothing);
        expect(find.text('Upload KTP'), findsNothing);
      },
    );

    testWidgets(
      'OpenTripCreateSheet with isVerifiedOrganizer: true shows pre-verified KTP and advances to Step 3 without re-uploading',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: OpenTripCreateSheet(
                isOfflineMode: true,
                isVerifiedOrganizer: true,
                onTripCreated: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Step 1: Data Diri
        final step1Fields = find.byType(TextField);
        await tester.enterText(step1Fields.at(0), 'Budi Host');
        await tester.enterText(step1Fields.at(1), '08127578953');
        await tester.enterText(step1Fields.at(2), '@budihost');
        await tester.enterText(
          find.byKey(const Key('field_host_emergency_phone')),
          '081299998888',
        );
        await tester.pump();
        await tester.ensureVisible(find.text('Lanjut ke Upload KTP →'));
        await tester.tap(find.text('Lanjut ke Upload KTP →'));
        await tester.pumpAndSettle();

        // Step 2: KTP sudah terverifikasi & tersimpan — langsung bisa lanjut ke Langkah 3
        expect(find.text('e-KTP Sudah Terverifikasi & Tersimpan'), findsOneWidget);
        expect(find.text('Perbarui'), findsOneWidget);

        await tester.tap(find.text('Lanjut ke Detail Trip →'));
        await tester.pumpAndSettle();

        // Berhasil masuk ke Step 3 tanpa error upload KTP
        expect(find.text('Selesaikan Upload KTP terlebih dahulu.'), findsNothing);
        expect(find.text('Ajukan Verifikasi Admin'), findsOneWidget);
      },
    );

    testWidgets(
      'Step 1 Data Diri auto-prefills from AuthSession, validates WA digits & IG handle, and normalizes @username',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 1000));
        addTearDown(() {
          tester.binding.setSurfaceSize(null);
          AuthSession.instance.setGuestMode();
        });

        const hostUser = UserProfile(
          id: 'usr-host-prefill',
          phoneNumber: '+62 812-3456-7890',
          fullName: 'Siti Rahma',
          role: 'tourist',
          isProfileComplete: true,
        );
        ApiConfig.setAuthSession(token: 'jwt-prefill', user: hostUser);
        AuthSession.instance.syncFromApiUser(hostUser, isProfileComplete: true);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: OpenTripCreateSheet(
                isOfflineMode: true,
                onTripCreated: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Nama & WA otomatis terisi dari AuthSession
        final fields = find.byType(TextField);
        expect(
          tester.widget<TextField>(fields.at(0)).controller?.text,
          'Siti Rahma',
        );
        expect(
          tester.widget<TextField>(fields.at(1)).controller?.text,
          '+62 812-3456-7890',
        );

        // 2. WA terlalu pendek ditolak
        await tester.enterText(fields.at(1), '0812');
        await tester.enterText(fields.at(2), 'sitirahma');
        await tester.pump();
        await tester.ensureVisible(find.text('Lanjut ke Upload KTP →'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Lanjut ke Upload KTP →'));
        await tester.pumpAndSettle();
        expect(find.textContaining('9–15 digit'), findsOneWidget);

        // 3. IG invalid (mengandung spasi) ditolak
        await tester.enterText(fields.at(1), '081234567890');
        await tester.enterText(fields.at(2), 'siti rahma!');
        await tester.pump();
        await tester.ensureVisible(find.text('Lanjut ke Upload KTP →'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Lanjut ke Upload KTP →'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Username Instagram'), findsOneWidget);

        // 4. IG tanpa '@' otomatis dinormalisasi jadi '@sitirahma_id' dan lolos ke Langkah 2
        await tester.enterText(fields.at(2), 'sitirahma_id');
        await tester.enterText(
          find.byKey(const Key('field_host_emergency_phone')),
          '081299998888',
        );
        await tester.pump();
        await tester.ensureVisible(find.text('Lanjut ke Upload KTP →'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Lanjut ke Upload KTP →'));
        await tester.pumpAndSettle();

        expect(find.text('UPLOAD KTP PENYELENGGARA'), findsOneWidget);
        // Kembali ke Step 1 untuk verifikasi normalisasi '@'
        await tester.tap(find.text('← Kembali'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextField>(find.byType(TextField).at(2)).controller?.text,
          '@sitirahma_id',
        );
      },
    );

    testWidgets(
      'Step 2 Upload KTP rejects empty bytes or oversized photo and blocks advancing to Step 3',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        organizerPhotoPickerOverride = ({String defaultFileName = 'foto_ktp.jpg'}) async =>
            const PickedPhotoResult(
              sizeBytes: 310 * 1024,
              errorMessage: 'Ukuran foto 310 KB melebihi batas maksimal 250 KB.',
            );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: OpenTripCreateSheet(
                isOfflineMode: false,
                onTripCreated: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final fields = find.byType(TextField);
        await tester.enterText(fields.at(0), 'Rahmat Hidayat');
        await tester.enterText(fields.at(1), '08127578953');
        await tester.enterText(fields.at(2), '@rahmat');
        await tester.enterText(
          find.byKey(const Key('field_host_emergency_phone')),
          '081299998888',
        );
        await tester.pump();
        await tester.ensureVisible(find.text('Lanjut ke Upload KTP →'));
        await tester.tap(find.text('Lanjut ke Upload KTP →'));
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(OutlinedButton, 'Upload KTP'));
        await tester.pumpAndSettle();

        expect(find.textContaining('melebihi batas maksimal 250 KB'), findsOneWidget);

        // Tidak boleh lolos ke Langkah 3
        await tester.tap(find.text('Lanjut ke Detail Trip →'));
        await tester.pumpAndSettle();
        expect(find.text('Selesaikan Upload KTP terlebih dahulu.'), findsOneWidget);
        expect(find.text('UPLOAD KTP PENYELENGGARA'), findsOneWidget);
      },
    );

    testWidgets(
      'Paket 1: quota 0 rejected, quota 1 yields quotaFilled 0 with no dummy rows, and fromBackendJson parses rundown without hardcoded fallback',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        // 1. Model fromBackendJson: parses server rundown, empty when omitted
        final withRundown = OpenTripItem.fromBackendJson({
          'id': 'st-rd-1',
          'title': 'Trip Rundown DB',
          'destination_route': 'Lembah Harau',
          'available_seats': 1,
          'cost_per_person': 50000,
          'rundown': [
            {
              'id': 'rd-1',
              'time': '08.00 - 10.00 WIB',
              'activity': 'Sarapan & Briefing',
              'location': 'Harau',
              'notes': 'Bawa jaket',
              'status': 'Akan Datang',
            },
          ],
        });
        expect(withRundown.itinerary.length, 1);
        expect(withRundown.itinerary.first.activity, 'Sarapan & Briefing');
        expect(withRundown.quotaMax, 1);
        expect(withRundown.quotaFilled, 0);

        final withoutRundown = OpenTripItem.fromBackendJson({
          'id': 'st-rd-2',
          'title': 'Trip Tanpa Rundown',
          'destination_route': 'Mandeh',
          'available_seats': 4,
          'cost_per_person': 100000,
        });
        expect(withoutRundown.itinerary, isEmpty);

        // 2. Create Sheet Step 3: reject quota 0, accept quota 1 -> quotaFilled == 0 & no dummy lists
        OpenTripItem? created;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: OpenTripCreateSheet(
                isOfflineMode: true,
                isVerifiedOrganizer: true,
                onTripCreated: (t) => created = t,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final step1 = find.byType(TextField);
        await tester.enterText(step1.at(0), 'Rahmat Hidayat');
        await tester.enterText(step1.at(1), '08127578953');
        await tester.enterText(step1.at(2), '@rahmat');
        await tester.enterText(
          find.byKey(const Key('field_host_emergency_phone')),
          '081299998888',
        );
        await tester.pump();
        await tester.ensureVisible(find.text('Lanjut ke Upload KTP →'));
        await tester.tap(find.text('Lanjut ke Upload KTP →'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Lanjut ke Detail Trip →'));
        await tester.pumpAndSettle();

        expect(find.text('Keterangan Pengalaman'), findsOneWidget);

        final step3 = find.byType(TextField);
        await tester.enterText(step3.at(3), '100000');
        await tester.enterText(step3.at(4), '0');
        await tester.pump();

        final submitBtn = find.text('Ajukan Verifikasi Admin');
        await tester.ensureVisible(submitBtn);
        await tester.pumpAndSettle();
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();

        expect(created, isNull);
        expect(find.textContaining('minimal 1 peserta'), findsOneWidget);

        // Isi kuota = 1 -> harus sukses dengan quotaFilled == 0 (tidak langsung Penuh)
        await tester.enterText(step3.at(4), '1');
        await tester.pump();
        await tester.ensureVisible(submitBtn);
        await tester.pumpAndSettle();
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();

        expect(created, isNotNull);
        expect(created!.quotaMax, 1);
        expect(created!.quotaFilled, 0);
        expect(created!.packingList, isEmpty);
        expect(created!.messages, isEmpty);
        expect(created!.whatsappGroupLink, isEmpty);
      },
    );

    testWidgets(
      'Paket 2: live destination sends destination_id & cover_url, GPS button & Google Maps URL extract real coordinates',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        // 1. Unit check parser Google Maps URL & raw coords
        final fromAt = extractMeetingPointCoordinates(
          'https://www.google.com/maps/place/Jam+Gadang/@-0.30519,100.36924,17z',
        );
        expect(fromAt?.lat, closeTo(-0.30519, 0.0001));
        expect(fromAt?.lng, closeTo(100.36924, 0.0001));
        final from3d = extractMeetingPointCoordinates(
          'https://maps.google.com/maps/place/X/data=!3d-0.9471!4d100.4172',
        );
        expect(from3d?.lat, closeTo(-0.9471, 0.0001));
        expect(from3d?.lng, closeTo(100.4172, 0.0001));

        // 2. Live destination catalog + GPS + Maps link extraction in OpenTripCreateSheet
        final liveDest = SavedDestinationModel.fromBackendJson(
          const {
            'id': 'dest-live-danau-kembar',
            'name': 'Danau Kembar Alahan Panjang',
            'city_regency': 'Kab. Solok, Sumatera Barat',
            'category': 'Alam & Geopark',
            'cover_image': 'https://cdn.wisgo.id/danau-kembar.jpg',
            'rating': 4.9,
            'distance_km': 65,
            'latitude': -1.0731,
            'longitude': 100.7812,
          },
          baroIndex: 0,
        );

        ApiConfig.setAuthSession(
          token: 'jwt-p2-host',
          user: const UserProfile(
            id: 'usr-p2-host',
            phoneNumber: '08127578953',
            fullName: 'Rahmat Hidayat',
            role: 'tourist',
          ),
        );

        Map<String, dynamic>? capturedCreate;
        ApiClient.testHttpClient = MockClient((request) async {
          if (request.method == 'POST' &&
              request.url.path == '/api/v1/community/shared-trips') {
            capturedCreate = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'status': 'success',
                'data': {
                  'trip': {
                    'id': 'srv-p2-1',
                    'user_id': 'usr-p2-host',
                    'title': capturedCreate!['title'],
                    'destination_id': capturedCreate!['destination_id'],
                    'destination_route': capturedCreate!['destination_route'],
                  },
                },
              }),
              201,
            );
          }
          return http.Response(jsonEncode({'status': 'success', 'data': {}}), 200);
        });

        OpenTripItem? created;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: OpenTripCreateSheet(
                isOfflineMode: false,
                isVerifiedOrganizer: true,
                destinations: [liveDest],
                onFetchDeviceGps: () async => (lat: -0.94924, lng: 100.35427),
                onTripCreated: (t) => created = t,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final step1 = find.byType(TextField);
        await tester.enterText(step1.at(0), 'Rahmat Hidayat');
        await tester.enterText(step1.at(1), '08127578953');
        await tester.enterText(step1.at(2), '@rahmat');
        await tester.enterText(
          find.byKey(const Key('field_host_emergency_phone')),
          '081299998888',
        );
        await tester.pump();
        await tester.ensureVisible(find.text('Lanjut ke Upload KTP →'));
        await tester.tap(find.text('Lanjut ke Upload KTP →'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Lanjut ke Detail Trip →'));
        await tester.pumpAndSettle();

        // Buka picker Titik Kumpul -> uji tombol GPS perangkat
        await tester.ensureVisible(find.text('Ganti Titik'));
        await tester.tap(find.text('Ganti Titik'));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('btn_meeting_point_use_gps')));
        await tester.pumpAndSettle();
        expect(find.text('Lokasi GPS Penyelenggara'), findsWidgets);

        // Buka lagi -> uji tempel link Google Maps
        await tester.ensureVisible(find.text('Ganti Titik'));
        await tester.tap(find.text('Ganti Titik'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('meeting_point_search_field')),
          'https://www.google.com/maps/@-0.91450,100.35980,17z',
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('tile_meeting_point_extracted_coords')),
        );
        await tester.pumpAndSettle();

        // Isi tarif & submit
        final step3 = find.byType(TextField);
        await tester.enterText(step3.at(3), '175000');
        await tester.pump();
        final submitBtn = find.text('Ajukan Verifikasi Admin');
        await tester.ensureVisible(submitBtn);
        await tester.pumpAndSettle();
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();

        expect(capturedCreate, isNotNull);
        expect(capturedCreate!['destination_id'], 'dest-live-danau-kembar');
        expect(capturedCreate!['cover_url'], 'https://cdn.wisgo.id/danau-kembar.jpg');
        expect(capturedCreate!['meeting_point_lat'], closeTo(-0.91450, 0.0001));
        expect(capturedCreate!['meeting_point_lng'], closeTo(100.35980, 0.0001));
        expect(created?.destinationId, 'dest-live-danau-kembar');
      },
    );

    testWidgets(
      'ApiConfig.resolveMediaUrl and OpenTripCard render WisgoDestinationImage for relative URL and legacy data URI',
      (tester) async {
        final prevBase = ApiConfig.baseUrl;
        addTearDown(() => ApiConfig.baseUrl = prevBase);

        ApiConfig.useLocalhost();
        expect(
          ApiConfig.resolveMediaUrl('/api/v1/uploads/destinations/ruang.png'),
          'http://localhost:8080/api/v1/uploads/destinations/ruang.png',
        );
        expect(
          ApiConfig.resolveMediaUrl('https://cdn.wisgo.id/harau.jpg'),
          'https://cdn.wisgo.id/harau.jpg',
        );

        final dataUriCover =
            'data:image/png;base64,${base64Encode(_kValidTestKtpPng)}';
        final tripWithDataUri = OpenTripItem.fromBackendJson({
          'id': 'st-cover-test',
          'user_id': 'usr-host',
          'title': 'Eksplorasi ruang riang',
          'destination_route': 'ruang riang',
          'category': 'Hidden Gem',
          'cover_url': dataUriCover,
          'available_seats': 8,
          'cost_per_person': 50000,
          'verification_status': 'APPROVED',
        });

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: OpenTripCard(
                  trip: tripWithDataUri,
                  onTripUpdated: () {},
                  onTripDeleted: (_) {},
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.byType(WisgoDestinationImage), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) => w is Image && w.image is MemoryImage,
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Paket A Join: participant parsing has no dummy defaults, payment validates form, sends emergency/notes, and keeps booking_code consistent',
      (tester) async {
        // 1. OpenTripParticipant.fromJson tidak lagi mengisi dummy 135000 / TRIP-RESMI
        final emptyPart = OpenTripParticipant.fromJson(const {});
        expect(emptyPart.bookingCode, '');
        expect(emptyPart.paymentMethod, '');
        expect(emptyPart.totalPaid, 0);

        final richPart = OpenTripParticipant.fromJson(const {
          'user_id': 'usr-p-join',
          'full_name': 'Rina Peserta',
          'phone_number': '08127770001',
          'booking_code': 'WG-JOIN-01',
          'seat_count': 2,
          'payment_method': 'VIRTUAL_ACCOUNT',
          'total_paid': 300000,
          'emergency_contact': '08119999888',
          'special_notes': 'Alergi udang',
        });
        expect(richPart.bookingCode, 'WG-JOIN-01');
        expect(richPart.seatCount, 2);
        expect(richPart.totalPaid, 300000);
        expect(richPart.emergencyContact, '08119999888');
        expect(richPart.specialNotes, 'Alergi udang');

        // 2. OpenTripPaymentSheet menolak nama/WA tidak valid, lalu mengirim emergency_contact & special_notes saat valid
        ApiConfig.setAuthSession(
          token: 'jwt-join-p1',
          user: const UserProfile(
            id: 'usr-p-join',
            phoneNumber: '08127770001',
            fullName: 'Rina Peserta',
            role: 'tourist',
          ),
        );

        Map<String, dynamic>? capturedPaymentBody;
        var confirmCalls = 0;
        ApiClient.testHttpClient = MockClient((request) async {
          if (request.method == 'POST' &&
              request.url.path == '/api/v1/community/shared-trips/st-join-1/payments') {
            capturedPaymentBody =
                jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'status': 'success',
                'data': {
                  'payment': {
                    'id': 'pay-join-99',
                    'booking_code': 'WG-998877',
                    'trip_id': 'st-join-1',
                    'user_id': 'usr-p-join',
                    'seats': capturedPaymentBody!['seats'],
                    'amount': 150000,
                    'payment_method': capturedPaymentBody!['payment_method'],
                    'status': 'PENDING_PAYMENT',
                  },
                },
              }),
              201,
            );
          }
          if (request.method == 'POST' &&
              request.url.path ==
                  '/api/v1/community/shared-trips/st-join-1/payments/pay-join-99/confirm') {
            confirmCalls++;
            return http.Response(
              jsonEncode({
                'status': 'success',
                'data': {
                  'payment': {
                    'id': 'pay-join-99',
                    'booking_code': 'WG-998877',
                    'qr_ticket_code': 'WISGO-QR-STJOIN1-WG998877',
                    'status': 'ESCROW_LOCKED',
                  },
                },
              }),
              200,
            );
          }
          return http.Response(jsonEncode({'status': 'success', 'data': {}}), 200);
        });

        final liveTrip = OpenTripItem.fromBackendJson({
          'id': 'st-join-1',
          'user_id': 'usr-host-other',
          'title': 'Eksplorasi Danau Kembar',
          'destination_route': 'Danau Kembar',
          'available_seats': 5,
          'quota_max': 5,
          'cost_per_person': 150000,
          'verification_status': 'APPROVED',
        });

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: OpenTripPaymentSheet(
                trip: liveTrip,
                isOfflineMode: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Pastikan teks dummy saldo tidak lagi muncul
        expect(find.text('Saldo tersedia Rp 350.000'), findsNothing);

        // Centang persetujuan S&K
        await tester.tap(
          find.text('Saya menyetujui ketentuan perjalanan Open Trip ini.'),
        );
        await tester.pump();

        // Kosongkan nama -> harus ditolak sebelum memanggil API
        final fields = find.byType(TextField);
        await tester.enterText(fields.at(0), 'A');
        await tester.pump();
        await tester.tap(find.text('Bayar Sekarang'));
        await tester.pumpAndSettle();
        expect(capturedPaymentBody, isNull);

        // Isi data valid + kontak darurat + catatan -> sukses create + confirm
        await tester.enterText(fields.at(0), 'Rina Peserta');
        await tester.enterText(fields.at(1), '08127770001');
        final emergencyNameField =
            find.byKey(const Key('field_trip_emergency_name'));
        await tester.ensureVisible(emergencyNameField);
        await tester.enterText(emergencyNameField, 'Ibu Rina');
        final emergencyPhoneField =
            find.byKey(const Key('field_trip_emergency_phone'));
        await tester.ensureVisible(emergencyPhoneField);
        await tester.enterText(emergencyPhoneField, '08119999888');
        final notesField = find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              (w.decoration?.hintText ?? '').toLowerCase().contains('catatan'),
        );
        await tester.ensureVisible(notesField.first);
        await tester.enterText(notesField.first, 'Alergi udang');
        await tester.pump();

        await tester.tap(find.text('Bayar Sekarang'));
        await tester.pumpAndSettle();

        expect(capturedPaymentBody, isNotNull);
        expect(confirmCalls, 1);
        expect(capturedPaymentBody!['emergency_contact'], 'Ibu Rina (08119999888)');
        expect(capturedPaymentBody!['special_notes'], 'Alergi udang');
        expect(liveTrip.paidBookingCode, 'WG-998877');
        expect(TripETicketStore.instance.findByCode('WG-998877'), isNotNull);
      },
    );
  });
}
