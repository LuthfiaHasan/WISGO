package common

import (
	"errors"
	"net/url"
	"regexp"
	"strings"
	"unicode"
)

var (
	reScriptBlock = regexp.MustCompile(`(?is)<(script|style|iframe|object|embed)[^>]*>.*?</(script|style|iframe|object|embed)>`)
	reHTMLTags    = regexp.MustCompile(`(?s)<[^>]*>`)
	reMultiSpace  = regexp.MustCompile(`[ \t]{2,}`)

	ErrUnsafeURL = errors.New("URL media tidak valid atau menggunakan skema yang tidak diizinkan")
)

// SanitizePlainText membersihkan teks input pengguna dari tag HTML/script berbahaya (Anti-XSS),
// menghapus karakter kontrol tersembunyi, serta membatasi panjang maksimum rune.
func SanitizePlainText(input string, maxRunes int) string {
	s := strings.TrimSpace(input)
	if s == "" {
		return ""
	}
	// Hapus blok berbahaya beserta isinya terlebih dahulu
	s = reScriptBlock.ReplaceAllString(s, " ")
	// Hapus seluruh tag HTML tersisa
	s = reHTMLTags.ReplaceAllString(s, "")
	// Hapus karakter kontrol berbahaya selain newline & tab
	var b strings.Builder
	b.Grow(len(s))
	for _, r := range s {
		if r == '\n' || r == '\t' || (!unicode.IsControl(r) && r != '\u202e') {
			b.WriteRune(r)
		}
	}
	cleaned := strings.TrimSpace(reMultiSpace.ReplaceAllString(b.String(), " "))
	if maxRunes > 0 {
		runes := []rune(cleaned)
		if len(runes) > maxRunes {
			cleaned = strings.TrimSpace(string(runes[:maxRunes]))
		}
	}
	return cleaned
}

// ValidateSafeMediaURL memverifikasi bahwa URL media/tautan hanya memakai skema aman
// (http, https, atau path relatif lokal berawalan tunggal '/'), dan menolak javascript:/data:/protocol-relative //.
func ValidateSafeMediaURL(raw string) error {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return nil
	}
	if strings.ContainsAny(trimmed, "<>\"'\r\n\t ") {
		return ErrUnsafeURL
	}
	// Tolak protocol-relative URL (//evil.com) dan path traversal (..)
	if strings.HasPrefix(trimmed, "//") || strings.Contains(trimmed, "..") {
		return ErrUnsafeURL
	}
	if strings.HasPrefix(trimmed, "/") {
		return nil
	}
	parsed, err := url.Parse(trimmed)
	if err != nil {
		return ErrUnsafeURL
	}
	scheme := strings.ToLower(parsed.Scheme)
	if scheme != "http" && scheme != "https" {
		return ErrUnsafeURL
	}
	if parsed.Host == "" {
		return ErrUnsafeURL
	}
	return nil
}

// EscapeLikePattern mengamankan wildcard LIKE PostgreSQL (%, _, \) agar input pencarian tidak
// dapat disalahgunakan untuk wildcard injection / DoS pada query LIKE ... ESCAPE '\'.
func EscapeLikePattern(input string) string {
	s := strings.TrimSpace(input)
	if s == "" {
		return ""
	}
	s = strings.ReplaceAll(s, `\`, `\\`)
	s = strings.ReplaceAll(s, `%`, `\%`)
	s = strings.ReplaceAll(s, `_`, `\_`)
	return s
}
