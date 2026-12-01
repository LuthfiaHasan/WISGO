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
	Severity      string `json:"severity"` // Siaga | Waspada | Normal
	Description   string `json:"description"`
	AffectedAreas string `json:"affected_areas,omitempty"`
	ValidUntil    string `json:"valid_until,omitempty"`
	CapXMLURL     string `json:"cap_xml_url"`
	Author        string `json:"author"`
	PublishedAt   string `json:"published_at"`
}

// BMKGNowcastResponse respon resmi GET /api/v1/spatial/bmkg-alerts
type BMKGNowcastResponse struct {
	Status               string             `json:"status"`
	RSSFeed              string             `json:"rss_feed"`
	CacheTTLMinutes      int                `json:"cache_ttl_minutes"`
	Scope                string             `json:"scope"` // sumbar | all
	HasActiveSumbarAlert bool               `json:"has_active_sumbar_alert"`
	SumbarStatus         string             `json:"sumbar_status"` // SIAGA_BMKG | WASPADA_BMKG | KONDUSIF
	SumbarSummary        string             `json:"sumbar_summary"`
	TotalNationalAlerts  int                `json:"total_national_alerts"`
	TotalReturned        int                `json:"total_returned"`
	SyncedAt             string             `json:"synced_at"`
	Alerts               []BMKGNowcastAlert `json:"alerts"`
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

var (
	bmkgCacheMu      sync.RWMutex
	bmkgCachedAlerts []BMKGNowcastAlert
	bmkgLastSyncedAt time.Time
)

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

		severity := "Waspada"
		lowCombined := strings.ToLower(title + " " + desc)
		if strings.Contains(lowCombined, "lebat") || strings.Contains(lowCombined, "petir") ||
			strings.Contains(lowCombined, "angin kencang") || strings.Contains(lowCombined, "ekstrem") {
			severity = "Siaga"
		}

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

// GetCachedBMKGNowcast mengambil data BMKG Nowcast dengan cache 5 menit.
// scope="sumbar" (default) menyaring khusus Sumatera Barat; scope="all" menampilkan seluruh Indonesia.
func GetCachedBMKGNowcast(scope string, forceRefresh bool) *BMKGNowcastResponse {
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

	hasSumbar := len(sumbarAlerts) > 0
	sumbarStatus := "KONDUSIF"
	sumbarSummary := "BMKG: Tidak Ada Peringatan Dini Cuaca Ekstrem di Sumatera Barat Saat Ini (Kondisi Kondusif)."
	if hasSumbar {
		sumbarStatus = "SIAGA_BMKG"
		first := sumbarAlerts[0]
		if first.ValidUntil != "" {
			sumbarSummary = fmt.Sprintf("BMKG AKTIF: %s (berlaku hingga %s).", first.Title, first.ValidUntil)
		} else {
			sumbarSummary = fmt.Sprintf("BMKG AKTIF: %s.", first.Title)
		}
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
		"SITINJAU-LAUIK": {"padang", "lubuk kilangan", "pauh", "solok", "gunung talang", "kubung", "lubuk begalung"},
		"LEMBAH-ANAI":    {"tanah datar", "x koto", "sepuluh koto", "padang panjang", "padang pariaman", "kayu tanam", "2x11", "batipuh"},
		"KELOK-9":        {"lima puluh kota", "harau", "payakumbuh", "pangkalan koto baru", "kapur ix", "luak"},
		"KELOK-44":       {"agam", "bukittinggi", "matur", "tanjung raya", "maninjau", "palembayan", "lubuk basung"},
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
				if corridors[i].Severity == "Normal" || corridors[i].Severity == "Waspada" {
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
