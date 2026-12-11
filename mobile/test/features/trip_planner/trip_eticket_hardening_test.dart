import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/features/auth/services/auth_session.dart';
import 'package:rancakin_mobile/features/trip_planner/models/open_trip_model.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/open_trip_participants_sheet.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/open_trip_payment_sheet.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/trip_eticket_sheet.dart';
import 'package:rancakin_mobile/features/trip_planner/services/trip_eticket_store.dart';

TripETicket _buildTicket({
  String paymentId = '',
  required String bookingCode,
  String tripTitle = 'Harau Sunrise',
  String meetingPointName = 'Masjid Raya Sumbar',
  String departureDate = '20 Des 2026',
  String paymentQrCode = '',
  String escrowStatus = 'ESCROW_LOCKED',
}) {
  return TripETicket(
    paymentId: paymentId,
    bookingCode: bookingCode,
    tripId: 'trip-1',
    tripTitle: tripTitle,
    singleDestination: 'Lembah Harau',
    category: 'Alam',
    departureDate: departureDate,
    departureTime: '07.00 WIB',
    duration: '1 Hari',
    meetingPointName: meetingPointName,
    meetingPointAddress: 'Padang',
    organizerName: 'Host Uji',
    organizerPhone: '08123456789',
    participantName: 'Budi Uji',
    participantCount: 2,
    totalAmount: 200000,
    paymentMethod: 'QRIS',
    paymentQrCode: paymentQrCode,
    escrowStatus: escrowStatus,
    issuedAt: DateTime(2026, 12, 9, 8, 0),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TripETicketStore.instance.clear();
  });

  test('TripETicket maps escrowStatus to dynamic badge and short labels', () {
    expect(
      _buildTicket(bookingCode: 'BK-1', escrowStatus: 'ESCROW_LOCKED')
          .statusBadgeLabel,
      'LUNAS • ESCROW AKTIF',
    );
    expect(
      _buildTicket(bookingCode: 'BK-1', escrowStatus: 'ESCROW_LOCKED')
          .shortStatusLabel,
      'LUNAS',
    );
    expect(
      _buildTicket(bookingCode: 'BK-2', escrowStatus: ' released ')
          .statusBadgeLabel,
      'SELESAI • DANA DICAIRKAN',
    );
    expect(
      _buildTicket(bookingCode: 'BK-2', escrowStatus: ' released ')
          .shortStatusLabel,
      'SELESAI',
    );
    expect(
      _buildTicket(bookingCode: 'BK-3', escrowStatus: 'REFUNDED')
          .statusBadgeLabel,
      'DIBATALKAN • REFUND',
    );
    expect(
      _buildTicket(bookingCode: 'BK-3', escrowStatus: 'REFUNDED')
          .shortStatusLabel,
      'REFUND',
    );
    expect(
      _buildTicket(bookingCode: 'BK-4', escrowStatus: 'PENDING_PAYMENT')
          .shortStatusLabel,
      'PENDING',
    );
    expect(
      _buildTicket(bookingCode: 'BK-5', escrowStatus: '').statusBadgeLabel,
      'LUNAS • ESCROW AKTIF',
    );
  });

  test('TripETicketStore.addTicket upserts existing bookingCode without duplicates', () {
    final store = TripETicketStore.instance;
    store.addTicket(
      _buildTicket(
        bookingCode: 'BK-UPSERT',
        meetingPointName: 'Lokasi Lama',
        departureDate: '20 Des 2026',
        escrowStatus: 'ESCROW_LOCKED',
      ),
      notify: false,
    );
    expect(store.tickets.length, 1);

    store.addTicket(
      _buildTicket(
        bookingCode: 'BK-UPSERT',
        meetingPointName: 'Lokasi Baru',
        departureDate: '25 Des 2026',
        escrowStatus: 'RELEASED',
      ),
      notify: false,
    );

    expect(store.tickets.length, 1);
    final updated = store.findByCode('BK-UPSERT');
    expect(updated?.meetingPointName, 'Lokasi Baru');
    expect(updated?.departureDate, '25 Des 2026');
    expect(updated?.escrowStatus, 'RELEASED');
    expect(store.lastIssuedTicket, isNull);
  });

  test('AuthSession.setGuestMode and account switch clear TripETicketStore', () {
    final store = TripETicketStore.instance;
    AuthSession.instance.syncFromApiUser(
      const UserProfile(
        id: 'usr-a',
        phoneNumber: '628111111111',
        fullName: 'Akun A',
      ),
    );
    store.addTicket(_buildTicket(bookingCode: 'BK-USER-A'));
    expect(store.tickets.length, 1);

    // Ganti ke Akun B langsung -> tiket Akun A harus hilang
    AuthSession.instance.syncFromApiUser(
      const UserProfile(
        id: 'usr-b',
        phoneNumber: '628222222222',
        fullName: 'Akun B',
      ),
    );
    expect(store.tickets, isEmpty);

    // Tambah tiket Akun B lalu logout (setGuestMode) -> harus kosong
    store.addTicket(_buildTicket(bookingCode: 'BK-USER-B'));
    expect(store.tickets.length, 1);
    AuthSession.instance.setGuestMode();
    expect(store.tickets, isEmpty);
    expect(store.lastIssuedTicket, isNull);
  });

  testWidgets('showTripETicketSheet renders dynamic REFUND and SELESAI status badges', (tester) async {
    Future<void> openWithStatus(String status) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showTripETicketSheet(
                  context,
                  _buildTicket(bookingCode: 'BK-$status', escrowStatus: status),
                ),
                child: const Text('Buka Tiket'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Buka Tiket'));
      await tester.pumpAndSettle();
    }

    await openWithStatus('REFUNDED');
    expect(find.text('REFUND'), findsOneWidget);
    expect(find.text('LUNAS'), findsNothing);

    Navigator.of(tester.element(find.text('REFUND'))).pop();
    await tester.pumpAndSettle();

    await openWithStatus('RELEASED');
    expect(find.text('SELESAI'), findsOneWidget);
  });

  test('TripETicketStore persists offline cache and replaceAllFromServer clears stale tickets', () async {
    final store = TripETicketStore.instance;
    store.addTicket(
      _buildTicket(
        paymentId: 'pay-001',
        bookingCode: 'WISGO-OT-CACHE-1',
        paymentQrCode: 'WISGO-QR-TRIP-1-WISGO-OT-CACHE-1',
      ),
      notify: false,
    );
    await Future<void>.delayed(const Duration(milliseconds: 40));

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('wisgo_etickets_cache_v1'), contains('WISGO-OT-CACHE-1'));
    expect(prefs.getString('wisgo_etickets_cache_v1'), contains('pay-001'));

    // Simulasi restart offline: load(force: true) mengembalikan tiket dari cache
    await store.load(force: true);
    expect(store.tickets.length, 1);
    expect(store.tickets.first.paymentId, 'pay-001');
    expect(store.tickets.first.resolvedQrPayload, 'WISGO-QR-TRIP-1-WISGO-OT-CACHE-1');

    // Sinkronisasi server mengganti daftar (tiket lama yang sudah hilang langsung bersih)
    store.replaceAllFromServer([
      _buildTicket(
        paymentId: 'pay-002',
        bookingCode: 'WISGO-OT-LIVE-2',
        paymentQrCode: 'WISGO-QR-TRIP-1-WISGO-OT-LIVE-2',
        escrowStatus: 'REFUNDED',
      ),
    ]);
    expect(store.tickets.length, 1);
    expect(store.findByCode('WISGO-OT-CACHE-1'), isNull);
    expect(store.findByCode('WISGO-OT-LIVE-2')?.shortStatusLabel, 'REFUND');
  });

  test('buildTripETicketPdfBytes succeeds using unified resolvedQrPayload', () async {
    final ticket = _buildTicket(
      paymentId: 'pay-pdf-1',
      bookingCode: 'WISGO-OT-PDF-1',
      paymentQrCode: 'WISGO-QR-TRIP-1-WISGO-OT-PDF-1',
    );
    expect(ticket.resolvedQrPayload, 'WISGO-QR-TRIP-1-WISGO-OT-PDF-1');
    final bytes = await buildTripETicketPdfBytes(ticket);
    expect(bytes.length, greaterThan(500));
  });

  testWidgets('showTripETicketSheet shows Refund button only for ESCROW_LOCKED with paymentId', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showTripETicketSheet(
                context,
                _buildTicket(
                  paymentId: 'pay-ref-1',
                  bookingCode: 'BK-REF-1',
                  escrowStatus: 'ESCROW_LOCKED',
                ),
              ),
              child: const Text('Buka Tiket'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Buka Tiket'));
    await tester.pumpAndSettle();

    expect(find.text('Batalkan & Ajukan Refund Escrow'), findsOneWidget);
  });

  testWidgets('OpenTripParticipantsSheet shows Verifikasi E-Tiket button for ESCROW_LOCKED participant', (tester) async {
    final trip = OpenTripItem(
      id: 'trip-host-1',
      isLive: true,
      title: 'Trip Harau Host',
      singleDestination: 'Lembah Harau',
      coverUrl: '',
      departureDate: '20 Des 2026',
      returnDate: '20 Des 2026',
      departureTime: '07.00 WIB',
      duration: '1 Hari',
      meetingPointName: 'Padang',
      meetingPointAddress: 'Padang',
      meetingPointLat: 0,
      meetingPointLng: 0,
      googleMapsUrl: '',
      pricePerPerson: 150000,
      quotaMax: 6,
      quotaFilled: 2,
      organizer: const VerifiedOrganizer(
        id: 'usr-host',
        name: 'Host',
        licenseNumber: 'HPI-1',
        phone: '0812',
        organizationName: 'Host',
      ),
      offlineRules: const [],
      itinerary: const [],
      readinessChecklist: const [],
      jobdeskList: const [],
      packingList: const [],
      messages: const [],
      participants: [
        OpenTripParticipant(
          userId: 'usr-p1',
          paymentId: 'pay-1',
          paymentStatus: 'ESCROW_LOCKED',
          bookingCode: 'WISGO-OT-1',
          fullName: 'Peserta Escrow',
          phoneNumber: '0812111',
          joinedAt: '2026-12-10',
        ),
        OpenTripParticipant(
          userId: 'usr-p2',
          paymentId: 'pay-2',
          paymentStatus: 'RELEASED',
          bookingCode: 'WISGO-OT-2',
          fullName: 'Peserta Cair',
          phoneNumber: '0812222',
          joinedAt: '2026-12-10',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OpenTripParticipantsSheet(trip: trip),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Verifikasi E-Tiket (Cairkan Escrow)'), findsOneWidget);
    expect(find.textContaining('TERVERIFIKASI • CAIR ✓'), findsOneWidget);
  });

  testWidgets('OpenTripPaymentSheet menampilkan peringatan bentrok jadwal multi-hari & daftar TripGo aktif', (tester) async {
    // User sudah punya tiket ESCROW_LOCKED 2 Hari mulai 20 Des 2026 (20-21 Des)
    TripETicketStore.instance.addTicket(
      TripETicket(
        paymentId: 'pay-act-1',
        bookingCode: 'WISGO-OT-ACT-1',
        tripId: 'trip-existing',
        tripTitle: 'Harau 2D1N Aktif',
        singleDestination: 'Lembah Harau',
        category: 'Alam',
        departureDate: '20 Des 2026',
        departureTime: '07.00 WIB',
        duration: '2 Hari 1 Malam',
        meetingPointName: 'Padang',
        meetingPointAddress: 'Padang',
        organizerName: 'Host A',
        organizerPhone: '0812',
        participantCount: 1,
        totalAmount: 200000,
        paymentMethod: 'QRIS',
        escrowStatus: 'ESCROW_LOCKED',
        issuedAt: DateTime(2026, 12, 10),
      ),
      notify: false,
    );

    final targetTrip = OpenTripItem(
      id: 'trip-target-21',
      isLive: true,
      title: 'Trip Mandeh 21 Des',
      singleDestination: 'Kawasan Mandeh',
      coverUrl: '',
      departureDate: '21 Des 2026',
      returnDate: '21 Des 2026',
      departureTime: '08.00 WIB',
      duration: '1 Hari',
      meetingPointName: 'Padang',
      meetingPointAddress: 'Padang',
      meetingPointLat: 0,
      meetingPointLng: 0,
      googleMapsUrl: '',
      pricePerPerson: 150000,
      quotaMax: 6,
      quotaFilled: 1,
      organizer: const VerifiedOrganizer(
        id: 'usr-host-b',
        name: 'Host B',
        licenseNumber: 'HPI-2',
        phone: '0812',
        organizationName: 'Host B',
      ),
      offlineRules: const [],
      itinerary: const [],
      readinessChecklist: const [],
      jobdeskList: const [],
      packingList: const [],
      messages: const [],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OpenTripPaymentSheet(trip: targetTrip, isOfflineMode: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('open_trip_overlap_warning_banner')), findsOneWidget);
    expect(find.byKey(const Key('open_trip_active_trips_box')), findsOneWidget);
    expect(find.textContaining('Harau 2D1N Aktif'), findsWidgets);
    final payBtn = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Bayar Sekarang'),
    );
    expect(payBtn.onPressed, isNull);
  });
}
