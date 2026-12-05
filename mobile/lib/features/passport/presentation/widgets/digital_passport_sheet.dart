import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/auth_guard_dialog.dart';
import '../../../gamification/models/gamification_model.dart';
import '../../../gamification/services/gamification_service.dart';
import '../../../gamification/widgets/hybrid_gps_checkin_dialog.dart';
import '../../../gamification/widgets/level_up_dialog.dart';

/// Item 18 & Use Case Diagram:
/// Tantangan Menaklukkan Destinasi (Input Admin)
/// -> Scan QR dengan metode check-in GPS (≤ 200m)
/// -> Koleksi Stempel & Lencana di Paspor Digital
/// -> Geode ranking (Papan Peringkat Spasial Wisatawan)
/// -> Full 10/10: Terbuka Sertifikat Digital & Notifikasi Reward dari Admin Dispar
class DigitalPassportSheet extends StatefulWidget {
  const DigitalPassportSheet({super.key});

  @override
  State<DigitalPassportSheet> createState() => _DigitalPassportSheetState();
}

class _DigitalPassportSheetState extends State<DigitalPassportSheet> {
  final GamificationService _gamification = GamificationService.instance;

  List<PassportSpotItem> get _spots => _gamification.passportSpots;
  int get _unlockedCount => _gamification.completedStampsCount;
  int get _requiredCount => _gamification.requiredStampsCount;
  bool get _isChallengeCompleted => _gamification.isEligibleForCertificate;

  void _onGamificationUpdated() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _gamification.addListener(_onGamificationUpdated);
    _gamification.syncPassportFromBackend();
  }

  @override
  void dispose() {
    _gamification.removeListener(_onGamificationUpdated);
    super.dispose();
  }

  Future<void> _verifyGpsCheckIn({PassportSpotItem? initialSpot}) async {
    if (!mounted) return;
    final result = await showHybridGpsCheckInDialog(
      context,
      initialSpot: initialSpot,
    );
    if (!mounted || result == null || !result.success) return;

    if (result.leveledUp) {
      LevelUpDialog.show(
        context: context,
        oldGrade: result.oldGrade,
        newGrade: result.newGrade,
        totalXp: _gamification.currentXp,
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.alreadyCheckedIn
                ? 'ℹ️ ${result.message}'
                : '📍 ${result.message}',
          ),
          backgroundColor:
              result.alreadyCheckedIn ? const Color(0xFFB45309) : AppColors.forest,
        ),
      );
    }

    if (_isChallengeCompleted && !result.alreadyCheckedIn) {
      _showRewardFromAdminNotification();
    }
  }

  void _openGeodeRankingModal() {
    bool isLoading = true;
    String? errorMsg;
    List<Map<String, dynamic>> leaderboard = [];
    bool initialized = false;

    Future<void> fetchLeaderboard(StateSetter setSheetState) async {
      setSheetState(() {
        isLoading = true;
        errorMsg = null;
      });
      try {
        final resp = await ApiService.getGamificationLeaderboard(limit: 20);
        if (!mounted) return;
        if (resp.isSuccess && resp.data is Map<String, dynamic>) {
          final raw = (resp.data as Map<String, dynamic>)['leaderboard'];
          final parsed = <Map<String, dynamic>>[];
          if (raw is List) {
            for (final item in raw) {
              if (item is Map<String, dynamic>) {
                parsed.add(item);
              }
            }
          }
          setSheetState(() {
            leaderboard = parsed;
            isLoading = false;
          });
          return;
        }
        setSheetState(() {
          isLoading = false;
          errorMsg = resp.message.isNotEmpty
              ? resp.message
              : 'Gagal memuat papan peringkat dari server.';
        });
      } catch (_) {
        if (!mounted) return;
        setSheetState(() {
          isLoading = false;
          errorMsg = 'Tidak dapat terhubung ke server untuk memuat papan peringkat.';
        });
      }
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setSheetState) {
          if (!initialized) {
            initialized = true;
            Future.microtask(() => fetchLeaderboard(setSheetState));
          }

          final currentUid = ApiConfig.isAuthenticated ? ApiConfig.currentUserId : '';
          Map<String, dynamic>? myEntry;
          for (final entry in leaderboard) {
            if (currentUid.isNotEmpty &&
                (entry['user_id']?.toString() ?? '') == currentUid) {
              myEntry = entry;
              break;
            }
          }
          final myRankText = myEntry != null
              ? 'Peringkat #${myEntry['rank']} Se-Sumbar'
              : (_unlockedCount > 0 ? 'Sinkronisasi Peringkat...' : 'Belum Masuk Peringkat');
          final myTierText = myEntry != null
              ? 'Tier ${myEntry['tier'] ?? 'Silver'}'
              : (_unlockedCount >= _requiredCount
                  ? 'Tier Diamond'
                  : _unlockedCount >= 7
                      ? 'Tier Platinum'
                      : _unlockedCount >= 4
                          ? 'Tier Gold'
                          : _unlockedCount >= 1
                              ? 'Tier Silver'
                              : 'Tier Bronze');
          final myPoints = myEntry != null
              ? (myEntry['geode_points'] is num ? (myEntry['geode_points'] as num).toInt() : _gamification.currentPoints)
              : _gamification.currentPoints;

          return Container(
            height: MediaQuery.of(context).size.height * 0.85,
            decoration: const BoxDecoration(
              color: AppColors.cream,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.leaderboard_rounded, color: AppColors.forest, size: 24),
                        SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'GEODE RANKING PENJELAJAH',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: AppColors.forest, letterSpacing: 0.8),
                            ),
                            Text(
                              'Peringkat Live Database Wisatawan Minang',
                              style: TextStyle(fontSize: 11, color: AppColors.muted),
                            ),
                          ],
                        ),
                      ],
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const Divider(),
                const SizedBox(height: 6),

                // User's Geode Status Card
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppColors.forest, AppColors.ink],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('POSISI ANDA SAAT INI', style: TextStyle(fontSize: 11, color: AppColors.sage, fontWeight: FontWeight.w800)),
                                Text(myRankText, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white)),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.goldMinang,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(myTierText, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Colors.white)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          Column(
                            children: [
                              Text('$myPoints GP', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.goldSoft)),
                              const Text('Skor Geode', style: TextStyle(fontSize: 11, color: AppColors.sage)),
                            ],
                          ),
                          Container(width: 1, height: 24, color: Colors.white24),
                          Column(
                            children: [
                              Text('$_unlockedCount/$_requiredCount', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white)),
                              const Text('Ditaklukkan', style: TextStyle(fontSize: 11, color: AppColors.sage)),
                            ],
                          ),
                          Container(width: 1, height: 24, color: Colors.white24),
                          Column(
                            children: [
                              Text('${_gamification.currentXp} XP', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white)),
                              const Text('Total XP', style: TextStyle(fontSize: 11, color: AppColors.sage)),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Button: Muat Ulang Geode Ranking dari Database
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: isLoading ? null : () => fetchLeaderboard(setSheetState),
                    icon: isLoading
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.sync_rounded, size: 16, color: AppColors.forest),
                    label: Text(
                      isLoading ? 'Memuat Peringkat Live...' : 'Muat Ulang Peringkat Live',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.forest),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppColors.forest),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                const Text(
                  'LEADERBOARD PENJELAJAH RANAH MINANG (LIVE):',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.muted, letterSpacing: 1),
                ),
                const SizedBox(height: 8),

                // Leaderboard List
                Expanded(
                  child: isLoading
                      ? const Center(child: CircularProgressIndicator(color: AppColors.forest))
                      : errorMsg != null
                          ? Center(
                              child: Text(
                                errorMsg!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
                              ),
                            )
                          : leaderboard.isEmpty
                              ? const Center(
                                  child: Text(
                                    'Belum ada peserta yang mencatat stempel Check-In.\nJadilah penjelajah pertama di papan peringkat!',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(fontSize: 11.5, color: AppColors.muted, height: 1.45),
                                  ),
                                )
                              : ListView.builder(
                                  itemCount: leaderboard.length,
                                  itemBuilder: (context, idx) {
                                    final item = leaderboard[idx];
                                    final rank = (item['rank'] is num) ? (item['rank'] as num).toInt() : idx + 1;
                                    final uid = item['user_id']?.toString() ?? '';
                                    final name = item['full_name']?.toString() ?? 'Penjelajah Minang';
                                    final stamps = (item['total_stamps'] is num) ? (item['total_stamps'] as num).toInt() : 0;
                                    final req = (item['required_stamps'] is num) ? (item['required_stamps'] as num).toInt() : _requiredCount;
                                    final pts = (item['geode_points'] is num) ? (item['geode_points'] as num).toInt() : 0;
                                    final tier = item['tier']?.toString() ?? 'Silver';
                                    final isMe = currentUid.isNotEmpty && uid == currentUid;
                                    return _buildLeaderboardItem(
                                      rank,
                                      name,
                                      '$stamps/$req Destinasi',
                                      'Terverifikasi GPS',
                                      '$pts GP',
                                      tier,
                                      rank == 1,
                                      isMe: isMe,
                                    );
                                  },
                                ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildLeaderboardItem(int rank, String name, String dest, String dist, String score, String tier, bool isLeader, {bool isMe = false}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isMe ? AppColors.creamSubtle : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isMe ? AppColors.goldMinang : AppColors.sageBorder,
          width: isMe ? 2 : 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: rank == 1
                  ? AppColors.goldSoft
                  : rank == 2
                      ? const Color(0xFFB0B7BD)
                      : rank == 3
                          ? const Color(0xFFCD7F32)
                          : AppColors.cream,
            ),
            alignment: Alignment.center,
            child: Text(
              '#$rank',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w900,
                color: rank <= 3 ? Colors.white : AppColors.ink,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: isMe ? FontWeight.w900 : FontWeight.bold,
                          color: isMe ? AppColors.warningDark : AppColors.ink,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isMe) ...[
                      const SizedBox(width: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                        decoration: BoxDecoration(
                          color: AppColors.goldMinang,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text('Saya', style: TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ],
                ),
                Text('$dest • $dist', style: const TextStyle(fontSize: 11, color: AppColors.muted)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(score, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: AppColors.forest)),
              Text('Tier $tier', style: const TextStyle(fontSize: 11, color: AppColors.muted)),
            ],
          ),
        ],
      ),
    );
  }

  void _showRewardFromAdminNotification() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cream,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Row(
          children: [
            Icon(Icons.notifications_active_rounded, color: AppColors.goldMinang, size: 28),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'NOTIFIKASI REWARD RESMI ADMIN DISPAR',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.forest),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.creamSubtle,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.goldMinang),
              ),
              child: const Row(
                children: [
                  Icon(Icons.workspace_premium_rounded, color: AppColors.goldMinang, size: 28),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Selamat! Anda telah MENAKLUKKAN 10 DESTINASI SUMBAR yang ditentukan oleh Admin Dispar!',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.ink),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              '🎁 Hadiah Resmi dari Dinas Pariwisata Prov. Sumbar:',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.ink),
            ),
            const SizedBox(height: 4),
            const Text(
              '• 1x Plakat Emas Miniatur Rumah Gadang Penjelajah\n'
              '• Sertifikat Digital Berbarcode Resmi Kepala Dispar\n'
              '• Voucher Cinderamata Kerajinan Tenun Pandai Sikek\n'
              '• Bebas Biaya Retribusi 1 Tahun di Kawasan Perda Prov.',
              style: TextStyle(fontSize: 11.5, color: Colors.black87, height: 1.4),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.sage,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'Kode Klaim Reward: REWARD-DISPAR-10SUMBAR-2026',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.forest),
              ),
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              AuthGuard.check(
                context,
                featureName: 'Cetak Sertifikat Gubernur',
                requireCompleteProfile: true,
                onAuthenticated: _showDigitalCertificateModal,
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.forest,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Lihat Sertifikat Digital', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
          ),
        ],
      ),
    );
  }

  Future<void> _showDigitalCertificateModal() async {
    if (!mounted) return;
    final cert = await _gamification.claimGovernorCertificate();
    if (!mounted) return;
    final recipientName = (cert?.recipientName.isNotEmpty == true)
        ? cert!.recipientName
        : (ApiConfig.isAuthenticated && ApiConfig.currentUser?.fullName.isNotEmpty == true
            ? ApiConfig.currentUser!.fullName
            : (ApiConfig.currentUserName.isNotEmpty
                ? ApiConfig.currentUserName
                : 'Wisatawan Teladan WisGo'));
    final certNumber = (cert?.certificateId.isNotEmpty == true)
        ? cert!.certificateId
        : 'Menunggu Penerbitan Server';
    final signatoryName = (cert?.signatoryName.isNotEmpty == true)
        ? cert!.signatoryName
        : 'H. Mahyeldi Ansharullah, S.P. (Gubernur Sumbar)';
    final totalSpots = cert?.totalSpotsVisited ?? _unlockedCount;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        height: MediaQuery.of(context).size.height * 0.88,
        decoration: const BoxDecoration(
          color: Color(0xFFFFFDF8),
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.workspace_premium_rounded, color: AppColors.goldMinang, size: 24),
                    SizedBox(width: 8),
                    Text(
                      'SERTIFIKAT DIGITAL RESMI',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: AppColors.forest),
                    ),
                  ],
                ),
                IconButton(
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const Divider(),
            Expanded(
              child: ListView(
                children: [
                  // Certificate Border Frame
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.goldMinang, width: 3),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.goldMinang.withValues(alpha: 0.15),
                          blurRadius: 15,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        // Header
                        const Text(
                          'PEMERINTAH PROVINSI SUMATERA BARAT',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: AppColors.muted),
                        ),
                        const Text(
                          'DINAS PARIWISATA',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 1.5, color: AppColors.forest),
                        ),
                        const SizedBox(height: 8),
                        Container(height: 2, width: 80, color: AppColors.goldMinang),
                        const SizedBox(height: 14),
                        const Text(
                          'PIAGAM PENGHARGAAN',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.goldMinang, letterSpacing: 1),
                        ),
                        Text(
                          'PENAKLUK $totalSpots DESTINASI UNGGULAN RANAH MINANG',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.ink),
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'Diberikan kepada wisatawan terhormat:',
                          style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: AppColors.muted),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          recipientName,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.ink),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Telah berhasil menyelesaikan Tantangan Menaklukkan $totalSpots Destinasi Unggulan Sumatera Barat dengan verifikasi scan check-in GPS resmi (≤ 200m) di seluruh kawasan wisata binaan Dispar.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 11, color: Colors.black87, height: 1.4),
                        ),
                        const SizedBox(height: 18),
                        // Signature & Hologram Stamp
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'No. Reg: $certNumber',
                                    style: const TextStyle(fontSize: 11, color: AppColors.muted),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const Text('Verifikasi: GPS Geofence Valid', style: TextStyle(fontSize: 11, color: AppColors.forest, fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: AppColors.cream,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: AppColors.warmBorder),
                                    ),
                                    child: const Text('Hologram Valid', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.goldMinang)),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  const Text('Gubernur & Kepala Dispar', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.ink)),
                                  const SizedBox(height: 25),
                                  Container(height: 1, width: 110, color: Colors.black45),
                                  const SizedBox(height: 2),
                                  Text(
                                    signatoryName,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(fontSize: 11, color: AppColors.muted),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    key: const Key('btn_download_governor_cert'),
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final downloadUrl = ApiService.getGovernorCertificateDownloadUrl();
                      final uri = Uri.tryParse(downloadUrl);
                      bool launched = false;
                      if (uri != null) {
                        try {
                          launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
                        } catch (_) {
                          launched = false;
                        }
                      }
                      if (!ctx.mounted) return;
                      if (launched) {
                        Navigator.pop(ctx);
                      } else {
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text('Gagal membuka halaman cetak sertifikat ($downloadUrl).'),
                            backgroundColor: const Color(0xFFB91C1C),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.print_rounded, size: 18),
                    label: const Text('Cetak / Unduh Sertifikat PDF', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.forest,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'TANTANGAN RESMI DARI ADMIN DISPAR',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                          color: AppColors.goldMinang,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Tantangan Menaklukkan 10 Destinasi',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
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
          const Divider(height: 1, color: AppColors.warmBorder),

          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                // Passport Cover Card with Challenge Progress
                Container(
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
                        color: AppColors.forest.withValues(alpha: 0.25),
                        blurRadius: 14,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: AppColors.sage.withValues(alpha: 0.25),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'PASPOR DIGITAL WISATAWAN',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: AppColors.cream, letterSpacing: 1.2),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: _isChallengeCompleted ? AppColors.goldMinang : Colors.white24,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '$_unlockedCount / $_requiredCount Ditaklukkan',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'PENGEMBARA RANAH MINANG',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: AppColors.cream,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Selesaikan tantangan dari Admin dengan tiba di lokasi wisata dan melakukan scan check-in GPS. Penuhi 10/10 stempel untuk membuka Sertifikat Digital & Reward Resmi Dispar!',
                        style: TextStyle(fontSize: 11, color: AppColors.sage, height: 1.3),
                      ),
                      const SizedBox(height: 12),
                      // Progress bar
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: _requiredCount > 0 ? (_unlockedCount / _requiredCount) : 0.0,
                          backgroundColor: Colors.white24,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            _isChallengeCompleted ? AppColors.goldSoft : AppColors.sage,
                          ),
                          minHeight: 7,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Action Buttons: Geode Ranking & GPS Check-in
                Row(
                  children: [
                    // Geode Ranking Button
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _openGeodeRankingModal,
                        icon: const Icon(Icons.leaderboard_rounded, size: 16, color: AppColors.goldMinang),
                        label: const Text(
                          'Geode Ranking',
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.goldMinang),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColors.goldMinang, width: 1.5),
                          backgroundColor: AppColors.creamSubtle,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    // Check-in GPS Button
                    Expanded(
                      child: ElevatedButton.icon(
                        key: const Key('btn_checkin_gps'),
                        onPressed: () => AuthGuard.check(
                          context,
                          featureName: 'Klaim Stempel GPS Paspor Minang',
                          onAuthenticated: _verifyGpsCheckIn,
                        ),
                        icon: const Icon(Icons.pin_drop_rounded, size: 16),
                        label: Text(
                          _isChallengeCompleted ? 'Semua Tuntas (10/10)' : 'Check-in Lokasi Tiba',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.forest,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // UNLOCKED CERTIFICATE & REWARD BANNER (Only when 10/10)
                if (_isChallengeCompleted) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.creamSubtle,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.goldMinang, width: 2),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.military_tech_rounded, color: AppColors.goldMinang, size: 24),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'TANTANGAN 10/10 TUNTAS: SERTIFIKAT TERBUKA!',
                                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: AppColors.warningDark),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Anda berhak memperoleh Sertifikat Digital Penjelajah Minang & Notifikasi Reward Resmi dari Admin Dispar.',
                          style: TextStyle(fontSize: 11, color: Colors.black87),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                key: const Key('btn_open_digital_certificate'),
                                onPressed: () => AuthGuard.check(
                                  context,
                                  featureName: 'Cetak Sertifikat Gubernur',
                                  requireCompleteProfile: true,
                                  onAuthenticated: _showDigitalCertificateModal,
                                ),
                                icon: const Icon(Icons.workspace_premium_rounded, size: 16),
                                label: const Text('Buka Sertifikat Digital', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.goldMinang,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              onPressed: _showRewardFromAdminNotification,
                              icon: const Icon(Icons.notifications_active_rounded, size: 16, color: AppColors.forest),
                              label: const Text('Info Reward', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.forest)),
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(color: AppColors.forest),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                const Text(
                  'KOLEKSI 10 STEMPEL & LENCANA RESMI DISPAR',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: AppColors.muted),
                ),
                const SizedBox(height: 10),

                // Grid of Stamps (All 10 Destinations)
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    childAspectRatio: 0.86,
                  ),
                  itemCount: _spots.length,
                  itemBuilder: (ctx, idx) {
                    final spot = _spots[idx];
                    final unlocked = spot.isCompleted;
                    return InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => AuthGuard.check(
                        context,
                        featureName: 'Klaim Stempel GPS Paspor Minang',
                        onAuthenticated: () => _verifyGpsCheckIn(initialSpot: spot),
                      ),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: unlocked ? AppColors.forest : AppColors.sageBorder,
                            width: unlocked ? 2 : 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.04),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: unlocked ? AppColors.sage : AppColors.creamSubtle,
                                border: Border.all(
                                  color: unlocked ? AppColors.terracotta : AppColors.muted,
                                  width: 2,
                                ),
                              ),
                              child: Icon(
                                unlocked ? Icons.verified_rounded : Icons.lock_outline_rounded,
                                size: 24,
                                color: unlocked ? AppColors.terracotta : AppColors.muted,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              spot.name,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: unlocked ? AppColors.ink : AppColors.muted,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              unlocked ? spot.badgeName : spot.regency,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: unlocked ? AppColors.forest : AppColors.muted,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
