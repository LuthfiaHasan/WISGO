package destination

import (
	"fmt"
	"html"
	"image"
	"image/color"
	"math"
	"os"
	"strings"

	qrcode "github.com/skip2/go-qrcode"
)

// ResolvePublicBaseURL menentukan domain/host publik untuk isi URL QR Code.
// Prioritas: ENV PUBLIC_BASE_URL -> Host request HTTP aktif -> default https://wisgo.sumbarprov.go.id
func ResolvePublicBaseURL(requestBaseURL string) string {
	if envURL := strings.TrimSpace(os.Getenv("PUBLIC_BASE_URL")); envURL != "" {
		return strings.TrimRight(envURL, "/")
	}
	if reqURL := strings.TrimSpace(requestBaseURL); reqURL != "" {
		return strings.TrimRight(reqURL, "/")
	}
	return "https://wisgo.sumbarprov.go.id"
}

// BuildShareDestinationQRPayload menyusun payload QR asli (ISO/IEC 18004) untuk kartu/stiker destinasi.
func BuildShareDestinationQRPayload(requestBaseURL, destID, customPayload string) string {
	if p := strings.TrimSpace(customPayload); p != "" {
		return p
	}
	base := ResolvePublicBaseURL(requestBaseURL)
	id := strings.TrimSpace(destID)
	if id == "" {
		id = "dest-001"
	}
	return fmt.Sprintf("%s/share/%s", base, id)
}

// BuildShareExplorerQRPayload menyusun payload QR asli (ISO/IEC 18004) untuk kartu Jejak Petualanganku.
func BuildShareExplorerQRPayload(requestBaseURL, userID, customPayload string) string {
	if p := strings.TrimSpace(customPayload); p != "" {
		return p
	}
	base := ResolvePublicBaseURL(requestBaseURL)
	uid := strings.TrimSpace(userID)
	if uid == "" {
		uid = "usr-001"
	}
	return fmt.Sprintf("%s/share/explorer/%s", base, uid)
}

// GenerateRealQRBitmap menghasilkan matriks boolean QR Code standar ISO/IEC 18004 (dengan quiet zone).
func GenerateRealQRBitmap(payload string) ([][]bool, error) {
	if strings.TrimSpace(payload) == "" {
		payload = "https://wisgo.sumbarprov.go.id"
	}
	qr, err := qrcode.New(payload, qrcode.Medium)
	if err != nil {
		return nil, err
	}
	return qr.Bitmap(), nil
}

// RenderRealQRPNG menghasilkan file PNG QR Code asli ISO/IEC 18004 siap scan kamera HP & Google Lens.
func RenderRealQRPNG(payload string, size int) ([]byte, error) {
	if strings.TrimSpace(payload) == "" {
		payload = "https://wisgo.sumbarprov.go.id"
	}
	if size < 128 {
		size = 320
	}
	if size > 1024 {
		size = 1024
	}
	qr, err := qrcode.New(payload, qrcode.Medium)
	if err != nil {
		return nil, err
	}
	qr.BackgroundColor = color.White
	qr.ForegroundColor = color.RGBA{11, 34, 20, 255} // WISGO Forest Dark (kontras sangat tinggi terhadap putih)
	return qr.PNG(size)
}

// RenderRealQRSVGStandalone menghasilkan dokumen SVG penuh berisi QR Code asli ISO/IEC 18004.
func RenderRealQRSVGStandalone(payload string, size int) ([]byte, error) {
	if size < 128 {
		size = 320
	}
	if size > 1024 {
		size = 1024
	}
	inner := RenderRealQRSVG(0, 0, size, payload)
	svg := fmt.Sprintf(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="%d" height="%d" shape-rendering="crispEdges">%s</svg>`,
		size, size, size, size, inner)
	return []byte(svg), nil
}

// RenderRealQRSVG menggambar matriks QR Code asli ISO/IEC 18004 ke dalam koordinat (x, y, size) SVG kartu/stiker.
func RenderRealQRSVG(x, y, size int, payload string) string {
	bitmap, err := GenerateRealQRBitmap(payload)
	if err != nil || len(bitmap) == 0 {
		return ""
	}
	n := len(bitmap)
	cell := float64(size) / float64(n)

	var b strings.Builder
	b.WriteString(fmt.Sprintf(`<g shape-rendering="crispEdges"><rect x="%d" y="%d" width="%d" height="%d" rx="8" fill="#FFFFFF"/>`, x, y, size, size))
	for row := 0; row < n; row++ {
		for col := 0; col < len(bitmap[row]); col++ {
			if bitmap[row][col] {
				rx := float64(x) + float64(col)*cell
				ry := float64(y) + float64(row)*cell
				// Tambah 0.15px overlap mikro untuk mencegah hairline gap anti-aliasing di browser/renderer SVG
				b.WriteString(fmt.Sprintf(`<rect x="%.2f" y="%.2f" width="%.2f" height="%.2f" fill="#0B2214"/>`,
					rx, ry, cell+0.15, cell+0.15))
			}
		}
	}
	b.WriteString(`</g>`)
	return b.String()
}

// DrawRealQROnRGBA menggambar matriks QR Code asli ISO/IEC 18004 (dengan quiet zone putih) langsung ke image.RGBA.
func DrawRealQROnRGBA(dst *image.RGBA, x, y, size int, payload string) {
	bitmap, err := GenerateRealQRBitmap(payload)
	if err != nil || len(bitmap) == 0 {
		return
	}
	white := color.RGBA{255, 255, 255, 255}
	dark := color.RGBA{11, 34, 20, 255}

	fillRect(dst, x, y, x+size, y+size, white)

	n := len(bitmap)
	// Gunakan ukuran modul bulat (integer pixel) agar tiap sel QR 100% tajam tanpa distorsi rasio
	modulePx := size / n
	if modulePx < 1 {
		// Jika target size lebih kecil dari jumlah modul, fallback skala float terukur
		scale := float64(size) / float64(n)
		for row := 0; row < n; row++ {
			for col := 0; col < len(bitmap[row]); col++ {
				if bitmap[row][col] {
					px1 := x + int(math.Floor(float64(col)*scale))
					py1 := y + int(math.Floor(float64(row)*scale))
					px2 := x + int(math.Ceil(float64(col+1)*scale))
					py2 := y + int(math.Ceil(float64(row+1)*scale))
					fillRect(dst, px1, py1, px2, py2, dark)
				}
			}
		}
		return
	}

	usedSize := modulePx * n
	offsetX := x + (size-usedSize)/2
	offsetY := y + (size-usedSize)/2

	for row := 0; row < n; row++ {
		for col := 0; col < len(bitmap[row]); col++ {
			if bitmap[row][col] {
				px := offsetX + col*modulePx
				py := offsetY + row*modulePx
				fillRect(dst, px, py, px+modulePx, py+modulePx, dark)
			}
		}
	}
}

// RenderDestinationPreviewHTML merender halaman web responsif saat QR Kartu/Stiker Destinasi di-scan kamera HP.
func RenderDestinationPreviewHTML(card *DestinationShareCardResponse) []byte {
	escName := html.EscapeString(card.LocationName)
	escRegion := html.EscapeString(card.LocationRegion)
	escCategory := html.EscapeString(card.CategoryBadge)
	escRating := html.EscapeString(card.RatingSummaryText)
	escProposer := html.EscapeString(card.ProposerDisplay)
	escTicket := html.EscapeString(card.TicketPriceText)
	escCaption := html.EscapeString(card.Caption)
	escPhoto := html.EscapeString(card.HeroPhotoURL)
	escQRCode := html.EscapeString(card.QRPlacardCode)
	escDestID := html.EscapeString(card.DestinationID)

	var chipsHTML strings.Builder
	for _, f := range card.Facilities {
		chipsHTML.WriteString(fmt.Sprintf(`<span class="chip">%s</span>`, html.EscapeString(f.Label)))
	}

	page := fmt.Sprintf(`<!DOCTYPE html>
<html lang="id">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>%s — Jejak WISGO Sumatera Barat</title>
  <style>
    * { box-sizing: border-box; margin: 0; padding: 0; }
    body {
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Arial, sans-serif;
      background: linear-gradient(160deg, #0b2214 0%%, #133a23 55%%, #081a0f 100%%);
      color: #f4faf6;
      min-height: 100vh;
      display: flex;
      justify-content: center;
      padding: 20px 14px 36px;
    }
    .card {
      width: 100%%;
      max-width: 440px;
      background: #0f2c1b;
      border-radius: 26px;
      overflow: hidden;
      border: 1px solid rgba(255,255,255,0.14);
      box-shadow: 0 22px 50px rgba(0,0,0,0.45);
    }
    .hero {
      position: relative;
      height: 270px;
      background: #1b432a;
      background-image: url('%s');
      background-size: cover;
      background-position: center;
    }
    .hero::after {
      content: "";
      position: absolute;
      inset: 0;
      background: linear-gradient(180deg, rgba(8,26,15,0.2) 0%%, rgba(15,44,27,0.95) 100%%);
    }
    .top-bar {
      position: relative;
      z-index: 2;
      display: flex;
      justify-content: space-between;
      align-items: flex-start;
      padding: 16px;
    }
    .brand {
      background: #ffffff;
      color: #134e2e;
      font-weight: 900;
      font-size: 15px;
      padding: 8px 14px;
      border-radius: 14px;
      letter-spacing: 0.6px;
    }
    .badge {
      background: rgba(17,24,39,0.62);
      border: 1px solid rgba(255,255,255,0.35);
      color: #ffffff;
      padding: 7px 14px;
      border-radius: 999px;
      font-size: 12px;
      font-weight: 700;
    }
    .content { padding: 18px 20px 24px; }
    .label { font-size: 11px; text-transform: uppercase; letter-spacing: 0.8px; color: #9dc2ad; margin-bottom: 4px; }
    h1 { font-size: 26px; line-height: 1.2; font-weight: 900; margin-bottom: 12px; }
    .meta { font-size: 14px; color: #e2f1e8; margin-bottom: 10px; line-height: 1.45; }
    .rating { color: #fbbf24; font-weight: 800; }
    .chips { display: flex; flex-wrap: wrap; gap: 8px; margin: 10px 0 16px; }
    .chip {
      background: rgba(255,255,255,0.1);
      border: 1px solid rgba(134,239,172,0.32);
      color: #ffffff;
      padding: 6px 12px;
      border-radius: 999px;
      font-size: 12px;
      font-weight: 700;
    }
    .info-box {
      background: rgba(8,26,15,0.55);
      border: 1px solid rgba(255,255,255,0.1);
      border-radius: 14px;
      padding: 12px 14px;
      margin-bottom: 16px;
      font-size: 13px;
      color: #d6eadf;
      line-height: 1.5;
    }
    .actions { display: flex; flex-direction: column; gap: 10px; }
    .btn {
      display: block;
      text-align: center;
      text-decoration: none;
      padding: 13px 16px;
      border-radius: 14px;
      font-weight: 800;
      font-size: 14px;
    }
    .btn-primary { background: #22c55e; color: #062111; }
    .btn-secondary { background: rgba(255,255,255,0.12); color: #ffffff; border: 1px solid rgba(255,255,255,0.2); }
    .footer-note {
      margin-top: 16px;
      text-align: center;
      font-size: 11px;
      color: #8ab49c;
    }
  </style>
</head>
<body>
  <main class="card">
    <div class="hero">
      <div class="top-bar">
        <div class="brand">W • WISGO</div>
        <div class="badge">%s</div>
      </div>
    </div>
    <div class="content">
      <div class="label">Destinasi Terverifikasi WISGO</div>
      <h1>%s</h1>
      <p class="meta">📍 %s</p>
      <p class="meta"><span class="rating">★</span> %s</p>
      <div class="label">Fasilitas Tersedia</div>
      <div class="chips">%s</div>
      <div class="info-box">
        <div><strong>Tarif Resmi Perda:</strong> %s</div>
        <div><strong>Kode Plang Smart QR:</strong> %s</div>
        <div><strong>%s</strong></div>
        <div style="margin-top:6px;opacity:0.9;">“%s”</div>
      </div>
      <div class="actions">
        <a class="btn btn-primary" href="wisgo://destination/%s">Buka di Aplikasi WISGO</a>
        <a class="btn btn-secondary" href="/api/v1/destinations/%s">Lihat Detail Lengkap (API JSON)</a>
      </div>
      <div class="footer-note">Jelajahi tanpa sinyal di WISGO • Ekosistem Wisata Pintar Sumatera Barat</div>
    </div>
  </main>
</body>
</html>`, escName, escPhoto, escCategory, escName, escRegion, escRating, chipsHTML.String(), escTicket, escQRCode, escProposer, escCaption, escDestID, escDestID)

	return []byte(page)
}

// RenderExplorerPreviewHTML merender halaman web responsif saat QR Jejak Petualanganku di-scan kamera HP.
func RenderExplorerPreviewHTML(card *ExplorerFootprintShareResponse) []byte {
	escName := html.EscapeString(card.FullName)
	escLevel := html.EscapeString(card.LevelBadgeText)
	escFav := html.EscapeString(card.FavoriteCategory)
	escUID := html.EscapeString(card.UserID)

	page := fmt.Sprintf(`<!DOCTYPE html>
<html lang="id">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Jejak Petualangan %s — WISGO</title>
  <style>
    * { box-sizing: border-box; margin: 0; padding: 0; }
    body {
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Arial, sans-serif;
      background: linear-gradient(160deg, #0b2214 0%%, #133a23 60%%, #081a0f 100%%);
      color: #f4faf6;
      min-height: 100vh;
      display: flex;
      justify-content: center;
      align-items: center;
      padding: 20px 14px;
    }
    .card {
      width: 100%%;
      max-width: 420px;
      background: #0f2c1b;
      border-radius: 26px;
      padding: 24px 20px;
      border: 1px solid rgba(255,255,255,0.14);
      text-align: center;
      box-shadow: 0 22px 50px rgba(0,0,0,0.45);
    }
    .badge {
      display: inline-block;
      background: rgba(251,191,36,0.18);
      border: 1px solid #d4af37;
      color: #fef3c7;
      padding: 6px 14px;
      border-radius: 999px;
      font-size: 13px;
      font-weight: 800;
      margin: 10px 0 18px;
    }
    .stats { display: grid; grid-template-columns: repeat(3, 1fr); gap: 10px; margin-bottom: 20px; }
    .stat {
      background: #133a23;
      border: 1px solid rgba(116,158,134,0.45);
      border-radius: 16px;
      padding: 14px 8px;
    }
    .stat strong { display: block; font-size: 24px; color: #ffffff; margin-bottom: 4px; }
    .stat span { font-size: 11px; color: #c4ddd0; }
    .btn {
      display: block;
      text-decoration: none;
      background: #22c55e;
      color: #062111;
      font-weight: 800;
      padding: 13px 16px;
      border-radius: 14px;
      font-size: 14px;
    }
    .note { margin-top: 14px; font-size: 12px; color: #9dc2ad; }
  </style>
</head>
<body>
  <main class="card">
    <div style="font-size:12px;letter-spacing:1px;color:#86efac;font-weight:800;margin-bottom:6px;">JEJAK PETUALANGANKU • WISGO</div>
    <h1 style="font-size:26px;font-weight:900;">%s</h1>
    <div class="badge">🏅 %s</div>
    <div class="stats">
      <div class="stat"><strong>%d</strong><span>Lokasi Wisata</span></div>
      <div class="stat"><strong>%d</strong><span>Kab/Kota</span></div>
      <div class="stat"><strong>%s</strong><span>Favorit</span></div>
    </div>
    <a class="btn" href="wisgo://explorer/%s">Buka Paspor Digital WISGO</a>
    <p class="note">Sudah sejauh mana jejakmu? Jelajahi Sumatera Barat bersama WISGO!</p>
  </main>
</body>
</html>`, escName, escName, escLevel, card.VisitedLocationsCount, card.VisitedRegenciesCount, escFav, escUID)

	return []byte(page)
}
