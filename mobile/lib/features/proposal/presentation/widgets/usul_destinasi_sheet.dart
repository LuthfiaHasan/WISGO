import 'dart:async';
import 'package:flutter/material.dart';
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
  final String gpsKey;

  const _SubmittedLocationRecord({
    required this.normalizedName,
    required this.displayName,
    required this.proposer,
    required this.gpsKey,
  });
}

/// Formulir Usulan Destinasi Wisata Baru (Hidden Gem)
/// - Aturan 1 Lokasi = 1 Pengusul (anti-duplikasi nama / titik GPS)
/// - Atribusi penyedia resmi: Provided by WISGO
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

  /// Registry lokal lokasi yang sudah pernah diajukan (1 lokasi hanya boleh disubmit 1 orang)
  static final List<_SubmittedLocationRecord> _submittedLocations = [];

  static void clearSubmittedRegistryForTest() => _submittedLocations.clear();

  @override
  State<UsulDestinasiSheet> createState() => _UsulDestinasiSheetState();
}

class _UsulDestinasiSheetState extends State<UsulDestinasiSheet> {
  // Controllers
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descController = TextEditingController();
  late final TextEditingController _proposerController;
  final TextEditingController _ownerWhatsAppController =
      TextEditingController(text: '+62 812-7578-953');
  final TextEditingController _gpsController = TextEditingController();
  final TextEditingController _locationSearchController = TextEditingController();
  final FocusNode _locationSearchFocusNode = FocusNode();
  final ScrollController _locationDropdownScrollController = ScrollController();
  final TextEditingController _feeInfoController = TextEditingController(
    text: 'Karcis Masuk: Rp 5.000 / orang, Parkir Motor: Rp 2.000, Mobil: Rp 5.000',
  );

  String? _duplicateError;
  String? _gpsStatusMessage;
  bool _isDetectingGps = false;
  bool _isLocationDropdownOpen = false;
  bool _showManualGpsField = false;
  String _locationSearchQuery = '';
  String _selectedLocationLabel = 'Lokasi Anda Saat Ini (GPS Perangkat)';
  String? _customGoogleMapsQuery;

  @override
  void initState() {
    super.initState();
    final loggedName = ApiConfig.currentUser?.fullName.trim();
    _proposerController = TextEditingController(
      text: (loggedName != null && loggedName.isNotEmpty)
          ? loggedName
          : 'Wisatawan WISGO',
    );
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

  String _selectedProvince = 'Sumatera Barat';
  String _selectedRegion = 'Kab. Lima Puluh Kota';
  String _selectedCategory = 'Air Terjun';
  bool _photo360Attached = false;

  final List<String> _provinces = [
    'Sumatera Barat',
    'Aceh',
    'Riau',
  ];

  final List<String> _regions = [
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

  final List<String> _categories = [
    'Air Terjun',
    'Gunung / Bukit',
    'Sungai / Danau',
    'Pantai / Pulau',
    'Hutan / Goa',
  ];

  final Set<String> _selectedFacilities = {
    'Area Parkir',
    'Toilet Bersih',
    'Musholla',
    'Warung Kuliner',
  };

  final List<Map<String, dynamic>> _facilityOptions = [
    {'name': 'Area Parkir', 'icon': Icons.local_parking_rounded},
    {'name': 'Toilet Bersih', 'icon': Icons.wc_rounded},
    {'name': 'Musholla', 'icon': Icons.mosque_rounded},
    {'name': 'Warung Kuliner', 'icon': Icons.restaurant_rounded},
    {'name': 'Gazebo / Pondok', 'icon': Icons.deck_rounded},
    {'name': 'Jalur Trekking', 'icon': Icons.hiking_rounded},
    {'name': 'Pemandu Lokal', 'icon': Icons.support_agent_rounded},
    {'name': 'Spot Foto Alami', 'icon': Icons.camera_alt_rounded},
  ];

  Timer? _gpsTimeoutTimer;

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
  void dispose() {
    _gpsTimeoutTimer?.cancel();
    _nameController.dispose();
    _descController.dispose();
    _proposerController.dispose();
    _ownerWhatsAppController.dispose();
    _gpsController.dispose();
    _locationSearchController.dispose();
    _locationSearchFocusNode.dispose();
    _locationDropdownScrollController.dispose();
    _feeInfoController.dispose();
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
      _gpsStatusMessage =
          'Titik GPS otomatis terisi dari ${dest.name} (${_gpsController.text})';
      // Cocokkan wilayah otomatis jika tersedia di daftar wilayah Sumbar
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

  void _fillSampleNarrative() {
    setState(() {
      _descController.text =
          'Sarasah Murai merupakan air terjun bertingkat tujuh yang tersembunyi di kawasan hutan adat Harau. Dahulu riam airnya menjadi tempat berkumpul dan bersarangnya burung murai batu endemik Minangkabau. Airnya yang jernih bersumber dari pegunungan Bukit Barisan, menghadirkan kesegaran alami serta kearifan falsafah "Alam Takambang Jadi Guru".';
    });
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
    // Bulatkan ke 3 desimal (~110m radius) untuk deteksi duplikat titik lokasi yang sama
    return '${lat.toStringAsFixed(3)},${lng.toStringAsFixed(3)}';
  }

  String? _checkDuplicateLocation(String rawName, String rawGps) {
    final normName = _normalizeLocationName(rawName);
    final gpsKey = _normalizeGpsKey(rawGps);

    // 1. Cek terhadap katalog destinasi resmi WISGO
    for (final existing in kAllSumbarDestinations) {
      final catalogName = _normalizeLocationName(existing.title);
      if (catalogName == normName ||
          (normName.length >= 6 &&
              (catalogName.contains(normName) || normName.contains(catalogName)))) {
        return 'Lokasi "${existing.title}" sudah terdaftar resmi (Provided by WISGO). Satu lokasi hanya dapat diajukan 1 kali.';
      }
    }

    // 2. Cek terhadap usulan yang sudah pernah disubmit pengguna sebelumnya
    for (final submitted in UsulDestinasiSheet._submittedLocations) {
      if (submitted.normalizedName == normName ||
          (gpsKey.isNotEmpty && submitted.gpsKey == gpsKey)) {
        return 'Lokasi "${submitted.displayName}" sudah disubmit oleh ${submitted.proposer} (Provided by WISGO). Satu lokasi hanya dapat disubmit oleh 1 orang.';
      }
    }
    return null;
  }

  void _handleSubmitProposal() {
    final rawName = _nameController.text.trim();
    final name = rawName.isNotEmpty ? rawName : 'Sarasah Murai Indah';
    final gpsRaw = _gpsController.text.trim();
    final proposer = _proposerController.text.trim().isNotEmpty
        ? _proposerController.text.trim()
        : 'Wisatawan WISGO';

    final duplicateMessage = _checkDuplicateLocation(name, gpsRaw);
    if (duplicateMessage != null) {
      setState(() => _duplicateError = duplicateMessage);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            duplicateMessage,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          backgroundColor: AppColors.terracotta,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          duration: const Duration(seconds: 3),
        ),
      );
      return;
    }

    UsulDestinasiSheet._submittedLocations.add(
      _SubmittedLocationRecord(
        normalizedName: _normalizeLocationName(name),
        displayName: name,
        proposer: proposer,
        gpsKey: _normalizeGpsKey(gpsRaw),
      ),
    );

    Navigator.pop(context);
    if (widget.onProposalSubmitted != null) {
      widget.onProposalSubmitted!(
        name: name,
        proposer: proposer,
        region: _selectedProvince == 'Sumatera Barat'
            ? _selectedRegion
            : 'Wilayah $_selectedProvince',
        province: _selectedProvince,
        category: _selectedCategory,
        description: _descController.text.trim(),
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
      child: Column(
        children: [
          // Top Handle Bar
          Container(
            width: 38,
            height: 4,
            margin: const EdgeInsets.only(top: 10, bottom: 6),
            decoration: BoxDecoration(
              color: AppColors.warmBorder,
              borderRadius: BorderRadius.circular(99),
            ),
          ),

          // Top Header Bar
          Container(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            decoration: const BoxDecoration(
              color: AppColors.cream,
              border: Border(bottom: BorderSide(color: AppColors.warmBorder)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.sageBorder),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.arrow_back_ios_new_rounded, size: 12, color: AppColors.ink),
                        SizedBox(width: 4),
                        Text(
                          'Batal',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Flexible(
                  child: Text(
                    'USUL DESTINASI WISATA BARU',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: AppColors.forest,
                    ),
                  ),
                ),
                const SizedBox(width: 60),
              ],
            ),
          ),

          // Scrollable Body
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
              children: [
                // Info Badge: Aturan 1 Lokasi = 1 Pengusul + Provided by WISGO
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.sage,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.sageBorder),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.verified_rounded, color: AppColors.forest, size: 18),
                      SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Provided by WISGO • 1 Lokasi = 1 Pengusul',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.forest,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Setiap titik wisata hanya dapat disubmit oleh 1 orang dan diverifikasi resmi oleh tim WISGO & Dinas Pariwisata Sumbar.',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.ink,
                                height: 1.4,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (_duplicateError != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.dangerBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppColors.danger.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          color: AppColors.danger,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _duplicateError!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.danger,
                              fontWeight: FontWeight.w600,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),

                // Form Container
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.sageBorder),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.02),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1. Nama Tempat
                      _buildFieldHeader('Nama Tempat Wisata', Icons.place_rounded),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _nameController,
                        decoration: _inputDecoration('Contoh: Sarasah Murai Tingkat 7'),
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 16),

                      // 2. Deskripsi & Cerita Sejarah
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: _buildFieldHeader(
                              'Deskripsi & Cerita Sejarah',
                              Icons.menu_book_rounded,
                            ),
                          ),
                          GestureDetector(
                            onTap: _fillSampleNarrative,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppColors.sage,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: const Text(
                                'Isi Contoh Narasi',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.forest,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      const Text(
                        'Tuliskan keunikan alam, legenda rakyat, atau sejarah nagari untuk panduan wisatawan.',
                        style: TextStyle(fontSize: 11, color: AppColors.muted, height: 1.3),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _descController,
                        maxLines: 4,
                        minLines: 3,
                        decoration: _inputDecoration(
                          'Ceritakan daya tarik alam dan kearifan lokal tempat ini...',
                        ),
                        style: const TextStyle(fontSize: 12),
                      ),
                      const SizedBox(height: 16),

                      // 3. Provinsi & Wilayah Kabupaten / Kota
                      _buildFieldHeader('Provinsi Lokasi Wisata', Icons.public_rounded),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        initialValue: _selectedProvince,
                        isExpanded: true,
                        decoration: _inputDecoration('Pilih Provinsi'),
                        items: _provinces.map((prov) {
                          return DropdownMenuItem(
                            value: prov,
                            child: Text(
                              prov,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _selectedProvince = val);
                        },
                      ),
                      const SizedBox(height: 16),

                      _buildFieldHeader('Wilayah Kabupaten / Kota', Icons.map_rounded),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        initialValue: _selectedRegion,
                        decoration: _inputDecoration('Pilih Wilayah'),
                        items: _regions.map((reg) {
                          return DropdownMenuItem(
                            value: reg,
                            child: Text(
                              reg,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _selectedRegion = val);
                        },
                      ),
                      const SizedBox(height: 16),

                      // 4. Nama Pengusul & Hak Cipta Foto
                      _buildFieldHeader('Nama Pengusul & Hak Cipta Foto', Icons.camera_alt_rounded),
                      const SizedBox(height: 3),
                      const Text(
                        'Ditampilkan pada Card & Detail Lokasi sebagai pemilik hak cipta foto dan pengusul lokasi.',
                        style: TextStyle(fontSize: 11, color: AppColors.muted),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _proposerController,
                        decoration: _inputDecoration('Nama Lengkap Pengusul / Fotografer'),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 16),

                      // 5. Nomor WhatsApp Pengelola
                      _buildFieldHeader(
                        'Nomor WhatsApp Pengelola / Pokdarwis',
                        Icons.chat_bubble_outline_rounded,
                      ),
                      const SizedBox(height: 3),
                      const Text(
                        'Nomor pengelola resmi yang dapat dihubungi pengunjung untuk reservasi langsung.',
                        style: TextStyle(fontSize: 11, color: AppColors.muted),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _ownerWhatsAppController,
                        keyboardType: TextInputType.phone,
                        decoration: _inputDecoration('Contoh: +62 812-7578-953'),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 16),

                      // 6. Lokasi & Titik Koordinat GPS (Auto Lokasi Sekarang + Search Google Maps)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: _buildFieldHeader(
                              'Titik Koordinat GPS',
                              Icons.my_location_rounded,
                            ),
                          ),
                          InkWell(
                            onTap: _isDetectingGps
                                ? null
                                : () => _detectCurrentGpsLocation(),
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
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

                      // Search Lokasi + Drop Down Scroll + Google Maps
                      _buildLocationGpsSearchPicker(),
                      const SizedBox(height: 8),

                      // Kartu Ringkasan Lokasi & Koordinat Terpilih + Tombol Google Maps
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
                                        horizontal: 8, vertical: 2),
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
                                    'Contoh: -0.098412, 100.672195'),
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
                                onPressed: () =>
                                    _openGoogleMapsForSelectedLocation(),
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
                                  side: const BorderSide(
                                      color: AppColors.sageBorder),
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 8),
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

                      // 7. Foto Panorama 360°
                      _buildFieldHeader(
                        'Foto Panorama 360° (Tur Virtual)',
                        Icons.threesixty_rounded,
                      ),
                      const SizedBox(height: 3),
                      const Text(
                        'Unggah foto panorama alam untuk pengalaman tur interaktif wisatawan.',
                        style: TextStyle(fontSize: 11, color: AppColors.muted),
                      ),
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: () {
                          setState(() => _photo360Attached = !_photo360Attached);
                        },
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                          decoration: BoxDecoration(
                            color: _photo360Attached ? AppColors.successBorder : AppColors.cream,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: _photo360Attached
                                  ? AppColors.success
                                  : AppColors.sageBorder,
                              width: _photo360Attached ? 1.5 : 1,
                            ),
                          ),
                          child: Column(
                            children: [
                              Icon(
                                _photo360Attached
                                    ? Icons.check_circle_rounded
                                    : Icons.add_photo_alternate_rounded,
                                color: _photo360Attached
                                    ? AppColors.success
                                    : AppColors.forest,
                                size: 30,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _photo360Attached
                                    ? 'Foto Panorama 360° Terpilih (Sarasah_Murai.jpg)'
                                    : 'Ketuk untuk Unggah Foto Panorama 360°',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: _photo360Attached
                                      ? AppColors.success
                                      : AppColors.forest,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _photo360Attached
                                    ? 'Format Equirectangular 2:1 siap untuk render virtual'
                                    : 'Mendukung format JPG/PNG resolusi tinggi (rasio 2:1)',
                                style: const TextStyle(fontSize: 11, color: AppColors.muted),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // 8. Kategori Wisata (Pil Frosted-Glass Lembut + Ikon 3D)
                      _buildFieldHeader('Kategori Wisata Alam', Icons.category_rounded),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _categories.map((cat) {
                          final isSelected = cat == _selectedCategory;
                          return Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () => setState(() => _selectedCategory = cat),
                              borderRadius: BorderRadius.circular(999),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? AppColors.sage.withValues(alpha: 0.9)
                                      : AppColors.cream,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: isSelected
                                        ? AppColors.brush.withValues(alpha: 0.55)
                                        : AppColors.warmBorder,
                                    width: isSelected ? 1.2 : 1.0,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Image.asset(
                                      resolveNatureCategoryAsset(cat),
                                      width: 18,
                                      height: 18,
                                      fit: BoxFit.contain,
                                      filterQuality: FilterQuality.medium,
                                      errorBuilder: (_, __, ___) => const Icon(
                                        Icons.terrain_rounded,
                                        size: 14,
                                        color: AppColors.forest,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      cat,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: isSelected
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        color: isSelected
                                            ? AppColors.forest
                                            : AppColors.ink,
                                      ),
                                    ),
                                    if (isSelected) ...[
                                      const SizedBox(width: 5),
                                      const Icon(
                                        Icons.check_circle_rounded,
                                        size: 14,
                                        color: AppColors.brush,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 16),

                      // 9. Fasilitas yang Tersedia di Lokasi (8 Ikon 3D Clay + Pil Lembut Tanpa Tumpang Tindih)
                      _buildFieldHeader(
                        'Fasilitas yang Tersedia di Lokasi',
                        Icons.check_circle_outline_rounded,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _facilityOptions.map((fac) {
                          final String facName = fac['name'] as String;
                          final IconData facIcon = fac['icon'] as IconData;
                          final bool isChecked = _selectedFacilities.contains(facName);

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
                              borderRadius: BorderRadius.circular(999),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: isChecked
                                      ? AppColors.sage.withValues(alpha: 0.9)
                                      : AppColors.cream,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: isChecked
                                        ? AppColors.brush.withValues(alpha: 0.55)
                                        : AppColors.warmBorder,
                                    width: isChecked ? 1.2 : 1.0,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    WisgoFacilityIcon(
                                      facilityName: facName,
                                      size: 19,
                                      fallbackIcon: facIcon,
                                    ),
                                    const SizedBox(width: 7),
                                    Text(
                                      facName,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: isChecked
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        color: isChecked
                                            ? AppColors.forest
                                            : AppColors.ink,
                                      ),
                                    ),
                                    if (isChecked) ...[
                                      const SizedBox(width: 5),
                                      const Icon(
                                        Icons.check_circle_rounded,
                                        size: 14,
                                        color: AppColors.brush,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 16),

                      _buildFieldHeader(
                        'Informasi Tarif / Retribusi Tiket',
                        Icons.receipt_long_rounded,
                      ),
                      const SizedBox(height: 3),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        margin: const EdgeInsets.only(bottom: 6),
                        decoration: BoxDecoration(
                          color: AppColors.sage,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'Data tarif digunakan sebagai panduan transparansi harga bagi pengunjung.',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.forest,
                          ),
                        ),
                      ),
                      TextField(
                        controller: _feeInfoController,
                        maxLines: 2,
                        minLines: 1,
                        decoration: _inputDecoration(
                          'Contoh: Karcis Rp 5.000 / orang, Parkir Motor Rp 2.000',
                        ),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Atribusi Resmi Provider
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.warmBorder),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.shield_outlined, size: 16, color: AppColors.forest),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Atribusi Pengelolaan Resmi',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                      Text(
                        'Provided by WISGO',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppColors.forest,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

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
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                const Center(
                  child: Text(
                    'Destinasi baru akan resmi dipublikasikan dengan label Provided by WISGO setelah divalidasi.',
                    style: TextStyle(fontSize: 11, color: AppColors.muted),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        ],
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

  Widget _buildFieldHeader(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 14, color: AppColors.forest),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: AppColors.forest,
              letterSpacing: 0.2,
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
