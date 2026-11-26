import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rancakin_mobile/features/gamification/models/gamification_model.dart';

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
}
