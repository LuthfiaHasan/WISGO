import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../models/open_trip_model.dart';
import 'arrival_photo_preview.dart';

/// Panel bersama Escrow Peserta & Laporan Kedatangan Host (GPS <= 200m + Foto).
/// Digunakan baik di dalam Tab Rundown `TripPlannerDetailSheet` maupun di modal
/// khusus `HostEscrowSheet` yang dibuka dari tombol `Peserta & Dana` pada `OpenTripCard`.
class HostEscrowPanel extends StatefulWidget {
  final OpenTripItem trip;
  final VoidCallback? onTripUpdated;
  final Future<XFile?> Function(ImageSource source)? onPickArrivalPhoto;

  const HostEscrowPanel({
    super.key,
    required this.trip,
    this.onTripUpdated,
    this.onPickArrivalPhoto,
  });

  @override
  State<HostEscrowPanel> createState() => _HostEscrowPanelState();
}

class _HostEscrowPanelState extends State<HostEscrowPanel> {
  bool _isLoadingHostPayments = false;
  bool _isLoadingHostArrival = false;
  bool _isSubmittingHostArrival = false;

  OpenTripArrivalReport? _arrivalReport;
  double? _targetLat;
  double? _targetLng;
  String _targetName = '';
  int _escrowLockedCount = 0;
  double _escrowLockedAmount = 0;
  double _releasedAmount = 0;

  bool get _isHost =>
      ApiConfig.isAuthenticated &&
      widget.trip.userId.isNotEmpty &&
      widget.trip.userId == ApiConfig.currentUserId;

  @override
  void initState() {
    super.initState();
    _arrivalReport = widget.trip.arrivalReport;
    _targetLat = widget.trip.meetingPointLat;
    _targetLng = widget.trip.meetingPointLng;
    _targetName = widget.trip.singleDestination;
    _syncHostArrivalStatus();
    _syncHostEscrowPaymentsFromBackend();
  }

  @override
  void didUpdateWidget(covariant HostEscrowPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.trip != oldWidget.trip ||
        widget.trip.arrivalReport != oldWidget.trip.arrivalReport) {
      _arrivalReport = widget.trip.arrivalReport;
    }
    if (widget.trip.id != oldWidget.trip.id) {
      _targetLat = widget.trip.meetingPointLat;
      _targetLng = widget.trip.meetingPointLng;
      _targetName = widget.trip.singleDestination;
      _syncHostArrivalStatus();
      _syncHostEscrowPaymentsFromBackend();
    }
  }

  double? _parseDoubleField(dynamic raw) {
    if (raw is num) return raw.toDouble();
    if (raw != null) return double.tryParse(raw.toString());
    return null;
  }

  int? _parseIntField(dynamic raw) {
    if (raw is num) return raw.toInt();
    if (raw != null) return int.tryParse(raw.toString());
    return null;
  }

  double _approxDistanceMeters(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const earthRadiusMeters = 6371000.0;
    final dLat = (lat2 - lat1) * math.pi / 180.0;
    final dLng = (lng2 - lng1) * math.pi / 180.0;
    final rLat1 = lat1 * math.pi / 180.0;
    final rLat2 = lat2 * math.pi / 180.0;
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(rLat1) * math.cos(rLat2) * math.sin(dLng / 2) * math.sin(dLng / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusMeters * c;
  }

  String _formatRupiah(int number) {
    return number.toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]}.',
        );
  }

  bool _isBusinessRejection4xx(ApiResponse<dynamic> response) {
    return !response.isSuccess &&
        response.statusCode >= 400 &&
        response.statusCode < 500 &&
        response.statusCode != 408 &&
        !response.message.startsWith('Respon server tidak valid');
  }

  Future<void> _syncHostArrivalStatus() async {
    if (widget.trip.id.isEmpty) return;
    if (mounted) {
      setState(() => _isLoadingHostArrival = true);
    }
    try {
      final response = await ApiService.getHostArrivalStatus(widget.trip.id);
      if (!mounted) return;
      if (response.isSuccess && response.data is Map<String, dynamic>) {
        final data = response.data as Map<String, dynamic>;
        final rawReport = data['arrival_report'];
        final tLat = _parseDoubleField(data['target_latitude']);
        final tLng = _parseDoubleField(data['target_longitude']);
        final tName = (data['target_name'] ?? '').toString().trim();
        final lockedCount = _parseIntField(data['escrow_locked_count']);
        final lockedAmount = _parseDoubleField(data['escrow_locked_amount']);
        final relAmount = _parseDoubleField(data['released_amount']);

        setState(() {
          if (rawReport is Map<String, dynamic>) {
            final parsed = OpenTripArrivalReport.fromJson(rawReport);
            _arrivalReport = parsed;
            widget.trip.arrivalReport = parsed;
          }
          if (tLat != null && tLng != null && (tLat != 0 || tLng != 0)) {
            _targetLat = tLat;
            _targetLng = tLng;
          }
          if (tName.isNotEmpty) {
            _targetName = tName;
          }
          if (lockedCount != null) _escrowLockedCount = lockedCount;
          if (lockedAmount != null) _escrowLockedAmount = lockedAmount;
          if (relAmount != null) _releasedAmount = relAmount;
        });
      }
    } catch (_) {
      // Tetap gunakan state lokal saat offline / jaringan tidak terjangkau
    } finally {
      if (mounted) {
        setState(() => _isLoadingHostArrival = false);
      }
    }
  }

  Future<void> _syncHostEscrowPaymentsFromBackend() async {
    if (!_isHost || widget.trip.id.isEmpty) return;
    if (mounted) {
      setState(() => _isLoadingHostPayments = true);
    }
    try {
      final response = await ApiService.getOpenTripPayments(
        widget.trip.id,
        userId: ApiConfig.currentUserId,
      );
      if (!mounted) return;
      if (response.isSuccess && response.data is Map<String, dynamic>) {
        final rawPayments = (response.data as Map<String, dynamic>)['payments'];
        if (rawPayments is List) {
          final parsed = <OpenTripPaymentItem>[
            for (final item in rawPayments)
              if (item is Map<String, dynamic>)
                OpenTripPaymentItem.fromJson(item),
          ];
          setState(() {
            widget.trip.escrowPayments
              ..clear()
              ..addAll(parsed);
          });
        }
      }
    } catch (_) {
      // Tetap gunakan daftar pembayaran lokal saat offline / jaringan tidak terjangkau
    } finally {
      if (mounted) {
        setState(() => _isLoadingHostPayments = false);
      }
    }
  }

  /// Dialog formulir laporan kedatangan GPS Host (<= 200m dari destinasi)
  void _showHostArrivalReportDialog() {
    if (!_isHost || _isSubmittingHostArrival) return;
    final baseLat = (_targetLat != null && _targetLat != 0)
        ? _targetLat!
        : widget.trip.meetingPointLat;
    final baseLng = (_targetLng != null && _targetLng != 0)
        ? _targetLng!
        : widget.trip.meetingPointLng;

    final notesCtrl = TextEditingController(
      text: (_arrivalReport?.notes.isNotEmpty ?? false)
          ? _arrivalReport!.notes
          : 'Host sudah berada di titik kumpul lokasi wisata.',
    );
    String pickedPhotoDataUri = _arrivalReport?.photoUrl ?? '';
    Uint8List? pickedPhotoBytes = decodeArrivalPhotoDataUri(pickedPhotoDataUri);
    String pickedPhotoName = pickedPhotoDataUri.startsWith('data:image/')
        ? 'Foto bukti tersimpan'
        : (pickedPhotoDataUri.isNotEmpty ? pickedPhotoDataUri : '');
    bool isPickingPhoto = false;
    final imagePicker = ImagePicker();

    final initialLat = (_arrivalReport != null && _arrivalReport!.latitude != 0)
        ? _arrivalReport!.latitude
        : baseLat;
    final initialLng = (_arrivalReport != null && _arrivalReport!.longitude != 0)
        ? _arrivalReport!.longitude
        : baseLng;
    final latCtrl = TextEditingController(text: initialLat.toStringAsFixed(6));
    final lngCtrl = TextEditingController(text: initialLng.toStringAsFixed(6));

    String resolveMime(XFile file) {
      final rawMime = (file.mimeType ?? '').toLowerCase();
      if (rawMime.startsWith('image/')) return rawMime;
      final lowerName = (file.name.isNotEmpty ? file.name : file.path).toLowerCase();
      if (lowerName.endsWith('.png')) return 'image/png';
      if (lowerName.endsWith('.webp')) return 'image/webp';
      if (lowerName.endsWith('.gif')) return 'image/gif';
      return 'image/jpeg';
    }

    showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            Future<void> pickPhoto(ImageSource source) async {
              if (isPickingPhoto) return;
              setDialogState(() => isPickingPhoto = true);
              try {
                final XFile? file = widget.onPickArrivalPhoto != null
                    ? await widget.onPickArrivalPhoto!(source)
                    : await imagePicker.pickImage(
                        source: source,
                        maxWidth: 1024,
                        imageQuality: 75,
                      );
                if (file == null) return;
                final bytes = await file.readAsBytes();
                if (bytes.isEmpty || !dialogCtx.mounted) return;
                final mime = resolveMime(file);
                setDialogState(() {
                  pickedPhotoBytes = bytes;
                  pickedPhotoName = file.name.isNotEmpty ? file.name : 'foto_kedatangan.jpg';
                  pickedPhotoDataUri = 'data:$mime;base64,${base64Encode(bytes)}';
                });
              } catch (_) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      backgroundColor: Color(0xFFB45309),
                      content: Text(
                        'Kamera atau pemilih file tidak tersedia di perangkat ini. Coba pilih dari Galeri / File.',
                      ),
                    ),
                  );
                }
              } finally {
                if (dialogCtx.mounted) {
                  setDialogState(() => isPickingPhoto = false);
                }
              }
            }

            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: const Row(
                children: [
                  Icon(Icons.my_location_rounded, color: AppColors.forest, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Lapor Kedatangan Host (GPS ≤ 200m)',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w900,
                        color: AppColors.forest,
                      ),
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 360,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Destinasi: ${_targetName.isNotEmpty ? _targetName : widget.trip.singleDestination}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'CATATAN KEDATANGAN *',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: AppColors.forest,
                        ),
                      ),
                      const SizedBox(height: 4),
                      TextField(
                        key: const Key('input_host_arrival_notes'),
                        controller: notesCtrl,
                        maxLines: 2,
                        decoration: InputDecoration(
                          hintText: 'Host sudah berada di titik kumpul lokasi wisata.',
                          hintStyle: const TextStyle(fontSize: 11, color: AppColors.muted),
                          filled: true,
                          fillColor: AppColors.cream,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'FOTO BUKTI DI LOKASI (DARI PERANGKAT, OPSIONAL)',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: AppColors.forest,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              key: const Key('btn_pick_host_photo_gallery'),
                              onPressed: isPickingPhoto ? null : () => pickPhoto(ImageSource.gallery),
                              icon: const Icon(Icons.photo_library_rounded, size: 15),
                              label: const Text(
                                'Galeri / File',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.forest,
                                side: const BorderSide(color: AppColors.forest),
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              key: const Key('btn_pick_host_photo_camera'),
                              onPressed: isPickingPhoto ? null : () => pickPhoto(ImageSource.camera),
                              icon: const Icon(Icons.photo_camera_rounded, size: 15),
                              label: const Text(
                                'Ambil Kamera',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.forest,
                                side: const BorderSide(color: AppColors.forest),
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (pickedPhotoDataUri.isNotEmpty || pickedPhotoBytes != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          key: const Key('preview_host_arrival_photo'),
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: AppColors.cream,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.warmBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ArrivalPhotoPreview(
                                photoUrl: pickedPhotoDataUri,
                                bytes: pickedPhotoBytes,
                                height: 118,
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  const Icon(Icons.check_circle_rounded, size: 14, color: AppColors.forest),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: Text(
                                      pickedPhotoName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    key: const Key('btn_clear_host_photo'),
                                    onPressed: () {
                                      setDialogState(() {
                                        pickedPhotoDataUri = '';
                                        pickedPhotoBytes = null;
                                        pickedPhotoName = '';
                                      });
                                    },
                                    icon: const Icon(Icons.close_rounded, size: 16, color: AppColors.muted),
                                    tooltip: 'Hapus Foto',
                                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                    padding: EdgeInsets.zero,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'LATITUDE *',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.forest,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                TextField(
                                  key: const Key('input_host_arrival_lat'),
                                  controller: latCtrl,
                                  keyboardType: const TextInputType.numberWithOptions(
                                    decimal: true,
                                    signed: true,
                                  ),
                                  decoration: InputDecoration(
                                    filled: true,
                                    fillColor: AppColors.cream,
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: BorderSide.none,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'LONGITUDE *',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.forest,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                TextField(
                                  key: const Key('input_host_arrival_lng'),
                                  controller: lngCtrl,
                                  keyboardType: const TextInputType.numberWithOptions(
                                    decimal: true,
                                    signed: true,
                                  ),
                                  decoration: InputDecoration(
                                    filled: true,
                                    fillColor: AppColors.cream,
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: BorderSide.none,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          OutlinedButton.icon(
                            key: const Key('btn_use_dest_gps'),
                            onPressed: () {
                              latCtrl.text = baseLat.toStringAsFixed(6);
                              lngCtrl.text = baseLng.toStringAsFixed(6);
                            },
                            icon: const Icon(Icons.gps_fixed_rounded, size: 13),
                            label: const Text(
                              'Gunakan Lokasi Destinasi (≤ 200m)',
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF15803D),
                              side: const BorderSide(color: Color(0xFF86EFAC)),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            ),
                          ),
                          OutlinedButton.icon(
                            key: const Key('btn_use_far_gps'),
                            onPressed: () {
                              latCtrl.text = (baseLat + 0.01).toStringAsFixed(6);
                              lngCtrl.text = (baseLng + 0.01).toStringAsFixed(6);
                            },
                            icon: const Icon(Icons.location_off_rounded, size: 13),
                            label: const Text(
                              'Uji Luar Radius (> 200m)',
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFB45309),
                              side: const BorderSide(color: Color(0xFFFCD34D)),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
                ),
                ElevatedButton(
                  key: const Key('btn_confirm_send_host_arrival'),
                  onPressed: () async {
                    final notes = notesCtrl.text.trim();
                    final photo = pickedPhotoDataUri;
                    final lat = double.tryParse(latCtrl.text.trim().replaceAll(',', '.'));
                    final lng = double.tryParse(lngCtrl.text.trim().replaceAll(',', '.'));

                    if (notes.isEmpty || lat == null || lng == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          backgroundColor: Colors.red.shade800,
                          content: const Text('Catatan, Latitude, dan Longitude valid wajib diisi.'),
                        ),
                      );
                      return;
                    }

                    Navigator.pop(ctx);
                    await _submitHostArrivalReport(
                      latitude: lat,
                      longitude: lng,
                      notes: notes,
                      photoUrl: photo,
                      fallbackTargetLat: baseLat,
                      fallbackTargetLng: baseLng,
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.forest,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Kirim Laporan Lokasi'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  /// Kirim laporan kedatangan GPS Host ke BE-2 (tangani 4xx tanpa ubah status lokal)
  Future<void> _submitHostArrivalReport({
    required double latitude,
    required double longitude,
    required String notes,
    required String photoUrl,
    required double fallbackTargetLat,
    required double fallbackTargetLng,
  }) async {
    if (!_isHost || widget.trip.id.isEmpty) return;
    setState(() => _isSubmittingHostArrival = true);
    bool syncedFromServer = false;

    try {
      final response = await ApiService.submitHostArrivalReport(
        tripId: widget.trip.id,
        latitude: latitude,
        longitude: longitude,
        notes: notes,
        photoUrl: photoUrl,
      );
      if (!mounted) return;
      if (_isBusinessRejection4xx(response)) {
        setState(() => _isSubmittingHostArrival = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red.shade800,
            content: Text(
              response.message.isNotEmpty
                  ? response.message
                  : 'Laporan lokasi ditolak oleh server.',
            ),
          ),
        );
        return;
      }
      if (response.isSuccess && response.data is Map<String, dynamic>) {
        syncedFromServer = true;
        final data = response.data as Map<String, dynamic>;
        final rawReport = data['arrival_report'];
        final tLat = _parseDoubleField(data['target_latitude']);
        final tLng = _parseDoubleField(data['target_longitude']);
        setState(() {
          if (rawReport is Map<String, dynamic>) {
            final parsed = OpenTripArrivalReport.fromJson(rawReport);
            _arrivalReport = parsed;
            widget.trip.arrivalReport = parsed;
          }
          if (tLat != null && tLng != null && (tLat != 0 || tLng != 0)) {
            _targetLat = tLat;
            _targetLng = tLng;
          }
        });
      }
    } catch (_) {
      // Fallback lokal saat offline
    }

    if (!syncedFromServer && mounted) {
      final localDist = (fallbackTargetLat != 0 || fallbackTargetLng != 0)
          ? _approxDistanceMeters(latitude, longitude, fallbackTargetLat, fallbackTargetLng)
          : 0.0;
      final localReport = OpenTripArrivalReport(
        tripId: widget.trip.id,
        hostUserId: ApiConfig.currentUserId,
        latitude: latitude,
        longitude: longitude,
        distanceMeters: localDist,
        notes: notes,
        photoUrl: photoUrl,
        status: 'PENDING_PARTICIPANT_CONFIRM',
      );
      setState(() {
        _arrivalReport = localReport;
        widget.trip.arrivalReport = localReport;
      });
    }

    if (!mounted) return;
    setState(() => _isSubmittingHostArrival = false);
    widget.onTripUpdated?.call();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        backgroundColor: Color(0xFF15803D),
        content: Text('Laporan tiba di lokasi terkirim! Menunggu konfirmasi min. 1 peserta.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final payments = widget.trip.escrowPayments;
    final report = _arrivalReport;
    final arrivalStatus = report?.status.trim().toUpperCase() ?? '';

    int localLockedCount = 0;
    int localLockedAmount = 0;
    int localReleasedCount = 0;
    int localReleasedAmount = 0;
    for (final p in payments) {
      final st = p.status.trim().toUpperCase();
      if (st == 'ESCROW_LOCKED') {
        localLockedCount++;
        localLockedAmount += p.amount;
      } else if (st == 'RELEASED') {
        localReleasedCount++;
        localReleasedAmount += p.amount;
      }
    }

    final displayLockedCount =
        _escrowLockedCount > 0 ? _escrowLockedCount : localLockedCount;
    final displayLockedAmount = _escrowLockedAmount > 0
        ? _escrowLockedAmount.round()
        : localLockedAmount;
    final displayReleasedAmount = (report != null && report.releasedAmount > 0)
        ? report.releasedAmount.round()
        : (_releasedAmount > 0 ? _releasedAmount.round() : localReleasedAmount);
    final displayReleasedCount = (report != null && report.releasedCount > 0)
        ? report.releasedCount
        : localReleasedCount;

    return Container(
      key: const Key('section_host_escrow_panel'),
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF86EFAC)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.account_balance_wallet_rounded, size: 16, color: AppColors.forest),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  payments.isEmpty
                      ? 'Panel Escrow Peserta (Host)'
                      : 'Panel Escrow Peserta (Host) (${payments.length})',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: AppColors.forest,
                  ),
                ),
              ),
              if (_isLoadingHostPayments || _isLoadingHostArrival)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.forest),
                )
              else
                InkWell(
                  onTap: () {
                    _syncHostEscrowPaymentsFromBackend();
                    _syncHostArrivalStatus();
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(Icons.refresh_rounded, size: 15, color: AppColors.forest),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFBFDBFE)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'ESCROW TERKUNCI',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF1D4ED8),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Rp ${_formatRupiah(displayLockedAmount)}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900,
                          color: AppColors.ink,
                        ),
                      ),
                      Text(
                        '$displayLockedCount transaksi',
                        style: const TextStyle(fontSize: 10, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF86EFAC)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'SUDAH CAIR',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF15803D),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Rp ${_formatRupiah(displayReleasedAmount)}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF15803D),
                        ),
                      ),
                      Text(
                        '$displayReleasedCount transaksi',
                        style: const TextStyle(fontSize: 10, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Kotak Status & Aksi Pencairan 100% Escrow via Laporan GPS Host (<= 200m)
          if (report == null)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                key: const Key('btn_host_submit_arrival'),
                onPressed: _isSubmittingHostArrival ? null : _showHostArrivalReportDialog,
                icon: _isSubmittingHostArrival
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Icon(Icons.my_location_rounded, size: 16),
                label: const Text(
                  'Lapor Sudah di Lokasi (GPS ≤ 200m)',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.forest,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            )
          else if (arrivalStatus == 'PENDING_PARTICIPANT_CONFIRM')
            Container(
              key: const Key('badge_host_waiting_participant_confirm'),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFF59E0B)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.hourglass_top_rounded, size: 16, color: Color(0xFFB45309)),
                      const SizedBox(width: 6),
                      const Expanded(
                        child: Text(
                          'Menunggu Konfirmasi Min. 1 Peserta',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF92400E),
                          ),
                        ),
                      ),
                      Text(
                        '${report.distanceMeters.toStringAsFixed(0)} m',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFB45309),
                        ),
                      ),
                    ],
                  ),
                  if (report.notes.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      report.notes,
                      style: const TextStyle(fontSize: 11, color: Color(0xFF78350F)),
                    ),
                  ],
                  if (report.photoUrl.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    ArrivalPhotoPreview(photoUrl: report.photoUrl, height: 112),
                  ],
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: const Key('btn_host_update_arrival'),
                    onPressed: _isSubmittingHostArrival ? null : _showHostArrivalReportDialog,
                    icon: const Icon(Icons.edit_location_alt_rounded, size: 14),
                    label: const Text(
                      'Perbarui Laporan',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF92400E),
                      side: const BorderSide(color: Color(0xFFF59E0B)),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    ),
                  ),
                ],
              ),
            )
          else if (arrivalStatus == 'RELEASED')
            Container(
              key: const Key('badge_host_escrow_released'),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFDCFCE7),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF22C55E)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.verified_rounded, size: 16, color: Color(0xFF15803D)),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '100% Dana Escrow Cair ke Host',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF15803D),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Total cair: Rp ${_formatRupiah(displayReleasedAmount)} ($displayReleasedCount transaksi)',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF166534),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Dikonfirmasi oleh: ${report.confirmedByName.isNotEmpty ? report.confirmedByName : (report.confirmedByUserId.isNotEmpty ? report.confirmedByUserId : 'Peserta Terdaftar')}',
                    style: const TextStyle(fontSize: 10.5, color: Color(0xFF166534)),
                  ),
                ],
              ),
            ),

          const SizedBox(height: 10),
          if (payments.isEmpty)
            const Text(
              'Belum ada transaksi Escrow peserta.',
              style: TextStyle(fontSize: 11, color: AppColors.muted),
            )
          else
            ...payments.map((p) {
              final normalizedStatus = p.status.toUpperCase();
              final Color badgeBg;
              final Color badgeFg;
              if (normalizedStatus == 'RELEASED') {
                badgeBg = const Color(0xFFDCFCE7);
                badgeFg = const Color(0xFF15803D);
              } else if (normalizedStatus == 'REFUNDED') {
                badgeBg = const Color(0xFFFEE2E2);
                badgeFg = const Color(0xFFDC2626);
              } else if (normalizedStatus == 'ESCROW_LOCKED') {
                badgeBg = const Color(0xFFDBEAFE);
                badgeFg = const Color(0xFF1D4ED8);
              } else {
                badgeBg = const Color(0xFFFEF3C7);
                badgeFg = const Color(0xFFB45309);
              }

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFBBF7D0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            p.fullName.isNotEmpty ? p.fullName : p.userId,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            normalizedStatus,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: badgeFg,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${p.bookingCode} • ${p.seats} kursi • Rp ${_formatRupiah(p.amount)}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}

/// BottomSheet khusus untuk tombol `Peserta & Dana` pada `OpenTripCard` Host
class HostEscrowSheet extends StatelessWidget {
  final OpenTripItem trip;
  final VoidCallback? onTripUpdated;
  final Future<XFile?> Function(ImageSource source)? onPickArrivalPhoto;

  const HostEscrowSheet({
    super.key,
    required this.trip,
    this.onTripUpdated,
    this.onPickArrivalPhoto,
  });

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;

    return Container(
      key: const Key('sheet_host_escrow_modal'),
      height: screenHeight * 0.84,
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: AppColors.warmBorder)),
            ),
            child: Column(
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: AppColors.warmBorder,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.coralTint,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.groups_rounded,
                        size: 18,
                        color: AppColors.terracotta,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Peserta & Dana Escrow',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: AppColors.forest,
                            ),
                          ),
                          Text(
                            '${trip.title} • ${trip.singleDestination}',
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
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      tooltip: 'Tutup',
                      icon: const Icon(Icons.close_rounded, color: AppColors.muted),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
              child: HostEscrowPanel(
                trip: trip,
                onTripUpdated: onTripUpdated,
                onPickArrivalPhoto: onPickArrivalPhoto,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
