package push

import (
	"bytes"
	"context"
	"crypto"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"encoding/json"
	"encoding/pem"
	"errors"
	"fmt"
	"io"
	"log"
	"net/http"
	"net/url"
	"os"
	"strings"
	"sync"
	"time"
)

const (
	defaultFCMTokenURI         = "https://oauth2.googleapis.com/token"
	defaultFCMEndpointTemplate = "https://fcm.googleapis.com/v1/projects/%s/messages:send"
	fcmMessagingScope          = "https://www.googleapis.com/auth/firebase.messaging"
	fcmAndroidChannelID        = "wisgo_new_destinations"
	maxFCMPayloadBytes         = 4096
	fcmTokenRefreshMargin      = 5 * time.Minute
	maxFCMResponseBytes        = 64 * 1024
)

// ErrUnregisteredToken menandakan token FCM perangkat sudah tidak terdaftar atau tidak valid
var ErrUnregisteredToken = errors.New("fcm token tidak terdaftar atau tidak valid")

type serviceAccountCredentials struct {
	ProjectID   string `json:"project_id"`
	ClientEmail string `json:"client_email"`
	PrivateKey  string `json:"private_key"`
	TokenURI    string `json:"token_uri"`
}

type fcmEnvelope struct {
	Message fcmMessage `json:"message"`
}

type fcmMessage struct {
	Token        string            `json:"token"`
	Notification *fcmNotification  `json:"notification,omitempty"`
	Data         map[string]string `json:"data,omitempty"`
	Android      *fcmAndroidConfig `json:"android,omitempty"`
}

type fcmNotification struct {
	Title string `json:"title"`
	Body  string `json:"body"`
}

type fcmAndroidConfig struct {
	Priority     string                  `json:"priority"`
	Notification *fcmAndroidNotification `json:"notification,omitempty"`
}

type fcmAndroidNotification struct {
	ChannelID string `json:"channel_id"`
}

// FCMClient adalah klien FCM HTTP v1 berbasis Go stdlib tanpa dependensi eksternal
type FCMClient struct {
	projectID        string
	clientEmail      string
	privateKey       *rsa.PrivateKey
	tokenURL         string
	endpointTemplate string
	httpClient       *http.Client
	configured       bool

	mu          sync.Mutex
	accessToken string
	tokenExpiry time.Time
}

var _ PushSender = (*FCMClient)(nil)

// NewFCMClient membangun klien FCM HTTP v1 dari JSON string atau path file service account.
// Jika kredensial kosong atau tidak valid, klien tetap dibuat dalam mode non-aktif (IsConfigured() == false).
func NewFCMClient(credentialsJSON, credentialsFile string, httpClient *http.Client) *FCMClient {
	if httpClient == nil {
		httpClient = &http.Client{Timeout: 10 * time.Second}
	}

	client := &FCMClient{
		tokenURL:         defaultFCMTokenURI,
		endpointTemplate: defaultFCMEndpointTemplate,
		httpClient:       httpClient,
	}

	var raw []byte
	switch {
	case strings.TrimSpace(credentialsJSON) != "":
		raw = []byte(strings.TrimSpace(credentialsJSON))
	case strings.TrimSpace(credentialsFile) != "":
		filePath := strings.TrimSpace(credentialsFile)
		data, err := os.ReadFile(filePath)
		if err != nil {
			log.Printf("[Push WARN] Gagal membaca FCM_CREDENTIALS_FILE (%s): %v; push dinonaktifkan", filePath, err)
			return client
		}
		raw = data
	default:
		log.Printf("[Push WARN] FCM_CREDENTIALS_JSON dan FCM_CREDENTIALS_FILE belum diset; push dinonaktifkan")
		return client
	}

	var creds serviceAccountCredentials
	if err := json.Unmarshal(raw, &creds); err != nil {
		log.Printf("[Push WARN] Gagal parse JSON kredensial FCM: %v; push dinonaktifkan", err)
		return client
	}

	projectID := strings.TrimSpace(creds.ProjectID)
	clientEmail := strings.TrimSpace(creds.ClientEmail)
	privateKeyPEM := strings.TrimSpace(creds.PrivateKey)
	if projectID == "" || clientEmail == "" || privateKeyPEM == "" {
		log.Printf("[Push WARN] Kredensial FCM tidak lengkap (project_id/client_email/private_key kosong); push dinonaktifkan")
		return client
	}

	privateKey, err := parseRSAPrivateKey(privateKeyPEM)
	if err != nil {
		log.Printf("[Push WARN] Gagal parse private_key RSA FCM: %v; push dinonaktifkan", err)
		return client
	}

	client.projectID = projectID
	client.clientEmail = clientEmail
	client.privateKey = privateKey
	if uri := strings.TrimSpace(creds.TokenURI); uri != "" {
		client.tokenURL = uri
	}
	client.configured = true
	return client
}

func parseRSAPrivateKey(rawPEM string) (*rsa.PrivateKey, error) {
	normalized := strings.ReplaceAll(rawPEM, `\n`, "\n")
	block, _ := pem.Decode([]byte(normalized))
	if block == nil {
		return nil, errors.New("blok PEM private key tidak ditemukan")
	}

	if key, err := x509.ParsePKCS8PrivateKey(block.Bytes); err == nil {
		rsaKey, ok := key.(*rsa.PrivateKey)
		if !ok {
			return nil, errors.New("private key PKCS#8 bukan RSA")
		}
		return rsaKey, nil
	}

	rsaKey, err := x509.ParsePKCS1PrivateKey(block.Bytes)
	if err != nil {
		return nil, fmt.Errorf("private key bukan PKCS#8 atau PKCS#1 RSA yang valid: %w", err)
	}
	return rsaKey, nil
}

// IsConfigured mengembalikan true jika kredensial service account FCM valid dan siap mengirim
func (c *FCMClient) IsConfigured() bool {
	return c != nil && c.configured
}

func (c *FCMClient) signJWT(now time.Time) (string, error) {
	headerBytes, err := json.Marshal(map[string]string{
		"alg": "RS256",
		"typ": "JWT",
	})
	if err != nil {
		return "", err
	}

	claimsBytes, err := json.Marshal(map[string]interface{}{
		"iss":   c.clientEmail,
		"scope": fcmMessagingScope,
		"aud":   c.tokenURL,
		"iat":   now.Unix(),
		"exp":   now.Add(time.Hour).Unix(),
	})
	if err != nil {
		return "", err
	}

	encodedHeader := base64.RawURLEncoding.EncodeToString(headerBytes)
	encodedClaims := base64.RawURLEncoding.EncodeToString(claimsBytes)
	signingInput := encodedHeader + "." + encodedClaims

	digest := sha256.Sum256([]byte(signingInput))
	signature, err := rsa.SignPKCS1v15(rand.Reader, c.privateKey, crypto.SHA256, digest[:])
	if err != nil {
		return "", fmt.Errorf("gagal menandatangani JWT RS256: %w", err)
	}

	return signingInput + "." + base64.RawURLEncoding.EncodeToString(signature), nil
}

func (c *FCMClient) getAccessToken(ctx context.Context) (string, error) {
	c.mu.Lock()
	defer c.mu.Unlock()

	now := time.Now()
	if c.accessToken != "" && now.Add(fcmTokenRefreshMargin).Before(c.tokenExpiry) {
		return c.accessToken, nil
	}

	assertion, err := c.signJWT(now)
	if err != nil {
		return "", err
	}

	form := url.Values{}
	form.Set("grant_type", "urn:ietf:params:oauth:grant-type:jwt-bearer")
	form.Set("assertion", assertion)

	req, err := http.NewRequestWithContext(ctx, http.MethodPost, c.tokenURL, strings.NewReader(form.Encode()))
	if err != nil {
		return "", fmt.Errorf("gagal membuat request OAuth2 token: %w", err)
	}
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")

	resp, err := c.httpClient.Do(req)
	if err != nil {
		return "", fmt.Errorf("gagal menukar JWT ke OAuth2 access token: %w", err)
	}
	defer resp.Body.Close()

	respBody, err := io.ReadAll(io.LimitReader(resp.Body, maxFCMResponseBytes))
	if err != nil {
		return "", fmt.Errorf("gagal membaca respons OAuth2 token: %w", err)
	}
	if resp.StatusCode != http.StatusOK {
		return "", fmt.Errorf("oauth2 token endpoint HTTP %d: %s", resp.StatusCode, strings.TrimSpace(string(respBody)))
	}

	var tokenResp struct {
		AccessToken string `json:"access_token"`
		ExpiresIn   int    `json:"expires_in"`
	}
	if err := json.Unmarshal(respBody, &tokenResp); err != nil {
		return "", fmt.Errorf("gagal decode respons OAuth2 token: %w", err)
	}
	if strings.TrimSpace(tokenResp.AccessToken) == "" {
		return "", errors.New("oauth2 token response tidak memiliki access_token")
	}

	expiresIn := tokenResp.ExpiresIn
	if expiresIn <= 0 {
		expiresIn = 3600
	}

	c.accessToken = tokenResp.AccessToken
	c.tokenExpiry = now.Add(time.Duration(expiresIn) * time.Second)
	return c.accessToken, nil
}

func (c *FCMClient) clearAccessToken(token string) {
	c.mu.Lock()
	if c.accessToken == token {
		c.accessToken = ""
		c.tokenExpiry = time.Time{}
	}
	c.mu.Unlock()
}

func isUnregisteredFCMResponse(statusCode int, body []byte) bool {
	if statusCode == http.StatusNotFound {
		return true
	}
	upper := strings.ToUpper(string(body))
	if strings.Contains(upper, "UNREGISTERED") {
		return true
	}
	if statusCode == http.StatusBadRequest && strings.Contains(upper, "INVALID_ARGUMENT") {
		return true
	}
	return false
}

// Send mengirim satu pesan notifikasi ke FCM HTTP v1 API
func (c *FCMClient) Send(ctx context.Context, msg PushMessage) error {
	if !c.IsConfigured() {
		return errors.New("fcm client belum dikonfigurasi")
	}
	if ctx == nil {
		ctx = context.Background()
	}

	token := strings.TrimSpace(msg.Token)
	if token == "" {
		return fmt.Errorf("%w: token perangkat kosong", ErrUnregisteredToken)
	}

	envelope := fcmEnvelope{
		Message: fcmMessage{
			Token: token,
			Notification: &fcmNotification{
				Title: msg.Title,
				Body:  msg.Body,
			},
			Data: msg.Data,
			Android: &fcmAndroidConfig{
				Priority: "HIGH",
				Notification: &fcmAndroidNotification{
					ChannelID: fcmAndroidChannelID,
				},
			},
		},
	}

	payload, err := json.Marshal(envelope)
	if err != nil {
		return fmt.Errorf("gagal marshal payload FCM: %w", err)
	}
	if len(payload) >= maxFCMPayloadBytes {
		return fmt.Errorf("payload FCM melebihi batas %d byte (%d byte)", maxFCMPayloadBytes, len(payload))
	}

	accessToken, err := c.getAccessToken(ctx)
	if err != nil {
		return err
	}

	endpoint := c.endpointTemplate
	if strings.Contains(endpoint, "%s") {
		endpoint = fmt.Sprintf(endpoint, c.projectID)
	}

	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(payload))
	if err != nil {
		return fmt.Errorf("gagal membuat request FCM HTTP v1: %w", err)
	}
	req.Header.Set("Authorization", "Bearer "+accessToken)
	req.Header.Set("Content-Type", "application/json; charset=utf-8")

	resp, err := c.httpClient.Do(req)
	if err != nil {
		return fmt.Errorf("gagal mengirim request ke FCM HTTP v1: %w", err)
	}
	defer resp.Body.Close()

	respBody, err := io.ReadAll(io.LimitReader(resp.Body, maxFCMResponseBytes))
	if err != nil {
		return fmt.Errorf("gagal membaca respons FCM HTTP v1: %w", err)
	}

	if resp.StatusCode >= 200 && resp.StatusCode < 300 {
		return nil
	}
	if resp.StatusCode == http.StatusUnauthorized {
		c.clearAccessToken(accessToken)
	}
	if isUnregisteredFCMResponse(resp.StatusCode, respBody) {
		return fmt.Errorf("%w (HTTP %d): %s", ErrUnregisteredToken, resp.StatusCode, strings.TrimSpace(string(respBody)))
	}

	return fmt.Errorf("fcm HTTP %d: %s", resp.StatusCode, strings.TrimSpace(string(respBody)))
}
