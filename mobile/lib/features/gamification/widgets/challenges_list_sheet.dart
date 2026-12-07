import 'package:flutter/material.dart';
import '../../../core/network/api_config.dart';
import '../../../core/theme/app_colors.dart';
import '../models/gamification_model.dart';
import '../services/gamification_service.dart';

/// Lembar Multi-Tantangan Penjelajah WISGO (sinkron dengan `/gamification/challenges`
/// dan alur klaim 2-tahap: `DALAM_PROGRES` -> `SIAP_KLAIM` -> `HADIAH_TERKIRIM`).
class ChallengesListSheet extends StatefulWidget {
  const ChallengesListSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const ChallengesListSheet(),
    );
  }

  @override
  State<ChallengesListSheet> createState() => _ChallengesListSheetState();
}

class _ChallengesListSheetState extends State<ChallengesListSheet> {
  final GamificationService _service = GamificationService.instance;
  String _selectedCategory = 'Semua';
  final Set<String> _claimingIds = <String>{};

  @override
  void initState() {
    super.initState();
    if (ApiConfig.isAuthenticated) {
      Future.microtask(() {
        if (mounted) {
          _service.syncChallengesFromBackend();
        }
      });
    }
  }

  List<String> _buildCategories(List<ChallengeMission> challenges) {
    final categories = <String>['Semua'];
    for (final item in challenges) {
      final cat = item.category.trim();
      if (cat.isNotEmpty && cat != 'Semua' && !categories.contains(cat)) {
        categories.add(cat);
      }
    }
    return categories;
  }

  Future<void> _handleClaimChallenge(ChallengeMission challenge) async {
    if (_claimingIds.contains(challenge.id)) return;
    setState(() => _claimingIds.add(challenge.id));

    final result = await _service.claimChallengeReward(challenge.id);
    if (!mounted) return;

    setState(() => _claimingIds.remove(challenge.id));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result.message),
        backgroundColor:
            result.success ? AppColors.forest : const Color(0xFFB91C1C),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _service,
      builder: (context, _) {
        final challenges = _service.challenges;
        final categories = _buildCategories(challenges);
        final activeCategory =
            categories.contains(_selectedCategory) ? _selectedCategory : 'Semua';
        final filtered = activeCategory == 'Semua'
            ? challenges
            : challenges
                .where((c) => c.category.trim() == activeCategory)
                .toList();

        return Container(
          height: MediaQuery.of(context).size.height * 0.90,
          decoration: const BoxDecoration(
            color: AppColors.cream,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              // Drag handle
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                decoration: BoxDecoration(
                  color: AppColors.warmBorder,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),

              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 12, 10),
                child: Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'MISI RESMI DINAS PARIWISATA SUMBAR',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.1,
                              color: AppColors.goldMinang,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Daftar Tantangan Penjelajah',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: AppColors.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded, color: AppColors.muted),
                    ),
                  ],
                ),
              ),

              if (_service.isSyncingChallenges)
                const LinearProgressIndicator(
                  minHeight: 2.5,
                  color: AppColors.forest,
                  backgroundColor: AppColors.sage,
                ),

              const Divider(height: 1, color: AppColors.warmBorder),

              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                  children: [
                    if (_service.lastChallengeSyncError != null &&
                        _service.lastChallengeSyncError!.trim().isNotEmpty) ...[
                      _buildErrorBanner(_service.lastChallengeSyncError!.trim()),
                      const SizedBox(height: 12),
                    ],

                    _buildXpLevelCard(),
                    const SizedBox(height: 14),

                    // Dynamic Category Filter Chips
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: categories.map((cat) {
                          final selected = cat == activeCategory;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              key: Key('chip_challenge_cat_$cat'),
                              label: Text(
                                cat,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: selected ? Colors.white : AppColors.ink,
                                ),
                              ),
                              selected: selected,
                              selectedColor: AppColors.forest,
                              backgroundColor: Colors.white,
                              side: BorderSide(
                                color: selected
                                    ? AppColors.forest
                                    : AppColors.sageBorder,
                              ),
                              showCheckmark: false,
                              onSelected: (_) {
                                setState(() => _selectedCategory = cat);
                              },
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 12),

                    if (filtered.isEmpty)
                      _buildEmptyState(activeCategory)
                    else
                      for (final challenge in filtered)
                        _buildChallengeCard(challenge),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.dangerBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: AppColors.danger, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppColors.danger,
              ),
            ),
          ),
          if (ApiConfig.isAuthenticated)
            TextButton(
              onPressed: _service.syncChallengesFromBackend,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.danger,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 30),
              ),
              child: const Text(
                'Coba Lagi',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildXpLevelCard() {
    final grade = _service.currentGrade;
    final next = _service.nextGrade;
    final gradeLabel = grade.title.isNotEmpty ? grade.title : grade.name;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.forest, AppColors.ink],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.forest.withValues(alpha: 0.22),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(grade.icon, color: AppColors.goldSoft, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      gradeLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      next != null
                          ? 'Menuju ${next.name} (${_service.targetXpForNextLevel} XP)'
                          : 'Level Puncak Penjelajah Sumbar',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.sage,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.goldMinang,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${_service.currentXp} XP',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: _service.levelProgressRatio,
              backgroundColor: Colors.white24,
              valueColor: const AlwaysStoppedAnimation<Color>(AppColors.goldSoft),
              minHeight: 7,
            ),
          ),
          if (_service.approvedChallengeXp > 0 || _service.manualBonusXp > 0) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (_service.approvedChallengeXp > 0)
                  _buildXpBreakdownChip(
                    'Hadiah Tantangan: +${_service.approvedChallengeXp} XP',
                  ),
                if (_service.manualBonusXp > 0)
                  _buildXpBreakdownChip(
                    'Bonus Verifikasi: +${_service.manualBonusXp} XP',
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildXpBreakdownChip(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white24),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: AppColors.cream,
        ),
      ),
    );
  }

  Widget _buildEmptyState(String category) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.sageBorder),
      ),
      child: Column(
        children: [
          const Icon(Icons.flag_outlined, size: 34, color: AppColors.muted),
          const SizedBox(height: 8),
          Text(
            category == 'Semua'
                ? 'Belum ada tantangan aktif dari Admin Dispar saat ini.'
                : 'Belum ada tantangan pada kategori "$category".',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.muted,
            ),
          ),
        ],
      ),
    );
  }

  List<({String name, bool matched})> _resolveTargetSpots(ChallengeMission c) {
    final spotsById = <String, String>{
      for (final spot in _service.passportSpots) spot.id: spot.name,
    };

    if (c.targetDestinationIds.isNotEmpty) {
      return [
        for (int i = 0; i < c.targetDestinationIds.length; i++)
          (
            name: (i < c.targetDestinations.length &&
                    c.targetDestinations[i].trim().isNotEmpty)
                ? c.targetDestinations[i].trim()
                : (spotsById[c.targetDestinationIds[i]] ??
                    c.targetDestinationIds[i]),
            matched: c.matchedDestinationIds.contains(c.targetDestinationIds[i]),
          ),
      ];
    }

    final names = c.targetDestinations.isNotEmpty
        ? c.targetDestinations
        : c.checkpointLocations;
    return [
      for (int i = 0; i < names.length; i++)
        (name: names[i], matched: i < c.currentCheckpoints),
    ];
  }

  Widget _buildChallengeCard(ChallengeMission c) {
    final spots = _resolveTargetSpots(c);
    final remainingSpots =
        (c.targetCheckpoints - c.currentCheckpoints).clamp(0, c.targetCheckpoints);
    final isClaiming = _claimingIds.contains(c.id);

    final rewardText = [
      if (c.rewardLabel.isNotEmpty) c.rewardLabel,
      if (c.rewardXp > 0) '+${c.rewardXp} XP',
    ].join(' • ');

    return Container(
      key: Key('challenge_card_${c.id}'),
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: c.isRewardDelivered
              ? AppColors.success
              : c.isWaitingAdminApproval
                  ? AppColors.goldMinang
                  : AppColors.sageBorder,
          width: c.isRewardDelivered || c.isWaitingAdminApproval ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Category & Reward pills
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.sage,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  c.category.isNotEmpty ? c.category : 'Umum',
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.forest,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (rewardText.isNotEmpty)
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.creamSubtle,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.warmBorder),
                    ),
                    child: Text(
                      rewardText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.warningDark,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),

          Text(
            c.title,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w900,
              color: AppColors.ink,
            ),
          ),
          if (c.checkinTagline.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              c.checkinTagline,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppColors.brush,
              ),
            ),
          ],
          if (c.description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              c.description,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.muted,
                height: 1.35,
              ),
            ),
          ],
          const SizedBox(height: 12),

          // Progress Bar
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Progres Kunjungan Spot',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              Text(
                '${c.currentCheckpoints}/${c.targetCheckpoints}',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  color: AppColors.forest,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: c.progressRatio,
              backgroundColor: AppColors.creamSubtle,
              valueColor: AlwaysStoppedAnimation<Color>(
                c.isTargetMet ? AppColors.success : AppColors.forest,
              ),
              minHeight: 7,
            ),
          ),

          if (spots.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text(
              'SPOT IKONIK TARGET:',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 6),
            for (final spot in spots)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Icon(
                      spot.matched
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 15,
                      color: spot.matched ? AppColors.success : AppColors.muted,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        spot.name,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight:
                              spot.matched ? FontWeight.w700 : FontWeight.w500,
                          color: spot.matched ? AppColors.ink : AppColors.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],

          const SizedBox(height: 12),
          _buildClaimSection(c, remainingSpots, isClaiming),
        ],
      ),
    );
  }

  Widget _buildClaimSection(
    ChallengeMission c,
    int remainingSpots,
    bool isClaiming,
  ) {
    if (c.isRewardDelivered) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.successBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.success.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.verified_rounded, size: 16, color: AppColors.success),
                SizedBox(width: 6),
                Text(
                  'Hadiah Diterima',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: AppColors.success,
                  ),
                ),
              ],
            ),
            if (c.certificateCode.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Kode Sertifikat: ${c.certificateCode}',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
            ],
            if (c.rewardNotes.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                c.rewardNotes,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.muted,
                ),
              ),
            ],
          ],
        ),
      );
    }

    if (c.isWaitingAdminApproval) {
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: null,
          icon: const Icon(Icons.hourglass_top_rounded, size: 16),
          label: const Text(
            'Menunggu Persetujuan Admin Dispar',
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
          ),
          style: ElevatedButton.styleFrom(
            disabledBackgroundColor: AppColors.warningBg,
            disabledForegroundColor: AppColors.warningDark,
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: AppColors.goldMinang.withValues(alpha: 0.6),
              ),
            ),
          ),
        ),
      );
    }

    if (c.isTargetMet) {
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          key: Key('btn_claim_challenge_${c.id}'),
          onPressed: isClaiming ? null : () => _handleClaimChallenge(c),
          icon: isClaiming
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.card_giftcard_rounded, size: 16),
          label: Text(
            isClaiming ? 'Mengajukan Klaim...' : 'Klaim Hadiah',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.success,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.creamSubtle,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.warmBorder),
      ),
      child: Row(
        children: [
          const Icon(Icons.lock_clock_rounded, size: 15, color: AppColors.muted),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Selesaikan $remainingSpots spot lagi untuk klaim',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
