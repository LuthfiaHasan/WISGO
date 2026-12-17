package scenes360

import (
	"encoding/base64"
	"errors"
	"fmt"
	"io"
	"net/http"
	"strings"

	"github.com/gin-gonic/gin"
	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

// Handler menangani endpoint HTTP Gin untuk tur 360° dan CMS Studio
type Handler struct {
	service Service
	cache   *middleware.InMemoryTTLCache
}

// NewHandler membuat instance Handler baru
func NewHandler(service Service, cache *middleware.InMemoryTTLCache) *Handler {
	return &Handler{
		service: service,
		cache:   cache,
	}
}

// RegisterRoutes mendaftarkan seluruh route modul scenes360 ke Gin engine/group
func (h *Handler) RegisterRoutes(rg *gin.RouterGroup) {
	// Publik: Kanvas Penjelajah 360° Aerial-to-Ground & Hotspots
	rg.GET("/destinations/:id/scenes-360", h.GetDestinationScenes360)
	rg.GET("/scenes-360/:sceneId/hotspots", h.GetSceneHotspots)
	rg.GET("/scenes-360/detail/:sceneId", h.GetSceneHotspots)
	rg.GET("/scenes-360/:sceneId", h.GetDestinationScenes360ByParam)

	// Admin CMS: Proteksi RBAC JWT (admin_dispar & pokdarwis)
	adminAuth := middleware.RequireRoles("admin_dispar", "pokdarwis")
	adminDisparOnly := middleware.RequireRoles("admin_dispar")

	// Rute Langsung Sesuai Kontrak API_Contract_BE1_BE2.md
	rg.POST("/scenes-360", adminAuth, h.CreateScene360CMS)
	rg.DELETE("/scenes-360/:sceneId", adminAuth, h.DeleteSceneCMS)
	rg.POST("/scenes-360/:sceneId/hotspots", adminAuth, h.UpsertHotspot360CMS)
	rg.DELETE("/scenes-360/hotspots/:id", adminDisparOnly, h.DeleteHotspotCMS)

	// Alias Prefix /admin/scenes-360
	admin := rg.Group("/admin/scenes-360")
	admin.Use(adminAuth)
	{
		admin.POST("", h.CreateScene360CMS)
		admin.DELETE("/:sceneId", h.DeleteSceneCMS)
		admin.POST("/:sceneId/hotspots", h.UpsertHotspot360CMS)
		admin.DELETE("/hotspots/:id", adminDisparOnly, h.DeleteHotspotCMS)
	}
}

// GetDestinationScenes360 GET /api/v1/destinations/:id/scenes-360
func (h *Handler) GetDestinationScenes360(c *gin.Context) {
	idOrSlug := c.Param("id")
	cacheKey := fmt.Sprintf("scenes360:%s", idOrSlug)

	h.cache.WriteCachedJSON(c, cacheKey, func() (interface{}, int, error) {
		resp, err := h.service.GetScenesByDestination(idOrSlug)
		if err != nil {
			return gin.H{
				"status":  "error",
				"code":    "DESTINATION_NOT_FOUND",
				"message": "Destinasi tidak ditemukan untuk pemuatan kanvas 360°.",
			}, http.StatusNotFound, err
		}
		return resp, http.StatusOK, nil
	})
}

// GetDestinationScenes360ByParam GET /api/v1/scenes-360/:sceneId (Kompatibilitas Mobile ApiService.getScenes360)
func (h *Handler) GetDestinationScenes360ByParam(c *gin.Context) {
	idOrSlug := c.Param("sceneId")
	resp, err := h.service.GetScenesByDestination(idOrSlug)
	if err == nil {
		c.JSON(http.StatusOK, resp)
		return
	}
	h.GetSceneHotspots(c)
}

// CreateScene360CMS POST /api/v1/admin/scenes-360
func (h *Handler) CreateScene360CMS(c *gin.Context) {
	var req CreateScene360Request
	contentType := c.GetHeader("Content-Type")
	uploadFormat := "url"

	if strings.HasPrefix(strings.ToLower(contentType), "multipart/form-data") {
		_ = c.Request.ParseMultipartForm(int64(common.MaxPanorama360Bytes) + (1 << 20))
		req.DestinationID = c.PostForm("destination_id")
		req.Title = c.PostForm("title")
		req.Type = c.PostForm("type")
		req.PanoramaURL = strings.TrimSpace(c.PostForm("panorama_url"))
		uploadFormat = "multipart"

		fileHeader, fErr := c.FormFile("file")
		if fErr != nil {
			fileHeader, fErr = c.FormFile("panorama")
		}
		if fErr != nil {
			fileHeader, fErr = c.FormFile("photo")
		}
		if fErr == nil && fileHeader != nil {
			f, openErr := fileHeader.Open()
			if openErr != nil {
				c.JSON(http.StatusBadRequest, gin.H{
					"status":  "error",
					"code":    "INVALID_PANORAMA_FILE",
					"message": "Gagal membuka file foto 360° yang diunggah.",
				})
				return
			}
			rawBytes, readErr := io.ReadAll(io.LimitReader(f, int64(common.MaxPanorama360Bytes)+1))
			_ = f.Close()
			if readErr != nil {
				c.JSON(http.StatusBadRequest, gin.H{
					"status":  "error",
					"code":    "INVALID_PANORAMA_FILE",
					"message": "Gagal membaca isi file foto 360°.",
				})
				return
			}
			storedURL, _, storeErr := common.StorePanorama360Photo("scenes-360", rawBytes)
			if storeErr != nil {
				if errors.Is(storeErr, common.ErrMediaScannerUnavailable) {
					c.JSON(http.StatusServiceUnavailable, gin.H{
						"status":  "error",
						"code":    "MEDIA_SCANNER_UNAVAILABLE",
						"message": "Layanan pemindai keamanan gambar sedang tidak tersedia. Silakan coba beberapa saat lagi.",
					})
					return
				}
				if errors.Is(storeErr, common.ErrPanoramaTooLarge) {
					c.JSON(http.StatusRequestEntityTooLarge, gin.H{
						"status":  "error",
						"code":    "PANORAMA_TOO_LARGE",
						"message": storeErr.Error(),
					})
					return
				}
				if errors.Is(storeErr, common.ErrPhotoEmpty) ||
					errors.Is(storeErr, common.ErrPhotoInvalidFormat) ||
					errors.Is(storeErr, common.ErrMediaThreatDetected) {
					c.JSON(http.StatusBadRequest, gin.H{
						"status":  "error",
						"code":    "INVALID_PANORAMA_UPLOAD",
						"message": storeErr.Error(),
					})
					return
				}
				common.LogAndRespondInternalError(c, "Gagal menyimpan foto panorama 360°.", storeErr)
				return
			}
			req.PanoramaURL = storedURL
		} else if req.PanoramaURL == "" {
			c.JSON(http.StatusBadRequest, gin.H{
				"status":  "error",
				"code":    "MISSING_PANORAMA_FILE",
				"message": "Sertakan file foto 360° (maks. 15 MB, JPG/PNG/WEBP) pada field 'file'/'panorama' atau isi 'panorama_url'.",
			})
			return
		}
	} else {
		if err := c.ShouldBindJSON(&req); err != nil {
			c.JSON(http.StatusBadRequest, gin.H{
				"status":  "error",
				"code":    "INVALID_JSON_BODY",
				"message": "Body JSON tidak valid untuk pembuatan Scene 360°.",
			})
			return
		}
		rawDataURI := strings.TrimSpace(req.PanoramaBase64)
		fromPanoramaURL := false
		if rawDataURI == "" && strings.HasPrefix(strings.ToLower(strings.TrimSpace(req.PanoramaURL)), "data:image/") {
			rawDataURI = strings.TrimSpace(req.PanoramaURL)
			fromPanoramaURL = true
		}
		if rawDataURI != "" {
			if fromPanoramaURL && len(rawDataURI) > maxScenePhotoDataURILen {
				c.JSON(http.StatusRequestEntityTooLarge, gin.H{
					"status":  "error",
					"code":    "PANORAMA_TOO_LARGE",
					"message": common.ErrPhotoTooLarge.Error(),
				})
				return
			}
			uploadFormat = "base64"
			encoded := rawDataURI
			if comma := strings.Index(encoded, ","); comma != -1 && strings.HasPrefix(strings.ToLower(encoded[:comma]), "data:image/") {
				encoded = strings.TrimSpace(encoded[comma+1:])
			}
			decoded, decErr := base64.StdEncoding.DecodeString(encoded)
			if decErr != nil || len(decoded) == 0 {
				c.JSON(http.StatusBadRequest, gin.H{
					"status":  "error",
					"code":    "INVALID_PANORAMA_BASE64",
					"message": "Format base64 foto 360° tidak valid; gunakan gambar JPG, PNG, atau WEBP.",
				})
				return
			}
			storedURL, _, storeErr := common.StorePanorama360Photo("scenes-360", decoded)
			if storeErr != nil {
				if errors.Is(storeErr, common.ErrMediaScannerUnavailable) {
					c.JSON(http.StatusServiceUnavailable, gin.H{
						"status":  "error",
						"code":    "MEDIA_SCANNER_UNAVAILABLE",
						"message": "Layanan pemindai keamanan gambar sedang tidak tersedia. Silakan coba beberapa saat lagi.",
					})
					return
				}
				if errors.Is(storeErr, common.ErrPanoramaTooLarge) {
					c.JSON(http.StatusRequestEntityTooLarge, gin.H{
						"status":  "error",
						"code":    "PANORAMA_TOO_LARGE",
						"message": storeErr.Error(),
					})
					return
				}
				if errors.Is(storeErr, common.ErrPhotoEmpty) ||
					errors.Is(storeErr, common.ErrPhotoInvalidFormat) ||
					errors.Is(storeErr, common.ErrMediaThreatDetected) {
					c.JSON(http.StatusBadRequest, gin.H{
						"status":  "error",
						"code":    "INVALID_PANORAMA_UPLOAD",
						"message": storeErr.Error(),
					})
					return
				}
				common.LogAndRespondInternalError(c, "Gagal menyimpan foto panorama 360°.", storeErr)
				return
			}
			req.PanoramaURL = storedURL
			req.PanoramaBase64 = ""
		}
	}

	created, err := h.service.CreateSceneCMS(req, uploadFormat)
	if err != nil {
		if err.Error() == "MISSING_REQUIRED_FIELDS" {
			c.JSON(http.StatusBadRequest, gin.H{
				"status":  "error",
				"code":    "MISSING_REQUIRED_FIELDS",
				"message": "Field 'destination_id' dan 'title' wajib diisi oleh CMS Studio 360°.",
			})
			return
		}
		if errors.Is(err, common.ErrMediaScannerUnavailable) {
			c.JSON(http.StatusServiceUnavailable, gin.H{
				"status":  "error",
				"code":    "MEDIA_SCANNER_UNAVAILABLE",
				"message": "Layanan pemindai keamanan gambar sedang tidak tersedia. Silakan coba beberapa saat lagi.",
			})
			return
		}
		if errors.Is(err, common.ErrPhotoTooLarge) {
			c.JSON(http.StatusRequestEntityTooLarge, gin.H{
				"status":  "error",
				"code":    "PHOTO_TOO_LARGE",
				"message": "Ukuran foto panorama melebihi batas maksimal 5 MB.",
			})
			return
		}
		if errors.Is(err, common.ErrPhotoInvalidFormat) || errors.Is(err, common.ErrMediaThreatDetected) {
			c.JSON(http.StatusBadRequest, gin.H{
				"status":  "error",
				"code":    "INVALID_PANORAMA_PHOTO",
				"message": "Foto panorama tidak valid atau terdeteksi tidak aman. Gunakan gambar JPG, PNG, atau WebP (maks. 5 MB).",
			})
			return
		}
		c.JSON(http.StatusBadRequest, gin.H{"status": "error", "message": "Gagal menyimpan Scene 360°."})
		return
	}

	// Auto-invalidate In-Memory TTL Cache saat Admin mengubah kanvas 360°
	if h.cache != nil {
		h.cache.FlushAll()
	}

	c.JSON(http.StatusCreated, gin.H{
		"status": "created",
		"scene":  created,
	})
}

// DeleteSceneCMS DELETE /api/v1/scenes-360/:sceneId & DELETE /api/v1/admin/scenes-360/:sceneId
func (h *Handler) DeleteSceneCMS(c *gin.Context) {
	sceneID := strings.TrimSpace(c.Param("sceneId"))
	if sceneID == "" {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"code":    "INVALID_SCENE_ID",
			"message": "ID Scene 360° wajib diisi.",
		})
		return
	}

	if err := h.service.DeleteScene(sceneID); err != nil {
		c.JSON(http.StatusNotFound, gin.H{
			"status":  "error",
			"code":    "SCENE_NOT_FOUND",
			"message": fmt.Sprintf("Scene 360° '%s' tidak ditemukan.", sceneID),
		})
		return
	}

	if h.cache != nil {
		h.cache.FlushAll()
	}

	c.JSON(http.StatusOK, gin.H{
		"status":   "deleted",
		"message":  fmt.Sprintf("Scene 360° '%s' berhasil dihapus.", sceneID),
		"scene_id": sceneID,
	})
}

// UpsertHotspot360CMS POST /api/v1/admin/scenes-360/:sceneId/hotspots
func (h *Handler) UpsertHotspot360CMS(c *gin.Context) {
	sceneID := c.Param("sceneId")

	var input models.Hotspot360
	if err := c.ShouldBindJSON(&input); err != nil || strings.TrimSpace(input.Title) == "" {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"code":    "INVALID_HOTSPOT_PAYLOAD",
			"message": "Payload Pin 360° wajib memuat 'title', 'type' (navigasi/audio/fasilitas/mitra), 'pitch', dan 'yaw'.",
		})
		return
	}

	if input.Pitch < -90.0 || input.Pitch > 90.0 || input.Yaw < 0.0 || input.Yaw > 360.0 {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"code":    "INVALID_SPHERICAL_COORDS",
			"message": "Koordinat bola 360° tidak valid: pitch harus [-90..90] dan yaw harus [0..360].",
		})
		return
	}

	updatedScene, createdPin, err := h.service.AddHotspotCMS(sceneID, input)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{
			"status":  "error",
			"code":    "SCENE_NOT_FOUND",
			"message": fmt.Sprintf("Scene 360° '%s' tidak ditemukan.", sceneID),
		})
		return
	}

	// Auto-invalidate In-Memory TTL Cache saat pin baru ditempel
	h.cache.FlushAll()

	c.JSON(http.StatusCreated, gin.H{
		"status":         "pin_attached",
		"scene_id":       updatedScene.ID,
		"scene_title":    updatedScene.Title,
		"attached_pin":   createdPin,
		"total_hotspots": len(updatedScene.Hotspots),
	})
}

// GetSceneHotspots GET /api/v1/scenes-360/:sceneId/hotspots
func (h *Handler) GetSceneHotspots(c *gin.Context) {
	sceneID := c.Param("sceneId")
	if sceneID == "" {
		sceneID = c.Param("scene_id")
	}

	pins, err := h.service.GetHotspots(sceneID)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{
			"status":  "error",
			"code":    "SCENE_NOT_FOUND",
			"message": fmt.Sprintf("Scene 360° '%s' tidak ditemukan.", sceneID),
		})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"status":         "ok",
		"scene_id":       sceneID,
		"total_hotspots": len(pins),
		"hotspots":       pins,
	})
}

// DeleteHotspotCMS DELETE /api/v1/scenes-360/hotspots/:id
func (h *Handler) DeleteHotspotCMS(c *gin.Context) {
	hotspotID := c.Param("id")

	if err := h.service.DeleteHotspot(hotspotID); err != nil {
		c.JSON(http.StatusNotFound, gin.H{
			"status":  "error",
			"code":    "HOTSPOT_NOT_FOUND",
			"message": fmt.Sprintf("Pin Hotspot 360° '%s' tidak ditemukan.", hotspotID),
		})
		return
	}

	if h.cache != nil {
		h.cache.FlushAll()
	}

	c.JSON(http.StatusOK, gin.H{
		"status":     "deleted",
		"message":    fmt.Sprintf("Pin Hotspot 360° '%s' berhasil dihapus.", hotspotID),
		"hotspot_id": hotspotID,
	})
}
