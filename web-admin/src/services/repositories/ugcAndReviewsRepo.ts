// ============================================================================
// REPOSITORY: ULASAN WISATAWAN, USULAN DESTINASI (NEW TOUR) & LAPORAN PENUTUPAN
// ============================================================================

import type {
  AturanDestinasi,
  Destination,
  DestinationClosureReport,
  DestinationContributor,
  DestinationOperationalStatus,
  DestinationReview,
  NewTour,
} from '../../types/contract';
import {
  SEED_DESTINATION_REPORTS,
  SEED_DESTINATION_REVIEWS,
  SEED_NEW_TOURS,
  categoryNameToId,
} from '../../data/mockDatabaseV2';
import {
  DEFAULT_CHECKIN_RADIUS_M,
  getRecommendedPointsForDifficulty,
  inferDifficultyFromTrekking,
  normalizeDestinationCategory,
  summarizeFacilitiesList,
  toDestinationSlug,
} from '../../data/mockDestinations';
import { resolveDestinationIconItem } from '../../data/destinationIcons';
import { DB_KEYS, readTable, writeTable } from './storage';
import {
  CategoriesRepo,
  DestinationsRepo,
  Studio360Repo,
} from './destinationsRepo';
import { NotifikasiRepo } from './notificationsRepo';

// ============================================================================
// 11. MODERASI ULASAN & KONDISI LAPANGAN REPO
// ============================================================================
export const DestinationReviewsRepo = {
  getAll: (): DestinationReview[] =>
    readTable<DestinationReview>(DB_KEYS.DESTINATION_REVIEWS, SEED_DESTINATION_REVIEWS),
  save: (review: DestinationReview): DestinationReview[] => {
    const list = DestinationReviewsRepo.getAll();
    const idx = list.findIndex((r) => r.id === review.id);
    const updated = [...list];
    if (idx >= 0) updated[idx] = review;
    else updated.unshift(review);
    writeTable(DB_KEYS.DESTINATION_REVIEWS, updated);
    return updated;
  },
  toggleVisibility: (reviewId: string, reason?: string): DestinationReview[] => {
    const updated = DestinationReviewsRepo.getAll().map((r) =>
      r.id === reviewId
        ? {
            ...r,
            is_hidden: !r.is_hidden,
            admin_moderation_reason: !r.is_hidden
              ? reason || r.admin_moderation_reason || 'Diturunkan oleh administrator karena melanggar panduan komunitas.'
              : undefined,
          }
        : r
    );
    writeTable(DB_KEYS.DESTINATION_REVIEWS, updated);
    return updated;
  },
  deleteWithNotice: (reviewId: string, adminReason?: string): DestinationReview[] => {
    const list = DestinationReviewsRepo.getAll();
    const target = list.find((r) => r.id === reviewId);
    const filtered = list.filter((r) => r.id !== reviewId);
    writeTable(DB_KEYS.DESTINATION_REVIEWS, filtered);
    if (target) {
      NotifikasiRepo.create({
        id: `notif-${Date.now()}`,
        user_id: target.user_id,
        notification_type: 'review_moderation',
        title: 'Ulasan Anda Telah Dimoderasi',
        message: adminReason
          ? `Ulasan Anda dihapus oleh administrator: ${adminReason}`
          : 'Ulasan Anda tidak memenuhi panduan komunitas WISGO.',
        reference_id: target.id,
        is_read: false,
        created_at: new Date().toISOString(),
      });
    }
    return filtered;
  },
};

// ============================================================================
// 12. USULAN DESTINASI BARU REPO (Deteksi Duplikat, Gabung Usulan & Kontributor)
// ============================================================================
function haversineMeters(lat1: number, lng1: number, lat2: number, lng2: number): number {
  const R = 6371000;
  const toRad = (deg: number) => (deg * Math.PI) / 180;
  const dLat = toRad(lat2 - lat1);
  const dLng = toRad(lng2 - lng1);
  const a =
    Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) * Math.sin(dLng / 2);
  return 2 * R * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

function normalizeTourTokens(name: string): string[] {
  const stopWords = new Set(['air', 'terjun', 'wisata', 'pantai', 'bukit', 'danau', 'desa', 'nagari', 'tersembunyi', 'dan', 'di']);
  return name
    .toLowerCase()
    .replace(/[^a-z0-9\s]/g, ' ')
    .split(/\s+/)
    .filter((w) => w.length >= 3 && !stopWords.has(w));
}

function isLikelyDuplicateTour(a: NewTour, b: NewTour): boolean {
  if (a.id === b.id) return false;
  const sameRegency = a.city_regency.toLowerCase() === b.city_regency.toLowerCase();
  const distMeters = haversineMeters(a.latitude, a.longitude, b.latitude, b.longitude);
  if (distMeters <= 500) return true;
  if (!sameRegency) return false;

  const normA = a.name.trim().toLowerCase();
  const normB = b.name.trim().toLowerCase();
  if (normA === normB || normA.includes(normB) || normB.includes(normA)) return true;

  const tokensA = normalizeTourTokens(a.name);
  const tokensB = new Set(normalizeTourTokens(b.name));
  const shared = tokensA.filter((t) => tokensB.has(t));
  return shared.length >= 2 || (shared.length === 1 && tokensA.length <= 2 && tokensB.size <= 2);
}

export const NewTourRepo = {
  getAll: (): NewTour[] => readTable<NewTour>(DB_KEYS.NEW_TOURS, SEED_NEW_TOURS),
  save: (item: NewTour): NewTour[] => {
    const destCats = CategoriesRepo.getByModule('destination');
    const matchedCat = destCats.find(
      (c) =>
        (item.category_id && c.id === item.category_id) ||
        (item.category && c.name.toLowerCase() === item.category.trim().toLowerCase())
    );
    const resolvedName = matchedCat ? matchedCat.name : item.category || 'Alam & Geopark';
    const resolvedId = matchedCat ? matchedCat.id : item.category_id || categoryNameToId(normalizeDestinationCategory(resolvedName));
    const normalized: NewTour = {
      ...item,
      category: resolvedName,
      category_id: resolvedId,
    };
    const list = NewTourRepo.getAll();
    const idx = list.findIndex((n) => n.id === normalized.id);
    const updated = [...list];
    if (idx >= 0) updated[idx] = normalized;
    else updated.unshift(normalized);
    writeTable(DB_KEYS.NEW_TOURS, updated);
    return updated;
  },
  findDuplicateGroups: (sourceList?: NewTour[]): NewTour[][] => {
    const pending = (sourceList || NewTourRepo.getAll()).filter((n) => n.status === 'pending');
    const visited = new Set<string>();
    const groups: NewTour[][] = [];

    for (const item of pending) {
      if (visited.has(item.id)) continue;
      const cluster: NewTour[] = [item];
      visited.add(item.id);
      for (const other of pending) {
        if (visited.has(other.id)) continue;
        if (cluster.some((member) => isLikelyDuplicateTour(member, other))) {
          cluster.push(other);
          visited.add(other.id);
        }
      }
      if (cluster.length >= 2) {
        groups.push(cluster);
      }
    }
    return groups;
  },
  rejectWithNotice: (id: string, reason: string): NewTour[] => {
    const list = NewTourRepo.getAll();
    const target = list.find((n) => n.id === id);
    const updated = list.map((n) =>
      n.id === id ? { ...n, status: 'rejected' as const, admin_notes: reason } : n
    );
    writeTable(DB_KEYS.NEW_TOURS, updated);
    if (target) {
      NotifikasiRepo.create({
        id: `notif-${Date.now()}`,
        user_id: target.user_id,
        notification_type: 'new_tour_rejected',
        title: `Usulan Tempat "${target.name}" Belum Dapat Disetujui`,
        message: `Alasan kurator Dispar Sumbar: ${reason}`,
        reference_id: target.id,
        is_read: false,
        created_at: new Date().toISOString(),
      });
    }
    return updated;
  },
  approveToDestinations: (tour: NewTour): Destination => {
    const newId = `dest-${Date.now()}`;
    const list = NewTourRepo.getAll().map((n) =>
      n.id === tour.id
        ? {
            ...n,
            status: 'approved' as const,
            merged_into_destination_id: newId,
            merged_role: 'Pengusul Utama',
          }
        : n
    );
    writeTable(DB_KEYS.NEW_TOURS, list);

    const destCats = CategoriesRepo.getByModule('destination');
    const matchedCat = destCats.find(
      (c) =>
        (tour.category_id && c.id === tour.category_id) ||
        (tour.category && c.name.toLowerCase() === tour.category.trim().toLowerCase())
    );
    const resolvedCategory = matchedCat ? matchedCat.name : tour.category || 'Alam & Geopark';
    const resolvedCategoryId = matchedCat ? matchedCat.id : tour.category_id || categoryNameToId(normalizeDestinationCategory(resolvedCategory));
    const tourLat = Number(tour.latitude ?? -0.9471);
    const tourLng = Number(tour.longitude ?? 100.3543);
    const facilitiesList = tour.facilities || [];
    const facilitiesLevel = summarizeFacilitiesList(facilitiesList);

    const contributors: DestinationContributor[] = [
      {
        name: tour.submitter_name,
        phone: tour.submitter_phone,
        role: 'Pengusul Utama',
        submission_id: tour.id,
      },
    ];

    const coverImage =
      tour.photo_url ||
      tour.gallery_images?.[0] ||
      'https://images.unsplash.com/photo-1596401057633-54a8fe8ef647?auto=format&fit=crop&w=1200&q=80';
    const galleryImages = Array.from(
      new Set((tour.gallery_images || []).filter((u) => Boolean(u) && u !== coverImage))
    );

    const newDest: Destination = {
      id: newId,
      slug: toDestinationSlug(tour.name),
      name: tour.name,
      category_id: resolvedCategoryId,
      category: resolvedCategory,
      city_regency: tour.city_regency,
      description: tour.description || 'Destinasi yang diusulkan oleh komunitas wisatawan WISGO.',
      latitude: tourLat,
      longitude: tourLng,
      geog: `SRID=4326;POINT(${tourLng.toFixed(6)} ${tourLat.toFixed(6)})`,
      elevation_m: 250,
      cover_image: coverImage,
      gallery_images: galleryImages.length > 0 ? galleryImages : undefined,
      contributors,
      distance_km: 35,
      checkin_radius_m: DEFAULT_CHECKIN_RADIUS_M,
      is_hidden_gem: resolvedCategory === 'Hidden Gem' || tour.is_sensitive,
      opening_hours: '08.00 - 17.00 WIB',
      medan_indicator: {
        id: `med-${newId}`,
        destination_id: newId,
        vehicle_access:
          tour.vehicle_access || (facilitiesList.includes('Area Parkir') ? 'Mobil OK' : 'Hanya Motor'),
        trekking_level:
          tour.trail_level || (facilitiesList.includes('Jalur Trekking') ? 'Sedang' : 'Datar / Mudah'),
        facilities: facilitiesLevel,
        facilities_list: facilitiesList,
        guide_need:
          tour.guide_need || (facilitiesList.includes('Pemandu Lokal') ? 'Disarankan' : 'Mandiri'),
        terrain_note: `Hasil kurasi usulan komunitas oleh ${tour.submitter_name}.${tour.signal_level ? ` Sinyal seluler: ${tour.signal_level}.` : ''} Fasilitas terpantau: ${facilitiesList.join(', ') || 'Alami'}.`,
      },
      tips: [
        {
          id: `art-${Date.now()}`,
          destination_id: newId,
          category_id: 'cat-rule-lingkungan',
          title: 'Tips Menjaga Tempat Ini',
          content: tour.tips_menjaga || 'Jaga kebersihan lingkungan wisata dan hormati kearifan lokal.',
          is_important: true,
        },
      ],
      created_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    };

    DestinationsRepo.save(newDest);
    if (tour.photo_360_url?.trim()) {
      Studio360Repo.saveScene({
        id: `scn-${Date.now()}`,
        destination_id: newId,
        title: `Panorama Utama ${tour.name}`,
        scene_type: 'ground',
        panorama_url: tour.photo_360_url.trim(),
        upload_format: 'equirectangular',
        initial_pitch: 0,
        initial_yaw: 0,
        is_default_scene: true,
        created_at: new Date().toISOString(),
      });
    }
    return DestinationsRepo.getById(newId) || newDest;
  },
  mergeAndApproveToDestination: (params: {
    submissions: NewTour[];
    primaryDataSubmissionId: string;
    coverPhotoSubmissionId: string;
    customName?: string;
    customDescription?: string;
    customTips?: string;
  }): Destination => {
    const { submissions, primaryDataSubmissionId, coverPhotoSubmissionId } = params;
    const primarySub =
      submissions.find((s) => s.id === primaryDataSubmissionId) || submissions[0];
    const photoSub =
      submissions.find((s) => s.id === coverPhotoSubmissionId) || primarySub;

    const newId = `dest-${Date.now()}`;
    const finalName = (params.customName || primarySub.name).trim();
    const finalDescription = (params.customDescription || primarySub.description).trim();
    const destCats = CategoriesRepo.getByModule('destination');
    const matchedCat = destCats.find(
      (c) =>
        (primarySub.category_id && c.id === primarySub.category_id) ||
        (primarySub.category && c.name.toLowerCase() === primarySub.category.trim().toLowerCase())
    );
    const resolvedCategory = matchedCat ? matchedCat.name : primarySub.category || 'Alam & Geopark';
    const resolvedCategoryId = matchedCat ? matchedCat.id : primarySub.category_id || categoryNameToId(normalizeDestinationCategory(resolvedCategory));
    const tourLat = Number(primarySub.latitude ?? -0.9471);
    const tourLng = Number(primarySub.longitude ?? 100.3543);

    // Gabungkan seluruh fasilitas unik dari semua pengusul
    const mergedFacilities = Array.from(
      new Set(submissions.flatMap((s) => s.facilities || []))
    );
    const facilitiesLevel = summarizeFacilitiesList(mergedFacilities);

    // Kumpulkan foto cover + galeri tambahan dari seluruh kontributor
    const coverImage =
      photoSub.photo_url ||
      primarySub.photo_url ||
      'https://images.unsplash.com/photo-1596401057633-54a8fe8ef647?auto=format&fit=crop&w=1200&q=80';
    const galleryImages = Array.from(
      new Set(
        submissions
          .flatMap((s) => [s.photo_url, ...(s.gallery_images || [])])
          .filter((url): url is string => Boolean(url) && url !== coverImage)
      )
    );

    // Susun kredit kontributor yang adil untuk seluruh pengusul
    const contributors: DestinationContributor[] = submissions.map((s) => {
      const isPrimaryData = s.id === primarySub.id;
      const isCoverPhoto = s.id === photoSub.id;
      let role: DestinationContributor['role'] = 'Pengusul Bersama';
      if (isPrimaryData && isCoverPhoto) role = 'Pengusul Utama';
      else if (isPrimaryData) role = 'Kontributor Data & Tips';
      else if (isCoverPhoto) role = 'Kontributor Foto';
      return {
        name: s.submitter_name,
        phone: s.submitter_phone,
        role,
        submission_id: s.id,
      };
    });

    // Gabungkan Tips Menjaga Tempat Ini dari semua pengusul
    const tipsEntries: AturanDestinasi[] = params.customTips?.trim()
      ? [
          {
            id: `art-${Date.now()}-0`,
            destination_id: newId,
            category_id: 'cat-rule-lingkungan',
            title: 'Tips Menjaga Tempat Ini (Gabungan Kontributor)',
            content: params.customTips.trim(),
            is_important: true,
          },
        ]
      : submissions
          .filter((s) => s.tips_menjaga?.trim())
          .map((s, idx) => ({
            id: `art-${Date.now()}-${idx}`,
            destination_id: newId,
            category_id: 'cat-rule-lingkungan',
            title: `Tips Menjaga (oleh ${s.submitter_name})`,
            content: s.tips_menjaga.trim(),
            is_important: idx === 0,
          }));

    const contributorNames = contributors.map((c) => `${c.name} (${c.role})`).join(', ');

    const newDest: Destination = {
      id: newId,
      slug: toDestinationSlug(finalName),
      name: finalName,
      category_id: resolvedCategoryId,
      category: resolvedCategory,
      city_regency: primarySub.city_regency,
      description: finalDescription || 'Destinasi hasil kolaborasi usulan komunitas WISGO.',
      latitude: tourLat,
      longitude: tourLng,
      geog: `SRID=4326;POINT(${tourLng.toFixed(6)} ${tourLat.toFixed(6)})`,
      elevation_m: 250,
      cover_image: coverImage,
      gallery_images: galleryImages.length > 0 ? galleryImages : undefined,
      contributors,
      distance_km: 35,
      checkin_radius_m: DEFAULT_CHECKIN_RADIUS_M,
      is_hidden_gem: resolvedCategory === 'Hidden Gem' || submissions.some((s) => s.is_sensitive),
      opening_hours: '08.00 - 17.00 WIB',
      medan_indicator: {
        id: `med-${newId}`,
        destination_id: newId,
        vehicle_access:
          primarySub.vehicle_access || (mergedFacilities.includes('Area Parkir') ? 'Mobil OK' : 'Hanya Motor'),
        trekking_level:
          primarySub.trail_level || (mergedFacilities.includes('Jalur Trekking') ? 'Sedang' : 'Datar / Mudah'),
        facilities: facilitiesLevel,
        facilities_list: mergedFacilities,
        guide_need:
          primarySub.guide_need || (mergedFacilities.includes('Pemandu Lokal') ? 'Disarankan' : 'Mandiri'),
        terrain_note: `Kurasi gabungan komunitas oleh ${contributorNames}.${primarySub.signal_level ? ` Sinyal seluler: ${primarySub.signal_level}.` : ''} Fasilitas terpantau: ${mergedFacilities.join(', ') || 'Alami'}.`,
      },
      tips: tipsEntries,
      created_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    };

    DestinationsRepo.save(newDest);
    const mergedPhoto360 =
      photoSub.photo_360_url?.trim() ||
      primarySub.photo_360_url?.trim() ||
      submissions.find((s) => s.photo_360_url?.trim())?.photo_360_url?.trim();
    if (mergedPhoto360) {
      Studio360Repo.saveScene({
        id: `scn-${Date.now()}`,
        destination_id: newId,
        title: `Panorama Utama ${finalName}`,
        scene_type: 'ground',
        panorama_url: mergedPhoto360,
        upload_format: 'equirectangular',
        initial_pitch: 0,
        initial_yaw: 0,
        is_default_scene: true,
        created_at: new Date().toISOString(),
      });
    }

    // Tandai SEMUA usulan yang digabung sebagai approved (tidak ada yang ditolak) & kirim notifikasi apresiasi
    const roleBySubId = new Map(contributors.map((c) => [c.submission_id, c.role]));
    const updatedList = NewTourRepo.getAll().map((n) => {
      const assignedRole = roleBySubId.get(n.id);
      if (!assignedRole) return n;
      return {
        ...n,
        status: 'approved' as const,
        merged_into_destination_id: newId,
        merged_role: assignedRole,
        admin_notes: `Digabungkan menjadi destinasi "${finalName}" sebagai ${assignedRole}.`,
      };
    });
    writeTable(DB_KEYS.NEW_TOURS, updatedList);

    const now = new Date().toISOString();
    submissions.forEach((s, idx) => {
      const role = roleBySubId.get(s.id) || 'Pengusul Bersama';
      NotifikasiRepo.create({
        id: `notif-mrg-${Date.now()}-${idx}`,
        user_id: s.user_id,
        notification_type: 'system',
        title: `Usulan "${finalName}" Resmi Terbit!`,
        message:
          role === 'Kontributor Foto'
            ? `Terima kasih ${s.submitter_name}! Foto Anda terpilih sebagai Foto Utama destinasi "${finalName}" dan nama Anda tercantum sebagai Kontributor Foto.`
            : `Terima kasih ${s.submitter_name}! Usulan Anda untuk "${finalName}" telah diterbitkan bersama kontributor lain (${role}).`,
        reference_id: newId,
        is_read: false,
        created_at: now,
      });
    });

    return DestinationsRepo.getById(newId) || newDest;
  },
};


// ============================================================================
// 14B. LAPORAN KONDISI & PENUTUPAN LOKASI WISATA (BENCANA / GALODO / TUTUP)
// ============================================================================
export const DestinationReportsRepo = {
  getAll: (): DestinationClosureReport[] =>
    readTable<DestinationClosureReport>(DB_KEYS.DESTINATION_REPORTS, SEED_DESTINATION_REPORTS),
  save: (report: DestinationClosureReport): DestinationClosureReport[] => {
    const list = DestinationReportsRepo.getAll();
    const idx = list.findIndex((r) => r.id === report.id);
    const updated = [...list];
    if (idx >= 0) updated[idx] = report;
    else updated.unshift(report);
    writeTable(DB_KEYS.DESTINATION_REPORTS, updated);
    return updated;
  },
  resolveReport: (
    reportId: string,
    decision: 'temporarily_closed' | 'permanently_closed' | 'rejected',
    adminNotes?: string
  ): { reports: DestinationClosureReport[]; updatedDestination?: Destination } => {
    const now = new Date().toISOString();
    const list = DestinationReportsRepo.getAll();
    const targetReport = list.find((r) => r.id === reportId);
    if (!targetReport) return { reports: list };

    const nextReportStatus: DestinationClosureReport['status'] =
      decision === 'temporarily_closed'
        ? 'resolved_temp_closed'
        : decision === 'permanently_closed'
          ? 'resolved_closed'
          : 'rejected';

    const updatedReports = list.map((r) =>
      r.id === reportId
        ? { ...r, status: nextReportStatus, admin_notes: adminNotes || r.admin_notes, updated_at: now }
        : r
    );
    writeTable(DB_KEYS.DESTINATION_REPORTS, updatedReports);

    let updatedDestination: Destination | undefined;
    if (decision === 'temporarily_closed' || decision === 'permanently_closed') {
      const dest = DestinationsRepo.getById(targetReport.destination_id);
      if (dest) {
        const nextOpStatus: DestinationOperationalStatus = decision;
        const savedList = DestinationsRepo.save({
          ...dest,
          operational_status: nextOpStatus,
          closure_reason: adminNotes || targetReport.description,
          closed_at: now,
          updated_at: now,
        });
        updatedDestination = savedList.find((d) => d.id === dest.id);
      }
    }

    return { reports: updatedReports, updatedDestination };
  },
};

