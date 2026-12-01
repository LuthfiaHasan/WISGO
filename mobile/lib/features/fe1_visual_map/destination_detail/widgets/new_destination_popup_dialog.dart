import 'dart:ui';
import 'package:flutter/material.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/services/new_destination_alert_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/wisgo_destination_image.dart';

/// Pop-up pengumuman otomatis saat ada lokasi wisata baru yang disetujui Admin
/// dan cocok dengan radius GPS ≤ 100 km atau wilayah Provinsi pengguna.
///
/// Desain sederhana & lega: foto besar di bagian atas tanpa tertutup banyak elemen,
/// diikuti info inti 1 baris dan aksi cepat (Lihat Lokasi, Simpan, Share Foto).
Future<void> showNewDestinationPopupDialog(
  BuildContext context, {
  required ApprovedDestinationAnnouncement announcement,
  required VoidCallback onExplorePressed,
  VoidCallback? onSharePosterPressed,
  bool initialIsSaved = false,
  Future<bool> Function()? onToggleBookmark,
}) {
  final distKm =
      NewDestinationAlertService.instance.distanceFromCurrentUserKm(announcement);
  final locationSummary = distKm != null && distKm <= 100
      ? '${announcement.regency} • ${distKm.toStringAsFixed(0)} km • ${announcement.ticketLabel}'
      : '${announcement.regency}, ${announcement.provinceName} • ${announcement.ticketLabel}';

  bool isSaved = initialIsSaved;

  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 26,
              vertical: 28,
            ),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 340),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: AppColors.warmBorder, width: 1.0),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.ink.withValues(alpha: 0.22),
                    blurRadius: 26,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Foto besar & lega (210px) — hanya badge BARU & tombol tutup di sudut atas
                  SizedBox(
                    height: 210,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        WisgoDestinationImage(
                          source: announcement.imageUrl,
                          destinationId: announcement.destinationId,
                          destinationTitle: announcement.name,
                          fit: BoxFit.cover,
                        ),
                        // Gradasi tipis di bagian atas saja agar badge & tombol × tetap kontras
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.34),
                                Colors.transparent,
                                Colors.transparent,
                              ],
                              stops: const [0.0, 0.38, 1.0],
                            ),
                          ),
                        ),
                        Positioned(
                          top: 12,
                          left: 12,
                          right: 12,
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: BackdropFilter(
                                  filter: ImageFilter.blur(
                                    sigmaX: 12,
                                    sigmaY: 12,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.terracotta
                                          .withValues(alpha: 0.56),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: Colors.white
                                            .withValues(alpha: 0.35),
                                        width: 0.9,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.auto_awesome_rounded,
                                          color: Colors.white,
                                          size: 12,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          AppLocale.tr(
                                            'LOKASI BARU DISETUJUI',
                                            'NEW APPROVED SPOT',
                                          ),
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: 0.4,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const Spacer(),
                              ClipOval(
                                child: BackdropFilter(
                                  filter: ImageFilter.blur(
                                    sigmaX: 10,
                                    sigmaY: 10,
                                  ),
                                  child: Material(
                                    color: Colors.black.withValues(alpha: 0.30),
                                    shape: CircleBorder(
                                      side: BorderSide(
                                        color: Colors.white
                                            .withValues(alpha: 0.32),
                                        width: 0.9,
                                      ),
                                    ),
                                    child: InkWell(
                                      customBorder: const CircleBorder(),
                                      onTap: () => Navigator.pop(ctx),
                                      child: const Padding(
                                        padding: EdgeInsets.all(6.5),
                                        child: Icon(
                                          Icons.close_rounded,
                                          color: Colors.white,
                                          size: 17,
                                        ),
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

                  // Konten bawah sederhana, rapi, & tidak ramai
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Judul + Rating sejajar 1 baris
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Text(
                                announcement.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.ink,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(
                              Icons.star_rounded,
                              color: Color(0xFFD97706),
                              size: 16,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              announcement.rating.toStringAsFixed(1),
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),

                        // 1 baris ringkas: Wilayah • Jarak • Harga Tiket
                        Row(
                          children: [
                            const Icon(
                              Icons.location_on_outlined,
                              size: 13.5,
                              color: AppColors.forest,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                locationSummary,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.forest,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),

                        // Deskripsi singkat max 2 baris
                        Text(
                          announcement.highlightNote,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                            height: 1.42,
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Tombol Utama: Lihat Lokasi Wisata Baru
                        SizedBox(
                          width: double.infinity,
                          height: 42,
                          child: ElevatedButton.icon(
                            onPressed: () {
                              Navigator.pop(ctx);
                              onExplorePressed();
                            },
                            icon: const Icon(Icons.explore_rounded, size: 17),
                            label: Text(
                              AppLocale.tr(
                                'Lihat Lokasi Wisata Baru',
                                'Explore New Destination',
                              ),
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.forest,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(13),
                              ),
                            ),
                          ),
                        ),

                        // Baris sekunder sederhana: Simpan + Share Foto (tanpa tombol dobel)
                        if (onToggleBookmark != null ||
                            onSharePosterPressed != null) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              if (onToggleBookmark != null)
                                Expanded(
                                  child: SizedBox(
                                    height: 38,
                                    child: OutlinedButton.icon(
                                      onPressed: () async {
                                        final next = await onToggleBookmark();
                                        if (dialogCtx.mounted) {
                                          setDialogState(() => isSaved = next);
                                        }
                                      },
                                      icon: Icon(
                                        isSaved
                                            ? Icons.bookmark_rounded
                                            : Icons.bookmark_border_rounded,
                                        size: 16,
                                      ),
                                      label: Text(
                                        isSaved
                                            ? AppLocale.tr('Tersimpan', 'Saved')
                                            : AppLocale.tr('Simpan', 'Save'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: isSaved
                                            ? Colors.white
                                            : AppColors.forest,
                                        backgroundColor: isSaved
                                            ? AppColors.forest
                                            : Colors.white,
                                        side: const BorderSide(
                                          color: AppColors.sageBorder,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              if (onToggleBookmark != null &&
                                  onSharePosterPressed != null)
                                const SizedBox(width: 8),
                              if (onSharePosterPressed != null)
                                Expanded(
                                  child: SizedBox(
                                    height: 38,
                                    child: OutlinedButton.icon(
                                      onPressed: () {
                                        Navigator.pop(ctx);
                                        onSharePosterPressed();
                                      },
                                      icon: const Icon(
                                        Icons.photo_library_outlined,
                                        size: 16,
                                      ),
                                      label: Text(
                                        AppLocale.tr('Share Foto', 'Share'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: AppColors.forest,
                                        backgroundColor: Colors.white,
                                        side: const BorderSide(
                                          color: AppColors.sageBorder,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(12),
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
          );
        },
      );
    },
  );
}
