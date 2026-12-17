// ============================================================================
// API MODERASI ULASAN WISATAWAN (ANTI N+1: 1 REQUEST GET /admin/reviews)
// ============================================================================

import type { DestinationReview } from '../../types/contract';
import { DestinationReviewsRepo, DestinationsRepo } from '../dbRepository';
import { logSafeError } from '../../utils/safeErrorLogger';
import { apiClient } from './client';

// ============================================================================
// 12. SINKRONISASI ULASAN WISATAWAN REAL (ANTI N+1: 1 REQUEST GET /admin/reviews)
// ============================================================================
export async function fetchDestinationReviewsWithBridge(): Promise<{
  reviews: DestinationReview[];
  online: boolean;
}> {
  const destinations = DestinationsRepo.getAll();
  const destNameById = new Map<string, string>(
    destinations.map((d) => [d.id, d.name])
  );
  let merged = DestinationReviewsRepo.getAll();

  try {
    const res = await apiClient.get('/admin/reviews', { timeout: 6000 });
    const rawPayload = res.data?.data;
    const list: Record<string, unknown>[] | null = Array.isArray(rawPayload?.reviews)
      ? (rawPayload.reviews as Record<string, unknown>[])
      : Array.isArray(res.data?.reviews)
        ? (res.data.reviews as Record<string, unknown>[])
        : Array.isArray(rawPayload)
          ? (rawPayload as Record<string, unknown>[])
          : null;

    if (res.status >= 200 && res.status < 300 && list) {
      for (const raw of list) {
        const id = String(raw.id || '');
        if (!id) continue;
        const destId = String(raw.destination_id || '');
        const comment = String(raw.comment || raw.review_comment || raw.raw_text || '');
        const existing = merged.find((r) => r.id === id);
        merged = DestinationReviewsRepo.save({
          id,
          destination_id: destId,
          destination_name: String(
            raw.destination_name || destNameById.get(destId) || 'Destinasi Wisata'
          ),
          user_id: raw.user_id ? String(raw.user_id) : existing?.user_id,
          user_name: String(
            raw.author || raw.user_name || raw.reviewer_name || 'Wisatawan WISGO'
          ),
          reviewer_name: String(
            raw.author || raw.reviewer_name || raw.user_name || 'Wisatawan WISGO'
          ),
          rating: Number(raw.rating ?? 5),
          review_comment: comment,
          raw_text: comment,
          photo_url: raw.photo_url ? String(raw.photo_url) : existing?.photo_url,
          tags: Array.isArray(raw.tags) ? (raw.tags as string[]) : existing?.tags || [],
          helpful_count: Number(raw.helpful_count ?? existing?.helpful_count ?? 0),
          is_gps_verified: raw.is_gps_verified !== false,
          review_source: existing?.review_source || 'GPS_CHECKIN',
          is_important:
            typeof raw.is_important === 'boolean'
              ? raw.is_important
              : Boolean(existing?.is_important),
          is_hidden:
            typeof raw.is_hidden === 'boolean'
              ? raw.is_hidden
              : Boolean(existing?.is_hidden),
          admin_moderation_reason: raw.admin_moderation_reason
            ? String(raw.admin_moderation_reason)
            : existing?.admin_moderation_reason,
          character_count: comment.length,
          visited_at: String(raw.visited_at || raw.created_at || new Date().toISOString()),
          created_at: String(raw.created_at || new Date().toISOString()),
        });
      }
      return { reviews: merged, online: true };
    }
  } catch (err: unknown) {
    logSafeError('api.fetchDestinationReviewsWithBridge', err);
  }

  return { reviews: merged, online: false };
}

