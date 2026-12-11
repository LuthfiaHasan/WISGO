// ============================================================================
// DOMAIN TYPES: KOMANDO SOS, HAZARD, KONTAK DARURAT, CUACA & BMKG NOWCAST
// ============================================================================

export type HazardSeverity =
  | 'Normal'
  | 'Waspada'
  | 'Siaga'
  | 'Awas Tutup Total';

export type EmergencyAgencyType =
  | 'BPBD'
  | 'PMI'
  | 'Damkar'
  | 'Basarnas'
  | 'Kepolisian'
  | 'Satpol PP / Pengaduan'
  | 'Medis';

export type SosStatus =
  | 'Dipancarkan'
  | 'Tim SAR Meluncur'
  | 'Evakuasi Selesai'
  | string;

export interface HazardAlert {
  id: string;
  corridor_code: string; // SITINJAU-LAUIK | LEMBAH-ANAI | KELOK-9 | KELOK-44
  location: string;
  road_segment: string;
  city_regency: string;
  latitude: number;
  longitude: number;
  geog?: string | null;
  radius_meter: number;
  severity: HazardSeverity;
  hazard_type: string;
  weather_status: string;
  slope_gradient_deg: number;
  message: string;
  detour_route: string;
  detour_route_geojson: Record<string, unknown> | null;
  nearest_rescue_post: string;
  emergency_contact: string;
  triggered_by_admin: string | null;
  updated_at: string;
}
export type HazardZoneAlert = HazardAlert;

export interface SosSignal {
  id: string;
  sos_code: string;
  tourist_name: string;
  phone_number: string;
  emergency_type: string;
  destination_name?: string;
  city_regency?: string;
  latitude: number;
  longitude: number;
  battery_percent: number;
  passengers_count: number;
  nearest_corridor: string;
  nearest_rescue_post: string;
  distance_to_rescue_km: number;
  eta_rescue_minutes: number;
  status: SosStatus;
  notes: string;
  sar_unit_assigned?: string;
  is_offline_sync?: boolean;
  created_at: string;
}
export type SosEmergencyTicket = SosSignal;

export interface WeatherHourlyForecast {
  hour: string;
  temp_c: number;
  condition: string;
  rain_prob?: number;
}

export interface WeatherMonitoringItem {
  id: string;
  city_regency: string;
  destination_name: string;
  latitude: number;
  longitude: number;
  current_temp_c: number;
  condition: string;
  weather_status: 'Aman' | 'Waspada Hujan' | 'Siaga Cuaca Ekstrem';
  humidity_pct: number;
  wind_speed_kmh: number;
  rain_probability: number;
  hourly_forecast: WeatherHourlyForecast[];
  is_extreme_weather: boolean;
  extreme_warning_text?: string;
  source: 'Open-Meteo Live' | 'Regional Cache';
  updated_at: string;
}

export interface EmergencyContact {
  id: string;
  agency_name: string;
  agency_type: EmergencyAgencyType;
  phone_number: string;
  whatsapp_number?: string | null;
  city_regency: string;
  address?: string;
  description?: string;
  is_24_hours: boolean;
  latitude: number;
  longitude: number;
  geog?: string;
  created_by_admin_id?: string;
  is_active: boolean;
  updated_at?: string;
}
export type EmergencyContactNumber = EmergencyContact;

export type SosNewsCategory =
  | 'Bencana & Vulkanologi'
  | 'Cuaca & Bahari'
  | 'Akses Wisata'
  | 'Info Jalur & Bencana';

export type SosNewsSeverity = 'INFO WISATA' | 'WASPADA' | 'SIAGA HUJAN' | 'DARURAT';

export type SosNewsPortalDomain =
  | 'sumbarkita.id'
  | 'sumbar.antaranews.com'
  | 'dispar.sumbarprov.go.id'
  | string;

export interface SosNewsItem {
  id: string;
  category: SosNewsCategory;
  severity: SosNewsSeverity;
  title: string;
  region: string;
  summary: string;
  advice: string;
  source: string;
  portal_domain?: SosNewsPortalDomain;
  source_url?: string;
  author?: string;
  tags?: string[];
  is_published: boolean;
  published_at: string;
}

export interface BMKGNowcastAlert {
  id: string;
  title: string;
  province: string;
  is_sumbar: boolean;
  severity: 'Darurat' | 'Siaga' | 'Waspada' | 'Normal' | string;
  is_emergency?: boolean;
  description: string;
  affected_areas?: string;
  valid_until?: string;
  cap_xml_url?: string;
  author?: string;
  published_at: string;
}

export interface BMKGHomeEmergencyBanner {
  visible: boolean;
  level: 'DARURAT' | 'SIAGA' | 'WASPADA' | 'KONDUSIF' | string;
  title: string;
  summary: string;
  affected_areas?: string;
  valid_until?: string;
  cta_label: string;
  cta_route: string;
  theme_color: string;
  source: string;
  is_admin_override: boolean;
  is_simulated?: boolean;
  cap_xml_url?: string;
  updated_at: string;
}

export interface BMKGNowcastResponse {
  status: string;
  rss_feed: string;
  cache_ttl_minutes: number;
  scope: 'sumbar' | 'all' | string;
  has_active_sumbar_alert: boolean;
  sumbar_status: 'DARURAT_BMKG' | 'SIAGA_BMKG' | 'WASPADA_BMKG' | 'KONDUSIF' | string;
  is_emergency?: boolean;
  display_placement?: 'home_beranda' | 'hazard_sos' | string;
  show_on_home?: boolean;
  show_on_hazard_page?: boolean;
  admin_override_active?: boolean;
  home_emergency_banner?: BMKGHomeEmergencyBanner | null;
  sumbar_summary: string;
  total_national_alerts: number;
  total_returned: number;
  synced_at?: string;
  alerts: BMKGNowcastAlert[];
}
