import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/auth_guard_dialog.dart';
import '../../../fair_price/data/models/fair_price_tariff_model.dart';
import '../../../saved/services/destination_review_store.dart';
import '../../models/open_trip_model.dart';
import 'open_trip_create_sheet.dart';
import 'open_trip_detail_sheet.dart';
import 'open_trip_participants_sheet.dart';
import 'trip_group_chat_sheet.dart';
import 'trip_planner_detail_sheet.dart';

/// Hub Khusus Penyelenggara Open Trip (dibuka dari tombol bawah "Open Trip" di Trip Go)
class OpenTripOrganizerHubSheet extends StatefulWidget {
  final List<OpenTripItem> allTrips;
  final ValueListenable<List<OpenTripItem>>? allTripsListenable;
  final List<SavedDestinationModel> destinations;
  final bool isOfflineMode;
  final ValueChanged<OpenTripItem> onTripCreated;
  final VoidCallback onTripsChanged;

  const OpenTripOrganizerHubSheet({
    super.key,
    required this.allTrips,
    this.allTripsListenable,
    this.destinations = const <SavedDestinationModel>[],
    this.isOfflineMode = false,
    required this.onTripCreated,
    required this.onTripsChanged,
  });

  @override
  State<OpenTripOrganizerHubSheet> createState() =>
      _OpenTripOrganizerHubSheetState();
}

class _OpenTripOrganizerHubSheetState extends State<OpenTripOrganizerHubSheet> {
  String? _hubBannerMessage;
  bool _hubBannerIsError = false;

  bool get _isGuestMode => !widget.isOfflineMode && !ApiConfig.isAuthenticated;

  List<OpenTripItem> get _allTrips =>
      widget.allTripsListenable?.value ?? widget.allTrips;

  void _replaceTrips(List<OpenTripItem> next) {
    final listenable = widget.allTripsListenable;
    if (listenable is ValueNotifier<List<OpenTripItem>>) {
      listenable.value = next;
      return;
    }
    widget.allTrips
      ..clear()
      ..addAll(next);
  }

  @override
  void initState() {
    super.initState();
    ApiConfig.authNotifier.addListener(_onAuthChanged);
  }

  @override
  void dispose() {
    ApiConfig.authNotifier.removeListener(_onAuthChanged);
    super.dispose();
  }

  void _onAuthChanged() {
    if (!mounted) return;
    setState(() {});
  }

  void _handleGuestLogin() {
    AuthGuard.check(
      context,
      featureName: 'Panel Penyelenggara Open Trip',
      requireCompleteProfile: false,
      onAuthenticated: () {
        widget.onTripsChanged();
        if (mounted) setState(() {});
      },
    );
  }

  void _approveTripForTesting(OpenTripItem trip) {
    setState(() {
      trip.verificationStatus = TripVerificationStatus.approved;
      _hubBannerIsError = false;
      _hubBannerMessage =
          'Disetujui Admin! "${trip.title}" kini aktif di Trip Go & seluruh menu Penyelenggara terbuka.';
    });
    OrganizerNotificationBridge.emit(
      tripId: trip.id,
      tripTitle: trip.title,
      approved: true,
    );
    widget.onTripsChanged();
  }

  Future<void> _showSubmitSuccessDialog(OpenTripItem newTrip) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cream,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.verified_rounded, color: AppColors.forest, size: 22),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Pengajuan Verifikasi Terkirim ✓',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          kDebugMode && widget.isOfflineMode
              ? 'Open Trip "${newTrip.title}" (${newTrip.singleDestination}) berhasil diajukan dengan status Menunggu Admin.\n\nMode luring (debug): Anda dapat mensimulasikan persetujuan Admin untuk pengujian lokal.'
              : 'Open Trip "${newTrip.title}" (${newTrip.singleDestination}) berhasil diajukan dan sedang ditinjau oleh Admin WISGO. Anda akan menerima notifikasi setelah pengajuan disetujui.',
          style: const TextStyle(fontSize: 12.5, color: AppColors.ink, height: 1.45),
        ),
        actions: [
          if (kDebugMode && widget.isOfflineMode) ...[
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                'Nanti (Menunggu Admin)',
                style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                _approveTripForTesting(newTrip);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.forest,
                foregroundColor: AppColors.cream,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text(
                'ACC Admin (Debug)',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
            ),
          ] else
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.forest,
                foregroundColor: AppColors.cream,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text(
                'Mengerti',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
            ),
        ],
      ),
    );
  }

  void _openCreateForm() {
    final myTrips = _allTrips
        .where((t) => t.isCreatedByCurrentUser)
        .toList();
    final isVerifiedOrganizer = myTrips.any(
      (t) => t.verificationStatus == TripVerificationStatus.approved,
    );
    final latestTrip = myTrips.isNotEmpty ? myTrips.first : null;
    void openCreateSheet() {
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => OpenTripCreateSheet(
          isOfflineMode: widget.isOfflineMode,
          isVerifiedOrganizer: isVerifiedOrganizer,
          destinations: widget.destinations,
          initialSocialMedia: latestTrip?.organizer.socialMedia,
          initialExperience: latestTrip?.organizer.experienceYears,
          onTripCreated: (newTrip) {
            if (!_allTrips.any((t) => t.id == newTrip.id)) {
              _replaceTrips(<OpenTripItem>[newTrip, ..._allTrips]);
            }
            widget.onTripCreated(newTrip);
            setState(() {
              _hubBannerIsError = false;
              _hubBannerMessage =
                  'Pengajuan "${newTrip.title}" terkirim! Menunggu verifikasi Admin WISGO.';
            });
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _showSubmitSuccessDialog(newTrip);
            });
          },
        ),
      );
    }

    if (widget.isOfflineMode) {
      openCreateSheet();
      return;
    }

    AuthGuard.check(
      context,
      featureName: 'Buat Open Trip',
      requireCompleteProfile: true,
      onAuthenticated: openCreateSheet,
    );
  }

  Widget _buildStepDot(String num, String label, bool isDone) {
    return Expanded(
      child: Column(
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: isDone ? AppColors.success : AppColors.creamSubtle,
              shape: BoxShape.circle,
              border: Border.all(
                color: isDone ? AppColors.success : AppColors.warmBorder,
              ),
            ),
            alignment: Alignment.center,
            child: isDone
                ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
                : Text(
                    num,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppColors.muted,
                    ),
                  ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: isDone ? FontWeight.w700 : FontWeight.w600,
              color: isDone ? AppColors.ink : AppColors.muted,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final listenable = widget.allTripsListenable;
    if (listenable == null) return _buildSheet(context);
    return ValueListenableBuilder<List<OpenTripItem>>(
      valueListenable: listenable,
      builder: (context, _, __) => _buildSheet(context),
    );
  }

  Widget _buildSheet(BuildContext context) {
    final isGuest = _isGuestMode;
    final myTrips = isGuest
        ? const <OpenTripItem>[]
        : _allTrips.where((t) => t.isCurrentUserHost).toList();
    final hasApproved = myTrips
        .any((t) => t.verificationStatus == TripVerificationStatus.approved);
    final hasPending = myTrips
        .any((t) => t.verificationStatus == TripVerificationStatus.pendingAdmin);

    return Container(
      height: MediaQuery.of(context).size.height * 0.88,
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(top: 10, bottom: 8),
              decoration: BoxDecoration(
                color: AppColors.warmBorder,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'PANEL PENYELENGGARA',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                          color: AppColors.brush,
                        ),
                      ),
                      Text(
                        'Open Trip Saya',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: AppColors.ink),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.warmBorder),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                children: [
                  if (_hubBannerMessage != null) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _hubBannerIsError ? AppColors.dangerBg : AppColors.successBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _hubBannerIsError ? AppColors.danger : AppColors.successBorder,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            _hubBannerIsError ? Icons.info_outline_rounded : Icons.check_circle_rounded,
                            size: 18,
                            color: _hubBannerIsError ? AppColors.danger : AppColors.success,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _hubBannerMessage!,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _hubBannerIsError ? AppColors.danger : AppColors.forest,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (isGuest) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: AppColors.bgCard,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.warmBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.sage,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Text(
                              'MODE TAMU',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.4,
                                color: AppColors.forest,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'Kelola atau Buat Open Trip',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Sudah jadi Penyelenggara? Masuk untuk memantau trip & peserta Anda. Baru ingin membuka Open Trip? Masuk untuk mengajukan verifikasi KTP.',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                              height: 1.45,
                            ),
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'ALUR PENYELENGGARA RESMI',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                              color: AppColors.brush,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildStepDot('1', 'Data Diri', false),
                              _buildStepDot('2', 'Upload KTP', false),
                              _buildStepDot('3', 'Lisensi /\nPengalaman', false),
                              _buildStepDot('4', 'Verifikasi\nAdmin', false),
                              _buildStepDot('5', 'Atur &\nKelola', false),
                            ],
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _handleGuestLogin,
                        icon: const Icon(Icons.login_rounded, size: 18),
                        label: const Text(
                          'Masuk untuk Kelola / Buat Open Trip',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.forest,
                          foregroundColor: AppColors.cream,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ] else ...[
                  // Kartu Status Penyelenggara 5 Langkah
                  Container(
                    padding: const EdgeInsets.all(14),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: AppColors.bgCard,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.warmBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              const Text(
                                'STATUS PENYELENGGARA',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.5,
                                  color: AppColors.brush,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: hasApproved
                                      ? AppColors.successBg
                                      : (hasPending
                                          ? AppColors.warningBg
                                          : AppColors.sage),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  hasApproved
                                      ? 'Penyelenggara Terverifikasi ✓'
                                      : (hasPending
                                          ? 'Menunggu Verifikasi Admin'
                                          : 'Belum Mengajukan'),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: hasApproved
                                        ? AppColors.success
                                        : (hasPending
                                            ? AppColors.warningDark
                                            : AppColors.forest),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (hasApproved)
                          const Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.verified_user_outlined,
                                size: 16,
                                color: AppColors.success,
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Identitas & e-KTP Anda sudah tersimpan. Setiap Open Trip baru tetap ditinjau Admin sebelum tayang.',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.muted,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            ],
                          )
                        else
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildStepDot('1', 'Data Diri', myTrips.isNotEmpty),
                              _buildStepDot('2', 'Upload KTP', myTrips.isNotEmpty),
                              _buildStepDot('3', 'Lisensi /\nPengalaman', myTrips.isNotEmpty),
                              _buildStepDot('4', 'Verifikasi\nAdmin', false),
                              _buildStepDot('5', 'Atur &\nKelola', false),
                            ],
                          ),
                      ],
                    ),
                  ),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _openCreateForm,
                      icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                      label: Text(
                        hasApproved
                            ? 'Buat Open Trip Baru'
                            : 'Buat Open Trip & Ajukan Verifikasi',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.forest,
                        foregroundColor: AppColors.cream,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  Text(
                    'Daftar Open Trip yang Anda Kelola (${myTrips.length})',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 10),

                  if (myTrips.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: AppColors.bgCard,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.warmBorder),
                      ),
                      child: const Text(
                        'Semua wisatawan bisa menjadi penyelenggara! Klik tombol di atas untuk mengisi Data Diri, Upload KTP, serta Lisensi/Pengalaman. Setelah disetujui Admin, Anda dapat mengatur Rencana & Persiapan serta memantau Data & Kelengkapan Peserta.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.muted,
                          height: 1.45,
                        ),
                      ),
                    )
                  else
                    ...myTrips.map((trip) {
                      final isApproved = trip.verificationStatus ==
                          TripVerificationStatus.approved;
                      final isRejected = trip.verificationStatus ==
                          TripVerificationStatus.rejected;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.bgCard,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isRejected
                                ? AppColors.danger
                                : AppColors.sageBorder,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    trip.title,
                                    style: const TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: trip.isTripCompleted
                                        ? AppColors.infoBg
                                        : (isRejected
                                            ? AppColors.dangerBg
                                            : (isApproved
                                                ? AppColors.successBg
                                                : AppColors.warningBg)),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    trip.isTripCompleted
                                        ? 'Selesai ✓'
                                        : (isRejected
                                            ? 'Ditolak Admin'
                                            : (isApproved
                                                ? 'Disetujui ✓'
                                                : 'Menunggu Admin')),
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: trip.isTripCompleted
                                          ? AppColors.info
                                          : (isRejected
                                              ? AppColors.danger
                                              : (isApproved
                                                  ? AppColors.success
                                                  : AppColors.warningDark)),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${trip.singleDestination} • Level ${trip.difficultyLevel} • ${trip.departureDate}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.muted,
                              ),
                            ),
                            if (isApproved) ...[
                              const SizedBox(height: 8),
                              Builder(
                                builder: (_) {
                                  final paidCount = trip.participants
                                      .where((p) =>
                                          p.paymentStatus == 'ESCROW_LOCKED' ||
                                          p.paymentStatus == 'RELEASED')
                                      .length;
                                  final escrowLocked = trip.participants
                                      .where((p) =>
                                          p.paymentStatus == 'ESCROW_LOCKED')
                                      .fold<int>(
                                        0,
                                        (sum, p) =>
                                            sum +
                                            (p.totalPaid > 0 ? p.totalPaid : 0),
                                      );
                                  final remaining =
                                      (trip.quotaMax - trip.quotaFilled)
                                          .clamp(0, trip.quotaMax);
                                  final escrowLabel = escrowLocked
                                      .toString()
                                      .replaceAllMapped(
                                        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
                                        (m) => '${m[1]}.',
                                      );
                                  Widget chip(
                                    String text,
                                    Color bg,
                                    Color fg,
                                  ) {
                                    return Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: bg,
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        text,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: fg,
                                        ),
                                      ),
                                    );
                                  }

                                  return Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      chip(
                                        'Terdaftar ${trip.effectiveParticipantCount}',
                                        AppColors.sage,
                                        AppColors.forest,
                                      ),
                                      chip(
                                        'Sisa $remaining kursi',
                                        remaining == 0
                                            ? AppColors.coralTint
                                            : AppColors.creamSubtle,
                                        remaining == 0
                                            ? AppColors.terracotta
                                            : AppColors.ink,
                                      ),
                                      if (trip.participants.isNotEmpty) ...[
                                        chip(
                                          'Bayar $paidCount/${trip.participants.length}',
                                          AppColors.successBg,
                                          AppColors.success,
                                        ),
                                        chip(
                                          'Escrow Rp $escrowLabel',
                                          AppColors.warningBg,
                                          AppColors.warningDark,
                                        ),
                                      ],
                                    ],
                                  );
                                },
                              ),
                            ],
                            const SizedBox(height: 10),

                            if (isRejected) ...[
                              Container(
                                padding: const EdgeInsets.all(10),
                                margin: const EdgeInsets.only(bottom: 10),
                                decoration: BoxDecoration(
                                  color: AppColors.dangerBg,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  'Ditolak Admin: ${trip.adminRejectionReason ?? 'Foto KTP / Lisensi belum jelas. Silakan ajukan ulang.'}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.danger,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  onPressed: _openCreateForm,
                                  icon: const Icon(Icons.refresh_rounded, size: 16),
                                  label: const Text(
                                    'Perbaiki & Ajukan Ulang',
                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.danger,
                                    side: const BorderSide(color: AppColors.danger),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                              ),
                            ] else if (!isApproved) ...[
                              if (kDebugMode && widget.isOfflineMode)
                                Row(
                                  children: [
                                    Expanded(
                                      child: ElevatedButton.icon(
                                        onPressed: () => _approveTripForTesting(trip),
                                        icon: const Icon(Icons.verified_rounded, size: 15),
                                        label: const Text(
                                          'ACC Admin (Debug)',
                                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                                        ),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppColors.forest,
                                          foregroundColor: AppColors.cream,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        onPressed: () {
                                          setState(() {
                                            trip.verificationStatus =
                                                TripVerificationStatus.rejected;
                                            trip.adminRejectionReason =
                                                'Foto KTP kurang jelas atau nomor lisensi tidak valid.';
                                            _hubBannerIsError = true;
                                            _hubBannerMessage =
                                                'Notifikasi terkirim: Pengajuan "${trip.title}" ditolak Admin (debug).';
                                          });
                                          OrganizerNotificationBridge.emit(
                                            tripId: trip.id,
                                            tripTitle: trip.title,
                                            approved: false,
                                            reason: trip.adminRejectionReason!,
                                          );
                                          widget.onTripsChanged();
                                        },
                                        icon: const Icon(Icons.close_rounded, size: 15),
                                        label: const Text(
                                          'Tolak (Debug)',
                                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: AppColors.danger,
                                          side: const BorderSide(color: AppColors.danger),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                )
                              else
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: AppColors.warningBg,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Row(
                                    children: [
                                      Icon(
                                        Icons.hourglass_top_rounded,
                                        size: 15,
                                        color: AppColors.warningDark,
                                      ),
                                      SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'Pengajuan sedang ditinjau Admin WISGO. Menu pengelolaan otomatis terbuka setelah disetujui.',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.warningDark,
                                            height: 1.35,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ] else ...[
                              Row(
                                children: [
                                  Expanded(
                                    child: ElevatedButton.icon(
                                      onPressed: () {
                                        showModalBottomSheet<void>(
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
                                      icon: const Icon(Icons.edit_calendar_rounded, size: 15),
                                      label: const Text(
                                        'Atur Rencana',
                                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.forest,
                                        foregroundColor: AppColors.cream,
                                        elevation: 0,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () {
                                        showModalBottomSheet<void>(
                                          context: context,
                                          isScrollControlled: true,
                                          backgroundColor: Colors.transparent,
                                          builder: (_) => OpenTripParticipantsSheet(
                                            trip: trip,
                                            onUpdated: () {
                                              setState(() {});
                                              widget.onTripsChanged();
                                            },
                                          ),
                                        );
                                      },
                                      icon: const Icon(Icons.people_alt_rounded, size: 15),
                                      label: Text(
                                        'Peserta (${trip.effectiveParticipantCount})',
                                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: AppColors.forest,
                                        side: const BorderSide(color: AppColors.sageBorder),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () {
                                        showModalBottomSheet<void>(
                                          context: context,
                                          isScrollControlled: true,
                                          backgroundColor: Colors.transparent,
                                          builder: (_) => TripGroupChatSheet(trip: trip),
                                        );
                                      },
                                      icon: const Icon(Icons.forum_outlined, size: 15),
                                      label: const Text(
                                        'Chat Peserta',
                                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: AppColors.forest,
                                        side: const BorderSide(color: AppColors.sageBorder),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  if (!trip.isTripCompleted)
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        onPressed: () {
                                          setState(() => trip.isTripCompleted = true);
                                          OrganizerRatingStore.instance
                                              .markOrganizerTripCompleted();
                                          DestinationReviewStore.instance
                                              .unlockFromCompletedOpenTrip(
                                                  trip.singleDestination);
                                          widget.onTripsChanged();
                                        },
                                        icon: const Icon(Icons.flag_rounded, size: 15),
                                        label: const Text(
                                          'Tandai Selesai',
                                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: AppColors.info,
                                          side: const BorderSide(color: AppColors.infoBorder),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  onPressed: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => OpenTripDetailSheet(
                                          trip: trip,
                                          initialOpenEdit: true,
                                          onTripUpdated: (updated) {
                                            final idx = _allTrips
                                                .indexWhere((t) => t.id == updated.id);
                                            if (idx != -1) {
                                              final next =
                                                  List<OpenTripItem>.of(_allTrips);
                                              next[idx] = updated;
                                              _replaceTrips(next);
                                            }
                                            setState(() {});
                                            widget.onTripsChanged();
                                          },
                                          onTripDeleted: (deletedId) {
                                            _replaceTrips(
                                              _allTrips
                                                  .where((t) => t.id != deletedId)
                                                  .toList(),
                                            );
                                            setState(() {});
                                            widget.onTripsChanged();
                                          },
                                        ),
                                      ),
                                    );
                                  },
                                  icon: const Icon(Icons.edit_rounded, size: 15),
                                  label: const Text(
                                    'Edit Open Trip',
                                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.forest,
                                    side: const BorderSide(color: AppColors.forest),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
