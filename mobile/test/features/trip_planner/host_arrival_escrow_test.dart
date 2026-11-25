import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/features/trip_planner/models/open_trip_model.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/open_trip_card.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/open_trip_payment_sheet.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/trip_planner_detail_sheet.dart';

const String _sampleTinyPngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aW1sAAAAASUVORK5CYII=';
const String _sampleTinyPngDataUri = 'data:image/png;base64,$_sampleTinyPngBase64';

OpenTripItem _buildArrivalTestTrip({
  String hostUserId = 'host-arrival-01',
  List<OpenTripPaymentItem>? escrowPayments,
  OpenTripArrivalReport? arrivalReport,
}) {
  return OpenTripItem(
    id: 'trip-arrival-01',
    hostUserId: hostUserId,
    isLive: false,
    title: 'Open Trip Pencairan GPS Harau',
    singleDestination: 'Lembah Harau',
    coverUrl: 'https://example.com/harau.jpg',
    departureDate: 'Sabtu, 28 Nov 2026',
    returnDate: 'Minggu, 29 Nov 2026',
    departureTime: '06.00 WIB',
    duration: '1 Hari (Day Trip)',
    meetingPointName: 'Gerbang Lembah Harau',
    meetingPointAddress: 'Kab. Lima Puluh Kota',
    meetingPointLat: -0.1132,
    meetingPointLng: 100.6721,
    googleMapsUrl: 'https://maps.google.com/?q=-0.1132,100.6721',
    pricePerPerson: 150000,
    quotaMax: 10,
    quotaFilled: 2,
    organizer: const VerifiedOrganizer(
      id: 'org-arrival-01',
      name: 'Rahmat Hidayat',
      licenseNumber: 'HPI-SB-009',
      phone: '08127578953',
      organizationName: 'Komunitas Pemandu Harau',
    ),
    offlineRules: const [
      OfflineTripRule(
        title: 'Toleransi 15 Menit',
        ruleDescription: 'Hadir tepat waktu di titik kumpul.',
        iconCode: 'schedule',
      ),
    ],
    itinerary: [
      TripItineraryStep(
        id: 'rd-arr-1',
        time: '07.00 - 08.00 WIB',
        activity: 'Kumpul di Gerbang Harau',
        location: 'Gerbang Lembah Harau',
        notes: 'Presensi dan verifikasi kehadiran Host.',
        status: 'Akan Datang',
        icon: Icons.flag_rounded,
      ),
    ],
    escrowPayments: escrowPayments,
    arrivalReport: arrivalReport,
    readinessChecklist: [
      TripReadinessItem(
        id: 'r-arr-1',
        title: 'Transportasi',
        description: 'Armada siap',
        isDone: true,
        category: 'Transportasi',
      ),
    ],
    jobdeskList: [
      TripJobdeskItem(
        id: 'j-arr-1',
        roleTitle: 'Host',
        picName: 'Rahmat Hidayat',
        picRole: 'Penyelenggara',
        tasks: ['Koordinasi di titik kumpul'],
        status: 'Siap',
        icon: Icons.person_pin_circle_rounded,
      ),
    ],
    packingList: [
      TripPackingItem(
        id: 'p-arr-1',
        category: 'Pakaian & Alas Kaki',
        itemName: 'Sepatu Nyaman',
        isPacked: false,
      ),
    ],
    messages: [
      TripChatMessage(
        id: 'm-arr-1',
        senderName: 'Host Harau',
        senderRole: 'Host',
        message: 'Sampai jumpa di lokasi!',
        timestamp: '06.00 WIB',
      ),
    ],
    whatsappGroupLink: 'https://chat.whatsapp.com/test',
  );
}

void main() {
  group('Host Arrival GPS (<= 200m) + Participant Confirmation Escrow Release Tests', () {
    tearDown(() {
      ApiConfig.clearAuth();
    });

    testWidgets(
      '1. Host melihat btn_host_submit_arrival, bisa mengisi form & mengirim laporan GPS <= 200m -> muncul badge_host_waiting_participant_confirm (dan badge_host_escrow_released saat RELEASED)',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        ApiConfig.setAuthSession(
          token: 'jwt-host-arr',
          user: const UserProfile(
            id: 'host-arrival-01',
            phoneNumber: '08127578953',
            fullName: 'Rahmat Hidayat',
          ),
        );

        final payments = [
          OpenTripPaymentItem(
            id: 'pay-arr-1',
            bookingCode: 'WISGO-OT-3001',
            tripId: 'trip-arrival-01',
            userId: 'peserta-arr-1',
            fullName: 'Siti Rahma',
            seats: 1,
            amount: 150000,
            status: 'ESCROW_LOCKED',
            qrTicketCode: 'WISGO-QR-TRIP-ARRIVAL-01-WISGO-OT-3001',
          ),
          OpenTripPaymentItem(
            id: 'pay-arr-2',
            bookingCode: 'WISGO-OT-3002',
            tripId: 'trip-arrival-01',
            userId: 'peserta-arr-2',
            fullName: 'Budi Santoso',
            seats: 2,
            amount: 300000,
            status: 'ESCROW_LOCKED',
            qrTicketCode: 'WISGO-QR-TRIP-ARRIVAL-01-WISGO-OT-3002',
          ),
        ];

        final trip = _buildArrivalTestTrip(
          hostUserId: 'host-arrival-01',
          escrowPayments: payments,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TripPlannerDetailSheet(
                trip: trip,
                isJoined: false,
                onPickArrivalPhoto: (_) async => XFile.fromData(
                  base64Decode(_sampleTinyPngBase64),
                  name: 'foto_gerbang_harau.png',
                  mimeType: 'image/png',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('section_host_escrow_panel')), findsOneWidget);
        final submitBtn = find.byKey(const Key('btn_host_submit_arrival'));
        expect(submitBtn, findsOneWidget);

        await tester.tap(submitBtn);
        await tester.pumpAndSettle();

        // Uji tombol cepat luar radius > 200m lalu kembali ke lokasi destinasi <= 200m
        await tester.tap(find.byKey(const Key('btn_use_far_gps')));
        await tester.pumpAndSettle();
        expect(find.text('-0.103200'), findsOneWidget);

        await tester.tap(find.byKey(const Key('btn_use_dest_gps')));
        await tester.pumpAndSettle();
        expect(find.text('-0.113200'), findsOneWidget);

        // Input URL manual sudah diganti pemilih foto perangkat (Galeri & Kamera)
        expect(find.byKey(const Key('input_host_arrival_photo')), findsNothing);
        expect(find.byKey(const Key('btn_pick_host_photo_gallery')), findsOneWidget);
        expect(find.byKey(const Key('btn_pick_host_photo_camera')), findsOneWidget);

        await tester.tap(find.byKey(const Key('btn_pick_host_photo_gallery')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('preview_host_arrival_photo')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('preview_host_arrival_photo')),
            matching: find.byType(Image),
          ),
          findsOneWidget,
        );
        expect(find.byKey(const Key('btn_clear_host_photo')), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('input_host_arrival_notes')),
          'Host sudah stanby di gerbang utama Harau.',
        );

        await tester.tap(find.byKey(const Key('btn_confirm_send_host_arrival')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('badge_host_waiting_participant_confirm')),
          findsOneWidget,
        );
        expect(trip.arrivalReport?.photoUrl, startsWith('data:image/png;base64,'));
        expect(
          find.descendant(
            of: find.byKey(const Key('badge_host_waiting_participant_confirm')),
            matching: find.byType(Image),
          ),
          findsOneWidget,
        );
        expect(find.text('Menunggu Konfirmasi Min. 1 Peserta'), findsOneWidget);
        expect(find.text('Host sudah stanby di gerbang utama Harau.'), findsOneWidget);
        expect(find.text('Perbarui Laporan'), findsOneWidget);

        // Simulasi setelah peserta mengonfirmasi -> status RELEASED
        final releasedTrip = _buildArrivalTestTrip(
          hostUserId: 'host-arrival-01',
          escrowPayments: payments.map((p) {
            return OpenTripPaymentItem(
              id: p.id,
              bookingCode: p.bookingCode,
              tripId: p.tripId,
              userId: p.userId,
              fullName: p.fullName,
              seats: p.seats,
              amount: p.amount,
              status: 'RELEASED',
              qrTicketCode: p.qrTicketCode,
            );
          }).toList(),
          arrivalReport: OpenTripArrivalReport(
            tripId: 'trip-arrival-01',
            hostUserId: 'host-arrival-01',
            latitude: -0.1132,
            longitude: 100.6721,
            distanceMeters: 12,
            notes: 'Host sudah stanby di gerbang utama Harau.',
            status: 'RELEASED',
            confirmedByUserId: 'peserta-arr-1',
            confirmedByName: 'Siti Rahma',
            releasedAmount: 450000,
            releasedCount: 2,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TripPlannerDetailSheet(trip: releasedTrip, isJoined: false),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('badge_host_escrow_released')), findsOneWidget);
        expect(find.text('100% Dana Escrow Cair ke Host'), findsOneWidget);
        expect(find.textContaining('Rp 450.000'), findsWidgets);
        expect(find.textContaining('Siti Rahma'), findsWidgets);
      },
    );

    testWidgets(
      '2. Peserta ESCROW_LOCKED melihat tombol konfirmasi di Tab Rundown & Modal E-Ticket; saat ditekan status menjadi RELEASED dan tombol Refund hilang',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        ApiConfig.setAuthSession(
          token: 'jwt-peserta-arr-1',
          user: const UserProfile(
            id: 'peserta-arr-1',
            phoneNumber: '081300001111',
            fullName: 'Siti Rahma',
          ),
        );

        // A. Tab Rundown (TripPlannerDetailSheet)
        final payment1 = OpenTripPaymentItem(
          id: 'pay-arr-1',
          bookingCode: 'WISGO-OT-3001',
          tripId: 'trip-arrival-01',
          userId: 'peserta-arr-1',
          fullName: 'Siti Rahma',
          seats: 1,
          amount: 150000,
          status: 'ESCROW_LOCKED',
          qrTicketCode: 'WISGO-QR-TRIP-ARRIVAL-01-WISGO-OT-3001',
        );
        final payment2 = OpenTripPaymentItem(
          id: 'pay-arr-2',
          bookingCode: 'WISGO-OT-3002',
          tripId: 'trip-arrival-01',
          userId: 'peserta-arr-2',
          fullName: 'Budi Santoso',
          seats: 2,
          amount: 300000,
          status: 'ESCROW_LOCKED',
          qrTicketCode: 'WISGO-QR-TRIP-ARRIVAL-01-WISGO-OT-3002',
        );
        final report1 = OpenTripArrivalReport(
          tripId: 'trip-arrival-01',
          hostUserId: 'host-arrival-01',
          latitude: -0.1132,
          longitude: 100.6721,
          distanceMeters: 25,
          notes: 'Sudah di titik kumpul gerbang.',
          photoUrl: _sampleTinyPngDataUri,
          status: 'PENDING_PARTICIPANT_CONFIRM',
        );
        final tripTab = _buildArrivalTestTrip(
          hostUserId: 'host-arrival-01',
          escrowPayments: [payment1, payment2],
          arrivalReport: report1,
        );

        bool callbackFiredTab = false;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TripPlannerDetailSheet(
                trip: tripTab,
                isJoined: true,
                userPayment: payment1,
                onEscrowReleased: () => callbackFiredTab = true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('section_participant_confirm_arrival')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('section_participant_confirm_arrival')),
            matching: find.byType(Image),
          ),
          findsOneWidget,
        );
        final confirmTabBtn = find.byKey(const Key('btn_participant_confirm_host_arrival'));
        expect(confirmTabBtn, findsOneWidget);

        await tester.tap(confirmTabBtn);
        await tester.pumpAndSettle();

        expect(callbackFiredTab, isTrue);
        expect(report1.status, 'RELEASED');
        expect(payment1.status, 'RELEASED');
        expect(payment2.status, 'RELEASED');
        expect(find.byKey(const Key('section_participant_confirm_arrival')), findsNothing);
        expect(
          find.text('Kehadiran Host dikonfirmasi! 100% dana Escrow telah dicairkan ke Host.'),
          findsOneWidget,
        );

        // B. Modal E-Ticket (OpenTripPaymentSheet)
        final eTicketPayment = OpenTripPaymentItem(
          id: 'pay-arr-3',
          bookingCode: 'WISGO-OT-3003',
          tripId: 'trip-arrival-01',
          userId: 'peserta-arr-1',
          fullName: 'Siti Rahma',
          seats: 1,
          amount: 150000,
          status: 'ESCROW_LOCKED',
          qrTicketCode: 'WISGO-QR-TRIP-ARRIVAL-01-WISGO-OT-3003',
        );
        final report2 = OpenTripArrivalReport(
          tripId: 'trip-arrival-01',
          hostUserId: 'host-arrival-01',
          latitude: -0.1132,
          longitude: 100.6721,
          distanceMeters: 18,
          notes: 'Host menunggu di pos tiket.',
          photoUrl: _sampleTinyPngDataUri,
          status: 'PENDING_PARTICIPANT_CONFIRM',
        );
        final tripTicket = _buildArrivalTestTrip(
          hostUserId: 'host-arrival-01',
          escrowPayments: [eTicketPayment],
          arrivalReport: report2,
        );

        bool callbackFiredTicket = false;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: OpenTripPaymentSheet(
                trip: tripTicket,
                isOfflineMode: true,
                existingPayment: eTicketPayment,
                initialArrivalReport: report2,
                onEscrowReleased: () => callbackFiredTicket = true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('ESCROW_LOCKED'), findsOneWidget);
        expect(find.byKey(const Key('btn_refund_open_trip_payment')), findsOneWidget);
        final confirmTicketBtn = find.byKey(const Key('btn_eticket_confirm_host_arrival'));
        expect(confirmTicketBtn, findsOneWidget);

        await tester.tap(confirmTicketBtn);
        await tester.pumpAndSettle();

        expect(callbackFiredTicket, isTrue);
        expect(eTicketPayment.status, 'RELEASED');
        expect(report2.status, 'RELEASED');
        expect(find.text('RELEASED · DANA CAIR'), findsOneWidget);
        expect(find.byKey(const Key('btn_eticket_confirm_host_arrival')), findsNothing);
        expect(find.byKey(const Key('btn_refund_open_trip_payment')), findsNothing);
      },
    );

    testWidgets(
      '3. Non-Peserta / Tamu tidak melihat tombol konfirmasi Host meskipun laporan Host berstatus PENDING_PARTICIPANT_CONFIRM',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final pendingReport = OpenTripArrivalReport(
          tripId: 'trip-arrival-01',
          hostUserId: 'host-arrival-01',
          latitude: -0.1132,
          longitude: 100.6721,
          distanceMeters: 15,
          notes: 'Host sudah tiba di titik kumpul.',
          status: 'PENDING_PARTICIPANT_CONFIRM',
        );
        final trip = _buildArrivalTestTrip(
          hostUserId: 'host-arrival-01',
          arrivalReport: pendingReport,
        );

        // A. Tamu (belum login)
        ApiConfig.clearAuth();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TripPlannerDetailSheet(
                trip: trip,
                isJoined: false,
                onPickArrivalPhoto: (_) async => XFile.fromData(
                  base64Decode(_sampleTinyPngBase64),
                  name: 'foto_gerbang_harau.png',
                  mimeType: 'image/png',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('section_participant_confirm_arrival')), findsNothing);
        expect(find.byKey(const Key('btn_participant_confirm_host_arrival')), findsNothing);

        // B. User login tetapi bukan peserta (isJoined: false & tidak punya payment ESCROW_LOCKED)
        ApiConfig.setAuthSession(
          token: 'jwt-non-peserta',
          user: const UserProfile(
            id: 'user-outsider-99',
            phoneNumber: '081355556666',
            fullName: 'Pengunjung Umum',
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TripPlannerDetailSheet(
                trip: trip,
                isJoined: false,
                onPickArrivalPhoto: (_) async => XFile.fromData(
                  base64Decode(_sampleTinyPngBase64),
                  name: 'foto_gerbang_harau.png',
                  mimeType: 'image/png',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('section_participant_confirm_arrival')), findsNothing);
        expect(find.byKey(const Key('btn_participant_confirm_host_arrival')), findsNothing);
      },
    );

    testWidgets(
      '4. OpenTripCard untuk Host menampilkan badge Trip Anda (Host) dan tombol Peserta & Dana (tanpa Daftar & Bayar), serta membuka modal HostEscrowSheet',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        ApiConfig.setAuthSession(
          token: 'jwt-host-card',
          user: const UserProfile(
            id: 'host-arrival-01',
            phoneNumber: '08127578953',
            fullName: 'Rahmat Hidayat',
          ),
        );

        final payment = OpenTripPaymentItem(
          id: 'pay-card-1',
          bookingCode: 'WISGO-OT-3001',
          tripId: 'trip-arrival-01',
          userId: 'peserta-arr-1',
          fullName: 'Siti Rahma',
          seats: 1,
          amount: 150000,
          paymentMethod: 'QRIS',
          status: 'ESCROW_LOCKED',
          qrTicketCode: 'WISGO-QR-TRIP-ARRIVAL-01-WISGO-OT-3001',
        );
        final trip = _buildArrivalTestTrip(
          hostUserId: 'host-arrival-01',
          escrowPayments: [payment],
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: OpenTripCard(
                  trip: trip,
                  isHost: true,
                  isOfflineMode: true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(Key('btn_join_open_trip_${trip.id}')), findsNothing);
        expect(find.text('Daftar & Bayar'), findsNothing);
        expect(find.byKey(Key('badge_host_open_trip_${trip.id}')), findsOneWidget);
        expect(find.text('Trip Anda (Host)'), findsOneWidget);

        final hostEscrowBtn = find.byKey(Key('btn_host_escrow_open_trip_${trip.id}'));
        expect(hostEscrowBtn, findsOneWidget);
        expect(find.text('Peserta & Dana'), findsOneWidget);
        expect(find.text('Trip Planner'), findsOneWidget);

        await tester.tap(hostEscrowBtn);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('sheet_host_escrow_modal')), findsOneWidget);
        expect(find.text('Peserta & Dana Escrow'), findsOneWidget);
        expect(find.byKey(const Key('section_host_escrow_panel')), findsOneWidget);
        expect(find.byKey(const Key('btn_host_submit_arrival')), findsOneWidget);
        expect(find.text('Siti Rahma'), findsOneWidget);
        expect(find.text('ESCROW_LOCKED'), findsOneWidget);
      },
    );
  });
}
