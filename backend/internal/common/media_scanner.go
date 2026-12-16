package common

import (
	"bytes"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"net"
	"os"
	"strings"
	"time"
)

var (
	// ErrMediaThreatDetected dikembalikan saat file terdeteksi mengandung malware, skrip berbahaya, atau polyglot.
	ErrMediaThreatDetected = errors.New("file ditolak oleh pemindai keamanan karena terdeteksi konten berbahaya")
	// ErrMediaScannerUnavailable dikembalikan saat CLAMAV_REQUIRED=true namun daemon ClamAV tidak dapat dijangkau.
	ErrMediaScannerUnavailable = errors.New("layanan pemindai antivirus tidak tersedia saat ini")
)

const clamAVDefaultTimeout = 5 * time.Second

// Pola EICAR disimpan terpotong & terbalik agar tidak memicu false-positive Windows Defender pada file kode sumber.
var eicarReversedChunks = []string{
	"$H+H*", "ILE!", "EST-F", "RUS-T", "NTIVI", "ARD-A", "STAND", "ICAR-",
	"7}$E", "7CC)", "4(P^)", `\PZX5`, "AP[4", "P%@", "X5O!",
}

func buildEicarSignature() []byte {
	var buf bytes.Buffer
	for i := len(eicarReversedChunks) - 1; i >= 0; i-- {
		buf.WriteString(eicarReversedChunks[i])
	}
	return buf.Bytes()
}

// Header magic bytes untuk file executable/skrip/arsip yang tidak pernah boleh menyamar sebagai foto.
var forbiddenFilePrefixes = []struct {
	label  string
	prefix []byte
}{
	{"windows_executable_mz", []byte{'M', 'Z'}},
	{"linux_elf_binary", []byte{0x7f, 'E', 'L', 'F'}},
	{"shell_shebang", []byte{'#', '!', '/'}},
	{"zip_or_office_archive", []byte{'P', 'K', 0x03, 0x04}},
	{"pdf_document", []byte("%PDF-")},
	{"macho_binary_be", []byte{0xfe, 0xed, 0xfa, 0xce}},
	{"macho_binary_64", []byte{0xfe, 0xed, 0xfa, 0xcf}},
	{"macho_fat_binary", []byte{0xca, 0xfe, 0xba, 0xbe}},
}

// Pola teks berbahaya (case-insensitive) yang sering disisipkan pada file polyglot/SVG/web shell.
var maliciousEmbeddedSignatures = [][]byte{
	[]byte("<script"),
	[]byte("</script"),
	[]byte("<?php"),
	[]byte("<?="),
	[]byte("<svg"),
	[]byte("<iframe"),
	[]byte("<object"),
	[]byte("<embed"),
	[]byte("javascript:"),
	[]byte("vbscript:"),
	[]byte("onerror="),
	[]byte("onload="),
	[]byte("eval("),
	[]byte("base64_decode("),
}

// ScanUploadedFile menjalankan pemindaian keamanan 3 lapis terhadap seluruh byte file yang diunggah:
// 1) Deteksi signature antivirus standar (EICAR) & header program/arsip berbahaya menyamar
// 2) Deteksi kode berbahaya/polyglot tersisip (HTML/JS/SVG/PHP)
// 3) Pemindaian antivirus ClamAV opsional via protokol TCP INSTREAM bila env CLAMAV_ADDR diset.
func ScanUploadedFile(rawBytes []byte) error {
	if len(rawBytes) == 0 {
		return ErrMediaEmpty
	}

	// 1. Cek signature uji antivirus standar EICAR
	if bytes.Contains(rawBytes, buildEicarSignature()) {
		return fmt.Errorf("%w (EICAR signature terdeteksi)", ErrMediaThreatDetected)
	}

	// 2. Cek header file executable / skrip / arsip yang menyamar sebagai gambar
	for _, item := range forbiddenFilePrefixes {
		if len(rawBytes) >= len(item.prefix) && bytes.HasPrefix(rawBytes, item.prefix) {
			return fmt.Errorf("%w (tipe file terlarang: %s)", ErrMediaThreatDetected, item.label)
		}
	}

	// 3. Cek potongan kode berbahaya / polyglot tersisip di dalam file (case-insensitive)
	lowered := bytes.ToLower(rawBytes)
	for _, sig := range maliciousEmbeddedSignatures {
		if bytes.Contains(lowered, sig) {
			return fmt.Errorf("%w (pola skrip terlarang terdeteksi)", ErrMediaThreatDetected)
		}
	}

	// 4. Integrasi opsional antivirus ClamAV (aktif otomatis bila CLAMAV_ADDR diisi di server produksi)
	clamAddr := strings.TrimSpace(os.Getenv("CLAMAV_ADDR"))
	if clamAddr != "" {
		if err := scanWithClamAV(clamAddr, rawBytes, clamAVDefaultTimeout); err != nil {
			if errors.Is(err, ErrMediaThreatDetected) {
				return err
			}
			// Mode fail-closed hanya jika CLAMAV_REQUIRED=true di produksi
			if strings.EqualFold(strings.TrimSpace(os.Getenv("CLAMAV_REQUIRED")), "true") {
				return fmt.Errorf("%w: %v", ErrMediaScannerUnavailable, err)
			}
		}
	}

	return nil
}

// ValidateWebPStructure memverifikasi integritas kontainer RIFF/WEBP secara ketat:
// - Menolak header korup atau chunk non-standar
// - Menolak trailing bytes / payload tempelan di belakang akhir kontainer RIFF (anti-polyglot)
// - Memeriksa batas resolusi (maksimal 6000x6000 piksel / 25 MP) untuk mencegah decompression bomb.
func ValidateWebPStructure(rawBytes []byte) error {
	if len(rawBytes) < 20 {
		return fmt.Errorf("%w: ukuran file WebP terlalu pendek", ErrMediaUnsupportedType)
	}
	if string(rawBytes[0:4]) != "RIFF" || string(rawBytes[8:12]) != "WEBP" {
		return fmt.Errorf("%w: header RIFF/WEBP tidak valid", ErrMediaUnsupportedType)
	}

	riffSize := binary.LittleEndian.Uint32(rawBytes[4:8])
	expectedTotal := int64(riffSize) + 8
	actualTotal := int64(len(rawBytes))

	if expectedTotal < 20 || actualTotal < expectedTotal {
		return fmt.Errorf("%w: file WebP terpotong atau tidak lengkap", ErrMediaUnsupportedType)
	}
	// Toleransi maksimal 1 byte padding genap standar RIFF; lebih dari itu berarti ada payload tempelan
	if actualTotal > expectedTotal+1 {
		return fmt.Errorf("%w (terdeteksi data tambahan/polyglot di akhir file WebP)", ErrMediaThreatDetected)
	}

	chunkType := string(rawBytes[12:16])
	switch chunkType {
	case "VP8X":
		if len(rawBytes) < 30 {
			return fmt.Errorf("%w: header VP8X WebP tidak lengkap", ErrMediaUnsupportedType)
		}
		w := int(uint32(rawBytes[24])|uint32(rawBytes[25])<<8|uint32(rawBytes[26])<<16) + 1
		h := int(uint32(rawBytes[27])|uint32(rawBytes[28])<<8|uint32(rawBytes[29])<<16) + 1
		if err := validateDimensionsBounds(w, h); err != nil {
			return err
		}
	case "VP8 ":
		if len(rawBytes) < 30 || rawBytes[23] != 0x9d || rawBytes[24] != 0x01 || rawBytes[25] != 0x2a {
			return fmt.Errorf("%w: header VP8 WebP tidak valid", ErrMediaUnsupportedType)
		}
		w := int(binary.LittleEndian.Uint16(rawBytes[26:28]) & 0x3fff)
		h := int(binary.LittleEndian.Uint16(rawBytes[28:30]) & 0x3fff)
		if err := validateDimensionsBounds(w, h); err != nil {
			return err
		}
	case "VP8L":
		if len(rawBytes) < 25 || rawBytes[20] != 0x2f {
			return fmt.Errorf("%w: header VP8L WebP tidak valid", ErrMediaUnsupportedType)
		}
		bits := binary.LittleEndian.Uint32(rawBytes[21:25])
		w := int(bits&0x3fff) + 1
		h := int((bits>>14)&0x3fff) + 1
		if err := validateDimensionsBounds(w, h); err != nil {
			return err
		}
	default:
		return fmt.Errorf("%w: chunk WebP tidak dikenali (%s)", ErrMediaUnsupportedType, chunkType)
	}

	return nil
}

func validateDimensionsBounds(w, h int) error {
	if w <= 0 || h <= 0 ||
		w > MaxPhotoDimensionPx || h > MaxPhotoDimensionPx ||
		int64(w)*int64(h) > MaxPhotoTotalPixels {
		return ErrMediaDecompressionBmb
	}
	return nil
}

// scanWithClamAV mengirim byte file ke daemon ClamAV (clamd) melalui protokol TCP zINSTREAM.
func scanWithClamAV(addr string, data []byte, timeout time.Duration) error {
	if timeout <= 0 {
		timeout = clamAVDefaultTimeout
	}
	conn, err := net.DialTimeout("tcp", addr, timeout)
	if err != nil {
		return fmt.Errorf("gagal terhubung ke ClamAV (%s): %w", addr, err)
	}
	defer conn.Close()
	_ = conn.SetDeadline(time.Now().Add(timeout))

	if _, err := conn.Write([]byte("zINSTREAM\x00")); err != nil {
		return fmt.Errorf("gagal memulai stream ClamAV: %w", err)
	}

	const chunkSize = 64 * 1024
	var lenBuf [4]byte
	for offset := 0; offset < len(data); offset += chunkSize {
		end := offset + chunkSize
		if end > len(data) {
			end = len(data)
		}
		chunk := data[offset:end]
		binary.BigEndian.PutUint32(lenBuf[:], uint32(len(chunk)))
		if _, err := conn.Write(lenBuf[:]); err != nil {
			return fmt.Errorf("gagal mengirim header chunk ke ClamAV: %w", err)
		}
		if _, err := conn.Write(chunk); err != nil {
			return fmt.Errorf("gagal mengirim payload ke ClamAV: %w", err)
		}
	}

	// Terminator 0-length menandai akhir stream
	binary.BigEndian.PutUint32(lenBuf[:], 0)
	if _, err := conn.Write(lenBuf[:]); err != nil {
		return fmt.Errorf("gagal menutup stream ClamAV: %w", err)
	}

	respBytes, err := io.ReadAll(io.LimitReader(conn, 1024))
	if err != nil {
		return fmt.Errorf("gagal membaca hasil pemindaian ClamAV: %w", err)
	}
	reply := strings.TrimSpace(strings.TrimRight(string(respBytes), "\x00"))
	upper := strings.ToUpper(reply)
	if strings.Contains(upper, "FOUND") {
		return fmt.Errorf("%w (ClamAV: %s)", ErrMediaThreatDetected, reply)
	}
	if !strings.HasSuffix(upper, "OK") {
		return fmt.Errorf("respons ClamAV tidak terduga: %s", reply)
	}
	return nil
}
