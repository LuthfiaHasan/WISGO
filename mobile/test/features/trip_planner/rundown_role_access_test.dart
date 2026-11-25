import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/features/trip_planner/models/open_trip_model.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/trip_planner_detail_sheet.dart';

OpenTripItem _buildTestTrip({
  String hostUserId = 'host-001',
  List<RundownProposal>? proposals,
}) {
  return OpenTripItem(
    id: 'trip-role-test-01',
    hostUserId: hostUserId,
    title: 'Eksplor Tebing Lembah Harau',
    singleDestination: 'Lembah Harau',
    coverUrl: 'https://example.com/harau.jpg',
    departureDate: 'Sabtu, 28 Nov 2026',
    returnDate: 'Minggu, 29 Nov 2026',
    departureTime: '06.00 WIB',
    duration: '2 Hari 1 Malam',
    meetingPointName: 'Rest Area Simpang Harau',
    meetingPointAddress: 'Kab. Lima Puluh Kota',
    meetingPointLat: -0.1132,
    meetingPointLng: 100.6721,
    googleMapsUrl: 'https://maps.google.com/?q=-0.1132,100.6721',
    pricePerPerson: 135000,
    quotaMax: 8,
    quotaFilled: 3,
    organizer: const VerifiedOrganizer(
      id: 'org-01',
      name: 'Rahmat Hidayat',
      licenseNumber: 'HPI-SB-001',
      phone: '08127578953',
      organizationName: 'Komunitas Pemandu Harau',
    ),
    offlineRules: const [
      OfflineTripRule(
        title: 'Toleransi 15 Menit',
        ruleDescription: 'Hadir tepat waktu di titik kumpul.',
        iconCode: 'schedule',
      ),
    ],
    itinerary: [
      TripItineraryStep(
        id: 'rd-1',
        time: '06.00 - 07.00 WIB',
        activity: 'Kumpul & Briefing Rombongan',
        location: 'Rest Area Simpang Harau',
        notes: 'Presensi dan pembagian name-tag.',
        status: 'Akan Datang',
        icon: Icons.flag_rounded,
      ),
    ],
    rundownProposals: proposals,
    readinessChecklist: [
      TripReadinessItem(
        id: 'r-1',
        title: 'Konfirmasi Transportasi',
        description: 'Hiace AC siap berangkat',
        isDone: true,
        category: 'Transportasi',
      ),
    ],
    jobdeskList: [
      TripJobdeskItem(
        id: 'j-1',
        roleTitle: 'Tour Leader',
        picName: 'Rahmat Hidayat',
        picRole: 'Penyelenggara',
        tasks: ['Koordinasi rombongan'],
        status: 'Siap',
        icon: Icons.person_pin_circle_rounded,
      ),
    ],
    packingList: [
      TripPackingItem(
        id: 'p-1',
        category: 'Pakaian & Alas Kaki',
        itemName: 'Jaket Windbreaker',
        isPacked: false,
      ),
    ],
    messages: [
      TripChatMessage(
        id: 'm-1',
        senderName: 'Host Harau',
        senderRole: 'Host',
        message: 'Selamat bergabung!',
        timestamp: '08.00 WIB',
      ),
    ],
    whatsappGroupLink: 'https://chat.whatsapp.com/test',
  );
}

void main() {
  group('Rundown Role Access Control Tests (Tamu vs Peserta Terdaftar vs Host)', () {
    tearDown(() {
      ApiConfig.clearAuth();
    });

    testWidgets(
      '1. Tamu / Non-Peserta: rundown murni read-only dan banner gabung tampil',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        ApiConfig.clearAuth();
        final trip = _buildTestTrip(hostUserId: 'host-001');

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TripPlannerDetailSheet(trip: trip, isJoined: false),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Kumpul & Briefing Rombongan'), findsOneWidget);
        expect(find.byKey(const Key('btn_host_add_rundown')), findsNothing);
        expect(find.byKey(const Key('btn_propose_rundown')), findsNothing);
        expect(find.byIcon(Icons.edit_rounded), findsNothing);
        expect(find.byIcon(Icons.delete_outline_rounded), findsNothing);
        expect(
          find.byKey(const Key('banner_join_to_propose_rundown')),
          findsOneWidget,
        );
        expect(
          find.text(
            'Gabung Open Trip terlebih dahulu untuk mengajukan usulan rundown ke Host.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '2. Peserta Terdaftar (isJoined: true): tidak melihat kontrol Host, dapat mengajukan usulan rundown',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        ApiConfig.setAuthSession(
          token: 'jwt-participant-01',
          user: const UserProfile(
            id: 'peserta-002',
            phoneNumber: '081399887766',
            fullName: 'Siti Rahma',
          ),
        );

        final trip = _buildTestTrip(hostUserId: 'host-001');

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TripPlannerDetailSheet(trip: trip, isJoined: true),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tidak melihat tombol Host & timeline read-only
        expect(find.byKey(const Key('btn_host_add_rundown')), findsNothing);
        expect(find.byIcon(Icons.edit_rounded), findsNothing);
        expect(find.byIcon(Icons.delete_outline_rounded), findsNothing);
        expect(
          find.byKey(const Key('banner_join_to_propose_rundown')),
          findsNothing,
        );

        // Melihat tombol Ajukan Usulan Rundown ke Host
        final proposeBtn = find.byKey(const Key('btn_propose_rundown'));
        expect(proposeBtn, findsOneWidget);

        await tester.tap(proposeBtn);
        await tester.pumpAndSettle();

        // Isi form usulan dan kirim
        await tester.enterText(
          find.byKey(const Key('field_proposal_time')),
          '15.00 - 16.30 WIB',
        );
        await tester.enterText(
          find.byKey(const Key('field_proposal_activity')),
          'Singgah Foto Sunset Sarasah Bunta',
        );
        await tester.enterText(
          find.byKey(const Key('field_proposal_location')),
          'Spot Sarasah Bunta',
        );
        await tester.enterText(
          find.byKey(const Key('field_proposal_notes')),
          'Cahaya sore sangat bagus untuk foto grup',
        );

        await tester.tap(find.byKey(const Key('btn_submit_proposal')));
        await tester.pumpAndSettle();

        // Muncul di section_participant_proposals dengan status Menunggu Persetujuan Host
        expect(
          find.byKey(const Key('section_participant_proposals')),
          findsOneWidget,
        );
        expect(find.text('Singgah Foto Sunset Sarasah Bunta'), findsOneWidget);
        expect(find.text('Menunggu Persetujuan Host'), findsOneWidget);
      },
    );

    testWidgets(
      '3. Host (userId == currentUserId): melihat kontrol penuh Host, dapat Setujui dan Tolak usulan peserta',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        ApiConfig.setAuthSession(
          token: 'jwt-host-01',
          user: const UserProfile(
            id: 'host-001',
            phoneNumber: '08127578953',
            fullName: 'Rahmat Hidayat',
          ),
        );

        final trip = _buildTestTrip(
          hostUserId: 'host-001',
          proposals: [
            RundownProposal(
              id: 'prop-approve-1',
              tripId: 'trip-role-test-01',
              proposerId: 'peserta-002',
              proposerName: 'Siti Rahma',
              time: '14.00 - 15.30 WIB',
              activity: 'Mencicipi Kopi Kawa Daun Harau',
              location: 'Kedai Kawa Nagari',
              notes: 'Istirahat sore sebelum pulang',
              status: 'PENDING',
            ),
            RundownProposal(
              id: 'prop-reject-2',
              tripId: 'trip-role-test-01',
              proposerId: 'peserta-003',
              proposerName: 'Doni Pratama',
              time: '22.00 - 23.30 WIB',
              activity: 'Trekking Malam Tanpa Pemandu',
              location: 'Hutan Tebing Utara',
              notes: 'Eksplorasi malam',
              status: 'PENDING',
            ),
          ],
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TripPlannerDetailSheet(trip: trip, isJoined: false),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Host melihat tombol Tambah Rundown, aksi Edit/Hapus, dan seksi Usulan Rundown Peserta
        expect(find.byKey(const Key('btn_host_add_rundown')), findsOneWidget);
        expect(find.byIcon(Icons.edit_rounded), findsOneWidget);
        expect(find.byIcon(Icons.delete_outline_rounded), findsOneWidget);
        expect(
          find.byKey(const Key('section_host_rundown_proposals')),
          findsOneWidget,
        );
        expect(find.text('Usulan Rundown Peserta (2)'), findsOneWidget);

        // 1) Setujui usulan pertama -> otomatis masuk ke timeline resmi
        final initialItineraryCount = trip.itinerary.length;
        await tester.tap(
          find.byKey(const Key('btn_approve_proposal_prop-approve-1')),
        );
        await tester.pumpAndSettle();

        expect(trip.itinerary.length, initialItineraryCount + 1);
        expect(
          trip.itinerary.any(
            (s) => s.activity == 'Mencicipi Kopi Kawa Daun Harau',
          ),
          isTrue,
        );
        expect(find.text('Usulan Rundown Peserta (1)'), findsOneWidget);

        // 2) Tolak usulan kedua -> dihapus dari daftar pending tanpa masuk timeline
        await tester.tap(
          find.byKey(const Key('btn_reject_proposal_prop-reject-2')),
        );
        await tester.pumpAndSettle();

        expect(trip.itinerary.length, initialItineraryCount + 1);
        expect(
          trip.itinerary.any(
            (s) => s.activity == 'Trekking Malam Tanpa Pemandu',
          ),
          isFalse,
        );
        expect(
          find.byKey(const Key('section_host_rundown_proposals')),
          findsNothing,
        );
      },
    );
  });
}
