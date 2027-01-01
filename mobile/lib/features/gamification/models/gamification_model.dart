import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

String _parseString(dynamic value, {String fallback = ''}) {
  if (value == null) return fallback;
  final text = value.toString().trim();
  return text.isEmpty ? fallback : text;
}

int _parseInt(dynamic value, {int fallback = 0}) {
  if (value is num) return value.toInt();
  if (value is String) {
    return int.tryParse(value.trim()) ?? fallback;
  }
  return fallback;
}

List<String> _parseStringList(dynamic value) {
  if (value is! List) return const [];
  return value
      .map((item) => item?.toString().trim() ?? '')
      .where((item) => item.isNotEmpty)
      .toList();
}

DateTime? _parseOptionalDateTime(dynamic value) {
  if (value is DateTime) return value;
  if (value is String && value.trim().isNotEmpty) {
    return DateTime.tryParse(value.trim());
  }
  return null;
}

Color? _parseHexColor(String hex) {
  final cleaned = hex.trim().replaceFirst('#', '');
  if (cleaned.length != 6 && cleaned.length != 8) return null;
  final normalized = cleaned.length == 6 ? 'FF$cleaned' : cleaned;
  final parsed = int.tryParse(normalized, radix: 16);
  return parsed != null ? Color(parsed) : null;
}

IconData _parseGradeIcon(String iconName, int level, IconData fallback) {
  switch (iconName.trim().toLowerCase()) {
    case 'hiking':
    case 'footprint':
    case 'footprints':
      return Icons.hiking_rounded;
    case 'compass':
    case 'explore':
      return Icons.explore_rounded;
    case 'terrain':
    case 'mountain':
    case 'map':
      return Icons.terrain_rounded;
    case 'stars':
    case 'star':
    case 'award':
    case 'medal':
      return Icons.stars_rounded;
    case 'crown':
    case 'trophy':
    case 'workspace_premium':
      return Icons.workspace_premium_rounded;
    case 'shield':
      return Icons.verified_user_rounded;
    case 'flag':
      return Icons.flag_rounded;
    default:
      switch (level) {
        case 1:
          return Icons.hiking_rounded;
        case 2:
          return Icons.explore_rounded;
        case 3:
          return Icons.terrain_rounded;
        case 4:
          return Icons.stars_rounded;
        case 5:
          return Icons.workspace_premium_rounded;
        default:
          return fallback;
      }
  }
}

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
  final int maxXp; // Nilai batas atas level ini, atau 3000 untuk Wanderer
  final IconData icon;
  final Color primaryColor;
  final Color accentColor;
  final String description;
  final String perks;
  final int minTrips;
  final int minCheckpoints;
  final String badgeIconName;
  final String badgeColorHex;
  final String perkDescription;

  const AdventurerGrade({
    required this.level,
    required this.name,
    this.title = '',
    required this.minXp,
    this.maxXp = 0,
    required this.icon,
    required this.primaryColor,
    required this.accentColor,
    this.description = '',
    this.perks = '',
    this.minTrips = 0,
    this.minCheckpoints = 0,
    this.badgeIconName = '',
    this.badgeColorHex = '',
    String? perkDescription,
  }) : perkDescription = perkDescription ?? perks;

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

  static List<AdventurerGrade> get grades => allGrades;

  factory AdventurerGrade.fromJson(Map<String, dynamic> json) {
    final level = _parseInt(json['level'], fallback: 1);
    final fallbackGrade = allGrades.firstWhere(
      (g) => g.level == level,
      orElse: () => level1Beginner,
    );
    final name = _parseString(json['name'], fallback: fallbackGrade.name);
    final title = _parseString(
      json['title'],
      fallback: 'Level $level – $name',
    );
    final minXp = _parseInt(json['min_xp'], fallback: fallbackGrade.minXp);
    final maxXp = _parseInt(json['max_xp'], fallback: fallbackGrade.maxXp);
    final minTrips = _parseInt(json['min_trips'], fallback: 0);
    final minCheckpoints = _parseInt(json['min_checkpoints'], fallback: 0);
    final badgeIconName = _parseString(json['badge_icon']);
    final badgeColorHex = _parseString(json['badge_color']);
    final perkDesc = _parseString(
      json['perk_description'],
      fallback: fallbackGrade.perks,
    );
    final parsedColor = _parseHexColor(badgeColorHex);
    final resolvedPrimary = parsedColor ?? fallbackGrade.primaryColor;
    final resolvedAccent = parsedColor ?? fallbackGrade.accentColor;

    return AdventurerGrade(
      level: level,
      name: name,
      title: title,
      minXp: minXp,
      maxXp: maxXp,
      icon: _parseGradeIcon(badgeIconName, level, fallbackGrade.icon),
      primaryColor: resolvedPrimary,
      accentColor: resolvedAccent,
      description: _parseString(
        json['description'],
        fallback: fallbackGrade.description,
      ),
      perks: perkDesc,
      minTrips: minTrips,
      minCheckpoints: minCheckpoints,
      badgeIconName: badgeIconName,
      badgeColorHex: badgeColorHex,
      perkDescription: perkDesc,
    );
  }

  static AdventurerGrade fromXp(int xp) {
    if (xp >= 2000) return level5Wanderer;
    if (xp >= 1200) return level4Trailblazer;
    if (xp >= 700) return level3Adventurer;
    if (xp >= 300) return level2Explorer;
    return level1Beginner;
  }

  static AdventurerGrade fromXpWithLevels(int xp, List<AdventurerGrade> levels) {
    if (levels.isEmpty) return fromXp(xp);
    final sorted = List<AdventurerGrade>.from(levels)
      ..sort((a, b) => a.level.compareTo(b.level));
    var current = sorted.first;
    for (final item in sorted) {
      if (xp >= item.minXp) {
        current = item;
      }
    }
    return current;
  }
}

/// 3 Tingkatan (Tier) Khusus Kontributor WISGO (Terpisah dari Penjelajah/Penyelenggara):
/// Tier 1 – Kontributor Pemula: 0–2 kontribusi
/// Tier 2 – Kontributor Aktif: 3–7 kontribusi
/// Tier 3 – Kontributor Utama: 8+ kontribusi
class ContributorTier {
  final int tier;
  final String name;
  final int minContributions;
  final int? nextTierTarget;
  final IconData icon;
  final Color primaryColor;
  final String description;

  const ContributorTier({
    required this.tier,
    required this.name,
    required this.minContributions,
    required this.nextTierTarget,
    required this.icon,
    required this.primaryColor,
    required this.description,
  });

  static const ContributorTier tier1Pemula = ContributorTier(
    tier: 1,
    name: 'Kontributor Pemula',
    minContributions: 0,
    nextTierTarget: 3,
    icon: Icons.volunteer_activism_rounded,
    primaryColor: AppColors.forest,
    description:
        'Baru mulai berkontribusi mengusulkan lokasi, foto destinasi, atau info kondisi lapangan.',
  );

  static const ContributorTier tier2Aktif = ContributorTier(
    tier: 2,
    name: 'Kontributor Aktif',
    minContributions: 3,
    nextTierTarget: 8,
    icon: Icons.auto_awesome_rounded,
    primaryColor: AppColors.pinNavigasiBiru,
    description:
        'Rutin memperkaya foto per destinasi, usulan hidden gem, dan laporan lapangan terverifikasi.',
  );

  static const ContributorTier tier3Utama = ContributorTier(
    tier: 3,
    name: 'Kontributor Utama',
    minContributions: 8,
    nextTierTarget: null,
    icon: Icons.workspace_premium_rounded,
    primaryColor: AppColors.goldMinang,
    description:
        'Kontributor terpercaya & kurator utama rekomendasi wisata Sumatera Barat.',
  );

  static const List<ContributorTier> allTiers = [
    tier1Pemula,
    tier2Aktif,
    tier3Utama,
  ];

  static ContributorTier fromContributionCount(int count) {
    if (count >= 8) return tier3Utama;
    if (count >= 3) return tier2Aktif;
    return tier1Pemula;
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
  final bool _isCompletedOverride;
  final String badgeRewardId;
  final List<String> checkpointLocations;
  final String rewardLabel;
  final bool isRewardClaimed;
  final String checkinTagline;
  final String category;
  final List<String> targetDestinationIds;
  final List<String> targetDestinations;
  final List<String> matchedDestinationIds;
  final String rewardType;
  final int durationDays;
  final int participantCount;
  final int completedCount;
  final bool isActive;
  final String claimStatus; // 'DALAM_PROGRES' | 'SIAP_KLAIM' | 'HADIAH_TERKIRIM'
  final String certificateCode;
  final String certificateUrl;
  final String rewardNotes;
  final DateTime? claimedAt;
  final DateTime? approvedAt;

  const ChallengeMission({
    required this.id,
    required this.title,
    this.tagline = '',
    required this.description,
    this.region = 'Sumatera Barat',
    required this.targetCheckpoints,
    required this.currentCheckpoints,
    int xpReward = 0,
    int? rewardXp,
    this.pointsReward = 0,
    bool isCompleted = false,
    this.badgeRewardId = '',
    this.checkpointLocations = const [],
    this.rewardLabel = '',
    this.isRewardClaimed = false,
    this.checkinTagline = '',
    this.category = 'Semua',
    this.targetDestinationIds = const [],
    this.targetDestinations = const [],
    this.matchedDestinationIds = const [],
    this.rewardType = 'XP',
    this.durationDays = 90,
    this.participantCount = 0,
    this.completedCount = 0,
    this.isActive = true,
    this.claimStatus = 'DALAM_PROGRES',
    this.certificateCode = '',
    this.certificateUrl = '',
    this.rewardNotes = '',
    this.claimedAt,
    this.approvedAt,
  })  : xpReward = rewardXp ?? xpReward,
        _isCompletedOverride = isCompleted;

  int get rewardXp => xpReward;

  bool get isTargetMet =>
      targetCheckpoints > 0 && currentCheckpoints >= targetCheckpoints;

  bool get isCompleted =>
      _isCompletedOverride ||
      isTargetMet ||
      claimStatus == 'SIAP_KLAIM' ||
      claimStatus == 'HADIAH_TERKIRIM';

  bool get isWaitingAdminApproval => claimStatus == 'SIAP_KLAIM';

  bool get isRewardDelivered =>
      claimStatus == 'HADIAH_TERKIRIM' || isRewardClaimed;

  double get progressRatio => targetCheckpoints > 0
      ? (currentCheckpoints / targetCheckpoints).clamp(0.0, 1.0)
      : 0.0;

  int get progressPercent => (progressRatio * 100).toInt();

  factory ChallengeMission.fromJson(Map<String, dynamic> json) {
    final targetIds = _parseStringList(json['target_destination_ids']);
    final targetNames = _parseStringList(json['target_destinations']);
    final matchedIds = _parseStringList(json['matched_destination_ids']);

    final rawTargetCount = _parseInt(json['target_destination_count'], fallback: 0);
    final targetCount = rawTargetCount > 0
        ? rawTargetCount
        : (targetIds.isNotEmpty ? targetIds.length : 1);

    final progressCount = _parseInt(
      json['progress_count'],
      fallback: matchedIds.length,
    );

    final checkinTagline = _parseString(json['checkin_tagline']);
    final tagline = checkinTagline.isNotEmpty
        ? checkinTagline
        : _parseString(json['tagline']);
    final category = _parseString(json['category'], fallback: 'Semua');
    final rewardLabel = _parseString(
      json['reward_title'],
      fallback: _parseString(json['reward_label']),
    );
    final rewardPoints = _parseInt(
      json['reward_points'],
      fallback: _parseInt(json['reward_xp'], fallback: 0),
    );

    final rawClaimStatus = _parseString(json['claim_status']).toUpperCase();
    final claimStatus = rawClaimStatus.isNotEmpty
        ? rawClaimStatus
        : (progressCount >= targetCount ? 'SIAP_KLAIM' : 'DALAM_PROGRES');

    return ChallengeMission(
      id: _parseString(json['id']),
      title: _parseString(json['title']),
      tagline: tagline,
      checkinTagline: checkinTagline,
      category: category,
      description: _parseString(json['description']),
      region: _parseString(
        json['region'],
        fallback: category.isNotEmpty ? category : 'Sumatera Barat',
      ),
      targetCheckpoints: targetCount,
      currentCheckpoints: progressCount,
      xpReward: rewardPoints,
      pointsReward: rewardPoints,
      badgeRewardId: _parseString(json['badge_reward_id']),
      checkpointLocations: targetNames.isNotEmpty ? targetNames : targetIds,
      rewardLabel: rewardLabel,
      isRewardClaimed: claimStatus == 'HADIAH_TERKIRIM',
      targetDestinationIds: targetIds,
      targetDestinations: targetNames,
      matchedDestinationIds: matchedIds,
      rewardType: _parseString(json['reward_type'], fallback: 'XP'),
      durationDays: _parseInt(json['duration_days'], fallback: 90),
      participantCount: _parseInt(json['participant_count'], fallback: 0),
      completedCount: _parseInt(json['completed_count'], fallback: 0),
      isActive: json['is_active'] is bool ? json['is_active'] as bool : true,
      claimStatus: claimStatus,
      certificateCode: _parseString(json['certificate_code']),
      certificateUrl: _parseString(json['certificate_url']),
      rewardNotes: _parseString(json['reward_notes']),
      claimedAt: _parseOptionalDateTime(json['claimed_at']),
      approvedAt: _parseOptionalDateTime(json['approved_at']),
    );
  }

  ChallengeMission copyWith({
    int? currentCheckpoints,
    bool? isCompleted,
    bool? isRewardClaimed,
    List<String>? matchedDestinationIds,
    String? claimStatus,
    String? certificateCode,
    String? certificateUrl,
    String? rewardNotes,
    DateTime? claimedAt,
    DateTime? approvedAt,
    int? participantCount,
    int? completedCount,
    bool? isActive,
  }) {
    final newCount = currentCheckpoints ?? this.currentCheckpoints;
    final nextClaimStatus = claimStatus ?? this.claimStatus;
    final done = isCompleted ??
        (_isCompletedOverride ||
            (targetCheckpoints > 0 && newCount >= targetCheckpoints) ||
            nextClaimStatus == 'SIAP_KLAIM' ||
            nextClaimStatus == 'HADIAH_TERKIRIM');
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
      rewardLabel: rewardLabel,
      isRewardClaimed:
          isRewardClaimed ?? (nextClaimStatus == 'HADIAH_TERKIRIM' || this.isRewardClaimed),
      checkinTagline: checkinTagline,
      category: category,
      targetDestinationIds: targetDestinationIds,
      targetDestinations: targetDestinations,
      matchedDestinationIds: matchedDestinationIds ?? this.matchedDestinationIds,
      rewardType: rewardType,
      durationDays: durationDays,
      participantCount: participantCount ?? this.participantCount,
      completedCount: completedCount ?? this.completedCount,
      isActive: isActive ?? this.isActive,
      claimStatus: nextClaimStatus,
      certificateCode: certificateCode ?? this.certificateCode,
      certificateUrl: certificateUrl ?? this.certificateUrl,
      rewardNotes: rewardNotes ?? this.rewardNotes,
      claimedAt: claimedAt ?? this.claimedAt,
      approvedAt: approvedAt ?? this.approvedAt,
    );
  }
}

/// Template Kartu Bagikan / Stiker Jejak WISGO (sinkron dengan `/gamification/share-templates`)
class PostingShareTemplate {
  final String id;
  final String templateName;
  final String watermarkText;
  final String qrDownloadUrl;
  final String qrImageUrl;
  final String backgroundBannerUrl;
  final String badgePlaceholderText;
  final String previewMode; // 'transparent_sticker' | 'full_card'

  const PostingShareTemplate({
    required this.id,
    required this.templateName,
    required this.watermarkText,
    required this.qrDownloadUrl,
    required this.qrImageUrl,
    this.backgroundBannerUrl = '',
    this.badgePlaceholderText = '',
    this.previewMode = 'transparent_sticker',
  });

  factory PostingShareTemplate.fromJson(Map<String, dynamic> json) {
    return PostingShareTemplate(
      id: _parseString(json['id']),
      templateName: _parseString(json['template_name']),
      watermarkText: _parseString(json['watermark_text']),
      qrDownloadUrl: _parseString(json['qr_download_url']),
      qrImageUrl: _parseString(json['qr_image_url']),
      backgroundBannerUrl: _parseString(json['background_banner_url']),
      badgePlaceholderText: _parseString(json['badge_placeholder_text']),
      previewMode: _parseString(
        json['preview_mode'],
        fallback: 'transparent_sticker',
      ),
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
  final String? imageAsset;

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
    this.imageAsset,
  });

  /// Mengembalikan path aset gambar lokal yang paling sesuai dengan destinasi.
  String get resolvedImageAsset =>
      imageAsset ?? resolveAssetForDestination(destinationTitle);

  static String resolveAssetForDestination(String title) {
    final q = title.toLowerCase();
    if (q.contains('pagaruyung') || q.contains('istano')) {
      return 'assets/images/activity_pagaruyung.jpg';
    }
    if (q.contains('lembah anai') || q.contains('anai') || q.contains('air terjun')) {
      return 'assets/images/activity_lembah_anai.jpg';
    }
    if (q.contains('kelok 9') || q.contains('kelok sembilan')) {
      return 'assets/images/activity_kelok9.jpg';
    }
    if (q.contains('pariangan') || q.contains('nagari tuo')) {
      return 'assets/images/activity_pariangan.jpg';
    }
    if (q.contains('mandeh') || q.contains('pantai') || q.contains('pulau')) {
      return 'assets/images/splash_bg_3.jpg';
    }
    if (q.contains('harau') || q.contains('sarasah')) {
      return 'assets/images/splash_bg_2.jpg';
    }
    return 'assets/images/splash_bg_1.jpg';
  }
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
  final int xpReward;
  final int? xpEarned;
  final int checkinRadiusM;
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
    this.xpReward = 50,
    this.xpEarned,
    this.checkinRadiusM = 200,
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
    final parsedXp = _parseInt(json['xp_reward'], fallback: 50);
    final parsedEarned = _parseInt(json['xp_earned'], fallback: 0);
    final parsedRadius = _parseInt(json['checkin_radius_m'], fallback: 200);
    final safeRadius = (parsedRadius >= 50 && parsedRadius <= 2000) ? parsedRadius : 200;
    return PassportSpotItem(
      id: (json['id'] ?? '').toString().trim(),
      name: (json['name'] ?? '').toString().trim(),
      regency: (json['regency'] ?? '').toString().trim(),
      latitude: (json['latitude'] is num) ? (json['latitude'] as num).toDouble() : 0.0,
      longitude: (json['longitude'] is num) ? (json['longitude'] as num).toDouble() : 0.0,
      badgeName: (json['badge_name'] ?? '').toString().trim(),
      qrPlacardCode: (json['qr_placard_code'] ?? '').toString().trim(),
      xpReward: parsedXp > 0 ? parsedXp : 50,
      xpEarned: parsedEarned > 0 ? parsedEarned : null,
      checkinRadiusM: safeRadius,
      isCompleted: json['is_completed'] == true,
      completedAt: parsedDate,
    );
  }

  PassportSpotItem copyWith({
    int? xpReward,
    int? xpEarned,
    int? checkinRadiusM,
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
      xpReward: xpReward ?? this.xpReward,
      xpEarned: xpEarned ?? this.xpEarned,
      checkinRadiusM: checkinRadiusM ?? this.checkinRadiusM,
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
