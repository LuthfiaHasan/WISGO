import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rancakin_mobile/features/auth/services/auth_session.dart';
import 'package:rancakin_mobile/features/trip_planner/models/open_trip_model.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/destination_panorama_sheet.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/verified_organizer_sheet.dart';
import 'package:rancakin_mobile/features/trip_planner/services/trip_eticket_store.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await MeetingReminderStore.instance.clear();
    OrganizerRatingStore.instance.clear();
  });

  group('Fase 1: KYC Lisensi Publik, VerifiedOrganizerSheet & Cleanup Dummy', () {
    test('fromBackendJson mengisi lisensi/rating live tanpa fallback dummy WA/BNSP/Jobdesk', () {
      final trip = OpenTripItem.fromBackendJson(
        <String, dynamic>{
          'id': 'st-live-1',
          'user_id': 'usr-host-1',
          'title': 'Trip Danau Kembar',
          'destination_route': 'Danau Kembar Alahan Panjang',
          'available_seats': 4,
          'quota_max': 6,
          'cost_per_person': 175000,
          'contact_wa': '',
          'verification_status': 'APPROVED',
          'host_name': 'Uda Fajar',
          'host_license_number': 'HPI-SB-2026-011',
          'host_rating': 4.85,
          'host_review_count': 4,
          'host_completed_trips': 3,
          'participant_count': 2,
        },
        finalizedTripIds: {'st-live-1'},
        reviewedTripIds: {'st-live-1'},
      );

      expect(trip.organizer.licenseNumber, 'HPI-SB-2026-011');
      expect(trip.organizer.specialCompetency, isEmpty);
      expect(trip.organizer.rating, 4.85);
      expect(trip.organizer.completedTrips, 3);
      expect(trip.organizer.phone, '-');
      expect(trip.whatsappGroupLink, isEmpty);
      expect(trip.jobdeskList, isEmpty);
      expect(trip.isReadinessFinalized, isTrue);
      expect(trip.hasReviewedOrganizer, isTrue);
      expect(trip.effectiveParticipantCount, 2);
    });

    testWidgets('VerifiedOrganizerSheet menampilkan status non-verified tanpa BNSP palsu dan tanpa 0 Trip/★ 0.0', (tester) async {
      const org = VerifiedOrganizer(
        id: 'usr-host-2',
        name: 'Host Baru',
        isVerified: false,
        verificationBadge: 'Menunggu Verifikasi Admin',
        ktpStatus: 'Menunggu Verifikasi Admin WISGO',
        licenseNumber: 'Menunggu Verifikasi',
        specialCompetency: '',
        rating: 0.0,
        completedTrips: 0,
        phone: '-',
        socialMedia: '-',
        experienceYears: 'Penyelenggara Komunitas WISGO',
        organizationName: 'Host Baru',
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VerifiedOrganizerSheet(organizer: org),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Menunggu Verifikasi Admin'), findsOneWidget);
      expect(find.textContaining('BNSP'), findsNothing);
      expect(find.textContaining('0 Trip Berhasil'), findsNothing);
      expect(find.textContaining('★ 0.0'), findsNothing);
    });

    testWidgets('DestinationPanoramaSheet tidak memakai subtitle dummy Lembah Harau', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: DestinationPanoramaSheet(
              destinationName: 'Kawasan Mandeh',
              panoramaImageUrl:
                  'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Panorama 360° Kawasan Mandeh'), findsOneWidget);
      expect(find.textContaining('Lembah Harau'), findsNothing);
    });
  });

  group('Fase 2: Sinkronisasi Kesiapan & Packing Peserta', () {
    test('OpenTripParticipant.fromJson memetakan kesiapan, packing, dan is_finalized dari server', () {
      final p = OpenTripParticipant.fromJson(<String, dynamic>{
        'user_id': 'usr-p-1',
        'full_name': 'Siti Rahma',
        'phone_number': '6281200001111',
        'booking_code': 'WISGO-OT-261210-01',
        'seat_count': 2,
        'total_paid': 300000,
        'is_schedule_ready': true,
        'readiness_done': 3,
        'readiness_total': 5,
        'packing_done': 4,
        'packing_total': 4,
        'is_finalized': true,
      });

      expect(p.isScheduleReady, isTrue);
      expect(p.readinessDone, 3);
      expect(p.readinessTotal, 5);
      expect(p.packingDone, 4);
      expect(p.packingTotal, 4);
      expect(p.isFinalized, isTrue);
    });
  });

  group('Fase 3: OrganizerRatingStore Tanpa Dummy', () {
    test('OrganizerRatingStore mulai bersih tanpa dummy rev-init-1 atau rating 4.95', () {
      final store = OrganizerRatingStore.instance;
      expect(store.allReviews, isEmpty);
      expect(store.completedTripsAsOrganizer, 0);
      expect(store.overallAccountRating, 0.0);

      store.addReview(
        OrganizerReview(
          id: 'rev-real-1',
          organizerId: 'usr-host-1',
          organizerName: 'Uda Fajar',
          tripTitle: 'Trip Danau Kembar',
          reviewerName: 'Siti Rahma',
          rating: 5,
          comment: 'Sangat baik',
          createdAt: DateTime.now(),
        ),
      );
      expect(store.allReviews.length, 1);
      expect(store.overallAccountRating, 5.0);

      store.clear();
      expect(store.allReviews, isEmpty);
      expect(store.overallAccountRating, 0.0);
    });
  });

  group('Fase 4: Persistensi Pengingat Titik Kumpul', () {
    test('MeetingReminderStore tersimpan di SharedPreferences dan dibersihkan saat logout', () async {
      final store = MeetingReminderStore.instance;
      await store.load(force: true);
      expect(store.contains('st-live-1'), isFalse);

      final active = await store.toggle('st-live-1');
      expect(active, isTrue);
      expect(store.contains('st-live-1'), isTrue);

      // Verifikasi benar-benar tersimpan di SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('wisgo_meeting_reminders'), contains('st-live-1'));

      // Logout wajib menghapus reminder & rating cache sesi
      AuthSession.instance.setGuestMode();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(store.contains('st-live-1'), isFalse);
      expect(prefs.getStringList('wisgo_meeting_reminders'), isNull);
    });
  });
}
