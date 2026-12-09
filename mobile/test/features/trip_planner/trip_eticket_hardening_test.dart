import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/features/auth/services/auth_session.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/trip_eticket_sheet.dart';
import 'package:rancakin_mobile/features/trip_planner/services/trip_eticket_store.dart';

TripETicket _buildTicket({
  required String bookingCode,
  String tripTitle = 'Harau Sunrise',
  String meetingPointName = 'Masjid Raya Sumbar',
  String departureDate = '20 Des 2026',
  String escrowStatus = 'ESCROW_LOCKED',
}) {
  return TripETicket(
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
}
