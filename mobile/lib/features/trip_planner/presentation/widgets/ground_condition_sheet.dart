import 'package:flutter/material.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/auth_guard_dialog.dart';
import '../../../../core/widgets/wisgo_button.dart';
import '../../../../core/widgets/wisgo_tap.dart';
import '../../models/ground_condition_model.dart';

/// Modal Input & Feed Pengalaman & Kondisi Nyata di Lokasi (Crowdsourced Wisatawan)
/// Persyaratan: Manual tanpa template khusus, rating 1-5, minimal 30 karakter agar informatif.
class GroundConditionSheet extends StatefulWidget {
  final String destinationId;
  final String destinationName;

  const GroundConditionSheet({
    super.key,
    required this.destinationName,
    this.destinationId = '',
  });

  @override
  State<GroundConditionSheet> createState() => _GroundConditionSheetState();
}

class _GroundConditionSheetState extends State<GroundConditionSheet> {
  final TextEditingController _textController = TextEditingController();
  final FocusNode _textFocusNode = FocusNode();
  final List<String> _selectedTags = [];
  final Set<String> _helpfulInFlight = <String>{};

  int _rating = 5;
  bool _isWritingMode = false;
  bool _isLoadingRemote = false;
  bool _isSubmitting = false;
  String? _loadError;
  String? _commentError;

  List<GroundConditionReport> _remoteReports = <GroundConditionReport>[];
  late List<GroundConditionReport> _reports;

  @override
  void initState() {
    super.initState();
    _rebuildCombinedReports();
    if (widget.destinationId.trim().isNotEmpty) {
      _loadRemoteReports();
    }
  }

  @override
  void dispose() {
    _textController.dispose();
    _textFocusNode.dispose();
    super.dispose();
  }

  void _rebuildCombinedReports() {
    _reports = <GroundConditionReport>[
      ..._remoteReports,
      ...kSampleGroundReports,
    ];
  }

  Future<void> _loadRemoteReports() async {
    final destId = widget.destinationId.trim();
    if (destId.isEmpty) return;

    setState(() {
      _isLoadingRemote = true;
      _loadError = null;
    });

    final resp = await ApiService.getDestinationReviews(destId);
    if (!mounted) return;

    if (resp.isSuccess && resp.data is Map<String, dynamic>) {
      final rawList = resp.data['reviews'];
      final parsed = <GroundConditionReport>[];
      if (rawList is List) {
        for (final item in rawList) {
          if (item is Map<String, dynamic>) {
            parsed.add(GroundConditionReport.fromBackendJson(item));
          } else if (item is Map) {
            parsed.add(GroundConditionReport.fromBackendJson(Map<String, dynamic>.from(item)));
          }
        }
      }
      setState(() {
        _remoteReports = parsed;
        _rebuildCombinedReports();
        _isLoadingRemote = false;
        _loadError = null;
      });
    } else {
      setState(() {
        _isLoadingRemote = false;
        _loadError = resp.message.isNotEmpty
            ? resp.message
            : 'Gagal memuat laporan langsung dari server';
      });
    }
  }

  void _toggleTag(String tag) {
    setState(() {
      if (_selectedTags.contains(tag)) {
        _selectedTags.remove(tag);
      } else {
        _selectedTags.add(tag);
      }
    });
  }

  void _handleSubmitPressed() {
    if (_isSubmitting) return;
    final text = _textController.text.trim();
    if (text.length < kMinGroundReportChars) {
      final missing = kMinGroundReportChars - text.length;
      setState(() {
        _commentError =
            'Laporan minimal $kMinGroundReportChars karakter (kurang $missing karakter lagi).';
      });
      _textFocusNode.requestFocus();
      return;
    }

    setState(() => _commentError = null);

    if (widget.destinationId.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: AppColors.terracotta,
          content: Text('ID destinasi belum tertaut pada jadwal Open Trip ini.'),
        ),
      );
      return;
    }

    AuthGuard.check(
      context,
      featureName: 'Kirim Laporan Kondisi Lokasi',
      onAuthenticated: _submitReportToApi,
    );
  }

  Future<void> _submitReportToApi() async {
    final text = _textController.text.trim();
    if (text.length < kMinGroundReportChars || _isSubmitting) return;

    setState(() => _isSubmitting = true);

    final resp = await ApiService.createDestinationReview(
      destinationId: widget.destinationId,
      rating: _rating,
      reviewComment: text,
      tags: List<String>.from(_selectedTags),
    );
    if (!mounted) return;

    setState(() => _isSubmitting = false);

    if (resp.isSuccess && resp.data is Map) {
      final rawReview = resp.data['review'];
      if (rawReview is Map) {
        final created = GroundConditionReport.fromBackendJson(
          Map<String, dynamic>.from(rawReview),
        );
        setState(() {
          _remoteReports.insert(0, created);
          _rebuildCombinedReports();
          _textController.clear();
          _selectedTags.clear();
          _rating = 5;
          _commentError = null;
          _isWritingMode = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.forest,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            content: Row(
              children: [
                Icon(
                  created.isVerifiedTourist
                      ? Icons.verified_rounded
                      : Icons.check_circle_rounded,
                  color: AppColors.cream,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    created.isVerifiedTourist
                        ? 'Laporan Kondisi Terverifikasi GPS berhasil diterbitkan!'
                        : 'Terima kasih! Laporan kondisi lokasi Anda telah disimpan.',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                      color: AppColors.cream,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        return;
      }
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.terracotta,
        behavior: SnackBarBehavior.floating,
        content: Text(
          resp.message.isNotEmpty
              ? resp.message
              : 'Gagal mengirim laporan ke server.',
        ),
      ),
    );
  }

  void _handleHelpfulTap(GroundConditionReport report) {
    if (!report.isFromServer || report.id.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          duration: Duration(seconds: 2),
          content: Text('Vote bermanfaat aktif untuk laporan langsung dari database.'),
        ),
      );
      return;
    }

    AuthGuard.check(
      context,
      featureName: 'Tandai Laporan Bermanfaat',
      onAuthenticated: () => _toggleHelpful(report.id),
    );
  }

  Future<void> _toggleHelpful(String reviewId) async {
    if (_helpfulInFlight.contains(reviewId)) return;
    setState(() => _helpfulInFlight.add(reviewId));

    final resp = await ApiService.toggleReviewHelpful(reviewId: reviewId);
    if (!mounted) return;

    setState(() => _helpfulInFlight.remove(reviewId));

    if (resp.isSuccess && resp.data is Map) {
      final countVal = resp.data['helpful_count'];
      final isHelpfulVal = resp.data['is_helpful'] == true;
      final newCount = (countVal is num) ? countVal.toInt() : null;

      setState(() {
        _remoteReports = _remoteReports.map((item) {
          if (item.id != reviewId) return item;
          return item.copyWith(
            helpfulCount: newCount ?? item.helpfulCount,
            isHelpfulByMe: isHelpfulVal,
          );
        }).toList();
        _rebuildCombinedReports();
      });
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.terracotta,
          content: Text(resp.message.isNotEmpty ? resp.message : 'Gagal memperbarui vote bermanfaat.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentLength = _textController.text.trim().length;
    final isLengthValid = currentLength >= kMinGroundReportChars;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.warmBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: AppColors.success.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.visibility_rounded,
                            color: AppColors.success,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Kondisi Nyata di Lokasi',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.ink,
                                ),
                              ),
                              Text(
                                widget.destinationName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.ink.withValues(alpha: 0.65),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  WisgoTap(
                    tooltip: 'Tutup kondisi lokasi',
                    minTouchTarget: 44,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    onTap: () => Navigator.pop(context),
                    child: const Icon(Icons.close_rounded, color: AppColors.ink),
                  ),
                ],
              ),
            ),

            // Main View
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 8,
                  bottom: MediaQuery.of(context).viewInsets.bottom + 12,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Banner Penjelasan Sumber Ulasan Nyata & Hybrid GPS
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.successBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.successBorder),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.verified_user_rounded,
                            color: AppColors.success,
                            size: 19,
                          ),
                          SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Ulasan Pengunjung Riil & Hybrid GPS',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.forest,
                                  ),
                                ),
                                SizedBox(height: 3),
                                Text(
                                  'Wisatawan yang telah check-in Paspor Minang di destinasi ini otomatis mendapat badge Terverifikasi GPS. Wisatawan umum tetap dapat berbagi laporan kondisi nyata.',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppColors.forest,
                                    height: 1.35,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Banner Edukasi
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.infoBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.infoBorder),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            color: AppColors.info,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Ceritakan kondisi riil yang Anda temui secara bebas tanpa template. Penuhi minimal $kMinGroundReportChars karakter agar informatif.',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.info,
                                height: 1.3,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 14),

                    if (!_isWritingMode)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: WisgoButton(
                          key: const Key('btn_open_ground_report_form'),
                          width: double.infinity,
                          size: WisgoButtonSize.medium,
                          label: 'Tulis Laporan Kondisi Terkini',
                          icon: const Icon(Icons.edit_note_rounded, size: 18),
                          onPressed: () => setState(() => _isWritingMode = true),
                        ),
                      ),

                    // Form Input Laporan
                    if (_isWritingMode) ...[
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.bgCard,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: AppColors.warmBorder),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.ink.withValues(alpha: 0.04),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Laporan Pengalaman Bebas',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.ink,
                                  ),
                                ),
                                TextButton(
                                  onPressed: _isSubmitting
                                      ? null
                                      : () => setState(() {
                                            _isWritingMode = false;
                                            _commentError = null;
                                          }),
                                  child: const Text(
                                    'Batal',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: AppColors.danger,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),

                            // Pemilih Rating Bintang 1-5 (selaras kontrak backend & desain.md)
                            Row(
                              children: [
                                const Text(
                                  'Rating Kondisi:',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.ink,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                ...List.generate(5, (idx) {
                                  final star = idx + 1;
                                  return WisgoTap(
                                    tooltip: 'Rating $star dari 5',
                                    minTouchTarget: 44,
                                    borderRadius: BorderRadius.circular(AppRadius.pill),
                                    onTap: () => setState(() => _rating = star),
                                    child: Icon(
                                      star <= _rating
                                          ? Icons.star_rounded
                                          : Icons.star_outline_rounded,
                                      size: 22,
                                      color: star <= _rating
                                          ? AppColors.warning
                                          : AppColors.warmBorder,
                                    ),
                                  );
                                }),
                                const SizedBox(width: 4),
                                Text(
                                  '$_rating/5',
                                  style: AppTypography.caption.copyWith(
                                    color: AppColors.forest,
                                    fontFeatures: const [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),

                            Semantics(
                              label: 'Kondisi nyata di lapangan',
                              textField: true,
                              child: TextField(
                                key: const Key('field_ground_report_comment'),
                                controller: _textController,
                                focusNode: _textFocusNode,
                                maxLines: 4,
                                onChanged: (val) {
                                  setState(() {
                                    if (_commentError != null &&
                                        val.trim().length >= kMinGroundReportChars) {
                                      _commentError = null;
                                    }
                                  });
                                },
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.ink,
                                ),
                                decoration: InputDecoration(
                                  hintText:
                                      'Tulis kondisi langsung (jalur, debit air, parkir, tarif loket)…',
                                  hintStyle: TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.ink.withValues(alpha: 0.45),
                                  ),
                                  filled: true,
                                  fillColor: AppColors.cream,
                                  contentPadding: const EdgeInsets.all(12),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide(
                                      color: _commentError != null
                                          ? AppColors.danger
                                          : AppColors.warmBorder,
                                    ),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide(
                                      color: _commentError != null
                                          ? AppColors.danger
                                          : AppColors.warmBorder,
                                    ),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide(
                                      color: _commentError != null
                                          ? AppColors.danger
                                          : AppColors.forest,
                                      width: 1.5,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),

                            // Live Character Count Indicator
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isLengthValid
                                          ? AppColors.successBorder
                                          : AppColors.warningBg,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          isLengthValid
                                              ? Icons.check_circle_rounded
                                              : Icons.warning_amber_rounded,
                                          size: 12,
                                          color: isLengthValid
                                              ? AppColors.success
                                              : AppColors.warning,
                                        ),
                                        const SizedBox(width: 4),
                                        Flexible(
                                          child: Text(
                                            isLengthValid
                                                ? 'Karakter memenuhi syarat ($currentLength/$kMinGroundReportChars)'
                                                : 'Minimal $kMinGroundReportChars karakter (kurang ${kMinGroundReportChars - currentLength} lagi)',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: isLengthValid
                                                  ? AppColors.success
                                                  : AppColors.warningDark,
                                              fontFeatures: const [FontFeature.tabularFigures()],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '$currentLength kar.',
                                  style: AppTypography.caption.copyWith(
                                    color: AppColors.ink,
                                    fontFeatures: const [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ],
                            ),
                            if (_commentError != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                _commentError!,
                                key: const Key('txt_ground_report_error'),
                                style: AppTypography.caption.copyWith(color: AppColors.danger),
                              ),
                            ],

                            const SizedBox(height: 12),

                            const Text(
                              'Pilih Tag Situasi (Opsional):',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: kCanonicalReviewConditionTags.map((tag) {
                                final isSelected = _selectedTags.contains(tag);
                                return Semantics(
                                  selected: isSelected,
                                  child: WisgoTap(
                                    minTouchTarget: 44,
                                    tooltip: 'Tag situasi $tag',
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: () => _toggleTag(tag),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? AppColors.forest
                                            : AppColors.bgCard,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: isSelected
                                              ? AppColors.forest
                                              : AppColors.warmBorder,
                                        ),
                                      ),
                                      child: Text(
                                        tag,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: isSelected
                                              ? AppColors.cream
                                              : AppColors.ink,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),

                            const SizedBox(height: 14),

                            WisgoButton(
                              key: const Key('btn_submit_ground_report'),
                              width: double.infinity,
                              size: WisgoButtonSize.medium,
                              label: _isSubmitting
                                  ? 'Mengirim Laporan…'
                                  : 'Kirim Laporan Lapangan',
                              isLoading: _isSubmitting,
                              icon: const Icon(Icons.send_rounded, size: 16),
                              onPressed: _isSubmitting ? null : _handleSubmitPressed,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Status Load / Retry API
                    if (_isLoadingRemote)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 10),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.forest,
                              ),
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Memuat laporan terbaru dari server…',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      )
                    else if (_loadError != null)
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppColors.warningBg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.cloud_off_rounded, size: 16, color: AppColors.warningDark),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Mode referensi lokal aktif ($_loadError)',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.warningDark,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: _loadRemoteReports,
                              child: const Text(
                                'Muat Ulang',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.forest,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                    // Feed Header
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _remoteReports.isNotEmpty
                              ? 'Laporan Live & Referensi Lokasi'
                              : 'Laporan Terkini di Lokasi',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                            color: AppColors.ink,
                          ),
                        ),
                        Text(
                          '${_reports.length} update',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.ink.withValues(alpha: 0.6),
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    ..._reports.map((report) {
                      final inFlight = _helpfulInFlight.contains(report.id);
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.bgCard,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: report.isImportant
                                ? AppColors.forest
                                : AppColors.warmBorder,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 14,
                                  backgroundColor:
                                      AppColors.forest.withValues(alpha: 0.15),
                                  child: Text(
                                    report.authorName.isNotEmpty
                                        ? report.authorName.substring(0, 1).toUpperCase()
                                        : 'W',
                                    style: const TextStyle(
                                      color: AppColors.forest,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        report.authorName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.ink,
                                        ),
                                      ),
                                      Text(
                                        '${report.authorBadge} • ${report.timeAgo}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: AppColors.ink.withValues(alpha: 0.55),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.warningBg,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.star_rounded,
                                        size: 12,
                                        color: AppColors.warningDark,
                                      ),
                                      const SizedBox(width: 2),
                                      Text(
                                        '${report.rating}/5',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.warningDark,
                                          fontFeatures: [FontFeature.tabularFigures()],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (report.isVerifiedTourist) ...[
                                  const SizedBox(width: 6),
                                  const Icon(
                                    Icons.verified_rounded,
                                    color: AppColors.success,
                                    size: 16,
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              report.freeformContent,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.ink,
                                height: 1.35,
                              ),
                            ),
                            if (report.tags.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 5,
                                runSpacing: 4,
                                children: report.tags.map((t) {
                                  return Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.cream,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: AppColors.warmBorder,
                                      ),
                                    ),
                                    child: Text(
                                      t,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ],
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: report.isFromServer
                                        ? (report.isVerifiedTourist
                                            ? AppColors.sage
                                            : AppColors.creamSubtle)
                                        : AppColors.creamSubtle,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    report.isFromServer
                                        ? (report.isVerifiedTourist
                                            ? 'Terverifikasi Check-In GPS'
                                            : 'Laporan Wisatawan Live')
                                        : 'Referensi Komunitas',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: (report.isFromServer && report.isVerifiedTourist)
                                          ? AppColors.forest
                                          : AppColors.muted,
                                    ),
                                  ),
                                ),
                                WisgoTap(
                                  key: Key('btn_ground_helpful_${report.id}'),
                                  minTouchTarget: 44,
                                  tooltip: 'Tandai laporan bermanfaat',
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: inFlight ? null : () => _handleHelpfulTap(report),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: report.isHelpfulByMe
                                          ? AppColors.forest
                                          : AppColors.cream,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: report.isHelpfulByMe
                                            ? AppColors.forest
                                            : AppColors.warmBorder,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.thumb_up_alt_rounded,
                                          size: 13,
                                          color: report.isHelpfulByMe
                                              ? AppColors.cream
                                              : AppColors.forest,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          'Bermanfaat (${report.helpfulCount})',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: report.isHelpfulByMe
                                                ? AppColors.cream
                                                : AppColors.ink,
                                            fontFeatures: const [FontFeature.tabularFigures()],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 10),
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
