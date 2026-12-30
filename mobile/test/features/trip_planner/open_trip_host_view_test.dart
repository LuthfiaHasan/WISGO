import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_client.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/features/trip_planner/models/open_trip_model.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/open_trip_detail_sheet.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/open_trip_organizer_hub_sheet.dart';

void main() {
  tearDown(() {
    ApiClient.testHttpClient = null;
    ApiConfig.clearAuth();
  });

  OpenTripItem buildTrip({required String hostId}) {
    return OpenTripItem.fromBackendJson(
      {
        'id': 'st-host-view-1',
        'user_id': hostId,
        'title': 'Jelajah Harau Weekend',
        'category': 'Alam & Geopark',
        'destination_id': 'dest-001',
        'destination_route': 'Padang → Harau',
        'departure_date': '2026-12-30T07:00:00Z',
        'price_per_person': 150000,
        'quota_max': 10,
        'quota_filled': 4,
        'available_seats': 6,
        'verification_status': 'APPROVED',
        'host_name': 'Budi Host',
        'contact_wa': '6281200001111',
        'includes': ['Transport PP'],
        'excludes': ['Makan siang'],
      },
    );
  }

  Map<String, dynamic> buildDetailPayload({required bool isHostViewer}) {
    return {
      'status': 'success',
      'data': {
        'trip': {
          'id': 'st-host-view-1',
          'user_id': 'usr-host-1',
          'title': 'Jelajah Harau Weekend',
          'category': 'Alam & Geopark',
          'destination_id': 'dest-001',
          'destination_route': 'Padang → Harau',
          'departure_date': '2026-12-30T07:00:00Z',
          'price_per_person': 150000,
          'quota_max': 10,
          'quota_filled': 4,
          'available_seats': 6,
          'verification_status': 'APPROVED',
          'includes': ['Transport PP'],
          'excludes': ['Makan siang'],
        },
        'total_participants': 3,
        'participants': [
          {
            'user_id': 'usr-p1',
            'full_name': 'Siti Peserta',
            'phone_number': isHostViewer ? '6281211112222' : '',
            'emergency_contact': isHostViewer ? 'Ibu Siti (081299998888)' : '',
            'special_notes': isHostViewer ? 'Alergi kacang' : '',
            'payment_id': isHostViewer ? 'pay-1' : '',
            'payment_status': isHostViewer ? 'ESCROW_LOCKED' : '',
            'booking_code': isHostViewer ? 'TRIP-101' : '',
            'seat_count': 2,
            'total_paid': isHostViewer ? 300000 : 0,
            'joined_at': '2026-12-20T08:00:00Z',
          },
          {
            'user_id': 'usr-p2',
            'full_name': 'Andi Cair',
            'phone_number': isHostViewer ? '6281233334444' : '',
            'payment_id': isHostViewer ? 'pay-2' : '',
            'payment_status': isHostViewer ? 'RELEASED' : '',
            'booking_code': isHostViewer ? 'TRIP-102' : '',
            'seat_count': 1,
            'total_paid': isHostViewer ? 150000 : 0,
            'joined_at': '2026-12-21T08:00:00Z',
          },
          {
            'user_id': 'usr-p3',
            'full_name': 'Raka Belum Bayar',
            'phone_number': '',
            'payment_id': '',
            'payment_status': '',
            'booking_code': '',
            'seat_count': 1,
            'total_paid': 0,
            'joined_at': '2026-12-22T08:00:00Z',
          },
        ],
      },
    };
  }

  testWidgets('Host sees summary card, payment statuses, and single specialNotes',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    ApiConfig.setAuthSession(
      token: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ1c3ItaG9zdC0xIn0.abcdefghijklmnopqrstuvwxyz0123456789ABCDEF',
      user: const UserProfile(
        id: 'usr-host-1',
        phoneNumber: '6281200001111',
        fullName: 'Budi Host',
        role: 'tourist',
        isProfileComplete: true,
      ),
    );

    ApiClient.testHttpClient = MockClient((req) async {
      return http.Response(
        jsonEncode(buildDetailPayload(isHostViewer: true)),
        200,
        headers: const {'content-type': 'application/json; charset=utf-8'},
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        home: OpenTripDetailSheet(trip: buildTrip(hostId: 'usr-host-1')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('host_summary_card')), findsOneWidget);
    expect(find.text('RINGKASAN HOST'), findsOneWidget);
    expect(find.text('3 org'), findsOneWidget);
    expect(find.text('2 org'), findsOneWidget);
    expect(find.text('Rp 300.000'), findsOneWidget);
    expect(find.text('6 kursi'), findsOneWidget);

    // Status pembayaran jelas di tiap peserta
    expect(find.text('Dana Terkunci'), findsOneWidget);
    expect(find.text('Sudah Cair'), findsOneWidget);
    expect(find.text('Belum Bayar'), findsOneWidget);

    // Catatan tidak lagi duplikat
    expect(find.text('Catatan: Alergi kacang'), findsOneWidget);
    expect(find.text('HP / WA: 6281211112222'), findsOneWidget);

    // Seksi Deskripsi & Fasilitas tetap terbuka di bawah daftar peserta
    expect(find.text('Deskripsi & Kondisi Nyata Destinasi'), findsOneWidget);
    expect(find.text('Detail Fasilitas & Layanan'), findsOneWidget);
  });

  testWidgets('Non-host participant does NOT see host summary or payment statuses',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    ApiConfig.setAuthSession(
      token: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ1c3Itb3RoZXIifQ.abcdefghijklmnopqrstuvwxyz0123456789ABCDEF',
      user: const UserProfile(
        id: 'usr-other',
        phoneNumber: '6281277776666',
        fullName: 'Penjelajah Lain',
        role: 'tourist',
        isProfileComplete: true,
      ),
    );

    ApiClient.testHttpClient = MockClient((req) async {
      return http.Response(
        jsonEncode(buildDetailPayload(isHostViewer: false)),
        200,
        headers: const {'content-type': 'application/json; charset=utf-8'},
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        home: OpenTripDetailSheet(trip: buildTrip(hostId: 'usr-host-1')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('host_summary_card')), findsNothing);
    expect(find.text('RINGKASAN HOST'), findsNothing);
    expect(find.textContaining('Daftar Peserta Bergabung'), findsNothing);
    expect(find.text('Dana Terkunci'), findsNothing);
    expect(find.text('HP / WA: 6281211112222'), findsNothing);
    expect(find.textContaining('Alergi kacang'), findsNothing);
  });

  testWidgets('Organizer hub approved card shows compact escrow and paid chips',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    ApiConfig.setAuthSession(
      token: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ1c3ItaG9zdC0xIn0.abcdefghijklmnopqrstuvwxyz0123456789ABCDEF',
      user: const UserProfile(
        id: 'usr-host-1',
        phoneNumber: '6281200001111',
        fullName: 'Budi Host',
        role: 'tourist',
        isProfileComplete: true,
      ),
    );

    final trip = buildTrip(hostId: 'usr-host-1')
      ..participantCount = 2
      ..participants.addAll([
        OpenTripParticipant(
          userId: 'usr-p1',
          fullName: 'Siti',
          phoneNumber: '6281211112222',
          paymentStatus: 'ESCROW_LOCKED',
          totalPaid: 300000,
          joinedAt: 'Hari ini',
        ),
        OpenTripParticipant(
          userId: 'usr-p2',
          fullName: 'Raka',
          phoneNumber: '',
          paymentStatus: '',
          totalPaid: 0,
          joinedAt: 'Hari ini',
        ),
      ]);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OpenTripOrganizerHubSheet(
            allTrips: [trip],
            onTripCreated: (_) {},
            onTripsChanged: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Terdaftar 2'), findsOneWidget);
    expect(find.text('Sisa 6 kursi'), findsOneWidget);
    expect(find.text('Bayar 1/2'), findsOneWidget);
    expect(find.text('Escrow Rp 300.000'), findsOneWidget);
  });

  testWidgets(
      'OpenTripDetailSheet refreshes verification banner live when admin notification fires',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    ApiConfig.setAuthSession(
      token: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ1c3ItaG9zdC0xIn0.abcdefghijklmnopqrstuvwxyz0123456789ABCDEF',
      user: const UserProfile(
        id: 'usr-host-1',
        phoneNumber: '6281200001111',
        fullName: 'Budi Host',
        role: 'tourist',
        isProfileComplete: true,
      ),
    );

    String status = 'PENDING_ADMIN';
    ApiClient.testHttpClient = MockClient((req) async {
      return http.Response(
        jsonEncode({
          'status': 'success',
          'data': {
            'trip': {
              'id': 'st-host-view-1',
              'user_id': 'usr-host-1',
              'title': 'Jelajah Harau Weekend',
              'category': 'Alam & Geopark',
              'destination_id': 'dest-001',
              'destination_route': 'Padang → Harau',
              'departure_date': '2026-12-30T07:00:00Z',
              'price_per_person': 150000,
              'quota_max': 10,
              'quota_filled': 0,
              'available_seats': 10,
              'verification_status': status,
            },
            'total_participants': 0,
            'participants': <Map<String, dynamic>>[],
          },
        }),
        200,
        headers: const {'content-type': 'application/json; charset=utf-8'},
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        home: OpenTripDetailSheet(trip: buildTrip(hostId: 'usr-host-1')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Menunggu Verifikasi Admin WISGO'), findsOneWidget);

    // Simulasi admin menyetujui trip lalu sinyal verifikasi masuk saat sheet masih terbuka
    status = 'APPROVED';
    OrganizerNotificationBridge.emit(
      tripId: 'st-host-view-1',
      tripTitle: 'Jelajah Harau Weekend',
      approved: true,
    );
    await tester.pumpAndSettle();

    expect(find.text('Trip Tayang & Disetujui Admin ✓'), findsOneWidget);
    expect(find.text('Menunggu Verifikasi Admin WISGO'), findsNothing);
  });
}
