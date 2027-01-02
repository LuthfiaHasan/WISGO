import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../models/gamification_model.dart';
import '../services/gamification_service.dart';

/// Dialog Check-In Auto-GPS (tanpa input manual Latitude/Longitude).
/// - Membaca GPS perangkat asli secara otomatis melalui `geolocator` dan langsung
///   mengirim ke `POST /api/v1/gamification/checkin` (validasi Haversine ≤ 200m di server).
/// - Khusus build debug (`kDebugMode`), menyediakan tombol cepat simulasi
///   `Simulasi Tiba di Lokasi (Dev)` & `Uji Luar Radius > 200m (Dev)` yang otomatis
///   hilang di build rilis produksi.
Future<CheckInResult?> showHybridGpsCheckInDialog(
  BuildContext context, {
  PassportSpotItem? initialSpot,
  bool lockSpot = false,
  Future<({double? latitude, double? longitude, String? error})> Function()?
      onFetchDeviceGps,
}) async {
  final service = GamificationService.instance;
  final spots = service.passportSpots;
  if (spots.isEmpty) return null;

  PassportSpotItem selectedSpot = initialSpot ??
      spots.firstWhere(
        (s) => !s.isCompleted,
        orElse: () => spots.first,
      );

  bool isSubmitting = false;
  String? gpsStatusNote;
  bool isGpsError = false;

  return showDialog<CheckInResult>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          Future<void> submitWithCoords(
            double lat,
            double lng, {
            double? accuracyMeters,
          }) async {
            final result = await service.submitCheckInToBackend(
              spot: selectedSpot,
              latitude: lat,
              longitude: lng,
              accuracyMeters: accuracyMeters,
            );
            if (!dialogCtx.mounted) return;
            if (!result.success) {
              setDialogState(() {
                isSubmitting = false;
                gpsStatusNote = result.message;
                isGpsError = true;
              });
              return;
            }
            Navigator.pop(dialogCtx, result);
          }

          Future<void> handleAutoGpsCheckIn() async {
            if (isSubmitting) return;
            setDialogState(() {
              isSubmitting = true;
              gpsStatusNote =
                  'Membaca GPS perangkat & memvalidasi radius ≤ ${selectedSpot.checkinRadiusM}m...';
              isGpsError = false;
            });

            final usedDeviceGps = onFetchDeviceGps == null;
            final gps = usedDeviceGps
                ? await service.fetchDeviceGpsPosition()
                : await onFetchDeviceGps();
            if (!dialogCtx.mounted) return;

            if (gps.latitude == null || gps.longitude == null) {
              setDialogState(() {
                isSubmitting = false;
                gpsStatusNote = gps.error ?? 'GPS perangkat tidak dapat dibaca saat ini.';
                isGpsError = true;
              });
              return;
            }

            await submitWithCoords(
              gps.latitude!,
              gps.longitude!,
              accuracyMeters:
                  usedDeviceGps ? service.consumeLastDeviceGpsAccuracy() : null,
            );
          }

          Future<void> handleDevSimulate({required bool withinRadius}) async {
            if (isSubmitting) return;
            final radM = selectedSpot.checkinRadiusM;
            setDialogState(() {
              isSubmitting = true;
              gpsStatusNote = withinRadius
                  ? 'Mode Dev: memvalidasi lokasi destinasi (≤ ${radM}m)...'
                  : 'Mode Dev: menguji penolakan Anti-Fake GPS (> ${radM}m)...';
              isGpsError = false;
            });
            final farDelta = (radM + 300) / 111000.0;
            final delta = farDelta < 0.01 ? 0.01 : farDelta;
            final lat = withinRadius ? selectedSpot.latitude : selectedSpot.latitude + delta;
            final lng = withinRadius ? selectedSpot.longitude : selectedSpot.longitude + delta;
            await submitWithCoords(lat, lng);
          }

          return AlertDialog(
            key: const Key('dialog_hybrid_gps_checkin'),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Row(
              children: [
                Icon(Icons.my_location_rounded, color: AppColors.forest, size: 20),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Check-In GPS Paspor Minang',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.forest,
                    ),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 360,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'DESTINASI CHECK-IN PASPOR (${spots.length} PILIHAN ADMIN)',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppColors.forest,
                      ),
                    ),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      key: const Key('dropdown_checkin_spot'),
                      initialValue: selectedSpot.id,
                      isExpanded: true,
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: AppColors.cream,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      items: spots.map((s) {
                        return DropdownMenuItem<String>(
                          value: s.id,
                          child: Text(
                            '${s.isCompleted ? "✓ " : ""}${s.name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: s.isCompleted ? AppColors.forest : AppColors.ink,
                            ),
                          ),
                        );
                      }).toList(),
                      onChanged: (isSubmitting || lockSpot)
                          ? null
                          : (newId) {
                              if (newId == null) return;
                              final found = spots.firstWhere(
                                (s) => s.id == newId,
                                orElse: () => selectedSpot,
                              );
                              setDialogState(() {
                                selectedSpot = found;
                                gpsStatusNote = null;
                                isGpsError = false;
                              });
                            },
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Lokasi Anda akan dibaca otomatis dari GPS perangkat dan divalidasi dalam radius ≤ ${selectedSpot.checkinRadiusM} meter dari destinasi (+${selectedSpot.xpReward} XP).',
                      style: const TextStyle(fontSize: 11, color: AppColors.muted, height: 1.35),
                    ),
                    if (selectedSpot.isCompleted) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                        decoration: BoxDecoration(
                          color: AppColors.sage,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.verified_rounded, size: 14, color: AppColors.forest),
                            SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Stempel destinasi ini sudah Anda koleksi (tidak memberi XP ganda).',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.forest,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (gpsStatusNote != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        key: const Key('txt_checkin_gps_status'),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isGpsError
                              ? const Color(0xFFFEE2E2)
                              : const Color(0xFFDCFCE7),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          gpsStatusNote!,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isGpsError
                                ? const Color(0xFFB91C1C)
                                : const Color(0xFF166534),
                          ),
                        ),
                      ),
                    ],
                    if (kDebugMode) ...[
                      const SizedBox(height: 12),
                      const Divider(height: 1),
                      const SizedBox(height: 8),
                      const Text(
                        'MODE SIMULASI (KHUSUS DEBUG / DEMO)',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          OutlinedButton.icon(
                            key: const Key('btn_checkin_sim_valid_gps'),
                            onPressed: isSubmitting
                                ? null
                                : () => handleDevSimulate(withinRadius: true),
                            icon: const Icon(Icons.gps_fixed_rounded, size: 13),
                            label: const Text(
                              'Simulasi Tiba di Lokasi (Dev)',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF15803D),
                              side: const BorderSide(color: Color(0xFF86EFAC)),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            ),
                          ),
                          OutlinedButton.icon(
                            key: const Key('btn_checkin_sim_far_gps'),
                            onPressed: isSubmitting
                                ? null
                                : () => handleDevSimulate(withinRadius: false),
                            icon: const Icon(Icons.location_off_rounded, size: 13),
                            label: Text(
                              'Uji Luar Radius > ${selectedSpot.checkinRadiusM}m (Dev)',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFB45309),
                              side: const BorderSide(color: Color(0xFFFCD34D)),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSubmitting ? null : () => Navigator.pop(dialogCtx),
                child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
              ),
              ElevatedButton.icon(
                key: const Key('btn_confirm_gps_checkin'),
                onPressed: isSubmitting ? null : handleAutoGpsCheckIn,
                icon: isSubmitting
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.my_location_rounded, size: 15),
                label: const Text('Verifikasi GPS & Check-In'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.forest,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          );
        },
      );
    },
  );
}
