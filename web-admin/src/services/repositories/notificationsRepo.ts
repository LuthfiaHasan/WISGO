// ============================================================================
// REPOSITORY: NOTIFIKASI SISTEM & BROADCAST
// ============================================================================

import type { Destination, Notifikasi } from '../../types/contract';
import { SEED_NOTIFIKASI } from '../../data/mockDatabaseV2';
import { DB_KEYS, readTable, writeTable } from './storage';

// ============================================================================
// 14. NOTIFIKASI REPO
// ============================================================================
export const NotifikasiRepo = {
  getAll: (): Notifikasi[] => readTable<Notifikasi>(DB_KEYS.NOTIFIKASI, SEED_NOTIFIKASI),
  create: (item: Notifikasi): Notifikasi[] => {
    const updated = [item, ...NotifikasiRepo.getAll()];
    writeTable(DB_KEYS.NOTIFIKASI, updated);
    return updated;
  },
  broadcastNewDestination: (
    dest: Destination,
    options: { scope: 'province' | 'radius'; province?: string; radiusKm?: number }
  ): Notifikasi => {
    const now = new Date().toISOString();
    const targetProvince = options.province || dest.province || 'Sumatera Barat';
    const radiusKm = options.radiusKm || 50;
    const scopeLabel =
      options.scope === 'radius'
        ? `Radius ${radiusKm} km dari ${dest.city_regency}`
        : `Provinsi ${targetProvince}`;
    const proposerNote = dest.submitted_by_name ? ` (diusulkan oleh ${dest.submitted_by_name})` : '';
    const notif: Notifikasi = {
      id: `notif-newdest-${Date.now().toString(36)}`,
      notification_type: 'new_destination_popup',
      title: `Lokasi Wisata Baru: ${dest.name}`,
      message: `${dest.name} di ${dest.city_regency}${proposerNote} kini tersedia di WISGO! Target Pop-Up: ${scopeLabel}.`,
      reference_id: dest.id,
      is_read: false,
      is_delivered: true,
      target_scope: options.scope,
      target_province: targetProvince,
      target_radius_km: options.scope === 'radius' ? radiusKm : undefined,
      target_lat: dest.latitude,
      target_lng: dest.longitude,
      broadcasted_at: now,
      created_at: now,
    };
    NotifikasiRepo.create(notif);
    return notif;
  },
  markAsRead: (id: string): void => {
    const updated = NotifikasiRepo.getAll().map((n) => (n.id === id ? { ...n, is_read: true } : n));
    writeTable(DB_KEYS.NOTIFIKASI, updated);
  },
};

