package gamification

import (
	"context"
	"testing"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/push"
)

type spyCertificateNotifier struct {
	events []push.CertificateIssuedEvent
}

func (s *spyCertificateNotifier) NotifyCertificateIssued(_ context.Context, ev push.CertificateIssuedEvent) error {
	s.events = append(s.events, ev)
	return nil
}

func TestTier5AutoCertificate_AllFiveMandatoryScenarios(t *testing.T) {
	repo := NewRepository()
	svc := NewService(repo).(*service)
	simNow := time.Date(2027, 1, 2, 8, 0, 0, 0, time.UTC)
	svc.setNowFunc(func() time.Time {
		simNow = simNow.Add(2 * time.Hour)
		return simNow
	})
	spy := &spyCertificateNotifier{}
	AttachCertificateNotifier(svc, spy)

	// Skenario 1: User di bawah ambang Tier 5 (default min_xp=2000) -> tidak ada sertifikat, tidak ada notifikasi
	uid := "usr-tier5-checkin"
	if _, err := svc.ValidateGPSCheckIn(CheckInRequest{
		UserID:        uid,
		DestinationID: "dest-001",
		Latitude:      -0.1023,
		Longitude:     100.6728,
	}); err != nil {
		t.Fatalf("check-in awal gagal: %v", err)
	}

	passBelow, err := svc.GetDigitalPassport(uid)
	if err != nil {
		t.Fatalf("GetDigitalPassport gagal: %v", err)
	}
	if passBelow.CertificateIssued || passBelow.Certificate != nil || passBelow.IsEligibleForCertificate {
		t.Fatalf("diharapkan belum ada sertifikat saat XP=%d < %d, got %+v", passBelow.TotalXP, passBelow.Tier5MinXP, passBelow)
	}
	if passBelow.Tier5MinXP != 2000 || passBelow.XPToTier5 != 1950 {
		t.Fatalf("expected tier5_min_xp=2000 xp_to_tier5=1950, got %d / %d", passBelow.Tier5MinXP, passBelow.XPToTier5)
	}
	if len(spy.events) != 0 {
		t.Fatalf("expected 0 notifikasi sebelum Tier 5, got %d", len(spy.events))
	}
	if _, _, err := svc.GenerateGovernorCertificate(CertificateRequest{UserID: uid, FullName: "Budi"}); err == nil {
		t.Fatalf("expected error saat klaim di bawah ambang Tier 5")
	}

	// Skenario 2: Melewati ambang Tier 5 via check-in (setelah XP = 1950 lalu check-in +50 XP -> 2000 XP)
	if _, err := repo.VerifyUserXP(uid, "admin", VerifyUserXPRequest{DestinationName: "Seed XP", XPDelta: 1900}); err != nil {
		t.Fatalf("seed XP gagal: %v", err)
	}
	// Masih 1950 XP -> belum terbit
	if _, exists := svc.GetIssuedCertificate(uid); exists {
		t.Fatalf("belum boleh terbit pada 1950 XP")
	}
	// Check-in kedua (+50 XP -> 2000 XP) -> sertifikat terbit OTOMATIS tepat satu + notifikasi tepat satu
	if _, err := svc.ValidateGPSCheckIn(CheckInRequest{
		UserID:        uid,
		DestinationID: "dest-002",
		Latitude:      -0.30519,
		Longitude:     100.36947,
	}); err != nil {
		t.Fatalf("check-in pemicu Tier 5 gagal: %v", err)
	}

	certAuto, issued := svc.GetIssuedCertificate(uid)
	if !issued || certAuto == nil || certAuto.CertificateID == "" {
		t.Fatalf("expected sertifikat otomatis terbit saat melewati Tier 5 via check-in")
	}
	if len(spy.events) != 1 {
		t.Fatalf("expected tepat 1 notifikasi saat sertifikat pertama kali terbit, got %d", len(spy.events))
	}
	if spy.events[0].UserID != uid || spy.events[0].CertificateID != certAuto.CertificateID {
		t.Fatalf("event notifikasi tidak sesuai: %+v", spy.events[0])
	}

	passTier5, err := svc.GetDigitalPassport(uid)
	if err != nil {
		t.Fatalf("GetDigitalPassport Tier 5 gagal: %v", err)
	}
	if !passTier5.CertificateIssued || passTier5.Certificate == nil || passTier5.Certificate.CertificateID != certAuto.CertificateID || passTier5.XPToTier5 != 0 || passTier5.CurrentLevel != 5 {
		t.Fatalf("respons paspor Tier 5 tidak sesuai: %+v", passTier5)
	}

	// Skenario 3: Melewati ambang lagi (check-in, bonus pembuat titik) & panggil endpoint sertifikat berulang -> idempoten, 0 duplikat, 0 notif ulang
	if _, err := svc.ValidateGPSCheckIn(CheckInRequest{
		UserID:        uid,
		DestinationID: "dest-003",
		Latitude:      -0.47126,
		Longitude:     100.62142,
	}); err != nil {
		t.Fatalf("check-in tambahan gagal: %v", err)
	}
	if _, err := svc.AwardPointCreatorXP(uid, "dest-new-xp", "Air Terjun Baru"); err != nil {
		t.Fatalf("AwardPointCreatorXP gagal: %v", err)
	}
	certRepeat, alreadyExisted, err := svc.GenerateGovernorCertificate(CertificateRequest{UserID: uid, FullName: "Budi"})
	if err != nil || !alreadyExisted || certRepeat == nil || certRepeat.CertificateID != certAuto.CertificateID {
		t.Fatalf("expected sertifikat identik & alreadyExisted=true, got cert=%+v already=%v err=%v", certRepeat, alreadyExisted, err)
	}
	if len(spy.events) != 1 {
		t.Fatalf("expected tetap tepat 1 notifikasi (tidak ada duplikat), got %d", len(spy.events))
	}

	// Skenario 4: User lama yang sertifikatnya sudah terbit dengan kriteria stempel (XP di bawah Tier 5) tetap bisa lihat & unduh
	legacyUID := "usr-legacy-cert"
	legacyCert := CertificateResponse{
		CertificateID:     "WISGO-GUB-SB-2025-9999",
		RecipientName:     "Wisatawan Lama",
		IssuedAt:          time.Date(2025, 10, 1, 0, 0, 0, 0, time.UTC),
		TotalSpotsVisited: 10,
		SignatoryTitle:    "Gubernur Sumatera Barat",
		SignatoryName:     "H. Mahyeldi Ansharullah, S.P.",
		VerificationURL:   "https://wisgo.sumbarprov.go.id/verify/cert/WISGO-GUB-SB-2025-9999",
		QRCodeURL:         "https://api.wisgo.sumbarprov.go.id/api/v1/certificates/verify-qr?id=WISGO-GUB-SB-2025-9999",
		PDFDownloadURL:    "/api/v1/gamification/certificate/download?user_id=" + legacyUID,
	}
	if inserted, err := repo.SaveCertificate(legacyUID, legacyCert); err != nil || !inserted {
		t.Fatalf("gagal seed sertifikat user lama: inserted=%v err=%v", inserted, err)
	}
	legacyPass, err := svc.GetDigitalPassport(legacyUID)
	if err != nil {
		t.Fatalf("GetDigitalPassport user lama gagal: %v", err)
	}
	if !legacyPass.CertificateIssued || !legacyPass.IsEligibleForCertificate || legacyPass.Certificate == nil || legacyPass.Certificate.CertificateID != legacyCert.CertificateID {
		t.Fatalf("hak user lama tercabut atau tidak terbaca di paspor: %+v", legacyPass)
	}
	gotLegacy, already, err := svc.GenerateGovernorCertificate(CertificateRequest{UserID: legacyUID})
	if err != nil || !already || gotLegacy == nil || gotLegacy.CertificateID != legacyCert.CertificateID {
		t.Fatalf("user lama harus tetap bisa mengakses sertifikat eksisting: got=%+v already=%v err=%v", gotLegacy, already, err)
	}

	// Skenario 5: Ambang dibaca dinamis dari adventurer_levels (ubah min_xp level 5 -> 200 XP)
	if _, err := svc.UpdateAdventurerLevel(5, UpdateAdventurerLevelRequest{
		Name:           "Wanderer",
		Title:          "Level 5 – Wanderer",
		MinTrips:       5,
		MinCheckpoints: 5,
		MinXP:          200,
		MaxXP:          3000,
	}); err != nil {
		t.Fatalf("UpdateAdventurerLevel level 5 gagal: %v", err)
	}

	dynUID := "usr-dynamic-threshold"
	// Bonus pembuat titik = 200 XP -> langsung melewati ambang baru 200 XP dan otomatis menerbitkan sertifikat!
	awarded, err := svc.AwardPointCreatorXP(dynUID, "dest-dyn-1", "Puncak Dinamis")
	if err != nil || !awarded {
		t.Fatalf("AwardPointCreatorXP gagal: awarded=%v err=%v", awarded, err)
	}
	dynCert, dynIssued := svc.GetIssuedCertificate(dynUID)
	if !dynIssued || dynCert == nil {
		t.Fatalf("expected sertifikat otomatis terbit saat min_xp Level 5 diubah ke 200 tanpa ubah kode")
	}
	if len(spy.events) != 2 || spy.events[1].UserID != dynUID {
		t.Fatalf("expected notifikasi ke-2 untuk user dinamis, got %+v", spy.events)
	}
}
