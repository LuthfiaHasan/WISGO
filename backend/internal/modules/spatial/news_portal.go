package spatial

import (
	"encoding/xml"
	"fmt"
	"html"
	"io"
	"net/http"
	"regexp"
	"strings"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

// AntaraSumbarPariwisataRSSURL adalah sumber resmi tunggal Live RSS Berita Pariwisata Sumatera Barat
const (
	AntaraSumbarPariwisataRSSURL = "https://sumbar.antaranews.com/rss/pariwisata.xml"
	LiveNewsCacheTTL             = 15 * time.Minute
)

// SeedSumbarPortalNews menyediakan cadangan (offline fallback) berita ANTARA Sumbar Pariwisata
// Hanya digunakan jika server sedang tidak memiliki akses internet / RSS tidak dapat dijangkau.
func SeedSumbarPortalNews() []models.SosNewsItem {
	return []models.SosNewsItem{
		{
			ID:           "fallback-antara-par-01",
			Category:     "Pariwisata Sumbar",
			Severity:     "INFO WISATA",
			Title:        "Sektor Pariwisata Jadi Motor Pemulihan Ekonomi Sumatera Barat Pascabencana",
			Region:       "Provinsi Sumatera Barat",
			Summary:      "ANTARA Sumbar menyoroti penguatan sektor pariwisata sebagai penggerak utama pemulihan ekonomi masyarakat nagari di Sumatera Barat dengan standar keselamatan wisata yang terukur.",
			Advice:       "Pantau terus informasi pariwisata dan kesiapan medan destinasi di aplikasi WISGO sebelum berangkat.",
			Source:       "ANTARA Sumbar • Pariwisata",
			PortalDomain: "sumbar.antaranews.com",
			SourceURL:    "https://sumbar.antaranews.com/pariwisata",
			ImageURL:     "https://img.antaranews.com/cache/800x533/2026/04/01/WhatsApp-Image-2026-04-01-at-20.46.51.jpeg",
			Author:       "LKBN ANTARA Biro Sumatera Barat",
			Tags:         []string{"Pariwisata Sumbar", "ANTARA Sumbar", "Ekonomi Wisata"},
			IsPublished:  true,
			PublishedAt:  time.Now().Add(-1 * time.Hour).Format(time.RFC3339),
		},
		{
			ID:           "fallback-antara-par-02",
			Category:     "Cuaca & Bahari",
			Severity:     "INFO WISATA",
			Title:        "Pemkot Siapkan Kawasan Pantai Padang Sebagai Destinasi Wisata Unggulan",
			Region:       "Kota Padang",
			Summary:      "Pemerintah Kota Padang membenahi kawasan pesisir Pantai Padang termasuk penataan fasilitas umum, parkir resmi, dan kuliner lokal demi kenyamanan wisatawan.",
			Advice:       "Gunakan area parkir resmi sesuai tarif Perda dan jaga kebersihan area pesisir pantai.",
			Source:       "ANTARA Sumbar • Pariwisata",
			PortalDomain: "sumbar.antaranews.com",
			SourceURL:    "https://sumbar.antaranews.com/pariwisata",
			ImageURL:     "https://img.antaranews.com/cache/800x533/2026/03/19/IMG_4394.jpg",
			Author:       "LKBN ANTARA Biro Sumatera Barat",
			Tags:         []string{"Pantai Padang", "Pariwisata Sumbar", "ANTARA Sumbar"},
			IsPublished:  true,
			PublishedAt:  time.Now().Add(-3 * time.Hour).Format(time.RFC3339),
		},
	}
}

type rssEnclosureXML struct {
	URL  string `xml:"url,attr"`
	Type string `xml:"type,attr"`
}

type rssItemXML struct {
	Title          string          `xml:"title"`
	Link           string          `xml:"link"`
	Description    string          `xml:"description"`
	ContentEncoded string          `xml:"encoded"`
	PubDate        string          `xml:"pubDate"`
	GUID           string          `xml:"guid"`
	Enclosure      rssEnclosureXML `xml:"enclosure"`
}

type rssFeedXML struct {
	Channel struct {
		Title string       `xml:"title"`
		Items []rssItemXML `xml:"item"`
	} `xml:"channel"`
}

var (
	htmlTagRegex = regexp.MustCompile(`<[^>]*>`)
	imgSrcRegex  = regexp.MustCompile(`(?i)<img[^>]+src=["']([^"']+)["']`)
)

func cleanRSSHTML(raw string) string {
	noTags := htmlTagRegex.ReplaceAllString(raw, " ")
	unescaped := html.UnescapeString(noTags)
	fields := strings.Fields(unescaped)
	return strings.Join(fields, " ")
}

func extractImageFromHTML(raw string) string {
	matches := imgSrcRegex.FindStringSubmatch(raw)
	if len(matches) >= 2 {
		return strings.TrimSpace(matches[1])
	}
	return ""
}

func classifyAntaraPariwisataArticle(title, desc string) (category, severity, region, advice string) {
	combined := strings.ToLower(title + " " + desc)

	// Klasifikasi Wilayah Sumatera Barat
	region = "Sumatera Barat"
	regionMap := []struct {
		key  string
		name string
	}{
		{"marapi", "Kab. Agam & Tanah Datar"},
		{"bukittinggi", "Kota Bukittinggi"},
		{"agam", "Kab. Agam"},
		{"tanah datar", "Kab. Tanah Datar"},
		{"pagaruyung", "Kab. Tanah Datar"},
		{"lembah anai", "Kab. Tanah Datar & Padang Pariaman"},
		{"sitinjau", "Kota Padang & Kab. Solok"},
		{"harau", "Kab. Lima Puluh Kota"},
		{"lima puluh kota", "Kab. Lima Puluh Kota"},
		{"payakumbuh", "Kota Payakumbuh"},
		{"mandeh", "Kab. Pesisir Selatan"},
		{"pesisir selatan", "Kab. Pesisir Selatan"},
		{"painan", "Kab. Pesisir Selatan"},
		{"mentawai", "Kab. Kepulauan Mentawai"},
		{"pariaman", "Kota Pariaman & Padang Pariaman"},
		{"solok selatan", "Kab. Solok Selatan"},
		{"solok", "Kab. Solok"},
		{"sawahlunto", "Kota Sawahlunto"},
		{"sijunjung", "Kab. Sijunjung"},
		{"padang panjang", "Kota Padang Panjang"},
		{"pasaman", "Kab. Pasaman & Pasaman Barat"},
		{"dharmasraya", "Kab. Dharmasraya"},
		{"padang", "Kota Padang"},
	}
	for _, rm := range regionMap {
		if strings.Contains(combined, rm.key) {
			region = rm.name
			break
		}
	}

	// Klasifikasi Kategori & Tingkat Siaga
	switch {
	case strings.Contains(combined, "marapi") || strings.Contains(combined, "erupsi") || strings.Contains(combined, "gempa") || strings.Contains(combined, "vulkan"):
		category = "Bencana & Vulkanologi"
		severity = "WASPADA"
		advice = "Patuhi radius aman yang ditetapkan PVMBG/BPBD Sumbar dan selalu pantau pembaruan jalur di WISGO."
	case strings.Contains(combined, "longsor") || strings.Contains(combined, "banjir") || strings.Contains(combined, "galodo") || strings.Contains(combined, "pascabencana") || strings.Contains(combined, "bencana"):
		category = "Info Jalur & Bencana"
		if strings.Contains(combined, "tutup") || strings.Contains(combined, "darurat") || strings.Contains(combined, "galodo") {
			severity = "DARURAT"
		} else {
			severity = "WASPADA"
		}
		advice = "Periksa status akses jalan dan prakiraan cuaca terbaru di WISGO sebelum menuju lokasi wisata."
	case strings.Contains(combined, "pantai") || strings.Contains(combined, "bahari") || strings.Contains(combined, "pulau") || strings.Contains(combined, "gelombang") || strings.Contains(combined, "bmkg") || strings.Contains(combined, "cuaca"):
		category = "Cuaca & Bahari"
		severity = "INFO WISATA"
		advice = "Perhatikan kondisi ombak serta cuaca maritim dan selalu utamakan keselamatan di wisata bahari."
	default:
		category = "Pariwisata Sumbar"
		severity = "INFO WISATA"
		advice = "Jelajahi destinasi Sumatera Barat dengan mematuhi etika adat nagari dan tarif resmi Perda."
	}

	return category, severity, region, advice
}

// ParseAntaraPariwisataRSS mengubah raw XML dari https://sumbar.antaranews.com/rss/pariwisata.xml
// menjadi daftar models.SosNewsItem lengkap dengan judul, ringkasan bersih, foto thumbnail, & link asli.
func ParseAntaraPariwisataRSS(xmlBytes []byte) ([]models.SosNewsItem, error) {
	var parsed rssFeedXML
	if err := xml.Unmarshal(xmlBytes, &parsed); err != nil {
		return nil, err
	}

	results := make([]models.SosNewsItem, 0, len(parsed.Channel.Items))
	seenKeys := make(map[string]bool, len(parsed.Channel.Items))
	for idx, item := range parsed.Channel.Items {
		cleanTitle := cleanRSSHTML(item.Title)
		if cleanTitle == "" {
			continue
		}
		dedupKey := strings.ToLower(strings.TrimSpace(cleanTitle))
		if seenKeys[dedupKey] {
			continue
		}
		seenKeys[dedupKey] = true

		// Prioritaskan content:encoded (bersih tanpa tag <img>), fallback ke description
		rawText := strings.TrimSpace(item.ContentEncoded)
		if rawText == "" {
			rawText = item.Description
		}
		cleanDesc := cleanRSSHTML(rawText)
		if len(cleanDesc) > 320 {
			cleanDesc = cleanDesc[:317] + "..."
		}
		if cleanDesc == "" {
			cleanDesc = cleanTitle
		}

		// Ambil URL foto berita dari <enclosure url="...">, fallback ke <img src="..."> dalam description
		imageURL := strings.TrimSpace(item.Enclosure.URL)
		if imageURL == "" {
			imageURL = extractImageFromHTML(item.Description)
		}

		cat, sev, reg, adv := classifyAntaraPariwisataArticle(cleanTitle, cleanDesc)

		pubTime := time.Now().Format(time.RFC3339)
		rawDate := strings.TrimSpace(item.PubDate)
		if t, err := time.Parse(time.RFC1123Z, rawDate); err == nil {
			pubTime = t.Format(time.RFC3339)
		} else if t2, err2 := time.Parse(time.RFC1123, rawDate); err2 == nil {
			pubTime = t2.Format(time.RFC3339)
		}

		link := strings.TrimSpace(item.Link)
		if link == "" {
			link = "https://sumbar.antaranews.com/pariwisata"
		}

		results = append(results, models.SosNewsItem{
			ID:           fmt.Sprintf("antara-par-%02d", idx+1),
			Category:     cat,
			Severity:     sev,
			Title:        cleanTitle,
			Region:       reg,
			Summary:      cleanDesc,
			Advice:       adv,
			Source:       "ANTARA Sumbar • Pariwisata",
			PortalDomain: "sumbar.antaranews.com",
			SourceURL:    link,
			ImageURL:     imageURL,
			Author:       "LKBN ANTARA Biro Sumatera Barat",
			Tags:         []string{"Pariwisata Sumbar", "ANTARA Sumbar", reg},
			IsPublished:  true,
			PublishedAt:  pubTime,
		})
	}

	return results, nil
}

// FetchLivePortalNewsFromRSS menarik 100% berita pariwisata asli dari
// https://sumbar.antaranews.com/rss/pariwisata.xml
func FetchLivePortalNewsFromRSS() []models.SosNewsItem {
	client := &http.Client{Timeout: 5 * time.Second}
	req, err := http.NewRequest(http.MethodGet, AntaraSumbarPariwisataRSSURL, nil)
	if err != nil {
		return nil
	}
	req.Header.Set("User-Agent", "WISGO-DisparSumbar-RSSReader/3.0")
	req.Header.Set("Accept", "application/rss+xml, application/xml, text/xml")

	resp, err := client.Do(req)
	if err != nil {
		return nil
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		return nil
	}

	body, err := io.ReadAll(io.LimitReader(resp.Body, 1024*1024))
	if err != nil {
		return nil
	}

	items, err := ParseAntaraPariwisataRSS(body)
	if err != nil {
		return nil
	}
	return items
}
