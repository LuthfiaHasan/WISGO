// ============================================================================
// REPOSITORY: TRIP GO, PENYELENGGARA KYC, TRANSAKSI ESCROW & PACKING TEMPLATES
// ============================================================================

import type {
  EscrowStatus,
  OpenTrip,
  OpenTripOrganizer,
  OpenTripStatus,
  OpenTripTransaction,
  PackingTemplate,
  TripReadinessStage,
} from '../../types/contract';
import {
  SEED_OPEN_TRIPS,
  SEED_OPEN_TRIP_TRANSACTIONS,
  SEED_ORGANIZERS,
  SEED_PACKING_TEMPLATES,
} from '../../data/mockDatabaseV2';
import {
  determineCategoryForDestination,
  normalizeDestinationCategory,
} from '../../data/mockDestinations';
import { DB_KEYS, readTable, writeTable } from './storage';
import { NotifikasiRepo } from './notificationsRepo';

// ============================================================================
// 16. TRIP GO, PENYELENGGARA, ESCROW & PACKING TEMPLATES
// ============================================================================
export const OpenTripsRepo = {
  getAll: (): OpenTrip[] => {
    const raw = readTable<OpenTrip>(DB_KEYS.OPEN_TRIPS, SEED_OPEN_TRIPS);
    // Pastikan seed trp-004 (pending_admin) tersedia untuk pengujian alur verifikasi 5-langkah jika belum ada di cache lama
    const hasPendingSeed = raw.some((t) => t.id === 'trp-004');
    const merged = hasPendingSeed
      ? raw
      : [...raw, ...SEED_OPEN_TRIPS.filter((s) => s.id === 'trp-004')];
    return merged.map((t) => ({
      ...t,
      verification_status:
        t.verification_status ||
        (t.status === 'Menunggu' ? 'pending_admin' : t.status === 'Ditolak' ? 'rejected' : 'approved'),
      readiness_stage: t.readiness_stage || (t.is_finalized ? 'terfinalisasi' : 'persiapan'),
    }));
  },
  save: (trip: OpenTrip): OpenTrip[] => {
    const list = OpenTripsRepo.getAll();
    const idx = list.findIndex((t) => t.id === trip.id);
    const updated = [...list];
    const normalized: OpenTrip = {
      ...trip,
      travel_category: normalizeDestinationCategory(trip.travel_category),
      verification_status: trip.verification_status || 'approved',
      readiness_stage: trip.readiness_stage || 'jadwal',
      created_at: trip.created_at || new Date().toISOString(),
    };
    if (idx >= 0) updated[idx] = normalized;
    else updated.unshift(normalized);
    writeTable(DB_KEYS.OPEN_TRIPS, updated);
    return updated;
  },
  delete: (id: string): OpenTrip[] => {
    const filtered = OpenTripsRepo.getAll().filter((t) => t.id !== id);
    writeTable(DB_KEYS.OPEN_TRIPS, filtered);
    return filtered;
  },
  verifyTripSubmission: (
    id: string,
    decision: 'approved' | 'rejected',
    reason?: string
  ): OpenTrip[] => {
    let targetTrip: OpenTrip | undefined;
    const updated = OpenTripsRepo.getAll().map((t) => {
      if (t.id !== id) return t;
      targetTrip = {
        ...t,
        verification_status: decision,
        status: decision === 'approved' ? 'Terverifikasi' : 'Ditolak',
        verification_rejection_reason: decision === 'rejected' ? reason || 'Dokumen verifikasi belum lengkap.' : undefined,
        readiness_stage: decision === 'approved' ? 'jadwal' : t.readiness_stage,
      };
      return targetTrip;
    });
    writeTable(DB_KEYS.OPEN_TRIPS, updated);

    if (targetTrip) {
      // Saling berhubungan: sinkronkan status penyelenggara + kirim notifikasi otomatis ke aplikasi
      const matchingOrg = OpenTripOrganizersRepo.getAll().find(
        (o) =>
          o.name.toLowerCase() === targetTrip!.trip_leader_name.toLowerCase() ||
          o.phone_number === targetTrip!.contact_wa
      );
      if (matchingOrg && decision === 'approved' && matchingOrg.status !== 'Terverifikasi') {
        OpenTripOrganizersRepo.updateStatus(
          matchingOrg.id,
          'Terverifikasi',
          `Diverifikasi bersamaan dengan persetujuan Open Trip "${targetTrip.title}".`
        );
      }

      NotifikasiRepo.create({
        id: `notif-tg-${Date.now()}`,
        user_id: targetTrip.user_id,
        notification_type: 'system',
        title:
          decision === 'approved'
            ? `Open Trip Disetujui: ${targetTrip.title}`
            : `Open Trip Ditolak: ${targetTrip.title}`,
        message:
          decision === 'approved'
            ? 'Pengajuan Open Trip Anda lolos verifikasi Admin WISGO! Silakan lanjut ke Langkah 5: Atur Rencana & Persiapan.'
            : `Pengajuan ditolak oleh Admin WISGO. Alasan: ${reason || 'Dokumen KTP/Lisensi belum lengkap.'}`,
        reference_id: targetTrip.id,
        is_read: false,
        created_at: new Date().toISOString(),
      });
    }
    return updated;
  },
  advanceReadinessStage: (
    id: string,
    stage: import('../../types/contract').TripReadinessStage
  ): OpenTrip[] => {
    let finalizedTrip: OpenTrip | undefined;
    const updated = OpenTripsRepo.getAll().map((t) => {
      if (t.id !== id) return t;
      const next: OpenTrip = {
        ...t,
        readiness_stage: stage,
        is_finalized: stage === 'terfinalisasi',
      };
      if (stage === 'terfinalisasi') finalizedTrip = next;
      return next;
    });
    writeTable(DB_KEYS.OPEN_TRIPS, updated);

    if (finalizedTrip) {
      NotifikasiRepo.create({
        id: `notif-ready-${Date.now()}`,
        user_id: finalizedTrip.user_id,
        notification_type: 'system',
        title: `Keberangkatan Terfinalisasi: ${finalizedTrip.title}`,
        message: `Jadwal, Persiapan, dan Barang Bawaan sudah terfinalisasi. Pengingat keberangkatan & e-Tiket aktif dikirim ke seluruh peserta.`,
        reference_id: finalizedTrip.id,
        is_read: false,
        created_at: new Date().toISOString(),
      });
    }
    return updated;
  },
  updateEscrowStatus: (
    id: string,
    escrow_status: 'DITAHAN_DI_ESCROW' | 'DICAIRKAN_KE_PENYELENGGARA' | 'DILAPORKAN_INSIDEN'
  ): OpenTrip[] => {
    const updated = OpenTripsRepo.getAll().map((t) =>
      t.id === id ? { ...t, escrow_status } : t
    );
    writeTable(DB_KEYS.OPEN_TRIPS, updated);
    return updated;
  },
};

export const OpenTripOrganizersRepo = {
  getAll: (): OpenTripOrganizer[] =>
    readTable<OpenTripOrganizer>(DB_KEYS.ORGANIZERS, SEED_ORGANIZERS),
  updateStatus: (
    id: string,
    status: 'Menunggu' | 'Terverifikasi' | 'Ditolak',
    notes?: string
  ): OpenTripOrganizer[] => {
    const updated = OpenTripOrganizersRepo.getAll().map((org) =>
      org.id === id
        ? {
            ...org,
            status,
            is_verified: status === 'Terverifikasi',
            verification_badge:
              status === 'Terverifikasi'
                ? 'Penyelenggara Terverifikasi WISGO'
                : status === 'Ditolak'
                ? 'Verifikasi Ditolak'
                : 'Menunggu Verifikasi Legalitas',
            notes: notes !== undefined ? notes : org.notes,
            verified_at: status === 'Terverifikasi' ? new Date().toISOString() : org.verified_at,
          }
        : org
    );
    writeTable(DB_KEYS.ORGANIZERS, updated);
    return updated;
  },
  save: (organizer: OpenTripOrganizer): OpenTripOrganizer[] => {
    const list = OpenTripOrganizersRepo.getAll();
    const idx = list.findIndex((o) => o.id === organizer.id);
    const updated = [...list];
    if (idx >= 0) updated[idx] = organizer;
    else updated.unshift(organizer);
    writeTable(DB_KEYS.ORGANIZERS, updated);
    return updated;
  },
};

export const OpenTripTransactionsRepo = {
  getAll: (): OpenTripTransaction[] =>
    readTable<OpenTripTransaction>(DB_KEYS.OPEN_TRIP_TRANSACTIONS, SEED_OPEN_TRIP_TRANSACTIONS).map(
      (tx, idx) =>
        tx.status === 'BERHASIL' && !tx.eticket_code
          ? {
              ...tx,
              eticket_code: `ETK-WISGO-${String(idx + 1).padStart(3, '0')}`,
              eticket_issued_at: tx.paid_at,
            }
          : tx
    ),
  save: (tx: OpenTripTransaction): OpenTripTransaction[] => {
    const list = OpenTripTransactionsRepo.getAll();
    const idx = list.findIndex((t) => t.id === tx.id);
    const updated = [...list];
    const enriched: OpenTripTransaction =
      tx.status === 'BERHASIL' && !tx.eticket_code
        ? {
            ...tx,
            eticket_code: `ETK-WISGO-${Date.now().toString().slice(-4)}`,
            eticket_issued_at: new Date().toISOString(),
          }
        : tx;
    if (idx >= 0) updated[idx] = enriched;
    else updated.unshift(enriched);
    writeTable(DB_KEYS.OPEN_TRIP_TRANSACTIONS, updated);
    return updated;
  },
  getTotalRevenueIdr: (): number =>
    OpenTripTransactionsRepo.getAll()
      .filter((t) => t.status === 'BERHASIL')
      .reduce((sum, t) => sum + t.amount_idr, 0),
};

export const PackingTemplatesRepo = {
  getAll: (): PackingTemplate[] =>
    readTable<PackingTemplate>(DB_KEYS.PACKING_TEMPLATES, SEED_PACKING_TEMPLATES),
  getByCategory: (categoryName: string): PackingTemplate[] =>
    PackingTemplatesRepo.getAll().filter((p) => p.category_name === categoryName),
  save: (template: PackingTemplate): PackingTemplate[] => {
    const list = PackingTemplatesRepo.getAll();
    const idx = list.findIndex((p) => p.id === template.id);
    const updated = [...list];
    const normalized: PackingTemplate = {
      ...template,
      category_name: normalizeDestinationCategory(template.category_name),
    };
    if (idx >= 0) updated[idx] = normalized;
    else updated.unshift(normalized);
    writeTable(DB_KEYS.PACKING_TEMPLATES, updated);
    return updated;
  },
  delete: (id: string): PackingTemplate[] => {
    const filtered = PackingTemplatesRepo.getAll().filter((p) => p.id !== id);
    writeTable(DB_KEYS.PACKING_TEMPLATES, filtered);
    return filtered;
  },
};

