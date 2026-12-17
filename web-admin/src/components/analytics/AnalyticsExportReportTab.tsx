import React from 'react';
import { Download, FileSpreadsheet, FileText, Printer } from 'lucide-react';

interface AnalyticsExportReportTabProps {
  reportPeriod: 'month' | 'quarter' | 'year';
  todayFormatted: string;
  onChangeReportPeriod: (period: 'month' | 'quarter' | 'year') => void;
  onPrintOfficialReport: () => void;
  onExportCSV: () => void;
}

export const AnalyticsExportReportTab: React.FC<AnalyticsExportReportTabProps> = ({
  reportPeriod,
  todayFormatted,
  onChangeReportPeriod,
  onPrintOfficialReport,
  onExportCSV,
}) => {
  return (
    <div className="space-y-6 no-print">
      <section className="bg-white rounded-3xl p-6 lg:p-7 shadow-sm border border-[#234B24]/10 space-y-6">
        <div className="flex flex-col lg:flex-row lg:items-center justify-between gap-4 border-b border-[#234B24]/10 pb-5">
          <div>
            <h3 className="text-base lg:text-lg font-extrabold text-[#1B1F1A] flex items-center gap-2">
              <FileText className="w-5 h-5 text-[#234B24]" />
              <span>Pusat Penerbitan Laporan Eksekutif Dinas Pariwisata Sumbar</span>
            </h3>
            <p className="text-xs text-[#4A5248] mt-0.5">
              Cetak dokumen PDF ber-Kop Surat resmi atau unduh CSV sesuai filter aktif.
            </p>
          </div>

          <div className="flex items-center gap-2 shrink-0">
            <span className="text-xs font-bold text-[#4A5248]">Rentang:</span>
            <select
              value={reportPeriod}
              onChange={(e) =>
                onChangeReportPeriod(e.target.value as 'month' | 'quarter' | 'year')
              }
              className="min-h-[42px] px-3.5 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold text-[#1B1F1A]"
            >
              <option value="month">Bulan Berjalan</option>
              <option value="quarter">Kuartal Berjalan</option>
              <option value="year">Tahun Anggaran Berjalan</option>
            </select>
          </div>
        </div>

        <div className="grid grid-cols-1 md:grid-cols-2 gap-5">
          <div className="p-6 rounded-2xl bg-[#F6F3EC] border border-[#CFD8BE] flex flex-col justify-between space-y-4">
            <div className="space-y-2">
              <div className="w-10 h-10 rounded-xl bg-[#234B24] text-white flex items-center justify-center">
                <Printer className="w-5 h-5" />
              </div>
              <h4 className="text-base font-extrabold text-[#1B1F1A]">
                Laporan Eksekutif Resmi Dispar (PDF)
              </h4>
              <p className="text-xs text-[#4A5248]">
                Ber-Kop Surat resmi, rekap kunjungan, omset Escrow Trip Go, sebaran wilayah utama, serta pengesahan tertanggal {todayFormatted}.
              </p>
            </div>
            <button
              type="button"
              onClick={onPrintOfficialReport}
              className="min-h-[46px] w-full px-5 py-2.5 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-bold flex items-center justify-center gap-2 shadow-sm transition"
            >
              <Printer className="w-4 h-4 text-[#A7F3D0]" />
              <span>Cetak / Unduh PDF Resmi Dispar</span>
            </button>
          </div>

          <div className="p-6 rounded-2xl bg-[#F6F3EC] border border-[#CFD8BE] flex flex-col justify-between space-y-4">
            <div className="space-y-2">
              <div className="w-10 h-10 rounded-xl bg-[#1E9E5A] text-white flex items-center justify-center">
                <FileSpreadsheet className="w-5 h-5" />
              </div>
              <h4 className="text-base font-extrabold text-[#1B1F1A]">
                Data Mentah Spasial 19 Kab/Kota (CSV)
              </h4>
              <p className="text-xs text-[#4A5248]">
                Dataset tabular seluruh 19 Kab/Kota, kepadatan, rasio domestik/wisman, serta rekapitulasi Trip Go.
              </p>
            </div>
            <button
              type="button"
              onClick={onExportCSV}
              className="min-h-[46px] w-full px-5 py-2.5 rounded-xl bg-white hover:bg-gray-50 text-[#234B24] border border-[#CFD8BE] text-xs font-bold flex items-center justify-center gap-2 shadow-sm transition"
            >
              <Download className="w-4 h-4 text-[#234B24]" />
              <span>Unduh Berkas CSV (Excel)</span>
            </button>
          </div>
        </div>
      </section>
    </div>
  );
};
