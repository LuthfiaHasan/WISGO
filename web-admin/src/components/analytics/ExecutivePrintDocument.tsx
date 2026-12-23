import React from 'react';
import {
  Challenge,
  Destination,
  DestinationClosureReport,
  DisparVisitorOriginsData,
  OpenTrip,
  OpenTripTransaction,
  RegencyHeatmapData,
  SosSignal,
  UserChallengeReward,
  UserProfileExperience,
} from '../../types/contract';

export type ReportChapterKey =
  | 'visitors_regions'
  | 'visitor_origins'
  | 'destinations_readiness'
  | 'tripgo_escrow'
  | 'incidents_sos'
  | 'gamification_passport';

export type SelectedReportChapters = Record<ReportChapterKey, boolean>;

export interface ExecutiveLetterheadConfig {
  authorityHeader: string;
  agencyName: string;
  agencyAddress: string;
  documentNumber: string;
  documentSubject: string;
  cityLocation: string;
  signatoryTitle: string;
  signatoryName: string;
  signatoryNip: string;
  stampLabel: string;
}

export const LETTERHEAD_STORAGE_KEY = 'wisgo_admin_report_letterhead_v1';

export const DEFAULT_LETTERHEAD_CONFIG: ExecutiveLetterheadConfig = {
  authorityHeader: 'OTORITAS PARIWISATA DAERAH',
  agencyName: 'DINAS PARIWISATA — EKOSISTEM WISGO',
  agencyAddress:
    'Portal Ekosistem Pariwisata Cerdas Nusantara (WISGO) · Dokumen Laporan Operasional & Analitik',
  documentNumber: `WISGO/LAP-EKS/${new Date().getFullYear()}/${String(new Date().getMonth() + 1).padStart(2, '0')}`,
  documentSubject: 'Laporan Eksekutif Pariwisata, Trip Go Escrow, Keamanan SOS & Gamifikasi',
  cityLocation: 'Padang',
  signatoryTitle: 'Kepala Dinas Pariwisata / Administrator Otoritas',
  signatoryName: '....................................................',
  signatoryNip: 'NIP. ........................................',
  stampLabel: 'OTORITAS PARIWISATA · WISGO',
};

export const DEFAULT_SELECTED_CHAPTERS: SelectedReportChapters = {
  visitors_regions: true,
  visitor_origins: true,
  destinations_readiness: true,
  tripgo_escrow: true,
  incidents_sos: true,
  gamification_passport: true,
};

export function loadSavedLetterhead(): ExecutiveLetterheadConfig {
  if (typeof window === 'undefined') return DEFAULT_LETTERHEAD_CONFIG;
  try {
    const raw = window.localStorage.getItem(LETTERHEAD_STORAGE_KEY);
    if (!raw) return DEFAULT_LETTERHEAD_CONFIG;
    const parsed = JSON.parse(raw) as Partial<ExecutiveLetterheadConfig>;
    return {
      ...DEFAULT_LETTERHEAD_CONFIG,
      ...parsed,
    };
  } catch {
    return DEFAULT_LETTERHEAD_CONFIG;
  }
}

export function saveLetterheadConfig(config: ExecutiveLetterheadConfig): void {
  if (typeof window === 'undefined') return;
  try {
    window.localStorage.setItem(LETTERHEAD_STORAGE_KEY, JSON.stringify(config));
  } catch {
    // Abaikan jika storage penuh
  }
}

export interface ReportPredictionDay {
  date: string;
  dayName: string;
  touristsEst: number;
  personalTouristsEst: number;
  groupTouristsEst: number;
  status: string;
}

export interface ReportIncidentRow {
  id: string;
  time: string;
  destination: string;
  incidentType: string;
  officer: string;
  actionTaken: string;
  status: string;
}

export interface ExecutivePrintDocumentProps {
  letterhead: ExecutiveLetterheadConfig;
  selectedChapters: SelectedReportChapters;
  reportPeriodLabel: string;
  activeFilterSummary: string;
  todayFormatted: string;
  // KPI Utama
  totalVisitorsDisplay: number;
  activeDestCount: number;
  totalDestCount: number;
  activeTripGoCount: number;
  tripGoTotalRevenue: number;
  resolutionRatePct: number;
  validPassportStamps: number;
  // Bab 1: Kunjungan & Wilayah
  regencies: RegencyHeatmapData[];
  predictionDays: ReportPredictionDay[];
  // Bab 2: Asal Wisatawan
  visitorOrigins: DisparVisitorOriginsData;
  // Bab 3: Destinasi & Kesiapan Medan
  destinations: Destination[];
  // Bab 4: Trip Go & Escrow
  openTrips: OpenTrip[];
  transactions: OpenTripTransaction[];
  // Bab 5: Insiden, SOS & Penutupan
  sosSignals: SosSignal[];
  closureReports: DestinationClosureReport[];
  incidentActionLog: ReportIncidentRow[];
  totalIncidentsCount: number;
  resolvedIncidentsCount: number;
  // Bab 6: Gamifikasi & Paspor
  challenges: Challenge[];
  claims: UserChallengeReward[];
  userProfiles: UserProfileExperience[];
}

function formatRupiah(amount: number): string {
  return `Rp ${(Number(amount) || 0).toLocaleString('id-ID')}`;
}

function formatShortDate(iso?: string | null): string {
  if (!iso) return '—';
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return String(iso);
  return d.toLocaleDateString('id-ID', {
    day: '2-digit',
    month: 'short',
    year: 'numeric',
  });
}

function formatEscrowStatus(status?: string): string {
  switch (status) {
    case 'ESCROW_LOCKED':
      return 'Escrow Aktif';
    case 'RELEASED':
      return 'Dicairkan';
    case 'PENDING_PAYMENT':
      return 'Menunggu Bayar';
    case 'REFUNDED':
      return 'Refund';
    case 'BERHASIL':
      return 'Lunas · Escrow';
    case 'MENUNGGU':
      return 'Menunggu Bayar';
    case 'REFUND':
      return 'Refund';
    default:
      return status || '—';
  }
}

export const ExecutivePrintDocument: React.FC<ExecutivePrintDocumentProps> = ({
  letterhead,
  selectedChapters,
  reportPeriodLabel,
  activeFilterSummary,
  todayFormatted,
  totalVisitorsDisplay,
  activeDestCount,
  totalDestCount,
  activeTripGoCount,
  tripGoTotalRevenue,
  resolutionRatePct,
  validPassportStamps,
  regencies,
  predictionDays,
  visitorOrigins,
  destinations,
  openTrips,
  transactions,
  sosSignals,
  closureReports,
  incidentActionLog,
  totalIncidentsCount,
  resolvedIncidentsCount,
  challenges,
  claims,
  userProfiles,
}) => {
  const sortedRegencies = [...regencies].sort(
    (a, b) => (b.visitor_count_week || 0) - (a.visitor_count_week || 0)
  );

  // Hitung rekap kategori destinasi
  const categoryBreakdown = Object.entries(
    destinations.reduce<
      Record<
        string,
        { total: number; active: number; has360: number; multiPhoto: number }
      >
    >((acc, d) => {
      const key = d.category || 'Lainnya';
      if (!acc[key]) acc[key] = { total: 0, active: 0, has360: 0, multiPhoto: 0 };
      acc[key].total += 1;
      if ((d.operational_status || 'active') === 'active') acc[key].active += 1;
      if ((d.scenes_360?.length || 0) > 0) acc[key].has360 += 1;
      if ((d.gallery_images?.length || 0) > 0) acc[key].multiPhoto += 1;
      return acc;
    }, {})
  ).sort((a, b) => b[1].total - a[1].total);

  // Rekap status Escrow transaksi
  const escrowSummary = transactions.reduce(
    (acc, tx) => {
      const amt = Number(tx.amount_idr) || 0;
      const raw = tx.raw_status || tx.status;
      if (raw === 'ESCROW_LOCKED') {
        acc.lockedCount += 1;
        acc.lockedAmount += amt;
      } else if (raw === 'RELEASED') {
        acc.releasedCount += 1;
        acc.releasedAmount += amt;
      } else if (raw === 'PENDING_PAYMENT' || raw === 'MENUNGGU') {
        acc.pendingCount += 1;
        acc.pendingAmount += amt;
      } else if (raw === 'REFUNDED' || raw === 'REFUND') {
        acc.refundedCount += 1;
        acc.refundedAmount += amt;
      } else if (raw === 'BERHASIL') {
        acc.lockedCount += 1;
        acc.lockedAmount += amt;
      }
      return acc;
    },
    {
      lockedCount: 0,
      lockedAmount: 0,
      releasedCount: 0,
      releasedAmount: 0,
      pendingCount: 0,
      pendingAmount: 0,
      refundedCount: 0,
      refundedAmount: 0,
    }
  );

  // Distribusi Level Petualang (tampilkan label nama level, bukan angka mentah)
  const levelDistribution = Object.entries(
    userProfiles.reduce<Record<string, number>>((acc, p) => {
      const levelLabel = p.level_name
        ? `Lv.${p.current_level || 1} — ${p.level_name}`
        : `Lv.${p.current_level || 1}`;
      acc[levelLabel] = (acc[levelLabel] || 0) + 1;
      return acc;
    }, {})
  ).sort((a, b) => b[1] - a[1]);

  const readyClaimsCount = claims.filter((c) => c.status === 'SIAP_KLAIM').length;
  const sentClaimsCount = claims.filter((c) => c.status === 'HADIAH_TERKIRIM').length;

  // Penomoran bab otomatis agar selalu berurutan (1, 2, 3...) meski sebagian bab tidak dicentang
  let chapterIndex = 0;
  const nextChapterNo = () => {
    chapterIndex += 1;
    return chapterIndex;
  };

  return (
    <div id="executive-report-print" className="hidden print:block text-black bg-white text-[11px] leading-snug">
      {/* KOP SURAT RESMI DINAMIS */}
      <div className="border-b-4 border-double border-black pb-3 text-center mb-4">
        <h2 className="text-sm font-bold tracking-wider uppercase">
          {letterhead.authorityHeader || DEFAULT_LETTERHEAD_CONFIG.authorityHeader}
        </h2>
        <h1 className="text-xl font-black uppercase tracking-tight">
          {letterhead.agencyName || DEFAULT_LETTERHEAD_CONFIG.agencyName}
        </h1>
        <p className="text-[10px] mt-0.5 text-gray-800">
          {letterhead.agencyAddress || DEFAULT_LETTERHEAD_CONFIG.agencyAddress}
        </p>
      </div>

      {/* METADATA SURAT */}
      <div className="flex justify-between items-start gap-4 text-[10.5px] mb-4 pb-2 border-b border-gray-400">
        <div className="space-y-0.5">
          <div>
            <strong>Nomor:</strong> {letterhead.documentNumber || '—'}
          </div>
          <div>
            <strong>Perihal:</strong> {letterhead.documentSubject || 'Laporan Eksekutif Pariwisata'}
          </div>
          <div>
            <strong>Cakupan Filter:</strong> {activeFilterSummary}
          </div>
        </div>
        <div className="text-right space-y-0.5 shrink-0">
          <div>
            <strong>Periode:</strong> {reportPeriodLabel}
          </div>
          <div>
            <strong>Tanggal Terbit:</strong> {todayFormatted}
          </div>
        </div>
      </div>

      {/* RINGKASAN EKSEKUTIF KPI (6 METRIK) */}
      <div className="grid grid-cols-3 gap-2 mb-5 p-2.5 bg-gray-50 border border-gray-300 rounded text-center print-avoid-break">
        <div className="p-1.5 border-r border-gray-200">
          <span className="text-[9.5px] text-gray-600 block uppercase">Total Kunjungan</span>
          <strong className="text-sm text-black">
            {totalVisitorsDisplay.toLocaleString('id-ID')}
          </strong>
        </div>
        <div className="p-1.5 border-r border-gray-200">
          <span className="text-[9.5px] text-gray-600 block uppercase">Destinasi Aktif</span>
          <strong className="text-sm text-black">
            {activeDestCount} / {totalDestCount}
          </strong>
        </div>
        <div className="p-1.5">
          <span className="text-[9.5px] text-gray-600 block uppercase">Stempel Paspor GPS</span>
          <strong className="text-sm text-black">
            {validPassportStamps.toLocaleString('id-ID')}
          </strong>
        </div>
        <div className="p-1.5 border-t border-r border-gray-200">
          <span className="text-[9.5px] text-gray-600 block uppercase">Agenda Trip Go</span>
          <strong className="text-sm text-black">{activeTripGoCount} Agenda</strong>
        </div>
        <div className="p-1.5 border-t border-r border-gray-200">
          <span className="text-[9.5px] text-gray-600 block uppercase">Omset Escrow Lunas</span>
          <strong className="text-sm text-black font-mono">
            {formatRupiah(tripGoTotalRevenue)}
          </strong>
        </div>
        <div className="p-1.5 border-t border-gray-200">
          <span className="text-[9.5px] text-gray-600 block uppercase">Penyelesaian Insiden</span>
          <strong className="text-sm text-black">
            {resolutionRatePct}% ({resolvedIncidentsCount}/{totalIncidentsCount})
          </strong>
        </div>
      </div>

      {/* BAB 1: KUNJUNGAN & SEBARAN WILAYAH */}
      {selectedChapters.visitors_regions && (
        <section className="mb-5 print-section">
          <h3 className="text-xs font-extrabold uppercase mb-2 pb-1 border-b border-gray-300">
            {nextChapterNo()}. Rekapitulasi Kunjungan &amp; Sebaran Wilayah ({sortedRegencies.length} Wilayah)
          </h3>

          <table className="w-full text-[10px] border border-gray-300 border-collapse mb-3">
            <thead>
              <tr className="bg-gray-100 text-left">
                <th className="border border-gray-300 p-1 text-center w-8">No</th>
                <th className="border border-gray-300 p-1">Kabupaten / Kota</th>
                <th className="border border-gray-300 p-1">Destinasi Utama</th>
                <th className="border border-gray-300 p-1 text-right">Kunjungan / Minggu</th>
                <th className="border border-gray-300 p-1 text-center">Domestik / Wisman</th>
                <th className="border border-gray-300 p-1 text-center">Status Kepadatan</th>
              </tr>
            </thead>
            <tbody>
              {sortedRegencies.length === 0 ? (
                <tr>
                  <td colSpan={6} className="border border-gray-300 p-2 text-center text-gray-500">
                    Tidak ada data wilayah pada filter aktif.
                  </td>
                </tr>
              ) : (
                sortedRegencies.map((r, idx) => (
                  <tr key={r.id}>
                    <td className="border border-gray-300 p-1 text-center font-semibold">{idx + 1}</td>
                    <td className="border border-gray-300 p-1 font-semibold">{r.name}</td>
                    <td className="border border-gray-300 p-1">{r.top_destination || '—'}</td>
                    <td className="border border-gray-300 p-1 text-right font-bold">
                      {(r.visitor_count_week || 0).toLocaleString('id-ID')}
                    </td>
                    <td className="border border-gray-300 p-1 text-center">
                      {r.domestic_pct}% / {r.foreign_myr_pct}%
                    </td>
                    <td className="border border-gray-300 p-1 text-center">{r.crowd_status}</td>
                  </tr>
                ))
              )}
            </tbody>
          </table>

          {predictionDays.length > 0 && (
            <div className="print-avoid-break">
              <p className="text-[10px] font-bold uppercase text-gray-700 mb-1">
                Proyeksi Kunjungan 7 Hari ke Depan
              </p>
              <table className="w-full text-[9.5px] border border-gray-300 border-collapse">
                <thead>
                  <tr className="bg-gray-100 text-left">
                    <th className="border border-gray-300 p-1">Hari &amp; Tanggal</th>
                    <th className="border border-gray-300 p-1 text-right">Personal</th>
                    <th className="border border-gray-300 p-1 text-right">Rombongan / Trip Go</th>
                    <th className="border border-gray-300 p-1 text-right">Estimasi Total</th>
                    <th className="border border-gray-300 p-1 text-center">Status Prediksi</th>
                  </tr>
                </thead>
                <tbody>
                  {predictionDays.map((day) => (
                    <tr key={day.date}>
                      <td className="border border-gray-300 p-1 font-semibold">
                        {day.dayName}, {day.date}
                      </td>
                      <td className="border border-gray-300 p-1 text-right">
                        {day.personalTouristsEst.toLocaleString('id-ID')}
                      </td>
                      <td className="border border-gray-300 p-1 text-right">
                        {day.groupTouristsEst.toLocaleString('id-ID')}
                      </td>
                      <td className="border border-gray-300 p-1 text-right font-bold">
                        {day.touristsEst.toLocaleString('id-ID')}
                      </td>
                      <td className="border border-gray-300 p-1 text-center">{day.status}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </section>
      )}

      {/* BAB 2: DISTRIBUSI ASAL WISATAWAN */}
      {selectedChapters.visitor_origins && (
        <section className="mb-5 print-section">
          <h3 className="text-xs font-extrabold uppercase mb-2 pb-1 border-b border-gray-300">
            {nextChapterNo()}. Distribusi Asal Wisatawan Terdaftar (Data Live)
          </h3>

          <div className="grid grid-cols-4 gap-2 mb-3 p-2 bg-gray-50 border border-gray-300 rounded text-center text-[10px] print-avoid-break">
            <div>
              <span className="text-gray-600 block">Total Akun Wisatawan</span>
              <strong>{visitorOrigins.total_registered_users.toLocaleString('id-ID')}</strong>
            </div>
            <div>
              <span className="text-gray-600 block">Domisili Terisi</span>
              <strong>{visitorOrigins.total_with_origin.toLocaleString('id-ID')}</strong>
            </div>
            <div>
              <span className="text-gray-600 block">Dalam Provinsi</span>
              <strong>{visitorOrigins.sumbar_count.toLocaleString('id-ID')}</strong>
            </div>
            <div>
              <span className="text-gray-600 block">Luar Provinsi</span>
              <strong>{visitorOrigins.outside_sumbar_count.toLocaleString('id-ID')}</strong>
            </div>
          </div>

          <div className="grid grid-cols-2 gap-3">
            <div>
              <p className="text-[10px] font-bold uppercase text-gray-700 mb-1">
                Rekap Berdasarkan Provinsi Asal
              </p>
              <table className="w-full text-[9.5px] border border-gray-300 border-collapse">
                <thead>
                  <tr className="bg-gray-100 text-left">
                    <th className="border border-gray-300 p-1 text-center w-7">No</th>
                    <th className="border border-gray-300 p-1">Provinsi</th>
                    <th className="border border-gray-300 p-1 text-right">Wisatawan</th>
                  </tr>
                </thead>
                <tbody>
                  {visitorOrigins.by_province.length === 0 ? (
                    <tr>
                      <td colSpan={3} className="border border-gray-300 p-1.5 text-center text-gray-500">
                        Belum ada data domisili provinsi.
                      </td>
                    </tr>
                  ) : (
                    visitorOrigins.by_province.slice(0, 12).map((p, idx) => (
                      <tr key={p.id || p.name}>
                        <td className="border border-gray-300 p-1 text-center">{idx + 1}</td>
                        <td className="border border-gray-300 p-1 font-medium">{p.name}</td>
                        <td className="border border-gray-300 p-1 text-right font-bold">
                          {p.total_users.toLocaleString('id-ID')}
                        </td>
                      </tr>
                    ))
                  )}
                </tbody>
              </table>
            </div>

            <div>
              <p className="text-[10px] font-bold uppercase text-gray-700 mb-1">
                Top 12 Kabupaten / Kota Asal
              </p>
              <table className="w-full text-[9.5px] border border-gray-300 border-collapse">
                <thead>
                  <tr className="bg-gray-100 text-left">
                    <th className="border border-gray-300 p-1 text-center w-7">No</th>
                    <th className="border border-gray-300 p-1">Kota / Kabupaten</th>
                    <th className="border border-gray-300 p-1 text-right">Wisatawan</th>
                  </tr>
                </thead>
                <tbody>
                  {visitorOrigins.by_city.length === 0 ? (
                    <tr>
                      <td colSpan={3} className="border border-gray-300 p-1.5 text-center text-gray-500">
                        Belum ada data domisili kota/kabupaten.
                      </td>
                    </tr>
                  ) : (
                    visitorOrigins.by_city.slice(0, 12).map((c, idx) => (
                      <tr key={c.id || c.name}>
                        <td className="border border-gray-300 p-1 text-center">{idx + 1}</td>
                        <td className="border border-gray-300 p-1">
                          <span className="font-medium">{c.name}</span>
                          {c.province_name ? (
                            <span className="text-gray-500"> ({c.province_name})</span>
                          ) : null}
                        </td>
                        <td className="border border-gray-300 p-1 text-right font-bold">
                          {c.total_users.toLocaleString('id-ID')}
                        </td>
                      </tr>
                    ))
                  )}
                </tbody>
              </table>
            </div>
          </div>
        </section>
      )}

      {/* BAB 3: DIREKTORI DESTINASI & KESIAPAN MEDAN */}
      {selectedChapters.destinations_readiness && (
        <section className="mb-5 print-section">
          <h3 className="text-xs font-extrabold uppercase mb-2 pb-1 border-b border-gray-300">
            {nextChapterNo()}. Rekap Direktori Destinasi &amp; Kesiapan Medan ({destinations.length} Destinasi)
          </h3>

          <table className="w-full text-[9.5px] border border-gray-300 border-collapse mb-3 print-avoid-break">
            <thead>
              <tr className="bg-gray-100 text-left">
                <th className="border border-gray-300 p-1">Kategori Destinasi</th>
                <th className="border border-gray-300 p-1 text-center">Total</th>
                <th className="border border-gray-300 p-1 text-center">Aktif</th>
                <th className="border border-gray-300 p-1 text-center">Panorama 360°</th>
                <th className="border border-gray-300 p-1 text-center">Galeri Multi-Foto</th>
              </tr>
            </thead>
            <tbody>
              {categoryBreakdown.length === 0 ? (
                <tr>
                  <td colSpan={5} className="border border-gray-300 p-1.5 text-center text-gray-500">
                    Tidak ada destinasi pada filter aktif.
                  </td>
                </tr>
              ) : (
                categoryBreakdown.map(([catName, stat]) => (
                  <tr key={catName}>
                    <td className="border border-gray-300 p-1 font-semibold">{catName}</td>
                    <td className="border border-gray-300 p-1 text-center font-bold">{stat.total}</td>
                    <td className="border border-gray-300 p-1 text-center">{stat.active}</td>
                    <td className="border border-gray-300 p-1 text-center">{stat.has360}</td>
                    <td className="border border-gray-300 p-1 text-center">{stat.multiPhoto}</td>
                  </tr>
                ))
              )}
            </tbody>
          </table>

          <table className="w-full text-[9.5px] border border-gray-300 border-collapse">
            <thead>
              <tr className="bg-gray-100 text-left">
                <th className="border border-gray-300 p-1 text-center w-7">No</th>
                <th className="border border-gray-300 p-1">Nama Destinasi</th>
                <th className="border border-gray-300 p-1">Wilayah</th>
                <th className="border border-gray-300 p-1">Kategori</th>
                <th className="border border-gray-300 p-1">Akses &amp; Trekking</th>
                <th className="border border-gray-300 p-1 text-center">Sinyal</th>
                <th className="border border-gray-300 p-1 text-center">Status</th>
              </tr>
            </thead>
            <tbody>
              {destinations.slice(0, 40).map((d, idx) => (
                <tr key={d.id}>
                  <td className="border border-gray-300 p-1 text-center">{idx + 1}</td>
                  <td className="border border-gray-300 p-1 font-semibold">{d.name}</td>
                  <td className="border border-gray-300 p-1">{d.city_regency}</td>
                  <td className="border border-gray-300 p-1">{d.category}</td>
                  <td className="border border-gray-300 p-1">
                    {d.medan_indicator?.vehicle_access || '—'}
                    {d.medan_indicator?.trekking_level
                      ? ` · ${d.medan_indicator.trekking_level}`
                      : ''}
                  </td>
                  <td className="border border-gray-300 p-1 text-center">
                    {d.medan_indicator?.cellular_signal || '—'}
                  </td>
                  <td className="border border-gray-300 p-1 text-center">
                    {(d.operational_status || 'active') === 'active'
                      ? 'Aktif'
                      : d.operational_status === 'temporarily_closed'
                        ? 'Tutup Sementara'
                        : 'Tutup Permanen'}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
          {destinations.length > 40 && (
            <p className="text-[9px] text-gray-500 mt-1 italic">
              * Menampilkan 40 dari {destinations.length} destinasi. Gunakan ekspor CSV untuk daftar penuh.
            </p>
          )}
        </section>
      )}

      {/* BAB 4: TRIP GO & AUDIT KEUANGAN ESCROW */}
      {selectedChapters.tripgo_escrow && (
        <section className="mb-5 print-section">
          <h3 className="text-xs font-extrabold uppercase mb-2 pb-1 border-b border-gray-300">
            {nextChapterNo()}. Laporan Operasional Trip Go &amp; Audit Keuangan Escrow
          </h3>

          <div className="grid grid-cols-4 gap-2 mb-3 p-2 bg-gray-50 border border-gray-300 rounded text-center text-[9.5px] print-avoid-break">
            <div>
              <span className="text-gray-600 block">Escrow Aktif ({escrowSummary.lockedCount})</span>
              <strong className="font-mono">{formatRupiah(escrowSummary.lockedAmount)}</strong>
            </div>
            <div>
              <span className="text-gray-600 block">Dicairkan ({escrowSummary.releasedCount})</span>
              <strong className="font-mono">{formatRupiah(escrowSummary.releasedAmount)}</strong>
            </div>
            <div>
              <span className="text-gray-600 block">Menunggu Bayar ({escrowSummary.pendingCount})</span>
              <strong className="font-mono">{formatRupiah(escrowSummary.pendingAmount)}</strong>
            </div>
            <div>
              <span className="text-gray-600 block">Refund ({escrowSummary.refundedCount})</span>
              <strong className="font-mono">{formatRupiah(escrowSummary.refundedAmount)}</strong>
            </div>
          </div>

          <p className="text-[10px] font-bold uppercase text-gray-700 mb-1">
            Daftar Agenda Trip Go ({openTrips.length} Agenda)
          </p>
          <table className="w-full text-[9.5px] border border-gray-300 border-collapse mb-3">
            <thead>
              <tr className="bg-gray-100 text-left">
                <th className="border border-gray-300 p-1 text-center w-7">No</th>
                <th className="border border-gray-300 p-1">Judul Agenda &amp; Penyelenggara</th>
                <th className="border border-gray-300 p-1">Berangkat</th>
                <th className="border border-gray-300 p-1 text-center">Kuota</th>
                <th className="border border-gray-300 p-1 text-right">Dana Escrow</th>
                <th className="border border-gray-300 p-1 text-center">Status</th>
              </tr>
            </thead>
            <tbody>
              {openTrips.length === 0 ? (
                <tr>
                  <td colSpan={6} className="border border-gray-300 p-1.5 text-center text-gray-500">
                    Belum ada agenda Trip Go tercatat.
                  </td>
                </tr>
              ) : (
                openTrips.slice(0, 25).map((t, idx) => (
                  <tr key={t.id}>
                    <td className="border border-gray-300 p-1 text-center">{idx + 1}</td>
                    <td className="border border-gray-300 p-1">
                      <span className="font-semibold block">{t.title}</span>
                      <span className="text-gray-600 text-[9px]">{t.trip_leader_name || 'Host Trip Go'}</span>
                    </td>
                    <td className="border border-gray-300 p-1">{formatShortDate(t.departure_date)}</td>
                    <td className="border border-gray-300 p-1 text-center">
                      {t.quota_filled ?? 0} /{' '}
                      {t.quota_max && t.quota_max > 0
                        ? t.quota_max
                        : (t.quota_filled ?? 0) + (t.available_seats ?? 0)}
                    </td>
                    <td className="border border-gray-300 p-1 text-right font-mono font-semibold">
                      {formatRupiah(t.escrow_amount_idr || 0)}
                    </td>
                    <td className="border border-gray-300 p-1 text-center">
                      {t.verification_status === 'pending_admin'
                        ? 'Menunggu Verifikasi'
                        : t.verification_status === 'rejected'
                          ? 'Ditolak'
                          : 'Aktif / Disetujui'}
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>

          <p className="text-[10px] font-bold uppercase text-gray-700 mb-1">
            Audit Transaksi Pembayaran Escrow ({transactions.length} Transaksi — Read-Only Tanpa QR)
          </p>
          <table className="w-full text-[9.5px] border border-gray-300 border-collapse">
            <thead>
              <tr className="bg-gray-100 text-left">
                <th className="border border-gray-300 p-1">Kode Booking</th>
                <th className="border border-gray-300 p-1">Agenda Trip Go</th>
                <th className="border border-gray-300 p-1">Peserta</th>
                <th className="border border-gray-300 p-1 text-center">Kursi</th>
                <th className="border border-gray-300 p-1 text-center">Kanal</th>
                <th className="border border-gray-300 p-1 text-right">Nominal</th>
                <th className="border border-gray-300 p-1 text-center">Status Escrow</th>
              </tr>
            </thead>
            <tbody>
              {transactions.length === 0 ? (
                <tr>
                  <td colSpan={7} className="border border-gray-300 p-1.5 text-center text-gray-500">
                    Belum ada transaksi pembayaran Escrow.
                  </td>
                </tr>
              ) : (
                transactions.slice(0, 30).map((tx) => (
                  <tr key={tx.id}>
                    <td className="border border-gray-300 p-1 font-mono font-semibold">
                      {tx.transaction_code || tx.eticket_code || '—'}
                    </td>
                    <td className="border border-gray-300 p-1">{tx.trip_title || '—'}</td>
                    <td className="border border-gray-300 p-1">{tx.participant_name || '—'}</td>
                    <td className="border border-gray-300 p-1 text-center">{tx.seats_booked || 1}</td>
                    <td className="border border-gray-300 p-1 text-center">{tx.payment_channel || '—'}</td>
                    <td className="border border-gray-300 p-1 text-right font-mono font-semibold">
                      {formatRupiah(tx.amount_idr)}
                    </td>
                    <td className="border border-gray-300 p-1 text-center">
                      {formatEscrowStatus(tx.raw_status || tx.status)}
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </section>
      )}

      {/* BAB 5: INSIDEN LAPANGAN, SOS & PENUTUPAN WISATA */}
      {selectedChapters.incidents_sos && (
        <section className="mb-5 print-section">
          <h3 className="text-xs font-extrabold uppercase mb-2 pb-1 border-b border-gray-300">
            {nextChapterNo()}. Laporan Insiden Lapangan, Sinyal SOS &amp; Penutupan Wisata
          </h3>

          <div className="grid grid-cols-4 gap-2 mb-3 p-2 bg-gray-50 border border-gray-300 rounded text-center text-[9.5px] print-avoid-break">
            <div>
              <span className="text-gray-600 block">Total Insiden Tercatat</span>
              <strong>{totalIncidentsCount}</strong>
            </div>
            <div>
              <span className="text-gray-600 block">Sinyal SOS Masuk</span>
              <strong>{sosSignals.length}</strong>
            </div>
            <div>
              <span className="text-gray-600 block">Laporan Penutupan</span>
              <strong>{closureReports.length}</strong>
            </div>
            <div>
              <span className="text-gray-600 block">Tingkat Penyelesaian</span>
              <strong>{resolutionRatePct}%</strong>
            </div>
          </div>

          <table className="w-full text-[9.5px] border border-gray-300 border-collapse">
            <thead>
              <tr className="bg-gray-100 text-left">
                <th className="border border-gray-300 p-1">Waktu</th>
                <th className="border border-gray-300 p-1">Lokasi / Destinasi</th>
                <th className="border border-gray-300 p-1">Jenis Insiden</th>
                <th className="border border-gray-300 p-1">Tindakan / Catatan</th>
                <th className="border border-gray-300 p-1 text-center">Status</th>
              </tr>
            </thead>
            <tbody>
              {incidentActionLog.length === 0 ? (
                <tr>
                  <td colSpan={5} className="border border-gray-300 p-1.5 text-center text-gray-500">
                    Tidak ada catatan insiden atau laporan darurat pada periode ini.
                  </td>
                </tr>
              ) : (
                incidentActionLog.slice(0, 25).map((row) => (
                  <tr key={row.id}>
                    <td className="border border-gray-300 p-1 whitespace-nowrap">{row.time}</td>
                    <td className="border border-gray-300 p-1 font-semibold">{row.destination}</td>
                    <td className="border border-gray-300 p-1">{row.incidentType}</td>
                    <td className="border border-gray-300 p-1">{row.actionTaken}</td>
                    <td className="border border-gray-300 p-1 text-center font-semibold">
                      {row.status}
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </section>
      )}

      {/* BAB 6: GAMIFIKASI, PASPOR DIGITAL & CHALLENGE */}
      {selectedChapters.gamification_passport && (
        <section className="mb-5 print-section">
          <h3 className="text-xs font-extrabold uppercase mb-2 pb-1 border-b border-gray-300">
            {nextChapterNo()}. Laporan Gamifikasi, Paspor Digital &amp; Challenge Wisatawan
          </h3>

          <div className="grid grid-cols-4 gap-2 mb-3 p-2 bg-gray-50 border border-gray-300 rounded text-center text-[9.5px] print-avoid-break">
            <div>
              <span className="text-gray-600 block">Program Challenge</span>
              <strong>{challenges.length} Program</strong>
            </div>
            <div>
              <span className="text-gray-600 block">Profil Wisatawan Aktif</span>
              <strong>{userProfiles.length.toLocaleString('id-ID')}</strong>
            </div>
            <div>
              <span className="text-gray-600 block">Klaim Siap Diproses</span>
              <strong>{readyClaimsCount}</strong>
            </div>
            <div>
              <span className="text-gray-600 block">Hadiah / E-Sertifikat Terbit</span>
              <strong>{sentClaimsCount}</strong>
            </div>
          </div>

          <div className="grid grid-cols-1 gap-3">
            <table className="w-full text-[9.5px] border border-gray-300 border-collapse">
              <thead>
                <tr className="bg-gray-100 text-left">
                  <th className="border border-gray-300 p-1 text-center w-7">No</th>
                  <th className="border border-gray-300 p-1">Program Tantangan</th>
                  <th className="border border-gray-300 p-1">Kategori</th>
                  <th className="border border-gray-300 p-1 text-center">Target Spot</th>
                  <th className="border border-gray-300 p-1 text-center">Peserta</th>
                  <th className="border border-gray-300 p-1">Hadiah &amp; XP</th>
                  <th className="border border-gray-300 p-1 text-center">Status</th>
                </tr>
              </thead>
              <tbody>
                {challenges.length === 0 ? (
                  <tr>
                    <td colSpan={7} className="border border-gray-300 p-1.5 text-center text-gray-500">
                      Belum ada program tantangan terdaftar.
                    </td>
                  </tr>
                ) : (
                  challenges.map((ch, idx) => (
                    <tr key={ch.id}>
                      <td className="border border-gray-300 p-1 text-center">{idx + 1}</td>
                      <td className="border border-gray-300 p-1 font-semibold">{ch.title}</td>
                      <td className="border border-gray-300 p-1">{ch.category || 'Umum'}</td>
                      <td className="border border-gray-300 p-1 text-center">
                        {ch.target_destination_count} Spot
                      </td>
                      <td className="border border-gray-300 p-1 text-center font-bold">
                        {ch.participant_count ?? 0}
                      </td>
                      <td className="border border-gray-300 p-1">
                        +{ch.reward_points} XP · {ch.reward_title}
                      </td>
                      <td className="border border-gray-300 p-1 text-center">
                        {ch.is_active ? 'Aktif' : 'Non-Aktif'}
                      </td>
                    </tr>
                  ))
                )}
              </tbody>
            </table>

            {levelDistribution.length > 0 && (
              <div className="print-avoid-break">
                <p className="text-[10px] font-bold uppercase text-gray-700 mb-1">
                  Sebaran Level Petualang Wisatawan
                </p>
                <table className="w-full text-[9.5px] border border-gray-300 border-collapse">
                  <thead>
                    <tr className="bg-gray-100 text-left">
                      <th className="border border-gray-300 p-1">Level Petualang</th>
                      <th className="border border-gray-300 p-1 text-right">Jumlah Wisatawan</th>
                    </tr>
                  </thead>
                  <tbody>
                    {levelDistribution.map(([lvl, count]) => (
                      <tr key={lvl}>
                        <td className="border border-gray-300 p-1 font-medium">{lvl}</td>
                        <td className="border border-gray-300 p-1 text-right font-bold">
                          {count.toLocaleString('id-ID')}
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
          </div>
        </section>
      )}

      {/* PENGESAHAN & TANDA TANGAN DINAMIS */}
      <div className="pt-4 mt-4 border-t border-gray-300 flex justify-between items-end text-[10.5px] print-avoid-break">
        <div className="max-w-xs text-[9.5px] text-gray-600 space-y-1">
          <p className="italic">
            Dokumen ini diterbitkan secara otomatis dari data live Portal Otoritas Pariwisata WISGO.
          </p>
          <p>Dicetak pada: {todayFormatted}</p>
        </div>
        <div className="text-center w-64">
          <p>
            {letterhead.cityLocation || 'Indonesia'}, {todayFormatted}
          </p>
          <p className="font-bold">{letterhead.signatoryTitle}</p>
          <div className="h-16 flex items-center justify-center my-1">
            <div className="px-3 py-1.5 rounded-full border-2 border-gray-500/60 text-gray-700 text-[8.5px] font-bold uppercase tracking-wider rotate-[-6deg]">
              {letterhead.stampLabel || DEFAULT_LETTERHEAD_CONFIG.stampLabel}
            </div>
          </div>
          <p className="font-extrabold underline text-xs">{letterhead.signatoryName}</p>
          {letterhead.signatoryNip ? (
            <p className="text-[10px] text-gray-700">{letterhead.signatoryNip}</p>
          ) : null}
        </div>
      </div>
    </div>
  );
};
