import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Auto-mapper terpusat: Nama Fasilitas -> Aset Ikon 3D Clay (`ikon-fasilitas/fac_*.png`).
/// Digunakan seragam di Kartu Destinasi Beranda, Form Usul Wisata,
/// Modal Detail Fasilitas, dan Halaman Detail Wisata.
String? resolveFacilityIconAsset(String facilityName) {
  final f = facilityName.toLowerCase();
  if (f.contains('parkir')) return 'assets/images/ikon-fasilitas/fac_parkir.png';
  if (f.contains('toilet') || f.contains('bilas') || f.contains('kamar ganti')) {
    return 'assets/images/ikon-fasilitas/fac_toilet.png';
  }
  if (f.contains('musholla') || f.contains('musala') || f.contains('masjid')) {
    return 'assets/images/ikon-fasilitas/fac_musholla.png';
  }
  if (f.contains('baju adat') ||
      f.contains('sewa baju') ||
      f.contains('pakaian adat') ||
      f.contains('suntiang')) {
    return 'assets/images/ikon-fasilitas/fac_bajuadat.png';
  }
  if (f.contains('kuliner') ||
      f.contains('warung') ||
      f.contains('makan') ||
      f.contains('kopi') ||
      f.contains('umkm')) {
    return 'assets/images/ikon-fasilitas/fac_kuliner.png';
  }
  if (f.contains('gazebo') || f.contains('pondok') || f.contains('lesehan')) {
    return 'assets/images/ikon-fasilitas/fac_gazebo.png';
  }
  if (f.contains('trekking') ||
      f.contains('jalur') ||
      f.contains('hutan') ||
      f.contains('pendakian')) {
    return 'assets/images/ikon-fasilitas/fac_trekking.png';
  }
  if (f.contains('pemandu') || f.contains('guide')) {
    return 'assets/images/ikon-fasilitas/fac_pemandu.png';
  }
  if (f.contains('foto') ||
      f.contains('spot') ||
      f.contains('gardu') ||
      f.contains('pandang')) {
    return 'assets/images/ikon-fasilitas/fac_foto.png';
  }
  if (f.contains('rakit') || f.contains('bambu') || f.contains('sampan')) {
    return 'assets/images/ikon-fasilitas/fac_rakit.png';
  }
  if (f.contains('kapal') || f.contains('dermaga') || f.contains('perahu')) {
    return 'assets/images/ikon-fasilitas/fac_kapal.png';
  }
  if (f.contains('air panas') || f.contains('pemandian')) {
    return 'assets/images/ikon-fasilitas/fac_airpanas.png';
  }
  if (f.contains('rumah gadang') || f.contains('cagar') || f.contains('kuno')) {
    return 'assets/images/ikon-fasilitas/fac_rumahgadang.png';
  }
  if (f.contains('loket') || f.contains('karcis') || f.contains('tiket')) {
    return 'assets/images/ikon-fasilitas/fac_loket.png';
  }
  return null;
}

/// Auto-mapper kategori wisata alam (untuk chip Kategori di Form Usul Wisata)
String resolveNatureCategoryAsset(String categoryName) {
  final c = categoryName.toLowerCase();
  if (c.contains('air terjun') || c.contains('sungai') || c.contains('danau')) {
    return 'assets/images/ikon-peta/pin_airterjun.png';
  }
  if (c.contains('pantai') || c.contains('pulau') || c.contains('bahari')) {
    return 'assets/images/ikon-peta/pin_pantai.png';
  }
  return 'assets/images/ikon-peta/pin_gunung.png';
}

/// Widget Ikon Fasilitas 3D Clay WISGO dengan fallback otomatis ke ikon Material
class WisgoFacilityIcon extends StatelessWidget {
  const WisgoFacilityIcon({
    super.key,
    required this.facilityName,
    this.size = 18,
    this.fallbackIcon,
    this.fallbackColor = AppColors.forest,
  });

  final String facilityName;
  final double size;
  final IconData? fallbackIcon;
  final Color fallbackColor;

  IconData _defaultFallback() {
    if (fallbackIcon != null) return fallbackIcon!;
    final f = facilityName.toLowerCase();
    if (f.contains('parkir')) return Icons.local_parking_rounded;
    if (f.contains('toilet') || f.contains('bilas')) return Icons.wc_rounded;
    if (f.contains('musholla') || f.contains('musala') || f.contains('masjid')) {
      return Icons.mosque_rounded;
    }
    if (f.contains('baju adat') || f.contains('sewa baju')) {
      return Icons.checkroom_rounded;
    }
    if (f.contains('kuliner') || f.contains('warung') || f.contains('makan')) {
      return Icons.restaurant_rounded;
    }
    if (f.contains('gazebo') || f.contains('pondok')) return Icons.deck_rounded;
    if (f.contains('trekking') || f.contains('jalur')) {
      return Icons.hiking_rounded;
    }
    if (f.contains('pemandu') || f.contains('guide')) {
      return Icons.support_agent_rounded;
    }
    if (f.contains('foto') || f.contains('spot')) {
      return Icons.camera_alt_rounded;
    }
    if (f.contains('rakit') || f.contains('perahu') || f.contains('kapal') || f.contains('dermaga')) {
      return Icons.directions_boat_rounded;
    }
    if (f.contains('air panas')) return Icons.hot_tub_rounded;
    if (f.contains('rumah gadang')) return Icons.account_balance_rounded;
    if (f.contains('tiket') || f.contains('loket') || f.contains('karcis')) {
      return Icons.confirmation_number_rounded;
    }
    return Icons.check_circle_outline_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final asset = resolveFacilityIconAsset(facilityName);
    if (asset == null) {
      return Icon(_defaultFallback(), size: size * 0.82, color: fallbackColor);
    }
    return Image.asset(
      asset,
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, __, ___) =>
          Icon(_defaultFallback(), size: size * 0.82, color: fallbackColor), cacheWidth: 800);
  }
}
