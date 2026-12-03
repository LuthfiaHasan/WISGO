import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/services/network_gps_monitor_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/wisgo_facility_icon.dart';
import '../../../fair_price/data/models/fair_price_tariff_model.dart';
import '../../../fe1_visual_map/map_explore_shunlu/widgets/sumbar_real_map_widget.dart';

class _SubmittedLocationRecord {
  final String normalizedName;
  final String displayName;
  final String proposer;
  final String region;
  final String category;
  final String vehicleAccess;
  final String trailLevel;
  final String signalLevel;
  final String guideNeed;
  final String gpsKey;
  final String submittedAt;

  const _SubmittedLocationRecord({
    required this.normalizedName,
    required this.displayName,
    required this.proposer,
    required this.region,
    required this.category,
    required this.vehicleAccess,
    required this.trailLevel,
    required this.signalLevel,
    required this.guideNeed,
    required this.gpsKey,
    required this.submittedAt,
  });
}

class _DuplicateMatchInfo {
  final String title;
  final String proposer;
  final String detailMessage;

  const _DuplicateMatchInfo({
    required this.title,
    required this.proposer,
    required this.detailMessage,
  });
}

/// Formulir Usulan Destinasi Wisata Baru (2 Tab: Ajukan Destinasi & Riwayat Usulan Saya)
/// - Input Foto Cover (Galeri/Kamera) + Foto Panorama 360°
/// - Akses Kendaraan wajib diisi/dipilih + 3 Dropdown Medan (Level Jalur, Sinyal Seluler, Kebutuhan Pemandu)
/// - Pop-up Peringatan Lokasi Sudah Terdaftar + Tombol Percobaan (pra-integrasi Backend)
class UsulDestinasiSheet extends StatefulWidget {
  final Function(String name)? onSubmitSuccess;
  final void Function({
    required String name,
    required String proposer,
    required String region,
    required String province,
    required String category,
    required String description,
    required List<String> facilities,
  })? onProposalSubmitted;

  const UsulDestinasiSheet({
    super.key,
    this.onSubmitSuccess,
    this.onProposalSubmitted,
  });

  /// Registry lokal lokasi yang sudah pernah diajukan (1 lokasi hanya boleh disubmit 1 kali)
  static final List<_SubmittedLocationRecord> _submittedLocations = [];

  static void clearSubmittedRegistryForTest() => _submittedLocations.clear();

  @override
  State<UsulDestinasiSheet> createState() => _UsulDestinasiSheetState();
}

class _UsulDestinasiSheetState extends State<UsulDestinasiSheet> {
  final ImagePicker _imagePicker = ImagePicker();

  // Tab: 0 = Ajukan Destinasi, 1 = Riwayat Usulan Saya
  int _activeTab = 0;

  // Controllers
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descController = TextEditingController();
  late final TextEditingController _proposerController;
  final TextEditingController _gpsController = TextEditingController();
  final TextEditingController _locationSearchController = TextEditingController();
  final FocusNode _locationSearchFocusNode = FocusNode();
  final ScrollController _locationDropdownScrollController = ScrollController();
  final TextEditingController _tipsController = TextEditingController();
  final TextEditingController _vehicleAccessController = TextEditingController();

  String? _gpsStatusMessage;
  bool _isDetectingGps = false;
  bool _isLocationDropdownOpen = false;
  bool _showManualGpsField = false;
  String _locationSearchQuery = '';
  String _selectedLocationLabel = 'Lokasi Anda Saat Ini (GPS Perangkat)';
  String? _customGoogleMapsQuery;
  Timer? _gpsTimeoutTimer;

  // Pilihan Form
  String _selectedRegion = 'Kab. Lima Puluh Kota';
  String _selectedCategory = 'Gunung & Alam';
  final Set<String> _selectedVehicles = {'Mobil Pribadi'};
  String _selectedTrailLevel = 'Sedang';
  String _selectedSignalLevel = 'Sinyal Lemah';
  String _selectedGuideNeed = 'Disarankan';
  String? _openDropdownKey;

  // Upload Media
  Uint8List? _coverPhotoBytes;
  String? _coverPhotoName;
  Uint8List? _photo360Bytes;
  String? _photo360Name;
  bool _photo360Attached = false;

  String? _validationError;

  final List<String> _regions = const [
    'Kab. Lima Puluh Kota',
    'Kota Bukittinggi',
    'Kota Padang',
    'Kab. Tanah Datar',
    'Kab. Agam',
    'Kab. Pesisir Selatan',
    'Kab. Padang Pariaman',
    'Kab. Solok',
    'Kota Sawahlunto',
    'Kab. Pasaman Barat',
    'Kab. Kepulauan Mentawai',
  ];

  /// 6 Kategori resmi yang 100% sinkron dengan 6 Pin 3D Peta (`ikon-peta/pin_*.png`)
  final List<Map<String, dynamic>> _categories = const [
    {
      'label': 'Gunung & Alam',
      'asset': 'assets/images/ikon-peta/pin_gunung.png',
      'icon': Icons.terrain_rounded,
    },
    {
      'label': 'Pantai & Bahari',
      'asset': 'assets/images/ikon-peta/pin_pantai.png',
      'icon': Icons.beach_access_rounded,
    },
    {
      'label': 'Air Terjun',
      'asset': 'assets/images/ikon-peta/pin_airterjun.png',
      'icon': Icons.water_rounded,
    },
    {
      'label': 'Budaya & Nagari',
      'asset': 'assets/images/ikon-peta/pin_budaya.png',
      'icon': Icons.account_balance_rounded,
    },
    {
      'label': 'Religi',
      'asset': 'assets/images/ikon-peta/pin_religi.png',
      'icon': Icons.mosque_rounded,
    },
    {
      'label': 'Kuliner',
      'asset': 'assets/images/ikon-peta/pin_kuliner.png',
      'icon': Icons.restaurant_rounded,
    },
  ];

  final List<Map<String, dynamic>> _vehicleOptions = const [
    {'label': 'Motor', 'icon': Icons.two_wheeler_rounded},
    {'label': 'Mobil Pribadi', 'icon': Icons.directions_car_rounded},
    {'label': 'Minibus / HiAce', 'icon': Icons.airport_shuttle_rounded},
    {'label': 'Bus Pariwisata', 'icon': Icons.directions_bus_rounded},
    {'label': 'Jalan Kaki', 'icon': Icons.directions_walk_rounded},
    {'label': 'Perahu / Boat', 'icon': Icons.directions_boat_rounded},
  ];

  final List<String> _trailLevels = const [
    'Datar / Mudah',
    'Sedang',
    'Curam / Ekstrem',
  ];

  final List<String> _signalLevels = const [
    '4G Kuat',
    'Sinyal Lemah',
    'Blank Spot',
  ];

  final List<String> _guideNeeds = const [
    'Mandiri',
    'Disarankan',
    'Wajib Pemandu',
  ];

  final Set<String> _selectedFacilities = {
    'Area Parkir',
    'Toilet Bersih',
  };

  final List<Map<String, dynamic>> _facilityOptions = const [
    {'name': 'Area Parkir', 'icon': Icons.local_parking_rounded},
    {'name': 'Toilet Bersih', 'icon': Icons.wc_rounded},
    {'name': 'Musholla', 'icon': Icons.mosque_rounded},
    {'name': 'Warung Kuliner', 'icon': Icons.restaurant_rounded},
    {'name': 'Gazebo / Pondok', 'icon': Icons.deck_rounded},
    {'name': 'Jalur Trekking', 'icon': Icons.hiking_rounded},
    {'name': 'Pemandu Lokal', 'icon': Icons.support_agent_rounded},
    {'name': 'Spot Foto Alami', 'icon': Icons.camera_alt_rounded},
    {'name': 'Sewa Baju Adat', 'icon': Icons.checkroom_rounded},
    {'name': 'Rakit Bambu / Sampan', 'icon': Icons.rowing_rounded},
    {'name': 'Dermaga / Kapal', 'icon': Icons.directions_boat_rounded},
    {'name': 'Pemandian Air Panas', 'icon': Icons.hot_tub_rounded},
    {'name': 'Rumah Gadang / Cagar', 'icon': Icons.account_balance_rounded},
    {'name': 'Loket Resmi', 'icon': Icons.confirmation_number_rounded},
  ];

  Future<T> _withCancellableTimeout<T>(Future<T> future, Duration timeout) {
    _gpsTimeoutTimer?.cancel();
    final completer = Completer<T>();
    _gpsTimeoutTimer = Timer(timeout, () {
      if (!completer.isCompleted) {
        completer.completeError(TimeoutException('GPS timeout'));
      }
    });
    future.then(
      (value) {
        _gpsTimeoutTimer?.cancel();
        if (!completer.isCompleted) completer.complete(value);
      },
      onError: (Object error, StackTrace stack) {
        _gpsTimeoutTimer?.cancel();
        if (!completer.isCompleted) completer.completeError(error, stack);
      },
    );
    return completer.future;
  }

  @override
  void initState() {
    super.initState();
    final loggedName = ApiConfig.currentUser?.fullName.trim();
    _proposerController = TextEditingController(
      text: (loggedName != null && loggedName.isNotEmpty)
          ? loggedName
          : 'Wisatawan Ranah Minang',
    );
    _vehicleAccessController.text = _selectedVehicles.join(', ');
    final initialPos = NetworkGpsMonitorService.instance.currentPosition;
    _gpsController.text =
        '${initialPos.latitude.toStringAsFixed(6)}, ${initialPos.longitude.toStringAsFixed(6)}';
    if (NetworkGpsMonitorService.instance.isGpsLocked) {
      _selectedLocationLabel = 'Lokasi Anda Saat Ini (GPS Aktif)';
      _gpsStatusMessage = NetworkGpsMonitorService.instance.gpsNote;
    } else {
      unawaited(_detectCurrentGpsLocation(silent: true));
    }
  }

  @override
  void dispose() {
    _gpsTimeoutTimer?.cancel();
    _nameController.dispose();
    _descController.dispose();
    _proposerController.dispose();
    _gpsController.dispose();
    _locationSearchController.dispose();
    _locationSearchFocusNode.dispose();
    _locationDropdownScrollController.dispose();
    _tipsController.dispose();
    _vehicleAccessController.dispose();
    super.dispose();
  }

  Future<void> _detectCurrentGpsLocation({bool silent = false}) async {
    if (_isDetectingGps) return;
    if (!silent) {
      setState(() {
        _isDetectingGps = true;
        _gpsStatusMessage = 'Mendeteksi posisi GPS perangkat Anda saat ini…';
      });
    }

    try {
      await _withCancellableTimeout(
        NetworkGpsMonitorService.instance.requestLocationPermissionAndStart(),
        const Duration(seconds: 4),
      );
      if (!mounted) return;
      final pos = await _withCancellableTimeout(
        NetworkGpsMonitorService.instance.refreshLocationNow(),
        const Duration(seconds: 4),
      );
      if (!mounted) return;
      setState(() {
        _isDetectingGps = false;
        _gpsController.text =
            '${pos.latitude.toStringAsFixed(6)}, ${pos.longitude.toStringAsFixed(6)}';
        _customGoogleMapsQuery = null;
        _selectedLocationLabel = NetworkGpsMonitorService.instance.isGpsLocked
            ? 'Lokasi Anda Saat Ini (GPS Terkunci ✓)'
            : 'Lokasi Saat Ini (Area Sumatera Barat)';
        _gpsStatusMessage = NetworkGpsMonitorService.instance.gpsNote;
        _isLocationDropdownOpen = false;
        _validationError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isDetectingGps = false;
        _gpsStatusMessage = NetworkGpsMonitorService.instance.gpsNote;
      });
    }
  }

  Future<void> _openGoogleMapsForSelectedLocation([String? queryOverride]) async {
    final customQuery = queryOverride ?? _customGoogleMapsQuery;
    final gpsText = _gpsController.text.replaceAll(' ', '');
    final url = (customQuery != null && customQuery.trim().isNotEmpty)
        ? 'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(customQuery.trim())}'
        : 'https://www.google.com/maps/search/?api=1&query=$gpsText';

    final uri = Uri.parse(url);
    bool launched = false;
    try {
      launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      launched = false;
    }
    if (!mounted) return;
    if (!launched) {
      setState(() {
        _gpsStatusMessage =
            'Tautan Google Maps siap untuk $_selectedLocationLabel ($gpsText)';
      });
    }
  }

  void _selectPresetMapDestination(
    SumbarMapDestination dest, {
    bool openMaps = false,
  }) {
    setState(() {
      _gpsController.text =
          '${dest.position.latitude.toStringAsFixed(6)}, ${dest.position.longitude.toStringAsFixed(6)}';
      _selectedLocationLabel = '${dest.name} (${dest.region})';
      _locationSearchController.text = dest.name;
      _locationSearchQuery = '';
      _customGoogleMapsQuery = '${dest.name}, ${dest.region}, Sumatera Barat';
      _isLocationDropdownOpen = false;
      _validationError = null;
      _gpsStatusMessage =
          'Titik GPS otomatis terisi dari ${dest.name} (${_gpsController.text})';
      for (final reg in _regions) {
        final shortReg = reg.replaceFirst(RegExp(r'^(Kab\.|Kota)\s+'), '');
        if (dest.region.toLowerCase().contains(shortReg.toLowerCase())) {
          _selectedRegion = reg;
          break;
        }
      }
    });
    _locationSearchFocusNode.unfocus();
    if (openMaps) {
      _openGoogleMapsForSelectedLocation();
    }
  }

  Future<void> _pickCoverPhoto(ImageSource source) async {
    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _coverPhotoBytes = bytes;
        _coverPhotoName = picked.name;
        _validationError = null;
      });
    } catch (_) {
      if (!mounted) return;
      // Fallback aman saat diuji di emulator/desktop tanpa kamera
      setState(() {
        _coverPhotoName = source == ImageSource.camera
            ? 'kamera_cover_wisata.jpg'
            : 'galeri_cover_wisata.jpg';
        _validationError = null;
      });
    }
  }

  Future<void> _pickPhoto360() async {
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 2400,
        imageQuality: 88,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _photo360Bytes = bytes;
        _photo360Name = picked.name;
        _photo360Attached = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _photo360Attached = !_photo360Attached;
        _photo360Name =
            _photo360Attached ? 'panorama_360_equirectangular.jpg' : null;
      });
    }
  }

  String _normalizeLocationName(String input) {
    return input.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  String _normalizeGpsKey(String input) {
    final parts = input.split(',');
    if (parts.length != 2) return input.trim();
    final lat = double.tryParse(parts[0].trim());
    final lng = double.tryParse(parts[1].trim());
    if (lat == null || lng == null) return input.trim();
    return '${lat.toStringAsFixed(3)},${lng.toStringAsFixed(3)}';
  }

  _DuplicateMatchInfo? _findDuplicateLocation(String rawName, String rawGps) {
    final normName = _normalizeLocationName(rawName);
    final gpsKey = _normalizeGpsKey(rawGps);

    for (final existing in kAllSumbarDestinations) {
      final catalogName = _normalizeLocationName(existing.title);
      if (catalogName == normName ||
          (normName.length >= 6 &&
              (catalogName.contains(normName) ||
                  normName.contains(catalogName)))) {
        return _DuplicateMatchInfo(
          title: existing.title,
          proposer: existing.resolvedProposerName,
          detailMessage:
              'Destinasi "${existing.title}" (${existing.region}) sudah terdaftar resmi di katalog WISGO. Setiap destinasi cukup diajukan 1 kali agar data tidak ganda.',
        );
      }
    }

    for (final submitted in UsulDestinasiSheet._submittedLocations) {
      if (submitted.normalizedName == normName ||
          (gpsKey.isNotEmpty && submitted.gpsKey == gpsKey)) {
        return _DuplicateMatchInfo(
          title: submitted.displayName,
          proposer: submitted.proposer,
          detailMessage:
              'Destinasi "${submitted.displayName}" (${submitted.region}) sudah pernah diajukan oleh ${submitted.proposer} dan sedang dalam antrean verifikasi.',
        );
      }
    }
    return null;
  }

  void _showDuplicateWarningPopup(_DuplicateMatchInfo info, {bool isDemo = false}) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 30),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.warmBorder, width: 1.0),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Ikon Segitiga Peringatan Merah Tajam & Minimalis
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: const Color(0xFFFEE2E2),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: const Color(0xFFFCA5A5),
                    width: 1.0,
                  ),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.warning_rounded,
                  color: Color(0xFFDC2626),
                  size: 26,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Destinasi Sudah Terdaftar',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Lokasi ini sudah ada di WISGO. Satu tempat cukup diajukan sekali.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.muted,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.cream,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.warmBorder),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.verified_rounded,
                      color: AppColors.forest,
                      size: 18,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            info.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                          Text(
                            'Oleh ${info.proposer}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.muted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 42,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.forest,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Mengerti',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _triggerTrialDuplicatePopup() {
    final typedName = _nameController.text.trim();
    final realMatch = typedName.isNotEmpty
        ? _findDuplicateLocation(typedName, _gpsController.text.trim())
        : null;
    final info = realMatch ??
        const _DuplicateMatchInfo(
          title: 'Lembah Harau & Sarasah Bunta',
          proposer: 'Budi Santoso',
          detailMessage:
              'Destinasi "Lembah Harau & Sarasah Bunta" (Kab. Lima Puluh Kota) sudah terdaftar di WISGO. Satu titik destinasi hanya perlu diusulkan sekali agar tidak duplikat.',
        );
    _showDuplicateWarningPopup(info, isDemo: true);
  }

  void _handleSubmitProposal() {
    final rawName = _nameController.text.trim();
    final name = rawName.isNotEmpty ? rawName : 'Sarasah Murai Indah';
    final desc = _descController.text.trim();
    final gpsRaw = _gpsController.text.trim();
    final vehicleText = _vehicleAccessController.text.trim();
    final proposer = _proposerController.text.trim().isNotEmpty
        ? _proposerController.text.trim()
        : 'Wisatawan Ranah Minang';

    // Validasi wajib Akses Kendaraan jika user mengosongkan saat sudah mulai mengisi form
    if (rawName.isNotEmpty && vehicleText.isEmpty) {
      setState(() {
        _validationError =
            'Akses Kendaraan wajib diisi atau dipilih terlebih dahulu.';
      });
      return;
    }

    final duplicate = _findDuplicateLocation(name, gpsRaw);
    if (duplicate != null) {
      setState(() => _validationError = null);
      _showDuplicateWarningPopup(duplicate);
      return;
    }

    final resolvedVehicle =
        vehicleText.isNotEmpty ? vehicleText : 'Mobil Pribadi OK';

    UsulDestinasiSheet._submittedLocations.insert(
      0,
      _SubmittedLocationRecord(
        normalizedName: _normalizeLocationName(name),
        displayName: name,
        proposer: proposer,
        region: _selectedRegion,
        category: _selectedCategory,
        vehicleAccess: resolvedVehicle,
        trailLevel: _selectedTrailLevel,
        signalLevel: _selectedSignalLevel,
        guideNeed: _selectedGuideNeed,
        gpsKey: _normalizeGpsKey(gpsRaw),
        submittedAt: 'Baru saja',
      ),
    );

    Navigator.pop(context);
    if (widget.onProposalSubmitted != null) {
      widget.onProposalSubmitted!(
        name: name,
        proposer: proposer,
        region: _selectedRegion,
        province: 'Sumatera Barat',
        category: _selectedCategory,
        description: desc,
        facilities: _selectedFacilities.toList(),
      );
    } else if (widget.onSubmitSuccess != null) {
      widget.onSubmitSuccess!(name);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;

    return Container(
      height: screenHeight * 0.92,
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            // Drag Handle
            Container(
              width: 38,
              height: 4,
              margin: const EdgeInsets.only(top: 10, bottom: 6),
              decoration: BoxDecoration(
                color: AppColors.warmBorder,
                borderRadius: BorderRadius.circular(99),
              ),
            ),

            // Top Header Bar (persis gambar referensi)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: Row(
                children: [
                  Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(999),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: AppColors.warmBorder),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.arrow_back_ios_new_rounded,
                              size: 12,
                              color: AppColors.ink,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'Batal',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const Expanded(
                    child: Text(
                      'USUL DESTINASI WISATA BARU',
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 58),
                ],
              ),
            ),

            // 2-Tab Switcher: Ajukan Destinasi | Riwayat Usulan Saya
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.creamSubtle,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.warmBorder),
                ),
                child: Row(
                  children: [
                    _buildTopTabButton(
                      index: 0,
                      icon: Icons.add_location_alt_rounded,
                      label: 'Ajukan Destinasi',
                    ),
                    _buildTopTabButton(
                      index: 1,
                      icon: Icons.history_rounded,
                      label: 'Riwayat Usulan Saya',
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1, color: AppColors.warmBorder),

            // Body Content
            Expanded(
              child: _activeTab == 0
                  ? _buildFormTabBody()
                  : _buildHistoryTabBody(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopTabButton({
    required int index,
    required IconData icon,
    required String label,
  }) {
    final active = _activeTab == index;
    return Expanded(
      child: Material(
        color: active ? AppColors.forest : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _activeTab = index),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 15,
                  color: active ? Colors.white : AppColors.muted,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: active ? Colors.white : AppColors.muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFormTabBody() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        if (_validationError != null) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.dangerBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppColors.danger.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  color: AppColors.danger,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _validationError!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.danger,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        // Kartu Form Utama (Putih Bersih sesuai 3 gambar referensi)
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.warmBorder),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.025),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Nama Tempat Wisata *
              _buildFieldHeader('Nama Tempat Wisata *', Icons.location_on_rounded),
              const SizedBox(height: 6),
              TextField(
                controller: _nameController,
                onChanged: (_) {
                  if (_validationError != null) {
                    setState(() => _validationError = null);
                  }
                },
                decoration: _inputDecoration('Contoh: Air Terjun Lubuk Hitam'),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 16),

              // 2. Deskripsi & Cerita Sejarah *
              _buildFieldHeader(
                'Deskripsi & Cerita Sejarah *',
                Icons.menu_book_rounded,
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _descController,
                maxLines: 3,
                minLines: 3,
                decoration: _inputDecoration(
                  'Ceritakan daya tarik alam & cerita tempat ini...',
                ),
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 16),

              // 3. Wilayah Kabupaten / Kota *
              _buildFieldHeader('Wilayah Kabupaten / Kota *', Icons.map_rounded),
              const SizedBox(height: 6),
              _buildElegantDropdown(
                dropdownKey: 'region',
                value: _selectedRegion,
                options: _regions,
                leadingIcon: Icons.location_city_rounded,
                maxMenuHeight: 220,
                onSelected: (val) => setState(() => _selectedRegion = val),
              ),
              const SizedBox(height: 16),

              // 4. Kategori Destinasi * (Grid 2x3 simetris memakai 6 ikon 3D Pin Peta)
              _buildFieldHeader('Kategori Destinasi *', Icons.category_rounded),
              const SizedBox(height: 8),
              GridView.builder(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _categories.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  mainAxisExtent: 42,
                ),
                itemBuilder: (context, index) {
                  final cat = _categories[index];
                  final label = cat['label'] as String;
                  final asset = cat['asset'] as String;
                  final icon = cat['icon'] as IconData;
                  final isSelected = label == _selectedCategory;
                  return Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => setState(() => _selectedCategory = label),
                      borderRadius: BorderRadius.circular(12),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppColors.sage.withValues(alpha: 0.9)
                              : AppColors.cream,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected
                                ? AppColors.forest.withValues(alpha: 0.55)
                                : AppColors.warmBorder,
                            width: isSelected ? 1.2 : 1.0,
                          ),
                        ),
                        child: Row(
                          children: [
                            Image.asset(
                              asset,
                              width: 20,
                              height: 20,
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.medium,
                              errorBuilder: (_, __, ___) => Icon(
                                icon,
                                size: 16,
                                color: isSelected
                                    ? AppColors.forest
                                    : AppColors.muted,
                              ),
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.8,
                                  fontWeight: isSelected
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: isSelected
                                      ? AppColors.forest
                                      : AppColors.ink,
                                ),
                              ),
                            ),
                            if (isSelected)
                              const Icon(
                                Icons.check_circle_rounded,
                                size: 15,
                                color: AppColors.forest,
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),

              // 5. Nama Pengusul
              _buildFieldHeader('Nama Pengusul', Icons.person_rounded),
              const SizedBox(height: 6),
              TextField(
                controller: _proposerController,
                decoration: _inputDecoration('Wisatawan Ranah Minang'),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 16),

              // 6. Lokasi & Titik Koordinat GPS * (Auto Lokasi Sekarang + Search Google Maps)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: _buildFieldHeader(
                      'Titik Koordinat GPS *',
                      Icons.my_location_rounded,
                    ),
                  ),
                  InkWell(
                    onTap: _isDetectingGps
                        ? null
                        : () => _detectCurrentGpsLocation(),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.successBorder,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: AppColors.success.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _isDetectingGps
                                ? Icons.sync_rounded
                                : Icons.gps_fixed_rounded,
                            size: 12,
                            color: AppColors.success,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _isDetectingGps
                                ? 'Mendeteksi...'
                                : 'Lokasi Sekarang',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppColors.success,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              const Text(
                'Otomatis mendeteksi lokasi Anda saat ini, atau cari lokasi wisata untuk diarahkan ke Google Maps.',
                style: TextStyle(fontSize: 11, color: AppColors.muted),
              ),
              const SizedBox(height: 8),
              _buildLocationGpsSearchPicker(),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: AppColors.creamSubtle,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.sageBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.location_on_rounded,
                          size: 16,
                          color: AppColors.danger,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _selectedLocationLabel,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Koordinat GPS: ${_gpsController.text}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  fontFamily: 'monospace',
                                  color: AppColors.forest,
                                ),
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setState(() =>
                                _showManualGpsField = !_showManualGpsField);
                          },
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            _showManualGpsField ? 'Tutup' : 'Edit GPS',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_gpsStatusMessage != null) ...[
                      const SizedBox(height: 5),
                      Text(
                        _gpsStatusMessage!,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.success,
                        ),
                      ),
                    ],
                    if (_showManualGpsField) ...[
                      const SizedBox(height: 8),
                      TextField(
                        controller: _gpsController,
                        decoration: _inputDecoration(
                          'Contoh: -0.098412, 100.672195',
                        ),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          fontFamily: 'monospace',
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ],
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => _openGoogleMapsForSelectedLocation(),
                        icon: const Icon(Icons.map_rounded, size: 15),
                        label: const Text(
                          'Buka & Arahkan di Google Maps ↗',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.forest,
                          backgroundColor: Colors.white,
                          side: const BorderSide(color: AppColors.sageBorder),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 7. Foto Cover Destinasi *
              Row(
                children: [
                  Expanded(
                    child: _buildFieldHeader(
                      'Foto Cover Destinasi *',
                      Icons.photo_camera_rounded,
                    ),
                  ),
                  const Text(
                    'Maks. 2 MB',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_coverPhotoName != null) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.sage.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.forest.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      if (_coverPhotoBytes != null)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.memory(
                            _coverPhotoBytes!,
                            width: 48,
                            height: 48,
                            fit: BoxFit.cover,
                          ),
                        )
                      else
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(
                            Icons.image_rounded,
                            color: AppColors.forest,
                          ),
                        ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Foto Cover Terpilih',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.forest,
                              ),
                            ),
                            Text(
                              _coverPhotoName!,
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
                      IconButton(
                        onPressed: () => setState(() {
                          _coverPhotoBytes = null;
                          _coverPhotoName = null;
                        }),
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: AppColors.muted,
                        ),
                        tooltip: 'Hapus foto cover',
                      ),
                    ],
                  ),
                ),
              ],
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickCoverPhoto(ImageSource.gallery),
                      icon: const Icon(
                        Icons.photo_library_outlined,
                        size: 16,
                        color: AppColors.ink,
                      ),
                      label: const Text(
                        'Pilih Galeri',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: AppColors.cream,
                        side: const BorderSide(color: AppColors.warmBorder),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickCoverPhoto(ImageSource.camera),
                      icon: const Icon(
                        Icons.camera_alt_outlined,
                        size: 16,
                        color: AppColors.ink,
                      ),
                      label: const Text(
                        'Ambil Kamera',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: AppColors.cream,
                        side: const BorderSide(color: AppColors.warmBorder),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // 8. Foto Panorama 360° (Opsional)
              Row(
                children: [
                  Expanded(
                    child: _buildFieldHeader(
                      'Foto Panorama 360°',
                      Icons.threesixty_rounded,
                    ),
                  ),
                  const Text(
                    'Opsional',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Material(
                color: _photo360Attached
                    ? AppColors.sage.withValues(alpha: 0.7)
                    : AppColors.cream,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: _pickPhoto360,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _photo360Attached
                            ? AppColors.forest
                            : AppColors.warmBorder,
                        width: _photo360Attached ? 1.4 : 1.0,
                      ),
                    ),
                    child: Row(
                      children: [
                        if (_photo360Bytes != null)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.memory(
                              _photo360Bytes!,
                              width: 40,
                              height: 40,
                              fit: BoxFit.cover,
                            ),
                          )
                        else
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              _photo360Attached
                                  ? Icons.check_circle_rounded
                                  : Icons.add_photo_alternate_rounded,
                              color: AppColors.forest,
                              size: 20,
                            ),
                          ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _photo360Attached
                                    ? 'Foto 360° Terlampir'
                                    : 'Unggah Foto Panorama 360°',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.forest,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                _photo360Name ?? 'Rasio 2:1 (JPG / PNG)',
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
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // 9. Tips Menjaga Kelestarian Alam *
              _buildFieldHeader(
                'Tips Menjaga Kelestarian Alam *',
                Icons.eco_rounded,
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _tipsController,
                maxLines: 2,
                minLines: 2,
                decoration: _inputDecoration(
                  'Contoh: Bawa pulang sampah & jaga flora sekitar',
                ),
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 16),

              // 10. Akses Kendaraan * (Langsung input + pilih beberapa opsi kendaraan)
              _buildFieldHeader(
                'Akses Kendaraan *',
                Icons.directions_car_filled_rounded,
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _vehicleAccessController,
                onChanged: (val) {
                  final tokens = val
                      .split(',')
                      .map((e) => e.trim())
                      .where((e) => e.isNotEmpty)
                      .toSet();
                  setState(() {
                    _selectedVehicles
                      ..clear()
                      ..addAll(
                        _vehicleOptions
                            .map((o) => o['label'] as String)
                            .where(tokens.contains),
                      );
                    _validationError = null;
                  });
                },
                decoration: _inputDecoration(
                  'Pilih beberapa kendaraan di bawah atau ketik akses',
                ),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _vehicleOptions.map((opt) {
                  final label = opt['label'] as String;
                  final icon = opt['icon'] as IconData;
                  final isSelected = _selectedVehicles.contains(label);
                  return _buildSelectablePill(
                    label: label,
                    icon: icon,
                    isSelected: isSelected,
                    onTap: () {
                      setState(() {
                        if (isSelected) {
                          _selectedVehicles.remove(label);
                        } else {
                          _selectedVehicles.add(label);
                        }
                        final ordered = _vehicleOptions
                            .map((o) => o['label'] as String)
                            .where(_selectedVehicles.contains)
                            .toList();
                        _vehicleAccessController.text = ordered.join(', ');
                        _validationError = null;
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),

              // 11. Dropdown 1: Level Jalur (Membuka elegan tepat di bawah kotak)
              _buildFieldHeader('Level Jalur', Icons.hiking_rounded),
              const SizedBox(height: 6),
              _buildElegantDropdown(
                dropdownKey: 'trail',
                value: _selectedTrailLevel,
                options: _trailLevels,
                leadingIcon: Icons.terrain_rounded,
                onSelected: (val) => setState(() => _selectedTrailLevel = val),
              ),
              const SizedBox(height: 14),

              // 12. Dropdown 2: Sinyal Seluler
              _buildFieldHeader(
                'Sinyal Seluler',
                Icons.signal_cellular_alt_rounded,
              ),
              const SizedBox(height: 6),
              _buildElegantDropdown(
                dropdownKey: 'signal',
                value: _selectedSignalLevel,
                options: _signalLevels,
                leadingIcon: Icons.cell_tower_rounded,
                onSelected: (val) => setState(() => _selectedSignalLevel = val),
              ),
              const SizedBox(height: 14),

              // 13. Dropdown 3: Kebutuhan Pemandu
              _buildFieldHeader(
                'Kebutuhan Pemandu',
                Icons.support_agent_rounded,
              ),
              const SizedBox(height: 6),
              _buildElegantDropdown(
                dropdownKey: 'guide',
                value: _selectedGuideNeed,
                options: _guideNeeds,
                leadingIcon: Icons.person_pin_circle_rounded,
                onSelected: (val) => setState(() => _selectedGuideNeed = val),
              ),
              const SizedBox(height: 16),

              // 14. Fasilitas yang Tersedia di Lokasi (Grid 2 Kolom Simetris 14 Ikon 3D)
              _buildFieldHeader(
                'Fasilitas yang Tersedia di Lokasi',
                Icons.check_circle_outline_rounded,
              ),
              const SizedBox(height: 8),
              GridView.builder(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _facilityOptions.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  mainAxisExtent: 42,
                ),
                itemBuilder: (context, index) {
                  final fac = _facilityOptions[index];
                  final facName = fac['name'] as String;
                  final facIcon = fac['icon'] as IconData;
                  final isChecked = _selectedFacilities.contains(facName);
                  return Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () {
                        setState(() {
                          if (isChecked) {
                            _selectedFacilities.remove(facName);
                          } else {
                            _selectedFacilities.add(facName);
                          }
                        });
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: isChecked
                              ? AppColors.sage.withValues(alpha: 0.9)
                              : AppColors.cream,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isChecked
                                ? AppColors.forest.withValues(alpha: 0.55)
                                : AppColors.warmBorder,
                            width: isChecked ? 1.2 : 1.0,
                          ),
                        ),
                        child: Row(
                          children: [
                            WisgoFacilityIcon(
                              facilityName: facName,
                              size: 19,
                              fallbackIcon: facIcon,
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                facName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: isChecked
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: isChecked
                                      ? AppColors.forest
                                      : AppColors.ink,
                                ),
                              ),
                            ),
                            if (isChecked)
                              const Icon(
                                Icons.check_circle_rounded,
                                size: 15,
                                color: AppColors.forest,
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Tombol Percobaan Cek Duplikasi (Pra-Integrasi Backend)
        SizedBox(
          width: double.infinity,
          height: 42,
          child: OutlinedButton.icon(
            onPressed: _triggerTrialDuplicatePopup,
            icon: const Icon(
              Icons.science_outlined,
              size: 16,
              color: AppColors.terracotta,
            ),
            label: const Text(
              'Uji Pop-up: Simulasi Destinasi Sudah Ada',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.terracotta,
              ),
            ),
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.white,
              side: BorderSide(
                color: AppColors.terracotta.withValues(alpha: 0.45),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Tombol Kirim Usulan
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton.icon(
            onPressed: _handleSubmitProposal,
            icon: const Icon(Icons.send_rounded, size: 16),
            label: const Text(
              'Kirimkan Usulan Destinasi',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.forest,
              foregroundColor: AppColors.cream,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHistoryTabBody() {
    final records = UsulDestinasiSheet._submittedLocations;
    if (records.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: AppColors.sage,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Icon(
                  Icons.history_edu_rounded,
                  color: AppColors.forest,
                  size: 30,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Belum Ada Riwayat Usulan',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 5),
              const Text(
                'Destinasi wisata baru yang kamu ajukan akan muncul di sini beserta status verifikasinya.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.muted,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: () => setState(() => _activeTab = 0),
                icon: const Icon(Icons.add_location_alt_rounded, size: 16),
                label: const Text(
                  'Ajukan Destinasi Pertama',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.forest,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      itemCount: records.length,
      itemBuilder: (context, idx) {
        final rec = records[idx];
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.warmBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      rec.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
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
                      color: AppColors.warningBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      'Menunggu Review',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.warningDark,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${rec.region} • ${rec.category} • ${rec.submittedAt}',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _buildMiniMetaChip(rec.vehicleAccess),
                  _buildMiniMetaChip('Level Jalur: ${rec.trailLevel}'),
                  _buildMiniMetaChip(rec.signalLevel),
                  _buildMiniMetaChip('Pemandu: ${rec.guideNeed}'),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMiniMetaChip(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.warmBorder),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: AppColors.forest,
        ),
      ),
    );
  }

  Widget _buildSelectablePill({
    required String label,
    IconData? icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected
                ? AppColors.sage.withValues(alpha: 0.92)
                : AppColors.cream,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isSelected
                  ? AppColors.forest.withValues(alpha: 0.55)
                  : AppColors.warmBorder,
              width: isSelected ? 1.2 : 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 14,
                  color: isSelected ? AppColors.forest : AppColors.muted,
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                    color: isSelected ? AppColors.forest : AppColors.ink,
                  ),
                ),
              ),
              if (isSelected) ...[
                const SizedBox(width: 5),
                const Icon(
                  Icons.check_circle_rounded,
                  size: 14,
                  color: AppColors.forest,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLocationGpsSearchPicker() {
    final q = _locationSearchQuery.trim().toLowerCase();
    final filtered = kSumbarMapDestinations.where((d) {
      if (q.isEmpty) return true;
      return d.name.toLowerCase().contains(q) ||
          d.region.toLowerCase().contains(q) ||
          d.category.toLowerCase().contains(q);
    }).toList();
    final rawQuery = _locationSearchQuery.trim();

    return TapRegion(
      onTapOutside: (_) {
        if (_isLocationDropdownOpen || _locationSearchFocusNode.hasFocus) {
          setState(() => _isLocationDropdownOpen = false);
          _locationSearchFocusNode.unfocus();
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _isLocationDropdownOpen
                    ? AppColors.forest
                    : AppColors.warmBorder,
                width: _isLocationDropdownOpen ? 1.5 : 1.2,
              ),
            ),
            child: TextField(
              key: const Key('usul_gps_search_field'),
              controller: _locationSearchController,
              focusNode: _locationSearchFocusNode,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
              decoration: InputDecoration(
                hintText:
                    'Cari lokasi / tempat wisata untuk otomatis ke Google Maps...',
                hintStyle: const TextStyle(fontSize: 12, color: AppColors.muted),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  size: 19,
                  color: AppColors.forest,
                ),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_locationSearchController.text.isNotEmpty)
                      IconButton(
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 17,
                          color: AppColors.muted,
                        ),
                        onPressed: () {
                          setState(() {
                            _locationSearchController.clear();
                            _locationSearchQuery = '';
                            _isLocationDropdownOpen = true;
                          });
                        },
                      ),
                    IconButton(
                      icon: Icon(
                        _isLocationDropdownOpen
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        color: AppColors.forest,
                      ),
                      onPressed: () {
                        setState(() {
                          _isLocationDropdownOpen = !_isLocationDropdownOpen;
                          if (_isLocationDropdownOpen) {
                            _locationSearchQuery =
                                _locationSearchController.text;
                            _locationSearchFocusNode.requestFocus();
                          } else {
                            _locationSearchFocusNode.unfocus();
                          }
                        });
                      },
                    ),
                  ],
                ),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
              ),
              onTap: () {
                setState(() {
                  _isLocationDropdownOpen = true;
                  _locationSearchQuery = '';
                  _locationSearchController.clear();
                });
              },
              onChanged: (val) {
                setState(() {
                  _isLocationDropdownOpen = true;
                  _locationSearchQuery = val;
                });
              },
            ),
          ),
          if (_isLocationDropdownOpen)
            Container(
              margin: const EdgeInsets.only(top: 6),
              constraints: const BoxConstraints(maxHeight: 204),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.sageBorder),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.ink.withValues(alpha: 0.08),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                child: Scrollbar(
                  controller: _locationDropdownScrollController,
                  thumbVisibility: true,
                  child: ListView(
                    controller: _locationDropdownScrollController,
                    primary: false,
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    children: [
                      if (rawQuery.isEmpty) ...[
                        ListTile(
                          dense: true,
                          leading: const Icon(
                            Icons.my_location_rounded,
                            size: 18,
                            color: AppColors.success,
                          ),
                          title: const Text(
                            'Gunakan Lokasi Sekarang (GPS Perangkat)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AppColors.success,
                            ),
                          ),
                          subtitle: Text(
                            NetworkGpsMonitorService.instance.gpsNote,
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: AppColors.muted,
                            ),
                          ),
                          onTap: () => _detectCurrentGpsLocation(),
                        ),
                        const Divider(height: 1, color: AppColors.creamSubtle),
                      ],
                      if (filtered.isEmpty && rawQuery.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(14),
                          child: Text(
                            'Daftar lokasi Sumbar tidak tersedia.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11.5, color: AppColors.muted),
                          ),
                        )
                      else
                        ...filtered.map((dest) {
                          return ListTile(
                            dense: true,
                            leading: const Icon(
                              Icons.location_on_rounded,
                              size: 18,
                              color: AppColors.danger,
                            ),
                            title: Text(
                              dest.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                            subtitle: Text(
                              '${dest.region} • ${dest.position.latitude.toStringAsFixed(4)}, ${dest.position.longitude.toStringAsFixed(4)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: AppColors.muted,
                              ),
                            ),
                            trailing: IconButton(
                              tooltip: 'Buka di Google Maps',
                              icon: const Icon(
                                Icons.open_in_new_rounded,
                                size: 16,
                                color: AppColors.forest,
                              ),
                              onPressed: () => _selectPresetMapDestination(
                                dest,
                                openMaps: true,
                              ),
                            ),
                            onTap: () => _selectPresetMapDestination(dest),
                          );
                        }),
                      if (rawQuery.isNotEmpty) ...[
                        if (filtered.isNotEmpty)
                          const Divider(height: 1, color: AppColors.creamSubtle),
                        ListTile(
                          dense: true,
                          leading: const Icon(
                            Icons.map_rounded,
                            size: 18,
                            color: AppColors.forest,
                          ),
                          title: Text(
                            'Cari "$rawQuery" di Google Maps ↗',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AppColors.forest,
                            ),
                          ),
                          subtitle: const Text(
                            'Otomatis buka Google Maps & pakai lokasi pencarian',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: AppColors.muted,
                            ),
                          ),
                          onTap: () {
                            setState(() {
                              _selectedLocationLabel = rawQuery;
                              _customGoogleMapsQuery =
                                  '$rawQuery Sumatera Barat';
                              _isLocationDropdownOpen = false;
                              _gpsStatusMessage =
                                  'Mengarahkan "$rawQuery" ke Google Maps';
                            });
                            _locationSearchFocusNode.unfocus();
                            _openGoogleMapsForSelectedLocation();
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Dropdown kustom super-smooth (SizeTransition + FadeTransition + kurva easeInOutCubic)
  /// yang membuka mulus tepat DI BAWAH kotak input tanpa melayang menimpa tengah kotak.
  Widget _buildElegantDropdown({
    required String dropdownKey,
    required String value,
    required List<String> options,
    required IconData leadingIcon,
    required ValueChanged<String> onSelected,
    double? maxMenuHeight,
  }) {
    final bool isOpen = _openDropdownKey == dropdownKey;

    return _SmoothDropdownField(
      value: value,
      options: options,
      leadingIcon: leadingIcon,
      isOpen: isOpen,
      maxMenuHeight: maxMenuHeight,
      onToggle: () {
        FocusScope.of(context).unfocus();
        setState(() {
          _openDropdownKey = isOpen ? null : dropdownKey;
        });
      },
      onSelected: (opt) {
        onSelected(opt);
        setState(() => _openDropdownKey = null);
      },
    );
  }

  Widget _buildFieldHeader(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 15, color: AppColors.forest),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
              letterSpacing: 0.1,
            ),
          ),
        ),
      ],
    );
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 12, color: AppColors.muted),
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.warmBorder, width: 1.2),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.warmBorder, width: 1.2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.forest, width: 1.6),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    );
  }
}

/// Widget dropdown elegan dengan animasi mulus (`SizeTransition` + `FadeTransition` +
/// `RotationTransition`) yang meluncur lembut tepat DI BAWAH kotak input.
class _SmoothDropdownField extends StatefulWidget {
  final String value;
  final List<String> options;
  final IconData leadingIcon;
  final bool isOpen;
  final double? maxMenuHeight;
  final VoidCallback onToggle;
  final ValueChanged<String> onSelected;

  const _SmoothDropdownField({
    required this.value,
    required this.options,
    required this.leadingIcon,
    required this.isOpen,
    required this.onToggle,
    required this.onSelected,
    this.maxMenuHeight,
  });

  @override
  State<_SmoothDropdownField> createState() => _SmoothDropdownFieldState();
}

class _SmoothDropdownFieldState extends State<_SmoothDropdownField>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _sizeCurve;
  late final Animation<double> _fadeCurve;
  late final Animation<double> _chevronTurns;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      reverseDuration: const Duration(milliseconds: 220),
      value: widget.isOpen ? 1.0 : 0.0,
    );
    _sizeCurve = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _fadeCurve = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.15, 1.0, curve: Curves.easeOut),
      reverseCurve: const Interval(0.0, 0.75, curve: Curves.easeIn),
    );
    _chevronTurns = Tween<double>(begin: 0.0, end: 0.5).animate(_sizeCurve);
  }

  @override
  void didUpdateWidget(covariant _SmoothDropdownField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen != oldWidget.isOpen) {
      if (widget.isOpen) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isOpen = widget.isOpen;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: widget.onToggle,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                color: isOpen
                    ? AppColors.sage.withValues(alpha: 0.22)
                    : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isOpen
                      ? AppColors.forest.withValues(alpha: 0.55)
                      : AppColors.warmBorder,
                  width: isOpen ? 1.3 : 1.1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.forest.withValues(
                      alpha: isOpen ? 0.07 : 0.0,
                    ),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: isOpen
                          ? AppColors.forest
                          : AppColors.sage.withValues(alpha: 0.78),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(
                      widget.leadingIcon,
                      size: 15,
                      color: isOpen ? Colors.white : AppColors.forest,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  RotationTransition(
                    turns: _chevronTurns,
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 20,
                      color: isOpen ? AppColors.forest : AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        ClipRect(
          child: SizeTransition(
            sizeFactor: _sizeCurve,
            axisAlignment: -1.0,
            child: FadeTransition(
              opacity: _fadeCurve,
              child: Container(
                margin: const EdgeInsets.only(top: 6),
                constraints: widget.maxMenuHeight != null
                    ? BoxConstraints(maxHeight: widget.maxMenuHeight!)
                    : null,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.warmBorder.withValues(alpha: 0.95),
                    width: 1.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.ink.withValues(alpha: 0.07),
                      blurRadius: 12,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: SingleChildScrollView(
                  physics: widget.maxMenuHeight != null
                      ? const BouncingScrollPhysics()
                      : const NeverScrollableScrollPhysics(),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(widget.options.length, (i) {
                      final opt = widget.options[i];
                      final selected = opt == widget.value;
                      return Material(
                        color: selected
                            ? AppColors.sage.withValues(alpha: 0.48)
                            : Colors.white,
                        child: InkWell(
                          onTap: () => widget.onSelected(opt),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 11,
                            ),
                            decoration: i < widget.options.length - 1
                                ? BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(
                                        color: AppColors.warmBorder
                                            .withValues(alpha: 0.55),
                                      ),
                                    ),
                                  )
                                : null,
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    opt,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: selected
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      color: selected
                                          ? AppColors.forest
                                          : AppColors.ink,
                                    ),
                                  ),
                                ),
                                if (selected) ...[
                                  const SizedBox(width: 8),
                                  const Icon(
                                    Icons.check_circle_rounded,
                                    size: 16,
                                    color: AppColors.forest,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
