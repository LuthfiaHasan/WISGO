import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../services/trip_eticket_store.dart';

String _formatRupiah(int number) {
  return number.toString().replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (Match m) => '${m[1]}.',
      );
}

/// Membuat file PDF e-Tiket Trip Go WISGO bergaya Boarding Pass yang siap di-print / unduh.
Future<Uint8List> buildTripETicketPdfBytes(TripETicket ticket) async {
  final doc = pw.Document(
    title: 'e-Tiket WISGO - ${ticket.bookingCode}',
    author: 'WISGO Sumatera Barat',
  );

  final forestColor = PdfColor.fromHex('#193D22');
  final brushColor = PdfColor.fromHex('#2F663E');
  final creamColor = PdfColor.fromHex('#FAF3E6');
  final sageColor = PdfColor.fromHex('#DFECE2');
  final goldColor = PdfColor.fromHex('#C89242');
  final inkColor = PdfColor.fromHex('#142618');
  final mutedColor = PdfColor.fromHex('#5A6B5D');
  final borderColor = PdfColor.fromHex('#D5E2D7');

  final issuedStr =
      '${ticket.issuedAt.day.toString().padLeft(2, '0')}/${ticket.issuedAt.month.toString().padLeft(2, '0')}/${ticket.issuedAt.year} '
      '${ticket.issuedAt.hour.toString().padLeft(2, '0')}:${ticket.issuedAt.minute.toString().padLeft(2, '0')} WIB';

  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      build: (context) {
        return pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            // Header Boarding Pass WISGO
            pw.Container(
              padding: const pw.EdgeInsets.all(20),
              decoration: pw.BoxDecoration(
                color: forestColor,
                borderRadius: const pw.BorderRadius.only(
                  topLeft: pw.Radius.circular(16),
                  topRight: pw.Radius.circular(16),
                ),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'WISGO • EKOSISTEM WISATA PINTAR SUMBAR',
                        style: pw.TextStyle(
                          color: goldColor,
                          fontSize: 11,
                          fontWeight: pw.FontWeight.bold,
                          letterSpacing: 1.2,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        'E-TIKET RESMI TRIP GO',
                        style: pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 20,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        'Diterbitkan: $issuedStr',
                        style: const pw.TextStyle(
                          color: PdfColors.grey300,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: pw.BoxDecoration(
                      color: ticket.normalizedEscrowStatus == 'REFUNDED'
                          ? PdfColor.fromHex('#FEE2E2')
                          : sageColor,
                      borderRadius: pw.BorderRadius.circular(20),
                    ),
                    child: pw.Text(
                      ticket.statusBadgeLabel,
                      style: pw.TextStyle(
                        color: ticket.normalizedEscrowStatus == 'REFUNDED'
                            ? PdfColor.fromHex('#B91C1C')
                            : forestColor,
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Body Boarding Pass
            pw.Container(
              padding: const pw.EdgeInsets.all(20),
              decoration: pw.BoxDecoration(
                color: creamColor,
                border: pw.Border.all(color: borderColor, width: 1.2),
                borderRadius: const pw.BorderRadius.only(
                  bottomLeft: pw.Radius.circular(16),
                  bottomRight: pw.Radius.circular(16),
                ),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  // Judul Trip & Kode Booking
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Expanded(
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              ticket.category.toUpperCase(),
                              style: pw.TextStyle(
                                color: brushColor,
                                fontSize: 11,
                                fontWeight: pw.FontWeight.bold,
                                letterSpacing: 0.8,
                              ),
                            ),
                            pw.SizedBox(height: 3),
                            pw.Text(
                              ticket.tripTitle,
                              style: pw.TextStyle(
                                color: inkColor,
                                fontSize: 16,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                            pw.SizedBox(height: 3),
                            pw.Text(
                              'Destinasi Tunggal: ${ticket.singleDestination}',
                              style: pw.TextStyle(
                                color: mutedColor,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      pw.SizedBox(width: 14),
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: pw.BoxDecoration(
                          color: PdfColors.white,
                          borderRadius: pw.BorderRadius.circular(10),
                          border: pw.Border.all(color: forestColor, width: 1.2),
                        ),
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.end,
                          children: [
                            pw.Text(
                              'KODE BOOKING',
                              style: pw.TextStyle(
                                color: mutedColor,
                                fontSize: 11,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                            pw.SizedBox(height: 2),
                            pw.Text(
                              ticket.bookingCode,
                              style: pw.TextStyle(
                                color: forestColor,
                                fontSize: 13,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  pw.SizedBox(height: 16),
                  pw.Divider(color: borderColor),
                  pw.SizedBox(height: 14),

                  // Grid Detail Perjalanan & Titik Kumpul
                  pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Expanded(
                        child: _pdfInfoBox(
                          label: 'JADWAL KEBERANGKATAN',
                          value: '${ticket.departureDate}\n${ticket.departureTime} (${ticket.duration})',
                          labelColor: brushColor,
                          valueColor: inkColor,
                          borderColor: borderColor,
                        ),
                      ),
                      pw.SizedBox(width: 12),
                      pw.Expanded(
                        child: _pdfInfoBox(
                          label: 'TITIK KUMPUL (GOOGLE MAPS)',
                          value: '${ticket.meetingPointName}\n${ticket.meetingPointAddress}',
                          labelColor: brushColor,
                          valueColor: inkColor,
                          borderColor: borderColor,
                        ),
                      ),
                    ],
                  ),
                  pw.SizedBox(height: 12),
                  pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Expanded(
                        child: _pdfInfoBox(
                          label: 'PENYELENGGARA / PEMANDU',
                          value: '${ticket.organizerName}\nTelp: ${ticket.organizerPhone}',
                          labelColor: brushColor,
                          valueColor: inkColor,
                          borderColor: borderColor,
                        ),
                      ),
                      pw.SizedBox(width: 12),
                      pw.Expanded(
                        child: _pdfInfoBox(
                          label: 'PEMESAN & RINCIAN PEMBAYARAN',
                          value:
                              'Pemesan: ${ticket.participantName} (${ticket.participantCount} Peserta)\n${ticket.paymentMethod} • Rp ${_formatRupiah(ticket.totalAmount)} (${ticket.shortStatusLabel})',
                          labelColor: brushColor,
                          valueColor: forestColor,
                          borderColor: borderColor,
                        ),
                      ),
                    ],
                  ),

                  pw.SizedBox(height: 18),

                  // Garis Sobek + QR Code Verifikasi Lapangan
                  pw.Container(
                    padding: const pw.EdgeInsets.all(14),
                    decoration: pw.BoxDecoration(
                      color: PdfColors.white,
                      borderRadius: pw.BorderRadius.circular(12),
                      border: pw.Border.all(color: borderColor),
                    ),
                    child: pw.Row(
                      children: [
                        pw.BarcodeWidget(
                          barcode: pw.Barcode.qrCode(),
                          data: ticket.resolvedQrPayload,
                          width: 82,
                          height: 82,
                          color: forestColor,
                        ),
                        pw.SizedBox(width: 16),
                        pw.Expanded(
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text(
                                'VERIFIKASI KEHADIRAN DI TITIK KUMPUL',
                                style: pw.TextStyle(
                                  color: forestColor,
                                  fontSize: 11,
                                  fontWeight: pw.FontWeight.bold,
                                ),
                              ),
                              pw.SizedBox(height: 4),
                              pw.Text(
                                'Tunjukkan QR Code atau Kode Booking ${ticket.bookingCode} ini kepada penyelenggara (${ticket.organizerName}) saat tiba di titik kumpul.',
                                style: pw.TextStyle(
                                  color: inkColor,
                                  fontSize: 11,
                                  lineSpacing: 2,
                                ),
                              ),
                              pw.SizedBox(height: 6),
                              pw.Text(
                                'Dana Anda dilindungi Rekening Penampung (Escrow) WISGO hingga perjalanan selesai dan terkonfirmasi.',
                                style: pw.TextStyle(
                                  color: mutedColor,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );

  return doc.save();
}

pw.Widget _pdfInfoBox({
  required String label,
  required String value,
  required PdfColor labelColor,
  required PdfColor valueColor,
  required PdfColor borderColor,
}) {
  return pw.Container(
    padding: const pw.EdgeInsets.all(12),
    decoration: pw.BoxDecoration(
      color: PdfColors.white,
      borderRadius: pw.BorderRadius.circular(10),
      border: pw.Border.all(color: borderColor),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          label,
          style: pw.TextStyle(
            color: labelColor,
            fontSize: 11,
            fontWeight: pw.FontWeight.bold,
            letterSpacing: 0.6,
          ),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          value,
          style: pw.TextStyle(
            color: valueColor,
            fontSize: 11,
            fontWeight: pw.FontWeight.bold,
            lineSpacing: 2.5,
          ),
        ),
      ],
    ),
  );
}

/// Membuka dialog Print / Save as PDF langsung untuk e-Tiket Trip Go
Future<void> printOrDownloadTripETicketPdf(
  BuildContext context,
  TripETicket ticket,
) async {
  try {
    await Printing.layoutPdf(
      name: 'WISGO_eTiket_${ticket.bookingCode}.pdf',
      onLayout: (_) => buildTripETicketPdfBytes(ticket),
    );
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.danger,
        content: Text('Gagal menyiapkan PDF e-Tiket: $e'),
      ),
    );
  }
}

/// Menampilkan Modal e-Tiket Resmi Trip Go (Boarding Pass + Tombol Print/Unduh PDF)
void showTripETicketSheet(
  BuildContext context,
  TripETicket ticket, {
  VoidCallback? onTicketMutated,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(ctx).size.height * 0.90,
      ),
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: AppColors.warmBorder,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'e-Tiket Resmi Trip Go',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded, color: AppColors.ink),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Boarding Pass Card
              Container(
                decoration: BoxDecoration(
                  color: AppColors.bgCard,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.sageBorder),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.forest.withValues(alpha: 0.10),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header Hijau Rimba
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      color: AppColors.forest,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'WISGO BOARDING PASS',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.9,
                                  color: AppColors.goldSoft,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                ticket.bookingCode,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: ticket.normalizedEscrowStatus == 'REFUNDED'
                                  ? AppColors.dangerBg
                                  : (ticket.normalizedEscrowStatus == 'RELEASED'
                                      ? AppColors.successBg
                                      : AppColors.sage),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              ticket.shortStatusLabel,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: ticket.normalizedEscrowStatus == 'REFUNDED'
                                    ? AppColors.danger
                                    : (ticket.normalizedEscrowStatus == 'RELEASED'
                                        ? AppColors.success
                                        : AppColors.forest),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Isi e-Tiket (Rata Kiri & Terstruktur sesuai desain.md)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ticket.tripTitle,
                            style: AppTypography.h2,
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(
                                Icons.place_rounded,
                                size: 14,
                                color: AppColors.forest,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  ticket.singleDestination,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.bodySmall.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.brush,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 22, color: AppColors.divider),

                          // Nama Pemesan / Peserta (Wajib Tampil Jelas)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.sage.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.sageBorder),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: AppColors.forest,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  alignment: Alignment.center,
                                  child: const Icon(
                                    Icons.person_rounded,
                                    size: 18,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Nama Pemesan / Peserta',
                                        style: AppTypography.caption.copyWith(
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: 0,
                                          color: AppColors.muted,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        ticket.participantName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.title.copyWith(
                                          color: AppColors.ink,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: AppColors.sageBorder,
                                    ),
                                  ),
                                  child: Text(
                                    '${ticket.participantCount} Orang',
                                    style: AppTypography.withTabularFigures(
                                      AppTypography.caption.copyWith(
                                        color: AppColors.forest,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          _ticketRow(
                            'Jadwal Keberangkatan',
                            '${ticket.departureDate} • ${ticket.departureTime}',
                            icon: Icons.calendar_today_rounded,
                          ),
                          const SizedBox(height: 10),
                          _ticketRow(
                            'Titik Kumpul (Google Maps)',
                            ticket.meetingPointName,
                            icon: Icons.location_on_rounded,
                          ),
                          const SizedBox(height: 10),
                          _ticketRow(
                            'Penyelenggara / Pemandu',
                            '${ticket.organizerName} (${ticket.organizerPhone})',
                            icon: Icons.support_agent_rounded,
                          ),
                          const SizedBox(height: 10),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: _ticketRow(
                                  'Metode Bayar',
                                  ticket.paymentMethod,
                                  icon: Icons.payments_rounded,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _ticketRow(
                                  'Total Terbayar',
                                  'Rp ${_formatRupiah(ticket.totalAmount)}',
                                  icon: Icons.verified_rounded,
                                  valueColor: AppColors.success,
                                ),
                              ),
                            ],
                          ),

                          const Divider(height: 24, color: AppColors.divider),

                          // Kode QR Terintegrasi Langsung dari Proses Pembayaran
                          Container(
                            key: const Key('eticket_payment_qr'),
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.creamSubtle,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.warmBorder),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: AppColors.sageBorder,
                                    ),
                                  ),
                                  child: QrImageView(
                                    data: ticket.resolvedQrPayload,
                                    version: QrVersions.auto,
                                    size: 92,
                                    backgroundColor: Colors.white,
                                    eyeStyle: const QrEyeStyle(
                                      eyeShape: QrEyeShape.square,
                                      color: AppColors.forest,
                                    ),
                                    dataModuleStyle: const QrDataModuleStyle(
                                      dataModuleShape:
                                          QrDataModuleShape.square,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'QR VERIFIKASI PEMBAYARAN',
                                        style: AppTypography.caption.copyWith(
                                          color: AppColors.forest,
                                          letterSpacing: 0.6,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        ticket.bookingCode,
                                        style: AppTypography.withTabularFigures(
                                          AppTypography.title.copyWith(
                                            color: AppColors.ink,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Terintegrasi dengan pembayaran ${ticket.paymentMethod} (${ticket.shortStatusLabel}). Tunjukkan QR ini kepada ${ticket.organizerName} saat kumpul.',
                                        style: AppTypography.caption.copyWith(
                                          fontWeight: FontWeight.w500,
                                          letterSpacing: 0,
                                          color: AppColors.muted,
                                          height: 1.35,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Tombol Unduh / Print PDF
              ElevatedButton.icon(
                onPressed: () => printOrDownloadTripETicketPdf(ctx, ticket),
                icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                label: const Text(
                  'Unduh / Print e-Tiket (PDF)',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.forest,
                  foregroundColor: AppColors.cream,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              if (ticket.normalizedEscrowStatus == 'ESCROW_LOCKED' &&
                  ticket.paymentId.isNotEmpty) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final refunded = await _confirmAndRefundETicket(
                      ctx,
                      ticket,
                    );
                    if (refunded && ctx.mounted) {
                      Navigator.pop(ctx);
                      onTicketMutated?.call();
                    }
                  },
                  icon: const Icon(Icons.undo_rounded, size: 16),
                  label: const Text(
                    'Batalkan & Ajukan Refund Escrow',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    side: const BorderSide(color: AppColors.danger),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

Future<bool> _confirmAndRefundETicket(
  BuildContext context,
  TripETicket ticket,
) async {
  final reasonCtrl = TextEditingController();
  bool isSubmitting = false;
  String? errorMsg;

  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogCtx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        backgroundColor: AppColors.cream,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Batalkan & Ajukan Refund?',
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
              'Tiket ${ticket.bookingCode} (${ticket.participantCount} Orang • Rp ${_formatRupiah(ticket.totalAmount)}) akan dibatalkan, kuota kursi dikembalikan ke trip, dan dana Escrow dikembalikan.',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.muted,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: reasonCtrl,
              enabled: !isSubmitting,
              maxLines: 2,
              decoration: InputDecoration(
                hintText: 'Alasan pembatalan (opsional)...',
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
              'Kembali',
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
                    setDialogState(() {
                      isSubmitting = true;
                      errorMsg = null;
                    });
                    final res = await ApiService.refundOpenTripPayment(
                      tripId: ticket.tripId,
                      paymentId: ticket.paymentId,
                      reason: reasonCtrl.text.trim(),
                    );
                    if (!ctx.mounted) return;
                    if (!res.isSuccess) {
                      setDialogState(() {
                        isSubmitting = false;
                        errorMsg = res.message.trim().isNotEmpty
                            ? res.message.trim()
                            : 'Gagal memproses refund. Silakan coba lagi.';
                      });
                      return;
                    }
                    TripETicketStore.instance.addTicket(
                      ticket.copyWith(escrowStatus: 'REFUNDED'),
                      notify: false,
                    );
                    Navigator.pop(ctx, true);
                  },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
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
                      color: Colors.white,
                    ),
                  )
                : const Text(
                    'Ya, Batalkan & Refund',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                  ),
          ),
        ],
      ),
    ),
  );

  reasonCtrl.dispose();
  if (ok == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.ink,
        content: Text(
          'Tiket ${ticket.bookingCode} berhasil dibatalkan & dana Escrow di-refund.',
        ),
      ),
    );
  }
  return ok == true;
}

Widget _ticketRow(
  String label,
  String value, {
  IconData? icon,
  Color? valueColor,
}) {
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (icon != null) ...[
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 15, color: AppColors.forest),
        ),
        const SizedBox(width: 8),
      ],
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.caption.copyWith(
                fontWeight: FontWeight.w600,
                letterSpacing: 0,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              value,
              textAlign: TextAlign.start,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.withTabularFigures(
                AppTypography.body.copyWith(
                  fontWeight: FontWeight.w700,
                  color: valueColor ?? AppColors.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
