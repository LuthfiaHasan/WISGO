import 'package:flutter/material.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/services/new_destination_alert_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/wisgo_destination_image.dart';

/// Pop-up pengumuman otomatis saat ada lokasi wisata baru yang disetujui Admin
/// dan cocok dengan radius GPS ≤ 100 km atau wilayah Provinsi pengguna.
///
/// Mengikuti gaya **Poster Foto Full-Bleed** WISGO (tanpa QR/barcode):
/// - Proporsi kartu *soft-portrait* (`~4:5`) agar tetap bagus & proporsional baik
///   untuk foto **portrait** maupun foto **landscape** (`BoxFit.cover` fokus tengah).
/// - Badge `LOKASI BARU DISETUJUI` oranye kaca buram (*frosted glass blur*).
/// - Footer hijau hutan khas WISGO berisi tombol Lihat Lokasi, Simpan, & Share Foto.
Future<void> showNewDestinationPopupDialog(
  BuildContext context, {
  required ApprovedDestinationAnnouncement announcement,
  required VoidCallback onExplorePressed,
  VoidCallback? onSharePosterPressed,
  bool initialIsSaved = false,
  Future<bool> Function()? onToggleBookmark,
  double? userDistanceKm,
  double maxRadiusKm = 100.0,
}) {
  final distKm = userDistanceKm ??
      NewDestinationAlertService.instance.distanceFromCurrentUserKm(announcement);
  final regionText = distKm != null && distKm > 0 && distKm <= maxRadiusKm
      ? '${announcement.regency}, ${announcement.provinceName} • ${distKm.toStringAsFixed(0)} km'
      : '${announcement.regency}, ${announcement.provinceName}';

  bool isSaved = initialIsSaved;

  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) {
      final screenH = MediaQuery.of(ctx).size.height;
      // Tinggi foto adaptif (soft-portrait ~4:5): proporsional untuk foto portrait MAUPUN landscape
      final double heroHeight = (screenH * 0.42).clamp(290.0, 360.0);

      return StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 24,
              vertical: 24,
            ),
            child: SingleChildScrollView(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 332),
                decoration: BoxDecoration(
                  color: const Color(0xFF0E291C),
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.16),
                    width: 1.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.36),
                      blurRadius: 28,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. AREA FOTO FULL-BLEED ALA POSTER SHARE (TANPA QR/BARCODE)
                    SizedBox(
                      height: heroHeight,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          WisgoDestinationImage(
                            source: announcement.imageUrl,
                            destinationId: announcement.destinationId,
                            destinationTitle: announcement.name,
                            fit: BoxFit.cover,
                          ),
                          // Gradasi lembut atas & gelap editorial di bawah agar teks sangat tajam
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.black.withValues(alpha: 0.36),
                                  Colors.transparent,
                                  const Color(0xFF0B140E)
                                      .withValues(alpha: 0.42),
                                  const Color(0xFF0A130D)
                                      .withValues(alpha: 0.90),
                                  const Color(0xFF0A130D),
                                ],
                                stops: const [0.0, 0.28, 0.56, 0.82, 1.0],
                              ),
                            ),
                          ),

                          // Baris Atas: Badge Oranye Kaca Blur + Tombol Tutup Kaca Blur
                          Positioned(
                            top: 14,
                            left: 14,
                            right: 14,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(999),
                                    child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.terracotta
                                              .withValues(alpha: 0.56),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          border: Border.all(
                                            color: Colors.white
                                                .withValues(alpha: 0.36),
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
                                            Flexible(
                                              child: Text(
                                                AppLocale.tr(
                                                  'LOKASI BARU DI SEKITAR ANDA',
                                                  'NEW SPOT NEAR YOU',
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  letterSpacing: 0.3,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ClipOval(
                                  child: Material(
                                      color:
                                          Colors.black.withValues(alpha: 0.30),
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
                              ],
                            ),
                          ),

                          // Blok Informasi Editorial di Bawah Foto (Persis Gaya Poster Share)
                          Positioned(
                            left: 16,
                            right: 16,
                            bottom: 14,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // Pill Kategori kaca transparan
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 3.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color:
                                          Colors.white.withValues(alpha: 0.32),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Text(
                                    announcement.category,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),

                                // Nama Lokasi besar & tajam
                                Text(
                                  announcement.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                    height: 1.12,
                                    letterSpacing: -0.4,
                                  ),
                                ),
                                const SizedBox(height: 6),

                                // Lokasi & Jarak
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.location_on_rounded,
                                      color: AppColors.goldSoft,
                                      size: 13.5,
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        regionText,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: Colors.white
                                              .withValues(alpha: 0.92),
                                          fontSize: 11.8,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 5),

                                // Rating nyata (tanpa tarif karangan)
                                Row(
                                  children: [
                                    Icon(
                                      announcement.rating > 0
                                          ? Icons.star_rounded
                                          : Icons.verified_rounded,
                                      color: announcement.rating > 0
                                          ? const Color(0xFFFBBF24)
                                          : AppColors.goldSoft,
                                      size: 14,
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        announcement.rating > 0
                                            ? announcement.rating.toStringAsFixed(1)
                                            : AppLocale.tr(
                                                'Destinasi Baru Terverifikasi',
                                                'Newly Verified Destination',
                                              ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11.8,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 7),

                                // Deskripsi singkat max 2 baris
                                Text(
                                  announcement.highlightNote,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.80),
                                    fontSize: 11.5,
                                    height: 1.38,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // 2. FOOTER HIJAU HUTAN KHAS POSTER WISGO (TANPA QR/BARCODE — BERISI AKSI CEPAT)
                    Container(
                      color: const Color(0xFF103424),
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Tombol Utama Kontras (Krem hangat + teks hijau hutan)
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
                                backgroundColor: AppColors.cream,
                                foregroundColor: AppColors.forest,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(13),
                                ),
                              ),
                            ),
                          ),

                          // Baris Sekunder: Simpan + Share Foto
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
                                            setDialogState(
                                              () => isSaved = next,
                                            );
                                          }
                                        },
                                        icon: Icon(
                                          isSaved
                                              ? Icons.bookmark_rounded
                                              : Icons.bookmark_border_rounded,
                                          size: 16,
                                          color: isSaved
                                              ? AppColors.goldSoft
                                              : Colors.white,
                                        ),
                                        label: Text(
                                          isSaved
                                              ? AppLocale.tr(
                                                  'Tersimpan',
                                                  'Saved',
                                                )
                                              : AppLocale.tr('Simpan', 'Save'),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: isSaved
                                                ? AppColors.goldSoft
                                                : Colors.white,
                                          ),
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          backgroundColor: isSaved
                                              ? Colors.white
                                                  .withValues(alpha: 0.16)
                                              : Colors.white
                                                  .withValues(alpha: 0.08),
                                          side: BorderSide(
                                            color: isSaved
                                                ? AppColors.goldSoft
                                                    .withValues(alpha: 0.65)
                                                : Colors.white
                                                    .withValues(alpha: 0.28),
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
                                          color: Colors.white,
                                        ),
                                        label: Text(
                                          AppLocale.tr('Share Foto', 'Share'),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.white,
                                          ),
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          backgroundColor: Colors.white
                                              .withValues(alpha: 0.08),
                                          side: BorderSide(
                                            color: Colors.white
                                                .withValues(alpha: 0.28),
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
            ),
          );
        },
      );
    },
  );
}
