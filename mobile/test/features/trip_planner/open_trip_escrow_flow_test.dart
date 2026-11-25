import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/features/trip_planner/models/open_trip_model.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/open_trip_card.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/open_trip_payment_sheet.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/trip_planner_detail_sheet.dart';

OpenTripItem _buildEscrowTestTrip({
  String hostUserId = 'host-escrow-01',
  int quotaMax = 8,
  int quotaFilled = 3,
  List<OpenTripPaymentItem>? escrowPayments,
}) {
  return OpenTripItem(
    id: 'trip-escrow-01',
    hostUserId: hostUserId,
    isLive: false,
    title: 'Open Trip Escrow Lembah Harau',
    singleDestination: 'Lembah Harau',
    coverUrl: 'https://example.com/harau.jpg',
    departureDate: 'Sabtu, 28 Nov 2026',
    returnDate: 'Minggu, 29 Nov 2026',
    departureTime: '06.00 WIB',
    duration: '2 Hari 1 Malam',
    meetingPointName: 'Rest Area Simpang Harau',
    meetingPointAddress: 'Kab. Lima Puluh Kota',
    meetingPointLat: -0.1132,
    meetingPointLng: 100.6721,
    googleMapsUrl: 'https://maps.google.com/?q=-0.1132,100.6721',
    pricePerPerson: 135000,
    quotaMax: quotaMax,
    quotaFilled: quotaFilled,
    organizer: const VerifiedOrganizer(
      id: 'org-01',
      name: 'Rahmat Hidayat',
      licenseNumber: 'HPI-SB-001',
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
        id: 'rd-1',
        time: '06.00 - 07.00 WIB',
        activity: 'Kumpul & Briefing Rombongan',
        location: 'Rest Area Simpang Harau',
        notes: 'Presensi dan pembagian name-tag.',
        status: 'Akan Datang',
        icon: Icons.flag_rounded,
      ),
    ],
    escrowPayments: escrowPayments,
    readinessChecklist: [
      TripReadinessItem(
        id: 'r-1',
        title: 'Konfirmasi Transportasi',
        description: 'Hiace AC siap berangkat',
        isDone: true,
        category: 'Transportasi',
      ),
    ],
    jobdeskList: [
      TripJobdeskItem(
        id: 'j-1',
        roleTitle: 'Tour Leader',
        picName: 'Rahmat Hidayat',
        picRole: 'Penyelenggara',
        tasks: ['Koordinasi rombongan'],
        status: 'Siap',
        icon: Icons.person_pin_circle_rounded,
      ),
    ],
    packingList: [
      TripPackingItem(
        id: 'p-1',
        category: 'Pakaian & Alas Kaki',
        itemName: 'Jaket Windbreaker',
        isPacked: false,
      ),
    ],
    messages: [
      TripChatMessage(
        id: 'm-1',
        senderName: 'Host Harau',
        senderRole: 'Host',
        message: 'Selamat bergabung!',
        timestamp: '08.00 WIB',
      ),
    ],
    whatsappGroupLink: 'https://chat.whatsapp.com/test',
  );
}

void main() {
  group('Open Trip Escrow Payment, Refund & Host Validation Tests', () {
    tearDown(() {
      ApiConfig.clearAuth();
    });

    testWidgets(
      '1. Peserta melakukan 2-step checkout -> Konfirmasi Pembayaran (ESCROW_LOCKED & kuota berkurang) -> Refund (REFUNDED & kuota kembali)',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        ApiConfig.setAuthSession(
          token: 'jwt-peserta-escrow',
          user: const UserProfile(
            id: 'peserta-escrow-02',
            phoneNumber: '081399887766',
            fullName: 'Budi Wisatawan',
          ),
        );

        final trip = _buildEscrowTestTrip(quotaMax: 8, quotaFilled: 3);
        bool joinedCalled = false;
        bool refundCalled = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: OpenTripPaymentSheet(
                trip: trip,
                isOfflineMode: true,
                onJoinedSuccess: () => joinedCalled = true,
                onRefundSuccess: () => refundCalled = true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Pilih 2 kursi peserta
        await tester.tap(find.byKey(const Key('btn_increment_seats')));
        await tester.pumpAndSettle();
        expect(find.text('Bayar Rp 270.000 via Sistem WISGO'), findsOneWidget);

        // Step 1 -> klik Bayar Rp ... -> masuk ke Simulator Konfirmasi (kuota BELUM berkurang)
        final payBtn = find.textContaining('Bayar Rp');
        await tester.scrollUntilVisible(
          payBtn,
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(payBtn);
        await tester.pumpAndSettle();

        expect(trip.quotaFilled, 3);
        expect(joinedCalled, isFalse);
        expect(find.text('PENDING_PAYMENT'), findsOneWidget);

        // Step 2 -> klik Konfirmasi Pembayaran (Simulasi) -> ESCROW_LOCKED & kuota berkurang 2
        final confirmBtn = find.byKey(const Key('btn_confirm_escrow_payment'));
        expect(confirmBtn, findsOneWidget);
        await tester.tap(confirmBtn);
        await tester.pumpAndSettle();

        expect(joinedCalled, isTrue);
        expect(trip.quotaFilled, 5);
        expect(find.text('ESCROW_LOCKED'), findsOneWidget);
        expect(find.byKey(const Key('txt_escrow_qr_ticket')), findsOneWidget);

        // Step 3 -> klik Batalkan & Ajukan Refund -> dialog konfirmasi -> status REFUNDED & kuota pulih ke 3
        final refundBtn = find.byKey(const Key('btn_refund_open_trip_payment'));
        await tester.scrollUntilVisible(
          refundBtn,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(refundBtn);
        await tester.pumpAndSettle();

        expect(find.text('Batalkan & Ajukan Refund?'), findsOneWidget);
        await tester.tap(find.byKey(const Key('btn_confirm_refund_open_trip')));
        await tester.pumpAndSettle();

        expect(refundCalled, isTrue);
        expect(trip.quotaFilled, 3);
        expect(find.text('REFUNDED'), findsOneWidget);
        expect(find.byKey(const Key('btn_refund_open_trip_payment')), findsNothing);
      },
    );

    testWidgets(
      '2. Host melihat section_host_escrow_panel & dapat melapor kedatangan GPS (<= 200m) -> menunggu konfirmasi peserta, sedangkan Non-Host tidak melihatnya',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        // A. Non-Host (Peserta Terdaftar) -> TIDAK melihat section_host_escrow_panel
        ApiConfig.setAuthSession(
          token: 'jwt-nonhost',
          user: const UserProfile(
            id: 'peserta-002',
            phoneNumber: '081300001111',
            fullName: 'Siti Rahma',
          ),
        );

        final nonHostTrip = _buildEscrowTestTrip(hostUserId: 'host-escrow-01');
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TripPlannerDetailSheet(trip: nonHostTrip, isJoined: true),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('section_host_escrow_panel')), findsNothing);

        // B. Host (userId == hostUserId) -> melihat section_host_escrow_panel (kosong)
        ApiConfig.setAuthSession(
          token: 'jwt-host-escrow',
          user: const UserProfile(
            id: 'host-escrow-01',
            phoneNumber: '08127578953',
            fullName: 'Rahmat Hidayat',
          ),
        );

        final emptyHostTrip = _buildEscrowTestTrip(hostUserId: 'host-escrow-01');
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TripPlannerDetailSheet(trip: emptyHostTrip, isJoined: false),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('section_host_escrow_panel')), findsOneWidget);
        expect(find.text('Belum ada transaksi Escrow peserta.'), findsOneWidget);
        expect(find.byKey(const Key('btn_host_submit_arrival')), findsOneWidget);

        // C. Host dengan transaksi ESCROW_LOCKED -> ledger tampil & kirim laporan GPS <= 200m
        final payment = OpenTripPaymentItem(
          id: 'pay-001',
          bookingCode: 'WISGO-OT-1001',
          tripId: 'trip-escrow-01',
          userId: 'peserta-002',
          fullName: 'Siti Rahma',
          seats: 2,
          amount: 270000,
          paymentMethod: 'QRIS',
          status: 'ESCROW_LOCKED',
          qrTicketCode: 'WISGO-QR-TRIP-ESCROW-01-WISGO-OT-1001',
        );
        final hostTripWithPayment = _buildEscrowTestTrip(
          hostUserId: 'host-escrow-01',
          escrowPayments: [payment],
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TripPlannerDetailSheet(
                trip: hostTripWithPayment,
                isJoined: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('section_host_escrow_panel')), findsOneWidget);
        expect(find.text('Siti Rahma'), findsOneWidget);
        expect(find.text('ESCROW_LOCKED'), findsOneWidget);
        expect(find.byKey(const Key('btn_host_redeem_escrow_pay-001')), findsNothing);

        final submitArrivalBtn = find.byKey(const Key('btn_host_submit_arrival'));
        expect(submitArrivalBtn, findsOneWidget);
        await tester.tap(submitArrivalBtn);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('btn_use_dest_gps')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn_confirm_send_host_arrival')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('badge_host_waiting_participant_confirm')),
          findsOneWidget,
        );
        expect(find.text('Menunggu Konfirmasi Min. 1 Peserta'), findsOneWidget);
      },
    );

    testWidgets(
      '3. OpenTripCard peserta dengan userPayment menampilkan tombol "Lihat E-Ticket ✓" & membuka Struk E-Ticket QR (Refund tampil untuk ESCROW_LOCKED, tersembunyi + badge RELEASED · DANA CAIR untuk RELEASED)',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        ApiConfig.setAuthSession(
          token: 'jwt-peserta-relogin',
          user: const UserProfile(
            id: 'peserta-relogin-01',
            phoneNumber: '081377778888',
            fullName: 'Andi Wisatawan',
          ),
        );

        final trip = _buildEscrowTestTrip(quotaMax: 8, quotaFilled: 4);
        final lockedPayment = OpenTripPaymentItem(
          id: 'pay-locked-01',
          bookingCode: 'WISGO-OT-7701',
          tripId: trip.id,
          userId: 'peserta-relogin-01',
          fullName: 'Andi Wisatawan',
          seats: 2,
          amount: 270000,
          paymentMethod: 'QRIS',
          status: 'ESCROW_LOCKED',
          qrTicketCode: 'WISGO-QR-TRIP-ESCROW-01-WISGO-OT-7701',
        );

        // A. Status ESCROW_LOCKED -> tombol "Daftar & Bayar" hilang, diganti "Lihat E-Ticket ✓"
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: Builder(
                  builder: (ctx) => OpenTripCard(
                    trip: trip,
                    isJoined: true,
                    isOfflineMode: true,
                    userPayment: lockedPayment,
                    onViewETicket: () {
                      showModalBottomSheet(
                        context: ctx,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (_) => OpenTripPaymentSheet(
                          trip: trip,
                          isOfflineMode: true,
                          existingPayment: lockedPayment,
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(Key('btn_join_open_trip_${trip.id}')), findsNothing);
        expect(find.text('Daftar & Bayar'), findsNothing);
        final viewTicketBtn = find.byKey(Key('badge_joined_open_trip_${trip.id}'));
        expect(viewTicketBtn, findsOneWidget);
        expect(
          find.descendant(of: viewTicketBtn, matching: find.text('Lihat E-Ticket ✓')),
          findsOneWidget,
        );

        // Ketuk "Lihat E-Ticket ✓" -> langsung membuka layar Struk E-Ticket QR
        await tester.tap(viewTicketBtn);
        await tester.pumpAndSettle();

        final qrFinder = find.byKey(const Key('txt_escrow_qr_ticket'));
        expect(qrFinder, findsOneWidget);
        expect(find.text(lockedPayment.qrTicketCode), findsOneWidget);
        expect(find.text('ESCROW_LOCKED'), findsOneWidget);
        expect(find.byKey(const Key('btn_refund_open_trip_payment')), findsOneWidget);

        // Tutup modal
        await tester.tap(find.text('Simpan e-Tiket & Selesai'));
        await tester.pumpAndSettle();

        // B. Status RELEASED -> badge hijau "RELEASED · DANA CAIR" & tombol Refund tersembunyi
        final releasedPayment = OpenTripPaymentItem(
          id: 'pay-released-02',
          bookingCode: 'WISGO-OT-8802',
          tripId: trip.id,
          userId: 'peserta-relogin-01',
          fullName: 'Andi Wisatawan',
          seats: 2,
          amount: 270000,
          paymentMethod: 'WISGO_PAY',
          status: 'RELEASED',
          qrTicketCode: 'WISGO-QR-TRIP-ESCROW-01-WISGO-OT-8802',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: Builder(
                  builder: (ctx) => OpenTripCard(
                    trip: trip,
                    isJoined: true,
                    isOfflineMode: true,
                    userPayment: releasedPayment,
                    onViewETicket: () {
                      showModalBottomSheet(
                        context: ctx,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (_) => OpenTripPaymentSheet(
                          trip: trip,
                          isOfflineMode: true,
                          existingPayment: releasedPayment,
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Daftar & Bayar'), findsNothing);
        expect(find.text('Lihat E-Ticket ✓'), findsOneWidget);

        await tester.tap(find.byKey(Key('badge_joined_open_trip_${trip.id}')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('txt_escrow_qr_ticket')), findsOneWidget);
        expect(find.text(releasedPayment.qrTicketCode), findsOneWidget);
        expect(find.text('RELEASED · DANA CAIR'), findsOneWidget);
        expect(find.byKey(const Key('btn_refund_open_trip_payment')), findsNothing);
      },
    );
  });
}
