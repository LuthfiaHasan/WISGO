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
import 'package:rancakin_mobile/features/saved/presentation/screens/saved_places_screen.dart';
import 'package:rancakin_mobile/features/trip_planner/models/open_trip_model.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/open_trip_organizer_hub_sheet.dart';

const String _hostUserId = 'usr-host-1';

Map<String, dynamic> _tripJson({
  required String id,
  String title = 'Eksplorasi Lembah Harau',
  String status = 'PENDING_ADMIN',
  String? rejectionReason,
}) {
  return <String, dynamic>{
    'id': id,
    'user_id': _hostUserId,
    'title': title,
    'destination_route': 'Lembah Harau',
    'category': 'Alam & Geopark',
    'available_seats': 6,
    'cost_per_person': 125000,
    'verification_status': status,
    if (rejectionReason != null) 'admin_rejection_reason': rejectionReason,
  };
}

OpenTripItem _tripItem({
  required String id,
  String title = 'Eksplorasi Lembah Harau',
  String status = 'PENDING_ADMIN',
  String? rejectionReason,
}) {
  return OpenTripItem.fromBackendJson(
    _tripJson(
      id: id,
      title: title,
      status: status,
      rejectionReason: rejectionReason,
    ),
    joinedTripIds: const <String>{},
    currentUserId: _hostUserId,
  );
}

http.Response _jsonResponse(Object body, [int status = 200]) {
  return http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiClient.testHttpClient = null;
    ApiConfig.clearAuth();
    OrganizerNotificationBridge.latestNotif.value = null;
  });

  tearDown(() {
    ApiClient.testHttpClient = null;
    ApiConfig.clearAuth();
    OrganizerNotificationBridge.latestNotif.value = null;
  });

  void authenticateHost() {
    ApiConfig.setAuthSession(
      token: 'jwt-host-status',
      user: const UserProfile(
        id: _hostUserId,
        phoneNumber: '628127578953',
        fullName: 'Host WISGO',
        role: 'tourist',
      ),
    );
  }

  MockClient buildTripsClient({
    required List<Map<String, dynamic>> Function() tripsProvider,
    required void Function() onGetTrips,
  }) {
    return MockClient((request) async {
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/community/shared-trips') {
        onGetTrips();
        return _jsonResponse({
          'status': 'success',
          'data': {
            'trips': tripsProvider(),
            'joined_trip_ids': <String>[],
          },
        });
      }
      return _jsonResponse({
        'status': 'success',
        'data': <String, dynamic>{},
      });
    });
  }

  Future<void> pumpScreen(
    WidgetTester tester, {
    required DateTime Function() clock,
  }) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: SavedPlacesScreen(
          initialTabIndex: 1,
          initialLoading: false,
          initialOfflineMode: false,
          berandaRefreshClock: clock,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapNav(WidgetTester tester, String label) async {
    final target = find.text(label).last;
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  group('Open Trip verification status freshness', () {
    testWidgets(
      're-entering Trip Go tab after cooldown refreshes pending trip to approved and removes pending banner/label',
      (tester) async {
        authenticateHost();
        DateTime fakeNow = DateTime(2026, 12, 1, 8, 0, 0);
        var trips = <Map<String, dynamic>>[
          _tripJson(id: 'st-status-1', title: 'Susur Harau Menunggu'),
        ];
        var getTripsCount = 0;

        ApiClient.testHttpClient = buildTripsClient(
          tripsProvider: () => trips,
          onGetTrips: () => getTripsCount++,
        );

        await pumpScreen(tester, clock: () => fakeNow);

        expect(getTripsCount, 1);
        expect(find.text('Menunggu Admin'), findsOneWidget);
        expect(
          find.textContaining(
            'Langkah 4: Pengajuan sedang ditinjau Admin WISGO',
          ),
          findsOneWidget,
        );

        trips = <Map<String, dynamic>>[
          _tripJson(
            id: 'st-status-1',
            title: 'Susur Harau Menunggu',
            status: 'APPROVED',
          ),
        ];
        fakeNow = fakeNow.add(const Duration(seconds: 16));

        await tapNav(tester, 'Beranda');
        await tapNav(tester, 'Trip Go');

        expect(getTripsCount, 2);
        expect(find.text('Menunggu Admin'), findsNothing);
        expect(
          find.textContaining(
            'Langkah 4: Pengajuan sedang ditinjau Admin WISGO',
          ),
          findsNothing,
        );
        expect(find.text('Terverifikasi ✓'), findsOneWidget);
      },
    );

    testWidgets(
      'app resume while on Trip Go refreshes after cooldown and skips rapid duplicate refresh',
      (tester) async {
        authenticateHost();
        DateTime fakeNow = DateTime(2026, 12, 1, 8, 0, 0);
        var trips = <Map<String, dynamic>>[
          _tripJson(id: 'st-resume-1', title: 'Trip Resume'),
        ];
        var getTripsCount = 0;

        ApiClient.testHttpClient = buildTripsClient(
          tripsProvider: () => trips,
          onGetTrips: () => getTripsCount++,
        );

        await pumpScreen(tester, clock: () => fakeNow);
        expect(getTripsCount, 1);

        trips = <Map<String, dynamic>>[
          _tripJson(
            id: 'st-resume-1',
            title: 'Trip Resume',
            status: 'APPROVED',
          ),
        ];

        // Still within the 15s cooldown: resume must not duplicate the request.
        fakeNow = fakeNow.add(const Duration(seconds: 5));
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(getTripsCount, 1);
        expect(find.text('Menunggu Admin'), findsOneWidget);

        // Past the cooldown: resume refreshes and clears the stale pending UI.
        fakeNow = fakeNow.add(const Duration(seconds: 11));
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();

        expect(getTripsCount, 2);
        expect(find.text('Menunggu Admin'), findsNothing);
        expect(
          find.textContaining(
            'Langkah 4: Pengajuan sedang ditinjau Admin WISGO',
          ),
          findsNothing,
        );
        expect(find.text('Terverifikasi ✓'), findsOneWidget);
      },
    );

    testWidgets(
      'admin verification notification force-refreshes Trip Go even inside cooldown',
      (tester) async {
        authenticateHost();
        DateTime fakeNow = DateTime(2026, 12, 1, 8, 0, 0);
        var trips = <Map<String, dynamic>>[
          _tripJson(id: 'st-notif-1', title: 'Trip Notifikasi'),
        ];
        var getTripsCount = 0;

        ApiClient.testHttpClient = buildTripsClient(
          tripsProvider: () => trips,
          onGetTrips: () => getTripsCount++,
        );

        await pumpScreen(tester, clock: () => fakeNow);
        expect(getTripsCount, 1);
        expect(find.text('Menunggu Admin'), findsOneWidget);

        trips = <Map<String, dynamic>>[
          _tripJson(
            id: 'st-notif-1',
            title: 'Trip Notifikasi',
            status: 'APPROVED',
          ),
        ];
        fakeNow = fakeNow.add(const Duration(seconds: 3));

        OrganizerNotificationBridge.emit(
          tripId: 'st-notif-1',
          tripTitle: 'Trip Notifikasi',
          approved: true,
        );
        await tester.pumpAndSettle();

        expect(getTripsCount, 2);
        expect(find.text('Menunggu Admin'), findsNothing);
        expect(
          find.textContaining(
            'Langkah 4: Pengajuan sedang ditinjau Admin WISGO',
          ),
          findsNothing,
        );
        expect(find.text('Terverifikasi ✓'), findsOneWidget);
      },
    );

    testWidgets(
      'admin notification arriving during an in-flight Trip Go fetch schedules one follow-up refresh',
      (tester) async {
        authenticateHost();
        final fakeNow = DateTime(2026, 12, 1, 8, 0, 0);
        var trips = <Map<String, dynamic>>[
          _tripJson(id: 'st-inflight-1', title: 'Trip In-Flight'),
        ];
        var getTripsCount = 0;
        final firstResponse = Completer<http.Response>();

        await tester.binding.setSurfaceSize(const Size(430, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        ApiClient.testHttpClient = MockClient((request) async {
          if (request.method == 'GET' &&
              request.url.path == '/api/v1/community/shared-trips') {
            getTripsCount++;
            if (getTripsCount == 1) {
              return firstResponse.future;
            }
            return _jsonResponse({
              'status': 'success',
              'data': {
                'trips': trips,
                'joined_trip_ids': <String>[],
              },
            });
          }
          return _jsonResponse({
            'status': 'success',
            'data': <String, dynamic>{},
          });
        });

        await tester.pumpWidget(
          MaterialApp(
            home: SavedPlacesScreen(
              initialTabIndex: 1,
              initialLoading: false,
              initialOfflineMode: false,
              berandaRefreshClock: () => fakeNow,
            ),
          ),
        );
        await tester.pump();
        expect(getTripsCount, 1);

        // Notification arrives while the initial GET is still pending.
        trips = <Map<String, dynamic>>[
          _tripJson(
            id: 'st-inflight-1',
            title: 'Trip In-Flight',
            status: 'APPROVED',
          ),
        ];
        OrganizerNotificationBridge.emit(
          tripId: 'st-inflight-1',
          tripTitle: 'Trip In-Flight',
          approved: true,
        );
        await tester.pump();

        // No parallel duplicate request while the first is in flight.
        expect(getTripsCount, 1);

        firstResponse.complete(
          _jsonResponse({
            'status': 'success',
            'data': {
              'trips': <Map<String, dynamic>>[
                _tripJson(id: 'st-inflight-1', title: 'Trip In-Flight'),
              ],
              'joined_trip_ids': <String>[],
            },
          }),
        );
        await tester.pumpAndSettle();

        expect(getTripsCount, 2);
        expect(find.text('Menunggu Admin'), findsNothing);
        expect(
          find.textContaining(
            'Langkah 4: Pengajuan sedang ditinjau Admin WISGO',
          ),
          findsNothing,
        );
        expect(find.text('Terverifikasi ✓'), findsOneWidget);
      },
    );

    testWidgets(
      'rapid Trip Go tab switches within cooldown send only one request, then refresh after cooldown',
      (tester) async {
        authenticateHost();
        DateTime fakeNow = DateTime(2026, 12, 1, 8, 0, 0);
        var trips = <Map<String, dynamic>>[
          _tripJson(id: 'st-throttle-1', title: 'Trip Throttle'),
        ];
        var getTripsCount = 0;

        ApiClient.testHttpClient = buildTripsClient(
          tripsProvider: () => trips,
          onGetTrips: () => getTripsCount++,
        );

        await pumpScreen(tester, clock: () => fakeNow);
        expect(getTripsCount, 1);

        fakeNow = fakeNow.add(const Duration(seconds: 4));
        await tapNav(tester, 'Beranda');
        await tapNav(tester, 'Trip Go');
        await tapNav(tester, 'Beranda');
        await tapNav(tester, 'Trip Go');
        expect(getTripsCount, 1);

        fakeNow = fakeNow.add(const Duration(seconds: 12));
        trips = <Map<String, dynamic>>[
          _tripJson(
            id: 'st-throttle-1',
            title: 'Trip Throttle',
            status: 'APPROVED',
          ),
        ];
        await tapNav(tester, 'Beranda');
        await tapNav(tester, 'Trip Go');

        expect(getTripsCount, 2);
        expect(find.text('Menunggu Admin'), findsNothing);
      },
    );

    testWidgets(
      'rejected trip renders admin rejection reason and no pending banner',
      (tester) async {
        authenticateHost();
        final fakeNow = DateTime(2026, 12, 1, 8, 0, 0);
        final trips = <Map<String, dynamic>>[
          _tripJson(
            id: 'st-rejected-1',
            title: 'Trip Ditolak',
            status: 'REJECTED',
            rejectionReason: 'Foto KTP buram dan lisensi belum terbaca',
          ),
        ];
        var getTripsCount = 0;

        ApiClient.testHttpClient = buildTripsClient(
          tripsProvider: () => trips,
          onGetTrips: () => getTripsCount++,
        );

        await pumpScreen(tester, clock: () => fakeNow);
        expect(getTripsCount, 1);

        expect(
          find.textContaining(
            'Ditolak Admin: Foto KTP buram dan lisensi belum terbaca',
          ),
          findsOneWidget,
        );
        expect(find.text('Ditolak Admin'), findsOneWidget);
        expect(find.text('Menunggu Admin'), findsNothing);
        expect(
          find.textContaining(
            'Langkah 4: Pengajuan sedang ditinjau Admin WISGO',
          ),
          findsNothing,
        );
      },
    );

    testWidgets(
      'OpenTripOrganizerHubSheet reacts to listenable status updates without rebuilding with stale snapshot',
      (tester) async {
        authenticateHost();
        await tester.binding.setSurfaceSize(const Size(430, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final pendingTrip = _tripItem(id: 'st-hub-1', title: 'Trip Hub Reaktif');
        final approvedTrip = _tripItem(
          id: 'st-hub-1',
          title: 'Trip Hub Reaktif',
          status: 'APPROVED',
        );
        final staleSnapshot = <OpenTripItem>[pendingTrip];
        final notifier = ValueNotifier<List<OpenTripItem>>(
          <OpenTripItem>[pendingTrip],
        );
        addTearDown(notifier.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: OpenTripOrganizerHubSheet(
                allTrips: staleSnapshot,
                allTripsListenable: notifier,
                isOfflineMode: false,
                onTripCreated: (_) {},
                onTripsChanged: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Menunggu Verifikasi Admin'), findsOneWidget);
        expect(find.text('Menunggu Admin'), findsOneWidget);
        expect(find.text('Penyelenggara Terverifikasi ✓'), findsNothing);

        notifier.value = <OpenTripItem>[approvedTrip];
        await tester.pumpAndSettle();

        expect(find.text('Penyelenggara Terverifikasi ✓'), findsOneWidget);
        expect(find.text('Disetujui ✓'), findsOneWidget);
        expect(find.text('Menunggu Verifikasi Admin'), findsNothing);
        expect(find.text('Menunggu Admin'), findsNothing);
      },
    );
  });
}
