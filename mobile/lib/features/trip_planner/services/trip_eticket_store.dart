import 'package:flutter/foundation.dart';
import '../../../core/network/api_config.dart';
import '../../auth/services/auth_session.dart';
import '../models/open_trip_model.dart';

/// Model e-Tiket Resmi Trip Go WISGO yang tersimpan di Riwayat & Notifikasi
class TripETicket {
  final String bookingCode;
  final String tripId;
  final String tripTitle;
  final String singleDestination;
  final String category;
  final String departureDate;
  final String departureTime;
  final String duration;
  final String meetingPointName;
  final String meetingPointAddress;
  final String organizerName;
  final String organizerPhone;
  final String participantName;
  final int participantCount;
  final int totalAmount;
  final String paymentMethod;
  final String paymentQrCode;
  final String escrowStatus;
  final DateTime issuedAt;

  const TripETicket({
    required this.bookingCode,
    required this.tripId,
    required this.tripTitle,
    required this.singleDestination,
    required this.category,
    required this.departureDate,
    required this.departureTime,
    required this.duration,
    required this.meetingPointName,
    required this.meetingPointAddress,
    required this.organizerName,
    required this.organizerPhone,
    this.participantName = 'Peserta WISGO',
    required this.participantCount,
    required this.totalAmount,
    required this.paymentMethod,
    this.paymentQrCode = '',
    this.escrowStatus = 'ESCROW_LOCKED',
    required this.issuedAt,
  });

  String get normalizedEscrowStatus {
    final norm = escrowStatus.trim().toUpperCase();
    return norm.isEmpty ? 'ESCROW_LOCKED' : norm;
  }

  String get statusBadgeLabel {
    switch (normalizedEscrowStatus) {
      case 'RELEASED':
        return 'SELESAI • DANA DICAIRKAN';
      case 'REFUNDED':
        return 'DIBATALKAN • REFUND';
      case 'PENDING_PAYMENT':
        return 'MENUNGGU PEMBAYARAN';
      case 'ESCROW_LOCKED':
      default:
        return 'LUNAS • ESCROW AKTIF';
    }
  }

  String get shortStatusLabel {
    switch (normalizedEscrowStatus) {
      case 'RELEASED':
        return 'SELESAI';
      case 'REFUNDED':
        return 'REFUND';
      case 'PENDING_PAYMENT':
        return 'PENDING';
      case 'ESCROW_LOCKED':
      default:
        return 'LUNAS';
    }
  }

  /// Payload QR terintegrasi pembayaran untuk verifikasi host di titik kumpul.
  String get resolvedQrPayload {
    if (paymentQrCode.trim().isNotEmpty) return paymentQrCode.trim();
    return 'WISGO-ETIKET|$bookingCode|$tripId|$participantName|$paymentMethod|RP$totalAmount|PAID';
  }
}

/// Penyimpanan terpusat e-Tiket Trip Go (terhubung ke Riwayat, Notifikasi & PDF Print)
class TripETicketStore extends ChangeNotifier {
  TripETicketStore._();
  static final TripETicketStore instance = TripETicketStore._();

  final List<TripETicket> _tickets = [];
  TripETicket? _lastIssuedTicket;

  List<TripETicket> get tickets => List.unmodifiable(_tickets);
  TripETicket? get lastIssuedTicket => _lastIssuedTicket;

  void addTicket(TripETicket ticket, {bool notify = true}) {
    final existingIdx =
        _tickets.indexWhere((t) => t.bookingCode == ticket.bookingCode);
    if (existingIdx >= 0) {
      _tickets[existingIdx] = ticket;
      if (notify) {
        _lastIssuedTicket = ticket;
      }
      notifyListeners();
      return;
    }
    _tickets.insert(0, ticket);
    if (notify) {
      _lastIssuedTicket = ticket;
    }
    notifyListeners();
  }

  void clear() {
    if (_tickets.isEmpty && _lastIssuedTicket == null) return;
    _tickets.clear();
    _lastIssuedTicket = null;
    notifyListeners();
  }

  TripETicket? findByCode(String bookingCode) {
    for (final t in _tickets) {
      if (t.bookingCode == bookingCode) return t;
    }
    return null;
  }

  TripETicket? findByTripId(String tripId) {
    for (final t in _tickets) {
      if (t.tripId == tripId) return t;
    }
    return null;
  }

  /// Mengambil e-Tiket resmi dari store, atau menyusun ringkasan tiket aktif
  /// untuk trip yang sudah ditandai terdaftar/lunas.
  TripETicket resolveTicketForJoinedTrip(OpenTripItem trip) {
    if (trip.paidBookingCode.isNotEmpty) {
      final byCode = findByCode(trip.paidBookingCode);
      if (byCode != null) return byCode;
    }
    final byTrip = findByTripId(trip.id);
    if (byTrip != null) return byTrip;

    final resolvedName = !AuthSession.instance.isGuest &&
            AuthSession.instance.userName.trim().isNotEmpty
        ? AuthSession.instance.userName.trim()
        : (ApiConfig.currentUserName.trim().isNotEmpty
            ? ApiConfig.currentUserName.trim()
            : 'Peserta WISGO');
    final resolvedCode = trip.paidBookingCode.isNotEmpty
        ? trip.paidBookingCode
        : 'TRIP-${trip.id.hashCode.abs().toString().padLeft(5, '0')}';

    return TripETicket(
      bookingCode: resolvedCode,
      tripId: trip.id,
      tripTitle: trip.title,
      singleDestination: trip.singleDestination,
      category: trip.category,
      departureDate: trip.departureDate,
      departureTime: trip.departureTime,
      duration: trip.duration,
      meetingPointName: trip.meetingPointName,
      meetingPointAddress: trip.meetingPointAddress,
      organizerName: trip.organizer.name,
      organizerPhone: trip.organizer.phone,
      participantName: resolvedName,
      participantCount: 1,
      totalAmount: trip.pricePerPerson,
      paymentMethod: 'QRIS',
      paymentQrCode:
          'WISGO-ETIKET|$resolvedCode|${trip.id}|$resolvedName|QRIS|RP${trip.pricePerPerson}|PAID',
      issuedAt: DateTime.now(),
    );
  }
}
