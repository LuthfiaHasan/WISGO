package community

import (
	"errors"
	"fmt"
	"sort"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

const (
	PaymentStatusPending       = "PENDING_PAYMENT"
	PaymentStatusEscrowLocked  = "ESCROW_LOCKED"
	PaymentStatusReleased      = "RELEASED"
	PaymentStatusRefunded      = "REFUNDED"

	PaymentMethodQRIS           = "QRIS"
	PaymentMethodWisgoPay       = "WISGO_PAY"
	PaymentMethodVirtualAccount = "VIRTUAL_ACCOUNT"

	ArrivalStatusPendingConfirm = "PENDING_PARTICIPANT_CONFIRM"
	ArrivalStatusReleased       = "RELEASED"
)

// GeofenceError menandakan lokasi GPS Host berada di luar radius geofence <= 200m
type GeofenceError struct {
	Message string
}

func (e *GeofenceError) Error() string {
	return e.Message
}

var (
	ErrSharedTripNotFound         = errors.New("Open Trip tidak ditemukan")
	ErrHostCannotJoinOwnTrip      = errors.New("Host tidak perlu bergabung ke trip miliknya sendiri")
	ErrAlreadyJoined              = errors.New("Anda sudah terdaftar pada Open Trip ini")
	ErrSharedTripFull             = errors.New("Kuota kursi Open Trip sudah penuh")
	ErrUnauthorizedDelete         = errors.New("Hanya pembuat (host) yang dapat menghapus Open Trip ini")
	ErrUnauthorizedUpdate         = errors.New("Hanya pembuat (host) yang dapat mengubah Open Trip ini")
	ErrJoinUserIDRequired         = errors.New("user_id wajib diisi untuk bergabung ke Open Trip")
	ErrDeleteUserIDRequired       = errors.New("user_id wajib diisi untuk menghapus Open Trip")
	ErrUpdateUserIDRequired       = errors.New("user_id wajib diisi untuk mengubah Open Trip")
	ErrInvalidUpdatePayload       = errors.New("Payload pembaruan tidak valid: title wajib diisi dan available_seats/cost_per_person tidak boleh negatif")
	ErrRundownUserIDRequired      = errors.New("user_id wajib diisi untuk mengubah rundown Open Trip")
	ErrUnauthorizedRundown        = errors.New("Hanya Host yang dapat mengubah rundown Open Trip ini")
	ErrRundownActivityRequired    = errors.New("activity pada setiap item rundown wajib diisi")
	ErrProposalInvalidPayload     = errors.New("user_id dan activity wajib diisi untuk mengajukan usulan rundown")
	ErrHostCannotProposeRundown   = errors.New("Host dapat langsung menambahkan rundown tanpa perlu mengajukan usulan")
	ErrNotTripParticipant         = errors.New("Hanya peserta yang sudah bergabung ke Open Trip ini yang dapat mengajukan usulan rundown")
	ErrProposalNotFound           = errors.New("Usulan rundown tidak ditemukan")
	ErrUnauthorizedReviewProposal = errors.New("Hanya Host yang dapat meninjau usulan rundown Open Trip ini")
	ErrInvalidProposalReview      = errors.New("user_id wajib diisi dan action harus bernilai 'approve' atau 'reject'")
	ErrProposalAlreadyReviewed    = errors.New("Usulan rundown ini sudah ditinjau sebelumnya")
	ErrPaymentNotFound            = errors.New("Transaksi pembayaran Open Trip tidak ditemukan")
	ErrPaymentUserIDRequired      = errors.New("user_id wajib diisi untuk transaksi pembayaran Open Trip")
	ErrPaymentInvalidSeats        = errors.New("Jumlah kursi (seats) minimal 1")
	ErrPaymentInvalidMethod       = errors.New("Metode pembayaran tidak valid (gunakan QRIS, WISGO_PAY, atau VIRTUAL_ACCOUNT)")
	ErrHostCannotPayOwnTrip       = errors.New("Host tidak dapat melakukan pembayaran pada Open Trip miliknya sendiri")
	ErrPaymentUnauthorized        = errors.New("Anda tidak memiliki akses untuk memproses pembayaran ini")
	ErrPaymentAlreadyProcessed    = errors.New("Pembayaran ini sudah diproses sebelumnya")
	ErrRedeemPayloadRequired      = errors.New("user_id dan qr_ticket_code wajib diisi untuk pencairan Escrow")
	ErrUnauthorizedRedeem         = errors.New("Hanya Host yang dapat memvalidasi E-Ticket dan mencairkan Escrow")
	ErrPaymentNotEscrowLocked     = errors.New("Hanya pembayaran berstatus ESCROW_LOCKED yang dapat dicairkan")
	ErrInvalidQRTicketCode        = errors.New("Kode E-Ticket QR tidak cocok")
	ErrPaymentCannotRefund        = errors.New("Pembayaran yang sudah cair atau sudah di-refund tidak dapat dibatalkan")
	ErrHostArrivalInvalidPayload    = errors.New("user_id, latitude, longitude, dan notes wajib diisi")
	ErrInvalidGPSCoordinates        = errors.New("Koordinat GPS tidak valid")
	ErrUnauthorizedHostArrival      = errors.New("Hanya Host yang dapat melaporkan kehadiran di lokasi trip")
	ErrArrivalAlreadyReleased       = errors.New("Dana Escrow trip ini sudah dicairkan")
	ErrConfirmArrivalUserIDRequired = errors.New("user_id wajib diisi untuk mengonfirmasi kehadiran Host")
	ErrHostCannotConfirmOwnArrival  = errors.New("Host tidak dapat mengonfirmasi laporannya sendiri")
	ErrParticipantNotEscrowLocked   = errors.New("Hanya peserta dengan pembayaran aktif (ESCROW_LOCKED) yang dapat mengonfirmasi kehadiran Host")
	ErrHostArrivalNotSubmitted      = errors.New("Host belum mengirimkan laporan tiba di lokasi")
	ErrHostArrivalAlreadyConfirmed  = errors.New("Kehadiran Host sudah dikonfirmasi dan dana Escrow sudah dicairkan ke Host")
	ErrReadinessUserIDRequired      = errors.New("user_id wajib diisi untuk mengubah kesiapan Open Trip")
	ErrUnauthorizedReadiness        = errors.New("Hanya Host yang dapat mengubah kesiapan Open Trip ini")
	ErrReadinessTitleRequired       = errors.New("Judul (title) pada setiap item kesiapan wajib diisi")
)

var idSequence atomic.Uint64

func generateID(prefix string) string {
	seq := idSequence.Add(1)
	return fmt.Sprintf("%s-%d-%d", prefix, time.Now().UnixNano(), seq)
}

func generateBookingCode() string {
	seq := idSequence.Add(1)
	return fmt.Sprintf("WISGO-OT-%s-%06d%02d", time.Now().Format("060102"), time.Now().UnixNano()%1000000, seq%100)
}

func buildQRTicketCode(tripID, bookingCode string) string {
	return fmt.Sprintf("WISGO-QR-%s-%s", strings.ToUpper(tripID), strings.ToUpper(bookingCode))
}

// Repository antarmuka penyimpanan data komunitas dan papan cari barengan
type Repository interface {
	SaveCommunityPlace(place models.CommunityPlace) error
	GetCommunityPlaces() []models.CommunityPlace
	SaveSharedTrip(trip models.SharedTrip) error
	GetSharedTrips() []models.SharedTrip
	GetSharedTripByID(id string) (*models.SharedTrip, []models.OpenTripParticipant, error)
	UpdateSharedTrip(trip models.SharedTrip, userID string) (*models.SharedTrip, error)
	JoinSharedTrip(id, userID, fullName, phoneNumber string) (*models.SharedTrip, error)
	DeleteSharedTrip(id, userID string) error
	GetSharedTripRundownData(tripID string) (*SharedTripRundownResponse, error)
	ReplaceSharedTripRundown(tripID, userID string, items []models.OpenTripRundown) ([]models.OpenTripRundown, error)
	CreateRundownProposal(tripID, userID string, proposal models.OpenTripRundownProposal) (*models.OpenTripRundownProposal, error)
	ReviewRundownProposal(tripID, proposalID, userID, action string) (*models.OpenTripRundownProposal, []models.OpenTripRundown, error)
	CreateOpenTripPayment(tripID string, payment models.OpenTripPayment) (*models.OpenTripPayment, error)
	ConfirmOpenTripPayment(tripID, paymentID, userID string) (*models.OpenTripPayment, *models.SharedTrip, error)
	RedeemOpenTripEscrow(tripID, paymentID, userID, qrTicketCode string) (*models.OpenTripPayment, error)
	RefundOpenTripPayment(tripID, paymentID, userID, reason string) (*models.OpenTripPayment, *models.SharedTrip, error)
	ListOpenTripPayments(tripID, userID string) ([]models.OpenTripPayment, error)
	GetUserOpenTripParticipation(userID string) ([]string, []models.OpenTripPayment, error)
	UpsertHostArrivalReport(report models.OpenTripArrivalReport) (*models.OpenTripArrivalReport, error)
	ConfirmHostArrival(tripID, userID, fullName string) (*models.OpenTripArrivalReport, []models.OpenTripPayment, error)
	GetHostArrivalData(tripID string) (*models.SharedTrip, *models.OpenTripArrivalReport, []models.OpenTripPayment, error)
	GetSharedTripReadiness(tripID string) (*SharedTripReadinessResponse, error)
	ReplaceSharedTripReadiness(tripID, userID string, items []models.OpenTripReadinessItem) ([]models.OpenTripReadinessItem, error)
}

func computeReadinessSummary(items []models.OpenTripReadinessItem) ReadinessSummary {
	total := len(items)
	if total == 0 {
		return ReadinessSummary{DoneCount: 0, TotalCount: 0, Percent: 0}
	}
	done := 0
	for _, item := range items {
		if item.IsDone {
			done++
		}
	}
	return ReadinessSummary{
		DoneCount:  done,
		TotalCount: total,
		Percent:    (done * 100) / total,
	}
}

type inMemoryRepository struct {
	mu              sync.RWMutex
	communityPlaces []models.CommunityPlace
	sharedTrips     []models.SharedTrip
	participants    map[string][]models.OpenTripParticipant
	rundowns        map[string][]models.OpenTripRundown
	proposals       map[string][]models.OpenTripRundownProposal
	payments        map[string][]models.OpenTripPayment
	arrivalReports  map[string]models.OpenTripArrivalReport
	readinessByTrip map[string][]models.OpenTripReadinessItem
}

// NewRepository membuat instance repository baru dengan initial seeder
func NewRepository() Repository {
	repo := &inMemoryRepository{
		communityPlaces: make([]models.CommunityPlace, 0),
		sharedTrips:     make([]models.SharedTrip, 0),
		participants:    make(map[string][]models.OpenTripParticipant),
		rundowns:        make(map[string][]models.OpenTripRundown),
		proposals:       make(map[string][]models.OpenTripRundownProposal),
		payments:        make(map[string][]models.OpenTripPayment),
		arrivalReports:  make(map[string]models.OpenTripArrivalReport),
		readinessByTrip: make(map[string][]models.OpenTripReadinessItem),
	}
	repo.seedData()
	return repo
}

func (r *inMemoryRepository) seedData() {
	// Seeder tempat komunitas
	r.communityPlaces = []models.CommunityPlace{
		{
			ID:          "cp-001",
			UserID:      "usr-001",
			Name:        "Air Terjun Lubuk Batang",
			Category:    "Hidden Gem Alam",
			CityRegency: "Kabupaten Lima Puluh Kota",
			Description: "Air terjun tersembunyi dengan pasir putih di tengah tebing batu alam nan asri",
			Latitude:    -0.0825,
			Longitude:   100.6550,
			TipsMenjaga: "Wajib bawa kembali sampah plastik, dilarang merusak vegetasi tebing dan hindari membuat suara bising berlebih",
			IsSensitive: true,
			Status:      "PENDING_CURATION",
			CreatedAt:   time.Now().Add(-24 * time.Hour),
		},
	}

	// Seeder shared trips
	r.sharedTrips = []models.SharedTrip{
		{
			ID:               "st-001",
			UserID:           "usr-002",
			Title:            "Barengan Sewa Avanza: Padang - Lembah Harau PP",
			DestinationRoute: "Bandara BIM / Padang Kota -> Bukittinggi -> Lembah Harau",
			DepartureDate:    time.Now().Add(48 * time.Hour),
			AvailableSeats:   3,
			CostPerPerson:    75000.0,
			ContactWA:        "6281234567890",
			CreatedAt:        time.Now().Add(-12 * time.Hour),
		},
	}
}

func (r *inMemoryRepository) findTripIndexLocked(id string) int {
	for i := range r.sharedTrips {
		if r.sharedTrips[i].ID == id {
			return i
		}
	}
	return -1
}

func (r *inMemoryRepository) SaveCommunityPlace(place models.CommunityPlace) error {
	r.mu.Lock()
	defer r.mu.Unlock()

	r.communityPlaces = append(r.communityPlaces, place)
	return nil
}

func (r *inMemoryRepository) GetCommunityPlaces() []models.CommunityPlace {
	r.mu.RLock()
	defer r.mu.RUnlock()

	result := make([]models.CommunityPlace, len(r.communityPlaces))
	copy(result, r.communityPlaces)
	return result
}

func (r *inMemoryRepository) SaveSharedTrip(trip models.SharedTrip) error {
	r.mu.Lock()
	defer r.mu.Unlock()

	r.sharedTrips = append(r.sharedTrips, trip)
	return nil
}

func (r *inMemoryRepository) GetSharedTrips() []models.SharedTrip {
	r.mu.RLock()
	defer r.mu.RUnlock()

	result := make([]models.SharedTrip, len(r.sharedTrips))
	copy(result, r.sharedTrips)
	return result
}

func (r *inMemoryRepository) JoinSharedTrip(id, userID, fullName, phoneNumber string) (*models.SharedTrip, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	idx := r.findTripIndexLocked(id)
	if idx == -1 {
		return nil, ErrSharedTripNotFound
	}
	if r.sharedTrips[idx].UserID == userID {
		return nil, ErrHostCannotJoinOwnTrip
	}
	for _, p := range r.participants[id] {
		if p.UserID == userID {
			return nil, ErrAlreadyJoined
		}
	}
	if r.sharedTrips[idx].AvailableSeats <= 0 {
		return nil, ErrSharedTripFull
	}

	r.sharedTrips[idx].AvailableSeats--
	r.participants[id] = append(r.participants[id], models.OpenTripParticipant{
		ID:          generateID("otp"),
		TripID:      id,
		UserID:      userID,
		FullName:    fullName,
		PhoneNumber: phoneNumber,
		JoinedAt:    time.Now(),
	})

	updated := r.sharedTrips[idx]
	return &updated, nil
}

func (r *inMemoryRepository) DeleteSharedTrip(id, userID string) error {
	r.mu.Lock()
	defer r.mu.Unlock()

	idx := r.findTripIndexLocked(id)
	if idx == -1 {
		return ErrSharedTripNotFound
	}
	if r.sharedTrips[idx].UserID != userID {
		return ErrUnauthorizedDelete
	}

	r.sharedTrips = append(r.sharedTrips[:idx], r.sharedTrips[idx+1:]...)
	delete(r.participants, id)
	delete(r.rundowns, id)
	delete(r.proposals, id)
	delete(r.payments, id)
	delete(r.arrivalReports, id)
	delete(r.readinessByTrip, id)
	return nil
}

func (r *inMemoryRepository) GetSharedTripReadiness(tripID string) (*SharedTripReadinessResponse, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	idx := r.findTripIndexLocked(tripID)
	if idx == -1 {
		return nil, ErrSharedTripNotFound
	}

	stored := r.readinessByTrip[tripID]
	items := make([]models.OpenTripReadinessItem, len(stored))
	copy(items, stored)
	sort.SliceStable(items, func(i, j int) bool {
		return items[i].SortOrder < items[j].SortOrder
	})

	return &SharedTripReadinessResponse{
		TripID:     tripID,
		HostUserID: r.sharedTrips[idx].UserID,
		Readiness:  items,
		Summary:    computeReadinessSummary(items),
	}, nil
}

func (r *inMemoryRepository) ReplaceSharedTripReadiness(tripID, userID string, items []models.OpenTripReadinessItem) ([]models.OpenTripReadinessItem, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	idx := r.findTripIndexLocked(tripID)
	if idx == -1 {
		return nil, ErrSharedTripNotFound
	}
	if r.sharedTrips[idx].UserID != userID {
		return nil, ErrUnauthorizedReadiness
	}

	now := time.Now()
	saved := make([]models.OpenTripReadinessItem, 0, len(items))
	for i, item := range items {
		if strings.TrimSpace(item.ID) == "" {
			item.ID = generateID("rdy")
		}
		item.TripID = tripID
		item.SortOrder = i
		if strings.TrimSpace(item.Category) == "" {
			item.Category = "Logistik"
		}
		if item.CreatedAt.IsZero() {
			item.CreatedAt = now
		}
		item.UpdatedAt = now
		saved = append(saved, item)
	}

	r.readinessByTrip[tripID] = saved

	out := make([]models.OpenTripReadinessItem, len(saved))
	copy(out, saved)
	return out, nil
}

func (r *inMemoryRepository) GetSharedTripRundownData(tripID string) (*SharedTripRundownResponse, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	idx := r.findTripIndexLocked(tripID)
	if idx == -1 {
		return nil, ErrSharedTripNotFound
	}

	rundowns := make([]models.OpenTripRundown, len(r.rundowns[tripID]))
	copy(rundowns, r.rundowns[tripID])
	sort.SliceStable(rundowns, func(i, j int) bool {
		return rundowns[i].SortOrder < rundowns[j].SortOrder
	})

	proposals := make([]models.OpenTripRundownProposal, len(r.proposals[tripID]))
	copy(proposals, r.proposals[tripID])

	participants := make([]models.OpenTripParticipant, len(r.participants[tripID]))
	copy(participants, r.participants[tripID])

	return &SharedTripRundownResponse{
		TripID:       tripID,
		HostUserID:   r.sharedTrips[idx].UserID,
		Rundown:      rundowns,
		Proposals:    proposals,
		Participants: participants,
	}, nil
}

func (r *inMemoryRepository) ReplaceSharedTripRundown(tripID, userID string, items []models.OpenTripRundown) ([]models.OpenTripRundown, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	idx := r.findTripIndexLocked(tripID)
	if idx == -1 {
		return nil, ErrSharedTripNotFound
	}
	if r.sharedTrips[idx].UserID != userID {
		return nil, ErrUnauthorizedRundown
	}

	now := time.Now()
	saved := make([]models.OpenTripRundown, 0, len(items))
	for i, item := range items {
		if item.ID == "" {
			item.ID = generateID("rd")
		}
		item.TripID = tripID
		item.SortOrder = i + 1
		if item.Status == "" {
			item.Status = "Akan Datang"
		}
		if item.CreatedAt.IsZero() {
			item.CreatedAt = now
		}
		item.UpdatedAt = now
		saved = append(saved, item)
	}

	r.rundowns[tripID] = saved

	out := make([]models.OpenTripRundown, len(saved))
	copy(out, saved)
	return out, nil
}

func (r *inMemoryRepository) CreateRundownProposal(tripID, userID string, proposal models.OpenTripRundownProposal) (*models.OpenTripRundownProposal, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	idx := r.findTripIndexLocked(tripID)
	if idx == -1 {
		return nil, ErrSharedTripNotFound
	}
	if r.sharedTrips[idx].UserID == userID {
		return nil, ErrHostCannotProposeRundown
	}

	var matchedParticipant *models.OpenTripParticipant
	for i := range r.participants[tripID] {
		if r.participants[tripID][i].UserID == userID {
			matchedParticipant = &r.participants[tripID][i]
			break
		}
	}
	if matchedParticipant == nil {
		return nil, ErrNotTripParticipant
	}

	if proposal.ID == "" {
		proposal.ID = generateID("prp")
	}
	proposal.TripID = tripID
	proposal.ProposerID = userID
	if proposal.ProposerName == "" {
		proposal.ProposerName = matchedParticipant.FullName
	}
	proposal.Status = "PENDING"
	if proposal.CreatedAt.IsZero() {
		proposal.CreatedAt = time.Now()
	}

	r.proposals[tripID] = append(r.proposals[tripID], proposal)
	out := proposal
	return &out, nil
}

func (r *inMemoryRepository) ReviewRundownProposal(tripID, proposalID, userID, action string) (*models.OpenTripRundownProposal, []models.OpenTripRundown, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	idx := r.findTripIndexLocked(tripID)
	if idx == -1 {
		return nil, nil, ErrSharedTripNotFound
	}
	if r.sharedTrips[idx].UserID != userID {
		return nil, nil, ErrUnauthorizedReviewProposal
	}

	propIdx := -1
	for i := range r.proposals[tripID] {
		if r.proposals[tripID][i].ID == proposalID {
			propIdx = i
			break
		}
	}
	if propIdx == -1 {
		return nil, nil, ErrProposalNotFound
	}
	if r.proposals[tripID][propIdx].Status != "PENDING" {
		return nil, nil, ErrProposalAlreadyReviewed
	}

	now := time.Now()
	if action == "approve" {
		maxOrder := 0
		for _, item := range r.rundowns[tripID] {
			if item.SortOrder > maxOrder {
				maxOrder = item.SortOrder
			}
		}
		p := r.proposals[tripID][propIdx]
		r.rundowns[tripID] = append(r.rundowns[tripID], models.OpenTripRundown{
			ID:        generateID("rd"),
			TripID:    tripID,
			SortOrder: maxOrder + 1,
			TimeSlot:  p.TimeSlot,
			Activity:  p.Activity,
			Location:  p.Location,
			Notes:     p.Notes,
			Status:    "Akan Datang",
			CreatedAt: now,
			UpdatedAt: now,
		})
		r.proposals[tripID][propIdx].Status = "APPROVED"
	} else {
		r.proposals[tripID][propIdx].Status = "REJECTED"
	}
	r.proposals[tripID][propIdx].ReviewedAt = &now

	updatedProposal := r.proposals[tripID][propIdx]
	rundowns := make([]models.OpenTripRundown, len(r.rundowns[tripID]))
	copy(rundowns, r.rundowns[tripID])
	sort.SliceStable(rundowns, func(i, j int) bool {
		return rundowns[i].SortOrder < rundowns[j].SortOrder
	})

	return &updatedProposal, rundowns, nil
}

func (r *inMemoryRepository) GetSharedTripByID(id string) (*models.SharedTrip, []models.OpenTripParticipant, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	for i := range r.sharedTrips {
		if r.sharedTrips[i].ID == id {
			tripCopy := r.sharedTrips[i]
			parts := make([]models.OpenTripParticipant, len(r.participants[id]))
			copy(parts, r.participants[id])
			return &tripCopy, parts, nil
		}
	}

	return nil, nil, ErrSharedTripNotFound
}

func (r *inMemoryRepository) UpdateSharedTrip(trip models.SharedTrip, userID string) (*models.SharedTrip, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	idx := -1
	for i := range r.sharedTrips {
		if r.sharedTrips[i].ID == trip.ID {
			idx = i
			break
		}
	}
	if idx == -1 {
		return nil, ErrSharedTripNotFound
	}
	if r.sharedTrips[idx].UserID != userID {
		return nil, ErrUnauthorizedUpdate
	}

	r.sharedTrips[idx].Title = trip.Title
	r.sharedTrips[idx].DestinationID = trip.DestinationID
	r.sharedTrips[idx].Category = trip.Category
	r.sharedTrips[idx].DestinationRoute = trip.DestinationRoute
	r.sharedTrips[idx].DepartureDate = trip.DepartureDate
	r.sharedTrips[idx].AvailableSeats = trip.AvailableSeats
	r.sharedTrips[idx].CostPerPerson = trip.CostPerPerson
	r.sharedTrips[idx].ContactWA = trip.ContactWA

	updated := r.sharedTrips[idx]
	return &updated, nil
}

func (r *inMemoryRepository) CreateOpenTripPayment(tripID string, payment models.OpenTripPayment) (*models.OpenTripPayment, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	tripIdx := r.findTripIndexLocked(tripID)
	if tripIdx == -1 {
		return nil, ErrSharedTripNotFound
	}
	trip := r.sharedTrips[tripIdx]
	if trip.UserID == payment.UserID {
		return nil, ErrHostCannotPayOwnTrip
	}
	for _, existing := range r.payments[tripID] {
		if existing.UserID == payment.UserID &&
			(existing.Status == PaymentStatusEscrowLocked || existing.Status == PaymentStatusReleased) {
			return nil, ErrAlreadyJoined
		}
	}
	if payment.Seats > trip.AvailableSeats {
		return nil, ErrSharedTripFull
	}

	payment.ID = generateID("pay")
	payment.BookingCode = generateBookingCode()
	payment.TripID = tripID
	payment.Amount = trip.CostPerPerson * float64(payment.Seats)
	payment.Status = PaymentStatusPending
	payment.QRTicketCode = ""
	payment.PaidAt = nil
	payment.RedeemedAt = nil
	payment.RefundedAt = nil
	payment.CreatedAt = time.Now()

	r.payments[tripID] = append(r.payments[tripID], payment)
	out := payment
	return &out, nil
}

func (r *inMemoryRepository) ConfirmOpenTripPayment(tripID, paymentID, userID string) (*models.OpenTripPayment, *models.SharedTrip, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	tripIdx := r.findTripIndexLocked(tripID)
	if tripIdx == -1 {
		return nil, nil, ErrSharedTripNotFound
	}

	payIdx := -1
	for i := range r.payments[tripID] {
		if r.payments[tripID][i].ID == paymentID {
			payIdx = i
			break
		}
	}
	if payIdx == -1 {
		return nil, nil, ErrPaymentNotFound
	}

	p := &r.payments[tripID][payIdx]
	if p.UserID != userID {
		return nil, nil, ErrPaymentUnauthorized
	}
	if p.Status != PaymentStatusPending {
		return nil, nil, ErrPaymentAlreadyProcessed
	}
	if r.sharedTrips[tripIdx].AvailableSeats < p.Seats {
		return nil, nil, ErrSharedTripFull
	}

	now := time.Now()
	r.sharedTrips[tripIdx].AvailableSeats -= p.Seats

	alreadyParticipant := false
	for _, part := range r.participants[tripID] {
		if part.UserID == p.UserID {
			alreadyParticipant = true
			break
		}
	}
	if !alreadyParticipant {
		r.participants[tripID] = append(r.participants[tripID], models.OpenTripParticipant{
			ID:          generateID("otp"),
			TripID:      tripID,
			UserID:      p.UserID,
			FullName:    p.FullName,
			PhoneNumber: p.PhoneNumber,
			JoinedAt:    now,
		})
	}

	p.QRTicketCode = buildQRTicketCode(tripID, p.BookingCode)
	p.Status = PaymentStatusEscrowLocked
	p.PaidAt = &now

	payCopy := *p
	tripCopy := r.sharedTrips[tripIdx]
	return &payCopy, &tripCopy, nil
}

func (r *inMemoryRepository) RedeemOpenTripEscrow(tripID, paymentID, userID, qrTicketCode string) (*models.OpenTripPayment, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	tripIdx := r.findTripIndexLocked(tripID)
	if tripIdx == -1 {
		return nil, ErrSharedTripNotFound
	}

	payIdx := -1
	for i := range r.payments[tripID] {
		if r.payments[tripID][i].ID == paymentID {
			payIdx = i
			break
		}
	}
	if payIdx == -1 {
		return nil, ErrPaymentNotFound
	}

	if r.sharedTrips[tripIdx].UserID != userID {
		return nil, ErrUnauthorizedRedeem
	}

	p := &r.payments[tripID][payIdx]
	if p.Status != PaymentStatusEscrowLocked {
		return nil, ErrPaymentNotEscrowLocked
	}
	if strings.TrimSpace(qrTicketCode) != p.QRTicketCode {
		return nil, ErrInvalidQRTicketCode
	}

	now := time.Now()
	p.Status = PaymentStatusReleased
	p.RedeemedAt = &now

	payCopy := *p
	return &payCopy, nil
}

func (r *inMemoryRepository) RefundOpenTripPayment(tripID, paymentID, userID, reason string) (*models.OpenTripPayment, *models.SharedTrip, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	tripIdx := r.findTripIndexLocked(tripID)
	if tripIdx == -1 {
		return nil, nil, ErrSharedTripNotFound
	}

	payIdx := -1
	for i := range r.payments[tripID] {
		if r.payments[tripID][i].ID == paymentID {
			payIdx = i
			break
		}
	}
	if payIdx == -1 {
		return nil, nil, ErrPaymentNotFound
	}

	p := &r.payments[tripID][payIdx]
	if p.UserID != userID && r.sharedTrips[tripIdx].UserID != userID {
		return nil, nil, ErrPaymentUnauthorized
	}
	if p.Status == PaymentStatusReleased || p.Status == PaymentStatusRefunded {
		return nil, nil, ErrPaymentCannotRefund
	}

	if p.Status == PaymentStatusEscrowLocked {
		r.sharedTrips[tripIdx].AvailableSeats += p.Seats
		filtered := make([]models.OpenTripParticipant, 0, len(r.participants[tripID]))
		for _, part := range r.participants[tripID] {
			if part.UserID != p.UserID {
				filtered = append(filtered, part)
			}
		}
		r.participants[tripID] = filtered
	}

	now := time.Now()
	p.Status = PaymentStatusRefunded
	p.RefundedAt = &now

	payCopy := *p
	tripCopy := r.sharedTrips[tripIdx]
	return &payCopy, &tripCopy, nil
}

func (r *inMemoryRepository) ListOpenTripPayments(tripID, userID string) ([]models.OpenTripPayment, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	tripIdx := r.findTripIndexLocked(tripID)
	if tripIdx == -1 {
		return nil, ErrSharedTripNotFound
	}

	isHost := userID != "" && r.sharedTrips[tripIdx].UserID == userID
	result := make([]models.OpenTripPayment, 0)
	for _, p := range r.payments[tripID] {
		if userID == "" || isHost || p.UserID == userID {
			result = append(result, p)
		}
	}
	return result, nil
}

func (r *inMemoryRepository) GetUserOpenTripParticipation(userID string) ([]string, []models.OpenTripPayment, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	tripSet := make(map[string]struct{})
	for tripID, parts := range r.participants {
		for _, p := range parts {
			if p.UserID == userID {
				tripSet[tripID] = struct{}{}
				break
			}
		}
	}

	activePayments := make([]models.OpenTripPayment, 0)
	for tripID, pays := range r.payments {
		for _, p := range pays {
			if p.UserID == userID && (p.Status == PaymentStatusEscrowLocked || p.Status == PaymentStatusReleased) {
				if p.TripID != "" {
					tripSet[p.TripID] = struct{}{}
				} else {
					tripSet[tripID] = struct{}{}
				}
				activePayments = append(activePayments, p)
			}
		}
	}

	sort.SliceStable(activePayments, func(i, j int) bool {
		return activePayments[i].CreatedAt.After(activePayments[j].CreatedAt)
	})

	joinedTripIDs := make([]string, 0, len(tripSet))
	for tripID := range tripSet {
		joinedTripIDs = append(joinedTripIDs, tripID)
	}
	sort.Strings(joinedTripIDs)

	return joinedTripIDs, activePayments, nil
}

func (r *inMemoryRepository) UpsertHostArrivalReport(report models.OpenTripArrivalReport) (*models.OpenTripArrivalReport, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	tripIdx := r.findTripIndexLocked(report.TripID)
	if tripIdx == -1 {
		return nil, ErrSharedTripNotFound
	}
	if r.sharedTrips[tripIdx].UserID != report.HostUserID {
		return nil, ErrUnauthorizedHostArrival
	}
	if existing, ok := r.arrivalReports[report.TripID]; ok && existing.Status == ArrivalStatusReleased {
		return nil, ErrArrivalAlreadyReleased
	}

	if report.ReportedAt.IsZero() {
		report.ReportedAt = time.Now()
	}
	report.Status = ArrivalStatusPendingConfirm
	report.ConfirmedByUserID = ""
	report.ConfirmedByName = ""
	report.ReleasedAmount = 0
	report.ReleasedCount = 0
	report.ConfirmedAt = nil

	r.arrivalReports[report.TripID] = report
	out := report
	return &out, nil
}

func (r *inMemoryRepository) ConfirmHostArrival(tripID, userID, fullName string) (*models.OpenTripArrivalReport, []models.OpenTripPayment, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	tripIdx := r.findTripIndexLocked(tripID)
	if tripIdx == -1 {
		return nil, nil, ErrSharedTripNotFound
	}
	if r.sharedTrips[tripIdx].UserID == userID {
		return nil, nil, ErrHostCannotConfirmOwnArrival
	}

	hasEscrowLocked := false
	hasReleased := false
	for _, p := range r.payments[tripID] {
		if p.UserID != userID {
			continue
		}
		if p.Status == PaymentStatusEscrowLocked {
			hasEscrowLocked = true
		} else if p.Status == PaymentStatusReleased {
			hasReleased = true
		}
		if fullName == "" && p.FullName != "" {
			fullName = p.FullName
		}
	}
	if !hasEscrowLocked && !hasReleased {
		return nil, nil, ErrParticipantNotEscrowLocked
	}

	report, exists := r.arrivalReports[tripID]
	if !exists {
		return nil, nil, ErrHostArrivalNotSubmitted
	}
	if report.Status == ArrivalStatusReleased {
		return nil, nil, ErrHostArrivalAlreadyConfirmed
	}
	if !hasEscrowLocked {
		return nil, nil, ErrParticipantNotEscrowLocked
	}

	if fullName == "" {
		for _, part := range r.participants[tripID] {
			if part.UserID == userID && part.FullName != "" {
				fullName = part.FullName
				break
			}
		}
	}

	now := time.Now()
	updatedPayments := make([]models.OpenTripPayment, 0)
	var totalReleased float64
	for i := range r.payments[tripID] {
		if r.payments[tripID][i].Status == PaymentStatusEscrowLocked {
			r.payments[tripID][i].Status = PaymentStatusReleased
			r.payments[tripID][i].RedeemedAt = &now
			totalReleased += r.payments[tripID][i].Amount
			updatedPayments = append(updatedPayments, r.payments[tripID][i])
		}
	}

	report.Status = ArrivalStatusReleased
	report.ConfirmedByUserID = userID
	report.ConfirmedByName = fullName
	report.ReleasedAmount = totalReleased
	report.ReleasedCount = len(updatedPayments)
	report.ConfirmedAt = &now
	r.arrivalReports[tripID] = report

	out := report
	return &out, updatedPayments, nil
}

func (r *inMemoryRepository) GetHostArrivalData(tripID string) (*models.SharedTrip, *models.OpenTripArrivalReport, []models.OpenTripPayment, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	tripIdx := r.findTripIndexLocked(tripID)
	if tripIdx == -1 {
		return nil, nil, nil, ErrSharedTripNotFound
	}
	tripCopy := r.sharedTrips[tripIdx]

	var reportPtr *models.OpenTripArrivalReport
	if rep, ok := r.arrivalReports[tripID]; ok {
		repCopy := rep
		reportPtr = &repCopy
	}

	payments := make([]models.OpenTripPayment, len(r.payments[tripID]))
	copy(payments, r.payments[tripID])

	return &tripCopy, reportPtr, payments, nil
}
