import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/app_colors.dart';

/// Kontroler bahasa aplikasi global (Bahasa Indonesia 'id' & English 'en')
/// dengan persistensi otomatis ke SharedPreferences dan kamus label baku.
class AppLocale {
  AppLocale._();

  static const String _prefsKey = 'wisgo_app_locale_v1';
  static final ValueNotifier<String> notifier = ValueNotifier<String>('id');

  static String get code => notifier.value;
  static bool get isEn => notifier.value == 'en';

  /// Memuat preferensi bahasa tersimpan dari perangkat saat startup aplikasi.
  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefsKey);
      if (saved == 'en' || saved == 'id') {
        notifier.value = saved!;
      }
    } catch (_) {
      // Aman saat berjalan di lingkungan unit test tanpa plugin prefs
    }
  }

  static void setLocale(String langCode) {
    final normalized = langCode == 'en' ? 'en' : 'id';
    if (notifier.value != normalized) {
      notifier.value = normalized;
    }
    unawaited(_persist(normalized));
  }

  static Future<void> _persist(String normalized) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, normalized);
    } catch (_) {
      // Abaikan jika penyimpanan lokal sedang tidak tersedia
    }
  }

  static void toggle() {
    setLocale(isEn ? 'id' : 'en');
  }

  /// Helper terjemahan ringkas ID / EN.
  static String tr(String idText, String enText) => isEn ? enText : idText;

  /// Terjemahan kamus kategori destinasi wisata Sumatera Barat.
  static String translateCategory(String raw) {
    final trimmed = raw.trim();
    if (!isEn || trimmed.isEmpty) return trimmed;
    switch (trimmed.toLowerCase()) {
      case 'semua':
      case 'all':
        return 'All';
      case 'alam':
        return 'Nature';
      case 'alam & geopark':
      case 'alam dan geopark':
        return 'Nature & Geopark';
      case 'budaya':
        return 'Culture';
      case 'budaya & sejarah':
      case 'budaya dan sejarah':
        return 'Culture & Heritage';
      case 'kuliner':
      case 'kuliner minang':
        return 'Culinary';
      case 'pantai':
      case 'pantai & bahari':
      case 'pantai dan bahari':
      case 'bahari':
        return 'Beach & Marine';
      case 'desa wisata':
        return 'Tourism Village';
      case 'air terjun':
        return 'Waterfall';
      case 'danau':
      case 'danau & lembah':
        return 'Lake & Valley';
      case 'gunung':
      case 'gunung & pendakian':
      case 'pendakian':
        return 'Mountain & Hiking';
      case 'religi':
      case 'wisata religi':
        return 'Religious';
      case 'belanja':
      case 'belanja & oleh-oleh':
      case 'oleh-oleh':
        return 'Shopping & Souvenirs';
      case 'rekreasi':
      case 'rekreasi & keluarga':
        return 'Family & Leisure';
      case 'hidden gem':
        return 'Hidden Gem';
      default:
        return trimmed;
    }
  }

  /// Terjemahan tingkat keramaian destinasi.
  static String translateCrowdLevel(String raw) {
    final trimmed = raw.trim();
    if (!isEn || trimmed.isEmpty) return trimmed;
    switch (trimmed.toLowerCase()) {
      case 'sepi':
      case 'lengang':
        return 'Quiet';
      case 'sedang':
      case 'normal':
        return 'Moderate';
      case 'ramai':
        return 'Busy';
      case 'sangat ramai':
      case 'padat':
        return 'Very Busy';
      case 'tutup':
      case 'ditutup':
        return 'Closed';
      default:
        return trimmed;
    }
  }

  /// Terjemahan tingkat kesulitan medan / trekking.
  static String translateDifficulty(String raw) {
    final trimmed = raw.trim();
    if (!isEn || trimmed.isEmpty) return trimmed;
    switch (trimmed.toLowerCase()) {
      case 'mudah':
      case 'ringan':
      case 'ramah pemula':
        return 'Easy';
      case 'sedang':
      case 'menengah':
        return 'Moderate';
      case 'menantang':
      case 'sulit':
      case 'berat':
        return 'Challenging';
      case 'ekstrem':
        return 'Extreme';
      default:
        return trimmed;
    }
  }

  /// Terjemahan status umum (cuaca, bencana, moderasi, ketersediaan, tiket).
  static String translateStatus(String raw) {
    final trimmed = raw.trim();
    if (!isEn || trimmed.isEmpty) return trimmed;
    switch (trimmed.toLowerCase()) {
      case 'aman':
        return 'Safe';
      case 'normal':
        return 'Normal';
      case 'waspada':
        return 'Caution';
      case 'waspada hujan':
        return 'Rain Caution';
      case 'siaga':
        return 'Alert';
      case 'siaga cuaca ekstrem':
        return 'Severe Weather Alert';
      case 'awas':
      case 'awas tutup total':
        return 'Warning (Closed)';
      case 'tersedia':
        return 'Available';
      case 'penuh':
        return 'Full';
      case 'terverifikasi':
      case 'verified':
        return 'Verified';
      case 'menunggu':
      case 'menunggu verifikasi':
      case 'pending':
        return 'Pending';
      case 'disetujui':
      case 'approved':
        return 'Approved';
      case 'ditolak':
      case 'rejected':
        return 'Rejected';
      case 'ditutup':
      case 'tutup':
      case 'closed':
        return 'Closed';
      case 'buka':
      case 'terbuka':
      case 'open':
        return 'Open';
      case 'aktif':
      case 'active':
        return 'Active';
      case 'selesai':
      case 'completed':
        return 'Completed';
      case 'dibatalkan':
      case 'cancelled':
        return 'Cancelled';
      default:
        return trimmed;
    }
  }

  /// Terjemahan kekuatan sinyal seluler destinasi.
  static String translateSignalStrength(String raw) {
    final trimmed = raw.trim();
    if (!isEn || trimmed.isEmpty) return trimmed;
    final low = trimmed.toLowerCase();
    if (low.contains('blank spot') || low.contains('tidak ada sinyal') || low.contains('tanpa sinyal')) {
      return 'No Signal (Blank Spot)';
    }
    if (low.contains('lemah') || low.contains('terbatas') || low.contains('minim')) {
      return 'Weak / Limited Signal';
    }
    if (low.contains('sedang') || low.contains('cukup')) {
      return 'Moderate Signal (3G/4G)';
    }
    if (low.contains('kuat') || low.contains('stabil') || low.contains('penuh') || low.contains('lancar')) {
      return 'Strong Signal (4G/5G)';
    }
    return trimmed;
  }

  /// Terjemahan akses kendaraan standar destinasi.
  static String translateVehicleAccess(String raw) {
    final trimmed = raw.trim();
    if (!isEn || trimmed.isEmpty) return trimmed;
    final low = trimmed.toLowerCase();
    if (low.contains('bus') && (low.contains('mobil') || low.contains('motor'))) {
      return 'Tour Bus, Car & Motorcycle';
    }
    if (low.contains('bus')) return 'Tour Bus Accessible';
    if (low.contains('4x4') || low.contains('offroad') || low.contains('trail')) {
      return '4x4 / Trail Vehicle Only';
    }
    if (low.contains('mobil') && low.contains('motor')) {
      return 'Car & Motorcycle';
    }
    if (low.contains('motor')) return 'Motorcycle Only';
    if (low.contains('kapal') || low.contains('perahu') || low.contains('boat')) {
      return 'Boat / Sea Access';
    }
    if (low.contains('jalan kaki') || low.contains('trekking')) {
      return 'On Foot / Trekking';
    }
    return trimmed;
  }

  /// Terjemahan nama fasilitas baku destinasi.
  static String translateFacility(String raw) {
    final trimmed = raw.trim();
    if (!isEn || trimmed.isEmpty) return trimmed;
    switch (trimmed.toLowerCase()) {
      case 'parkir':
      case 'area parkir':
      case 'parkir luas':
        return 'Parking Area';
      case 'toilet':
      case 'toilet umum':
      case 'toilet bersih':
        return 'Restroom';
      case 'musholla':
      case 'mushala':
      case 'masjid':
        return 'Prayer Room';
      case 'gazebo':
      case 'pondok santai':
        return 'Gazebo';
      case 'warung':
      case 'kuliner':
      case 'warung makan':
      case 'kafe':
        return 'Food & Drinks';
      case 'spot foto':
        return 'Photo Spot';
      case 'pemandu':
      case 'pemandu lokal':
        return 'Local Guide';
      case 'loket':
      case 'loket tiket':
        return 'Ticket Counter';
      case 'jalur trekking':
      case 'trekking':
        return 'Trekking Trail';
      case 'kapal':
      case 'perahu':
      case 'dermaga':
        return 'Boat / Pier';
      case 'rakit':
        return 'Raft';
      case 'air panas':
        return 'Hot Spring';
      case 'sewa baju adat':
      case 'baju adat':
        return 'Traditional Attire Rental';
      case 'rumah gadang':
        return 'Rumah Gadang';
      case 'penginapan':
      case 'homestay':
        return 'Homestay';
      default:
        return trimmed;
    }
  }

  /// Terjemahan tingkat keparahan/peringatan berita & jalur rawan.
  static String translateSeverity(String raw) {
    final trimmed = raw.trim();
    if (!isEn || trimmed.isEmpty) return trimmed;
    switch (trimmed.toLowerCase()) {
      case 'darurat':
      case 'kritis':
        return 'EMERGENCY';
      case 'awas':
      case 'awas tutup total':
        return 'WARNING (CLOSED)';
      case 'siaga':
      case 'siaga hujan':
        return 'ALERT';
      case 'waspada':
        return 'CAUTION';
      case 'info':
      case 'informasi':
        return 'INFO';
      case 'normal':
      case 'aman':
      case 'kondusif':
        return 'SAFE';
      default:
        return translateStatus(trimmed);
    }
  }
}

/// Tombol pil pilihan bahasa ID | EN yang ringkas dan serasi dengan tema WISGO.
class LanguageTogglePill extends StatelessWidget {
  final bool compact;

  const LanguageTogglePill({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLocale.notifier,
      builder: (context, lang, _) {
        final isEn = lang == 'en';
        return Container(
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            color: AppColors.creamSubtle,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.warmBorder),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _LangSegment(
                label: 'ID',
                selected: !isEn,
                compact: compact,
                onTap: () => AppLocale.setLocale('id'),
              ),
              _LangSegment(
                label: 'EN',
                selected: isEn,
                compact: compact,
                onTap: () => AppLocale.setLocale('en'),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LangSegment extends StatelessWidget {
  final String label;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  const _LangSegment({
    required this.label,
    required this.selected,
    required this.compact,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 11,
          vertical: compact ? 4 : 5.5,
        ),
        decoration: BoxDecoration(
          color: selected ? AppColors.forest : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: compact ? 10.5 : 11,
            fontWeight: FontWeight.w800,
            color: selected ? AppColors.cream : AppColors.muted,
          ),
        ),
      ),
    );
  }
}
