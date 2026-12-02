import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_client.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/features/gamification/models/gamification_model.dart';
import 'package:rancakin_mobile/features/gamification/services/gamification_service.dart';
import 'package:rancakin_mobile/features/gamification/widgets/challenges_list_sheet.dart';
import 'package:rancakin_mobile/features/trip_planner/models/travel_experience_model.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/travel_share_card_sheet.dart';

void main() {
  group('ChallengeMission.fromJson & claim status helpers', () {
    test('parses full backend payload with DALAM_PROGRES status', () {
      final mission = ChallengeMission.fromJson({
        'id': 'chl-10-destinasi',
        'created_by_admin_id': 'usr-admin-01',
        'title': 'Ekspedisi 10 Destinasi Ikonik',
        'checkin_tagline': 'Eksplorasi Ranah Minang',
        'category': 'Semua',
        'description': 'Kunjungi seluruh 10 spot ikonik Sumbar.',
        'target_destination_count': 10,
        'target_destination_ids': ['dest-001', 'dest-002'],
        'target_destinations': ['Lembah Harau', 'Jam Gadang Bukittinggi'],
        'reward_title': 'Sertifikat Digital Gubernur + 500 XP',
        'reward_type': 'Sertifikat Digital Gubernur',
        'reward_points': 500,
        'duration_days': 90,
        'participant_count': 14,
        'completed_count': 2,
        'is_active': true,
        'progress_count': 1,
        'matched_destination_ids': ['dest-001'],
        'claim_status': 'DALAM_PROGRES',
        'certificate_code': '',
        'certificate_url': '',
        'reward_notes': '',
        'claimed_at': '',
        'approved_at': '',
      });

      expect(mission.id, 'chl-10-destinasi');
      expect(mission.title, 'Ekspedisi 10 Destinasi Ikonik');
      expect(mission.checkinTagline, 'Eksplorasi Ranah Minang');
      expect(mission.tagline, 'Eksplorasi Ranah Minang');
      expect(mission.category, 'Semua');
      expect(mission.targetCheckpoints, 10);
      expect(mission.currentCheckpoints, 1);
      expect(mission.targetDestinationIds, ['dest-001', 'dest-002']);
      expect(
        mission.targetDestinations,
        ['Lembah Harau', 'Jam Gadang Bukittinggi'],
      );
      expect(mission.matchedDestinationIds, ['dest-001']);
      expect(mission.rewardLabel, 'Sertifikat Digital Gubernur + 500 XP');
      expect(mission.rewardType, 'Sertifikat Digital Gubernur');
      expect(mission.rewardXp, 500);
      expect(mission.xpReward, 500);
      expect(mission.durationDays, 90);
      expect(mission.participantCount, 14);
      expect(mission.completedCount, 2);
      expect(mission.isActive, isTrue);
      expect(mission.claimStatus, 'DALAM_PROGRES');
      expect(mission.isCompleted, isFalse);
      expect(mission.isTargetMet, isFalse);
      expect(mission.isWaitingAdminApproval, isFalse);
      expect(mission.isRewardDelivered, isFalse);
      expect(mission.isRewardClaimed, isFalse);
      expect(mission.claimedAt, isNull);
      expect(mission.approvedAt, isNull);
    });

    test('handles SIAP_KLAIM and HADIAH_TERKIRIM claim statuses accurately', () {
      final readyToClaim = ChallengeMission.fromJson({
        'id': 'chl-budaya',
        'title': 'Jejak Budaya Minangkabau',
        'target_destination_count': 2,
        'target_destination_ids': ['dest-003', 'dest-013'],
        'progress_count': 2,
        'matched_destination_ids': ['dest-003', 'dest-013'],
        'claim_status': ' siap_klaim ',
        'claimed_at': '2026-11-26T08:00:00Z',
      });

      expect(readyToClaim.claimStatus, 'SIAP_KLAIM');
      expect(readyToClaim.isTargetMet, isTrue);
      expect(readyToClaim.isCompleted, isTrue);
      expect(readyToClaim.isWaitingAdminApproval, isTrue);
      expect(readyToClaim.isRewardDelivered, isFalse);
      expect(readyToClaim.isRewardClaimed, isFalse);
      expect(readyToClaim.claimedAt, isNotNull);

      final delivered = ChallengeMission.fromJson({
        'id': 'chl-budaya',
        'title': 'Jejak Budaya Minangkabau',
        'target_destination_count': 2,
        'progress_count': 2,
        'claim_status': 'HADIAH_TERKIRIM',
        'certificate_code': 'CERT-SUMBAR-2026-009',
        'certificate_url': 'https://wisgo.sumbarprov.go.id/cert/CERT-SUMBAR-2026-009',
        'reward_notes': 'Hadiah telah diverifikasi Dispar Sumbar.',
        'claimed_at': '2026-11-26T08:00:00Z',
        'approved_at': '2026-11-26T09:15:00Z',
      });

      expect(delivered.claimStatus, 'HADIAH_TERKIRIM');
      expect(delivered.isCompleted, isTrue);
      expect(delivered.isWaitingAdminApproval, isFalse);
      expect(delivered.isRewardDelivered, isTrue);
      expect(delivered.isRewardClaimed, isTrue);
      expect(delivered.certificateCode, 'CERT-SUMBAR-2026-009');
      expect(
        delivered.certificateUrl,
        'https://wisgo.sumbarprov.go.id/cert/CERT-SUMBAR-2026-009',
      );
      expect(delivered.rewardNotes, 'Hadiah telah diverifikasi Dispar Sumbar.');
      expect(delivered.approvedAt, isNotNull);

      final updated = readyToClaim.copyWith(
        claimStatus: 'HADIAH_TERKIRIM',
        isRewardClaimed: true,
        certificateCode: 'CERT-UPDATED',
      );
      expect(updated.claimStatus, 'HADIAH_TERKIRIM');
      expect(updated.isRewardDelivered, isTrue);
      expect(updated.certificateCode, 'CERT-UPDATED');
    });

    test('falls back targetCheckpoints to target_destination_ids length or 1', () {
      final fromIds = ChallengeMission.fromJson({
        'id': 'chl-ids',
        'title': 'Misi Jalur Alam',
        'target_destination_count': 0,
        'target_destination_ids': ['dest-001', 'dest-005', 'dest-006'],
      });
      expect(fromIds.targetCheckpoints, 3);

      final fromEmpty = ChallengeMission.fromJson({
        'id': 'chl-empty',
        'title': 'Misi Kilat',
      });
      expect(fromEmpty.targetCheckpoints, 1);
      expect(fromEmpty.claimStatus, 'DALAM_PROGRES');
    });
  });

  group('AdventurerGrade.fromJson & fromXpWithLevels', () {
    test('parses server level fields including hex color, icon, and perks', () {
      final grade = AdventurerGrade.fromJson({
        'level': 2,
        'name': 'Explorer',
        'title': 'Level 2 – Explorer',
        'min_trips': 2,
        'min_checkpoints': 3,
        'min_xp': 250,
        'max_xp': 650,
        'badge_icon': 'Compass',
        'badge_color': '#2563EB',
        'perk_description': 'Stempel Paspor Digital & Diskon Tiket Nagari 5%',
      });

      expect(grade.level, 2);
      expect(grade.name, 'Explorer');
      expect(grade.title, 'Level 2 – Explorer');
      expect(grade.minTrips, 2);
      expect(grade.minCheckpoints, 3);
      expect(grade.minXp, 250);
      expect(grade.maxXp, 650);
      expect(grade.badgeIconName, 'Compass');
      expect(grade.badgeColorHex, '#2563EB');
      expect(grade.accentColor, const Color(0xFF2563EB));
      expect(
        grade.perkDescription,
        'Stempel Paspor Digital & Diskon Tiket Nagari 5%',
      );
      expect(grade.icon, Icons.explore_rounded);
    });

    test('fromXpWithLevels uses server thresholds and falls back when empty', () {
      final serverLevels = [
        AdventurerGrade.fromJson({
          'level': 3,
          'name': 'Adventurer',
          'min_xp': 600,
          'max_xp': 1200,
          'badge_icon': 'Terrain',
          'badge_color': '#16A34A',
        }),
        AdventurerGrade.fromJson({
          'level': 1,
          'name': 'Beginner',
          'min_xp': 0,
          'max_xp': 200,
          'badge_icon': 'Hiking',
          'badge_color': '#64748B',
        }),
        AdventurerGrade.fromJson({
          'level': 2,
          'name': 'Explorer',
          'min_xp': 200,
          'max_xp': 600,
          'badge_icon': 'Compass',
          'badge_color': '#2563EB',
        }),
      ];

      expect(AdventurerGrade.fromXpWithLevels(150, serverLevels).level, 1);
      expect(AdventurerGrade.fromXpWithLevels(250, serverLevels).level, 2);
      expect(AdventurerGrade.fromXpWithLevels(650, serverLevels).level, 3);

      // Empty server list falls back to static AdventurerGrade.fromXp
      expect(AdventurerGrade.fromXpWithLevels(250, const []).level, 1);
      expect(AdventurerGrade.fromXpWithLevels(350, const []).level, 2);
    });
  });

  group('PostingShareTemplate.fromJson', () {
    test('parses template payload completely', () {
      final tpl = PostingShareTemplate.fromJson({
        'id': 'tpl-transparent',
        'template_name': 'Jejak WISGO — Stiker Transparan PNG (IG Story / TikTok)',
        'watermark_text': 'Dijelajahi bersama WISGO',
        'qr_download_url': 'https://wisgo.sumbarprov.go.id/download',
        'qr_image_url': 'https://api.qrserver.com/v1/create-qr-code/?size=250x250&data=wisgo',
        'background_banner_url': 'https://wisgo.sumbarprov.go.id/assets/banner.jpg',
        'badge_placeholder_text': 'Stiker Tipografi 3-Blok Transparan + QR Unduh WISGO',
        'preview_mode': 'transparent_sticker',
      });

      expect(tpl.id, 'tpl-transparent');
      expect(
        tpl.templateName,
        'Jejak WISGO — Stiker Transparan PNG (IG Story / TikTok)',
      );
      expect(tpl.watermarkText, 'Dijelajahi bersama WISGO');
      expect(tpl.qrDownloadUrl, 'https://wisgo.sumbarprov.go.id/download');
      expect(
        tpl.qrImageUrl,
        'https://api.qrserver.com/v1/create-qr-code/?size=250x250&data=wisgo',
      );
      expect(
        tpl.backgroundBannerUrl,
        'https://wisgo.sumbarprov.go.id/assets/banner.jpg',
      );
      expect(
        tpl.badgePlaceholderText,
        'Stiker Tipografi 3-Blok Transparan + QR Unduh WISGO',
      );
      expect(tpl.previewMode, 'transparent_sticker');
    });
  });

  group('GamificationService Live Multi-Challenge, XP & Claim 2-Tahap', () {
    setUp(() {
      ApiClient.testHttpClient = MockClient((_) async => http.Response('', 503));
      ApiConfig.clearAuth();
      GamificationService.instance.allowLocalCheckInFallback = false;
      GamificationService.instance.resetToBaseline();
    });

    tearDown(() {
      ApiClient.testHttpClient = null;
      ApiConfig.clearAuth();
      GamificationService.instance.allowLocalCheckInFallback = false;
      GamificationService.instance.resetToBaseline();
    });

    test(
      'syncPassportFromBackend reconciles dynamic server levels, server XP, and multiple challenges',
      () async {
        final service = GamificationService.instance;
        ApiConfig.setAuthSession(
          token: 'jwt-tdd-sync',
          user: const UserProfile(
            id: 'usr-tdd-01',
            phoneNumber: '08120000001',
            fullName: 'Rina Penjelajah',
          ),
        );

        service.passportFetcherOverride = ({String? userId}) async {
          return ApiResponse.success(
            message: 'OK',
            data: {
              'total_xp': 50,
              'total_points': 100,
              'approved_challenge_xp': 0,
              'manual_bonus_xp': 0,
              'levels': [
                {
                  'level': 1,
                  'name': 'Beginner',
                  'min_xp': 0,
                  'max_xp': 50,
                },
                {
                  'level': 2,
                  'name': 'Explorer',
                  'min_xp': 50,
                  'max_xp': 200,
                },
                {
                  'level': 3,
                  'name': 'Adventurer',
                  'min_xp': 200,
                  'max_xp': 500,
                },
              ],
              'spots': [
                {
                  'id': 'dest-001',
                  'name': 'Lembah Harau',
                  'regency': 'Kab. Lima Puluh Kota',
                  'latitude': -0.1023,
                  'longitude': 100.6728,
                  'badge_name': 'Lencana Lembah Harau',
                  'is_completed': true,
                },
                {
                  'id': 'dest-002',
                  'name': 'Jam Gadang',
                  'regency': 'Kota Bukittinggi',
                  'latitude': -0.30519,
                  'longitude': 100.36947,
                  'badge_name': 'Lencana Jam Gadang',
                  'is_completed': false,
                },
              ],
            },
          );
        };

        service.challengesFetcherOverride = ({String? userId}) async {
          return ApiResponse.success(
            message: 'OK',
            data: {
              'challenges': [
                {
                  'id': 'chl-progres',
                  'title': 'Ekspedisi Alam',
                  'target_destination_count': 3,
                  'target_destination_ids': ['dest-001', 'dest-002', 'dest-003'],
                  'progress_count': 1,
                  'matched_destination_ids': ['dest-001'],
                  'reward_points': 200,
                  'claim_status': 'DALAM_PROGRES',
                },
                {
                  'id': 'chl-siap',
                  'title': 'Jejak Budaya',
                  'target_destination_count': 2,
                  'target_destination_ids': ['dest-003', 'dest-013'],
                  'progress_count': 2,
                  'matched_destination_ids': ['dest-003', 'dest-013'],
                  'reward_points': 300,
                  'claim_status': 'SIAP_KLAIM',
                },
                {
                  'id': 'chl-terkirim',
                  'title': 'Rute Geopark',
                  'target_destination_count': 1,
                  'target_destination_ids': ['dest-001'],
                  'progress_count': 1,
                  'matched_destination_ids': ['dest-001'],
                  'reward_points': 150,
                  'claim_status': 'HADIAH_TERKIRIM',
                  'certificate_code': 'CERT-GEO-01',
                },
              ],
            },
          );
        };

        await service.syncPassportFromBackend();

        expect(service.currentXp, 50);
        expect(service.currentPoints, 100);
        expect(service.approvedChallengeXp, 0);
        expect(service.manualBonusXp, 0);
        expect(service.grades.length, 3);
        expect(service.currentGrade.level, 2);
        expect(service.currentGrade.name, 'Explorer');
        expect(service.nextGrade?.level, 3);
        expect(service.nextLevelMinXp, 200);
        expect(service.xpIntoCurrentLevel, 0);
        expect(service.xpSpanForCurrentLevel, 150);

        expect(service.challenges.length, 3);
        expect(service.challenges[0].claimStatus, 'DALAM_PROGRES');
        expect(service.challenges[1].claimStatus, 'SIAP_KLAIM');
        expect(service.challenges[2].claimStatus, 'HADIAH_TERKIRIM');
        expect(service.challenges[2].isRewardDelivered, isTrue);
      },
    );

    test(
      'claimChallengeReward enforces 2-stage flow: rejects 400 cleanly and transitions to SIAP_KLAIM without premature XP',
      () async {
        final service = GamificationService.instance;
        service.allowLocalCheckInFallback = false;
        ApiConfig.setAuthSession(
          token: 'jwt-tdd-claim',
          user: const UserProfile(
            id: 'usr-tdd-02',
            phoneNumber: '08120000002',
            fullName: 'Budi Klaim',
          ),
        );

        service.challengesFetcherOverride = ({String? userId}) async {
          return ApiResponse.success(
            message: 'OK',
            data: {
              'challenges': [
                {
                  'id': 'chl-alam',
                  'title': 'Misi Lembah & Air Terjun',
                  'target_destination_count': 2,
                  'target_destination_ids': ['dest-001', 'dest-019'],
                  'progress_count': 1,
                  'matched_destination_ids': ['dest-001'],
                  'reward_points': 250,
                  'claim_status': 'DALAM_PROGRES',
                },
              ],
            },
          );
        };
        await service.syncChallengesFromBackend();

        // 1. Server error 400 -> gagal, status tetap DALAM_PROGRES, pesan error tersimpan
        service.claimChallengeFetcherOverride = ({
          required String challengeId,
          String? userId,
        }) async {
          return ApiResponse.error(
            statusCode: 400,
            message: 'Progres destinasi belum memenuhi target tantangan.',
          );
        };

        final errResult = await service.claimChallengeReward('chl-alam');
        expect(errResult.success, isFalse);
        expect(
          errResult.message,
          'Progres destinasi belum memenuhi target tantangan.',
        );
        expect(
          service.lastChallengeSyncError,
          'Progres destinasi belum memenuhi target tantangan.',
        );
        expect(service.challenges.first.claimStatus, 'DALAM_PROGRES');
        expect(service.currentXp, 0);

        // 2. Server sukses SIAP_KLAIM -> menunggu verifikasi Admin Dispar, XP belum ditambah
        service.claimChallengeFetcherOverride = ({
          required String challengeId,
          String? userId,
        }) async {
          return ApiResponse.success(
            message: 'Klaim dikirim dan menunggu verifikasi Admin Dispar.',
            data: {
              'status': 'SIAP_KLAIM',
              'claimed_at': '2026-11-26T09:00:00Z',
            },
          );
        };

        final okResult = await service.claimChallengeReward('chl-alam');
        expect(okResult.success, isTrue);
        expect(okResult.challenge?.claimStatus, 'SIAP_KLAIM');
        expect(service.challenges.first.claimStatus, 'SIAP_KLAIM');
        expect(service.challenges.first.isWaitingAdminApproval, isTrue);
        expect(service.challenges.first.isRewardDelivered, isFalse);
        expect(service.currentXp, 0);
      },
    );

    test(
      'syncShareTemplatesFromBackend updates shareTemplates and primaryShareTemplate',
      () async {
        final service = GamificationService.instance;

        expect(service.primaryShareTemplate.id, 'tpl-transparent');
        expect(
          service.primaryShareTemplate.watermarkText,
          'Dijelajahi bersama WISGO',
        );
        expect(
          service.primaryShareTemplate.qrDownloadUrl,
          'https://wisgo.sumbarprov.go.id/download',
        );

        service.shareTemplatesFetcherOverride = () async {
          return ApiResponse.success(
            message: 'OK',
            data: {
              'templates': [
                {
                  'id': 'tpl-custom-sumbar',
                  'template_name': 'Stiker Jejak Sumbar 2026',
                  'watermark_text': 'Jelajah Sumbar • WISGO Official',
                  'qr_download_url': 'https://wisgo.sumbarprov.go.id/unduh',
                  'qr_image_url':
                      'https://api.qrserver.com/v1/create-qr-code/?data=wisgo',
                  'preview_mode': 'transparent_sticker',
                },
              ],
            },
          );
        };

        final templates = await service.syncShareTemplatesFromBackend();
        expect(templates.length, 1);
        expect(service.shareTemplates.length, 1);
        expect(
          service.primaryShareTemplate.watermarkText,
          'Jelajah Sumbar • WISGO Official',
        );
        expect(
          service.primaryShareTemplate.qrDownloadUrl,
          'https://wisgo.sumbarprov.go.id/unduh',
        );
      },
    );

    test(
      'submitCheckInToBackend increments only challenges targeting the checked-in destination',
      () async {
        final service = GamificationService.instance;
        service.allowLocalCheckInFallback = true;
        ApiConfig.setAuthSession(
          token: 'jwt-tdd-checkin-target',
          user: const UserProfile(
            id: 'usr-tdd-03',
            phoneNumber: '08120000003',
            fullName: 'Citra Checkin',
          ),
        );

        service.challengesFetcherOverride = ({String? userId}) async {
          return ApiResponse.success(
            message: 'OK',
            data: {
              'challenges': [
                {
                  'id': 'chl-harau',
                  'title': 'Jejak Harau',
                  'target_destination_count': 2,
                  'target_destination_ids': ['dest-001', 'dest-002'],
                  'progress_count': 0,
                  'matched_destination_ids': <String>[],
                  'claim_status': 'DALAM_PROGRES',
                },
                {
                  'id': 'chl-mandeh',
                  'title': 'Jejak Mandeh',
                  'target_destination_count': 1,
                  'target_destination_ids': ['dest-005'],
                  'progress_count': 0,
                  'matched_destination_ids': <String>[],
                  'claim_status': 'DALAM_PROGRES',
                },
              ],
            },
          );
        };
        await service.syncChallengesFromBackend();

        final harauSpot =
            service.passportSpots.firstWhere((s) => s.id == 'dest-001');
        final res = await service.submitCheckInToBackend(
          spot: harauSpot,
          latitude: harauSpot.latitude,
          longitude: harauSpot.longitude,
        );

        expect(res.success, isTrue);
        expect(service.challenges[0].currentCheckpoints, 1);
        expect(service.challenges[0].matchedDestinationIds, ['dest-001']);
        expect(service.challenges[1].currentCheckpoints, 0);
        expect(service.challenges[1].matchedDestinationIds, isEmpty);
      },
    );
  });

  group('ChallengesListSheet & TravelShareCardSheet UI Integration', () {
    setUp(() {
      ApiClient.testHttpClient = MockClient((_) async => http.Response('', 503));
      ApiConfig.clearAuth();
      GamificationService.instance.allowLocalCheckInFallback = false;
      GamificationService.instance.resetToBaseline();
    });

    tearDown(() {
      ApiClient.testHttpClient = null;
      ApiConfig.clearAuth();
      GamificationService.instance.allowLocalCheckInFallback = false;
      GamificationService.instance.resetToBaseline();
    });

    testWidgets(
      'ChallengesListSheet renders XP breakdown, category filter chips, multi-challenge cards, and 2-stage claim flow',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final service = GamificationService.instance;
        ApiConfig.setAuthSession(
          token: 'jwt-ui-challenges',
          user: const UserProfile(
            id: 'usr-ui-01',
            phoneNumber: '08120000111',
            fullName: 'Dewi Penjelajah',
          ),
        );

        service.passportFetcherOverride = ({String? userId}) async {
          return ApiResponse.success(
            message: 'OK',
            data: {
              'total_xp': 450,
              'total_points': 400,
              'approved_challenge_xp': 150,
              'manual_bonus_xp': 50,
              'levels': [
                {
                  'level': 1,
                  'name': 'Beginner',
                  'title': 'Level 1 – Beginner',
                  'min_xp': 0,
                  'max_xp': 300,
                },
                {
                  'level': 2,
                  'name': 'Explorer',
                  'title': 'Level 2 – Explorer',
                  'min_xp': 300,
                  'max_xp': 700,
                },
                {
                  'level': 3,
                  'name': 'Adventurer',
                  'title': 'Level 3 – Adventurer',
                  'min_xp': 700,
                  'max_xp': 1200,
                },
              ],
              'spots': const [],
            },
          );
        };

        service.challengesFetcherOverride = ({String? userId}) async {
          return ApiResponse.success(
            message: 'OK',
            data: {
              'challenges': [
                {
                  'id': 'chl-progres',
                  'title': 'Ekspedisi Alam Minang',
                  'checkin_tagline': 'Jelajah Lembah & Puncak',
                  'category': 'Alam',
                  'description': 'Kunjungi 3 destinasi alam unggulan.',
                  'target_destination_count': 3,
                  'target_destination_ids': ['dest-001', 'dest-002', 'dest-006'],
                  'target_destinations': ['Lembah Harau', 'Jam Gadang', 'Kelok 9'],
                  'progress_count': 1,
                  'matched_destination_ids': ['dest-001'],
                  'reward_title': 'Lencana Geopark Alam',
                  'reward_points': 200,
                  'claim_status': 'DALAM_PROGRES',
                },
                {
                  'id': 'chl-siap-tap',
                  'title': 'Jejak Budaya Nagari',
                  'checkin_tagline': 'Napak Tilas Minangkabau',
                  'category': 'Budaya',
                  'description': 'Tuntaskan 2 cagar budaya resmi.',
                  'target_destination_count': 2,
                  'target_destination_ids': ['dest-003', 'dest-013'],
                  'target_destinations': ['Istano Pagaruyung', 'Nagari Tuo Pariangan'],
                  'progress_count': 2,
                  'matched_destination_ids': ['dest-003', 'dest-013'],
                  'reward_title': 'Piagam Budaya Sumbar',
                  'reward_points': 300,
                  'claim_status': 'DALAM_PROGRES',
                },
                {
                  'id': 'chl-terkirim',
                  'title': 'Rute Bahari Mandeh',
                  'checkin_tagline': 'Pesona Pesisir Selatan',
                  'category': 'Alam',
                  'description': 'Check-in di kawasan wisata Mandeh.',
                  'target_destination_count': 1,
                  'target_destination_ids': ['dest-005'],
                  'target_destinations': ['Kawasan Mandeh'],
                  'progress_count': 1,
                  'matched_destination_ids': ['dest-005'],
                  'reward_title': 'Voucher Wisata Mandeh',
                  'reward_points': 150,
                  'claim_status': 'HADIAH_TERKIRIM',
                  'certificate_code': 'CERT-SUMBAR-2026-888',
                  'reward_notes': 'Hadiah dikirim oleh Admin Dispar.',
                },
              ],
            },
          );
        };

        service.claimChallengeFetcherOverride = ({
          required String challengeId,
          String? userId,
        }) async {
          return ApiResponse.success(
            message: 'Klaim hadiah dikirim dan menunggu verifikasi Admin Dispar.',
            data: {
              'status': 'SIAP_KLAIM',
              'claimed_at': '2026-11-26T10:00:00Z',
            },
          );
        };

        await service.syncPassportFromBackend();

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: ChallengesListSheet(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Header XP, level title, and XP breakdown
        expect(find.textContaining('450 XP'), findsWidgets);
        expect(find.textContaining('Level 2 – Explorer'), findsOneWidget);
        expect(find.textContaining('Hadiah Tantangan: +150 XP'), findsOneWidget);
        expect(find.textContaining('Bonus Verifikasi: +50 XP'), findsOneWidget);

        // Multi-challenge cards rendered
        expect(find.byKey(const Key('challenge_card_chl-progres')), findsOneWidget);
        expect(find.byKey(const Key('challenge_card_chl-siap-tap')), findsOneWidget);
        expect(find.byKey(const Key('challenge_card_chl-terkirim')), findsOneWidget);

        expect(find.text('Selesaikan 2 spot lagi untuk klaim'), findsOneWidget);
        expect(find.text('Hadiah Diterima'), findsOneWidget);
        expect(find.textContaining('CERT-SUMBAR-2026-888'), findsOneWidget);
        expect(find.textContaining('Hadiah dikirim oleh Admin Dispar.'), findsOneWidget);

        // Filter chip switching
        await tester.tap(find.byKey(const Key('chip_challenge_cat_Budaya')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('challenge_card_chl-siap-tap')), findsOneWidget);
        expect(find.byKey(const Key('challenge_card_chl-progres')), findsNothing);
        expect(find.byKey(const Key('challenge_card_chl-terkirim')), findsNothing);

        await tester.tap(find.byKey(const Key('chip_challenge_cat_Semua')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('challenge_card_chl-progres')), findsOneWidget);
        expect(find.byKey(const Key('challenge_card_chl-siap-tap')), findsOneWidget);

        // Claim challenge -> transitions to SIAP_KLAIM
        final claimBtn = find.byKey(const Key('btn_claim_challenge_chl-siap-tap'));
        await tester.ensureVisible(claimBtn);
        await tester.pumpAndSettle();
        await tester.tap(claimBtn);
        await tester.pumpAndSettle();

        expect(find.text('Menunggu Persetujuan Admin Dispar'), findsOneWidget);
        expect(
          find.text('Klaim hadiah dikirim dan menunggu verifikasi Admin Dispar.'),
          findsOneWidget,
        );
        expect(service.challenges[1].claimStatus, 'SIAP_KLAIM');
      },
    );

    testWidgets(
      'ChallengesListSheet surfaces server error in SnackBar and preserves DALAM_PROGRES on claim failure',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final service = GamificationService.instance;
        service.allowLocalCheckInFallback = false;
        ApiConfig.setAuthSession(
          token: 'jwt-ui-claim-err',
          user: const UserProfile(
            id: 'usr-ui-02',
            phoneNumber: '08120000222',
            fullName: 'Rudi Error Test',
          ),
        );

        service.challengesFetcherOverride = ({String? userId}) async {
          return ApiResponse.success(
            message: 'OK',
            data: {
              'challenges': [
                {
                  'id': 'chl-err',
                  'title': 'Tantangan Uji Galat',
                  'category': 'Alam',
                  'description': 'Target terpenuhi tapi server menolak klaim.',
                  'target_destination_count': 1,
                  'target_destination_ids': ['dest-001'],
                  'target_destinations': ['Lembah Harau'],
                  'progress_count': 1,
                  'matched_destination_ids': ['dest-001'],
                  'reward_title': 'Lencana Uji',
                  'reward_points': 100,
                  'claim_status': 'DALAM_PROGRES',
                },
              ],
            },
          );
        };

        service.claimChallengeFetcherOverride = ({
          required String challengeId,
          String? userId,
        }) async {
          return ApiResponse.error(
            statusCode: 400,
            message: 'Verifikasi klaim ditolak server.',
          );
        };

        await service.syncChallengesFromBackend();

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: ChallengesListSheet(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final claimBtn = find.byKey(const Key('btn_claim_challenge_chl-err'));
        expect(claimBtn, findsOneWidget);
        await tester.ensureVisible(claimBtn);
        await tester.pumpAndSettle();
        await tester.tap(claimBtn);
        await tester.pumpAndSettle();

        expect(find.byType(SnackBar), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(SnackBar),
            matching: find.text('Verifikasi klaim ditolak server.'),
          ),
          findsOneWidget,
        );
        expect(service.challenges.first.claimStatus, 'DALAM_PROGRES');
        expect(find.text('Menunggu Persetujuan Admin Dispar'), findsNothing);
        expect(find.byKey(const Key('btn_claim_challenge_chl-err')), findsOneWidget);
      },
    );

    testWidgets(
      'TravelShareCardSheet renders dynamic watermarkText and qrDownloadUrl from shareTemplatesFetcherOverride',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final service = GamificationService.instance;
        service.shareTemplatesFetcherOverride = () async {
          return ApiResponse.success(
            message: 'OK',
            data: {
              'templates': [
                {
                  'id': 'tpl-sticker-2026',
                  'template_name': 'Stiker Minang 2026',
                  'watermark_text': 'Eksplorasi Minang Official 2026',
                  'qr_download_url': 'https://wisgo.sumbarprov.go.id/promo-2026',
                  'qr_image_url': '',
                  'preview_mode': 'transparent_sticker',
                },
                {
                  'id': 'tpl-card-2026',
                  'template_name': 'Kartu Penuh Minang 2026',
                  'watermark_text': 'Kartu Resmi Pariwisata Sumbar',
                  'qr_download_url': 'https://wisgo.sumbarprov.go.id/card-2026',
                  'qr_image_url': '',
                  'preview_mode': 'full_card',
                },
              ],
            },
          );
        };

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TravelShareCardSheet(
                experience: kSampleTravelExperiences.first,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Default mode is now Kartu Penuh (Full-Bleed Location Poster)
        expect(find.text('Kartu Resmi Pariwisata Sumbar'), findsOneWidget);
        final cardQrPaint = tester.widget<CustomPaint>(
          find.byKey(const Key('qr_share_code_paint')),
        );
        expect(
          (cardQrPaint.painter as WisgoQrCodePainter).qrData,
          'https://wisgo.sumbarprov.go.id/card-2026',
        );

        await tester.tap(find.text('Stiker Transparan (PNG)'));
        await tester.pumpAndSettle();

        expect(find.text('Eksplorasi Minang Official 2026'), findsOneWidget);
        final stickerQrPaint = tester.widget<CustomPaint>(
          find.byKey(const Key('qr_share_code_paint')),
        );
        expect(
          (stickerQrPaint.painter as WisgoQrCodePainter).qrData,
          'https://wisgo.sumbarprov.go.id/promo-2026',
        );
      },
    );
  });
}
