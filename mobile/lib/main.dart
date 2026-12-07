import 'dart:async';
import 'package:flutter/material.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/presentation/screens/splash_screen.dart';
import 'features/auth/services/auth_session.dart';
import 'features/fe1_visual_map/offline_pocket/services/offline_map_tile_service.dart';
import 'features/reports/services/destination_closure_report_service.dart';
import 'features/saved/presentation/screens/saved_places_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final restored = await AuthSession.instance.restorePersistedSession();
  if (restored) {
    unawaited(AuthSession.instance.refreshSessionFromServer());
  }
  // Muat daftar peta offline tersimpan dari HP & sinkronisasi cloud Backend Hybrid secara non-blocking
  await OfflineMapTileService.instance.hydrateFromLocalStorage();
  OfflineMapTileService.instance.initializeAndSync();
  // Auto-sync daftar laporan & status destinasi ditutup dari Backend WISGO tanpa memblokir startup
  DestinationClosureReportService.instance.syncFromBackend();
  runApp(const WisgoApp());
}

/// Root Application WISGO - Sistem Wisata Pintar Sumatera Barat
/// Jika pengguna sudah pernah login sebelumnya, langsung menuju Beranda
/// tanpa mengulang Splash/Login/Onboarding.
class WisgoApp extends StatelessWidget {
  const WisgoApp({super.key});

  @override
  Widget build(BuildContext context) {
    final alreadyLoggedIn = !AuthSession.instance.isGuest;
    return MaterialApp(
      title: 'WISGO - Wisata Pintar Sumatera Barat',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: alreadyLoggedIn
          ? const SavedPlacesScreen(isGuest: false)
          : const SplashScreen(),
    );
  }
}
