import React, { useCallback, useEffect, useId, useMemo, useState } from 'react';
import { TablePagination, usePagination } from './ui/TablePagination';
import {
  Building2,
  Globe2,
  Info,
  Loader2,
  MapPin,
  RefreshCw,
  Search,
  Users,
  Wifi,
  WifiOff,
} from 'lucide-react';
import { DisparVisitorOriginsData } from '../types/contract';
import {
  EMPTY_DISPAR_VISITOR_ORIGINS,
  fetchDisparVisitorOriginsWithBridge,
} from '../services/api';

interface VisitorOriginsAnalyticsPanelProps {
  showToast?: (message: string, type?: 'success' | 'info' | 'warning' | 'error') => void;
}

function formatPct(value: number, total: number): string {
  if (total <= 0) return '0%';
  const pct = (value / total) * 100;
  return pct >= 10 || Number.isInteger(pct) ? `${Math.round(pct)}%` : `${pct.toFixed(1)}%`;
}

export const VisitorOriginsAnalyticsPanel: React.FC<VisitorOriginsAnalyticsPanelProps> = ({
  showToast,
}) => {
  const [data, setData] = useState<DisparVisitorOriginsData>(EMPTY_DISPAR_VISITOR_ORIGINS);
  const [syncedRemote, setSyncedRemote] = useState(false);
  const [statusMessage, setStatusMessage] = useState<string>('');
  const [isLoading, setIsLoading] = useState(true);
  const [isRefreshing, setIsRefreshing] = useState(false);

  const [provinceScope, setProvinceScope] = useState<'all' | 'sumbar' | 'outside'>('all');
  const [citySearch, setCitySearch] = useState('');

  const provinceCaptionId = useId();
  const cityCaptionId = useId();

  const loadVisitorOrigins = useCallback(
    async (manual = false) => {
      if (manual) {
        setIsRefreshing(true);
      } else {
        setIsLoading(true);
      }
      try {
        const res = await fetchDisparVisitorOriginsWithBridge();
        setData(res.data);
        setSyncedRemote(res.syncedRemote);
        setStatusMessage(res.message || '');
        if (manual && showToast) {
          showToast(
            res.syncedRemote
              ? 'Distribusi asal wisatawan diperbarui dari PostgreSQL.'
              : res.message || 'Server backend sedang offline — data asal wisatawan belum dapat dimuat.',
            res.syncedRemote ? 'success' : 'warning'
          );
        }
      } finally {
        setIsLoading(false);
        setIsRefreshing(false);
      }
    },
    [showToast]
  );

  useEffect(() => {
    void loadVisitorOrigins(false);
  }, [loadVisitorOrigins]);

  const originBase = Math.max(0, data.total_with_origin || data.sumbar_count + data.outside_sumbar_count);
  const sumbarRatio = originBase > 0 ? Math.min(1, Math.max(0, data.sumbar_count / originBase)) : 0;
  const outsideRatio = originBase > 0 ? Math.min(1, Math.max(0, data.outside_sumbar_count / originBase)) : 0;

  // Geometri Donut Chart SVG
  const donutRadius = 64;
  const donutCircumference = 2 * Math.PI * donutRadius;
  const sumbarStroke = sumbarRatio * donutCircumference;
  const outsideStroke = outsideRatio * donutCircumference;

  const filteredProvinces = useMemo(() => {
    const list = Array.isArray(data.by_province) ? data.by_province : [];
    if (provinceScope === 'sumbar') {
      return list.filter(
        (p) => p.id === '13' || p.name.toLowerCase().includes('sumatera barat')
      );
    }
    if (provinceScope === 'outside') {
      return list.filter(
        (p) => p.id !== '13' && !p.name.toLowerCase().includes('sumatera barat')
      );
    }
    return list;
  }, [data.by_province, provinceScope]);

  const maxProvinceUsers = useMemo(
    () => Math.max(1, ...filteredProvinces.map((p) => p.total_users)),
    [filteredProvinces]
  );

  const filteredCities = useMemo(() => {
    const list = Array.isArray(data.by_city) ? data.by_city : [];
    const q = citySearch.trim().toLowerCase();
    if (!q) return list;
    return list.filter(
      (c) =>
        c.name.toLowerCase().includes(q) ||
        c.province_name.toLowerCase().includes(q) ||
        c.id.toLowerCase().includes(q)
    );
  }, [data.by_city, citySearch]);

  const maxCityUsers = useMemo(
    () => Math.max(1, ...filteredCities.map((c) => c.total_users)),
    [filteredCities]
  );

  const provincesPagination = usePagination(filteredProvinces, 10);
  const citiesPagination = usePagination(filteredCities, 10);

  return (
    <div className="space-y-6 no-print">
      {/* Header & Live Sync Status */}
      <section className="bg-white rounded-3xl p-6 shadow-sm border border-[#234B24]/10 space-y-5">
        <div className="flex flex-col md:flex-row md:items-center justify-between gap-3 border-b border-[#234B24]/10 pb-4">
          <div>
            <div className="flex items-center gap-2 flex-wrap">
              <Globe2 className="w-5 h-5 text-[#234B24]" />
              <h2 className="text-base font-extrabold text-[#1B1F1A]">
                Distribusi Asal Wisatawan Dispar Sumatera Barat
              </h2>
              <span
                className={`inline-flex items-center gap-1.5 px-2.5 py-0.5 rounded-full text-[10px] font-bold border ${
                  syncedRemote
                    ? 'bg-[#E4F7EC] text-[#146C3A] border-[#1E9E5A]/30'
                    : 'bg-amber-50 text-amber-800 border-amber-200'
                }`}
              >
                {syncedRemote ? <Wifi className="w-3 h-3" /> : <WifiOff className="w-3 h-3" />}
                <span>{syncedRemote ? 'Live PostgreSQL (users)' : 'Menunggu Backend Online'}</span>
              </span>
            </div>
            <p className="text-xs text-[#4A5248] mt-1">
              Sumber data langsung dari <code>GET /api/v1/analytics/dispar/visitor-origins</code> — memisahkan wisatawan Lokal Sumbar, Luar Sumbar, Top Provinsi (maks. 38), Top 25 Kab/Kota, dan akun yang belum mengisi asal.
            </p>
          </div>

          <button
            type="button"
            disabled={isLoading || isRefreshing}
            onClick={() => void loadVisitorOrigins(true)}
            className="min-h-[40px] px-3.5 rounded-xl bg-[#F6F3EC] hover:bg-[#ECE6D8] border border-[#CFD8BE] text-[#234B24] font-bold text-xs inline-flex items-center gap-2 self-start md:self-auto disabled:opacity-60"
          >
            {isLoading || isRefreshing ? (
              <Loader2 className="w-3.5 h-3.5 animate-spin" />
            ) : (
              <RefreshCw className="w-3.5 h-3.5" />
            )}
            <span>{isRefreshing ? 'Menyegarkan...' : 'Muat Ulang Data Live'}</span>
          </button>
        </div>

        {!syncedRemote && !isLoading && (
          <div
            role="status"
            className="p-3.5 rounded-2xl bg-amber-50/90 border border-amber-200 text-amber-900 text-xs flex items-start gap-2.5"
          >
            <Info className="w-4 h-4 shrink-0 mt-0.5 text-amber-700" />
            <div>
              <strong className="font-bold">Endpoint Analitik Asal Wisatawan belum terhubung.</strong>{' '}
              <span>
                {statusMessage ||
                  'Pastikan server Backend Go (BE-2) aktif dan mendukung GET /api/v1/analytics/dispar/visitor-origins agar grafik terisi otomatis dari tabel users PostgreSQL.'}
              </span>
            </div>
          </div>
        )}

        {/* 4 KPI Summary Cards */}
        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
          <div className="p-4 rounded-2xl bg-[#F6F3EC]/80 border border-[#CFD8BE] wisgo-card-interactive">
            <div className="flex items-center justify-between text-xs font-semibold text-[#4A5248]">
              <span>Total Wisatawan Terdaftar</span>
              <span className="w-8 h-8 rounded-xl bg-white border border-[#CFD8BE] flex items-center justify-center text-[#234B24]">
                <Users className="w-4 h-4" />
              </span>
            </div>
            <div className="mt-2.5 text-2xl font-black text-[#1B1F1A] tabular-nums tracking-tight">
              {data.total_registered_users.toLocaleString('id-ID')}
            </div>
            <p className="text-[11px] text-[#4A5248] mt-1">
              Seluruh akun terdaftar di tabel <code>users</code>
            </p>
          </div>

          <div className="p-4 rounded-2xl bg-white border border-[#1E9E5A]/25 shadow-[0_2px_10px_rgba(30,158,90,0.05)] wisgo-card-interactive">
            <div className="flex items-center justify-between text-xs font-semibold text-[#146C3A]">
              <span>Sudah Mengisi Asal</span>
              <span className="w-8 h-8 rounded-xl bg-[#E4F7EC] flex items-center justify-center text-[#1E9E5A]">
                <MapPin className="w-4 h-4" />
              </span>
            </div>
            <div className="mt-2.5 text-2xl font-black text-[#1E9E5A] tabular-nums tracking-tight">
              {data.total_with_origin.toLocaleString('id-ID')}
            </div>
            <p className="text-[11px] text-[#4A5248] mt-1 tabular-nums">
              {formatPct(data.total_with_origin, data.total_registered_users)} kelengkapan profil asal
            </p>
          </div>

          <div className="p-4 rounded-2xl bg-white border border-[#234B24]/20 shadow-[0_2px_10px_rgba(35,75,36,0.05)] wisgo-card-interactive">
            <div className="flex items-center justify-between text-xs font-semibold text-[#234B24]">
              <span>Lokal Sumatera Barat</span>
              <span className="w-8 h-8 rounded-xl bg-[#E4E9DA] flex items-center justify-center text-[#234B24]">
                <Building2 className="w-4 h-4" />
              </span>
            </div>
            <div className="mt-2.5 text-2xl font-black text-[#234B24] tabular-nums tracking-tight">
              {data.sumbar_count.toLocaleString('id-ID')}
            </div>
            <p className="text-[11px] text-[#234B24]/80 mt-1 tabular-nums">
              {formatPct(data.sumbar_count, originBase)} dari wisatawan ber-asal
            </p>
          </div>

          <div className="p-4 rounded-2xl bg-[#FFF6F3] border border-[#F26B4B]/25 shadow-[0_2px_10px_rgba(242,107,75,0.06)] wisgo-card-interactive">
            <div className="flex items-center justify-between text-xs font-semibold text-[#C2410C]">
              <span>Luar Sumatera Barat</span>
              <span className="w-8 h-8 rounded-xl bg-[#F26B4B]/15 flex items-center justify-center text-[#F26B4B]">
                <Globe2 className="w-4 h-4" />
              </span>
            </div>
            <div className="mt-2.5 text-2xl font-black text-[#C2410C] tabular-nums tracking-tight">
              {data.outside_sumbar_count.toLocaleString('id-ID')}
            </div>
            <p className="text-[11px] text-[#C2410C]/85 mt-1 tabular-nums">
              {formatPct(data.outside_sumbar_count, originBase)} dari wisatawan ber-asal
            </p>
          </div>
        </div>

        {/* Pemisahan Unspecified Count agar Grafik Bersih */}
        <div className="flex flex-wrap items-center justify-between gap-2 px-4 py-2.5 rounded-2xl bg-slate-50 border border-slate-200 text-xs text-slate-700">
          <div className="flex items-center gap-2">
            <span className="w-2.5 h-2.5 rounded-full bg-slate-400 shrink-0" />
            <span>
              <strong>{data.unspecified_count.toLocaleString('id-ID')} wisatawan</strong> belum mengisi asal daerah (<code>unspecified_count</code>) — dipisahkan dari grafik provinsi &amp; kab/kota agar distribusi tetap bersih.
            </span>
          </div>
          <span className="font-mono text-[11px] font-bold text-slate-500">
            {formatPct(data.unspecified_count, data.total_registered_users)} dari total
          </span>
        </div>
      </section>

      {/* Baris Grafik: Donut Lokal vs Luar Sumbar + Distribusi Provinsi */}
      <div className="grid grid-cols-1 lg:grid-cols-12 gap-6 items-start">
        {/* Donut Chart: Wisatawan Lokal Sumbar vs Luar Sumbar */}
        <section className="lg:col-span-5 bg-white rounded-3xl p-6 shadow-sm border border-[#234B24]/10 space-y-5">
          <div>
            <h3 className="text-sm font-extrabold text-[#1B1F1A]">
              Proporsi Lokal Sumbar vs Luar Sumbar
            </h3>
            <p className="text-[11px] text-[#4A5248] mt-0.5">
              Dihitung khusus dari wisatawan yang telah mengisi asal (<code>total_with_origin</code>).
            </p>
          </div>

          {isLoading ? (
            <div className="py-12 flex flex-col items-center justify-center gap-2 text-xs text-[#4A5248]">
              <Loader2 className="w-6 h-6 animate-spin text-[#234B24]" />
              <span>Memuat grafik asal wisatawan...</span>
            </div>
          ) : originBase === 0 ? (
            <div className="py-10 px-4 rounded-2xl bg-[#F6F3EC]/60 border border-dashed border-[#CFD8BE] text-center space-y-1">
              <p className="text-xs font-bold text-[#1B1F1A]">Belum ada data asal wisatawan</p>
              <p className="text-[11px] text-[#4A5248]">
                Grafik donut akan otomatis tampil setelah wisatawan mengisi provinsi &amp; kab/kota asal.
              </p>
            </div>
          ) : (
            <div className="flex flex-col items-center gap-5">
              <div className="relative w-48 h-48 flex items-center justify-center">
                <svg
                  viewBox="0 0 180 180"
                  role="img"
                  aria-label={`Donut chart asal wisatawan: Lokal Sumatera Barat ${data.sumbar_count} (${formatPct(data.sumbar_count, originBase)}), Luar Sumatera Barat ${data.outside_sumbar_count} (${formatPct(data.outside_sumbar_count, originBase)})`}
                  className="w-full h-full -rotate-90"
                >
                  <title>Proporsi Wisatawan Lokal Sumbar vs Luar Sumbar</title>
                  <circle
                    cx="90"
                    cy="90"
                    r={donutRadius}
                    fill="none"
                    stroke="#ECE6D8"
                    strokeWidth="22"
                  />
                  {/* Segment Lokal Sumatera Barat */}
                  <circle
                    cx="90"
                    cy="90"
                    r={donutRadius}
                    fill="none"
                    stroke="#234B24"
                    strokeWidth="22"
                    strokeDasharray={`${sumbarStroke} ${donutCircumference}`}
                    strokeDashoffset="0"
                    strokeLinecap="butt"
                  />
                  {/* Segment Luar Sumatera Barat */}
                  <circle
                    cx="90"
                    cy="90"
                    r={donutRadius}
                    fill="none"
                    stroke="#F26B4B"
                    strokeWidth="22"
                    strokeDasharray={`${outsideStroke} ${donutCircumference}`}
                    strokeDashoffset={-sumbarStroke}
                    strokeLinecap="butt"
                  />
                </svg>

                <div className="absolute inset-0 flex flex-col items-center justify-center text-center pointer-events-none">
                  <span className="text-[10px] font-bold uppercase tracking-wider text-[#4A5248]">
                    Terdata Asal
                  </span>
                  <span className="text-2xl font-black text-[#1B1F1A] leading-tight">
                    {originBase.toLocaleString('id-ID')}
                  </span>
                  <span className="text-[10px] text-[#4A5248]">wisatawan</span>
                </div>
              </div>

              <div className="w-full grid grid-cols-2 gap-3">
                <div className="p-3 rounded-2xl bg-[#E4F7EC]/50 border border-[#234B24]/15 space-y-1">
                  <div className="flex items-center gap-1.5 text-[11px] font-bold text-[#234B24]">
                    <span className="w-2.5 h-2.5 rounded-full bg-[#234B24]" />
                    <span>Lokal Sumbar</span>
                  </div>
                  <div className="text-lg font-black text-[#1B1F1A]">
                    {data.sumbar_count.toLocaleString('id-ID')}{' '}
                    <span className="text-xs font-bold text-[#234B24]">
                      ({formatPct(data.sumbar_count, originBase)})
                    </span>
                  </div>
                </div>

                <div className="p-3 rounded-2xl bg-[#FFF3EE] border border-[#F26B4B]/20 space-y-1">
                  <div className="flex items-center gap-1.5 text-[11px] font-bold text-[#C2410C]">
                    <span className="w-2.5 h-2.5 rounded-full bg-[#F26B4B]" />
                    <span>Luar Sumbar</span>
                  </div>
                  <div className="text-lg font-black text-[#1B1F1A]">
                    {data.outside_sumbar_count.toLocaleString('id-ID')}{' '}
                    <span className="text-xs font-bold text-[#C2410C]">
                      ({formatPct(data.outside_sumbar_count, originBase)})
                    </span>
                  </div>
                </div>
              </div>
            </div>
          )}
        </section>

        {/* Ranking Distribusi Provinsi (by_province, LIMIT 38) */}
        <section className="lg:col-span-7 bg-white rounded-3xl p-6 shadow-sm border border-[#234B24]/10 space-y-4">
          <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2">
            <div>
              <h3 id={provinceCaptionId} className="text-sm font-extrabold text-[#1B1F1A]">
                Distribusi Wisatawan per Provinsi ({filteredProvinces.length})
              </h3>
              <p className="text-[11px] text-[#4A5248] mt-0.5">
                Diurutkan dari provinsi penyumbang wisatawan terbanyak (maks. 38 provinsi).
              </p>
            </div>

            <div
              role="group"
              aria-label="Filter wilayah provinsi"
              className="inline-flex items-center p-1 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] gap-1 self-start"
            >
              {(
                [
                  { key: 'all', label: 'Semua' },
                  { key: 'sumbar', label: 'Sumbar' },
                  { key: 'outside', label: 'Luar Sumbar' },
                ] as const
              ).map((btn) => (
                <button
                  key={btn.key}
                  type="button"
                  onClick={() => setProvinceScope(btn.key)}
                  className={`px-2.5 py-1 rounded-lg text-[11px] font-bold transition ${
                    provinceScope === btn.key
                      ? 'bg-[#234B24] text-white'
                      : 'text-[#4A5248] hover:text-[#234B24]'
                  }`}
                >
                  {btn.label}
                </button>
              ))}
            </div>
          </div>

          {filteredProvinces.length === 0 ? (
            <div className="p-8 rounded-2xl bg-[#F6F3EC]/60 border border-dashed border-[#CFD8BE] text-center text-xs text-[#4A5248]">
              Belum ada data provinsi wisatawan yang tersedia.
            </div>
          ) : (
            <div
              tabIndex={0}
              role="region"
              aria-labelledby={provinceCaptionId}
              className="overflow-auto max-h-[340px] rounded-2xl border border-[#234B24]/10 focus:outline-2 focus:outline-[#234B24]"
            >
              <table className="w-full text-left border-separate border-spacing-0 text-xs">
                <caption className="sr-only">
                  Distribusi wisatawan terdaftar berdasarkan provinsi asal
                </caption>
                <thead className="sticky top-0 z-10 bg-[#F6F3EC] text-[#4A5248] text-[10px] uppercase tracking-wider">
                  <tr>
                    <th scope="col" className="py-2.5 px-3 font-extrabold border-b border-[#CFD8BE] w-10">
                      #
                    </th>
                    <th scope="col" className="py-2.5 px-3 font-extrabold border-b border-[#CFD8BE]">
                      Provinsi
                    </th>
                    <th scope="col" className="py-2.5 px-3 font-extrabold border-b border-[#CFD8BE] w-44">
                      Distribusi
                    </th>
                    <th
                      scope="col"
                      className="py-2.5 px-3 font-extrabold border-b border-[#CFD8BE] text-right"
                    >
                      Wisatawan
                    </th>
                    <th
                      scope="col"
                      className="py-2.5 px-3 font-extrabold border-b border-[#CFD8BE] text-right"
                    >
                      Porsi
                    </th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-[#234B24]/10 bg-white">
                  {provincesPagination.paginatedItems.map((prov, index) => {
                    const isSumbar =
                      prov.id === '13' || prov.name.toLowerCase().includes('sumatera barat');
                    const barWidth = Math.max(4, Math.round((prov.total_users / maxProvinceUsers) * 100));
                    return (
                      <tr key={`${prov.id}-${prov.name}`} className="hover:bg-[#F6F3EC]/50">
                        <td className="py-2.5 px-3 font-mono text-[11px] text-[#767676]">
                          {provincesPagination.startIndex + index}
                        </td>
                        <th
                          scope="row"
                          className="py-2.5 px-3 font-bold text-[#1B1F1A] whitespace-nowrap"
                        >
                          <div className="flex items-center gap-2">
                            <span>{prov.name}</span>
                            {isSumbar && (
                              <span className="px-1.5 py-0.5 rounded-full text-[9px] font-extrabold bg-[#E4F7EC] text-[#146C3A]">
                                Lokal
                              </span>
                            )}
                          </div>
                        </th>
                        <td className="py-2.5 px-3">
                          <div className="h-2.5 w-full rounded-full bg-[#ECE6D8] overflow-hidden">
                            <div
                              className={`h-full rounded-full ${
                                isSumbar ? 'bg-[#234B24]' : 'bg-[#F26B4B]'
                              }`}
                              style={{ width: `${barWidth}%` }}
                            />
                          </div>
                        </td>
                        <td className="py-2.5 px-3 text-right font-extrabold text-[#1B1F1A] whitespace-nowrap">
                          {prov.total_users.toLocaleString('id-ID')}
                        </td>
                        <td className="py-2.5 px-3 text-right font-semibold text-[#4A5248] whitespace-nowrap">
                          {formatPct(prov.total_users, originBase)}
                        </td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>
              <TablePagination
                currentPage={provincesPagination.currentPage}
                pageSize={provincesPagination.pageSize}
                totalItems={provincesPagination.totalItems}
                totalPages={provincesPagination.totalPages}
                startIndex={provincesPagination.startIndex}
                endIndex={provincesPagination.endIndex}
                onPageChange={provincesPagination.setCurrentPage}
                onPageSizeChange={provincesPagination.setPageSize}
                itemLabel="provinsi"
              />
            </div>
          )}
        </section>
      </div>

      {/* Tabel Top 25 Kabupaten/Kota Asal Wisatawan (by_city, LIMIT 25) */}
      <section className="bg-white rounded-3xl p-6 shadow-sm border border-[#234B24]/10 space-y-4">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
          <div>
            <h3 id={cityCaptionId} className="text-sm font-extrabold text-[#1B1F1A]">
              Top 25 Kabupaten / Kota Asal Wisatawan ({filteredCities.length})
            </h3>
            <p className="text-[11px] text-[#4A5248] mt-0.5">
              Peringkat kab/kota terbanyak dari seluruh Indonesia beserta nama provinsi asalnya.
            </p>
          </div>

          <div className="relative w-full sm:w-64">
            <Search className="w-3.5 h-3.5 absolute left-3 top-2.5 text-[#767676]" />
            <input
              type="search"
              value={citySearch}
              onChange={(e) => setCitySearch(e.target.value)}
              placeholder="Cari kab/kota atau provinsi..."
              aria-label="Cari kabupaten, kota, atau provinsi asal wisatawan"
              className="w-full pl-8 pr-3 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs"
            />
          </div>
        </div>

        {filteredCities.length === 0 ? (
          <div className="p-8 rounded-2xl bg-[#F6F3EC]/60 border border-dashed border-[#CFD8BE] text-center text-xs text-[#4A5248]">
            {citySearch.trim()
              ? `Tidak ada kab/kota yang cocok dengan "${citySearch.trim()}".`
              : 'Belum ada data kabupaten/kota asal wisatawan.'}
          </div>
        ) : (
          <div
            tabIndex={0}
            role="region"
            aria-labelledby={cityCaptionId}
            className="overflow-auto max-h-[420px] rounded-2xl border border-[#234B24]/10 focus:outline-2 focus:outline-[#234B24]"
          >
            <table className="w-full text-left border-separate border-spacing-0 text-xs">
              <caption className="sr-only">
                Top 25 kabupaten dan kota asal wisatawan Dispar Sumatera Barat
              </caption>
              <thead className="sticky top-0 z-10 bg-[#F6F3EC] text-[#4A5248] text-[10px] uppercase tracking-wider">
                <tr>
                  <th scope="col" className="py-2.5 px-3 font-extrabold border-b border-[#CFD8BE] w-12">
                    Rank
                  </th>
                  <th scope="col" className="py-2.5 px-3 font-extrabold border-b border-[#CFD8BE]">
                    Kabupaten / Kota
                  </th>
                  <th scope="col" className="py-2.5 px-3 font-extrabold border-b border-[#CFD8BE]">
                    Provinsi
                  </th>
                  <th scope="col" className="py-2.5 px-3 font-extrabold border-b border-[#CFD8BE] w-48">
                    Proporsi Relatif
                  </th>
                  <th
                    scope="col"
                    className="py-2.5 px-3 font-extrabold border-b border-[#CFD8BE] text-right"
                  >
                    Total Wisatawan
                  </th>
                </tr>
              </thead>
              <tbody className="divide-y divide-[#234B24]/10 bg-white">
                {citiesPagination.paginatedItems.map((city, idx) => {
                  const isSumbar =
                    city.province_id === '13' ||
                    city.province_name.toLowerCase().includes('sumatera barat');
                  const barWidth = Math.max(4, Math.round((city.total_users / maxCityUsers) * 100));
                  return (
                    <tr key={`${city.id}-${city.name}`} className="hover:bg-[#F6F3EC]/50">
                      <td className="py-2.5 px-3 font-mono font-bold text-[#767676]">
                        #{citiesPagination.startIndex + idx}
                      </td>
                      <th
                        scope="row"
                        className="py-2.5 px-3 font-bold text-[#1B1F1A] whitespace-nowrap"
                      >
                        {city.name}
                      </th>
                      <td className="py-2.5 px-3 whitespace-nowrap">
                        <span
                          className={`inline-flex items-center px-2 py-0.5 rounded-full text-[10px] font-bold ${
                            isSumbar
                              ? 'bg-[#E4F7EC] text-[#146C3A]'
                              : 'bg-[#FFF3EE] text-[#C2410C]'
                          }`}
                        >
                          {city.province_name || '-'}
                        </span>
                      </td>
                      <td className="py-2.5 px-3">
                        <div className="h-2.5 w-full rounded-full bg-[#ECE6D8] overflow-hidden">
                          <div
                            className={`h-full rounded-full ${
                              isSumbar ? 'bg-[#234B24]' : 'bg-[#F26B4B]'
                            }`}
                            style={{ width: `${barWidth}%` }}
                          />
                        </div>
                      </td>
                      <td className="py-2.5 px-3 text-right font-extrabold text-[#1B1F1A] whitespace-nowrap">
                        {city.total_users.toLocaleString('id-ID')}{' '}
                        <span className="text-[10px] font-semibold text-[#767676]">
                          ({formatPct(city.total_users, originBase)})
                        </span>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
            <TablePagination
              currentPage={citiesPagination.currentPage}
              pageSize={citiesPagination.pageSize}
              totalItems={citiesPagination.totalItems}
              totalPages={citiesPagination.totalPages}
              startIndex={citiesPagination.startIndex}
              endIndex={citiesPagination.endIndex}
              onPageChange={citiesPagination.setCurrentPage}
              onPageSizeChange={citiesPagination.setPageSize}
              itemLabel="kab/kota"
            />
          </div>
        )}
      </section>
    </div>
  );
};
