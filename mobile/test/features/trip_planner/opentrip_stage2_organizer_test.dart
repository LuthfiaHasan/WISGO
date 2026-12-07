import 'dart:convert';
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
import 'package:rancakin_mobile/features/trip_planner/models/open_trip_model.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/open_trip_create_sheet.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/open_trip_organizer_hub_sheet.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiClient.testHttpClient = null;
    ApiConfig.clearAuth();
  });

  tearDown(() {
    ApiClient.testHttpClient = null;
    ApiConfig.clearAuth();
  });

  Future<void> fillWizardAndSubmit(WidgetTester tester) async {
    // Step 1: Data Diri
    final step1Fields = find.byType(TextField);
    await tester.enterText(step1Fields.at(0), 'Rahmat Hidayat');
    await tester.enterText(step1Fields.at(1), '08127578953');
    await tester.enterText(step1Fields.at(2), '@rahmathidayat');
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

        await tester.tap(find.text('Buat Open Trip & Ajukan Verifikasi'));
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
        ApiClient.testHttpClient = MockClient((request) async {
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

        expect(capturedBody, isNotNull);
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
  });
}
