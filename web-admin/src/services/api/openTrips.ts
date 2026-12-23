// ============================================================================
// API TRIP GO, VERIFIKASI KYC PENYELENGGARA, ESCROW, E-TIKET & CHAT GRUP
// ============================================================================

import axios from 'axios';
import type {
  EscrowStatus,
  OpenTrip,
  OpenTripOrganizer,
  OpenTripParticipantItem,
  OpenTripStatus,
  OpenTripTransaction,
  TripChatMessageItem,
} from '../../types/contract';
import {
  determineCategoryForDestination,
  normalizeDestinationCategory,
} from '../../data/mockDestinations';
import {
  OpenTripOrganizersRepo,
  OpenTripsRepo,
  OpenTripTransactionsRepo,
} from '../dbRepository';
import { apiClient } from './client';

// ============================================================================
// 4. TRIP GO RESMI (1 DESTINASI TUNGGAL & ESCROW TERVERIFIKASI)
// ============================================================================
interface BackendOpenTripModerationRow {
  trip?: Record<string, unknown>;
  kyc?: Record<string, unknown> | null;
  escrow_amount_idr?: number;
  escrow_status?: string;
  participants?: Array<Record<string, unknown>> | null;
}

function normalizeBackendEscrowStatus(raw?: unknown): EscrowStatus {
  const norm = String(raw || '').trim().toUpperCase();
  if (norm === 'DICAIRKAN_KE_PENYELENGGARA' || norm === 'RELEASED') {
    return 'DICAIRKAN_KE_PENYELENGGARA';
  }
  if (norm === 'DILAPORKAN_INSIDEN') {
    return 'DILAPORKAN_INSIDEN';
  }
  return 'DITAHAN_DI_ESCROW';
}

function normalizeBackendPaymentChannel(
  raw?: unknown
): 'QRIS' | 'WISGO_PAY' | 'VIRTUAL_ACCOUNT' | string {
  const norm = String(raw || '').trim().toUpperCase();
  if (norm === 'QRIS') return 'QRIS';
  if (norm === 'WISGO_PAY' || norm === 'WISGOPAY') return 'WISGO_PAY';
  if (norm === 'VIRTUAL_ACCOUNT' || norm === 'VA') return 'VIRTUAL_ACCOUNT';
  return norm || 'QRIS';
}

function mapBackendPaymentStatus(raw?: unknown): OpenTripTransaction['status'] {
  const norm = String(raw || '').trim().toUpperCase();
  if (norm === 'ESCROW_LOCKED' || norm === 'RELEASED') return 'BERHASIL';
  if (norm === 'REFUNDED') return 'REFUND';
  return 'MENUNGGU';
}

function mapBackendParticipantsToRoster(
  rawParticipants: Array<Record<string, unknown>> | null | undefined,
  tripId: string
): OpenTripParticipantItem[] {
  if (!Array.isArray(rawParticipants)) return [];
  return rawParticipants.map((p, idx) => {
    const userId = String(p.user_id || '').trim();
    const bookingCode = String(p.booking_code || '').trim();
    const seatCount = Math.max(1, Number(p.seat_count ?? 1) || 1);
    const totalPaid = Math.max(0, Number(p.total_paid ?? 0) || 0);
    return {
      id: userId || bookingCode || `part-${tripId}-${idx + 1}`,
      user_id: userId || undefined,
      name: String(p.full_name || 'Peserta Open Trip').trim(),
      phone_number: String(p.phone_number || '').trim() || undefined,
      booking_code: bookingCode,
      seat_count: seatCount,
      payment_method: normalizeBackendPaymentChannel(p.payment_method),
      total_paid: totalPaid,
      emergency_contact: String(p.emergency_contact || '').trim() || undefined,
      special_notes: String(p.special_notes || '').trim() || undefined,
      joined_at: p.joined_at ? String(p.joined_at) : undefined,
    };
  });
}

function normalizeBackendVerificationStatus(
  raw?: unknown
): 'pending_admin' | 'approved' | 'rejected' {
  const norm = String(raw || '').trim().toUpperCase();
  if (norm === 'PENDING_ADMIN') return 'pending_admin';
  if (norm === 'REJECTED') return 'rejected';
  return 'approved';
}

function mapBackendKycToOrganizer(
  kyc: Record<string, unknown>,
  fallbackTrip?: Record<string, unknown>
): OpenTripOrganizer {
  const ver = normalizeBackendVerificationStatus(kyc.kyc_status);
  const status: OpenTripOrganizer['status'] =
    ver === 'approved' ? 'Terverifikasi' : ver === 'rejected' ? 'Ditolak' : 'Menunggu';
  const ktpUrl = String(kyc.ktp_photo_url || '').trim() || undefined;
  const licenseUrl = String(kyc.license_photo_url || '').trim() || undefined;
  const phone = String(kyc.phone_wa || fallbackTrip?.contact_wa || '').trim();
  const fullName = String(kyc.full_name || fallbackTrip?.host_name || 'Penyelenggara WISGO').trim();
  return {
    id: String(kyc.user_id || fallbackTrip?.user_id || `org-${Date.now()}`),
    name: fullName,
    agency_name: fullName,
    phone_number: phone,
    phone,
    doc_ktp_url: ktpUrl,
    doc_guide_cert_url: licenseUrl,
    status,
    submitted_at: String(kyc.created_at || fallbackTrip?.created_at || new Date().toISOString()),
    verified_at: kyc.verified_at ? String(kyc.verified_at) : undefined,
    notes: String(kyc.rejection_reason || '').trim() || undefined,
    is_verified: ver === 'approved',
    verification_badge: ver === 'approved' ? 'Penyelenggara Terverifikasi' : 'Menunggu Verifikasi',
    ktp_status: ktpUrl ? 'Terunggah' : 'Belum Unggah',
    ktp_upload_status: ktpUrl ? 'Terunggah' : 'Belum Unggah',
    license_number: String(kyc.license_number || '').trim() || undefined,
    social_media: String(kyc.social_media || fallbackTrip?.host_social_media || '').trim() || undefined,
    experience_years:
      String(kyc.experience_years || fallbackTrip?.host_experience || '').trim() || undefined,
  };
}

function mapBackendModerationItemToOpenTrip(row: BackendOpenTripModerationRow): OpenTrip {
  const trip = (row.trip || {}) as Record<string, unknown>;
  const kyc = (row.kyc || null) as Record<string, unknown> | null;
  const ver = normalizeBackendVerificationStatus(trip.verification_status);
  const status: OpenTripStatus =
    ver === 'pending_admin' ? 'Menunggu' : ver === 'rejected' ? 'Ditolak' : 'Terverifikasi';

  const destRoute = String(trip.destination_route || 'Sumatera Barat').trim();
  const rawCategory = String(trip.category || '').trim();
  const travelCategory = normalizeDestinationCategory(
    rawCategory || determineCategoryForDestination(destRoute)
  );
  const diffLevel = String(trip.difficulty_level || 'Medium').trim();
  const rawIncludes = Array.isArray(trip.includes) ? trip.includes.map((x) => String(x)) : [];
  const rawExcludes = Array.isArray(trip.excludes) ? trip.excludes.map((x) => String(x)) : [];
  const rawOfflineRules = Array.isArray(trip.offline_rules)
    ? (trip.offline_rules as Array<Record<string, unknown>>).map((r) => ({
        title: String(r.title || '').trim(),
        ruleDescription: String(r.rule_description || r.ruleDescription || '').trim(),
        iconCode: r.icon_code ? String(r.icon_code) : undefined,
      }))
    : [];
  const rawRundown = Array.isArray(trip.rundown)
    ? (trip.rundown as Array<Record<string, unknown>>).map((r, idx) => ({
        day: Math.max(1, Number(r.day ?? 1) || 1),
        time: String(r.time || r.time_slot || `Sesi ${idx + 1}`).trim(),
        activity: String(r.activity || '').trim(),
      }))
    : [];

  const ktpUrl = String(kyc?.ktp_photo_url || '').trim() || undefined;
  const licensePhotoUrl = String(kyc?.license_photo_url || '').trim() || undefined;
  const meetingLat = Number(trip.meeting_point_lat ?? 0);
  const meetingLng = Number(trip.meeting_point_lng ?? 0);
  const tripId = String(trip.id || '');
  const participantRoster = mapBackendParticipantsToRoster(row.participants, tripId);
  const quotaMaxRaw = Number(trip.quota_max ?? 0);
  const quotaFilledRaw = Number(trip.quota_filled ?? 0);
  const escrowAmountIDR = Math.max(0, Number(row.escrow_amount_idr ?? 0) || 0);
  const escrowStatus = normalizeBackendEscrowStatus(row.escrow_status);

  return {
    id: tripId,
    user_id: String(trip.user_id || ''),
    title: String(trip.title || `Eksplorasi ${destRoute}`),
    singleDestination: destRoute,
    destination_id: String(trip.destination_id || ''),
    destination_name: destRoute,
    destination_route: destRoute,
    travel_category: travelCategory,
    departure_date: String(trip.departure_date || new Date().toISOString()),
    available_seats: Number(trip.available_seats ?? 8),
    quota_max: Number.isFinite(quotaMaxRaw) && quotaMaxRaw > 0 ? quotaMaxRaw : undefined,
    quota_filled: Number.isFinite(quotaFilledRaw) && quotaFilledRaw >= 0 ? quotaFilledRaw : 0,
    cost_per_person: Number(trip.cost_per_person ?? 0),
    contact_wa: String(trip.contact_wa || kyc?.phone_wa || ''),
    trip_leader_name: String(
      trip.host_name || kyc?.full_name || 'Penyelenggara WISGO'
    ).trim(),
    status,
    meeting_point_name: String(trip.meeting_point_name || 'Titik Kumpul Penyelenggara'),
    meeting_point_address: String(trip.meeting_point_address || 'Sumatera Barat'),
    meeting_point_lat: Number.isFinite(meetingLat) ? meetingLat : 0,
    meeting_point_lng: Number.isFinite(meetingLng) ? meetingLng : 0,
    meeting_point_gmaps_url: String(trip.google_maps_url || ''),
    meeting_point_coords:
      meetingLat !== 0 || meetingLng !== 0
        ? `${meetingLat.toFixed(5)}, ${meetingLng.toFixed(5)}`
        : undefined,
    external_activity_terms: '',
    includes: rawIncludes,
    excludes: rawExcludes,
    sop_rules: rawOfflineRules
      .filter((r) => r.title || r.ruleDescription)
      .map((r) => (r.ruleDescription ? `${r.title}: ${r.ruleDescription}` : r.title)),
    verification_status: ver,
    verification_rejection_reason:
      String(trip.admin_rejection_reason || '').trim() || undefined,
    difficulty_level: diffLevel,
    organizer_instagram:
      String(trip.host_social_media || kyc?.social_media || '').trim() || undefined,
    is_hard_track: diffLevel.toLowerCase() === 'hard',
    organizer_ktp_uploaded: Boolean(ktpUrl),
    organizer_ktp_url: ktpUrl,
    organizer_license_number: String(kyc?.license_number || '').trim() || undefined,
    organizer_license_photo_url: licensePhotoUrl,
    organizer_experience:
      String(trip.host_experience || kyc?.experience_years || '').trim() || undefined,
    participant_roster: participantRoster,
    readiness_stage: 'jadwal',
    escrow_status: escrowStatus,
    escrow_amount_idr: escrowAmountIDR,
    offline_rules: rawOfflineRules,
    organizer: kyc ? mapBackendKycToOrganizer(kyc, trip) : undefined,
    trip_planner: {
      checklist: [],
      packing_checklist: [],
      itinerary: rawRundown,
      messages: [],
    },
    created_at: trip.created_at ? String(trip.created_at) : null,
  };
}

export interface OpenTripPlannerDetailsResult {
  itinerary: Array<{ day: number; time: string; activity: string }>;
  packing_checklist: string[];
  checklist: string[];
  online: boolean;
}

/**
 * Mengambil detail rencana perjalanan Trip Go (rundown, barang bawaan, & persiapan penyelenggara)
 * langsung dari backend agar modal Rencana & Persiapan selalu sinkron dengan data Mobile/DB.
 */
export async function fetchOpenTripPlannerDetails(
  tripId: string
): Promise<OpenTripPlannerDetailsResult> {
  const safeId = encodeURIComponent(tripId.trim());
  const [rundownRes, packingRes, readinessRes] = await Promise.allSettled([
    apiClient.get(`/community/shared-trips/${safeId}/rundown`, { timeout: 8000 }),
    apiClient.get(`/community/shared-trips/${safeId}/packing`, { timeout: 8000 }),
    apiClient.get(`/community/shared-trips/${safeId}/readiness`, { timeout: 8000 }),
  ]);

  let online = false;
  const itinerary: Array<{ day: number; time: string; activity: string }> = [];
  const packing_checklist: string[] = [];
  const checklist: string[] = [];

  if (rundownRes.status === 'fulfilled' && rundownRes.value.status < 300) {
    online = true;
    const raw = rundownRes.value.data?.data?.rundown;
    if (Array.isArray(raw)) {
      raw.forEach((r: Record<string, unknown>, idx: number) => {
        const act = String(r.activity || '').trim();
        if (!act) return;
        const loc = String(r.location || '').trim();
        itinerary.push({
          day: Math.max(1, Number(r.day ?? 1) || 1),
          time: String(r.time || r.time_slot || `Sesi ${idx + 1}`).trim(),
          activity: loc ? `${act} (${loc})` : act,
        });
      });
    }
  }

  if (packingRes.status === 'fulfilled' && packingRes.value.status < 300) {
    online = true;
    const raw = packingRes.value.data?.data?.items;
    if (Array.isArray(raw)) {
      raw.forEach((item: Record<string, unknown>) => {
        const name = String(item.item_name || item.name || item.title || '').trim();
        if (!name) return;
        const isReq = item.is_required === true;
        packing_checklist.push(isReq ? `${name} (Wajib)` : name);
      });
    }
  }

  if (readinessRes.status === 'fulfilled' && readinessRes.value.status < 300) {
    online = true;
    const raw = readinessRes.value.data?.data?.readiness;
    if (Array.isArray(raw)) {
      raw.forEach((item: Record<string, unknown>) => {
        const title = String(item.title || item.name || '').trim();
        if (!title) return;
        const cat = String(item.category || '').trim();
        const done = item.is_done === true;
        const prefix = done ? '[Selesai] ' : '';
        checklist.push(cat ? `${prefix}${title} · ${cat}` : `${prefix}${title}`);
      });
    }
  }

  return { itinerary, packing_checklist, checklist, online };
}

export async function fetchAdminOpenTripsWithBridge(): Promise<{
  trips: OpenTrip[];
  organizers: OpenTripOrganizer[];
  online: boolean;
  error?: string;
}> {
  try {
    const res = await apiClient.get('/admin/community/shared-trips', { timeout: 10000 });
    const rawItems = res.data?.data?.items;
    if (res.status >= 200 && res.status < 300 && Array.isArray(rawItems)) {
      const items = rawItems as BackendOpenTripModerationRow[];
      const trips = items.map(mapBackendModerationItemToOpenTrip);
      const orgMap = new Map<string, OpenTripOrganizer>();
      for (const row of items) {
        if (row.kyc && typeof row.kyc === 'object') {
          const org = mapBackendKycToOrganizer(row.kyc, row.trip);
          if (!orgMap.has(org.id)) orgMap.set(org.id, org);
        }
      }
      return { trips, organizers: Array.from(orgMap.values()), online: true };
    }
  } catch (err) {
    const message = axios.isAxiosError(err)
      ? String((err.response?.data as { message?: string } | undefined)?.message || err.message)
      : 'Gagal terhubung ke Backend Go';
    return {
      trips: OpenTripsRepo.getAll(),
      organizers: OpenTripOrganizersRepo.getAll(),
      online: false,
      error: message,
    };
  }
  return {
    trips: OpenTripsRepo.getAll(),
    organizers: OpenTripOrganizersRepo.getAll(),
    online: false,
    error: 'Format respons moderasi Open Trip tidak valid',
  };
}

export async function verifyAdminOpenTripWithBridge(
  tripId: string,
  decision: 'approved' | 'rejected',
  reason?: string
): Promise<{
  ok: boolean;
  online: boolean;
  message: string;
  trip?: OpenTrip;
}> {
  const action = decision === 'approved' ? 'approve' : 'reject';
  try {
    const res = await apiClient.post(
      `/admin/community/shared-trips/${encodeURIComponent(tripId)}/verify`,
      {
        action,
        rejection_reason: decision === 'rejected' ? (reason || '').trim() : '',
      },
      { timeout: 10000 }
    );
    const data = res.data?.data as BackendOpenTripModerationRow | undefined;
    const mapped = data?.trip ? mapBackendModerationItemToOpenTrip(data) : undefined;
    return {
      ok: true,
      online: true,
      message: String(
        res.data?.message ||
          (decision === 'approved'
            ? 'Pengajuan Open Trip disetujui & tersimpan di database.'
            : 'Pengajuan Open Trip ditolak & tersimpan di database.')
      ),
      trip: mapped,
    };
  } catch (err) {
    if (axios.isAxiosError(err)) {
      const serverMsg = (err.response?.data as { message?: string } | undefined)?.message;
      return {
        ok: false,
        online: Boolean(err.response),
        message:
          serverMsg ||
          (err.response?.status === 401 || err.response?.status === 403
            ? 'Sesi Admin tidak valid atau kedaluwarsa. Silakan login ulang.'
            : 'Gagal menyimpan keputusan verifikasi ke server Backend Go.'),
      };
    }
    return {
      ok: false,
      online: false,
      message: 'Gagal menghubungi server Backend Go.',
    };
  }
}

export async function fetchProtectedKycImageBlobUrl(rawUrl?: string): Promise<string | null> {
  const trimmed = (rawUrl || '').trim();
  if (!trimmed) return null;
  const isProtectedAdminFile = trimmed.includes('/admin/community/kyc-files/');
  if (
    !isProtectedAdminFile &&
    (trimmed.startsWith('http://') ||
      trimmed.startsWith('https://') ||
      trimmed.startsWith('data:image/'))
  ) {
    return trimmed;
  }
  const relativePath = trimmed.replace(/^https?:\/\/[^/]+/i, '').replace(/^\/api\/v1/, '');
  try {
    const res = await apiClient.get(relativePath, {
      responseType: 'blob',
      timeout: 15000,
    });
    if (res.data instanceof Blob && res.data.size > 0) {
      return URL.createObjectURL(res.data);
    }
    return null;
  } catch {
    return null;
  }
}

export async function fetchAdminOpenTripPaymentsWithBridge(filters?: {
  tripId?: string;
  status?: 'PENDING_PAYMENT' | 'ESCROW_LOCKED' | 'RELEASED' | 'REFUNDED' | string;
}): Promise<{
  payments: OpenTripTransaction[];
  totalRevenue: number;
  online: boolean;
  error?: string;
}> {
  try {
    const params: Record<string, string> = {};
    if (filters?.tripId) params.trip_id = filters.tripId;
    if (filters?.status) params.status = filters.status;

    const res = await apiClient.get<{
      status?: string;
      message?: string;
      data?: {
        total?: number;
        total_revenue?: number;
        payments?: Array<Record<string, unknown>> | null;
      };
    }>('/admin/community/payments', {
      params: Object.keys(params).length > 0 ? params : undefined,
      timeout: 10000,
    });

    const data = res.data?.data;
    if (res.status >= 200 && res.status < 300 && data && typeof data === 'object') {
      const rawList = Array.isArray(data.payments) ? data.payments : [];
      const payments: OpenTripTransaction[] = rawList.map((p, idx) => {
        const rawStatus = String(p.status || 'PENDING_PAYMENT').trim().toUpperCase();
        const bookingCode = String(p.booking_code || p.id || '').trim();
        const paidAtRaw = p.paid_at ? String(p.paid_at) : '';
        const createdAtRaw = p.created_at ? String(p.created_at) : new Date().toISOString();
        const tripTitle =
          String(p.trip_title || '').trim() ||
          String(p.destination_route || '').trim() ||
          'Open Trip WISGO';
        return {
          id: String(p.id || `pay-${idx + 1}`),
          transaction_code: bookingCode,
          trip_id: String(p.trip_id || ''),
          trip_title: tripTitle,
          destination_route: String(p.destination_route || '').trim() || undefined,
          user_id: String(p.user_id || '').trim() || undefined,
          participant_name: String(p.full_name || 'Peserta Open Trip').trim(),
          participant_phone: String(p.phone_number || '').trim(),
          emergency_contact: String(p.emergency_contact || '').trim() || undefined,
          special_notes: String(p.special_notes || '').trim() || undefined,
          seats_booked: Math.max(1, Number(p.seats ?? 1) || 1),
          amount_idr: Math.max(0, Number(p.amount ?? 0) || 0),
          payment_channel: normalizeBackendPaymentChannel(p.payment_method),
          status: mapBackendPaymentStatus(rawStatus),
          raw_status: rawStatus,
          // Keamanan Read-Only Audit: gunakan booking_code (JANGAN tampilkan qr_ticket_code mentah di Web Admin)
          eticket_code: bookingCode || undefined,
          eticket_issued_at: paidAtRaw || undefined,
          paid_at: paidAtRaw || createdAtRaw,
          redeemed_at: p.redeemed_at ? String(p.redeemed_at) : null,
          refunded_at: p.refunded_at ? String(p.refunded_at) : null,
        };
      });

      const computedRevenue = payments
        .filter((tx) => tx.status === 'BERHASIL')
        .reduce((sum, tx) => sum + tx.amount_idr, 0);
      const totalRevenue =
        typeof data.total_revenue === 'number' && Number.isFinite(data.total_revenue)
          ? Math.max(0, data.total_revenue)
          : computedRevenue;

      return { payments, totalRevenue, online: true };
    }
  } catch (err) {
    // Jika server merespons (mode live aktif namun 401/403/500), JANGAN fallback ke data dummy mockDatabaseV2
    if (axios.isAxiosError(err) && err.response) {
      const serverMsg = (err.response.data as { message?: string } | undefined)?.message;
      return {
        payments: [],
        totalRevenue: 0,
        online: true,
        error: serverMsg || `Gagal memuat transaksi (HTTP ${err.response.status}).`,
      };
    }
    const message = axios.isAxiosError(err)
      ? err.message
      : 'Gagal memuat transaksi pembayaran Open Trip dari Backend Go';
    const fallback = OpenTripTransactionsRepo.getAll();
    const fallbackRevenue = fallback
      .filter((tx) => tx.status === 'BERHASIL')
      .reduce((sum, tx) => sum + tx.amount_idr, 0);
    return {
      payments: fallback,
      totalRevenue: fallbackRevenue,
      online: false,
      error: message,
    };
  }

  return {
    payments: [],
    totalRevenue: 0,
    online: true,
    error: 'Format respons transaksi pembayaran Open Trip tidak valid',
  };
}

export async function fetchOpenTrips(): Promise<OpenTrip[]> {
  const res = await fetchAdminOpenTripsWithBridge();
  return res.trips;
}

export async function fetchTripChatMessagesWithBridge(tripId: string): Promise<{
  messages: TripChatMessageItem[];
  online: boolean;
  retentionDays: number;
  autoPurgedCount: number;
}> {
  try {
    const res = await apiClient.get(`/trips/${encodeURIComponent(tripId)}/chat`);
    const raw = res.data?.messages as Array<Record<string, unknown>> | undefined;
    if (res.status >= 200 && res.status < 300 && Array.isArray(raw)) {
      const mapped: TripChatMessageItem[] = raw.map((m) => ({
        id: String(m.id || `msg-${Date.now()}`),
        user_id: m.user_id ? String(m.user_id) : undefined,
        sender_name: String(m.sender_name || 'Peserta'),
        sender_role: String(m.sender_role) === 'Host' ? 'Host' : 'Peserta',
        message: String(m.message || ''),
        timestamp: String(m.created_at || m.timestamp || new Date().toISOString()),
        expires_at: m.expires_at ? String(m.expires_at) : undefined,
        is_pinned_notice: Boolean(m.is_pinned_notice),
      }));
      return {
        messages: mapped,
        online: true,
        retentionDays: Number(res.data?.retention_days ?? 90),
        autoPurgedCount: Number(res.data?.auto_purged_count ?? 0),
      };
    }
  } catch {
    // Fallback ke cache lokal V3
  }
  const localTrip = OpenTripsRepo.getAll().find((t) => t.id === tripId);
  return {
    messages: localTrip?.trip_planner?.messages || [],
    online: false,
    retentionDays: 90,
    autoPurgedCount: 0,
  };
}

export async function purgeExpiredTripChatsWithBridge(): Promise<{
  online: boolean;
  purgedCount: number;
}> {
  try {
    const res = await apiClient.delete('/trips/chat/purge-expired');
    if (res.status >= 200 && res.status < 300) {
      return {
        online: true,
        purgedCount: Number(res.data?.auto_purged_count ?? 0),
      };
    }
  } catch {
    // Backend offline
  }
  return { online: false, purgedCount: 0 };
}

export async function updateOpenTripStatus(
  tripId: string,
  status: OpenTripStatus
): Promise<OpenTrip[]> {
  const existing = OpenTripsRepo.getAll().find((t) => t.id === tripId);
  if (!existing) return OpenTripsRepo.getAll();
  return OpenTripsRepo.save({ ...existing, status });
}

