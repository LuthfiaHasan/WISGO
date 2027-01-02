package main

import (
	"context"
	"errors"
	"fmt"
	"io"
	"log"
	"net"
	"net/http"
	"os"
	"os/signal"
	"strings"
	"syscall"
	"time"

	"github.com/gin-gonic/gin"

	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/LuthfiaHasan/WISGO/backend/internal/config"
	"github.com/LuthfiaHasan/WISGO/backend/internal/database"
	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/analytics"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/auth"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/community"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/culture_ranking"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/destination"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/gamification"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/pungli"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/push"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/reviews"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/scenes360"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/spatial"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/system_core"
)

// setupRouter menginisialisasi router Gin dengan seluruh modul Clean 3-Layer Architecture (BE-1 & BE-2)
func setupRouter(cfg *config.Config) *gin.Engine {
	isProd := strings.EqualFold(strings.TrimSpace(cfg.Environment), "production")
	var r *gin.Engine
	if isProd {
		gin.SetMode(gin.ReleaseMode)
		r = gin.New()
		r.Use(gin.CustomRecoveryWithWriter(io.Discard, func(c *gin.Context, recovered interface{}) {
			common.LogAndRespondInternalError(
				c,
				"Terjadi gangguan sementara pada server. Silakan coba beberapa saat lagi.",
				fmt.Errorf("panic recovered: %v", recovered),
			)
		}))
	} else {
		r = gin.Default()
	}
	// Hanya percayai header proxy (X-Forwarded-For / X-Real-IP) dari reverse proxy lokal (Nginx aaPanel)
	_ = r.SetTrustedProxies([]string{"127.0.0.1", "::1"})
	r.Use(middleware.CORSMiddleware())
	r.Use(middleware.SecurityHeadersAndGuardMiddleware())
	uploadDir := strings.TrimSpace(os.Getenv("PUBLIC_UPLOAD_DIR"))
	if uploadDir == "" {
		uploadDir = "./uploads"
	}
	uploadsGroup := r.Group("/uploads")
	uploadsGroup.Use(middleware.UploadsSandboxMiddleware())
	uploadsGroup.Static("/", uploadDir)
	apiUploadsGroup := r.Group("/api/v1/uploads")
	apiUploadsGroup.Use(middleware.UploadsSandboxMiddleware())
	apiUploadsGroup.Static("/", uploadDir)

	db := database.GetDB()
	if !isProd {
		middleware.RefreshTestPresetTokens()
	}
	common.ConfigureSecureLogger(cfg.LogEncryptionKey, db, "logs/encrypted_errors.log")
	r.Use(middleware.TelemetryAuditMiddleware(db))

	// Health Check
	r.GET("/health", func(c *gin.Context) {
		dbStatus := "connected"
		if !database.IsConnected() {
			dbStatus = "offline"
		}
		if isProd {
			c.JSON(http.StatusOK, gin.H{
				"status":   "ok",
				"database": dbStatus,
			})
			return
		}
		c.JSON(http.StatusOK, gin.H{
			"status":   "ok",
			"app":      "Rancak.in Backend API",
			"env":      cfg.Environment,
			"database": dbStatus,
			"engine":   "Gin Web Framework v1.10.0 (Clean Architecture)",
		})
	})

	v1 := r.Group("/api/v1")
	v1.Use(middleware.DatabaseGuardMiddleware(cfg.Environment))

	// ==========================================
	// 1. INFRASTRUCTURE & SHARED MIDDLEWARE
	// ==========================================
	cache := middleware.NewInMemoryTTLCache(5 * time.Minute)
	rateLimiter := middleware.NewTokenBucketRateLimiter(60, 60*time.Second)

	// Modul Push Notifications & Location-Based Discovery (FCM HTTP v1 + PostGIS Radius)
	var pushRepo push.Repository
	if db != nil && database.IsConnected() {
		pushRepo = push.NewPostgresRepository(db)
	} else {
		pushRepo = push.NewRepository()
	}
	fcmClient := push.NewFCMClient(cfg.FCMCredentialsJSON, cfg.FCMCredentialsFile, nil)
	pushService := push.NewService(pushRepo, fcmClient, cfg.DefaultNotifyRadiusKm)
	pushHandler := push.NewHandler(pushService)
	pushHandler.RegisterRoutes(v1)

	// ==========================================
	// 2. MODUL BE-1 (CORE & SPASIAL RANAH MINANG)
	// ==========================================
	// Modul D1: Katalog 20 Destinasi Prioritas, Detail, Tarif, & Offline Bundle v2 (Pilar 2 & 7)
	var destRepo destination.Repository
	if db != nil && database.IsConnected() {
		destRepo = destination.NewPostgresRepository(db)
	} else {
		destRepo = destination.NewRepository()
	}
	destService := destination.NewServiceWithNotifier(destRepo, pushService, cfg.DefaultNotifyRadiusKm)
	destHandler := destination.NewHandler(destService, cache).WithRateLimiter(rateLimiter).WithoutReviewRoutes()
	destHandler.RegisterRoutes(v1)
	destHandler.RegisterPublicShareRoutes(r)

	// Modul D2: Tur Imersif 360° Aerial-to-Ground & CMS Studio 4-Pin (Pilar 1)
	var scenesRepo scenes360.Repository
	if db != nil && database.IsConnected() {
		scenesRepo = scenes360.NewPostgresRepository(db)
	} else {
		scenesRepo = scenes360.NewRepository()
	}
	destination.AttachScene360Creator(destService, scenesRepo)
	scenesService := scenes360.NewService(scenesRepo, destRepo)
	scenesHandler := scenes360.NewHandler(scenesService, cache)
	scenesHandler.RegisterRoutes(v1)

	// Modul D3: Engine Along-the-Route "Shunlu", Peta Mikro, Audio GPS <=15m, Radar Bencana & SOS (Pilar 1, 2, 7)
	var spatialRepo spatial.Repository
	if db != nil && database.IsConnected() {
		spatialRepo = spatial.NewPostgresRepository(db)
	} else {
		spatialRepo = spatial.NewRepository()
	}
	spatialService := spatial.NewService(spatialRepo, destRepo)
	spatialHandler := spatial.NewHandler(spatialService, rateLimiter)
	spatialHandler.RegisterRoutes(v1)

	// Modul D4: Scanner Plang Smart QR, Lapor Pungli Anonim, & Pusat Komando Satgas Saber Pungli (Pilar 3)
	var pungliRepo pungli.Repository
	if db != nil && database.IsConnected() {
		pungliRepo = pungli.NewPostgresRepository(db)
	} else {
		pungliRepo = pungli.NewRepository()
	}
	pungliService := pungli.NewService(pungliRepo, destRepo, scenesRepo, spatialRepo)
	pungliHandler := pungli.NewHandler(pungliService, rateLimiter)
	pungliHandler.RegisterRoutes(v1)

	// Modul D5: Gaode Behavior-Based Ranking, Kamus Saku Audio Minang, & Kalender Budaya Hari Pakan (Pilar 1 & 2)
	var cultureRepo culture_ranking.Repository
	if db != nil && database.IsConnected() {
		cultureRepo = culture_ranking.NewPostgresRepository(db)
	} else {
		cultureRepo = culture_ranking.NewRepository()
	}
	cultureService := culture_ranking.NewService(cultureRepo)
	cultureHandler := culture_ranking.NewHandler(cultureService)
	cultureHandler.RegisterRoutes(v1)

	// Modul D6: Live SLA Benchmark <100ms, Manual Cache Flush, & Katalog Kontrak 24 Endpoint (Sprint 4)
	systemRepo := system_core.NewRepository(destRepo, scenesRepo, spatialRepo, cultureRepo)
	systemService := system_core.NewServiceWithBroadcasts(systemRepo, cache, rateLimiter, pushService)
	systemHandler := system_core.NewHandler(systemService)
	systemHandler.RegisterRoutes(v1)

	// Background Worker Auto-Delete 90 Hari untuk tabel trip_chat_messages & notifikasi chat
	go func() {
		_ = systemService.PurgeExpiredTripChatMessages()
		ticker := time.NewTicker(1 * time.Hour)
		defer ticker.Stop()
		for range ticker.C {
			_ = systemService.PurgeExpiredTripChatMessages()
		}
	}()

	// ==========================================
	// 3. MODUL BE-2 (WISGO / RANCAK.IN)
	// ==========================================
	// --- A. MODUL AKTIF (Terhubung ke Skema Presisi 26 Tabel DBML v2 di Supabase Cloud) ---

	// Modul B1: Autentikasi OTP & Simpan Tempat Favorit (Pilar 4 & 5)
	var authRepo auth.Repository
	if db != nil && database.IsConnected() {
		authRepo = auth.NewPostgresRepository(db)
	} else {
		authRepo = auth.NewRepository()
	}
	googleVerifier := auth.NewGoogleTokenVerifier(cfg.GoogleOAuthClientIDs)
	authService := auth.NewServiceWithGoogle(authRepo, cfg.Environment != "production", googleVerifier)
	middleware.SetTokenRevocationChecker(authService.IsTokenJTIRevoked)
	if err := authService.EnsureBootstrapAdmin(cfg.AdminBootstrapEmail, cfg.AdminBootstrapPassword); err != nil {
		log.Printf("[Auth WARN] Gagal inisialisasi akun admin bootstrap: %v", err)
	}
	authHandler := auth.NewHandler(authService)
	authHandler.RegisterRoutes(v1)

	// Modul B2: Komunitas, Hidden Gem, Masking GPS, & Open Trips (Pilar 6 - eks B6)
	var communityRepo community.Repository
	if db != nil && database.IsConnected() {
		communityRepo = community.NewPostgresRepository(db)
	} else {
		communityRepo = community.NewRepository()
	}
	communityService := community.NewServiceWithDestinations(communityRepo, destRepo)
	communityHandler := community.NewHandler(communityService)
	communityHandler.RegisterRoutes(v1)

	// Modul B7: Paspor Digital Minang, Anti-Fake GPS & Sertifikat Gubernur (Pilar 6)
	var gamificationRepo gamification.Repository
	if db != nil && database.IsConnected() {
		gamificationRepo = gamification.NewPostgresRepository(db)
	} else {
		gamificationRepo = gamification.NewRepository()
	}
	gamificationService := gamification.NewService(gamificationRepo)
	gamification.AttachCertificateNotifier(gamificationService, pushService)
	destination.AttachPointCreatorAwarder(destService, gamificationService)
	gamificationHandler := gamification.NewHandler(gamificationService).WithRateLimiter(rateLimiter)
	gamificationHandler.RegisterRoutes(v1)

	// Modul B8: Executive Dashboard Dispar Sumbar (Pilar 8)
	var analyticsRepo analytics.Repository
	if db != nil && database.IsConnected() {
		analyticsRepo = analytics.NewPostgresRepository(db)
	} else {
		analyticsRepo = analytics.NewRepository()
	}
	analyticsService := analytics.NewService(analyticsRepo)
	analyticsHandler := analytics.NewHandler(analyticsService)
	analyticsHandler.RegisterRoutes(v1)

	// Modul B9: Ulasan & Kondisi Lapangan Destinasi (Hybrid GPS Verification & Moderasi Admin)
	var reviewsRepo reviews.Repository
	if db != nil && database.IsConnected() {
		reviewsRepo = reviews.NewPostgresRepository(db)
	} else {
		reviewsRepo = reviews.NewInMemoryRepository()
	}
	reviewsService := reviews.NewServiceWithDestinations(reviewsRepo, destRepo)
	reviewsHandler := reviews.NewHandler(reviewsService)
	reviewsHandler.RegisterRoutes(v1)

	// --- B. MODUL NON-AKTIF / ARCHIVED (Ditiadakan Mengikuti Kesepakatan Scope DBML v2) ---
	// Modul berikut telah selesai 100% di 'backend/internal/modules/*', namun rutenya sengaja
	// dinonaktifkan (dormant) karena 7 tabel fisiknya di-drop dari Supabase Cloud melalui
	// migrasi '000004_v2_contract_cleanup.sql' untuk menjaga batas presisi 26 tabel murni:
	//   1. Modul Group (Private Group Room, Voting, Split Bill, Radar) -> tabel: group_rooms, group_members, group_votes
	//   2. Modul Itinerary (Smart Trip Planner 7 Hari)                -> tabel: itineraries, itinerary_items
	//   3. Modul Partner & Booking Escrow (Mitra & Rekening Bersama)    -> tabel: partners, booking_escrows
	// Jika tim di masa mendatang memutuskan mengaktifkan kembali, jalankan migrasi '000002_be2_schema.sql'
	// untuk memulihkan tabel terkait, lalu daftarkan rutenya di sini.

	return r
}

const (
	serverReadHeaderTimeout = 10 * time.Second
	serverReadTimeout       = 30 * time.Second
	serverWriteTimeout      = 45 * time.Second
	serverIdleTimeout       = 60 * time.Second
	serverMaxHeaderBytes    = 1 << 20 // 1 MB
	serverShutdownTimeout   = 15 * time.Second
)

func newHTTPServer(addr string, handler http.Handler) *http.Server {
	return &http.Server{
		Addr:              addr,
		Handler:           handler,
		ReadHeaderTimeout: serverReadHeaderTimeout,
		ReadTimeout:       serverReadTimeout,
		WriteTimeout:      serverWriteTimeout,
		IdleTimeout:       serverIdleTimeout,
		MaxHeaderBytes:    serverMaxHeaderBytes,
	}
}

func serveWithGracefulShutdown(ctx context.Context, srv *http.Server, ln net.Listener, shutdownTimeout time.Duration) error {
	if shutdownTimeout <= 0 {
		shutdownTimeout = serverShutdownTimeout
	}
	errCh := make(chan error, 1)
	go func() {
		var serveErr error
		if ln != nil {
			serveErr = srv.Serve(ln)
		} else {
			serveErr = srv.ListenAndServe()
		}
		if serveErr != nil && !errors.Is(serveErr, http.ErrServerClosed) {
			errCh <- serveErr
		}
		close(errCh)
	}()

	select {
	case serveErr := <-errCh:
		return serveErr
	case <-ctx.Done():
		log.Printf("[Server] Menerima sinyal berhenti, menunggu request aktif selesai (maks %s)...", shutdownTimeout)
		shutdownCtx, cancel := context.WithTimeout(context.Background(), shutdownTimeout)
		defer cancel()
		if err := srv.Shutdown(shutdownCtx); err != nil {
			return fmt.Errorf("graceful shutdown gagal: %w", err)
		}
		if serveErr := <-errCh; serveErr != nil {
			return serveErr
		}
		log.Printf("[Server] Seluruh request selesai, server berhenti dengan bersih.")
		return nil
	}
}

func main() {
	cfg := config.LoadConfig()
	database.InitDB(cfg)

	r := setupRouter(cfg)

	addr := ":" + cfg.Port
	log.Printf("==================================================")
	log.Printf("  Rancak.in API Server (Gin Web Framework 3-Layer)")
	log.Printf("  Port: %s | Environment: %s                      ", cfg.Port, cfg.Environment)
	log.Printf("  Seluruh Modul BE-1 & BE-2 Aktif (Native Gin)    ")
	if cloudOK, pubBkt, avBkt, kycBkt := common.CloudMediaStorageStatus(); cloudOK {
		log.Printf("  [Storage] Supabase Cloud Storage AKTIF (public: %s | avatar: %s | kyc: %s)", pubBkt, avBkt, kycBkt)
	} else {
		log.Printf("  [Storage WARN] SUPABASE_URL / SUPABASE_SERVICE_ROLE_KEY belum diisi — upload jatuh ke disk lokal ./uploads (foto bisa 404 di perangkat lain!)")
	}
	log.Printf("==================================================")

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	srv := newHTTPServer(addr, r)
	err := serveWithGracefulShutdown(ctx, srv, nil, serverShutdownTimeout)

	if db := database.GetDB(); db != nil {
		if closeErr := db.Close(); closeErr != nil {
			log.Printf("[Database WARN] Gagal menutup koneksi database: %v", closeErr)
		}
	}

	if err != nil {
		log.Fatalf("Gagal menjalankan server: %v", err)
	}
}
