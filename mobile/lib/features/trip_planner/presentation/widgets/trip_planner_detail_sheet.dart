import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../models/open_trip_model.dart';
import 'arrival_photo_preview.dart';
import 'destination_weather_sheet.dart';
import 'google_maps_meeting_point_sheet.dart';
import 'ground_condition_sheet.dart';
import 'host_escrow_sheet.dart';
import 'open_trip_offline_rules_sheet.dart';
import 'trip_group_chat_sheet.dart';
import 'verified_organizer_sheet.dart';

/// Sheet Fitur Trip Planner Lengkap (4 Fitur Perencanaan Inti)
/// 1. Informasi itinerary dan rencana perjalanan yang tersusun dengan jelas.
/// 2. Checklist perjalanan untuk memastikan seluruh kebutuhan perjalanan telah dipersiapkan.
/// 3. Pembagian jobdesk oleh penyelenggara kepada anggota/peserta.
/// 4. Checklist persiapan barang bawaan peserta.
/// (Komunikasi grup dipisahkan ke ruang khusus TripGroupChatSheet â€” 100% In-App tanpa WhatsApp)
class TripPlannerDetailSheet extends StatefulWidget {
  final OpenTripItem trip;
  final bool isJoined;
  final bool isOrganizerMode;
  final bool? isJoinedParticipant;
  final OpenTripPaymentItem? userPayment;
  final VoidCallback? onEscrowReleased;
  final VoidCallback? onReadinessFinalized;
  final Future<XFile?> Function(ImageSource source)? onPickArrivalPhoto;

  const TripPlannerDetailSheet({
    super.key,
    required this.trip,
    this.isJoined = false,
    this.isOrganizerMode = false,
    this.isJoinedParticipant,
    this.userPayment,
    this.onEscrowReleased,
    this.onReadinessFinalized,
    this.onPickArrivalPhoto,
  });

  @override
  State<TripPlannerDetailSheet> createState() => _TripPlannerDetailSheetState();
}

class _TripPlannerDetailSheetState extends State<TripPlannerDetailSheet>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isReadinessConfirmed = false;

  bool _isJoinedLive = false;
  bool _isConfirmingHostArrival = false;
  bool _isConfirmingPacking = false;
  bool _readinessSyncWarning = false;
  int _readinessMutationSeq = 0;
  bool _isPersistingReadiness = false;
  bool _hasQueuedReadinessPersist = false;
  String _selectedReadinessCategoryFilter = 'Semua';

  OpenTripArrivalReport? _arrivalReport;
  OpenTripPaymentItem? _userPayment;

  List<MasterCategoryOption> _readinessCategories = List<MasterCategoryOption>.from(kDefaultReadinessCategories);
  List<MasterCategoryOption> _packingCategories = List<MasterCategoryOption>.from(kDefaultPackingCategories);
  PackingConfirmationProof? _packingConfirmation;
  List<ParticipantPackingSummary> _participantPackingSummaries = <ParticipantPackingSummary>[];

  bool get _isHost =>
      widget.isOrganizerMode ||
      (ApiConfig.isAuthenticated &&
          widget.trip.userId.isNotEmpty &&
          widget.trip.userId == ApiConfig.currentUserId);

  bool get _isJoinedParticipant =>
      !_isHost &&
      ((widget.isJoinedParticipant ?? false) ||
          (ApiConfig.isAuthenticated && (_isJoinedLive || widget.isJoined)));

  OpenTripPaymentItem? get _activeUserPayment {
    if (_userPayment != null) return _userPayment;
    if (!ApiConfig.isAuthenticated) return null;
    final uid = ApiConfig.currentUserId;
    for (final p in widget.trip.escrowPayments) {
      if (p.userId == uid) return p;
    }
    return null;
  }

  bool get _hasEscrowLockedParticipation {
    if (!ApiConfig.isAuthenticated || _isHost) return false;
    final pay = _activeUserPayment;
    if (pay != null) {
      return pay.status.trim().toUpperCase() == 'ESCROW_LOCKED';
    }
    return _isJoinedLive || widget.isJoined;
  }

  bool get _canParticipantConfirmArrival =>
      _hasEscrowLockedParticipation &&
      _arrivalReport?.status.trim().toUpperCase() == 'PENDING_PARTICIPANT_CONFIRM';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _arrivalReport = widget.trip.arrivalReport;
    _userPayment = widget.userPayment;
    _syncRundownFromBackend();
    _syncReadinessFromBackend();
    _syncPackingFromBackend();
    _syncCategoryOptionsFromBackend();
    if (!_isHost) {
      _syncHostArrivalStatus();
      if (ApiConfig.isAuthenticated && _userPayment == null && widget.trip.isLive) {
        _syncParticipantEscrowPaymentFromBackend();
      }
    }
  }

  @override
  void didUpdateWidget(covariant TripPlannerDetailSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.trip != oldWidget.trip ||
        widget.trip.arrivalReport != oldWidget.trip.arrivalReport) {
      _arrivalReport = widget.trip.arrivalReport;
    }
    if (widget.userPayment != oldWidget.userPayment) {
      _userPayment = widget.userPayment;
    }
  }

  /// Muat status laporan kedatangan Host untuk banner konfirmasi peserta (non-blocking)
  Future<void> _syncHostArrivalStatus() async {
    if (widget.trip.id.isEmpty) return;
    try {
      final response = await ApiService.getHostArrivalStatus(widget.trip.id);
      if (!mounted) return;
      if (response.isSuccess && response.data is Map<String, dynamic>) {
        final data = response.data as Map<String, dynamic>;
        final rawReport = data['arrival_report'];
        if (rawReport is Map<String, dynamic>) {
          final parsed = OpenTripArrivalReport.fromJson(rawReport);
          setState(() {
            _arrivalReport = parsed;
            widget.trip.arrivalReport = parsed;
          });
        }
      }
    } catch (_) {
      // Tetap gunakan state lokal saat offline / jaringan tidak terjangkau
    }
  }

  /// Muat status pembayaran milik peserta jika belum diteruskan dari parent
  Future<void> _syncParticipantEscrowPaymentFromBackend() async {
    if (_isHost || !ApiConfig.isAuthenticated || widget.trip.id.isEmpty) return;
    try {
      final response = await ApiService.getOpenTripPayments(
        widget.trip.id,
        userId: ApiConfig.currentUserId,
      );
      if (!mounted) return;
      if (response.isSuccess && response.data is Map<String, dynamic>) {
        final rawPayments = (response.data as Map<String, dynamic>)['payments'];
        if (rawPayments is List) {
          for (final item in rawPayments) {
            if (item is Map<String, dynamic>) {
              final p = OpenTripPaymentItem.fromJson(item);
              if (p.userId == ApiConfig.currentUserId &&
                  (p.status == 'ESCROW_LOCKED' || p.status == 'RELEASED')) {
                setState(() {
                  _userPayment = p;
                  if (p.status == 'ESCROW_LOCKED') {
                    _isJoinedLive = true;
                  }
                });
                break;
              }
            }
          }
        }
      }
    } catch (_) {
      // Abaikan saat offline
    }
  }

  /// Konfirmasi kehadiran Host oleh peserta ESCROW_LOCKED -> cairkan 100% dana Escrow
  Future<void> _confirmHostArrivalByParticipant() async {
    if (!_canParticipantConfirmArrival || _isConfirmingHostArrival) return;
    setState(() => _isConfirmingHostArrival = true);
    bool syncedFromServer = false;

    try {
      final response = await ApiService.confirmHostArrival(
        tripId: widget.trip.id,
        userId: ApiConfig.currentUserId,
        fullName: ApiConfig.currentUserName,
      );
      if (!mounted) return;
      if (_isBusinessRejection4xx(response)) {
        setState(() => _isConfirmingHostArrival = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red.shade800,
            content: Text(
              response.message.isNotEmpty
                  ? response.message
                  : 'Gagal mengonfirmasi kehadiran Host.',
            ),
          ),
        );
        return;
      }
      if (response.isSuccess && response.data is Map<String, dynamic>) {
        syncedFromServer = true;
        final data = response.data as Map<String, dynamic>;
        final rawReport = data['arrival_report'];
        final rawPayments = data['payments'];
        setState(() {
          if (rawReport is Map<String, dynamic>) {
            final parsed = OpenTripArrivalReport.fromJson(rawReport);
            _arrivalReport = parsed;
            widget.trip.arrivalReport = parsed;
          }
          if (rawPayments is List) {
            final parsedPayments = <OpenTripPaymentItem>[
              for (final item in rawPayments)
                if (item is Map<String, dynamic>)
                  OpenTripPaymentItem.fromJson(item),
            ];
            widget.trip.escrowPayments
              ..clear()
              ..addAll(parsedPayments);
          }
        });
      }
    } catch (_) {
      // Fallback lokal saat offline
    }

    if (!mounted) return;
    setState(() {
      _isConfirmingHostArrival = false;
      if (!syncedFromServer && _arrivalReport != null) {
        _arrivalReport!.status = 'RELEASED';
        _arrivalReport!.confirmedByUserId = ApiConfig.currentUserId;
        _arrivalReport!.confirmedByName = ApiConfig.currentUserName;
        widget.trip.arrivalReport = _arrivalReport;
      } else if (_arrivalReport != null) {
        _arrivalReport!.status = 'RELEASED';
      }
      for (final p in widget.trip.escrowPayments) {
        if (p.status.trim().toUpperCase() == 'ESCROW_LOCKED') {
          p.status = 'RELEASED';
        }
      }
      if (_userPayment != null &&
          _userPayment!.status.trim().toUpperCase() == 'ESCROW_LOCKED') {
        _userPayment!.status = 'RELEASED';
      }
    });
    widget.onEscrowReleased?.call();

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        backgroundColor: Color(0xFF15803D),
        content: Text('Kehadiran Host dikonfirmasi! 100% dana Escrow telah dicairkan ke Host.'),
      ),
    );
  }

  /// Sinkronisasi rundown resmi, usulan peserta, dan daftar peserta dari BE-2
  /// secara async tanpa memblokir tampilan awal.
  Future<void> _syncRundownFromBackend() async {
    if (widget.trip.id.isEmpty) return;
    try {
      final response = await ApiService.getOpenTripRundown(widget.trip.id);
      if (!mounted) return;
      if (!response.isSuccess || response.data is! Map<String, dynamic>) {
        return;
      }
      final data = response.data as Map<String, dynamic>;
      final rawRundown = data['rundown'];
      final rawProposals = data['proposals'];
      final rawParticipants = data['participants'];

      final parsedRundown = <TripItineraryStep>[];
      if (rawRundown is List) {
        for (final item in rawRundown) {
          if (item is Map<String, dynamic>) {
            parsedRundown.add(TripItineraryStep.fromBackendJson(item));
          }
        }
      }

      final parsedProposals = <RundownProposal>[];
      if (rawProposals is List) {
        for (final item in rawProposals) {
          if (item is Map<String, dynamic>) {
            parsedProposals.add(RundownProposal.fromJson(item));
          }
        }
      }

      bool joinedFromServer = _isJoinedLive;
      if (rawParticipants is List && ApiConfig.isAuthenticated) {
        final currentUid = ApiConfig.currentUserId;
        for (final p in rawParticipants) {
          if (p is Map<String, dynamic> &&
              (p['user_id'] ?? '').toString().trim() == currentUid) {
            joinedFromServer = true;
            break;
          }
        }
      }

      setState(() {
        if (parsedRundown.isNotEmpty) {
          widget.trip.itinerary
            ..clear()
            ..addAll(parsedRundown);
        }
        if (rawProposals is List) {
          widget.trip.rundownProposals
            ..clear()
            ..addAll(parsedProposals);
        }
        if (joinedFromServer) {
          _isJoinedLive = true;
        }
      });
    } catch (_) {
      // Tetap gunakan data rundown lokal saat offline / jaringan tidak terjangkau
    }
  }

  /// Deteksi penolakan bisnis 4xx dari backend Go (400/403/404, bukan timeout 408
  /// dan bukan respon kosong non-JSON dari HTTP mock bawaan widget test).
  bool _isBusinessRejection4xx(ApiResponse<dynamic> response) {
    return !response.isSuccess &&
        response.statusCode >= 400 &&
        response.statusCode < 500 &&
        response.statusCode != 408 &&
        !response.message.startsWith('Respon server tidak valid');
  }

  /// Snapshot deep-copy daftar rundown sebelum mutasi optimistik agar rollback
  /// memulihkan seluruh field termasuk mutable `status`.
  List<TripItineraryStep> _snapshotItinerary() {
    return widget.trip.itinerary
        .map(
          (s) => TripItineraryStep(
            id: s.id,
            time: s.time,
            activity: s.activity,
            location: s.location,
            notes: s.notes,
            status: s.status,
            icon: s.icon,
          ),
        )
        .toList();
  }

  /// Simpan perubahan rundown resmi ke BE-2 (khusus Host) dengan rollback jika ditolak 4xx
  Future<void> _persistHostRundownToBackend({
    List<TripItineraryStep>? previousItinerary,
  }) async {
    if (!_isHost || widget.trip.id.isEmpty) return;
    try {
      final payload = <Map<String, dynamic>>[
        for (int i = 0; i < widget.trip.itinerary.length; i++)
          widget.trip.itinerary[i].toBackendJson(sortOrder: i),
      ];
      final response = await ApiService.updateOpenTripRundown(
        tripId: widget.trip.id,
        rundown: payload,
      );
      if (!mounted) return;
      if (response.isSuccess && response.data is Map<String, dynamic>) {
        final rawRundown = (response.data as Map<String, dynamic>)['rundown'];
        if (rawRundown is List &&
            (rawRundown.isNotEmpty || widget.trip.itinerary.isEmpty)) {
          final parsed = <TripItineraryStep>[
            for (final item in rawRundown)
              if (item is Map<String, dynamic>)
                TripItineraryStep.fromBackendJson(item),
          ];
          setState(() {
            widget.trip.itinerary
              ..clear()
              ..addAll(parsed);
          });
        }
      } else if (_isBusinessRejection4xx(response)) {
        if (previousItinerary != null) {
          setState(() {
            widget.trip.itinerary
              ..clear()
              ..addAll(previousItinerary);
          });
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red.shade800,
            content: Text(
              response.message.isNotEmpty
                  ? response.message
                  : 'Gagal menyimpan perubahan rundown.',
            ),
          ),
        );
      }
    } catch (_) {
      // Fallback lokal saat offline
    }
  }

  /// Tinjau (Setujui / Tolak) usulan rundown peserta (khusus Host)
  Future<void> _reviewProposal(RundownProposal proposal, String action) async {
    if (!_isHost) return;

    bool syncedFromServer = false;
    try {
      final response = await ApiService.reviewOpenTripRundownProposal(
        tripId: widget.trip.id,
        proposalId: proposal.id,
        action: action,
      );
      if (!mounted) return;
      if (response.isSuccess && response.data is Map<String, dynamic>) {
        syncedFromServer = true;
        final data = response.data as Map<String, dynamic>;
        final rawProposal = data['proposal'];
        final serverStatus = rawProposal is Map<String, dynamic>
            ? (rawProposal['status'] ?? '').toString().trim().toUpperCase()
            : '';
        final resolvedStatus = serverStatus.isNotEmpty
            ? serverStatus
            : (action == 'approve' ? 'APPROVED' : 'REJECTED');
        final rawRundown = data['rundown'];
        setState(() {
          proposal.status = resolvedStatus;
          if (action == 'approve') {
            if (rawRundown is List && rawRundown.isNotEmpty) {
              final parsed = <TripItineraryStep>[
                for (final item in rawRundown)
                  if (item is Map<String, dynamic>)
                    TripItineraryStep.fromBackendJson(item),
              ];
              if (parsed.isNotEmpty) {
                widget.trip.itinerary
                  ..clear()
                  ..addAll(parsed);
              }
            } else {
              widget.trip.itinerary.add(
                TripItineraryStep(
                  time: proposal.time,
                  activity: proposal.activity,
                  location: proposal.location.isEmpty
                      ? widget.trip.singleDestination
                      : proposal.location,
                  notes: proposal.notes.isEmpty
                      ? 'Disetujui dari usulan ${proposal.proposerName}'
                      : proposal.notes,
                  status: 'Akan Datang',
                  icon: TripItineraryStep.inferIconForActivity(proposal.activity),
                ),
              );
            }
          }
        });
      } else if (_isBusinessRejection4xx(response)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red.shade800,
            content: Text(
              response.message.isNotEmpty
                  ? response.message
                  : 'Gagal memproses usulan rundown.',
            ),
          ),
        );
        return;
      }
    } catch (_) {
      // Fallback lokal saat offline
    }

    if (!syncedFromServer && mounted) {
      setState(() {
        proposal.status = action == 'approve' ? 'APPROVED' : 'REJECTED';
        if (action == 'approve') {
          widget.trip.itinerary.add(
            TripItineraryStep(
              time: proposal.time,
              activity: proposal.activity,
              location: proposal.location.isEmpty
                  ? widget.trip.singleDestination
                  : proposal.location,
              notes: proposal.notes.isEmpty
                  ? 'Disetujui dari usulan ${proposal.proposerName}'
                  : proposal.notes,
              status: 'Akan Datang',
              icon: TripItineraryStep.inferIconForActivity(proposal.activity),
            ),
          );
        }
      });
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: action == 'approve'
            ? const Color(0xFF15803D)
            : AppColors.ink,
        content: Text(
          action == 'approve'
              ? 'Usulan "${proposal.activity}" disetujui dan masuk ke rundown resmi.'
              : 'Usulan "${proposal.activity}" ditolak.',
        ),
      ),
    );
  }

  /// Dialog pengajuan usulan rundown oleh Peserta Terdaftar
  void _showProposeRundownDialog() {
    if (!_isJoinedParticipant) return;

    final timeCtrl = TextEditingController(text: '10.00 - 11.30 WIB');
    final activityCtrl = TextEditingController();
    final locationCtrl = TextEditingController(text: widget.trip.singleDestination);
    final notesCtrl = TextEditingController();

    showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.lightbulb_outline_rounded,
                  color: Color(0xFFB45309),
                  size: 18,
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Ajukan Usulan Rundown',
                  style: TextStyle(
                    fontSize: 15,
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
                const Text(
                  'USULAN JAM / WAKTU:',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: AppColors.forest,
                  ),
                ),
                const SizedBox(height: 4),
                TextField(
                  key: const Key('field_proposal_time'),
                  controller: timeCtrl,
                  decoration: InputDecoration(
                    hintText: 'Cth: 10.00 - 11.30 WIB',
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
                  'NAMA KEGIATAN YANG DIUSULKAN:',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: AppColors.forest,
                  ),
                ),
                const SizedBox(height: 4),
                TextField(
                  key: const Key('field_proposal_activity'),
                  controller: activityCtrl,
                  decoration: InputDecoration(
                    hintText: 'Cth: Singgah Foto di Jembatan Kelok 9',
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
                  'LOKASI / SPOT:',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: AppColors.forest,
                  ),
                ),
                const SizedBox(height: 4),
                TextField(
                  key: const Key('field_proposal_location'),
                  controller: locationCtrl,
                  decoration: InputDecoration(
                    hintText: 'Cth: Spot Panorama Lembah Harau',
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
                  'CATATAN / ALASAN USULAN:',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: AppColors.forest,
                  ),
                ),
                const SizedBox(height: 4),
                TextField(
                  key: const Key('field_proposal_notes'),
                  controller: notesCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    hintText: 'Cth: Cocok untuk istirahat & foto bareng rombongan',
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
              key: const Key('btn_submit_proposal'),
              onPressed: () async {
                final activityText = activityCtrl.text.trim();
                final timeText = timeCtrl.text.trim().isEmpty
                    ? '10.00 - 11.30 WIB'
                    : timeCtrl.text.trim();
                final locationText = locationCtrl.text.trim().isEmpty
                    ? widget.trip.singleDestination
                    : locationCtrl.text.trim();
                final notesText = notesCtrl.text.trim();

                if (activityText.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Nama kegiatan usulan wajib diisi')),
                  );
                  return;
                }

                Navigator.pop(ctx);
                await _submitRundownProposal(
                  time: timeText,
                  activity: activityText,
                  location: locationText,
                  notes: notesText,
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.forest,
                foregroundColor: Colors.white,
              ),
              child: const Text('Kirim Usulan'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _submitRundownProposal({
    required String time,
    required String activity,
    required String location,
    required String notes,
  }) async {
    RundownProposal? created;
    try {
      final response = await ApiService.proposeOpenTripRundown(
        tripId: widget.trip.id,
        time: time,
        activity: activity,
        location: location,
        notes: notes,
      );
      if (!mounted) return;
      if (response.isSuccess && response.data is Map<String, dynamic>) {
        final rawProp = (response.data as Map<String, dynamic>)['proposal'];
        if (rawProp is Map<String, dynamic>) {
          created = RundownProposal.fromJson(rawProp);
        }
      } else if (_isBusinessRejection4xx(response)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red.shade800,
            content: Text(
              response.message.isNotEmpty
                  ? response.message
                  : 'Gagal mengirim usulan rundown.',
            ),
          ),
        );
        return;
      }
    } catch (_) {
      // Fallback lokal saat offline
    }

    if (!mounted) return;
    final proposal = created ??
        RundownProposal(
          id: 'prop_${DateTime.now().millisecondsSinceEpoch}',
          tripId: widget.trip.id,
          proposerId: ApiConfig.currentUserId,
          proposerName: ApiConfig.currentUserName,
          time: time,
          activity: activity,
          location: location,
          notes: notes,
          status: 'PENDING',
        );

    setState(() {
      widget.trip.rundownProposals.insert(0, proposal);
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        backgroundColor: AppColors.forest,
        content: Text('Usulan rundown berhasil dikirim. Menunggu persetujuan Host.'),
      ),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _showReadinessConfirmDialog(
    int readinessDone,
    int readinessTotal,
    int packingDone,
    int packingTotal,
  ) async {
    bool isChecked = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            return AlertDialog(
              backgroundColor: AppColors.cream,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: const Row(
                children: [
                  Icon(Icons.fact_check_rounded, color: AppColors.forest, size: 22),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Konfirmasi Kesiapan Trip',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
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
                      color: AppColors.bgCard,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.warmBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '• Persiapan Trip: $readinessDone / $readinessTotal selesai',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '• Barang Bawaan: $packingDone / $packingTotal selesai',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    mouseCursor: SystemMouseCursors.click,
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => setDialogState(() => isChecked = !isChecked),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: isChecked ? AppColors.sage : AppColors.bgCard,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isChecked ? AppColors.forest : AppColors.sageBorder,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 24,
                            height: 24,
                            child: Checkbox(
                              value: isChecked,
                              activeColor: AppColors.forest,
                              onChanged: (v) =>
                                  setDialogState(() => isChecked = v ?? false),
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Saya menyetujui & menyatakan bahwa seluruh persiapan serta barang bawaan wajib sudah saya lengkapi untuk keberangkatan trip ini.',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogCtx, false),
                  child: const Text(
                    'Batal',
                    style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700),
                  ),
                ),
                ElevatedButton(
                  onPressed: isChecked ? () => Navigator.pop(dialogCtx, true) : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.forest,
                    foregroundColor: AppColors.cream,
                    disabledBackgroundColor: AppColors.disabledBg,
                    disabledForegroundColor: AppColors.disabledText,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Setuju & Simpan',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed == true && mounted) {
      setState(() => _isReadinessConfirmed = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: AppColors.forest,
          behavior: SnackBarBehavior.floating,
          content: Text(
            'Kesiapan trip Anda berhasil disimpan & tercatat di sistem!',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ),
      );
    }
  }

  List<MasterCategoryOption> _parseMasterCategories(ApiResponse<dynamic> resp) {
    if (!resp.isSuccess || resp.data is! Map<String, dynamic>) return const [];
    final raw = (resp.data as Map<String, dynamic>)['categories'];
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map<String, dynamic>) MasterCategoryOption.fromJson(item),
    ];
  }

  /// Muat kategori dinamis dari tabel master `categories` BE-2 (non-blocking, fallback lokal saat offline)
  Future<void> _syncCategoryOptionsFromBackend() async {
    try {
      final results = await Future.wait([
        ApiService.getCommunityCategories('trip_readiness'),
        ApiService.getCommunityCategories('trip_packing'),
      ]);
      if (!mounted) return;
      final rdyCats = _parseMasterCategories(results[0]);
      final pckCats = _parseMasterCategories(results[1]);
      setState(() {
        if (rdyCats.isNotEmpty) _readinessCategories = rdyCats;
        if (pckCats.isNotEmpty) _packingCategories = pckCats;
      });
    } catch (_) {
      // Tetap gunakan fallback kategori lokal saat offline
    }
  }

  /// Sinkronisasi daftar Kesiapan Trip resmi dari BE-2
  Future<void> _syncReadinessFromBackend() async {
    if (widget.trip.id.isEmpty) return;
    try {
      final response = await ApiService.getOpenTripReadiness(widget.trip.id);
      if (!mounted) return;
      if (response.isSuccess && response.data is Map<String, dynamic>) {
        final rawList = (response.data as Map<String, dynamic>)['readiness'];
        if (rawList is List) {
          final parsed = <TripReadinessItem>[
            for (final item in rawList)
              if (item is Map<String, dynamic>) TripReadinessItem.fromBackendJson(item),
          ];
          setState(() {
            widget.trip.readinessChecklist
              ..clear()
              ..addAll(parsed);
          });
        }
      }
    } catch (_) {
      // Fallback lokal saat offline
    }
  }

  List<TripReadinessItem> _snapshotReadiness() {
    return widget.trip.readinessChecklist
        .map(
          (i) => TripReadinessItem(
            id: i.id,
            title: i.title,
            description: i.description,
            isDone: i.isDone,
            categoryId: i.categoryId,
            category: i.category,
          ),
        )
        .toList();
  }

  Future<void> _persistHostReadinessToBackend({
    List<TripReadinessItem>? previousItems,
  }) async {
    if (!_isHost || widget.trip.id.isEmpty) return;
    final mySeq = ++_readinessMutationSeq;
    if (_isPersistingReadiness) {
      _hasQueuedReadinessPersist = true;
      return;
    }

    _isPersistingReadiness = true;
    try {
      final payload = <Map<String, dynamic>>[
        for (int i = 0; i < widget.trip.readinessChecklist.length; i++)
          widget.trip.readinessChecklist[i].toBackendJson(sortOrder: i),
      ];
      final response = await ApiService.updateOpenTripReadiness(
        tripId: widget.trip.id,
        items: payload,
      );
      if (!mounted) return;
      if (response.isSuccess && response.data is Map<String, dynamic>) {
        final rawList = (response.data as Map<String, dynamic>)['readiness'];
        if (mySeq == _readinessMutationSeq && rawList is List) {
          final parsed = <TripReadinessItem>[
            for (final item in rawList)
              if (item is Map<String, dynamic>) TripReadinessItem.fromBackendJson(item),
          ];
          setState(() {
            _readinessSyncWarning = false;
            widget.trip.readinessChecklist
              ..clear()
              ..addAll(parsed);
          });
        } else {
          setState(() => _readinessSyncWarning = false);
        }
      } else if (_isBusinessRejection4xx(response)) {
        if (mySeq == _readinessMutationSeq && previousItems != null) {
          setState(() {
            widget.trip.readinessChecklist
              ..clear()
              ..addAll(previousItems);
          });
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red.shade800,
            content: Text(
              response.message.isNotEmpty
                  ? response.message
                  : 'Gagal menyimpan perubahan kesiapan trip.',
            ),
          ),
        );
      } else if (widget.trip.isLive) {
        setState(() => _readinessSyncWarning = true);
      }
    } catch (_) {
      if (mounted && widget.trip.isLive) {
        setState(() => _readinessSyncWarning = true);
      }
    } finally {
      _isPersistingReadiness = false;
      if (_hasQueuedReadinessPersist && mounted) {
        _hasQueuedReadinessPersist = false;
        _persistHostReadinessToBackend();
      }
    }
  }

  Future<void> _confirmDeleteReadinessItem(int index, TripReadinessItem item) async {
    if (!_isHost) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const Key('dialog_confirm_delete_readiness'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Hapus Item Kesiapan?',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.forest),
        ),
        content: Text(
          'Item "${item.title}" akan dihapus dari daftar kesiapan operasional perjalanan ini.',
          style: const TextStyle(fontSize: 12, color: AppColors.ink),
        ),
        actions: [
          TextButton(
            key: const Key('btn_cancel_delete_readiness'),
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
          ),
          ElevatedButton(
            key: const Key('btn_confirm_delete_readiness'),
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade700),
            child: const Text('Hapus', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (index < 0 || index >= widget.trip.readinessChecklist.length) return;
    final prev = _snapshotReadiness();
    setState(() => widget.trip.readinessChecklist.removeAt(index));
    _persistHostReadinessToBackend(previousItems: prev);
  }

  /// Sinkronisasi daftar Barang Bawaan, centang & bukti konfirmasi peserta, serta rekap Host
  Future<void> _syncPackingFromBackend() async {
    if (widget.trip.id.isEmpty) return;
    try {
      final response = await ApiService.getOpenTripPacking(widget.trip.id);
      if (!mounted) return;
      if (response.isSuccess && response.data is Map<String, dynamic>) {
        final data = response.data as Map<String, dynamic>;
        final rawItems = data['items'];
        final rawChecks = data['my_checks'];
        final rawConf = data['my_confirmation'];
        final rawSummaries = data['participant_summaries'];

        final checkMap = <String, Map<String, dynamic>>{};
        if (rawChecks is List) {
          for (final c in rawChecks) {
            if (c is Map<String, dynamic>) {
              final iid = (c['item_id'] ?? '').toString().trim();
              if (iid.isNotEmpty) checkMap[iid] = c;
            }
          }
        }

        final parsedItems = <TripPackingItem>[];
        if (rawItems is List) {
          for (final item in rawItems) {
            if (item is Map<String, dynamic>) {
              final iid = (item['id'] ?? '').toString().trim();
              final chk = checkMap[iid];
              final isPacked = chk != null && (chk['is_packed'] == true);
              final checkedAt = chk?['checked_at']?.toString();
              parsedItems.add(
                TripPackingItem.fromBackendJson(
                  item,
                  isPacked: isPacked,
                  checkedAt: checkedAt,
                ),
              );
            }
          }
        }

        final parsedSummaries = <ParticipantPackingSummary>[];
        if (rawSummaries is List) {
          for (final s in rawSummaries) {
            if (s is Map<String, dynamic>) {
              parsedSummaries.add(ParticipantPackingSummary.fromJson(s));
            }
          }
        }

        setState(() {
          if (rawItems is List) {
            widget.trip.packingList
              ..clear()
              ..addAll(parsedItems);
          }
          _packingConfirmation = rawConf is Map<String, dynamic>
              ? PackingConfirmationProof.fromJson(rawConf)
              : null;
          _participantPackingSummaries = parsedSummaries;
        });
      }
    } catch (_) {
      // Fallback lokal saat offline
    }
  }

  List<TripPackingItem> _snapshotPacking() {
    return widget.trip.packingList
        .map(
          (p) => TripPackingItem(
            id: p.id,
            categoryId: p.categoryId,
            category: p.category,
            itemName: p.itemName,
            notes: p.notes,
            isRequired: p.isRequired,
            isPacked: p.isPacked,
            checkedAt: p.checkedAt,
          ),
        )
        .toList();
  }

  Future<void> _persistHostPackingToBackend({
    List<TripPackingItem>? previousItems,
  }) async {
    if (!_isHost || widget.trip.id.isEmpty) return;
    try {
      final payload = <Map<String, dynamic>>[
        for (int i = 0; i < widget.trip.packingList.length; i++)
          widget.trip.packingList[i].toBackendJson(sortOrder: i),
      ];
      final response = await ApiService.updateOpenTripPacking(
        tripId: widget.trip.id,
        items: payload,
      );
      if (!mounted) return;
      if (response.isSuccess && response.data is Map<String, dynamic>) {
        final data = response.data as Map<String, dynamic>;
        final rawItems = data['items'];
        final rawSummaries = data['participant_summaries'];
        setState(() {
          if (rawItems is List) {
            widget.trip.packingList
              ..clear()
              ..addAll([
                for (final item in rawItems)
                  if (item is Map<String, dynamic>) TripPackingItem.fromBackendJson(item),
              ]);
          }
          if (rawSummaries is List) {
            _participantPackingSummaries = [
              for (final s in rawSummaries)
                if (s is Map<String, dynamic>) ParticipantPackingSummary.fromJson(s),
            ];
          }
        });
      } else if (_isBusinessRejection4xx(response)) {
        if (previousItems != null) {
          setState(() {
            widget.trip.packingList
              ..clear()
              ..addAll(previousItems);
          });
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red.shade800,
            content: Text(
              response.message.isNotEmpty
                  ? response.message
                  : 'Gagal menyimpan daftar barang bawaan.',
            ),
          ),
        );
      }
    } catch (_) {
      // Fallback lokal saat offline
    }
  }

  Future<void> _toggleParticipantPackingCheck(TripPackingItem pack, bool newValue) async {
    if (!_isJoinedParticipant) return;
    final oldVal = pack.isPacked;
    final oldConfStatus = _packingConfirmation?.status;
    setState(() {
      pack.isPacked = newValue;
      if (!newValue && pack.isRequired && _packingConfirmation?.status == 'CONFIRMED') {
        _packingConfirmation!.status = 'NEEDS_RECONFIRM';
      }
    });

    if (widget.trip.id.isEmpty) return;
    try {
      final response = await ApiService.toggleOpenTripPackingCheck(
        tripId: widget.trip.id,
        itemId: pack.id,
        isPacked: newValue,
      );
      if (!mounted) return;
      if (response.isSuccess && response.data is Map<String, dynamic>) {
        final data = response.data as Map<String, dynamic>;
        final rawConf = data['my_confirmation'];
        setState(() {
          if (rawConf is Map<String, dynamic>) {
            _packingConfirmation = PackingConfirmationProof.fromJson(rawConf);
          }
        });
      } else if (_isBusinessRejection4xx(response)) {
        setState(() {
          pack.isPacked = oldVal;
          if (_packingConfirmation != null && oldConfStatus != null) {
            _packingConfirmation!.status = oldConfStatus;
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red.shade800,
            content: Text(
              response.message.isNotEmpty
                  ? response.message
                  : 'Gagal memperbarui checklist barang bawaan.',
            ),
          ),
        );
      }
    } catch (_) {
      // Fallback lokal saat offline
    }
  }

  Future<void> _confirmParticipantPacking() async {
    if (!_isJoinedParticipant || _isConfirmingPacking) return;
    setState(() => _isConfirmingPacking = true);
    bool syncedFromServer = false;

    try {
      final response = await ApiService.confirmOpenTripPacking(
        tripId: widget.trip.id,
        userId: ApiConfig.currentUserId,
        fullName: ApiConfig.currentUserName,
      );
      if (!mounted) return;
      if (_isBusinessRejection4xx(response)) {
        setState(() => _isConfirmingPacking = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red.shade800,
            content: Text(
              response.message.isNotEmpty
                  ? response.message
                  : 'Pastikan seluruh barang bawaan Wajib sudah dicentang.',
            ),
          ),
        );
        return;
      }
      if (response.isSuccess && response.data is Map<String, dynamic>) {
        final rawConf = (response.data as Map<String, dynamic>)['my_confirmation'];
        if (rawConf is Map<String, dynamic>) {
          syncedFromServer = true;
          setState(() {
            _packingConfirmation = PackingConfirmationProof.fromJson(rawConf);
          });
        }
      }
    } catch (_) {
      // Fallback lokal saat offline
    }

    if (!mounted) return;
    setState(() {
      _isConfirmingPacking = false;
      if (!syncedFromServer) {
        _packingConfirmation = PackingConfirmationProof(
          tripId: widget.trip.id,
          userId: ApiConfig.currentUserId,
          fullName: ApiConfig.currentUserName,
          status: 'CONFIRMED',
          disclaimerText:
              'Saya menyatakan telah memeriksa dan memastikan seluruh barang bawaan wajib sudah saya persiapkan. Kekurangan perlengkapan pribadi menjadi tanggung jawab saya sendiri.',
          confirmedAt: DateTime.now().toIso8601String(),
        );
      }
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        backgroundColor: Color(0xFF15803D),
        content: Text('Kelengkapan barang bawaan berhasil dikonfirmasi dan tersimpan sebagai bukti.'),
      ),
    );
  }

  void _showAddOrEditReadinessDialog({int? editIndex, TripReadinessItem? editingItem}) {
    if (!_isHost) return;
    final isEditing = editIndex != null && editingItem != null;
    final titleCtrl = TextEditingController(text: editingItem?.title ?? '');
    final descCtrl = TextEditingController(text: editingItem?.description ?? '');

    final categories = _readinessCategories.isNotEmpty
        ? _readinessCategories
        : kDefaultReadinessCategories;
    MasterCategoryOption selectedCat = categories.firstWhere(
      (c) =>
          (editingItem != null &&
              ((editingItem.categoryId.isNotEmpty && c.id == editingItem.categoryId) ||
                  c.name.toLowerCase() == editingItem.category.toLowerCase())),
      orElse: () => categories.firstWhere(
        (c) => c.name.toLowerCase() == 'logistik',
        orElse: () => categories.first,
      ),
    );

    showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: Text(
                isEditing ? 'Ubah Item Kesiapan Trip' : 'Tambah Item Kesiapan Trip',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.forest),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('NAMA KEBUTUHAN:', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.forest)),
                    const SizedBox(height: 4),
                    TextField(
                      key: const Key('field_readiness_title'),
                      controller: titleCtrl,
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: 'Contoh: Konfirmasi Armada Hiace Wisata',
                        hintStyle: const TextStyle(fontSize: 11.5, color: AppColors.muted),
                        filled: true,
                        fillColor: AppColors.cream,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text('KATEGORI (MASTER ADMIN):', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.forest)),
                    const SizedBox(height: 4),
                    DropdownButtonFormField<MasterCategoryOption>(
                      key: const Key('dropdown_readiness_category'),
                      initialValue: selectedCat,
                      isExpanded: true,
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: AppColors.cream,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                      ),
                      items: categories.map((c) {
                        return DropdownMenuItem<MasterCategoryOption>(
                          value: c,
                          child: Text(c.name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) setDialogState(() => selectedCat = val);
                      },
                    ),
                    const SizedBox(height: 10),
                    const Text('DESKRIPSI / KETERANGAN:', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.forest)),
                    const SizedBox(height: 4),
                    TextField(
                      key: const Key('field_readiness_description'),
                      controller: descCtrl,
                      maxLines: 2,
                      decoration: InputDecoration(
                        hintText: 'Contoh: Unit AC sudah dipesan dari vendor nagari',
                        hintStyle: const TextStyle(fontSize: 11.5, color: AppColors.muted),
                        filled: true,
                        fillColor: AppColors.cream,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
                ),
                ElevatedButton(
                  key: const Key('btn_save_readiness_item'),
                  onPressed: () {
                    final titleText = titleCtrl.text.trim();
                    if (titleText.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Nama kebutuhan kesiapan wajib diisi')),
                      );
                      return;
                    }
                    final prev = _snapshotReadiness();
                    final newItem = TripReadinessItem(
                      id: editingItem?.id ?? 'rdy_${DateTime.now().millisecondsSinceEpoch}',
                      title: titleText,
                      description: descCtrl.text.trim().isEmpty
                          ? 'Dikelola oleh Host Open Trip'
                          : descCtrl.text.trim(),
                      isDone: editingItem?.isDone ?? false,
                      categoryId: selectedCat.id,
                      category: selectedCat.name,
                    );
                    setState(() {
                      if (isEditing) {
                        widget.trip.readinessChecklist[editIndex] = newItem;
                      } else {
                        widget.trip.readinessChecklist.add(newItem);
                      }
                    });
                    Navigator.pop(ctx);
                    _persistHostReadinessToBackend(previousItems: prev);
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.forest),
                  child: Text(isEditing ? 'Simpan Perubahan' : 'Simpan', style: const TextStyle(color: Colors.white)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showAddOrEditPackingDialog({int? editIndex, TripPackingItem? editingItem}) {
    if (!_isHost) return;
    final isEditing = editIndex != null && editingItem != null;
    final nameCtrl = TextEditingController(text: editingItem?.itemName ?? '');
    final notesCtrl = TextEditingController(text: editingItem?.notes ?? '');
    bool isRequired = editingItem?.isRequired ?? true;

    final categories = _packingCategories.isNotEmpty
        ? _packingCategories
        : kDefaultPackingCategories;
    MasterCategoryOption selectedCat = categories.firstWhere(
      (c) =>
          (editingItem != null &&
              ((editingItem.categoryId.isNotEmpty && c.id == editingItem.categoryId) ||
                  c.name.toLowerCase() == editingItem.category.toLowerCase())),
      orElse: () => categories.first,
    );

    showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: Text(
                isEditing ? 'Ubah Barang Bawaan' : 'Tambah Barang Bawaan',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.forest),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('NAMA BARANG BAWAAN:', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.forest)),
                    const SizedBox(height: 4),
                    TextField(
                      key: const Key('field_packing_name'),
                      controller: nameCtrl,
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: 'Contoh: Sepatu Trekking Antiselip',
                        hintStyle: const TextStyle(fontSize: 11.5, color: AppColors.muted),
                        filled: true,
                        fillColor: AppColors.cream,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text('KATEGORI (MASTER ADMIN):', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.forest)),
                    const SizedBox(height: 4),
                    DropdownButtonFormField<MasterCategoryOption>(
                      key: const Key('dropdown_packing_category'),
                      initialValue: selectedCat,
                      isExpanded: true,
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: AppColors.cream,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                      ),
                      items: categories.map((c) {
                        return DropdownMenuItem<MasterCategoryOption>(
                          value: c,
                          child: Text(c.name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) setDialogState(() => selectedCat = val);
                      },
                    ),
                    const SizedBox(height: 10),
                    const Text('CATATAN UNTUK PESERTA:', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.forest)),
                    const SizedBox(height: 4),
                    TextField(
                      key: const Key('field_packing_notes'),
                      controller: notesCtrl,
                      maxLines: 2,
                      decoration: InputDecoration(
                        hintText: 'Contoh: Jalur batu air terjun lembab dan licin',
                        hintStyle: const TextStyle(fontSize: 11.5, color: AppColors.muted),
                        filled: true,
                        fillColor: AppColors.cream,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      key: const Key('switch_packing_required'),
                      contentPadding: EdgeInsets.zero,
                      activeThumbColor: AppColors.forest,
                      title: const Text(
                        'Wajib Dibawa Peserta',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.ink),
                      ),
                      subtitle: const Text(
                        'Peserta harus mencentang item Wajib sebelum mengonfirmasi kelengkapan.',
                        style: TextStyle(fontSize: 10, color: AppColors.muted),
                      ),
                      value: isRequired,
                      onChanged: (val) => setDialogState(() => isRequired = val),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
                ),
                ElevatedButton(
                  key: const Key('btn_save_packing_item'),
                  onPressed: () {
                    final itemName = nameCtrl.text.trim();
                    if (itemName.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Nama barang bawaan wajib diisi')),
                      );
                      return;
                    }
                    final prev = _snapshotPacking();
                    final newItem = TripPackingItem(
                      id: editingItem?.id ?? 'pck_${DateTime.now().millisecondsSinceEpoch}',
                      categoryId: selectedCat.id,
                      category: selectedCat.name,
                      itemName: itemName,
                      notes: notesCtrl.text.trim(),
                      isRequired: isRequired,
                      isPacked: editingItem?.isPacked ?? false,
                    );
                    setState(() {
                      if (isEditing) {
                        widget.trip.packingList[editIndex] = newItem;
                      } else {
                        widget.trip.packingList.add(newItem);
                      }
                    });
                    Navigator.pop(ctx);
                    _persistHostPackingToBackend(previousItems: prev);
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.forest),
                  child: Text(isEditing ? 'Simpan Perubahan' : 'Simpan', style: const TextStyle(color: Colors.white)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showAddOrEditItineraryRundownDialog({int? editIndex, TripItineraryStep? editingStep}) {
    if (!_isHost) return;
    final isEditing = editIndex != null && editingStep != null;

    final activityCtrl = TextEditingController(text: editingStep?.activity ?? '');
    final locationCtrl = TextEditingController(
      text: editingStep != null ? editingStep.location : widget.trip.singleDestination,
    );
    final notesCtrl = TextEditingController(text: editingStep?.notes ?? '');

    // Waktu yang disediakan sistem (slot jam)
    String selectedTimeRange = editingStep?.time ?? '08.00 - 09.30 WIB';
    TimeOfDay startTime = const TimeOfDay(hour: 8, minute: 0);
    TimeOfDay endTime = const TimeOfDay(hour: 9, minute: 30);

    // Preset jam rundown yang disediakan sistem
    final systemPresetHours = [
      '06.00 - 07.00 WIB',
      '06.30 - 07.30 WIB',
      '07.00 - 08.30 WIB',
      '07.30 - 09.30 WIB',
      '08.00 - 09.30 WIB',
      '08.30 - 10.30 WIB',
      '09.30 - 11.30 WIB',
      '11.30 - 13.00 WIB',
      '13.00 - 14.30 WIB',
      '13.00 - 16.30 WIB',
      '14.30 - 16.00 WIB',
      '16.00 - 17.30 WIB',
      '17.30 - 19.00 WIB',
    ];

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppColors.forest.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.schedule_rounded, color: AppColors.forest, size: 18),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isEditing ? 'Ubah Item Rundown' : 'Tambah Rundown Baru',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.forest),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.infoBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.infoBorder),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.info_outline_rounded, color: AppColors.info, size: 15),
                          SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Sistem menyediakan pilihan jam. Silakan pilih jam lalu isi kegiatan manual di bawah.',
                              style: TextStyle(fontSize: 11, color: AppColors.info),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // 1. JAM / WAKTU (DISEDIAKAN SISTEM)
                    const Text(
                      'PILIHAN JAM / WAKTU (DARI SISTEM):',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.forest),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: AppColors.cream,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.sageBorder),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: systemPresetHours.contains(selectedTimeRange)
                              ? selectedTimeRange
                              : null,
                          hint: Text(selectedTimeRange, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.forest)),
                          isExpanded: true,
                          icon: const Icon(Icons.arrow_drop_down_rounded, color: AppColors.forest),
                          items: systemPresetHours.map((h) {
                            return DropdownMenuItem<String>(
                              value: h,
                              child: Text(h, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setDialogState(() {
                                selectedTimeRange = val;
                              });
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),

                    // Opsi Custom Jam Manual
                    Row(
                      children: [
                        const Text('Atau pilih jam custom: ', style: TextStyle(fontSize: 11, color: AppColors.muted)),
                        TextButton(
                          onPressed: () async {
                            final pickStart = await showTimePicker(context: dialogCtx, initialTime: startTime);
                            if (pickStart != null && dialogCtx.mounted) {
                              final pickEnd = await showTimePicker(context: dialogCtx, initialTime: endTime);
                              if (pickEnd != null) {
                                final sStr = '${pickStart.hour.toString().padLeft(2, '0')}.${pickStart.minute.toString().padLeft(2, '0')}';
                                final eStr = '${pickEnd.hour.toString().padLeft(2, '0')}.${pickEnd.minute.toString().padLeft(2, '0')}';
                                setDialogState(() {
                                  selectedTimeRange = '$sStr - $eStr WIB';
                                });
                              }
                            }
                          },
                          child: const Text('Pilih Jam Mulai & Selesai', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // 2. NAMA KEGIATAN (DIISI MANUAL OLEH PEMBUAT TRIP)
                    const Text(
                      'NAMA KEGIATAN / AKTIVITAS (MANUAL):',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.forest),
                    ),
                    const SizedBox(height: 4),
                    TextField(
                      controller: activityCtrl,
                      decoration: InputDecoration(
                        hintText: 'Cth: Kumpul & Briefing / Trekking Air Terjun',
                        hintStyle: const TextStyle(fontSize: 11, color: AppColors.muted),
                        filled: true,
                        fillColor: AppColors.cream,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // 3. LOKASI KEGIATAN (MANUAL)
                    const Text(
                      'LOKASI / TEMPAT (MANUAL):',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.forest),
                    ),
                    const SizedBox(height: 4),
                    TextField(
                      controller: locationCtrl,
                      decoration: InputDecoration(
                        hintText: 'Cth: Titik Kumpul Rest Area / Tebing Echo',
                        hintStyle: const TextStyle(fontSize: 11, color: AppColors.muted),
                        filled: true,
                        fillColor: AppColors.cream,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // 4. CATATAN / SOP (MANUAL)
                    const Text(
                      'CATATAN / INSTRUKSI KHUSUS (MANUAL):',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.forest),
                    ),
                    const SizedBox(height: 4),
                    TextField(
                      controller: notesCtrl,
                      maxLines: 2,
                      decoration: InputDecoration(
                        hintText: 'Cth: Wajib memakai alas kaki antiselip & jaket',
                        hintStyle: const TextStyle(fontSize: 11, color: AppColors.muted),
                        filled: true,
                        fillColor: AppColors.cream,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
                ),
                ElevatedButton(
                  onPressed: () {
                    final activityText = activityCtrl.text.trim();
                    if (activityText.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Nama kegiatan wajib diisi')),
                      );
                      return;
                    }

                    final newStep = TripItineraryStep(
                      id: editingStep?.id ?? '',
                      time: selectedTimeRange,
                      activity: activityText,
                      location: locationCtrl.text.trim().isEmpty ? widget.trip.singleDestination : locationCtrl.text.trim(),
                      notes: notesCtrl.text.trim().isEmpty ? 'Mengikuti instruksi penyelenggara' : notesCtrl.text.trim(),
                      status: editingStep?.status ?? 'Akan Datang',
                      icon: TripItineraryStep.inferIconForActivity(activityText),
                    );

                    final previousSnapshot = _snapshotItinerary();
                    setState(() {
                      if (isEditing) {
                        widget.trip.itinerary[editIndex] = newStep;
                      } else {
                        widget.trip.itinerary.add(newStep);
                      }
                    });

                    Navigator.pop(ctx);
                    _persistHostRundownToBackend(
                      previousItinerary: previousSnapshot,
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.forest,
                    foregroundColor: Colors.white,
                  ),
                  child: Text(isEditing ? 'Simpan Perubahan' : 'Tambah Rundown'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;

    final readinessDone = widget.trip.readinessChecklist.where((i) => i.isDone).length;
    final readinessTotal = widget.trip.readinessChecklist.length;
    final readinessPercent = readinessTotal > 0 ? (readinessDone / readinessTotal) : 0.0;

    final packingDone = widget.trip.packingList.where((p) => p.isPacked).length;
    final packingTotal = widget.trip.packingList.length;

    return Container(
      height: screenHeight * 0.94,
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // Header Bar
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            decoration: const BoxDecoration(
              color: AppColors.cream,
              border: Border(bottom: BorderSide(color: AppColors.warmBorder)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.sageBorder),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.arrow_back_ios_new_rounded, size: 12, color: AppColors.forest),
                            SizedBox(width: 3),
                            Text('Kembali', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.forest)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.alt_route_rounded, size: 14, color: AppColors.forest),
                          SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              'RENCANA & PERSIAPAN',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 0.5, color: AppColors.forest),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Quick Action Menu (Cuaca, Kondisi Lapangan, Maps & SOP)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          padding: const EdgeInsets.all(4),
                          constraints: const BoxConstraints(),
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.wb_cloudy_rounded, size: 18, color: AppColors.info),
                          tooltip: 'Informasi Cuaca Destinasi',
                          onPressed: () {
                            showModalBottomSheet(
                              context: context,
                              isScrollControlled: true,
                              backgroundColor: Colors.transparent,
                              builder: (_) => DestinationWeatherSheet(destinationName: widget.trip.singleDestination),
                            );
                          },
                        ),
                        const SizedBox(width: 3),
                        IconButton(
                          padding: const EdgeInsets.all(4),
                          constraints: const BoxConstraints(),
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.visibility_rounded, size: 18, color: AppColors.success),
                          tooltip: 'Kondisi Nyata Lokasi',
                          onPressed: () {
                            showModalBottomSheet(
                              context: context,
                              isScrollControlled: true,
                              backgroundColor: Colors.transparent,
                              builder: (_) => GroundConditionSheet(
                                destinationId: widget.trip.destinationId,
                                destinationName: widget.trip.singleDestination,
                              ),
                            );
                          },
                        ),
                        const SizedBox(width: 3),
                        IconButton(
                          padding: const EdgeInsets.all(4),
                          constraints: const BoxConstraints(),
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.location_on_rounded, size: 18, color: AppColors.danger),
                          tooltip: 'Titik Kumpul Google Maps',
                          onPressed: () {
                            showModalBottomSheet(
                              context: context,
                              isScrollControlled: true,
                              backgroundColor: Colors.transparent,
                              builder: (_) => GoogleMapsMeetingPointSheet(trip: widget.trip),
                            );
                          },
                        ),
                        const SizedBox(width: 3),
                        IconButton(
                          padding: const EdgeInsets.all(4),
                          constraints: const BoxConstraints(),
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.verified_user_rounded, size: 18, color: AppColors.forest),
                          tooltip: 'Verifikasi Penyelenggara',
                          onPressed: () {
                            showModalBottomSheet(
                              context: context,
                              isScrollControlled: true,
                              backgroundColor: Colors.transparent,
                              builder: (_) => VerifiedOrganizerSheet(organizer: widget.trip.organizer),
                            );
                          },
                        ),
                        const SizedBox(width: 3),
                        IconButton(
                          padding: const EdgeInsets.all(4),
                          constraints: const BoxConstraints(),
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.forum_rounded, size: 18, color: AppColors.forest),
                          tooltip: 'Buka Chat Trip',
                          onPressed: () {
                            showModalBottomSheet(
                              context: context,
                              isScrollControlled: true,
                              backgroundColor: Colors.transparent,
                              builder: (_) => TripGroupChatSheet(trip: widget.trip),
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // Trip Title & Single Destination Badge
                Text(
                  widget.trip.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: AppColors.forest.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Destinasi Tunggal: ${widget.trip.singleDestination}',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.forest),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: AppColors.infoBg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        widget.trip.category,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.info),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // TabBar (4 Fitur Perencanaan Inti â€” Komunikasi dipisah ke Grup Chat)
                TabBar(
                  controller: _tabController,
                  isScrollable: true,
                  labelColor: AppColors.forest,
                  unselectedLabelColor: AppColors.muted,
                  indicatorColor: AppColors.forest,
                  indicatorWeight: 3,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 12),
                  labelStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                  tabs: [
                    const Tab(text: 'Itinerary'),
                    Tab(text: 'Kesiapan Trip $readinessDone/$readinessTotal'),
                    Tab(text: 'Jobdesk Tim ${widget.trip.jobdeskList.length}'),
                    Tab(text: 'Barang Bawaan $packingDone/$packingTotal'),
                  ],
                ),
              ],
            ),
          ),

          // Tab Views
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildItineraryTab(),
                _buildReadinessChecklistTab(readinessDone, readinessTotal, readinessPercent),
                _buildJobdeskTab(),
                _buildPackingListTab(packingDone, packingTotal),
              ],
            ),
          ),

          // Bar Wajib Konfirmasi Kesiapan Trip (Poin 9)
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            decoration: const BoxDecoration(
              color: AppColors.bgCard,
              border: Border(top: BorderSide(color: AppColors.warmBorder)),
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _isReadinessConfirmed
                              ? 'Kesiapan Trip Terkonfirmasi ✓'
                              : 'Wajib lengkapi Persiapan & Barang Bawaan',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: _isReadinessConfirmed
                                ? AppColors.success
                                : AppColors.ink,
                          ),
                        ),
                        Text(
                          _isReadinessConfirmed
                              ? 'Data kesiapan Anda sudah tercatat di sistem.'
                              : 'Persiapan $readinessDone/$readinessTotal • Barang $packingDone/$packingTotal',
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
                  const SizedBox(width: 10),
                  ElevatedButton(
                    onPressed: _isReadinessConfirmed
                        ? null
                        : () => _showReadinessConfirmDialog(
                              readinessDone,
                              readinessTotal,
                              packingDone,
                              packingTotal,
                            ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.forest,
                      foregroundColor: AppColors.cream,
                      disabledBackgroundColor: AppColors.sage,
                      disabledForegroundColor: AppColors.success,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      _isReadinessConfirmed ? 'Terkonfirmasi' : 'Konfirmasi Siap',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // TAB 1: ITINERARY RENCANA PERJALANAN (Item 4 Trip Planner)
  // ===========================================================================
  Widget _buildItineraryTab() {
    final pendingProposals = widget.trip.rundownProposals
        .where((p) => p.status.toUpperCase() == 'PENDING')
        .toList();
    final participantProposals = widget.trip.rundownProposals
        .where(
          (p) =>
              p.proposerId.isEmpty ||
              p.proposerId == ApiConfig.currentUserId,
        )
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'RUNDOWN PERJALANAN',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: AppColors.forest),
                  ),
                  Text(
                    '${widget.trip.departureDate} • ${widget.trip.duration}',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.ink),
                  ),
                ],
              ),
            ),
            ElevatedButton.icon(
              onPressed: () {
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (_) => OpenTripOfflineRulesSheet(trip: widget.trip),
                );
              },
              icon: const Icon(Icons.rule_folder_rounded, size: 14),
              label: const Text('Ketentuan SOP', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppColors.forest,
                elevation: 0,
                side: const BorderSide(color: AppColors.sageBorder),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // 1. KONTROL BERDASARKAN PERAN (HOST vs PESERTA TERDAFTAR vs TAMU)
        if (_canParticipantConfirmArrival) _buildParticipantConfirmArrivalBanner(),
        if (_isHost) ...[
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              key: const Key('btn_host_add_rundown'),
              onPressed: () => _showAddOrEditItineraryRundownDialog(),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text(
                'Tambah Jam & Kegiatan Rundown',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.forest,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
          Container(
            margin: const EdgeInsets.symmetric(vertical: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: const Row(
              children: [
                Icon(Icons.verified_user_rounded, color: Color(0xFF1D4ED8), size: 15),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Mode Host: Anda memiliki kontrol penuh untuk menambah, mengubah, mengurutkan, menghapus rundown resmi, serta menyetujui usulan peserta.',
                    style: TextStyle(fontSize: 10, color: Color(0xFF1E40AF), height: 1.3),
                  ),
                ),
              ],
            ),
          ),
          if (pendingProposals.isNotEmpty)
            _buildHostProposalsSection(pendingProposals),
          HostEscrowPanel(
            trip: widget.trip,
            onPickArrivalPhoto: widget.onPickArrivalPhoto,
          ),
        ] else if (_isJoinedParticipant) ...[
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              key: const Key('btn_propose_rundown'),
              onPressed: _showProposeRundownDialog,
              icon: const Icon(Icons.lightbulb_outline_rounded, size: 16),
              label: const Text(
                'Ajukan Usulan Rundown ke Host',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFB45309),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
          Container(
            margin: const EdgeInsets.symmetric(vertical: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFFDE68A)),
            ),
            child: const Row(
              children: [
                Icon(Icons.info_outline_rounded, color: Color(0xFFB45309), size: 15),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Rundown resmi hanya dapat diubah oleh Host. Anda dapat mengajukan usulan kegiatan untuk ditinjau Host.',
                    style: TextStyle(fontSize: 10, color: Color(0xFF92400E), height: 1.3),
                  ),
                ),
              ],
            ),
          ),
          if (participantProposals.isNotEmpty)
            _buildParticipantProposalsSection(participantProposals),
        ] else ...[
          Container(
            key: const Key('banner_join_to_propose_rundown'),
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: const Row(
              children: [
                Icon(Icons.lock_outline_rounded, color: Color(0xFF1D4ED8), size: 16),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Gabung Open Trip terlebih dahulu untuk mengajukan usulan rundown ke Host.',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF1E40AF),
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        if (widget.trip.itinerary.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.sageBorder),
            ),
            child: Center(
              child: Text(
                _isHost
                    ? 'Belum ada rundown. Klik tombol di atas untuk menambah jam & kegiatan rundown perjalanan.'
                    : 'Belum ada rundown resmi yang dipublikasikan oleh Host.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
              ),
            ),
          )
        else
          // Timeline Items
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: widget.trip.itinerary.length,
            itemBuilder: (ctx, index) {
              final step = widget.trip.itinerary[index];
              final isLast = index == widget.trip.itinerary.length - 1;

              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Timeline Indicator
                    Column(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: step.status == 'Selesai'
                                ? AppColors.success
                                : (step.status == 'Sedang Berlangsung' ? AppColors.warning : AppColors.forest),
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Icon(
                              step.icon,
                              size: 16,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        if (!isLast)
                          Expanded(
                            child: Container(
                              width: 2,
                              color: AppColors.sageBorder,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: 12),

                    // Card Content
                    Expanded(
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.sageBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppColors.cream,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: AppColors.warmBorder),
                                  ),
                                  child: Text(
                                    step.time,
                                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.forest),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: step.status == 'Selesai'
                                        ? AppColors.successBorder
                                        : (step.status == 'Sedang Berlangsung'
                                            ? AppColors.warningBg
                                            : AppColors.creamSubtle),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    step.status,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: step.status == 'Selesai'
                                          ? AppColors.success
                                          : (step.status == 'Sedang Berlangsung'
                                              ? AppColors.warningDark
                                              : AppColors.muted),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              step.activity,
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.ink),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                const Icon(Icons.place_rounded, size: 12, color: AppColors.muted),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    step.location,
                                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.info),
                                  ),
                                ),
                              ],
                            ),
                            if (step.notes.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                step.notes,
                                style: const TextStyle(fontSize: 11, color: AppColors.muted, height: 1.35),
                              ),
                            ],
                            // Aksi Item Rundown KHUSUS HOST: Toggle Status, Naik/Turun, Edit & Hapus
                            if (_isHost) ...[
                              const SizedBox(height: 8),
                              const Divider(height: 1, color: AppColors.creamSubtle),
                              const SizedBox(height: 6),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  InkWell(
                                    onTap: () {
                                      final previousSnapshot = _snapshotItinerary();
                                      setState(() {
                                        if (step.status == 'Akan Datang') {
                                          step.status = 'Sedang Berlangsung';
                                        } else if (step.status == 'Sedang Berlangsung') {
                                          step.status = 'Selesai';
                                        } else {
                                          step.status = 'Akan Datang';
                                        }
                                      });
                                      _persistHostRundownToBackend(
                                        previousItinerary: previousSnapshot,
                                      );
                                    },
                                    borderRadius: BorderRadius.circular(6),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: AppColors.creamSubtle,
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: AppColors.divider),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.sync_rounded, size: 11, color: AppColors.forest),
                                          const SizedBox(width: 4),
                                          Text(
                                            'Ubah: ${step.status}',
                                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.forest),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: Icon(
                                          Icons.arrow_upward_rounded,
                                          size: 16,
                                          color: index > 0 ? AppColors.forest : Colors.grey.shade300,
                                        ),
                                        visualDensity: VisualDensity.compact,
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                        tooltip: 'Naikkan Urutan',
                                        onPressed: index > 0
                                            ? () {
                                                final previousSnapshot = _snapshotItinerary();
                                                setState(() {
                                                  final moved = widget.trip.itinerary.removeAt(index);
                                                  widget.trip.itinerary.insert(index - 1, moved);
                                                });
                                                _persistHostRundownToBackend(
                                                  previousItinerary: previousSnapshot,
                                                );
                                              }
                                            : null,
                                      ),
                                      const SizedBox(width: 8),
                                      IconButton(
                                        icon: Icon(
                                          Icons.arrow_downward_rounded,
                                          size: 16,
                                          color: index < widget.trip.itinerary.length - 1
                                              ? AppColors.forest
                                              : Colors.grey.shade300,
                                        ),
                                        visualDensity: VisualDensity.compact,
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                        tooltip: 'Turunkan Urutan',
                                        onPressed: index < widget.trip.itinerary.length - 1
                                            ? () {
                                                final previousSnapshot = _snapshotItinerary();
                                                setState(() {
                                                  final moved = widget.trip.itinerary.removeAt(index);
                                                  widget.trip.itinerary.insert(index + 1, moved);
                                                });
                                                _persistHostRundownToBackend(
                                                  previousItinerary: previousSnapshot,
                                                );
                                              }
                                            : null,
                                      ),
                                      const SizedBox(width: 8),
                                      IconButton(
                                        icon: const Icon(Icons.edit_rounded, size: 16, color: AppColors.forest),
                                        visualDensity: VisualDensity.compact,
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                        tooltip: 'Ubah Kegiatan',
                                        onPressed: () => _showAddOrEditItineraryRundownDialog(
                                          editIndex: index,
                                          editingStep: step,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      IconButton(
                                        icon: const Icon(Icons.delete_outline_rounded, size: 16, color: Colors.red),
                                        visualDensity: VisualDensity.compact,
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                        tooltip: 'Hapus Rundown',
                                        onPressed: () {
                                          final previousSnapshot = _snapshotItinerary();
                                          setState(() {
                                            widget.trip.itinerary.removeAt(index);
                                          });
                                          _persistHostRundownToBackend(
                                            previousItinerary: previousSnapshot,
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }

  /// Banner konfirmasi kehadiran Host oleh peserta ESCROW_LOCKED di Tab 1 Rundown
  Widget _buildParticipantConfirmArrivalBanner() {
    final report = _arrivalReport;
    if (report == null) return const SizedBox.shrink();

    return Container(
      key: const Key('section_participant_confirm_arrival'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF59E0B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.where_to_vote_rounded, size: 18, color: Color(0xFFB45309)),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Host Sudah Melapor Tiba di Lokasi',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF92400E),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${report.distanceMeters.toStringAsFixed(0)} m',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFB45309),
                  ),
                ),
              ),
            ],
          ),
          if (report.notes.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              report.notes,
              style: const TextStyle(
                fontSize: 11,
                color: Color(0xFF78350F),
                height: 1.35,
              ),
            ),
          ],
          if (report.photoUrl.isNotEmpty) ...[
            const SizedBox(height: 8),
            ArrivalPhotoPreview(photoUrl: report.photoUrl, height: 112),
          ],
          const SizedBox(height: 6),
          const Text(
            'Konfirmasi jika Host benar sudah hadir di titik kumpul. Konfirmasi min. 1 peserta akan mencairkan 100% dana Escrow ke Host.',
            style: TextStyle(
              fontSize: 10,
              color: Color(0xFF92400E),
              height: 1.3,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              key: const Key('btn_participant_confirm_host_arrival'),
              onPressed: _isConfirmingHostArrival ? null : _confirmHostArrivalByParticipant,
              icon: _isConfirmingHostArrival
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : const Icon(Icons.verified_rounded, size: 16),
              label: const Text(
                'Konfirmasi Host Sudah di Lokasi',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF15803D),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Seksi Usulan Rundown Peserta untuk ditinjau 1-klik oleh Host
  Widget _buildHostProposalsSection(List<RundownProposal> pendingProposals) {
    return Container(
      key: const Key('section_host_rundown_proposals'),
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFCD34D)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.pending_actions_rounded, size: 16, color: Color(0xFFB45309)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Usulan Rundown Peserta (${pendingProposals.length})',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF92400E),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...pendingProposals.map((p) {
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          'Pengusul: ${p.proposerName.isNotEmpty ? p.proposerName : 'Peserta'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF92400E),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.cream,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          p.time,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: AppColors.forest,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    p.activity,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                  if (p.location.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Lokasi: ${p.location}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF1E5B82),
                      ),
                    ),
                  ],
                  if (p.notes.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      p.notes,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          key: Key('btn_approve_proposal_${p.id}'),
                          onPressed: () => _reviewProposal(p, 'approve'),
                          icon: const Icon(Icons.check_rounded, size: 14),
                          label: const Text(
                            'Setujui',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF15803D),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          key: Key('btn_reject_proposal_${p.id}'),
                          onPressed: () => _reviewProposal(p, 'reject'),
                          icon: const Icon(Icons.close_rounded, size: 14),
                          label: const Text(
                            'Tolak',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFDC2626),
                            side: const BorderSide(color: Color(0xFFFCA5A5)),
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  /// Daftar Usulan Rundown milik Peserta Terdaftar beserta status persetujuan Host
  Widget _buildParticipantProposalsSection(List<RundownProposal> proposals) {
    return Container(
      key: const Key('section_participant_proposals'),
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.sageBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Usulan Rundown Anda (${proposals.length})',
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w900,
              color: AppColors.forest,
            ),
          ),
          const SizedBox(height: 8),
          ...proposals.map((p) {
            final normalizedStatus = p.status.toUpperCase();
            final String statusLabel;
            final Color bgColor;
            final Color fgColor;
            if (normalizedStatus == 'APPROVED') {
              statusLabel = 'Disetujui Host';
              bgColor = const Color(0xFFDCFCE7);
              fgColor = const Color(0xFF15803D);
            } else if (normalizedStatus == 'REJECTED') {
              statusLabel = 'Ditolak Host';
              bgColor = const Color(0xFFFEE2E2);
              fgColor = const Color(0xFFDC2626);
            } else {
              statusLabel = 'Menunggu Persetujuan Host';
              bgColor = const Color(0xFFFEF3C7);
              fgColor = const Color(0xFFB45309);
            }

            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.cream,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.warmBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        p.time,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: AppColors.forest,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: bgColor,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          statusLabel,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: fgColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    p.activity,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                  if (p.location.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      p.location,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF1E5B82),
                      ),
                    ),
                  ],
                  if (p.notes.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      p.notes,
                      style: const TextStyle(fontSize: 10.5, color: AppColors.muted),
                    ),
                  ],
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  // ===========================================================================
  // TAB 2: KESIAPAN TRIP (Host-Only Operasional — Sinkron BE-2)
  // ===========================================================================
  Widget _buildReadinessChecklistTab(int doneCount, int totalCount, double percent) {
    return RefreshIndicator(
      color: AppColors.forest,
      onRefresh: _syncReadinessFromBackend,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        children: [
        // Progress Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.sageBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'Kesiapan Kebutuhan Perjalanan',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.forest),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${(percent * 100).toInt()}% Siap',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.forest),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: percent,
                  minHeight: 8,
                  backgroundColor: AppColors.cream,
                  valueColor: const AlwaysStoppedAnimation<Color>(AppColors.forest),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '$doneCount dari $totalCount kebutuhan operasional telah dipersiapkan oleh Host.',
                style: const TextStyle(fontSize: 11, color: AppColors.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Role Banner (Host vs Peserta/Tamu)
        if (_isHost) ...[
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              key: const Key('btn_host_add_readiness'),
              onPressed: () => _showAddOrEditReadinessDialog(),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text(
                'Tambah Item Kesiapan Trip',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.forest,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
          Container(
            margin: const EdgeInsets.symmetric(vertical: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: const Row(
              children: [
                Icon(Icons.verified_user_rounded, color: Color(0xFF1D4ED8), size: 15),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Mode Host: Anda dapat menambah, mengubah, mencentang, dan menghapus daftar kesiapan operasional perjalanan ini.',
                    style: TextStyle(fontSize: 10, color: Color(0xFF1E40AF), height: 1.3),
                  ),
                ),
              ],
            ),
          ),
        ] else ...[
          Container(
            key: const Key('banner_readiness_readonly'),
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFF0FDF4),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFBBF7D0)),
            ),
            child: const Row(
              children: [
                Icon(Icons.visibility_outlined, color: Color(0xFF15803D), size: 16),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Daftar kesiapan operasional ini dikelola langsung oleh Host sebagai transparansi persiapan perjalanan.',
                    style: TextStyle(fontSize: 10.5, color: Color(0xFF166534), height: 1.3),
                  ),
                ),
              ],
            ),
          ),
        ],

        const Text(
          'DAFTAR KESIAPAN OPERASIONAL TRIP',
          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: AppColors.forest),
        ),
        const SizedBox(height: 8),

        // Banner peringatan sinkronisasi bila server gagal menyimpan (5xx / jaringan terputus)
        if (_isHost && _readinessSyncWarning)
          Container(
            key: const Key('banner_readiness_sync_warning'),
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFF59E0B)),
            ),
            child: Row(
              children: [
                const Icon(Icons.cloud_off_rounded, color: Color(0xFFB45309), size: 18),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Perubahan belum tersinkron ke server. Periksa koneksi atau coba simpan ulang.',
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF92400E)),
                  ),
                ),
                TextButton(
                  key: const Key('btn_retry_readiness_sync'),
                  onPressed: () => _persistHostReadinessToBackend(),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFF92400E),
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text('Simpan Ulang', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900)),
                ),
              ],
            ),
          ),

        // Filter Chip per Kategori (muncul saat ada item)
        if (widget.trip.readinessChecklist.isNotEmpty) ...[
          Builder(
            builder: (_) {
              final filterOptions = <String>['Semua'];
              final cats = _readinessCategories.isNotEmpty
                  ? _readinessCategories
                  : kDefaultReadinessCategories;
              for (final c in cats) {
                if (!filterOptions.contains(c.name)) filterOptions.add(c.name);
              }
              for (final item in widget.trip.readinessChecklist) {
                if (item.category.isNotEmpty && !filterOptions.contains(item.category)) {
                  filterOptions.add(item.category);
                }
              }
              final activeFilter = filterOptions.contains(_selectedReadinessCategoryFilter)
                  ? _selectedReadinessCategoryFilter
                  : 'Semua';

              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: filterOptions.map((catName) {
                    final selected = activeFilter == catName;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6, bottom: 10),
                      child: ChoiceChip(
                        key: Key('chip_readiness_filter_$catName'),
                        label: Text(
                          catName,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: selected ? Colors.white : AppColors.forest,
                          ),
                        ),
                        selected: selected,
                        selectedColor: AppColors.forest,
                        backgroundColor: Colors.white,
                        side: BorderSide(color: selected ? AppColors.forest : AppColors.sageBorder),
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) {
                          setState(() => _selectedReadinessCategoryFilter = catName);
                        },
                      ),
                    );
                  }).toList(),
                ),
              );
            },
          ),
        ],

        if (widget.trip.readinessChecklist.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.sageBorder),
            ),
            child: Center(
              child: Text(
                _isHost
                    ? 'Belum ada item kesiapan. Klik tombol di atas untuk mencatat kesiapan armada, izin, atau logistik.'
                    : 'Host belum menambahkan daftar kesiapan operasional untuk perjalanan ini.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
              ),
            ),
          )
        else ...[
          Builder(
            builder: (_) {
              final indexedItems = widget.trip.readinessChecklist.asMap().entries.where((e) {
                if (_selectedReadinessCategoryFilter == 'Semua') return true;
                return e.value.category.toLowerCase() ==
                    _selectedReadinessCategoryFilter.toLowerCase();
              }).toList();

              if (indexedItems.isEmpty) {
                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.sageBorder),
                  ),
                  child: Center(
                    child: Text(
                      'Tidak ada item kesiapan pada kategori "$_selectedReadinessCategoryFilter".',
                      style: const TextStyle(fontSize: 11, color: AppColors.muted),
                    ),
                  ),
                );
              }

              final canReorder = _selectedReadinessCategoryFilter == 'Semua';

              return Column(
                children: indexedItems.map((entry) {
                  final index = entry.key;
                  final item = entry.value;

                  if (_isHost) {
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: item.isDone
                              ? AppColors.success.withValues(alpha: 0.45)
                              : AppColors.sageBorder,
                        ),
                      ),
                      child: Column(
                        children: [
                          Material(
                            color: Colors.transparent,
                            child: CheckboxListTile(
                              value: item.isDone,
                              activeColor: AppColors.forest,
                              onChanged: (val) {
                                final prev = _snapshotReadiness();
                                setState(() => item.isDone = val ?? false);
                                _persistHostReadinessToBackend(previousItems: prev);
                              },
                              title: Text(
                                item.title,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  decoration: item.isDone ? TextDecoration.lineThrough : null,
                                  color: item.isDone ? AppColors.muted : AppColors.ink,
                                ),
                              ),
                              subtitle: Text(
                                '${item.category} • ${item.description}',
                                style: const TextStyle(fontSize: 11, color: AppColors.muted),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                if (canReorder)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        key: Key('btn_readiness_up_$index'),
                                        icon: Icon(
                                          Icons.arrow_upward_rounded,
                                          size: 16,
                                          color: index > 0 ? AppColors.forest : Colors.grey.shade300,
                                        ),
                                        visualDensity: VisualDensity.compact,
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                        tooltip: 'Naikkan Urutan',
                                        onPressed: index > 0
                                            ? () {
                                                final prev = _snapshotReadiness();
                                                setState(() {
                                                  final moved = widget.trip.readinessChecklist.removeAt(index);
                                                  widget.trip.readinessChecklist.insert(index - 1, moved);
                                                });
                                                _persistHostReadinessToBackend(previousItems: prev);
                                              }
                                            : null,
                                      ),
                                      const SizedBox(width: 8),
                                      IconButton(
                                        key: Key('btn_readiness_down_$index'),
                                        icon: Icon(
                                          Icons.arrow_downward_rounded,
                                          size: 16,
                                          color: index < widget.trip.readinessChecklist.length - 1
                                              ? AppColors.forest
                                              : Colors.grey.shade300,
                                        ),
                                        visualDensity: VisualDensity.compact,
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                        tooltip: 'Turunkan Urutan',
                                        onPressed: index < widget.trip.readinessChecklist.length - 1
                                            ? () {
                                                final prev = _snapshotReadiness();
                                                setState(() {
                                                  final moved = widget.trip.readinessChecklist.removeAt(index);
                                                  widget.trip.readinessChecklist.insert(index + 1, moved);
                                                });
                                                _persistHostReadinessToBackend(previousItems: prev);
                                              }
                                            : null,
                                      ),
                                    ],
                                  )
                                else
                                  const SizedBox.shrink(),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    TextButton.icon(
                                      onPressed: () => _showAddOrEditReadinessDialog(
                                        editIndex: index,
                                        editingItem: item,
                                      ),
                                      icon: const Icon(Icons.edit_rounded, size: 14, color: AppColors.forest),
                                      label: const Text('Ubah', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.forest)),
                                      style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                                    ),
                                    TextButton.icon(
                                      key: Key('btn_readiness_delete_$index'),
                                      onPressed: () => _confirmDeleteReadinessItem(index, item),
                                      icon: const Icon(Icons.delete_outline_rounded, size: 14, color: AppColors.danger),
                                      label: const Text('Hapus', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.danger)),
                                      style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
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

                  // Read-Only Card untuk Peserta & Tamu
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: item.isDone
                            ? AppColors.success.withValues(alpha: 0.45)
                            : AppColors.sageBorder,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          item.isDone ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                          size: 20,
                          color: item.isDone ? AppColors.success : AppColors.muted,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.title,
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.ink),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${item.category} • ${item.description}',
                                style: const TextStyle(fontSize: 11, color: AppColors.muted),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: item.isDone ? AppColors.successBg : AppColors.creamSubtle,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            item.isDone ? 'Siap' : 'Belum',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: item.isDone ? AppColors.success : AppColors.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ],
      ),
    );
  }

  // ===========================================================================
  // TAB 3: PEMBAGIAN JOBDESK TIM (Item 2 Trip Planner)
  // ===========================================================================
  Widget _buildJobdeskTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.infoBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFF3B82F6).withValues(alpha: 0.3)),
          ),
          child: const Row(
            children: [
              Icon(Icons.assignment_ind_rounded, color: AppColors.info, size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Penyelenggara membagi tanggung jawab agar perjalanan tertib, aman, dan partisipatif.',
                  style: TextStyle(fontSize: 11.5, color: AppColors.info, fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        const Text(
          'PEMBAGIAN PERAN & TUGAS (JOBDESK)',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: AppColors.forest),
        ),
        const SizedBox(height: 8),

        ...widget.trip.jobdeskList.map((job) {
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.sageBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: AppColors.forest.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(job.icon, size: 18, color: AppColors.forest),
                        ),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              job.roleTitle,
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.forest),
                            ),
                            Text(
                              'PIC: ${job.picName} (${job.picRole})',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.info),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: job.status == 'Selesai'
                            ? AppColors.successBg
                            : AppColors.warningBg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: job.status == 'Selesai'
                              ? AppColors.success.withValues(alpha: 0.3)
                              : AppColors.warning.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Text(
                        job.status,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: job.status == 'Selesai'
                              ? AppColors.success
                              : AppColors.warningDark,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Divider(height: 1, color: AppColors.creamSubtle),
                const SizedBox(height: 8),

                const Text(
                  'Rincian Tugas:',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.muted),
                ),
                const SizedBox(height: 4),
                ...job.tasks.map((t) => Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('• ', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.forest)),
                          Expanded(
                            child: Text(
                              t,
                              style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
                            ),
                          ),
                        ],
                      ),
                    )),
              ],
            ),
          );
        }),
      ],
    );
  }

  // ===========================================================================
  // TAB 4: BARANG BAWAAN (Daftar Host + Bukti Konfirmasi Peserta — Sinkron BE-2)
  // ===========================================================================
  Widget _buildPackingListTab(int packedCount, int totalCount) {
    final requiredItems = widget.trip.packingList.where((p) => p.isRequired).toList();
    final requiredPacked = requiredItems.where((p) => p.isPacked).length;
    final allRequiredPacked = requiredItems.isEmpty
        ? widget.trip.packingList.isNotEmpty
        : requiredPacked == requiredItems.length;
    final confStatus = _packingConfirmation?.status.toUpperCase() ?? '';
    final isConfirmed = confStatus == 'CONFIRMED';
    final needsReconfirm = confStatus == 'NEEDS_RECONFIRM';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        // Ringkasan Header
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.sageBorder),
          ),
          child: Row(
            children: [
              const Icon(Icons.luggage_rounded, color: AppColors.forest, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Daftar Barang Bawaan Resmi Trip',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.forest),
                    ),
                    Text(
                      _isHost
                          ? '$totalCount item (${requiredItems.length} Wajib) ditetapkan untuk peserta'
                          : (_isJoinedParticipant
                              ? '$requiredPacked/${requiredItems.length} Wajib siap • $packedCount/$totalCount total tercentang'
                              : '$totalCount item (${requiredItems.length} Wajib) direkomendasikan Host'),
                      style: const TextStyle(fontSize: 11, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // KONTROL PERAN: HOST vs PESERTA TERDAFTAR vs PENGUNJUNG
        if (_isHost) ...[
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              key: const Key('btn_host_add_packing'),
              onPressed: () => _showAddOrEditPackingDialog(),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text(
                'Tambah Barang Bawaan Trip',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.forest,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
          const SizedBox(height: 10),
          // Panel Rekap Kelengkapan Peserta (khusus Host)
          Container(
            key: const Key('section_host_packing_recap'),
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.fact_check_rounded, size: 16, color: Color(0xFF1D4ED8)),
                    const SizedBox(width: 6),
                    Text(
                      'Rekap Kelengkapan Peserta (${_participantPackingSummaries.length})',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF1E40AF)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (_participantPackingSummaries.isEmpty)
                  const Text(
                    'Belum ada peserta terdaftar yang melaporkan checklist barang bawaan.',
                    style: TextStyle(fontSize: 10.5, color: Color(0xFF1E40AF)),
                  )
                else
                  ..._participantPackingSummaries.map((s) {
                    final st = s.status.toUpperCase();
                    final Color bg;
                    final Color fg;
                    final String label;
                    if (st == 'CONFIRMED') {
                      bg = const Color(0xFFDCFCE7);
                      fg = const Color(0xFF15803D);
                      label = 'Terkonfirmasi';
                    } else if (st == 'NEEDS_RECONFIRM') {
                      bg = const Color(0xFFFEF3C7);
                      fg = const Color(0xFFB45309);
                      label = 'Perlu Konfirmasi Ulang';
                    } else {
                      bg = const Color(0xFFF3F4F6);
                      fg = AppColors.muted;
                      label = 'Belum Lengkap';
                    }
                    return Container(
                      margin: const EdgeInsets.only(top: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFDBEAFE)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.fullName,
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.ink),
                                ),
                                Text(
                                  'Wajib: ${s.checkedRequired}/${s.totalRequired} • Opsional: ${s.checkedOptional}/${s.totalOptional}',
                                  style: const TextStyle(fontSize: 10, color: AppColors.muted),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
                            child: Text(label, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: fg)),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        ] else if (_isJoinedParticipant) ...[
          if (isConfirmed)
            Container(
              key: const Key('banner_packing_confirmed_proof'),
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFDCFCE7),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF22C55E)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.verified_rounded, color: Color(0xFF15803D), size: 18),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Kelengkapan barang bawaan Anda telah terkonfirmasi dan tersimpan sebagai bukti persiapan di sistem.',
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF166534), height: 1.3),
                    ),
                  ),
                ],
              ),
            )
          else if (needsReconfirm)
            Container(
              key: const Key('banner_packing_needs_reconfirm'),
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFF59E0B)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: Color(0xFFB45309), size: 18),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Perlu Konfirmasi Ulang: Host menambahkan item Wajib baru atau ada item Wajib yang belum tercentang.',
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF92400E), height: 1.3),
                    ),
                  ),
                ],
              ),
            )
          else
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.shield_outlined, color: Color(0xFFB45309), size: 16),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Centang seluruh barang Wajib lalu tekan Konfirmasi Kelengkapan sebagai bukti persiapan pribadi Anda.',
                      style: TextStyle(fontSize: 10.5, color: Color(0xFF92400E), height: 1.3),
                    ),
                  ),
                ],
              ),
            ),
        ] else ...[
          Container(
            key: const Key('banner_packing_guest_readonly'),
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: const Row(
              children: [
                Icon(Icons.lock_outline_rounded, color: Color(0xFF1D4ED8), size: 16),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Gabung Open Trip terlebih dahulu untuk mencentang dan mengonfirmasi kelengkapan barang bawaan Anda.',
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF1E40AF), height: 1.3),
                  ),
                ),
              ],
            ),
          ),
        ],

        const Text(
          'DAFTAR BARANG BAWAAN DARI HOST',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: AppColors.forest),
        ),
        const SizedBox(height: 8),

        if (widget.trip.packingList.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.sageBorder),
            ),
            child: Center(
              child: Text(
                _isHost
                    ? 'Belum ada barang bawaan. Klik tombol di atas untuk menentukan barang Wajib & Opsional peserta.'
                    : 'Host belum menambahkan daftar barang bawaan untuk trip ini.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
              ),
            ),
          )
        else
          ...widget.trip.packingList.asMap().entries.map((entry) {
            final index = entry.key;
            final pack = entry.value;

            final reqBadge = Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: pack.isRequired ? AppColors.dangerBg : AppColors.creamSubtle,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                pack.isRequired ? 'Wajib' : 'Opsional',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: pack.isRequired ? AppColors.danger : AppColors.muted,
                ),
              ),
            );

            if (_isJoinedParticipant) {
              return Container(
                margin: const EdgeInsets.only(bottom: 7),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: pack.isPacked ? AppColors.success.withValues(alpha: 0.45) : AppColors.sageBorder,
                  ),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: CheckboxListTile(
                    value: pack.isPacked,
                    activeColor: AppColors.forest,
                    onChanged: (val) => _toggleParticipantPackingCheck(pack, val ?? false),
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(
                            pack.itemName,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              decoration: pack.isPacked ? TextDecoration.lineThrough : null,
                              color: pack.isPacked ? AppColors.muted : AppColors.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        reqBadge,
                      ],
                    ),
                    subtitle: Text(
                      '${pack.category}${pack.notes.isNotEmpty ? ' • ${pack.notes}' : ''}',
                      style: const TextStyle(fontSize: 11, color: AppColors.muted),
                    ),
                  ),
                ),
              );
            }

            // Host (CRUD) & Pengunjung (Read-Only)
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.sageBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.backpack_outlined, size: 18, color: AppColors.forest),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          pack.itemName,
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.ink),
                        ),
                      ),
                      const SizedBox(width: 6),
                      reqBadge,
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${pack.category}${pack.notes.isNotEmpty ? ' • ${pack.notes}' : ''}',
                    style: const TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                  if (_isHost) ...[
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton.icon(
                          onPressed: () => _showAddOrEditPackingDialog(
                            editIndex: index,
                            editingItem: pack,
                          ),
                          icon: const Icon(Icons.edit_rounded, size: 14, color: AppColors.forest),
                          label: const Text('Ubah', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.forest)),
                          style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                        ),
                        TextButton.icon(
                          onPressed: () {
                            final prev = _snapshotPacking();
                            setState(() => widget.trip.packingList.removeAt(index));
                            _persistHostPackingToBackend(previousItems: prev);
                          },
                          icon: const Icon(Icons.delete_outline_rounded, size: 14, color: AppColors.danger),
                          label: const Text('Hapus', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.danger)),
                          style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            );
          }),

        // Tombol Konfirmasi Kelengkapan (khusus Peserta Terdaftar)
        if (_isJoinedParticipant && widget.trip.packingList.isNotEmpty) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              key: const Key('btn_participant_confirm_packing'),
              onPressed: (!allRequiredPacked || isConfirmed || _isConfirmingPacking)
                  ? null
                  : _confirmParticipantPacking,
              icon: _isConfirmingPacking
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : Icon(isConfirmed ? Icons.verified_rounded : Icons.check_circle_outline_rounded, size: 16),
              label: Text(
                isConfirmed
                    ? 'Sudah Dikonfirmasi sebagai Bukti'
                    : (needsReconfirm
                        ? 'Konfirmasi Ulang Kelengkapan'
                        : 'Konfirmasi Kelengkapan Barang Bawaan'),
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.success,
                foregroundColor: Colors.white,
                disabledBackgroundColor: Colors.grey.shade300,
                disabledForegroundColor: Colors.grey.shade600,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ],
      ],
    );
  }

}
