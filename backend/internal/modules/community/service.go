package community

import (
	"errors"
	"fmt"
	"math"
	"strings"
	"time"
	"unicode"

	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

// DestinationLookup antarmuka read-only minimal untuk mencocokkan destinasi BE-1 (dipenuhi destination.Repository)
type DestinationLookup interface {
	FindByID(idOrSlugOrQR string, hasUserGPS bool, userLat, userLng float64) (*models.Destination, error)
}

// Service antarmuka logika bisnis tempat komunitas dan shared trips
type Service interface {
	CreateCommunityPlace(req CreateCommunityPlaceRequest) (*CreateCommunityPlaceResponse, error)
	GetCommunityPlaces() ([]models.CommunityPlace, error)
	CreateSharedTrip(req CreateSharedTripRequest) (*models.SharedTrip, error)
	GetSharedTrips() ([]models.SharedTrip, error)
	GetSharedTripDetail(id string) (*SharedTripDetailResponse, error)
	UpdateSharedTrip(id string, req UpdateSharedTripRequest) (*models.SharedTrip, error)
	DeleteSharedTrip(id, userID string) error
	GetSharedTripRundown(tripID string) (*SharedTripRundownResponse, error)
	UpdateSharedTripRundown(tripID string, req UpdateRundownRequest) ([]models.OpenTripRundown, error)
	CreateRundownProposal(tripID string, req CreateRundownProposalRequest) (*models.OpenTripRundownProposal, error)
	ReviewRundownProposal(tripID, proposalID string, req ReviewRundownProposalRequest) (*models.OpenTripRundownProposal, []models.OpenTripRundown, error)
	CreateOpenTripPayment(tripID string, req CreateOpenTripPaymentRequest) (*models.OpenTripPayment, error)
	ConfirmOpenTripPayment(tripID, paymentID, userID string) (*models.OpenTripPayment, *models.SharedTrip, error)
	RedeemOpenTripEscrow(tripID, paymentID string, req RedeemOpenTripEscrowRequest) (*models.OpenTripPayment, error)
	RefundOpenTripPayment(tripID, paymentID string, req RefundOpenTripPaymentRequest) (*models.OpenTripPayment, *models.SharedTrip, error)
	ListOpenTripPayments(tripID, userID string) ([]models.OpenTripPayment, error)
	GetUserOpenTripParticipation(userID string) ([]string, []models.OpenTripPayment, error)
	SubmitHostArrival(tripID string, req SubmitHostArrivalRequest) (*SubmitHostArrivalResponse, error)
	ConfirmHostArrival(tripID string, req ConfirmHostArrivalRequest) (*ConfirmHostArrivalResponse, error)
	GetHostArrivalStatus(tripID string) (*HostArrivalStatusResponse, error)
	ListCategories(moduleType string) ([]models.MasterCategory, error)
	ListAdminCategories(moduleType string) ([]models.MasterCategory, error)
	CreateCommunityCategory(req CreateCommunityCategoryRequest) (*models.MasterCategory, error)
	UpdateCommunityCategory(id string, req UpdateCommunityCategoryRequest) (*models.MasterCategory, error)
	DeleteCommunityCategory(id string) (*models.MasterCategory, error)
	GetSharedTripReadiness(tripID string) (*SharedTripReadinessResponse, error)
	UpdateSharedTripReadiness(tripID string, req UpdateReadinessRequest) (*SharedTripReadinessResponse, error)
	GetSharedTripPacking(tripID, viewerUserID string) (*SharedTripPackingResponse, error)
	UpdateSharedTripPacking(tripID string, req UpdatePackingListRequest) (*SharedTripPackingResponse, error)
	TogglePackingCheck(tripID string, req TogglePackingCheckRequest) (*models.OpenTripPackingCheck, *models.OpenTripPackingConfirmation, error)
	ConfirmPacking(tripID string, req ConfirmPackingRequest) (*models.OpenTripPackingConfirmation, error)
	UploadKYCDocument(userID, docType string, data []byte) (*UploadKYCDocumentResponse, error)
	ListAdminOpenTripsWithKYC(statusFilter string) ([]AdminOpenTripModerationItem, error)
	ListAdminOpenTripPayments(tripIDFilter, statusFilter string) ([]AdminOpenTripPaymentItem, float64, error)
	VerifyOpenTrip(tripID string, req VerifyOpenTripRequest) (*models.SharedTrip, *models.OpenTripOrganizerKYC, error)
	GetUserFinalizedTripIDs(userID string) ([]string, error)
	GetUserReviewedTripIDs(userID string) ([]string, error)
	CreateOrganizerReview(tripID string, req CreateOrganizerReviewRequest) (*models.OpenTripOrganizerReview, error)
	GetOrganizerReviews(organizerUserID string) (*OrganizerReviewsResponse, error)
}

type service struct {
	repo       Repository
	destLookup DestinationLookup
}

// NewService membuat instance service baru (backward compatible tanpa lookup destinasi BE-1)
func NewService(repo Repository) Service {
	return &service{repo: repo}
}

// NewServiceWithDestinations membuat instance service dengan lookup read-only ke katalog destinasi BE-1
func NewServiceWithDestinations(repo Repository, destLookup DestinationLookup) Service {
	return &service{
		repo:       repo,
		destLookup: destLookup,
	}
}

func (s *service) CreateCommunityPlace(req CreateCommunityPlaceRequest) (*CreateCommunityPlaceResponse, error) {
	if strings.TrimSpace(req.Name) == "" {
		return nil, errors.New("Payload tidak valid: nama tempat wajib diisi")
	}

	// PRD P6.1: Field tips_menjaga adalah MANDATORY untuk kelestarian alam hidden gem
	if strings.TrimSpace(req.TipsMenjaga) == "" {
		return nil, errors.New("Aturan PRD P6.1: Field 'tips_menjaga' wajib diisi demi kelestarian alam Ranah Minang")
	}

	userID := req.UserID
	if userID == "" {
		userID = "usr-001"
	}

	finalLat := req.Latitude
	finalLng := req.Longitude
	maskingApplied := false

	// Masking koordinat perkiraan (~800m) jika lokasi ditandai sensitif / terpencil
	if req.IsSensitive {
		maskingApplied = true
		finalLat += 0.0075 // Jitter latitude ~800m
		finalLng += 0.0075
	}

	newPlace := models.CommunityPlace{
		ID:          fmt.Sprintf("cp-%d", time.Now().UnixNano()%100000),
		UserID:      userID,
		Name:        req.Name,
		Category:    req.Category,
		CityRegency: req.CityRegency,
		Description: req.Description,
		Latitude:    finalLat,
		Longitude:   finalLng,
		TipsMenjaga: req.TipsMenjaga,
		IsSensitive: req.IsSensitive,
		Status:      "PENDING_CURATION", // Wajib dikurasi Pokdarwis sebelum publik
		CreatedAt:   time.Now(),
	}

	if err := s.repo.SaveCommunityPlace(newPlace); err != nil {
		return nil, err
	}

	note := ""
	if maskingApplied {
		note = "Koordinat telah disamarkan sementara untuk perlindungan lingkungan"
	}

	return &CreateCommunityPlaceResponse{
		Place:          newPlace,
		MaskingApplied: maskingApplied,
		Note:           note,
	}, nil
}

func (s *service) GetCommunityPlaces() ([]models.CommunityPlace, error) {
	return s.repo.GetCommunityPlaces(), nil
}

func (s *service) CreateSharedTrip(req CreateSharedTripRequest) (*models.SharedTrip, error) {
	title := common.SanitizePlainText(req.Title, 200)
	destID := strings.TrimSpace(req.DestinationID)
	destRoute := common.SanitizePlainText(req.DestinationRoute, 250)
	category := common.SanitizePlainText(req.Category, 100)

	if title == "" {
		return nil, errors.New("Payload tidak valid: title wajib diisi")
	}
	if destID == "" && destRoute == "" {
		return nil, errors.New("Payload tidak valid: destination_id atau destination_route wajib diisi")
	}

	// Kunci 1 destinasi dari katalog BE-1 dan isi kategori + rute otomatis bila destination_id dikirim
	if destID != "" && s.destLookup != nil {
		dest, err := s.destLookup.FindByID(destID, false, 0, 0)
		if err != nil || dest == nil {
			return nil, fmt.Errorf("Destinasi '%s' tidak ditemukan di katalog BE-1", destID)
		}
		destID = dest.ID
		category = dest.Category
		if destRoute == "" {
			destRoute = dest.Name
		}
	}

	userID := strings.TrimSpace(req.UserID)
	if userID == "" {
		userID = "usr-001"
	}

	seats := req.AvailableSeats
	if seats <= 0 {
		seats = 1
	}
	if req.CostPerPerson < 0 {
		return nil, errors.New("Payload tidak valid: cost_per_person tidak boleh negatif")
	}

	var depDate time.Time
	if req.DepartureDate != "" {
		parsedDate, err := time.Parse(time.RFC3339, req.DepartureDate)
		if err != nil {
			parsedDate, err = time.Parse("2006-01-02", req.DepartureDate)
		}
		if err == nil {
			depDate = parsedDate
		} else {
			depDate = time.Now().Add(24 * time.Hour)
		}
	} else {
		depDate = time.Now().Add(24 * time.Hour)
	}

	duration := strings.TrimSpace(req.Duration)
	if duration == "" {
		duration = "1 Hari (Day Trip)"
	}
	diffLevel := strings.TrimSpace(req.DifficultyLevel)
	switch strings.ToLower(diffLevel) {
	case "easy":
		diffLevel = "Easy"
	case "hard":
		diffLevel = "Hard"
	default:
		diffLevel = "Medium"
	}

	coverURL := strings.TrimSpace(req.CoverURL)
	if coverURL != "" {
		extCover, err := common.ExternalizePhotoDataURI("open-trips", coverURL)
		if err != nil {
			return nil, fmt.Errorf("cover_url tidak valid: %w", err)
		}
		coverURL = extCover
	}

	newTrip := models.SharedTrip{
		ID:                  generateID("st"),
		UserID:              userID,
		Title:               title,
		DestinationID:       destID,
		Category:            category,
		DestinationRoute:    destRoute,
		DepartureDate:       depDate,
		AvailableSeats:      seats,
		CostPerPerson:       req.CostPerPerson,
		ContactWA:           common.SanitizePlainText(req.ContactWA, 40),
		MeetingPointName:    common.SanitizePlainText(req.MeetingPointName, 200),
		MeetingPointAddress: common.SanitizePlainText(req.MeetingPointAddress, 500),
		MeetingPointLat:     req.MeetingPointLat,
		MeetingPointLng:     req.MeetingPointLng,
		GoogleMapsURL:       strings.TrimSpace(req.GoogleMapsURL),
		Duration:            common.SanitizePlainText(duration, 80),
		DifficultyLevel:     diffLevel,
		CoverURL:            coverURL,
		Includes:            req.Includes,
		Excludes:            req.Excludes,
		OfflineRules:        req.OfflineRules,
		VerificationStatus:  VerificationStatusPendingAdmin,
		HostName:            common.SanitizePlainText(req.HostName, 150),
		HostSocialMedia:     common.SanitizePlainText(req.HostSocialMedia, 120),
		HostExperience:      common.SanitizePlainText(req.HostExperience, 500),
		CreatedAt:           time.Now(),
	}

	if err := s.repo.SaveSharedTrip(newTrip); err != nil {
		return nil, err
	}

	// Simpan dokumen KYC Penyelenggara ke tabel terpisah (PII tidak diekspos di feed publik)
	if strings.TrimSpace(req.HostName) != "" ||
		strings.TrimSpace(req.KTPPhotoURL) != "" ||
		strings.TrimSpace(req.LicensePhotoURL) != "" ||
		strings.TrimSpace(req.HostLicenseNumber) != "" ||
		strings.TrimSpace(req.HostSocialMedia) != "" {
		if _, err := s.repo.UpsertOrganizerKYC(models.OpenTripOrganizerKYC{
			UserID:          userID,
			FullName:        strings.TrimSpace(req.HostName),
			PhoneWA:         strings.TrimSpace(req.ContactWA),
			SocialMedia:     strings.TrimSpace(req.HostSocialMedia),
			ExperienceYears: strings.TrimSpace(req.HostExperience),
			LicenseNumber:   strings.TrimSpace(req.HostLicenseNumber),
			KTPPhotoURL:     strings.TrimSpace(req.KTPPhotoURL),
			LicensePhotoURL: strings.TrimSpace(req.LicensePhotoURL),
			KYCStatus:       VerificationStatusPendingAdmin,
		}); err != nil {
			return nil, fmt.Errorf("gagal menyimpan data penyelenggara KYC: %w", err)
		}
	}

	return &newTrip, nil
}

func (s *service) GetSharedTrips() ([]models.SharedTrip, error) {
	return s.repo.GetSharedTrips(), nil
}

func (s *service) DeleteSharedTrip(id, userID string) error {
	tripID := strings.TrimSpace(id)
	uid := strings.TrimSpace(userID)
	if uid == "" {
		return ErrDeleteUserIDRequired
	}
	if tripID == "" {
		return ErrSharedTripNotFound
	}
	return s.repo.DeleteSharedTrip(tripID, uid)
}

func (s *service) GetSharedTripRundown(tripID string) (*SharedTripRundownResponse, error) {
	id := strings.TrimSpace(tripID)
	if id == "" {
		return nil, ErrSharedTripNotFound
	}
	res, err := s.repo.GetSharedTripRundownData(id)
	if err != nil {
		return nil, err
	}
	if res.Rundown == nil {
		res.Rundown = make([]models.OpenTripRundown, 0)
	}
	if res.Proposals == nil {
		res.Proposals = make([]models.OpenTripRundownProposal, 0)
	}
	if res.Participants == nil {
		res.Participants = make([]models.OpenTripParticipant, 0)
	}
	return res, nil
}

func (s *service) UpdateSharedTripRundown(tripID string, req UpdateRundownRequest) ([]models.OpenTripRundown, error) {
	id := strings.TrimSpace(tripID)
	uid := strings.TrimSpace(req.UserID)
	if uid == "" {
		return nil, ErrRundownUserIDRequired
	}
	if id == "" {
		return nil, ErrSharedTripNotFound
	}

	items := make([]models.OpenTripRundown, 0, len(req.Rundown))
	for i, input := range req.Rundown {
		activity := strings.TrimSpace(input.Activity)
		if activity == "" {
			return nil, ErrRundownActivityRequired
		}
		status := strings.TrimSpace(input.Status)
		if status == "" {
			status = "Akan Datang"
		}
		items = append(items, models.OpenTripRundown{
			ID:        strings.TrimSpace(input.ID),
			TripID:    id,
			SortOrder: i + 1,
			TimeSlot:  strings.TrimSpace(input.Time),
			Activity:  activity,
			Location:  strings.TrimSpace(input.Location),
			Notes:     strings.TrimSpace(input.Notes),
			Status:    status,
		})
	}

	updated, err := s.repo.ReplaceSharedTripRundown(id, uid, items)
	if err != nil {
		return nil, err
	}
	if updated == nil {
		updated = make([]models.OpenTripRundown, 0)
	}
	return updated, nil
}

func (s *service) CreateRundownProposal(tripID string, req CreateRundownProposalRequest) (*models.OpenTripRundownProposal, error) {
	id := strings.TrimSpace(tripID)
	uid := strings.TrimSpace(req.UserID)
	activity := strings.TrimSpace(req.Activity)
	if uid == "" || activity == "" {
		return nil, ErrProposalInvalidPayload
	}
	if id == "" {
		return nil, ErrSharedTripNotFound
	}

	proposal := models.OpenTripRundownProposal{
		TripID:       id,
		ProposerID:   uid,
		ProposerName: strings.TrimSpace(req.ProposerName),
		TimeSlot:     strings.TrimSpace(req.Time),
		Activity:     activity,
		Location:     strings.TrimSpace(req.Location),
		Notes:        strings.TrimSpace(req.Notes),
		Status:       "PENDING",
		CreatedAt:    time.Now(),
	}

	return s.repo.CreateRundownProposal(id, uid, proposal)
}

func (s *service) ReviewRundownProposal(tripID, proposalID string, req ReviewRundownProposalRequest) (*models.OpenTripRundownProposal, []models.OpenTripRundown, error) {
	id := strings.TrimSpace(tripID)
	propID := strings.TrimSpace(proposalID)
	uid := strings.TrimSpace(req.UserID)
	action := strings.ToLower(strings.TrimSpace(req.Action))

	if uid == "" || (action != "approve" && action != "reject") {
		return nil, nil, ErrInvalidProposalReview
	}
	if id == "" {
		return nil, nil, ErrSharedTripNotFound
	}
	if propID == "" {
		return nil, nil, ErrProposalNotFound
	}

	proposal, rundowns, err := s.repo.ReviewRundownProposal(id, propID, uid, action)
	if err != nil {
		return nil, nil, err
	}
	if rundowns == nil {
		rundowns = make([]models.OpenTripRundown, 0)
	}
	return proposal, rundowns, nil
}

func (s *service) GetSharedTripDetail(id string) (*SharedTripDetailResponse, error) {
	tripID := strings.TrimSpace(id)
	if tripID == "" {
		return nil, ErrSharedTripNotFound
	}

	trip, participants, err := s.repo.GetSharedTripByID(tripID)
	if err != nil {
		return nil, err
	}
	if participants == nil {
		participants = make([]models.OpenTripParticipant, 0)
	}

	return &SharedTripDetailResponse{
		Trip:              *trip,
		Participants:      participants,
		TotalParticipants: len(participants),
	}, nil
}

func (s *service) UpdateSharedTrip(id string, req UpdateSharedTripRequest) (*models.SharedTrip, error) {
	tripID := strings.TrimSpace(id)
	uid := strings.TrimSpace(req.UserID)
	title := common.SanitizePlainText(req.Title, 200)

	if uid == "" {
		return nil, ErrUpdateUserIDRequired
	}
	if title == "" {
		return nil, ErrInvalidUpdatePayload
	}
	if req.AvailableSeats != nil && *req.AvailableSeats < 0 {
		return nil, ErrInvalidUpdatePayload
	}
	if req.CostPerPerson != nil && *req.CostPerPerson < 0 {
		return nil, ErrInvalidUpdatePayload
	}
	if tripID == "" {
		return nil, ErrSharedTripNotFound
	}

	existing, participants, err := s.repo.GetSharedTripByID(tripID)
	if err != nil {
		return nil, err
	}
	if existing.UserID != uid {
		return nil, ErrUnauthorizedUpdate
	}
	populateTripQuota(existing)

	hasPaidParticipants := len(participants) > 0 || existing.QuotaFilled > 0

	updated := *existing
	updated.Title = title

	destID := strings.TrimSpace(req.DestinationID)
	if strings.HasPrefix(strings.ToLower(destID), "custom_") {
		destID = ""
	}
	destRoute := common.SanitizePlainText(req.DestinationRoute, 250)
	category := common.SanitizePlainText(req.Category, 100)

	if hasPaidParticipants {
		if req.CostPerPerson != nil && *req.CostPerPerson != existing.CostPerPerson {
			return nil, fmt.Errorf("%w: biaya per orang tidak dapat diubah karena sudah ada peserta terdaftar", ErrInvalidUpdatePayload)
		}
		if destID != "" && existing.DestinationID != "" && !strings.EqualFold(destID, existing.DestinationID) {
			return nil, fmt.Errorf("%w: destinasi utama tidak dapat diganti karena sudah ada peserta terdaftar", ErrInvalidUpdatePayload)
		}
	}

	if destID != "" {
		updated.DestinationID = destID
		if s.destLookup != nil {
			if dest, findErr := s.destLookup.FindByID(destID, false, 0, 0); findErr == nil && dest != nil {
				updated.DestinationID = dest.ID
				updated.Category = dest.Category
				if destRoute != "" {
					updated.DestinationRoute = destRoute
				} else {
					updated.DestinationRoute = dest.Name
				}
			} else {
				if category != "" {
					updated.Category = category
				}
				if destRoute != "" {
					updated.DestinationRoute = destRoute
				}
			}
		} else {
			if category != "" {
				updated.Category = category
			}
			if destRoute != "" {
				updated.DestinationRoute = destRoute
			}
		}
	} else {
		if destRoute != "" {
			updated.DestinationRoute = destRoute
		}
		if category != "" {
			updated.Category = category
		}
	}

	if depStr := strings.TrimSpace(req.DepartureDate); depStr != "" {
		parsedDate, parseErr := time.Parse(time.RFC3339, depStr)
		if parseErr != nil {
			parsedDate, parseErr = time.Parse("2006-01-02", depStr)
		}
		if parseErr == nil {
			updated.DepartureDate = parsedDate
		}
	}

	if req.AvailableSeats != nil {
		updated.AvailableSeats = *req.AvailableSeats
		updated.QuotaMax = *req.AvailableSeats + existing.QuotaFilled
	}
	if req.CostPerPerson != nil {
		updated.CostPerPerson = *req.CostPerPerson
	}
	if wa := common.SanitizePlainText(req.ContactWA, 40); wa != "" {
		updated.ContactWA = wa
	}
	if req.MeetingPointName != nil {
		updated.MeetingPointName = common.SanitizePlainText(*req.MeetingPointName, 200)
	}
	if req.MeetingPointAddress != nil {
		updated.MeetingPointAddress = common.SanitizePlainText(*req.MeetingPointAddress, 500)
	}
	if req.MeetingPointLat != nil {
		updated.MeetingPointLat = *req.MeetingPointLat
	}
	if req.MeetingPointLng != nil {
		updated.MeetingPointLng = *req.MeetingPointLng
	}
	if req.GoogleMapsURL != nil {
		mapsURL := strings.TrimSpace(*req.GoogleMapsURL)
		if mapsURL != "" {
			if err := common.ValidateSafeMediaURL(mapsURL); err != nil {
				return nil, fmt.Errorf("%w: tautan Google Maps tidak valid", ErrInvalidUpdatePayload)
			}
		}
		updated.GoogleMapsURL = mapsURL
	}
	if req.Duration != nil {
		if dur := common.SanitizePlainText(*req.Duration, 80); dur != "" {
			updated.Duration = dur
		}
	}
	if req.DifficultyLevel != nil {
		switch strings.ToLower(strings.TrimSpace(*req.DifficultyLevel)) {
		case "easy":
			updated.DifficultyLevel = "Easy"
		case "hard":
			updated.DifficultyLevel = "Hard"
		case "medium":
			updated.DifficultyLevel = "Medium"
		}
	}
	if req.CoverURL != nil {
		cover := strings.TrimSpace(*req.CoverURL)
		if cover != "" {
			extCover, cErr := common.ExternalizePhotoDataURI("open-trips", cover)
			if cErr != nil {
				return nil, fmt.Errorf("%w: cover_url tidak valid", ErrInvalidUpdatePayload)
			}
			updated.CoverURL = extCover
		}
	}
	if req.Includes != nil {
		clean := make([]string, 0, len(*req.Includes))
		for _, item := range *req.Includes {
			if s := common.SanitizePlainText(item, 200); s != "" {
				clean = append(clean, s)
			}
		}
		updated.Includes = clean
	}
	if req.Excludes != nil {
		clean := make([]string, 0, len(*req.Excludes))
		for _, item := range *req.Excludes {
			if s := common.SanitizePlainText(item, 200); s != "" {
				clean = append(clean, s)
			}
		}
		updated.Excludes = clean
	}

	// Jika trip sebelumnya DITOLAK Admin dan Host melakukan revisi, kembalikan ke antrean kurasi Admin
	if strings.EqualFold(existing.VerificationStatus, VerificationStatusRejected) {
		updated.VerificationStatus = VerificationStatusPendingAdmin
		updated.AdminRejectionReason = ""
	}

	return s.repo.UpdateSharedTrip(updated, uid)
}

func (s *service) CreateOpenTripPayment(tripID string, req CreateOpenTripPaymentRequest) (*models.OpenTripPayment, error) {
	id := strings.TrimSpace(tripID)
	uid := strings.TrimSpace(req.UserID)
	if uid == "" {
		return nil, ErrPaymentUserIDRequired
	}
	if id == "" {
		return nil, ErrSharedTripNotFound
	}

	seats := 1
	if req.Seats != nil {
		seats = *req.Seats
	}
	if seats < 1 {
		return nil, ErrPaymentInvalidSeats
	}

	method := strings.ToUpper(strings.TrimSpace(req.PaymentMethod))
	if method == "" {
		method = PaymentMethodQRIS
	}
	switch method {
	case PaymentMethodQRIS, PaymentMethodWisgoPay, PaymentMethodVirtualAccount:
	default:
		return nil, ErrPaymentInvalidMethod
	}

	payment := models.OpenTripPayment{
		TripID:           id,
		UserID:           uid,
		FullName:         common.SanitizePlainText(req.FullName, 150),
		PhoneNumber:      common.SanitizePlainText(req.PhoneNumber, 40),
		EmergencyContact: trimEmergencyContact(common.SanitizePlainText(req.EmergencyContact, 120)),
		SpecialNotes:     common.SanitizePlainText(req.SpecialNotes, 500),
		Seats:            seats,
		PaymentMethod:    method,
		Status:           PaymentStatusPending,
	}

	return s.repo.CreateOpenTripPayment(id, payment)
}

func (s *service) ConfirmOpenTripPayment(tripID, paymentID, userID string) (*models.OpenTripPayment, *models.SharedTrip, error) {
	id := strings.TrimSpace(tripID)
	pid := strings.TrimSpace(paymentID)
	uid := strings.TrimSpace(userID)
	if uid == "" {
		return nil, nil, ErrPaymentUserIDRequired
	}
	if id == "" {
		return nil, nil, ErrSharedTripNotFound
	}
	if pid == "" {
		return nil, nil, ErrPaymentNotFound
	}

	return s.repo.ConfirmOpenTripPayment(id, pid, uid)
}

func (s *service) RedeemOpenTripEscrow(tripID, paymentID string, req RedeemOpenTripEscrowRequest) (*models.OpenTripPayment, error) {
	id := strings.TrimSpace(tripID)
	pid := strings.TrimSpace(paymentID)
	uid := strings.TrimSpace(req.UserID)
	qr := strings.TrimSpace(req.QRTicketCode)
	if uid == "" || qr == "" {
		return nil, ErrRedeemPayloadRequired
	}
	if id == "" {
		return nil, ErrSharedTripNotFound
	}
	if pid == "" {
		return nil, ErrPaymentNotFound
	}

	return s.repo.RedeemOpenTripEscrow(id, pid, uid, qr)
}

func (s *service) RefundOpenTripPayment(tripID, paymentID string, req RefundOpenTripPaymentRequest) (*models.OpenTripPayment, *models.SharedTrip, error) {
	id := strings.TrimSpace(tripID)
	pid := strings.TrimSpace(paymentID)
	uid := strings.TrimSpace(req.UserID)
	if uid == "" {
		return nil, nil, ErrPaymentUserIDRequired
	}
	if id == "" {
		return nil, nil, ErrSharedTripNotFound
	}
	if pid == "" {
		return nil, nil, ErrPaymentNotFound
	}

	return s.repo.RefundOpenTripPayment(id, pid, uid, strings.TrimSpace(req.Reason))
}

func (s *service) ListOpenTripPayments(tripID, userID string) ([]models.OpenTripPayment, error) {
	id := strings.TrimSpace(tripID)
	if id == "" {
		return nil, ErrSharedTripNotFound
	}
	payments, err := s.repo.ListOpenTripPayments(id, strings.TrimSpace(userID))
	if err != nil {
		return nil, err
	}
	if payments == nil {
		payments = make([]models.OpenTripPayment, 0)
	}
	return payments, nil
}

func (s *service) GetUserOpenTripParticipation(userID string) ([]string, []models.OpenTripPayment, error) {
	uid := strings.TrimSpace(userID)
	if uid == "" {
		return make([]string, 0), make([]models.OpenTripPayment, 0), nil
	}

	joinedTripIDs, activePayments, err := s.repo.GetUserOpenTripParticipation(uid)
	if err != nil {
		return nil, nil, err
	}
	if joinedTripIDs == nil {
		joinedTripIDs = make([]string, 0)
	}
	if activePayments == nil {
		activePayments = make([]models.OpenTripPayment, 0)
	}
	return joinedTripIDs, activePayments, nil
}

func (s *service) lookupTripDestination(trip *models.SharedTrip) *models.Destination {
	if s.destLookup == nil || trip == nil {
		return nil
	}
	if destID := strings.TrimSpace(trip.DestinationID); destID != "" {
		if dest, err := s.destLookup.FindByID(destID, false, 0, 0); err == nil && dest != nil {
			return dest
		}
	}
	if route := strings.TrimSpace(trip.DestinationRoute); route != "" {
		if dest, err := s.destLookup.FindByID(route, false, 0, 0); err == nil && dest != nil {
			return dest
		}
	}
	return nil
}

func (s *service) SubmitHostArrival(tripID string, req SubmitHostArrivalRequest) (*SubmitHostArrivalResponse, error) {
	id := strings.TrimSpace(tripID)
	uid := strings.TrimSpace(req.UserID)
	notes := strings.TrimSpace(req.Notes)
	photoURL := strings.TrimSpace(req.PhotoURL)

	if uid == "" || req.Latitude == nil || req.Longitude == nil || notes == "" {
		return nil, ErrHostArrivalInvalidPayload
	}
	lat := *req.Latitude
	lng := *req.Longitude
	if math.IsNaN(lat) || math.IsInf(lat, 0) || math.IsNaN(lng) || math.IsInf(lng, 0) ||
		lat < -90 || lat > 90 || lng < -180 || lng > 180 {
		return nil, ErrInvalidGPSCoordinates
	}
	if id == "" {
		return nil, ErrSharedTripNotFound
	}

	trip, existingReport, _, err := s.repo.GetHostArrivalData(id)
	if err != nil {
		return nil, err
	}
	if trip.UserID != uid {
		return nil, ErrUnauthorizedHostArrival
	}
	if existingReport != nil && existingReport.Status == ArrivalStatusReleased {
		return nil, ErrArrivalAlreadyReleased
	}

	var targetLat, targetLng, distanceMeters float64
	if dest := s.lookupTripDestination(trip); dest != nil && (dest.Latitude != 0 || dest.Longitude != 0) {
		targetLat = dest.Latitude
		targetLng = dest.Longitude
		distanceMeters = common.CalculateHaversineDistance(lat, lng, dest.Latitude, dest.Longitude)
		if distanceMeters > 200.0 {
			return nil, &GeofenceError{
				Message: fmt.Sprintf("Lokasi Anda terlalu jauh (%.0f m). Anda harus berada dalam radius <= 200 meter dari %s untuk melaporkan kehadiran.", distanceMeters, dest.Name),
			}
		}
	} else {
		if lat == 0 && lng == 0 {
			return nil, ErrInvalidGPSCoordinates
		}
		distanceMeters = 0
	}

	report, err := s.repo.UpsertHostArrivalReport(models.OpenTripArrivalReport{
		TripID:         id,
		HostUserID:     uid,
		Latitude:       lat,
		Longitude:      lng,
		DistanceMeters: distanceMeters,
		Notes:          notes,
		PhotoURL:       photoURL,
		Status:         ArrivalStatusPendingConfirm,
		ReportedAt:     time.Now(),
	})
	if err != nil {
		return nil, err
	}

	return &SubmitHostArrivalResponse{
		ArrivalReport:   report,
		TargetLatitude:  targetLat,
		TargetLongitude: targetLng,
	}, nil
}

func (s *service) ConfirmHostArrival(tripID string, req ConfirmHostArrivalRequest) (*ConfirmHostArrivalResponse, error) {
	id := strings.TrimSpace(tripID)
	uid := strings.TrimSpace(req.UserID)
	fullName := strings.TrimSpace(req.FullName)
	if uid == "" {
		return nil, ErrConfirmArrivalUserIDRequired
	}
	if id == "" {
		return nil, ErrSharedTripNotFound
	}

	report, updatedPayments, err := s.repo.ConfirmHostArrival(id, uid, fullName)
	if err != nil {
		return nil, err
	}
	if updatedPayments == nil {
		updatedPayments = make([]models.OpenTripPayment, 0)
	}

	return &ConfirmHostArrivalResponse{
		ArrivalReport:  report,
		ReleasedCount:  report.ReleasedCount,
		ReleasedAmount: report.ReleasedAmount,
		Payments:       updatedPayments,
	}, nil
}

func (s *service) GetHostArrivalStatus(tripID string) (*HostArrivalStatusResponse, error) {
	id := strings.TrimSpace(tripID)
	if id == "" {
		return nil, ErrSharedTripNotFound
	}

	trip, report, payments, err := s.repo.GetHostArrivalData(id)
	if err != nil {
		return nil, err
	}

	var targetLat, targetLng float64
	var targetName string
	if dest := s.lookupTripDestination(trip); dest != nil {
		targetLat = dest.Latitude
		targetLng = dest.Longitude
		targetName = dest.Name
	}

	var lockedCount, releasedCount int
	var lockedAmount, releasedAmount float64
	for _, p := range payments {
		switch p.Status {
		case PaymentStatusEscrowLocked:
			lockedCount++
			lockedAmount += p.Amount
		case PaymentStatusReleased:
			releasedCount++
			releasedAmount += p.Amount
		}
	}

	return &HostArrivalStatusResponse{
		TripID:             id,
		ArrivalReport:      report,
		TargetLatitude:     targetLat,
		TargetLongitude:    targetLng,
		TargetName:         targetName,
		EscrowLockedCount:  lockedCount,
		EscrowLockedAmount: lockedAmount,
		ReleasedCount:      releasedCount,
		ReleasedAmount:     releasedAmount,
	}, nil
}

func (s *service) ListCategories(moduleType string) ([]models.MasterCategory, error) {
	mt := strings.ToLower(strings.TrimSpace(moduleType))
	if mt == "" {
		return nil, errors.New("module_type wajib diisi (contoh: trip_readiness atau trip_packing)")
	}
	list, err := s.repo.ListCategoriesByModule(mt)
	if err != nil {
		return nil, err
	}
	if list == nil {
		list = make([]models.MasterCategory, 0)
	}
	return list, nil
}

func slugifyCategory(raw string) string {
	var b strings.Builder
	prevDash := true
	for _, r := range strings.ToLower(strings.TrimSpace(raw)) {
		if unicode.IsLetter(r) || unicode.IsDigit(r) {
			b.WriteRune(r)
			prevDash = false
		} else if !prevDash {
			b.WriteByte('-')
			prevDash = true
		}
	}
	return strings.Trim(b.String(), "-")
}

func (s *service) ListAdminCategories(moduleType string) ([]models.MasterCategory, error) {
	mt := strings.ToLower(strings.TrimSpace(moduleType))
	if mt == "" {
		rdy, err := s.repo.ListAllCategoriesByModule("trip_readiness")
		if err != nil {
			return nil, err
		}
		pck, err := s.repo.ListAllCategoriesByModule("trip_packing")
		if err != nil {
			return nil, err
		}
		out := make([]models.MasterCategory, 0, len(rdy)+len(pck))
		out = append(out, rdy...)
		out = append(out, pck...)
		return out, nil
	}
	if !isAllowedBE2CategoryModule(mt) {
		return nil, ErrInvalidCategoryModuleType
	}
	list, err := s.repo.ListAllCategoriesByModule(mt)
	if err != nil {
		return nil, err
	}
	if list == nil {
		list = make([]models.MasterCategory, 0)
	}
	return list, nil
}

func (s *service) CreateCommunityCategory(req CreateCommunityCategoryRequest) (*models.MasterCategory, error) {
	mt := strings.ToLower(strings.TrimSpace(req.ModuleType))
	if !isAllowedBE2CategoryModule(mt) {
		return nil, ErrInvalidCategoryModuleType
	}
	name := strings.TrimSpace(req.Name)
	if name == "" {
		return nil, ErrCategoryNameRequired
	}

	slug := slugifyCategory(req.Slug)
	if slug == "" {
		slug = slugifyCategory(name)
	}
	if slug == "" {
		slug = generateID("cat")
	}

	prefix := "cat_rdy_"
	if mt == "trip_packing" {
		prefix = "cat_pck_"
	}
	id := prefix + slug
	if len(id) > 64 {
		id = id[:64]
	}

	color := strings.TrimSpace(req.ColorHex)
	if color == "" {
		color = "#2E7D32"
	}

	cat := models.MasterCategory{
		ID:          id,
		Slug:        slug,
		Name:        name,
		ModuleType:  mt,
		Description: strings.TrimSpace(req.Description),
		ColorHex:    color,
		SortOrder:   req.SortOrder,
		IsActive:    true,
	}
	return s.repo.CreateMasterCategory(cat)
}

func (s *service) UpdateCommunityCategory(id string, req UpdateCommunityCategoryRequest) (*models.MasterCategory, error) {
	cid := strings.TrimSpace(id)
	if cid == "" {
		return nil, ErrCategoryNotFound
	}
	if req.Name != "" && strings.TrimSpace(req.Name) == "" {
		return nil, ErrCategoryNameRequired
	}
	if strings.TrimSpace(req.Slug) != "" {
		req.Slug = slugifyCategory(req.Slug)
	}
	return s.repo.UpdateMasterCategory(cid, req)
}

func (s *service) DeleteCommunityCategory(id string) (*models.MasterCategory, error) {
	cid := strings.TrimSpace(id)
	if cid == "" {
		return nil, ErrCategoryNotFound
	}
	return s.repo.SoftDeleteMasterCategory(cid)
}

func resolveCategoryFromList(cats []models.MasterCategory, categoryID, categoryName, fallbackName string) (string, string) {
	cid := strings.TrimSpace(categoryID)
	cname := strings.TrimSpace(categoryName)

	if cid != "" {
		for _, c := range cats {
			if strings.EqualFold(c.ID, cid) {
				return c.ID, c.Name
			}
		}
	}
	if cname != "" {
		for _, c := range cats {
			if strings.EqualFold(c.Name, cname) || strings.EqualFold(c.Slug, cname) {
				return c.ID, c.Name
			}
		}
	}
	for _, c := range cats {
		if strings.EqualFold(c.Name, fallbackName) {
			return c.ID, c.Name
		}
	}
	if len(cats) > 0 {
		return cats[0].ID, cats[0].Name
	}
	return "", fallbackName
}

func (s *service) loadCategoriesForModule(moduleType string) []models.MasterCategory {
	cats, err := s.repo.ListCategoriesByModule(moduleType)
	if err != nil || len(cats) == 0 {
		return defaultMasterCategories(moduleType)
	}
	return cats
}

func (s *service) GetSharedTripReadiness(tripID string) (*SharedTripReadinessResponse, error) {
	id := strings.TrimSpace(tripID)
	if id == "" {
		return nil, ErrSharedTripNotFound
	}
	res, err := s.repo.GetSharedTripReadiness(id)
	if err != nil {
		return nil, err
	}
	if res.Readiness == nil {
		res.Readiness = make([]models.OpenTripReadinessItem, 0)
	}
	return res, nil
}

func (s *service) UpdateSharedTripReadiness(tripID string, req UpdateReadinessRequest) (*SharedTripReadinessResponse, error) {
	id := strings.TrimSpace(tripID)
	uid := strings.TrimSpace(req.UserID)
	if uid == "" {
		return nil, ErrReadinessUserIDRequired
	}
	if id == "" {
		return nil, ErrSharedTripNotFound
	}

	cats := s.loadCategoriesForModule("trip_readiness")
	items := make([]models.OpenTripReadinessItem, 0, len(req.Items))
	for i, item := range req.Items {
		title := strings.TrimSpace(item.Title)
		if title == "" {
			return nil, ErrReadinessTitleRequired
		}
		resolvedCatID, resolvedCatName := resolveCategoryFromList(cats, item.CategoryID, item.Category, "Logistik")
		items = append(items, models.OpenTripReadinessItem{
			ID:          strings.TrimSpace(item.ID),
			TripID:      id,
			SortOrder:   i,
			Title:       title,
			Description: strings.TrimSpace(item.Description),
			CategoryID:  resolvedCatID,
			Category:    resolvedCatName,
			IsDone:      item.IsDone,
		})
	}

	saved, err := s.repo.ReplaceSharedTripReadiness(id, uid, items)
	if err != nil {
		return nil, err
	}
	if saved == nil {
		saved = make([]models.OpenTripReadinessItem, 0)
	}

	return &SharedTripReadinessResponse{
		TripID:     id,
		HostUserID: uid,
		Readiness:  saved,
		Summary:    computeReadinessSummary(saved),
	}, nil
}

const defaultPackingDisclaimerText = "Saya menyatakan telah memeriksa dan memastikan seluruh barang bawaan wajib sudah saya persiapkan. Kekurangan perlengkapan pribadi menjadi tanggung jawab saya sendiri."

func (s *service) GetSharedTripPacking(tripID, viewerUserID string) (*SharedTripPackingResponse, error) {
	id := strings.TrimSpace(tripID)
	if id == "" {
		return nil, ErrSharedTripNotFound
	}
	res, err := s.repo.GetSharedTripPackingData(id, strings.TrimSpace(viewerUserID))
	if err != nil {
		return nil, err
	}
	if res.Items == nil {
		res.Items = make([]models.OpenTripPackingItem, 0)
	}
	if res.MyChecks == nil {
		res.MyChecks = make([]models.OpenTripPackingCheck, 0)
	}
	return res, nil
}

func (s *service) UpdateSharedTripPacking(tripID string, req UpdatePackingListRequest) (*SharedTripPackingResponse, error) {
	id := strings.TrimSpace(tripID)
	uid := strings.TrimSpace(req.UserID)
	if uid == "" {
		return nil, ErrPackingUserIDRequired
	}
	if id == "" {
		return nil, ErrSharedTripNotFound
	}

	cats := s.loadCategoriesForModule("trip_packing")
	items := make([]models.OpenTripPackingItem, 0, len(req.Items))
	for i, item := range req.Items {
		name := strings.TrimSpace(item.ItemName)
		if name == "" {
			return nil, ErrPackingItemNameRequired
		}
		isReq := true
		if item.IsRequired != nil {
			isReq = *item.IsRequired
		}
		resolvedCatID, resolvedCatName := resolveCategoryFromList(cats, item.CategoryID, item.Category, "Lainnya")
		items = append(items, models.OpenTripPackingItem{
			ID:         strings.TrimSpace(item.ID),
			TripID:     id,
			SortOrder:  i,
			ItemName:   name,
			CategoryID: resolvedCatID,
			Category:   resolvedCatName,
			Notes:      strings.TrimSpace(item.Notes),
			IsRequired: isReq,
		})
	}

	if _, err := s.repo.UpsertSharedTripPackingItems(id, uid, items); err != nil {
		return nil, err
	}
	return s.GetSharedTripPacking(id, uid)
}

func (s *service) TogglePackingCheck(tripID string, req TogglePackingCheckRequest) (*models.OpenTripPackingCheck, *models.OpenTripPackingConfirmation, error) {
	id := strings.TrimSpace(tripID)
	uid := strings.TrimSpace(req.UserID)
	itemID := strings.TrimSpace(req.ItemID)
	if id == "" {
		return nil, nil, ErrSharedTripNotFound
	}
	if uid == "" {
		return nil, nil, ErrPackingUserIDRequired
	}
	if itemID == "" {
		return nil, nil, ErrPackingItemNotFound
	}
	return s.repo.ToggleParticipantPackingCheck(id, uid, itemID, req.IsPacked)
}

func (s *service) ConfirmPacking(tripID string, req ConfirmPackingRequest) (*models.OpenTripPackingConfirmation, error) {
	id := strings.TrimSpace(tripID)
	uid := strings.TrimSpace(req.UserID)
	if id == "" {
		return nil, ErrSharedTripNotFound
	}
	if uid == "" {
		return nil, ErrPackingUserIDRequired
	}
	disclaimer := strings.TrimSpace(req.DisclaimerText)
	if disclaimer == "" {
		disclaimer = defaultPackingDisclaimerText
	}
	return s.repo.ConfirmParticipantPacking(id, uid, strings.TrimSpace(req.FullName), disclaimer)
}



func (s *service) UploadKYCDocument(userID, docType string, data []byte) (*UploadKYCDocumentResponse, error) {
	uid := strings.TrimSpace(userID)
	if uid == "" {
		uid = "usr-001"
	}
	return storeKYCDocument(uid, docType, data)
}

func (s *service) ListAdminOpenTripsWithKYC(statusFilter string) ([]AdminOpenTripModerationItem, error) {
	return s.repo.ListAdminOpenTripsWithKYC(statusFilter)
}

func (s *service) ListAdminOpenTripPayments(tripIDFilter, statusFilter string) ([]AdminOpenTripPaymentItem, float64, error) {
	items, err := s.repo.ListAllAdminOpenTripPayments(tripIDFilter, statusFilter)
	if err != nil {
		return nil, 0, err
	}
	var totalRevenue float64
	for _, p := range items {
		if p.Status == PaymentStatusEscrowLocked || p.Status == PaymentStatusReleased {
			totalRevenue += p.Amount
		}
	}
	return items, totalRevenue, nil
}

func (s *service) VerifyOpenTrip(tripID string, req VerifyOpenTripRequest) (*models.SharedTrip, *models.OpenTripOrganizerKYC, error) {
	id := strings.TrimSpace(tripID)
	if id == "" {
		return nil, nil, ErrSharedTripNotFound
	}
	return s.repo.VerifyOpenTrip(id, req.Action, req.RejectionReason, req.AdminID)
}

func (s *service) GetUserFinalizedTripIDs(userID string) ([]string, error) {
	uid := strings.TrimSpace(userID)
	if uid == "" {
		return []string{}, nil
	}
	ids, err := s.repo.GetUserFinalizedTripIDs(uid)
	if err != nil {
		return nil, err
	}
	if ids == nil {
		return []string{}, nil
	}
	return ids, nil
}

func (s *service) GetUserReviewedTripIDs(userID string) ([]string, error) {
	uid := strings.TrimSpace(userID)
	if uid == "" {
		return []string{}, nil
	}
	ids, err := s.repo.GetUserReviewedTripIDs(uid)
	if err != nil {
		return nil, err
	}
	if ids == nil {
		return []string{}, nil
	}
	return ids, nil
}

func (s *service) CreateOrganizerReview(tripID string, req CreateOrganizerReviewRequest) (*models.OpenTripOrganizerReview, error) {
	id := strings.TrimSpace(tripID)
	if id == "" {
		return nil, ErrSharedTripNotFound
	}
	uid := strings.TrimSpace(req.UserID)
	if uid == "" || req.Rating < 1 || req.Rating > 5 {
		return nil, ErrOrganizerReviewInvalid
	}

	tags := make([]string, 0, len(req.Tags))
	seen := make(map[string]struct{}, len(req.Tags))
	for _, raw := range req.Tags {
		clean := common.SanitizePlainText(raw, 60)
		if clean == "" {
			continue
		}
		if _, dup := seen[clean]; dup {
			continue
		}
		seen[clean] = struct{}{}
		tags = append(tags, clean)
		if len(tags) >= 8 {
			break
		}
	}

	return s.repo.CreateOrganizerReview(models.OpenTripOrganizerReview{
		TripID:         id,
		ReviewerUserID: uid,
		ReviewerName:   common.SanitizePlainText(req.ReviewerName, 150),
		Rating:         req.Rating,
		Comment:        common.SanitizePlainText(req.Comment, 1000),
		Tags:           tags,
	})
}

func (s *service) GetOrganizerReviews(organizerUserID string) (*OrganizerReviewsResponse, error) {
	orgID := strings.TrimSpace(organizerUserID)
	if orgID == "" {
		return &OrganizerReviewsResponse{
			OrganizerUserID: "",
			Reviews:         []models.OpenTripOrganizerReview{},
		}, nil
	}
	reviews, avg, total, completed, err := s.repo.GetOrganizerReviews(orgID)
	if err != nil {
		return nil, err
	}
	if reviews == nil {
		reviews = []models.OpenTripOrganizerReview{}
	}
	return &OrganizerReviewsResponse{
		OrganizerUserID: orgID,
		AverageRating:   avg,
		TotalReviews:    total,
		CompletedTrips:  completed,
		Reviews:         reviews,
	}, nil
}
