import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_client.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/core/widgets/auth_guard_dialog.dart';
import 'package:rancakin_mobile/features/gamification/models/gamification_model.dart';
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

    test(
      '5. PassportSpotItem.fromJson memparsing xp_reward dinamis dan fallback ke 50 bila kosong/<=0',
      () {
        final dynamicSpot = PassportSpotItem.fromJson(const {
          'id': 'dest-002',
          'name': 'Jam Gadang',
          'regency': 'Kota Bukittinggi',
          'latitude': -0.30519,
          'longitude': 100.36947,
          'badge_name': 'Lencana Jam Gadang',
          'xp_reward': 120,
        });
        expect(dynamicSpot.xpReward, 120);

        final legacySpot = PassportSpotItem.fromJson(const {
          'id': 'dest-001',
          'name': 'Lembah Harau',
          'regency': 'Kab. Lima Puluh Kota',
          'latitude': -0.1023,
          'longitude': 100.6728,
          'badge_name': 'Lencana Harau',
        });
        expect(legacySpot.xpReward, 50);

        final zeroSpot = PassportSpotItem.fromJson(const {
          'id': 'dest-003',
          'name': 'Pagaruyung',
          'regency': 'Kab. Tanah Datar',
          'latitude': -0.47126,
          'longitude': 100.62142,
          'badge_name': 'Lencana Pagaruyung',
          'xp_reward': 0,
        });
        expect(zeroSpot.xpReward, 50);

        final snapshotSpot = PassportSpotItem.fromJson(const {
          'id': 'dest-002',
          'name': 'Jam Gadang',
          'regency': 'Kota Bukittinggi',
          'latitude': -0.30519,
          'longitude': 100.36947,
          'badge_name': 'Lencana Jam Gadang',
          'xp_reward': 250,
          'xp_earned': 120,
          'is_completed': true,
        });
        expect(snapshotSpot.xpReward, 250);
        expect(snapshotSpot.xpEarned, 120);
      },
    );

    test(
      '6. syncPassportFromBackend & duplikat check-in mempertahankan snapshot xp_earned walau xp_reward live naik',
      () async {
        ApiConfig.setAuthSession(
          token: 'jwt-snapshot-user',
          user: const UserProfile(
            id: 'usr-snap-01',
            phoneNumber: '08127578953',
            fullName: 'Rani Snapshot',
          ),
        );
        final svc = GamificationService.instance;
        addTearDown(() {
          svc.passportFetcherOverride = null;
          svc.challengesFetcherOverride = null;
          svc.tripsFetcherOverride = null;
        });

        svc.passportFetcherOverride = ({String? userId}) async =>
            ApiResponse.success(
              message: 'ok',
              data: {
                'user_id': userId ?? 'usr-snap-01',
                'total_stamps': 1,
                'required_stamps': 2,
                'total_xp': 120,
                'total_points': 100,
                'approved_challenge_xp': 0,
                'manual_bonus_xp': 0,
                'levels': const [],
                'spots': const [
                  {
                    'id': 'dest-001',
                    'name': 'Lembah Harau',
                    'regency': 'Kab. Lima Puluh Kota',
                    'latitude': -0.1023,
                    'longitude': 100.6728,
                    'badge_name': 'Lencana Harau',
                    'xp_reward': 50,
                    'is_completed': false,
                  },
                  {
                    'id': 'dest-002',
                    'name': 'Jam Gadang',
                    'regency': 'Kota Bukittinggi',
                    'latitude': -0.30519,
                    'longitude': 100.36947,
                    'badge_name': 'Lencana Jam Gadang',
                    'xp_reward': 250,
                    'xp_earned': 120,
                    'is_completed': true,
                    'completed_at': '2027-01-01T08:00:00Z',
                  },
                ],
              },
            );
        svc.challengesFetcherOverride = ({String? userId}) async =>
            ApiResponse.success(message: 'ok', data: {'challenges': const []});
        svc.tripsFetcherOverride = ({String? userId}) async =>
            ApiResponse.success(
              message: 'ok',
              data: {'summary': const {}, 'trips': const []},
            );

        await svc.syncPassportFromBackend();

        expect(svc.currentXp, 120);
        expect(svc.activityHistory.length, 1);
        expect(svc.activityHistory.first.xpEarned, 120);

        // Duplikat check-in pada dest-002 tidak boleh menaikkan XP dari 120 -> 250
        final dupSpot = svc.passportSpots.firstWhere((s) => s.id == 'dest-002');
        final dupRes = await svc.submitCheckInToBackend(
          spot: dupSpot,
          latitude: dupSpot.latitude,
          longitude: dupSpot.longitude,
        );
        expect(dupRes.alreadyCheckedIn, isTrue);
        expect(dupRes.xpEarned, 0);
        expect(svc.currentXp, 120);
        expect(svc.activityHistory.first.xpEarned, 120);
      },
    );
  });
}
