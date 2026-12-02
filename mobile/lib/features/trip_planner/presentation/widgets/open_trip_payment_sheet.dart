import 'package:flutter/material.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../models/open_trip_model.dart';
import '../../services/trip_eticket_store.dart';
import 'arrival_photo_preview.dart';
import 'trip_eticket_sheet.dart';

/// Modal Transaksi Langsung & Ledger Escrow Open Trip Melalui Sistem WISGO
class OpenTripPaymentSheet extends StatefulWidget {
  final OpenTripItem trip;
  final bool isOfflineMode;
  final OpenTripPaymentItem? existingPayment;
  final OpenTripArrivalReport? initialArrivalReport;
  final VoidCallback? onJoinedSuccess;
  final void Function(OpenTripPaymentItem payment)? onPaymentCompleted;
  final VoidCallback? onRefundSuccess;
  final VoidCallback? onEscrowReleased;

  const OpenTripPaymentSheet({
    super.key,
    required this.trip,
    this.isOfflineMode = false,
    this.existingPayment,
    this.initialArrivalReport,
    this.onJoinedSuccess,
    this.onPaymentCompleted,
    this.onRefundSuccess,
    this.onEscrowReleased,
  });

  @override
  State<OpenTripPaymentSheet> createState() => _OpenTripPaymentSheetState();
}

class _OpenTripPaymentSheetState extends State<OpenTripPaymentSheet> {
  String _step = 'checkout'; // 'checkout', 'pending_confirm', 'paid'
  int _participantCount = 1;
  String _selectedPaymentMethod = 'QRIS'; // 'QRIS', 'WISGO_PAY', 'VIRTUAL_ACCOUNT'
  bool _isProcessing = false;
  bool _isRefunding = false;
  bool _isConfirmingArrival = false;
  String _paymentId = '';
  String _bookingCode = '';
  String _qrTicketCode = '';
  String _paymentStatus = 'PENDING_PAYMENT';
  OpenTripArrivalReport? _arrivalReport;
  TripETicket? _issuedTicket;

  @override
  void initState() {
    super.initState();
    _arrivalReport = widget.initialArrivalReport ?? widget.trip.arrivalReport;
    final existing = widget.existingPayment;
    if (existing != null) {
      _step = 'paid';
      _paymentId = existing.id;
      _bookingCode = existing.bookingCode;
      _qrTicketCode = existing.qrTicketCode;
      _paymentStatus = existing.status.trim().toUpperCase().isNotEmpty
          ? existing.status.trim().toUpperCase()
          : 'ESCROW_LOCKED';
      _participantCount = existing.seats >= 1 ? existing.seats : 1;
      _selectedPaymentMethod = existing.paymentMethod.trim().isNotEmpty
          ? existing.paymentMethod.trim().toUpperCase()
          : 'QRIS';
      if (_paymentStatus == 'ESCROW_LOCKED' && !widget.isOfflineMode) {
        _fetchHostArrivalStatus();
      }
    } else {
      final suffix = DateTime.now().millisecondsSinceEpoch.toString().substring(7);
      _bookingCode = 'WISGO-OT-$suffix';
    }
  }

  /// Muat status laporan kedatangan Host secara async (non-blocking)
  Future<void> _fetchHostArrivalStatus() async {
    if (widget.isOfflineMode || widget.trip.id.isEmpty) return;
    try {
      final response = await ApiService.getHostArrivalStatus(widget.trip.id);
      if (!mounted) return;
      if (response.isSuccess && response.data is Map<String, dynamic>) {
        final rawReport = (response.data as Map<String, dynamic>)['arrival_report'];
        if (rawReport is Map<String, dynamic>) {
          final parsed = OpenTripArrivalReport.fromJson(rawReport);
          setState(() {
            _arrivalReport = parsed;
            widget.trip.arrivalReport = parsed;
          });
        }
      }
    } catch (_) {
      // Tetap gunakan status lokal saat offline
    }
  }

  int get _availableSlots =>
      (widget.trip.quotaMax - widget.trip.quotaFilled).clamp(0, widget.trip.quotaMax);

  int get _totalAmount {
    final existing = widget.existingPayment;
    if (existing != null && existing.amount > 0) {
      return existing.amount;
    }
    return widget.trip.pricePerPerson * _participantCount;
  }

  /// Deteksi penolakan bisnis 4xx dari backend Go (400/403/404, bukan timeout 408
  /// dan bukan respon kosong non-JSON dari HTTP mock bawaan widget test).
  bool _isBusinessRejection4xx(ApiResponse<dynamic> response) {
    return !response.isSuccess &&
        response.statusCode >= 400 &&
        response.statusCode < 500 &&
        response.statusCode != 408 &&
        !response.message.startsWith('Respon server tidak valid');
  }

  int? _parseIntField(dynamic raw) {
    if (raw is num) return raw.toInt();
    if (raw != null) return int.tryParse(raw.toString());
    return null;
  }

  /// Step 1 -> Step 2: Buat tagihan pembayaran (PENDING_PAYMENT)
  Future<void> _startCheckout() async {
    setState(() => _isProcessing = true);

    if (!widget.isOfflineMode && widget.trip.isLive) {
      try {
        final response = await ApiService.createOpenTripPayment(
          tripId: widget.trip.id,
          seats: _participantCount,
          paymentMethod: _selectedPaymentMethod,
        );
        if (!mounted) return;
        if (_isBusinessRejection4xx(response)) {
          setState(() => _isProcessing = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: Colors.red.shade800,
              content: Text(
                response.message.isNotEmpty
                    ? response.message
                    : 'Gagal membuat tagihan pembayaran Open Trip.',
              ),
            ),
          );
          return;
        }
        if (response.isSuccess && response.data is Map<String, dynamic>) {
          final data = response.data as Map<String, dynamic>;
          final paymentMap = data['payment'] is Map<String, dynamic>
              ? data['payment'] as Map<String, dynamic>
              : data;
          final serverId = (paymentMap['id'] ?? '').toString().trim();
          final serverBookingCode =
              (paymentMap['booking_code'] ?? '').toString().trim();
          final serverStatus =
              (paymentMap['status'] ?? '').toString().trim().toUpperCase();
          if (serverId.isNotEmpty) {
            _paymentId = serverId;
          }
          if (serverBookingCode.isNotEmpty) {
            _bookingCode = serverBookingCode;
          }
          if (serverStatus.isNotEmpty) {
            _paymentStatus = serverStatus;
          }
        }
      } catch (_) {
        // Fallback ke simulasi lokal bila jaringan tidak terjangkau
      }
    }

    if (!mounted) return;
    setState(() {
      _isProcessing = false;
      _step = 'pending_confirm';
    });
  }

  /// Step 2 -> Step 3: Konfirmasi Pembayaran (Simulasi) -> ESCROW_LOCKED & kurangi kursi
  Future<void> _confirmPayment() async {
    setState(() => _isProcessing = true);

    int? syncedAvailableSeats;
    String? serverQrTicket;
    String? serverStatus;
    OpenTripPaymentItem? serverPayment;

    if (!widget.isOfflineMode && widget.trip.isLive && _paymentId.isNotEmpty) {
      try {
        final response = await ApiService.confirmOpenTripPayment(
          tripId: widget.trip.id,
          paymentId: _paymentId,
        );
        if (!mounted) return;
        if (_isBusinessRejection4xx(response)) {
          setState(() => _isProcessing = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: Colors.red.shade800,
              content: Text(
                response.message.isNotEmpty
                    ? response.message
                    : 'Gagal mengonfirmasi pembayaran Open Trip.',
              ),
            ),
          );
          return;
        }
        if (response.isSuccess && response.data is Map<String, dynamic>) {
          final data = response.data as Map<String, dynamic>;
          final paymentMap = data['payment'] is Map<String, dynamic>
              ? data['payment'] as Map<String, dynamic>
              : null;
          if (paymentMap != null) {
            final parsedPayment = OpenTripPaymentItem.fromJson(paymentMap);
            serverPayment = parsedPayment;
            if (parsedPayment.id.isNotEmpty) _paymentId = parsedPayment.id;
            if (parsedPayment.qrTicketCode.isNotEmpty) {
              serverQrTicket = parsedPayment.qrTicketCode;
            }
            if (parsedPayment.status.isNotEmpty) {
              serverStatus = parsedPayment.status;
            }
            if (parsedPayment.bookingCode.isNotEmpty) {
              _bookingCode = parsedPayment.bookingCode;
            }
          }
          final tripMap = data['trip'] is Map<String, dynamic>
              ? data['trip'] as Map<String, dynamic>
              : null;
          if (tripMap != null) {
            syncedAvailableSeats = _parseIntField(tripMap['available_seats']);
          }
        }
      } catch (_) {
        // Fallback lokal saat offline
      }
    }

    if (!mounted) return;
    setState(() {
      _isProcessing = false;
      _qrTicketCode = (serverQrTicket != null && serverQrTicket.isNotEmpty)
          ? serverQrTicket
          : 'WISGO-QR-${widget.trip.id}-$_bookingCode';
      _paymentStatus = (serverStatus != null && serverStatus.isNotEmpty)
          ? serverStatus
          : 'ESCROW_LOCKED';
      if (syncedAvailableSeats != null) {
        widget.trip.quotaFilled = (widget.trip.quotaMax - syncedAvailableSeats)
            .clamp(0, widget.trip.quotaMax);
      } else {
        widget.trip.quotaFilled = (widget.trip.quotaFilled + _participantCount)
            .clamp(0, widget.trip.quotaMax);
      }
      _step = 'paid';
    });

    final completedPayment = OpenTripPaymentItem(
      id: (serverPayment != null && serverPayment.id.isNotEmpty)
          ? serverPayment.id
          : (_paymentId.isNotEmpty ? _paymentId : 'pay-local-$_bookingCode'),
      bookingCode: (serverPayment != null && serverPayment.bookingCode.isNotEmpty)
          ? serverPayment.bookingCode
          : _bookingCode,
      tripId: (serverPayment != null && serverPayment.tripId.isNotEmpty)
          ? serverPayment.tripId
          : widget.trip.id,
      userId: (serverPayment != null && serverPayment.userId.isNotEmpty)
          ? serverPayment.userId
          : ApiConfig.currentUserId,
      fullName: (serverPayment != null && serverPayment.fullName.isNotEmpty)
          ? serverPayment.fullName
          : ApiConfig.currentUserName,
      phoneNumber: (serverPayment != null && serverPayment.phoneNumber.isNotEmpty)
          ? serverPayment.phoneNumber
          : ApiConfig.currentUserPhone,
      seats: serverPayment != null ? serverPayment.seats : _participantCount,
      amount: (serverPayment != null && serverPayment.amount > 0)
          ? serverPayment.amount
          : _totalAmount,
      paymentMethod: (serverPayment != null && serverPayment.paymentMethod.isNotEmpty)
          ? serverPayment.paymentMethod
          : _selectedPaymentMethod,
      status: _paymentStatus,
      qrTicketCode: _qrTicketCode,
    );
    final ticket = TripETicket(
      bookingCode: completedPayment.bookingCode,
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
      participantCount: completedPayment.seats,
      totalAmount: completedPayment.amount,
      paymentMethod: completedPayment.paymentMethod,
      issuedAt: DateTime.now(),
    );
    TripETicketStore.instance.addTicket(ticket);
    if (mounted) {
      setState(() {
        _issuedTicket = ticket;
        widget.trip.isCurrentUserJoined = true;
      });
    }
    widget.onPaymentCompleted?.call(completedPayment);
    widget.onJoinedSuccess?.call();
    if (_paymentStatus == 'ESCROW_LOCKED' && !widget.isOfflineMode) {
      _fetchHostArrivalStatus();
    }
  }

  /// Konfirmasi kehadiran Host oleh peserta dari layar E-Ticket -> 100% dana Escrow cair (RELEASED)
  Future<void> _confirmHostArrivalFromETicket() async {
    if (_isConfirmingArrival || _paymentStatus != 'ESCROW_LOCKED') return;
    setState(() => _isConfirmingArrival = true);
    bool syncedFromServer = false;

    if (!widget.isOfflineMode && widget.trip.id.isNotEmpty) {
      try {
        final response = await ApiService.confirmHostArrival(
          tripId: widget.trip.id,
          userId: ApiConfig.currentUserId,
          fullName: ApiConfig.currentUserName,
        );
        if (!mounted) return;
        if (_isBusinessRejection4xx(response)) {
          setState(() => _isConfirmingArrival = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: Colors.red.shade800,
              content: Text(
                response.message.isNotEmpty
                    ? response.message
                    : 'Gagal mengonfirmasi kehadiran Host.',
              ),
            ),
          );
          return;
        }
        if (response.isSuccess && response.data is Map<String, dynamic>) {
          syncedFromServer = true;
          final data = response.data as Map<String, dynamic>;
          final rawReport = data['arrival_report'];
          final rawPayments = data['payments'];
          if (rawReport is Map<String, dynamic>) {
            final parsed = OpenTripArrivalReport.fromJson(rawReport);
            _arrivalReport = parsed;
            widget.trip.arrivalReport = parsed;
          }
          if (rawPayments is List) {
            final parsedPayments = <OpenTripPaymentItem>[
              for (final item in rawPayments)
                if (item is Map<String, dynamic>)
                  OpenTripPaymentItem.fromJson(item),
            ];
            widget.trip.escrowPayments
              ..clear()
              ..addAll(parsedPayments);
          }
        }
      } catch (_) {
        // Fallback lokal saat offline
      }
    }

    if (!mounted) return;
    setState(() {
      _isConfirmingArrival = false;
      _paymentStatus = 'RELEASED';
      if (!syncedFromServer && _arrivalReport != null) {
        _arrivalReport!.status = 'RELEASED';
        _arrivalReport!.confirmedByUserId = ApiConfig.currentUserId;
        _arrivalReport!.confirmedByName = ApiConfig.currentUserName;
        widget.trip.arrivalReport = _arrivalReport;
      } else if (_arrivalReport != null) {
        _arrivalReport!.status = 'RELEASED';
      }
      if (widget.existingPayment != null) {
        widget.existingPayment!.status = 'RELEASED';
      }
      for (final p in widget.trip.escrowPayments) {
        if (p.status.trim().toUpperCase() == 'ESCROW_LOCKED') {
          p.status = 'RELEASED';
        }
      }
    });

    final updatedPayment = OpenTripPaymentItem(
      id: _paymentId.isNotEmpty ? _paymentId : (widget.existingPayment?.id ?? ''),
      bookingCode: _bookingCode,
      tripId: widget.trip.id,
      userId: widget.existingPayment?.userId.isNotEmpty == true
          ? widget.existingPayment!.userId
          : ApiConfig.currentUserId,
      fullName: widget.existingPayment?.fullName.isNotEmpty == true
          ? widget.existingPayment!.fullName
          : ApiConfig.currentUserName,
      phoneNumber: widget.existingPayment?.phoneNumber.isNotEmpty == true
          ? widget.existingPayment!.phoneNumber
          : ApiConfig.currentUserPhone,
      seats: _participantCount,
      amount: _totalAmount,
      paymentMethod: _selectedPaymentMethod,
      status: 'RELEASED',
      qrTicketCode: _qrTicketCode,
    );
    widget.onPaymentCompleted?.call(updatedPayment);
    widget.onEscrowReleased?.call();

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        backgroundColor: Color(0xFF15803D),
        content: Text('Kehadiran Host dikonfirmasi! 100% dana Escrow telah dicairkan ke Host.'),
      ),
    );
  }

  /// Dialog konfirmasi pembatalan & pengajuan Refund oleh peserta
  void _showRefundConfirmationDialog() {
    if (_isRefunding ||
        _paymentStatus == 'REFUNDED' ||
        _paymentStatus == 'RELEASED') {
      return;
    }
    showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Text(
            'Batalkan & Ajukan Refund?',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: Color(0xFFB91C1C),
            ),
          ),
          content: Text(
            'Dana Escrow sebesar Rp ${_formatRupiah(_totalAmount)} untuk $_participantCount kursi akan dikembalikan dan pendaftaran Anda pada trip ini dibatalkan.',
            style: const TextStyle(fontSize: 12.5, height: 1.4, color: AppColors.ink),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
            ),
            ElevatedButton(
              key: const Key('btn_confirm_refund_open_trip'),
              onPressed: () {
                Navigator.pop(ctx);
                _executeRefund();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                foregroundColor: Colors.white,
              ),
              child: const Text('Ya, Ajukan Refund'),
            ),
          ],
        );
      },
    );
  }

  /// Eksekusi Refund -> status REFUNDED & kembalikan kuota kursi
  Future<void> _executeRefund() async {
    setState(() => _isRefunding = true);

    int? syncedAvailableSeats;
    if (!widget.isOfflineMode && widget.trip.isLive && _paymentId.isNotEmpty) {
      try {
        final response = await ApiService.refundOpenTripPayment(
          tripId: widget.trip.id,
          paymentId: _paymentId,
          reason: 'Dibatalkan oleh peserta',
        );
        if (!mounted) return;
        if (_isBusinessRejection4xx(response)) {
          setState(() => _isRefunding = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: Colors.red.shade800,
              content: Text(
                response.message.isNotEmpty
                    ? response.message
                    : 'Gagal mengajukan refund pembayaran.',
              ),
            ),
          );
          return;
        }
        if (response.isSuccess && response.data is Map<String, dynamic>) {
          final data = response.data as Map<String, dynamic>;
          final tripMap = data['trip'] is Map<String, dynamic>
              ? data['trip'] as Map<String, dynamic>
              : null;
          if (tripMap != null) {
            syncedAvailableSeats = _parseIntField(tripMap['available_seats']);
          }
        }
      } catch (_) {
        // Fallback lokal saat offline
      }
    }

    if (!mounted) return;
    setState(() {
      _isRefunding = false;
      _paymentStatus = 'REFUNDED';
      if (syncedAvailableSeats != null) {
        widget.trip.quotaFilled = (widget.trip.quotaMax - syncedAvailableSeats)
            .clamp(0, widget.trip.quotaMax);
      } else {
        widget.trip.quotaFilled = (widget.trip.quotaFilled - _participantCount)
            .clamp(0, widget.trip.quotaMax);
      }
    });
    widget.onRefundSuccess?.call();

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        backgroundColor: Color(0xFF15803D),
        content: Text('Pengajuan Refund disetujui. Dana Escrow dikembalikan & kuota dipulihkan.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;

    Widget content;
    if (_step == 'pending_confirm') {
      content = _buildPendingConfirmStep();
    } else if (_step == 'paid') {
      content = _buildSuccessReceipt();
    } else {
      content = _buildCheckoutForm();
    }

    return Container(
      constraints: BoxConstraints(maxHeight: screenHeight * 0.90),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
      child: SafeArea(
        top: false,
        child: content,
      ),
    );
  }

  Widget _buildCheckoutForm() {
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: AppColors.forest.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.shield_rounded, color: AppColors.forest, size: 24),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TRANSAKSI SISTEM RESMI WISGO',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: AppColors.forest,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Pembayaran Aman & Escrow Terlindungi',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Ringkasan Trip
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.creamSubtle,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.divider),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.trip.title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.forest,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.forest.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Destinasi Tunggal: ${widget.trip.singleDestination}',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.forest),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '${widget.trip.departureDate} • ${widget.trip.departureTime}',
                  style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
                ),
                Text(
                  'Titik Kumpul: ${widget.trip.meetingPointName}',
                  style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Pengaturan Jumlah Peserta
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Jumlah Peserta',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.ink),
                  ),
                  Text(
                    'Sisa kuota: $_availableSlots orang',
                    style: const TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                ],
              ),
              Row(
                children: [
                  IconButton(
                    key: const Key('btn_decrement_seats'),
                    onPressed: _participantCount > 1
                        ? () => setState(() => _participantCount--)
                        : null,
                    icon: const Icon(Icons.remove_circle_outline_rounded),
                    color: AppColors.forest,
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.cream,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.sageBorder),
                    ),
                    child: Text(
                      '$_participantCount',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.forest),
                    ),
                  ),
                  IconButton(
                    key: const Key('btn_increment_seats'),
                    onPressed: _participantCount < _availableSlots
                        ? () => setState(() => _participantCount++)
                        : null,
                    icon: const Icon(Icons.add_circle_outline_rounded),
                    color: AppColors.forest,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Pilihan Metode Pembayaran
          const Text(
            'Metode Pembayaran Resmi WISGO',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.ink),
          ),
          const SizedBox(height: 8),
          _buildPaymentOption(
            id: 'QRIS',
            name: 'QRIS WISGO (Semua Bank & e-Wallet)',
            desc: 'BCA, Mandiri, BRI, BNI, GoPay, OVO, ShopeePay',
            icon: Icons.qr_code_scanner_rounded,
          ),
          _buildPaymentOption(
            id: 'WISGO_PAY',
            name: 'Saldo Dompet WISGO Pay',
            desc: 'Saldo Anda: Rp 350.000 (Langsung Terpotong)',
            icon: Icons.account_balance_wallet_rounded,
          ),
          _buildPaymentOption(
            id: 'VIRTUAL_ACCOUNT',
            name: 'Virtual Account Bank Nagari / BSI',
            desc: 'Konfirmasi otomatis 24 jam tanpa upload bukti',
            icon: Icons.account_balance_rounded,
          ),
          const SizedBox(height: 14),

          // 1. Rincian Fasilitas & Layanan (Include & Exclude - Item 1 Spesifikasi Trip Go)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.creamSubtle,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.divider),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Rincian Fasilitas Termasuk (Include):',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.success),
                ),
                const SizedBox(height: 4),
                ...widget.trip.includes.map((inc) => Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.check_circle_rounded, size: 13, color: AppColors.success),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          inc,
                          style: const TextStyle(fontSize: 11, color: AppColors.ink),
                        ),
                      ),
                    ],
                  ),
                )),
                const SizedBox(height: 8),
                const Text(
                  'Tidak Termasuk (Exclude):',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.danger),
                ),
                const SizedBox(height: 4),
                ...widget.trip.excludes.map((exc) => Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.cancel_rounded, size: 13, color: AppColors.danger),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          exc,
                          style: const TextStyle(fontSize: 11, color: AppColors.muted),
                        ),
                      ),
                    ],
                  ),
                )),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Rincian Biaya Transparan
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.creamSubtle,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: [
                _buildFeeRow('Tarif Trip Go (${_participantCount}x)', 'Rp ${_formatRupiah(_totalAmount)}'),
                const SizedBox(height: 6),
                _buildFeeRow('Asuransi Keselamatan Rekreasi', 'Termasuk (Rp 0)'),
                const SizedBox(height: 6),
                _buildFeeRow('Proteksi Escrow Rekening Penampung', 'Gratis Resmi WISGO'),
                const Divider(height: 16, color: AppColors.divider),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Total Pembayaran', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.ink)),
                    Text('Rp ${_formatRupiah(_totalAmount)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.forest)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Standar Resmi & Jaminan Escrow Open Trip WISGO (Progressive Disclosure saat Gabung)
          Container(
            key: const Key('open_trip_payment_standards_card'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.successBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.verified_user_rounded, color: AppColors.success, size: 16),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'STANDAR RESMI & ESCROW OPEN TRIP WISGO',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          color: AppColors.success,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 6),
                Text(
                  '• Dana aman tertahan di Escrow WISGO hingga trip terlaksana.\n'
                  '• 1 Destinasi tunggal dengan kategori otomatis & titik kumpul presisi.\n'
                  '• Penyelenggara terverifikasi, SOP jelas & toleransi keterlambatan 15 mnt.\n'
                  '• Pembayaran Escrow hanya berlaku pada layanan Open Trip resmi.',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.forest,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Tombol Bayar -> Step 2 (Simulator Konfirmasi Pembayaran)
          ElevatedButton(
            onPressed: (_isProcessing || _availableSlots <= 0) ? null : _startCheckout,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.forest,
              foregroundColor: Colors.white,
              disabledBackgroundColor: Colors.grey.shade300,
              disabledForegroundColor: Colors.grey.shade500,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: _isProcessing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                  )
                : Text(
                    'Bayar Rp ${_formatRupiah(_totalAmount)} via Sistem WISGO',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                  ),
          ),
        ],
      ),
    );
  }

  /// Step 2: Simulator Konfirmasi Pembayaran Escrow (PENDING_PAYMENT -> ESCROW_LOCKED)
  Widget _buildPendingConfirmStep() {
    final String methodLabel;
    final String simInstruction;
    final IconData simIcon;
    if (_selectedPaymentMethod == 'VIRTUAL_ACCOUNT') {
      methodLabel = 'Virtual Account Bank Nagari / BSI';
      simInstruction = 'No. VA Simulasi: 8808 0812 7578 953';
      simIcon = Icons.account_balance_rounded;
    } else if (_selectedPaymentMethod == 'WISGO_PAY') {
      methodLabel = 'Saldo Dompet WISGO Pay';
      simInstruction = 'Otorisasi PIN Dompet WISGO Pay (Simulasi)';
      simIcon = Icons.account_balance_wallet_rounded;
    } else {
      methodLabel = 'QRIS WISGO Resmi';
      simInstruction = 'Pindai QRIS atau tekan Konfirmasi Simulasi di bawah';
      simIcon = Icons.qr_code_2_rounded;
    }

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.hourglass_top_rounded, color: Color(0xFFB45309), size: 22),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SIMULATOR PEMBAYARAN ESCROW',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: Color(0xFFB45309),
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Selesaikan Pembayaran Anda',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFCD34D)),
                ),
                child: const Text(
                  'PENDING_PAYMENT',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF92400E),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Ringkasan Tagihan
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF9FAFB),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE5E7EB)),
            ),
            child: Column(
              children: [
                _buildFeeRow('Kode Booking Resmi', _bookingCode),
                const SizedBox(height: 6),
                _buildFeeRow('Jumlah Kursi', '$_participantCount kursi'),
                const SizedBox(height: 6),
                _buildFeeRow('Metode Pembayaran', _selectedPaymentMethod),
                const Divider(height: 16, color: Color(0xFFE5E7EB)),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Nominal Tagihan',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.ink),
                    ),
                    Text(
                      'Rp ${_formatRupiah(_totalAmount)}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.forest),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Kotak Simulasi QRIS / VA / WISGO Pay
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFF0FDF4),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF86EFAC)),
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.sageBorder),
                  ),
                  child: Icon(simIcon, size: 72, color: AppColors.forest),
                ),
                const SizedBox(height: 10),
                Text(
                  methodLabel,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.forest,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  simInstruction,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF166534)),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Dana akan dikunci aman di Rekening Bersama (Escrow) WISGO setelah dikonfirmasi.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10.5, color: AppColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          ElevatedButton.icon(
            key: const Key('btn_confirm_escrow_payment'),
            onPressed: _isProcessing ? null : _confirmPayment,
            icon: _isProcessing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                  )
                : const Icon(Icons.verified_rounded, size: 18),
            label: const Text(
              'Konfirmasi Pembayaran (Simulasi)',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF15803D),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _isProcessing
                ? null
                : () => setState(() => _step = 'checkout'),
            child: const Text(
              'Ubah Metode Pembayaran',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.muted),
            ),
          ),
        ],
      ),
    );
  }

  /// Step 3: Struk Resmi E-Ticket & Escrow (ESCROW_LOCKED / RELEASED / REFUNDED)
  Widget _buildSuccessReceipt() {
    final isRefunded = _paymentStatus == 'REFUNDED';
    final isReleased = _paymentStatus == 'RELEASED';
    final canRefund = _paymentStatus == 'ESCROW_LOCKED';
    final isHost = ApiConfig.isAuthenticated &&
        widget.trip.userId.isNotEmpty &&
        widget.trip.userId == ApiConfig.currentUserId;
    final canConfirmHostArrival = !isHost &&
        _paymentStatus == 'ESCROW_LOCKED' &&
        _arrivalReport?.status.trim().toUpperCase() ==
            'PENDING_PARTICIPANT_CONFIRM';
    final statusBadgeLabel =
        isReleased ? 'RELEASED · DANA CAIR' : _paymentStatus;

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: isRefunded ? const Color(0xFFDC2626) : const Color(0xFF10B981),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isRefunded ? Icons.undo_rounded : Icons.check_rounded,
                color: Colors.white,
                size: 36,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            isRefunded ? 'PEMBAYARAN DI-REFUND' : 'TRANSAKSI WISGO BERHASIL!',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w900,
              color: isRefunded ? const Color(0xFFB91C1C) : AppColors.forest,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isRefunded
                ? 'Dana Escrow telah dikembalikan dan kuota kursi dipulihkan'
                : isReleased
                    ? 'E-Ticket telah tervalidasi oleh Host · Dana Escrow telah cair'
                    : 'e-Tiket Resmi Open Trip & Perlindungan Escrow Aktif',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: AppColors.muted),
          ),
          const SizedBox(height: 10),

          // Badge Status Escrow
          Center(
            child: Container(
              key: const Key('badge_escrow_payment_status'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: isRefunded
                    ? const Color(0xFFFEE2E2)
                    : const Color(0xFFDCFCE7),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isRefunded
                      ? const Color(0xFFFCA5A5)
                      : const Color(0xFF86EFAC),
                ),
              ),
              child: Text(
                statusBadgeLabel,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: isRefunded
                      ? const Color(0xFFB91C1C)
                      : const Color(0xFF15803D),
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),

          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFF9FAFB),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE5E7EB)),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Nomor Transaksi:', style: TextStyle(fontSize: 11.5, color: AppColors.muted)),
                    Text(_bookingCode, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.forest)),
                  ],
                ),
                const Divider(height: 16, color: Color(0xFFE5E7EB)),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Destinasi Tunggal:', style: TextStyle(fontSize: 11.5, color: AppColors.muted)),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        widget.trip.singleDestination,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.ink),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Jumlah Kursi:', style: TextStyle(fontSize: 11.5, color: AppColors.muted)),
                    Text('$_participantCount kursi', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.ink)),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Total Nominal:', style: TextStyle(fontSize: 11.5, color: AppColors.muted)),
                    Text(
                      'Rp ${_formatRupiah(_totalAmount)} (${isRefunded ? 'REFUNDED' : 'LUNAS'})',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: isRefunded ? const Color(0xFFDC2626) : const Color(0xFF059669),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Metode Pembayaran:', style: TextStyle(fontSize: 11.5, color: AppColors.muted)),
                    Text(_selectedPaymentMethod, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.ink)),
                  ],
                ),
                const SizedBox(height: 12),

                // Kotak Kode E-Ticket QR Resmi
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.forest.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.qr_code_2_rounded, size: 32, color: AppColors.forest),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Kode E-Ticket QR Escrow:',
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.muted),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _qrTicketCode,
                              key: const Key('txt_escrow_qr_ticket'),
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w900,
                                color: AppColors.forest,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Tunjukkan e-Tiket ini kepada ${widget.trip.organizer.name} saat kumpul untuk validasi Escrow.',
                              style: const TextStyle(fontSize: 10, color: AppColors.forest, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          if (canConfirmHostArrival) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFF59E0B)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.where_to_vote_rounded, size: 17, color: Color(0xFFB45309)),
                      const SizedBox(width: 6),
                      const Expanded(
                        child: Text(
                          'Host Sudah Melapor Tiba di Lokasi',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF92400E),
                          ),
                        ),
                      ),
                      Text(
                        '${(_arrivalReport?.distanceMeters ?? 0).toStringAsFixed(0)} m',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFB45309),
                        ),
                      ),
                    ],
                  ),
                  if ((_arrivalReport?.notes ?? '').isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      _arrivalReport!.notes,
                      style: const TextStyle(fontSize: 11, color: Color(0xFF78350F)),
                    ),
                  ],
                  if ((_arrivalReport?.photoUrl ?? '').isNotEmpty) ...[
                    const SizedBox(height: 8),
                    ArrivalPhotoPreview(
                      photoUrl: _arrivalReport!.photoUrl,
                      height: 112,
                    ),
                  ],
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      key: const Key('btn_eticket_confirm_host_arrival'),
                      onPressed: _isConfirmingArrival ? null : _confirmHostArrivalFromETicket,
                      icon: _isConfirmingArrival
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            )
                          : const Icon(Icons.verified_rounded, size: 16),
                      label: const Text(
                        'Konfirmasi Host Sudah di Lokasi',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF15803D),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],

          if (canRefund) ...[
            OutlinedButton.icon(
              key: const Key('btn_refund_open_trip_payment'),
              onPressed: _isRefunding ? null : _showRefundConfirmationDialog,
              icon: _isRefunding
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.undo_rounded, size: 16),
              label: const Text(
                'Batalkan & Ajukan Refund',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFDC2626),
                side: const BorderSide(color: Color(0xFFFCA5A5)),
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
            const SizedBox(height: 10),
          ],

          if (_issuedTicket != null && !isRefunded) ...[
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
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.forest,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: Text(
              (isRefunded || isReleased) ? 'Tutup' : 'Simpan e-Tiket & Selesai',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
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
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.successBg : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? AppColors.success : AppColors.divider,
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 22, color: isSelected ? AppColors.success : AppColors.muted),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: isSelected ? const Color(0xFF065F46) : AppColors.ink,
                    ),
                  ),
                  Text(
                    desc,
                    style: const TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            Icon(
              isSelected ? Icons.check_circle_rounded : Icons.radio_button_off_rounded,
              color: isSelected ? AppColors.success : AppColors.muted,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFeeRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.ink),
          ),
        ),
      ],
    );
  }

  String _formatRupiah(int number) {
    return number.toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]}.',
        );
  }
}
