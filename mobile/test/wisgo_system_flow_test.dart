import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rancakin_mobile/features/auth/services/auth_session.dart';
import 'package:rancakin_mobile/features/fair_price/data/models/fair_price_tariff_model.dart';
import 'package:rancakin_mobile/features/fe1_visual_map/destination_detail/destination_detail_screen.dart';
import 'package:rancakin_mobile/features/fe1_visual_map/map_explore_shunlu/widgets/sumbar_real_map_widget.dart';
import 'package:rancakin_mobile/features/reports/presentation/widgets/destination_closure_report_sheet.dart';
import 'package:rancakin_mobile/features/reports/services/destination_closure_report_service.dart';
import 'package:rancakin_mobile/features/saved/presentation/screens/saved_places_screen.dart';
import 'package:rancakin_mobile/features/trip_planner/models/open_trip_model.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/open_trip_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('WISGO End-to-End Connected System Flows', () {
    testWidgets(
      'Alur Lapor Lokasi Tutup -> Penutupan Destinasi -> Beranda Abu-abu & Pop-up + Notifikasi + Guard Trip Go + Peta',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 932));
        AuthSession.instance.setAuthenticatedUser(
          name: 'Rian Pratama',
          phone: '081270008899',
          persist: false,
          authToken: 'test-jwt-system-flow-1',
        );

        final nearest = List<SavedDestinationModel>.from(kAllSumbarDestinations)
          ..sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
        final targetPlace = nearest.first;

        // 1. Mount Beranda (SavedPlacesScreen)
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

        // Pastikan status awal lokasi belum ditutup
        DestinationClosureReportService.instance.reopenDestination(targetPlace.id);
        await tester.pumpAndSettle();

        // 2. Simulasi buka Lapor Lokasi Tutup / Bencana (tanpa preset: dropdown aktif)
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            home: const Scaffold(
              body: DestinationClosureReportSheet(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(DropdownButton<String>), findsOneWidget);

        // Buka via modal bottom sheet dengan targetPlace (seperti dari Detail Destinasi)
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      showModalBottomSheet(
                        context: ctx,
                        isScrollControlled: true,
                        builder: (_) => DestinationClosureReportSheet(
                          destination: targetPlace,
                        ),
                      );
                    },
                    child: const Text('Buka Lapor'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Buka Lapor'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).at(0), 'Galodo Lahar Dingin');
        await tester.ensureVisible(find.text('Upload Foto'));
        await tester.tap(find.text('Upload Foto'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byType(TextField).at(1),
          'Jembatan akses putus dan area wisata tertimbun lumpur.',
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Kirim Laporan Validasi Lapangan'));
        await tester.tap(find.text('Kirim Laporan Validasi Lapangan'));
        await tester.pumpAndSettle();

        expect(find.text('Laporan Kamu Sudah Dikirim'), findsOneWidget);
        await tester.tap(find.text('Setujui & Tutup Lokasi (Admin)'));
        await tester.pumpAndSettle();

        expect(
          DestinationClosureReportService.instance.isDestinationClosed(targetPlace.id),
          isTrue,
        );

        // 3. Cek Beranda menampilkan badge DITUTUP & pop-up saat diklik + Notifikasi masuk
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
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
        await tester.tap(find.text('DITUTUP').first);
        await tester.pumpAndSettle();

        expect(find.text('Lokasi Wisata Ditutup'), findsOneWidget);
        expect(find.textContaining('Galodo Lahar Dingin'), findsWidgets);
        await tester.tap(find.text('Mengerti'));
        await tester.pumpAndSettle();

        // 4. Cek DestinationDetailScreen terhubung banner penutupan
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            home: DestinationDetailScreen(
              destination: targetPlace.toFe1Destination(),
              fullData: targetPlace,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('DESTINASI RESMI DITUTUP PERMANEN'), findsOneWidget);

        // 5. Cek Trip Go terhubung dengan closure guard saat Daftar & Bayar
        final closedTrip = kMockOpenTrips.first.copyWith(
          destinationId: targetPlace.id,
          singleDestination: targetPlace.title,
        );
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: OpenTripCard(trip: closedTrip),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Daftar & Bayar'));
        await tester.tap(find.text('Daftar & Bayar'));
        await tester.pumpAndSettle();
        expect(find.text('Pendaftaran Trip Go Ditangguhkan'), findsOneWidget);
        await tester.tap(find.text('Mengerti'));
        await tester.pumpAndSettle();

        // 6. Cek Peta SumbarRealMapWidget menampilkan status DITUTUP
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            home: Scaffold(
              body: SumbarRealMapWidget(
                height: 460,
                selectedDestinationId: targetPlace.id,
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.textContaining('DITUTUP'), findsWidgets);

        // Bersihkan state
        DestinationClosureReportService.instance.reopenDestination(targetPlace.id);
      },
    );
  });
}
