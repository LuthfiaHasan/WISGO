import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_client.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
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
    final step3Fields = find.byType(TextField);
    await tester.enterText(step3Fields.at(0), '5 tahun pemandu bersertifikat');
    await tester.enterText(step3Fields.at(2), '125000');
    await tester.enterText(step3Fields.at(3), '8');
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

        Map<String, dynamic>? capturedRundownBody;
        ApiClient.testHttpClient = MockClient((request) async {
          if (request.method == 'POST' &&
              request.url.path == '/api/v1/community/shared-trips') {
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

        expect(capturedRundownBody, isNotNull);
        final list = capturedRundownBody!['rundown'] as List<dynamic>;
        expect(list.length, greaterThanOrEqualTo(4));
        expect(
          (list.first as Map<String, dynamic>)['activity'],
          contains('Kumpul di Meeting Point'),
        );
      },
    );
  });
}
