package scenes360

import (
	"errors"
	"fmt"
	"strings"

	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/destination"
)

// maxScenePhotoDataURILen setara batas binary 5 MB (common.MaxPublicPhotoBytes) setelah encoding Base64 (~4/3x).
const maxScenePhotoDataURILen = (common.MaxPublicPhotoBytes * 4 / 3) + 128

// Service antarmuka logika bisnis penjelajah 360° dan CMS Studio
type Service interface {
	GetScenesByDestination(idOrSlug string) (*Scenes360Response, error)
	CreateSceneCMS(req CreateScene360Request, uploadFormat string) (*models.Scene360, error)
	DeleteScene(sceneID string) error
	AddHotspotCMS(sceneID string, pin models.Hotspot360) (*models.Scene360, *models.Hotspot360, error)
	GetHotspots(sceneID string) ([]models.Hotspot360, error)
	DeleteHotspot(hotspotID string) error
}

type service struct {
	repo     Repository
	destRepo destination.Repository
}

// NewService membuat instance Service baru untuk modul scenes360
func NewService(repo Repository, destRepo destination.Repository) Service {
	return &service{
		repo:     repo,
		destRepo: destRepo,
	}
}

func (s *service) GetScenesByDestination(idOrSlug string) (*Scenes360Response, error) {
	dest, err := s.destRepo.FindByID(idOrSlug, false, 0, 0)
	if err != nil {
		return nil, errors.New("DESTINATION_NOT_FOUND")
	}

	scenes := s.repo.GetScenes360ByDestinationID(dest.ID, dest.Name, dest.CityRegency)

	return &Scenes360Response{
		DestinationID:   dest.ID,
		DestinationName: dest.Name,
		CityRegency:     dest.CityRegency,
		ViewMode:        "photo_panorama",
		ImageResolution: "4K Equirectangular Panorama",
		TotalScenes:     len(scenes),
		PinLegend: map[string]string{
			"navigasi":  "#2563EB (Biru — Transisi Aerial-to-Ground)",
			"audio":     "#D97706 (Emas — Cerita Sejarah & Adat Minang)",
			"fasilitas": "#1E9E5A (Hijau — Info Toilet, Musala & Parkir)",
			"mitra":     "#E85D1A (Oranye — Quick Booking Mitra Nagari)",
		},
		Scenes360: scenes,
	}, nil
}

func (s *service) CreateSceneCMS(req CreateScene360Request, uploadFormat string) (*models.Scene360, error) {
	destID := strings.TrimSpace(req.DestinationID)
	title := strings.TrimSpace(req.Title)
	if destID == "" || title == "" {
		return nil, errors.New("MISSING_REQUIRED_FIELDS")
	}

	sceneType := strings.ToLower(strings.TrimSpace(req.Type))
	if sceneType != "aerial" && sceneType != "ground" {
		sceneType = "ground"
	}

	panoramaURL := strings.TrimSpace(req.PanoramaURL)
	if panoramaURL == "" && strings.TrimSpace(req.PanoramaBase64) != "" {
		panoramaURL = strings.TrimSpace(req.PanoramaBase64)
	}
	if panoramaURL != "" {
		if err := common.ValidatePhotoURL(panoramaURL, maxScenePhotoDataURILen, false); err != nil {
			return nil, err
		}
	} else {
		panoramaURL = "https://cdn.rancak.in/360/default-sumbar-equirectangular.jpg"
	}

	sceneID := strings.TrimSpace(req.ID)
	if len(sceneID) > 36 {
		sceneID = sceneID[:36]
	}

	scene := models.Scene360{
		ID:              sceneID,
		DestinationID:   destID,
		Title:           title,
		Type:            sceneType,
		PanoramaURL:     panoramaURL,
		TakenBy:         strings.TrimSpace(req.TakenBy),
		UploadFormat:    uploadFormat,
		SpatialAudioURL: strings.TrimSpace(req.SpatialAudioURL),
		InitialPitch:    req.InitialPitch,
		InitialYaw:      req.InitialYaw,
		IsDefaultScene:  req.IsDefaultScene,
		Hotspots:        []models.Hotspot360{},
	}

	created := s.repo.AddScene360CMS(scene)
	return &created, nil
}

func (s *service) DeleteScene(sceneID string) error {
	return s.repo.DeleteSceneCMS(sceneID)
}

func (s *service) AddHotspotCMS(sceneID string, pin models.Hotspot360) (*models.Scene360, *models.Hotspot360, error) {
	if strings.TrimSpace(pin.Title) == "" {
		return nil, nil, errors.New("INVALID_HOTSPOT_PAYLOAD")
	}

	if pin.Pitch < -90.0 || pin.Pitch > 90.0 || pin.Yaw < 0.0 || pin.Yaw > 360.0 {
		return nil, nil, errors.New("INVALID_SPHERICAL_COORDS")
	}

	pinType := strings.ToLower(strings.TrimSpace(pin.Type))
	if pinType == "" {
		pinType = "navigasi"
	}
	pin.Type = pinType
	pin.ColorToken = ResolvePinColorToken(pinType)

	updatedScene, createdPin, err := s.repo.AddHotspotToSceneCMS(sceneID, pin)
	if err != nil {
		return nil, nil, fmt.Errorf("SCENE_NOT_FOUND: %w", err)
	}

	return updatedScene, &createdPin, nil
}

func (s *service) GetHotspots(sceneID string) ([]models.Hotspot360, error) {
	return s.repo.GetHotspotsBySceneID(sceneID)
}

func (s *service) DeleteHotspot(hotspotID string) error {
	return s.repo.DeleteHotspotCMS(hotspotID)
}
