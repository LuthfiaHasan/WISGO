package spatial

import (
	"encoding/xml"
	"fmt"
	"io"
	"net/http"
	"strings"
	"sync"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

const (
	BMKGNowcastRSSURL = "https://www.bmkg.go.id/alerts/nowcast/id/rss.xml"
	BMKGCacheTTL      = 5 * time.Minute
)

// BMKGNowcastAlert merepresentasikan satu item Peringatan Dini Cuaca Resmi dari BMKG Nowcast RSS
type BMKGNowcastAlert struct {
	ID            string `json:"id"`
	Title         string `json:"title"`
	Province      string `json:"province"`
	IsSumbar      bool   `json:"is_sumbar"`
	Severity      string `json:"severity"`     // Darurat | Siaga | Waspada | Normal
	IsEmergency   bool   `json:"is_emergency"` // true jika masuk kategori Darurat (dipindah ke Beranda)
	Description   string `json:"description"`
	AffectedAreas string `json:"affected_areas,omitempty"`
	ValidUntil    string `json:"valid_until,omitempty"`
	CapXMLURL     string `json:"cap_xml_url"`
	Author        string `json:"author"`
	PublishedAt   string `json:"published_at"`
}

// BMKGHomeEmergencyBanner objek banner siap-pakai untuk Beranda saat status DARURAT BMKG aktif
type BMKGHomeEmergencyBanner struct {
	Visible         bool   `json:"visible"`
	Level           string `json:"level"` // DARURAT | SIAGA | WASPADA | KONDUSIF
	Title           string `json:"title"`
	Summary         string `json:"summary"`
	AffectedAreas   string `json:"affected_areas,omitempty"`
	ValidUntil      string `json:"valid_until,omitempty"`
	CTALabel        string `json:"cta_label"`   // "Buka Darurat SOS"
	CTARoute        string `json:"cta_route"`   // "/hazard-sos"
	ThemeColor      string `json:"theme_color"` // "#DC2626" saat Darurat
	Source          string `json:"source"`
	IsAdminOverride bool   `json:"is_admin_override"`
	IsSimulated     bool   `json:"is_simulated,omitempty"`
	CapXMLURL       string `json:"cap_xml_url,omitempty"`
	UpdatedAt       string `json:"updated_at"`
}

// BMKGEmergencyOverrideRequest payload Admin untuk mengaktifkan/menonaktifkan mode Darurat BMKG di Beranda
type BMKGEmergencyOverrideRequest struct {
	Active        bool   `json:"active"`
	Title         string `json:"title,omitempty"`
	Description   string `json:"description,omitempty"`
	AffectedAreas string `json:"affected_areas,omitempty"`
	ValidUntil    string `json:"valid_until,omitempty"`
	TriggeredBy   string `json:"triggered_by,omitempty"`
}

// BMKGNowcastResponse respon resmi GET /api/v1/spatial/bmkg-alerts
type BMKGNowcastResponse struct {
	Status               string                   `json:"status"`
	RSSFeed              string                   `json:"rss_feed"`
	CacheTTLMinutes      int                      `json:"cache_ttl_minutes"`
	Scope                string                   `json:"scope"` // sumbar | all
	HasActiveSumbarAlert bool                     `json:"has_active_sumbar_alert"`
	SumbarStatus         string                   `json:"sumbar_status"`     // DARURAT_BMKG | SIAGA_BMKG | WASPADA_BMKG | KONDUSIF
	IsEmergency          bool                     `json:"is_emergency"`      // true -> dipindahkan ke Beranda
	DisplayPlacement     string                   `json:"display_placement"` // home_beranda (saat Darurat) | hazard_sos (saat non-Darurat)
	ShowOnHome           bool                     `json:"show_on_home"`
	ShowOnHazardPage     bool                     `json:"show_on_hazard_page"`
	AdminOverrideActive  bool                     `json:"admin_override_active"`
	HomeEmergencyBanner  *BMKGHomeEmergencyBanner `json:"home_emergency_banner"`
	SumbarSummary        string                   `json:"sumbar_summary"`
	TotalNationalAlerts  int                      `json:"total_national_alerts"`
	TotalReturned        int                      `json:"total_returned"`
	SyncedAt             string                   `json:"synced_at"`
	Alerts               []BMKGNowcastAlert       `json:"alerts"`
}

type bmkgRSSItemXML struct {
	Title       string `xml:"title"`
	Link        string `xml:"link"`
	Description string `xml:"description"`
	Author      string `xml:"author"`
	Category    string `xml:"category"`
	GUID        string `xml:"guid"`
	PubDate     string `xml:"pubDate"`
}

type bmkgRSSFeedXML struct {
	Channel struct {
		Title string           `xml:"title"`
		Items []bmkgRSSItemXML `xml:"item"`
	} `xml:"channel"`
}

type bmkgEmergencyOverrideState struct {
	Active      bool
	Alert       BMKGNowcastAlert
	TriggeredBy string
	UpdatedAt   time.Time
}

var (
	bmkgCacheMu      sync.RWMutex
	bmkgCachedAlerts []BMKGNowcastAlert
	bmkgLastSyncedAt time.Time

	bmkgOverrideMu    sync.RWMutex
	bmkgAdminOverride bmkgEmergencyOverrideState
)

// SetBMKGEmergencyOverride mengaktifkan/menonaktifkan mode DARURAT BMKG secara manual oleh Admin Dispar
func SetBMKGEmergencyOverride(req BMKGEmergencyOverrideRequest) *BMKGNowcastResponse {
	now := time.Now()
	bmkgOverrideMu.Lock()
	if !req.Active {
		bmkgAdminOverride = bmkgEmergencyOverrideState{}
		bmkgOverrideMu.Unlock()
		return GetCachedBMKGNowcastWithOptions("sumbar", false, false)
	}

	title := strings.TrimSpace(req.Title)
	if title == "" {
		title = "Peringatan Dini Cuaca Ekstrem & Galodo di Sumatera Barat"
	}
	desc := strings.TrimSpace(req.Description)
	if desc == "" {
		desc = "Hujan sangat lebat disertai angin kencang dan potensi banjir bandang/longsor di beberapa koridor wisata Sumatera Barat. Harap tunda perjalanan ke jalur rawan."
	}
	areas := strings.TrimSpace(req.AffectedAreas)
	if areas == "" {
		areas = "Lembah Anai, Sitinjau Lauik, Agam, Tanah Datar, Lima Puluh Kota"
	}
	validUntil := strings.TrimSpace(req.ValidUntil)
	if validUntil == "" {
		validUntil = now.Add(3 * time.Hour).Format("02 January 2006, 15:04 WIB")
	}
	triggeredBy := strings.TrimSpace(req.TriggeredBy)
	if triggeredBy == "" {
		triggeredBy = "Admin Dispar Sumbar (Override Darurat BMKG)"
	}

	bmkgAdminOverride = bmkgEmergencyOverrideState{
		Active:      true,
		TriggeredBy: triggeredBy,
		UpdatedAt:   now,
		Alert: BMKGNowcastAlert{
			ID:            fmt.Sprintf("bmkg-admin-emergency-%d", now.Unix()%100000),
			Title:         title,
			Province:      "Sumatera Barat",
			IsSumbar:      true,
			Severity:      "Darurat",
			IsEmergency:   true,
			Description:   desc,
			AffectedAreas: areas,
			ValidUntil:    validUntil,
			CapXMLURL:     BMKGNowcastRSSURL,
			Author:        triggeredBy,
			PublishedAt:   now.Format(time.RFC3339),
		},
	}
	bmkgOverrideMu.Unlock()

	return GetCachedBMKGNowcastWithOptions("sumbar", false, false)
}

func getActiveBMKGOverride() bmkgEmergencyOverrideState {
	bmkgOverrideMu.RLock()
	defer bmkgOverrideMu.RUnlock()
	return bmkgAdminOverride
}

func extractProvinceFromBMKGTitle(title string) string {
	lower := strings.ToLower(title)
	if idx := strings.LastIndex(lower, " di "); idx != -1 && idx+4 < len(title) {
		return strings.TrimSpace(title[idx+4:])
	}
	return "Indonesia"
}

func isSumbarBMKGAlert(title, link, desc string) bool {
	lowTitle := strings.ToLower(title)
	lowLink := strings.ToLower(link)
	lowDesc := strings.ToLower(desc)

	if strings.Contains(lowLink, "/csb") {
		return true
	}
	if strings.Contains(lowTitle, "sumatera barat") || strings.Contains(lowTitle, "sumbar") {
		return true
	}
	if strings.Contains(lowDesc, "sumatera barat") {
		return true
	}
	return false
}

func extractAffectedAreasBMKG(desc string) string {
	low := strings.ToLower(desc)
	if idx := strings.Index(low, "khususnya di "); idx != -1 {
		sub := desc[idx+len("khususnya di "):]
		if end := strings.Index(sub, "."); end != -1 {
			sub = sub[:end]
		}
		return strings.TrimSpace(sub)
	}
	return ""
}

func extractValidUntilBMKG(desc string) string {
	low := strings.ToLower(desc)
	if idx := strings.Index(low, "berlangsung hingga "); idx != -1 {
		sub := desc[idx+len("berlangsung hingga "):]
		if end := strings.Index(sub, "."); end != -1 {
			sub = sub[:end]
		}
		return strings.TrimSpace(sub)
	}
	return ""
}

// ClassifyBMKGSeverity menentukan apakah peringatan BMKG masuk level Darurat (pindah ke Beranda), Siaga, atau Waspada.
func ClassifyBMKGSeverity(title, desc string) (severity string, isEmergency bool) {
	lowCombined := strings.ToLower(title + " " + desc)

	emergencyKeywords := []string{
		"ekstrem",
		"hujan sangat lebat",
		"angin kencang",
		"puting beliung",
		"badai",
		"banjir bandang",
		"galodo",
		"tanah longsor",
		"longsor",
		"awas",
		"darurat",
		"tsunami",
	}
	for _, kw := range emergencyKeywords {
		if strings.Contains(lowCombined, kw) {
			return "Darurat", true
		}
	}

	if strings.Contains(lowCombined, "lebat") || strings.Contains(lowCombined, "petir") {
		return "Siaga", false
	}
	return "Waspada", false
}

// ParseBMKGNowcastRSS mengubah XML resmi dari https://www.bmkg.go.id/alerts/nowcast/id/rss.xml
func ParseBMKGNowcastRSS(xmlBytes []byte) ([]BMKGNowcastAlert, error) {
	var parsed bmkgRSSFeedXML
	if err := xml.Unmarshal(xmlBytes, &parsed); err != nil {
		return nil, err
	}

	alerts := make([]BMKGNowcastAlert, 0, len(parsed.Channel.Items))
	for idx, item := range parsed.Channel.Items {
		title := cleanRSSHTML(item.Title)
		if title == "" {
			continue
		}
		desc := cleanRSSHTML(item.Description)
		link := strings.TrimSpace(item.Link)
		province := extractProvinceFromBMKGTitle(title)
		isSumbar := isSumbarBMKGAlert(title, link, desc)
		severity, isEmergency := ClassifyBMKGSeverity(title, desc)

		pubTime := time.Now().Format(time.RFC3339)
		rawDate := strings.TrimSpace(item.PubDate)
		if t, err := time.Parse(time.RFC1123Z, rawDate); err == nil {
			pubTime = t.Format(time.RFC3339)
		} else if t2, err2 := time.Parse(time.RFC1123, rawDate); err2 == nil {
			pubTime = t2.Format(time.RFC3339)
		}

		id := strings.TrimSpace(item.GUID)
		if id == "" {
			id = fmt.Sprintf("bmkg-nowcast-%02d", idx+1)
		}
		author := strings.TrimSpace(item.Author)
		if author == "" {
			author = "BMKG (Badan Meteorologi, Klimatologi, dan Geofisika)"
		}

		alerts = append(alerts, BMKGNowcastAlert{
			ID:            id,
			Title:         title,
			Province:      province,
			IsSumbar:      isSumbar,
			Severity:      severity,
			IsEmergency:   isEmergency,
			Description:   desc,
			AffectedAreas: extractAffectedAreasBMKG(desc),
			ValidUntil:    extractValidUntilBMKG(desc),
			CapXMLURL:     link,
			Author:        author,
			PublishedAt:   pubTime,
		})
	}

	return alerts, nil
}

// FetchLiveBMKGNowcast menarik langsung XML dari https://www.bmkg.go.id/alerts/nowcast/id/rss.xml
func FetchLiveBMKGNowcast() ([]BMKGNowcastAlert, error) {
	client := &http.Client{Timeout: 4500 * time.Millisecond}
	req, err := http.NewRequest(http.MethodGet, BMKGNowcastRSSURL, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("User-Agent", "WISGO-DisparSumbar-BMKGNowcast/3.0")
	req.Header.Set("Accept", "application/rss+xml, application/xml, text/xml")

	resp, err := client.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("BMKG RSS returned status %d", resp.StatusCode)
	}

	body, err := io.ReadAll(io.LimitReader(resp.Body, 1024*1024))
	if err != nil {
		return nil, err
	}

	return ParseBMKGNowcastRSS(body)
}

// GetCachedBMKGNowcast mengambil data BMKG Nowcast dengan cache 5 menit (tanpa simulasi).
func GetCachedBMKGNowcast(scope string, forceRefresh bool) *BMKGNowcastResponse {
	return GetCachedBMKGNowcastWithOptions(scope, forceRefresh, false)
}

// GetCachedBMKGNowcastWithOptions mendukung simulasi darurat (?simulate_emergency=true) & override Admin,
// serta otomatis menentukan penempatan eksklusif:
// - Status DARURAT -> display_placement="home_beranda", show_on_home=true, show_on_hazard_page=false
// - Status non-Darurat -> display_placement="hazard_sos", show_on_home=false, show_on_hazard_page=true
func GetCachedBMKGNowcastWithOptions(scope string, forceRefresh, simulateEmergency bool) *BMKGNowcastResponse {
	normScope := strings.ToLower(strings.TrimSpace(scope))
	if normScope != "all" && normScope != "national" {
		normScope = "sumbar"
	}

	bmkgCacheMu.RLock()
	needFetch := forceRefresh || bmkgLastSyncedAt.IsZero() || time.Since(bmkgLastSyncedAt) >= BMKGCacheTTL
	cachedCopy := make([]BMKGNowcastAlert, len(bmkgCachedAlerts))
	copy(cachedCopy, bmkgCachedAlerts)
	syncedAt := bmkgLastSyncedAt
	bmkgCacheMu.RUnlock()

	if needFetch {
		if fresh, err := FetchLiveBMKGNowcast(); err == nil {
			bmkgCacheMu.Lock()
			bmkgCachedAlerts = fresh
			bmkgLastSyncedAt = time.Now()
			syncedAt = bmkgLastSyncedAt
			cachedCopy = make([]BMKGNowcastAlert, len(fresh))
			copy(cachedCopy, fresh)
			bmkgCacheMu.Unlock()
		} else if syncedAt.IsZero() {
			syncedAt = time.Now()
		}
	}

	var sumbarAlerts []BMKGNowcastAlert
	for _, a := range cachedCopy {
		if a.IsSumbar {
			sumbarAlerts = append(sumbarAlerts, a)
		}
	}

	override := getActiveBMKGOverride()
	if override.Active {
		sumbarAlerts = append([]BMKGNowcastAlert{override.Alert}, sumbarAlerts...)
		cachedCopy = append([]BMKGNowcastAlert{override.Alert}, cachedCopy...)
	}

	if simulateEmergency {
		now := time.Now()
		simAlert := BMKGNowcastAlert{
			ID:            "bmkg-sim-emergency-sumbar",
			Title:         "DARURAT BMKG: Hujan Sangat Lebat & Angin Kencang di Sumatera Barat",
			Province:      "Sumatera Barat",
			IsSumbar:      true,
			Severity:      "Darurat",
			IsEmergency:   true,
			Description:   "Simulasi peringatan dini darurat BMKG: potensi hujan sangat lebat, angin kencang, banjir bandang (galodo), dan longsor di jalur wisata Lembah Anai, Sitinjau Lauik, dan Kelok 44.",
			AffectedAreas: "Lembah Anai, Sitinjau Lauik, Kelok 44, Agam, Tanah Datar",
			ValidUntil:    now.Add(2 * time.Hour).Format("02 January 2006, 15:04 WIB"),
			CapXMLURL:     BMKGNowcastRSSURL,
			Author:        "BMKG Nowcast RSS (Mode Simulasi Darurat)",
			PublishedAt:   now.Format(time.RFC3339),
		}
		sumbarAlerts = append([]BMKGNowcastAlert{simAlert}, sumbarAlerts...)
		cachedCopy = append([]BMKGNowcastAlert{simAlert}, cachedCopy...)
	}

	hasSumbar := len(sumbarAlerts) > 0
	isEmergency := false
	var primaryEmergency *BMKGNowcastAlert
	for i := range sumbarAlerts {
		if sumbarAlerts[i].IsEmergency || strings.EqualFold(sumbarAlerts[i].Severity, "Darurat") {
			isEmergency = true
			if primaryEmergency == nil {
				cp := sumbarAlerts[i]
				primaryEmergency = &cp
			}
		}
	}

	sumbarStatus := "KONDUSIF"
	sumbarSummary := "BMKG: Tidak Ada Peringatan Dini Cuaca Ekstrem di Sumatera Barat Saat Ini (Kondisi Kondusif)."
	if isEmergency && primaryEmergency != nil {
		sumbarStatus = "DARURAT_BMKG"
		if primaryEmergency.ValidUntil != "" {
			sumbarSummary = fmt.Sprintf("DARURAT BMKG: %s (berlaku hingga %s).", primaryEmergency.Title, primaryEmergency.ValidUntil)
		} else {
			sumbarSummary = fmt.Sprintf("DARURAT BMKG: %s.", primaryEmergency.Title)
		}
	} else if hasSumbar {
		first := sumbarAlerts[0]
		if strings.EqualFold(first.Severity, "Siaga") {
			sumbarStatus = "SIAGA_BMKG"
		} else {
			sumbarStatus = "WASPADA_BMKG"
		}
		if first.ValidUntil != "" {
			sumbarSummary = fmt.Sprintf("BMKG AKTIF: %s (berlaku hingga %s).", first.Title, first.ValidUntil)
		} else {
			sumbarSummary = fmt.Sprintf("BMKG AKTIF: %s.", first.Title)
		}
	}

	// Aturan Penempatan Eksklusif:
	// - Saat DARURAT -> pindah ke Beranda (show_on_home=true, show_on_hazard_page=false)
	// - Saat non-Darurat -> tampil di Halaman Darurat SOS (show_on_home=false, show_on_hazard_page=true)
	displayPlacement := "hazard_sos"
	showOnHome := false
	showOnHazardPage := true
	homeBanner := &BMKGHomeEmergencyBanner{
		Visible:         false,
		Level:           "KONDUSIF",
		Title:           "Cuaca Sumatera Barat Kondusif",
		Summary:         sumbarSummary,
		CTALabel:        "Lihat Info Bencana",
		CTARoute:        "/hazard-sos",
		ThemeColor:      "#15803D",
		Source:          "BMKG Nowcast RSS",
		IsAdminOverride: false,
		IsSimulated:     false,
		UpdatedAt:       syncedAt.Format(time.RFC3339),
	}

	if isEmergency && primaryEmergency != nil {
		displayPlacement = "home_beranda"
		showOnHome = true
		showOnHazardPage = false
		sourceLabel := "BMKG Nowcast RSS"
		if simulateEmergency {
			sourceLabel = "Simulasi Darurat BMKG"
		} else if override.Active {
			sourceLabel = override.TriggeredBy
		}
		homeBanner = &BMKGHomeEmergencyBanner{
			Visible:         true,
			Level:           "DARURAT",
			Title:           primaryEmergency.Title,
			Summary:         primaryEmergency.Description,
			AffectedAreas:   primaryEmergency.AffectedAreas,
			ValidUntil:      primaryEmergency.ValidUntil,
			CTALabel:        "Buka Darurat SOS",
			CTARoute:        "/hazard-sos",
			ThemeColor:      "#DC2626",
			Source:          sourceLabel,
			IsAdminOverride: override.Active,
			IsSimulated:     simulateEmergency,
			CapXMLURL:       primaryEmergency.CapXMLURL,
			UpdatedAt:       time.Now().Format(time.RFC3339),
		}
	} else if hasSumbar {
		homeBanner.Level = strings.ToUpper(sumbarAlerts[0].Severity)
	}

	returned := sumbarAlerts
	if normScope == "all" || normScope == "national" {
		returned = cachedCopy
	}
	if returned == nil {
		returned = []BMKGNowcastAlert{}
	}

	return &BMKGNowcastResponse{
		Status:               "ok",
		RSSFeed:              BMKGNowcastRSSURL,
		CacheTTLMinutes:      int(BMKGCacheTTL.Minutes()),
		Scope:                normScope,
		HasActiveSumbarAlert: hasSumbar,
		SumbarStatus:         sumbarStatus,
		IsEmergency:          isEmergency,
		DisplayPlacement:     displayPlacement,
		ShowOnHome:           showOnHome,
		ShowOnHazardPage:     showOnHazardPage,
		AdminOverrideActive:  override.Active,
		HomeEmergencyBanner:  homeBanner,
		SumbarSummary:        sumbarSummary,
		TotalNationalAlerts:  len(cachedCopy),
		TotalReturned:        len(returned),
		SyncedAt:             syncedAt.Format(time.RFC3339),
		Alerts:               returned,
	}
}

// ApplyBMKGAlertsToCorridors otomatis menyinkronkan peringatan dini BMKG Sumatera Barat
// ke status 4 koridor jalur ekstrem (Sitinjau Lauik, Lembah Anai, Kelok 9, Kelok 44).
func ApplyBMKGAlertsToCorridors(corridors []models.HazardAlert, sumbarAlerts []BMKGNowcastAlert) ([]models.HazardAlert, int) {
	if len(sumbarAlerts) == 0 {
		return corridors, 0
	}

	corridorKeywords := map[string][]string{
		"SITINJAU-LAUIK": {"padang", "lubuk kilangan", "pauh", "solok", "gunung talang", "kubung", "lubuk begalung", "sitinjau"},
		"LEMBAH-ANAI":    {"tanah datar", "x koto", "sepuluh koto", "padang panjang", "padang pariaman", "kayu tanam", "2x11", "batipuh", "lembah anai"},
		"KELOK-9":        {"lima puluh kota", "harau", "payakumbuh", "pangkalan koto baru", "kapur ix", "luak", "kelok 9"},
		"KELOK-44":       {"agam", "bukittinggi", "matur", "tanjung raya", "maninjau", "palembayan", "lubuk basung", "kelok 44"},
	}

	upgradedCount := 0
	for i := range corridors {
		// Hormati override darurat manual dari Panel Trigger Web Admin (atau status Awas Tutup Total)
		if strings.Contains(strings.ToLower(corridors[i].TriggeredByAdmin), "panel trigger") ||
			strings.EqualFold(corridors[i].Severity, "Awas Tutup Total") {
			continue
		}

		kws := corridorKeywords[strings.ToUpper(corridors[i].CorridorCode)]
		for _, alert := range sumbarAlerts {
			haystack := strings.ToLower(alert.Title + " " + alert.Description + " " + alert.AffectedAreas)
			matched := false
			for _, kw := range kws {
				if strings.Contains(haystack, kw) {
					matched = true
					break
				}
			}
			if matched {
				if alert.IsEmergency || strings.EqualFold(alert.Severity, "Darurat") {
					corridors[i].Severity = "Awas Tutup Total"
				} else if corridors[i].Severity == "Normal" || corridors[i].Severity == "Waspada" {
					corridors[i].Severity = alert.Severity
				}
				corridors[i].WeatherStatus = fmt.Sprintf("BMKG Nowcast Live: %s", alert.Title)
				if alert.ValidUntil != "" {
					corridors[i].Message = fmt.Sprintf("[PERINGATAN DINI BMKG hingga %s] %s", alert.ValidUntil, alert.Description)
				} else {
					corridors[i].Message = fmt.Sprintf("[PERINGATAN DINI BMKG] %s", alert.Description)
				}
				corridors[i].TriggeredByAdmin = "Auto-Sync BMKG Nowcast RSS (bmkg.go.id)"
				corridors[i].UpdatedAt = time.Now()
				upgradedCount++
				break
			}
		}
	}

	return corridors, upgradedCount
}
