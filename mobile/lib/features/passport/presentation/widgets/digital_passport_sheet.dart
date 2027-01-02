import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:rancakin_mobile/core/security/input_security.dart';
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
/// -> Check-in GPS dinamis (50–2000 m sesuai ketetapan Admin Dispar)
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
              : (_requiredCount > 0 && _unlockedCount >= _requiredCount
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
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.forest, letterSpacing: 0.8),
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
                                Text(myRankText, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white)),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.goldMinang,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(myTierText, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          Column(
                            children: [
                              Text('$myPoints GP', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.goldSoft)),
                              const Text('Skor Geode', style: TextStyle(fontSize: 11, color: AppColors.sage)),
                            ],
                          ),
                          Container(width: 1, height: 24, color: Colors.white24),
                          Column(
                            children: [
                              Text('$_unlockedCount/$_requiredCount', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white)),
                              const Text('Ditaklukkan', style: TextStyle(fontSize: 11, color: AppColors.sage)),
                            ],
                          ),
                          Container(width: 1, height: 24, color: Colors.white24),
                          Column(
                            children: [
                              Text('${_gamification.currentXp} XP', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white)),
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
                fontWeight: FontWeight.w800,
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
                          fontWeight: isMe ? FontWeight.w800 : FontWeight.bold,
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
              Text(score, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.forest)),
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
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.forest),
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
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.forest),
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
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: 1.5, color: AppColors.forest),
                        ),
                        const SizedBox(height: 8),
                        Container(height: 2, width: 80, color: AppColors.goldMinang),
                        const SizedBox(height: 14),
                        const Text(
                          'PIAGAM PENGHARGAAN',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.goldMinang, letterSpacing: 1),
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
                          totalSpots > 0
                              ? 'Telah berhasil menuntaskan penjelajahan $totalSpots Destinasi Unggulan Sumatera Barat dengan verifikasi Check-In GPS resmi pada kawasan wisata binaan Dispar.'
                              : 'Telah berhasil mencapai peringkat Tier 5 Paspor Digital WISGO melalui kontribusi penjelajahan resmi pada kawasan wisata binaan Dispar.',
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
                      final launched = await InputSecurity.safeLaunchExternalUrl(
                        downloadUrl,
                        mode: LaunchMode.externalApplication,
                        allowedSchemes: const {'https', 'http'},
                      );
                      if (!ctx.mounted) return;
                      if (launched) {
                        Navigator.pop(ctx);
                      } else {
                        messenger.showSnackBar(
                          const SnackBar(
                            content: Text('Gagal membuka halaman cetak sertifikat. Periksa koneksi Anda.'),
                            backgroundColor: Color(0xFFB91C1C),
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
                          fontSize: 15,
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
                // Passport Cover Card with Authentic Tourism Passport Styling
                Container(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF184932), Color(0xFF0E2C1E)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: AppColors.goldMinang.withValues(alpha: 0.48),
                      width: 1.3,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.forest.withValues(alpha: 0.28),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    children: [
                      // Subtle Compass Emblem Watermark
                      Positioned(
                        right: -24,
                        top: -20,
                        child: Icon(
                          Icons.explore_outlined,
                          size: 132,
                          color: Colors.white.withValues(alpha: 0.06),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(7),
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: 0.18),
                                    ),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.menu_book_rounded,
                                        size: 12,
                                        color: AppColors.goldSoft,
                                      ),
                                      SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          'PASPOR DIGITAL WISATAWAN',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.cream,
                                            letterSpacing: 0.7,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 3.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _isChallengeCompleted
                                        ? AppColors.goldMinang
                                        : Colors.white.withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    '$_unlockedCount / $_requiredCount Ditaklukkan',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'DINAS PARIWISATA PROVINSI SUMATERA BARAT',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.3,
                                color: AppColors.goldSoft.withValues(alpha: 0.92),
                              ),
                            ),
                            const SizedBox(height: 3),
                            const Text(
                              'PENGEMBARA RANAH MINANG',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: AppColors.cream,
                                letterSpacing: 0.7,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              _requiredCount == 0
                                  ? 'Belum ada destinasi check-in aktif yang ditetapkan Admin Dispar. Kumpulkan XP dari tantangan atau usul destinasi baru — capai Tier 5 (${_gamification.tier5LevelName} • ${_gamification.tier5MinXp} XP) agar Sertifikat Gubernur otomatis terbit.'
                                  : 'Kumpulkan XP dari check-in GPS, tantangan, dan usul destinasi baru. Capai Tier 5 (${_gamification.tier5LevelName} • ${_gamification.tier5MinXp} XP) agar Sertifikat Gubernur otomatis terbit.',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.white.withValues(alpha: 0.8),
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 13),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Level ${_gamification.currentGrade.level} • ${_gamification.currentXp}/${_gamification.tier5MinXp} XP',
                                  key: const Key('passport_tier5_xp_label'),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.goldSoft,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    _gamification.isCertificateIssued
                                        ? 'Sertifikat Tier 5 Terbit'
                                        : (_isChallengeCompleted
                                            ? 'Sertifikat Tier 5 Siap Dibuka'
                                            : '${_gamification.xpToTier5} XP lagi menuju Tier 5'),
                                    key: const Key('passport_tier5_status_label'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.end,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white.withValues(alpha: 0.78),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: LinearProgressIndicator(
                                value: _gamification.isCertificateIssued
                                    ? 1.0
                                    : _gamification.tier5ProgressRatio,
                                backgroundColor: Colors.white24,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  _isChallengeCompleted
                                      ? AppColors.goldSoft
                                      : const Color(0xFF6EE7B7),
                                ),
                                minHeight: 7,
                              ),
                            ),
                          ],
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
                        icon: const Icon(Icons.leaderboard_rounded, size: 15, color: AppColors.goldMinang),
                        label: const Text(
                          'Geode Ranking',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.goldMinang),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColors.goldMinang, width: 1.5),
                          backgroundColor: AppColors.creamSubtle,
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    // Check-in GPS Button
                    Expanded(
                      child: ElevatedButton.icon(
                        key: const Key('btn_checkin_gps'),
                        onPressed: _spots.isEmpty
                            ? null
                            : () => AuthGuard.check(
                                  context,
                                  featureName: 'Klaim Stempel GPS Paspor Minang',
                                  onAuthenticated: _verifyGpsCheckIn,
                                ),
                        icon: const Icon(Icons.pin_drop_rounded, size: 16),
                        label: Text(
                          _spots.isEmpty
                              ? 'Belum Ada Titik'
                              : (_isChallengeCompleted
                                  ? 'Semua Tuntas ($_unlockedCount/$_requiredCount)'
                                  : 'Check-in Lokasi Tiba'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.forest,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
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
                        Row(
                          children: [
                            const Icon(Icons.military_tech_rounded, color: AppColors.goldMinang, size: 24),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _gamification.isCertificateIssued
                                    ? 'SERTIFIKAT GUBERNUR TERBIT (TIER 5)'
                                    : 'TIER 5 TERCAPAI: SERTIFIKAT TERBUKA!',
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.warningDark),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Selamat! Sertifikat Digital resmi Gubernur Sumatera Barat Anda telah tersedia untuk dilihat dan diunduh.',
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

                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'KOLEKSI ${_spots.length} STEMPEL & LENCANA RESMI DISPAR',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.9,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (_spots.isNotEmpty)
                      Text(
                        'Ketuk stempel',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.forest.withValues(alpha: 0.8),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),

                // Grid of Realistic Passport Stamps or Honest Empty State
                if (_spots.isEmpty)
                  Container(
                    key: const Key('passport_empty_spots_state'),
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFDF8),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.warmBorder),
                    ),
                    child: const Column(
                      children: [
                        Icon(
                          Icons.location_searching_rounded,
                          size: 32,
                          color: AppColors.muted,
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Belum ada titik check-in yang ditetapkan Admin',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Daftar stempel Paspor Digital akan otomatis muncul setelah Admin Dispar menetapkan destinasi aktif di server.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.muted,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  GridView.builder(
                    padding: EdgeInsets.zero,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 11,
                      mainAxisSpacing: 11,
                      mainAxisExtent: 214,
                    ),
                    itemCount: _spots.length,
                    itemBuilder: (ctx, idx) =>
                        _buildPassportStampCard(_spots[idx], idx + 1),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static const List<String> _fallbackStampAssets = <String>[
    'assets/images/gambar_asli/01_air_terjun_lubuk_hitam.jpg',
    'assets/images/gambar_asli/03_lembah_harau_sarasah_bunta.jpg',
    'assets/images/gambar_asli/09_istano_basa_pagaruyung.jpg',
    'assets/images/gambar_asli/05_jam_gadang_ngarai_sianok.jpg',
    'assets/images/gambar_asli/04_kapalo_banda_taram.jpg',
    'assets/images/gambar_asli/10_danau_maninjau_kelok_44.jpg',
    'assets/images/gambar_asli/15_pantai_air_manis.jpg',
    'assets/images/gambar_asli/08_kawasan_mandeh.jpg',
    'assets/images/gambar_asli/06_air_terjun_nyarai.jpg',
    'assets/images/gambar_asli/07_nagari_tuo_pariangan.jpg',
  ];

  String _resolveSpotAsset(PassportSpotItem spot, int number) {
    final lower = spot.name.toLowerCase();
    if (lower.contains('lubuk hitam') || lower.contains('cindakir')) {
      return _fallbackStampAssets[0];
    }
    if (lower.contains('harau') || lower.contains('sarasah')) {
      return _fallbackStampAssets[1];
    }
    if (lower.contains('pagaruyung')) return _fallbackStampAssets[2];
    if (lower.contains('jam gadang') || lower.contains('sianok')) {
      return _fallbackStampAssets[3];
    }
    if (lower.contains('singkarak') || lower.contains('taram')) {
      return _fallbackStampAssets[4];
    }
    if (lower.contains('maninjau') || lower.contains('lawang')) {
      return _fallbackStampAssets[5];
    }
    if (lower.contains('air manis') || lower.contains('malin')) {
      return _fallbackStampAssets[6];
    }
    if (lower.contains('mandeh')) return _fallbackStampAssets[7];
    if (lower.contains('anai') || lower.contains('nyarai')) {
      return _fallbackStampAssets[8];
    }
    if (lower.contains('pariangan')) return _fallbackStampAssets[9];
    return _fallbackStampAssets[(number - 1) % _fallbackStampAssets.length];
  }

  String _formatCompletedAt(DateTime? dt) {
    if (dt == null) return 'Terverifikasi GPS';
    final local = dt.toLocal();
    final dd = local.day.toString().padLeft(2, '0');
    final mm = local.month.toString().padLeft(2, '0');
    final hh = local.hour.toString().padLeft(2, '0');
    final min = local.minute.toString().padLeft(2, '0');
    return '$dd/$mm/${local.year} • $hh:$min';
  }

  Widget _buildPassportStampCard(PassportSpotItem spot, int number) {
    final serialLabel = '#${number.toString().padLeft(2, '0')}';
    final unlocked = spot.isCompleted;
    final imageAsset = _resolveSpotAsset(spot, number);
    final distanceMeters = spot.distanceMeters;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _showStampDetailDialog(spot, number),
        child: Container(
          decoration: BoxDecoration(
            color: unlocked ? const Color(0xFFFFFDF8) : const Color(0xFFF4F2EC),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: unlocked
                  ? AppColors.forest.withValues(alpha: 0.35)
                  : AppColors.warmBorder,
              width: unlocked ? 1.3 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.ink.withValues(alpha: unlocked ? 0.06 : 0.03),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Foto Destinasi + Stempel Tinta Paspor Nyata
              SizedBox(
                height: 98,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColorFiltered(
                      colorFilter: unlocked
                          ? const ColorFilter.mode(
                              Colors.transparent,
                              BlendMode.multiply,
                            )
                          : const ColorFilter.matrix(<double>[
                              0.2126, 0.7152, 0.0722, 0, 0,
                              0.2126, 0.7152, 0.0722, 0, 0,
                              0.2126, 0.7152, 0.0722, 0, 0,
                              0, 0, 0, 1, 0,
                            ]),
                      child: Image.asset(
                        imageAsset,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          color: AppColors.sage,
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.landscape_rounded,
                            color: AppColors.forest,
                            size: 28,
                          ),
                        ), cacheWidth: 800),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: unlocked ? 0.22 : 0.42),
                            Colors.black.withValues(alpha: unlocked ? 0.45 : 0.62),
                          ],
                        ),
                      ),
                    ),

                    // Nomor Seri Stempel
                    Positioned(
                      top: 7,
                      left: 7,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6.5,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.52),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Text(
                          serialLabel,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                    ),

                    // Badge XP Reward per Titik Ikonik
                    Positioned(
                      top: 7,
                      right: 7,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6.5,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.goldMinang.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Text(
                          '+${unlocked ? (spot.xpEarned ?? spot.xpReward) : spot.xpReward} XP',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                    ),

                    // Stempel Tinta Paspor (Jika Terbuka) / Gembok (Jika Terkunci)
                    if (unlocked)
                      Positioned(
                        right: 6,
                        bottom: 5,
                        child: _buildRealisticInkSeal(size: 50),
                      )
                    else
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.62),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.35),
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.lock_rounded,
                                size: 12,
                                color: Colors.white,
                              ),
                              SizedBox(width: 4),
                              Text(
                                'Terkunci',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              // Info Destinasi & Status Verifikasi
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        spot.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.8,
                          fontWeight: FontWeight.w800,
                          height: 1.2,
                          color: unlocked ? AppColors.ink : AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            size: 11.5,
                            color: unlocked
                                ? AppColors.terracotta
                                : AppColors.muted,
                          ),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              spot.regency,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 4.5,
                        ),
                        decoration: BoxDecoration(
                          color: unlocked
                              ? AppColors.sage.withValues(alpha: 0.72)
                              : AppColors.warningBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              unlocked
                                  ? Icons.verified_rounded
                                  : Icons.my_location_rounded,
                              size: 11.5,
                              color: unlocked
                                  ? AppColors.forest
                                  : AppColors.warningDark,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                unlocked
                                    ? _formatCompletedAt(spot.completedAt)
                                    : (distanceMeters != null
                                        ? '${(distanceMeters / 1000).toStringAsFixed(1)} km • Radius GPS'
                                        : 'Ketuk untuk Check-in GPS'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: unlocked
                                      ? AppColors.forest
                                      : AppColors.warningDark,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRealisticInkSeal({double size = 50}) {
    return Transform.rotate(
      angle: -0.22,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFFFFF8EE).withValues(alpha: 0.92),
          border: Border.all(
            color: AppColors.terracotta,
            width: 2.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.25),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        padding: const EdgeInsets.all(2.5),
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: AppColors.terracotta.withValues(alpha: 0.75),
              width: 1.0,
            ),
          ),
          alignment: Alignment.center,
          padding: const EdgeInsets.all(3),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'DISPAR',
                  style: TextStyle(
                    fontSize: size * 0.14,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: AppColors.terracotta,
                    height: 1.0,
                  ),
                ),
                Icon(
                  Icons.verified_rounded,
                  size: size * 0.34,
                  color: AppColors.terracotta,
                ),
                Text(
                  'SAH',
                  style: TextStyle(
                    fontSize: size * 0.13,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: AppColors.forest,
                    height: 1.0,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showStampDetailDialog(PassportSpotItem spot, int number) {
    final unlocked = spot.isCompleted;
    final imageAsset = _resolveSpotAsset(spot, number);
    final badgeCode = spot.badgeName.trim().isNotEmpty
        ? spot.badgeName.trim().toUpperCase()
        : (spot.qrPlacardCode.trim().isNotEmpty
            ? spot.qrPlacardCode.trim().toUpperCase()
            : 'PASPOR MINANG');
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFFFFFDF8),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: unlocked ? AppColors.goldMinang : AppColors.warmBorder,
              width: 1.6,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 150,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(
                      imageAsset,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        color: AppColors.forest,
                      ), cacheWidth: 800),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.25),
                            Colors.black.withValues(alpha: 0.72),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      top: 10,
                      left: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'STEMPEL #${number.toString().padLeft(2, '0')} • $badgeCode',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                    ),
                    if (unlocked)
                      Positioned(
                        right: 12,
                        bottom: 10,
                        child: _buildRealisticInkSeal(size: 62),
                      ),
                    Positioned(
                      left: 14,
                      right: 84,
                      bottom: 12,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            spot.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            spot.regency,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white.withValues(alpha: 0.88),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: AppColors.creamSubtle,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.warmBorder),
                      ),
                      child: Text(
                        spot.badgeName.trim().isNotEmpty
                            ? 'Lencana Resmi: "${spot.badgeName.trim()}"'
                            : 'Kunjungi lokasi dan verifikasi GPS untuk mengoleksi stempel resmi Dispar Sumbar.',
                        style: const TextStyle(
                          fontSize: 12,
                          fontStyle: FontStyle.italic,
                          color: AppColors.ink,
                          height: 1.4,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Icon(
                          unlocked
                              ? Icons.verified_rounded
                              : Icons.lock_clock_rounded,
                          size: 16,
                          color: unlocked
                              ? AppColors.forest
                              : AppColors.terracotta,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            unlocked
                                ? 'Terverifikasi GPS • ${_formatCompletedAt(spot.completedAt)}'
                                : (spot.distanceMeters != null
                                    ? 'Belum ditaklukkan (${(spot.distanceMeters! / 1000).toStringAsFixed(1)} km dari posisi Anda)'
                                    : 'Belum ditaklukkan • Lakukan check-in GPS di lokasi'),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: unlocked
                                  ? AppColors.forest
                                  : AppColors.terracotta,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (!unlocked) ...[
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            AuthGuard.check(
                              context,
                              featureName: 'Klaim Stempel GPS Paspor Minang',
                              onAuthenticated: () =>
                                  _verifyGpsCheckIn(initialSpot: spot),
                            );
                          },
                          icon: const Icon(Icons.pin_drop_rounded, size: 16),
                          label: const Text(
                            'Check-in GPS Lokasi Ini',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.terracotta,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.forest,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          'Tutup Stempel',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
