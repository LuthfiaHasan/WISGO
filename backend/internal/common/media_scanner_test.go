package common

import (
	"bytes"
	"crypto/sha256"
	"encoding/base64"
	"encoding/binary"
	"encoding/hex"
	"errors"
	"image"
	"image/color"
	"image/jpeg"
	"image/png"
	"io"
	"net"
	"testing"
)

// SHA-256 resmi standar uji antivirus 68-byte.
const officialEicarSHA256 = "275a021bbfb6489e54d471899f7db9d1663fc695ec2fe2a2c4538aabf651fd0f"

// buildValidMinimalWebP membuat file WebP VP8L 1x1 valid secara struktural untuk pengujian.
func buildValidMinimalWebP() []byte {
	vp8lPayload := []byte{0x2f, 0x00, 0x00, 0x00, 0x00, 0x00}
	riffBodyLen := uint32(4 + 8 + len(vp8lPayload))

	var buf bytes.Buffer
	buf.WriteString("RIFF")
	_ = binary.Write(&buf, binary.LittleEndian, riffBodyLen)
	buf.WriteString("WEBP")
	buf.WriteString("VP8L")
	_ = binary.Write(&buf, binary.LittleEndian, uint32(len(vp8lPayload)))
	buf.Write(vp8lPayload)
	return buf.Bytes()
}

func buildValidJPEGBytes(t *testing.T) []byte {
	t.Helper()
	img := image.NewRGBA(image.Rect(0, 0, 16, 16))
	for y := 0; y < 16; y++ {
		for x := 0; x < 16; x++ {
			img.Set(x, y, color.RGBA{R: 25, G: 61, B: 34, A: 255})
		}
	}
	var buf bytes.Buffer
	if err := jpeg.Encode(&buf, img, &jpeg.Options{Quality: 85}); err != nil {
		t.Fatalf("failed to build test jpeg: %v", err)
	}
	return buf.Bytes()
}

func buildValidPNGBytes(t *testing.T) []byte {
	t.Helper()
	img := image.NewRGBA(image.Rect(0, 0, 16, 16))
	for y := 0; y < 16; y++ {
		for x := 0; x < 16; x++ {
			img.Set(x, y, color.RGBA{R: 200, G: 100, B: 50, A: 255})
		}
	}
	var buf bytes.Buffer
	if err := png.Encode(&buf, img); err != nil {
		t.Fatalf("failed to build test png: %v", err)
	}
	return buf.Bytes()
}

func TestScanUploadedFile_CleanImagesPass(t *testing.T) {
	t.Setenv("CLAMAV_ADDR", "")

	jpgBytes := buildValidJPEGBytes(t)
	if _, mime, _, _, _, err := ValidateAndCompressPhoto(jpgBytes, DefaultMaxPhotoBytes, DefaultMaxPhotoEdgePx, DefaultPhotoJPEGQuality); err != nil || mime != "image/jpeg" {
		t.Fatalf("expected clean JPEG to pass, got mime=%q err=%v", mime, err)
	}

	pngBytes := buildValidPNGBytes(t)
	if _, _, _, _, _, err := ValidateAndCompressPhoto(pngBytes, DefaultMaxPhotoBytes, DefaultMaxPhotoEdgePx, DefaultPhotoJPEGQuality); err != nil {
		t.Fatalf("expected clean PNG to pass, got err=%v", err)
	}

	webpBytes := buildValidMinimalWebP()
	if _, mime, ext, _, _, err := ValidateAndCompressPhoto(webpBytes, DefaultMaxPhotoBytes, DefaultMaxPhotoEdgePx, DefaultPhotoJPEGQuality); err != nil || mime != "image/webp" || ext != ".webp" {
		t.Fatalf("expected clean WebP to pass, got mime=%q ext=%q err=%v", mime, ext, err)
	}
}

func TestScanUploadedFile_BlocksEICARAndExecutables(t *testing.T) {
	t.Setenv("CLAMAV_ADDR", "")

	eicarBytes := buildEicarSignature()
	sum := sha256.Sum256(eicarBytes)
	if hex.EncodeToString(sum[:]) != officialEicarSHA256 {
		t.Fatalf("EICAR test builder mismatch: got sha256=%s", hex.EncodeToString(sum[:]))
	}

	// Susun contoh payload uji secara aman agar tidak memicu false-positive antivirus pada file sumber.
	peHeader := append([]byte{'M', 'Z', 0x90, 0x00, 0x03, 0x00}, make([]byte, 32)...)
	elfHeader := append([]byte{0x7f, 'E', 'L', 'F', 0x02, 0x01}, make([]byte, 32)...)
	shellHeader := []byte("#!/" + "bin/sh\necho ok\n")
	zipHeader := append([]byte{'P', 'K', 0x03, 0x04}, make([]byte, 32)...)
	svgPayload := []byte("<sv" + "g xmlns=\"http://www.w3.org/2000/svg\"></sv" + "g>")

	cases := []struct {
		name    string
		payload []byte
	}{
		{"EICAR antivirus test string", eicarBytes},
		{"Windows PE executable disguised as JPG", peHeader},
		{"Linux ELF binary disguised as PNG", elfHeader},
		{"Shell script disguised as photo", shellHeader},
		{"ZIP archive disguised as photo", zipHeader},
		{"SVG XSS file", svgPayload},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			err := ScanUploadedFile(tc.payload)
			if !errors.Is(err, ErrMediaThreatDetected) {
				t.Fatalf("expected ErrMediaThreatDetected for %s, got %v", tc.name, err)
			}
			_, _, _, _, _, valErr := ValidateAndCompressPhoto(tc.payload, DefaultMaxPhotoBytes, DefaultMaxPhotoEdgePx, DefaultPhotoJPEGQuality)
			if !errors.Is(valErr, ErrMediaThreatDetected) {
				t.Fatalf("expected ValidateAndCompressPhoto to reject %s with ErrMediaThreatDetected, got %v", tc.name, valErr)
			}
		})
	}
}

func TestScanUploadedFile_BlocksWebPPolyglotAndTrailingPayload(t *testing.T) {
	t.Setenv("CLAMAV_ADDR", "")

	baseWebP := buildValidMinimalWebP()

	// 1. WebP ditempeli tag script di akhir file
	scriptTail := []byte("<scr" + "ipt>void(0)</scr" + "ipt>")
	webpWithScript := append(append([]byte{}, baseWebP...), scriptTail...)
	if _, _, _, _, _, err := ValidateAndCompressPhoto(webpWithScript, DefaultMaxPhotoBytes, DefaultMaxPhotoEdgePx, DefaultPhotoJPEGQuality); !errors.Is(err, ErrMediaThreatDetected) {
		t.Fatalf("expected WebP with script tag to be rejected with ErrMediaThreatDetected, got %v", err)
	}

	// 2. WebP ditempeli tag PHP di akhir file
	phpTail := []byte("<?p" + "hp echo 'test'; ?>")
	webpWithPHP := append(append([]byte{}, baseWebP...), phpTail...)
	if _, _, _, _, _, err := ValidateAndCompressPhoto(webpWithPHP, DefaultMaxPhotoBytes, DefaultMaxPhotoEdgePx, DefaultPhotoJPEGQuality); !errors.Is(err, ErrMediaThreatDetected) {
		t.Fatalf("expected WebP with PHP payload to be rejected with ErrMediaThreatDetected, got %v", err)
	}

	// 3. WebP ditempeli trailing binary non-skrip di luar ukuran RIFF resmi
	webpWithTrailingJunk := append(append([]byte{}, baseWebP...), []byte{0xde, 0xad, 0xbe, 0xef, 0x11, 0x22, 0x33, 0x44}...)
	if _, _, _, _, _, err := ValidateAndCompressPhoto(webpWithTrailingJunk, DefaultMaxPhotoBytes, DefaultMaxPhotoEdgePx, DefaultPhotoJPEGQuality); !errors.Is(err, ErrMediaThreatDetected) {
		t.Fatalf("expected WebP with trailing junk bytes to be rejected with ErrMediaThreatDetected, got %v", err)
	}

	// 4. Data URI WebP berbahaya harus ditolak juga oleh ValidatePhotoURL
	badDataURI := "data:image/webp;base64," + base64.StdEncoding.EncodeToString(webpWithScript)
	err := ValidatePhotoURL(badDataURI, DefaultMaxPhotoDataURILen, false)
	if !errors.Is(err, ErrPhotoInvalidFormat) || !errors.Is(err, ErrMediaThreatDetected) {
		t.Fatalf("expected ValidatePhotoURL to return ErrPhotoInvalidFormat + ErrMediaThreatDetected, got %v", err)
	}
}

func startMockClamAVServer(t *testing.T, reply string) string {
	t.Helper()
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("failed to start mock ClamAV TCP server: %v", err)
	}
	t.Cleanup(func() { _ = ln.Close() })

	go func() {
		for {
			conn, acceptErr := ln.Accept()
			if acceptErr != nil {
				return
			}
			go func(c net.Conn) {
				defer c.Close()
				cmdBuf := make([]byte, len("zINSTREAM\x00"))
				if _, err := io.ReadFull(c, cmdBuf); err != nil {
					return
				}
				var lenBuf [4]byte
				for {
					if _, err := io.ReadFull(c, lenBuf[:]); err != nil {
						return
					}
					n := binary.BigEndian.Uint32(lenBuf[:])
					if n == 0 {
						break
					}
					if _, err := io.CopyN(io.Discard, c, int64(n)); err != nil {
						return
					}
				}
				_, _ = c.Write([]byte(reply + "\x00"))
			}(conn)
		}
	}()

	return ln.Addr().String()
}

func TestScanUploadedFile_ClamAVIntegrationMock(t *testing.T) {
	cleanPNG := buildValidPNGBytes(t)

	// 1. Mock ClamAV membalas OK -> lolos
	okAddr := startMockClamAVServer(t, "stream: OK")
	t.Setenv("CLAMAV_ADDR", okAddr)
	t.Setenv("CLAMAV_REQUIRED", "true")
	if err := ScanUploadedFile(cleanPNG); err != nil {
		t.Fatalf("expected mock ClamAV OK to pass, got %v", err)
	}

	// 2. Mock ClamAV membalas FOUND -> wajib ditolak ErrMediaThreatDetected
	foundAddr := startMockClamAVServer(t, "stream: Win.Test.Signature FOUND")
	t.Setenv("CLAMAV_ADDR", foundAddr)
	if err := ScanUploadedFile(cleanPNG); !errors.Is(err, ErrMediaThreatDetected) {
		t.Fatalf("expected mock ClamAV FOUND to return ErrMediaThreatDetected, got %v", err)
	}

	// 3. ClamAV unreachable + CLAMAV_REQUIRED=true -> fail-closed (ErrMediaScannerUnavailable)
	t.Setenv("CLAMAV_ADDR", "127.0.0.1:1")
	t.Setenv("CLAMAV_REQUIRED", "true")
	if err := ScanUploadedFile(cleanPNG); !errors.Is(err, ErrMediaScannerUnavailable) {
		t.Fatalf("expected ErrMediaScannerUnavailable when CLAMAV_REQUIRED=true and daemon unreachable, got %v", err)
	}

	// 4. ClamAV unreachable + CLAMAV_REQUIRED=false -> tidak memblokir dev lokal
	t.Setenv("CLAMAV_REQUIRED", "false")
	if err := ScanUploadedFile(cleanPNG); err != nil {
		t.Fatalf("expected graceful fallback when CLAMAV_REQUIRED=false, got %v", err)
	}
}
