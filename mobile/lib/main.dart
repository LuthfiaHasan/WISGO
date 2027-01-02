import 'dart:async';
import 'package:flutter/material.dart';
import 'core/localization/app_locale.dart';
import 'core/security/input_security.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/presentation/screens/complete_profile_screen.dart';
import 'features/auth/presentation/screens/splash_screen.dart';
import 'features/auth/services/auth_session.dart';
import 'features/fe1_visual_map/offline_pocket/services/offline_map_tile_service.dart';
import 'features/reports/services/destination_closure_report_service.dart';
import 'features/saved/presentation/screens/saved_places_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(WisgoApp(startup: _bootstrapStartup()));
}

Future<void> _waitForFirstFrame() {
  final completer = Completer<void>();
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!completer.isCompleted) completer.complete();
  });
  return completer.future;
}

Future<void> _swallowErrors<T>(Future<T> future) async {
  try {
    await future;
  } catch (_) {
    // Startup tetap lanjut walau salah satu sumber daya lokal gagal dimuat.
  }
}

Future<void> _restorePersistedSession({
  required void Function(bool restored) onRestored,
}) async {
  try {
    onRestored(await AuthSession.instance.restorePersistedSession());
  } catch (_) {
    // Abaikan kegagalan pemulihan sesi lokal; anggap pengguna belum login.
  }
}

Future<void> _bootstrapStartup() async {
  // Beri kesempatan frame pertama (splash native/Flutter) tampil lebih dulu.
  await _waitForFirstFrame();

  var restored = false;
  await Future.wait<void>([
    _swallowErrors(AppLocale.init()),
    _restorePersistedSession(onRestored: (value) => restored = value),
    _swallowErrors(OfflineMapTileService.instance.hydrateFromLocalStorage()),
  ]);

  if (restored) {
    unawaited(
      _swallowErrors(AuthSession.instance.refreshSessionFromServer()),
    );
  }

  // Muat daftar peta offline tersimpan dari HP & sinkronisasi cloud Backend Hybrid secara non-blocking.
  unawaited(
    _swallowErrors(OfflineMapTileService.instance.initializeAndSync()),
  );

  // Auto-sync laporan & status destinasi ditutup ditunda agar tidak berebut I/O saat frame awal.
  Timer(const Duration(seconds: 3), () {
    unawaited(
      _swallowErrors(DestinationClosureReportService.instance.syncFromBackend()),
    );
  });
}

/// Root Application WISGO - Sistem Wisata Pintar
/// Jika pengguna sudah pernah login sebelumnya, langsung menuju Beranda
/// tanpa mengulang Splash/Login/Onboarding.
class WisgoApp extends StatelessWidget {
  const WisgoApp({super.key, this.startup});

  /// Proses bootstrap latar; null berarti startup dianggap selesai (mis. widget test).
  final Future<void>? startup;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLocale.notifier,
      builder: (context, lang, _) {
        return MaterialApp(
          title: AppLocale.tr(
            'WISGO - Wisata Pintar',
            'WISGO - Smart Tourism',
          ),
          locale: Locale(lang),
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          home: _StartupGate(startup: startup),
        );
      },
    );
  }
}

class _StartupGate extends StatefulWidget {
  const _StartupGate({this.startup});

  final Future<void>? startup;

  @override
  State<_StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<_StartupGate> {
  bool _startupDone = false;
  Future<void>? _observedStartup;

  @override
  void initState() {
    super.initState();
    _listenToStartup(widget.startup);
  }

  @override
  void didUpdateWidget(covariant _StartupGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.startup != oldWidget.startup) {
      _startupDone = false;
      _listenToStartup(widget.startup);
    }
  }

  void _listenToStartup(Future<void>? startup) {
    _observedStartup = startup;
    if (startup == null) {
      _startupDone = true;
      return;
    }
    unawaited(_markStartupDone(startup));
  }

  Future<void> _markStartupDone(Future<void> startup) async {
    await _swallowErrors(startup);
    if (!mounted || !identical(_observedStartup, startup)) return;
    setState(() => _startupDone = true);
  }

  @override
  Widget build(BuildContext context) {
    final session = AuthSession.instance;
    if (_startupDone && !session.isGuest) {
      if (InputSecurity.normalizeIndonesianMobileNumber(session.userPhone) ==
          null) {
        return CompleteProfileScreen(phoneNumber: session.userPhone);
      }
      return const SavedPlacesScreen(isGuest: false);
    }
    return const SplashScreen();
  }
}
