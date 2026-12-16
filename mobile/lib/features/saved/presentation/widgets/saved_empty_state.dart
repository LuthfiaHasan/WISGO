import 'package:flutter/material.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/theme/app_colors.dart';

/// Item 6B: Empty State UI (1:1 dari `wisgo_interactive_3d_prototype (1).html`).
///
/// Menampilkan:
/// - Pill "DAFTAR TERSIMPAN KOSONG"
/// - Judul "Belum Ada Destinasi Disimpan"
/// - Penjelasan wilayah Padang, Payakumbuh, Bukittinggi, atau Daerah Terpencil
/// - Kotak pratinjau vertikal "Data yang Tersimpan Luring di Perangkat"
/// - 2 Tombol Aksi: "Muat 4 Destinasi Unggulan Sumbar" & "Cari dari Navigator Daerah"
class SavedEmptyState extends StatelessWidget {
  final VoidCallback onRestoreDefaultPressed;
  final VoidCallback? onOpenExplorePressed;

  const SavedEmptyState({
    super.key,
    required this.onRestoreDefaultPressed,
    this.onOpenExplorePressed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.sageBorder),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.04),
            blurRadius: 24,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.creamSubtle,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.warmBorder),
            ),
            child: Text(
              AppLocale.tr('DAFTAR TERSIMPAN KOSONG', 'SAVED LIST EMPTY'),
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.4,
                color: AppColors.muted,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            AppLocale.tr('Belum Ada Destinasi Disimpan', 'No Saved Destinations Yet'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            AppLocale.tr(
              'Simpan destinasi wisata dari wilayah Padang, Payakumbuh, Bukittinggi, atau Daerah Terpencil agar foto lokasi, panduan akses jalan, dan rincian biaya resmi tetap bisa dibuka tanpa sinyal.',
              'Save destinations from Padang, Payakumbuh, Bukittinggi, or remote areas so photos, road access guides, and official tariffs remain accessible offline.',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              height: 1.55,
              fontWeight: FontWeight.w500,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 16),

          // Vertical Preview of What Gets Saved
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.cream,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.warmBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppLocale.tr(
                    'DATA YANG TERSIMPAN LURING DI PERANGKAT:',
                    'DATA STORED OFFLINE ON DEVICE:',
                  ),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: AppColors.forest,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      AppLocale.tr(
                        'Foto & Panduan Medan Jalan',
                        'Photos & Road Terrain Guide',
                      ),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.muted,
                      ),
                    ),
                    Text(
                      AppLocale.tr('Tersedia Luring', 'Available Offline'),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Divider(height: 1, color: AppColors.warmBorder),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      AppLocale.tr(
                        'Tarif Tiket & Parkir Resmi Perda',
                        'Official Ticket & Parking Tariffs',
                      ),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.muted,
                      ),
                    ),
                    Text(
                      AppLocale.tr('Vertikal Lengkap', 'Full Breakdown'),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.forest,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Action Buttons
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: onRestoreDefaultPressed,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.forest,
                foregroundColor: AppColors.cream,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                AppLocale.tr(
                  'Muat 4 Destinasi Unggulan Sumbar',
                  'Load 4 Featured West Sumatra Destinations',
                ),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          if (onOpenExplorePressed != null) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: onOpenExplorePressed,
                style: TextButton.styleFrom(
                  backgroundColor: AppColors.sage,
                  foregroundColor: AppColors.forest,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  AppLocale.tr(
                    'Cari dari Navigator Daerah',
                    'Browse by Regional Navigator',
                  ),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
