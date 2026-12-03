import 'package:flutter/material.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../fair_price/data/models/fair_price_tariff_model.dart';

/// Model pilihan wilayah/kabupaten untuk filter destinasi WISGO yang konsisten
/// di Beranda dan halaman Semua Destinasi.
class WisgoFilterRegion {
  final String key;
  final String label;
  final String areaType;
  final List<String> matchKeywords;

  const WisgoFilterRegion({
    required this.key,
    required this.label,
    required this.areaType,
    this.matchKeywords = const [],
  });
}

/// Model kategori wisata standar WISGO (selaras dengan ikon pin peta 3D).
class WisgoFilterCategory {
  final String key;
  final String label;
  final String labelEn;
  final String? pinAsset;
  final IconData fallbackIcon;

  const WisgoFilterCategory({
    required this.key,
    required this.label,
    required this.labelEn,
    this.pinAsset,
    required this.fallbackIcon,
  });

  String get localizedLabel => AppLocale.tr(label, labelEn);
}

/// Hasil pilihan dari bottom sheet filter destinasi.
class WisgoDestinationFilterResult {
  final String region;
  final String category;

  const WisgoDestinationFilterResult({
    required this.region,
    required this.category,
  });
}

/// 19 Kabupaten/Kota resmi Sumatera Barat + pilihan "Semua Daerah".
/// Dirancang siap diskalakan saat jumlah daerah terus bertambah (via dropdown + pencarian).
const List<WisgoFilterRegion> kWisgoSumbarRegions = [
  WisgoFilterRegion(
    key: 'ALL',
    label: 'Semua Daerah',
    areaType: 'Seluruh 19 Kab/Kota Sumatera Barat',
  ),
  WisgoFilterRegion(
    key: 'Kota Padang',
    label: 'Kota Padang',
    areaType: 'Kota',
    matchKeywords: ['kota padang', 'padang selatan', 'bungus', 'gunung padang'],
  ),
  WisgoFilterRegion(
    key: 'Kota Bukittinggi',
    label: 'Kota Bukittinggi',
    areaType: 'Kota',
    matchKeywords: ['bukittinggi', 'jam gadang', 'ngarai sianok'],
  ),
  WisgoFilterRegion(
    key: 'Kab. Lima Puluh Kota',
    label: 'Kab. Lima Puluh Kota',
    areaType: 'Kabupaten',
    matchKeywords: ['lima puluh kota', '50 kota', 'harau', 'taram'],
  ),
  WisgoFilterRegion(
    key: 'Kab. Agam',
    label: 'Kab. Agam',
    areaType: 'Kabupaten',
    matchKeywords: ['agam', 'maninjau', 'kelok 44', 'tanjung raya', 'lawang'],
  ),
  WisgoFilterRegion(
    key: 'Kab. Tanah Datar',
    label: 'Kab. Tanah Datar',
    areaType: 'Kabupaten',
    matchKeywords: ['tanah datar', 'batusangkar', 'pariangan', 'pagaruyung'],
  ),
  WisgoFilterRegion(
    key: 'Kab. Pesisir Selatan',
    label: 'Kab. Pesisir Selatan',
    areaType: 'Kabupaten',
    matchKeywords: ['pesisir selatan', 'mandeh', 'tarusan', 'carocok', 'painan'],
  ),
  WisgoFilterRegion(
    key: 'Kab. Padang Pariaman',
    label: 'Kab. Padang Pariaman',
    areaType: 'Kabupaten',
    matchKeywords: ['padang pariaman', 'nyarai', 'lubuk alung', 'gamaran'],
  ),
  WisgoFilterRegion(
    key: 'Kota Payakumbuh',
    label: 'Kota Payakumbuh',
    areaType: 'Kota',
    matchKeywords: ['payakumbuh'],
  ),
  WisgoFilterRegion(
    key: 'Kota Padang Panjang',
    label: 'Kota Padang Panjang',
    areaType: 'Kota',
    matchKeywords: ['padang panjang'],
  ),
  WisgoFilterRegion(
    key: 'Kota Pariaman',
    label: 'Kota Pariaman',
    areaType: 'Kota',
    matchKeywords: ['kota pariaman', 'pantai gandoriah'],
  ),
  WisgoFilterRegion(
    key: 'Kota Sawahlunto',
    label: 'Kota Sawahlunto',
    areaType: 'Kota',
    matchKeywords: ['sawahlunto'],
  ),
  WisgoFilterRegion(
    key: 'Kota Solok',
    label: 'Kota Solok',
    areaType: 'Kota',
    matchKeywords: ['kota solok'],
  ),
  WisgoFilterRegion(
    key: 'Kab. Solok',
    label: 'Kab. Solok',
    areaType: 'Kabupaten',
    matchKeywords: ['kab. solok', 'kabupaten solok', 'danau singkarak', 'alahan panjang', 'danau kembar'],
  ),
  WisgoFilterRegion(
    key: 'Kab. Solok Selatan',
    label: 'Kab. Solok Selatan',
    areaType: 'Kabupaten',
    matchKeywords: ['solok selatan', 'seribu rumah gadang'],
  ),
  WisgoFilterRegion(
    key: 'Kab. Sijunjung',
    label: 'Kab. Sijunjung',
    areaType: 'Kabupaten',
    matchKeywords: ['sijunjung', 'silokek'],
  ),
  WisgoFilterRegion(
    key: 'Kab. Dharmasraya',
    label: 'Kab. Dharmasraya',
    areaType: 'Kabupaten',
    matchKeywords: ['dharmasraya'],
  ),
  WisgoFilterRegion(
    key: 'Kab. Pasaman',
    label: 'Kab. Pasaman',
    areaType: 'Kabupaten',
    matchKeywords: ['kab. pasaman', 'kabupaten pasaman', 'bonjol'],
  ),
  WisgoFilterRegion(
    key: 'Kab. Pasaman Barat',
    label: 'Kab. Pasaman Barat',
    areaType: 'Kabupaten',
    matchKeywords: ['pasaman barat', 'talamau'],
  ),
  WisgoFilterRegion(
    key: 'Kab. Kepulauan Mentawai',
    label: 'Kab. Kepulauan Mentawai',
    areaType: 'Kabupaten',
    matchKeywords: ['mentawai', 'siberut', 'sipora'],
  ),
];

/// 8 pilihan kategori terstandar (Semua + 6 Kategori Pin Peta 3D + Hidden Gem).
const List<WisgoFilterCategory> kWisgoFilterCategories = [
  WisgoFilterCategory(
    key: 'ALL',
    label: 'Semua Kategori',
    labelEn: 'All Categories',
    fallbackIcon: Icons.grid_view_rounded,
  ),
  WisgoFilterCategory(
    key: 'Gunung & Alam',
    label: 'Gunung & Alam',
    labelEn: 'Mountains & Nature',
    pinAsset: 'assets/images/ikon-peta/pin_gunung.png',
    fallbackIcon: Icons.terrain_rounded,
  ),
  WisgoFilterCategory(
    key: 'Pantai & Bahari',
    label: 'Pantai & Bahari',
    labelEn: 'Beach & Marine',
    pinAsset: 'assets/images/ikon-peta/pin_pantai.png',
    fallbackIcon: Icons.waves_rounded,
  ),
  WisgoFilterCategory(
    key: 'Air Terjun',
    label: 'Air Terjun',
    labelEn: 'Waterfalls',
    pinAsset: 'assets/images/ikon-peta/pin_airterjun.png',
    fallbackIcon: Icons.water_drop_rounded,
  ),
  WisgoFilterCategory(
    key: 'Budaya & Nagari',
    label: 'Budaya & Nagari',
    labelEn: 'Culture & Heritage',
    pinAsset: 'assets/images/ikon-peta/pin_budaya.png',
    fallbackIcon: Icons.account_balance_rounded,
  ),
  WisgoFilterCategory(
    key: 'Hidden Gem',
    label: 'Hidden Gem',
    labelEn: 'Hidden Gem',
    fallbackIcon: Icons.diamond_outlined,
  ),
  WisgoFilterCategory(
    key: 'Religi',
    label: 'Religi',
    labelEn: 'Religious',
    pinAsset: 'assets/images/ikon-peta/pin_religi.png',
    fallbackIcon: Icons.mosque_rounded,
  ),
  WisgoFilterCategory(
    key: 'Kuliner',
    label: 'Kuliner',
    labelEn: 'Culinary',
    pinAsset: 'assets/images/ikon-peta/pin_kuliner.png',
    fallbackIcon: Icons.restaurant_rounded,
  ),
];

/// Label singkat untuk tombol Urutkan yang konsisten di Beranda & Semua Destinasi.
String wisgoSortButtonLabel(String sortMode) {
  switch (sortMode) {
    case 'distance':
      return AppLocale.tr('Terdekat', 'Nearest');
    case 'rating':
      return 'Top ★';
    case 'name':
      return 'A–Z';
    default:
      return AppLocale.tr('Urutkan', 'Sort');
  }
}

/// Label tampilan wilayah berdasarkan key yang terpilih.
String wisgoRegionDisplayLabel(String regionKey) {
  if (regionKey == 'ALL' || regionKey.trim().isEmpty) {
    return AppLocale.tr('Semua Daerah', 'All Regions');
  }
  for (final r in kWisgoSumbarRegions) {
    if (r.key.toLowerCase() == regionKey.toLowerCase()) {
      return r.label;
    }
  }
  return regionKey;
}

/// Label tampilan kategori berdasarkan key yang terpilih.
String wisgoCategoryDisplayLabel(String categoryKey) {
  if (categoryKey == 'ALL' || categoryKey.trim().isEmpty) {
    return AppLocale.tr('Semua Kategori', 'All Categories');
  }
  for (final c in kWisgoFilterCategories) {
    if (c.key.toLowerCase() == categoryKey.toLowerCase()) {
      return c.localizedLabel;
    }
  }
  return categoryKey;
}

/// Pencocokan wilayah yang cerdas: mendukung 19 Kab/Kota resmi Sumbar maupun
/// key wilayah legacy (seperti "Padang", "Payakumbuh & 50 Kota", "Daerah Terpencil").
bool matchesWisgoRegion(SavedDestinationModel item, String selectedRegion) {
  if (selectedRegion == 'ALL' || selectedRegion.trim().isEmpty) return true;
  final target = selectedRegion.trim().toLowerCase();
  final reg = item.region.toLowerCase();
  final sub = item.subRegion.toLowerCase();
  final combined = '$reg $sub ${item.categoryTag.toLowerCase()}';

  if (reg == target) return true;

  // Cek kecocokan khusus Kota Padang vs Kab. Padang Pariaman / Padang Panjang
  if (target == 'kota padang' || target == 'padang') {
    if (reg == 'padang' || reg == 'kota padang') return true;
    if (sub.contains('kota padang')) return true;
    return false;
  }
  if (target == 'kota pariaman') {
    return reg == 'kota pariaman' || sub.contains('kota pariaman');
  }
  if (target == 'kota solok') {
    return reg == 'kota solok' || sub.contains('kota solok');
  }
  if (target == 'kab. solok') {
    return (reg.contains('solok') && !reg.contains('selatan') && !reg.contains('kota')) ||
        sub.contains('kab. solok') ||
        sub.contains('kabupaten solok');
  }
  if (target == 'kab. pasaman') {
    return (reg.contains('pasaman') && !reg.contains('barat')) ||
        (sub.contains('pasaman') && !sub.contains('barat'));
  }

  for (final region in kWisgoSumbarRegions) {
    if (region.key.toLowerCase() == target) {
      if (region.matchKeywords.any((kw) => combined.contains(kw))) {
        return true;
      }
      final stripped = target
          .replaceFirst('kab. ', '')
          .replaceFirst('kota ', '')
          .trim();
      return stripped.isNotEmpty && combined.contains(stripped);
    }
  }

  // Fallback untuk legacy group key seperti "Bukittinggi & Agam"
  if (target.contains('&')) {
    final parts = target.split('&').map((e) => e.trim()).where((e) => e.isNotEmpty);
    return parts.any((part) => combined.contains(part));
  }
  return combined.contains(target);
}

/// Pencocokan kategori wisata terstandar WISGO (konsisten di Beranda & Semua Destinasi).
bool matchesWisgoCategory(SavedDestinationModel item, String selectedCategory) {
  if (selectedCategory == 'ALL' || selectedCategory.trim().isEmpty) return true;
  final c = selectedCategory.trim().toLowerCase();
  final combined =
      '${item.natureType} ${item.categoryTag} ${item.title} ${item.region}'
          .toLowerCase();
  final facilities = item.facilities.join(' ').toLowerCase();

  if (c == 'gunung & alam' || c == 'alam & geopark') {
    return combined.contains('gunung') ||
        combined.contains('lembah') ||
        combined.contains('ngarai') ||
        combined.contains('danau') ||
        combined.contains('bukit') ||
        combined.contains('hutan') ||
        combined.contains('geopark') ||
        combined.contains('alam') ||
        combined.contains('pegunungan');
  }
  if (c == 'pantai & bahari') {
    return combined.contains('pantai') ||
        combined.contains('bahari') ||
        combined.contains('pulau') ||
        combined.contains('teluk') ||
        combined.contains('mandeh') ||
        combined.contains('laut');
  }
  if (c == 'air terjun') {
    return combined.contains('air terjun') ||
        combined.contains('sarasah') ||
        combined.contains('lubuk') ||
        combined.contains('nyarai');
  }
  if (c == 'budaya & nagari') {
    return combined.contains('budaya') ||
        combined.contains('sejarah') ||
        combined.contains('nagari') ||
        combined.contains('istano') ||
        combined.contains('pagaruyung') ||
        combined.contains('jam gadang') ||
        combined.contains('desa kuno') ||
        combined.contains('adat') ||
        combined.contains('museum');
  }
  if (c == 'hidden gem') {
    return combined.contains('terpencil') ||
        combined.contains('tersembunyi') ||
        combined.contains('nyarai') ||
        combined.contains('cindakir') ||
        combined.contains('lubuk hitam') ||
        combined.contains('taram') ||
        combined.contains('pariangan') ||
        combined.contains('mandeh') ||
        combined.contains('silokek');
  }
  if (c == 'religi') {
    return combined.contains('masjid') ||
        combined.contains('religi') ||
        combined.contains('surau') ||
        facilities.contains('masjid') ||
        facilities.contains('musholla');
  }
  if (c == 'kuliner') {
    return combined.contains('kuliner') ||
        combined.contains('kapau') ||
        combined.contains('kopi') ||
        facilities.contains('kuliner') ||
        facilities.contains('makanan') ||
        facilities.contains('warung');
  }
  return combined.contains(c);
}

/// Mengurutkan list destinasi secara konsisten di Beranda & Semua Destinasi.
void sortWisgoDestinations(List<SavedDestinationModel> list, String sortMode) {
  if (sortMode == 'distance') {
    list.sort((a, b) {
      final cmp = a.distanceKm.compareTo(b.distanceKm);
      return cmp != 0 ? cmp : b.rating.compareTo(a.rating);
    });
  } else if (sortMode == 'rating') {
    list.sort((a, b) {
      final cmp = b.rating.compareTo(a.rating);
      return cmp != 0 ? cmp : a.distanceKm.compareTo(b.distanceKm);
    });
  } else if (sortMode == 'name') {
    list.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
  }
}

/// Bottom sheet **Filter Destinasi** terpadu (digunakan oleh Beranda & Semua Destinasi).
/// Menggunakan Dropdown Wilayah yang dapat dicari (siap untuk banyak daerah) dan
/// grid 2 kolom Kategori Wisata terstandar dengan ikon pin peta 3D.
Future<WisgoDestinationFilterResult?> showWisgoDestinationFilterSheet(
  BuildContext context, {
  required String initialRegion,
  required String initialCategory,
  required List<SavedDestinationModel> destinations,
}) {
  return showModalBottomSheet<WisgoDestinationFilterResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _WisgoFilterBottomSheet(
      initialRegion: initialRegion,
      initialCategory: initialCategory,
      destinations: destinations,
    ),
  );
}

/// Bottom sheet **Urutkan Destinasi** terpadu (digunakan oleh Beranda & Semua Destinasi).
Future<String?> showWisgoDestinationSortSheet(
  BuildContext context, {
  required String currentSortMode,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _WisgoSortBottomSheet(currentSortMode: currentSortMode),
  );
}

/// Widget bar filter horizontal yang seragam di Beranda & Semua Destinasi.
class WisgoQuickFilterStrip extends StatelessWidget {
  final String selectedRegion;
  final String selectedCategory;
  final String filterButtonIdleLabel;
  final VoidCallback onOpenFilterSheet;
  final ValueChanged<String> onSelectCategory;
  final VoidCallback onClearRegion;

  const WisgoQuickFilterStrip({
    super.key,
    required this.selectedRegion,
    required this.selectedCategory,
    required this.filterButtonIdleLabel,
    required this.onOpenFilterSheet,
    required this.onSelectCategory,
    required this.onClearRegion,
  });

  int get _activeCount =>
      (selectedRegion != 'ALL' ? 1 : 0) + (selectedCategory != 'ALL' ? 1 : 0);

  @override
  Widget build(BuildContext context) {
    final hasRegion = selectedRegion != 'ALL';
    return SizedBox(
      height: 36,
      child: ListView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        children: [
          // Tombol Filter Utama (buka sheet Dropdown Daerah & Kategori)
          Material(
            color: _activeCount > 0 ? AppColors.forest : Colors.white,
            borderRadius: BorderRadius.circular(999),
            child: InkWell(
              onTap: onOpenFilterSheet,
              borderRadius: BorderRadius.circular(999),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 13),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: _activeCount > 0
                        ? AppColors.forest
                        : AppColors.warmBorder,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.tune_rounded,
                      size: 14.5,
                      color: _activeCount > 0 ? Colors.white : AppColors.forest,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      _activeCount > 0
                          ? '${AppLocale.tr('Filter', 'Filter')} ($_activeCount)'
                          : filterButtonIdleLabel,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: _activeCount > 0 ? Colors.white : AppColors.ink,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 15,
                      color: _activeCount > 0
                          ? Colors.white.withValues(alpha: 0.9)
                          : AppColors.muted,
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Chip wilayah aktif (bisa langsung hapus 1 tap)
          if (hasRegion) ...[
            const SizedBox(width: 7),
            Material(
              color: AppColors.sage,
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                onTap: onClearRegion,
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: AppColors.forest.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.location_on_rounded,
                        size: 13,
                        color: AppColors.forest,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        wisgoRegionDisplayLabel(selectedRegion),
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.forest,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.close_rounded,
                        size: 13,
                        color: AppColors.forest,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],

          const SizedBox(width: 7),

          // Chip cepat kategori wisata terstandar WISGO
          ...kWisgoFilterCategories.map((cat) {
            final active = selectedCategory == cat.key;
            return Padding(
              padding: const EdgeInsets.only(right: 7),
              child: GestureDetector(
                onTap: () => onSelectCategory(cat.key),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: active ? AppColors.forest : Colors.white,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: active ? AppColors.forest : AppColors.warmBorder,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (cat.pinAsset != null) ...[
                        Image.asset(
                          cat.pinAsset!,
                          width: 15,
                          height: 15,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => Icon(
                            cat.fallbackIcon,
                            size: 13.5,
                            color: active ? Colors.white : AppColors.forest,
                          ),
                        ),
                        const SizedBox(width: 5),
                      ] else if (cat.key != 'ALL') ...[
                        Icon(
                          cat.fallbackIcon,
                          size: 13.5,
                          color: active ? Colors.white : AppColors.forest,
                        ),
                        const SizedBox(width: 5),
                      ],
                      Text(
                        cat.localizedLabel,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: active ? Colors.white : AppColors.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _WisgoFilterBottomSheet extends StatefulWidget {
  final String initialRegion;
  final String initialCategory;
  final List<SavedDestinationModel> destinations;

  const _WisgoFilterBottomSheet({
    required this.initialRegion,
    required this.initialCategory,
    required this.destinations,
  });

  @override
  State<_WisgoFilterBottomSheet> createState() =>
      _WisgoFilterBottomSheetState();
}

class _WisgoFilterBottomSheetState extends State<_WisgoFilterBottomSheet>
    with SingleTickerProviderStateMixin {
  late String _tempRegion;
  late String _tempCategory;
  bool _dropdownOpen = false;
  final TextEditingController _regionSearchCtrl = TextEditingController();
  String _regionQuery = '';

  late final AnimationController _dropdownCtrl;
  late final Animation<double> _dropdownSizeAnim;
  late final Animation<double> _dropdownTurnAnim;

  late final List<WisgoFilterRegion> _orderedRegions;
  late final Map<String, int> _regionCounts;

  @override
  void initState() {
    super.initState();
    _tempRegion = widget.initialRegion;
    _tempCategory = widget.initialCategory;

    _dropdownCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _dropdownSizeAnim = CurvedAnimation(
      parent: _dropdownCtrl,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _dropdownTurnAnim = Tween<double>(begin: 0.0, end: 0.5).animate(
      CurvedAnimation(parent: _dropdownCtrl, curve: Curves.easeOutCubic),
    );

    // Hitung jumlah destinasi per wilayah agar daerah yang sudah punya destinasi
    // tampil paling atas, diikuti seluruh Kab/Kota Sumbar lainnya secara rapi.
    _regionCounts = {};
    final withData = <WisgoFilterRegion>[];
    final withoutData = <WisgoFilterRegion>[];

    for (final region in kWisgoSumbarRegions) {
      if (region.key == 'ALL') {
        _regionCounts[region.key] = widget.destinations.length;
        continue;
      }
      final count = widget.destinations
          .where((d) => matchesWisgoRegion(d, region.key))
          .length;
      _regionCounts[region.key] = count;
      if (count > 0) {
        withData.add(region);
      } else {
        withoutData.add(region);
      }
    }

    withData.sort(
      (a, b) => (_regionCounts[b.key] ?? 0).compareTo(_regionCounts[a.key] ?? 0),
    );
    _orderedRegions = [
      kWisgoSumbarRegions.first,
      ...withData,
      ...withoutData,
    ];
  }

  @override
  void dispose() {
    _dropdownCtrl.dispose();
    _regionSearchCtrl.dispose();
    super.dispose();
  }

  void _toggleDropdown() {
    setState(() {
      _dropdownOpen = !_dropdownOpen;
      if (_dropdownOpen) {
        _dropdownCtrl.forward();
      } else {
        _dropdownCtrl.reverse();
      }
    });
  }

  void _selectRegion(String key) {
    setState(() {
      _tempRegion = key;
      _dropdownOpen = false;
      _regionQuery = '';
      _regionSearchCtrl.clear();
      _dropdownCtrl.reverse();
    });
  }

  int get _matchingPreviewCount {
    return widget.destinations.where((item) {
      return matchesWisgoRegion(item, _tempRegion) &&
          matchesWisgoCategory(item, _tempCategory);
    }).length;
  }

  List<WisgoFilterRegion> get _filteredRegions {
    final q = _regionQuery.trim().toLowerCase();
    if (q.isEmpty) return _orderedRegions;
    return _orderedRegions.where((r) {
      return r.label.toLowerCase().contains(q) ||
          r.areaType.toLowerCase().contains(q) ||
          r.matchKeywords.any((kw) => kw.contains(q));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final hasAnyFilter = _tempRegion != 'ALL' || _tempCategory != 'ALL';
    final selectedRegionLabel = wisgoRegionDisplayLabel(_tempRegion);
    final selectedRegionCount = _regionCounts[_tempRegion] ??
        widget.destinations
            .where((d) => matchesWisgoRegion(d, _tempRegion))
            .length;
    final matchingCount = _matchingPreviewCount;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.86,
        ),
        decoration: const BoxDecoration(
          color: AppColors.cream,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Handle + Header terpisah bersih
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 14, 12),
                child: Column(
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.warmBorder,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: AppColors.sage,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.tune_rounded,
                            size: 19,
                            color: AppColors.forest,
                          ),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppLocale.tr(
                                  'Filter Destinasi',
                                  'Filter Destinations',
                                ),
                                style: const TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.ink,
                                  letterSpacing: -0.2,
                                ),
                              ),
                              Text(
                                AppLocale.tr(
                                  'Pilih wilayah & kategori wisata Sumatera Barat',
                                  'Choose West Sumatra region & category',
                                ),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (hasAnyFilter)
                          TextButton(
                            onPressed: () {
                              setState(() {
                                _tempRegion = 'ALL';
                                _tempCategory = 'ALL';
                                _regionQuery = '';
                                _regionSearchCtrl.clear();
                              });
                            },
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.terracotta,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Text(
                              AppLocale.tr('Reset', 'Reset'),
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              border: Border.all(color: AppColors.warmBorder),
                            ),
                            child: const Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, thickness: 1, color: AppColors.warmBorder),

              // Konten scroll: Dropdown Wilayah + Grid Kategori
              Flexible(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // BAGIAN 1: WILAYAH / DAERAH (Searchable Dropdown)
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              AppLocale.tr('Wilayah / Daerah', 'Region / Regency'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            AppLocale.tr('19 Kab/Kota Sumbar', '19 Regencies'),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      // Kotak Dropdown Wilayah
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: _dropdownOpen || _tempRegion != 'ALL'
                                ? AppColors.forest
                                : AppColors.warmBorder,
                            width: _dropdownOpen || _tempRegion != 'ALL'
                                ? 1.4
                                : 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.ink.withValues(alpha: 0.03),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            InkWell(
                              onTap: _toggleDropdown,
                              borderRadius: BorderRadius.circular(16),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 34,
                                      height: 34,
                                      decoration: BoxDecoration(
                                        color: _tempRegion != 'ALL'
                                            ? AppColors.forest
                                            : AppColors.sage,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(
                                        Icons.location_on_rounded,
                                        size: 18,
                                        color: _tempRegion != 'ALL'
                                            ? Colors.white
                                            : AppColors.forest,
                                      ),
                                    ),
                                    const SizedBox(width: 11),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            selectedRegionLabel,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w800,
                                              color: AppColors.ink,
                                            ),
                                          ),
                                          const SizedBox(height: 1),
                                          Text(
                                            _tempRegion == 'ALL'
                                                ? AppLocale.tr(
                                                    'Menampilkan seluruh daerah • $selectedRegionCount destinasi',
                                                    'Showing all regions • $selectedRegionCount places',
                                                  )
                                                : '$selectedRegionCount ${AppLocale.tr('destinasi tersedia', 'places available')}',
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
                                    RotationTransition(
                                      turns: _dropdownTurnAnim,
                                      child: const Icon(
                                        Icons.keyboard_arrow_down_rounded,
                                        size: 22,
                                        color: AppColors.forest,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            // Panel Dropdown Halus dengan Pencarian Cepat
                            ClipRect(
                              child: SizeTransition(
                                sizeFactor: _dropdownSizeAnim,
                                axisAlignment: -1.0,
                                child: FadeTransition(
                                  opacity: _dropdownSizeAnim,
                                  child: Column(
                                    children: [
                                      const Divider(
                                        height: 1,
                                        color: AppColors.warmBorder,
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          12,
                                          10,
                                          12,
                                          8,
                                        ),
                                        child: Container(
                                          height: 38,
                                          decoration: BoxDecoration(
                                            color: AppColors.creamSubtle,
                                            borderRadius:
                                                BorderRadius.circular(11),
                                            border: Border.all(
                                              color: AppColors.warmBorder,
                                            ),
                                          ),
                                          child: TextField(
                                            controller: _regionSearchCtrl,
                                            onChanged: (v) => setState(
                                              () => _regionQuery = v,
                                            ),
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              color: AppColors.ink,
                                            ),
                                            decoration: InputDecoration(
                                              hintText: AppLocale.tr(
                                                'Cari kabupaten / kota...',
                                                'Search regency / city...',
                                              ),
                                              hintStyle: const TextStyle(
                                                fontSize: 12,
                                                color: AppColors.muted,
                                              ),
                                              prefixIcon: const Icon(
                                                Icons.search_rounded,
                                                size: 17,
                                                color: AppColors.muted,
                                              ),
                                              suffixIcon: _regionQuery.isNotEmpty
                                                  ? IconButton(
                                                      onPressed: () {
                                                        _regionSearchCtrl
                                                            .clear();
                                                        setState(
                                                          () =>
                                                              _regionQuery = '',
                                                        );
                                                      },
                                                      icon: const Icon(
                                                        Icons.close_rounded,
                                                        size: 15,
                                                        color: AppColors.muted,
                                                      ),
                                                    )
                                                  : null,
                                              border: InputBorder.none,
                                              contentPadding:
                                                  const EdgeInsets.symmetric(
                                                vertical: 9,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxHeight: 210,
                                        ),
                                        child: _filteredRegions.isEmpty
                                            ? Padding(
                                                padding: const EdgeInsets.all(16),
                                                child: Text(
                                                  AppLocale.tr(
                                                    'Daerah "$_regionQuery" tidak ditemukan.',
                                                    'Region "$_regionQuery" not found.',
                                                  ),
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    color: AppColors.muted,
                                                  ),
                                                ),
                                              )
                                            : ListView.separated(
                                                shrinkWrap: true,
                                                padding:
                                                    const EdgeInsets.fromLTRB(
                                                  8,
                                                  0,
                                                  8,
                                                  10,
                                                ),
                                                itemCount:
                                                    _filteredRegions.length,
                                                separatorBuilder: (_, __) =>
                                                    const SizedBox(height: 2),
                                                itemBuilder: (_, index) {
                                                  final reg =
                                                      _filteredRegions[index];
                                                  final isSelected =
                                                      _tempRegion == reg.key;
                                                  final count =
                                                      _regionCounts[reg.key] ??
                                                          0;
                                                  return Material(
                                                    color: isSelected
                                                        ? AppColors.sage
                                                        : Colors.transparent,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      11,
                                                    ),
                                                    child: InkWell(
                                                      onTap: () =>
                                                          _selectRegion(
                                                        reg.key,
                                                      ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        11,
                                                      ),
                                                      child: Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          horizontal: 10,
                                                          vertical: 9,
                                                        ),
                                                        child: Row(
                                                          children: [
                                                            Expanded(
                                                              child: Text(
                                                                reg.key == 'ALL'
                                                                    ? AppLocale.tr(
                                                                        'Semua Daerah',
                                                                        'All Regions',
                                                                      )
                                                                    : reg.label,
                                                                maxLines: 1,
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                                style:
                                                                    TextStyle(
                                                                  fontSize: 13,
                                                                  fontWeight:
                                                                      isSelected
                                                                          ? FontWeight
                                                                              .w800
                                                                          : FontWeight
                                                                              .w600,
                                                                  color: isSelected
                                                                      ? AppColors
                                                                          .forest
                                                                      : AppColors
                                                                          .ink,
                                                                ),
                                                              ),
                                                            ),
                                                            const SizedBox(
                                                              width: 8,
                                                            ),
                                                            Container(
                                                              padding:
                                                                  const EdgeInsets
                                                                      .symmetric(
                                                                horizontal: 7,
                                                                vertical: 2.5,
                                                              ),
                                                              decoration:
                                                                  BoxDecoration(
                                                                color: count > 0
                                                                    ? (isSelected
                                                                        ? AppColors
                                                                            .forest
                                                                        : AppColors
                                                                            .creamSubtle)
                                                                    : Colors
                                                                        .transparent,
                                                                borderRadius:
                                                                    BorderRadius
                                                                        .circular(
                                                                  999,
                                                                ),
                                                              ),
                                                              child: Text(
                                                                count > 0
                                                                    ? '$count lokasi'
                                                                    : AppLocale.tr(
                                                                        'Segera',
                                                                        'Soon',
                                                                      ),
                                                                style:
                                                                    TextStyle(
                                                                  fontSize: 10.5,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700,
                                                                  color: count >
                                                                          0
                                                                      ? (isSelected
                                                                          ? Colors
                                                                              .white
                                                                          : AppColors
                                                                              .forest)
                                                                      : AppColors
                                                                          .muted,
                                                                ),
                                                              ),
                                                            ),
                                                            if (isSelected) ...[
                                                              const SizedBox(
                                                                width: 6,
                                                              ),
                                                              const Icon(
                                                                Icons
                                                                    .check_circle_rounded,
                                                                size: 17,
                                                                color: AppColors
                                                                    .forest,
                                                              ),
                                                            ],
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                  );
                                                },
                                              ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 20),

                      // BAGIAN 2: KATEGORI WISATA (Grid 2 Kolom Simetris)
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              AppLocale.tr('Kategori Wisata', 'Tourism Category'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            AppLocale.tr(
                              'Selaras Peta WISGO',
                              'Synced with Map',
                            ),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      LayoutBuilder(
                        builder: (context, constraints) {
                          const spacing = 10.0;
                          final itemWidth =
                              (constraints.maxWidth - spacing) / 2;
                          return Wrap(
                            spacing: spacing,
                            runSpacing: spacing,
                            children: kWisgoFilterCategories.map((cat) {
                              final selected = _tempCategory == cat.key;
                              return SizedBox(
                                width: itemWidth,
                                child: Material(
                                  color: selected
                                      ? AppColors.sage
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(14),
                                  child: InkWell(
                                    onTap: () => setState(
                                      () => _tempCategory = cat.key,
                                    ),
                                    borderRadius: BorderRadius.circular(14),
                                    child: AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 160),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 11,
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                          color: selected
                                              ? AppColors.forest
                                              : AppColors.warmBorder,
                                          width: selected ? 1.5 : 1,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 28,
                                            height: 28,
                                            alignment: Alignment.center,
                                            decoration: BoxDecoration(
                                              color: selected
                                                  ? Colors.white
                                                  : AppColors.creamSubtle,
                                              borderRadius:
                                                  BorderRadius.circular(9),
                                            ),
                                            child: cat.pinAsset != null
                                                ? Image.asset(
                                                    cat.pinAsset!,
                                                    width: 18,
                                                    height: 18,
                                                    fit: BoxFit.contain,
                                                    errorBuilder:
                                                        (_, __, ___) => Icon(
                                                      cat.fallbackIcon,
                                                      size: 15,
                                                      color: AppColors.forest,
                                                    ),
                                                  )
                                                : Icon(
                                                    cat.fallbackIcon,
                                                    size: 16,
                                                    color: AppColors.forest,
                                                  ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              cat.localizedLabel,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: selected
                                                    ? FontWeight.w800
                                                    : FontWeight.w700,
                                                color: selected
                                                    ? AppColors.forest
                                                    : AppColors.ink,
                                              ),
                                            ),
                                          ),
                                          if (selected)
                                            const Icon(
                                              Icons.check_circle_rounded,
                                              size: 16,
                                              color: AppColors.forest,
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),

              // Footer Aksi Terpadu (Terapkan Filter + Preview Jumlah Destinasi)
              Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(
                    top: BorderSide(color: AppColors.warmBorder),
                  ),
                ),
                child: SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppColors.forest, AppColors.brush],
                      ),
                      borderRadius: BorderRadius.circular(15),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.forest.withValues(alpha: 0.24),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(
                          context,
                          WisgoDestinationFilterResult(
                            region: _tempRegion,
                            category: _tempCategory,
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                      child: Text(
                        AppLocale.tr(
                          'Tampilkan $matchingCount Destinasi',
                          'Show $matchingCount Destinations',
                        ),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WisgoSortBottomSheet extends StatelessWidget {
  final String currentSortMode;

  const _WisgoSortBottomSheet({required this.currentSortMode});

  @override
  Widget build(BuildContext context) {
    final options = [
      (
        mode: 'default',
        icon: Icons.auto_awesome_rounded,
        title: AppLocale.tr('Rekomendasi Utama', 'Top Recommendations'),
        subtitle: AppLocale.tr(
          'Destinasi pilihan terbaik Sumatera Barat',
          'Curated highlights of West Sumatra',
        ),
      ),
      (
        mode: 'distance',
        icon: Icons.near_me_rounded,
        title: AppLocale.tr('Jarak Terdekat (GPS)', 'Nearest Distance (GPS)'),
        subtitle: AppLocale.tr(
          'Urutkan dari lokasi paling dekat denganmu',
          'Sorted closest to your current location',
        ),
      ),
      (
        mode: 'rating',
        icon: Icons.star_rounded,
        title: AppLocale.tr('Rating Tertinggi', 'Highest Rated'),
        subtitle: AppLocale.tr(
          'Berdasarkan ulasan bintang wisatawan terverifikasi',
          'Based on verified traveler ratings',
        ),
      ),
      (
        mode: 'name',
        icon: Icons.sort_by_alpha_rounded,
        title: AppLocale.tr('Nama Destinasi (A–Z)', 'Destination Name (A–Z)'),
        subtitle: AppLocale.tr(
          'Urut abjad untuk pencarian lebih cepat',
          'Alphabetical order for quick browsing',
        ),
      ),
    ];

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header terpisah bersih
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 14, 12),
              child: Column(
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.warmBorder,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: AppColors.sage,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.swap_vert_rounded,
                          size: 20,
                          color: AppColors.forest,
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppLocale.tr(
                                'Urutkan Destinasi',
                                'Sort Destinations',
                              ),
                              style: const TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                                letterSpacing: -0.2,
                              ),
                            ),
                            Text(
                              AppLocale.tr(
                                'Atur urutan tampilan daftar wisata',
                                'Choose how destinations are ordered',
                              ),
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(color: AppColors.warmBorder),
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1, thickness: 1, color: AppColors.warmBorder),

            // Daftar opsi urutan
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: options.map((opt) {
                  final selected = currentSortMode == opt.mode;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: Material(
                      color: selected ? AppColors.sage : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        onTap: () => Navigator.pop(context, opt.mode),
                        borderRadius: BorderRadius.circular(16),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: selected
                                  ? AppColors.forest
                                  : AppColors.warmBorder,
                              width: selected ? 1.5 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: selected
                                      ? AppColors.forest
                                      : AppColors.creamSubtle,
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: Icon(
                                  opt.icon,
                                  size: 19,
                                  color: selected
                                      ? Colors.white
                                      : AppColors.forest,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      opt.title,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                        color: selected
                                            ? AppColors.forest
                                            : AppColors.ink,
                                      ),
                                    ),
                                    const SizedBox(height: 1.5),
                                    Text(
                                      opt.subtitle,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: AppColors.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              selected
                                  ? const Icon(
                                      Icons.check_circle_rounded,
                                      size: 21,
                                      color: AppColors.forest,
                                    )
                                  : Container(
                                      width: 20,
                                      height: 20,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: AppColors.warmBorder,
                                          width: 1.5,
                                        ),
                                      ),
                                    ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
