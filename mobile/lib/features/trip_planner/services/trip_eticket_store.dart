import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/network/api_config.dart';
import '../../auth/services/auth_session.dart';
import '../models/open_trip_model.dart';

/// Model e-Tiket Resmi Trip Go WISGO yang tersimpan di Riwayat & Notifikasi
class TripETicket {
  final String paymentId;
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
    this.paymentId = '',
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

  TripETicket copyWith({
    String? paymentId,
    String? bookingCode,
    String? tripId,
    String? tripTitle,
    String? singleDestination,
    String? category,
    String? departureDate,
    String? departureTime,
    String? duration,
    String? meetingPointName,
    String? meetingPointAddress,
    String? organizerName,
    String? organizerPhone,
    String? participantName,
    int? participantCount,
    int? totalAmount,
    String? paymentMethod,
    String? paymentQrCode,
    String? escrowStatus,
    DateTime? issuedAt,
  }) {
    return TripETicket(
      paymentId: paymentId ?? this.paymentId,
      bookingCode: bookingCode ?? this.bookingCode,
      tripId: tripId ?? this.tripId,
      tripTitle: tripTitle ?? this.tripTitle,
      singleDestination: singleDestination ?? this.singleDestination,
      category: category ?? this.category,
      departureDate: departureDate ?? this.departureDate,
      departureTime: departureTime ?? this.departureTime,
      duration: duration ?? this.duration,
      meetingPointName: meetingPointName ?? this.meetingPointName,
      meetingPointAddress: meetingPointAddress ?? this.meetingPointAddress,
      organizerName: organizerName ?? this.organizerName,
      organizerPhone: organizerPhone ?? this.organizerPhone,
      participantName: participantName ?? this.participantName,
      participantCount: participantCount ?? this.participantCount,
      totalAmount: totalAmount ?? this.totalAmount,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      paymentQrCode: paymentQrCode ?? this.paymentQrCode,
      escrowStatus: escrowStatus ?? this.escrowStatus,
      issuedAt: issuedAt ?? this.issuedAt,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'payment_id': paymentId,
        'booking_code': bookingCode,
        'trip_id': tripId,
        'trip_title': tripTitle,
        'single_destination': singleDestination,
        'category': category,
        'departure_date': departureDate,
        'departure_time': departureTime,
        'duration': duration,
        'meeting_point_name': meetingPointName,
        'meeting_point_address': meetingPointAddress,
        'organizer_name': organizerName,
        'organizer_phone': organizerPhone,
        'participant_name': participantName,
        'participant_count': participantCount,
        'total_amount': totalAmount,
        'payment_method': paymentMethod,
        'payment_qr_code': paymentQrCode,
        'escrow_status': escrowStatus,
        'issued_at': issuedAt.toIso8601String(),
      };

  factory TripETicket.fromJson(Map<String, dynamic> json) {
    final rawCount = json['participant_count'];
    final parsedCount = rawCount is num
        ? rawCount.toInt()
        : (int.tryParse('${rawCount ?? ''}') ?? 1);
    final rawAmount = json['total_amount'];
    final parsedAmount = rawAmount is num
        ? rawAmount.round()
        : (int.tryParse('${rawAmount ?? ''}') ?? 0);
    return TripETicket(
      paymentId: (json['payment_id'] ?? '').toString().trim(),
      bookingCode: (json['booking_code'] ?? '').toString().trim(),
      tripId: (json['trip_id'] ?? '').toString().trim(),
      tripTitle: (json['trip_title'] ?? '').toString().trim(),
      singleDestination: (json['single_destination'] ?? '').toString().trim(),
      category: (json['category'] ?? '').toString().trim(),
      departureDate: (json['departure_date'] ?? '').toString().trim(),
      departureTime: (json['departure_time'] ?? '').toString().trim(),
      duration: (json['duration'] ?? '').toString().trim(),
      meetingPointName: (json['meeting_point_name'] ?? '').toString().trim(),
      meetingPointAddress:
          (json['meeting_point_address'] ?? '').toString().trim(),
      organizerName: (json['organizer_name'] ?? '').toString().trim(),
      organizerPhone: (json['organizer_phone'] ?? '').toString().trim(),
      participantName:
          (json['participant_name'] ?? 'Peserta WISGO').toString().trim(),
      participantCount: parsedCount >= 1 ? parsedCount : 1,
      totalAmount: parsedAmount >= 0 ? parsedAmount : 0,
      paymentMethod: (json['payment_method'] ?? 'QRIS').toString().trim(),
      paymentQrCode: (json['payment_qr_code'] ?? '').toString().trim(),
      escrowStatus:
          (json['escrow_status'] ?? 'ESCROW_LOCKED').toString().trim(),
      issuedAt: DateTime.tryParse((json['issued_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }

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

/// Penyimpanan terpusat e-Tiket Trip Go (terhubung ke Riwayat, Notifikasi, PDF Print & Cache Offline)
class TripETicketStore extends ChangeNotifier {
  TripETicketStore._();
  static final TripETicketStore instance = TripETicketStore._();

  static const String _prefKey = 'wisgo_etickets_cache_v1';

  final List<TripETicket> _tickets = [];
  TripETicket? _lastIssuedTicket;
  bool _loaded = false;

  List<TripETicket> get tickets => List.unmodifiable(_tickets);
  TripETicket? get lastIssuedTicket => _lastIssuedTicket;

  /// Memuat cache e-Tiket dari SharedPreferences agar tetap tersedia saat titik kumpul blank spot / offline.
  Future<void> load({bool force = false}) async {
    if (_loaded && !force) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          final loadedTickets = <TripETicket>[];
          for (final item in decoded) {
            if (item is Map) {
              final t = TripETicket.fromJson(Map<String, dynamic>.from(item));
              if (t.bookingCode.isNotEmpty) {
                loadedTickets.add(t);
              }
            }
          }
          if (loadedTickets.isNotEmpty || force) {
            _tickets
              ..clear()
              ..addAll(loadedTickets);
          }
        }
      }
      _loaded = true;
      notifyListeners();
    } catch (_) {
      _loaded = true;
    }
  }

  void addTicket(TripETicket ticket, {bool notify = true}) {
    final existingIdx =
        _tickets.indexWhere((t) => t.bookingCode == ticket.bookingCode);
    if (existingIdx >= 0) {
      _tickets[existingIdx] = ticket;
    } else {
      _tickets.insert(0, ticket);
    }
    if (notify) {
      _lastIssuedTicket = ticket;
    }
    _loaded = true;
    unawaited(_persistCache());
    notifyListeners();
  }

  /// Sinkronisasi penuh daftar tiket dari respons live server agar tiket stale/dihapus langsung dibersihkan.
  void replaceAllFromServer(List<TripETicket> serverTickets) {
    _tickets
      ..clear()
      ..addAll(serverTickets);
    _loaded = true;
    unawaited(_persistCache());
    notifyListeners();
  }

  void clear() {
    final hadAny = _tickets.isNotEmpty || _lastIssuedTicket != null;
    _tickets.clear();
    _lastIssuedTicket = null;
    _loaded = false;
    unawaited(_clearCache());
    if (hadAny) {
      notifyListeners();
    }
  }

  Future<void> _persistCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(_tickets.map((t) => t.toJson()).toList());
      await prefs.setString(_prefKey, encoded);
    } catch (_) {}
  }

  Future<void> _clearCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefKey);
    } catch (_) {}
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

/// Penyimpanan persisten (SharedPreferences) untuk pengingat titik kumpul Trip Go
/// agar status lonceng pada kartu bertahan setelah restart aplikasi & muncul di Pusat Notifikasi.
class MeetingReminderStore extends ChangeNotifier {
  MeetingReminderStore._();
  static final MeetingReminderStore instance = MeetingReminderStore._();

  static const String _prefKey = 'wisgo_meeting_reminders';

  final Set<String> _activeTripIds = <String>{};
  bool _loaded = false;

  Set<String> get activeTripIds => Set.unmodifiable(_activeTripIds);

  bool contains(String tripId) => _activeTripIds.contains(tripId.trim());

  Future<void> load({bool force = false}) async {
    if (_loaded && !force) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_prefKey) ?? const <String>[];
      _activeTripIds
        ..clear()
        ..addAll(saved.map((e) => e.trim()).where((e) => e.isNotEmpty));
      _loaded = true;
      notifyListeners();
    } catch (_) {
      _loaded = true;
    }
  }

  Future<bool> toggle(String tripId) async {
    final id = tripId.trim();
    if (id.isEmpty) return false;
    final bool nowActive;
    if (_activeTripIds.contains(id)) {
      _activeTripIds.remove(id);
      nowActive = false;
    } else {
      _activeTripIds.add(id);
      nowActive = true;
    }
    _loaded = true;
    notifyListeners();
    await _persist();
    return nowActive;
  }

  Future<void> clear() async {
    final hadAny = _activeTripIds.isNotEmpty;
    _activeTripIds.clear();
    _loaded = false;
    if (hadAny) {
      notifyListeners();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefKey);
    } catch (_) {}
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefKey, _activeTripIds.toList());
    } catch (_) {}
  }
}
