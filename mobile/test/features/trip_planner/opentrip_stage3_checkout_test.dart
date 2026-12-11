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
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/open_trip_card.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/open_trip_payment_sheet.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/trip_group_chat_sheet.dart';
import 'package:rancakin_mobile/features/trip_planner/services/trip_eticket_store.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiClient.testHttpClient = null;
    ApiConfig.clearAuth();
    TripETicketStore.instance.clear();
  });

  tearDown(() {
    ApiClient.testHttpClient = null;
    ApiConfig.clearAuth();
    TripETicketStore.instance.clear();
  });

  OpenTripItem buildLiveTrip({
    String id = 'srv-trip-1',
    int quotaFilled = 1,
  }) {
    return OpenTripItem(
      id: id,
      hostUserId: 'usr-host-10',
      destinationId: 'dest-stage3-harau',
      isLive: true,
      title: 'Eksplorasi Lembah Harau',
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
      quotaMax: 8,
      quotaFilled: quotaFilled,
      verificationStatus: TripVerificationStatus.approved,
      organizer: const VerifiedOrganizer(
        id: 'usr-host-10',
        name: 'Host Minang',
        licenseNumber: 'WISGO-01',
        ktpStatus: 'Terverifikasi',
        phone: '0812000000',
        organizationName: 'Komunitas WISGO',
      ),
      offlineRules: const [],
      itinerary: const [],
      readinessChecklist: const [],
      jobdeskList: const [],
      packingList: const [],
      messages: const [],
    );
  }

  group('Stage 3 — Join AuthGuard & 1-Step Atomic Checkout', () {
    testWidgets(
      'Guest tapping Daftar & Bayar on OpenTripCard triggers AuthGuardDialog',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final trip = buildLiveTrip();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: OpenTripCard(
                  trip: trip,
                  isOfflineMode: false,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final btn = find.text('Daftar & Bayar');
        await tester.ensureVisible(btn);
        await tester.tap(btn);
        await tester.pumpAndSettle();

        expect(find.byType(AuthGuardDialog), findsOneWidget);
        expect(find.byType(OpenTripPaymentSheet), findsNothing);
      },
    );

    testWidgets(
      '1-step checkout executes create then confirm atomically and saves server E-Ticket',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        ApiConfig.setAuthSession(
          token: 'jwt-stage3-user',
          user: const UserProfile(
            id: 'usr-p-99',
            phoneNumber: '628123456789',
            fullName: 'Siti Rahma',
            role: 'tourist',
            emergencyContactName: 'Ibu Rahma',
            emergencyContactPhone: '081277776666',
          ),
        );

        final callOrder = <String>[];
        Map<String, dynamic>? createBody;
        ApiClient.testHttpClient = MockClient((request) async {
          if (request.method == 'POST' &&
              request.url.path == '/api/v1/community/shared-trips/srv-trip-1/payments') {
            callOrder.add('create');
            createBody = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'Checkout dibuat',
                'data': {
                  'payment': {
                    'id': 'pay-555',
                    'status': 'PENDING_PAYMENT',
                    'payment_method': createBody!['payment_method'],
                  },
                },
              }),
              201,
            );
          }
          if (request.method == 'POST' &&
              request.url.path ==
                  '/api/v1/community/shared-trips/srv-trip-1/payments/pay-555/confirm') {
            callOrder.add('confirm');
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'Pembayaran terkonfirmasi',
                'data': {
                  'payment': {
                    'id': 'pay-555',
                    'status': 'ESCROW_LOCKED',
                    'qr_ticket_code': 'TKT-ESCROW-555',
                  },
                  'trip': {
                    'id': 'srv-trip-1',
                    'available_seats': 7,
                  },
                },
              }),
              200,
            );
          }
          return http.Response('{}', 404);
        });

        final trip = buildLiveTrip(id: 'srv-trip-1', quotaFilled: 1);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: OpenTripPaymentSheet(
                trip: trip,
                isOfflineMode: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('field_trip_emergency_phone')),
          '081299998888',
        );
        await tester.pumpAndSettle();

        final vaOption = find.text('Virtual Account');
        await tester.ensureVisible(vaOption);
        await tester.tap(vaOption);
        await tester.pumpAndSettle();

        await tester.tap(find.byType(Checkbox));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Bayar Sekarang'));
        await tester.pumpAndSettle();

        expect(callOrder, ['create', 'confirm']);
        expect(createBody, isNotNull);
        expect(createBody!['payment_method'], 'VIRTUAL_ACCOUNT');
        expect(createBody!['seats'], 1);

        expect(find.text('Pembayaran Berhasil'), findsOneWidget);
        expect(find.text('TKT-ESCROW-555'), findsOneWidget);
        expect(trip.isCurrentUserJoined, isTrue);
        expect(trip.isRegisteredAndPaid, isTrue);
        expect(trip.quotaFilled, 2);
        expect(TripETicketStore.instance.findByCode('TKT-ESCROW-555'), isNotNull);
      },
    );

    testWidgets(
      'Partial confirm 400 error keeps checkout open, displays error, and avoids local mutation',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        ApiConfig.setAuthSession(
          token: 'jwt-stage3-user',
          user: const UserProfile(
            id: 'usr-p-99',
            phoneNumber: '628123456789',
            fullName: 'Siti Rahma',
            role: 'tourist',
            emergencyContactName: 'Ibu Rahma',
            emergencyContactPhone: '081277776666',
          ),
        );

        ApiClient.testHttpClient = MockClient((request) async {
          if (request.method == 'POST' &&
              request.url.path == '/api/v1/community/shared-trips/srv-trip-2/payments') {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'data': {
                  'payment': {'id': 'pay-err-1', 'status': 'PENDING_PAYMENT'},
                },
              }),
              201,
            );
          }
          if (request.method == 'POST' &&
              request.url.path ==
                  '/api/v1/community/shared-trips/srv-trip-2/payments/pay-err-1/confirm') {
            return http.Response(
              jsonEncode({
                'status': 'error',
                'message': 'Kursi Open Trip baru saja habis',
              }),
              400,
            );
          }
          return http.Response('{}', 404);
        });

        final ticketsBefore = TripETicketStore.instance.tickets.length;
        final trip = buildLiveTrip(id: 'srv-trip-2', quotaFilled: 1);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: OpenTripPaymentSheet(
                trip: trip,
                isOfflineMode: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byType(Checkbox));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Bayar Sekarang'));
        await tester.pumpAndSettle();

        expect(find.text('Pembayaran Berhasil'), findsNothing);
        expect(find.byKey(const Key('open_trip_payment_error_banner')), findsOneWidget);
        expect(find.text('Kursi Open Trip baru saja habis'), findsOneWidget);
        expect(trip.isCurrentUserJoined, isFalse);
        expect(trip.isRegisteredAndPaid, isFalse);
        expect(trip.quotaFilled, 1);
        expect(TripETicketStore.instance.tickets.length, ticketsBefore);
      },
    );

    testWidgets(
      'Validation error renders inline inside modal sheet (not behind SnackBar) and clears on edit',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final trip = buildLiveTrip(id: 'srv-trip-inline', quotaFilled: 1);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: ctx,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (_) => OpenTripPaymentSheet(
                      trip: trip,
                      isOfflineMode: true,
                    ),
                  ),
                  child: const Text('Buka Modal'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Buka Modal'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('field_trip_participant_name')),
          'Ab',
        );
        await tester.tap(find.byType(Checkbox));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bayar Sekarang'));
        await tester.pumpAndSettle();

        expect(find.byType(SnackBar), findsNothing);
        expect(
          find.byKey(const Key('open_trip_payment_error_banner')),
          findsOneWidget,
        );
        expect(
          find.textContaining('Nama lengkap peserta wajib diisi minimal 3 karakter'),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(const Key('field_trip_participant_name')),
          'Abdi Minang',
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('open_trip_payment_error_banner')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'Guest tapping Grup Chat triggers AuthGuardDialog (not Daftar & Bayar paywall), and TripETicketStore.clear() wipes session tickets',
      (tester) async {
        final trip = buildLiveTrip(id: 'srv-trip-chat-guest');
        var calledDaftarBayar = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () => openTripGroupChatGuarded(
                    ctx,
                    trip: trip,
                    onProceedToDaftarAndBayar: () => calledDaftarBayar = true,
                  ),
                  child: const Text('Buka Chat'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Buka Chat'));
        await tester.pumpAndSettle();

        expect(find.byType(AuthGuardDialog), findsOneWidget);
        expect(find.textContaining('Grup Chat Khusus Peserta Terdaftar'), findsNothing);
        expect(calledDaftarBayar, isFalse);

        // Verify contact_wa tidak jatuh ke nomor dummy hardcoded & TripETicketStore.clear() bekerja
        final parsed = OpenTripItem.fromBackendJson({
          'id': 'st-no-wa',
          'title': 'Trip Tanpa WA',
          'destination_route': 'Harau',
          'available_seats': 4,
          'cost_per_person': 100000,
        });
        expect(parsed.contactWa, isEmpty);

        TripETicketStore.instance.addTicket(
          TripETicket(
            bookingCode: 'WG-CLEAR-01',
            tripId: 'st-no-wa',
            tripTitle: 'Trip Tanpa WA',
            singleDestination: 'Harau',
            category: 'Alam',
            departureDate: '12 Des 2026',
            departureTime: '07.00 WIB',
            duration: '1 Hari',
            meetingPointName: 'Harau',
            meetingPointAddress: 'Sumbar',
            organizerName: 'Host',
            organizerPhone: '',
            participantCount: 1,
            totalAmount: 100000,
            paymentMethod: 'QRIS',
            issuedAt: DateTime.now(),
          ),
          notify: false,
        );
        expect(TripETicketStore.instance.tickets, isNotEmpty);
        TripETicketStore.instance.clear();
        expect(TripETicketStore.instance.tickets, isEmpty);
      },
    );
  });
}
