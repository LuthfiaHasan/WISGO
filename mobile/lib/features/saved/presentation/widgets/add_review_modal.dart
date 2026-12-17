import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:rancakin_mobile/core/security/input_security.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/photo_upload_helper.dart';
import '../../../../core/widgets/auth_guard_dialog.dart';
import '../../../../core/widgets/wisgo_bottom_sheet_shell.dart';
import '../../../../core/widgets/wisgo_button.dart';
import '../../../../core/widgets/wisgo_tap.dart';
import '../../../fair_price/data/models/fair_price_tariff_model.dart';
import '../../../trip_planner/models/ground_condition_model.dart';
import 'review_photo_helper.dart';

/// Callback injeksi opsional untuk pengujian pengambilan foto tanpa hardware kamera
typedef ReviewPhotoPicker = Future<XFile?> Function(ImageSource source);

/// Modal Tulis Ulasan Destinasi & Bukti Foto Nyata (desain.md & web-design-guidelines)
class AddReviewModal extends StatefulWidget {
  final SavedDestinationModel destination;
  final ValueChanged<UserReview> onReviewSubmitted;
  final ReviewPhotoPicker? onPickPhoto;

  const AddReviewModal({
    super.key,
    required this.destination,
    required this.onReviewSubmitted,
    this.onPickPhoto,
  });

  @override
  State<AddReviewModal> createState() => _AddReviewModalState();
}

class _AddReviewModalState extends State<AddReviewModal> {
  final TextEditingController _commentController = TextEditingController();
  final FocusNode _commentFocusNode = FocusNode();
  final ImagePicker _imagePicker = ImagePicker();
  final List<String> _selectedTags = <String>[];

  int _rating = 5;
  bool _isSubmitting = false;
  bool _isPickingPhoto = false;
  String _photoDataUri = '';
  String _photoLabel = '';
  String? _photoError;
  String? _commentError;

  @override
  void dispose() {
    _commentController.dispose();
    _commentFocusNode.dispose();
    super.dispose();
  }

  String _ratingDescriptor(int stars) {
    switch (stars) {
      case 5:
        return AppLocale.tr('5 Bintang — Sangat Memuaskan', '5 Stars — Excellent');
      case 4:
        return AppLocale.tr('4 Bintang — Bagus & Tertib', '4 Stars — Great & Well-Kept');
      case 3:
        return AppLocale.tr('3 Bintang — Cukup Baik', '3 Stars — Good Enough');
      case 2:
        return AppLocale.tr('2 Bintang — Kurang Memuaskan', '2 Stars — Needs Improvement');
      default:
        return AppLocale.tr('1 Bintang — Perlu Perbaikan', '1 Star — Poor');
    }
  }

  String _resolveImageMime(XFile file) {
    final rawMime = (file.mimeType ?? '').toLowerCase().trim();
    if (rawMime == 'image/png' || rawMime == 'image/webp' || rawMime == 'image/jpeg') {
      return rawMime;
    }
    final name = (file.name.isNotEmpty ? file.name : file.path).toLowerCase();
    if (name.endsWith('.png')) return 'image/png';
    if (name.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  Future<void> _pickPhoto(ImageSource source) async {
    if (_isPickingPhoto || _isSubmitting) return;
    setState(() {
      _isPickingPhoto = true;
      _photoError = null;
    });

    try {
      final XFile? file = widget.onPickPhoto != null
          ? await widget.onPickPhoto!(source)
          : await _imagePicker.pickImage(
              source: source,
              maxWidth: kDefaultPhotoMaxEdgePx.toDouble(),
              maxHeight: kDefaultPhotoMaxEdgePx.toDouble(),
              imageQuality: kDefaultPhotoQuality,
            );
      if (!mounted) return;
      if (file == null) {
        setState(() => _isPickingPhoto = false);
        return;
      }

      final bytes = await file.readAsBytes();
      if (!mounted) return;
      final prepared = await preparePhotoForUpload(
        bytes,
        maxBytes: kMaxReviewPhotoBytes,
      );
      if (!mounted) return;
      if (!prepared.isSuccess) {
        setState(() {
          _isPickingPhoto = false;
          _photoError = prepared.errorMessage ?? kUnsupportedPhotoFormatMessage;
        });
        return;
      }

      final cleanBytes = prepared.bytes!;
      final mime = prepared.mime ?? _resolveImageMime(file);
      setState(() {
        _photoDataUri = 'data:$mime;base64,${base64Encode(cleanBytes)}';
        _photoLabel = file.name.isNotEmpty ? file.name : 'foto_ulasan.jpg';
        _photoError = null;
        _isPickingPhoto = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isPickingPhoto = false;
        _photoError = AppLocale.tr(
          'Gagal membaca foto dari perangkat. Coba ulangi lagi.',
          'Failed to read photo from device. Please try again.',
        );
      });
    }
  }

  void _removePhoto() {
    setState(() {
      _photoDataUri = '';
      _photoLabel = '';
      _photoError = null;
    });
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

  void _submitReview() {
    if (_isSubmitting) return;
    final comment = InputSecurity.sanitizeMultilineText(
      _commentController.text,
      maxLength: 1500,
    );
    if (comment.length < kMinGroundReportChars) {
      final missing = kMinGroundReportChars - comment.length;
      setState(() {
        _commentError = AppLocale.tr(
          'Ulasan minimal $kMinGroundReportChars karakter (kurang $missing karakter lagi).',
          'Review must be at least $kMinGroundReportChars characters ($missing more needed).',
        );
      });
      _commentFocusNode.requestFocus();
      return;
    }

    setState(() => _commentError = null);

    AuthGuard.check(
      context,
      featureName: AppLocale.tr('Kirim Ulasan Destinasi', 'Submit Destination Review'),
      requireCompleteProfile: true,
      onAuthenticated: _submitReviewToApi,
    );
  }

  Future<void> _submitReviewToApi() async {
    final comment = InputSecurity.sanitizeMultilineText(
      _commentController.text,
      maxLength: 1500,
    );
    if (comment.length < kMinGroundReportChars || _isSubmitting) return;

    setState(() => _isSubmitting = true);

    final resp = await ApiService.createDestinationReview(
      destinationId: widget.destination.id,
      rating: _rating,
      reviewComment: comment,
      photoUrl: _photoDataUri.isNotEmpty ? _photoDataUri : null,
      tags: List<String>.from(_selectedTags),
    );
    if (!mounted) return;

    setState(() => _isSubmitting = false);

    if (resp.isSuccess && resp.data is Map) {
      final rawReview = resp.data['review'];
      if (rawReview is Map) {
        final created = UserReview.fromBackendJson(Map<String, dynamic>.from(rawReview));
        Navigator.pop(context);
        widget.onReviewSubmitted(created);
        return;
      }
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.terracotta,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.sm)),
        content: Text(
          resp.message.isNotEmpty
              ? resp.message
              : AppLocale.tr(
                  'Gagal mengirim ulasan ke server. Silakan coba lagi.',
                  'Failed to submit review to server. Please try again.',
                ),
        ),
      ),
    );
  }

  Widget _buildEyebrow(String text) {
    return Semantics(
      header: true,
      child: Text(
        text,
        style: AppTypography.caption.copyWith(
          letterSpacing: 0.7,
          color: AppColors.muted,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final commentLength = _commentController.text.trim().length;
    final isLengthValid = commentLength >= kMinGroundReportChars;

    return WisgoBottomSheetShell(
      title: AppLocale.tr('Ulasan Nyata & Bukti Foto', 'Real Review & Photo Proof'),
      subtitle: '${widget.destination.title} • ${widget.destination.subRegion}',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 1. Info Hybrid GPS
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: AppColors.sage,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      border: Border.all(color: AppColors.sageBorder),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: const BoxDecoration(
                            color: AppColors.forest,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: const Icon(Icons.gps_fixed_rounded, color: AppColors.cream, size: 18),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppLocale.tr(
                                  'Verifikasi Hybrid GPS Otomatis',
                                  'Automatic Hybrid GPS Verification',
                                ),
                                style: AppTypography.bodySmall.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.forest,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                AppLocale.tr(
                                  'Badge Terverifikasi GPS aktif otomatis jika Anda sudah Check-In Paspor Minang di destinasi ini.',
                                  'The GPS Verified badge activates automatically if you have checked in with Minang Passport at this destination.',
                                ),
                                style: AppTypography.caption.copyWith(
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // 2. Penilaian Rating (1-5 bilangan bulat, zero emoji, touch target >= 44x44)
                  _buildEyebrow(AppLocale.tr('PENILAIAN RATING', 'RATING')),
                  const SizedBox(height: AppSpacing.sm),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: AppColors.bgCard,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      border: Border.all(color: AppColors.warmBorder),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(5, (index) {
                            final starIndex = index + 1;
                            final active = starIndex <= _rating;
                            return WisgoTap(
                              tooltip: 'Beri rating $starIndex dari 5',
                              minTouchTarget: 44,
                              borderRadius: BorderRadius.circular(AppRadius.pill),
                              onTap: () => setState(() => _rating = starIndex),
                              child: Icon(
                                active ? Icons.star_rounded : Icons.star_outline_rounded,
                                size: 32,
                                color: active ? AppColors.warning : AppColors.warmBorder,
                              ),
                            );
                          }),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.star_rounded, size: 16, color: AppColors.warning),
                            const SizedBox(width: AppSpacing.xs),
                            Text(
                              _ratingDescriptor(_rating),
                              style: AppTypography.bodySmall.copyWith(
                                fontWeight: FontWeight.w800,
                                color: AppColors.forest,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // 3. Bukti Foto Nyata Opsional (Placeholder visual + Kamera / Galeri seragam)
                  _buildEyebrow(AppLocale.tr('BUKTI FOTO (OPSIONAL)', 'PHOTO PROOF (OPTIONAL)')),
                  const SizedBox(height: AppSpacing.sm),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: AppColors.bgCard,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: AppColors.warmBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_photoDataUri.isNotEmpty) ...[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            child: Stack(
                              alignment: Alignment.topRight,
                              children: [
                                ReviewPhotoImage(
                                  photoUrl: _photoDataUri,
                                  width: double.infinity,
                                  height: 150,
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(AppSpacing.xs),
                                  child: WisgoTap(
                                    key: const Key('btn_review_remove_photo'),
                                    tooltip: 'Hapus foto lampiran',
                                    minTouchTarget: 44,
                                    borderRadius: BorderRadius.circular(AppRadius.pill),
                                    onTap: _removePhoto,
                                    child: Container(
                                      padding: const EdgeInsets.all(6),
                                      decoration: BoxDecoration(
                                        color: AppColors.ink.withValues(alpha: 0.72),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.close_rounded,
                                        size: 18,
                                        color: AppColors.cream,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Row(
                            children: [
                              const Icon(Icons.check_circle_rounded, size: 15, color: AppColors.success),
                              const SizedBox(width: AppSpacing.xs),
                              Expanded(
                                child: Text(
                                  _photoLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.caption.copyWith(color: AppColors.forest),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                        ] else ...[
                          WisgoTap(
                            key: const Key('box_review_photo_placeholder'),
                            tooltip: 'Pilih foto dari galeri',
                            minTouchTarget: 44,
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            onTap: _isPickingPhoto ? null : () => _pickPhoto(ImageSource.gallery),
                            child: Container(
                              width: double.infinity,
                              height: 120,
                              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                              decoration: BoxDecoration(
                                color: AppColors.creamSubtle,
                                borderRadius: BorderRadius.circular(AppRadius.sm),
                                border: Border.all(color: AppColors.warmBorder),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    Icons.add_a_photo_outlined,
                                    size: 28,
                                    color: AppColors.forest,
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    AppLocale.tr(
                                      'Belum ada foto terlampir (Opsional)',
                                      'No photo attached yet (Optional)',
                                    ),
                                    style: AppTypography.bodySmall.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    AppLocale.tr(
                                      'Ketuk kotak ini atau tombol di bawah (maks. 5 MB)',
                                      'Tap here or use the buttons below (max 5 MB)',
                                    ),
                                    textAlign: TextAlign.center,
                                    style: AppTypography.caption.copyWith(
                                      fontWeight: FontWeight.w500,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                        ],
                        Row(
                          children: [
                            Expanded(
                              child: WisgoButton(
                                key: const Key('btn_review_pick_camera'),
                                label: AppLocale.tr('Kamera', 'Camera'),
                                size: WisgoButtonSize.medium,
                                variant: WisgoButtonVariant.outline,
                                isLoading: _isPickingPhoto,
                                icon: const Icon(Icons.photo_camera_rounded, size: 16),
                                onPressed: _isPickingPhoto ? null : () => _pickPhoto(ImageSource.camera),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: WisgoButton(
                                key: const Key('btn_review_pick_gallery'),
                                label: AppLocale.tr('Galeri', 'Gallery'),
                                size: WisgoButtonSize.medium,
                                variant: WisgoButtonVariant.outline,
                                isLoading: _isPickingPhoto,
                                icon: const Icon(Icons.photo_library_rounded, size: 16),
                                onPressed: _isPickingPhoto ? null : () => _pickPhoto(ImageSource.gallery),
                              ),
                            ),
                          ],
                        ),
                        if (_photoError != null) ...[
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            _photoError!,
                            key: const Key('txt_review_photo_error'),
                            style: AppTypography.caption.copyWith(color: AppColors.danger),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // 4. Ulasan Lokasi (border bersih tanpa labelText menabrak hint)
                  _buildEyebrow(AppLocale.tr('ULASAN LOKASI', 'LOCATION REVIEW')),
                  const SizedBox(height: AppSpacing.sm),
                  Semantics(
                    label: 'Pengalaman dan kondisi nyata di lokasi',
                    textField: true,
                    child: TextField(
                      key: const Key('field_add_review_comment'),
                      controller: _commentController,
                      focusNode: _commentFocusNode,
                      maxLines: 3,
                      onChanged: (val) {
                        setState(() {
                          if (_commentError != null && val.trim().length >= kMinGroundReportChars) {
                            _commentError = null;
                          }
                        });
                      },
                      style: AppTypography.body,
                      decoration: InputDecoration(
                        hintText: AppLocale.tr(
                          'Ceritakan kebersihan fasilitas, tiket Perda, dan suasana lokasi…',
                          'Share facility cleanliness, official ticket rates, and the atmosphere…',
                        ),
                        hintStyle: AppTypography.bodySmall.copyWith(color: AppColors.muted),
                        filled: true,
                        fillColor: AppColors.bgCard,
                        contentPadding: const EdgeInsets.all(AppSpacing.md),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          borderSide: const BorderSide(color: AppColors.warmBorder),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          borderSide: BorderSide(
                            color: _commentError != null ? AppColors.danger : AppColors.warmBorder,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          borderSide: BorderSide(
                            color: _commentError != null ? AppColors.danger : AppColors.forest,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 3),
                          decoration: BoxDecoration(
                            color: isLengthValid ? AppColors.successBorder : AppColors.warningBg,
                            borderRadius: BorderRadius.circular(AppRadius.xs),
                          ),
                          child: Text(
                            isLengthValid
                                ? AppLocale.tr(
                                    'Memenuhi syarat ($commentLength/$kMinGroundReportChars)',
                                    'Requirement met ($commentLength/$kMinGroundReportChars)',
                                  )
                                : AppLocale.tr(
                                    'Minimal $kMinGroundReportChars karakter (kurang ${kMinGroundReportChars - commentLength} lagi)',
                                    'Minimum $kMinGroundReportChars chars (${kMinGroundReportChars - commentLength} more)',
                                  ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.caption.copyWith(
                              color: isLengthValid ? AppColors.success : AppColors.warningDark,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        AppLocale.tr('$commentLength kar.', '$commentLength chars'),
                        style: AppTypography.caption.copyWith(
                          color: AppColors.ink,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  if (_commentError != null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      _commentError!,
                      key: const Key('txt_review_comment_error'),
                      style: AppTypography.caption.copyWith(color: AppColors.danger),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),

                  // 5. Tag Kondisi Tunggal Kanonik (proporsional, rapi, tanpa celah berlebih)
                  _buildEyebrow(AppLocale.tr('TAG KONDISI (OPSIONAL)', 'CONDITION TAGS (OPTIONAL)')),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: kCanonicalReviewConditionTags.map((tag) {
                      final selected = _selectedTags.contains(tag);
                      return Semantics(
                        button: true,
                        selected: selected,
                        label: 'Tag kondisi $tag',
                        child: Material(
                          color: selected ? AppColors.forest : AppColors.bgCard,
                          borderRadius: BorderRadius.circular(AppRadius.xs),
                          child: InkWell(
                            onTap: () => _toggleTag(tag),
                            mouseCursor: SystemMouseCursors.click,
                            borderRadius: BorderRadius.circular(AppRadius.xs),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(AppRadius.xs),
                                border: Border.all(
                                  color: selected ? AppColors.forest : AppColors.warmBorder,
                                ),
                              ),
                              child: Text(
                                tag,
                                style: AppTypography.caption.copyWith(
                                  color: selected ? AppColors.cream : AppColors.ink,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),

          // 6. Sticky Footer CTA (selalu terlihat rapi, tidak terpotong)
          const Divider(height: 1, color: AppColors.warmBorder),
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.md),
            child: WisgoButton(
              key: const Key('btn_submit_add_review'),
              width: double.infinity,
              label: _isSubmitting
                  ? AppLocale.tr('Mengirim Ulasan…', 'Submitting Review…')
                  : AppLocale.tr('Kirim Ulasan ke WISGO', 'Submit Review to WISGO'),
              isLoading: _isSubmitting,
              icon: const Icon(Icons.send_rounded, size: 16),
              onPressed: _isSubmitting ? null : _submitReview,
            ),
          ),
        ],
      ),
    );
  }
}
