import 'package:flutter/material.dart';
import 'package:rancakin_mobile/core/localization/app_locale.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../fair_price/data/models/fair_price_tariff_model.dart';
import '../../../saved/presentation/widgets/review_photo_helper.dart';

/// Tab 2 pada Halaman Detail Destinasi: Ringkasan Rating, Tombol Tambah Ulasan,
/// dan Daftar Kartu Ulasan Wisatawan Terverifikasi GPS.
class DestinationReviewsTab extends StatelessWidget {
  final List<UserReview> reviews;
  final double effectiveAvgRating;
  final int effectiveTotalReviews;
  final int summaryVerifiedCount;
  final bool isLoadingReviews;
  final bool canWriteReview;
  final VoidCallback onAddReview;
  final ValueChanged<UserReview> onToggleHelpful;
  final ValueChanged<UserReview> onShareReview;
  final ValueChanged<UserReview>? onOpenComments;

  const DestinationReviewsTab({
    super.key,
    required this.reviews,
    required this.effectiveAvgRating,
    required this.effectiveTotalReviews,
    required this.summaryVerifiedCount,
    required this.isLoadingReviews,
    required this.canWriteReview,
    required this.onAddReview,
    required this.onToggleHelpful,
    required this.onShareReview,
    this.onOpenComments,
  });

  void _showFullPhotoPreview(BuildContext context, String photoPath) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: ReviewPhotoImage(
                photoUrl: photoPath,
                fit: BoxFit.contain,
                errorBuilder: (_) => Container(
                  height: 240,
                  color: AppColors.creamSubtle,
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.broken_image_rounded,
                    size: 48,
                    color: AppColors.muted,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 10,
              right: 10,
              child: GestureDetector(
                key: const Key('btn_close_review_photo_preview'),
                onTap: () => Navigator.pop(ctx),
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('tab-ulasan'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Rating Summary Card + Tombol Tulis Ulasan
        Container(
          key: const Key('card_review_summary'),
          width: double.infinity,
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: AppColors.bgCard,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.warmBorder),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color:
                          (effectiveAvgRating > 0 && effectiveTotalReviews > 0)
                              ? AppColors.warningBg
                              : AppColors.creamSubtle,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      children: [
                        if (effectiveAvgRating > 0 &&
                            effectiveTotalReviews > 0) ...[
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.star_rounded,
                                size: 18,
                                color: Colors.amber,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                effectiveAvgRating.toStringAsFixed(1),
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.ink,
                                ),
                              ),
                            ],
                          ),
                          Text(
                            AppLocale.tr(
                              '$effectiveTotalReviews Ulasan',
                              '$effectiveTotalReviews Reviews',
                            ),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.muted,
                            ),
                          ),
                        ] else ...[
                          const Text(
                            '-',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppColors.muted,
                            ),
                          ),
                          Text(
                            AppLocale.tr('Belum ada ulasan', 'No reviews yet'),
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                AppLocale.tr(
                                  'Ulasan Terverifikasi GPS',
                                  'GPS Verified Reviews',
                                ),
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                            if (isLoadingReviews)
                              const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          summaryVerifiedCount > 0
                              ? AppLocale.tr(
                                  '$summaryVerifiedCount ulasan terverifikasi check-in GPS di lokasi wisata.',
                                  '$summaryVerifiedCount GPS check-in verified reviews at this destination.',
                                )
                              : AppLocale.tr(
                                  'Ditulis oleh pengunjung yang benar-benar check-in di lokasi wisata.',
                                  'Written by visitors who actually checked in on site.',
                                ),
                          style: const TextStyle(
                            fontSize: 12,
                            height: 1.4,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (canWriteReview)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    key: const Key('btn_open_add_review'),
                    onPressed: onAddReview,
                    icon: const Icon(Icons.add_a_photo_rounded, size: 16),
                    label: Text(
                      AppLocale.tr('Tambah Ulasan', 'Add Review'),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.forest,
                      foregroundColor: AppColors.cream,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                )
              else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.creamSubtle,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.warmBorder),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.lock_outline_rounded,
                        size: 18,
                        color: AppColors.muted,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          AppLocale.tr(
                            'Ulasan Terkunci — Selesaikan kunjungan (Check-In GPS) atau selesaikan Open Trip di destinasi ini terlebih dahulu untuk membuka akses tambah ulasan.',
                            'Reviews Locked — Complete a GPS Check-In visit or an Open Trip at this destination first to unlock adding a review.',
                          ),
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.muted,
                            height: 1.35,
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

        if (reviews.isEmpty && !isLoadingReviews)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
            decoration: BoxDecoration(
              color: AppColors.bgCard,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.warmBorder),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.rate_review_outlined,
                  size: 32,
                  color: AppColors.muted,
                ),
                const SizedBox(height: 8),
                Text(
                  AppLocale.tr(
                    'Belum ada ulasan pengunjung',
                    'No visitor reviews yet',
                  ),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  AppLocale.tr(
                    'Jadilah pengunjung pertama yang membagikan pengalaman setelah Check-In GPS di lokasi ini.',
                    'Be the first visitor to share your experience after a GPS Check-In here.',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.45,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          )
        else
          ...reviews.map(
            (rev) => DestinationReviewCard(
              review: rev,
              onToggleHelpful: () => onToggleHelpful(rev),
              onShare: () => onShareReview(rev),
              onOpenComments: onOpenComments != null
                  ? () => onOpenComments!(rev)
                  : null,
              onPhotoTap: (url) => _showFullPhotoPreview(context, url),
            ),
          ),
      ],
    );
  }
}

class DestinationReviewCard extends StatelessWidget {
  final UserReview review;
  final VoidCallback onToggleHelpful;
  final VoidCallback onShare;
  final VoidCallback? onOpenComments;
  final ValueChanged<String> onPhotoTap;

  const DestinationReviewCard({
    super.key,
    required this.review,
    required this.onToggleHelpful,
    required this.onShare,
    this.onOpenComments,
    required this.onPhotoTap,
  });

  @override
  Widget build(BuildContext context) {
    final starCount = review.rating.round().clamp(1, 5);
    final photos = review.displayPhotos;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.warmBorder),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Header: Avatar + Nama & Verified + Star Rating
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _ReviewAuthorAvatar(
                author: review.author,
                avatarUrl: review.avatarUrl,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      review.author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          review.isGpsVerified
                              ? Icons.verified_rounded
                              : Icons.check_circle_rounded,
                          size: 13,
                          color: const Color(0xFF2E7D32),
                        ),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            review.isGpsVerified
                                ? AppLocale.tr(
                                    'Terverifikasi Check-In GPS',
                                    'GPS Check-In Verified',
                                  )
                                : review.authorBadge,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF2E7D32),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ...List.generate(
                    5,
                    (i) => Icon(
                      i < starCount
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      size: 16,
                      color: i < starCount
                          ? const Color(0xFFF59E0B)
                          : AppColors.warmBorder,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    review.rating.toStringAsFixed(1),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 2. Judul Ulasan
          Text(
            review.displayTitle,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 4),

          // 3. Deskripsi Ulasan
          Text(
            '"${review.comment}"',
            style: const TextStyle(
              fontSize: 12.5,
              height: 1.45,
              color: Color(0xFF374151),
            ),
          ),

          if (review.realLocation != null &&
              review.realLocation!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(
                  Icons.location_on_rounded,
                  size: 11.5,
                  color: AppColors.forest,
                ),
                const SizedBox(width: 3),
                Expanded(
                  child: Text(
                    review.realLocation!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.forest,
                    ),
                  ),
                ),
              ],
            ),
          ],

          // 4. Unggahan Foto Pengunjung
          if (photos.isNotEmpty) ...[
            const SizedBox(height: 11),
            SizedBox(
              height: 94,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: photos.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, pIdx) {
                  final photoUrl = photos[pIdx];
                  return GestureDetector(
                    onTap: () => onPhotoTap(photoUrl),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: 90,
                        height: 94,
                        decoration: BoxDecoration(
                          color: AppColors.creamSubtle,
                          border: Border.all(color: const Color(0xFFE5E7EB)),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ReviewPhotoImage(
                          photoUrl: photoUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_) => const Center(
                            child: Icon(
                              Icons.broken_image_rounded,
                              color: AppColors.muted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],

          const SizedBox(height: 13),
          Divider(height: 1, color: AppColors.warmBorder.withValues(alpha: 0.6)),
          const SizedBox(height: 9),

          // 5. Footer Aksi Nyata: Bermanfaat • Balasan • Bagikan
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: onToggleHelpful,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          review.isHelpfulByMe
                              ? Icons.thumb_up_rounded
                              : Icons.thumb_up_alt_outlined,
                          size: 14,
                          color: review.isHelpfulByMe
                              ? AppColors.forest
                              : AppColors.muted,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            AppLocale.tr(
                              'Bermanfaat (${review.helpfulCount})',
                              'Helpful (${review.helpfulCount})',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: review.isHelpfulByMe
                                  ? AppColors.forest
                                  : const Color(0xFF4B5563),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (onOpenComments != null) ...[
                Container(width: 1, height: 14, color: AppColors.warmBorder),
                Expanded(
                  child: InkWell(
                    key: Key('btn_review_comments_${review.id}'),
                    onTap: onOpenComments,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 14,
                            color: review.commentCount > 0
                                ? AppColors.forest
                                : AppColors.muted,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              AppLocale.tr(
                                'Balasan (${review.commentCount})',
                                'Replies (${review.commentCount})',
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: review.commentCount > 0
                                    ? AppColors.forest
                                    : const Color(0xFF4B5563),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              Container(width: 1, height: 14, color: AppColors.warmBorder),
              Expanded(
                child: InkWell(
                  onTap: onShare,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.share_outlined,
                          size: 14,
                          color: AppColors.muted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          AppLocale.tr('Bagikan', 'Share'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF4B5563),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Avatar penulis ulasan yang aman saat offline atau URL rusak (fallback ke inisial).
class _ReviewAuthorAvatar extends StatelessWidget {
  final String author;
  final String? avatarUrl;

  const _ReviewAuthorAvatar({
    required this.author,
    required this.avatarUrl,
  });

  Widget _buildInitial() {
    final trimmed = author.trim();
    final initial = trimmed.isNotEmpty ? trimmed.substring(0, 1).toUpperCase() : 'U';
    return Container(
      width: 40,
      height: 40,
      color: AppColors.forest,
      alignment: Alignment.center,
      child: Text(
        initial,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w800,
          color: AppColors.cream,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final url = avatarUrl?.trim() ?? '';
    return ClipOval(
      child: SizedBox(
        width: 40,
        height: 40,
        child: url.isEmpty
            ? _buildInitial()
            : url.startsWith('assets/')
                ? Image.asset(
                    url,
                    width: 40,
                    height: 40,
                    fit: BoxFit.cover,
                    cacheWidth: 120,
                    errorBuilder: (_, __, ___) => _buildInitial(),
                  )
                : Image.network(
                    url,
                    width: 40,
                    height: 40,
                    fit: BoxFit.cover,
                    cacheWidth: 120,
                    errorBuilder: (_, __, ___) => _buildInitial(),
                  ),
      ),
    );
  }
}
