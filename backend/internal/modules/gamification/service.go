package gamification

import (
	"errors"
	"fmt"
	"math"
	"strings"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

const (
	CheckInXPBonus     = 50
	CheckInPointsBonus = 100
)

// GPSCheckInError error saat jarak GPS melampaui batas maksimal radius validasi 200m
type GPSCheckInError struct {
	Distance float64
	SpotName string
}

func (e *GPSCheckInError) Error() string {
	return fmt.Sprintf("Check-in ditolak (Anti-Fake GPS): Lokasi Anda berjarak %.1f meter dari %s (Maksimal radius valid 200 meter)", e.Distance, e.SpotName)
}

// IneligibleCertificateError error saat stempel belum mencukupi untuk penerbitan sertifikat
type IneligibleCertificateError struct {
	Collected int
	Required  int
}

func (e *IneligibleCertificateError) Error() string {
	return fmt.Sprintf("Sertifikat belum dapat diterbitkan. Anda baru mengumpulkan %d dari %d stempel titik ikonik Minangkabau.", e.Collected, e.Required)
}

// Service antarmuka logika bisnis Paspor Digital Minang, Anti-Fake GPS, dan Sertifikat Gubernur
type Service interface {
	GetIconicSpots() []models.IconicSpotItem
	UpdateIconicSpots(req UpdateIconicSpotsRequest) ([]models.IconicSpotItem, error)
	ValidateGPSCheckIn(req CheckInRequest) (*CheckInResponse, error)
	GetDigitalPassport(userID string) (*PassportSummaryResponse, error)
	GenerateGovernorCertificate(req CertificateRequest) (*CertificateResponse, bool, error) // bool isAlreadyIssued
	GetIssuedCertificate(userID string) (*CertificateResponse, bool)
	GetLeaderboard(limit int) ([]LeaderboardEntry, error)
}

type service struct {
	repo Repository
}

// NewService membuat instance service baru
func NewService(repo Repository) Service {
	return &service{repo: repo}
}

func (s *service) GetIconicSpots() []models.IconicSpotItem {
	return s.repo.GetIconicSpots()
}

func (s *service) UpdateIconicSpots(req UpdateIconicSpotsRequest) ([]models.IconicSpotItem, error) {
	if len(req.Spots) == 0 {
		return nil, errors.New("daftar destinasi ikonik tidak boleh kosong")
	}
	return s.repo.SetIconicSpots(req.Spots, req.UpdatedBy)
}

func (s *service) ValidateGPSCheckIn(req CheckInRequest) (*CheckInResponse, error) {
	userID := strings.TrimSpace(req.UserID)
	destID := strings.TrimSpace(req.DestinationID)
	if destID == "" {
		destID = strings.TrimSpace(req.QRPlacardCode)
	}
	if userID == "" || destID == "" {
		return nil, errors.New("user_id dan destination_id atau qr_placard_code wajib diisi")
	}

	// Normalisasi koordinat jika dikirim sebagai user_latitude / user_longitude
	if req.Latitude == 0 && req.UserLatitude != 0 {
		req.Latitude = req.UserLatitude
	}
	if req.Longitude == 0 && req.UserLongitude != 0 {
		req.Longitude = req.UserLongitude
	}

	if req.Latitude == 0 && req.Longitude == 0 {
		return nil, errors.New("koordinat GPS (latitude dan longitude) wajib disertakan")
	}

	targetSpot, exists := s.repo.GetSpotByID(destID)
	if !exists {
		return nil, fmt.Errorf("titik destinasi '%s' tidak ditemukan dalam daftar Paspor Digital Minang", destID)
	}

	// Hitung jarak Haversine dalam meter
	distance := common.CalculateHaversineDistance(req.Latitude, req.Longitude, targetSpot.Latitude, targetSpot.Longitude)

	// Validasi Anti-Fake GPS (radius <= 200.0m)
	if distance > 200.0 {
		return nil, &GPSCheckInError{
			Distance: distance,
			SpotName: targetSpot.Name,
		}
	}

	now := time.Now()
	isNew, err := s.repo.AddPassportStamp(userID, targetSpot.ID, now)
	if err != nil {
		return nil, err
	}

	userStamps := s.repo.GetUserPassportStamps(userID)
	allSpots := s.repo.GetIconicSpots()
	activeStampCount := countActiveStamps(allSpots, userStamps)

	xpEarned := 0
	pointsEarned := 0
	checkedInAt := now
	if isNew {
		xpEarned = CheckInXPBonus
		pointsEarned = CheckInPointsBonus
	} else if existingTime, ok := userStamps[targetSpot.ID]; ok {
		checkedInAt = existingTime
	}

	return &CheckInResponse{
		DestinationID:    targetSpot.ID,
		DestinationName:  targetSpot.Name,
		DistanceMeters:   math.Round(distance*10) / 10,
		IsWithinRadius:   true,
		AlreadyCheckedIn: !isNew,
		XPEarned:         xpEarned,
		PointsEarned:     pointsEarned,
		CheckedInAt:      checkedInAt,
		BadgeEarned:      targetSpot.BadgeName,
		TotalStamps:      activeStampCount,
		MaxStamps:        len(allSpots),
	}, nil
}

func countActiveStamps(allSpots []models.IconicSpotItem, userStamps map[string]time.Time) int {
	count := 0
	for _, spot := range allSpots {
		if _, ok := userStamps[spot.ID]; ok {
			count++
		}
	}
	return count
}

func (s *service) GetDigitalPassport(userID string) (*PassportSummaryResponse, error) {
	uid := strings.TrimSpace(userID)
	if uid == "" {
		return nil, errors.New("user_id wajib disertakan untuk memuat Paspor Digital")
	}

	allSpots := s.repo.GetIconicSpots()
	userStamps := s.repo.GetUserPassportStamps(uid)
	totalRequired := len(allSpots)
	if totalRequired == 0 {
		totalRequired = 10
	}

	spots := make([]models.IconicSpotItem, len(allSpots))
	totalStamps := 0
	for i, spot := range allSpots {
		item := spot
		if stampTime, ok := userStamps[spot.ID]; ok {
			item.IsCompleted = true
			t := stampTime
			item.CompletedAt = &t
			totalStamps++
		} else {
			item.IsCompleted = false
			item.CompletedAt = nil
		}
		spots[i] = item
	}

	percent := (float64(totalStamps) / float64(totalRequired)) * 100.0
	if percent > 100.0 {
		percent = 100.0
	}

	return &PassportSummaryResponse{
		UserID:                   uid,
		TotalStamps:              totalStamps,
		RequiredStamps:           totalRequired,
		CompletionPercentage:     math.Round(percent*10) / 10,
		IsEligibleForCertificate: totalStamps >= totalRequired,
		Spots:                    spots,
	}, nil
}

func (s *service) GenerateGovernorCertificate(req CertificateRequest) (*CertificateResponse, bool, error) {
	userID := strings.TrimSpace(req.UserID)
	if userID == "" {
		return nil, false, errors.New("user_id wajib disertakan untuk menerbitkan sertifikat")
	}

	fullName := strings.TrimSpace(req.FullName)
	if fullName == "" {
		fullName = "Wisatawan Teladan Ranah Minang"
	}

	// Cek apakah sudah pernah diterbitkan sebelumnya
	if cert, exists := s.repo.GetCertificate(userID); exists {
		return cert, true, nil
	}

	userStamps := s.repo.GetUserPassportStamps(userID)
	allSpots := s.repo.GetIconicSpots()
	totalStamps := countActiveStamps(allSpots, userStamps)
	requiredStamps := len(allSpots)
	if requiredStamps == 0 {
		requiredStamps = 10
	}

	// Validasi kelayakan: harus sudah mengumpulkan seluruh titik ikonik aktif
	if totalStamps < requiredStamps {
		return nil, false, &IneligibleCertificateError{
			Collected: totalStamps,
			Required:  requiredStamps,
		}
	}

	certID := fmt.Sprintf("WISGO-GUB-SB-%d-%04d", time.Now().Year(), time.Now().UnixNano()%10000)
	now := time.Now()

	cert := CertificateResponse{
		CertificateID:     certID,
		RecipientName:     fullName,
		IssuedAt:          now,
		TotalSpotsVisited: totalStamps,
		SignatoryTitle:    "Gubernur Sumatera Barat & Kepala Dinas Pariwisata Prov. Sumbar",
		SignatoryName:     "H. Mahyeldi Ansharullah, S.P. (Gubernur Sumbar)",
		VerificationURL:   fmt.Sprintf("https://wisgo.sumbarprov.go.id/verify/cert/%s", certID),
		QRCodeURL:         fmt.Sprintf("https://api.wisgo.sumbarprov.go.id/api/v1/certificates/verify-qr?id=%s", certID),
		PDFDownloadURL:    fmt.Sprintf("/api/v1/gamification/certificate/download?user_id=%s", userID),
	}

	if err := s.repo.SaveCertificate(userID, cert); err != nil {
		return nil, false, err
	}
	return &cert, false, nil
}

func (s *service) GetIssuedCertificate(userID string) (*CertificateResponse, bool) {
	uid := strings.TrimSpace(userID)
	if uid == "" {
		return nil, false
	}
	return s.repo.GetCertificate(uid)
}

func (s *service) GetLeaderboard(limit int) ([]LeaderboardEntry, error) {
	if limit <= 0 {
		limit = 20
	}
	if limit > 50 {
		limit = 50
	}
	return s.repo.GetLeaderboard(limit)
}
