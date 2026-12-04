import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_client.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/features/fair_price/data/models/fair_price_tariff_model.dart';
import 'package:rancakin_mobile/features/saved/presentation/screens/saved_places_screen.dart';
import 'package:rancakin_mobile/features/trip_planner/models/open_trip_model.dart';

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

  group('Stage 1 — Open Trip Live Discovery, Categories & Destination Lookup', () {
    test(
      'resolveTripDestination uses live destination catalog before static fallback',
      () {
        final template = kAllSumbarDestinations.first;
        final liveCatalog = <SavedDestinationModel>[
          SavedDestinationModel(
            id: 'dest-live-999',
            baroIndex: 99,
            region: 'Kab. Solok',
            subRegion: 'Gunung Talang',
            natureType: 'Alam & Geopark',
            categoryTag: 'Alam',
            title: 'Air Terjun Kembar Nagari',
            distance: '12.4 km',
            distanceKm: 12.4,
            duration: '30 mnt',
            terrainNote: 'Akses jalan beraspal',
            imageUrl: 'https://example.com/kembar.jpg',
            perdaRef: 'Perda Solok',
            rating: 4.8,
            reviewsCount: 5,
            facilities: const <String>[],
            reviews: template.reviews,
            denahPoints: template.denahPoints,
            verticalFees: template.verticalFees,
            calcRates: template.calcRates,
            tariffs: template.tariffs,
          ),
        ];

        final resolvedLive = resolveTripDestination(
          'Air Terjun Kembar Nagari',
          liveCatalog,
        );
        expect(resolvedLive.id, 'dest-live-999');

        final resolvedEmpty = resolveTripDestination(
          'Destinasi Tidak Dikenal XYZ',
          const <SavedDestinationModel>[],
        );
        expect(resolvedEmpty.id, kAllSumbarDestinations.first.id);
      },
    );

    test(
      'OpenTripItem.fromBackendJson maps joined_trip_ids and isCreatedByCurrentUser',
      () {
        final joinedTrip = OpenTripItem.fromBackendJson(
          {
            'id': 'st-live-1',
            'user_id': 'usr-other-host',
            'title': 'Jelajah Rimba Harau',
            'destination_route': 'Lembah Harau',
            'available_seats': 5,
            'cost_per_person': 120000,
          },
          joinedTripIds: const {'st-live-1'},
          currentUserId: 'usr-peserta-1',
        );
        expect(joinedTrip.isCurrentUserJoined, isTrue);
        expect(joinedTrip.isRegisteredAndPaid, isTrue);
        expect(joinedTrip.isCreatedByCurrentUser, isFalse);

        final hostTrip = OpenTripItem.fromBackendJson(
          {
            'id': 'st-live-2',
            'user_id': 'usr-peserta-1',
            'title': 'Trip Saya Sendiri',
            'destination_route': 'Danau Maninjau',
            'available_seats': 4,
            'cost_per_person': 95000,
          },
          joinedTripIds: const <String>{},
          currentUserId: 'usr-peserta-1',
        );
        expect(hostTrip.isCreatedByCurrentUser, isTrue);
        expect(hostTrip.isCurrentUserJoined, isFalse);
      },
    );

    testWidgets(
      'SavedPlacesScreen Trip Go renders live trips, dynamic categories, RefreshIndicator, and joined badge',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 932));
        ApiConfig.setAuthSession(
          token: 'jwt-stage1-user',
          user: const UserProfile(
            id: 'usr-p1',
            phoneNumber: '628127578953',
            fullName: 'Peserta Stage 1',
            role: 'tourist',
          ),
        );

        ApiClient.testHttpClient = MockClient((request) async {
          if (request.method == 'GET' &&
              request.url.path == '/api/v1/community/categories' &&
              request.url.queryParameters['module_type'] == 'destination') {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'data': {
                  'categories': [
                    {'id': 'cat-eko', 'name': 'Ekowisata Nagari'},
                    {'id': 'cat-alam', 'name': 'Alam & Geopark'},
                  ],
                },
              }),
              200,
            );
          }
          if (request.method == 'GET' &&
              request.url.path == '/api/v1/community/shared-trips') {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'data': {
                  'trips': [
                    {
                      'id': 'st-stage1',
                      'user_id': 'usr-host-7',
                      'title': 'Susur Ngarai Sianok Pagi',
                      'destination_route': 'Ngarai Sianok',
                      'category': 'Ekowisata Nagari',
                      'available_seats': 6,
                      'cost_per_person': 85000,
                    },
                  ],
                  'joined_trip_ids': ['st-stage1'],
                },
              }),
              200,
            );
          }
          return http.Response(
            jsonEncode({'status': 'success', 'data': <String, dynamic>{}}),
            200,
          );
        });

        await tester.pumpWidget(
          const MaterialApp(
            home: SavedPlacesScreen(
              initialTabIndex: 1,
              initialLoading: false,
              initialOfflineMode: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(RefreshIndicator), findsOneWidget);
        expect(find.text('Ekowisata Nagari'), findsWidgets);
        expect(find.text('Susur Ngarai Sianok Pagi'), findsOneWidget);
        expect(find.text('Terdaftar ✓'), findsOneWidget);
      },
    );
  });
}
