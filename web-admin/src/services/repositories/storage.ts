// ============================================================================
// CORE STORAGE, MIGRASI LOCALSTORAGE V3.5.0 & SANITASI DATA LEGACY
// ============================================================================

import { logSafeError } from '../../utils/safeErrorLogger';
import type {
  Category,
  Destination,
  DestinationDifficulty,
  IndikatorMedan,
} from '../../types/contract';
import {
  SEED_ADVENTURER_LEVELS,
  SEED_API_TELEMETRY_LOGS,
  SEED_ATURAN_DESTINASI,
  SEED_CATEGORIES,
  SEED_CHALLENGES,
  SEED_DENAH_POINTS,
  SEED_DESTINATION_REPORTS,
  SEED_DESTINATION_REVIEWS,
  SEED_DESTINATION_TRAILS,
  SEED_DESTINATIONS,
  SEED_EMERGENCY_CONTACTS,
  SEED_HAZARD_ALERTS,
  SEED_INDIKATOR_MEDAN,
  SEED_MINANG_PHRASES,
  SEED_NEW_TOURS,
  SEED_NOTIFIKASI,
  SEED_OPEN_TRIPS,
  SEED_OPEN_TRIP_TRANSACTIONS,
  SEED_ORGANIZERS,
  SEED_PACKING_TEMPLATES,
  SEED_PANORAMA_SCENES,
  SEED_PASSPORT_SPOTS,
  SEED_REGENCY_HEATMAP,
  SEED_SAVED_PLACES,
  SEED_SHUNLU_POIS,
  SEED_SOS_NEWS,
  SEED_SOS_SIGNALS,
  SEED_STEMP_VISITS,
  SEED_USERS,
  SEED_USER_CHALLENGE_REWARDS,
  SEED_USER_PROFILES,
  SEED_WEATHER_MONITORING,
  categoryNameToId,
} from '../../data/mockDatabaseV2';
import {
  DEFAULT_CHECKIN_RADIUS_M,
  DEFAULT_LEVEL_STEP_POINT,
  INITIAL_SYSTEM_BENCHMARK,
  getRecommendedPointsForDifficulty,
  inferDifficultyFromTrekking,
  normalizeCanonicalTrekkingLevel,
  normalizeCellularSignal,
  normalizeDestinationCategory,
  normalizeGuideNeed,
  parseFacilitiesListFromText,
  summarizeFacilitiesList,
  toDestinationSlug,
} from '../../data/mockDestinations';
import { resolveDestinationIconItem } from '../../data/destinationIcons';
import { safeSetLocalStorage } from '../../utils/imageOptimizer';

const DB_VERSION_KEY = 'wisgo_v2_db_version';

export const CURRENT_DB_VERSION = '3.5.0';

export const DB_KEYS = {
  CATEGORIES: 'wisgo_v3_db_categories',
  DESTINATIONS: 'wisgo_v3_db_destinations',
  DESTINATION_REPORTS: 'wisgo_v3_db_destination_reports',
  DESTINATION_TRAILS: 'wisgo_v3_db_destination_trails',
  INDIKATOR_MEDAN: 'wisgo_v3_db_indikator_medan',
  ATURAN_DESTINASI: 'wisgo_v3_db_aturan_destinasi',
  PANORAMA_SCENES: 'wisgo_v3_db_panorama_scenes',
  DENAH_POINTS: 'wisgo_v3_db_denah_points',
  DESTINATION_REVIEWS: 'wisgo_v3_db_destination_reviews',
  API_TELEMETRY_LOGS: 'wisgo_v3_db_api_telemetry_logs',
  HAZARD_ALERTS: 'wisgo_v3_db_hazard_alerts',
  SOS_SIGNALS: 'wisgo_v3_db_sos_signals',
  MINANG_PHRASES: 'wisgo_v3_db_minang_phrases',
  EMERGENCY_CONTACTS: 'wisgo_v3_db_emergency_contacts',
  SAVED_PLACES: 'wisgo_v3_db_saved_places',
  STEMP_VISITS: 'wisgo_v3_db_stemp_visits',
  NEW_TOURS: 'wisgo_v3_db_new_tours',
  CHALLENGES: 'wisgo_v3_db_challenges',
  USER_CHALLENGE_REWARDS: 'wisgo_v3_db_user_challenge_rewards',
  USERS: 'wisgo_v3_db_users',
  OPEN_TRIPS: 'wisgo_v3_db_open_trips',
  NOTIFIKASI: 'wisgo_v3_db_notifikasi',
  ORGANIZERS: 'wisgo_v3_db_organizers',
  OPEN_TRIP_TRANSACTIONS: 'wisgo_v3_db_open_trip_transactions',
  PACKING_TEMPLATES: 'wisgo_v3_db_packing_templates',
  WEATHER_MONITORING: 'wisgo_v3_db_weather_monitoring',
  ADVENTURER_LEVELS: 'wisgo_v3_db_adventurer_levels',
  LEVEL_SETTINGS: 'wisgo_v3_db_level_settings',
  USER_PROFILES: 'wisgo_v3_db_user_profiles',
  REGENCY_HEATMAP: 'wisgo_v3_db_regency_heatmap',
  SYSTEM_BENCHMARK: 'wisgo_v3_db_system_benchmark',
  SOS_NEWS: 'wisgo_v3_db_sos_news',
  SHUNLU_POIS: 'wisgo_v3_db_shunlu_pois',
} as const;

const LEGACY_KEYS_TO_PURGE = [
  'wisgo_dispar_destinations_v2',
  'rancakin_dispar_destinations_v2',
  'wisgo_dispar_partners_v2',
  'wisgo_dispar_pungli_v2',
  'wisgo_dispar_sos_v2',
  'wisgo_dispar_hazard_v2',
  'wisgo_dispar_groups_v2',
  'wisgo_community_submissions_v2',
  'wisgo_tourist_challenges',
  'wisgo_checklist_challenges',
  'wisgo_checklist_claims',
  'wisgo_tourist_ugc_submissions',
  'wisgo_tourist_reviews',
  'wisgo_minang_phrases_v1',
  'wisgo_culture_events_v1',
  'wisgo_gaode_rankings_v1',
  'wisgo_gaode_config_v1',
  'wisgo_open_trips_v1',
  'wisgo_emergency_contacts',
  'wisgo_system_benchmark_v1',
  'wisgo_regency_heatmap_v2',
  'wisgo_passport_metrics_v2',
  'wisgo_system_notifications',
  'wisgo_v2_db_categories',
  'wisgo_v2_db_destinations',
  'wisgo_v2_db_indikator_medan',
  'wisgo_v2_db_aturan_destinasi',
  'wisgo_v2_db_official_tariffs',
  'wisgo_v2_db_panorama_scenes',
  'wisgo_v2_db_panorama_hotspots',
  'wisgo_v2_db_offline_bundles',
  'wisgo_v2_db_visit_points',
  'wisgo_v2_db_gaode_rankings',
  'wisgo_v2_db_pungli_reports',
  'wisgo_v2_db_destination_reviews',
  'wisgo_v2_db_api_telemetry_logs',
  'wisgo_v2_db_hazard_alerts',
  'wisgo_v2_db_sos_signals',
  'wisgo_v2_db_minang_phrases',
  'wisgo_v2_db_emergency_contacts',
  'wisgo_v2_db_cultural_events',
  'wisgo_v2_db_saved_places',
  'wisgo_v2_db_stemp_visits',
  'wisgo_v2_db_new_tours',
  'wisgo_v2_db_challenges',
  'wisgo_v2_db_user_challenge_rewards',
  'wisgo_v2_db_users',
  'wisgo_v2_db_open_trips',
  'wisgo_v2_db_notifikasi',
  'wisgo_v2_db_organizers',
  'wisgo_v2_db_open_trip_transactions',
  'wisgo_v2_db_packing_templates',
  'wisgo_v2_db_weather_monitoring',
  'wisgo_v2_db_adventurer_levels',
  'wisgo_v2_db_user_profiles',
  'wisgo_v2_db_posting_templates',
  'wisgo_v2_db_review_settings',
  'wisgo_v3_db_partners',
  'wisgo_v3_db_official_tariffs',
  'wisgo_v3_db_gaode_rankings',
  'wisgo_v3_db_gaode_config',
  'wisgo_v3_db_posting_templates',
  'wisgo_v3_db_review_settings',
  'wisgo_v3_db_cultural_events',
  'wisgo_v3_bmkg_emergency_override',
  'wisgo_v3_db_pungli_reports',
];

function seedFreshV3Tables(): void {
  safeSetLocalStorage(DB_KEYS.CATEGORIES, JSON.stringify(SEED_CATEGORIES));
  safeSetLocalStorage(DB_KEYS.DESTINATIONS, JSON.stringify(SEED_DESTINATIONS));
  safeSetLocalStorage(DB_KEYS.DESTINATION_REPORTS, JSON.stringify(SEED_DESTINATION_REPORTS));
  safeSetLocalStorage(DB_KEYS.DESTINATION_TRAILS, JSON.stringify(SEED_DESTINATION_TRAILS));
  safeSetLocalStorage(DB_KEYS.INDIKATOR_MEDAN, JSON.stringify(SEED_INDIKATOR_MEDAN));
  safeSetLocalStorage(DB_KEYS.ATURAN_DESTINASI, JSON.stringify(SEED_ATURAN_DESTINASI));
  safeSetLocalStorage(DB_KEYS.PANORAMA_SCENES, JSON.stringify(SEED_PANORAMA_SCENES));
  safeSetLocalStorage(DB_KEYS.DENAH_POINTS, JSON.stringify(SEED_DENAH_POINTS));
  safeSetLocalStorage(DB_KEYS.DESTINATION_REVIEWS, JSON.stringify(SEED_DESTINATION_REVIEWS));
  safeSetLocalStorage(DB_KEYS.API_TELEMETRY_LOGS, JSON.stringify(SEED_API_TELEMETRY_LOGS));
  safeSetLocalStorage(DB_KEYS.HAZARD_ALERTS, JSON.stringify(SEED_HAZARD_ALERTS));
  safeSetLocalStorage(DB_KEYS.SOS_SIGNALS, JSON.stringify(SEED_SOS_SIGNALS));
  safeSetLocalStorage(DB_KEYS.MINANG_PHRASES, JSON.stringify(SEED_MINANG_PHRASES));
  safeSetLocalStorage(DB_KEYS.EMERGENCY_CONTACTS, JSON.stringify(SEED_EMERGENCY_CONTACTS));
  safeSetLocalStorage(DB_KEYS.SAVED_PLACES, JSON.stringify(SEED_SAVED_PLACES));
  safeSetLocalStorage(DB_KEYS.STEMP_VISITS, JSON.stringify(SEED_STEMP_VISITS));
  safeSetLocalStorage(DB_KEYS.NEW_TOURS, JSON.stringify(SEED_NEW_TOURS));
  safeSetLocalStorage(DB_KEYS.CHALLENGES, JSON.stringify(SEED_CHALLENGES));
  safeSetLocalStorage(DB_KEYS.USER_CHALLENGE_REWARDS, JSON.stringify(SEED_USER_CHALLENGE_REWARDS));
  safeSetLocalStorage(DB_KEYS.USERS, JSON.stringify(SEED_USERS));
  safeSetLocalStorage(DB_KEYS.OPEN_TRIPS, JSON.stringify(SEED_OPEN_TRIPS));
  safeSetLocalStorage(DB_KEYS.NOTIFIKASI, JSON.stringify(SEED_NOTIFIKASI));
  safeSetLocalStorage(DB_KEYS.ORGANIZERS, JSON.stringify(SEED_ORGANIZERS));
  safeSetLocalStorage(DB_KEYS.OPEN_TRIP_TRANSACTIONS, JSON.stringify(SEED_OPEN_TRIP_TRANSACTIONS));
  safeSetLocalStorage(DB_KEYS.PACKING_TEMPLATES, JSON.stringify(SEED_PACKING_TEMPLATES));
  safeSetLocalStorage(DB_KEYS.WEATHER_MONITORING, JSON.stringify(SEED_WEATHER_MONITORING));
  safeSetLocalStorage(DB_KEYS.ADVENTURER_LEVELS, JSON.stringify(SEED_ADVENTURER_LEVELS));
  safeSetLocalStorage(
    DB_KEYS.LEVEL_SETTINGS,
    JSON.stringify({ level_step_point: DEFAULT_LEVEL_STEP_POINT, updated_at: new Date().toISOString() })
  );
  safeSetLocalStorage(DB_KEYS.USER_PROFILES, JSON.stringify(SEED_USER_PROFILES));
  safeSetLocalStorage(DB_KEYS.REGENCY_HEATMAP, JSON.stringify(SEED_REGENCY_HEATMAP));
  safeSetLocalStorage(DB_KEYS.SYSTEM_BENCHMARK, JSON.stringify(INITIAL_SYSTEM_BENCHMARK));
  safeSetLocalStorage(DB_KEYS.SOS_NEWS, JSON.stringify(SEED_SOS_NEWS));
  safeSetLocalStorage(DB_KEYS.SHUNLU_POIS, JSON.stringify(SEED_SHUNLU_POIS));
}

export function initializeAndMigrateDatabase(forceReset = false): void {
  try {
    const installedVersion = localStorage.getItem(DB_VERSION_KEY);
    if (forceReset || installedVersion !== CURRENT_DB_VERSION) {
      for (const k of LEGACY_KEYS_TO_PURGE) {
        localStorage.removeItem(k);
      }
      seedFreshV3Tables();
      localStorage.setItem(DB_VERSION_KEY, CURRENT_DB_VERSION);
    }
  } catch (err) {
    logSafeError('dbRepository.initializeAndMigrateDatabase', err);
  }
}

initializeAndMigrateDatabase();

// ============================================================================
// GENERIC TABLE HELPERS
// ============================================================================
export function readTable<T>(key: string, fallback: T[]): T[] {
  try {
    const raw = localStorage.getItem(key);
    if (!raw) return fallback;
    const parsed = JSON.parse(raw);
    return Array.isArray(parsed) ? parsed : fallback;
  } catch {
    return fallback;
  }
}

export function writeTable<T>(key: string, data: T[]): void {
  safeSetLocalStorage(key, JSON.stringify(data));
}

export function stripLegacyMedanFields(raw: IndikatorMedan & Record<string, unknown>, destId: string): IndikatorMedan {
  const rawList = Array.isArray(raw.facilities_list)
    ? Array.from(
        new Set(
          raw.facilities_list
            .map((v) => String(v || '').trim())
            .filter(Boolean)
        )
      )
    : undefined;
  const summaryFacilities =
    rawList && rawList.length > 0
      ? summarizeFacilitiesList(rawList)
      : raw.facilities || 'Toilet, Musala & Parkir Lengkap';

  const parsedFromText =
    (!rawList || rawList.length === 0) && raw.facilities
      ? parseFacilitiesListFromText(raw.facilities)
      : rawList;
  return {
    id: raw.id || `med-${destId}`,
    destination_id: destId,
    vehicle_access: raw.vehicle_access || 'Mobil OK',
    trekking_level:
      typeof raw.trekking_level === 'string'
        ? normalizeCanonicalTrekkingLevel(raw.trekking_level)
        : '',
    cellular_signal: normalizeCellularSignal(raw.cellular_signal) || undefined,
    facilities: summaryFacilities,
    facilities_list: parsedFromText,
    guide_need: normalizeGuideNeed(raw.guide_need),
    terrain_note: raw.terrain_note || raw.readiness_notes || '',
    readiness_notes: raw.readiness_notes || raw.terrain_note || '',
  };
}

export function resolveDestinationDifficulty(raw: Destination): DestinationDifficulty {
  if (raw.difficulty === 'Easy' || raw.difficulty === 'Medium' || raw.difficulty === 'Hard') {
    return raw.difficulty;
  }
  return inferDifficultyFromTrekking(raw.medan_indicator?.trekking_level, raw.is_hidden_gem);
}

export function stripLegacyDestinationFields(raw: Destination & Record<string, unknown>): Destination {
  const destCategories = readTable<Category>(DB_KEYS.CATEGORIES, SEED_CATEGORIES).filter(
    (c) => c.module_type === 'destination'
  );
  const matchedCat = destCategories.find(
    (c) =>
      (raw.category_id && c.id === raw.category_id) ||
      (raw.category && c.name.toLowerCase() === String(raw.category).trim().toLowerCase())
  );
  const resolvedCategoryName = matchedCat
    ? matchedCat.name
    : normalizeDestinationCategory(raw.category);
  const resolvedCategoryId = matchedCat
    ? matchedCat.id
    : raw.category_id && raw.category_id.startsWith('cat-') && !raw.category_id.startsWith('cat-dest-')
      ? raw.category_id
      : categoryNameToId(normalizeDestinationCategory(raw.category));

  const difficulty = resolveDestinationDifficulty(raw);
  const rawPoints = Number(raw.checkin_points);
  const checkin_points =
    Number.isFinite(rawPoints) && rawPoints > 0
      ? Math.round(rawPoints)
      : getRecommendedPointsForDifficulty(difficulty);
  const rawCheckinRadius = Number(raw.checkin_radius_m);
  const checkin_radius_m =
    Number.isFinite(rawCheckinRadius) && rawCheckinRadius >= 50
      ? Math.min(2000, Math.round(rawCheckinRadius))
      : DEFAULT_CHECKIN_RADIUS_M;

  const resolvedIcon = resolveDestinationIconItem(
    raw.icon_key,
    resolvedCategoryName,
    raw.name
  );

  const cleanGallery = Array.isArray(raw.gallery_images)
    ? Array.from(new Set(raw.gallery_images.map((u) => String(u || '').trim()).filter(Boolean)))
    : undefined;

  const clean: Destination = {
    id: raw.id,
    slug: raw.slug || toDestinationSlug(raw.name || raw.id),
    name: raw.name,
    category_id: resolvedCategoryId,
    category: resolvedCategoryName,
    icon_key: resolvedIcon.key,
    icon_asset: resolvedIcon.mobileAssetPath,
    province: raw.province || 'Sumatera Barat',
    province_code: raw.province_code || '13',
    city_regency: raw.city_regency || 'Kota Padang',
    sub_region: raw.sub_region ? String(raw.sub_region) : undefined,
    description: raw.description || '',
    latitude: Number(raw.latitude ?? -0.9471),
    longitude: Number(raw.longitude ?? 100.3543),
    geog: raw.geog || `SRID=4326;POINT(${Number(raw.longitude ?? 100.3543).toFixed(6)} ${Number(raw.latitude ?? -0.9471).toFixed(6)})`,
    elevation_m: raw.elevation_m,
    cover_image: raw.cover_image || '/assets/synced/panorama_sumbar_default.jpg',
    gallery_images: cleanGallery && cleanGallery.length > 0 ? cleanGallery : undefined,
    submitted_by_user_id: raw.submitted_by_user_id,
    submitted_by_name:
      raw.submitted_by_name ||
      (Array.isArray(raw.contributors) && raw.contributors[0]?.name
        ? raw.contributors[0].name
        : undefined),
    contributors: Array.isArray(raw.contributors) ? raw.contributors : undefined,
    distance_km: Number(raw.distance_km ?? 20),
    is_hidden_gem: Boolean(raw.is_hidden_gem || resolvedCategoryName === 'Hidden Gem'),
    verification_status: raw.verification_status,
    verified_at: raw.verified_at,
    notification_sent_at: raw.notification_sent_at,
    admin_notes: raw.admin_notes,
    contributor_name: raw.contributor_name,
    is_new: raw.is_new,
    opening_hours: raw.opening_hours || '08.00 - 17.00 WIB',
    difficulty,
    checkin_enabled: Boolean(raw.checkin_enabled),
    checkin_points,
    checkin_radius_m,
    operational_status:
      raw.operational_status === 'temporarily_closed' ||
      raw.operational_status === 'permanently_closed'
        ? raw.operational_status
        : 'active',
    closure_reason: raw.closure_reason,
    closed_at: raw.closed_at,
    is_new_highlight: Boolean(raw.is_new_highlight),
    new_until: raw.new_until,
    offline_radius_km:
      Number.isFinite(Number(raw.offline_radius_km)) && Number(raw.offline_radius_km) > 0
        ? Math.round(Number(raw.offline_radius_km))
        : Number.isFinite(Number(raw.offline_radius_m)) && Number(raw.offline_radius_m) >= 1000
          ? Math.round(Number(raw.offline_radius_m) / 1000)
          : 15,
    offline_radius_m:
      Number.isFinite(Number(raw.offline_radius_km)) && Number(raw.offline_radius_km) > 0
        ? Math.round(Number(raw.offline_radius_km) * 1000)
        : Number.isFinite(Number(raw.offline_radius_m)) && Number(raw.offline_radius_m) > 0
          ? Math.round(Number(raw.offline_radius_m))
          : 15000,
    weather_status: raw.weather_status,
    rating: typeof raw.rating === 'number' ? raw.rating : undefined,
    reviews_count: typeof raw.reviews_count === 'number' ? raw.reviews_count : undefined,
    created_at: raw.created_at,
    updated_at: raw.updated_at,
  };
  return clean;
}

