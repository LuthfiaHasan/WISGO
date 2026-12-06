import 'package:flutter/material.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/wisgo_destination_image.dart';
import '../offline_pocket_screen.dart';
import '../services/offline_map_tile_service.dart';
import 'offline_area_map_viewer_screen.dart';

/// Seksi daftar Card Peta Offline yang Telah Diunduh untuk Tab Peta
/// (menggantikan seksi "Pantauan Jalur Utama Sumbar").
/// Tersinkron otomatis dengan `OfflineMapTileService.instance`.
class DownloadedOfflineMapsSection extends StatelessWidget {
  const DownloadedOfflineMapsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final service = OfflineMapTileService.instance;
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        final areas = service.downloadedAreas;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    AppLocale.tr(
                      'Peta Offline Tersimpan',
                      'Downloaded Offline Maps',
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Material(
                  color: AppColors.sage,
                  borderRadius: BorderRadius.circular(20),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const OfflinePocketScreen(),
                      ),
                    ),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.offline_pin_rounded,
                            size: 13,
                            color: AppColors.forest,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Kelola / Unduh →',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppColors.forest,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              AppLocale.tr(
                'Peta wilayah yang sudah diunduh ke HP, siap dibuka tanpa sinyal.',
                'Downloaded map areas ready to open offline without signal.',
              ),
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 10),
            if (areas.isEmpty)
              _buildEmptyOfflineCard(context)
            else
              Column(
                children: areas
                    .map((area) => _buildOfflineAreaCard(context, area))
                    .toList(),
              ),
          ],
        );
      },
    );
  }

  Widget _buildEmptyOfflineCard(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.warmBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: AppColors.sage,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.map_outlined,
              color: AppColors.forest,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Belum Ada Peta Offline',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Unduh peta destinasi (5–100 km) agar tetap bisa melihat peta saat blank spot.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.muted,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 9),
                SizedBox(
                  height: 34,
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const OfflinePocketScreen(),
                      ),
                    ),
                    icon: const Icon(Icons.download_rounded, size: 15),
                    label: const Text(
                      'Unduh Peta Offline',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.forest,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOfflineAreaCard(BuildContext context, DownloadedMapArea area) {
    final radiusLabel = '${area.radiusKm.toStringAsFixed(0)} km';
    final sizeLabel = '${area.sizeMb.toStringAsFixed(1)} MB';
    final needsDownload = area.needsLocalDownload;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: needsDownload ? AppColors.warmBorder : AppColors.sageBorder,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => needsDownload
                  ? const OfflinePocketScreen()
                  : OfflineAreaMapViewerScreen(area: area),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(11),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 66,
                    height: 66,
                    child: WisgoDestinationImage(
                      source: area.imageUrl,
                      destinationId: area.id,
                      destinationTitle: area.name,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: needsDownload
                                  ? const Color(0xFFFEF3C7)
                                  : AppColors.successBorder,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  needsDownload
                                      ? Icons.cloud_download_outlined
                                      : Icons.offline_bolt_rounded,
                                  size: 10,
                                  color: needsDownload
                                      ? const Color(0xFFB45309)
                                      : AppColors.success,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  needsDownload
                                      ? 'Perlu Unduh Tile'
                                      : (area.hasOfflineRoute
                                          ? 'Offline + Rute'
                                          : 'Siap Offline'),
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: needsDownload
                                        ? const Color(0xFFB45309)
                                        : AppColors.success,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Radius $radiusLabel • $sizeLabel',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.forest,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        area.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        needsDownload
                            ? '${area.regency} • Tersimpan di akun cloud'
                            : '${area.regency} • ${area.tileCount} ubin peta tersimpan',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: needsDownload
                        ? AppColors.terracotta
                        : AppColors.forest,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        needsDownload ? 'Unduh' : 'Buka',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        needsDownload
                            ? Icons.download_rounded
                            : Icons.chevron_right_rounded,
                        size: 14,
                        color: Colors.white,
                      ),
                    ],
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
