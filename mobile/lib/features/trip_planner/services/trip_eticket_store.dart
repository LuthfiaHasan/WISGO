import 'package:flutter/foundation.dart';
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
  final int participantCount;
  final int totalAmount;
  final String paymentMethod;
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
    required this.participantCount,
    required this.totalAmount,
    required this.paymentMethod,
    required this.issuedAt,
  });
}

/// Penyimpanan terpusat e-Tiket Trip Go (terhubung ke Riwayat, Notifikasi & PDF Print)
class TripETicketStore extends ChangeNotifier {
  TripETicketStore._();
  static final TripETicketStore instance = TripETicketStore._();

  final List<TripETicket> _tickets = [];
  TripETicket? _lastIssuedTicket;

  List<TripETicket> get tickets => List.unmodifiable(_tickets);
  TripETicket? get lastIssuedTicket => _lastIssuedTicket;

  void addTicket(TripETicket ticket) {
    final alreadyExists =
        _tickets.any((t) => t.bookingCode == ticket.bookingCode);
    if (alreadyExists) return;
    _tickets.insert(0, ticket);
    _lastIssuedTicket = ticket;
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

    return TripETicket(
      bookingCode: trip.paidBookingCode.isNotEmpty
          ? trip.paidBookingCode
          : 'TRIP-${trip.id.hashCode.abs().toString().padLeft(5, '0')}',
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
      participantCount: 1,
      totalAmount: trip.pricePerPerson,
      paymentMethod: 'QRIS',
      issuedAt: DateTime.now(),
    );
  }
}
