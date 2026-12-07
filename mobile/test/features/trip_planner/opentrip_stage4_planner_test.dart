import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_client.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/features/trip_planner/models/open_trip_model.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/trip_planner_detail_sheet.dart';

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

  OpenTripItem buildLiveTrip({
    String id = 'srv-t-4',
    List<TripItineraryStep>? itinerary,
    List<TripReadinessItem>? readiness,
    List<TripPackingItem>? packing,
  }) {
    return OpenTripItem(
      id: id,
      hostUserId: 'usr-host-1',
      destinationId: 'dest-harau',
      isLive: true,
      isCurrentUserJoined: true,
      title: 'Open Trip Lembah Harau',
      singleDestination: 'Lembah Harau',
      category: 'Alam & Geopark',
      coverUrl: 'https://example.com/harau.jpg',
      departureDate: '12 Des 2026',
      returnDate: '12 Des 2026',
      departureTime: '06.30 WIB',
      duration: '1 Hari',
      meetingPointName: 'Gerbang Harau',
      meetingPointAddress: 'Lima Puluh Kota',
      meetingPointLat: -0.1095,
      meetingPointLng: 100.6721,
      googleMapsUrl: 'https://maps.google.com/?q=-0.1095,100.6721',
      pricePerPerson: 150000,
      quotaMax: 10,
      quotaFilled: 2,
      verificationStatus: TripVerificationStatus.approved,
      organizer: const VerifiedOrganizer(
        id: 'usr-host-1',
        name: 'Host Minang',
        licenseNumber: 'WISGO-01',
        ktpStatus: 'Terverifikasi',
        phone: '0812000000',
        organizationName: 'Komunitas WISGO',
      ),
      offlineRules: const [],
      itinerary: itinerary ?? <TripItineraryStep>[],
      readinessChecklist: readiness ?? <TripReadinessItem>[],
      jobdeskList: const <TripJobdeskItem>[],
      packingList: packing ?? <TripPackingItem>[],
      messages: const <TripChatMessage>[],
    );
  }

  group('Stage 4 — Live Planner Hydration & Host/Participant Sync', () {
    testWidgets(
      'Hydrates rundown, readiness, and packing + my_checks from live GET endpoints',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        ApiConfig.setAuthSession(
          token: 'jwt-p-1',
          user: const UserProfile(
            id: 'usr-p-1',
            phoneNumber: '62812000001',
            fullName: 'Peserta Uji',
            role: 'tourist',
          ),
        );

        ApiClient.testHttpClient = MockClient((request) async {
          if (request.method == 'GET' &&
              request.url.path == '/api/v1/community/shared-trips/srv-t-4/rundown') {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'data': {
                  'rundown': [
                    {
                      'id': 'rd-srv-1',
                      'time': '08.00 - 10.00 WIB',
                      'activity': 'Tracking Lembah Harau Live',
                      'location': 'Sarasah Bunta',
                      'notes': 'Bawa jas hujan',
                      'status': 'Akan Datang',
                    },
                  ],
                },
              }),
              200,
            );
          }
          if (request.method == 'GET' &&
              request.url.path == '/api/v1/community/shared-trips/srv-t-4/readiness') {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'data': {
                  'readiness': [
                    {
                      'id': 'r-srv-1',
                      'title': 'Asuransi Kelompok Terbit',
                      'description': 'Terdaftar aktif',
                      'category': 'Perizinan',
                      'is_done': true,
                    },
                  ],
                },
              }),
              200,
            );
          }
          if (request.method == 'GET' &&
              request.url.path == '/api/v1/community/shared-trips/srv-t-4/packing') {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'data': {
                  'items': [
                    {
                      'id': 'p-srv-1',
                      'item_name': 'Jaket Gunung Anti Air',
                      'category': 'Pakaian & Alas Kaki',
                      'notes': 'Wajib bawa',
                      'is_required': true,
                    },
                  ],
                  'my_checks': [
                    {
                      'item_id': 'p-srv-1',
                      'is_packed': true,
                    },
                  ],
                },
              }),
              200,
            );
          }
          return http.Response('{}', 404);
        });

        final trip = buildLiveTrip();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TripPlannerDetailSheet(
                trip: trip,
                isOrganizerMode: false,
                isJoinedParticipant: true,
                isOfflineMode: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Tracking Lembah Harau Live'), findsOneWidget);

        await tester.tap(find.textContaining('Persiapan').first);
        await tester.pumpAndSettle();
        expect(find.text('Asuransi Kelompok Terbit'), findsOneWidget);

        await tester.tap(find.textContaining('Barang Bawaan').first);
        await tester.pumpAndSettle();
        expect(find.text('Jaket Gunung Anti Air'), findsOneWidget);
        expect(trip.packingList.first.isPacked, isTrue);
      },
    );

    testWidgets(
      'Early pop before delayed GET completes does not throw setState after dispose',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final gate = Completer<void>();
        ApiClient.testHttpClient = MockClient((request) async {
          await gate.future;
          return http.Response('{"status":"success","data":{"rundown":[]}}', 200);
        });

        final trip = buildLiveTrip();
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
                        builder: (_) => TripPlannerDetailSheet(
                          trip: trip,
                          isOfflineMode: false,
                        ),
                      );
                    },
                    child: const Text('Buka Planner'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Buka Planner'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // Tutup sheet sebelum respons HTTP selesai
        Navigator.of(tester.element(find.byType(TripPlannerDetailSheet))).pop();
        await tester.pumpAndSettle();

        gate.complete();
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Host adding rundown item persists via PUT /community/shared-trips/:id/rundown',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        ApiConfig.setAuthSession(
          token: 'jwt-host-1',
          user: const UserProfile(
            id: 'usr-host-1',
            phoneNumber: '62812000000',
            fullName: 'Host Minang',
            role: 'tourist',
          ),
        );

        Map<String, dynamic>? capturedPutBody;
        ApiClient.testHttpClient = MockClient((request) async {
          if (request.method == 'GET') {
            return http.Response(
              jsonEncode({'status': 'success', 'data': {}}),
              200,
            );
          }
          if (request.method == 'PUT' &&
              request.url.path == '/api/v1/community/shared-trips/srv-t-4/rundown') {
            capturedPutBody = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'status': 'success',
                'data': {'rundown': capturedPutBody!['rundown']},
              }),
              200,
            );
          }
          return http.Response('{}', 404);
        });

        final trip = buildLiveTrip();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TripPlannerDetailSheet(
                trip: trip,
                isOrganizerMode: true,
                isJoinedParticipant: true,
                isOfflineMode: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Tambah Jam & Kegiatan Rundown'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).first, 'Briefing Pagi Host');
        await tester.pump();
        await tester.tap(find.text('Tambah Rundown'));
        await tester.pumpAndSettle();

        expect(capturedPutBody, isNotNull);
        final list = capturedPutBody!['rundown'] as List<dynamic>;
        expect(list.length, 1);
        expect((list.first as Map<String, dynamic>)['activity'], 'Briefing Pagi Host');
      },
    );

    testWidgets(
      'Participant toggling packing check calls PUT /packing/checks and reverts on 400 error',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        ApiConfig.setAuthSession(
          token: 'jwt-p-1',
          user: const UserProfile(
            id: 'usr-p-1',
            phoneNumber: '62812000001',
            fullName: 'Peserta Uji',
            role: 'tourist',
          ),
        );

        var returnError = false;
        Map<String, dynamic>? capturedCheckBody;
        ApiClient.testHttpClient = MockClient((request) async {
          if (request.method == 'GET' &&
              request.url.path.endsWith('/packing')) {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'data': {
                  'items': [
                    {
                      'id': 'p-srv-1',
                      'item_name': 'Senter Kepala',
                      'category': 'Pakaian & Alas Kaki',
                      'notes': 'Wajib',
                      'is_required': true,
                    },
                  ],
                  'my_checks': [],
                },
              }),
              200,
            );
          }
          if (request.method == 'GET') {
            return http.Response(
              jsonEncode({'status': 'success', 'data': {}}),
              200,
            );
          }
          if (request.method == 'PUT' &&
              request.url.path == '/api/v1/community/shared-trips/srv-t-4/packing/checks') {
            capturedCheckBody = jsonDecode(request.body) as Map<String, dynamic>;
            if (returnError) {
              return http.Response(
                jsonEncode({
                  'status': 'error',
                  'message': 'Item tidak ditemukan atau gagal disimpan',
                }),
                400,
              );
            }
            return http.Response(
              jsonEncode({'status': 'success', 'data': {}}),
              200,
            );
          }
          return http.Response('{}', 404);
        });

        final trip = buildLiveTrip();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TripPlannerDetailSheet(
                trip: trip,
                isOrganizerMode: false,
                isJoinedParticipant: true,
                isOfflineMode: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.textContaining('Barang Bawaan').first);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Senter Kepala'));
        await tester.pumpAndSettle();

        expect(capturedCheckBody, isNotNull);
        expect(capturedCheckBody!['item_id'], 'p-srv-1');
        expect(capturedCheckBody!['is_packed'], isTrue);
        expect(trip.packingList.first.isPacked, isTrue);

        // Kini uji skenario 400 error -> harus revert kembali ke false
        returnError = true;
        await tester.tap(find.text('Senter Kepala'));
        await tester.pumpAndSettle();

        expect(trip.packingList.first.isPacked, isTrue);
        expect(find.text('Item tidak ditemukan atau gagal disimpan'), findsOneWidget);
      },
    );
  });
}
