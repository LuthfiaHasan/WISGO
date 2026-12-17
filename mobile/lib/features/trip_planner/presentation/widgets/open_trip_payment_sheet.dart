import 'package:flutter/material.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../auth/services/auth_session.dart';
import '../../models/open_trip_model.dart';
import '../../services/trip_eticket_store.dart';
import 'trip_eticket_sheet.dart';

/// Modal Pembayaran Open Trip yang ringkas, bersih, dan user-friendly.
/// Total Pembayaran & Tombol Bayar dipaku (sticky) di bagian bawah agar tidak perlu di-scroll.
class OpenTripPaymentSheet extends StatefulWidget {
  final OpenTripItem trip;
  final bool isOfflineMode;

  const OpenTripPaymentSheet({
    super.key,
    required this.trip,
    this.isOfflineMode = false,
  });

  @override
  State<OpenTripPaymentSheet> createState() => _OpenTripPaymentSheetState();
}

class _OpenTripPaymentSheetState extends State<OpenTripPaymentSheet> {
  int _participantCount = 1;
  String _selectedPaymentMethod = 'QRIS';
  bool _isProcessing = false;
  bool _isPaid = false;
  bool _agreedToTerms = false;
  String _bookingCode = '';
  TripETicket? _issuedTicket;

  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _emergencyNameCtrl = TextEditingController();
  final TextEditingController _emergencyCtrl = TextEditingController();
  final TextEditingController _notesCtrl = TextEditingController();
  bool _emergencyPrefilledFromProfile = false;
  String? _emergencyValidationError;
  String? _formErrorMessage;

  @override
  void initState() {
    super.initState();
    _bookingCode =
        'TRIP-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
    final session = AuthSession.instance;
    final apiUser = ApiConfig.currentUser;
    const placeholders = <String>{
      '',
      'Wisatawan',
      'Wisatawan WISGO',
      'Wisatawan Ranah Minang',
      'Vendor Event Ranah Minang',
    };
    final candidateName = !session.isGuest
        ? session.userName.trim()
        : (apiUser?.fullName.trim() ?? '');
    if (!placeholders.contains(candidateName)) {
      _nameCtrl.text = candidateName;
    }
    final candidatePhone = !session.isGuest
        ? session.userPhone.trim()
        : (apiUser?.phoneNumber.trim() ?? '');
    if (candidatePhone.isNotEmpty) {
      _phoneCtrl.text = candidatePhone;
    }
    final candidateEmergencyName = !session.isGuest
        ? session.emergencyContactName.trim()
        : (apiUser?.emergencyContactName.trim() ?? '');
    if (candidateEmergencyName.isNotEmpty) {
      _emergencyNameCtrl.text = candidateEmergencyName;
    }
    final candidateEmergency = !session.isGuest
        ? session.emergencyContactPhone.trim()
        : (apiUser?.emergencyContactPhone.trim() ?? '');
    if (candidateEmergency.isNotEmpty) {
      _emergencyCtrl.text = candidateEmergency;
      _emergencyPrefilledFromProfile = true;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emergencyNameCtrl.dispose();
    _emergencyCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  int get _availableSlots => widget.trip.quotaMax - widget.trip.quotaFilled;
  int get _totalAmount => widget.trip.pricePerPerson * _participantCount;

  static int _parseTripDaySpan(String duration) {
    final m = RegExp(r'\d+').firstMatch(duration);
    final n = m != null ? int.tryParse(m.group(0) ?? '') : null;
    if (n == null || n < 1) return 1;
    return n > 30 ? 30 : n;
  }

  static DateTime? _parseTripDate(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;
    final iso = DateTime.tryParse(s);
    if (iso != null) {
      final local = iso.toLocal();
      return DateTime(local.year, local.month, local.day);
    }
    const months = <String, int>{
      'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'mei': 5, 'jun': 6,
      'jul': 7, 'agu': 8, 'sep': 9, 'okt': 10, 'nov': 11, 'des': 12,
    };
    final m = RegExp(r'(\d{1,2})\s+([A-Za-z]{3})\s+(\d{4})').firstMatch(s);
    if (m == null) return null;
    final day = int.tryParse(m.group(1)!);
    final mon = months[m.group(2)!.toLowerCase()];
    final year = int.tryParse(m.group(3)!);
    if (day == null || mon == null || year == null) return null;
    return DateTime(year, mon, day);
  }

  bool _overlapsWithCurrentTrip(TripETicket other) {
    final startA = _parseTripDate(widget.trip.departureDate);
    final startB = _parseTripDate(other.departureDate);
    if (startA != null && startB != null) {
      final endA = startA.add(Duration(days: _parseTripDaySpan(widget.trip.duration) - 1));
      final endB = startB.add(Duration(days: _parseTripDaySpan(other.duration) - 1));
      return !endA.isBefore(startB) && !endB.isBefore(startA);
    }
    final normA = widget.trip.departureDate.trim().toLowerCase();
    final normB = other.departureDate.trim().toLowerCase();
    return normA.isNotEmpty && normA == normB;
  }

  List<TripETicket> get _activeOtherTickets => TripETicketStore.instance.tickets
      .where(
        (t) =>
            t.tripId != widget.trip.id &&
            t.normalizedEscrowStatus == 'ESCROW_LOCKED',
      )
      .toList();

  TripETicket? get _conflictingTicket {
    for (final t in _activeOtherTickets) {
      if (_overlapsWithCurrentTrip(t)) return t;
    }
    return null;
  }

  String _mapPaymentMethodForApi(String raw) {
    final norm = raw.trim().toUpperCase().replaceAll(' ', '_');
    switch (norm) {
      case 'QRIS':
        return 'QRIS';
      case 'WISGO_PAY':
      case 'WISGOPAY':
      case 'E_WALLET':
      case 'WALLET':
        return 'WISGO_PAY';
      case 'VIRTUAL_ACCOUNT':
      case 'BANK_TRANSFER':
      case 'VA':
        return 'VIRTUAL_ACCOUNT';
      default:
        return 'QRIS';
    }
  }

  Map<String, dynamic>? _extractMap(dynamic raw, String nestedKey) {
    if (raw is! Map) return null;
    final outer = Map<String, dynamic>.from(raw);
    final inner = outer[nestedKey];
    if (inner is Map) return Map<String, dynamic>.from(inner);
    return outer;
  }

  void _showFormError(String message) {
    setState(() => _formErrorMessage = message);
  }

  Widget _buildFormErrorBanner() {
    if (_formErrorMessage == null) return const SizedBox.shrink();
    return Container(
      key: const Key('open_trip_payment_error_banner'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.coralTint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.terracotta),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 17,
            color: AppColors.terracotta,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _formErrorMessage!,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppColors.terracotta,
                height: 1.35,
              ),
            ),
          ),
          GestureDetector(
            onTap: () => setState(() => _formErrorMessage = null),
            child: const Icon(
              Icons.close_rounded,
              size: 16,
              color: AppColors.terracotta,
            ),
          ),
        ],
      ),
    );
  }

  void _recordPaymentSuccess(
    String resolvedCode, {
    String paymentId = '',
    String qrTicketCode = '',
  }) {
    final uid = ApiConfig.currentUserId.isNotEmpty
        ? ApiConfig.currentUserId
        : 'usr-current';
    final resolvedParticipantName = _nameCtrl.text.trim().isNotEmpty
        ? _nameCtrl.text.trim()
        : (ApiConfig.currentUserName.trim().isNotEmpty
            ? ApiConfig.currentUserName.trim()
            : (!AuthSession.instance.isGuest &&
                    AuthSession.instance.userName.trim().isNotEmpty
                ? AuthSession.instance.userName.trim()
                : 'Peserta Open Trip'));
    final resolvedQrCode = qrTicketCode.trim().isNotEmpty
        ? qrTicketCode.trim()
        : 'WISGO-QR-${widget.trip.id.toUpperCase()}-${resolvedCode.toUpperCase()}';
    final ticket = TripETicket(
      paymentId: paymentId.trim(),
      bookingCode: resolvedCode,
      tripId: widget.trip.id,
      tripTitle: widget.trip.title,
      singleDestination: widget.trip.singleDestination,
      category: widget.trip.category,
      departureDate: widget.trip.departureDate,
      departureTime: widget.trip.departureTime,
      duration: widget.trip.duration,
      meetingPointName: widget.trip.meetingPointName,
      meetingPointAddress: widget.trip.meetingPointAddress,
      organizerName: widget.trip.organizer.name,
      organizerPhone: widget.trip.organizer.phone,
      participantName: resolvedParticipantName,
      participantCount: _participantCount,
      totalAmount: _totalAmount,
      paymentMethod: _selectedPaymentMethod,
      paymentQrCode: resolvedQrCode,
      escrowStatus: 'ESCROW_LOCKED',
      issuedAt: DateTime.now(),
    );
    TripETicketStore.instance.addTicket(ticket);
    widget.trip.participants.insert(
      0,
      OpenTripParticipant(
        userId: uid,
        bookingCode: resolvedCode,
        fullName: _nameCtrl.text.trim().isEmpty
            ? (ApiConfig.currentUserName.isNotEmpty
                ? ApiConfig.currentUserName
                : 'Peserta Open Trip')
            : _nameCtrl.text.trim(),
        phoneNumber: _phoneCtrl.text.trim().isEmpty
            ? (ApiConfig.currentUserPhone.isNotEmpty
                ? ApiConfig.currentUserPhone
                : '0812-3456-7890')
            : _phoneCtrl.text.trim(),
        emergencyContact: _emergencyCtrl.text.trim().isEmpty
            ? '-'
            : (_emergencyNameCtrl.text.trim().isNotEmpty
                ? '${_emergencyNameCtrl.text.trim()} (${_emergencyCtrl.text.trim()})'
                : _emergencyCtrl.text.trim()),
        seatCount: _participantCount,
        paymentMethod: _selectedPaymentMethod,
        totalPaid: _totalAmount,
        specialNotes: _notesCtrl.text.trim(),
        joinedAt: 'Hari ini',
        isScheduleReady: widget.trip.isScheduleReviewed,
        readinessDone:
            widget.trip.readinessChecklist.where((e) => e.isDone).length,
        readinessTotal: widget.trip.readinessChecklist.length,
        packingDone: widget.trip.packingList.where((e) => e.isPacked).length,
        packingTotal: widget.trip.packingList.length,
        isFinalized: widget.trip.isReadinessFinalized,
      ),
    );
    setState(() {
      _bookingCode = resolvedCode;
      _isProcessing = false;
      _isPaid = true;
      _issuedTicket = ticket;
      widget.trip.isCurrentUserJoined = true;
      widget.trip.isRegisteredAndPaid = true;
      widget.trip.paidBookingCode = resolvedCode;
      widget.trip.quotaFilled =
          (widget.trip.quotaFilled + _participantCount)
              .clamp(0, widget.trip.quotaMax);
    });
  }

  Future<void> _processPayment() async {
    if (_isProcessing) return;

    final participantName = _nameCtrl.text.trim();
    if (participantName.length < 3) {
      _showFormError('Nama lengkap peserta wajib diisi minimal 3 karakter.');
      return;
    }
    final phoneDigits = _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
    if (phoneDigits.length < 9 || phoneDigits.length > 15) {
      _showFormError(
        'Nomor WhatsApp peserta harus terdiri dari 9–15 digit angka.',
      );
      return;
    }
    if (_availableSlots <= 0 || _participantCount > _availableSlots) {
      _showFormError(
        'Jumlah peserta melebihi sisa kuota yang tersedia ($_availableSlots kursi).',
      );
      return;
    }

    final emergencyPhone = _emergencyCtrl.text.trim();
    final emergencyDigits = emergencyPhone.replaceAll(RegExp(r'[^0-9]'), '');
    if (emergencyPhone.isEmpty || emergencyDigits.length < 8) {
      const errMsg =
          'Kontak Darurat wajib diisi dengan nomor telepon/WhatsApp aktif (minimal 8 digit).';
      setState(() {
        _emergencyValidationError = errMsg;
        _formErrorMessage = errMsg;
      });
      return;
    }

    // Format konsisten "Nama Kerabat (No. HP)" <= 120 char untuk backend & Host
    final rawEmergencyName = _emergencyNameCtrl.text.trim().isNotEmpty
        ? _emergencyNameCtrl.text.trim()
        : AuthSession.instance.emergencyContactName.trim();
    final emergencyName =
        rawEmergencyName.isNotEmpty ? rawEmergencyName : 'Kontak Darurat Trip Go';
    final rawEmergencyPayload = rawEmergencyName.isNotEmpty
        ? '$rawEmergencyName ($emergencyPhone)'
        : emergencyPhone;
    final emergencyPayload = rawEmergencyPayload.length > 120
        ? rawEmergencyPayload.substring(0, 120).trim()
        : rawEmergencyPayload;

    // Sinkronkan 2-arah ke Profil Kontak Darurat pengguna (memori/lokal + DB via POST /payments)
    AuthSession.instance.updateProfile(
      emergencyContactName: emergencyName,
      emergencyContactPhone: emergencyPhone,
    );

    setState(() {
      _emergencyValidationError = null;
      _formErrorMessage = null;
      _isProcessing = true;
    });

    if (!widget.isOfflineMode) {
      if (!ApiConfig.isAuthenticated) {
        setState(() => _isProcessing = false);
        _showFormError(
          'Silakan login terlebih dahulu untuk bergabung Open Trip.',
        );
        return;
      }
      if (!widget.trip.isLive) {
        setState(() => _isProcessing = false);
        _showFormError(
          'Trip ini belum tersinkron dengan server. Muat ulang halaman lalu coba lagi.',
        );
        return;
      }
      try {
        final createRes = await ApiService.createOpenTripPayment(
          tripId: widget.trip.id,
          seats: _participantCount,
          paymentMethod: _mapPaymentMethodForApi(_selectedPaymentMethod),
          userId: ApiConfig.currentUserId,
          fullName: participantName,
          phoneNumber: _phoneCtrl.text.trim(),
          emergencyContact: emergencyPayload,
          specialNotes: _notesCtrl.text.trim(),
        );
        if (!mounted) return;
        if (!createRes.isSuccess) {
          setState(() => _isProcessing = false);
          _showFormError(
            createRes.message.trim().isNotEmpty
                ? createRes.message
                : 'Gagal membuat pembayaran Open Trip.',
          );
          return;
        }

        final createPay = _extractMap(createRes.data, 'payment');
        final paymentId = (createPay?['id'] ?? '').toString().trim();
        if (paymentId.isEmpty) {
          setState(() => _isProcessing = false);
          _showFormError('ID transaksi pembayaran tidak ditemukan.');
          return;
        }

        final confirmRes = await ApiService.confirmOpenTripPayment(
          tripId: widget.trip.id,
          paymentId: paymentId,
          userId: ApiConfig.currentUserId,
        );
        if (!mounted) return;
        if (!confirmRes.isSuccess) {
          setState(() => _isProcessing = false);
          _showFormError(
            confirmRes.message.trim().isNotEmpty
                ? confirmRes.message
                : 'Konfirmasi pembayaran Open Trip gagal.',
          );
          return;
        }

        final confirmPay = _extractMap(confirmRes.data, 'payment');
        final bookingCode = (confirmPay?['booking_code'] ??
                createPay?['booking_code'] ??
                '')
            .toString()
            .trim();
        final qrTicket = (confirmPay?['qr_ticket_code'] ??
                createPay?['qr_ticket_code'] ??
                '')
            .toString()
            .trim();
        final resolvedCode = bookingCode.isNotEmpty
            ? bookingCode
            : (qrTicket.isNotEmpty ? qrTicket : _bookingCode);
        _recordPaymentSuccess(
          resolvedCode,
          paymentId: paymentId,
          qrTicketCode: qrTicket,
        );
        return;
      } catch (e) {
        if (!mounted) return;
        setState(() => _isProcessing = false);
        _showFormError('Gagal memproses pembayaran: $e');
        return;
      }
    }

    Future.delayed(const Duration(milliseconds: 1100), () {
      if (!mounted) return;
      _recordPaymentSuccess(_bookingCode);
    });
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final viewInsetsBottom = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsetsBottom),
      child: Container(
        constraints: BoxConstraints(maxHeight: screenHeight * 0.88),
        decoration: const BoxDecoration(
          color: AppColors.cream,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: _isPaid ? _buildSuccessReceipt() : _buildCheckoutLayout(),
        ),
      ),
    );
  }

  Widget _buildCheckoutLayout() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 1. HEADER TETAP (TIDAK IKUT SCROLL)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 16, 10),
          child: Column(
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.warmBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.forest.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.payments_rounded,
                      color: AppColors.forest,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pembayaran Open Trip',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        Text(
                          'Lengkapi data peserta & pilih metode pembayaran',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppColors.muted,
                      size: 22,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: AppColors.warmBorder),

        // 2. KONTEN FORM RINGKAS
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Peringatan Bentrok Jadwal & Ringkasan TripGo Aktif User (jika ada)
                if (_conflictingTicket != null) ...[
                  Container(
                    key: const Key('open_trip_overlap_warning_banner'),
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.dangerBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppColors.danger.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.event_busy_rounded,
                          size: 18,
                          color: AppColors.danger,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Jadwal bentrok dengan Trip Go aktif Anda: "${_conflictingTicket!.tripTitle}" (${_conflictingTicket!.departureDate}). Batalkan/refund trip tersebut terlebih dahulu jika ingin berpindah jadwal.',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.danger,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_activeOtherTickets.isNotEmpty) ...[
                  Container(
                    key: const Key('open_trip_active_trips_box'),
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.creamSubtle,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.sageBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.confirmation_number_outlined,
                              size: 15,
                              color: AppColors.forest,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Trip Go Aktif Anda (${_activeOtherTickets.length})',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: AppColors.forest,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ..._activeOtherTickets.map((t) {
                          final isConflict = _overlapsWithCurrentTrip(t);
                          return Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Row(
                              children: [
                                Icon(
                                  isConflict
                                      ? Icons.warning_amber_rounded
                                      : Icons.check_circle_outline_rounded,
                                  size: 14,
                                  color: isConflict
                                      ? AppColors.danger
                                      : AppColors.forest,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    '${t.tripTitle} • ${t.departureDate}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: isConflict
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      color: isConflict
                                          ? AppColors.danger
                                          : AppColors.ink,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ],
                // Kartu Ringkasan Trip + Jumlah Peserta
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.bgCard,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.warmBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.trip.title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(
                            Icons.place_rounded,
                            size: 14,
                            color: AppColors.forest,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              widget.trip.singleDestination,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.forest,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${widget.trip.departureDate} • ${widget.trip.departureTime} • ${widget.trip.meetingPointName}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.muted,
                        ),
                      ),
                      const Divider(height: 18, color: AppColors.warmBorder),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Jumlah Peserta',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.ink,
                                  ),
                                ),
                                Text(
                                  'Tersedia $_availableSlots kuota • Rp ${_formatRupiah(widget.trip.pricePerPerson)}/orang',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Row(
                            children: [
                              _buildStepButton(
                                icon: Icons.remove_rounded,
                                enabled: _participantCount > 1,
                                onTap: () =>
                                    setState(() => _participantCount--),
                              ),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 12),
                                child: Text(
                                  '$_participantCount',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.forest,
                                  ),
                                ),
                              ),
                              _buildStepButton(
                                icon: Icons.add_rounded,
                                enabled: _participantCount < _availableSlots,
                                onTap: () =>
                                    setState(() => _participantCount++),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Data Peserta
                const Text(
                  'Data Peserta',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('field_trip_participant_name'),
                  controller: _nameCtrl,
                  onChanged: (_) {
                    if (_formErrorMessage != null) {
                      setState(() => _formErrorMessage = null);
                    }
                  },
                  decoration: _fieldDecoration('Nama lengkap'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('field_trip_participant_phone'),
                        controller: _phoneCtrl,
                        keyboardType: TextInputType.phone,
                        onChanged: (_) {
                          if (_formErrorMessage != null) {
                            setState(() => _formErrorMessage = null);
                          }
                        },
                        decoration: _fieldDecoration('Nomor WhatsApp'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // Kontak Darurat (Wajib & Terhubung 2-Arah dengan Profil)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _emergencyPrefilledFromProfile
                        ? AppColors.sage.withValues(alpha: 0.45)
                        : AppColors.warningBg.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _emergencyValidationError != null
                          ? AppColors.terracotta
                          : (_emergencyPrefilledFromProfile
                              ? AppColors.sageBorder
                              : AppColors.warning.withValues(alpha: 0.45)),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            _emergencyPrefilledFromProfile
                                ? Icons.verified_user_rounded
                                : Icons.emergency_rounded,
                            size: 15,
                            color: _emergencyPrefilledFromProfile
                                ? AppColors.forest
                                : AppColors.warningDark,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Kontak Darurat (Wajib) *',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: _emergencyPrefilledFromProfile
                                    ? AppColors.forest
                                    : AppColors.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _emergencyPrefilledFromProfile
                            ? 'Terisi otomatis dari halaman Profil Kontak Darurat Anda.'
                            : 'Belum diisi di Profil. Wajib diisi di sini & otomatis tersimpan ke Profil Kontak Darurat.',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.muted,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const Key('field_trip_emergency_name'),
                              controller: _emergencyNameCtrl,
                              decoration: _fieldDecoration('Nama keluarga/kerabat'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              key: const Key('field_trip_emergency_phone'),
                              controller: _emergencyCtrl,
                              keyboardType: TextInputType.phone,
                              onChanged: (_) {
                                if (_emergencyValidationError != null ||
                                    _formErrorMessage != null) {
                                  setState(() {
                                    _emergencyValidationError = null;
                                    _formErrorMessage = null;
                                  });
                                }
                              },
                              decoration: _fieldDecoration('No. HP Darurat *'),
                            ),
                          ),
                        ],
                      ),
                      if (_emergencyValidationError != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          _emergencyValidationError!,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.terracotta,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _notesCtrl,
                  decoration: _fieldDecoration('Catatan tambahan'),
                ),
                const SizedBox(height: 14),

                // Metode Pembayaran
                const Text(
                  'Metode Pembayaran',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 8),
                _buildPaymentOption(
                  id: 'QRIS',
                  name: 'QRIS',
                  desc: 'Semua bank & dompet digital',
                  icon: Icons.qr_code_scanner_rounded,
                ),
                _buildPaymentOption(
                  id: 'WISGO_PAY',
                  name: 'WISGO Pay',
                  desc: 'Dompet digital WISGO • Simulasi instan',
                  icon: Icons.account_balance_wallet_rounded,
                ),
                _buildPaymentOption(
                  id: 'VIRTUAL_ACCOUNT',
                  name: 'Virtual Account',
                  desc: 'Bank Nagari & BSI',
                  icon: Icons.account_balance_rounded,
                ),
              ],
            ),
          ),
        ),

        // 3. STICKY FOOTER: TOTAL PEMBAYARAN & TOMBOL BAYAR (SELALU TAMPIL)
        Container(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
          decoration: BoxDecoration(
            color: AppColors.bgCard,
            border: const Border(
              top: BorderSide(color: AppColors.warmBorder),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 10,
                offset: const Offset(0, -3),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildFormErrorBanner(),
              InkWell(
                onTap: () => setState(() => _agreedToTerms = !_agreedToTerms),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 22,
                        height: 22,
                        child: Checkbox(
                          value: _agreedToTerms,
                          activeColor: AppColors.forest,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          onChanged: (val) =>
                              setState(() => _agreedToTerms = val ?? false),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Saya menyetujui ketentuan perjalanan Open Trip ini.',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Total Pembayaran • $_participantCount orang',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.muted,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Rp ${_formatRupiah(_totalAmount)}',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppColors.forest,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    height: 46,
                    child: ElevatedButton(
                      onPressed: (!_agreedToTerms ||
                              _isProcessing ||
                              _conflictingTicket != null)
                          ? null
                          : _processPayment,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.forest,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: AppColors.warmBorder,
                        disabledForegroundColor: AppColors.muted,
                        padding: const EdgeInsets.symmetric(horizontal: 22),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: _isProcessing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const Text(
                              'Bayar Sekarang',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStepButton({
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: enabled ? AppColors.cream : AppColors.creamSubtle,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: enabled ? AppColors.sageBorder : AppColors.warmBorder,
          ),
        ),
        child: Icon(
          icon,
          size: 16,
          color: enabled ? AppColors.forest : AppColors.muted,
        ),
      ),
    );
  }

  InputDecoration _fieldDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 12, color: AppColors.muted),
      filled: true,
      fillColor: AppColors.bgCard,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.warmBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.forest, width: 1.4),
      ),
    );
  }

  Widget _buildSuccessReceipt() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(
                color: AppColors.success,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                color: Colors.white,
                size: 34,
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Pembayaran Berhasil',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppColors.forest,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'e-Tiket resmi perjalanan Anda sudah aktif',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.bgCard,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.warmBorder),
            ),
            child: Column(
              children: [
                _buildReceiptRow('Kode Booking', _bookingCode, isBold: true),
                const Divider(height: 16, color: AppColors.warmBorder),
                _buildReceiptRow('Destinasi', widget.trip.singleDestination),
                const SizedBox(height: 6),
                _buildReceiptRow(
                  'Total Dibayar',
                  'Rp ${_formatRupiah(_totalAmount)}',
                  valueColor: AppColors.success,
                  isBold: true,
                ),
                const SizedBox(height: 6),
                _buildReceiptRow('Metode Pembayaran', _selectedPaymentMethod),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.forest.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.qr_code_2_rounded,
                        size: 26,
                        color: AppColors.forest,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Tunjukkan e-Tiket ini kepada ${widget.trip.organizer.name} saat di titik kumpul.',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.forest,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (_issuedTicket != null) ...[
            OutlinedButton.icon(
              onPressed: () =>
                  printOrDownloadTripETicketPdf(context, _issuedTicket!),
              icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
              label: const Text(
                'Unduh e-Tiket PDF',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.forest,
                side: const BorderSide(color: AppColors.forest, width: 1.3),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context, true);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  backgroundColor: AppColors.forest,
                  content: Text(
                    'e-Tiket tersimpan di Riwayat Profil & Notifikasi.',
                  ),
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.forest,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const Text(
              'Simpan e-Tiket & Selesai',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReceiptRow(
    String label,
    String value, {
    Color? valueColor,
    bool isBold = false,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
        ),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isBold ? FontWeight.w800 : FontWeight.w700,
              color: valueColor ?? AppColors.ink,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPaymentOption({
    required String id,
    required String name,
    required String desc,
    required IconData icon,
  }) {
    final isSelected = _selectedPaymentMethod == id;

    return GestureDetector(
      onTap: () => setState(() => _selectedPaymentMethod = id),
      child: Container(
        margin: const EdgeInsets.only(bottom: 7),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.successBg : AppColors.bgCard,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? AppColors.success : AppColors.warmBorder,
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 20,
              color: isSelected ? AppColors.success : AppColors.forest,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: isSelected ? AppColors.forest : AppColors.ink,
                    ),
                  ),
                  Text(
                    desc,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              isSelected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_off_rounded,
              color: isSelected ? AppColors.success : AppColors.muted,
              size: 19,
            ),
          ],
        ),
      ),
    );
  }

  String _formatRupiah(int number) {
    return number.toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]}.',
        );
  }
}
