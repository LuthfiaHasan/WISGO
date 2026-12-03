import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:audioplayers/audioplayers.dart';
import '../../../core/services/network_gps_monitor_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/wisgo_destination_image.dart';
import '../../auth/services/auth_session.dart';
import '../data/destination_repository.dart';
import '../models/destination_model.dart';
import '../offline_pocket/offline_pocket_screen.dart';
import '../offline_pocket/services/offline_map_tile_service.dart';
import '../offline_pocket/widgets/offline_area_map_viewer_screen.dart';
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
  List<HazardAlertModel> _corridors = [];
  List<EmergencyContactModel> _officialContacts = [];
  List<SumbarNewsModel> _portalNews = [];
  BMKGNowcastStatusModel? _bmkgStatus;
  DateTime _bmkgLastSyncedAt = DateTime.now();
  bool _isRefreshingBmkg = false;
  String _selectedNewsPortal = 'Semua';
  bool _isSyncingPortalNews = false;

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
  late AnimationController _sirenPulseController;
  late AnimationController _liveDotController;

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
  void dispose() {
    NetworkGpsMonitorService.instance.removeListener(_onGlobalNetworkChanged);
    _searchController.dispose();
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
    final coords =
        'DARURAT WISGO! Lokasi GPS saya: ${_activeLat.toStringAsFixed(5)}, ${_activeLng.toStringAsFixed(5)} (https://maps.google.com/?q=${_activeLat.toStringAsFixed(5)},${_activeLng.toStringAsFixed(5)})';
    Clipboard.setData(ClipboardData(text: coords));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        backgroundColor: AppColors.forest,
        behavior: SnackBarBehavior.floating,
        content: Text(
          'Koordinat GPS darurat disalin — siap ditempel ke SMS / WhatsApp!',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  Future<void> _loadHazards() async {
    setState(() => _isLoading = true);
    final results = await Future.wait([
      _repository.getHazardAlerts(),
      _repository.getEmergencyContacts(),
      _repository.getSumbarDisasterNews(),
      _repository.getBMKGNowcastAlerts(),
    ]);
    if (!mounted) return;
    setState(() {
      _corridors = results[0] as List<HazardAlertModel>;
      _officialContacts = results[1] as List<EmergencyContactModel>;
      _portalNews = results[2] as List<SumbarNewsModel>;
      _bmkgStatus = results[3] as BMKGNowcastStatusModel;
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
      const SnackBar(
        content: Text('Berita live ANTARA Sumbar Pariwisata berhasil diperbarui!'),
        backgroundColor: AppColors.green800,
      ),
    );
  }

  Color _severityColor(String severity) {
    switch (severity.toLowerCase()) {
      case 'awas tutup total':
      case 'awas':
        return Colors.red.shade700;
      case 'siaga':
        return AppColors.coral500;
      case 'waspada':
        return const Color(0xFFE89F3C);
      case 'normal':
      default:
        return const Color(0xFF1E9E5A);
    }
  }

  void _syncOfflineQueue() {
    if (_offlineSosQueue.isEmpty) return;
    final count = _offlineSosQueue.length;
    setState(() {
      _offlineSosQueue.clear();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$count laporan berhasil disinkronkan ke server WISGO!'),
        backgroundColor: AppColors.green800,
      ),
    );
  }

  Future<void> _toggleSiren() async {
    setState(() => _isSirenActive = !_isSirenActive);
    if (_isSirenActive) {
      _sirenPulseController.repeat(reverse: true);
      HapticFeedback.heavyImpact();
    } else {
      _sirenPulseController.stop();
      _sirenPulseController.reset();
      await _audioPlayer?.stop();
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
        agency: 'BPBD & Damkar Terpadu',
        number: '112',
        icon: Icons.emergency_rounded,
        color: AppColors.warning,
      ),
      (
        title: 'Ambulans: 118',
        agency: 'Layanan Medis Darurat',
        number: '118',
        icon: Icons.local_hospital_rounded,
        color: AppColors.forest,
      ),
      (
        title: 'Polisi: 110',
        agency: 'Kepolisian RI (Polri)',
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
        title: const Text('Darurat SOS & Info Bencana'),
        actions: [
          IconButton(
            tooltip: 'Segarkan Status Jalur',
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
                      hintText: 'Cari nomor darurat, instansi, atau berita...',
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
                          'Tidak ditemukan hasil untuk "$_searchQuery"',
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
                          child: const Text(
                            'Reset Pencarian',
                            style: TextStyle(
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
                  const Text(
                    'Kontak Darurat Siaga (Bebas Pulsa)',
                    style: TextStyle(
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

                // 3. NOMOR DARURAT BENCANA RESMI SUMATERA BARAT
                if (filteredContacts.isNotEmpty || !isSearching) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'Nomor Darurat Bencana Sumbar',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppColors.ink900,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.green800.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${filteredContacts.length} Kontak Resmi',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppColors.green800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ..._buildOfficialEmergencyCards(contacts: filteredContacts),
                  const SizedBox(height: 22),
                ],

                // 4. BERITA PARIWISATA & INFO SUMATERA BARAT
                if (filteredNews.isNotEmpty || !isSearching) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Berita Pariwisata & Info Sumbar',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: AppColors.ink900,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Live RSS Resmi: ANTARA Sumbar (Pariwisata)',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: _isSyncingPortalNews ? null : _refreshPortalNews,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.coralTint,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.sync_rounded,
                                size: 14,
                                color: AppColors.terracotta,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _isSyncingPortalNews
                                    ? 'Menarik...'
                                    : '${filteredNews.length} Berita',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.terracotta,
                                ),
                              ),
                            ],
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
                      child: const Row(
                        children: [
                          Icon(
                            Icons.offline_pin_rounded,
                            size: 16,
                            color: AppColors.warning,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Mode Offline aktif — menampilkan arsip berita & jalur terakhir yang tersimpan di HP.',
                              style: TextStyle(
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
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        'Semua',
                        'ANTARA Pariwisata',
                        'Info Jalur BPBD',
                      ].map((portal) {
                        final isSelected = _selectedNewsPortal == portal;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(
                              portal,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: isSelected
                                    ? Colors.white
                                    : AppColors.ink900,
                              ),
                            ),
                            selected: isSelected,
                            selectedColor: AppColors.green800,
                            backgroundColor: Colors.white,
                            side: BorderSide(
                              color: isSelected
                                  ? Colors.transparent
                                  : AppColors.warmBorder,
                            ),
                            onSelected: (_) {
                              setState(() => _selectedNewsPortal = portal);
                            },
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...filteredNews.map((news) => _buildNewsCard(news)),
                  const SizedBox(height: 12),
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

  List<Widget> _buildOfficialEmergencyCards({
    List<EmergencyContactModel>? contacts,
  }) {
    final list = contacts ?? _officialContacts;
    if (list.isEmpty) {
      return [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Center(
            child: Text(
              'Memuat kontak darurat dari server backend…',
              style: TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ),
        ),
      ];
    }

    return list.map((c) {
      final name = c.agencyName;
      final phone = c.phoneNumber;
      final city = c.city;
      final color = _getContactColor(c.agencyType);
      final icon = _getContactIcon(c.agencyType);

      return Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.warmBorder),
          boxShadow: [
            BoxShadow(
              color: AppColors.ink.withValues(alpha: 0.02),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => _showCallSimulationDialog(name, phone, icon, color),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, color: color, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: AppColors.ink900,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          city,
                          style: const TextStyle(fontSize: 12, color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.cream100,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.warmBorder),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.phone_outlined, size: 13, color: color),
                        const SizedBox(width: 4),
                        Text(
                          phone,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: color,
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
      );
    }).toList();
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
            const Expanded(
              child: Text(
                'Simulasi Panggilan Darurat',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.ink900),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Instansi: $agency',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.ink900),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Text('Nomor Darurat: ', style: TextStyle(fontSize: 13, color: AppColors.muted)),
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
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.shield_outlined, color: Color(0xFFF57F17), size: 18),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Mode Uji Coba: Fitur dialer otomatis sengaja ditahan agar tidak melakukan panggilan nyata ke nomor darurat instansi terkait saat pengujian/demo.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF5D4037), height: 1.35),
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
            child: const Text('Tutup', style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  // WIDGET 1: STATUS BAR JARINGAN & OFFLINE CACHING GPS
  Widget _buildOfflineCacheStatusBar() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: _isZeroSignalMode ? Colors.orange.shade300 : AppColors.ink.withValues(alpha: 0.08),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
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
                      _isZeroSignalMode ? Icons.signal_cellular_off_rounded : Icons.cell_tower_rounded,
                      size: 18,
                      color: _isZeroSignalMode ? Colors.orange.shade800 : AppColors.green800,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        _isZeroSignalMode ? 'Mode Blank Spot (Zero-Signal)' : 'Sinyal Normal (Data Aktif)',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: _isZeroSignalMode ? Colors.orange.shade900 : AppColors.green800,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Switch Simulasi Sinyal
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Offline:', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                  const SizedBox(width: 4),
                  Transform.scale(
                    scale: 0.75,
                    child: Switch(
                      value: _isZeroSignalMode,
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
          const Divider(height: 14),
          Row(
            children: [
              const Icon(Icons.pin_drop_rounded, size: 14, color: AppColors.green800),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'GPS Satelit: ${_activeLat.toStringAsFixed(4)}, ${_activeLng.toStringAsFixed(4)}',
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
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.map_rounded, size: 12, color: AppColors.green800),
                      SizedBox(width: 4),
                      Text(
                        'Peta Offline',
                        style: TextStyle(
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
                      '${_offlineSosQueue.length} laporan di antrean offline lokal',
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
                    child: const Text('Sinkronkan', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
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
                    const Text(
                      'Mode Siaga Offline (Zero-Signal)',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      savedAreas.isNotEmpty
                          ? '${savedAreas.length} peta area offline siap dipakai tanpa internet'
                          : 'GPS satelit tetap aktif meski sinyal data terputus',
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
                          ? 'Buka Peta Offline'
                          : 'Kantong Offline',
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
                    label: const Text(
                      'Salin GPS (SMS)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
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
                    ? '$emergencyName (Kontak Darurat Anda)'
                    : 'Kontak Darurat Keluarga',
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
                        'Kontak Darurat Profil: ${emergencyName.isNotEmpty ? emergencyName : 'Keluarga'} ($emergencyPhone)',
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
          const Row(
            children: [
              Icon(Icons.offline_bolt_rounded, color: AppColors.green800, size: 20),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Alat Bantu Sinyal Fisik (100% Offline)',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.ink900),
                ),
              ),
              Text(
                'Nol Kuota/Sinyal',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.green800),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Gunakan saat ponsel sama sekali tidak mendapat sinyal seluler untuk menarik perhatian warga nagari atau tim penyelamat dari kejauhan.',
            style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.35),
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
                            _isSirenActive ? 'SIRINE AKTIF' : 'SIRINE SUARA',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _isSirenActive ? Colors.white : Colors.red.shade800,
                            ),
                          ),
                          Text(
                            _isSirenActive ? 'Volume 110dB' : 'Maksimal',
                            style: TextStyle(
                              fontSize: 12,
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
                        'SENTER MORSE',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.orange.shade900,
                        ),
                      ),
                      const Text(
                        'Pola · · · — — — · · ·',
                        style: TextStyle(fontSize: 12, color: AppColors.muted),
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

  String _formatNewsTime(String publishedAt, String domain) {
    final cleaned = publishedAt.split('•').first.trim();
    if (cleaned.contains('lalu') ||
        cleaned.toLowerCase().contains('hari ini') ||
        cleaned.toLowerCase().contains('baru')) {
      return cleaned;
    }
    final parsed = DateTime.tryParse(publishedAt);
    if (parsed != null) {
      final diff = DateTime.now().toUtc().difference(parsed.toUtc());
      if (diff.inHours <= 0) {
        return 'Baru saja';
      }
      if (diff.inHours < 24) {
        return '${diff.inHours} jam lalu';
      }
      return '${parsed.day}/${parsed.month}/${parsed.year}';
    }
    return cleaned.isNotEmpty ? cleaned : 'Hari ini';
  }

  List<Map<String, dynamic>> get _wisataDisasterNews {
    final liveAlerts = _corridors.map((c) {
      final cleanDetour = c.detourRoute.replaceFirst(
        RegExp(r'^Alternatif:\s*', caseSensitive: false),
        '',
      );
      return <String, dynamic>{
        'category': c.severity.toLowerCase() == 'normal' ? 'Akses Wisata' : 'Info Jalur & Bencana',
        'severity': c.severity.toUpperCase(),
        'title': 'Kondisi Terkini ${c.location}',
        'region': c.cityRegency.isNotEmpty ? c.cityRegency : 'Sumatera Barat',
        'time': c.weatherStatus.isNotEmpty ? c.weatherStatus : 'Diperbarui hari ini',
        'summary': c.message,
        'advice': cleanDetour.isNotEmpty
            ? 'Rute alternatif disarankan: $cleanDetour'
            : 'Pantau terus perkembangan cuaca sebelum berangkat.',
        'source': 'BPBD & Dispar Sumbar',
        'portal_domain': 'bpbd.sumbarprov.go.id',
        'source_url': 'https://bpbd.sumbarprov.go.id/',
        'color': _severityColor(c.severity),
      };
    }).toList();

    final portalArticles = _portalNews.map((n) {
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

    final combined = <Map<String, dynamic>>[...portalArticles, ...liveAlerts];
    if (_selectedNewsPortal == 'ANTARA Pariwisata') {
      return portalArticles;
    }
    if (_selectedNewsPortal == 'Info Jalur BPBD') {
      return liveAlerts;
    }
    return combined;
  }

  Widget _buildPortalBadge(String portalDomain) {
    final isAntara = portalDomain.toLowerCase().contains('antara');
    final Color bg = isAntara ? const Color(0xFF991B1B) : AppColors.green800;
    final String label = isAntara ? 'ANTARA Sumbar' : 'BPBD Sumbar';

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
          onTap: () => _showNewsDetailSheet(news),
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
                              news['category'] as String,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: color,
                                fontSize: 10.5,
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
                        fontSize: 10.5,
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
                    const Text(
                      'Baca detail →',
                      style: TextStyle(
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

  void _showNewsDetailSheet(Map<String, dynamic> news) {
    final Color color = news['color'] as Color;
    final String portalDomain =
        news['portal_domain'] as String? ?? 'sumbar.antaranews.com';
    final String sourceUrl =
        news['source_url'] as String? ?? 'https://sumbar.antaranews.com/pariwisata';
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: AppColors.cream,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.warmBorder,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _buildPortalBadge(portalDomain),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${news['category']} • ${news['severity']}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: color,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded, color: AppColors.ink),
                      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: SizedBox(
                    height: 164,
                    width: double.infinity,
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
              const SizedBox(height: 12),
              Text(
                news['title'] as String,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${news['source']} • ${news['region']} • ${news['time']}',
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              const SizedBox(height: 14),
              Text(
                news['summary'] as String,
                style: const TextStyle(fontSize: 14, color: AppColors.ink, height: 1.5),
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.sage,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.sageBorder),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.shield_outlined, size: 18, color: AppColors.forest),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        news['advice'] as String,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.forest,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.warmBorder),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.link_rounded, size: 18, color: AppColors.green800),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        sourceUrl,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink900,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        backgroundColor: AppColors.cream100,
                      ),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: sourceUrl));
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Tautan berita $portalDomain disalin ke clipboard!'),
                            backgroundColor: AppColors.green800,
                          ),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 14, color: AppColors.green800),
                      label: const Text(
                        'Salin Link',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.green800,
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
        'Tidak ada peringatan dini cuaca ekstrem di wilayah Sumatera Barat saat ini. Jalur wisata terpantau kondusif.';
    final firstAlert =
        (bmkg != null && bmkg.alerts.isNotEmpty) ? bmkg.alerts.first : null;
    final areaValue = (firstAlert != null && firstAlert.affectedAreas.isNotEmpty)
        ? firstAlert.affectedAreas
        : 'Seluruh Sumbar';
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
                const Expanded(
                  child: Text(
                    'LIVE • BMKG NOWCAST SUMBAR',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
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
                    _isRefreshingBmkg ? 'Memuat...' : _bmkgTimeLabel,
                    style: const TextStyle(
                      fontSize: 10.5,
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
                                ? 'Peringatan Cuaca Ekstrem'
                                : 'Cuaca Kondusif & Aman',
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
                                ? 'Waspada hujan lebat & angin kencang'
                                : 'Pantauan real-time resmi BMKG RI',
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
                        hasAlert ? 'SIAGA' : 'AMAN',
                        style: TextStyle(
                          fontSize: 10.5,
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
                            const Text(
                              'Wilayah Pantauan',
                              style: TextStyle(
                                fontSize: 10,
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
                            const Text(
                              'Alert Nasional',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: AppColors.muted,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              nationalCount > 0
                                  ? '$nationalCount Wilayah Aktif'
                                  : 'Terpantau Normal',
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
    return Material(
      color: AppColors.bgCard,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: () => _showCallSimulationDialog(agency, number, icon, color),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: color.withValues(alpha: 0.28)),
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 16, color: color),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
