import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:rancakin_mobile/core/security/input_security.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/auth_guard_dialog.dart';
import '../../../../core/widgets/wisgo_destination_image.dart';
import '../../../fe1_visual_map/destination_detail/widgets/destination_share_poster_sheet.dart';
import '../../../reports/services/destination_closure_report_service.dart';
import '../../../fair_price/data/models/fair_price_tariff_model.dart';
import '../../models/open_trip_model.dart';
import '../../services/trip_eticket_store.dart';
import 'google_maps_meeting_point_sheet.dart';
import 'open_trip_offline_rules_sheet.dart';
import 'open_trip_payment_sheet.dart';
import 'trip_eticket_sheet.dart';
import 'trip_go_agreement_dialog.dart';
import 'trip_group_chat_sheet.dart';
import 'verified_organizer_sheet.dart';

/// Halaman Penuh Detail & Kelola Open Trip (Selaras dengan DestinationDetailScreen di Beranda)
/// Mengimplementasikan alur interaksi resmi BE-2:
/// - GET /api/v1/community/shared-trips/:id (Detail Trip + Daftar Peserta)
/// - POST /api/v1/community/shared-trips/:id/join (Gabung untuk Tamu / Non-Host)
/// - PUT /api/v1/community/shared-trips/:id (Edit semua field untuk Host)
/// - DELETE /api/v1/community/shared-trips/:id (Hapus Trip untuk Host)
typedef OpenTripDetailScreen = OpenTripDetailSheet;

class OpenTripDetailSheet extends StatefulWidget {
  final OpenTripItem trip;
  final ValueChanged<OpenTripItem>? onTripUpdated;
  final ValueChanged<String>? onTripDeleted;
  final bool initialOpenEdit;
  final bool isOfflineMode;

  const OpenTripDetailSheet({
    super.key,
    required this.trip,
    this.onTripUpdated,
    this.onTripDeleted,
    this.initialOpenEdit = false,
    this.isOfflineMode = false,
  });

  @override
  State<OpenTripDetailSheet> createState() => _OpenTripDetailSheetState();
}

class _OpenTripDetailSheetState extends State<OpenTripDetailSheet> {
  late OpenTripItem _currentTrip;
  bool _isLoading = true;
  final bool _isJoining = false;
  List<OpenTripParticipant> _participants = [];
  int _totalParticipants = 0;
  String? _actionErrorMessage;
  String? _copiedEmergencyUserId;

  @override
  void initState() {
    super.initState();
    _currentTrip = widget.trip;
    OrganizerNotificationBridge.latestNotif
        .addListener(_onAdminVerificationNotif);
    _loadTripDetail();
    if (widget.initialOpenEdit) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _isHost) {
          _openEditTripForm();
        }
      });
    }
  }

  @override
  void dispose() {
    OrganizerNotificationBridge.latestNotif
        .removeListener(_onAdminVerificationNotif);
    super.dispose();
  }

  void _onAdminVerificationNotif() {
    final notif = OrganizerNotificationBridge.latestNotif.value;
    if (!mounted || notif == null) return;
    if (notif['tripId']?.toString() != _currentTrip.id) return;
    unawaited(_loadTripDetail());
  }

  bool get _isHost => _currentTrip.isCurrentUserHost;

  bool get _hasJoined {
    return _currentTrip.isCurrentUserJoined ||
        _currentTrip.isRegisteredAndPaid ||
        (ApiConfig.isAuthenticated &&
            _participants.any((p) => p.userId == ApiConfig.currentUserId));
  }

  int get _availableSeats => _currentTrip.quotaMax - _currentTrip.quotaFilled;
  bool get _isQuotaFull => _availableSeats <= 0;

  int get _paidParticipantsCount => _participants
      .where((p) =>
          p.paymentStatus == 'ESCROW_LOCKED' || p.paymentStatus == 'RELEASED')
      .length;

  int get _escrowLockedTotal => _participants
      .where((p) => p.paymentStatus == 'ESCROW_LOCKED')
      .fold<int>(0, (sum, p) => sum + (p.totalPaid > 0 ? p.totalPaid : 0));

  ({String label, Color bg, Color fg}) _paymentStatusMeta(String rawStatus) {
    switch (rawStatus.trim().toUpperCase()) {
      case 'ESCROW_LOCKED':
        return (
          label: 'Dana Terkunci',
          bg: AppColors.warningBg,
          fg: AppColors.warningDark,
        );
      case 'RELEASED':
        return (
          label: 'Sudah Cair',
          bg: AppColors.successBg,
          fg: AppColors.success,
        );
      case 'REFUNDED':
        return (
          label: 'Refund',
          bg: AppColors.infoBg,
          fg: AppColors.info,
        );
      case 'PENDING':
      case 'PENDING_PAYMENT':
        return (
          label: 'Menunggu Bayar',
          bg: AppColors.creamSubtle,
          fg: AppColors.muted,
        );
      default:
        return (
          label: 'Belum Bayar',
          bg: AppColors.dangerBg,
          fg: AppColors.danger,
        );
    }
  }

  Widget _buildHostSummaryCard() {
    Widget statTile({
      required String label,
      required String value,
      required Color valueColor,
      required IconData icon,
    }) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.cream,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.warmBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 13, color: AppColors.muted),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: valueColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      key: const Key('host_summary_card'),
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.bgCard,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.sageBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.dashboard_rounded, size: 16, color: AppColors.forest),
              SizedBox(width: 6),
              Text(
                'RINGKASAN HOST',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                  color: AppColors.forest,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              statTile(
                label: 'Terdaftar',
                value: '$_totalParticipants org',
                valueColor: AppColors.ink,
                icon: Icons.group_rounded,
              ),
              const SizedBox(width: 8),
              statTile(
                label: 'Sudah Bayar',
                value: '$_paidParticipantsCount org',
                valueColor: AppColors.success,
                icon: Icons.verified_rounded,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              statTile(
                label: 'Escrow Terkunci',
                value: 'Rp ${_formatRupiah(_escrowLockedTotal)}',
                valueColor: AppColors.warningDark,
                icon: Icons.lock_outline_rounded,
              ),
              const SizedBox(width: 8),
              statTile(
                label: 'Sisa Kuota',
                value: '$_availableSeats kursi',
                valueColor: _isQuotaFull ? AppColors.terracotta : AppColors.forest,
                icon: Icons.event_seat_rounded,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHostTripStatusBanner() {
    final isApproved =
        _currentTrip.verificationStatus == TripVerificationStatus.approved;
    final isRejected =
        _currentTrip.verificationStatus == TripVerificationStatus.rejected;
    final bgColor = isApproved
        ? AppColors.successBg
        : (isRejected ? AppColors.dangerBg : AppColors.warningBg);
    final borderColor = isApproved
        ? AppColors.successBorder
        : (isRejected
            ? AppColors.danger.withValues(alpha: 0.35)
            : AppColors.warning.withValues(alpha: 0.45));
    final accentColor = isApproved
        ? AppColors.success
        : (isRejected ? AppColors.danger : AppColors.warningDark);
    final title = isApproved
        ? 'Trip Tayang & Disetujui Admin ✓'
        : (isRejected
            ? 'Pengajuan Ditolak Admin'
            : 'Menunggu Verifikasi Admin WISGO');
    final subtitle = isApproved
        ? 'Trip Go Anda aktif dan dapat dipesan wisatawan.'
        : (isRejected
            ? (_currentTrip.adminRejectionReason ??
                'Perbarui data trip lalu ajukan kembali.')
            : 'Tim Admin sedang meninjau kelengkapan Open Trip Anda.');

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isApproved
                ? Icons.verified_rounded
                : (isRejected
                    ? Icons.cancel_rounded
                    : Icons.hourglass_top_rounded),
            size: 20,
            color: accentColor,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: accentColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHostParticipantsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Daftar Peserta Bergabung ($_totalParticipants)',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.forest,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.sage,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Sisa $_availableSeats',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: AppColors.forest,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_participants.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.sageBorder),
            ),
            child: const Column(
              children: [
                Icon(Icons.people_outline_rounded,
                    size: 36, color: AppColors.muted),
                SizedBox(height: 8),
                Text(
                  'Belum ada peserta yang bergabung',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _participants.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final p = _participants[index];
              final statusMeta = _paymentStatusMeta(p.paymentStatus);
              final seatText = p.bookingCode.isNotEmpty
                  ? '${p.bookingCode} • ${p.seatCount} kursi'
                  : '${p.seatCount} kursi • Gabung: ${p.joinedAt}';
              final amountText = p.totalPaid > 0
                  ? ' • Rp ${_formatRupiah(p.totalPaid)}'
                  : '';
              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.sageBorder),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: AppColors.sage,
                      child: Text(
                        p.fullName.isNotEmpty
                            ? p.fullName[0].toUpperCase()
                            : 'P',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppColors.forest,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                p.fullName,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.ink,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: statusMeta.bg,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  statusMeta.label,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: statusMeta.fg,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '$seatText$amountText',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.forest,
                            ),
                          ),
                          if (p.phoneNumber.trim().isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              'HP / WA: ${p.phoneNumber}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                          if (p.specialNotes.trim().isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              'Catatan: ${p.specialNotes}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                          if (p.emergencyContact.trim().isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.coralTint,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.emergency_rounded,
                                    size: 13,
                                    color: AppColors.terracotta,
                                  ),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: Text(
                                      'Darurat: ${p.emergencyContact}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.terracotta,
                                      ),
                                    ),
                                  ),
                                  InkWell(
                                    onTap: () {
                                      Clipboard.setData(
                                        ClipboardData(
                                          text: p.emergencyContact,
                                        ),
                                      );
                                      setState(() =>
                                          _copiedEmergencyUserId = p.userId);
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.only(left: 6),
                                      child: Text(
                                        _copiedEmergencyUserId == p.userId
                                            ? 'Tersalin ✓'
                                            : 'Salin',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.forest,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: IconButton(
                        tooltip: 'Buka Grup Chat Trip',
                        icon: const Icon(
                          Icons.forum_outlined,
                          color: AppColors.forest,
                          size: 20,
                        ),
                        onPressed: () {
                          showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            backgroundColor: Colors.transparent,
                            builder: (_) => TripGroupChatSheet(
                              trip: _currentTrip,
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        const SizedBox(height: 16),
      ],
    );
  }

  String _formatRupiah(int number) {
    return number.toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]}.',
        );
  }

  Future<void> _loadTripDetail() async {
    setState(() => _isLoading = true);
    try {
      final response = await ApiService.getSharedTripDetail(_currentTrip.id);
      if (!mounted) return;

      if (response.isSuccess && response.data is Map<String, dynamic>) {
        final data = response.data as Map<String, dynamic>;
        final tripData = data['trip'];
        if (tripData is Map<String, dynamic>) {
          final refreshed = OpenTripItem.fromBackendJson(
            tripData,
            destinations: kAllSumbarDestinations,
            isJoined: _currentTrip.isCurrentUserJoined,
            isCreatedByCurrentUser: _currentTrip.isCreatedByCurrentUser,
          );
          _currentTrip = refreshed.copyWith(
            paidBookingCode: _currentTrip.paidBookingCode,
            isScheduleReviewed: _currentTrip.isScheduleReviewed,
            isReadinessFinalized: _currentTrip.isReadinessFinalized,
            isTripCompleted: _currentTrip.isTripCompleted,
            hasReviewedOrganizer: _currentTrip.hasReviewedOrganizer,
            readinessChecklist: _currentTrip.readinessChecklist,
            packingList: _currentTrip.packingList,
          );
        }

        final pList = data['participants'];
        if (pList is List) {
          _participants = pList
              .whereType<Map<String, dynamic>>()
              .map((j) => OpenTripParticipant.fromJson(j))
              .toList();
        }
        _totalParticipants =
            (data['total_participants'] as int?) ?? _participants.length;

        // Sinkronkan balik ke objek trip induk agar Card & Hub langsung menampilkan jumlah peserta terbaru
        widget.trip.participants
          ..clear()
          ..addAll(_participants);
        widget.trip.participantCount = _totalParticipants;
        widget.trip.quotaMax = _currentTrip.quotaMax;
        widget.trip.quotaFilled = _currentTrip.quotaFilled;
        _currentTrip = _currentTrip.copyWith(
          participants: List<OpenTripParticipant>.from(_participants),
          participantCount: _totalParticipants,
        );
        widget.onTripUpdated?.call(_currentTrip);
      }
    } catch (_) {
      // Fallback rapi jika luring
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handleJoinTrip() async {
    AuthGuard.check(
      context,
      featureName: 'Gabung Open Trip',
      requireCompleteProfile: true,
      onAuthenticated: () {
        if (!mounted) return;
        _continueJoinTrip();
      },
    );
  }

  Future<void> _continueJoinTrip() async {
    final closure = DestinationClosureReportService.instance.findClosureForTrip(
      destinationId: _currentTrip.destinationId,
      destinationTitle: _currentTrip.singleDestination,
    );
    if (closure != null) {
      setState(() {
        _actionErrorMessage =
            'Trip Go ditangguhkan: ${closure.destinationTitle} sedang ditutup (${closure.reason}).';
      });
      return;
    }

    if (_isQuotaFull) {
      setState(() {
        _actionErrorMessage = 'Maaf, kuota Trip Go ini sudah penuh.';
      });
      return;
    }

    if (_actionErrorMessage != null) {
      setState(() => _actionErrorMessage = null);
    }

    // Pop-up Persetujuan Syarat & Ketentuan Trip Go sebelum bergabung (Poin 4)
    final agreed = await showTripGoJoinAgreementDialog(
      context,
      tripTitle: _currentTrip.title,
    );
    if (!agreed || !mounted) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => OpenTripPaymentSheet(
        trip: _currentTrip,
        isOfflineMode: widget.isOfflineMode,
      ),
    );

    if (!mounted) return;

    if (_currentTrip.isRegisteredAndPaid) {
      if (!widget.isOfflineMode && _currentTrip.isLive) {
        await _loadTripDetail();
      } else {
        setState(() {
          _participants = List<OpenTripParticipant>.from(_currentTrip.participants);
          _totalParticipants = _participants.length;
        });
      }
      widget.onTripUpdated?.call(_currentTrip);
    }
  }

  Future<void> _confirmDeleteTrip() async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.coralTint,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.delete_forever_rounded,
                color: AppColors.terracotta,
                size: 22,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Hapus Trip Go?',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
            ),
          ],
        ),
        content: const Text(
          'Apakah Anda yakin ingin menghapus Trip Go ini? Seluruh jadwal dan peserta terdaftar akan dibatalkan.',
          style: TextStyle(
            fontSize: 13,
            color: AppColors.muted,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text(
              'Batal',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.muted,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.terracotta,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Hapus Trip',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );

    if (shouldDelete != true || !mounted) return;

    final res = await ApiService.deleteSharedTrip(
      tripId: _currentTrip.id,
      userId: ApiConfig.currentUserId,
    );

    if (!mounted) return;

    if (res.isSuccess || _currentTrip.isCreatedByCurrentUser) {
      Navigator.of(context).pop(); // Tutup detail sheet
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Trip Go berhasil dihapus'),
          backgroundColor: AppColors.forest,
        ),
      );
      widget.onTripDeleted?.call(_currentTrip.id);
    } else {
      setState(() {
        _actionErrorMessage = res.message.isNotEmpty
            ? res.message
            : 'Gagal menghapus Trip Go';
      });
    }
  }

  void _openEditTripForm() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _EditOpenTripSheet(
        trip: _currentTrip,
        onSaved: (updatedTrip) {
          setState(() {
            _currentTrip = updatedTrip;
          });
          widget.onTripUpdated?.call(updatedTrip);
        },
      ),
    );
  }

  Widget _buildHeroCircleAction({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.ink.withValues(alpha: 0.42),
        shape: CircleBorder(
          side: BorderSide(
            color: Colors.white.withValues(alpha: 0.16),
            width: 0.8,
          ),
        ),
        child: InkWell(
          mouseCursor: SystemMouseCursors.click,
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 38,
            height: 38,
            child: Icon(icon, size: 18, color: Colors.white),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroPhoto() {
    return Stack(
      fit: StackFit.expand,
      children: [
        Container(color: AppColors.forest),
        WisgoDestinationImage(
          source: _currentTrip.coverUrl,
          destinationTitle: _currentTrip.singleDestination,
          fit: BoxFit.cover,
          fallback: Container(
            color: AppColors.forest,
            child: const Center(
              child: Icon(
                Icons.landscape_rounded,
                size: 52,
                color: AppColors.sage,
              ),
            ),
          ),
        ),
        // Scrim natural di tepi atas & bawah persis gaya DestinationDetailScreen Beranda
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x55000000),
                Color(0x08000000),
                Color(0xC20F1E14),
              ],
              stops: [0.0, 0.42, 1.0],
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 16,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Baris Badge: Kategori, Kuota/Status, dan Host
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.46),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.24),
                      ),
                    ),
                    child: Text(
                      _currentTrip.category,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: _hasJoined
                          ? AppColors.success
                          : (_isQuotaFull
                              ? AppColors.terracotta
                              : AppColors.forest.withValues(alpha: 0.92)),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      _hasJoined
                          ? 'Terdaftar ✓'
                          : (_isQuotaFull
                              ? 'Penuh'
                              : 'Sisa $_availableSeats Kuota'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (_isHost)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.terracotta,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'ANDA HOST',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              // Judul Trip di dalam Foto Hero (seragam dengan Beranda)
              Text(
                _currentTrip.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 6),
              // Baris Lokasi (kiri) & Durasi (kanan)
              Row(
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    color: Colors.white70,
                    size: 14,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      _currentTrip.singleDestination,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.42),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.20),
                      ),
                    ),
                    child: Text(
                      _currentTrip.duration,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cream,
      body: CustomScrollView(
        slivers: [
          // 1. IMMERSIVE HERO HEADER (Seragam 1:1 dengan Detail Destinasi Beranda)
          SliverAppBar(
            expandedHeight: 256,
            pinned: true,
            stretch: true,
            backgroundColor: AppColors.forest,
            surfaceTintColor: Colors.transparent,
            leadingWidth: 56,
            leading: Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Center(
                child: _buildHeroCircleAction(
                  icon: Icons.arrow_back_ios_new_rounded,
                  tooltip: 'Kembali',
                  onTap: () => Navigator.of(context).pop(),
                ),
              ),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Center(
                  child: _buildHeroCircleAction(
                    icon: Icons.share_rounded,
                    tooltip: 'Bagikan Trip Go',
                    onTap: () {
                      showOpenTripSharePosterSheet(
                        context,
                        trip: _currentTrip,
                      );
                    },
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Center(
                  child: _buildHeroCircleAction(
                    icon: Icons.forum_outlined,
                    tooltip: 'Buka Grup Chat Trip',
                    onTap: () {
                      if (_hasJoined || _isHost) {
                        showModalBottomSheet<void>(
                          context: context,
                          isScrollControlled: true,
                          backgroundColor: Colors.transparent,
                          builder: (_) => TripGroupChatSheet(
                            trip: _currentTrip,
                          ),
                        );
                      } else {
                        openTripGroupChatGuarded(
                          context,
                          trip: _currentTrip,
                          onProceedToDaftarAndBayar: _handleJoinTrip,
                        );
                      }
                    },
                  ),
                ),
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: _buildHeroPhoto(),
            ),
          ),

          // 2. BODY CONTENT
          if (_isLoading)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(AppColors.forest),
                ),
              ),
            )
          else
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                        if (_isHost) ...[
                          _buildHostSummaryCard(),
                          _buildHostTripStatusBanner(),
                        ],

                        // Informasi Utama Trip Go (Rata Kiri sesuai desain.md 03, tanpa duplikat Titik Kumpul)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          decoration: BoxDecoration(
                            color: AppColors.bgCard,
                            borderRadius: BorderRadius.circular(AppRadius.md),
                            border: Border.all(color: AppColors.warmBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildInfoRow(
                                icon: Icons.calendar_today_rounded,
                                label: 'Tanggal Keberangkatan',
                                value: _currentTrip.departureDate,
                                valueColor: AppColors.ink,
                              ),
                              const Divider(
                                height: 20,
                                color: AppColors.creamSubtle,
                              ),
                              _buildInfoRow(
                                icon: Icons.payments_rounded,
                                label: 'Biaya Patungan',
                                value:
                                    'Rp ${_formatRupiah(_currentTrip.pricePerPerson)} / org',
                                valueColor: AppColors.forest,
                              ),
                              if (!_isHost) ...[
                                const Divider(
                                  height: 20,
                                  color: AppColors.creamSubtle,
                                ),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: _buildInfoRow(
                                        icon: Icons.groups_rounded,
                                        label: 'Sisa Kuota',
                                        value: '$_availableSeats Kuota Tersisa',
                                        valueColor: _isQuotaFull
                                            ? AppColors.terracotta
                                            : AppColors.forest,
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.md),
                                    Expanded(
                                      child: _buildInfoRow(
                                        icon: Icons.group_rounded,
                                        label: 'Total Peserta',
                                        value: '$_totalParticipants Terdaftar',
                                        valueColor: AppColors.ink,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              const Divider(
                                height: 20,
                                color: AppColors.creamSubtle,
                              ),
                              Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.sm),
                                  onTap: () {
                                    if (_hasJoined || _isHost) {
                                      showModalBottomSheet<void>(
                                        context: context,
                                        isScrollControlled: true,
                                        backgroundColor: Colors.transparent,
                                        builder: (_) => TripGroupChatSheet(
                                          trip: _currentTrip,
                                        ),
                                      );
                                    } else {
                                      openTripGroupChatGuarded(
                                        context,
                                        trip: _currentTrip,
                                        onProceedToDaftarAndBayar:
                                            _handleJoinTrip,
                                      );
                                    }
                                  },
                                  child: Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 2),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        Container(
                                          width: 34,
                                          height: 34,
                                          decoration: BoxDecoration(
                                            color: AppColors.sage
                                                .withValues(alpha: 0.7),
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                          alignment: Alignment.center,
                                          child: const Icon(
                                            Icons.forum_rounded,
                                            size: 17,
                                            color: AppColors.forest,
                                          ),
                                        ),
                                        const SizedBox(width: AppSpacing.md),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Kanal Komunikasi',
                                                style: AppTypography.caption
                                                    .copyWith(
                                                  fontWeight: FontWeight.w600,
                                                  letterSpacing: 0,
                                                  color: AppColors.muted,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                _currentTrip
                                                    .communicationChannel,
                                                textAlign: TextAlign.start,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: AppTypography.title
                                                    .copyWith(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: AppColors.forest,
                                                ),
                                              ),
                                              if (_hasJoined || _isHost) ...[
                                                const SizedBox(height: 3),
                                                Text(
                                                  'Ketuk untuk langsung buka Chat →',
                                                  style: AppTypography.caption
                                                      .copyWith(
                                                    fontWeight: FontWeight.w700,
                                                    letterSpacing: 0,
                                                    color: AppColors.success,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: AppSpacing.xs),
                                        const Icon(
                                          Icons.chevron_right_rounded,
                                          size: 20,
                                          color: AppColors.muted,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 14),

                        // TAMPILAN KHUSUS HOST: Daftar Peserta Bergabung (di atas Deskripsi & Fasilitas)
                        if (_isHost) _buildHostParticipantsSection(),

                        // Bagian E-Tiket Resmi Trip Go (tampil saat sudah bayar & terdaftar)
                        if (_hasJoined && !_isHost) ...[
                          Builder(
                            builder: (ctx) {
                              final ticket = TripETicketStore.instance
                                  .resolveTicketForJoinedTrip(_currentTrip);
                              return Container(
                                width: double.infinity,
                                margin: const EdgeInsets.only(bottom: 14),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: AppColors.successBg,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: AppColors.successBorder,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        const Row(
                                          children: [
                                            Icon(
                                              Icons.confirmation_number_rounded,
                                              size: 17,
                                              color: AppColors.forest,
                                            ),
                                            SizedBox(width: 6),
                                            Text(
                                              'E-TIKET RESMI TRIP GO',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: 0.5,
                                                color: AppColors.forest,
                                              ),
                                            ),
                                          ],
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.success,
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: const Text(
                                            'LUNAS ✓',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'Kode Booking: ${ticket.bookingCode}',
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${ticket.departureDate} • ${ticket.departureTime} • ${ticket.meetingPointName}',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: AppColors.muted,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    SizedBox(
                                      width: double.infinity,
                                      child: ElevatedButton.icon(
                                        onPressed: () => showTripETicketSheet(
                                          context,
                                          ticket,
                                        ),
                                        icon: const Icon(
                                          Icons.qr_code_2_rounded,
                                          size: 16,
                                        ),
                                        label: const Text(
                                          'Lihat E-Tiket & QR Code',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppColors.forest,
                                          foregroundColor: AppColors.cream,
                                          elevation: 0,
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 10,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ],

                        // Titik Kumpul Terarah dengan Google Maps
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.sageBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(7),
                                    decoration: BoxDecoration(
                                      color: AppColors.danger.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Icon(
                                      Icons.location_on_rounded,
                                      size: 17,
                                      color: AppColors.danger,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'TITIK KUMPUL • GOOGLE MAPS',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.5,
                                            color: AppColors.danger,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          _currentTrip.meetingPointName,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.ink,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _currentTrip.meetingPointAddress,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.muted,
                                  height: 1.4,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Koordinat: ${_currentTrip.meetingPointLat.toStringAsFixed(4)}, ${_currentTrip.meetingPointLng.toStringAsFixed(4)}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.forest,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () {
                                        showModalBottomSheet<void>(
                                          context: context,
                                          isScrollControlled: true,
                                          backgroundColor: Colors.transparent,
                                          builder: (_) => GoogleMapsMeetingPointSheet(
                                            trip: _currentTrip,
                                          ),
                                        );
                                      },
                                      icon: const Icon(Icons.pin_drop_rounded, size: 15),
                                      label: const Text(
                                        'Detail Lokasi',
                                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: AppColors.forest,
                                        side: const BorderSide(color: AppColors.sageBorder),
                                        padding: const EdgeInsets.symmetric(vertical: 10),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: ElevatedButton.icon(
                                      onPressed: () async {
                                        final navUrl =
                                            _currentTrip.effectiveNavigationUrl;
                                        final targetUrl =
                                            InputSecurity.parseSafeExternalUri(navUrl) != null
                                                ? navUrl
                                                : _currentTrip.googleMapsUrl;
                                        final opened = await InputSecurity.safeLaunchExternalUrl(
                                          targetUrl,
                                          mode: LaunchMode.externalApplication,
                                        );
                                        if (!opened && context.mounted) {
                                          showModalBottomSheet<void>(
                                            context: context,
                                            isScrollControlled: true,
                                            backgroundColor: Colors.transparent,
                                            builder: (_) => GoogleMapsMeetingPointSheet(
                                              trip: _currentTrip,
                                            ),
                                          );
                                        }
                                      },
                                      icon: const Icon(Icons.directions_rounded, size: 16),
                                      label: const Text(
                                        'Arahkan Maps ↗',
                                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.forest,
                                        foregroundColor: AppColors.cream,
                                        elevation: 0,
                                        padding: const EdgeInsets.symmetric(vertical: 10),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 14),

                        // Deskripsi Destinasi Informatif & Kondisi Sebenarnya (Item 5 Spesifikasi Trip Go)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.sageBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.info_outline_rounded, size: 16, color: AppColors.forest),
                                  SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'Deskripsi & Kondisi Nyata Destinasi',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.forest,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _currentTrip.destinationDescription,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.ink,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 14),

                        // Rincian Detail Harga: Include & Exclude (Item 1 Spesifikasi Trip Go)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.sageBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Expanded(
                                    child: Text(
                                      'Detail Fasilitas & Layanan',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.forest,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    'Rp ${_formatRupiah(_currentTrip.pricePerPerson)}/org',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.forest,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                'Sudah Termasuk',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.success,
                                ),
                              ),
                              const SizedBox(height: 4),
                              ..._currentTrip.includes.map((inc) => Padding(
                                padding: const EdgeInsets.only(bottom: 3),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(Icons.check_circle_rounded, size: 14, color: AppColors.success),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        inc,
                                        style: const TextStyle(fontSize: 11.5, color: AppColors.ink),
                                      ),
                                    ),
                                  ],
                                ),
                              )),
                              const SizedBox(height: 8),
                              const Text(
                                'Tidak Termasuk',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.danger,
                                ),
                              ),
                              const SizedBox(height: 4),
                              ..._currentTrip.excludes.map((exc) => Padding(
                                padding: const EdgeInsets.only(bottom: 3),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(Icons.cancel_rounded, size: 14, color: AppColors.danger),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        exc,
                                        style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
                                      ),
                                    ),
                                  ],
                                ),
                              )),
                            ],
                          ),
                        ),

                        // Card Penyelenggara Terverifikasi (khusus sudut pandang calon peserta / peserta)
                        if (!_isHost) ...[
                          const SizedBox(height: 14),
                          GestureDetector(
                          onTap: () {
                            showModalBottomSheet(
                              context: context,
                              isScrollControlled: true,
                              backgroundColor: Colors.transparent,
                              builder: (_) => VerifiedOrganizerSheet(organizer: _currentTrip.organizer),
                            );
                          },
                          child: Builder(
                            builder: (_) {
                              final isApproved = _currentTrip.verificationStatus ==
                                  TripVerificationStatus.approved;
                              final isRejected = _currentTrip.verificationStatus ==
                                  TripVerificationStatus.rejected;
                              final bgColor = isApproved
                                  ? AppColors.successBg
                                  : (isRejected
                                      ? AppColors.dangerBg
                                      : AppColors.warningBg);
                              final borderColor = isApproved
                                  ? AppColors.successBorder
                                  : (isRejected
                                      ? AppColors.danger.withValues(alpha: 0.35)
                                      : AppColors.warning.withValues(alpha: 0.45));
                              final accentColor = isApproved
                                  ? AppColors.success
                                  : (isRejected
                                      ? AppColors.danger
                                      : AppColors.warningDark);
                              final subtitle = isApproved
                                  ? (_currentTrip.organizer.rating > 0
                                      ? 'Penyelenggara Terverifikasi WISGO • ★ ${_currentTrip.organizer.rating.toStringAsFixed(1)}'
                                      : 'Penyelenggara Terverifikasi WISGO')
                                  : (isRejected
                                      ? 'Verifikasi Ditolak Admin WISGO'
                                      : 'Menunggu Verifikasi Admin WISGO');
                              return Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: bgColor,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: borderColor),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      isApproved
                                          ? Icons.verified_rounded
                                          : (isRejected
                                              ? Icons.cancel_rounded
                                              : Icons.hourglass_top_rounded),
                                      size: 24,
                                      color: accentColor,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _currentTrip.organizer.name,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                              color: accentColor,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            subtitle,
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: AppColors.forest,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Icon(Icons.chevron_right_rounded,
                                        color: accentColor, size: 20),
                                  ],
                                ),
                              );
                            },
                          ),
                          ),
                        ],

                        const SizedBox(height: 20),

                        // Ruang Grup Chat In-App & SOP Perjalanan (Tanpa WhatsApp)
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  openTripGroupChatGuarded(
                                    context,
                                    trip: _currentTrip,
                                    onProceedToDaftarAndBayar: _handleJoinTrip,
                                  );
                                },
                                icon: const Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  size: 16,
                                ),
                                label: const Text(
                                  'Chat',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.forest,
                                  backgroundColor: AppColors.sage,
                                  side: const BorderSide(
                                    color: AppColors.sageBorder,
                                  ),
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 11),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  showModalBottomSheet(
                                    context: context,
                                    isScrollControlled: true,
                                    backgroundColor: Colors.transparent,
                                    builder: (_) => OpenTripOfflineRulesSheet(
                                      trip: _currentTrip,
                                    ),
                                  );
                                },
                                icon: const Icon(
                                  Icons.rule_folder_outlined,
                                  size: 16,
                                ),
                                label: const Text(
                                  'SOP Perjalanan',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.forest,
                                  side: const BorderSide(
                                    color: AppColors.sageBorder,
                                  ),
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 11),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
        ],
      ),

      // Sticky Bottom Action Bar
      bottomNavigationBar: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppColors.warmBorder)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_actionErrorMessage != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: AppColors.coralTint,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.terracotta),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.error_outline_rounded,
                              size: 16, color: AppColors.terracotta),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _actionErrorMessage!,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.terracotta,
                                height: 1.35,
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () =>
                                setState(() => _actionErrorMessage = null),
                            child: const Icon(Icons.close_rounded,
                                size: 16, color: AppColors.terracotta),
                          ),
                        ],
                      ),
                    ),
                  _isHost
                  // Host Controls: Edit & Hapus
                  ? Row(
                      children: [
                        Expanded(
                          child: MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: OutlinedButton.icon(
                              onPressed: _openEditTripForm,
                              icon: const Icon(Icons.edit_rounded, size: 16),
                              label: const Text(
                                'Edit Trip Go',
                                style: TextStyle(
                                    fontSize: 12.5, fontWeight: FontWeight.w800),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.forest,
                                side: const BorderSide(
                                    color: AppColors.forest, width: 1.4),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 13),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: ElevatedButton.icon(
                              onPressed: _confirmDeleteTrip,
                              icon: const Icon(Icons.delete_outline_rounded,
                                  size: 16),
                              label: const Text(
                                'Hapus Trip',
                                style: TextStyle(
                                    fontSize: 12.5, fontWeight: FontWeight.w800),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.terracotta,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 13),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  // Tamu & Peserta: Daftar & Bayar / Penuh / Terdaftar & Lunas
                  : SizedBox(
                      width: double.infinity,
                      child: _hasJoined
                          ? Row(
                              children: [
                                Expanded(
                                  flex: 2,
                                  child: OutlinedButton.icon(
                                    onPressed: () {
                                      final ticket = TripETicketStore.instance
                                          .resolveTicketForJoinedTrip(
                                              _currentTrip);
                                      showTripETicketSheet(
                                        context,
                                        ticket,
                                        onTicketMutated: () {
                                          unawaited(_loadTripDetail());
                                        },
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.confirmation_number_rounded,
                                      size: 17,
                                    ),
                                    label: const Text(
                                      'E-Tiket',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppColors.forest,
                                      backgroundColor: AppColors.sage,
                                      side: const BorderSide(
                                        color: AppColors.forest,
                                        width: 1.3,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 14,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  flex: 3,
                                  child: ElevatedButton.icon(
                                    onPressed: () {
                                      showModalBottomSheet<void>(
                                        context: context,
                                        isScrollControlled: true,
                                        backgroundColor: Colors.transparent,
                                        builder: (_) => TripGroupChatSheet(
                                          trip: _currentTrip,
                                        ),
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.verified_rounded,
                                      color: Colors.white,
                                      size: 18,
                                    ),
                                    label: const Text(
                                      'Terdaftar & Lunas ✓ • Chat',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                      ),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.success,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 14,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            )
                          : _isQuotaFull
                              ? Container(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 13),
                                  decoration: BoxDecoration(
                                    color: AppColors.coralTint,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Center(
                                    child: Text(
                                      'Penuh (Kuota Habis)',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.terracotta,
                                      ),
                                    ),
                                  ),
                                )
                              : MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: ElevatedButton.icon(
                                    onPressed:
                                        _isJoining ? null : _handleJoinTrip,
                                    icon: _isJoining
                                        ? const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              valueColor:
                                                  AlwaysStoppedAnimation<Color>(
                                                      Colors.white),
                                            ),
                                          )
                                        : const Icon(Icons.payment_rounded,
                                            size: 18),
                                    label: Text(
                                      _isJoining
                                          ? 'Memproses...'
                                          : 'Daftar & Bayar Trip Go',
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.forest,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 14),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                  ),
                                ),
                    ),
                ],
              ),
            ),
          ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String label,
    required String value,
    required Color valueColor,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: AppColors.sage.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 17, color: AppColors.forest),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.caption.copyWith(
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0,
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                textAlign: TextAlign.start,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.withTabularFigures(
                  AppTypography.title.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: valueColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Form Edit Open Trip (Membebaskan seluruh field untuk Host)
class _EditOpenTripSheet extends StatefulWidget {
  final OpenTripItem trip;
  final ValueChanged<OpenTripItem> onSaved;

  const _EditOpenTripSheet({
    required this.trip,
    required this.onSaved,
  });

  @override
  State<_EditOpenTripSheet> createState() => _EditOpenTripSheetState();
}

class _EditOpenTripSheetState extends State<_EditOpenTripSheet> {
  late final TextEditingController _titleController;
  late final TextEditingController _seatsController;
  late final TextEditingController _costController;
  late final TextEditingController _waController;
  late final TextEditingController _durationController;
  late final TextEditingController _includesController;
  late final TextEditingController _excludesController;
  late final TextEditingController _meetingNameController;
  late final TextEditingController _meetingAddrController;
  late final TextEditingController _mapsUrlController;

  late String _selectedDestinationId;
  late String _selectedDestinationName;
  late String _category;
  late String _difficultyLevel;
  late DateTime _departureDate;
  late List<Map<String, String>> _availableDestinations;
  bool _isSaving = false;
  String? _formErrorMessage;

  bool get _hasPaidParticipants =>
      widget.trip.quotaFilled > 0 || widget.trip.participantCount > 0;

  static DateTime _parseInitialDepartureDate(String rawDate, String rawTime) {
    final trimmed = rawDate.trim();
    int hour = 7;
    int minute = 0;
    final timeMatch = RegExp(r'(\d{1,2})[.:](\d{2})').firstMatch(rawTime);
    if (timeMatch != null) {
      hour = int.tryParse(timeMatch.group(1)!) ?? 7;
      minute = int.tryParse(timeMatch.group(2)!) ?? 0;
    }

    final iso = DateTime.tryParse(trimmed);
    if (iso != null) {
      final local = iso.toLocal();
      return DateTime(local.year, local.month, local.day,
          local.hour != 0 || local.minute != 0 ? local.hour : hour,
          local.hour != 0 || local.minute != 0 ? local.minute : minute);
    }

    final slash = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(trimmed);
    if (slash != null) {
      final d = int.tryParse(slash.group(1)!);
      final m = int.tryParse(slash.group(2)!);
      final y = int.tryParse(slash.group(3)!);
      if (d != null && m != null && y != null) {
        return DateTime(y, m, d, hour, minute);
      }
    }

    const monthMap = <String, int>{
      'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'mei': 5, 'may': 5,
      'jun': 6, 'jul': 7, 'agu': 8, 'aug': 8, 'sep': 9, 'okt': 10,
      'oct': 10, 'nov': 11, 'des': 12, 'dec': 12,
    };
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length >= 3) {
      final d = int.tryParse(parts[0]);
      final m = monthMap[parts[1].toLowerCase().substring(0, parts[1].length >= 3 ? 3 : parts[1].length)];
      final y = int.tryParse(parts[2]);
      if (d != null && m != null && y != null) {
        return DateTime(y, m, d, hour, minute);
      }
    }
    return DateTime.now().add(const Duration(days: 7));
  }

  static (double, double)? _extractCoordsFromText(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    final match = RegExp(r'(-?\d{1,2}\.\d+)\s*,\s*(-?\d{1,3}\.\d+)')
        .firstMatch(text);
    if (match == null) return null;
    final lat = double.tryParse(match.group(1)!);
    final lng = double.tryParse(match.group(2)!);
    if (lat == null || lng == null) return null;
    if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return null;
    return (lat, lng);
  }

  static List<String> _splitLines(String raw) {
    return raw
        .split(RegExp(r'[\n,]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.trip.title);
    _seatsController = TextEditingController(
        text: widget.trip.availableSeats.toString());
    _costController = TextEditingController(
        text: widget.trip.pricePerPerson.toString());
    _waController = TextEditingController(text: widget.trip.contactWa);
    _durationController = TextEditingController(text: widget.trip.duration);
    _includesController = TextEditingController(
        text: widget.trip.includes.join('\n'));
    _excludesController = TextEditingController(
        text: widget.trip.excludes.join('\n'));
    _meetingNameController =
        TextEditingController(text: widget.trip.meetingPointName);
    _meetingAddrController =
        TextEditingController(text: widget.trip.meetingPointAddress);
    _mapsUrlController = TextEditingController(text: widget.trip.googleMapsUrl);
    _difficultyLevel = const {'Easy', 'Medium', 'Hard'}
            .contains(widget.trip.difficultyLevel)
        ? widget.trip.difficultyLevel
        : 'Medium';

    _availableDestinations = kAllSumbarDestinations
        .map((d) => <String, String>{
              'id': d.id,
              'name': d.title,
              'category': d.categoryTag,
            })
        .toList();

    final hasById = _availableDestinations.any(
      (d) => d['id'] == widget.trip.destinationId && widget.trip.destinationId.isNotEmpty,
    );
    final matchByNameIdx = _availableDestinations.indexWhere(
      (d) => d['name']!.toLowerCase() == widget.trip.singleDestination.toLowerCase(),
    );

    if (hasById) {
      _selectedDestinationId = widget.trip.destinationId;
      final matched = _availableDestinations.firstWhere(
        (d) => d['id'] == _selectedDestinationId,
      );
      _selectedDestinationName = matched['name']!;
      _category = matched['category']!;
    } else if (matchByNameIdx != -1) {
      final matched = _availableDestinations[matchByNameIdx];
      _selectedDestinationId = matched['id']!;
      _selectedDestinationName = matched['name']!;
      _category = matched['category']!;
    } else {
      final existingId = widget.trip.destinationId.trim();
      final dropdownVal = existingId.isNotEmpty ? existingId : '';
      _availableDestinations.insert(0, {
        'id': dropdownVal,
        'name': widget.trip.singleDestination,
        'category': widget.trip.category,
      });
      _selectedDestinationId = dropdownVal;
      _selectedDestinationName = widget.trip.singleDestination;
      _category = widget.trip.category;
    }
    _departureDate = _parseInitialDepartureDate(
      widget.trip.departureDate,
      widget.trip.departureTime,
    );
    _loadLiveDestinations();
  }

  Future<void> _loadLiveDestinations() async {
    try {
      final res = await ApiService.getDestinations();
      if (!mounted || !res.isSuccess) return;
      final rawList = res.data is List
          ? res.data as List
          : (res.data is Map && (res.data as Map)['destinations'] is List
              ? (res.data as Map)['destinations'] as List
              : null);
      if (rawList == null || rawList.isEmpty) return;

      final merged = <Map<String, String>>[];
      final seenIds = <String>{};
      for (final item in rawList) {
        if (item is! Map) continue;
        final id = (item['id'] ?? '').toString().trim();
        final name = (item['name'] ?? '').toString().trim();
        if (id.isEmpty || name.isEmpty || !seenIds.add(id)) continue;
        merged.add({
          'id': id,
          'name': name,
          'category': (item['category'] ?? 'Alam & Geopark').toString().trim(),
        });
      }
      if (merged.isEmpty || !mounted) return;
      if (!merged.any((d) => d['id'] == _selectedDestinationId)) {
        merged.insert(0, {
          'id': _selectedDestinationId,
          'name': _selectedDestinationName,
          'category': _category,
        });
      }
      setState(() => _availableDestinations = merged);
    } catch (_) {
      // Tetap gunakan katalog fallback saat offline
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _seatsController.dispose();
    _costController.dispose();
    _waController.dispose();
    _durationController.dispose();
    _includesController.dispose();
    _excludesController.dispose();
    _meetingNameController.dispose();
    _meetingAddrController.dispose();
    _mapsUrlController.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final depDay =
        DateTime(_departureDate.year, _departureDate.month, _departureDate.day);
    final firstDate = depDay.isBefore(today) ? depDay : today;
    final lastDate = today.add(const Duration(days: 365));
    final safeInitial = _departureDate.isBefore(firstDate)
        ? firstDate
        : (_departureDate.isAfter(lastDate) ? lastDate : _departureDate);

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: safeInitial,
      firstDate: firstDate,
      lastDate: lastDate,
    );
    if (pickedDate == null || !mounted) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_departureDate),
    );
    if (pickedTime == null || !mounted) return;

    setState(() {
      _departureDate = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        pickedTime.hour,
        pickedTime.minute,
      );
    });
  }

  Future<void> _handleSave() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _formErrorMessage = 'Judul trip tidak boleh kosong');
      return;
    }

    final seats = int.tryParse(_seatsController.text.trim());
    if (seats == null || seats < 0) {
      setState(() => _formErrorMessage = 'Sisa kuota harus berupa angka 0 atau lebih');
      return;
    }

    final cost = double.tryParse(_costController.text.trim());
    if (!_hasPaidParticipants && (cost == null || cost < 0)) {
      setState(() => _formErrorMessage = 'Biaya per orang harus berupa angka valid');
      return;
    }

    if (_formErrorMessage != null) {
      setState(() => _formErrorMessage = null);
    }

    final wa = _waController.text.trim();
    final duration = _durationController.text.trim();
    final includes = _splitLines(_includesController.text);
    final excludes = _splitLines(_excludesController.text);
    final meetingName = _meetingNameController.text.trim();
    final meetingAddr = _meetingAddrController.text.trim();
    final rawMapsInput = _mapsUrlController.text.trim();

    double resolvedLat = widget.trip.meetingPointLat;
    double resolvedLng = widget.trip.meetingPointLng;
    String resolvedMapsUrl = rawMapsInput;
    final extracted = _extractCoordsFromText(rawMapsInput);
    if (extracted != null) {
      resolvedLat = extracted.$1;
      resolvedLng = extracted.$2;
      if (!rawMapsInput.startsWith('http://') &&
          !rawMapsInput.startsWith('https://')) {
        resolvedMapsUrl =
            'https://www.google.com/maps/search/?api=1&query=$resolvedLat,$resolvedLng';
      }
    } else if (rawMapsInput != widget.trip.googleMapsUrl) {
      // Link/lokasi berubah ke teks/link baru tanpa koordinat eksplisit -> nolkan koordinat lama
      resolvedLat = 0.0;
      resolvedLng = 0.0;
    }

    setState(() => _isSaving = true);

    try {
      final res = await ApiService.updateSharedTrip(
        tripId: widget.trip.id,
        userId: ApiConfig.currentUserId,
        title: title,
        destinationId: _hasPaidParticipants ? null : _selectedDestinationId,
        departureDate: _departureDate,
        availableSeats: seats,
        costPerPerson: _hasPaidParticipants ? null : cost,
        contactWa: wa,
        meetingPointName: meetingName,
        meetingPointAddress: meetingAddr,
        meetingPointLat: resolvedLat,
        meetingPointLng: resolvedLng,
        googleMapsUrl: resolvedMapsUrl,
        duration: duration.isNotEmpty ? duration : null,
        difficultyLevel: _difficultyLevel,
        includes: includes,
        excludes: excludes,
      );

      if (!mounted) return;

      if (res.isSuccess || !widget.trip.isLive) {
        OpenTripItem updatedTrip;
        final serverTripJson =
            res.isSuccess && res.data is Map && (res.data as Map)['trip'] is Map
                ? Map<String, dynamic>.from((res.data as Map)['trip'] as Map)
                : null;
        if (serverTripJson != null) {
          final parsed = OpenTripItem.fromBackendJson(
            serverTripJson,
            destinations: kAllSumbarDestinations,
            currentUserId: ApiConfig.currentUserId,
            isJoined: widget.trip.isRegisteredAndPaid,
            isCreatedByCurrentUser: widget.trip.isCreatedByCurrentUser,
          );
          updatedTrip = parsed.copyWith(
            itinerary: widget.trip.itinerary,
            rundownProposals: widget.trip.rundownProposals,
            escrowPayments: widget.trip.escrowPayments,
            arrivalReport: widget.trip.arrivalReport,
            readinessChecklist: widget.trip.readinessChecklist,
            packingList: widget.trip.packingList,
            messages: widget.trip.messages,
            paidBookingCode: widget.trip.paidBookingCode,
            participantCount: widget.trip.participantCount,
          );
        } else {
          final newQuotaMax = seats + widget.trip.quotaFilled;
          final hh = _departureDate.hour.toString().padLeft(2, '0');
          final mm = _departureDate.minute.toString().padLeft(2, '0');
          updatedTrip = widget.trip.copyWith(
            title: title,
            singleDestination: _selectedDestinationName,
            category: _category,
            destinationId: _selectedDestinationId,
            contactWa: wa,
            pricePerPerson: (cost ?? widget.trip.pricePerPerson).toInt(),
            quotaMax: newQuotaMax,
            duration: duration.isNotEmpty ? duration : widget.trip.duration,
            difficultyLevel: _difficultyLevel,
            includes: includes,
            excludes: excludes,
            departureDate:
                '${_departureDate.day}/${_departureDate.month}/${_departureDate.year}',
            departureTime: '$hh.$mm WIB',
            meetingPointName: meetingName,
            meetingPointAddress: meetingAddr,
            meetingPointLat: resolvedLat,
            meetingPointLng: resolvedLng,
            googleMapsUrl: resolvedMapsUrl,
            verificationStatus:
                widget.trip.verificationStatus == TripVerificationStatus.rejected
                    ? TripVerificationStatus.pendingAdmin
                    : widget.trip.verificationStatus,
            adminRejectionReason:
                widget.trip.verificationStatus == TripVerificationStatus.rejected
                    ? ''
                    : widget.trip.adminRejectionReason,
          );
        }

        Navigator.of(context).pop(); // Tutup form edit
        widget.onSaved(updatedTrip);

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Trip Go berhasil diperbarui'),
            backgroundColor: AppColors.forest,
          ),
        );
      } else {
        setState(() {
          _formErrorMessage = res.message.isNotEmpty
              ? res.message
              : 'Gagal memperbarui Trip Go (Error ${res.statusCode})';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _formErrorMessage = 'Terjadi kendala: $e');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        decoration: const BoxDecoration(
          color: AppColors.cream,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          children: [
          // Drag Handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 44,
              height: 4.5,
              decoration: BoxDecoration(
                color: AppColors.warmBorder,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Edit Trip Go',
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, color: AppColors.forest),
                ),
              ],
            ),
          ),

          const Divider(height: 1, color: AppColors.warmBorder),

          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.trip.verificationStatus ==
                      TripVerificationStatus.rejected)
                    Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: AppColors.coralTint,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.terracotta),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.info_outline_rounded,
                              size: 16, color: AppColors.terracotta),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Trip ini sebelumnya ditolak Admin. Menyimpan perubahan akan mengajukan ulang ke antrean verifikasi Admin.',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.terracotta,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                  if (_hasPaidParticipants)
                    Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: AppColors.sage.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.sageBorder),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.lock_outline_rounded,
                              size: 15, color: AppColors.forest),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Destinasi & biaya per orang terkunci karena sudah ada peserta terdaftar.',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.forest,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // Judul Trip
                  const Text(
                    'Judul Trip Go',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.forest),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _titleController,
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: Colors.white,
                      hintText: 'Contoh: Eksplor Mandeh Island Hopping',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.sageBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.sageBorder),
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Destinasi Utama
                  const Text(
                    'Destinasi Utama',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.forest),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: _hasPaidParticipants
                          ? AppColors.sage.withValues(alpha: 0.35)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.sageBorder),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _selectedDestinationId,
                        isExpanded: true,
                        items: _availableDestinations.map((d) {
                          return DropdownMenuItem<String>(
                            value: d['id'],
                            child: Text(
                              d['name']!,
                              style: const TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w700),
                            ),
                          );
                        }).toList(),
                        onChanged: _hasPaidParticipants
                            ? null
                            : (val) {
                                if (val == null) return;
                                final match = _availableDestinations
                                    .firstWhere((d) => d['id'] == val);
                                setState(() {
                                  _selectedDestinationId = val;
                                  _selectedDestinationName = match['name']!;
                                  _category = match['category']!;
                                });
                              },
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Kategori Otomatis (Read-Only)
                  const Text(
                    'Kategori Perjalanan (Otomatis)',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.forest),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: AppColors.sage.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.sageBorder),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.auto_awesome_rounded,
                            size: 16, color: AppColors.forest),
                        const SizedBox(width: 8),
                        Text(
                          _category,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppColors.forest,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Tanggal & Jam Keberangkatan (Picker)
                  const Text(
                    'Tanggal & Jam Keberangkatan',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.forest),
                  ),
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: _pickDateTime,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.sageBorder),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.access_time_rounded,
                              size: 18, color: AppColors.forest),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${_departureDate.day}/${_departureDate.month}/${_departureDate.year} pukul ${_departureDate.hour.toString().padLeft(2, '0')}:${_departureDate.minute.toString().padLeft(2, '0')}',
                              style: const TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w700),
                            ),
                          ),
                          const Text(
                            'Ubah',
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: AppColors.forest),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Sisa Kuota & Biaya Patungan
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Sisa Kuota',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.forest),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _seatsController,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                filled: true,
                                fillColor: Colors.white,
                                hintText: '4',
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide:
                                      const BorderSide(color: AppColors.sageBorder),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide:
                                      const BorderSide(color: AppColors.sageBorder),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Biaya / Orang (Rp)',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.forest),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _costController,
                              enabled: !_hasPaidParticipants,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                filled: true,
                                fillColor: _hasPaidParticipants
                                    ? AppColors.sage.withValues(alpha: 0.35)
                                    : Colors.white,
                                hintText: '200000',
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide:
                                      const BorderSide(color: AppColors.sageBorder),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide:
                                      const BorderSide(color: AppColors.sageBorder),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // Durasi & Tingkat Kesulitan
                  const Text(
                    'Durasi Perjalanan',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.forest),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _durationController,
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: Colors.white,
                      hintText: 'Contoh: 1 Hari (Day Trip) atau 2 Hari 1 Malam',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.sageBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.sageBorder),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Tingkat Kesulitan',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.forest),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: ['Easy', 'Medium', 'Hard'].map((lvl) {
                      final active = _difficultyLevel == lvl;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(right: lvl == 'Hard' ? 0 : 8),
                          child: ChoiceChip(
                            label: Center(
                              child: Text(
                                lvl,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: active ? Colors.white : AppColors.forest,
                                ),
                              ),
                            ),
                            selected: active,
                            selectedColor: AppColors.forest,
                            backgroundColor: Colors.white,
                            side: const BorderSide(color: AppColors.sageBorder),
                            onSelected: (_) =>
                                setState(() => _difficultyLevel = lvl),
                          ),
                        ),
                      );
                    }).toList(),
                  ),

                  const SizedBox(height: 12),
                  const Text(
                    'Sudah Termasuk (1 baris per fasilitas)',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.forest),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _includesController,
                    maxLines: 3,
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: Colors.white,
                      hintText: 'Transportasi PP\nTiket Masuk Resmi\nMakan Siang',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.sageBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.sageBorder),
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),
                  const Text(
                    'Belum Termasuk (1 baris per item)',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.forest),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _excludesController,
                    maxLines: 2,
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: Colors.white,
                      hintText: 'Pengeluaran Pribadi\nOleh-oleh',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.sageBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.sageBorder),
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Kontak WA Host
                  const Text(
                    'Nomor WhatsApp Host',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.forest),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _waController,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: Colors.white,
                      hintText: '081211111111',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.sageBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.sageBorder),
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Titik Kumpul (Nama, Alamat, & Link/Koordinat Maps)
                  const Text(
                    'Nama Titik Kumpul',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.forest),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _meetingNameController,
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: Colors.white,
                      hintText: 'Contoh: Masjid Raya Sumbar, Padang',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.sageBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.sageBorder),
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  const Text(
                    'Alamat Titik Kumpul',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.forest),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _meetingAddrController,
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: Colors.white,
                      hintText: 'Contoh: Jl. Khatib Sulaiman, Padang Utara',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.sageBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.sageBorder),
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  const Text(
                    'Link Google Maps atau Koordinat (lat, lng)',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.forest),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _mapsUrlController,
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: Colors.white,
                      hintText: 'https://maps.google.com/... atau -0.9242, 100.3624',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.sageBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.sageBorder),
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  if (_formErrorMessage != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: AppColors.coralTint,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.terracotta),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.error_outline_rounded,
                              size: 16, color: AppColors.terracotta),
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
                            onTap: () =>
                                setState(() => _formErrorMessage = null),
                            child: const Icon(Icons.close_rounded,
                                size: 16, color: AppColors.terracotta),
                          ),
                        ],
                      ),
                    ),

                  // Tombol Simpan
                  SizedBox(
                    width: double.infinity,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: ElevatedButton.icon(
                        onPressed: _isSaving ? null : _handleSave,
                        icon: _isSaving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor:
                                      AlwaysStoppedAnimation<Color>(Colors.white),
                                ),
                              )
                            : const Icon(Icons.save_rounded, size: 18),
                        label: Text(
                          _isSaving ? 'Menyimpan...' : 'Simpan Perubahan',
                          style: const TextStyle(
                              fontSize: 13.5, fontWeight: FontWeight.w800),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.forest,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}
