import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/auth_guard_dialog.dart';
import '../../../../core/widgets/wisgo_destination_image.dart';
import '../../../fe1_visual_map/destination_detail/widgets/destination_share_poster_sheet.dart';
import '../../../reports/services/destination_closure_report_service.dart';
import '../../../saved/services/destination_review_store.dart';
import '../../models/open_trip_model.dart';
import '../../services/trip_eticket_store.dart';
import 'destination_panorama_sheet.dart';
import 'google_maps_meeting_point_sheet.dart';
import 'open_trip_detail_sheet.dart';
import 'open_trip_participants_sheet.dart';
import 'open_trip_payment_sheet.dart';
import 'organizer_rating_dialog.dart';
import 'trip_eticket_sheet.dart';
import 'trip_go_agreement_dialog.dart';
import 'trip_group_chat_sheet.dart';
import 'trip_planner_detail_sheet.dart';
import 'verified_organizer_sheet.dart';

/// Kartu Trip Go Modern & User-Friendly (Sesuai desain.md & 12 Poin Revisi Trip Go)
class OpenTripCard extends StatefulWidget {
  final OpenTripItem trip;
  final VoidCallback? onTripUpdated;
  final ValueChanged<OpenTripItem>? onTripEdited;
  final ValueChanged<String>? onTripDeleted;
  final VoidCallback? onOpenDestination360;
  final VoidCallback? onOpenDestinationReviews;
  final bool isOrganizerView;
  final bool isOfflineMode;
  final VoidCallback? onSimulateAdminApprove;

  const OpenTripCard({
    super.key,
    required this.trip,
    this.onTripUpdated,
    this.onTripEdited,
    this.onTripDeleted,
    this.onOpenDestination360,
    this.onOpenDestinationReviews,
    this.isOrganizerView = false,
    this.isOfflineMode = false,
    this.onSimulateAdminApprove,
  });

  @override
  State<OpenTripCard> createState() => _OpenTripCardState();
}

class _OpenTripCardState extends State<OpenTripCard> {
  bool _isMeetingReminderActive = false;

  @override
  void initState() {
    super.initState();
    _isMeetingReminderActive =
        MeetingReminderStore.instance.contains(widget.trip.id);
    MeetingReminderStore.instance.addListener(_syncMeetingReminderState);
    unawaited(MeetingReminderStore.instance.load());
  }

  @override
  void didUpdateWidget(covariant OpenTripCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trip.id != widget.trip.id) {
      _isMeetingReminderActive =
          MeetingReminderStore.instance.contains(widget.trip.id);
    }
  }

  @override
  void dispose() {
    MeetingReminderStore.instance.removeListener(_syncMeetingReminderState);
    super.dispose();
  }

  void _syncMeetingReminderState() {
    if (!mounted) return;
    final active = MeetingReminderStore.instance.contains(widget.trip.id);
    if (active != _isMeetingReminderActive) {
      setState(() => _isMeetingReminderActive = active);
    }
  }

  String _formatRupiah(int number) {
    return number.toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]}.',
        );
  }

  void _openDetailSheet({bool initialOpenEdit = false}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OpenTripDetailSheet(
          trip: widget.trip,
          initialOpenEdit: initialOpenEdit,
          onTripUpdated: (updated) {
            widget.onTripEdited?.call(updated);
            widget.onTripUpdated?.call();
          },
          onTripDeleted: widget.onTripDeleted,
        ),
      ),
    );
  }

  void _openShareSheet() {
    showOpenTripSharePosterSheet(
      context,
      trip: widget.trip,
    );
  }

  Future<void> _handleDaftarAndBayar() async {
    final closure = DestinationClosureReportService.instance.findClosureForTrip(
      destinationId: widget.trip.destinationId,
      destinationTitle: widget.trip.singleDestination,
    );
    if (closure != null) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.cream,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text(
            'Pendaftaran Trip Go Ditangguhkan',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          content: Text(
            'Destinasi "${closure.destinationTitle}" sedang ditutup resmi (${closure.reason}). Pendaftaran dan pembayaran dinonaktifkan demi keselamatan peserta.',
            style: const TextStyle(fontSize: 12.5, height: 1.45, color: AppColors.ink),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.terracotta,
                foregroundColor: Colors.white,
              ),
              child: const Text('Mengerti'),
            ),
          ],
        ),
      );
      return;
    }

    if (!widget.isOfflineMode) {
      AuthGuard.check(
        context,
        featureName: 'Daftar & Bayar Open Trip',
        requireCompleteProfile: true,
        onAuthenticated: () => unawaited(_proceedDaftarAndBayar()),
      );
      return;
    }

    await _proceedDaftarAndBayar();
  }

  Future<void> _proceedDaftarAndBayar() async {
    final agreed = await showTripGoJoinAgreementDialog(
      context,
      tripTitle: widget.trip.title,
    );
    if (!agreed || !mounted) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => OpenTripPaymentSheet(
        trip: widget.trip,
        isOfflineMode: widget.isOfflineMode,
      ),
    );
    if (mounted) {
      setState(() {});
      widget.onTripUpdated?.call();
    }
  }

  Future<void> _toggleMeetingReminder() async {
    final active = await MeetingReminderStore.instance.toggle(widget.trip.id);
    if (!mounted) return;
    setState(() => _isMeetingReminderActive = active);
    widget.onTripUpdated?.call();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: active ? AppColors.forest : AppColors.ink,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Row(
          children: [
            Icon(
              active
                  ? Icons.notifications_active_rounded
                  : Icons.notifications_off_outlined,
              size: 18,
              color: AppColors.cream,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                active
                    ? 'Pengingat aktif! Notifikasi titik kumpul "${widget.trip.meetingPointName}" tersimpan & muncul di Pusat Notifikasi.'
                    : 'Pengingat titik kumpul dinonaktifkan.',
                style: const TextStyle(fontSize: 12, color: AppColors.cream),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final availableQuota = trip.quotaMax - trip.quotaFilled;
    final isQuotaFull = availableQuota <= 0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 260;

        return Container(
          margin: EdgeInsets.only(bottom: isCompact ? 0 : AppSpacing.lg),
          decoration: BoxDecoration(
            color: AppColors.bgCard,
            borderRadius: BorderRadius.circular(isCompact ? 16 : 20),
            border: Border.all(
              color: widget.isOrganizerView
                  ? AppColors.forest.withValues(alpha: 0.34)
                  : AppColors.warmBorder,
              width: widget.isOrganizerView ? 1.25 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: (widget.isOrganizerView ? AppColors.forest : AppColors.ink)
                    .withValues(alpha: widget.isOrganizerView ? 0.08 : 0.05),
                blurRadius: isCompact ? 10 : 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              mouseCursor: SystemMouseCursors.click,
              onTap: _openDetailSheet,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Hero Cover Menyatu Halus (Seamless Fade ala Card Beranda)
                  SizedBox(
                    height: isCompact ? 108 : 146,
                    width: double.infinity,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        WisgoDestinationImage(
                          source: trip.coverUrl,
                          destinationTitle: trip.singleDestination,
                          fit: BoxFit.cover,
                          fallback: Container(
                            color: AppColors.sage,
                            child: Center(
                              child: Icon(
                                Icons.landscape_rounded,
                                size: isCompact ? 32 : 40,
                                color: AppColors.forest,
                              ),
                            ),
                          ),
                        ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.34),
                                Colors.transparent,
                                AppColors.bgCard.withValues(alpha: 0.72),
                                AppColors.bgCard,
                              ],
                              stops: const [0.0, 0.38, 0.78, 1.0],
                            ),
                          ),
                        ),
                        Positioned(
                          top: isCompact ? 8 : 12,
                          left: isCompact ? 8 : 12,
                          right: isCompact ? 8 : 12,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              if (!isCompact)
                                Flexible(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.ink.withValues(alpha: 0.56),
                                      borderRadius:
                                          BorderRadius.circular(AppRadius.pill),
                                    ),
                                    child: Text(
                                      trip.category,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              if (!isCompact) const SizedBox(width: AppSpacing.sm),
                              Flexible(
                                child: Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: isCompact ? 7 : 10,
                                    vertical: isCompact ? 3 : 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: widget.isOrganizerView
                                        ? (trip.verificationStatus ==
                                                TripVerificationStatus.pendingAdmin
                                            ? AppColors.warning
                                            : (trip.verificationStatus ==
                                                    TripVerificationStatus.rejected
                                                ? AppColors.danger
                                                : AppColors.success))
                                        : (trip.isCurrentUserJoined
                                            ? AppColors.success
                                            : (isQuotaFull
                                                ? AppColors.terracotta
                                                : AppColors.forest
                                                    .withValues(alpha: 0.94))),
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.pill),
                                  ),
                                  child: Text(
                                    widget.isOrganizerView
                                        ? (trip.verificationStatus ==
                                                TripVerificationStatus.pendingAdmin
                                            ? 'Menunggu Admin'
                                            : (trip.verificationStatus ==
                                                    TripVerificationStatus.rejected
                                                ? 'Ditolak Admin'
                                                : 'Terverifikasi ✓'))
                                        : (trip.isCurrentUserJoined
                                            ? 'Terdaftar ✓'
                                            : (isQuotaFull
                                                ? 'Penuh'
                                                : 'Sisa $availableQuota Kuota')),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.cream,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 5),
                              Tooltip(
                                message: 'Bagikan Trip Go',
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    mouseCursor: SystemMouseCursors.click,
                                    onTap: _openShareSheet,
                                    customBorder: const CircleBorder(),
                                    child: Container(
                                      width: 32,
                                      height: 32,
                                      decoration: BoxDecoration(
                                        color: AppColors.ink.withValues(alpha: 0.52),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color:
                                              Colors.white.withValues(alpha: 0.28),
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: const Icon(
                                        Icons.ios_share_rounded,
                                        size: 14,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 2. Konten Kartu Menyatu Langsung dari Fade Foto
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      isCompact ? 10 : 14,
                      0,
                      isCompact ? 10 : 14,
                      isCompact ? 10 : 14,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: isCompact
                                  ? SizedBox(
                                      height: 34,
                                      child: Align(
                                        alignment: Alignment.topLeft,
                                        child: Text(
                                          trip.title,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.ink,
                                            height: 1.25,
                                            letterSpacing: -0.2,
                                          ),
                                        ),
                                      ),
                                    )
                                  : Text(
                                      trip.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.ink,
                                        height: 1.25,
                                        letterSpacing: -0.2,
                                      ),
                                    ),
                            ),
                            if (!isCompact) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.creamSubtle,
                                  borderRadius: BorderRadius.circular(AppRadius.xs),
                                  border: Border.all(color: AppColors.warmBorder),
                                ),
                                child: Text(
                                  trip.duration,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.forest,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            const Icon(
                              Icons.location_on_rounded,
                              size: 13.5,
                              color: AppColors.forest,
                            ),
                            const SizedBox(width: 3),
                            Expanded(
                              child: Text(
                                trip.singleDestination,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: isCompact ? 11 : 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: isCompact ? 6 : 10),

                        // Meta: Jadwal & Penyelenggara
                        if (isCompact) ...[
                          Row(
                            children: [
                              const Icon(
                                Icons.calendar_today_rounded,
                                size: 11.5,
                                color: AppColors.forest,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  trip.departureDate,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.ink,
                                  ),
                                ),
                              ),
                              Tooltip(
                                message: _isMeetingReminderActive
                                    ? 'Pengingat titik kumpul aktif'
                                    : 'Aktifkan pengingat titik kumpul',
                                child: InkWell(
                                  mouseCursor: SystemMouseCursors.click,
                                  onTap: _toggleMeetingReminder,
                                  borderRadius: BorderRadius.circular(8),
                                  child: Padding(
                                    padding: const EdgeInsets.all(3),
                                    child: Icon(
                                      _isMeetingReminderActive
                                          ? Icons.notifications_active_rounded
                                          : Icons.notifications_none_rounded,
                                      size: 14,
                                      color: _isMeetingReminderActive
                                          ? AppColors.terracotta
                                          : AppColors.muted,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          InkWell(
                            mouseCursor: SystemMouseCursors.click,
                            borderRadius: BorderRadius.circular(AppRadius.xs),
                            onTap: () {
                              showModalBottomSheet(
                                context: context,
                                isScrollControlled: true,
                                backgroundColor: Colors.transparent,
                                builder: (_) =>
                                    VerifiedOrganizerSheet(organizer: trip.organizer),
                              );
                            },
                            child: Row(
                              children: [
                                Icon(
                                  trip.verificationStatus ==
                                          TripVerificationStatus.approved
                                      ? Icons.verified_rounded
                                      : (trip.verificationStatus ==
                                              TripVerificationStatus.rejected
                                          ? Icons.cancel_rounded
                                          : Icons.hourglass_top_rounded),
                                  size: 12.5,
                                  color: trip.verificationStatus ==
                                          TripVerificationStatus.approved
                                      ? AppColors.success
                                      : (trip.verificationStatus ==
                                              TripVerificationStatus.rejected
                                          ? AppColors.danger
                                          : AppColors.warningDark),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    trip.organizer.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ),
                                if (trip.organizer.rating > 0) ...[
                                  const Icon(
                                    Icons.star_rounded,
                                    size: 12,
                                    color: AppColors.warning,
                                  ),
                                  Text(
                                    trip.organizer.rating.toStringAsFixed(1),
                                    style: AppTypography.withTabularFigures(
                                      const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ] else ...[

                    // Meta Row: Jadwal (Kiri) + Penyelenggara & Rating (Kanan)
                    Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(5),
                                decoration: BoxDecoration(
                                  color: AppColors.sage.withValues(alpha: 0.55),
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: const Icon(
                                  Icons.calendar_today_rounded,
                                  size: 12.5,
                                  color: AppColors.forest,
                                ),
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  '${trip.departureDate} • ${trip.departureTime}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.ink,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Penyelenggara / Pemandu (1-Klik Lihat 5 Info Penyelenggara — Poin 12)
                        InkWell(
                          mouseCursor: SystemMouseCursors.click,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          onTap: () {
                            showModalBottomSheet(
                              context: context,
                              isScrollControlled: true,
                              backgroundColor: Colors.transparent,
                              builder: (_) =>
                                  VerifiedOrganizerSheet(organizer: trip.organizer),
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.creamSubtle,
                              borderRadius: BorderRadius.circular(AppRadius.pill),
                              border: Border.all(color: AppColors.warmBorder),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  trip.verificationStatus ==
                                          TripVerificationStatus.approved
                                      ? Icons.verified_rounded
                                      : (trip.verificationStatus ==
                                              TripVerificationStatus.rejected
                                          ? Icons.cancel_rounded
                                          : Icons.hourglass_top_rounded),
                                  size: 13.5,
                                  color: trip.verificationStatus ==
                                          TripVerificationStatus.approved
                                      ? AppColors.success
                                      : (trip.verificationStatus ==
                                              TripVerificationStatus.rejected
                                          ? AppColors.danger
                                          : AppColors.warningDark),
                                ),
                                const SizedBox(width: 4),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 105),
                                  child: Text(
                                    trip.organizer.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                if (trip.organizer.rating > 0) ...[
                                  const Icon(
                                    Icons.star_rounded,
                                    size: 13,
                                    color: AppColors.warning,
                                  ),
                                  const SizedBox(width: 1),
                                  Text(
                                    trip.organizer.rating.toStringAsFixed(1),
                                    style: AppTypography.withTabularFigures(
                                      const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                  ),
                                ] else
                                  const Text(
                                    'Baru',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.muted,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                        ],
                        SizedBox(height: isCompact ? 8 : 10),

                        // 3. Tombol Pintasan Hijau (Chat, 360°, Titik Kumpul/Peta) — 1 baris rapi tanpa numpuk
                        if (isCompact) ...[
                          Row(
                            children: [
                              _buildQuietShortcut(
                                icon: Icons.chat_bubble_outline_rounded,
                                label: 'Chat',
                                compact: true,
                                onTap: () {
                                  openTripGroupChatGuarded(
                                    context,
                                    trip: trip,
                                    onProceedToDaftarAndBayar:
                                        _handleDaftarAndBayar,
                                  );
                                },
                              ),
                              const SizedBox(width: 4),
                              _buildQuietShortcut(
                                icon: Icons.threesixty_rounded,
                                label: '360°',
                                compact: true,
                                onTap: () {
                                  if (widget.onOpenDestination360 != null) {
                                    widget.onOpenDestination360!();
                                  } else {
                                    showModalBottomSheet(
                                      context: context,
                                      isScrollControlled: true,
                                      backgroundColor: Colors.transparent,
                                      builder: (_) => DestinationPanoramaSheet(
                                        destinationName: trip.singleDestination,
                                        panoramaImageUrl: trip.coverUrl,
                                      ),
                                    );
                                  }
                                },
                              ),
                              const SizedBox(width: 4),
                              _buildQuietShortcut(
                                icon: Icons.pin_drop_outlined,
                                label: 'Peta',
                                compact: true,
                                onTap: () {
                                  showModalBottomSheet(
                                    context: context,
                                    isScrollControlled: true,
                                    backgroundColor: Colors.transparent,
                                    builder: (_) =>
                                        GoogleMapsMeetingPointSheet(trip: trip),
                                  );
                                },
                              ),
                            ],
                          ),
                        ] else ...[
                          Row(
                            children: [
                              _buildQuietShortcut(
                                icon: Icons.chat_bubble_outline_rounded,
                                label: 'Chat',
                                onTap: () {
                                  openTripGroupChatGuarded(
                                    context,
                                    trip: trip,
                                    onProceedToDaftarAndBayar:
                                        _handleDaftarAndBayar,
                                  );
                                },
                              ),
                              const SizedBox(width: 6),
                              _buildQuietShortcut(
                                icon: Icons.threesixty_rounded,
                                label: '360°',
                                onTap: () {
                                  if (widget.onOpenDestination360 != null) {
                                    widget.onOpenDestination360!();
                                  } else {
                                    showModalBottomSheet(
                                      context: context,
                                      isScrollControlled: true,
                                      backgroundColor: Colors.transparent,
                                      builder: (_) => DestinationPanoramaSheet(
                                        destinationName: trip.singleDestination,
                                        panoramaImageUrl: trip.coverUrl,
                                      ),
                                    );
                                  }
                                },
                              ),
                              const SizedBox(width: 6),
                              _buildQuietShortcut(
                                icon: Icons.pin_drop_outlined,
                                label: 'Titik Kumpul',
                                onTap: () {
                                  showModalBottomSheet(
                                    context: context,
                                    isScrollControlled: true,
                                    backgroundColor: Colors.transparent,
                                    builder: (_) =>
                                        GoogleMapsMeetingPointSheet(trip: trip),
                                  );
                                },
                              ),
                              const SizedBox(width: 6),
                              Tooltip(
                                message: _isMeetingReminderActive
                                    ? 'Pengingat titik kumpul aktif'
                                    : 'Aktifkan pengingat titik kumpul',
                                child: InkWell(
                                  mouseCursor: SystemMouseCursors.click,
                                  onTap: _toggleMeetingReminder,
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    padding: const EdgeInsets.all(7),
                                    decoration: BoxDecoration(
                                      color: _isMeetingReminderActive
                                          ? AppColors.terracotta.withValues(alpha: 0.14)
                                          : AppColors.creamSubtle,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: AppColors.warmBorder),
                                    ),
                                    child: Icon(
                                      _isMeetingReminderActive
                                          ? Icons.notifications_active_rounded
                                          : Icons.notifications_none_rounded,
                                      size: 15,
                                      color: _isMeetingReminderActive
                                          ? AppColors.terracotta
                                          : AppColors.forest,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],

                        SizedBox(height: isCompact ? 8 : 12),
                        const Divider(height: 1, color: AppColors.divider),
                        SizedBox(height: isCompact ? 8 : 10),

                        // 4. Baris Harga + Detail ringkas (1 baris, tidak bertumpuk)
                        if (isCompact) ...[
                          Row(
                            children: [
                              Expanded(
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.baseline,
                                  textBaseline: TextBaseline.alphabetic,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        'Rp ${_formatRupiah(trip.pricePerPerson)}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.withTabularFigures(
                                          const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.forest,
                                            letterSpacing: -0.2,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const Text(
                                      '/org',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        color: AppColors.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              InkWell(
                                mouseCursor: SystemMouseCursors.click,
                                onTap: _openDetailSheet,
                                borderRadius: BorderRadius.circular(6),
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 2,
                                  ),
                                  child: Text(
                                    'Detail ›',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.forest,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (trip.isCurrentUserJoined ||
                              trip.isRegisteredAndPaid) ...[
                            const SizedBox(height: 6),
                            SizedBox(
                              width: double.infinity,
                              height: 30,
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  final ticket = TripETicketStore.instance
                                      .resolveTicketForJoinedTrip(trip);
                                  showTripETicketSheet(
                                    context,
                                    ticket,
                                    onTicketMutated: () {
                                      if (mounted) setState(() {});
                                      widget.onTripUpdated?.call();
                                    },
                                  );
                                },
                                icon: const Icon(
                                  Icons.confirmation_number_rounded,
                                  size: 12.5,
                                ),
                                label: const Text(
                                  'Lihat E-Tiket',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.forest,
                                  backgroundColor: AppColors.creamSubtle,
                                  side: const BorderSide(
                                    color: AppColors.sageBorder,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.xs),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ] else ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Flexible(
                                child: Text(
                                  'Rp ${_formatRupiah(trip.pricePerPerson)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.withTabularFigures(
                                    const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.forest,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                ),
                              ),
                              const Text(
                                ' / org',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (widget.isOrganizerView) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.creamSubtle,
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.xs),
                                  border: Border.all(
                                    color: AppColors.sageBorder,
                                  ),
                                ),
                                child: Text(
                                  'Kuota ${trip.quotaFilled}/${trip.quotaMax}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.forest,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                            ],
                            if (trip.isCurrentUserJoined ||
                                trip.isRegisteredAndPaid) ...[
                              TextButton.icon(
                                onPressed: () {
                                  final ticket = TripETicketStore.instance
                                      .resolveTicketForJoinedTrip(trip);
                                  showTripETicketSheet(
                                    context,
                                    ticket,
                                    onTicketMutated: () {
                                      if (mounted) setState(() {});
                                      widget.onTripUpdated?.call();
                                    },
                                  );
                                },
                                icon: const Icon(
                                  Icons.confirmation_number_rounded,
                                  size: 14,
                                  color: AppColors.forest,
                                ),
                                label: const Text(
                                  'E-Tiket',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.forest,
                                  ),
                                ),
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4,
                                  ),
                                  backgroundColor: AppColors.creamSubtle,
                                  side: const BorderSide(
                                    color: AppColors.sageBorder,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.xs),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                            ],
                            TextButton.icon(
                              onPressed: _openDetailSheet,
                              icon: const Icon(
                                Icons.info_outline_rounded,
                                size: 15,
                                color: AppColors.forest,
                              ),
                              label: const Text(
                                'Detail',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.forest,
                                ),
                              ),
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                backgroundColor: AppColors.sage,
                                shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.xs),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                        ],
                        SizedBox(height: isCompact ? 8 : AppSpacing.md),

                    // 5. Tombol Aksi Utama sesuai Role (Penyelenggara vs Peserta Terdaftar vs Wisatawan)
                    if (widget.isOrganizerView) ...[
                      if (trip.verificationStatus ==
                          TripVerificationStatus.pendingAdmin) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: AppColors.warningBg,
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            border: Border.all(
                              color: AppColors.warning.withValues(alpha: 0.5),
                            ),
                          ),
                          child: const Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.hourglass_top_rounded,
                                size: 16,
                                color: AppColors.warningDark,
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Langkah 4: Pengajuan sedang ditinjau Admin WISGO (Data Diri, KTP, Lisensi/Pengalaman). Setelah disetujui, trip tayang ke publik & Anda bisa masuk Langkah 5 (Atur Rencana).',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.warningDark,
                                    fontWeight: FontWeight.w600,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Row(
                          children: [
                            if (kDebugMode &&
                                widget.isOfflineMode &&
                                widget.onSimulateAdminApprove != null) ...[
                              Expanded(
                                flex: 3,
                                child: SizedBox(
                                  height: 42,
                                  child: ElevatedButton.icon(
                                    onPressed: widget.onSimulateAdminApprove,
                                    icon: const Icon(Icons.verified_rounded, size: 16),
                                    label: const Text(
                                      'ACC Admin (Debug)',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.forest,
                                      foregroundColor: AppColors.cream,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(AppRadius.sm),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                            ],
                            Expanded(
                              flex: 2,
                              child: SizedBox(
                                height: 42,
                                child: OutlinedButton.icon(
                                  onPressed: () =>
                                      _openDetailSheet(initialOpenEdit: true),
                                  icon: const Icon(Icons.edit_rounded, size: 15),
                                  label: const Text(
                                    'Edit Trip',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.forest,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    side: const BorderSide(
                                      color: AppColors.sageBorder,
                                      width: 1.3,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius:
                                          BorderRadius.circular(AppRadius.sm),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ] else if (trip.verificationStatus ==
                          TripVerificationStatus.rejected) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: AppColors.dangerBg,
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            border: Border.all(
                              color: AppColors.danger.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.cancel_rounded,
                                size: 16,
                                color: AppColors.danger,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  (trip.adminRejectionReason ?? '').trim().isNotEmpty
                                      ? 'Ditolak Admin: ${trip.adminRejectionReason!.trim()}'
                                      : 'Pengajuan Open Trip ditolak Admin WISGO. Silakan perbaiki detail trip Anda.',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.danger,
                                    fontWeight: FontWeight.w600,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(
                          width: double.infinity,
                          height: 42,
                          child: OutlinedButton.icon(
                            onPressed: () =>
                                _openDetailSheet(initialOpenEdit: true),
                            icon: const Icon(Icons.edit_rounded, size: 15),
                            label: const Text(
                              'Perbaiki Trip',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.danger,
                              side: const BorderSide(
                                color: AppColors.danger,
                                width: 1.2,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.sm),
                              ),
                            ),
                          ),
                        ),
                      ] else ...[
                        Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: SizedBox(
                                height: 42,
                                child: ElevatedButton.icon(
                                  onPressed: () {
                                    showModalBottomSheet(
                                      context: context,
                                      isScrollControlled: true,
                                      backgroundColor: Colors.transparent,
                                      builder: (_) => TripPlannerDetailSheet(
                                        trip: trip,
                                        isOrganizerMode: true,
                                        isJoinedParticipant: true,
                                        isOfflineMode: widget.isOfflineMode,
                                      ),
                                    );
                                  },
                                  icon: const Icon(
                                    Icons.edit_calendar_rounded,
                                    size: 15,
                                  ),
                                  label: const Text(
                                    'Atur Rencana & Persiapan',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.forest,
                                    foregroundColor: AppColors.cream,
                                    elevation: 0,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius:
                                          BorderRadius.circular(AppRadius.sm),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              flex: 2,
                              child: SizedBox(
                                height: 42,
                                child: OutlinedButton.icon(
                                  onPressed: () =>
                                      _openDetailSheet(initialOpenEdit: true),
                                  icon: const Icon(
                                    Icons.edit_rounded,
                                    size: 15,
                                  ),
                                  label: const Text(
                                    'Edit Open Trip',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.forest,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    side: const BorderSide(
                                      color: AppColors.forest,
                                      width: 1.3,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius:
                                          BorderRadius.circular(AppRadius.sm),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          children: [
                            Expanded(
                              child: SizedBox(
                                height: 39,
                                child: OutlinedButton.icon(
                                  onPressed: () {
                                    showModalBottomSheet(
                                      context: context,
                                      isScrollControlled: true,
                                      backgroundColor: Colors.transparent,
                                      builder: (_) => OpenTripParticipantsSheet(
                                        trip: trip,
                                        onUpdated: () {
                                          if (mounted) setState(() {});
                                          widget.onTripUpdated?.call();
                                        },
                                      ),
                                    );
                                  },
                                  icon: const Icon(
                                    Icons.people_alt_rounded,
                                    size: 15,
                                  ),
                                  label: Text(
                                    'Peserta (${trip.effectiveParticipantCount})',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.forest,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    side: const BorderSide(
                                      color: AppColors.sageBorder,
                                      width: 1.2,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius:
                                          BorderRadius.circular(AppRadius.sm),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: SizedBox(
                                height: 39,
                                child: OutlinedButton.icon(
                                  onPressed: () {
                                    showModalBottomSheet(
                                      context: context,
                                      isScrollControlled: true,
                                      backgroundColor: Colors.transparent,
                                      builder: (_) =>
                                          TripGroupChatSheet(trip: trip),
                                    );
                                  },
                                  icon: const Icon(
                                    Icons.forum_outlined,
                                    size: 15,
                                  ),
                                  label: const Text(
                                    'Chat Peserta',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.forest,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    side: const BorderSide(
                                      color: AppColors.sageBorder,
                                      width: 1.2,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius:
                                          BorderRadius.circular(AppRadius.sm),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ] else if (trip.isCurrentUserJoined ||
                        trip.isRegisteredAndPaid) ...[
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: SizedBox(
                              height: 42,
                              child: ElevatedButton.icon(
                                onPressed: () {
                                  showModalBottomSheet(
                                    context: context,
                                    isScrollControlled: true,
                                    backgroundColor: Colors.transparent,
                                    builder: (_) => TripPlannerDetailSheet(
                                      trip: trip,
                                      isOrganizerMode: false,
                                      isJoinedParticipant: true,
                                      isOfflineMode: widget.isOfflineMode,
                                      onReadinessFinalized: widget.onTripUpdated,
                                    ),
                                  );
                                },
                                icon: Icon(
                                  trip.isReadinessFinalized
                                      ? Icons.verified_rounded
                                      : Icons.fact_check_rounded,
                                  size: 15,
                                ),
                                label: Text(
                                  trip.isReadinessFinalized
                                      ? 'Siap Berangkat ✓'
                                      : 'Lengkapi Persiapan',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.success,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.sm),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            flex: 2,
                            child: SizedBox(
                              height: 42,
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  showModalBottomSheet(
                                    context: context,
                                    isScrollControlled: true,
                                    backgroundColor: Colors.transparent,
                                    builder: (_) =>
                                        TripGroupChatSheet(trip: trip),
                                  );
                                },
                                icon: const Icon(
                                  Icons.forum_outlined,
                                  size: 15,
                                ),
                                label: const Text(
                                  'Buka Chat',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.forest,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                  side: const BorderSide(
                                    color: AppColors.sageBorder,
                                    width: 1.3,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.sm),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (trip.isTripCompleted) ...[
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          height: 40,
                          child: ElevatedButton.icon(
                            onPressed: trip.hasReviewedOrganizer
                                ? null
                                : () async {
                                    final messenger =
                                        ScaffoldMessenger.of(context);
                                    final ok = await showOrganizerRatingDialog(
                                      context,
                                      trip: trip,
                                      isOfflineMode: widget.isOfflineMode,
                                    );
                                    if (ok && mounted) {
                                      setState(() {});
                                      widget.onTripUpdated?.call();
                                      messenger.showSnackBar(
                                        const SnackBar(
                                          backgroundColor: AppColors.success,
                                          content: Text(
                                            'Terima kasih! Rating & ulasan masuk ke Pencapaian Penyelenggara.',
                                          ),
                                        ),
                                      );
                                    }
                                  },
                            icon: Icon(
                              trip.hasReviewedOrganizer
                                  ? Icons.check_circle_rounded
                                  : Icons.star_rounded,
                              size: 16,
                            ),
                            label: Text(
                              trip.hasReviewedOrganizer
                                  ? 'Penyelenggara Sudah Diulas ✓'
                                  : 'Beri Rating & Ulasan Penyelenggara',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.warning,
                              foregroundColor: Colors.white,
                              disabledBackgroundColor: AppColors.sage,
                              disabledForegroundColor: AppColors.success,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.sm),
                              ),
                            ),
                          ),
                        ),
                      ] else if (kDebugMode && trip.isReadinessFinalized) ...[
                        const SizedBox(height: 4),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: () {
                              setState(() => trip.isTripCompleted = true);
                              OrganizerRatingStore.instance
                                  .markOrganizerTripCompleted();
                              DestinationReviewStore.instance
                                  .unlockFromCompletedOpenTrip(
                                      trip.singleDestination);
                              widget.onTripUpdated?.call();
                            },
                            icon: const Icon(Icons.flag_rounded, size: 14),
                            label: const Text(
                              'Simulasi Trip Selesai (Uji Rating)',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.info,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                          ),
                        ),
                      ],
                    ] else if (isCompact) ...[
                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 34,
                              child: OutlinedButton(
                                onPressed: () {
                                  showModalBottomSheet(
                                    context: context,
                                    isScrollControlled: true,
                                    backgroundColor: Colors.transparent,
                                    builder: (_) => TripPlannerDetailSheet(
                                      trip: trip,
                                      isOrganizerMode: false,
                                      isJoinedParticipant: false,
                                      isOfflineMode: widget.isOfflineMode,
                                    ),
                                  );
                                },
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.forest,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                  side: const BorderSide(
                                    color: AppColors.sageBorder,
                                    width: 1.2,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.sm),
                                  ),
                                ),
                                child: const Text(
                                  'Rencana',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: SizedBox(
                              height: 34,
                              child: ElevatedButton(
                                onPressed:
                                    isQuotaFull ? null : _handleDaftarAndBayar,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.forest,
                                  foregroundColor: AppColors.cream,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.sm),
                                  ),
                                ),
                                child: Text(
                                  isQuotaFull ? 'Penuh' : 'Daftar',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ] else ...[
                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 42,
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  showModalBottomSheet(
                                    context: context,
                                    isScrollControlled: true,
                                    backgroundColor: Colors.transparent,
                                    builder: (_) => TripPlannerDetailSheet(
                                      trip: trip,
                                      isOrganizerMode: false,
                                      isJoinedParticipant: false,
                                      isOfflineMode: widget.isOfflineMode,
                                    ),
                                  );
                                },
                                icon: const Icon(
                                  Icons.fact_check_outlined,
                                  size: 15,
                                ),
                                label: const Text(
                                  'Lihat Rencana',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.forest,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                  side: const BorderSide(
                                    color: AppColors.sageBorder,
                                    width: 1.3,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.sm),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: SizedBox(
                              height: 42,
                              child: ElevatedButton.icon(
                                onPressed:
                                    isQuotaFull ? null : _handleDaftarAndBayar,
                                icon: const Icon(Icons.payment_rounded, size: 15),
                                label: Text(
                                  isQuotaFull ? 'Penuh' : 'Daftar & Bayar',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.forest,
                                  foregroundColor: AppColors.cream,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.sm),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
      },
    );
  }

  Widget _buildQuietShortcut({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool compact = false,
  }) {
    return Expanded(
      child: Material(
        color: AppColors.forest,
        borderRadius: BorderRadius.circular(compact ? 8 : 10),
        child: InkWell(
          mouseCursor: SystemMouseCursors.click,
          onTap: onTap,
          borderRadius: BorderRadius.circular(compact ? 8 : 10),
          child: Padding(
            padding: EdgeInsets.symmetric(
              vertical: compact ? 6 : 7,
              horizontal: compact ? 2 : 4,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: compact ? 11.5 : 13, color: AppColors.cream),
                SizedBox(width: compact ? 2.5 : 4),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.cream,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
