import 'package:flutter/material.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../models/open_trip_model.dart';

/// Sheet Data & Kelengkapan Peserta Trip Go (Khusus Penyelenggara Terverifikasi)
class OpenTripParticipantsSheet extends StatefulWidget {
  final OpenTripItem trip;
  final VoidCallback? onUpdated;

  const OpenTripParticipantsSheet({
    super.key,
    required this.trip,
    this.onUpdated,
  });

  @override
  State<OpenTripParticipantsSheet> createState() =>
      _OpenTripParticipantsSheetState();
}

class _OpenTripParticipantsSheetState extends State<OpenTripParticipantsSheet> {
  String _filter = 'Semua'; // 'Semua' | 'Siap' | 'Belum'
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    if (widget.trip.isLive) {
      _loadLiveParticipants();
    }
  }

  Future<void> _loadLiveParticipants() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService.getSharedTripDetail(widget.trip.id);
      if (!mounted) return;
      if (res.isSuccess && res.data is Map<String, dynamic>) {
        final data = res.data as Map<String, dynamic>;
        final pList = data['participants'];
        if (pList is List) {
          final loaded = pList
              .whereType<Map<String, dynamic>>()
              .map((j) => OpenTripParticipant.fromJson(j))
              .toList();
          widget.trip.participants
            ..clear()
            ..addAll(loaded);
          widget.trip.participantCount =
              (data['total_participants'] as int?) ?? loaded.length;
        }
        final tripData = data['trip'];
        if (tripData is Map<String, dynamic>) {
          final rawSeats = tripData['available_seats'];
          final rawMax = tripData['quota_max'];
          final rawFilled = tripData['quota_filled'];
          if (rawMax is num && rawMax.toInt() > 0) {
            widget.trip.quotaMax = rawMax.toInt();
          }
          if (rawFilled is num && rawFilled.toInt() >= 0) {
            widget.trip.quotaFilled = rawFilled.toInt();
          } else if (rawSeats is num) {
            widget.trip.quotaFilled =
                (widget.trip.quotaMax - rawSeats.toInt()).clamp(0, widget.trip.quotaMax);
          }
        }
        widget.onUpdated?.call();
      }
    } catch (_) {
      // Tetap tampilkan daftar yang ada di memori jika jaringan sedang offline
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _openRedeemETicketDialog(OpenTripParticipant p) async {
    final codeCtrl = TextEditingController();
    bool isSubmitting = false;
    String? errorMsg;

    final redeemed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppColors.cream,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text(
            'Verifikasi E-Tiket Peserta',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Masukkan Kode QR atau Kode Booking dari E-Tiket milik ${p.fullName} untuk memvalidasi kehadiran & mencairkan dana Escrow.',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.muted,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: codeCtrl,
                enabled: !isSubmitting,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  hintText: 'Contoh: WISGO-QR-... atau WISGO-OT-...',
                  hintStyle:
                      const TextStyle(fontSize: 12, color: AppColors.muted),
                  filled: true,
                  fillColor: AppColors.bgCard,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.sageBorder),
                  ),
                ),
              ),
              if (errorMsg != null) ...[
                const SizedBox(height: 8),
                Text(
                  errorMsg!,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.danger,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: isSubmitting ? null : () => Navigator.pop(ctx, false),
              child: const Text(
                'Batal',
                style: TextStyle(
                  color: AppColors.muted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ElevatedButton(
              onPressed: isSubmitting
                  ? null
                  : () async {
                      final code = codeCtrl.text.trim();
                      if (code.isEmpty) {
                        setDialogState(
                          () => errorMsg =
                              'Kode QR atau Kode Booking wajib diisi.',
                        );
                        return;
                      }
                      setDialogState(() {
                        isSubmitting = true;
                        errorMsg = null;
                      });
                      final res = await ApiService.redeemOpenTripEscrow(
                        tripId: widget.trip.id,
                        paymentId: p.paymentId,
                        qrTicketCode: code,
                      );
                      if (!ctx.mounted) return;
                      if (!res.isSuccess) {
                        setDialogState(() {
                          isSubmitting = false;
                          errorMsg = res.message.trim().isNotEmpty
                              ? res.message.trim()
                              : 'Kode E-Tiket tidak cocok atau gagal diverifikasi.';
                        });
                        return;
                      }
                      Navigator.pop(ctx, true);
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.forest,
                foregroundColor: AppColors.cream,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: isSubmitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.cream,
                      ),
                    )
                  : const Text(
                      'Validasi & Cairkan',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                    ),
            ),
          ],
        ),
      ),
    );

    codeCtrl.dispose();
    if (redeemed == true && mounted) {
      setState(() => p.paymentStatus = 'RELEASED');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.success,
          content: Text(
            'E-Tiket ${p.fullName} terverifikasi! Dana Escrow dicairkan (RELEASED).',
          ),
        ),
      );
      await _loadLiveParticipants();
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.trip.participants;
    final readyCount = all.where((p) => p.isFinalized).length;
    final totalBookedSeats =
        all.fold<int>(0, (acc, p) => acc + (p.seatCount > 0 ? p.seatCount : 1));
    final displaySeats =
        totalBookedSeats > 0 ? totalBookedSeats : widget.trip.quotaFilled;

    final filtered = all.where((p) {
      if (_filter == 'Siap') return p.isFinalized;
      if (_filter == 'Belum') return !p.isFinalized;
      return true;
    }).toList();

    return Container(
      height: MediaQuery.of(context).size.height * 0.88,
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(top: 10, bottom: 8),
              decoration: BoxDecoration(
                color: AppColors.warmBorder,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'DATA & KELENGKAPAN PESERTA',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                            color: AppColors.brush,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.trip.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: AppColors.ink),
                  ),
                ],
              ),
            ),

            // Ringkasan Stat Peserta
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  _statBox(
                    label: 'Terdaftar',
                    value: '${all.length} Org',
                    color: AppColors.forest,
                    bg: AppColors.sage,
                  ),
                  const SizedBox(width: 8),
                  _statBox(
                    label: 'Siap Final',
                    value: '$readyCount/${all.length}',
                    color: AppColors.success,
                    bg: AppColors.successBg,
                  ),
                  const SizedBox(width: 8),
                  _statBox(
                    label: 'Total Kursi',
                    value: '$displaySeats/${widget.trip.quotaMax}',
                    color: AppColors.info,
                    bg: AppColors.infoBg,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // Filter Cepat
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: ['Semua', 'Siap', 'Belum'].map((f) {
                  final selected = _filter == f;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      selected: selected,
                      label: Text(
                        f == 'Siap'
                            ? 'Siap Berangkat'
                            : (f == 'Belum' ? 'Belum Finalisasi' : 'Semua'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: selected ? Colors.white : AppColors.forest,
                        ),
                      ),
                      selectedColor: AppColors.forest,
                      backgroundColor: AppColors.bgCard,
                      showCheckmark: false,
                      side: BorderSide(
                        color: selected ? AppColors.forest : AppColors.sageBorder,
                      ),
                      onSelected: (_) => setState(() => _filter = f),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 8),

            // Daftar Anggota Trip
            Expanded(
              child: _isLoading && filtered.isEmpty
                  ? const Center(
                      child: CircularProgressIndicator(color: AppColors.forest),
                    )
                  : filtered.isEmpty
                  ? const Center(
                      child: Text(
                        'Belum ada peserta pada filter ini.',
                        style: TextStyle(fontSize: 12.5, color: AppColors.muted),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                      itemCount: filtered.length,
                      itemBuilder: (ctx, i) {
                        final p = filtered[i];
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.bgCard,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: p.isFinalized
                                  ? AppColors.successBorder
                                  : AppColors.warmBorder,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      p.fullName,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: p.isFinalized
                                          ? AppColors.successBg
                                          : AppColors.warningBg,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      p.isFinalized
                                          ? 'Siap Berangkat ✓'
                                          : 'Belum Finalisasi',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: p.isFinalized
                                            ? AppColors.success
                                            : AppColors.warningDark,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${p.bookingCode} • ${p.seatCount} Kuota • ${p.paymentMethod} (${p.paymentStatus == 'RELEASED' ? 'TERVERIFIKASI • CAIR ✓' : 'LUNAS • ESCROW'})',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: p.paymentStatus == 'RELEASED'
                                      ? AppColors.success
                                      : AppColors.forest,
                                ),
                              ),
                              const Divider(height: 16, color: AppColors.divider),
                              _infoLine(Icons.phone_rounded, 'HP / WA', p.phoneNumber),
                              const SizedBox(height: 4),
                              _infoLine(
                                Icons.emergency_rounded,
                                'Kontak Darurat',
                                p.emergencyContact,
                              ),
                              if (p.specialNotes.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                _infoLine(
                                  Icons.notes_rounded,
                                  'Catatan / Alergi',
                                  p.specialNotes,
                                ),
                              ],
                              const SizedBox(height: 10),

                              // Checklist Kelengkapan Peserta
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: AppColors.creamSubtle,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    _miniCheck(
                                      'Jadwal',
                                      p.isScheduleReady ? 'Siap ✓' : 'Belum',
                                      p.isScheduleReady,
                                    ),
                                    _miniCheck(
                                      'Persiapan',
                                      p.readinessTotal > 0 &&
                                              p.readinessDone >=
                                                  p.readinessTotal
                                          ? 'Siap ✓'
                                          : 'Belum',
                                      p.readinessTotal > 0 &&
                                          p.readinessDone >= p.readinessTotal,
                                    ),
                                    _miniCheck(
                                      'Barang',
                                      p.packingTotal > 0 &&
                                              p.packingDone >= p.packingTotal
                                          ? 'Siap ✓'
                                          : 'Belum',
                                      p.packingTotal > 0 &&
                                          p.packingDone >= p.packingTotal,
                                    ),
                                  ],
                                ),
                              ),
                              if (widget.trip.isLive &&
                                  p.paymentId.isNotEmpty &&
                                  p.paymentStatus == 'ESCROW_LOCKED') ...[
                                const SizedBox(height: 10),
                                SizedBox(
                                  width: double.infinity,
                                  height: 36,
                                  child: ElevatedButton.icon(
                                    onPressed: () =>
                                        _openRedeemETicketDialog(p),
                                    icon: const Icon(
                                      Icons.qr_code_scanner_rounded,
                                      size: 15,
                                    ),
                                    label: const Text(
                                      'Verifikasi E-Tiket (Cairkan Escrow)',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.forest,
                                      foregroundColor: AppColors.cream,
                                      elevation: 0,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statBox({
    required String label,
    required String value,
    required Color color,
    required Color bg,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoLine(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 14, color: AppColors.muted),
        const SizedBox(width: 6),
        Text(
          '$label: ',
          style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
        ),
      ],
    );
  }

  Widget _miniCheck(String label, String value, bool ok) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppColors.muted),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            color: ok ? AppColors.success : AppColors.warningDark,
          ),
        ),
      ],
    );
  }
}
