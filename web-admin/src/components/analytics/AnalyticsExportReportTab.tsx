import React, { useState } from 'react';
import {
  AlertTriangle,
  Building2,
  Check,
  ChevronDown,
  ChevronUp,
  Compass,
  CreditCard,
  Download,
  FileSpreadsheet,
  FileText,
  Globe2,
  MapPin,
  Printer,
  RotateCcw,
  Trophy,
} from 'lucide-react';
import {
  DEFAULT_LETTERHEAD_CONFIG,
  ExecutiveLetterheadConfig,
  ReportChapterKey,
  SelectedReportChapters,
} from './ExecutivePrintDocument';

export interface ReportChapterMetaCounts {
  regenciesCount: number;
  visitorOriginsUsers: number;
  destinationsCount: number;
  tripGoTransactionsCount: number;
  incidentsCount: number;
  challengesCount: number;
}

interface AnalyticsExportReportTabProps {
  reportPeriod: 'month' | 'quarter' | 'year';
  todayFormatted: string;
  selectedChapters: SelectedReportChapters;
  letterhead: ExecutiveLetterheadConfig;
  counts: ReportChapterMetaCounts;
  onChangeReportPeriod: (period: 'month' | 'quarter' | 'year') => void;
  onChangeSelectedChapters: (next: SelectedReportChapters) => void;
  onChangeLetterhead: (next: ExecutiveLetterheadConfig) => void;
  onPrintOfficialReport: () => void;
  onExportCSV: () => void;
}

interface ChapterOption {
  key: ReportChapterKey;
  title: string;
  description: string;
  badgeText: (counts: ReportChapterMetaCounts) => string;
  icon: React.ReactNode;
}

const CHAPTER_OPTIONS: ChapterOption[] = [
  {
    key: 'visitors_regions',
    title: 'Kunjungan & Sebaran Wilayah',
    description: 'Rekap seluruh kab/kota, rasio Domestik/Wisman, kepadatan, & proyeksi 7 hari.',
    badgeText: (c) => `${c.regenciesCount} Wilayah`,
    icon: <Compass className="w-4 h-4 text-[#234B24]" aria-hidden="true" />,
  },
  {
    key: 'visitor_origins',
    title: 'Distribusi Asal Wisatawan',
    description: 'Sebaran domisili wisatawan berdasarkan provinsi dan top 12 kab/kota asal.',
    badgeText: (c) => `${c.visitorOriginsUsers.toLocaleString('id-ID')} Akun`,
    icon: <Globe2 className="w-4 h-4 text-[#234B24]" aria-hidden="true" />,
  },
  {
    key: 'destinations_readiness',
    title: 'Direktori Destinasi & Kesiapan Medan',
    description: 'Rekap kategori, akses kendaraan, tingkat trekking, status sinyal, & Panorama 360°.',
    badgeText: (c) => `${c.destinationsCount} Destinasi`,
    icon: <MapPin className="w-4 h-4 text-[#234B24]" aria-hidden="true" />,
  },
  {
    key: 'tripgo_escrow',
    title: 'Trip Go & Audit Keuangan Escrow',
    description: 'Agenda Trip Go, ringkasan dana Escrow/Cair/Refund, & audit kode booking read-only.',
    badgeText: (c) => `${c.tripGoTransactionsCount} Transaksi`,
    icon: <CreditCard className="w-4 h-4 text-[#234B24]" aria-hidden="true" />,
  },
  {
    key: 'incidents_sos',
    title: 'Insiden Lapangan, SOS & Penutupan Wisata',
    description: 'Sinyal SOS darurat, laporan penutupan wisatawan, & log tindakan petugas.',
    badgeText: (c) => `${c.incidentsCount} Insiden`,
    icon: <AlertTriangle className="w-4 h-4 text-[#F26B4B]" aria-hidden="true" />,
  },
  {
    key: 'gamification_passport',
    title: 'Gamifikasi, Paspor Digital & Challenge',
    description: 'Program tantangan, peserta, sebaran 5 Level Petualang, & klaim hadiah/E-Sertifikat.',
    badgeText: (c) => `${c.challengesCount} Program`,
    icon: <Trophy className="w-4 h-4 text-[#B5892B]" aria-hidden="true" />,
  },
];

const REPORT_PRESETS: Array<{
  id: string;
  label: string;
  subject: string;
  chapters: SelectedReportChapters;
}> = [
  {
    id: 'full',
    label: 'Paket Lengkap (6 Bab)',
    subject: 'Laporan Eksekutif Pariwisata, Trip Go Escrow, Keamanan SOS & Gamifikasi',
    chapters: {
      visitors_regions: true,
      visitor_origins: true,
      destinations_readiness: true,
      tripgo_escrow: true,
      incidents_sos: true,
      gamification_passport: true,
    },
  },
  {
    id: 'visitors',
    label: 'Kunjungan & Demografi',
    subject: 'Laporan Kunjungan Wilayah & Distribusi Asal Wisatawan',
    chapters: {
      visitors_regions: true,
      visitor_origins: true,
      destinations_readiness: false,
      tripgo_escrow: false,
      incidents_sos: false,
      gamification_passport: false,
    },
  },
  {
    id: 'escrow',
    label: 'Keuangan Escrow Trip Go',
    subject: 'Laporan Operasional Trip Go & Audit Rekening Escrow',
    chapters: {
      visitors_regions: false,
      visitor_origins: false,
      destinations_readiness: false,
      tripgo_escrow: true,
      incidents_sos: false,
      gamification_passport: false,
    },
  },
  {
    id: 'sos',
    label: 'Insiden & SOS',
    subject: 'Laporan Penanganan Insiden Lapangan, Sinyal SOS & Penutupan Wisata',
    chapters: {
      visitors_regions: false,
      visitor_origins: false,
      destinations_readiness: false,
      tripgo_escrow: false,
      incidents_sos: true,
      gamification_passport: false,
    },
  },
  {
    id: 'dest_gamification',
    label: 'Destinasi & Gamifikasi',
    subject: 'Laporan Kesiapan Destinasi, Paspor Digital & Program Challenge',
    chapters: {
      visitors_regions: false,
      visitor_origins: false,
      destinations_readiness: true,
      tripgo_escrow: false,
      incidents_sos: false,
      gamification_passport: true,
    },
  },
];

export const AnalyticsExportReportTab: React.FC<AnalyticsExportReportTabProps> = ({
  reportPeriod,
  todayFormatted,
  selectedChapters,
  letterhead,
  counts,
  onChangeReportPeriod,
  onChangeSelectedChapters,
  onChangeLetterhead,
  onPrintOfficialReport,
  onExportCSV,
}) => {
  const [showLetterheadEditor, setShowLetterheadEditor] = useState(false);

  const selectedCount = Object.values(selectedChapters).filter(Boolean).length;

  const toggleChapter = (key: ReportChapterKey) => {
    onChangeSelectedChapters({
      ...selectedChapters,
      [key]: !selectedChapters[key],
    });
  };

  const applyPreset = (preset: (typeof REPORT_PRESETS)[number]) => {
    onChangeSelectedChapters(preset.chapters);
    onChangeLetterhead({
      ...letterhead,
      documentSubject: preset.subject,
    });
  };

  const updateLetterheadField = (
    field: keyof ExecutiveLetterheadConfig,
    value: string
  ) => {
    onChangeLetterhead({
      ...letterhead,
      [field]: value,
    });
  };

  return (
    <div className="space-y-6 no-print">
      <section className="bg-white rounded-3xl p-6 lg:p-7 shadow-sm border border-[#234B24]/10 space-y-6">
        {/* Header & Rentang Periode */}
        <div className="flex flex-col lg:flex-row lg:items-center justify-between gap-4 border-b border-[#234B24]/10 pb-5">
          <div>
            <h3 className="text-base lg:text-lg font-extrabold text-[#1B1F1A] flex items-center gap-2">
              <FileText className="w-5 h-5 text-[#234B24]" aria-hidden="true" />
              <span>Pusat Penerbitan Laporan Eksekutif WISGO</span>
            </h3>
            <p className="text-xs text-[#4A5248] mt-0.5">
              Pilih paket atau centang bab laporan yang ingin dicetak ke PDF resmi ber-kop surat dinamis, atau unduh dataset mentah CSV.
            </p>
          </div>

          <div className="flex items-center gap-2 shrink-0">
            <label htmlFor="report-period-select" className="text-xs font-bold text-[#4A5248]">
              Periode:
            </label>
            <select
              id="report-period-select"
              value={reportPeriod}
              onChange={(e) =>
                onChangeReportPeriod(e.target.value as 'month' | 'quarter' | 'year')
              }
              className="min-h-[40px] px-3.5 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold text-[#1B1F1A]"
            >
              <option value="month">Bulan Berjalan</option>
              <option value="quarter">Kuartal Berjalan</option>
              <option value="year">Tahun Anggaran Berjalan</option>
            </select>
          </div>
        </div>

        {/* Preset Paket Laporan Cepat */}
        <div className="space-y-2.5">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <span className="text-[11px] font-extrabold uppercase tracking-wider text-[#5A655A]">
              Pilih Paket Cepat
            </span>
            <span className="text-[11px] font-bold text-[#234B24] tabular-nums">
              {selectedCount} dari 6 bab terpilih
            </span>
          </div>
          <div className="flex flex-wrap gap-2">
            {REPORT_PRESETS.map((preset) => {
              const isMatch = (Object.keys(preset.chapters) as ReportChapterKey[]).every(
                (k) => selectedChapters[k] === preset.chapters[k]
              );
              return (
                <button
                  key={preset.id}
                  type="button"
                  onClick={() => applyPreset(preset)}
                  className={`px-3 py-1.5 rounded-xl text-xs font-bold border transition-colors ${
                    isMatch
                      ? 'bg-[#234B24] text-white border-[#234B24] shadow-xs'
                      : 'bg-[#FAF8F3] text-[#4A5248] border-[#CFD8BE] hover:bg-[#F6F3EC] hover:text-[#234B24]'
                  }`}
                >
                  {preset.label}
                </button>
              );
            })}
          </div>
        </div>

        {/* Checklist 6 Bab Laporan */}
        <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-3">
          {CHAPTER_OPTIONS.map((ch) => {
            const checked = selectedChapters[ch.key];
            return (
              <button
                key={ch.key}
                type="button"
                role="checkbox"
                aria-checked={checked}
                onClick={() => toggleChapter(ch.key)}
                className={`text-left p-4 rounded-2xl border transition-all flex flex-col justify-between gap-3 ${
                  checked
                    ? 'bg-[#FAF8F3] border-[#234B24]/40 ring-1 ring-[#234B24]/20 shadow-xs'
                    : 'bg-white border-[#CFD8BE]/80 opacity-70 hover:opacity-100 hover:bg-[#FAF8F3]/60'
                }`}
              >
                <div className="space-y-1.5">
                  <div className="flex items-start justify-between gap-2">
                    <span className="inline-flex items-center gap-2 font-extrabold text-xs text-[#1B1F1A]">
                      {ch.icon}
                      <span>{ch.title}</span>
                    </span>
                    <span
                      className={`w-5 h-5 rounded-md border flex items-center justify-center shrink-0 transition-colors ${
                        checked
                          ? 'bg-[#234B24] border-[#234B24] text-white'
                          : 'bg-white border-[#CFD8BE]'
                      }`}
                    >
                      {checked && <Check className="w-3 h-3" aria-hidden="true" />}
                    </span>
                  </div>
                  <p className="text-[11px] text-[#4A5248] leading-relaxed">{ch.description}</p>
                </div>
                <div className="flex items-center justify-between text-[10.5px] font-bold">
                  <span className="px-2 py-0.5 rounded-md bg-[#234B24]/10 text-[#234B24] tabular-nums">
                    {ch.badgeText(counts)}
                  </span>
                  <span className={checked ? 'text-[#234B24]' : 'text-[#767676]'}>
                    {checked ? 'Ikut Dicetak' : 'Dilewati'}
                  </span>
                </div>
              </button>
            );
          })}
        </div>

        {/* Pengaturan Kop Surat & Penandatangan Dinamis (Collapsible) */}
        <div className="rounded-2xl border border-[#CFD8BE] bg-[#FAF8F3]/70 overflow-hidden">
          <button
            type="button"
            onClick={() => setShowLetterheadEditor((prev) => !prev)}
            aria-expanded={showLetterheadEditor}
            className="w-full px-4 py-3 flex items-center justify-between gap-3 text-left hover:bg-[#F6F3EC] transition-colors"
          >
            <div className="flex items-center gap-2.5 min-w-0">
              <Building2 className="w-4 h-4 text-[#234B24] shrink-0" aria-hidden="true" />
              <div className="min-w-0">
                <p className="text-xs font-extrabold text-[#1B1F1A]">
                  Pengaturan Kop Surat, Nomor Dokumen &amp; Penandatangan
                </p>
                <p className="text-[11px] text-[#5A655A] truncate">
                  {letterhead.authorityHeader} · {letterhead.agencyName} · {letterhead.documentNumber}
                </p>
              </div>
            </div>
            {showLetterheadEditor ? (
              <ChevronUp className="w-4 h-4 text-[#5A655A] shrink-0" aria-hidden="true" />
            ) : (
              <ChevronDown className="w-4 h-4 text-[#5A655A] shrink-0" aria-hidden="true" />
            )}
          </button>

          {showLetterheadEditor && (
            <div className="p-4 pt-2 border-t border-[#CFD8BE]/80 space-y-3">
              <div className="grid grid-cols-1 md:grid-cols-2 gap-3">
                <label className="block space-y-1">
                  <span className="text-[11px] font-bold text-[#4A5248]">Baris Atas Kop Surat (Instansi Induk)</span>
                  <input
                    type="text"
                    value={letterhead.authorityHeader}
                    onChange={(e) => updateLetterheadField('authorityHeader', e.target.value)}
                    placeholder="Contoh: PEMERINTAH PROVINSI / KABUPATEN..."
                    className="w-full h-9 px-3 rounded-xl bg-white border border-[#CFD8BE] text-xs font-medium text-[#1B1F1A]"
                  />
                </label>
                <label className="block space-y-1">
                  <span className="text-[11px] font-bold text-[#4A5248]">Nama Dinas / Otoritas</span>
                  <input
                    type="text"
                    value={letterhead.agencyName}
                    onChange={(e) => updateLetterheadField('agencyName', e.target.value)}
                    placeholder="Contoh: DINAS PARIWISATA"
                    className="w-full h-9 px-3 rounded-xl bg-white border border-[#CFD8BE] text-xs font-medium text-[#1B1F1A]"
                  />
                </label>
                <label className="block space-y-1 md:col-span-2">
                  <span className="text-[11px] font-bold text-[#4A5248]">Alamat, Telepon &amp; Email Instansi</span>
                  <input
                    type="text"
                    value={letterhead.agencyAddress}
                    onChange={(e) => updateLetterheadField('agencyAddress', e.target.value)}
                    className="w-full h-9 px-3 rounded-xl bg-white border border-[#CFD8BE] text-xs font-medium text-[#1B1F1A]"
                  />
                </label>
                <label className="block space-y-1">
                  <span className="text-[11px] font-bold text-[#4A5248]">Nomor Surat / Laporan</span>
                  <input
                    type="text"
                    value={letterhead.documentNumber}
                    onChange={(e) => updateLetterheadField('documentNumber', e.target.value)}
                    className="w-full h-9 px-3 rounded-xl bg-white border border-[#CFD8BE] text-xs font-mono text-[#1B1F1A]"
                  />
                </label>
                <label className="block space-y-1">
                  <span className="text-[11px] font-bold text-[#4A5248]">Perihal Laporan</span>
                  <input
                    type="text"
                    value={letterhead.documentSubject}
                    onChange={(e) => updateLetterheadField('documentSubject', e.target.value)}
                    className="w-full h-9 px-3 rounded-xl bg-white border border-[#CFD8BE] text-xs font-medium text-[#1B1F1A]"
                  />
                </label>
                <label className="block space-y-1">
                  <span className="text-[11px] font-bold text-[#4A5248]">Kota Pengesahan</span>
                  <input
                    type="text"
                    value={letterhead.cityLocation}
                    onChange={(e) => updateLetterheadField('cityLocation', e.target.value)}
                    className="w-full h-9 px-3 rounded-xl bg-white border border-[#CFD8BE] text-xs font-medium text-[#1B1F1A]"
                  />
                </label>
                <label className="block space-y-1">
                  <span className="text-[11px] font-bold text-[#4A5248]">Jabatan Penandatangan</span>
                  <input
                    type="text"
                    value={letterhead.signatoryTitle}
                    onChange={(e) => updateLetterheadField('signatoryTitle', e.target.value)}
                    className="w-full h-9 px-3 rounded-xl bg-white border border-[#CFD8BE] text-xs font-medium text-[#1B1F1A]"
                  />
                </label>
                <label className="block space-y-1">
                  <span className="text-[11px] font-bold text-[#4A5248]">Nama Pejabat Penandatangan</span>
                  <input
                    type="text"
                    value={letterhead.signatoryName}
                    onChange={(e) => updateLetterheadField('signatoryName', e.target.value)}
                    className="w-full h-9 px-3 rounded-xl bg-white border border-[#CFD8BE] text-xs font-medium text-[#1B1F1A]"
                  />
                </label>
                <label className="block space-y-1">
                  <span className="text-[11px] font-bold text-[#4A5248]">NIP / Identitas Pejabat</span>
                  <input
                    type="text"
                    value={letterhead.signatoryNip}
                    onChange={(e) => updateLetterheadField('signatoryNip', e.target.value)}
                    className="w-full h-9 px-3 rounded-xl bg-white border border-[#CFD8BE] text-xs font-mono text-[#1B1F1A]"
                  />
                </label>
              </div>
              <div className="flex items-center justify-between pt-1">
                <span className="text-[10.5px] text-[#5A655A]">
                  Tersimpan otomatis di browser ini untuk cetakan berikutnya.
                </span>
                <button
                  type="button"
                  onClick={() => onChangeLetterhead(DEFAULT_LETTERHEAD_CONFIG)}
                  className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-lg border border-[#CFD8BE] bg-white hover:bg-[#F6F3EC] text-[11px] font-bold text-[#4A5248]"
                >
                  <RotateCcw className="w-3 h-3" aria-hidden="true" />
                  <span>Reset Default</span>
                </button>
              </div>
            </div>
          )}
        </div>

        {/* 2 Kartu Aksi: Cetak PDF & Unduh CSV */}
        <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
          <div className="p-5 rounded-2xl bg-[#F6F3EC]/80 border border-[#CFD8BE] flex flex-col justify-between space-y-4">
            <div className="space-y-1.5">
              <div className="flex items-center gap-2.5">
                <div className="w-10 h-10 rounded-xl bg-[#234B24] text-white flex items-center justify-center shadow-sm shrink-0">
                  <Printer className="w-5 h-5" aria-hidden="true" />
                </div>
                <div>
                  <h4 className="text-sm font-extrabold text-[#1B1F1A] tracking-tight">
                    Cetak / Simpan PDF Resmi ({selectedCount} Bab)
                  </h4>
                  <p className="text-[11px] text-[#5A655A]">
                    Tertanggal {todayFormatted} · Tata letak multi-halaman otomatis
                  </p>
                </div>
              </div>
              <p className="text-xs text-[#4A5248] leading-relaxed">
                Mencetak dokumen resmi lengkap dengan kop surat, 6 KPI eksekutif, seluruh bab yang dicentang di atas, dan blok pengesahan.
              </p>
            </div>
            <button
              type="button"
              disabled={selectedCount === 0}
              onClick={onPrintOfficialReport}
              className="min-h-[44px] w-full px-5 py-2.5 rounded-xl bg-[#234B24] hover:bg-[#193D22] disabled:opacity-50 disabled:cursor-not-allowed text-white text-xs font-bold flex items-center justify-center gap-2 shadow-sm transition-colors"
            >
              <Printer className="w-4 h-4 text-[#A7F3D0]" aria-hidden="true" />
              <span>
                {selectedCount === 0
                  ? 'Pilih Minimal 1 Bab Laporan'
                  : `Cetak / Unduh PDF (${selectedCount} Bab)`}
              </span>
            </button>
          </div>

          <div className="p-5 rounded-2xl bg-[#F6F3EC]/80 border border-[#CFD8BE] flex flex-col justify-between space-y-4">
            <div className="space-y-1.5">
              <div className="flex items-center gap-2.5">
                <div className="w-10 h-10 rounded-xl bg-[#1E9E5A] text-white flex items-center justify-center shadow-sm shrink-0">
                  <FileSpreadsheet className="w-5 h-5" aria-hidden="true" />
                </div>
                <div>
                  <h4 className="text-sm font-extrabold text-[#1B1F1A] tracking-tight">
                    Dataset Tabular Wilayah &amp; Trip Go (CSV)
                  </h4>
                  <p className="text-[11px] text-[#5A655A]">
                    Format ramah Excel / Google Sheets sesuai filter aktif
                  </p>
                </div>
              </div>
              <p className="text-xs text-[#4A5248] leading-relaxed">
                Unduh data mentah kunjungan per wilayah, rasio domestik/wisman, kepadatan, dan rekapitulasi Trip Go untuk olah lanjutan.
              </p>
            </div>
            <button
              type="button"
              onClick={onExportCSV}
              className="min-h-[44px] w-full px-5 py-2.5 rounded-xl bg-white hover:bg-[#E4E9DA]/60 text-[#234B24] border border-[#CFD8BE] text-xs font-bold flex items-center justify-center gap-2 shadow-sm transition-colors"
            >
              <Download className="w-4 h-4 text-[#234B24]" aria-hidden="true" />
              <span>Unduh Berkas CSV (Excel)</span>
            </button>
          </div>
        </div>
      </section>
    </div>
  );
};
