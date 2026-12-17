import 'package:flutter/material.dart';
import 'package:rancakin_mobile/core/localization/app_locale.dart';
import '../../../../core/theme/app_colors.dart';

/// Terjemahan nama bulan & kata frekuensi jadwal acara budaya ke EN saat locale EN aktif.
String translateCulturalDate(String raw) {
  if (!AppLocale.isEn || raw.isEmpty) return raw;
  var result = raw;
  const replacements = <String, String>{
    'Januari': 'January',
    'Februari': 'February',
    'Maret': 'March',
    'Mei': 'May',
    'Juni': 'June',
    'Juli': 'July',
    'Agustus': 'August',
    'Oktober': 'October',
    'Desember': 'December',
    'Setiap': 'Every',
    'setiap': 'every',
  };
  replacements.forEach((id, en) {
    result = result.replaceAll(id, en);
  });
  return result;
}

/// Terjemahan badge kategori acara budaya ke EN saat locale EN aktif.
String translateCulturalBadge(String raw) {
  if (!AppLocale.isEn || raw.isEmpty) return raw;
  switch (raw.trim().toLowerCase()) {
    case 'festival adat resmi':
      return 'Official Cultural Festival';
    case 'kearifan lokal':
      return 'Local Wisdom';
    case 'pariwisata danau':
      return 'Lake Tourism';
    case 'warisan budaya nasional':
      return 'National Cultural Heritage';
    case 'upacara adat sakral':
      return 'Sacred Traditional Ceremony';
    case 'budaya minang':
      return 'Minang Culture';
    default:
      return AppLocale.translateCategory(raw);
  }
}

/// Helper memetakan ID acara budaya ke foto asli lokal Sumatera Barat
/// agar tampilan kalender selalu nyata, tajam, dan tidak bergantung jaringan.
String resolveCulturalEventAsset(String? eventId) {
  switch (eventId) {
    case 'ev_harau':
      return 'assets/images/gambar_asli/03_lembah_harau_sarasah_bunta.jpg';
    case 'ev_pacu_jawi':
      return 'assets/images/gambar_asli/07_nagari_tuo_pariangan.jpg';
    case 'ev_maninjau':
      return 'assets/images/gambar_asli/10_danau_maninjau_kelok_44.jpg';
    case 'ev_tabuik':
      return 'assets/images/gambar_asli/16_taplau_pantai_padang.jpg';
    case 'ev_batagak':
      return 'assets/images/gambar_asli/09_istano_basa_pagaruyung.jpg';
    default:
      return 'assets/images/gambar_asli/03_lembah_harau_sarasah_bunta.jpg';
  }
}

/// Bottom sheet Kalender Acara Budaya Minang dengan foto lokal nyata,
/// filter agenda, toggle pengingat langsung, dan layout anti-overflow di 360px.
class CulturalCalendarSheet extends StatefulWidget {
  final List<Map<String, dynamic>> festivals;
  final Set<String> remindedIds;
  final void Function(Map<String, dynamic> event) onSelectEvent;
  final void Function(Map<String, dynamic> event)? onToggleReminder;

  const CulturalCalendarSheet({
    super.key,
    required this.festivals,
    required this.remindedIds,
    required this.onSelectEvent,
    this.onToggleReminder,
  });

  @override
  State<CulturalCalendarSheet> createState() => _CulturalCalendarSheetState();
}

class _CulturalCalendarSheetState extends State<CulturalCalendarSheet> {
  String _selectedFilter = 'Semua';

  List<Map<String, dynamic>> get _filteredFestivals {
    if (_selectedFilter == 'Pengingat Saya') {
      return widget.festivals
          .where((e) => widget.remindedIds.contains(e['id']))
          .toList();
    }
    if (_selectedFilter == 'Agenda Rutin') {
      return widget.festivals.where((e) {
        final date = (e['date'] as String? ?? '').toLowerCase();
        return date.contains('setiap') || date.contains('jadwal');
      }).toList();
    }
    if (_selectedFilter == 'Festival Besar') {
      return widget.festivals.where((e) {
        final date = (e['date'] as String? ?? '').toLowerCase();
        return !date.contains('setiap') && !date.contains('jadwal');
      }).toList();
    }
    return widget.festivals;
  }

  @override
  Widget build(BuildContext context) {
    final activeReminders = widget.festivals
        .where((e) => widget.remindedIds.contains(e['id']))
        .length;
    final items = _filteredFestivals;

    return Container(
      height: MediaQuery.of(context).size.height * 0.90,
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            // Drag Handle
            Container(
              width: 42,
              height: 4,
              margin: const EdgeInsets.only(top: 10, bottom: 8),
              decoration: BoxDecoration(
                color: AppColors.warmBorder,
                borderRadius: BorderRadius.circular(99),
              ),
            ),

            // Editorial Header
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 10, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.goldMinang.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                AppLocale.tr(
                                  'WARISAN & PERAYAAN NAGARI',
                                  'NAGARI HERITAGE & FESTIVALS',
                                ),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.9,
                                  color: AppColors.goldMinang,
                                ),
                              ),
                            ),
                            if (activeReminders > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.successBorder,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.notifications_active_rounded,
                                      size: 10,
                                      color: AppColors.success,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      AppLocale.tr(
                                        '$activeReminders Pengingat',
                                        '$activeReminders ${activeReminders == 1 ? 'Reminder' : 'Reminders'}',
                                      ),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.success,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          AppLocale.tr(
                            'Kalender Acara Budaya Minang',
                            'Minang Cultural Calendar',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          AppLocale.tr(
                            'Agenda resmi adat, festival nagari, dan tradisi Sumatera Barat',
                            'Official traditions, nagari festivals & West Sumatra heritage',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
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
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 22,
                      color: AppColors.muted,
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 40,
                      minHeight: 40,
                    ),
                    padding: EdgeInsets.zero,
                    tooltip: AppLocale.tr('Tutup', 'Close'),
                  ),
                ],
              ),
            ),

            // Filter Pills
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                children: [
                  _buildFilterChip('Semua', widget.festivals.length),
                  const SizedBox(width: 8),
                  _buildFilterChip('Festival Besar', null),
                  const SizedBox(width: 8),
                  _buildFilterChip('Agenda Rutin', null),
                  const SizedBox(width: 8),
                  _buildFilterChip('Pengingat Saya', activeReminders),
                ],
              ),
            ),
            const SizedBox(height: 10),
            const Divider(height: 1, color: AppColors.warmBorder),

            // Event List
            Expanded(
              child: items.isEmpty
                  ? _buildEmptyFilterState()
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                      itemCount: items.length,
                      itemBuilder: (context, idx) =>
                          _buildEventCard(items[idx]),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  String _filterLabel(String key) {
    switch (key) {
      case 'Semua':
        return AppLocale.tr('Semua', 'All');
      case 'Festival Besar':
        return AppLocale.tr('Festival Besar', 'Major Festivals');
      case 'Agenda Rutin':
        return AppLocale.tr('Agenda Rutin', 'Regular Events');
      case 'Pengingat Saya':
        return AppLocale.tr('Pengingat Saya', 'My Reminders');
      default:
        return key;
    }
  }

  Widget _buildFilterChip(String label, int? count) {
    final isSelected = _selectedFilter == label;
    return GestureDetector(
      onTap: () => setState(() => _selectedFilter = label),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.forest : Colors.white,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: isSelected ? AppColors.forest : AppColors.warmBorder,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _filterLabel(label),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: isSelected ? Colors.white : AppColors.ink,
              ),
            ),
            if (count != null && count > 0) ...[
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1),
                decoration: BoxDecoration(
                  color: isSelected
                      ? Colors.white.withValues(alpha: 0.22)
                      : AppColors.sage,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: isSelected ? Colors.white : AppColors.forest,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyFilterState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppColors.sage,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(
                Icons.notifications_none_rounded,
                color: AppColors.forest,
                size: 28,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              AppLocale.tr('Belum Ada Pengingat Acara', 'No Event Reminders Yet'),
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              AppLocale.tr(
                'Ketuk ikon lonceng pada kartu acara budaya untuk menyimpan jadwal pengingat.',
                'Tap the bell icon on any cultural event card to save a reminder.',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: AppColors.muted, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEventCard(Map<String, dynamic> ev) {
    final eventId = ev['id'] as String? ?? '';
    final isReminded = widget.remindedIds.contains(eventId);
    final badgeColor = Color(ev['badgeColor'] as int? ?? 0xFF5A3E85);
    final badgeBg = Color(ev['badgeBg'] as int? ?? 0xFFF3EDFA);
    final assetPath = resolveCulturalEventAsset(eventId);
    final dateText = translateCulturalDate(ev['date'] as String? ?? '-');
    final timeText = ev['time'] as String? ?? '';
    final venueText = ev['venue'] as String? ?? '';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isReminded
              ? AppColors.forest.withValues(alpha: 0.55)
              : AppColors.warmBorder.withValues(alpha: 0.9),
          width: isReminded ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => widget.onSelectEvent(ev),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Foto Banner Asli + Overlay Badge & Tanggal (Anti-Overflow)
              SizedBox(
                height: 126,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(
                      assetPath,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        color: AppColors.forest,
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.festival_rounded,
                          color: Colors.white54,
                          size: 36,
                        ),
                      ), cacheWidth: 800),
                    // Scrim atas & bawah agar teks selalu tajam terbaca
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.35),
                            Colors.black.withValues(alpha: 0.08),
                            Colors.black.withValues(alpha: 0.68),
                          ],
                          stops: const [0.0, 0.45, 1.0],
                        ),
                      ),
                    ),

                    // Baris Atas: Badge Kategori + Tombol Pengingat
                    Positioned(
                      top: 10,
                      left: 10,
                      right: 10,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: badgeBg.withValues(alpha: 0.94),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                translateCulturalBadge(
                                  ev['badge'] as String? ??
                                      AppLocale.tr('Budaya Minang', 'Minang Culture'),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: badgeColor,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: widget.onToggleReminder != null
                                ? () {
                                    widget.onToggleReminder!(ev);
                                    setState(() {});
                                  }
                                : () => widget.onSelectEvent(ev),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4.5,
                              ),
                              decoration: BoxDecoration(
                                color: isReminded
                                    ? AppColors.forest
                                    : Colors.black.withValues(alpha: 0.48),
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(
                                  color: isReminded
                                      ? Colors.white.withValues(alpha: 0.35)
                                      : Colors.white.withValues(alpha: 0.28),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    isReminded
                                        ? Icons.notifications_active_rounded
                                        : Icons.notifications_none_rounded,
                                    size: 12,
                                    color: Colors.white,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    isReminded
                                        ? AppLocale.tr('Pengingat Aktif', 'Reminder On')
                                        : AppLocale.tr('Ingatkan', 'Remind Me'),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Baris Bawah Foto: Jadwal Tanggal & Jam (Penuh & Rapi)
                    Positioned(
                      left: 10,
                      right: 10,
                      bottom: 10,
                      child: Row(
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.cream.withValues(alpha: 0.95),
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.calendar_month_rounded,
                                    size: 13,
                                    color: AppColors.forest,
                                  ),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      timeText.isNotEmpty
                                          ? '$dateText • $timeText'
                                          : dateText,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Konten Teks Kartu
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ev['title'] as String? ?? '',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on_rounded,
                          size: 14,
                          color: AppColors.terracotta,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            venueText.isNotEmpty
                                ? '${ev['location']} • $venueText'
                                : (ev['location'] as String? ?? ''),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Text(
                      ev['desc'] as String? ?? '',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 11),
                    const Divider(height: 1, color: AppColors.warmBorder),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Container(
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  color: AppColors.sage,
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: const Icon(
                                  Icons.public_rounded,
                                  size: 13,
                                  color: AppColors.forest,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  AppLocale.tr(
                                    'Terbuka untuk Umum • Rute Siap',
                                    'Open to Public • Route Ready',
                                  ),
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
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.forest,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                AppLocale.tr('Detail & Rute', 'Details & Route'),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 2),
                              const Icon(
                                Icons.chevron_right_rounded,
                                size: 15,
                                color: Colors.white,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
