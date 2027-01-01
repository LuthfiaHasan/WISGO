import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rancakin_mobile/features/fair_price/data/models/fair_price_tariff_model.dart';
import 'package:rancakin_mobile/features/fe1_visual_map/destination_detail/destination_detail_screen.dart';
import 'package:rancakin_mobile/features/fe1_visual_map/models/destination_model.dart';
import 'package:rancakin_mobile/features/reports/presentation/widgets/destination_closure_report_sheet.dart';
import 'package:rancakin_mobile/features/reports/services/destination_closure_report_service.dart';
import 'package:rancakin_mobile/features/saved/presentation/screens/saved_places_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Destination Closure Report System Tests', () {
    test('Service submits report and closes destination upon approval', () {
      final service = DestinationClosureReportService.instance;
      const testDestId = 'test_dest_galodo_1';

      // 1. Submit report
      final report = service.submitReport(
        destinationId: testDestId,
        destinationTitle: 'Air Terjun Sarasah Hilang',
        region: 'Kab. Agam',
        category: 'Bencana Galodo & Lahar Dingin',
        description: 'Jalur air terjun tertimbun batu besar galodo Gunung Marapi.',
        evidencePhoto: 'assets/images/activity_lembah_anai.jpg',
        reporterName: 'Budi Santoso',
        reporterContact: '+62 812-3456-7890',
      );

      expect(report.id.startsWith('REP-'), isTrue);
      expect(report.status, 'pending');
      expect(service.isDestinationClosed(testDestId), isFalse);

      // 2. Approve and close destination
      service.approveAndCloseDestination(
        reportId: report.id,
        customAdminNote: 'Diverifikasi BPBD: Kawasan tertutup galodo.',
      );

      expect(service.isDestinationClosed(testDestId), isTrue);
      final closure = service.getClosureStatus(testDestId);
      expect(closure, isNotNull);
      expect(closure!.destinationTitle, 'Air Terjun Sarasah Hilang');
      expect(closure.reason, 'Bencana Galodo & Lahar Dingin');

      // 3. Reopen
      service.reopenDestination(testDestId);
      expect(service.isDestinationClosed(testDestId), isFalse);
    });

    testWidgets('DestinationClosureReportSheet renders and submits report with typed reason, photo, video, date, and chronology', (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));

      final testPlace = kAllSumbarDestinations.first;
      bool wasProcessed = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DestinationClosureReportSheet(
              destination: testPlace,
              onReportProcessed: () {
                wasProcessed = true;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('LAPOR LOKASI TUTUP / BENCANA'), findsOneWidget);
      expect(find.text('Penyebab Lokasi Tidak Aktif / Hilang *'), findsOneWidget);
      expect(find.text('Kronologi Kejadian *'), findsOneWidget);
      expect(find.text('Tanggal Kejadian *'), findsOneWidget);
      expect(find.text('Wisatawan WISGO'), findsNothing);
      expect(find.text('Wisatawan Peduli Sumbar'), findsNothing);

      // 1. Ketik penyebab (TextField index 0)
      await tester.enterText(
        find.byType(TextField).at(0),
        'Tertimbun Galodo Gunung Marapi',
      );
      await tester.pumpAndSettle();

      // 2. Coba kirim sebelum upload foto & video -> harus ditolak
      await tester.ensureVisible(find.text('Kirim Laporan Validasi Lapangan'));
      await tester.tap(find.text('Kirim Laporan Validasi Lapangan'));
      await tester.pumpAndSettle();
      expect(find.text('Wajib mengunggah bukti foto kondisi lapangan.'), findsOneWidget);

      // Upload Foto
      await tester.ensureVisible(find.text('Upload Foto'));
      await tester.tap(find.text('Upload Foto'));
      await tester.pumpAndSettle();
      expect(find.textContaining('bukti_foto_lapangan.jpg'), findsOneWidget);

      // 3. Isi Kronologi Kejadian (TextField index 1)
      await tester.enterText(
        find.byType(TextField).at(1),
        'Lokasi terkena galodo parah dan jembatan putus total.',
      );

      // 5. Isi Nama Pelapor & No. WA (TextField index 2 & 3)
      await tester.enterText(find.byType(TextField).at(2), 'Rian Pratama');
      await tester.enterText(find.byType(TextField).at(3), '081270008899');
      await tester.pumpAndSettle();

      // 6. Tap Kirim Laporan Validasi Lapangan
      await tester.ensureVisible(find.text('Kirim Laporan Validasi Lapangan'));
      await tester.tap(find.text('Kirim Laporan Validasi Lapangan'));
      await tester.pumpAndSettle();

      expect(wasProcessed, isTrue);
      expect(find.text('Laporan Kamu Sudah Dikirim'), findsOneWidget);
      expect(find.textContaining('Tertimbun Galodo Gunung Marapi'), findsWidgets);
      expect(find.textContaining('Rian Pratama'), findsWidgets);
      expect(find.text('Setujui & Tutup Lokasi (Admin)'), findsOneWidget);

      // Tap Setujui & Tutup Lokasi (Admin)
      await tester.tap(find.text('Setujui & Tutup Lokasi (Admin)'));
      await tester.pumpAndSettle();

      expect(
        DestinationClosureReportService.instance.isDestinationClosed(testPlace.id),
        isTrue,
      );

      // Bersihkan state
      DestinationClosureReportService.instance.reopenDestination(testPlace.id);
    });

    testWidgets('DestinationDetailScreen shows closure banner when closed', (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));

      final testPlace = kAllSumbarDestinations.first;
      DestinationClosureReportService.instance.closeDestinationDirectly(
        destinationId: testPlace.id,
        destinationTitle: testPlace.title,
        reason: 'Bencana Galodo & Banjir Lahar Dingin',
        description: 'Akses dan sempadan hancur tertimbun endapan lumpur.',
      );

      final dummyModel = DestinationModel(
        id: testPlace.id,
        name: testPlace.title,
        category: 'Alam',
        cityRegency: testPlace.subRegion,
        description: 'Test description',
        latitude: -0.9,
        longitude: 100.4,
        coverImage: testPlace.imageUrl,
        entryFee: 'Rp 5.000',
        distanceKm: '10 km',
        travelTime: '20 mnt',
        crowdLevel: 'Sepi',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: DestinationDetailScreen(
            destination: dummyModel,
            fullData: testPlace,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('DESTINASI RESMI DITUTUP PERMANEN'), findsOneWidget);
      expect(find.textContaining('Bencana Galodo & Banjir Lahar Dingin'), findsWidgets);

      // Bersihkan state
      DestinationClosureReportService.instance.reopenDestination(testPlace.id);
    });

    testWidgets('SavedPlacesScreen displays DITUTUP badge and opens notification popup when tapped', (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));

      final nearest = List<SavedDestinationModel>.from(kAllSumbarDestinations)
        ..sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
      final testPlace = nearest.first;

      DestinationClosureReportService.instance.closeDestinationDirectly(
        destinationId: testPlace.id,
        destinationTitle: testPlace.title,
        reason: 'Bencana Galodo Marapi',
        description: 'Jalur akses putus total dan tertutup lahar dingin.',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: SavedPlacesScreen(
            initialTabIndex: 0,
            initialLoading: false,
            initialOfflineMode: false,
            initialDestinationsForTest: kAllSumbarDestinations,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('DITUTUP'), findsWidgets);

      // Tap DITUTUP badge / card
      await tester.tap(find.text('DITUTUP').first);
      await tester.pumpAndSettle();

      expect(find.text('PEMBERITAHUAN'), findsOneWidget);
      expect(find.text('Lokasi Wisata Ditutup'), findsOneWidget);
      expect(find.textContaining('Bencana Galodo Marapi'), findsWidgets);

      // Tap Mengerti to dismiss popup
      await tester.tap(find.text('Mengerti'));
      await tester.pumpAndSettle();

      expect(find.text('Lokasi Wisata Ditutup'), findsNothing);

      DestinationClosureReportService.instance.reopenDestination(testPlace.id);
    });

    test('countReportsForUser only counts reports owned by the active user', () {
      final service = DestinationClosureReportService.instance;
      final previousReports = List<ClosureReport>.from(service.reports.value);
      addTearDown(() {
        service.reports.value = previousReports;
      });

      service.reports.value = [
        ClosureReport.fromBackendJson({
          'id': 'rep-other-1',
          'destination_id': 'dest-001',
          'destination_name': 'Lembah Harau',
          'city_regency': 'Kab. Lima Puluh Kota',
          'closure_reason': 'GALODO',
          'description': 'Laporan pengguna lain 1',
          'user_id': 'usr-other-1',
          'reporter_name': 'Pengguna Lain',
          'reporter_phone': '081299990001',
        }),
        ClosureReport.fromBackendJson({
          'id': 'rep-other-2',
          'destination_id': 'dest-004',
          'destination_name': 'Air Terjun Nyarai',
          'city_regency': 'Kab. Padang Pariaman',
          'closure_reason': 'LONGSOR',
          'description': 'Laporan pengguna lain 2',
          'user_id': 'usr-other-2',
          'reporter_name': 'Pengguna Lain 2',
          'reporter_phone': '081299990002',
        }),
        ClosureReport.fromBackendJson({
          'id': 'rep-mine-1',
          'destination_id': 'dest-005',
          'destination_name': 'Kawasan Mandeh',
          'city_regency': 'Kab. Pesisir Selatan',
          'closure_reason': 'BANJIR',
          'description': 'Laporan milik akun aktif',
          'user_id': 'usr-aktif-123',
          'reporter_name': 'Akun Aktif',
          'reporter_phone': '081270001111',
        }),
      ];

      // User baru yang tidak punya laporan -> harus 0 (tidak ikut hitung 3 laporan global)
      expect(
        service.countReportsForUser(userId: 'usr-baru-999', phone: '081355556666'),
        0,
      );
      // User aktif yang mengirim 1 laporan -> tepat 1
      expect(
        service.countReportsForUser(userId: 'usr-aktif-123', phone: '6281270001111'),
        1,
      );
      // Mode tamu -> 0
      expect(service.countReportsForUser(userId: ''), 0);
    });
  });
}
