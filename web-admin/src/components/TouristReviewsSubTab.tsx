import React, { useEffect, useState } from 'react';
import { TablePagination, usePagination } from './ui/TablePagination';
import {
  AlertTriangle,
  Calendar,
  Eye,
  EyeOff,
  FileText,
  MapPin,
  RefreshCw,
  Search,
  ShieldCheck,
  Star,
  ThumbsUp,
  Trash2,
} from 'lucide-react';
import { Destination, DestinationReview } from '../types/contract';
import { DestinationReviewsRepo } from '../services/dbRepository';
import {
  deleteDestinationReviewWithBridge,
  fetchDestinationReviewsWithBridge,
  moderateDestinationReviewWithBridge,
} from '../services/api';
import { StatusBadge } from './ui/StatusBadge';
import { SearchableSelect } from './ui/SearchableSelect';
import { wisgoConfirm, wisgoPrompt } from './ui/WisgoDialogHost';
import { formatDateIndo } from '../utils/formatters';

interface TouristReviewsSubTabProps {
  destinations: Destination[];
  showToast: (message: string, type?: 'success' | 'info' | 'warning' | 'error') => void;
}

const GROUND_CONDITION_TAGS = [
  'Debit Air Pas',
  'Jalur Aman & Kering',
  'Jalur Licin / Berlumpur',
  'Cuaca Cerah Sejuk',
  'Parkiran Longgar',
] as const;

type StarFilterValue = 'ALL' | '5' | '4' | '3' | '2' | '1';

export const TouristReviewsSubTab: React.FC<TouristReviewsSubTabProps> = ({
  destinations,
  showToast,
}) => {
  const [reviews, setReviews] = useState<DestinationReview[]>(() =>
    DestinationReviewsRepo.getAll()
  );
  const [syncing, setSyncing] = useState(false);
  const [moderatingId, setModeratingId] = useState<string | null>(null);
  const [backendSynced, setBackendSynced] = useState<boolean | null>(null);

  const syncReviews = async (notify = false) => {
    setSyncing(true);
    const res = await fetchDestinationReviewsWithBridge();
    setReviews(res.reviews);
    setBackendSynced(res.online);
    setSyncing(false);
    if (notify) {
      showToast(
        res.online
          ? `Ulasan disinkronkan dari server (${res.reviews.length} ulasan).`
          : 'Menampilkan ulasan tersimpan di cache lokal.',
        res.online ? 'success' : 'info'
      );
    }
  };

  useEffect(() => {
    void syncReviews(false);
  }, []);

  const [searchTerm, setSearchTerm] = useState('');
  const [ratingFilter, setRatingFilter] = useState<StarFilterValue>('ALL');
  const [destFilter, setDestFilter] = useState<string>('ALL');
  const [tagFilter, setTagFilter] = useState<string>('ALL');

  const handleToggleTakeDown = async (rev: DestinationReview) => {
    if (moderatingId) return;
    const nextHidden = !rev.is_hidden;
    const reason = nextHidden
      ? await wisgoPrompt({
          title: 'Take Down Ulasan Wisatawan',
          message:
            'Tuliskan alasan take down ulasan ini (spam, ujaran kebencian, atau melanggar panduan komunitas WISGO):',
          defaultValue: 'Melanggar panduan komunitas WISGO.',
          placeholder: 'Masukkan alasan moderasi...',
          confirmLabel: 'Turunkan Ulasan',
          tone: 'danger',
        })
      : undefined;
    if (nextHidden && reason === null) return;

    setModeratingId(rev.id);
    try {
      const res = await moderateDestinationReviewWithBridge(rev, {
        is_hidden: nextHidden,
        admin_moderation_reason: nextHidden
          ? reason || 'Diturunkan (take down) oleh Administrator WISGO'
          : '',
      });
      setReviews(res.reviews);
      setBackendSynced(res.syncedRemote);
      const syncSuffix = res.syncedRemote
        ? ' (tersinkron ke server).'
        : ' (tersimpan di cache lokal — server offline).';
      showToast(
        nextHidden
          ? `Ulasan dari "${rev.user_name}" diturunkan (take down)${syncSuffix}`
          : `Ulasan dari "${rev.user_name}" dipulihkan kembali${syncSuffix}`,
        nextHidden ? 'warning' : 'success'
      );
    } finally {
      setModeratingId(null);
    }
  };

  const handleDeleteReview = async (id: string) => {
    if (moderatingId) return;
    const confirmed = await wisgoConfirm({
      title: 'Hapus Ulasan Permanen',
      message: 'Hapus ulasan wisatawan ini secara permanen karena pelanggaran panduan komunitas?',
      confirmLabel: 'Ya, Hapus Permanen',
      tone: 'danger',
    });
    if (!confirmed) return;

    setModeratingId(id);
    try {
      const res = await deleteDestinationReviewWithBridge(
        id,
        'Dihapus permanen oleh Admin karena pelanggaran panduan komunitas.'
      );
      setReviews(res.reviews);
      setBackendSynced(res.syncedRemote);
      showToast(
        res.syncedRemote
          ? 'Ulasan berhasil dihapus permanen di server dan notifikasi dikirim ke pengguna.'
          : 'Ulasan dihapus dari cache lokal (server sedang offline).',
        res.syncedRemote ? 'success' : 'warning'
      );
    } finally {
      setModeratingId(null);
    }
  };

  const filtered = reviews.filter((rev) => {
    const text = rev.review_comment || rev.raw_text || '';
    const q = searchTerm.trim().toLowerCase();
    const matchesSearch =
      !q ||
      rev.user_name.toLowerCase().includes(q) ||
      text.toLowerCase().includes(q) ||
      rev.destination_name.toLowerCase().includes(q);

    const matchesRating =
      ratingFilter === 'ALL' || Math.round(rev.rating) === Number(ratingFilter);

    const matchesDest = destFilter === 'ALL' || rev.destination_id === destFilter;
    const matchesTag = tagFilter === 'ALL' || (rev.tags || []).includes(tagFilter);

    return matchesSearch && matchesRating && matchesDest && matchesTag;
  });

  const reviewsPagination = usePagination(filtered, 10);

  const totalReviews = reviews.length;
  const visibleCount = reviews.filter((r) => !r.is_hidden).length;
  const hiddenCount = reviews.filter((r) => r.is_hidden).length;
  const avgRating =
    totalReviews > 0
      ? (reviews.reduce((sum, r) => sum + (r.rating || 0), 0) / totalReviews).toFixed(1)
      : '0.0';

  return (
    <div className="space-y-6">
      {/* Info Alur Mobile: Tanpa Persetujuan Admin */}
      <div className="bg-white rounded-2xl p-4 sm:p-5 border border-[#234B24]/15 flex flex-col sm:flex-row sm:items-center justify-between gap-3 shadow-sm">
        <div className="space-y-1">
          <div className="flex items-center gap-2 flex-wrap">
            <h2 className="text-sm sm:text-base font-extrabold text-[#1B1F1A]">
              Pemantauan Ulasan Pengguna
            </h2>
            <StatusBadge tone="success">Tayang Otomatis Tanpa Persetujuan</StatusBadge>
            <StatusBadge tone={backendSynced === true ? 'info' : 'neutral'}>
              {backendSynced === true ? 'Sinkron Server' : 'Cache Lokal'}
            </StatusBadge>
          </div>
          <p className="text-xs text-[#4A5248]">
            Ulasan hanya dapat ditulis wisatawan setelah Check-In GPS lokasi atau selesai Trip Go dan langsung tampil di aplikasi. Admin cukup memantau berdasarkan filter bintang dan melakukan <strong>Take Down</strong> jika melanggar.
          </p>
        </div>
        <button
          type="button"
          onClick={() => void syncReviews(true)}
          disabled={syncing}
          className="h-9 px-3.5 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-xs font-bold text-[#234B24] hover:bg-[#EAE4D8] inline-flex items-center gap-1.5 shrink-0 transition"
        >
          <RefreshCw className={`w-3.5 h-3.5 ${syncing ? 'animate-spin' : ''}`} />
          <span>Segarkan Ulasan</span>
        </button>
      </div>

      {/* KPI Ringkas */}
      <div className="grid grid-cols-1 sm:grid-cols-3 gap-4">
        <div className="p-4 sm:p-5 rounded-2xl bg-white border border-[#234B24]/10 shadow-sm">
          <span className="text-[11px] font-extrabold text-[#234B24] uppercase tracking-wider">
            Total Ulasan Terverifikasi
          </span>
          <div className="text-2xl font-black text-[#1B1F1A] mt-1">{totalReviews} Ulasan</div>
          <p className="text-[11px] text-[#4A5248] mt-0.5">
            {visibleCount} aktif tayang · Langsung dari kunjungan GPS / Trip Go
          </p>
        </div>

        <div className="p-4 sm:p-5 rounded-2xl bg-white border border-[#234B24]/10 shadow-sm">
          <span className="text-[11px] font-extrabold text-[#B45309] uppercase tracking-wider">
            Rata-Rata Rating Bintang
          </span>
          <div className="text-2xl font-black text-[#B45309] mt-1 flex items-center gap-1.5">
            <Star className="w-5 h-5 fill-amber-500 text-amber-500" />
            <span>{avgRating} / 5.0</span>
          </div>
          <p className="text-[11px] text-[#4A5248] mt-0.5">Skala penilaian 1★ hingga 5★ wisatawan</p>
        </div>

        <div className="p-4 sm:p-5 rounded-2xl bg-white border border-[#234B24]/10 shadow-sm">
          <span className="text-[11px] font-extrabold text-[#DC2626] uppercase tracking-wider">
            Ditake Down (Pelanggaran)
          </span>
          <div className="text-2xl font-black text-[#DC2626] mt-1">{hiddenCount} Ulasan</div>
          <p className="text-[11px] text-[#B91C1C] mt-0.5">Spam, ujaran kasar, atau konten tidak pantas</p>
        </div>
      </div>

      {/* Filter Bar + Filter Bintang 1-5 */}
      <div className="bg-white rounded-2xl p-4 border border-[#234B24]/10 space-y-3">
        <div className="flex flex-wrap items-center gap-2">
          <div className="relative min-w-[200px] flex-1">
            <Search className="w-3.5 h-3.5 text-[#767676] absolute left-3 top-1/2 -translate-y-1/2" />
            <input
              type="text"
              value={searchTerm}
              onChange={(e) => setSearchTerm(e.target.value)}
              placeholder="Cari nama pengulas, destinasi, atau isi ulasan..."
              className="w-full min-h-[40px] pl-9 pr-3.5 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-medium"
            />
          </div>

          <SearchableSelect
            ariaLabel="Filter ulasan berdasarkan destinasi"
            value={destFilter}
            onChange={(val) => setDestFilter(val)}
            searchPlaceholder="Cari destinasi…"
            emptyText="Destinasi tidak ditemukan."
            className="w-full sm:w-64"
            buttonClassName="min-h-[40px] px-3 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] hover:border-[#234B24]/40 text-xs font-bold text-[#1B1F1A]"
            options={[
              { value: 'ALL', label: `Semua Destinasi (${destinations.length})` },
              ...destinations.map((d) => ({
                value: d.id,
                label: d.name,
                description: d.city_regency,
                keywords: `${d.id} ${d.category || ''}`,
              })),
            ]}
          />
        </div>

        {/* Chip Filter Bintang 1★–5★ (Sinkron Mobile) */}
        <div className="flex flex-wrap items-center gap-1.5 pt-2 border-t border-[#234B24]/10">
          {(
            [
              { key: 'ALL', label: `Semua Bintang (${totalReviews})` },
              { key: '5', label: '★ 5 Bintang' },
              { key: '4', label: '★ 4 Bintang' },
              { key: '3', label: '★ 3 Bintang' },
              { key: '2', label: '★ 2 Bintang' },
              { key: '1', label: '★ 1 Bintang' },
            ] as const
          ).map((item) => (
            <button
              key={item.key}
              type="button"
              onClick={() => setRatingFilter(item.key)}
              className={`px-3 py-1.5 rounded-full text-[11px] font-bold border transition ${
                ratingFilter === item.key
                  ? 'bg-[#234B24] text-white border-[#234B24]'
                  : 'bg-[#F6F3EC] text-[#4A5248] border-[#CFD8BE] hover:border-[#234B24]/40'
              }`}
            >
              {item.label}
            </button>
          ))}
        </div>

        {/* Tag Kondisi Lapangan */}
        <div className="flex flex-wrap items-center gap-1.5 pt-2 border-t border-[#234B24]/10">
          <button
            type="button"
            onClick={() => setTagFilter('ALL')}
            className={`px-2.5 py-1 rounded-full text-[10px] font-bold border ${
              tagFilter === 'ALL'
                ? 'bg-[#234B24] text-white border-[#234B24]'
                : 'bg-[#F6F3EC] text-[#4A5248] border-[#CFD8BE]'
            }`}
          >
            Semua Tag Kondisi
          </button>
          {GROUND_CONDITION_TAGS.map((tag) => (
            <button
              key={tag}
              type="button"
              onClick={() => setTagFilter(tagFilter === tag ? 'ALL' : tag)}
              className={`px-2.5 py-1 rounded-full text-[10px] font-bold border ${
                tagFilter === tag
                  ? 'bg-[#234B24] text-white border-[#234B24]'
                  : 'bg-[#F6F3EC] text-[#4A5248] border-[#CFD8BE]'
              }`}
            >
              #{tag}
            </button>
          ))}
        </div>
      </div>

      {/* Daftar Ulasan */}
      <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
        {filtered.length === 0 ? (
          <div className="col-span-full bg-white rounded-2xl p-12 text-center border border-[#234B24]/10">
            <FileText className="w-12 h-12 text-[#234B24]/30 mx-auto mb-3" />
            <h4 className="text-base font-extrabold text-[#234B24]">Tidak Ada Ulasan Cocok</h4>
            <p className="text-xs text-[#767676] mt-1">
              Ubah filter destinasi, rating bintang, atau kata kunci pencarian.
            </p>
          </div>
        ) : (
          reviewsPagination.paginatedItems.map((rev) => {
            const content = rev.review_comment || rev.raw_text || '';
            return (
              <div
                key={rev.id}
                className={`bg-white rounded-2xl p-5 border transition flex flex-col justify-between ${
                  rev.is_hidden
                    ? 'border-red-200 bg-red-50/20 opacity-85'
                    : 'border-[#234B24]/10 hover:border-[#234B24]/35'
                }`}
              >
                <div>
                  <div className="flex items-start justify-between gap-3">
                    <div>
                      <div className="flex items-center gap-2 flex-wrap">
                        <span className="text-sm font-extrabold text-[#234B24]">{rev.user_name}</span>
                        {rev.is_gps_verified && (
                          <StatusBadge tone="success">
                            <ShieldCheck className="w-3 h-3" />
                            {rev.review_source === 'TRIP_GO'
                              ? 'Selesai Trip Go'
                              : 'Check-In GPS'}
                          </StatusBadge>
                        )}
                        {rev.is_hidden && <StatusBadge tone="danger">Take Down</StatusBadge>}
                      </div>
                      <div className="flex items-center gap-2 mt-1 text-xs text-[#767676] flex-wrap">
                        <span className="flex items-center gap-1 font-semibold text-[#4A5248]">
                          <MapPin className="w-3.5 h-3.5 text-[#F26B4B]" />
                          {rev.destination_name}
                        </span>
                        <span>•</span>
                        <span className="flex items-center gap-1">
                          <Calendar className="w-3 h-3" />
                          {formatDateIndo(rev.visited_at || rev.created_at)}
                        </span>
                      </div>
                    </div>

                    <div className="flex items-center gap-0.5 shrink-0 bg-amber-50 px-2.5 py-1 rounded-lg border border-amber-200">
                      {[1, 2, 3, 4, 5].map((star) => (
                        <Star
                          key={star}
                          className={`w-3.5 h-3.5 ${
                            star <= Math.round(rev.rating)
                              ? 'fill-amber-500 text-amber-500'
                              : 'text-amber-300'
                          }`}
                        />
                      ))}
                    </div>
                  </div>

                  <div className="mt-3 p-3.5 rounded-xl bg-[#F6F3EC]/70 border border-[#234B24]/10">
                    <p className="text-xs leading-relaxed text-[#1B1F1A] font-medium">
                      &ldquo;{content}&rdquo;
                    </p>
                  </div>

                  {rev.tags?.length > 0 && (
                    <div className="mt-2.5 flex flex-wrap gap-1.5">
                      {rev.tags
                        .filter((t) => !/perda|pungli/i.test(t))
                        .map((tag, idx) => (
                          <span
                            key={idx}
                            className="px-2.5 py-0.5 rounded-full text-[10px] font-bold bg-[#F6F3EC] text-[#234B24] border border-[#CFD8BE]"
                          >
                            #{tag}
                          </span>
                        ))}
                    </div>
                  )}

                  {rev.is_hidden && rev.admin_moderation_reason && (
                    <div className="mt-2.5 p-2.5 rounded-xl bg-red-50 border border-red-200 text-[11px] text-red-800 flex items-start gap-2">
                      <AlertTriangle className="w-3.5 h-3.5 text-red-600 shrink-0 mt-0.5" />
                      <span>
                        <strong>Alasan Take Down:</strong> {rev.admin_moderation_reason}
                      </span>
                    </div>
                  )}
                </div>

                <div className="mt-4 pt-3 border-t border-[#234B24]/10 flex items-center justify-between gap-2">
                  <span className="inline-flex items-center gap-1 text-[11px] font-bold text-[#234B24]">
                    <ThumbsUp className="w-3 h-3 text-[#1E9E5A]" />
                    {rev.helpful_count} Terbantu
                  </span>
                  <div className="flex items-center gap-1.5">
                    <button
                      type="button"
                      disabled={moderatingId === rev.id}
                      onClick={() => handleToggleTakeDown(rev)}
                      className={`min-h-[34px] px-3 py-1.5 rounded-xl text-xs font-bold flex items-center gap-1.5 transition disabled:opacity-50 ${
                        rev.is_hidden
                          ? 'bg-[#1E9E5A]/15 text-[#166534] hover:bg-[#1E9E5A]/25'
                          : 'bg-white text-red-700 border border-red-200 hover:bg-red-50'
                      }`}
                    >
                      {rev.is_hidden ? (
                        <Eye className="w-3.5 h-3.5" />
                      ) : (
                        <EyeOff className="w-3.5 h-3.5" />
                      )}
                      <span>{rev.is_hidden ? 'Pulihkan' : 'Take Down'}</span>
                    </button>
                    <button
                      type="button"
                      disabled={moderatingId === rev.id}
                      onClick={() => handleDeleteReview(rev.id)}
                      title="Hapus Permanen"
                      className="w-8 h-8 rounded-xl text-[#767676] hover:text-red-700 hover:bg-red-50 flex items-center justify-center transition disabled:opacity-50"
                    >
                      <Trash2 className="w-4 h-4" />
                    </button>
                  </div>
                </div>
              </div>
            );
          })
        )}
      </div>

      {filtered.length > 0 && (
        <div className="bg-white rounded-2xl border border-[#234B24]/10 overflow-hidden shadow-sm">
          <TablePagination
            currentPage={reviewsPagination.currentPage}
            pageSize={reviewsPagination.pageSize}
            totalItems={reviewsPagination.totalItems}
            totalPages={reviewsPagination.totalPages}
            startIndex={reviewsPagination.startIndex}
            endIndex={reviewsPagination.endIndex}
            onPageChange={reviewsPagination.setCurrentPage}
            onPageSizeChange={reviewsPagination.setPageSize}
            itemLabel="ulasan"
            pageSizeOptions={[6, 10, 20, 50]}
            className="border-t-0"
          />
        </div>
      )}
    </div>
  );
};
