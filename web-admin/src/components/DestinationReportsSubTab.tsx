import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { TablePagination, usePagination } from './ui/TablePagination';
import {
  AlertTriangle,
  Archive,
  Bell,
  Calendar,
  CheckCircle2,
  Clock,
  ExternalLink,
  MapPin,
  RefreshCw,
  RotateCcw,
  ShieldAlert,
  XCircle,
} from 'lucide-react';
import {
  Destination,
  DestinationClosureReport,
  DestinationClosureReportCategory,
} from '../types/contract';
import { DestinationReportsRepo } from '../services/dbRepository';
import {
  fetchClosureReportsWithBridge,
  reopenClosedDestinationWithBridge,
  resolveClosureReportWithBridge,
} from '../services/api';
import { StatusBadge } from './ui/StatusBadge';
import { buildGoogleMapsUrl, formatDateIndo } from '../utils/formatters';

interface DestinationReportsSubTabProps {
  destinations: Destination[];
  onRefreshDestinations: () => void;
  onInboxChanged?: () => void;
  showToast: (message: string, type?: 'success' | 'info' | 'warning' | 'error') => void;
}

const CATEGORY_LABELS: Record<
  DestinationClosureReportCategory,
  { label: string; badgeClass: string }
> = {
  bencana_galodo: {
    label: 'Bencana / Galodo / Banjir',
    badgeClass: 'bg-red-100 text-red-800 border-red-200',
  },
  rusak_berat: {
    label: 'Fasilitas Rusak Berat',
    badgeClass: 'bg-amber-100 text-amber-900 border-amber-200',
  },
  tutup_permanen: {
    label: 'Tutup Permanen',
    badgeClass: 'bg-slate-200 text-slate-800 border-slate-300',
  },
  lokasi_tidak_ditemukan: {
    label: 'Lokasi Sudah Tidak Ada',
    badgeClass: 'bg-rose-100 text-rose-800 border-rose-200',
  },
};

export const DestinationReportsSubTab: React.FC<DestinationReportsSubTabProps> = ({
  destinations,
  onRefreshDestinations,
  onInboxChanged,
  showToast,
}) => {
  const [reports, setReports] = useState<DestinationClosureReport[]>(() =>
    DestinationReportsRepo.getAll()
  );
  const [isOnlineReports, setIsOnlineReports] = useState<boolean>(false);
  const [isLoadingReports, setIsLoadingReports] = useState<boolean>(false);
  const [statusFilter, setStatusFilter] = useState<'ALL' | 'pending' | 'resolved'>('ALL');
  const [notesById, setNotesById] = useState<Record<string, string>>({});

  const loadReports = useCallback(async (showFeedback = false) => {
    setIsLoadingReports(true);
    try {
      const res = await fetchClosureReportsWithBridge();
      setReports(res.reports);
      setIsOnlineReports(res.online);
      if (showFeedback) {
        showToast(
          res.online
            ? `Berhasil memuat ${res.reports.length} laporan penutupan live dari server.`
            : 'Server tidak terjangkau — menampilkan data cadangan lokal.',
          res.online ? 'success' : 'warning'
        );
      }
    } finally {
      setIsLoadingReports(false);
    }
  }, [showToast]);

  useEffect(() => {
    void loadReports(false);
  }, [loadReports]);

  const closedDestinations = useMemo(
    () =>
      destinations.filter(
        (d) =>
          d.operational_status === 'temporarily_closed' ||
          d.operational_status === 'permanently_closed'
      ),
    [destinations]
  );

  const isPendingReport = (r: DestinationClosureReport) =>
    r.status === 'pending' || r.status === 'PENDING_REVIEW';

  const filteredReports = useMemo(() => {
    return reports.filter((r) => {
      if (statusFilter === 'pending') return isPendingReport(r);
      if (statusFilter === 'resolved') return !isPendingReport(r);
      return true;
    });
  }, [reports, statusFilter]);

  const reportsPagination = usePagination(filteredReports, 8);

  const pendingCount = reports.filter(isPendingReport).length;
  const tempClosedCount = closedDestinations.filter(
    (d) => d.operational_status === 'temporarily_closed'
  ).length;
  const permClosedCount = closedDestinations.filter(
    (d) => d.operational_status === 'permanently_closed'
  ).length;

  const handleResolve = async (
    report: DestinationClosureReport,
    decision: 'temporarily_closed' | 'permanently_closed' | 'rejected'
  ) => {
    const note = notesById[report.id]?.trim();
    const { reports: nextReports, syncedRemote, errorMessage } = await resolveClosureReportWithBridge(
      report.id,
      decision,
      note
    );
    if (!syncedRemote && isOnlineReports) {
      showToast(
        errorMessage || 'Gagal menyinkronkan keputusan laporan ke server. Data tidak diubah.',
        'error'
      );
      return;
    }
    setReports(nextReports);
    onRefreshDestinations();
    onInboxChanged?.();

    const syncSuffix = syncedRemote
      ? ' (Tersimpan ke server)'
      : errorMessage
        ? ` (Mode lokal: ${errorMessage})`
        : '';
    if (decision === 'temporarily_closed') {
      showToast(
        `"${report.destination_name}" ditandai Tutup Sementara (disembunyikan dari rekomendasi aktif)${syncSuffix}.`,
        'warning'
      );
    } else if (decision === 'permanently_closed') {
      showToast(
        `"${report.destination_name}" ditutup permanen / diarsipkan dari aplikasi (riwayat paspor lama tetap aman)${syncSuffix}.`,
        'info'
      );
    } else {
      showToast(
        `Laporan untuk "${report.destination_name}" ditolak — lokasi tetap aktif${syncSuffix}.`,
        'success'
      );
    }
  };

  const handleReopenDestination = async (dest: Destination) => {
    const relatedReport = reports.find((r) => r.destination_id === dest.id);
    const { syncedRemote } = await reopenClosedDestinationWithBridge(dest, relatedReport?.id);
    await loadReports(false);
    onRefreshDestinations();
    onInboxChanged?.();
    showToast(
      `"${dest.name}" diaktifkan kembali di Direktori & aplikasi WISGO${syncedRemote ? ' (Tersimpan ke server)' : ''}.`,
      'success'
    );
  };

  return (
    <div className="space-y-6">
      {/* KPI Ringkas */}
      <div className="grid grid-cols-1 sm:grid-cols-3 gap-4">
        <div className="p-4 sm:p-5 rounded-2xl bg-white border border-[#234B24]/10 shadow-sm">
          <span className="text-[11px] font-extrabold text-[#B45309] uppercase tracking-wider">
            Laporan Menunggu Review
          </span>
          <div className="text-2xl font-black text-[#1B1F1A] mt-1">{pendingCount} Laporan</div>
          <p className="text-[11px] text-[#5A655A] mt-0.5">
            Bencana, galodo, kerusakan berat, atau lokasi hilang
          </p>
        </div>

        <div className="p-4 sm:p-5 rounded-2xl bg-white border border-[#234B24]/10 shadow-sm">
          <span className="text-[11px] font-extrabold text-[#D95637] uppercase tracking-wider">
            Tutup Sementara
          </span>
          <div className="text-2xl font-black text-[#D95637] mt-1">{tempClosedCount} Lokasi</div>
          <p className="text-[11px] text-[#5A655A] mt-0.5">
            Dalam pemulihan — dapat dibuka kembali kapan saja
          </p>
        </div>

        <div className="p-4 sm:p-5 rounded-2xl bg-white border border-[#234B24]/10 shadow-sm">
          <span className="text-[11px] font-extrabold text-[#4A5248] uppercase tracking-wider">
            Tutup Permanen / Diarsipkan
          </span>
          <div className="text-2xl font-black text-[#1B1F1A] mt-1">{permClosedCount} Lokasi</div>
          <p className="text-[11px] text-[#5A655A] mt-0.5">
            Disembunyikan dari aplikasi tanpa merusak riwayat paspor lama
          </p>
        </div>
      </div>

      {/* Filter Bar */}
      <div className="bg-white rounded-2xl p-4 border border-[#234B24]/10 flex flex-wrap items-center justify-between gap-3">
        <div>
          <div className="flex flex-wrap items-center gap-2">
            <h2 className="text-sm font-extrabold text-[#1B1F1A] flex items-center gap-2">
              <ShieldAlert className="w-4 h-4 text-[#F26B4B]" />
              <span>Antrean Laporan Kondisi &amp; Penutupan Lokasi Wisata</span>
            </h2>
            {pendingCount > 0 && (
              <button
                type="button"
                onClick={() => setStatusFilter('pending')}
                className="inline-flex items-center gap-1.5 px-2.5 py-0.5 rounded-full bg-[#F26B4B] hover:bg-[#D95637] text-white text-[11px] font-extrabold shadow-xs transition"
              >
                <span className="w-1.5 h-1.5 rounded-full bg-white animate-pulse" />
                <Bell className="w-3 h-3 shrink-0" />
                <span>{pendingCount} Laporan Kejadian Baru</span>
              </button>
            )}
            <span
              className={`px-2 py-0.5 rounded-full text-[10px] font-bold border ${
                isOnlineReports
                  ? 'bg-emerald-50 text-emerald-700 border-emerald-200'
                  : 'bg-amber-50 text-amber-800 border-amber-200'
              }`}
            >
              {isOnlineReports ? 'Data Live Server' : 'Mode Cadangan Lokal'}
            </span>
          </div>
          <p className="text-xs text-[#5A655A] mt-0.5">
            Tutup sementara atau arsipkan lokasi terdampak galodo/bencana secara aman (soft-hide, bukan hapus paksa).
          </p>
        </div>
        <div className="flex flex-wrap items-center gap-2">
          <button
            type="button"
            onClick={() => void loadReports(true)}
            disabled={isLoadingReports}
            className="px-3 py-1.5 rounded-xl text-xs font-bold bg-[#F6F3EC] text-[#234B24] border border-[#234B24]/15 hover:bg-[#E4E9DA] transition inline-flex items-center gap-1.5 disabled:opacity-60"
          >
            <RefreshCw className={`w-3.5 h-3.5 ${isLoadingReports ? 'animate-spin' : ''}`} />
            <span>Muat Ulang</span>
          </button>
          <div className="flex items-center gap-1.5 bg-[#F6F3EC] p-1 rounded-xl border border-[#234B24]/10">
          {(
            [
              { key: 'ALL', label: `Semua (${reports.length})` },
              { key: 'pending', label: `Menunggu (${pendingCount})` },
              { key: 'resolved', label: `Selesai (${reports.length - pendingCount})` },
            ] as const
          ).map((tab) => (
            <button
              key={tab.key}
              type="button"
              onClick={() => setStatusFilter(tab.key)}
              className={`px-3 py-1.5 rounded-lg text-xs font-bold transition ${
                statusFilter === tab.key
                  ? 'bg-[#234B24] text-white shadow-sm'
                  : 'text-[#4A5248] hover:text-[#1B1F1A]'
              }`}
            >
              {tab.label}
            </button>
          ))}
          </div>
        </div>
      </div>

      {/* Daftar Laporan */}
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-4">
        {filteredReports.length === 0 ? (
          <div className="col-span-full bg-white rounded-2xl p-10 text-center border border-[#234B24]/10 text-xs text-[#767676]">
            Tidak ada laporan penutupan lokasi pada filter ini.
          </div>
        ) : (
          reportsPagination.paginatedItems.map((rep) => {
            const catMeta = CATEGORY_LABELS[rep.report_category] || CATEGORY_LABELS.rusak_berat;
            const isPending = isPendingReport(rep);

            return (
              <div
                key={rep.id}
                className="bg-white rounded-2xl p-5 border border-[#234B24]/10 shadow-sm flex flex-col justify-between gap-4"
              >
                <div className="space-y-3">
                  <div className="flex items-start justify-between gap-2">
                    <div>
                      <span
                        className={`inline-block px-2.5 py-0.5 rounded-full text-[10px] font-black border ${catMeta.badgeClass}`}
                      >
                        {catMeta.label}
                      </span>
                      <h3 className="text-base font-extrabold text-[#1B1F1A] mt-1.5">
                        {rep.destination_name}
                      </h3>
                      <p className="text-xs text-[#5A655A] flex flex-wrap items-center gap-x-1.5 gap-y-1 mt-0.5">
                        <MapPin className="w-3.5 h-3.5 text-[#F26B4B] shrink-0" />
                        <span>{rep.city_regency}</span>
                        <span>·</span>
                        <span>Pelapor: {rep.reporter_name}</span>
                        {rep.incident_date && (
                          <>
                            <span>·</span>
                            <span className="inline-flex items-center gap-1 font-semibold text-[#1B1F1A]">
                              <Calendar className="w-3 h-3 text-[#234B24]" />
                              Kejadian: {formatDateIndo(rep.incident_date)}
                            </span>
                          </>
                        )}
                        {typeof rep.latitude === 'number' && typeof rep.longitude === 'number' && (
                          <>
                            <span>·</span>
                            <a
                              href={buildGoogleMapsUrl(rep.latitude, rep.longitude)}
                              target="_blank"
                              rel="noopener noreferrer"
                              className="inline-flex items-center gap-0.5 text-[#234B24] font-bold hover:underline"
                            >
                              <span>Buka Maps</span>
                              <ExternalLink className="w-3 h-3" />
                            </a>
                          </>
                        )}
                      </p>
                    </div>
                    <span
                      className={`px-2.5 py-1 rounded-full text-[10px] font-black shrink-0 ${
                        isPending
                          ? 'bg-amber-100 text-amber-900'
                          : rep.status === 'rejected' || rep.status === 'REOPENED'
                            ? 'bg-emerald-100 text-emerald-800'
                            : 'bg-slate-200 text-slate-800'
                      }`}
                    >
                      {isPending
                        ? 'Menunggu'
                        : rep.status === 'resolved_temp_closed'
                          ? 'Tutup Sementara'
                          : rep.status === 'resolved_closed'
                            ? 'Tutup Permanen'
                            : rep.status === 'REOPENED'
                              ? 'Dibuka Kembali'
                              : 'Ditolak (Aktif)'}
                    </span>
                  </div>

                  {(rep.photo_evidence || rep.photo_evidence_url) && (
                    <img
                      src={rep.photo_evidence_url || rep.photo_evidence}
                      alt={`Bukti kondisi ${rep.destination_name}`}
                      className="w-full h-36 object-cover rounded-xl border border-[#234B24]/10"
                    />
                  )}

                  <p className="text-xs text-[#1B1F1A] leading-relaxed bg-[#F6F3EC] p-3 rounded-xl border border-[#234B24]/10">
                    {rep.description}
                  </p>

                  {rep.admin_notes && !isPending && (
                    <div className="text-[11px] text-[#234B24] font-semibold">
                      Catatan Admin: {rep.admin_notes}
                    </div>
                  )}
                </div>

                {isPending && (
                  <div className="space-y-2.5 pt-3 border-t border-[#234B24]/10">
                    <input
                      type="text"
                      value={notesById[rep.id] || ''}
                      onChange={(e) =>
                        setNotesById((prev) => ({ ...prev, [rep.id]: e.target.value }))
                      }
                      placeholder="Catatan tindakan admin (opsional, misal: Ditutup sementara pasca galodo)..."
                      className="w-full h-9 px-3 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-xs"
                    />
                    <div className="flex flex-wrap items-center gap-2">
                      <button
                        type="button"
                        onClick={() => handleResolve(rep, 'temporarily_closed')}
                        className="flex-1 min-h-[36px] px-3 py-1.5 rounded-xl bg-[#F59E0B] hover:bg-[#D97706] text-white text-xs font-bold inline-flex items-center justify-center gap-1.5 transition"
                      >
                        <Clock className="w-3.5 h-3.5" />
                        <span>Tutup Sementara</span>
                      </button>
                      <button
                        type="button"
                        onClick={() => handleResolve(rep, 'permanently_closed')}
                        className="flex-1 min-h-[36px] px-3 py-1.5 rounded-xl bg-[#B91C1C] hover:bg-[#991B1B] text-white text-xs font-bold inline-flex items-center justify-center gap-1.5 transition"
                      >
                        <Archive className="w-3.5 h-3.5" />
                        <span>Tutup Permanen</span>
                      </button>
                      <button
                        type="button"
                        onClick={() => handleResolve(rep, 'rejected')}
                        className="min-h-[36px] px-3 py-1.5 rounded-xl bg-white hover:bg-[#F6F3EC] border border-[#234B24]/20 text-[#234B24] text-xs font-bold inline-flex items-center justify-center gap-1 transition"
                      >
                        <XCircle className="w-3.5 h-3.5" />
                        <span>Tetap Aktif</span>
                      </button>
                    </div>
                  </div>
                )}
              </div>
            );
          })
        )}
      </div>

      {filteredReports.length > 0 && (
        <div className="bg-white rounded-2xl border border-[#234B24]/10 overflow-hidden shadow-sm">
          <TablePagination
            currentPage={reportsPagination.currentPage}
            pageSize={reportsPagination.pageSize}
            totalItems={reportsPagination.totalItems}
            totalPages={reportsPagination.totalPages}
            startIndex={reportsPagination.startIndex}
            endIndex={reportsPagination.endIndex}
            onPageChange={reportsPagination.setCurrentPage}
            onPageSizeChange={reportsPagination.setPageSize}
            itemLabel="laporan penutupan"
            pageSizeOptions={[6, 8, 16, 30]}
            className="border-t-0"
          />
        </div>
      )}

      {/* Daftar Lokasi yang Sedang Ditutup (Bisa Diaktifkan Kembali) */}
      {closedDestinations.length > 0 && (
        <div className="bg-white rounded-2xl p-5 border border-[#234B24]/10 space-y-3">
          <h3 className="text-sm font-extrabold text-[#1B1F1A] flex items-center gap-2">
            <AlertTriangle className="w-4 h-4 text-[#D95637]" />
            <span>Lokasi Sedang Ditutup / Diarsipkan ({closedDestinations.length})</span>
          </h3>
          <div className="divide-y divide-[#234B24]/10">
            {closedDestinations.map((dest) => (
              <div
                key={dest.id}
                className="py-3 flex flex-wrap items-center justify-between gap-3 text-xs"
              >
                <div>
                  <div className="font-extrabold text-[#1B1F1A] flex items-center gap-2">
                    <span>{dest.name}</span>
                    <span
                      className={`px-2 py-0.5 rounded-full text-[10px] font-black ${
                        dest.operational_status === 'temporarily_closed'
                          ? 'bg-amber-100 text-amber-900'
                          : 'bg-slate-200 text-slate-800'
                      }`}
                    >
                      {dest.operational_status === 'temporarily_closed'
                        ? 'Tutup Sementara'
                        : 'Tutup Permanen'}
                    </span>
                  </div>
                  <p className="text-[11px] text-[#5A655A] mt-0.5">
                    {dest.city_regency} · Alasan: {dest.closure_reason || 'Penutupan operasional'}
                  </p>
                </div>
                <button
                  type="button"
                  onClick={() => handleReopenDestination(dest)}
                  className="h-9 px-3.5 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-bold inline-flex items-center gap-1.5 transition"
                >
                  <RotateCcw className="w-3.5 h-3.5" />
                  <span>Buka Kembali (Aktifkan)</span>
                </button>
              </div>
            ))}
          </div>
        </div>
      )}

      {/* Info Perlindungan Riwayat */}
      <div className="p-3.5 rounded-2xl bg-[#E4E9DA]/60 border border-[#CFD8BE] text-xs text-[#234B24] flex items-center gap-2">
        <CheckCircle2 className="w-4 h-4 shrink-0" />
        <span>
          Penutupan lokasi menyembunyikan destinasi dari Beranda aplikasi tanpa menghapus riwayat Check-In atau stempel Paspor Digital pengguna lama.
        </span>
      </div>
    </div>
  );
};
