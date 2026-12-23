import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/core/widgets/auth_guard_dialog.dart';
import 'package:rancakin_mobile/features/gamification/services/gamification_service.dart';
import 'package:rancakin_mobile/features/passport/presentation/widgets/digital_passport_sheet.dart';
import 'package:rancakin_mobile/features/qr_scanner/presentation/widgets/qr_scanner_sheet.dart';

void main() {
  group('Check-In Paspor Digital & Hybrid GPS Tests', () {
    setUp(() {
      ApiConfig.clearAuth();
      GamificationService.instance.allowLocalCheckInFallback = true;
      GamificationService.instance.resetToBaseline();
    });

    tearDown(() {
      ApiConfig.clearAuth();
      GamificationService.instance.allowLocalCheckInFallback = false;
      GamificationService.instance.resetToBaseline();
    });

    testWidgets(
      '1. DigitalPassportSheet mulai 0/10, menolak Anti-Fake GPS (>200m), sukses saat <=200m (+50 XP), dan check-in ganda idempoten',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        ApiConfig.setAuthSession(
          token: 'jwt-checkin-user',
          user: const UserProfile(
            id: 'usr-checkin-01',
            phoneNumber: '08127578953',
            fullName: 'Siti Penjelajah',
          ),
        );

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: DigitalPassportSheet(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('0 / 10 Ditaklukkan'), findsOneWidget);

        // Buka dialog Auto-GPS Check-In (tanpa input manual Latitude/Longitude)
        await tester.tap(find.byKey(const Key('btn_checkin_gps')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('dialog_hybrid_gps_checkin')), findsOneWidget);
        expect(find.byKey(const Key('input_checkin_lat')), findsNothing);
        expect(find.byKey(const Key('input_checkin_lng')), findsNothing);

        // 1. Uji Anti-Fake GPS (> 200m, tombol khusus kDebugMode) -> langsung ditolak
        await tester.tap(find.byKey(const Key('btn_checkin_sim_far_gps')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('dialog_hybrid_gps_checkin')), findsOneWidget);
        expect(find.textContaining('Anti-Fake GPS'), findsOneWidget);
        expect(GamificationService.instance.completedStampsCount, 0);

        // 2. Uji Simulasi Tiba di Lokasi (<= 200m, tombol khusus kDebugMode) -> langsung 1/10 & +50 XP
        await tester.tap(find.byKey(const Key('btn_checkin_sim_valid_gps')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('dialog_hybrid_gps_checkin')), findsNothing);
        expect(find.text('1 / 10 Ditaklukkan'), findsOneWidget);
        expect(GamificationService.instance.completedStampsCount, 1);
        expect(GamificationService.instance.currentXp, 50);

        // 3. Check-in ulang pada spot yang sama -> tidak menambah stempel / XP ganda
        final firstSpot = GamificationService.instance.passportSpots.first;
        final dupResult = await GamificationService.instance.submitCheckInToBackend(
          spot: firstSpot,
          latitude: firstSpot.latitude,
          longitude: firstSpot.longitude,
        );
        expect(dupResult.success, isTrue);
        expect(dupResult.alreadyCheckedIn, isTrue);
        expect(dupResult.xpEarned, 0);
        expect(GamificationService.instance.completedStampsCount, 1);
        expect(GamificationService.instance.currentXp, 50);
      },
    );

    testWidgets(
      '2. QrScannerSheet menampilkan dropdown spot radius GPS dan memagari tamu dengan AuthGuard saat Check-In',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        expect(ApiConfig.isAuthenticated, isFalse);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: QrScannerSheet(
                enableLiveCamera: false,
                onFetchDeviceGps: () async => (
                  latitude: null,
                  longitude: null,
                  error: 'GPS perangkat tidak tersedia di lingkungan tes.',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('btn_checkin_spot_dropdown')), findsOneWidget);
        final submitBtn = find.byKey(const Key('btn_submit_radius_checkin'));
        expect(submitBtn, findsOneWidget);

        await tester.ensureVisible(submitBtn);
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();

        expect(find.byType(AuthGuardDialog), findsOneWidget);
      },
    );

    testWidgets(
      '3. QrScannerSheet saat GPS tak tersedia membuka fallback Dev Check-In Radius -> 1/10 (+50 XP)',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        ApiConfig.setAuthSession(
          token: 'jwt-qr-placard-user',
          user: const UserProfile(
            id: 'usr-qr-placard-01',
            phoneNumber: '08127578953',
            fullName: 'Andi QR Scanner',
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: QrScannerSheet(
                enableLiveCamera: false,
                onFetchDeviceGps: () async => (
                  latitude: null,
                  longitude: null,
                  error: 'GPS perangkat tidak tersedia di lingkungan tes.',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Tekan Check-In Radius saat GPS tak tersedia -> muncul kartu status & tombol fallback Dev
        final submitBtn = find.byKey(const Key('btn_submit_radius_checkin'));
        await tester.ensureVisible(submitBtn);
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('card_qr_checkin_status')), findsOneWidget);
        expect(GamificationService.instance.completedStampsCount, 0);
        final fallbackBtn = find.byKey(const Key('btn_qr_open_hybrid_fallback'));
        expect(fallbackBtn, findsOneWidget);

        // 2. Tekan Simulasi Check-In di lokasi terpilih (Dev) -> 1/10 (+50 XP)
        await tester.ensureVisible(fallbackBtn);
        await tester.tap(fallbackBtn);
        await tester.pumpAndSettle();

        expect(GamificationService.instance.completedStampsCount, 1);
        expect(GamificationService.instance.currentXp, 50);
      },
    );

    test(
      '4. Mode produksi (allowLocalCheckInFallback=false) tidak memalsukan stempel lokal saat server offline',
      () async {
        GamificationService.instance.allowLocalCheckInFallback = false;
        ApiConfig.setAuthSession(
          token: 'jwt-offline-test',
          user: const UserProfile(
            id: 'usr-offline-01',
            phoneNumber: '08127578953',
            fullName: 'Budi Offline',
          ),
        );

        final spot = GamificationService.instance.passportSpots.first;
        final result = await GamificationService.instance.submitCheckInToBackend(
          spot: spot,
          latitude: spot.latitude,
          longitude: spot.longitude,
        );

        expect(result.success, isFalse);
        expect(result.message, contains('Gagal terhubung ke server WISGO'));
        expect(GamificationService.instance.completedStampsCount, 0);
      },
    );
  });
}
