import 'dart:async';
import 'package:flutter/material.dart';
import 'package:rancakin_mobile/core/security/safe_logger.dart';
import 'package:flutter/services.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:rancakin_mobile/core/localization/app_locale.dart';
import '../../../core/services/network_gps_monitor_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/wisgo_destination_image.dart';
import '../../auth/services/auth_session.dart';
import '../data/destination_repository.dart';
import '../models/destination_model.dart';
import '../offline_pocket/offline_pocket_screen.dart';
import '../offline_pocket/services/offline_map_tile_service.dart';
import '../offline_pocket/widgets/offline_area_map_viewer_screen.dart';
import 'all_sumbar_news_screen.dart';
import 'sumbar_news_detail_screen.dart';
import 'widgets/morse_sos_modal.dart';
import 'widgets/sumbar_news_section.dart';

/// Layar Mitigasi Jalur Rawan & Kontak Darurat Bencana Sumbar
/// Menyajikan kontak darurat resmi, hotline bebas pulsa, 4 radar koridor ekstrem,
/// serta alat bantu fisik offline (Sirine & Senter Morse).
class HazardSosScreen extends StatefulWidget {
  const HazardSosScreen({super.key});

  @override
  State<HazardSosScreen> createState() => _HazardSosScreenState();
}

class _HazardSosScreenState extends State<HazardSosScreen>
    with TickerProviderStateMixin {
  final DestinationRepository _repository = DestinationRepository();
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _isLoading = true;
  List<EmergencyContactModel> _officialContacts = [];
  List<SumbarNewsModel> _portalNews = [];
  BMKGNowcastStatusModel? _bmkgStatus;
  DateTime _bmkgLastSyncedAt = DateTime.now();
  bool _isRefreshingBmkg = false;
  bool _isSyncingPortalNews = false;
  bool _showAllContacts = false;

  // Status Jaringan & Offline Caching (sinkron global NetworkGpsMonitorService)
  bool _isZeroSignalMode = false;
  final List<Map<String, dynamic>> _offlineSosQueue = [];

  double get _activeLat =>
      NetworkGpsMonitorService.instance.currentPosition.latitude;
  double get _activeLng =>
      NetworkGpsMonitorService.instance.currentPosition.longitude;

  // Sirine Darurat & Live Indicator Pulse
  bool _isSirenActive = false;
  AudioPlayer? _audioPlayer;
  Timer? _sirenHapticTimer;
  late AnimationController _sirenPulseController;
  late AnimationController _liveDotController;

  bool get _isAutomatedWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void initState() {
    super.initState();
    _isZeroSignalMode = NetworkGpsMonitorService.instance.isOffline;
    NetworkGpsMonitorService.instance.addListener(_onGlobalNetworkChanged);
    _sirenPulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _liveDotController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    _loadHazards();
  }

  void _onGlobalNetworkChanged() {
    if (!mounted) return;
    final globalOffline = NetworkGpsMonitorService.instance.isOffline;
    if (globalOffline != _isZeroSignalMode) {
      setState(() => _isZeroSignalMode = globalOffline);
    }
  }

  @override
  void deactivate() {
    if (_isSirenActive) {
      _stopSirenResources();
      _isSirenActive = false;
    }
    super.deactivate();
  }

  @override
  void dispose() {
    NetworkGpsMonitorService.instance.removeListener(_onGlobalNetworkChanged);
    _searchController.dispose();
    _sirenHapticTimer?.cancel();
    _sirenHapticTimer = null;
    _sirenPulseController.dispose();
    _liveDotController.dispose();
    _audioPlayer?.stop();
    _audioPlayer?.dispose();
    super.dispose();
  }

  void _openOfflineMapFromSos() {
    final savedAreas = OfflineMapTileService.instance.downloadedAreas;
    if (savedAreas.isNotEmpty) {
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => OfflineAreaMapViewerScreen(area: savedAreas.first),
        ),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => const OfflinePocketScreen(),
      ),
    );
  }

  void _copyGpsCoordinatesForSms() {
    final coords = AppLocale.tr(
      'DARURAT WISGO! Lokasi GPS saya: ${_activeLat.toStringAsFixed(5)}, ${_activeLng.toStringAsFixed(5)} (https://maps.google.com/?q=${_activeLat.toStringAsFixed(5)},${_activeLng.toStringAsFixed(5)})',
      'WISGO EMERGENCY! My GPS location: ${_activeLat.toStringAsFixed(5)}, ${_activeLng.toStringAsFixed(5)} (https://maps.google.com/?q=${_activeLat.toStringAsFixed(5)},${_activeLng.toStringAsFixed(5)})',
    );
    Clipboard.setData(ClipboardData(text: coords));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.forest,
        behavior: SnackBarBehavior.floating,
        content: Text(
          AppLocale.tr(
            'Koordinat GPS darurat disalin — siap ditempel ke SMS / WhatsApp!',
            'Emergency GPS coordinates copied — ready to paste into SMS / WhatsApp!',
          ),
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  Future<void> _loadHazards() async {
    setState(() => _isLoading = true);
    final results = await Future.wait([
      _repository.getEmergencyContacts(),
      _repository.getSumbarDisasterNews(),
      _repository.getBMKGNowcastAlerts(),
    ]);
    if (!mounted) return;
    setState(() {
      _officialContacts = results[0] as List<EmergencyContactModel>;
      _portalNews = results[1] as List<SumbarNewsModel>;
      _bmkgStatus = results[2] as BMKGNowcastStatusModel;
      _bmkgLastSyncedAt = DateTime.now();
      _isLoading = false;
    });
  }

  Future<void> _refreshBmkgNowcast() async {
    if (_isRefreshingBmkg) return;
    setState(() => _isRefreshingBmkg = true);
    final latest = await _repository.getBMKGNowcastAlerts();
    if (!mounted) return;
    setState(() {
      _bmkgStatus = latest;
      _bmkgLastSyncedAt = DateTime.now();
      _isRefreshingBmkg = false;
    });
  }

  String get _bmkgTimeLabel {
    final hh = _bmkgLastSyncedAt.hour.toString().padLeft(2, '0');
    final mm = _bmkgLastSyncedAt.minute.toString().padLeft(2, '0');
    return '$hh:$mm WIB';
  }

  Future<void> _refreshPortalNews() async {
    setState(() => _isSyncingPortalNews = true);
    final latest = await _repository.getSumbarDisasterNews(refresh: true);
    if (!mounted) return;
    setState(() {
      _portalNews = latest;
      _isSyncingPortalNews = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          AppLocale.tr(
            'Berita live ANTARA Sumbar Pariwisata berhasil diperbarui!',
            'Live ANTARA Sumbar Tourism news updated!',
          ),
        ),
        backgroundColor: AppColors.green800,
      ),
    );
  }

  void _syncOfflineQueue() {
    if (_offlineSosQueue.isEmpty) return;
    final count = _offlineSosQueue.length;
    setState(() {
      _offlineSosQueue.clear();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          AppLocale.tr(
            '$count laporan berhasil disinkronkan ke server WISGO!',
            '$count reports synced to the WISGO server!',
          ),
        ),
        backgroundColor: AppColors.green800,
      ),
    );
  }

  Future<void> _stopSirenResources() async {
    _sirenHapticTimer?.cancel();
    _sirenHapticTimer = null;
    _sirenPulseController.stop();
    _sirenPulseController.reset();
    try {
      await _audioPlayer?.stop();
    } catch (_) {}
  }

  Future<void> _toggleSiren() async {
    final nextActive = !_isSirenActive;
    setState(() => _isSirenActive = nextActive);
    if (nextActive) {
      _sirenPulseController.repeat(reverse: true);
      HapticFeedback.heavyImpact();
      _sirenHapticTimer?.cancel();
      _sirenHapticTimer = Timer.periodic(
        const Duration(milliseconds: 900),
        (_) {
          if (mounted && _isSirenActive) {
            HapticFeedback.heavyImpact();
          }
        },
      );

      if (!_isAutomatedWidgetTest) {
        try {
          _audioPlayer ??= AudioPlayer();
          await _audioPlayer!.setAudioContext(
            AudioContext(
              android: const AudioContextAndroid(
                isSpeakerphoneOn: true,
                stayAwake: true,
                contentType: AndroidContentType.sonification,
                usageType: AndroidUsageType.alarm,
                audioFocus: AndroidAudioFocus.gainTransientMayDuck,
              ),
              iOS: AudioContextIOS(
                category: AVAudioSessionCategory.playback,
                options: const {
                  AVAudioSessionOptions.duckOthers,
                },
              ),
            ),
          );
          await _audioPlayer!.setReleaseMode(ReleaseMode.loop);
          await _audioPlayer!.setVolume(1.0);
          await _audioPlayer!.play(AssetSource('audio/sos_siren.wav'));
        } catch (e) {
          SafeLogger.recordError(
            'SirineSOS',
            e,
            contextNote: 'play siren audio',
          );
        }
      }
    } else {
      await _stopSirenResources();
    }
  }

  void _openMorseModal() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const MorseSosModal(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchQuery.trim().toLowerCase();
    final isSearching = query.isNotEmpty;

    final allHotlines = [
      (
        title: 'SAR Sumbar: 115',
        agency: 'Basarnas Padang / Sumbar',
        number: '115',
        icon: Icons.phone_in_talk_rounded,
        color: AppColors.danger,
      ),
      (
        title: 'BPBD: 112',
        agency: AppLocale.tr(
          'BPBD & Damkar Terpadu',
          'BPBD & Integrated Fire Rescue',
        ),
        number: '112',
        icon: Icons.emergency_rounded,
        color: AppColors.warning,
      ),
      (
        title: AppLocale.tr('Ambulans: 118', 'Ambulance: 118'),
        agency: AppLocale.tr(
          'Layanan Medis Darurat',
          'Emergency Medical Service',
        ),
        number: '118',
        icon: Icons.local_hospital_rounded,
        color: AppColors.forest,
      ),
      (
        title: AppLocale.tr('Polisi: 110', 'Police: 110'),
        agency: AppLocale.tr(
          'Kepolisian RI (Polri)',
          'Indonesian National Police (Polri)',
        ),
        number: '110',
        icon: Icons.local_police_rounded,
        color: AppColors.info,
      ),
    ];

    final filteredHotlines = isSearching
        ? allHotlines.where((h) {
            final hay = '${h.title} ${h.agency} ${h.number}'.toLowerCase();
            return hay.contains(query);
          }).toList()
        : allHotlines;

    final filteredContacts = isSearching
        ? _officialContacts.where((c) {
            final hay =
                '${c.agencyName} ${c.city} ${c.phoneNumber} ${c.agencyType}'
                    .toLowerCase();
            return hay.contains(query);
          }).toList()
        : _officialContacts;

    final filteredNews = isSearching
        ? _wisataDisasterNews.where((n) {
            final hay =
                '${n['title'] ?? ''} ${n['summary'] ?? ''} ${n['portal'] ?? ''} ${n['location'] ?? ''}'
                    .toLowerCase();
            return hay.contains(query);
          }).toList()
        : _wisataDisasterNews;

    final noSearchMatch = isSearching &&
        filteredHotlines.isEmpty &&
        filteredContacts.isEmpty &&
        filteredNews.isEmpty;

    return Scaffold(
      backgroundColor: AppColors.cream100,
      appBar: AppBar(
        title: Text(
          AppLocale.tr(
            'Darurat SOS & Info Bencana',
            'SOS Emergency & Disaster Info',
          ),
        ),
        actions: [
          IconButton(
            tooltip: AppLocale.tr(
              'Segarkan Status Jalur',
              'Refresh Route Status',
            ),
            icon: const Icon(Icons.refresh_rounded, color: AppColors.green800),
            onPressed: _loadHazards,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.green800),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                // 0. MENU SEARCH CEPAT SOS (Hotline, Instansi, & Berita)
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.warmBorder),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.ink.withValues(alpha: 0.03),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (v) => setState(() => _searchQuery = v),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                    decoration: InputDecoration(
                      hintText: AppLocale.tr(
                        'Cari nomor darurat, instansi, atau berita...',
                        'Search hotlines, agencies, or news...',
                      ),
                      hintStyle: const TextStyle(
                        fontSize: 13,
                        color: AppColors.muted,
                      ),
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        size: 20,
                        color: AppColors.forest,
                      ),
                      suffixIcon: isSearching
                          ? IconButton(
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: AppColors.muted,
                              ),
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 13,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                if (noSearchMatch) ...[
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.warmBorder),
                    ),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.search_off_rounded,
                          size: 36,
                          color: AppColors.muted,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          AppLocale.tr(
                            'Tidak ditemukan hasil untuk "$_searchQuery"',
                            'No results found for "$_searchQuery"',
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextButton(
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                          child: Text(
                            AppLocale.tr('Reset Pencarian', 'Reset Search'),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.forest,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                if (!isSearching) ...[
                  // 1. STATUS BAR JARINGAN & OFFLINE CACHING GPS TERAKHIR
                  _buildOfflineCacheStatusBar(),
                  const SizedBox(height: 12),

                  // 1B. CARD REALTIME PERINGATAN DINI CUACA BMKG SUMATERA BARAT
                  _buildBMKGNowcastBanner(),
                  const SizedBox(height: 16),

                  // 1C. PANEL SIAGA OFFLINE & PETA TANPA SINYAL (Prioritas Utama Saat Blank Spot!)
                  if (_isZeroSignalMode) ...[
                    _buildOfflineRescuePanel(),
                    const SizedBox(height: 14),
                    _buildPhysicalRescueToolsCard(),
                    const SizedBox(height: 18),
                  ],
                ],

                // 2. HOTLINE DARURAT SUMATERA BARAT
                if (filteredHotlines.isNotEmpty) ...[
                  Text(
                    AppLocale.tr(
                      'Kontak Darurat Siaga (Bebas Pulsa)',
                      'Toll-Free Emergency Hotlines',
                    ),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.ink900,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (int i = 0; i < filteredHotlines.length; i += 2) ...[
                    Row(
                      children: [
                        Expanded(
                          child: _buildHotlinePill(
                            filteredHotlines[i].title,
                            filteredHotlines[i].agency,
                            filteredHotlines[i].number,
                            filteredHotlines[i].icon,
                            filteredHotlines[i].color,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: i + 1 < filteredHotlines.length
                              ? _buildHotlinePill(
                                  filteredHotlines[i + 1].title,
                                  filteredHotlines[i + 1].agency,
                                  filteredHotlines[i + 1].number,
                                  filteredHotlines[i + 1].icon,
                                  filteredHotlines[i + 1].color,
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                    if (i + 2 < filteredHotlines.length)
                      const SizedBox(height: 10),
                  ],
                  const SizedBox(height: 22),
                ],

                // 3. NOMOR DARURAT BENCANA RESMI SUMATERA BARAT (1 Kartu Terpadu Rapi)
                if (filteredContacts.isNotEmpty || !isSearching) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          AppLocale.tr(
                            'Nomor Darurat Bencana Sumbar',
                            'West Sumatra Emergency Contacts',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink900,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3.5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.sage,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: AppColors.sageBorder),
                        ),
                        child: Text(
                          AppLocale.tr(
                            '${filteredContacts.length} Kontak Resmi',
                            '${filteredContacts.length} Official',
                          ),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: AppColors.forest,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _buildOfficialEmergencyDirectoryCard(
                    contacts: filteredContacts,
                    expandAll: isSearching || _showAllContacts,
                  ),
                  const SizedBox(height: 22),
                ],

                // 4. BERITA TERKINI SUMBAR (RINGKAS MAKS. 2 BERITA + TOMBOL KE HALAMAN BERITA)
                if (filteredNews.isNotEmpty || !isSearching) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppLocale.tr(
                                'Berita Terkini Sumbar',
                                'Latest West Sumatra News',
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink900,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              AppLocale.tr(
                                'Ringkasan info jalur & pariwisata terbaru',
                                'Latest route & tourism updates',
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: _openAllNewsScreen,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.sage,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: AppColors.sageBorder),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                AppLocale.tr('Lihat Semua', 'See All'),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.forest,
                                ),
                              ),
                              const SizedBox(width: 3),
                              const Icon(
                                Icons.arrow_forward_rounded,
                                size: 12.5,
                                color: AppColors.forest,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      SizedBox(
                        width: 30,
                        height: 30,
                        child: IconButton(
                          padding: EdgeInsets.zero,
                          tooltip: AppLocale.tr(
                            'Perbarui Berita',
                            'Refresh News',
                          ),
                          onPressed:
                              _isSyncingPortalNews ? null : _refreshPortalNews,
                          icon: _isSyncingPortalNews
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.forest,
                                  ),
                                )
                              : const Icon(
                                  Icons.refresh_rounded,
                                  size: 17,
                                  color: AppColors.forest,
                                ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (_isZeroSignalMode)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF6EC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.warning.withValues(alpha: 0.40),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.offline_pin_rounded,
                            size: 16,
                            color: AppColors.warning,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              AppLocale.tr(
                                'Mode Offline aktif — menampilkan arsip berita & jalur terakhir yang tersimpan di HP.',
                                'Offline Mode active — showing cached news & route updates saved on this device.',
                              ),
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.ink,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ...(isSearching ? filteredNews : filteredNews.take(2))
                      .map((news) => _buildNewsCard(news)),
                  if (!isSearching && filteredNews.length > 2)
                    Padding(
                      padding: const EdgeInsets.only(top: 2, bottom: 14),
                      child: Center(
                        child: OutlinedButton.icon(
                          onPressed: _openAllNewsScreen,
                          style: OutlinedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: AppColors.forest,
                            side: const BorderSide(color: AppColors.sageBorder),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 9,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                          icon: const Icon(Icons.newspaper_rounded, size: 15),
                          label: Text(
                            AppLocale.tr(
                              'Lihat Semua Berita (${filteredNews.length})',
                              'View All News (${filteredNews.length})',
                            ),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    )
                  else
                    const SizedBox(height: 10),
                ],

                // 5. ALAT BANTU SINYAL FISIK (saat offline sudah naik otomatis ke prioritas atas)
                if (!_isZeroSignalMode && !isSearching)
                  _buildPhysicalRescueToolsCard(),
              ],
            ),
    );
  }

  Color _getContactColor(String agencyType) {
    switch (agencyType.toLowerCase()) {
      case 'damkar':
        return Colors.deepOrange;
      case 'pmi':
        return Colors.red.shade700;
      case 'polisi':
        return AppColors.indigo500;
      case 'bpbd':
      default:
        return AppColors.orange500;
    }
  }

  IconData _getContactIcon(String agencyType) {
    switch (agencyType.toLowerCase()) {
      case 'damkar':
        return Icons.local_fire_department;
      case 'pmi':
        return Icons.health_and_safety;
      case 'polisi':
        return Icons.local_police;
      case 'bpbd':
      default:
        return Icons.emergency;
    }
  }

  Widget _buildOfficialEmergencyDirectoryCard({
    required List<EmergencyContactModel> contacts,
    required bool expandAll,
  }) {
    if (contacts.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.warmBorder),
        ),
        child: Text(
          AppLocale.tr(
            'Memuat kontak darurat resmi Sumatera Barat…',
            'Loading official West Sumatra emergency contacts…',
          ),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: AppColors.muted),
        ),
      );
    }

    final visible = expandAll ? contacts : contacts.take(3).toList();
    final hasMore = contacts.length > 3;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.warmBorder),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          ...List.generate(visible.length, (index) {
            final c = visible[index];
            final color = _getContactColor(c.agencyType);
            final icon = _getContactIcon(c.agencyType);
            final isLastItem = index == visible.length - 1;

            return Column(
              children: [
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.vertical(
                      top: index == 0 ? const Radius.circular(19) : Radius.zero,
                      bottom: (isLastItem && !hasMore)
                          ? const Radius.circular(19)
                          : Radius.zero,
                    ),
                    onTap: () => _showCallSimulationDialog(
                      c.agencyName,
                      c.phoneNumber,
                      icon,
                      color,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.11),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(icon, color: color, size: 18),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  c.agencyName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.ink900,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  c.city,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.creamSubtle,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: AppColors.warmBorder),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.call_rounded, size: 12.5, color: color),
                                const SizedBox(width: 4),
                                Text(
                                  c.phoneNumber,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: color,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (!isLastItem)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Divider(
                      height: 1,
                      color: AppColors.warmBorder.withValues(alpha: 0.75),
                    ),
                  ),
              ],
            );
          }),
          if (hasMore && _searchQuery.trim().isEmpty) ...[
            Divider(
              height: 1,
              color: AppColors.warmBorder.withValues(alpha: 0.85),
            ),
            InkWell(
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(19),
              ),
              onTap: () => setState(() => _showAllContacts = !_showAllContacts),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      _showAllContacts
                          ? AppLocale.tr(
                              'Ringkas daftar kontak',
                              'Show fewer contacts',
                            )
                          : AppLocale.tr(
                              'Tampilkan semua (${contacts.length} instansi)',
                              'Show all (${contacts.length} agencies)',
                            ),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.forest,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      _showAllContacts
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: AppColors.forest,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _showCallSimulationDialog(String agency, String number, IconData icon, Color color) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                AppLocale.tr(
                  'Simulasi Panggilan Darurat',
                  'Emergency Call Simulation',
                ),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.ink900),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppLocale.tr('Instansi: $agency', 'Agency: $agency'),
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.ink900),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Text(
                  AppLocale.tr('Nomor Darurat: ', 'Emergency Number: '),
                  style: const TextStyle(fontSize: 13, color: AppColors.muted),
                ),
                Text(
                  number,
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: color),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF9E6),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFFD54F)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.shield_outlined, color: Color(0xFFF57F17), size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      AppLocale.tr(
                        'Mode Uji Coba: Fitur dialer otomatis sengaja ditahan agar tidak melakukan panggilan nyata ke nomor darurat instansi terkait saat pengujian/demo.',
                        'Demo Mode: Auto-dial is intentionally disabled to prevent placing real emergency calls during testing or demos.',
                      ),
                      style: const TextStyle(fontSize: 12, color: Color(0xFF5D4037), height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              AppLocale.tr('Tutup', 'Close'),
              style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  // WIDGET 1: STATUS BAR JARINGAN & OFFLINE CACHING GPS (Ringkas & Rapi)
  Widget _buildOfflineCacheStatusBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 8, 10, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _isZeroSignalMode
              ? Colors.orange.shade300
              : AppColors.warmBorder,
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(
                      _isZeroSignalMode
                          ? Icons.signal_cellular_off_rounded
                          : Icons.cell_tower_rounded,
                      size: 16,
                      color: _isZeroSignalMode
                          ? Colors.orange.shade800
                          : AppColors.green800,
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        _isZeroSignalMode
                            ? AppLocale.tr(
                                'Mode Blank Spot (Zero-Signal)',
                                'Blank Spot Mode (Zero-Signal)',
                              )
                            : AppLocale.tr(
                                'Sinyal Normal (Data Aktif)',
                                'Normal Signal (Data Active)',
                              ),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: _isZeroSignalMode
                              ? Colors.orange.shade900
                              : AppColors.green800,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              // Switch Simulasi Sinyal Ringkas
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Offline:',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Transform.scale(
                    scale: 0.72,
                    child: Switch(
                      value: _isZeroSignalMode,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      activeColor: Colors.orange.shade800,
                      onChanged: (val) {
                        setState(() => _isZeroSignalMode = val);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
          Divider(
            height: 10,
            color: AppColors.warmBorder.withValues(alpha: 0.8),
          ),
          Row(
            children: [
              const Icon(Icons.pin_drop_rounded, size: 14, color: AppColors.green800),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  AppLocale.tr(
                    'GPS Satelit: ${_activeLat.toStringAsFixed(4)}, ${_activeLng.toStringAsFixed(4)}',
                    'Satellite GPS: ${_activeLat.toStringAsFixed(4)}, ${_activeLng.toStringAsFixed(4)}',
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink900,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                onTap: _openOfflineMapFromSos,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.sage100,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.sageBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.map_rounded, size: 12, color: AppColors.green800),
                      const SizedBox(width: 4),
                      Text(
                        AppLocale.tr('Peta Offline', 'Offline Map'),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppColors.green800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (_offlineSosQueue.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.amber.shade300),
              ),
              child: Row(
                children: [
                  Icon(Icons.hourglass_top_rounded, size: 14, color: Colors.amber.shade900),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      AppLocale.tr(
                        '${_offlineSosQueue.length} laporan di antrean offline lokal',
                        '${_offlineSosQueue.length} reports in local offline queue',
                      ),
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: _syncOfflineQueue,
                    child: Text(
                      AppLocale.tr('Sinkronkan', 'Sync Now'),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Panel khusus Mode Offline (Blank Spot): Peta Offline 1-ketuk, Salin Koordinat GPS
  /// untuk SMS, dan pintasan Kontak Darurat Keluarga dari profil pengguna.
  Widget _buildOfflineRescuePanel() {
    final savedAreas = OfflineMapTileService.instance.downloadedAreas;
    final emergencyName = AuthSession.instance.emergencyContactName.trim();
    final emergencyPhone = AuthSession.instance.emergencyContactPhone.trim();

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF143824), Color(0xFF0E291B)],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.forest.withValues(alpha: 0.24),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.satellite_alt_rounded,
                  color: AppColors.goldSoft,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLocale.tr(
                        'Mode Siaga Offline (Zero-Signal)',
                        'Offline Standby Mode (Zero-Signal)',
                      ),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      savedAreas.isNotEmpty
                          ? AppLocale.tr(
                              '${savedAreas.length} peta area offline siap dipakai tanpa internet',
                              '${savedAreas.length} offline area maps ready without internet',
                            )
                          : AppLocale.tr(
                              'GPS satelit tetap aktif meski sinyal data terputus',
                              'Satellite GPS stays active even without cellular data',
                            ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.80),
                        fontSize: 11.2,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: ElevatedButton.icon(
                    onPressed: _openOfflineMapFromSos,
                    icon: const Icon(Icons.map_rounded, size: 16),
                    label: Text(
                      savedAreas.isNotEmpty
                          ? AppLocale.tr(
                              'Buka Peta Offline',
                              'Open Offline Map',
                            )
                          : AppLocale.tr('Kantong Offline', 'Offline Pocket'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.cream,
                      foregroundColor: AppColors.forest,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: OutlinedButton.icon(
                    onPressed: _copyGpsCoordinatesForSms,
                    icon: const Icon(
                      Icons.my_location_rounded,
                      size: 15,
                      color: Colors.white,
                    ),
                    label: Text(
                      AppLocale.tr('Salin GPS (SMS)', 'Copy GPS (SMS)'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.10),
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.30),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (emergencyPhone.isNotEmpty) ...[
            const SizedBox(height: 10),
            InkWell(
              onTap: () => _showCallSimulationDialog(
                emergencyName.isNotEmpty
                    ? AppLocale.tr(
                        '$emergencyName (Kontak Darurat Anda)',
                        '$emergencyName (Your Emergency Contact)',
                      )
                    : AppLocale.tr(
                        'Kontak Darurat Keluarga',
                        'Family Emergency Contact',
                      ),
                emergencyPhone,
                Icons.family_restroom_rounded,
                AppColors.terracotta,
              ),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.terracotta.withValues(alpha: 0.24),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.goldSoft.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.phone_forwarded_rounded,
                      size: 16,
                      color: AppColors.goldSoft,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        AppLocale.tr(
                          'Kontak Darurat Profil: ${emergencyName.isNotEmpty ? emergencyName : 'Keluarga'} ($emergencyPhone)',
                          'Profile Emergency Contact: ${emergencyName.isNotEmpty ? emergencyName : 'Family'} ($emergencyPhone)',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // WIDGET 2: ALAT BANTU SINYAL FISIK (100% OFFLINE)
  Widget _buildPhysicalRescueToolsCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.warmBorder, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.offline_bolt_rounded, color: AppColors.green800, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  AppLocale.tr(
                    'Alat Bantu Sinyal Fisik (100% Offline)',
                    'Physical Signal Tools (100% Offline)',
                  ),
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.ink900),
                ),
              ),
              Text(
                AppLocale.tr('Nol Kuota/Sinyal', 'No Data/Signal'),
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.green800),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            AppLocale.tr(
              'Gunakan saat ponsel sama sekali tidak mendapat sinyal seluler untuk menarik perhatian warga nagari atau tim penyelamat dari kejauhan.',
              'Use when you have no cellular signal to attract nearby locals or rescue teams from a distance.',
            ),
            style: const TextStyle(fontSize: 12, color: AppColors.muted, height: 1.35),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              // Alat 1: Sirine Suara Maksimal
              Expanded(
                child: AnimatedBuilder(
                  animation: _sirenPulseController,
                  builder: (context, child) {
                    return ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _isSirenActive
                            ? Color.lerp(Colors.red.shade700, Colors.red.shade900, _sirenPulseController.value)
                            : Colors.grey.shade100,
                        foregroundColor: _isSirenActive ? Colors.white : AppColors.ink,
                        elevation: _isSirenActive ? 3 : 0,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: _isSirenActive ? Colors.red : Colors.grey.shade300,
                            width: 1.2,
                          ),
                        ),
                      ),
                      onPressed: _toggleSiren,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _isSirenActive ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                            size: 24,
                            color: _isSirenActive ? Colors.white : Colors.red.shade700,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _isSirenActive
                                ? AppLocale.tr('SIRINE AKTIF', 'SIREN ACTIVE')
                                : AppLocale.tr('SIRINE SUARA', 'LOUD SIREN'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _isSirenActive ? Colors.white : Colors.red.shade800,
                            ),
                          ),
                          Text(
                            _isSirenActive
                                ? AppLocale.tr(
                                    'Ketuk untuk matikan',
                                    'Tap to stop',
                                  )
                                : AppLocale.tr(
                                    'Alarm Offline',
                                    'Offline Alarm',
                                  ),
                            style: TextStyle(
                              fontSize: 11,
                              color: _isSirenActive ? Colors.white70 : AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 10),

              // Alat 2: Senter Kedipan Pola Morse SOS
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.amber.shade50,
                    foregroundColor: AppColors.ink,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: Colors.amber.shade400, width: 1.2),
                    ),
                  ),
                  onPressed: _openMorseModal,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.flare_rounded, size: 24, color: Colors.orange),
                      const SizedBox(height: 4),
                      Text(
                        AppLocale.tr('SENTER MORSE', 'MORSE TORCH'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.orange.shade900,
                        ),
                      ),
                      Text(
                        AppLocale.tr(
                          'Pola · · · — — — · · ·',
                          'Pattern · · · — — — · · ·',
                        ),
                        style: const TextStyle(fontSize: 12, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Color _newsSeverityColor(String severity) {
    switch (severity.toUpperCase()) {
      case 'DARURAT':
      case 'AWAS TUTUP TOTAL':
      case 'AWAS':
        return Colors.red.shade700;
      case 'SIAGA HUJAN':
      case 'SIAGA':
        return AppColors.coral500;
      case 'WASPADA':
        return AppColors.warning;
      case 'INFO WISATA':
      case 'NORMAL':
      default:
        return AppColors.forest;
    }
  }

  String _localizeRelativeTime(String raw) {
    if (!AppLocale.isEn) return raw;
    final low = raw.toLowerCase();
    if (low == 'hari ini') return 'Today';
    if (low == 'baru saja') return 'Just now';
    final hourMatch = RegExp(r'^(\d+)\s*jam\s*lalu$').firstMatch(low);
    if (hourMatch != null) return '${hourMatch.group(1)}h ago';
    final minMatch = RegExp(r'^(\d+)\s*menit\s*lalu$').firstMatch(low);
    if (minMatch != null) return '${minMatch.group(1)}m ago';
    final dayMatch = RegExp(r'^(\d+)\s*hari\s*lalu$').firstMatch(low);
    if (dayMatch != null) return '${dayMatch.group(1)}d ago';
    return raw;
  }

  String _translateNewsCategory(String raw) {
    final trimmed = raw.trim();
    if (!AppLocale.isEn || trimmed.isEmpty) return trimmed;
    switch (trimmed.toLowerCase()) {
      case 'info wisata':
        return 'Travel Info';
      case 'jalur & bencana':
      case 'jalur dan bencana':
        return 'Routes & Disasters';
      case 'info jalur':
        return 'Route Info';
      case 'peringatan cuaca':
        return 'Weather Alert';
      case 'bencana':
        return 'Disaster';
      case 'berita wisata':
        return 'Tourism News';
      case 'pariwisata':
        return 'Tourism';
      default:
        return AppLocale.translateCategory(trimmed);
    }
  }

  String _formatNewsTime(String publishedAt, String domain) {
    final cleaned = publishedAt.split('•').first.trim();
    if (cleaned.contains('lalu') ||
        cleaned.toLowerCase().contains('hari ini') ||
        cleaned.toLowerCase().contains('baru')) {
      return _localizeRelativeTime(cleaned);
    }
    final parsed = DateTime.tryParse(publishedAt);
    if (parsed != null) {
      final diff = DateTime.now().toUtc().difference(parsed.toUtc());
      if (diff.inHours <= 0) {
        return AppLocale.tr('Baru saja', 'Just now');
      }
      if (diff.inHours < 24) {
        return AppLocale.tr('${diff.inHours} jam lalu', '${diff.inHours}h ago');
      }
      return '${parsed.day}/${parsed.month}/${parsed.year}';
    }
    return cleaned.isNotEmpty
        ? _localizeRelativeTime(cleaned)
        : AppLocale.tr('Hari ini', 'Today');
  }

  List<Map<String, dynamic>> get _wisataDisasterNews {
    // Murni Live RSS ANTARA Sumbar + Berita/Info Resmi Inputan Admin WISGO (tabel sos_news Supabase).
    // 4 koridor hazard_alerts tetap khusus untuk Pantauan Jalur SOS, tidak dicampur sebagai dummy BPBD di Berita.
    return _portalNews.map((n) {
      return <String, dynamic>{
        'category': n.category,
        'severity': n.severity,
        'title': n.title,
        'region': n.region,
        'time': _formatNewsTime(n.publishedAt, n.portalDomain),
        'summary': n.summary,
        'advice': n.advice,
        'source': n.source,
        'portal_domain': n.portalDomain,
        'source_url': n.sourceUrl,
        'image_url': n.imageUrl,
        'color': _newsSeverityColor(n.severity),
      };
    }).toList();
  }

  SumbarNewsModel _mapToNewsModel(Map<String, dynamic> news, int index) {
    return SumbarNewsModel(
      id: 'sos-news-$index-${(news['title'] as String? ?? '').hashCode}',
      title: news['title'] as String? ?? 'Berita Sumatera Barat',
      summary: news['summary'] as String? ?? '',
      category: news['category'] as String? ?? 'Info Wisata',
      severity: news['severity'] as String? ?? 'NORMAL',
      region: news['region'] as String? ?? 'Sumatera Barat',
      source: news['source'] as String? ?? 'ANTARA Sumbar',
      portalDomain: news['portal_domain'] as String? ?? 'sumbar.antaranews.com',
      sourceUrl: news['source_url'] as String? ?? 'https://sumbar.antaranews.com/',
      imageUrl: news['image_url'] as String? ?? '',
      publishedAt: news['time'] as String? ?? 'Hari ini',
      advice: news['advice'] as String? ?? '',
    );
  }

  List<SumbarNewsModel> get _allNewsModels {
    final items = _wisataDisasterNews;
    return List.generate(items.length, (i) => _mapToNewsModel(items[i], i));
  }

  void _openAllNewsScreen() {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => AllSumbarNewsScreen(
          initialArticles: _allNewsModels,
        ),
      ),
    );
  }

  void _openNewsDetailPage(Map<String, dynamic> news) {
    final models = _allNewsModels;
    final target = _mapToNewsModel(news, 0);
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => SumbarNewsDetailScreen(
          article: target,
          relatedArticles: models,
        ),
      ),
    );
  }

  Widget _buildPortalBadge(String portalDomain) {
    final isAntara = portalDomain.toLowerCase().contains('antara');
    final Color bg = isAntara ? const Color(0xFF991B1B) : AppColors.green800;
    final String label = isAntara
        ? 'ANTARA Sumbar'
        : AppLocale.tr('Info Admin WISGO', 'WISGO Admin Info');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.public_rounded, size: 11, color: Colors.white),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNewsCard(Map<String, dynamic> news) {
    final Color color = news['color'] as Color;
    final String portalDomain =
        news['portal_domain'] as String? ?? 'sumbar.antaranews.com';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.bgCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.warmBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _openNewsDetailPage(news),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _buildPortalBadge(portalDomain),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              _translateNewsCategory(news['category'] as String),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: color,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      news['time'] as String,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        width: 82,
                        height: 82,
                        child: WisgoDestinationImage(
                          source: resolveSumbarNewsImage(
                            imageUrl: news['image_url'] as String? ?? '',
                            title: news['title'] as String? ?? '',
                            region: news['region'] as String? ?? '',
                          ),
                          destinationTitle: news['title'] as String? ?? '',
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            news['title'] as String,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                              height: 1.3,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            news['summary'] as String,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.muted,
                              height: 1.38,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      size: 14,
                      color: AppColors.forest,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        news['region'] as String,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.forest,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      AppLocale.tr('Baca detail →', 'Read more →'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.terracotta,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBMKGNowcastBanner() {
    final bmkg = _bmkgStatus;
    final bool hasAlert = bmkg?.hasActiveSumbarAlert == true;
    final Color primaryColor =
        hasAlert ? const Color(0xFFB91C1C) : AppColors.forest;
    final Color headerEndColor =
        hasAlert ? const Color(0xFF991B1B) : const Color(0xFF133322);
    final Color softBg =
        hasAlert ? const Color(0xFFFEF2F2) : AppColors.sage;
    final Color borderColor =
        hasAlert ? const Color(0xFFFCA5A5) : AppColors.sageBorder;
    final String summaryText = bmkg?.sumbarSummary ??
        AppLocale.tr(
          'Tidak ada peringatan dini cuaca ekstrem di wilayah Sumatera Barat saat ini. Jalur wisata terpantau kondusif.',
          'No extreme weather warnings in West Sumatra at this time. Tourist routes are reported safe.',
        );
    final firstAlert =
        (bmkg != null && bmkg.alerts.isNotEmpty) ? bmkg.alerts.first : null;
    final areaValue = (firstAlert != null && firstAlert.affectedAreas.isNotEmpty)
        ? firstAlert.affectedAreas
        : AppLocale.tr('Seluruh Sumbar', 'All West Sumatra');
    final nationalCount = bmkg?.totalNationalAlerts ?? 0;

    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor, width: 1.15),
        boxShadow: [
          BoxShadow(
            color: primaryColor.withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. HEADER LIVE REALTIME (Dengan Indikator Titik Berdenyut + Jam WIB + Refresh)
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [primaryColor, headerEndColor],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
            ),
            child: Row(
              children: [
                AnimatedBuilder(
                  animation: _liveDotController,
                  builder: (_, __) {
                    final opacity = 0.45 + (_liveDotController.value * 0.55);
                    return Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: (hasAlert
                                ? const Color(0xFFFDE047)
                                : const Color(0xFF4ADE80))
                            .withValues(alpha: opacity),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: (hasAlert
                                    ? const Color(0xFFFDE047)
                                    : const Color(0xFF4ADE80))
                                .withValues(alpha: 0.55),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    AppLocale.tr(
                      'LIVE • BMKG NOWCAST SUMBAR',
                      'LIVE • BMKG SUMBAR NOWCAST',
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.7,
                      color: Colors.white,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    _isRefreshingBmkg
                        ? AppLocale.tr('Memuat...', 'Loading...')
                        : _bmkgTimeLabel,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                InkWell(
                  onTap: _isRefreshingBmkg ? null : _refreshBmkgNowcast,
                  borderRadius: BorderRadius.circular(999),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.refresh_rounded,
                      size: 16,
                      color: Colors.white.withValues(alpha: 0.92),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 2. ISI STATUS CUACA REALTIME + 2 KARTU TELEMETRI RINGKAS
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: softBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        hasAlert
                            ? Icons.thunderstorm_rounded
                            : Icons.wb_sunny_rounded,
                        size: 21,
                        color: primaryColor,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            hasAlert
                                ? AppLocale.tr(
                                    'Peringatan Cuaca Ekstrem',
                                    'Severe Weather Warning',
                                  )
                                : AppLocale.tr(
                                    'Cuaca Kondusif & Aman',
                                    'Clear & Safe Weather',
                                  ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            hasAlert
                                ? AppLocale.tr(
                                    'Waspada hujan lebat & angin kencang',
                                    'Watch out for heavy rain & strong winds',
                                  )
                                : AppLocale.tr(
                                    'Pantauan real-time resmi BMKG RI',
                                    'Official real-time monitoring by BMKG RI',
                                  ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: softBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: borderColor),
                      ),
                      child: Text(
                        AppLocale.translateSeverity(hasAlert ? 'SIAGA' : 'AMAN'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: primaryColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  summaryText,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.ink,
                    height: 1.42,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.creamSubtle,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.warmBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppLocale.tr(
                                'Wilayah Pantauan',
                                'Monitored Area',
                              ),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.muted,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              areaValue,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.creamSubtle,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.warmBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppLocale.tr('Alert Nasional', 'National Alerts'),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.muted,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              nationalCount > 0
                                  ? AppLocale.tr(
                                      '$nationalCount Wilayah Aktif',
                                      '$nationalCount Active Areas',
                                    )
                                  : AppLocale.tr('Terpantau Normal', 'Normal'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: nationalCount > 0
                                    ? AppColors.terracotta
                                    : AppColors.forest,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHotlinePill(String title, String agency, String number, IconData icon, Color color) {
    final shortName = title.split(':').first.trim();
    return Material(
      color: AppColors.bgCard,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: () => _showCallSimulationDialog(agency, number, icon, color),
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: color.withValues(alpha: 0.28)),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.05),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      number,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: color,
                        height: 1.05,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      shortName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.call_rounded,
                size: 15,
                color: color.withValues(alpha: 0.72),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
