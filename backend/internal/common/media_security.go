package common

import (
	"bytes"
	"errors"
	"fmt"
	"image"
	"image/color"
	"image/jpeg"
	"image/png"
	"math"
	"net/http"
	"strings"
)

const (
	DefaultMaxPhotoBytes      = 5 << 20  // 5 MB batas standar seluruh foto reguler
	DefaultMaxPhotoEdgePx     = 1920     // 1920px (Full HD) sisi terpanjang: tajam di layar Retina/mobile/desktop
	DefaultPhotoJPEGQuality   = 86       // Kualitas 86: tajam & detail tetap terjaga (anti burik), ukuran hemat 60-80%
	MaxPhotoDimensionPx       = 6000     // Batas anti decompression-bomb foto reguler
	MaxPhotoTotalPixels       = 25000000 // Maksimal 25 MP untuk foto reguler
	MaxPanorama360Bytes       = 15 << 20 // 15 MB khusus foto panorama 360° equirectangular
	MaxPanorama360EdgePx      = 4096     // 4K equirectangular (4096x2048): tajam saat di-zoom di sphere viewer 360°
	Panorama360JPEGQuality    = 88       // Kualitas 88 menjaga detail tajam panorama 360°
	MaxPanorama360DimensionPx = 12000    // Mendukung kamera 360° 8K (Insta360 / DJI / Ricoh Theta)
	MaxPanorama360TotalPixels = 72000000 // Maksimal 72 MP anti decompression-bomb 360°
)

var (
	ErrMediaEmpty            = errors.New("file media tidak boleh kosong")
	ErrMediaTooLarge         = errors.New("ukuran file melebihi batas keamanan maksimal")
	ErrMediaUnsupportedType  = errors.New("format file tidak didukung atau gagal verifikasi magic bytes")
	ErrMediaDecompressionBmb = errors.New("resolusi gambar melebihi batas keamanan")
)

// ValidateAndCompressPhoto memverifikasi magic bytes, menolak decompression bomb & polyglot/SVG/HTML,
// melakukan downscale tajam dengan filter Catmull-Rom (maks sisi terpanjang 1920px),
// serta meng-encode ulang (JPEG Q86 atau PNG alpha) untuk menghapus seluruh metadata EXIF/GPS & skrip tersembunyi.
func ValidateAndCompressPhoto(rawBytes []byte, maxInputBytes int, maxEdgePx int, jpegQuality int) ([]byte, string, string, int, int, error) {
	if maxInputBytes <= 0 {
		maxInputBytes = DefaultMaxPhotoBytes
	}
	if maxEdgePx <= 0 {
		maxEdgePx = DefaultMaxPhotoEdgePx
	}
	if jpegQuality < 70 || jpegQuality > 95 {
		jpegQuality = DefaultPhotoJPEGQuality
	}
	return validateAndCompressPhotoWithLimits(
		rawBytes,
		maxInputBytes,
		maxEdgePx,
		jpegQuality,
		MaxPhotoDimensionPx,
		MaxPhotoTotalPixels,
	)
}

// ValidateAndCompressPanorama360 memvalidasi & mengompresi foto panorama 360° equirectangular
// dengan batas input 15 MB, batas dimensi anti-bomb 12000px (72 MP), serta downscale tajam maks 4096px JPEG Q88.
func ValidateAndCompressPanorama360(rawBytes []byte) ([]byte, string, string, int, int, error) {
	return validateAndCompressPhotoWithLimits(
		rawBytes,
		MaxPanorama360Bytes,
		MaxPanorama360EdgePx,
		Panorama360JPEGQuality,
		MaxPanorama360DimensionPx,
		MaxPanorama360TotalPixels,
	)
}

func validateAndCompressPhotoWithLimits(
	rawBytes []byte,
	maxInputBytes int,
	maxEdgePx int,
	jpegQuality int,
	maxDimPx int,
	maxTotalPixels int64,
) ([]byte, string, string, int, int, error) {
	if len(rawBytes) == 0 {
		return nil, "", "", 0, 0, ErrMediaEmpty
	}
	if len(rawBytes) > maxInputBytes {
		return nil, "", "", 0, 0, fmt.Errorf("%w (maksimal %d MB)", ErrMediaTooLarge, maxInputBytes>>20)
	}

	// Pindai seluruh byte file terhadap malware (EICAR), file executable menyamar, skrip polyglot, & ClamAV (bila aktif)
	if scanErr := ScanUploadedFile(rawBytes); scanErr != nil {
		return nil, "", "", 0, 0, scanErr
	}

	detectedMime := strings.ToLower(http.DetectContentType(rawBytes))
	switch detectedMime {
	case "image/jpeg", "image/png":
		// Lanjut ke decode & re-encode kriptografis aman di bawah
	case "image/webp":
		// Validasi ketat struktur kontainer RIFF/WEBP, tolak payload tempelan di ekor file & bom resolusi
		if webpErr := ValidateWebPStructure(rawBytes); webpErr != nil {
			return nil, "", "", 0, 0, webpErr
		}
		return rawBytes, "image/webp", ".webp", 0, 0, nil
	default:
		return nil, "", "", 0, 0, fmt.Errorf("%w (%s): hanya JPG, PNG, atau WEBP asli yang diizinkan", ErrMediaUnsupportedType, detectedMime)
	}

	// 1. Cek dimensi sebelum full decode (Anti Decompression Bomb / OOM DoS)
	cfg, _, err := image.DecodeConfig(bytes.NewReader(rawBytes))
	if err != nil {
		return nil, "", "", 0, 0, fmt.Errorf("%w: struktur gambar rusak atau tidak valid", ErrMediaUnsupportedType)
	}
	if cfg.Width <= 0 || cfg.Height <= 0 ||
		cfg.Width > maxDimPx || cfg.Height > maxDimPx ||
		int64(cfg.Width)*int64(cfg.Height) > maxTotalPixels {
		return nil, "", "", 0, 0, fmt.Errorf("%w (maksimal %dx%d piksel)", ErrMediaDecompressionBmb, maxDimPx, maxDimPx)
	}

	// 2. Decode penuh seluruh piksel (membuang EXIF GPS & trailing polyglot payload)
	srcImg, _, err := image.Decode(bytes.NewReader(rawBytes))
	if err != nil {
		return nil, "", "", 0, 0, fmt.Errorf("%w: gagal mendekode gambar", ErrMediaUnsupportedType)
	}

	bounds := srcImg.Bounds()
	w, h := bounds.Dx(), bounds.Dy()

	// 3. Downscale proporsional dengan filter Catmull-Rom (tajam, tidak burik) hanya bila melebihi maxEdgePx
	dstImg := srcImg
	if w > maxEdgePx || h > maxEdgePx {
		var newW, newH int
		if w >= h {
			newW = maxEdgePx
			newH = int(math.Round(float64(h) * float64(maxEdgePx) / float64(w)))
		} else {
			newH = maxEdgePx
			newW = int(math.Round(float64(w) * float64(maxEdgePx) / float64(h)))
		}
		if newW < 1 {
			newW = 1
		}
		if newH < 1 {
			newH = 1
		}
		dstImg = resizeCatmullRom(srcImg, newW, newH)
		w, h = newW, newH
	}

	// 4. Re-encode bersih: pertahankan PNG hanya jika PNG & benar-benar transparan; selainnya JPEG Q86 tajam
	var outBuf bytes.Buffer
	if detectedMime == "image/png" && imageHasTransparency(dstImg) {
		enc := png.Encoder{CompressionLevel: png.BestCompression}
		if err := enc.Encode(&outBuf, dstImg); err != nil {
			return nil, "", "", 0, 0, fmt.Errorf("gagal mengompresi gambar PNG: %w", err)
		}
		return outBuf.Bytes(), "image/png", ".png", w, h, nil
	}

	// Konversi ke kanvas RGB solid putih bila ada channel alpha minimal sebelum encode JPEG Q86
	rgbImg := flattenToOpaqueRGBA(dstImg)
	if err := jpeg.Encode(&outBuf, rgbImg, &jpeg.Options{Quality: jpegQuality}); err != nil {
		return nil, "", "", 0, 0, fmt.Errorf("gagal mengompresi gambar JPEG: %w", err)
	}
	return outBuf.Bytes(), "image/jpeg", ".jpg", w, h, nil
}

func imageHasTransparency(img image.Image) bool {
	b := img.Bounds()
	// Sampling cepat seluruh piksel (untuk dimensi <=1600px sangat cepat <3ms)
	for y := b.Min.Y; y < b.Max.Y; y++ {
		for x := b.Min.X; x < b.Max.X; x++ {
			_, _, _, a := img.At(x, y).RGBA()
			if a < 0xFF00 {
				return true
			}
		}
	}
	return false
}

func flattenToOpaqueRGBA(src image.Image) *image.RGBA {
	b := src.Bounds()
	w, h := b.Dx(), b.Dy()
	dst := image.NewRGBA(image.Rect(0, 0, w, h))
	for y := 0; y < h; y++ {
		for x := 0; x < w; x++ {
			r, g, bl, a := src.At(b.Min.X+x, b.Min.Y+y).RGBA()
			if a == 0xFFFF {
				dst.SetRGBA(x, y, color.RGBA{
					R: uint8(r >> 8),
					G: uint8(g >> 8),
					B: uint8(bl >> 8),
					A: 255,
				})
			} else {
				// Alpha composite di atas latar putih
				alpha := float64(a) / 65535.0
				inv := 1.0 - alpha
				dst.SetRGBA(x, y, color.RGBA{
					R: clampByte(float64(r>>8) + 255.0*inv),
					G: clampByte(float64(g>>8) + 255.0*inv),
					B: clampByte(float64(bl>>8) + 255.0*inv),
					A: 255,
				})
			}
		}
	}
	return dst
}

// catmullRomWeight menghitung bobot kernel kubik Catmull-Rom (a = -0.5) untuk ketajaman tepi optimal.
func catmullRomWeight(t float64) float64 {
	x := math.Abs(t)
	if x <= 1.0 {
		return 1.5*x*x*x - 2.5*x*x + 1.0
	}
	if x < 2.0 {
		return -0.5*x*x*x + 2.5*x*x - 4.0*x + 2.0
	}
	return 0.0
}

func clampInt(v, lo, hi int) int {
	if v < lo {
		return lo
	}
	if v > hi {
		return hi
	}
	return v
}

func clampByte(v float64) uint8 {
	if v <= 0 {
		return 0
	}
	if v >= 255 {
		return 255
	}
	return uint8(math.Round(v))
}

// resizeCatmullRom melakukan resampling 2-pass separable Catmull-Rom (horizontal lalu vertikal)
// yang cepat dan menghasilkan foto tajam (anti-burik) tanpa dependensi eksternal.
func resizeCatmullRom(src image.Image, dstW, dstH int) *image.RGBA {
	sb := src.Bounds()
	srcW, srcH := sb.Dx(), sb.Dy()

	// Konversi sumber ke NRGBA contiguous untuk akses piksel cepat
	srcPix := image.NewNRGBA(image.Rect(0, 0, srcW, srcH))
	for y := 0; y < srcH; y++ {
		for x := 0; x < srcW; x++ {
			srcPix.Set(x, y, src.At(sb.Min.X+x, sb.Min.Y+y))
		}
	}

	// Pass 1: Horizontal (srcW x srcH -> dstW x srcH)
	tmp := image.NewNRGBA(image.Rect(0, 0, dstW, srcH))
	scaleX := float64(srcW) / float64(dstW)
	for x := 0; x < dstW; x++ {
		cx := (float64(x)+0.5)*scaleX - 0.5
		ix := int(math.Floor(cx))
		var weights [4]float64
		var xs [4]int
		var wSum float64
		for k := -1; k <= 2; k++ {
			w := catmullRomWeight(cx - float64(ix+k))
			weights[k+1] = w
			xs[k+1] = clampInt(ix+k, 0, srcW-1)
			wSum += w
		}
		if wSum == 0 {
			wSum = 1
		}
		for y := 0; y < srcH; y++ {
			var r, g, b, a float64
			rowOff := y * srcPix.Stride
			for i := 0; i < 4; i++ {
				off := rowOff + xs[i]*4
				w := weights[i]
				r += float64(srcPix.Pix[off]) * w
				g += float64(srcPix.Pix[off+1]) * w
				b += float64(srcPix.Pix[off+2]) * w
				a += float64(srcPix.Pix[off+3]) * w
			}
			dOff := y*tmp.Stride + x*4
			tmp.Pix[dOff] = clampByte(r / wSum)
			tmp.Pix[dOff+1] = clampByte(g / wSum)
			tmp.Pix[dOff+2] = clampByte(b / wSum)
			tmp.Pix[dOff+3] = clampByte(a / wSum)
		}
	}

	// Pass 2: Vertikal (dstW x srcH -> dstW x dstH)
	dst := image.NewRGBA(image.Rect(0, 0, dstW, dstH))
	scaleY := float64(srcH) / float64(dstH)
	for y := 0; y < dstH; y++ {
		cy := (float64(y)+0.5)*scaleY - 0.5
		iy := int(math.Floor(cy))
		var weights [4]float64
		var ys [4]int
		var wSum float64
		for k := -1; k <= 2; k++ {
			w := catmullRomWeight(cy - float64(iy+k))
			weights[k+1] = w
			ys[k+1] = clampInt(iy+k, 0, srcH-1)
			wSum += w
		}
		if wSum == 0 {
			wSum = 1
		}
		for x := 0; x < dstW; x++ {
			var r, g, b, a float64
			for i := 0; i < 4; i++ {
				off := ys[i]*tmp.Stride + x*4
				w := weights[i]
				r += float64(tmp.Pix[off]) * w
				g += float64(tmp.Pix[off+1]) * w
				b += float64(tmp.Pix[off+2]) * w
				a += float64(tmp.Pix[off+3]) * w
			}
			af := clampByte(a / wSum)
			dOff := y*dst.Stride + x*4
			// Premultiply untuk image.RGBA
			alphaScale := float64(af) / 255.0
			dst.Pix[dOff] = clampByte((r / wSum) * alphaScale)
			dst.Pix[dOff+1] = clampByte((g / wSum) * alphaScale)
			dst.Pix[dOff+2] = clampByte((b / wSum) * alphaScale)
			dst.Pix[dOff+3] = af
		}
	}
	return dst
}
