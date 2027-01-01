package modules

import (
	"testing"

	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/destination"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/gamification"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/scenes360"
)

func TestPointCreatorXP_ApprovalPathsAndIdempotency(t *testing.T) {
	destRepo := destination.NewRepository()
	destSvc := destination.NewService(destRepo)
	scenesRepo := scenes360.NewRepository()
	gamifRepo := gamification.NewRepository()
	gamifSvc := gamification.NewService(gamifRepo)

	destination.AttachScene360Creator(destSvc, scenesRepo)
	destination.AttachPointCreatorAwarder(destSvc, gamifSvc)

	// 1. Jalur VerifySubmissionWithOptions -> beri tepat 1 bonus POINT_CREATOR (+200 XP)
	creatorUID := "usr-creator-01"
	created, err := destSvc.CreateHiddenGem(destination.CreateHiddenGemInput{
		Name:           "Air Terjun Sarasah Baru",
		CityRegency:    "Kab. Lima Puluh Kota",
		Category:       "Hidden Gem",
		Description:    "Air terjun alami di lembah hijau dengan akses jalan setapak yang rapi.",
		Latitude:       -0.1125,
		Longitude:      100.6650,
		CoverImage:     "https://example.com/sarasah-baru.jpg",
		TipsMenjaga:    "Bawa pulang sampah pribadi.",
		VehicleAccess:  "Motor",
		TrekkingLevel:  "Sedang",
		CellularSignal: "4G Kuat",
		GuideNeed:      "Opsional",
		Contributor:    "Raka Fotografer",
		UserID:         creatorUID,
	})
	if err != nil {
		t.Fatalf("CreateHiddenGem gagal: %v", err)
	}

	// Sebelum disetujui: XP masih 0
	passBefore, err := gamifSvc.GetDigitalPassport(creatorUID)
	if err != nil {
		t.Fatalf("GetDigitalPassport sebelum verify gagal: %v", err)
	}
	if passBefore.TotalXP != 0 {
		t.Fatalf("expected 0 XP sebelum disetujui, got %d", passBefore.TotalXP)
	}

	// Verify pertama kali -> dapat +200 XP
	verified, err := destSvc.VerifySubmissionWithOptions(created.ID, "verified", 0, "Disetujui kurator")
	if err != nil || verified == nil {
		t.Fatalf("VerifySubmissionWithOptions gagal: %v", err)
	}

	passAfter, err := gamifSvc.GetDigitalPassport(creatorUID)
	if err != nil {
		t.Fatalf("GetDigitalPassport sesudah verify gagal: %v", err)
	}
	if passAfter.TotalXP != gamification.PointCreatorXPBonus {
		t.Fatalf("expected TotalXP=%d, got %d", gamification.PointCreatorXPBonus, passAfter.TotalXP)
	}

	tripsResp, err := gamifSvc.GetUserTrips(creatorUID)
	if err != nil {
		t.Fatalf("GetUserTrips gagal: %v", err)
	}
	if len(tripsResp.Trips) != 1 {
		t.Fatalf("expected 1 POINT_CREATOR trip entry, got %d", len(tripsResp.Trips))
	}
	trip := tripsResp.Trips[0]
	if trip.Source != gamification.SourcePointCreator || trip.XPEarned != gamification.PointCreatorXPBonus || trip.DestinationID != created.ID {
		t.Fatalf("unexpected POINT_CREATOR trip entry: %+v", trip)
	}

	// Verify ulang 2x -> tetap tepat 1 bonus (idempoten)
	if _, err := destSvc.VerifySubmissionWithOptions(created.ID, "verified", 0, "Verifikasi ulang"); err != nil {
		t.Fatalf("VerifySubmissionWithOptions ulang gagal: %v", err)
	}
	passRepeat, _ := gamifSvc.GetDigitalPassport(creatorUID)
	if passRepeat.TotalXP != gamification.PointCreatorXPBonus {
		t.Fatalf("expected idempotent TotalXP=%d after repeated verify, got %d", gamification.PointCreatorXPBonus, passRepeat.TotalXP)
	}

	// 2. Jalur ApproveNewTour 2x -> VerifySubmissionWithOptions -> MergeNewTours sesudah approve: tetap 1 bonus
	tourUser := "usr-creator-02"
	nt, err := destSvc.CreateNewTour(models.NewTour{
		ID:            "nt-idemp-1",
		UserID:        tourUser,
		SubmitterName: "Siti Penjelajah",
		Name:          "Puncak Bukit Bulek",
		CityRegency:   "Kab. Agam",
		Category:      "Hidden Gem",
		Description:   "Pemandangan perbukitan asri di Agam.",
		Latitude:      -0.2510,
		Longitude:     100.3120,
		PhotoURL:      "https://example.com/bukit-bulek.jpg",
		TipsMenjaga:   "Jangan memetik tanaman liar.",
	})
	if err != nil {
		t.Fatalf("CreateNewTour gagal: %v", err)
	}

	approvedDest, _, err := destSvc.ApproveNewTour(nt.ID)
	if err != nil || approvedDest == nil {
		t.Fatalf("ApproveNewTour pertama gagal: %v", err)
	}
	// Approve ke-2
	if _, _, err := destSvc.ApproveNewTour(nt.ID); err != nil {
		t.Fatalf("ApproveNewTour kedua gagal: %v", err)
	}
	// Verify sesudah approve
	if _, err := destSvc.VerifySubmissionWithOptions(approvedDest.ID, "verified", 0, "Cek ulang"); err != nil {
		t.Fatalf("Verify sesudah approve gagal: %v", err)
	}
	// Merge sesudah approve
	if _, _, err := destSvc.MergeNewTours(destination.MergeNewToursInput{
		SubmissionIDs:       []string{nt.ID},
		PrimaryDataSubmissionID: nt.ID,
		CoverPhotoSubmissionID:  nt.ID,
	}); err != nil {
		t.Fatalf("Merge sesudah approve gagal: %v", err)
	}

	passTour, _ := gamifSvc.GetDigitalPassport(tourUser)
	if passTour.TotalXP != gamification.PointCreatorXPBonus {
		t.Fatalf("expected exactly 1 bonus (%d XP) after approve+approve+verify+merge, got %d", gamification.PointCreatorXPBonus, passTour.TotalXP)
	}

	// 3. MergeNewTours 2 pengusul berbeda: hanya pengusul utama yang dapat bonus; taken_by ikut pemilik foto
	primaryUID := "usr-merge-primary"
	photoUID := "usr-merge-photo"
	ntPrimary, _ := destSvc.CreateNewTour(models.NewTour{
		ID:            "nt-merge-1",
		UserID:        primaryUID,
		SubmitterName: "Pengusul Utama",
		Name:          "Lembah Sunyi Solok",
		CityRegency:   "Kab. Solok",
		Category:      "Hidden Gem",
		Description:   "Lembah sejuk dengan sungai jernih.",
		Latitude:      -0.8800,
		Longitude:     100.6500,
		PhotoURL:      "https://example.com/lembah-1.jpg",
	})
	ntPhoto, _ := destSvc.CreateNewTour(models.NewTour{
		ID:            "nt-merge-2",
		UserID:        photoUID,
		SubmitterName: "Fotografer Kedua",
		Name:          "Lembah Sunyi Solok",
		CityRegency:   "Kab. Solok",
		Category:      "Hidden Gem",
		Description:   "Usulan duplikat dengan foto lebih tajam.",
		Latitude:      -0.8801,
		Longitude:     100.6501,
		PhotoURL:      "https://example.com/lembah-tajam.jpg",
	})

	mergedDest, _, err := destSvc.MergeNewTours(destination.MergeNewToursInput{
		SubmissionIDs:       []string{ntPrimary.ID, ntPhoto.ID},
		PrimaryDataSubmissionID: ntPrimary.ID,
		CoverPhotoSubmissionID:  ntPhoto.ID,
	})
	if err != nil || mergedDest == nil {
		t.Fatalf("MergeNewTours gagal: %v", err)
	}
	if mergedDest.TakenBy != "Fotografer Kedua" {
		t.Fatalf("expected mergedDest.TakenBy='Fotografer Kedua', got %q", mergedDest.TakenBy)
	}
	passPrimary, _ := gamifSvc.GetDigitalPassport(primaryUID)
	passPhoto, _ := gamifSvc.GetDigitalPassport(photoUID)
	if passPrimary.TotalXP != gamification.PointCreatorXPBonus {
		t.Fatalf("expected primary proposer to get %d XP, got %d", gamification.PointCreatorXPBonus, passPrimary.TotalXP)
	}
	if passPhoto.TotalXP != 0 {
		t.Fatalf("expected secondary proposer to get 0 XP, got %d", passPhoto.TotalXP)
	}

	// 4. Usulan ditolak & usulan anonim/admin -> 0 bonus, 0 error
	rejectedUID := "usr-rejected-01"
	rejDest, err := destSvc.CreateHiddenGem(destination.CreateHiddenGemInput{
		Name:           "Spot Ditolak Uji",
		CityRegency:    "Kota Padang",
		Category:       "Hidden Gem",
		Description:    "Lokasi uji yang akan ditolak kurator.",
		Latitude:       -0.9400,
		Longitude:      100.3800,
		CoverImage:     "https://example.com/ditolak.jpg",
		TipsMenjaga:    "Jaga kebersihan.",
		VehicleAccess:  "Motor",
		TrekkingLevel:  "Datar / Mudah",
		CellularSignal: "4G Kuat",
		GuideNeed:      "Opsional",
		Contributor:    "User Ditolak",
		UserID:         rejectedUID,
	})
	if err != nil {
		t.Fatalf("CreateHiddenGem (rejected) gagal: %v", err)
	}
	if _, err := destSvc.VerifySubmissionWithOptions(rejDest.ID, "rejected", 0, "Foto kurang jelas"); err != nil {
		t.Fatalf("VerifySubmissionWithOptions rejected gagal: %v", err)
	}
	passRejected, _ := gamifSvc.GetDigitalPassport(rejectedUID)
	if passRejected.TotalXP != 0 {
		t.Fatalf("expected 0 XP for rejected submission, got %d", passRejected.TotalXP)
	}

	anonDest, err := destSvc.CreateHiddenGem(destination.CreateHiddenGemInput{
		Name:           "Spot Anonim Admin",
		CityRegency:    "Kota Bukittinggi",
		Category:       "Budaya & Nagari",
		Description:    "Usulan tanpa submitted_by_user_id (anonim/admin).",
		Latitude:       -0.5120,
		Longitude:      100.4520,
		CoverImage:     "https://example.com/anon.jpg",
		TipsMenjaga:    "Jaga adat setempat.",
		VehicleAccess:  "Mobil & Motor",
		CellularSignal: "4G Kuat",
		GuideNeed:      "Opsional",
		Contributor:    "Tim Kurasi",
		UserID:         "",
	})
	if err != nil {
		t.Fatalf("CreateHiddenGem (anon) gagal: %v", err)
	}
	if _, err := destSvc.VerifySubmissionWithOptions(anonDest.ID, "verified", 0, "OK"); err != nil {
		t.Fatalf("VerifySubmissionWithOptions anon gagal: %v", err)
	}
}

func TestTakenBy_AutoFilledFromHiddenGemAndAdminEditable(t *testing.T) {
	destRepo := destination.NewRepository()
	destSvc := destination.NewService(destRepo)
	scenesRepo := scenes360.NewRepository()
	destination.AttachScene360Creator(destSvc, scenesRepo)

	created, err := destSvc.CreateHiddenGem(destination.CreateHiddenGemInput{
		Name:           "Ngarai Kredit Foto Uji",
		CityRegency:    "Kab. Agam",
		Category:       "Alam & Geopark",
		Description:    "Ngarai indah untuk menguji penyimpanan kredit foto cover dan 360.",
		Latitude:       -0.3200,
		Longitude:      100.3550,
		CoverImage:     "https://example.com/ngarai-cover.jpg",
		Panorama360URL: "https://example.com/ngarai-360.jpg",
		TipsMenjaga:    "Jangan membuang sampah ke tebing.",
		VehicleAccess:  "Mobil & Motor",
		TrekkingLevel:  "Sedang",
		CellularSignal: "4G Kuat",
		GuideNeed:      "Opsional",
		Contributor:    "Budi Fotografer",
		UserID:         "usr-photo-01",
	})
	if err != nil {
		t.Fatalf("CreateHiddenGem gagal: %v", err)
	}
	if created.TakenBy != "Budi Fotografer" {
		t.Fatalf("expected created.TakenBy='Budi Fotografer', got %q", created.TakenBy)
	}
	if len(created.Scenes360) != 1 || created.Scenes360[0].TakenBy != "Budi Fotografer" {
		t.Fatalf("expected Scene360.TakenBy='Budi Fotografer', got %+v", created.Scenes360)
	}
	savedScenes := scenesRepo.GetScenes360ByDestinationID(created.ID, created.Name, created.CityRegency)
	if len(savedScenes) == 0 || savedScenes[0].TakenBy != "Budi Fotografer" {
		t.Fatalf("expected persisted scenes360 TakenBy='Budi Fotografer', got %+v", savedScenes)
	}

	// Admin dapat mengubah taken_by lewat jalur edit CMS yang sudah ada
	updated, err := destSvc.UpdateCMS(created.ID, models.Destination{
		TakenBy: "Fotografer Resmi Dispar",
	})
	if err != nil || updated == nil {
		t.Fatalf("UpdateCMS taken_by gagal: %v", err)
	}
	if updated.TakenBy != "Fotografer Resmi Dispar" {
		t.Fatalf("expected updated.TakenBy='Fotografer Resmi Dispar', got %q", updated.TakenBy)
	}
}

func TestPointCreatorXP_DualWriteHiddenGemAndNewTourNoDoubleAward(t *testing.T) {
	gamifRepo := gamification.NewRepository()
	gamifSvc := gamification.NewService(gamifRepo)
	destRepo := destination.NewRepository()
	destSvc := destination.NewService(destRepo)
	destination.AttachPointCreatorAwarder(destSvc, gamifSvc)

	uid := "usr-dual-write-01"
	created, err := destSvc.CreateHiddenGem(destination.CreateHiddenGemInput{
		Name:           "Lembah Dual Write Uji",
		CityRegency:    "Kab. Agam",
		Category:       "Hidden Gem",
		Description:    "Menguji idempotensi jalur VerifySubmission + ApproveNewTour + MergeNewTours.",
		Latitude:       -0.2800,
		Longitude:      100.3300,
		CoverImage:     "https://example.com/dual.jpg",
		TipsMenjaga:    "Jaga kelestarian.",
		VehicleAccess:  "Motor",
		TrekkingLevel:  "Mudah",
		CellularSignal: "4G Kuat",
		GuideNeed:      "Mandiri",
		Contributor:    "Pengusul Dual",
		UserID:         uid,
	})
	if err != nil {
		t.Fatalf("CreateHiddenGem gagal: %v", err)
	}

	// 1. Admin menyetujui via VerifySubmissionWithOptions -> +200 XP
	if _, err := destSvc.VerifySubmissionWithOptions(created.ID, "verified", 0, "Disetujui"); err != nil {
		t.Fatalf("VerifySubmissionWithOptions gagal: %v", err)
	}
	// 2. Admin memanggil ApproveNewTour & MergeNewTours pada mirror nt-<id> -> tetap reuse dest yang sama, 0 XP tambahan
	mirrorID := "nt-" + created.ID
	approvedDest, _, err := destSvc.ApproveNewTour(mirrorID)
	if err != nil {
		t.Fatalf("ApproveNewTour(mirror) gagal: %v", err)
	}
	if approvedDest.ID != created.ID {
		t.Fatalf("ApproveNewTour(mirror) seharusnya reuse destination ID %s, dapat %s", created.ID, approvedDest.ID)
	}
	mergedDest, _, err := destSvc.MergeNewTours(destination.MergeNewToursInput{
		SubmissionIDs:           []string{mirrorID},
		PrimaryDataSubmissionID: mirrorID,
		CoverPhotoSubmissionID:  mirrorID,
	})
	if err != nil {
		t.Fatalf("MergeNewTours(mirror) gagal: %v", err)
	}
	if mergedDest.ID != created.ID {
		t.Fatalf("MergeNewTours(mirror) seharusnya reuse destination ID %s, dapat %s", created.ID, mergedDest.ID)
	}

	passport, err := gamifSvc.GetDigitalPassport(uid)
	if err != nil {
		t.Fatalf("GetDigitalPassport gagal: %v", err)
	}
	if passport.TotalXP != gamification.PointCreatorXPBonus {
		t.Fatalf("double XP terdeteksi: diharapkan %d XP, dapat %d XP", gamification.PointCreatorXPBonus, passport.TotalXP)
	}
}
