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
import 'destination_weather_sheet.dart';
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
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => OpenTripDetailSheet(
        trip: widget.trip,
        initialOpenEdit: initialOpenEdit,
        onTripUpdated: (updated) {
          widget.onTripEdited?.call(updated);
          widget.onTripUpdated?.call();
        },
        onTripDeleted: widget.onTripDeleted,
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

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.bgCard,
        borderRadius: BorderRadius.circular(20),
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
            blurRadius: 16,
            offset: const Offset(0, 5),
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
                height: 146,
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
                        child: const Center(
                          child: Icon(
                            Icons.landscape_rounded,
                            size: 40,
                            color: AppColors.forest,
                          ),
                        ),
                      ),
                    ),
                    // Top dark scrim tipis untuk kontras badge + bottom fade mulus ke bgCard (persis gaya Beranda)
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
                    // Top Bar: Kategori (Kiri) + Status Kuota & Share (Kanan)
                    Positioned(
                      top: 12,
                      left: 12,
                      right: 12,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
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
                          const SizedBox(width: AppSpacing.sm),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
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
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.cream,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              GestureDetector(
                                onTap: _openShareSheet,
                                child: Container(
                                  width: 28,
                                  height: 28,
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
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // 2. Konten Kartu Menyatu Langsung dari Fade Foto (Tanpa Garis Kaku)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Judul Trip + Durasi Pill
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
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
                    ),
                    const SizedBox(height: 4),
                    // Lokasi Destinasi (Seragam gaya Beranda)
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on_rounded,
                          size: 14,
                          color: AppColors.forest,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            trip.singleDestination,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: AppColors.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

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
                    const SizedBox(height: 8),

                    // Titik Kumpul Card Ringkas + Pengingat + Peta Maps (Poin 11)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.cream.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.warmBorder),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.pin_drop_outlined,
                            size: 14.5,
                            color: AppColors.forest,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: InkWell(
                              mouseCursor: SystemMouseCursors.click,
                              borderRadius: BorderRadius.circular(AppRadius.xs),
                              onTap: () {
                                showModalBottomSheet(
                                  context: context,
                                  isScrollControlled: true,
                                  backgroundColor: Colors.transparent,
                                  builder: (_) =>
                                      GoogleMapsMeetingPointSheet(trip: trip),
                                );
                              },
                              child: Text(
                                'Titik Kumpul: ${trip.meetingPointName}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Tooltip(
                            message: _isMeetingReminderActive
                                ? 'Pengingat titik kumpul aktif'
                                : 'Aktifkan pengingat titik kumpul',
                            child: InkWell(
                              mouseCursor: SystemMouseCursors.click,
                              onTap: _toggleMeetingReminder,
                              borderRadius: BorderRadius.circular(AppRadius.xs),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 2,
                                ),
                                child: Icon(
                                  _isMeetingReminderActive
                                      ? Icons.notifications_active_rounded
                                      : Icons.notifications_none_rounded,
                                  size: 15.5,
                                  color: _isMeetingReminderActive
                                      ? AppColors.terracotta
                                      : AppColors.muted,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          InkWell(
                            mouseCursor: SystemMouseCursors.click,
                            borderRadius: BorderRadius.circular(AppRadius.xs),
                            onTap: () {
                              showModalBottomSheet(
                                context: context,
                                isScrollControlled: true,
                                backgroundColor: Colors.transparent,
                                builder: (_) =>
                                    GoogleMapsMeetingPointSheet(trip: trip),
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.sage.withValues(alpha: 0.7),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'Peta ↗',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.forest,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // 3. Bilah Pintasan Fitur: Chat · Cuaca · Ulasan · 360° (Poin 5, 6, 7, 10)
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
                          icon: Icons.wb_cloudy_outlined,
                          label: 'Cuaca',
                          onTap: () {
                            showModalBottomSheet(
                              context: context,
                              isScrollControlled: true,
                              backgroundColor: Colors.transparent,
                              builder: (_) => DestinationWeatherSheet(
                                destinationName: trip.singleDestination,
                              ),
                            );
                          },
                        ),
                        const SizedBox(width: 6),
                        _buildQuietShortcut(
                          icon: Icons.reviews_outlined,
                          label: 'Ulasan',
                          onTap: () {
                            if (widget.onOpenDestinationReviews != null) {
                              widget.onOpenDestinationReviews!();
                            } else {
                              _openDetailSheet();
                            }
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
                      ],
                    ),

                    const SizedBox(height: 12),
                    const Divider(height: 1, color: AppColors.divider),
                    const SizedBox(height: 10),

                    // 4. Baris Harga + Tombol E-Tiket (jika sudah terdaftar) & Detail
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
                    const SizedBox(height: AppSpacing.md),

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
  }

  Widget _buildQuietShortcut({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Material(
        color: AppColors.creamSubtle,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          mouseCursor: SystemMouseCursors.click,
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.warmBorder),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 13.5, color: AppColors.forest),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.forest,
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
