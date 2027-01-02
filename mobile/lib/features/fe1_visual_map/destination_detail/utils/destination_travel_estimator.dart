import 'package:flutter/material.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/theme/app_colors.dart';
import '../../models/destination_model.dart';

class VehicleTravelEstimate {
  final String mode;
  final String durationLabel;
  final String note;
  final IconData icon;
  final Color accent;
  final bool isFinalLeg;

  const VehicleTravelEstimate({
    required this.mode,
    required this.durationLabel,
    required this.note,
    required this.icon,
    required this.accent,
    this.isFinalLeg = false,
  });
}

/// Ekstrak angka jarak (km) dari string `distanceKm` dengan fallback angka numerik.
double parseDestinationDistanceKm(
  String rawDistanceKm, {
  double fallbackDistanceKm = 0.0,
}) {
  final match = RegExp(r'(\d+(?:[.,]\d+)?)').firstMatch(rawDistanceKm);
  if (match != null) {
    final parsed = double.tryParse(match.group(1)!.replaceAll(',', '.'));
    if (parsed != null && parsed > 0) return parsed;
  }
  return fallbackDistanceKm > 0 ? fallbackDistanceKm : 0.0;
}

/// Format total menit estimasi perjalanan (di-clamp 5..720 menit) sesuai bahasa aktif.
String formatEstimatedMinutes(int totalMinutes) {
  final clamped = totalMinutes.clamp(5, 720);
  final hours = clamped ~/ 60;
  final mins = clamped % 60;
  if (hours == 0) return AppLocale.tr('± $mins mnt', '± $mins min');
  if (mins == 0) return AppLocale.tr('± $hours jam', '± $hours hr');
  return AppLocale.tr('± ${hours}j ${mins}m', '± ${hours}h ${mins}m');
}

/// Hitung daftar moda kendaraan & estimasi durasi perjalanan dari indikator medan.
List<VehicleTravelEstimate> resolveVehicleEstimates({
  required DestinationModel destination,
  required MedanIndicatorModel medan,
  double fallbackDistanceKm = 0.0,
}) {
  final distKm = parseDestinationDistanceKm(
    destination.distanceKm,
    fallbackDistanceKm: fallbackDistanceKm,
  );
  final raw = medan.vehicleAccess.trim().toLowerCase();
  if (raw.isEmpty || raw == '-') return const [];

  final allowMotor = raw.contains('motor');
  final allowMobil = raw.contains('mobil');
  final allowMinibus = raw.contains('minibus') || raw.contains('hiace');
  final allowBus = raw.contains('bus');
  final allowWalk = raw.contains('jalan kaki') || raw.contains('trekking');
  final allowBoat =
      raw.contains('perahu') || raw.contains('boat') || raw.contains('kapal');

  final list = <VehicleTravelEstimate>[];

  if (allowMotor) {
    final duration = distKm > 0
        ? formatEstimatedMinutes((distKm / 46.0 * 60).round().clamp(10, 600))
        : '-';
    list.add(
      VehicleTravelEstimate(
        mode: AppLocale.tr('Motor', 'Motorcycle'),
        durationLabel: duration,
        note: AppLocale.tr('Akses roda dua', 'Motorcycle access'),
        icon: Icons.two_wheeler_rounded,
        accent: AppColors.forest,
      ),
    );
  }

  if (allowMobil) {
    final duration = distKm > 0
        ? formatEstimatedMinutes((distKm / 40.0 * 60).round().clamp(12, 660))
        : '-';
    list.add(
      VehicleTravelEstimate(
        mode: AppLocale.tr('Mobil Pribadi', 'Private Car'),
        durationLabel: duration,
        note: AppLocale.tr('Akses mobil pribadi', 'Private car access'),
        icon: Icons.directions_car_rounded,
        accent: AppColors.info,
      ),
    );
  }

  if (allowMinibus) {
    final duration = distKm > 0
        ? formatEstimatedMinutes((distKm / 36.0 * 60).round().clamp(15, 700))
        : '-';
    list.add(
      VehicleTravelEstimate(
        mode: AppLocale.tr('Minibus / HiAce', 'Minibus / Van'),
        durationLabel: duration,
        note: AppLocale.tr('Akses minibus / rombongan', 'Minibus / group access'),
        icon: Icons.airport_shuttle_rounded,
        accent: AppColors.brush,
      ),
    );
  }

  if (allowBus) {
    final duration = distKm > 0
        ? formatEstimatedMinutes((distKm / 32.0 * 60).round().clamp(18, 720))
        : '-';
    list.add(
      VehicleTravelEstimate(
        mode: AppLocale.tr('Bus Pariwisata', 'Tour Bus'),
        durationLabel: duration,
        note: AppLocale.tr('Akses bus pariwisata', 'Tour bus access'),
        icon: Icons.directions_bus_rounded,
        accent: AppColors.brush,
      ),
    );
  }

  if (allowBoat) {
    list.add(
      VehicleTravelEstimate(
        mode: AppLocale.tr('Perahu / Boat', 'Boat / Ferry'),
        durationLabel: AppLocale.tr('Lanjutan', 'Continuing'),
        note: AppLocale.tr('Akses perahu / penyeberangan', 'Boat / crossing access'),
        icon: Icons.directions_boat_rounded,
        accent: AppColors.info,
        isFinalLeg: true,
      ),
    );
  }

  if (allowWalk) {
    final isDirectWalk = !allowMotor && !allowMobil && distKm > 0 && distKm <= 4.0;
    final walkLabel = isDirectWalk
        ? formatEstimatedMinutes((distKm / 4.0 * 60).round())
        : AppLocale.tr('Lanjutan', 'Trail leg');
    list.add(
      VehicleTravelEstimate(
        mode: AppLocale.tr('Jalan Kaki', 'On Foot'),
        durationLabel: walkLabel,
        note: AppLocale.tr('Akses jalan kaki / trekking', 'Walking / trekking access'),
        icon: Icons.directions_walk_rounded,
        accent: AppColors.terracotta,
        isFinalLeg: !isDirectWalk,
      ),
    );
  }

  // Jika pengusul mengisi teks kustom yang tidak cocok pola baku, tampilkan apa adanya
  if (list.isEmpty) {
    list.add(
      VehicleTravelEstimate(
        mode: medan.vehicleAccess.trim(),
        durationLabel: '-',
        note: AppLocale.tr('Sesuai catatan pengusul', 'As provided by contributor'),
        icon: Icons.directions_car_filled_outlined,
        accent: AppColors.forest,
      ),
    );
  }

  return list;
}
