// ============================================================================
// DOMAIN TYPES: DESTINASI, MEDAN, 360°, TRAILS, ULASAN, USULAN & KAMUS
// ============================================================================

export type MasterDestinationCategory =
  | 'Gunung & Alam'
  | 'Pantai & Bahari'
  | 'Air Terjun'
  | 'Budaya & Nagari'
  | 'Hidden Gem'
  | 'Religi'
  | 'Kuliner'
  | 'Alam & Geopark';

export type DenahPointCategory =
  | 'PARKIR'
  | 'TOILET'
  | 'MUSHOLLA'
  | 'LOKET';

export type TrailCheckpointType =
  | 'trailhead'
  | 'checkpoint'
  | 'water'
  | 'danger'
  | 'destination';

export interface TrailCheckpoint {
  name: string;
  type: TrailCheckpointType | string;
  lat: number;
  lng: number;
  km_from_start: number;
  note?: string;
}

export interface DestinationTrail {
  id: string;
  destination_id: string;
  trail_name: string;
  trailhead_name: string;
  trailhead_lat: number;
  trailhead_lng: number;
  distance_km: number;
  estimated_walk_minutes: number;
  elevation_gain_m: number;
  difficulty: string;
  guide_required: boolean;
  water_sources_note?: string;
  safety_notes?: string;
  waypoints: [number, number][];
  checkpoints: TrailCheckpoint[];
  updated_at?: string;
}

export interface UpsertDestinationTrailRequest {
  trail_name: string;
  trailhead_name: string;
  trailhead_lat: number;
  trailhead_lng: number;
  distance_km: number;
  estimated_walk_minutes: number;
  elevation_gain_m: number;
  difficulty: string;
  guide_required: boolean;
  water_sources_note: string;
  safety_notes: string;
  waypoints: [number, number][];
  checkpoints: TrailCheckpoint[];
}

export type DestinationDifficulty = 'Easy' | 'Medium' | 'Hard';

export interface Category {
  id: string;
  slug?: string;
  name: string;
  icon_url?: string;
  module_type:
    | 'destination'
    | 'facility'
    | 'rule'
    | 'new_tour'
    | 'visit_point'
    | 'minang_phrase'
    | string;
  description?: string | null;
  requires_trekking?: boolean;
  is_active?: boolean;
  destination_count?: number;
  created_at?: string | null;
}

export type VehicleAccessLevel =
  | 'Motor'
  | 'Mobil Pribadi'
  | 'Minibus / HiAce'
  | 'Bus Pariwisata'
  | 'Jalan Kaki'
  | 'Perahu / Boat'
  | 'Mobil OK'
  | 'Hanya Motor'
  | string;
export type CanonicalTrekkingLevel = 'Datar / Mudah' | 'Sedang' | 'Curam / Ekstrem';
export type TrekkingLevel = CanonicalTrekkingLevel | '' | string;
export type FacilitiesLevel = 'Toilet, Musala & Parkir Lengkap' | 'Terbatas' | 'Belum Ada' | string;
export type GuideNeedLevel = 'Mandiri' | 'Disarankan' | 'Wajib Pemandu Lokal' | string;

export interface IndikatorMedan {
  id: string;
  destination_id: string;
  vehicle_access: VehicleAccessLevel;
  trekking_level: TrekkingLevel;
  facilities: FacilitiesLevel;
  facilities_list?: string[];
  cellular_signal?: string;
  guide_need: GuideNeedLevel;
  terrain_note?: string;
  readiness_notes?: string;
}
export type MedanIndicator = IndikatorMedan;

export interface AturanDestinasi {
  id: string;
  destination_id: string;
  category_id?: string;
  category?: string;
  title?: string;
  aturan?: string;
  content: string;
  is_important?: boolean;
}
export type DestinationTip = AturanDestinasi;
export type LocalTip = AturanDestinasi;

export interface PanoramaScene {
  id: string;
  destination_id: string;
  title: string;
  scene_type: 'aerial' | 'ground';
  view_mode?: 'photo_panorama' | string;
  image_resolution?: string;
  panorama_url: string;
  upload_format?: 'equirectangular' | string;
  initial_pitch: number;
  initial_yaw: number;
  is_default_scene?: boolean;
  created_at?: string;
}
export type Scene360 = PanoramaScene;

export interface DenahPoint {
  id: string;
  destination_id: string;
  category: DenahPointCategory;
  title: string;
  description: string;
  x: number; // 0 - 100 (% horizontal)
  y: number; // 0 - 100 (% vertikal)
}

export interface DestinationWeatherSnapshot {
  city_regency: string;
  temperature_c: number;
  condition: string;
  weather_status: 'Aman' | 'Waspada Hujan' | 'Siaga Cuaca Ekstrem' | string;
  humidity_percent: number;
  wind_speed_kmh: number;
  rain_probability: number;
  forecast?: string;
  alert_note?: string;
  source: string;
  last_updated: string;
}

export interface DestinationContributor {
  name: string;
  phone?: string;
  role:
    | 'Pengusul Utama'
    | 'Kontributor Foto'
    | 'Kontributor Data & Tips'
    | 'Pengusul Bersama';
  submission_id: string;
}

export type DestinationOperationalStatus =
  | 'active'
  | 'temporarily_closed'
  | 'permanently_closed';

export type DestinationClosureReason =
  | 'GALODO'
  | 'BANJIR'
  | 'LONGSOR'
  | 'TUTUP_PERMANEN'
  | 'RUSAK_BERAT'
  | 'LAINNYA'
  | string;

export type DestinationClosureReportCategory =
  | 'bencana_galodo'
  | 'rusak_berat'
  | 'tutup_permanen'
  | 'lokasi_tidak_ditemukan';

export interface DestinationClosureReport {
  id: string;
  destination_id: string;
  destination_name: string;
  city_regency: string;
  user_id?: string;
  report_category: DestinationClosureReportCategory;
  closure_reason?: DestinationClosureReason;
  description: string;
  photo_evidence?: string;
  photo_evidence_url?: string;
  incident_date?: string;
  reporter_name: string;
  reporter_phone?: string;
  latitude?: number;
  longitude?: number;
  is_permanent?: boolean;
  status:
    | 'pending'
    | 'resolved_temp_closed'
    | 'resolved_closed'
    | 'rejected'
    | 'PENDING_REVIEW'
    | 'APPROVED'
    | 'REJECTED'
    | 'REOPENED';
  admin_notes?: string;
  reviewed_by?: string;
  reviewed_at?: string;
  created_at: string;
  updated_at?: string;
}

export interface Destination {
  id: string;
  slug: string;
  name: string;
  category_id: string;
  category: MasterDestinationCategory | string;
  province?: string;
  province_code?: string;
  city_regency: string;
  description: string;
  latitude: number;
  longitude: number;
  geog?: string | null;
  elevation_m?: number;
  cover_image: string;
  gallery_images?: string[];
  submitted_by_user_id?: string;
  submitted_by_name?: string;
  contributors?: DestinationContributor[];
  distance_km?: number;
  is_hidden_gem?: boolean;
  verification_status?: string;
  verified_at?: string;
  notification_sent_at?: string;
  admin_notes?: string;
  contributor_name?: string;
  is_new?: boolean;
  opening_hours?: string;
  difficulty?: DestinationDifficulty;
  checkin_enabled?: boolean;
  checkin_points?: number;
  checkin_radius_m?: number;
  icon_key?: string;
  icon_asset?: string;
  operational_status?: DestinationOperationalStatus;
  closure_reason?: string;
  closed_at?: string;
  sub_region?: string;
  rating?: number;
  reviews_count?: number;
  is_new_highlight?: boolean;
  new_until?: string;
  offline_radius_m?: number;
  offline_radius_km?: number;
  weather_status?: string;
  weather?: DestinationWeatherSnapshot;
  created_at?: string;
  updated_at?: string;

  // Relasi tersinkronisasi:
  medan_indicator?: IndikatorMedan;
  aturan_destinasi?: AturanDestinasi[];
  tips?: AturanDestinasi[];
  scenes_360?: PanoramaScene[];
  denah_points?: DenahPoint[];
  trekking_trail?: DestinationTrail;
}

export interface DestinationReview {
  id: string;
  destination_id: string;
  destination_name: string;
  user_id?: string;
  user_name: string;
  reviewer_name?: string;
  verified_label?: string;
  real_location_note?: string;
  author_badge?: string;
  stemp_visit_id?: string | null;
  rating: number;
  review_comment: string;
  raw_text?: string;
  photo_url?: string | null;
  tags: string[];
  helpful_count: number;
  is_gps_verified: boolean;
  review_source?: 'GPS_CHECKIN' | 'TRIP_GO' | 'LEGACY';
  is_important: boolean;
  is_hidden: boolean;
  admin_moderation_reason?: string;
  character_count: number;
  visited_at: string;
  created_at: string;
}
export type TouristReview = DestinationReview;

export type NewTourStatus = 'pending' | 'approved' | 'rejected';

export interface NewTour {
  id: string;
  user_id?: string;
  name: string;
  category_id: string;
  category: MasterDestinationCategory | string;
  city_regency: string;
  description: string;
  latitude: number;
  longitude: number;
  tips_menjaga: string;
  facilities?: string[];
  photo_url?: string;
  gallery_images?: string[];
  photo_360_url?: string;
  signal_level?: string;
  vehicle_access?: string;
  trail_level?: string;
  guide_need?: string;
  is_sensitive: boolean;
  status: NewTourStatus;
  submitter_name: string;
  submitter_phone: string;
  admin_notes?: string;
  merged_into_destination_id?: string;
  merged_role?: string;
  created_at: string;
}
export type TouristDestinationSubmission = NewTour;

export type MinangPolitenessLevel =
  | 'Kato Mandaki'
  | 'Kato Mandata'
  | 'Kato Manurun'
  | 'Kato Malereang';

export type MinangPhraseCategory =
  | 'Kuliner'
  | 'Pasar & Belanja'
  | 'Sapaan Nagari'
  | 'Arah & Navigasi'
  | string;

export type CultureEventCategory = string;

export interface MinangPhrase {
  id: string;
  category_id: string;
  category: MinangPhraseCategory;
  indonesian_text: string;
  english_text?: string;
  minang_text: string;
  phonetic_guide: string;
  voice_text: string;
  audio_url?: string;
  dialect_note: string;
  usage_context_tip: string;
  politeness_level: MinangPolitenessLevel | string;
  updated_at?: string;
}
export type MinangAudioPhrase = MinangPhrase;

export type ShunluPoiCategory = 'RM Padang' | 'SPBU' | 'Masjid' | 'ATM & Bengkel';

export interface ShunluPoiItem {
  id: string;
  category: ShunluPoiCategory;
  name: string;
  detour: string;
  route: string;
  latitude: number;
  longitude: number;
  address: string;
  is_active: boolean;
}

export type OfflineMapRadiusKm = 5 | 15 | 30 | 50 | 100;

export interface OfflineMapBBox {
  north: number;
  south: number;
  west: number;
  east: number;
}

export interface OfflineMapPackMetadata {
  provider: string;
  tile_url_template: string;
  fallback_tile_url?: string;
  street_fallback_url?: string;
  center_lat: number;
  center_lng: number;
  radius_km: number;
  supported_radii_km: number[];
  scope_label: string;
  min_zoom: number;
  max_zoom: number;
  estimated_tiles: number;
  estimated_mb: number;
  bounding_box: OfflineMapBBox;
  download_strategy: string;
  checksum_sha256?: string;
}
