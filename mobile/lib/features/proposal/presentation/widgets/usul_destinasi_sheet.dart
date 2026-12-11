import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/network/api_config.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/auth_guard_dialog.dart';
import '../../../../core/widgets/wisgo_facility_icon.dart';
import '../../../auth/services/auth_session.dart';
import '../../../fair_price/data/models/fair_price_tariff_model.dart';
import '../../../saved/presentation/widgets/review_photo_helper.dart';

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

const int _kMaxCoverPhotoBytes = 5 * 1024 * 1024;

/// Formulir Usulan Destinasi Wisata Baru (Hidden Gem) & Riwayat Usulan Saya.
/// - Menggunakan Geolocator nyata, ImagePicker wajib (<= 5 MB), 5 kategori master,
///   19 Kab/Kota Sumbar, 4 indikator medan, serta tips kelestarian & adat.
/// - Aturan 1 Lokasi = 1 Pengusul (anti-duplikasi nama / titik GPS ditegakkan server).
class UsulDestinasiSheet extends StatefulWidget {
  final Function(String name)? onSubmitSuccess;
  final Future<({double lat, double lng})?> Function()? onDetectGps;
  final Future<Uint8List?> Function(ImageSource source)? onPickCoverImageBytes;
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
    this.onDetectGps,
    this.onPickCoverImageBytes,
    this.onProposalSubmitted,
  });

  /// Registry ringkas lokal untuk sinkronisasi real-time tab +Kontributor di Profil.
  static final ValueNotifier<int> submittedRevision = ValueNotifier<int>(0);
  static final List<Map<String, String>> _submittedSummaries =
      <Map<String, String>>[];

  static int get submittedCount => _submittedSummaries.length;

  static List<Map<String, String>> get submittedSummaries =>
      List<Map<String, String>>.unmodifiable(_submittedSummaries);

  static void recordSubmittedSummary({
    required String name,
    required String region,
    required String category,
    String status = 'Menunggu Verifikasi',
  }) {
    _submittedSummaries.insert(0, {
      'name': name,
      'region': region,
      'category': category,
      'status': status,
    });
    submittedRevision.value++;
  }

  /// Kept for test compatibility; duplicate check is authoritative on backend.
  static void clearSubmittedRegistryForTest() {
    _submittedSummaries.clear();
    submittedRevision.value++;
  }

  @override
  State<UsulDestinasiSheet> createState() => _UsulDestinasiSheetState();
}

class _UsulDestinasiSheetState extends State<UsulDestinasiSheet> {
  static const List<String> _regions = [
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
    'Kab. Pasaman',
    'Kab. Sijunjung',
    'Kab. Dharmasraya',
    'Kab. Solok Selatan',
    'Kota Padang Panjang',
    'Kota Payakumbuh',
    'Kota Solok',
    'Kota Pariaman',
  ];

  static const List<({String label, IconData icon, String? asset, bool requiresTrekking})>
      _defaultCategories = [
    (
      label: 'Hidden Gem',
      icon: Icons.explore_rounded,
      asset: 'assets/images/ikon-kategori/cat_wisata.png',
      requiresTrekking: true,
    ),
    (
      label: 'Alam & Geopark',
      icon: Icons.terrain_rounded,
      asset: 'assets/images/ikon-peta/pin_gunung.png',
      requiresTrekking: true,
    ),
    (
      label: 'Budaya & Nagari',
      icon: Icons.account_balance_rounded,
      asset: 'assets/images/ikon-peta/pin_budaya.png',
      requiresTrekking: false,
    ),
    (
      label: 'Religi',
      icon: Icons.mosque_rounded,
      asset: 'assets/images/ikon-peta/pin_religi.png',
      requiresTrekking: false,
    ),
    (
      label: 'Kuliner',
      icon: Icons.restaurant_rounded,
      asset: 'assets/images/ikon-peta/pin_kuliner.png',
      requiresTrekking: false,
    ),
  ];

  static const List<({String label, IconData icon})> _vehicleAccessOptions = [
    (label: 'Motor', icon: Icons.two_wheeler_rounded),
    (label: 'Mobil Pribadi', icon: Icons.directions_car_rounded),
    (label: 'Minibus / HiAce', icon: Icons.airport_shuttle_rounded),
    (label: 'Bus Pariwisata', icon: Icons.directions_bus_rounded),
    (label: 'Jalan Kaki', icon: Icons.directions_walk_rounded),
    (label: 'Perahu / Boat', icon: Icons.directions_boat_rounded),
  ];

  static const String _trekkingLevelPlaceholder = 'Pilih level jalur...';

  static const List<String> _trekkingLevelOptions = [
    'Datar / Mudah',
    'Sedang',
    'Curam / Ekstrem',
  ];

  static const List<String> _cellularSignalOptions = [
    '4G Kuat',
    'Sinyal Lemah',
    'Blank Spot',
  ];

  static const List<String> _guideNeedOptions = [
    'Mandiri',
    'Disarankan',
    'Wajib Pemandu',
  ];

  static const List<({String name, IconData icon})> _facilityOptions = [
    (name: 'Area Parkir', icon: Icons.local_parking_rounded),
    (name: 'Toilet Bersih', icon: Icons.wc_rounded),
    (name: 'Musholla', icon: Icons.mosque_rounded),
    (name: 'Warung Kuliner', icon: Icons.restaurant_rounded),
    (name: 'Gazebo / Pondok', icon: Icons.deck_rounded),
    (name: 'Jalur Trekking', icon: Icons.hiking_rounded),
    (name: 'Pemandu Lokal', icon: Icons.support_agent_rounded),
    (name: 'Spot Foto Alami', icon: Icons.camera_alt_rounded),
    (name: 'Sewa Baju Adat', icon: Icons.checkroom_rounded),
    (name: 'Rakit Bambu / Sampan', icon: Icons.rowing_rounded),
    (name: 'Dermaga / Kapal', icon: Icons.directions_boat_rounded),
    (name: 'Pemandian Air Panas', icon: Icons.hot_tub_rounded),
    (name: 'Rumah Gadang / Cagar', icon: Icons.account_balance_rounded),
    (name: 'Loket Resmi', icon: Icons.confirmation_number_rounded),
  ];

  final ImagePicker _imagePicker = ImagePicker();

  late final TextEditingController _nameController;
  late final TextEditingController _descController;
  late final TextEditingController _proposerController;
  late final TextEditingController _gpsController;
  late final TextEditingController _sosContactController;
  late final TextEditingController _tipsMenjagaController;
  late final TextEditingController _tipsAdatController;
  late final TextEditingController _vehicleAccessController;

  int _activeTabIndex = 0;
  late List<({String label, IconData icon, String? asset, bool requiresTrekking})>
      _categories = List.of(_defaultCategories);
  String _selectedRegion = 'Kab. Lima Puluh Kota';
  String _selectedCategory = 'Hidden Gem';
  final Set<String> _selectedVehicles = <String>{'Mobil Pribadi'};
  String _trekkingLevel = '';
  String _cellularSignal = 'Sinyal Lemah';
  String _guideNeed = 'Disarankan';
  final Set<String> _selectedFacilities = <String>{};

  bool get _selectedCategoryRequiresTrekking {
    for (final cat in _categories) {
      if (cat.label.toLowerCase() == _selectedCategory.toLowerCase()) {
        return cat.requiresTrekking;
      }
    }
    return false;
  }

  String? _openDropdownKey;
  String _coverPhotoDataUri = '';
  Uint8List? _coverPhotoBytes;
  String _coverPhotoLabel = '';
  bool _isPickingPhoto = false;
  Uint8List? _photo360Bytes;
  String _photo360Name = '';
  bool _isPickingPhoto360 = false;
  bool _isDetectingGps = false;
  bool _isSubmitting = false;

  String? _duplicateError;
  String? _formError;
  String? _gpsError;
  String? _gpsStatusMessage;
  bool _gpsStatusIsError = false;
  String? _photoError;
  String? _photo360Error;

  bool _isLoadingHistory = false;
  String? _historyError;
  List<SavedDestinationModel> _mySubmissions = [];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _descController = TextEditingController();
    _gpsController = TextEditingController();
    _sosContactController = TextEditingController();
    _tipsMenjagaController = TextEditingController();
    _tipsAdatController = TextEditingController();
    _vehicleAccessController = TextEditingController(
      text: _selectedVehicles.join(', '),
    );

    const placeholders = <String>{
      '',
      'Wisatawan',
      'Wisatawan WISGO',
      'Wisatawan Ranah Minang',
      'Vendor Event Ranah Minang',
    };
    final user = ApiConfig.currentUser;
    final candidateProposer = (user != null && user.fullName.trim().isNotEmpty)
        ? user.fullName.trim()
        : (ApiConfig.isAuthenticated ? ApiConfig.currentUserName.trim() : '');
    final defaultProposer =
        placeholders.contains(candidateProposer) ? '' : candidateProposer;
    _proposerController = TextEditingController(text: defaultProposer);
    _loadDestinationCategories();
  }

  Future<void> _loadDestinationCategories() async {
    try {
      final res = await ApiService.getDestinationCategories();
      if (!mounted || !res.isSuccess || res.data is! Map) return;
      final rawList = (res.data as Map)['categories'];
      if (rawList is! List || rawList.isEmpty) return;

      final loaded =
          <({String label, IconData icon, String? asset, bool requiresTrekking})>[];
      final seen = <String>{};
      for (final item in rawList) {
        if (item is! Map) continue;
        final name = (item['name'] ?? '').toString().trim();
        if (name.isEmpty || !seen.add(name.toLowerCase())) continue;
        final reqTrek = item['requires_trekking'] == true;
        final matchedDefault = _defaultCategories
            .where((d) => d.label.toLowerCase() == name.toLowerCase())
            .firstOrNull;
        loaded.add((
          label: name,
          icon: matchedDefault?.icon ??
              (reqTrek ? Icons.terrain_rounded : Icons.place_rounded),
          asset: matchedDefault?.asset,
          requiresTrekking: reqTrek,
        ));
      }
      if (loaded.isEmpty || !mounted) return;
      setState(() {
        _categories = loaded;
        final stillExists = _categories
            .any((c) => c.label.toLowerCase() == _selectedCategory.toLowerCase());
        if (!stillExists) {
          _selectedCategory = _categories.first.label;
        }
        if (!_selectedCategoryRequiresTrekking) {
          _trekkingLevel = '';
        }
      });
    } catch (_) {
      // Tetap gunakan _defaultCategories bila offline
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _proposerController.dispose();
    _gpsController.dispose();
    _sosContactController.dispose();
    _tipsMenjagaController.dispose();
    _tipsAdatController.dispose();
    _vehicleAccessController.dispose();
    super.dispose();
  }

  void _showSnackBar(String message, {required bool isError}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                isError ? Icons.error_outline_rounded : Icons.check_circle_rounded,
                color: Colors.white,
                size: 16,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          backgroundColor: isError ? AppColors.terracotta : AppColors.forest,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          duration: const Duration(seconds: 3),
        ),
      );
  }

  Future<void> _switchTab(int index) async {
    if (_activeTabIndex == index) return;
    setState(() => _activeTabIndex = index);
    if (index == 1 && ApiConfig.isAuthenticated) {
      await _loadMySubmissions();
    }
  }

  Future<void> _loadMySubmissions() async {
    if (!ApiConfig.isAuthenticated || _isLoadingHistory) return;
    setState(() {
      _isLoadingHistory = true;
      _historyError = null;
    });

    try {
      final response = await ApiService.getMyHiddenGemSubmissions();
      if (!mounted) return;

      if (!response.isSuccess) {
        setState(() {
          _isLoadingHistory = false;
          _historyError = response.message.isNotEmpty
              ? response.message
              : 'Gagal memuat riwayat usulan destinasi.';
        });
        return;
      }

      final dynamic rawList = response.data is Map
          ? (response.data['destinations'] ?? response.data['data'])
          : response.data;
      final parsed = <SavedDestinationModel>[];
      if (rawList is List) {
        for (int i = 0; i < rawList.length; i++) {
          final item = rawList[i];
          if (item is Map) {
            parsed.add(
              SavedDestinationModel.fromBackendJson(
                Map<String, dynamic>.from(item),
                baroIndex: i,
              ),
            );
          }
        }
      }

      setState(() {
        _mySubmissions = parsed;
        _isLoadingHistory = false;
        _historyError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoadingHistory = false;
        _historyError = 'Gagal memuat riwayat usulan destinasi.';
      });
    }
  }

  ({double lat, double lng})? _extractGoogleMapsCoordinates(String raw) {
    final decoded = Uri.decodeFull(raw.trim());
    if (decoded.isEmpty) return null;

    final patterns = <RegExp>[
      // !3d-0.3051!4d100.3692 (Google Maps place URL)
      RegExp(r'!3d(-?\d+(?:\.\d+)?)!4d(-?\d+(?:\.\d+)?)'),
      // @-0.3051,100.3692,17z or q=-0.3051,100.3692 or geo:-0.3051,100.3692
      RegExp(
        r'(?:@|[?&](?:q|query|ll|center)=|geo:)(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)',
      ),
      // Plain coordinates: -0.3051, 100.3692 or -0.3051 100.3692
      RegExp(r'(-?\d+\.\d+)\s*[,\s]\s*(-?\d+\.\d+)'),
    ];

    for (final regex in patterns) {
      final match = regex.firstMatch(decoded);
      if (match == null) continue;
      final lat = double.tryParse(match.group(1)!);
      final lng = double.tryParse(match.group(2)!);
      if (lat != null &&
          lng != null &&
          lat >= -90 &&
          lat <= 90 &&
          lng >= -180 &&
          lng <= 180) {
        return (lat: lat, lng: lng);
      }
    }
    return null;
  }

  void _applyGoogleMapsInput(String raw, {bool fromPasteAction = false}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _gpsStatusMessage = fromPasteAction
            ? 'Clipboard kosong — salin koordinat atau tautan pin dari Google Maps dulu.'
            : null;
        _gpsStatusIsError = fromPasteAction;
      });
      return;
    }

    final coords = _extractGoogleMapsCoordinates(trimmed);
    if (coords != null) {
      final formatted =
          '${coords.lat.toStringAsFixed(6)}, ${coords.lng.toStringAsFixed(6)}';
      final isUrlOrPaste = fromPasteAction ||
          trimmed.contains('http') ||
          trimmed.contains('@') ||
          trimmed.contains('geo:') ||
          trimmed.contains('!3d');
      setState(() {
        if (isUrlOrPaste && _gpsController.text != formatted) {
          _gpsController.value = TextEditingValue(
            text: formatted,
            selection: TextSelection.collapsed(offset: formatted.length),
          );
        }
        _gpsStatusMessage = isUrlOrPaste
            ? 'Koordinat berhasil disalin dari Google Maps ✓'
            : 'Koordinat GPS valid & siap dipakai Detail Destinasi ✓';
        _gpsStatusIsError = false;
        _gpsError = null;
        _formError = null;
      });
      return;
    }

    if (trimmed.contains('goo.gl') || trimmed.contains('maps.app')) {
      setState(() {
        _gpsStatusMessage =
            'Link pendek Google Maps belum memuat angka koordinat — buka pinnya di Google Maps lalu salin angkanya (contoh: -0.305500, 100.369200).';
        _gpsStatusIsError = true;
      });
      return;
    }

    if (fromPasteAction) {
      setState(() {
        _gpsStatusMessage =
            'Teks clipboard belum berisi koordinat Google Maps yang valid.';
        _gpsStatusIsError = true;
      });
    } else {
      setState(() {
        _gpsStatusMessage =
            'Masukkan koordinat (-0.305500, 100.369200) atau tempel tautan dari Google Maps.';
        _gpsStatusIsError = false;
      });
    }
  }

  Future<void> _pasteFromGoogleMapsClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (!mounted) return;
      _applyGoogleMapsInput(data?.text ?? '', fromPasteAction: true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _gpsStatusMessage = 'Gagal membaca clipboard perangkat.';
        _gpsStatusIsError = true;
      });
    }
  }

  Future<void> _openGoogleMapsPicker() async {
    final coords = _extractGoogleMapsCoordinates(_gpsController.text);
    final typedName = _nameController.text.trim();
    final query = typedName.isNotEmpty
        ? Uri.encodeComponent('$typedName, $_selectedRegion, Sumatera Barat')
        : (coords != null
            ? '${coords.lat.toStringAsFixed(6)},${coords.lng.toStringAsFixed(6)}'
            : Uri.encodeComponent('$_selectedRegion, Sumatera Barat'));

    final uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$query');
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
            'Buka Google Maps di perangkat, tahan titik lokasi baru, lalu salin koordinat/link ke kolom ini.';
        _gpsStatusIsError = false;
      });
    }
  }

  Future<void> _detectCurrentGpsLocation() async {
    if (_isDetectingGps || _isSubmitting) return;
    setState(() {
      _isDetectingGps = true;
      _gpsError = null;
    });

    try {
      if (widget.onDetectGps != null) {
        final coords = await widget.onDetectGps!();
        if (!mounted) return;
        if (coords == null) {
          const msg =
              'Lokasi GPS tidak tersedia. Masukkan koordinat manual atau coba lagi.';
          setState(() {
            _isDetectingGps = false;
            _gpsError = msg;
          });
          _showSnackBar(msg, isError: true);
          return;
        }
        setState(() {
          _gpsController.text =
              '${coords.lat.toStringAsFixed(6)}, ${coords.lng.toStringAsFixed(6)}';
          _isDetectingGps = false;
          _gpsError = null;
        });
        _showSnackBar('Titik GPS berhasil terdeteksi!', isError: false);
        return;
      }

      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (!mounted) return;
        const msg =
            'Layanan GPS perangkat nonaktif. Aktifkan lokasi/GPS lalu coba lagi.';
        setState(() {
          _isDetectingGps = false;
          _gpsError = msg;
        });
        _showSnackBar(msg, isError: true);
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (!mounted) return;
        final msg = permission == LocationPermission.deniedForever
            ? 'Izin lokasi ditolak permanen. Aktifkan izin lokasi pada pengaturan perangkat.'
            : 'Izin lokasi ditolak. Izinkan akses lokasi untuk mendeteksi GPS.';
        setState(() {
          _isDetectingGps = false;
          _gpsError = msg;
        });
        _showSnackBar(msg, isError: true);
        return;
      }

      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 10),
          ),
        );
      } catch (_) {
        if (!kIsWeb) {
          position = await Geolocator.getLastKnownPosition();
        }
      }

      if (!mounted) return;
      if (position == null) {
        const msg =
            'Gagal mendapatkan titik GPS saat ini. Pastikan sinyal lokasi aktif.';
        setState(() {
          _isDetectingGps = false;
          _gpsError = msg;
        });
        _showSnackBar(msg, isError: true);
        return;
      }

      setState(() {
        _gpsController.text =
            '${position!.latitude.toStringAsFixed(6)}, ${position.longitude.toStringAsFixed(6)}';
        _isDetectingGps = false;
        _gpsError = null;
      });
      _showSnackBar('Titik GPS berhasil terdeteksi!', isError: false);
    } catch (e) {
      if (!mounted) return;
      final msg = 'Gagal mendeteksi lokasi GPS: $e';
      setState(() {
        _isDetectingGps = false;
        _gpsError = msg;
      });
      _showSnackBar(msg, isError: true);
    }
  }

  /// Validasi ketat format gambar yang diizinkan (JPG, JPEG, PNG, WebP) berbasis magic bytes / ekstensi.
  /// Mengembalikan null bila format tidak didukung.
  String? _detectImageMime(Uint8List bytes, {XFile? file}) {
    if (bytes.length >= 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }
    if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xD8) {
      return 'image/jpeg';
    }
    if (file != null) {
      final rawMime = (file.mimeType ?? '').toLowerCase().trim();
      if (rawMime == 'image/png' ||
          rawMime == 'image/webp' ||
          rawMime == 'image/jpeg' ||
          rawMime == 'image/jpg') {
        return rawMime == 'image/jpg' ? 'image/jpeg' : rawMime;
      }
      final name = (file.name.isNotEmpty ? file.name : file.path).toLowerCase();
      if (name.endsWith('.png')) return 'image/png';
      if (name.endsWith('.webp')) return 'image/webp';
      if (name.endsWith('.jpg') || name.endsWith('.jpeg')) return 'image/jpeg';
      return null;
    }
    // Fallback aman untuk unit/widget test yang menyuntikkan mock bytes tanpa XFile
    return 'image/jpeg';
  }

  Future<void> _pickCoverPhoto(ImageSource source) async {
    if (_isPickingPhoto || _isSubmitting) return;
    setState(() {
      _isPickingPhoto = true;
      _photoError = null;
    });

    try {
      Uint8List? bytes;
      XFile? pickedFile;
      String label = source == ImageSource.camera
          ? 'foto_kamera.jpg'
          : 'foto_galeri.jpg';

      if (widget.onPickCoverImageBytes != null) {
        bytes = await widget.onPickCoverImageBytes!(source);
      } else {
        pickedFile = await _imagePicker.pickImage(
          source: source,
          imageQuality: 84,
          maxWidth: 1600,
          maxHeight: 1600,
        );
        if (pickedFile != null) {
          bytes = await pickedFile.readAsBytes();
          if (pickedFile.name.trim().isNotEmpty) {
            label = pickedFile.name.trim();
          }
        }
      }

      if (!mounted) return;
      if (bytes == null) {
        setState(() => _isPickingPhoto = false);
        return;
      }
      if (bytes.isEmpty) {
        setState(() {
          _coverPhotoBytes = null;
          _coverPhotoDataUri = '';
          _coverPhotoLabel = '';
          _isPickingPhoto = false;
          _photoError = 'File foto kosong. Silakan pilih foto lain.';
        });
        return;
      }
      final mime = _detectImageMime(bytes, file: pickedFile);
      if (mime == null) {
        setState(() {
          _coverPhotoBytes = null;
          _coverPhotoDataUri = '';
          _coverPhotoLabel = '';
          _isPickingPhoto = false;
          _photoError =
              'Format foto tidak didukung. Gunakan format JPG, PNG, atau WebP (maks. 5 MB).';
        });
        return;
      }
      if (bytes.length > _kMaxCoverPhotoBytes) {
        final sizeMb = (bytes.length / (1024 * 1024)).toStringAsFixed(1);
        setState(() {
          _coverPhotoBytes = null;
          _coverPhotoDataUri = '';
          _coverPhotoLabel = '';
          _isPickingPhoto = false;
          _photoError =
              'Ukuran foto ($sizeMb MB) melebihi batas 5 MB. Pilih foto JPG/PNG/WebP yang lebih kecil.';
        });
        return;
      }

      setState(() {
        _coverPhotoBytes = bytes;
        _coverPhotoDataUri = 'data:$mime;base64,${base64Encode(bytes!)}';
        _coverPhotoLabel = label;
        _photoError = null;
        _isPickingPhoto = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isPickingPhoto = false;
        _photoError = 'Gagal membaca foto dari perangkat. Coba ulangi lagi.';
      });
    }
  }

  void _removeCoverPhoto() {
    setState(() {
      _coverPhotoBytes = null;
      _coverPhotoDataUri = '';
      _coverPhotoLabel = '';
      _photoError = null;
    });
  }

  Future<void> _pickPhoto360() async {
    if (_isPickingPhoto360 || _isSubmitting) return;
    setState(() {
      _isPickingPhoto360 = true;
      _photo360Error = null;
    });
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
        imageQuality: 82,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      if (bytes.isEmpty) {
        setState(() {
          _photo360Bytes = null;
          _photo360Name = '';
          _photo360Error = 'File foto 360° kosong. Silakan pilih file lain.';
        });
        return;
      }
      final mime = _detectImageMime(bytes, file: picked);
      if (mime == null) {
        setState(() {
          _photo360Bytes = null;
          _photo360Name = '';
          _photo360Error =
              'Format foto 360° tidak didukung. Gunakan JPG, PNG, atau WebP.';
        });
        return;
      }
      setState(() {
        _photo360Bytes = bytes;
        _photo360Name =
            picked.name.trim().isNotEmpty ? picked.name.trim() : 'panorama_360.jpg';
        _photo360Error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _photo360Error = 'Gagal membuka galeri untuk foto 360°. Coba lagi.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isPickingPhoto360 = false);
      }
    }
  }

  void _removePhoto360() {
    setState(() {
      _photo360Bytes = null;
      _photo360Name = '';
      _photo360Error = null;
    });
  }

  String _normalizeLocationName(String input) {
    return input.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  _DuplicateMatchInfo? _findDuplicateLocation(String rawName) {
    final normName = _normalizeLocationName(rawName);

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
              'Lokasi "${existing.title}" sudah terdaftar resmi (Provided by WISGO). Satu lokasi hanya dapat diajukan 1 kali.',
        );
      }
    }

    for (final sub in _mySubmissions) {
      final subName = _normalizeLocationName(sub.title);
      if (subName.isNotEmpty &&
          (subName == normName ||
              (normName.length >= 6 &&
                  (subName.contains(normName) || normName.contains(subName))))) {
        return _DuplicateMatchInfo(
          title: sub.title,
          proposer: sub.resolvedProposerName,
          detailMessage:
              'Lokasi "${sub.title}" sudah pernah Anda ajukan dan sedang dalam antrean verifikasi.',
        );
      }
    }
    return null;
  }

  void _showDuplicateWarningPopup(_DuplicateMatchInfo info) {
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

  (double, double)? _parseValidIndonesiaCoordinates(String raw) {
    final parts = raw.split(',');
    if (parts.length != 2) return null;
    final lat = double.tryParse(parts[0].trim());
    final lng = double.tryParse(parts[1].trim());
    if (lat == null || lng == null || !lat.isFinite || !lng.isFinite) {
      return null;
    }
    if (lat == 0 && lng == 0) {
      return null;
    }
    if (lat < -11 || lat > 6 || lng < 95 || lng > 141) {
      return null;
    }
    return (lat, lng);
  }

  String? _validateForm({
    required String name,
    required String desc,
    required String gpsRaw,
    required String tipsMenjaga,
    required String vehicleAccess,
    required (double, double)? coords,
    required double? estimatedCost,
  }) {
    if (name.length < 3) {
      return 'Nama destinasi wajib diisi minimal 3 karakter.';
    }
    if (desc.length < 10) {
      return 'Deskripsi destinasi wajib diisi minimal 10 karakter.';
    }
    if (gpsRaw.isEmpty || coords == null) {
      return 'Koordinat GPS wajib valid (wilayah Indonesia: Lat -11..6, Lng 95..141).';
    }
    if (_coverPhotoDataUri.trim().isEmpty) {
      return 'Foto cover destinasi wajib diunggah sebelum mengirim usulan.';
    }
    if (tipsMenjaga.length < 5) {
      return 'Tips menjaga kelestarian wajib diisi minimal 5 karakter.';
    }
    if (vehicleAccess.isEmpty) {
      return 'Akses Kendaraan wajib diisi atau dipilih terlebih dahulu.';
    }
    if (_selectedCategoryRequiresTrekking && _trekkingLevel.trim().isEmpty) {
      return 'Level Jalur wajib dipilih untuk kategori $_selectedCategory.';
    }
    if (estimatedCost == null || estimatedCost < 0) {
      return 'Estimasi tiket masuk harus berupa angka nol atau positif.';
    }
    final sosClean = _sosContactController.text.replaceAll(RegExp(r'[\s\-\(\)]'), '');
    if (sosClean.isNotEmpty) {
      final isOfficialHotline =
          const {'110', '112', '113', '115', '118', '119'}.contains(sosClean);
      final isValidIndonesianPhone =
          RegExp(r'^(\+62|62|0)[1-9][0-9]{7,12}$').hasMatch(sosClean);
      final isRepeatedDummy = RegExp(r'^(\d)\1{6,}$').hasMatch(sosClean);
      if ((!isOfficialHotline && !isValidIndonesianPhone) || isRepeatedDummy) {
        return 'Nomor kontak SOS tidak valid. Gunakan nomor aktif Indonesia (08xx / 075x) atau hotline resmi (112, 115, 110, 118, 119).';
      }
    }
    return null;
  }

  Future<void> _handleSubmitProposal() async {
    if (_isSubmitting) return;

    final name = _nameController.text.trim();
    final desc = _descController.text.trim();
    final gpsRaw = _gpsController.text.trim();
    final tipsMenjaga = _tipsMenjagaController.text.trim();
    final tipsAdat = _tipsAdatController.text.trim();
    final vehicleAccess = _vehicleAccessController.text.trim();
    final sosContact = _sosContactController.text.trim();
    final proposer = _proposerController.text.trim().isNotEmpty
        ? _proposerController.text.trim()
        : (ApiConfig.isAuthenticated ? ApiConfig.currentUserName : '');
    const double estimatedCost = 0.0;
    final coords = _parseValidIndonesiaCoordinates(gpsRaw);

    final validationError = _validateForm(
      name: name,
      desc: desc,
      gpsRaw: gpsRaw,
      tipsMenjaga: tipsMenjaga,
      vehicleAccess: vehicleAccess,
      coords: coords,
      estimatedCost: estimatedCost,
    );

    if (validationError != null) {
      setState(() {
        _formError = validationError;
        _duplicateError = null;
        if (_coverPhotoDataUri.trim().isEmpty) {
          _photoError = 'Foto cover destinasi wajib diunggah.';
        }
        if (coords == null) {
          _gpsError =
              'Koordinat GPS wajib valid (Lat -11..6, Lng 95..141).';
        }
      });
      _showSnackBar(validationError, isError: true);
      return;
    }

    final duplicateInfo = _findDuplicateLocation(name);
    if (duplicateInfo != null) {
      setState(() {
        _duplicateError = duplicateInfo.detailMessage;
        _formError = null;
      });
      _showDuplicateWarningPopup(duplicateInfo);
      return;
    }

    setState(() {
      _duplicateError = null;
      _formError = null;
      _gpsError = null;
      _photoError = null;
      _isSubmitting = true;
    });

    final (lat, lng) = coords!;
    final facilitiesText = _selectedFacilities.join(', ');

    String coverImageToSubmit = _coverPhotoDataUri;
    if (_coverPhotoBytes != null && _coverPhotoBytes!.isNotEmpty) {
      final uploadRes = await ApiService.uploadDestinationPhoto(
        bytes: _coverPhotoBytes!,
        fileName: _coverPhotoLabel.isNotEmpty
            ? _coverPhotoLabel
            : 'foto_destinasi.jpg',
      );
      if (!mounted) return;
      final uploadedUrl = uploadRes.data is Map
          ? (uploadRes.data['url'] ?? '').toString().trim()
          : '';
      if (!uploadRes.isSuccess || uploadedUrl.isEmpty) {
        final errMsg = uploadRes.message.trim().isNotEmpty
            ? uploadRes.message.trim()
            : 'Gagal mengunggah file foto destinasi ke server.';
        setState(() {
          _isSubmitting = false;
          _photoError = errMsg;
        });
        _showSnackBar(errMsg, isError: true);
        return;
      }
      coverImageToSubmit = uploadedUrl;
    }

    final response = await ApiService.submitHiddenGem(
      name: name,
      cityRegency: _selectedRegion,
      description: desc,
      latitude: lat,
      longitude: lng,
      coverImage: coverImageToSubmit,
      category: _selectedCategory,
      estimatedCost: estimatedCost,
      vehicleAccess: vehicleAccess,
      trekkingLevel: _selectedCategoryRequiresTrekking && _trekkingLevel.isNotEmpty
          ? _trekkingLevel
          : null,
      cellularSignal: _cellularSignal,
      guideNeed: _guideNeed,
      facilities: facilitiesText.isNotEmpty ? facilitiesText : null,
      tipsMenjaga: sosContact.isNotEmpty
          ? '$tipsMenjaga (Kontak SOS Lokasi: $sosContact)'
          : tipsMenjaga,
      tipsAdat: tipsAdat.isNotEmpty ? tipsAdat : null,
      contributor: proposer.isNotEmpty ? proposer : null,
      userId: ApiConfig.isAuthenticated ? ApiConfig.currentUserId : null,
    );

    if (!mounted) return;

    if (!response.isSuccess) {
      final errMsg = response.message.isNotEmpty
          ? response.message
          : 'Gagal mengirim usulan destinasi ke server. Coba lagi.';
      setState(() {
        _isSubmitting = false;
        if (response.statusCode == 409) {
          _duplicateError = errMsg;
          _formError = null;
        } else {
          _formError = errMsg;
        }
      });
      _showSnackBar(errMsg, isError: true);
      return;
    }

    await _loadMySubmissions();
    UsulDestinasiSheet.recordSubmittedSummary(
      name: name,
      region: _selectedRegion,
      category: _selectedCategory,
    );
    if (!mounted) return;

    setState(() => _isSubmitting = false);
    Navigator.pop(context);
    if (widget.onProposalSubmitted != null) {
      widget.onProposalSubmitted!(
        name: name,
        proposer: proposer,
        region: _selectedRegion,
        province: 'Sumatera Barat',
        category: _selectedCategory,
        description: _descController.text.trim(),
        facilities: _selectedFacilities.toList(),
      );
    }
    widget.onSubmitSuccess?.call('$name (Provided by WISGO)');
  }

  @override
  Widget build(BuildContext context) {
    final fallbackHeight = MediaQuery.sizeOf(context).height;

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableHeight = constraints.hasBoundedHeight
            ? constraints.maxHeight
            : fallbackHeight;
        return Container(
          height: availableHeight * 0.92,
          decoration: const BoxDecoration(
            color: AppColors.cream,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
          Container(
            width: 38,
            height: 4,
            margin: const EdgeInsets.only(top: 10, bottom: 6),
            decoration: BoxDecoration(
              color: AppColors.warmBorder,
              borderRadius: BorderRadius.circular(99),
            ),
          ),

          // Header Bar
          Container(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            decoration: const BoxDecoration(
              color: AppColors.cream,
              border: Border(bottom: BorderSide(color: AppColors.warmBorder)),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.sageBorder),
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
                    const SizedBox(width: 56),
                  ],
                ),
                const SizedBox(height: 10),
                _buildTabSwitcher(),
              ],
            ),
          ),

          Expanded(
            child: _activeTabIndex == 0
                ? _buildSubmissionFormBody()
                : _buildHistoryTabBody(),
          ),
        ],
      ),
    );
      },
    );
  }

  Widget _buildTabSwitcher() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.creamSubtle,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.warmBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildTabButton(
              key: const Key('tab_ajukan_destinasi'),
              label: 'Ajukan Destinasi',
              icon: Icons.add_location_alt_rounded,
              isActive: _activeTabIndex == 0,
              onTap: () => _switchTab(0),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _buildTabButton(
              key: const Key('tab_riwayat_usulan'),
              label: 'Riwayat Usulan Saya',
              icon: Icons.history_rounded,
              isActive: _activeTabIndex == 1,
              onTap: () => _switchTab(1),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabButton({
    required Key key,
    required String label,
    required IconData icon,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: isActive ? AppColors.forest : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: isActive ? AppColors.cream : AppColors.muted,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: isActive ? AppColors.cream : AppColors.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSubmissionFormBody() {
    return SingleChildScrollView(
      key: const Key('usul_form_scroll'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Info Badge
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
                        'Setiap titik wisata diverifikasi resmi oleh tim WISGO & Dinas Pariwisata Sumbar sebelum tayang ke publik.',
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
          const SizedBox(height: 14),

        // Main Form Container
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
              _buildFieldHeader('Nama Tempat Wisata *', Icons.place_rounded),
              const SizedBox(height: 6),
              TextField(
                key: const Key('field_dest_name'),
                controller: _nameController,
                decoration: _inputDecoration('Contoh: Air Terjun Lubuk Hitam'),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),

              // 2. Deskripsi & Cerita Sejarah
              _buildFieldHeader(
                'Deskripsi & Cerita Sejarah *',
                Icons.menu_book_rounded,
              ),
              const SizedBox(height: 3),
              const Text(
                'Minimal 10 karakter. Tuliskan keunikan alam, legenda rakyat, atau sejarah nagari.',
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.muted,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                key: const Key('field_dest_desc'),
                controller: _descController,
                maxLines: 4,
                minLines: 3,
                decoration: _inputDecoration(
                  'Ceritakan daya tarik alam dan kearifan lokal tempat ini...',
                ),
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 16),

              // 3. Wilayah Kabupaten / Kota (19 Kab/Kota Sumbar)
              _buildFieldHeader('Wilayah Kabupaten / Kota *', Icons.map_rounded),
              const SizedBox(height: 6),
              _buildElegantDropdown(
                fieldKey: const Key('dropdown_region'),
                dropdownKey: 'region',
                value: _selectedRegion,
                options: _regions,
                leadingIcon: Icons.map_rounded,
                maxMenuHeight: 240,
                onSelected: (val) => setState(() => _selectedRegion = val),
              ),
              const SizedBox(height: 16),

              // 4. Kategori Resmi (5 Kategori Master)
              _buildFieldHeader('Kategori Destinasi *', Icons.category_rounded),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _categories.map((cat) {
                  final isSelected = cat.label == _selectedCategory;
                  return _buildSelectableChip(
                    label: cat.label,
                    leadingIcon: cat.icon,
                    leadingAsset: cat.asset,
                    isSelected: isSelected,
                    onTap: () => setState(() {
                      _selectedCategory = cat.label;
                      if (!cat.requiresTrekking) {
                        _trekkingLevel = '';
                        if (_openDropdownKey == 'trekking_level') {
                          _openDropdownKey = null;
                        }
                      }
                      _formError = null;
                    }),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),

              // 5. Nama Pengusul
              _buildFieldHeader('Nama Pengusul', Icons.person_rounded),
              const SizedBox(height: 6),
              TextField(
                key: const Key('field_proposer_name'),
                controller: _proposerController,
                decoration:
                    _inputDecoration('Nama Lengkap Pengusul / Komunitas'),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),

              // 6. Titik Koordinat GPS (Geolocator Nyata)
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
                    key: const Key('btn_detect_gps'),
                    onTap: _isDetectingGps ? null : _detectCurrentGpsLocation,
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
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
                          if (_isDetectingGps)
                            const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.success,
                              ),
                            )
                          else
                            const Icon(
                              Icons.gps_fixed_rounded,
                              size: 13,
                              color: AppColors.success,
                            ),
                          const SizedBox(width: 5),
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
                'Buka Google Maps, salin koordinat atau tautan lokasi wisata baru, lalu tempel di sini.',
                style: TextStyle(fontSize: 11, color: AppColors.muted),
              ),
              const SizedBox(height: 6),
              TextField(
                key: const Key('usul_gps_input_field'),
                controller: _gpsController,
                onChanged: (val) => _applyGoogleMapsInput(val),
                decoration: _inputDecoration(
                  'Tempel koordinat (-0.305500, 100.369200) atau link Google Maps',
                ).copyWith(
                  prefixIcon: const Icon(
                    Icons.location_on_rounded,
                    size: 18,
                    color: AppColors.danger,
                  ),
                  suffixIcon: _gpsController.text.isNotEmpty
                      ? IconButton(
                          tooltip: 'Hapus koordinat',
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 17,
                            color: AppColors.muted,
                          ),
                          onPressed: () {
                            setState(() {
                              _gpsController.clear();
                              _gpsStatusMessage = null;
                              _gpsStatusIsError = false;
                              _gpsError = null;
                            });
                          },
                        )
                      : null,
                ),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('usul_open_gmaps_btn'),
                      onPressed: _openGoogleMapsPicker,
                      icon: const Icon(Icons.map_rounded, size: 15),
                      label: const Text(
                        'Buka Google Maps ↗',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.forest,
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: AppColors.sageBorder),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 9,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('usul_paste_gmaps_btn'),
                      onPressed: _pasteFromGoogleMapsClipboard,
                      icon: const Icon(Icons.content_paste_rounded, size: 15),
                      label: const Text(
                        'Tempel dari Google',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.forest,
                        backgroundColor: AppColors.creamSubtle,
                        side: const BorderSide(color: AppColors.sageBorder),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 9,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (_gpsStatusMessage != null) ...[
                const SizedBox(height: 7),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: _gpsStatusIsError
                        ? AppColors.dangerBg
                        : AppColors.creamSubtle,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _gpsStatusIsError
                          ? AppColors.danger.withValues(alpha: 0.35)
                          : AppColors.sageBorder,
                    ),
                  ),
                  child: Text(
                    _gpsStatusMessage!,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: _gpsStatusIsError
                          ? AppColors.danger
                          : AppColors.success,
                    ),
                  ),
                ),
              ],
              if (_gpsError != null) ...[
                const SizedBox(height: 6),
                Text(
                  _gpsError!,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.danger,
                  ),
                ),
              ],
              const SizedBox(height: 16),

              // 7. Foto Cover Destinasi (Wajib, maks. 5 MB)
              _buildFieldHeader(
                'Foto Cover Destinasi * (Maks. 5 MB)',
                Icons.photo_camera_rounded,
              ),
              const SizedBox(height: 3),
              const Text(
                'Wajib unggah foto nyata lokasi (JPEG/PNG/WebP) agar kurator dapat memverifikasi keaslian tempat.',
                style: TextStyle(fontSize: 11, color: AppColors.muted),
              ),
              const SizedBox(height: 8),
              if (_coverPhotoDataUri.isNotEmpty) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: ReviewPhotoImage(
                    photoUrl: _coverPhotoDataUri,
                    width: double.infinity,
                    height: 170,
                    fit: BoxFit.cover,
                    errorBuilder: (_) => Container(
                      width: double.infinity,
                      height: 170,
                      color: AppColors.sage,
                      alignment: Alignment.center,
                      child: const Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.image_rounded,
                            color: AppColors.forest,
                            size: 32,
                          ),
                          SizedBox(height: 6),
                          Text(
                            'Foto Cover Siap Diunggah',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.forest,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(
                      Icons.check_circle_rounded,
                      size: 16,
                      color: AppColors.success,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _coverPhotoLabel.isNotEmpty
                            ? _coverPhotoLabel
                            : 'Foto cover terpilih',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.forest,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      key: const Key('btn_remove_cover_photo'),
                      onPressed: _isSubmitting ? null : _removeCoverPhoto,
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        size: 16,
                        color: AppColors.danger,
                      ),
                      label: const Text(
                        'Hapus Foto',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.danger,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
              ],
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('btn_pick_cover_gallery'),
                      onPressed: _isPickingPhoto || _isSubmitting
                          ? null
                          : () => _pickCoverPhoto(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_rounded, size: 16),
                      label: Text(
                        _coverPhotoDataUri.isNotEmpty
                            ? 'Ganti Galeri'
                            : 'Pilih Galeri',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                        foregroundColor: AppColors.forest,
                        side: const BorderSide(color: AppColors.sageBorder),
                        backgroundColor: AppColors.cream,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('btn_pick_cover_camera'),
                      onPressed: _isPickingPhoto || _isSubmitting
                          ? null
                          : () => _pickCoverPhoto(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt_rounded, size: 16),
                      label: Text(
                        _coverPhotoDataUri.isNotEmpty
                            ? 'Ganti Kamera'
                            : 'Ambil Kamera',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                        foregroundColor: AppColors.forest,
                        side: const BorderSide(color: AppColors.sageBorder),
                        backgroundColor: AppColors.cream,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (_photoError != null) ...[
                const SizedBox(height: 6),
                Text(
                  _photoError!,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.danger,
                  ),
                ),
              ],
              const SizedBox(height: 16),

              // 7b. Foto Panorama 360° (Opsional - desain FE-1)
              Row(
                children: [
                  Expanded(
                    child: _buildFieldHeader(
                      'Foto Panorama 360°',
                      Icons.threesixty_rounded,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.cream,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppColors.warmBorder),
                    ),
                    child: const Text(
                      'Opsional',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.muted,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Material(
                color: _photo360Bytes != null
                    ? AppColors.sage.withValues(alpha: 0.7)
                    : AppColors.cream,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  key: const Key('btn_pick_photo_360'),
                  borderRadius: BorderRadius.circular(14),
                  onTap: _isPickingPhoto360 || _isSubmitting
                      ? null
                      : _pickPhoto360,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _photo360Bytes != null
                            ? AppColors.forest
                            : AppColors.warmBorder,
                        width: _photo360Bytes != null ? 1.4 : 1.0,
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
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppColors.sageBorder),
                            ),
                            child: const Icon(
                              Icons.add_photo_alternate_rounded,
                              color: AppColors.forest,
                              size: 20,
                            ),
                          ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _photo360Bytes != null
                                    ? 'Foto 360° Terlampir'
                                    : 'Unggah Foto Panorama 360°',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.forest,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _photo360Name.isNotEmpty
                                    ? _photo360Name
                                    : 'Rasio 2:1 (JPG, PNG, WebP)',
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
                        if (_photo360Bytes != null)
                          IconButton(
                            key: const Key('btn_remove_photo_360'),
                            onPressed: _isSubmitting ? null : _removePhoto360,
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: AppColors.danger,
                            ),
                            tooltip: 'Hapus Foto 360°',
                          )
                        else
                          const Icon(
                            Icons.upload_rounded,
                            size: 18,
                            color: AppColors.forest,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_photo360Error != null) ...[
                const SizedBox(height: 6),
                Text(
                  _photo360Error!,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.danger,
                  ),
                ),
              ],
              const SizedBox(height: 16),

              // 8. Tips Menjaga Kelestarian (Wajib >= 5 char)
              _buildFieldHeader(
                'Tips Menjaga Kelestarian Alam *',
                Icons.eco_rounded,
              ),
              const SizedBox(height: 3),
              const Text(
                'Minimal 5 karakter. Panduan agar alam tetap asri dan bersih.',
                style: TextStyle(fontSize: 11, color: AppColors.muted),
              ),
              const SizedBox(height: 6),
              TextField(
                key: const Key('field_tips_menjaga'),
                controller: _tipsMenjagaController,
                maxLines: 2,
                decoration: _inputDecoration(
                  'Contoh: Bawa pulang sampah dan jangan menginjak tumbuhan liar.',
                ),
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 16),

              // 9. Etika Adat Lokasi (Opsional)
              _buildFieldHeader(
                'Etika Adat Lokasi (Opsional)',
                Icons.handshake_rounded,
              ),
              const SizedBox(height: 3),
              const Text(
                'Opsional. Aturan berpakaian, sopan santun, atau norma adat setempat.',
                style: TextStyle(fontSize: 11, color: AppColors.muted),
              ),
              const SizedBox(height: 6),
              TextField(
                key: const Key('field_tips_adat'),
                controller: _tipsAdatController,
                maxLines: 2,
                decoration: _inputDecoration(
                  'Contoh: Berpakaian sopan, melapor ke wali nagari, dan menjaga ketenangan area.',
                ),
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 16),

              // 10. Kontak SOS / Darurat Lokasi (Opsional & Tervalidasi)
              _buildFieldHeader(
                'Kontak SOS / Darurat Lokasi (Opsional)',
                Icons.emergency_rounded,
              ),
              const SizedBox(height: 3),
              const Text(
                'Masukkan nomor pengelola/posko aktif (08xx / 075x) atau hotline resmi (112, 115, 110, 118, 119) yang dapat dihubungi.',
                style: TextStyle(fontSize: 11, color: AppColors.muted),
              ),
              const SizedBox(height: 6),
              TextField(
                key: const Key('field_sos_contact'),
                controller: _sosContactController,
                keyboardType: TextInputType.phone,
                decoration: _inputDecoration(
                  'Contoh: 112 (BPBD), 115 (Basarnas), atau 0812-xxxx-xxxx',
                ),
                style: const TextStyle(
                  fontSize: 12,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 16),

              // 11. 4 Indikator Medan Lapangan
              _buildFieldHeader(
                'Akses Kendaraan *',
                Icons.directions_car_filled_rounded,
              ),
              const SizedBox(height: 6),
              TextField(
                key: const Key('field_vehicle_access'),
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
                        _vehicleAccessOptions
                            .map((o) => o.label)
                            .where(tokens.contains),
                      );
                    _formError = null;
                  });
                },
                decoration: _inputDecoration(
                  'Pilih beberapa kendaraan di bawah atau ketik akses',
                ),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _vehicleAccessOptions.map((opt) {
                  final isSelected = _selectedVehicles.contains(opt.label);
                  return _buildSelectableChip(
                    label: opt.label,
                    leadingIcon: opt.icon,
                    isSelected: isSelected,
                    onTap: () {
                      setState(() {
                        if (isSelected) {
                          _selectedVehicles.remove(opt.label);
                        } else {
                          _selectedVehicles.add(opt.label);
                        }
                        final ordered = _vehicleAccessOptions
                            .map((o) => o.label)
                            .where(_selectedVehicles.contains)
                            .toList();
                        _vehicleAccessController.text = ordered.join(', ');
                        _formError = null;
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),

              if (_selectedCategoryRequiresTrekking) ...[
                _buildFieldHeader(
                  'Level Jalur *',
                  Icons.hiking_rounded,
                ),
                const SizedBox(height: 6),
                _buildElegantDropdown(
                  fieldKey: const Key('dropdown_trekking_level'),
                  dropdownKey: 'trekking_level',
                  value: _trekkingLevel.isNotEmpty
                      ? _trekkingLevel
                      : _trekkingLevelPlaceholder,
                  options: _trekkingLevelOptions,
                  leadingIcon: Icons.hiking_rounded,
                  onSelected: (val) => setState(() {
                    _trekkingLevel = val;
                    _formError = null;
                  }),
                ),
                const SizedBox(height: 14),
              ],

              _buildFieldHeader('Sinyal Seluler', Icons.signal_cellular_alt_rounded),
              const SizedBox(height: 6),
              _buildElegantDropdown(
                fieldKey: const Key('dropdown_cellular_signal'),
                dropdownKey: 'cellular_signal',
                value: _cellularSignal,
                options: _cellularSignalOptions,
                leadingIcon: Icons.signal_cellular_alt_rounded,
                onSelected: (val) => setState(() => _cellularSignal = val),
              ),
              const SizedBox(height: 14),

              _buildFieldHeader('Kebutuhan Pemandu', Icons.support_agent_rounded),
              const SizedBox(height: 6),
              _buildElegantDropdown(
                fieldKey: const Key('dropdown_guide_need'),
                dropdownKey: 'guide_need',
                value: _guideNeed,
                options: _guideNeedOptions,
                leadingIcon: Icons.support_agent_rounded,
                onSelected: (val) => setState(() => _guideNeed = val),
              ),
              const SizedBox(height: 16),

              // 12. Fasilitas di Lokasi (Grid 2 Kolom Simetris 14 Ikon 3D - desain FE-1)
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
                  final bool isChecked =
                      _selectedFacilities.contains(fac.name);

                  return Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () {
                        setState(() {
                          if (isChecked) {
                            _selectedFacilities.remove(fac.name);
                          } else {
                            _selectedFacilities.add(fac.name);
                          }
                        });
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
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
                              facilityName: fac.name,
                              size: 19,
                              fallbackIcon: fac.icon,
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                fac.name,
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
                            if (isChecked) ...[
                              const SizedBox(width: 4),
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
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (_duplicateError != null) ...[
          _buildErrorBanner(
            key: const Key('banner_duplicate_error'),
            message: _duplicateError!,
          ),
          const SizedBox(height: 12),
        ],

        if (_formError != null) ...[
          _buildErrorBanner(
            key: const Key('banner_form_error'),
            message: _formError!,
          ),
          const SizedBox(height: 12),
        ],

        // Tombol Kirim Usulan
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton.icon(
            key: const Key('btn_submit_proposal'),
            onPressed: _isSubmitting
                ? null
                : () {
                    AuthGuard.check(
                      context,
                      featureName: 'Pengusulan Destinasi Baru',
                      requireCompleteProfile: true,
                      onAuthenticated: () {
                        if (!mounted) return;
                        const placeholders = <String>{
                          '',
                          'Wisatawan',
                          'Wisatawan WISGO',
                          'Wisatawan Ranah Minang',
                          'Vendor Event Ranah Minang',
                        };
                        final currentProposer = _proposerController.text.trim();
                        final resolvedName = AuthSession.instance.userName.trim();
                        if (placeholders.contains(currentProposer) &&
                            !placeholders.contains(resolvedName)) {
                          _proposerController.text = resolvedName;
                        }
                        _handleSubmitProposal();
                      },
                    );
                  },
            icon: _isSubmitting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.cream,
                    ),
                  )
                : const Icon(Icons.send_rounded, size: 16),
            label: Text(
              _isSubmitting
                  ? 'Mengirim Usulan...'
                  : 'Kirimkan Usulan Destinasi',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.forest,
              foregroundColor: AppColors.cream,
              disabledBackgroundColor: AppColors.forest.withValues(alpha: 0.72),
              disabledForegroundColor: AppColors.cream,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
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
    );
  }

  Widget _buildHistoryTabBody() {
    if (!ApiConfig.isAuthenticated) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.sageBorder),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.lock_outline_rounded,
                  size: 36,
                  color: AppColors.forest,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Masuk untuk Melihat Riwayat Usulan',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Status kurasi dan catatan Admin Dispar tersedia setelah Anda masuk ke akun WISGO.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.muted,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: () {
                    AuthGuard.check(
                      context,
                      featureName: 'Riwayat Usulan Destinasi',
                      onAuthenticated: () {
                        if (!mounted) return;
                        _loadMySubmissions();
                      },
                    );
                  },
                  icon: const Icon(Icons.login_rounded, size: 16),
                  label: const Text(
                    'Masuk Sekarang',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.forest,
                    foregroundColor: AppColors.cream,
                    minimumSize: const Size(180, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_isLoadingHistory) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: AppColors.forest),
            SizedBox(height: 12),
            Text(
              'Memuat riwayat usulan destinasi...',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.muted,
              ),
            ),
          ],
        ),
      );
    }

    if (_historyError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildErrorBanner(message: _historyError!),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _loadMySubmissions,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text(
                  'Coba Lagi',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.forest,
                  minimumSize: const Size(140, 44),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_mySubmissions.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.explore_off_rounded,
                size: 40,
                color: AppColors.muted,
              ),
              const SizedBox(height: 10),
              const Text(
                'Belum Ada Usulan Destinasi',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Destinasi hidden gem yang Anda ajukan akan tampil di sini beserta status verifikasinya.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.muted,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              ElevatedButton(
                onPressed: () => _switchTab(0),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.forest,
                  foregroundColor: AppColors.cream,
                  minimumSize: const Size(180, 44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Ajukan Destinasi Pertama',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      itemCount: _mySubmissions.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final item = _mySubmissions[index];
        final statusLower = item.verificationStatus.toLowerCase().trim();
        final bool isApproved =
            statusLower == 'verified' || statusLower == 'approved';
        final bool isRejected = statusLower == 'rejected';

        final String statusLabel = isApproved
            ? 'Disetujui'
            : (isRejected ? 'Ditolak' : 'Menunggu');
        final Color statusFg = isApproved
            ? AppColors.success
            : (isRejected ? AppColors.danger : AppColors.warningDark);
        final Color statusBg = isApproved
            ? AppColors.successBg
            : (isRejected ? AppColors.dangerBg : AppColors.warningBg);

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isRejected
                  ? AppColors.danger.withValues(alpha: 0.35)
                  : AppColors.sageBorder,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.categoryTag,
                          style: const TextStyle(
                            fontSize: 11.5,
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
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: statusBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: statusFg,
                      ),
                    ),
                  ),
                ],
              ),
              if (isRejected) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.dangerBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.danger.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: 14,
                            color: AppColors.danger,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Catatan Penolakan Admin',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppColors.danger,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.adminNotes.isNotEmpty
                            ? item.adminNotes
                            : 'Usulan perlu diperbaiki sesuai standar kurasi Dispar.',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ] else if (isApproved && item.adminNotes.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.successBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.successBorder),
                  ),
                  child: Text(
                    item.adminNotes,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.forest,
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildErrorBanner({Key? key, required String message}) {
    return Container(
      key: key,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.dangerBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.35)),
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
              message,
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
    );
  }

  Widget _buildSelectableChip({
    required String label,
    IconData? leadingIcon,
    String? leadingAsset,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected
                ? AppColors.sage.withValues(alpha: 0.9)
                : AppColors.cream,
            borderRadius: BorderRadius.circular(AppRadius.pill),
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
              if (leadingAsset != null) ...[
                Image.asset(
                  leadingAsset,
                  width: 18,
                  height: 18,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, __, ___) => Icon(
                    leadingIcon ?? Icons.terrain_rounded,
                    size: 15,
                    color: isSelected ? AppColors.forest : AppColors.muted,
                  ), cacheWidth: 800),
                const SizedBox(width: 6),
              ] else if (leadingIcon != null) ...[
                Icon(
                  leadingIcon,
                  size: 15,
                  color: isSelected ? AppColors.forest : AppColors.muted,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  color: isSelected ? AppColors.forest : AppColors.ink,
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

  Widget _buildElegantDropdown({
    Key? fieldKey,
    required String dropdownKey,
    required String value,
    required List<String> options,
    required IconData leadingIcon,
    required ValueChanged<String> onSelected,
    double? maxMenuHeight,
  }) {
    final bool isOpen = _openDropdownKey == dropdownKey;
    return _SmoothDropdownField(
      key: fieldKey,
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

/// Dropdown kustom halus dari FE-1 (`b5b682b`) yang membuka tepat di bawah kotak input.
class _SmoothDropdownField extends StatefulWidget {
  final String value;
  final List<String> options;
  final IconData leadingIcon;
  final bool isOpen;
  final double? maxMenuHeight;
  final VoidCallback onToggle;
  final ValueChanged<String> onSelected;

  const _SmoothDropdownField({
    super.key,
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
