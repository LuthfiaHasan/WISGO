// ============================================================================
// DOMAIN TYPES: AUTH, USER & NOTIFIKASI — WEB ADMIN WISGO
// ============================================================================

export interface User {
  id: string;
  phone_number: string;
  full_name: string;
  role: 'admin' | 'admin_utama' | 'admin_dispar' | 'wisatawan' | 'mitra' | 'pokdarwis' | string;
  jenis_input?: string | null;
  created_at?: string | null;
  email?: string;
  agency?: string;
}

export interface AdminAuthCredentials {
  email: string;
  password: string;
  role?: string;
}

export interface AdminAuthResponse {
  token: string;
  expires_at: string;
  user: User & {
    email: string;
    agency: string;
  };
}

export interface Notifikasi {
  id: string;
  user_id?: string;
  notification_type?:
    | 'review_moderation'
    | 'new_tour_rejected'
    | 'pungli_action'
    | 'system'
    | string;
  title: string;
  message: string;
  reference_id?: string | null;
  is_read?: boolean;
  created_at: string;
  type?: string;
  broadcasted_at?: string;
  is_delivered?: boolean;
  target?: string;
  target_scope?: 'province' | 'radius' | 'all';
  target_province?: string;
  target_radius_km?: number;
  target_lat?: number;
  target_lng?: number;
  ref_id?: string;
}
export type SystemNotification = Notifikasi;
