// ============================================================================
// DOMAIN TYPES: GAMIFIKASI, PASPOR DIGITAL, LEVEL, JEJAK WISGO & SHARE CARD
// ============================================================================

import type { MasterDestinationCategory } from './destination';

export type JejakWisgoSource =
  | 'GPS_CHECKIN'
  | 'CHALLENGE_REWARD'
  | 'ADMIN_VERIFY'
  | 'TRIP_GO'
  | 'TICKET_SCAN';

export type ChallengeCategoryType = string;
export type ChallengeRewardType = string;

export interface LevelSettings {
  level_step_point: number;
  updated_at?: string;
}

export interface SavedPlace {
  id: string;
  user_id: string;
  destination_id: string;
  created_at: string | null;
}

export interface StempVisit {
  id: string;
  user_id: string;
  destination_id: string;
  passport_code?: string; // e.g. CHL-BKT-01
  checked_in_at: string | null;
  is_gps_valid: boolean;
}

export interface DigitalPassportSpot {
  code: string; // CHL-BKT-01 .. CHL-LBH-10
  destination_id: string;
  destination_title: string;
  region: string;
  icon_symbol: string;
  cultural_quote: string;
}

export interface PassportSpotConfig {
  id: string;
  name: string;
  regency: string;
  latitude: number;
  longitude: number;
  badge_name: string;
  qr_placard_code?: string;
  xp_reward?: number;
  xp_earned?: number;
  checkin_radius_m?: number;
  is_completed?: boolean;
  completed_at?: string | null;
  // Optional UI compatibility aliases matching DigitalPassportSpot
  code?: string;
  destination_id?: string;
  destination_title?: string;
  region?: string;
  icon_symbol?: string;
  cultural_quote?: string;
}

export interface AdminIconicSpotInput {
  destination_id: string;
  badge_name?: string;
  sort_order?: number;
  xp_reward?: number;
}

export interface Challenge {
  id: string;
  created_by_admin_id?: string;
  title: string;
  checkin_tagline?: string;
  category?: MasterDestinationCategory | string;
  description: string;
  target_destination_count: number;
  target_destination_ids?: string[];
  gps_radius_m?: number;
  reward_title: string;
  reward_type: string;
  reward_points: number;
  duration_days?: number;
  target_destinations?: string[];
  participant_count?: number;
  completed_count?: number;
  is_active: boolean;
  created_at: string;
  updated_at?: string;
  expires_at?: string | null;
}
export type ChecklistChallenge = Challenge;
export type TouristChallenge = Challenge;

export interface UpsertChallengePayload {
  title: string;
  checkin_tagline: string;
  category: string;
  description: string;
  target_destination_count: number;
  target_destination_ids: string[];
  target_destinations: string[];
  reward_title: string;
  reward_type: string;
  reward_points: number;
  duration_days: number;
  is_active?: boolean;
}

export interface UserChallengeReward {
  id: string;
  challenge_id: string;
  challenge_title?: string;
  user_id: string;
  user_name?: string;
  tourist_name: string;
  tourist_phone: string;
  progress_count: number;
  target_destination_count: number;
  target_count?: number;
  status: 'DALAM_PROGRES' | 'SIAP_KLAIM' | 'HADIAH_TERKIRIM';
  jenis_reward: string;
  reward: string;
  certificate_code?: string | null;
  certificate_url?: string | null;
  completed_at?: string | null;
  claimed_at?: string | null;
  approved_at?: string | null;
  reward_notes?: string;
}
export type TouristChecklistClaim = UserChallengeReward;

export type AdventurerLevelName =
  | 'Pemula'
  | 'Penjelajah'
  | 'Petualang'
  | 'Perintis'
  | 'Pengelana';

export interface AdventurerLevelConfig {
  level: 1 | 2 | 3 | 4 | 5;
  star_grade: 1 | 2 | 3 | 4 | 5;
  name: AdventurerLevelName;
  title: string;
  min_contributions: number;
  min_trips: number;
  min_checkpoints?: number;
  min_xp: number;
  max_xp: number;
  badge_icon: string;
  badge_color: string;
  perk_description: string;
}

export interface UpdateAdventurerLevelPayload {
  name?: string;
  title: string;
  min_trips: number;
  min_checkpoints: number;
  min_xp: number;
  max_xp: number;
  badge_icon?: string;
  badge_color?: string;
  perk_description: string;
}

export type BackendJejakSource = 'GPS_CHECKIN' | 'CHALLENGE_REWARD' | 'ADMIN_VERIFY';

export interface JejakHistoryItem {
  id?: string;
  date: string;
  destination_id?: string;
  destination_name: string;
  city_regency?: string;
  source: JejakWisgoSource;
  stamp_number: number;
  xp_earned: number;
  badge_title?: string;
  notes?: string;
  status: 'verified' | 'pending';
}

export interface UserProfileExperience {
  id: string;
  user_id: string;
  full_name: string;
  email: string;
  phone_number: string;
  google_avatar?: string;
  is_google_auth?: boolean;
  current_level: 1 | 2 | 3 | 4 | 5;
  star_grade?: 1 | 2 | 3 | 4 | 5;
  level_name: AdventurerLevelName | string;
  visited_count: number;
  approved_proposals?: number;
  review_report_count?: number;
  hosted_trips_count?: number;
  total_contributions?: number;
  contributor_tier_level?: 1 | 2 | 3;
  contributor_tier?: string;
  origin?: string;
  deletion_scheduled_at?: string | null;
  deleted_at?: string | null;
  total_trips: number;
  total_xp: number;
  last_active_at: string;
  experience_history: JejakHistoryItem[];
}

export interface VerifyUserXPPayload {
  destination_id?: string;
  destination_name: string;
  xp_delta: number;
  badge_title?: string;
  notes?: string;
}

export interface PostingShareTemplate {
  id: string;
  template_name: string;
  watermark_text: string;
  qr_download_url: string;
  qr_image_url: string;
  background_banner_url: string;
  badge_placeholder_text: string;
  preview_mode: 'transparent_sticker' | 'full_card';
}

export interface UpdateShareTemplatePayload {
  template_name?: string;
  watermark_text: string;
  qr_download_url: string;
  background_banner_url?: string;
  badge_placeholder_text?: string;
}

export interface UserShareCard {
  id: string;
  user_id: string;
  trip_id?: string;
  destination_id?: string;
  destination_name?: string;
  location_region?: string;
  category_badge?: string;
  mode: 'transparent_sticker' | 'full_card' | 'explorer_footprint_card' | string;
  show_qr_code: boolean;
  custom_photo_url?: string;
  proposer_name?: string;
  caption?: string;
  tagline?: string;
  svg_url?: string;
  png_url?: string;
  created_at: string;
}
