import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

/// 5 Tingkatan (Grade) Petualang WISGO:
/// Level 1 – Beginner: 0–299 XP (awal / 1 perjalanan atau check-in pertama)
/// Level 2 – Explorer: 300–699 XP
/// Level 3 – Adventurer: 700–1.199 XP
/// Level 4 – Trailblazer: 1.200–1.999 XP
/// Level 5 – Wanderer: 2.000+ XP (Puncak Penjelajah Ranah Minang)
class AdventurerGrade {
  final int level;
  final String name;
  final String title;
  final int minXp;
  final int maxXp; // Nilai batas atas level ini, atau 2000 untuk Wanderer
  final IconData icon;
  final Color primaryColor;
  final Color accentColor;
  final String description;
  final String perks;

  const AdventurerGrade({
    required this.level,
    required this.name,
    required this.title,
    required this.minXp,
    required this.maxXp,
    required this.icon,
    required this.primaryColor,
    required this.accentColor,
    required this.description,
    required this.perks,
  });

  static const AdventurerGrade level1Beginner = AdventurerGrade(
    level: 1,
    name: 'Beginner',
    title: 'Level 1 – Beginner',
    minXp: 0,
    maxXp: 300,
    icon: Icons.hiking_rounded,
    primaryColor: AppColors.muted,
    accentColor: AppColors.muted,
    description: 'Langkah awal penjelajahan di Ranah Minang.',
    perks: 'Akses Peta Wisata & Check-in GPS Pertama',
  );

  static const AdventurerGrade level2Explorer = AdventurerGrade(
    level: 2,
    name: 'Explorer',
    title: 'Level 2 – Explorer',
    minXp: 300,
    maxXp: 700,
    icon: Icons.explore_rounded,
    primaryColor: AppColors.pinNavigasiBiru,
    accentColor: AppColors.infoBorder,
    description: 'Menjelajah berbagai destinasi nagari dan rute budaya.',
    perks: 'Stempel Paspor Digital & Diskon Tiket Nagari 5%',
  );

  static const AdventurerGrade level3Adventurer = AdventurerGrade(
    level: 3,
    name: 'Adventurer',
    title: 'Level 3 – Adventurer',
    minXp: 700,
    maxXp: 1200,
    icon: Icons.terrain_rounded,
    primaryColor: AppColors.success,
    accentColor: AppColors.success,
    description: 'Menaklukkan jalur alam, air terjun, dan lembah ikonik.',
    perks: 'Audio Guide Budaya Offline & Lencana Khusus Geotourist',
  );

  static const AdventurerGrade level4Trailblazer = AdventurerGrade(
    level: 4,
    name: 'Trailblazer',
    title: 'Level 4 – Trailblazer',
    minXp: 1200,
    maxXp: 2000,
    icon: Icons.stars_rounded,
    primaryColor: AppColors.warning,
    accentColor: AppColors.warning,
    description: 'Perintis rute terpencil & penjelajah aktif Sumatera Barat.',
    perks: 'Tier Platinum Geode Ranking & Rekomendasi Khusus Dispar',
  );

  static const AdventurerGrade level5Wanderer = AdventurerGrade(
    level: 5,
    name: 'Wanderer',
    title: 'Level 5 – Wanderer',
    minXp: 2000,
    maxXp: 3000,
    icon: Icons.workspace_premium_rounded,
    primaryColor: AppColors.goldMinang,
    accentColor: AppColors.goldSoft,
    description: 'Puncak Penjelajah Agung Ranah Minang sejati.',
    perks: 'Apresiasi Pemprov Sumbar, Paspor Emas & Peringkat Elit',
  );

  static const List<AdventurerGrade> allGrades = [
    level1Beginner,
    level2Explorer,
    level3Adventurer,
    level4Trailblazer,
    level5Wanderer,
  ];

  static AdventurerGrade fromXp(int xp) {
    if (xp >= 2000) return level5Wanderer;
    if (xp >= 1200) return level4Trailblazer;
    if (xp >= 700) return level3Adventurer;
    if (xp >= 300) return level2Explorer;
    return level1Beginner;
  }
}

/// Model Lencana (Badge) Gamifikasi
class GamificationBadge {
  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final bool isUnlocked;
  final DateTime? unlockedAt;
  final int xpReward;
  final String category; // 'grade' | 'destination' | 'challenge' | 'culture'
  final String requirementDescription;

  const GamificationBadge({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    this.isUnlocked = false,
    this.unlockedAt,
    this.xpReward = 100,
    this.category = 'destination',
    required this.requirementDescription,
  });

  GamificationBadge copyWith({
    bool? isUnlocked,
    DateTime? unlockedAt,
  }) {
    return GamificationBadge(
      id: id,
      title: title,
      subtitle: subtitle,
      icon: icon,
      color: color,
      isUnlocked: isUnlocked ?? this.isUnlocked,
      unlockedAt: unlockedAt ?? this.unlockedAt,
      xpReward: xpReward,
      category: category,
      requirementDescription: requirementDescription,
    );
  }
}

/// Model Misi Tantangan (Challenge Mission)
class ChallengeMission {
  final String id;
  final String title;
  final String tagline;
  final String description;
  final String region;
  final int targetCheckpoints;
  final int currentCheckpoints;
  final int xpReward;
  final int pointsReward;
  final bool isCompleted;
  final String badgeRewardId;
  final List<String> checkpointLocations;

  const ChallengeMission({
    required this.id,
    required this.title,
    required this.tagline,
    required this.description,
    required this.region,
    required this.targetCheckpoints,
    required this.currentCheckpoints,
    required this.xpReward,
    required this.pointsReward,
    this.isCompleted = false,
    required this.badgeRewardId,
    required this.checkpointLocations,
  });

  double get progressRatio => targetCheckpoints > 0
      ? (currentCheckpoints / targetCheckpoints).clamp(0.0, 1.0)
      : 0.0;

  int get progressPercent => (progressRatio * 100).toInt();

  ChallengeMission copyWith({
    int? currentCheckpoints,
    bool? isCompleted,
  }) {
    final newCount = currentCheckpoints ?? this.currentCheckpoints;
    final done = isCompleted ?? (newCount >= targetCheckpoints);
    return ChallengeMission(
      id: id,
      title: title,
      tagline: tagline,
      description: description,
      region: region,
      targetCheckpoints: targetCheckpoints,
      currentCheckpoints: newCount,
      xpReward: xpReward,
      pointsReward: pointsReward,
      isCompleted: done,
      badgeRewardId: badgeRewardId,
      checkpointLocations: checkpointLocations,
    );
  }
}

/// Riwayat Aktivitas & Check-In Log
class CheckInActivity {
  final String id;
  final String destinationTitle;
  final String region;
  final DateTime timestamp;
  final int xpEarned;
  final int pointsEarned;
  final String note;
  final IconData icon;
  final Color iconColor;

  const CheckInActivity({
    required this.id,
    required this.destinationTitle,
    required this.region,
    required this.timestamp,
    required this.xpEarned,
    required this.pointsEarned,
    required this.note,
    this.icon = Icons.pin_drop_rounded,
    this.iconColor = AppColors.success,
  });
}

/// Spot Ikonik Paspor Digital Minang (sinkron dengan tabel `passport_iconic_spots` + `destinations`)
class PassportSpotItem {
  final String id;
  final String name;
  final String regency;
  final double latitude;
  final double longitude;
  final String badgeName;
  final String qrPlacardCode;
  final bool isCompleted;
  final DateTime? completedAt;
  final double? distanceMeters;

  const PassportSpotItem({
    required this.id,
    required this.name,
    required this.regency,
    required this.latitude,
    required this.longitude,
    required this.badgeName,
    this.qrPlacardCode = '',
    this.isCompleted = false,
    this.completedAt,
    this.distanceMeters,
  });

  factory PassportSpotItem.fromJson(Map<String, dynamic> json) {
    final completedRaw = json['completed_at'];
    DateTime? parsedDate;
    if (completedRaw is String && completedRaw.trim().isNotEmpty) {
      parsedDate = DateTime.tryParse(completedRaw);
    }
    return PassportSpotItem(
      id: (json['id'] ?? '').toString().trim(),
      name: (json['name'] ?? '').toString().trim(),
      regency: (json['regency'] ?? '').toString().trim(),
      latitude: (json['latitude'] is num) ? (json['latitude'] as num).toDouble() : 0.0,
      longitude: (json['longitude'] is num) ? (json['longitude'] as num).toDouble() : 0.0,
      badgeName: (json['badge_name'] ?? '').toString().trim(),
      qrPlacardCode: (json['qr_placard_code'] ?? '').toString().trim(),
      isCompleted: json['is_completed'] == true,
      completedAt: parsedDate,
    );
  }

  PassportSpotItem copyWith({
    bool? isCompleted,
    DateTime? completedAt,
    double? distanceMeters,
  }) {
    return PassportSpotItem(
      id: id,
      name: name,
      regency: regency,
      latitude: latitude,
      longitude: longitude,
      badgeName: badgeName,
      qrPlacardCode: qrPlacardCode,
      isCompleted: isCompleted ?? this.isCompleted,
      completedAt: completedAt ?? this.completedAt,
      distanceMeters: distanceMeters ?? this.distanceMeters,
    );
  }
}

/// Sertifikat Digital Resmi Gubernur Sumatera Barat (persisten di `governor_certificates`)
class GovernorCertificateModel {
  final String certificateId;
  final String recipientName;
  final DateTime issuedAt;
  final int totalSpotsVisited;
  final String signatoryTitle;
  final String signatoryName;
  final String verificationUrl;

  const GovernorCertificateModel({
    required this.certificateId,
    required this.recipientName,
    required this.issuedAt,
    required this.totalSpotsVisited,
    required this.signatoryTitle,
    required this.signatoryName,
    required this.verificationUrl,
  });

  factory GovernorCertificateModel.fromJson(Map<String, dynamic> json) {
    final issuedRaw = json['issued_at'];
    return GovernorCertificateModel(
      certificateId: (json['certificate_id'] ?? '').toString().trim(),
      recipientName: (json['recipient_name'] ?? '').toString().trim(),
      issuedAt: (issuedRaw is String ? DateTime.tryParse(issuedRaw) : null) ?? DateTime.now(),
      totalSpotsVisited: (json['total_spots_visited'] is num)
          ? (json['total_spots_visited'] as num).toInt()
          : 10,
      signatoryTitle: (json['signatory_title'] ?? 'Gubernur Sumatera Barat').toString(),
      signatoryName: (json['signatory_name'] ?? 'H. Mahyeldi Ansharullah, S.P.').toString(),
      verificationUrl: (json['verification_url'] ?? '').toString(),
    );
  }
}

/// Hasil Eksekusi Check-In
class CheckInResult {
  final bool success;
  final bool alreadyCheckedIn;
  final double? distanceMeters;
  final String destinationTitle;
  final String region;
  final int xpEarned;
  final int pointsEarned;
  final bool leveledUp;
  final AdventurerGrade oldGrade;
  final AdventurerGrade newGrade;
  final ChallengeMission? updatedChallenge;
  final GamificationBadge? unlockedBadge;
  final String message;

  const CheckInResult({
    required this.success,
    this.alreadyCheckedIn = false,
    this.distanceMeters,
    required this.destinationTitle,
    required this.region,
    required this.xpEarned,
    required this.pointsEarned,
    required this.leveledUp,
    required this.oldGrade,
    required this.newGrade,
    this.updatedChallenge,
    this.unlockedBadge,
    required this.message,
  });
}
