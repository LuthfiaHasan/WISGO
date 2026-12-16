import 'package:flutter/material.dart';
import '../widgets/location_waterfall_360_bg.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/services/network_gps_monitor_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../saved/presentation/screens/saved_places_screen.dart';
import '../../services/auth_session.dart';

class LocationOnboardingScreen extends StatefulWidget {
  const LocationOnboardingScreen({super.key});

  @override
  State<LocationOnboardingScreen> createState() =>
      _LocationOnboardingScreenState();
}

class _LocationOnboardingScreenState extends State<LocationOnboardingScreen> {
  bool _isLockingGps = false;
  bool _isButtonPressed = false;

  /// Setelah izin lokasi diberikan, langsung masuk ke Beranda (Mode Jelajah)
  void _goToBeranda() {
    AuthSession.instance.setGuestMode();
    Navigator.of(context).pushAndRemoveUntil(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 420),
        pageBuilder: (_, __, ___) => const SavedPlacesScreen(isGuest: true),
        transitionsBuilder: (_, animation, __, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return FadeTransition(opacity: curved, child: child);
        },
      ),
      (route) => false,
    );
  }

  Future<void> _activateLocationAndContinue() async {
    if (_isLockingGps) return;
    setState(() {
      _isLockingGps = true;
    });

    // Minta persetujuan izin lokasi OS/Browser LANGSUNG di halaman Izin Lokasi ini
    // sebelum masuk ke Beranda, sehingga dialog izin tidak muncul terlambat di Beranda.
    await NetworkGpsMonitorService.instance.requestLocationPermissionAndStart();

    if (!mounted) return;
    setState(() {
      _isLockingGps = false;
    });
    _goToBeranda();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cream,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Background Penuh Layar Air Terjun HD (waterfall_hd_1796110897692.jpg)
          Positioned.fill(
            child: Image.asset(
              'assets/images/onboarding_location_bg.jpg',
              fit: BoxFit.cover,
              alignment: Alignment.center, cacheWidth: 800),
          ),

          // 2. Gradiasi Ivory Ambient Halus (menjaga pemandangan air terjun tetap terlihat)
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppColors.cream.withValues(alpha: 0.16),
                    AppColors.cream.withValues(alpha: 0.34),
                    AppColors.cream.withValues(alpha: 0.56),
                  ],
                  stops: const [0.0, 0.50, 1.0],
                ),
              ),
            ),
          ),

          // 3. Kartu Frosted Glassmorphic Mengambang di Tengah (selaras LoginScreen)
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(22, 64, 22, 28),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: Container(
                      padding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.80),
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.90),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.forest.withValues(alpha: 0.12),
                            blurRadius: 28,
                            offset: const Offset(0, 10),
                          ),
                          BoxShadow(
                            color: AppColors.ink.withValues(alpha: 0.08),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Lingkaran 3D Three.js Air Terjun Pagi 360° langsung di dalam Kartu Kaca
                          Center(
                            child: Container(
                              width: 210,
                              height: 210,
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white,
                                boxShadow: [
                                  BoxShadow(
                                    color:
                                        AppColors.forest.withValues(alpha: 0.12),
                                    blurRadius: 28,
                                    offset: const Offset(0, 12),
                                  ),
                                ],
                              ),
                              child: const ClipOval(
                                child: LocationWaterfall360Bg(),
                              ),
                            ),
                          ),

                          const SizedBox(height: 20),

                          // Tipografi Judul & Subjudul
                          Text(
                            AppLocale.tr('Izinkan Akses Lokasi', 'Allow Location Access'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              color: AppColors.forest,
                              height: 1.20,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            AppLocale.tr(
                              'Aktifkan lokasi perangkat Anda untuk navigasi rute yang akurat dan informasi destinasi terdekat.',
                              'Enable device location for accurate route navigation and nearby destination recommendations.',
                            ),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: AppColors.muted,
                              height: 1.45,
                            ),
                          ),

                          const SizedBox(height: 24),

                          // Tombol Aksi Utama (Hijau Resmi WISGO Pill)
                          GestureDetector(
                            onTapDown: (_) =>
                                setState(() => _isButtonPressed = true),
                            onTapUp: (_) =>
                                setState(() => _isButtonPressed = false),
                            onTapCancel: () =>
                                setState(() => _isButtonPressed = false),
                            child: AnimatedScale(
                              scale: _isButtonPressed ? 0.96 : 1.0,
                              duration: const Duration(milliseconds: 120),
                              curve: Curves.easeInOut,
                              child: SizedBox(
                                height: 52,
                                child: ElevatedButton(
                                  onPressed: _activateLocationAndContinue,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.forest,
                                    foregroundColor: AppColors.cream,
                                    elevation: 3,
                                    shadowColor:
                                        AppColors.ink.withValues(alpha: 0.30),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(28),
                                      side: BorderSide(
                                        color:
                                            Colors.white.withValues(alpha: 0.20),
                                        width: 1.2,
                                      ),
                                    ),
                                  ),
                                  child: _isLockingGps
                                      ? Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            const SizedBox(
                                              width: 16,
                                              height: 16,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2.2,
                                                color: AppColors.cream,
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Flexible(
                                              child: Text(
                                                AppLocale.tr(
                                                  'Menyesuaikan Titik Lokasi Sumatera Barat…',
                                                  'Locating your position in West Sumatra…',
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: AppColors.cream,
                                                ),
                                              ),
                                            ),
                                          ],
                                        )
                                      : Text(
                                          AppLocale.tr('Izinkan Akses Lokasi', 'Allow Location Access'),
                                          style: const TextStyle(
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.white,
                                            letterSpacing: 0.3,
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
              ),
            ),
          ),

          // 4. Tombol Lewati (Pojok Kanan Atas — Selaras Pill Kembali di LoginScreen)
          Positioned(
            top: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.only(top: 12, right: 20),
                child: Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(20),
                  child: InkWell(
                    onTap: _goToBeranda,
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      constraints:
                          const BoxConstraints(minHeight: 40, minWidth: 68),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: AppColors.sageBorder.withValues(alpha: 0.9),
                          width: 1.0,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.ink.withValues(alpha: 0.08),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        AppLocale.tr('Lewati', 'Skip'),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.forest,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
