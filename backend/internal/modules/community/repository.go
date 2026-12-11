package community

import (
	"errors"
	"fmt"
	"math"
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

	PackingConfirmStatusConfirmed    = "CONFIRMED"
	PackingConfirmStatusNeedsReconf  = "NEEDS_RECONFIRM"
	PackingConfirmStatusIncomplete   = "BELUM_LENGKAP"

	VerificationStatusPendingAdmin = "PENDING_ADMIN"
	VerificationStatusApproved     = "APPROVED"
	VerificationStatusRejected     = "REJECTED"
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
	ErrInvalidVerifyAction        = errors.New("action moderasi harus bernilai 'approve' atau 'reject'")
	ErrRejectionReasonRequired    = errors.New("rejection_reason wajib diisi saat menolak pengajuan Open Trip")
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
	ErrPaymentInvalidSeats             = errors.New("Jumlah kursi (seats) minimal 1")
	ErrPaymentInvalidMethod            = errors.New("Metode pembayaran tidak valid (gunakan QRIS, WISGO_PAY, atau VIRTUAL_ACCOUNT)")
	ErrPaymentEmergencyContactRequired = errors.New("Kontak darurat (emergency_contact) wajib diisi minimal 8 digit angka")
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
	ErrPackingUserIDRequired        = errors.New("user_id wajib diisi untuk fitur barang bawaan Open Trip")
	ErrUnauthorizedPackingManage    = errors.New("Hanya Host yang dapat mengelola daftar barang bawaan Open Trip ini")
	ErrPackingItemNameRequired      = errors.New("item_name pada setiap barang bawaan wajib diisi")
	ErrPackingNotParticipant        = errors.New("Hanya peserta yang sudah bergabung ke Open Trip ini yang dapat mencentang atau mengonfirmasi barang bawaan")
	ErrHostCannotCheckPacking       = errors.New("Host bertugas menyusun daftar barang bawaan; checklist dan konfirmasi dilakukan oleh peserta")
	ErrPackingItemNotFound          = errors.New("Item barang bawaan tidak ditemukan pada Open Trip ini")
	ErrPackingListEmpty             = errors.New("Daftar barang bawaan dari Host belum tersedia untuk dikonfirmasi")
	ErrPackingIncompleteRequired    = errors.New("Seluruh barang bawaan Wajib harus dicentang terlebih dahulu sebelum konfirmasi kelengkapan")
	ErrInvalidCategoryModuleType    = errors.New("module_type tidak valid: hanya 'trip_readiness' atau 'trip_packing' yang dikelola BE-2")
	ErrCategoryNameRequired         = errors.New("Nama kategori wajib diisi")
	ErrCategoryNotFound             = errors.New("Kategori tidak ditemukan")
	ErrCategoryDuplicate            = errors.New("Nama atau slug kategori sudah digunakan")
	ErrCategoryForbiddenModule      = errors.New("Kategori ini berada di luar cakupan modul BE-2 (Open Trip)")
	ErrTripNotApproved              = errors.New("Open Trip belum disetujui Admin sehingga belum dapat menerima pendaftaran")
	ErrOrganizerReviewNotEligible   = errors.New("Hanya peserta dengan pembayaran berstatus RELEASED yang dapat memberikan ulasan penyelenggara")
	ErrOrganizerReviewDuplicate     = errors.New("Anda sudah memberikan ulasan untuk penyelenggara pada Open Trip ini")
	ErrOrganizerReviewInvalid       = errors.New("Rating ulasan harus bernilai antara 1 hingga 5 dan user_id wajib diisi")
	ErrHostCannotReviewSelf         = errors.New("Host tidak dapat memberikan ulasan pada Open Trip miliknya sendiri")
	ErrOverlappingTrip              = errors.New("Jadwal bentrok dengan Open Trip aktif Anda")
)

var wibLocation = time.FixedZone("WIB", 7*3600)

// parseTripDaySpan mengekstrak jumlah hari dari field duration (mis. "2 Hari 1 Malam" -> 2, default 1).
func parseTripDaySpan(duration string) int {
	n := 0
	found := false
	for _, r := range duration {
		if r >= '0' && r <= '9' {
			n = n*10 + int(r-'0')
			found = true
		} else if found {
			break
		}
	}
	if !found || n < 1 {
		return 1
	}
	if n > 30 {
		return 30
	}
	return n
}

func tripCalendarRangeWIB(dep time.Time, duration string) (time.Time, time.Time) {
	local := dep.In(wibLocation)
	start := time.Date(local.Year(), local.Month(), local.Day(), 0, 0, 0, 0, wibLocation)
	end := start.AddDate(0, 0, parseTripDaySpan(duration)-1)
	return start, end
}

func tripsOverlapWIB(depA time.Time, durA string, depB time.Time, durB string) bool {
	if depA.IsZero() || depB.IsZero() {
		return false
	}
	startA, endA := tripCalendarRangeWIB(depA, durA)
	startB, endB := tripCalendarRangeWIB(depB, durB)
	return !endA.Before(startB) && !endB.Before(startA)
}

func overlapTripError(conflictTitle string, conflictDep time.Time, asHost bool) error {
	dateStr := conflictDep.In(wibLocation).Format("02 Jan 2006")
	roleLabel := "peserta"
	if asHost {
		roleLabel = "Host penyelenggara"
	}
	return fmt.Errorf("%w: Anda sudah terjadwal sebagai %s pada \"%s\" (%s)", ErrOverlappingTrip, roleLabel, strings.TrimSpace(conflictTitle), dateStr)
}

func isTripApproved(status string) bool {
	s := strings.TrimSpace(status)
	return s == "" || strings.EqualFold(s, VerificationStatusApproved)
}

func countDigits(s string) int {
	n := 0
	for _, r := range s {
		if r >= '0' && r <= '9' {
			n++
		}
	}
	return n
}

func trimEmergencyContact(s string) string {
	s = strings.TrimSpace(s)
	runes := []rune(s)
	if len(runes) > 120 {
		return strings.TrimSpace(string(runes[:120]))
	}
	return s
}

// splitEmergencyContact memecah format "Nama Kerabat (0812xxxx)" atau nomor polos untuk sinkronisasi ke tabel users
func splitEmergencyContact(raw string) (name string, phone string) {
	s := strings.TrimSpace(raw)
	if s == "" {
		return "", ""
	}
	if openIdx := strings.LastIndex(s, "("); openIdx > 0 && strings.HasSuffix(s, ")") {
		candName := strings.TrimSpace(s[:openIdx])
		candPhone := strings.TrimSpace(s[openIdx+1 : len(s)-1])
		if countDigits(candPhone) >= 8 {
			return candName, candPhone
		}
	}
	return "", s
}

func populateTripQuota(t *models.SharedTrip) {
	if t == nil {
		return
	}
	if t.QuotaMax <= 0 {
		t.QuotaMax = t.AvailableSeats
	}
	filled := t.QuotaMax - t.AvailableSeats
	if filled < 0 {
		filled = 0
	}
	t.QuotaFilled = filled
}

func isAllowedBE2CategoryModule(moduleType string) bool {
	switch strings.ToLower(strings.TrimSpace(moduleType)) {
	case "trip_readiness", "trip_packing":
		return true
	default:
		return false
	}
}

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

// matchesTicketVerificationCode mencocokkan input Host dengan qr_ticket_code atau booking_code milik payment terkait.
func matchesTicketVerificationCode(input string, p models.OpenTripPayment) bool {
	code := strings.TrimSpace(input)
	if code == "" {
		return false
	}
	if p.QRTicketCode != "" && strings.EqualFold(code, strings.TrimSpace(p.QRTicketCode)) {
		return true
	}
	if p.BookingCode != "" && strings.EqualFold(code, strings.TrimSpace(p.BookingCode)) {
		return true
	}
	return false
}

// Repository antarmuka penyimpanan data komunitas dan papan cari barengan
type Repository interface {
	SaveCommunityPlace(place models.CommunityPlace) error
	GetCommunityPlaces() []models.CommunityPlace
	SaveSharedTrip(trip models.SharedTrip) error
	GetSharedTrips() []models.SharedTrip
	GetSharedTripByID(id string) (*models.SharedTrip, []models.OpenTripParticipant, error)
	UpdateSharedTrip(trip models.SharedTrip, userID string) (*models.SharedTrip, error)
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
	ListCategoriesByModule(moduleType string) ([]models.MasterCategory, error)
	ListAllCategoriesByModule(moduleType string) ([]models.MasterCategory, error)
	CreateMasterCategory(cat models.MasterCategory) (*models.MasterCategory, error)
	UpdateMasterCategory(id string, req UpdateCommunityCategoryRequest) (*models.MasterCategory, error)
	SoftDeleteMasterCategory(id string) (*models.MasterCategory, error)
	GetSharedTripReadiness(tripID string) (*SharedTripReadinessResponse, error)
	ReplaceSharedTripReadiness(tripID, userID string, items []models.OpenTripReadinessItem) ([]models.OpenTripReadinessItem, error)
	GetSharedTripPackingData(tripID, viewerUserID string) (*SharedTripPackingResponse, error)
	UpsertSharedTripPackingItems(tripID, hostUserID string, items []models.OpenTripPackingItem) ([]models.OpenTripPackingItem, error)
	ToggleParticipantPackingCheck(tripID, userID, itemID string, isPacked bool) (*models.OpenTripPackingCheck, *models.OpenTripPackingConfirmation, error)
	ConfirmParticipantPacking(tripID, userID, fullName, disclaimer string) (*models.OpenTripPackingConfirmation, error)
	UpsertOrganizerKYC(kyc models.OpenTripOrganizerKYC) (*models.OpenTripOrganizerKYC, error)
	GetOrganizerKYC(userID string) (*models.OpenTripOrganizerKYC, error)
	ListAdminOpenTripsWithKYC(statusFilter string) ([]AdminOpenTripModerationItem, error)
	ListAllAdminOpenTripPayments(tripIDFilter, statusFilter string) ([]AdminOpenTripPaymentItem, error)
	VerifyOpenTrip(tripID, action, rejectionReason, adminID string) (*models.SharedTrip, *models.OpenTripOrganizerKYC, error)
	GetUserFinalizedTripIDs(userID string) ([]string, error)
	GetUserReviewedTripIDs(userID string) ([]string, error)
	CreateOrganizerReview(review models.OpenTripOrganizerReview) (*models.OpenTripOrganizerReview, error)
	GetOrganizerReviews(organizerUserID string) ([]models.OpenTripOrganizerReview, float64, int, int, error)
}

func defaultMasterCategories(moduleType string) []models.MasterCategory {
	switch strings.ToLower(strings.TrimSpace(moduleType)) {
	case "destination":
		return []models.MasterCategory{
			{ID: "cat-alam-geopark", Slug: "alam-geopark", Name: "Alam & Geopark", ModuleType: "destination", Description: "Wisata bentang alam, tebing granit purba, ngarai, danau pegunungan, dan geopark Sumatera Barat.", ColorHex: "#2E7D32", SortOrder: 1, IsActive: true},
			{ID: "cat-budaya-nagari", Slug: "budaya-nagari", Name: "Budaya & Nagari", ModuleType: "destination", Description: "Wisata warisan budaya Minangkabau, rumah gadang, desa adat terindah, dan sejarah peradaban Minang.", ColorHex: "#C62828", SortOrder: 2, IsActive: true},
			{ID: "cat-hidden-gem", Slug: "hidden-gem", Name: "Hidden Gem", ModuleType: "destination", Description: "Destinasi wisata tersembunyi yang masih asri, sepi pengunjung, dan membutuhkan edukasi kelestarian khusus.", ColorHex: "#00695C", SortOrder: 3, IsActive: true},
			{ID: "cat-religi", Slug: "religi", Name: "Religi", ModuleType: "destination", Description: "Wisata religi, masjid berarsitektur khas Minangkabau, surau tua bersejarah, dan ziarah ulama.", ColorHex: "#1565C0", SortOrder: 4, IsActive: true},
			{ID: "cat-kuliner", Slug: "kuliner", Name: "Kuliner", ModuleType: "destination", Description: "Sentra kuliner legendaris Minangkabau, pasar kuliner tradisional, kapau, rendang, dan sate khas darek/pesisir.", ColorHex: "#EF6C00", SortOrder: 5, IsActive: true},
		}
	case "trip_readiness":
		return []models.MasterCategory{
			{ID: "cat_rdy_transportasi", Slug: "transportasi", Name: "Transportasi", ModuleType: "trip_readiness", Description: "Armada, driver, bahan bakar, dan koordinasi titik kumpul", ColorHex: "#1565C0", SortOrder: 1, IsActive: true},
			{ID: "cat_rdy_perizinan", Slug: "perizinan", Name: "Perizinan", ModuleType: "trip_readiness", Description: "Tiket masuk resmi Perda, izin Pokdarwis, dan administrasi", ColorHex: "#6A1B9A", SortOrder: 2, IsActive: true},
			{ID: "cat_rdy_akomodasi", Slug: "akomodasi", Name: "Akomodasi", ModuleType: "trip_readiness", Description: "Homestay, tenda, basecamp, dan fasilitas istirahat", ColorHex: "#2E7D32", SortOrder: 3, IsActive: true},
			{ID: "cat_rdy_logistik", Slug: "logistik", Name: "Logistik", ModuleType: "trip_readiness", Description: "Konsumsi, air minum, perlengkapan rombongan, dan P3K umum", ColorHex: "#EF6C00", SortOrder: 4, IsActive: true},
			{ID: "cat_rdy_keamanan", Slug: "keamanan", Name: "Keamanan", ModuleType: "trip_readiness", Description: "Cek cuaca BMKG, briefing keselamatan, dan kontak darurat", ColorHex: "#C62828", SortOrder: 5, IsActive: true},
		}
	case "trip_packing":
		return []models.MasterCategory{
			{ID: "cat_pck_pakaian", Slug: "pakaian-alas-kaki", Name: "Pakaian & Alas Kaki", ModuleType: "trip_packing", Description: "Jaket, pakaian ganti, sepatu trekking, dan sandal gunung", ColorHex: "#1565C0", SortOrder: 1, IsActive: true},
			{ID: "cat_pck_kesehatan", Slug: "kesehatan-p3k", Name: "Kesehatan & P3K", ModuleType: "trip_packing", Description: "Obat pribadi, sunscreen, minyak kayu putih, dan P3K pribadi", ColorHex: "#C62828", SortOrder: 2, IsActive: true},
			{ID: "cat_pck_elektronik", Slug: "elektronik-gadget", Name: "Elektronik & Gadget", ModuleType: "trip_packing", Description: "Powerbank, kabel charger, senter/headlamp, dan kamera", ColorHex: "#6A1B9A", SortOrder: 3, IsActive: true},
			{ID: "cat_pck_dokumen", Slug: "dokumen-ibadah", Name: "Dokumen & Ibadah", ModuleType: "trip_packing", Description: "e-KTP, perlengkapan ibadah, tumbler, dan kantong sampah pribadi", ColorHex: "#2E7D32", SortOrder: 4, IsActive: true},
			{ID: "cat_pck_lainnya", Slug: "lainnya", Name: "Lainnya", ModuleType: "trip_packing", Description: "Perlengkapan tambahan lain yang direkomendasikan Host", ColorHex: "#546E7A", SortOrder: 5, IsActive: true},
		}
	default:
		return []models.MasterCategory{}
	}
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
	mu                   sync.RWMutex
	communityPlaces      []models.CommunityPlace
	sharedTrips          []models.SharedTrip
	participants         map[string][]models.OpenTripParticipant
	rundowns             map[string][]models.OpenTripRundown
	proposals            map[string][]models.OpenTripRundownProposal
	payments             map[string][]models.OpenTripPayment
	arrivalReports       map[string]models.OpenTripArrivalReport
	readinessByTrip      map[string][]models.OpenTripReadinessItem
	packingItemsByTrip   map[string][]models.OpenTripPackingItem
	packingChecksByTrip  map[string]map[string]map[string]models.OpenTripPackingCheck // tripID -> userID -> itemID -> check
	packingConfirmByTrip map[string]map[string]models.OpenTripPackingConfirmation      // tripID -> userID -> confirmation
	categoriesByModule   map[string][]models.MasterCategory
	organizerKYCByUser   map[string]models.OpenTripOrganizerKYC
	organizerReviews     []models.OpenTripOrganizerReview
}

// NewRepository membuat instance repository baru dengan initial seeder
func NewRepository() Repository {
	cats := map[string][]models.MasterCategory{
		"destination":    defaultMasterCategories("destination"),
		"trip_readiness": defaultMasterCategories("trip_readiness"),
		"trip_packing":   defaultMasterCategories("trip_packing"),
	}
	repo := &inMemoryRepository{
		communityPlaces:      make([]models.CommunityPlace, 0),
		sharedTrips:          make([]models.SharedTrip, 0),
		participants:         make(map[string][]models.OpenTripParticipant),
		rundowns:             make(map[string][]models.OpenTripRundown),
		proposals:            make(map[string][]models.OpenTripRundownProposal),
		payments:             make(map[string][]models.OpenTripPayment),
		arrivalReports:       make(map[string]models.OpenTripArrivalReport),
		readinessByTrip:      make(map[string][]models.OpenTripReadinessItem),
		packingItemsByTrip:   make(map[string][]models.OpenTripPackingItem),
		packingChecksByTrip:  make(map[string]map[string]map[string]models.OpenTripPackingCheck),
		packingConfirmByTrip: make(map[string]map[string]models.OpenTripPackingConfirmation),
		categoriesByModule:   cats,
		organizerKYCByUser:   make(map[string]models.OpenTripOrganizerKYC),
		organizerReviews:     make([]models.OpenTripOrganizerReview, 0),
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

func (r *inMemoryRepository) checkUserTripOverlapLocked(userID, targetTripID string, targetDep time.Time, targetDur string) error {
	for _, t := range r.sharedTrips {
		if t.ID == targetTripID {
			continue
		}
		if !tripsOverlapWIB(targetDep, targetDur, t.DepartureDate, t.Duration) {
			continue
		}
		if t.UserID == userID && isTripApproved(t.VerificationStatus) {
			return overlapTripError(t.Title, t.DepartureDate, true)
		}
		for _, pay := range r.payments[t.ID] {
			if pay.UserID == userID && pay.Status == PaymentStatusEscrowLocked {
				return overlapTripError(t.Title, t.DepartureDate, false)
			}
		}
	}
	return nil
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

	populateTripQuota(&trip)
	r.sharedTrips = append(r.sharedTrips, trip)
	return nil
}

func (r *inMemoryRepository) copySortedRundownsLocked(tripID string) []models.OpenTripRundown {
	src := r.rundowns[tripID]
	if len(src) == 0 {
		return nil
	}
	out := make([]models.OpenTripRundown, len(src))
	copy(out, src)
	sort.SliceStable(out, func(i, j int) bool {
		return out[i].SortOrder < out[j].SortOrder
	})
	return out
}

func (r *inMemoryRepository) populateHostStatsLocked(t *models.SharedTrip) {
	if t == nil {
		return
	}
	if kyc, ok := r.organizerKYCByUser[t.UserID]; ok {
		t.HostLicenseNumber = kyc.LicenseNumber
	}
	var sum int
	var cnt int
	for _, rev := range r.organizerReviews {
		if rev.OrganizerUserID == t.UserID {
			sum += rev.Rating
			cnt++
		}
	}
	t.HostReviewCount = cnt
	if cnt > 0 {
		t.HostRating = math.Round((float64(sum)/float64(cnt))*100) / 100
	} else {
		t.HostRating = 0
	}

	completed := 0
	for _, trip := range r.sharedTrips {
		if trip.UserID != t.UserID {
			continue
		}
		for _, pay := range r.payments[trip.ID] {
			if pay.Status == PaymentStatusReleased {
				completed++
				break
			}
		}
	}
	t.HostCompletedTrips = completed
}

func (r *inMemoryRepository) GetSharedTrips() []models.SharedTrip {
	r.mu.RLock()
	defer r.mu.RUnlock()

	result := make([]models.SharedTrip, len(r.sharedTrips))
	for i := range r.sharedTrips {
		result[i] = r.sharedTrips[i]
		populateTripQuota(&result[i])
		result[i].ParticipantCount = len(r.participants[result[i].ID])
		result[i].Rundown = r.copySortedRundownsLocked(result[i].ID)
		r.populateHostStatsLocked(&result[i])
	}
	return result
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
	delete(r.packingItemsByTrip, id)
	delete(r.packingChecksByTrip, id)
	delete(r.packingConfirmByTrip, id)
	return nil
}

func sortMasterCategories(list []models.MasterCategory) {
	sort.SliceStable(list, func(i, j int) bool {
		if list[i].SortOrder != list[j].SortOrder {
			return list[i].SortOrder < list[j].SortOrder
		}
		return list[i].Name < list[j].Name
	})
}

func (r *inMemoryRepository) ListCategoriesByModule(moduleType string) ([]models.MasterCategory, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()
	mt := strings.ToLower(strings.TrimSpace(moduleType))
	stored, exists := r.categoriesByModule[mt]
	if !exists {
		return defaultMasterCategories(mt), nil
	}
	out := make([]models.MasterCategory, 0, len(stored))
	for _, c := range stored {
		if c.IsActive {
			out = append(out, c)
		}
	}
	sortMasterCategories(out)
	return out, nil
}

func (r *inMemoryRepository) ListAllCategoriesByModule(moduleType string) ([]models.MasterCategory, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()
	mt := strings.ToLower(strings.TrimSpace(moduleType))
	stored := r.categoriesByModule[mt]
	out := make([]models.MasterCategory, len(stored))
	copy(out, stored)
	sortMasterCategories(out)
	return out, nil
}

func (r *inMemoryRepository) CreateMasterCategory(cat models.MasterCategory) (*models.MasterCategory, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	mt := strings.ToLower(strings.TrimSpace(cat.ModuleType))
	if !isAllowedBE2CategoryModule(mt) {
		return nil, ErrInvalidCategoryModuleType
	}
	cat.ModuleType = mt
	for _, existing := range r.categoriesByModule[mt] {
		if strings.EqualFold(existing.Name, cat.Name) || strings.EqualFold(existing.Slug, cat.Slug) || existing.ID == cat.ID {
			return nil, ErrCategoryDuplicate
		}
	}
	r.categoriesByModule[mt] = append(r.categoriesByModule[mt], cat)
	copyCat := cat
	return &copyCat, nil
}

func (r *inMemoryRepository) UpdateMasterCategory(id string, req UpdateCommunityCategoryRequest) (*models.MasterCategory, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	targetID := strings.TrimSpace(id)
	for mt, list := range r.categoriesByModule {
		for i := range list {
			if list[i].ID != targetID {
				continue
			}
			if !isAllowedBE2CategoryModule(mt) {
				return nil, ErrCategoryForbiddenModule
			}
			updated := list[i]
			if name := strings.TrimSpace(req.Name); name != "" {
				updated.Name = name
			}
			if slug := strings.TrimSpace(req.Slug); slug != "" {
				updated.Slug = slug
			}
			if req.Description != "" {
				updated.Description = strings.TrimSpace(req.Description)
			}
			if req.ColorHex != "" {
				updated.ColorHex = strings.TrimSpace(req.ColorHex)
			}
			if req.SortOrder != nil {
				updated.SortOrder = *req.SortOrder
			}
			if req.IsActive != nil {
				updated.IsActive = *req.IsActive
			}
			for j, other := range list {
				if j == i {
					continue
				}
				if strings.EqualFold(other.Name, updated.Name) || strings.EqualFold(other.Slug, updated.Slug) {
					return nil, ErrCategoryDuplicate
				}
			}
			list[i] = updated
			r.categoriesByModule[mt] = list
			copyCat := updated
			return &copyCat, nil
		}
	}
	return nil, ErrCategoryNotFound
}

func (r *inMemoryRepository) SoftDeleteMasterCategory(id string) (*models.MasterCategory, error) {
	falseVal := false
	return r.UpdateMasterCategory(id, UpdateCommunityCategoryRequest{IsActive: &falseVal})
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

	// Kumpulkan ID yang sudah dipakai trip lain untuk mencegah tabrakan Primary Key lintas trip
	otherTripIDs := make(map[string]bool)
	for otherTrip, list := range r.readinessByTrip {
		if otherTrip == tripID {
			continue
		}
		for _, it := range list {
			otherTripIDs[it.ID] = true
		}
	}

	now := time.Now()
	seenInBatch := make(map[string]bool, len(items))
	saved := make([]models.OpenTripReadinessItem, 0, len(items))
	for i, item := range items {
		item.ID = strings.TrimSpace(item.ID)
		if item.ID == "" || otherTripIDs[item.ID] || seenInBatch[item.ID] {
			item.ID = generateID("rdy")
		}
		seenInBatch[item.ID] = true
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

func (r *inMemoryRepository) isTripParticipantLocked(tripID, userID string) (bool, string) {
	for _, p := range r.participants[tripID] {
		if p.UserID == userID {
			return true, p.FullName
		}
	}
	for _, pay := range r.payments[tripID] {
		if pay.UserID == userID && (pay.Status == PaymentStatusEscrowLocked || pay.Status == PaymentStatusReleased) {
			return true, pay.FullName
		}
	}
	return false, ""
}

func (r *inMemoryRepository) collectTripParticipantsLocked(tripID string) []models.OpenTripParticipant {
	seen := make(map[string]models.OpenTripParticipant)
	order := make([]string, 0)
	for _, p := range r.participants[tripID] {
		if _, ok := seen[p.UserID]; !ok {
			seen[p.UserID] = p
			order = append(order, p.UserID)
		}
	}
	for _, pay := range r.payments[tripID] {
		if pay.Status == PaymentStatusEscrowLocked || pay.Status == PaymentStatusReleased {
			if _, ok := seen[pay.UserID]; !ok {
				seen[pay.UserID] = models.OpenTripParticipant{
					TripID:      tripID,
					UserID:      pay.UserID,
					FullName:    pay.FullName,
					PhoneNumber: pay.PhoneNumber,
				}
				order = append(order, pay.UserID)
			}
		}
	}
	res := make([]models.OpenTripParticipant, 0, len(order))
	for _, uid := range order {
		res = append(res, seen[uid])
	}
	return res
}

func (r *inMemoryRepository) GetSharedTripPackingData(tripID, viewerUserID string) (*SharedTripPackingResponse, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	idx := r.findTripIndexLocked(tripID)
	if idx == -1 {
		return nil, ErrSharedTripNotFound
	}
	hostID := r.sharedTrips[idx].UserID

	storedItems := r.packingItemsByTrip[tripID]
	items := make([]models.OpenTripPackingItem, len(storedItems))
	copy(items, storedItems)
	sort.SliceStable(items, func(i, j int) bool {
		return items[i].SortOrder < items[j].SortOrder
	})

	myChecks := make([]models.OpenTripPackingCheck, 0)
	var myConfirm *models.OpenTripPackingConfirmation
	if viewerUserID != "" {
		if userMap, ok := r.packingChecksByTrip[tripID][viewerUserID]; ok {
			for _, item := range items {
				if chk, exists := userMap[item.ID]; exists {
					myChecks = append(myChecks, chk)
				}
			}
		}
		if conf, ok := r.packingConfirmByTrip[tripID][viewerUserID]; ok {
			cCopy := conf
			myConfirm = &cCopy
		}
	}

	resp := &SharedTripPackingResponse{
		TripID:         tripID,
		HostUserID:     hostID,
		Items:          items,
		MyChecks:       myChecks,
		MyConfirmation: myConfirm,
	}

	if viewerUserID != "" && viewerUserID == hostID {
		totalReq, totalOpt := 0, 0
		for _, item := range items {
			if item.IsRequired {
				totalReq++
			} else {
				totalOpt++
			}
		}
		participants := r.collectTripParticipantsLocked(tripID)
		summaries := make([]ParticipantPackingSummary, 0, len(participants))
		for _, p := range participants {
			checkedReq, checkedOpt := 0, 0
			userChecks := r.packingChecksByTrip[tripID][p.UserID]
			for _, item := range items {
				if chk, ok := userChecks[item.ID]; ok && chk.IsPacked {
					if item.IsRequired {
						checkedReq++
					} else {
						checkedOpt++
					}
				}
			}
			status := PackingConfirmStatusIncomplete
			var confirmedAt *time.Time
			fullName := p.FullName
			if conf, ok := r.packingConfirmByTrip[tripID][p.UserID]; ok {
				status = conf.Status
				confirmedAt = conf.ConfirmedAt
				if strings.TrimSpace(fullName) == "" {
					fullName = conf.FullName
				}
			}
			if strings.TrimSpace(fullName) == "" {
				fullName = p.UserID
			}
			summaries = append(summaries, ParticipantPackingSummary{
				UserID:          p.UserID,
				FullName:        fullName,
				CheckedRequired: checkedReq,
				TotalRequired:   totalReq,
				CheckedOptional: checkedOpt,
				TotalOptional:   totalOpt,
				Status:          status,
				ConfirmedAt:     confirmedAt,
			})
		}
		resp.ParticipantSummaries = summaries
	}

	return resp, nil
}

func (r *inMemoryRepository) UpsertSharedTripPackingItems(tripID, hostUserID string, items []models.OpenTripPackingItem) ([]models.OpenTripPackingItem, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	idx := r.findTripIndexLocked(tripID)
	if idx == -1 {
		return nil, ErrSharedTripNotFound
	}
	if r.sharedTrips[idx].UserID != hostUserID {
		return nil, ErrUnauthorizedPackingManage
	}

	existingByID := make(map[string]models.OpenTripPackingItem)
	for _, old := range r.packingItemsByTrip[tripID] {
		existingByID[old.ID] = old
	}

	now := time.Now()
	keptIDs := make(map[string]bool, len(items))
	saved := make([]models.OpenTripPackingItem, 0, len(items))
	for i, item := range items {
		itemID := strings.TrimSpace(item.ID)
		if itemID == "" {
			itemID = generateID("pck")
		}
		item.ID = itemID
		item.TripID = tripID
		item.SortOrder = i
		if strings.TrimSpace(item.Category) == "" {
			item.Category = "Lainnya"
		}
		if old, exists := existingByID[itemID]; exists && !old.CreatedAt.IsZero() {
			item.CreatedAt = old.CreatedAt
		} else if item.CreatedAt.IsZero() {
			item.CreatedAt = now
		}
		item.UpdatedAt = now
		keptIDs[itemID] = true
		saved = append(saved, item)
	}

	r.packingItemsByTrip[tripID] = saved

	// Hapus centang hanya untuk item yang benar-benar dihapus Host (pertahankan centang item lama!)
	if userChecksMap, ok := r.packingChecksByTrip[tripID]; ok {
		for uid, itemChecks := range userChecksMap {
			for itemID := range itemChecks {
				if !keptIDs[itemID] {
					delete(itemChecks, itemID)
				}
			}
			userChecksMap[uid] = itemChecks
		}
	}

	// Jika ada item Wajib baru yang belum dicentang peserta berstatus CONFIRMED -> NEEDS_RECONFIRM
	if confirmMap, ok := r.packingConfirmByTrip[tripID]; ok {
		for uid, conf := range confirmMap {
			if conf.Status != PackingConfirmStatusConfirmed {
				continue
			}
			userChecks := r.packingChecksByTrip[tripID][uid]
			allReqChecked := true
			for _, item := range saved {
				if item.IsRequired {
					if chk, exists := userChecks[item.ID]; !exists || !chk.IsPacked {
						allReqChecked = false
						break
					}
				}
			}
			if !allReqChecked {
				conf.Status = PackingConfirmStatusNeedsReconf
				conf.UpdatedAt = now
				confirmMap[uid] = conf
			}
		}
	}

	out := make([]models.OpenTripPackingItem, len(saved))
	copy(out, saved)
	return out, nil
}

func (r *inMemoryRepository) ToggleParticipantPackingCheck(tripID, userID, itemID string, isPacked bool) (*models.OpenTripPackingCheck, *models.OpenTripPackingConfirmation, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	idx := r.findTripIndexLocked(tripID)
	if idx == -1 {
		return nil, nil, ErrSharedTripNotFound
	}
	if r.sharedTrips[idx].UserID == userID {
		return nil, nil, ErrHostCannotCheckPacking
	}
	if ok, _ := r.isTripParticipantLocked(tripID, userID); !ok {
		return nil, nil, ErrPackingNotParticipant
	}

	var targetItem *models.OpenTripPackingItem
	for i := range r.packingItemsByTrip[tripID] {
		if r.packingItemsByTrip[tripID][i].ID == itemID {
			targetItem = &r.packingItemsByTrip[tripID][i]
			break
		}
	}
	if targetItem == nil {
		return nil, nil, ErrPackingItemNotFound
	}

	now := time.Now()
	if r.packingChecksByTrip[tripID] == nil {
		r.packingChecksByTrip[tripID] = make(map[string]map[string]models.OpenTripPackingCheck)
	}
	if r.packingChecksByTrip[tripID][userID] == nil {
		r.packingChecksByTrip[tripID][userID] = make(map[string]models.OpenTripPackingCheck)
	}

	chk := models.OpenTripPackingCheck{
		ItemID:    itemID,
		TripID:    tripID,
		UserID:    userID,
		IsPacked:  isPacked,
		CheckedAt: now,
	}
	r.packingChecksByTrip[tripID][userID][itemID] = chk

	var updatedConfirm *models.OpenTripPackingConfirmation
	if confMap, ok := r.packingConfirmByTrip[tripID]; ok {
		if conf, exists := confMap[userID]; exists {
			if !isPacked && targetItem.IsRequired && conf.Status == PackingConfirmStatusConfirmed {
				conf.Status = PackingConfirmStatusNeedsReconf
				conf.UpdatedAt = now
				confMap[userID] = conf
			}
			cCopy := conf
			updatedConfirm = &cCopy
		}
	}

	return &chk, updatedConfirm, nil
}

func (r *inMemoryRepository) ConfirmParticipantPacking(tripID, userID, fullName, disclaimer string) (*models.OpenTripPackingConfirmation, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	idx := r.findTripIndexLocked(tripID)
	if idx == -1 {
		return nil, ErrSharedTripNotFound
	}
	if r.sharedTrips[idx].UserID == userID {
		return nil, ErrHostCannotCheckPacking
	}
	isParticipant, knownName := r.isTripParticipantLocked(tripID, userID)
	if !isParticipant {
		return nil, ErrPackingNotParticipant
	}

	items := r.packingItemsByTrip[tripID]
	if len(items) == 0 {
		return nil, ErrPackingListEmpty
	}

	userChecks := r.packingChecksByTrip[tripID][userID]
	for _, item := range items {
		if item.IsRequired {
			if chk, ok := userChecks[item.ID]; !ok || !chk.IsPacked {
				return nil, ErrPackingIncompleteRequired
			}
		}
	}

	resolvedName := strings.TrimSpace(fullName)
	if resolvedName == "" {
		resolvedName = knownName
	}
	now := time.Now()
	if r.packingConfirmByTrip[tripID] == nil {
		r.packingConfirmByTrip[tripID] = make(map[string]models.OpenTripPackingConfirmation)
	}
	conf := models.OpenTripPackingConfirmation{
		TripID:         tripID,
		UserID:         userID,
		FullName:       resolvedName,
		Status:         PackingConfirmStatusConfirmed,
		DisclaimerText: disclaimer,
		ConfirmedAt:    &now,
		UpdatedAt:      now,
	}
	r.packingConfirmByTrip[tripID][userID] = conf

	cCopy := conf
	return &cCopy, nil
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
			populateTripQuota(&tripCopy)
			tripCopy.Rundown = r.copySortedRundownsLocked(id)
			r.populateHostStatsLocked(&tripCopy)
			parts := make([]models.OpenTripParticipant, len(r.participants[id]))
			copy(parts, r.participants[id])
			tripCopy.ParticipantCount = len(parts)

			isScheduleReady := len(tripCopy.Rundown) > 0
			readinessItems := r.readinessByTrip[id]
			readinessTotal := len(readinessItems)
			readinessDone := 0
			for _, ri := range readinessItems {
				if ri.IsDone {
					readinessDone++
				}
			}
			packingItems := r.packingItemsByTrip[id]
			packingTotal := len(packingItems)
			validPackingIDs := make(map[string]struct{}, packingTotal)
			for _, pi := range packingItems {
				validPackingIDs[pi.ID] = struct{}{}
			}

			for j := range parts {
				parts[j].IsScheduleReady = isScheduleReady
				parts[j].ReadinessDone = readinessDone
				parts[j].ReadinessTotal = readinessTotal
				parts[j].PackingTotal = packingTotal

				packedCount := 0
				if uChecks := r.packingChecksByTrip[id][parts[j].UserID]; len(uChecks) > 0 {
					for itemID, chk := range uChecks {
						if chk.IsPacked {
							if _, exists := validPackingIDs[itemID]; exists {
								packedCount++
							}
						}
					}
				}
				parts[j].PackingDone = packedCount
				if conf, ok := r.packingConfirmByTrip[id][parts[j].UserID]; ok && conf.Status == PackingConfirmStatusConfirmed {
					parts[j].IsFinalized = true
				}

				for k := len(r.payments[id]) - 1; k >= 0; k-- {
					pay := r.payments[id][k]
					if pay.UserID == parts[j].UserID &&
						(pay.Status == PaymentStatusEscrowLocked || pay.Status == PaymentStatusReleased) {
						parts[j].PaymentID = pay.ID
						parts[j].PaymentStatus = pay.Status
						parts[j].BookingCode = pay.BookingCode
						parts[j].QRTicketCode = pay.QRTicketCode
						parts[j].SeatCount = pay.Seats
						parts[j].PaymentMethod = pay.PaymentMethod
						parts[j].TotalPaid = pay.Amount
						if parts[j].EmergencyContact == "" {
							parts[j].EmergencyContact = pay.EmergencyContact
						}
						if parts[j].SpecialNotes == "" {
							parts[j].SpecialNotes = pay.SpecialNotes
						}
						break
					}
				}
			}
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
	if trip.QuotaMax > 0 {
		r.sharedTrips[idx].QuotaMax = trip.QuotaMax
	}
	r.sharedTrips[idx].CostPerPerson = trip.CostPerPerson
	r.sharedTrips[idx].ContactWA = trip.ContactWA
	r.sharedTrips[idx].MeetingPointName = trip.MeetingPointName
	r.sharedTrips[idx].MeetingPointAddress = trip.MeetingPointAddress
	r.sharedTrips[idx].MeetingPointLat = trip.MeetingPointLat
	r.sharedTrips[idx].MeetingPointLng = trip.MeetingPointLng
	r.sharedTrips[idx].GoogleMapsURL = trip.GoogleMapsURL
	r.sharedTrips[idx].Duration = trip.Duration
	r.sharedTrips[idx].DifficultyLevel = trip.DifficultyLevel
	r.sharedTrips[idx].CoverURL = trip.CoverURL
	r.sharedTrips[idx].Includes = trip.Includes
	r.sharedTrips[idx].Excludes = trip.Excludes
	r.sharedTrips[idx].VerificationStatus = trip.VerificationStatus
	r.sharedTrips[idx].AdminRejectionReason = trip.AdminRejectionReason

	updated := r.sharedTrips[idx]
	populateTripQuota(&updated)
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
	if !isTripApproved(trip.VerificationStatus) {
		return nil, ErrTripNotApproved
	}
	if trip.UserID == payment.UserID {
		return nil, ErrHostCannotPayOwnTrip
	}
	pendingIdx := -1
	for i, existing := range r.payments[tripID] {
		if existing.UserID != payment.UserID {
			continue
		}
		if existing.Status == PaymentStatusEscrowLocked || existing.Status == PaymentStatusReleased {
			return nil, ErrAlreadyJoined
		}
		if existing.Status == PaymentStatusPending && pendingIdx == -1 {
			pendingIdx = i
		}
	}
	if payment.Seats > trip.AvailableSeats {
		return nil, ErrSharedTripFull
	}
	if countDigits(payment.EmergencyContact) < 8 {
		return nil, ErrPaymentEmergencyContactRequired
	}
	if err := r.checkUserTripOverlapLocked(payment.UserID, tripID, trip.DepartureDate, trip.Duration); err != nil {
		return nil, err
	}

	// Reuse record PENDING yang sudah ada untuk user ini agar tidak menumpuk transaksi yatim
	if pendingIdx >= 0 {
		p := &r.payments[tripID][pendingIdx]
		if payment.FullName != "" {
			p.FullName = payment.FullName
		}
		if payment.PhoneNumber != "" {
			p.PhoneNumber = payment.PhoneNumber
		}
		if payment.EmergencyContact != "" {
			p.EmergencyContact = payment.EmergencyContact
		}
		if payment.SpecialNotes != "" {
			p.SpecialNotes = payment.SpecialNotes
		}
		p.Seats = payment.Seats
		p.Amount = trip.CostPerPerson * float64(payment.Seats)
		p.PaymentMethod = payment.PaymentMethod
		p.CreatedAt = time.Now()
		out := *p
		return &out, nil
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
	if !isTripApproved(r.sharedTrips[tripIdx].VerificationStatus) {
		return nil, nil, ErrTripNotApproved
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
	if err := r.checkUserTripOverlapLocked(userID, tripID, r.sharedTrips[tripIdx].DepartureDate, r.sharedTrips[tripIdx].Duration); err != nil {
		return nil, nil, err
	}

	now := time.Now()
	if r.sharedTrips[tripIdx].QuotaMax <= 0 {
		r.sharedTrips[tripIdx].QuotaMax = r.sharedTrips[tripIdx].AvailableSeats
	}
	r.sharedTrips[tripIdx].AvailableSeats -= p.Seats
	populateTripQuota(&r.sharedTrips[tripIdx])

	alreadyParticipant := false
	for _, part := range r.participants[tripID] {
		if part.UserID == p.UserID {
			alreadyParticipant = true
			break
		}
	}
	if !alreadyParticipant {
		r.participants[tripID] = append(r.participants[tripID], models.OpenTripParticipant{
			ID:               generateID("otp"),
			TripID:           tripID,
			UserID:           p.UserID,
			FullName:         p.FullName,
			PhoneNumber:      p.PhoneNumber,
			EmergencyContact: p.EmergencyContact,
			SpecialNotes:     p.SpecialNotes,
			JoinedAt:         now,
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
	if !matchesTicketVerificationCode(qrTicketCode, *p) {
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
	populateTripQuota(&tripCopy)
	return &payCopy, &tripCopy, nil
}

func (r *inMemoryRepository) ListOpenTripPayments(tripID, userID string) ([]models.OpenTripPayment, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	tripIdx := r.findTripIndexLocked(tripID)
	if tripIdx == -1 {
		return nil, ErrSharedTripNotFound
	}
	if strings.TrimSpace(userID) == "" {
		return nil, ErrPaymentUnauthorized
	}

	isHost := r.sharedTrips[tripIdx].UserID == userID
	result := make([]models.OpenTripPayment, 0)
	for _, p := range r.payments[tripID] {
		if isHost || p.UserID == userID {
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
			if p.UserID != userID {
				continue
			}
			if p.Status == PaymentStatusEscrowLocked || p.Status == PaymentStatusReleased {
				if p.TripID != "" {
					tripSet[p.TripID] = struct{}{}
				} else {
					tripSet[tripID] = struct{}{}
				}
				activePayments = append(activePayments, p)
			} else if p.Status == PaymentStatusRefunded {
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


func (r *inMemoryRepository) UpsertOrganizerKYC(kyc models.OpenTripOrganizerKYC) (*models.OpenTripOrganizerKYC, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	now := time.Now()
	existing, exists := r.organizerKYCByUser[kyc.UserID]
	if exists {
		if kyc.FullName == "" {
			kyc.FullName = existing.FullName
		}
		if kyc.PhoneWA == "" {
			kyc.PhoneWA = existing.PhoneWA
		}
		if kyc.SocialMedia == "" {
			kyc.SocialMedia = existing.SocialMedia
		}
		if kyc.ExperienceYears == "" {
			kyc.ExperienceYears = existing.ExperienceYears
		}
		if kyc.LicenseNumber == "" {
			kyc.LicenseNumber = existing.LicenseNumber
		}
		if kyc.KTPPhotoURL == "" {
			kyc.KTPPhotoURL = existing.KTPPhotoURL
		}
		if kyc.LicensePhotoURL == "" {
			kyc.LicensePhotoURL = existing.LicensePhotoURL
		}
		if existing.KYCStatus == VerificationStatusApproved {
			kyc.KYCStatus = VerificationStatusApproved
			if kyc.VerifiedBy == "" {
				kyc.VerifiedBy = existing.VerifiedBy
			}
			if kyc.VerifiedAt == nil {
				kyc.VerifiedAt = existing.VerifiedAt
			}
		}
		kyc.CreatedAt = existing.CreatedAt
	} else if kyc.CreatedAt.IsZero() {
		kyc.CreatedAt = now
	}
	if strings.TrimSpace(kyc.KYCStatus) == "" {
		kyc.KYCStatus = VerificationStatusPendingAdmin
	}
	kyc.RejectionReason = ""
	kyc.UpdatedAt = now
	r.organizerKYCByUser[kyc.UserID] = kyc
	out := kyc
	return &out, nil
}

func (r *inMemoryRepository) GetOrganizerKYC(userID string) (*models.OpenTripOrganizerKYC, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	k, ok := r.organizerKYCByUser[userID]
	if !ok {
		return nil, nil
	}
	out := k
	return &out, nil
}

func resolveTripEscrowSummary(payments []models.OpenTripPayment) (float64, string) {
	var total float64
	hasLocked := false
	hasReleased := false
	for _, p := range payments {
		switch p.Status {
		case PaymentStatusEscrowLocked:
			total += p.Amount
			hasLocked = true
		case PaymentStatusReleased:
			total += p.Amount
			hasReleased = true
		}
	}
	if !hasLocked && hasReleased {
		return total, "DICAIRKAN_KE_PENYELENGGARA"
	}
	return total, "DITAHAN_DI_ESCROW"
}

func (r *inMemoryRepository) ListAdminOpenTripsWithKYC(statusFilter string) ([]AdminOpenTripModerationItem, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	filter := strings.ToUpper(strings.TrimSpace(statusFilter))
	items := make([]AdminOpenTripModerationItem, 0, len(r.sharedTrips))
	for _, trip := range r.sharedTrips {
		status := strings.ToUpper(strings.TrimSpace(trip.VerificationStatus))
		if status == "" {
			status = VerificationStatusApproved
		}
		if filter != "" && status != filter {
			continue
		}
		populateTripQuota(&trip)
		var kycPtr *models.OpenTripOrganizerKYC
		if k, ok := r.organizerKYCByUser[trip.UserID]; ok {
			kCopy := k
			kycPtr = &kCopy
		}
		escrowAmount, escrowStatus := resolveTripEscrowSummary(r.payments[trip.ID])
		roster := make([]models.OpenTripParticipant, len(r.participants[trip.ID]))
		copy(roster, r.participants[trip.ID])
		for i := range roster {
			for j := len(r.payments[trip.ID]) - 1; j >= 0; j-- {
				pay := r.payments[trip.ID][j]
				if pay.UserID == roster[i].UserID &&
					(pay.Status == PaymentStatusEscrowLocked || pay.Status == PaymentStatusReleased) {
					if roster[i].BookingCode == "" {
						roster[i].BookingCode = pay.BookingCode
					}
					if roster[i].QRTicketCode == "" {
						roster[i].QRTicketCode = pay.QRTicketCode
					}
					if roster[i].SeatCount <= 0 {
						roster[i].SeatCount = pay.Seats
					}
					if roster[i].PaymentMethod == "" {
						roster[i].PaymentMethod = pay.PaymentMethod
					}
					if roster[i].TotalPaid <= 0 {
						roster[i].TotalPaid = pay.Amount
					}
					if roster[i].EmergencyContact == "" {
						roster[i].EmergencyContact = pay.EmergencyContact
					}
					if roster[i].SpecialNotes == "" {
						roster[i].SpecialNotes = pay.SpecialNotes
					}
					break
				}
			}
		}
		items = append(items, AdminOpenTripModerationItem{
			Trip:            trip,
			KYC:             kycPtr,
			EscrowAmountIDR: escrowAmount,
			EscrowStatus:    escrowStatus,
			Participants:    roster,
		})
	}
	return items, nil
}

func (r *inMemoryRepository) ListAllAdminOpenTripPayments(tripIDFilter, statusFilter string) ([]AdminOpenTripPaymentItem, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	tripByID := make(map[string]models.SharedTrip, len(r.sharedTrips))
	for _, t := range r.sharedTrips {
		tripByID[t.ID] = t
	}

	tidFilter := strings.TrimSpace(tripIDFilter)
	stFilter := strings.ToUpper(strings.TrimSpace(statusFilter))
	result := make([]AdminOpenTripPaymentItem, 0)
	for tripID, list := range r.payments {
		if tidFilter != "" && tripID != tidFilter {
			continue
		}
		trip := tripByID[tripID]
		for _, pay := range list {
			if stFilter != "" && strings.ToUpper(strings.TrimSpace(pay.Status)) != stFilter {
				continue
			}
			result = append(result, AdminOpenTripPaymentItem{
				OpenTripPayment:  pay,
				TripTitle:        trip.Title,
				DestinationRoute: trip.DestinationRoute,
			})
		}
	}
	sort.SliceStable(result, func(i, j int) bool {
		ti := result[i].CreatedAt
		if result[i].PaidAt != nil {
			ti = *result[i].PaidAt
		}
		tj := result[j].CreatedAt
		if result[j].PaidAt != nil {
			tj = *result[j].PaidAt
		}
		return ti.After(tj)
	})
	return result, nil
}

func (r *inMemoryRepository) VerifyOpenTrip(tripID, action, rejectionReason, adminID string) (*models.SharedTrip, *models.OpenTripOrganizerKYC, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	normAction := strings.ToLower(strings.TrimSpace(action))
	var nextStatus string
	reason := strings.TrimSpace(rejectionReason)
	switch normAction {
	case "approve":
		nextStatus = VerificationStatusApproved
		reason = ""
	case "reject":
		if reason == "" {
			return nil, nil, ErrRejectionReasonRequired
		}
		nextStatus = VerificationStatusRejected
	default:
		return nil, nil, ErrInvalidVerifyAction
	}

	idx := r.findTripIndexLocked(tripID)
	if idx == -1 {
		return nil, nil, ErrSharedTripNotFound
	}
	r.sharedTrips[idx].VerificationStatus = nextStatus
	r.sharedTrips[idx].AdminRejectionReason = reason
	tripCopy := r.sharedTrips[idx]

	var kycPtr *models.OpenTripOrganizerKYC
	if k, ok := r.organizerKYCByUser[tripCopy.UserID]; ok {
		if normAction == "approve" || k.KYCStatus != VerificationStatusApproved {
			now := time.Now()
			k.KYCStatus = nextStatus
			k.RejectionReason = reason
			k.VerifiedBy = strings.TrimSpace(adminID)
			k.VerifiedAt = &now
			k.UpdatedAt = now
			r.organizerKYCByUser[tripCopy.UserID] = k
		}
		kCopy := k
		kycPtr = &kCopy
	}
	return &tripCopy, kycPtr, nil
}

func (r *inMemoryRepository) GetUserFinalizedTripIDs(userID string) ([]string, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	ids := make([]string, 0)
	for tripID, userMap := range r.packingConfirmByTrip {
		if conf, ok := userMap[userID]; ok && conf.Status == PackingConfirmStatusConfirmed {
			ids = append(ids, tripID)
		}
	}
	sort.Strings(ids)
	return ids, nil
}

func (r *inMemoryRepository) GetUserReviewedTripIDs(userID string) ([]string, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	seen := make(map[string]struct{})
	ids := make([]string, 0)
	for _, rev := range r.organizerReviews {
		if rev.ReviewerUserID == userID {
			if _, ok := seen[rev.TripID]; !ok {
				seen[rev.TripID] = struct{}{}
				ids = append(ids, rev.TripID)
			}
		}
	}
	sort.Strings(ids)
	return ids, nil
}

func (r *inMemoryRepository) CreateOrganizerReview(review models.OpenTripOrganizerReview) (*models.OpenTripOrganizerReview, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	idx := r.findTripIndexLocked(review.TripID)
	if idx == -1 {
		return nil, ErrSharedTripNotFound
	}
	trip := r.sharedTrips[idx]
	if trip.UserID == review.ReviewerUserID {
		return nil, ErrHostCannotReviewSelf
	}

	hasReleased := false
	fallbackName := ""
	for _, pay := range r.payments[review.TripID] {
		if pay.UserID == review.ReviewerUserID && pay.Status == PaymentStatusReleased {
			hasReleased = true
			if fallbackName == "" && pay.FullName != "" {
				fallbackName = pay.FullName
			}
			break
		}
	}
	if !hasReleased {
		return nil, ErrOrganizerReviewNotEligible
	}

	for _, existing := range r.organizerReviews {
		if existing.TripID == review.TripID && existing.ReviewerUserID == review.ReviewerUserID {
			return nil, ErrOrganizerReviewDuplicate
		}
	}

	if review.ReviewerName == "" {
		review.ReviewerName = fallbackName
	}
	if review.ReviewerName == "" {
		for _, part := range r.participants[review.TripID] {
			if part.UserID == review.ReviewerUserID && part.FullName != "" {
				review.ReviewerName = part.FullName
				break
			}
		}
	}

	review.ID = generateID("orgrev")
	review.OrganizerUserID = trip.UserID
	if review.Tags == nil {
		review.Tags = []string{}
	}
	review.CreatedAt = time.Now()
	r.organizerReviews = append(r.organizerReviews, review)

	out := review
	return &out, nil
}

func (r *inMemoryRepository) GetOrganizerReviews(organizerUserID string) ([]models.OpenTripOrganizerReview, float64, int, int, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	out := make([]models.OpenTripOrganizerReview, 0)
	var sum int
	for _, rev := range r.organizerReviews {
		if rev.OrganizerUserID == organizerUserID {
			out = append(out, rev)
			sum += rev.Rating
		}
	}
	sort.SliceStable(out, func(i, j int) bool {
		return out[i].CreatedAt.After(out[j].CreatedAt)
	})

	avg := 0.0
	if len(out) > 0 {
		avg = math.Round((float64(sum)/float64(len(out)))*100) / 100
	}

	completed := 0
	for _, trip := range r.sharedTrips {
		if trip.UserID != organizerUserID {
			continue
		}
		for _, pay := range r.payments[trip.ID] {
			if pay.Status == PaymentStatusReleased {
				completed++
				break
			}
		}
	}
	return out, avg, len(out), completed, nil
}
