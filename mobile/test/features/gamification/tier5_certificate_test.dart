import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_client.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/features/gamification/services/gamification_service.dart';
import 'package:rancakin_mobile/features/passport/presentation/widgets/digital_passport_sheet.dart';

void main() {
  final gamif = GamificationService.instance;

  setUp(() {
    ApiConfig.useLocalhost();
    ApiConfig.clearAuth();
    gamif.resetToBaseline();
  });

  tearDown(() {
    gamif.resetToBaseline();
    ApiConfig.clearAuth();
  });

  testWidgets(
    'Paspor Digital menampilkan sisa XP menuju Tier 5 saat belum terbit, lalu tombol Sertifikat saat terbit (termasuk user lama)',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      const user = UserProfile(
        id: 'usr-mobile-tier5',
        phoneNumber: '+62 812-0000-1111',
        fullName: 'Raka Penjelajah',
        role: 'tourist',
        isProfileComplete: true,
      );
      ApiConfig.setAuthSession(token: 'mock-jwt', user: user);

      // 1. Di bawah ambang Tier 5 (650 / 2000 XP)
      gamif.passportFetcherOverride = ({String? userId}) async =>
          ApiResponse.success(
            statusCode: 200,
            message: 'ok',
            data: <String, dynamic>{
              'user_id': user.id,
              'total_stamps': 3,
              'required_stamps': 10,
              'is_eligible_for_certificate': false,
              'total_xp': 650,
              'total_points': 300,
              'current_level': 2,
              'level_name': 'Explorer',
              'tier5_min_xp': 2000,
              'xp_to_tier5': 1350,
              'certificate_issued': false,
              'spots': const <dynamic>[],
            },
          );
      await gamif.syncPassportFromBackend();

      expect(gamif.tier5MinXp, 2000);
      expect(gamif.xpToTier5, 1350);
      expect(gamif.isCertificateIssued, isFalse);
      expect(gamif.isEligibleForCertificate, isFalse);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: DigitalPassportSheet()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('1350 XP lagi menuju Tier 5'), findsOneWidget);
      expect(find.textContaining('stempel lagi menuju Sertifikat'), findsNothing);
      expect(find.byKey(const Key('btn_open_digital_certificate')), findsNothing);

      // 2. User lama dengan XP < 2000 tetapi certificate_issued == true tetap melihat tombol Buka Sertifikat
      gamif.passportFetcherOverride = ({String? userId}) async =>
          ApiResponse.success(
            statusCode: 200,
            message: 'ok',
            data: <String, dynamic>{
              'user_id': user.id,
              'total_stamps': 10,
              'required_stamps': 10,
              'is_eligible_for_certificate': true,
              'total_xp': 500,
              'total_points': 1000,
              'current_level': 2,
              'level_name': 'Explorer',
              'tier5_min_xp': 2000,
              'xp_to_tier5': 1500,
              'certificate_issued': true,
              'certificate': <String, dynamic>{
                'certificate_id': 'WISGO-GUB-SB-2025-8888',
                'recipient_name': 'Raka Penjelajah',
                'issued_at': '2025-10-01T00:00:00Z',
                'total_spots_visited': 10,
                'signatory_title': 'Gubernur Sumatera Barat',
                'signatory_name': 'H. Mahyeldi Ansharullah, S.P.',
                'verification_url': 'https://wisgo.sumbarprov.go.id/verify/cert/WISGO-GUB-SB-2025-8888',
                'qr_code_url': 'https://api.wisgo.sumbarprov.go.id/api/v1/certificates/verify-qr?id=WISGO-GUB-SB-2025-8888',
                'pdf_download_url': '/api/v1/gamification/certificate/download?user_id=usr-mobile-tier5',
              },
              'spots': const <dynamic>[],
            },
          );
      await gamif.syncPassportFromBackend();
      await tester.pumpAndSettle();

      expect(gamif.isCertificateIssued, isTrue);
      expect(gamif.isEligibleForCertificate, isTrue);
      expect(gamif.governorCertificate?.certificateId, 'WISGO-GUB-SB-2025-8888');
      expect(find.text('Sertifikat Tier 5 Terbit'), findsOneWidget);
      expect(find.byKey(const Key('btn_open_digital_certificate')), findsOneWidget);
    },
  );
}
