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

    testWidgets('DestinationClosureReportSheet renders and submits report', (tester) async {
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
      expect(find.text('Laporkan Kondisi Destinasi'), findsOneWidget);
      expect(find.text('Bencana Galodo & Lahar Dingin'), findsOneWidget);

      // Masukkan penjelasan
      await tester.enterText(
        find.byType(TextField).first,
        'Lokasi terkena galodo parah dan tidak bisa diakses.',
      );
      await tester.pumpAndSettle();

      // Tap Kirim Laporan
      await tester.ensureVisible(find.text('Kirim Laporan Validasi Lapangan'));
      await tester.tap(find.text('Kirim Laporan Validasi Lapangan'));
      await tester.pumpAndSettle();

      expect(find.text('Laporan Diterima'), findsOneWidget);
      expect(find.text('Setujui & Tutup Lokasi (Admin)'), findsOneWidget);

      // Tap Setujui & Tutup Lokasi (Admin)
      await tester.tap(find.text('Setujui & Tutup Lokasi (Admin)'));
      await tester.pumpAndSettle();

      expect(wasProcessed, isTrue);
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
        const MaterialApp(
          home: SavedPlacesScreen(
            initialTabIndex: 0,
            initialLoading: false,
            initialOfflineMode: false,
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
  });
}
