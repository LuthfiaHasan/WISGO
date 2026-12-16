// ============================================================================
// DOMAIN TYPES: TRIP GO, PENYELENGGARA KYC, ESCROW & TRANSAKSI
// ============================================================================

import type { MasterDestinationCategory } from './destination';

export type OpenTripStatus = 'Terverifikasi' | 'Menunggu' | 'Ditangguhkan' | string;

export type EscrowStatus =
  | 'DITAHAN_DI_ESCROW'
  | 'DICAIRKAN_KE_PENYELENGGARA'
  | 'DILAPORKAN_INSIDEN';

export type TripVerificationStatus = 'pending_admin' | 'approved' | 'rejected';

export type TripReadinessStage = 'jadwal' | 'persiapan' | 'barang_bawaan' | 'terfinalisasi';

export interface TripChatMessageItem {
  id: string;
  sender_name: string;
  sender_role: 'Host' | 'Peserta';
  message: string;
  user_id?: string;
  timestamp: string;
  expires_at?: string;
  is_pinned_notice?: boolean;
}

export interface OpenTripParticipantItem {
  id: string;
  user_id?: string;
  name: string;
  phone_number?: string;
  booking_code: string;
  qr_ticket_code?: string;
  seat_count: number;
  payment_method: string;
  total_paid: number;
  emergency_contact?: string;
  special_notes?: string;
  joined_at?: string;
  is_schedule_ready?: boolean;
  readiness_done?: number;
  readiness_total?: number;
  packing_done?: number;
  packing_total?: number;
  is_finalized?: boolean;
  is_checked_in_at_meeting_point?: boolean;
}

export interface OrganizerReviewItem {
  id: string;
  organizer_id: string;
  organizer_name: string;
  trip_title: string;
  reviewer_name: string;
  rating: number;
  comment: string;
  created_at: string;
}

export interface OpenTripOrganizer {
  id: string;
  name: string;
  agency_name: string;
  phone_number: string;
  phone?: string;
  doc_ktp_url?: string;
  doc_sk_pokdarwis_url?: string;
  doc_guide_cert_url?: string;
  status: 'Menunggu' | 'Terverifikasi' | 'Ditolak';
  submitted_at: string;
  verified_at?: string;
  notes?: string;
  is_verified?: boolean;
  verification_badge?: string;
  ktp_status?: string;
  ktp_upload_status?: string;
  face_verification_status?: string;
  license_number?: string;
  special_competency?: string;
  rating?: number;
  completed_trips?: number;
  social_media?: string;
  experience_years?: string;
  escrow_protection_note?: string;
}

export interface OpenTrip {
  id: string;
  user_id: string;
  title: string;
  singleDestination: string;
  destination_id: string;
  destination_name: string;
  destination_route: string;
  travel_category: MasterDestinationCategory;
  departure_date: string;
  available_seats: number;
  quota_max?: number;
  quota_filled?: number;
  cost_per_person: number;
  contact_wa: string;
  trip_leader_name: string;
  status: OpenTripStatus;
  meeting_point_name: string;
  meeting_point_address: string;
  meeting_point_lat: number;
  meeting_point_lng: number;
  meeting_point_gmaps_url: string;
  meeting_point_coords?: string;
  external_activity_terms: string;
  includes: string[];
  excludes: string[];
  sop_rules?: string[];
  verification_status?: TripVerificationStatus;
  verification_rejection_reason?: string;
  difficulty_level?: string;
  organizer_instagram?: string;
  is_hard_track?: boolean;
  organizer_ktp_uploaded?: boolean;
  organizer_ktp_url?: string;
  organizer_ktp_size_kb?: number;
  organizer_face_verified?: boolean;
  organizer_license_number?: string;
  organizer_license_photo_url?: string;
  organizer_experience?: string;
  participant_roster?: OpenTripParticipantItem[];
  organizer_reviews?: OrganizerReviewItem[];
  readiness_stage?: TripReadinessStage;
  is_finalized?: boolean;
  escrow_status: EscrowStatus;
  escrow_amount_idr: number;
  offline_rules: {
    title: string;
    ruleDescription: string;
    iconCode?: string;
  }[];
  organizer?: OpenTripOrganizer;
  trip_planner: {
    checklist: string[];
    packing_checklist: string[];
    itinerary: { day: number; time: string; activity: string }[];
    messages?: TripChatMessageItem[];
  };
  created_at?: string | null;
}
export type OpenTripItem = OpenTrip;

export interface OpenTripTransaction {
  id: string;
  transaction_code: string;
  trip_id: string;
  trip_title: string;
  destination_route?: string;
  user_id?: string;
  participant_name: string;
  participant_phone: string;
  emergency_contact?: string;
  special_notes?: string;
  seats_booked: number;
  amount_idr: number;
  payment_channel: 'QRIS' | 'WISGO_PAY' | 'VIRTUAL_ACCOUNT' | string;
  status: 'BERHASIL' | 'MENUNGGU' | 'REFUND';
  raw_status?: 'PENDING_PAYMENT' | 'ESCROW_LOCKED' | 'RELEASED' | 'REFUNDED' | string;
  eticket_code?: string;
  eticket_issued_at?: string;
  paid_at: string;
  redeemed_at?: string | null;
  refunded_at?: string | null;
}

export interface PackingTemplate {
  id: string;
  category_name: MasterDestinationCategory | string;
  item_name: string;
  is_mandatory: boolean;
  notes?: string;
}
