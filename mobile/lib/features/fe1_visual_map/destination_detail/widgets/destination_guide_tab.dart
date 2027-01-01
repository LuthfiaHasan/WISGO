import 'package:flutter/material.dart';
import 'package:rancakin_mobile/core/localization/app_locale.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/wisgo_facility_icon.dart';
import '../../../fair_price/data/models/fair_price_tariff_model.dart';
import '../../models/destination_model.dart';
import '../utils/destination_travel_estimator.dart';

/// Tab 1 pada Halaman Detail Destinasi: Panduan, Ringkasan Perjalanan,
/// Kesiapan Medan, Fasilitas, Tips, dan Laporan Lapangan/Penutupan.
class DestinationGuideTab extends StatelessWidget {
  final DestinationModel destination;
  final SavedDestinationModel matchedPlace;
  final MedanIndicatorModel medan;
  final bool isDescriptionExpanded;
  final VoidCallback onToggleDescriptionExpanded;
  final VoidCallback onOpenHazardSos;
  final VoidCallback onOpenClosureReport;

  const DestinationGuideTab({
    super.key,
    required this.destination,
    required this.matchedPlace,
    required this.medan,
    required this.isDescriptionExpanded,
    required this.onToggleDescriptionExpanded,
    required this.onOpenHazardSos,
    required this.onOpenClosureReport,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('tab-panduan'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Kartu Atribusi Pengusul & Hak Cipta Foto
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(13),
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: AppColors.bgCard,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.sageBorder),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: AppColors.sage,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.camera_enhance_rounded,
                  size: 18,
                  color: AppColors.forest,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLocale.tr(
                        'Diusulkan & Foto oleh ${matchedPlace.resolvedProposerName}',
                        'Submitted & Photo by ${matchedPlace.resolvedProposerName}',
                      ),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      AppLocale.tr(
                        '© Hak Cipta Foto Terlindungi • Lokasi ${matchedPlace.province}',
                        '© Photo Copyright Protected • ${matchedPlace.province}',
                      ),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.forest,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Kartu Tentang Destinasi
        _buildAboutDestinationCard(),
        const SizedBox(height: 18),

        // Ringkasan Perjalanan
        Text(
          AppLocale.tr('Ringkasan Perjalanan', 'Trip Summary'),
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: AppColors.ink,
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          AppLocale.tr(
            'Jarak tempuh, akses kendaraan, dan estimasi waktu per moda',
            'Distance, vehicle access, and est. travel time by mode',
          ),
          style: const TextStyle(
            fontSize: 11.5,
            color: AppColors.muted,
          ),
        ),
        const SizedBox(height: 10),
        _buildTravelSummaryCard(),
        const SizedBox(height: 18),

        // Kesiapan Medan Lapangan
        Text(
          AppLocale.tr('Kesiapan Medan Lapangan', 'Field & Terrain Readiness'),
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: AppColors.ink,
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(height: 10),
        _buildThreeMedanRow(),
        const SizedBox(height: 18),

        // Fasilitas Kawasan
        _buildFacilitiesSectionCard(),
        const SizedBox(height: 18),

        // Tips Menjaga Tempat Ini
        _buildTipsCard(destination.tips),
        const SizedBox(height: 18),

        // Suara Wisatawan • Lapor Kendala Lapangan
        _buildNegativeReportCard(),
        const SizedBox(height: 14),

        // Lapor Lokasi Tutup / Bencana Alam
        _buildReportClosureCard(),
      ],
    );
  }

  Widget _buildAboutDestinationCard() {
    final categoryLabel = destination.category.trim().isNotEmpty
        ? destination.category.trim()
        : matchedPlace.natureType;
    final locationLabel = destination.cityRegency.trim().isNotEmpty
        ? (destination.cityRegency
                .toLowerCase()
                .contains(matchedPlace.province.toLowerCase())
            ? destination.cityRegency.trim()
            : '${destination.cityRegency.trim()}, ${matchedPlace.province}')
        : (matchedPlace.subRegion.trim().isNotEmpty
            ? '${matchedPlace.subRegion}, ${matchedPlace.province}'
            : matchedPlace.province);
    final rawDesc = destination.description.trim();
    final isLongDescription = rawDesc.length > 175;
    final hasValidCoords =
        destination.latitude != 0.0 || destination.longitude != 0.0;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.bgCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.warmBorder),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(15, 14, 15, 12),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppColors.sage,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.auto_stories_rounded,
                    size: 18,
                    color: AppColors.forest,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppLocale.tr('Tentang Destinasi', 'About Destination'),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                      Text(
                        AppLocale.tr(
                          'Gambaran lokasi & panduan kunjungan',
                          'Location overview & visitor guide',
                        ),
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
                if (categoryLabel.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.sage,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppColors.sageBorder),
                    ),
                    child: Text(
                      categoryLabel.toLowerCase() == 'wisata alam'
                          ? AppLocale.tr(categoryLabel, 'Nature')
                          : AppLocale.translateCategory(categoryLabel),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppColors.forest,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Divider(
            height: 1,
            color: AppColors.warmBorder.withValues(alpha: 0.8),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(15, 13, 15, 15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rawDesc.isNotEmpty
                      ? rawDesc
                      : AppLocale.tr(
                          'Belum ada deskripsi dari pengusul.',
                          'No description provided yet.',
                        ),
                  maxLines: isDescriptionExpanded ? null : 4,
                  overflow: isDescriptionExpanded
                      ? TextOverflow.visible
                      : TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.55,
                    color: rawDesc.isNotEmpty ? AppColors.ink : AppColors.muted,
                    fontStyle:
                        rawDesc.isNotEmpty ? FontStyle.normal : FontStyle.italic,
                  ),
                ),
                if (isLongDescription) ...[
                  const SizedBox(height: 4),
                  GestureDetector(
                    onTap: onToggleDescriptionExpanded,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isDescriptionExpanded
                              ? AppLocale.tr('Ringkas deskripsi', 'Show less')
                              : AppLocale.tr('Baca selengkapnya', 'Read more'),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppColors.forest,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          isDescriptionExpanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 16,
                          color: AppColors.forest,
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 13),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.creamSubtle.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.warmBorder.withValues(alpha: 0.9),
                    ),
                  ),
                  child: Column(
                    children: [
                      _buildAboutInfoRow(
                        icon: Icons.location_on_outlined,
                        label: AppLocale.tr(
                          'Lokasi Administratif',
                          'Administrative Location',
                        ),
                        value: locationLabel,
                      ),
                      if (hasValidCoords) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          child: Divider(
                            height: 1,
                            color: AppColors.warmBorder.withValues(alpha: 0.85),
                          ),
                        ),
                        _buildAboutInfoRow(
                          icon: Icons.my_location_rounded,
                          label: AppLocale.tr(
                            'Titik Koordinat GPS',
                            'GPS Coordinates',
                          ),
                          value:
                              '${destination.latitude.toStringAsFixed(5)}, ${destination.longitude.toStringAsFixed(5)}',
                        ),
                      ],
                      if (matchedPlace.terrainNote.trim().isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          child: Divider(
                            height: 1,
                            color: AppColors.warmBorder.withValues(alpha: 0.85),
                          ),
                        ),
                        _buildAboutInfoRow(
                          icon: Icons.alt_route_rounded,
                          label: AppLocale.tr(
                            'Catatan Rute Lapangan',
                            'Field Route Notes',
                          ),
                          value: matchedPlace.terrainNote,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAboutInfoRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 28,
          height: 28,
          margin: const EdgeInsets.only(top: 1),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.warmBorder),
          ),
          child: Icon(icon, size: 15, color: AppColors.forest),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(height: 1.5),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTravelSummaryCard() {
    final modes = resolveVehicleEstimates(
      destination: destination,
      medan: medan,
      fallbackDistanceKm: matchedPlace.distanceKm,
    );

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.bgCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.warmBorder),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
            decoration: BoxDecoration(
              color: AppColors.sage.withValues(alpha: 0.55),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(19),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.sageBorder),
                  ),
                  alignment: Alignment.center,
                  child: Image.asset(
                    'assets/images/ikon-detail/det_jarak.png',
                    width: 24,
                    height: 24,
                    fit: BoxFit.contain,
                    cacheWidth: 96,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.route_outlined,
                      size: 20,
                      color: AppColors.forest,
                    ),
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppLocale.tr('Jarak Tempuh', 'Distance'),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        destination.distanceKm,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.sageBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.directions_car_filled_outlined,
                        size: 13.5,
                        color: AppColors.forest,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        AppLocale.tr(
                          '${modes.length} Moda Akses',
                          '${modes.length} Access Modes',
                        ),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppColors.forest,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.schedule_rounded,
                      size: 14,
                      color: AppColors.forest,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        AppLocale.tr(
                          'Akses Kendaraan & Estimasi Waktu',
                          'Vehicle Access & Est. Travel Time',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppColors.forest,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (modes.isEmpty)
                  Text(
                    AppLocale.tr(
                      'Belum ada data akses kendaraan dari pengusul.',
                      'No vehicle access info provided yet.',
                    ),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                      fontStyle: FontStyle.italic,
                    ),
                  )
                else
                  ...List.generate(modes.length, (index) {
                    final item = modes[index];
                    final isLast = index == modes.length - 1;
                    return Column(
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: item.accent.withValues(alpha: 0.11),
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: Icon(
                                item.icon,
                                size: 19,
                                color: item.accent,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.mode,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    item.note,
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
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: item.isFinalLeg
                                    ? AppColors.coralTint
                                    : AppColors.creamSubtle,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: item.isFinalLeg
                                      ? AppColors.terracotta.withValues(
                                          alpha: 0.3,
                                        )
                                      : AppColors.warmBorder,
                                ),
                              ),
                              child: Text(
                                item.durationLabel,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: item.isFinalLeg
                                      ? AppColors.terracotta
                                      : AppColors.ink,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (!isLast)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            child: Divider(
                              height: 1,
                              color:
                                  AppColors.warmBorder.withValues(alpha: 0.75),
                            ),
                          ),
                      ],
                    );
                  }),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _translateGuideNeed(String raw) {
    final trimmed = raw.trim();
    if (!AppLocale.isEn || trimmed.isEmpty || trimmed == '-') return trimmed;
    final low = trimmed.toLowerCase();
    if (low.contains('tidak wajib') || low.contains('tidak perlu')) {
      return 'Not Required';
    }
    if (low.contains('wajib')) return 'Required';
    if (low.contains('disarankan') || low.contains('dianjurkan')) {
      return 'Recommended';
    }
    if (low.contains('opsional')) return 'Optional';
    return trimmed;
  }

  Widget _buildThreeMedanRow() {
    final trimmedTrekking = medan.trekkingLevel.trim();
    final signalValue = medan.cellularSignal.trim().isNotEmpty
        ? medan.cellularSignal.trim()
        : '-';
    final guideValue =
        medan.guideNeed.trim().isNotEmpty ? medan.guideNeed.trim() : '-';
    final items = [
      if (trimmedTrekking.isNotEmpty && trimmedTrekking != '-')
        (
          asset: 'assets/images/ikon-fasilitas/fac_trekking.png',
          icon: Icons.nordic_walking_outlined,
          title: AppLocale.tr('Level Jalur', 'Trail Level'),
          value: AppLocale.translateDifficulty(trimmedTrekking),
          color: trimmedTrekking.contains('Ekstrem')
              ? AppColors.terracotta
              : AppColors.forest,
        ),
      (
        asset: 'assets/images/ikon-detail/det_sinyal.png',
        icon: Icons.cell_tower_rounded,
        title: AppLocale.tr('Sinyal Seluler', 'Cell Signal'),
        value: signalValue == '-'
            ? '-'
            : AppLocale.translateSignalStrength(signalValue),
        color: signalValue == '-'
            ? AppColors.muted
            : (signalValue.contains('Blank')
                ? AppColors.terracotta
                : AppColors.success),
      ),
      (
        asset: 'assets/images/ikon-fasilitas/fac_pemandu.png',
        icon: Icons.person_pin_circle_outlined,
        title: AppLocale.tr('Pemandu', 'Guide'),
        value: _translateGuideNeed(guideValue),
        color: guideValue == '-'
            ? AppColors.muted
            : (guideValue.contains('Wajib')
                ? AppColors.warningDark
                : AppColors.forest),
      ),
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: List.generate(items.length, (index) {
        final item = items[index];
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: index < items.length - 1 ? 8 : 0),
            child: Container(
              constraints: const BoxConstraints(minHeight: 112),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.bgCard,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.warmBorder),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: item.color.withValues(alpha: 0.11),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Image.asset(
                      item.asset,
                      width: 21,
                      height: 21,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.medium,
                      cacheWidth: 96,
                      errorBuilder: (_, __, ___) =>
                          Icon(item.icon, size: 17, color: item.color),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: item.color,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }),
    );
  }

  String _cleanFacilityLabel(String raw) {
    return raw
        .replaceAll(RegExp(r'^[^\p{L}\p{N}]+', unicode: true), '')
        .trim();
  }

  Widget _buildFacilitiesSectionCard() {
    final facilities = matchedPlace.facilities;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.bgCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.warmBorder),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(15, 14, 15, 12),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppColors.sage,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.widgets_outlined,
                    size: 18,
                    color: AppColors.forest,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppLocale.tr(
                          'Fasilitas di Kawasan Wisata',
                          'On-Site Facilities',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                      Text(
                        AppLocale.tr(
                          'Sarana pendukung yang tersedia di lokasi',
                          'Amenities available at this location',
                        ),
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
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.sage,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.sageBorder),
                  ),
                  child: Text(
                    AppLocale.tr(
                      '${facilities.length} Tersedia',
                      '${facilities.length} Available',
                    ),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppColors.forest,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(
            height: 1,
            color: AppColors.warmBorder.withValues(alpha: 0.8),
          ),
          if (facilities.isEmpty)
            Padding(
              padding: const EdgeInsets.all(15),
              child: Text(
                AppLocale.tr(
                  'Informasi fasilitas belum dilengkapi untuk lokasi ini.',
                  'Facility information has not been added for this location yet.',
                ),
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(15, 10, 15, 12),
              child: Column(
                children: List.generate(facilities.length, (index) {
                  final rawFac = facilities[index];
                  final label = AppLocale.translateFacility(
                    _cleanFacilityLabel(rawFac),
                  );
                  final isLast = index == facilities.length - 1;
                  return Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: AppColors.creamSubtle.withValues(
                                  alpha: 0.85,
                                ),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: AppColors.warmBorder.withValues(
                                    alpha: 0.9,
                                  ),
                                ),
                              ),
                              alignment: Alignment.center,
                              child: WisgoFacilityIcon(
                                facilityName: rawFac,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Text(
                                label,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.ink,
                                  height: 1.3,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(
                              Icons.check_circle_rounded,
                              size: 16,
                              color: AppColors.success,
                            ),
                          ],
                        ),
                      ),
                      if (!isLast)
                        Divider(
                          height: 1,
                          color: AppColors.warmBorder.withValues(alpha: 0.65),
                        ),
                    ],
                  );
                }),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTipsCard(List<LocalTipModel> tips) {
    final displayTips = tips.where((t) => t.content.trim().isNotEmpty).toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.sage,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.sageBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.eco_rounded, color: AppColors.forest, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  AppLocale.tr(
                    'Tips Menjaga Tempat Ini',
                    'Tips to Preserve This Place',
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.forest,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (displayTips.isEmpty)
            Text(
              AppLocale.tr(
                'Belum ada catatan tips khusus dari pengusul untuk destinasi ini.',
                'No special visitor tips have been added for this destination yet.',
              ),
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.muted,
                fontStyle: FontStyle.italic,
                height: 1.45,
              ),
            )
          else
            ...displayTips.map(
              (t) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      margin: const EdgeInsets.only(top: 2),
                      width: 18,
                      height: 18,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        size: 12,
                        color: AppColors.forest,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        t.content,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.ink,
                          fontWeight:
                              t.isImportant ? FontWeight.w600 : FontWeight.normal,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildNegativeReportCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFFDC2626).withValues(alpha: 0.32),
          width: 1.1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFFDC2626),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.health_and_safety_rounded,
                  size: 20,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLocale.tr(
                        'Suara Wisatawan • Lapor Kendala Lapangan',
                        'Traveler Voice • Report Field Issue',
                      ),
                      style: AppTypography.title.copyWith(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      AppLocale.tr(
                        'Menemui kendala lapangan, pungli, cuaca ekstrem, atau kondisi darurat? Laporkan langsung melalui Pusat SOS.',
                        'Facing field issues, illegal fees, severe weather, or an emergency? Report directly via the SOS Center.',
                      ),
                      style: AppTypography.bodySmall.copyWith(
                        fontSize: 11.5,
                        color: AppColors.muted,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 42,
            child: ElevatedButton.icon(
              onPressed: onOpenHazardSos,
              icon: const Icon(Icons.sos_rounded, size: 18),
              label: Text(
                AppLocale.tr(
                  'Buka Darurat SOS & Laporan',
                  'Open Emergency SOS & Reports',
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bodySmall.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReportClosureCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.coralTint,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.terracotta.withValues(alpha: 0.32),
          width: 1.1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.terracotta,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.report_problem_rounded,
                  size: 20,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLocale.tr(
                        'Lapor Lokasi Hilang / Tutup Permanen',
                        'Report Missing / Closed Location',
                      ),
                      style: AppTypography.title.copyWith(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      AppLocale.tr(
                        'Tertimbun galodo, banjir, longsor, atau ditutup adat? Laporkan agar diverifikasi dan ditutup dari WISGO.',
                        'Affected by flash flood, landslide, or customary closure? Report it for verification and update on WISGO.',
                      ),
                      style: AppTypography.bodySmall.copyWith(
                        fontSize: 11.5,
                        color: AppColors.muted,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 42,
            child: ElevatedButton.icon(
              onPressed: onOpenClosureReport,
              icon: const Icon(Icons.campaign_rounded, size: 18),
              label: Text(
                AppLocale.tr(
                  'Lapor Lokasi Tutup / Bencana',
                  'Report Closure / Disaster',
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bodySmall.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.terracotta,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
