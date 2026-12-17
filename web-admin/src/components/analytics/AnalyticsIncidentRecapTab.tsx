import React from 'react';
import { AlertTriangle, Clock, ShieldCheck } from 'lucide-react';
import { TablePagination, usePagination } from '../ui/TablePagination';

export interface IncidentCategoryItemView {
  name: string;
  count: number;
  percentage: number;
  color: string;
  badgeBg: string;
  badgeText: string;
}

export interface UnifiedIncidentActionRowView {
  id: string;
  time: string;
  destination: string;
  incidentType: string;
  officer: string;
  actionTaken: string;
  status: string;
}

interface AnalyticsIncidentRecapTabProps {
  reactiveIncidentCategories: IncidentCategoryItemView[];
  totalIncidentsCount: number;
  resolvedIncidentsCount: number;
  resolutionRatePct: number;
  liveIncidentActionLog: UnifiedIncidentActionRowView[];
}

export const AnalyticsIncidentRecapTab: React.FC<AnalyticsIncidentRecapTabProps> = ({
  reactiveIncidentCategories,
  totalIncidentsCount,
  resolvedIncidentsCount,
  resolutionRatePct,
  liveIncidentActionLog,
}) => {
  const incidentLogPagination = usePagination(liveIncidentActionLog, 10);

  return (
    <div className="space-y-6 no-print">
      <div className="grid grid-cols-1 lg:grid-cols-12 gap-6">
        <div className="lg:col-span-6 bg-white rounded-3xl p-6 lg:p-7 shadow-sm border border-[#234B24]/10 flex flex-col justify-between space-y-6">
          <div>
            <h3 className="text-base lg:text-lg font-extrabold text-[#1B1F1A] flex items-center gap-2">
              <AlertTriangle className="w-5 h-5 text-[#F26B4B]" />
              <span>Komposisi Laporan &amp; Alert Lapangan (Live)</span>
            </h3>
            <p className="text-xs text-[#4A5248] mt-0.5">
              Agregasi langsung dari Laporan Penutupan Lokasi, Jalur Ekstrem, dan Sinyal Darurat SOS.
            </p>
          </div>

          <div className="flex flex-col sm:flex-row items-center justify-center gap-6 py-2">
            {(() => {
              let cumulativeOffset = 0;
              const circ = 238.76;
              return (
                <div className="relative w-44 h-44 shrink-0 flex items-center justify-center">
                  <svg viewBox="0 0 100 100" className="w-full h-full -rotate-90">
                    <circle
                      cx="50"
                      cy="50"
                      r="38"
                      fill="none"
                      stroke="#F6F3EC"
                      strokeWidth="16"
                    />
                    {totalIncidentsCount > 0 ? (
                      reactiveIncidentCategories.map((cat, idx) => {
                        const strokeLen = (cat.percentage / 100) * circ;
                        const offset = -cumulativeOffset;
                        cumulativeOffset += strokeLen;
                        return (
                          <circle
                            key={idx}
                            cx="50"
                            cy="50"
                            r="38"
                            fill="none"
                            stroke={cat.color}
                            strokeWidth="16"
                            strokeDasharray={`${strokeLen.toFixed(1)} ${circ}`}
                            strokeDashoffset={offset.toFixed(1)}
                          />
                        );
                      })
                    ) : (
                      <circle
                        cx="50"
                        cy="50"
                        r="38"
                        fill="none"
                        stroke="#E4E9DA"
                        strokeWidth="16"
                      />
                    )}
                  </svg>
                  <div className="absolute inset-0 flex flex-col items-center justify-center text-center">
                    <span className="text-2xl font-black text-[#1B1F1A]">
                      {totalIncidentsCount}
                    </span>
                    <span className="text-[10px] font-bold text-[#767676] uppercase">
                      Total Item
                    </span>
                  </div>
                </div>
              );
            })()}

            <div className="space-y-2.5 w-full">
              {reactiveIncidentCategories.map((cat, idx) => (
                <div key={idx} className="flex items-center justify-between text-xs">
                  <div className="flex items-center gap-2">
                    <span
                      className="w-3 h-3 rounded-full shrink-0"
                      style={{ backgroundColor: cat.color }}
                    />
                    <span className="font-semibold text-[#1B1F1A]">{cat.name}</span>
                  </div>
                  <div className="flex items-center gap-2">
                    <span className="font-extrabold text-[#1B1F1A]">{cat.count}</span>
                    <span
                      className={`text-[10px] font-bold px-1.5 py-0.5 rounded ${cat.badgeBg} ${cat.badgeText}`}
                    >
                      {cat.percentage}%
                    </span>
                  </div>
                </div>
              ))}
            </div>
          </div>
        </div>

        <div className="lg:col-span-6 bg-white rounded-3xl p-6 lg:p-7 shadow-sm border border-[#234B24]/10 flex flex-col justify-between space-y-6">
          <div>
            <h3 className="text-base lg:text-lg font-extrabold text-[#1B1F1A] flex items-center gap-2">
              <ShieldCheck className="w-5 h-5 text-[#234B24]" />
              <span>Rasio Penyelesaian &amp; SLA Penindakan</span>
            </h3>
            <p className="text-xs text-[#4A5248] mt-0.5">
              Dihitung real-time dari status tiket selesai di Pusat Komando SOS.
            </p>
          </div>

          <div className="grid grid-cols-2 gap-4">
            <div className="bg-[#F6F3EC]/80 p-4 rounded-2xl border border-[#234B24]/15 wisgo-card-interactive">
              <span className="text-[11px] font-bold text-[#234B24] block">
                Tingkat Penyelesaian Live
              </span>
              <div className="mt-2 text-3xl font-black text-[#234B24] tabular-nums tracking-tight">
                {resolutionRatePct}%
              </div>
              <span className="text-[11px] text-[#146C3A] font-semibold mt-1 block tabular-nums">
                {resolvedIncidentsCount} dari {totalIncidentsCount} item tuntas
              </span>
            </div>

            <div className="bg-[#FFF6F3] p-4 rounded-2xl border border-[#F26B4B]/20 wisgo-card-interactive">
              <span className="text-[11px] font-bold text-[#D95637] block">
                Target Standar Respons
              </span>
              <div className="mt-2 text-3xl font-black text-[#D95637] tabular-nums tracking-tight">&lt; 30 Menit</div>
              <span className="text-[11px] text-[#4A5248] font-semibold mt-1 block">
                Hotline 112 / 115 + 6 Instansi Sumbar
              </span>
            </div>
          </div>

          <div className="w-full h-3 rounded-full bg-[#F6F3EC] overflow-hidden flex border border-[#CFD8BE]">
            <div
              className="bg-[#1E9E5A] h-full transition-[width] duration-500"
              style={{ width: `${resolutionRatePct}%` }}
            />
          </div>
        </div>
      </div>

      <section className="bg-white rounded-3xl p-6 lg:p-7 shadow-sm border border-[#234B24]/10 space-y-4">
        <div className="flex items-center justify-between">
          <h4 className="text-sm lg:text-base font-extrabold text-[#1B1F1A] flex items-center gap-2">
            <Clock className="w-4 h-4 text-[#234B24]" />
            <span>Log Aksi Lapangan Live (Penutupan Lokasi, Jalur Ekstrem &amp; SOS)</span>
          </h4>
          <span className="text-xs font-bold text-[#1E9E5A]">
            {liveIncidentActionLog.length} Catatan Terbaru
          </span>
        </div>

        <div className="overflow-x-auto">
          <table className="w-full text-left text-xs">
            <thead>
              <tr className="border-b border-[#234B24]/10 text-[#4A5248] font-bold">
                <th className="py-2.5 px-3">Waktu</th>
                <th className="py-2.5 px-3">Lokasi</th>
                <th className="py-2.5 px-3">Jenis Insiden</th>
                <th className="py-2.5 px-3">Posko / Petugas</th>
                <th className="py-2.5 px-3">Catatan Aksi</th>
                <th className="py-2.5 px-3 text-right">Status</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-[#E4E9DA]">
              {liveIncidentActionLog.length === 0 ? (
                <tr>
                  <td colSpan={6} className="py-8 text-center text-[#767676]">
                    Tidak ada catatan insiden untuk filter wilayah/periode aktif.
                  </td>
                </tr>
              ) : (
                incidentLogPagination.paginatedItems.map((row) => (
                  <tr key={row.id} className="hover:bg-[#F6F3EC]/50">
                    <td className="py-3 px-3 font-mono text-[11px] text-[#767676] whitespace-nowrap">
                      {row.time}
                    </td>
                    <td className="py-3 px-3 font-bold text-[#1B1F1A]">{row.destination}</td>
                    <td className="py-3 px-3 font-semibold text-[#234B24]">
                      {row.incidentType}
                    </td>
                    <td className="py-3 px-3 text-[#4A5248]">{row.officer}</td>
                    <td className="py-3 px-3 text-[#4A5248] max-w-xs">{row.actionTaken}</td>
                    <td className="py-3 px-3 text-right whitespace-nowrap">
                      <span
                        className={`px-2 py-0.5 rounded-full text-[10px] font-black ${
                          row.status === 'Selesai' || row.status === 'Evakuasi Selesai'
                            ? 'bg-emerald-100 text-emerald-800'
                            : row.status === 'Awas Tutup Total' || row.status === 'Siaga'
                              ? 'bg-red-100 text-red-700'
                              : 'bg-amber-100 text-amber-800'
                        }`}
                      >
                        {row.status}
                      </span>
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
          <TablePagination
            currentPage={incidentLogPagination.currentPage}
            pageSize={incidentLogPagination.pageSize}
            totalItems={incidentLogPagination.totalItems}
            totalPages={incidentLogPagination.totalPages}
            startIndex={incidentLogPagination.startIndex}
            endIndex={incidentLogPagination.endIndex}
            onPageChange={incidentLogPagination.setCurrentPage}
            onPageSizeChange={incidentLogPagination.setPageSize}
            itemLabel="catatan insiden"
          />
        </div>
      </section>
    </div>
  );
};
