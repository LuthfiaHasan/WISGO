import React from 'react';
import {
  AlertCircle,
  CheckCircle2,
  Clock,
  ExternalLink,
  FileText,
} from 'lucide-react';
import type { OpenTripOrganizer } from '../../types/contract';
import { fetchProtectedKycImageBlobUrl } from '../../services/api';
import { sanitizeSafeWindowOpenUrl } from '../../utils/inputSecurity';
import { ModalShell } from '../ui/ModalShell';
import { StatusBadge } from '../ui/StatusBadge';
import { ProtectedKycPreview } from './ProtectedKycPreview';

export type KycDocSlotKey = 'ktp' | 'sk' | 'cert';

interface OrganizerKycModalProps {
  organizer: OpenTripOrganizer | null;
  activeDocKey: KycDocSlotKey;
  imgError: boolean;
  rejectionNote: string;
  onSelectDocKey: (key: KycDocSlotKey) => void;
  onImgError: (hasErr: boolean) => void;
  onChangeRejectionNote: (note: string) => void;
  onClose: () => void;
  onUpdateStatus: (
    orgId: string,
    status: 'Terverifikasi' | 'Ditolak',
    note?: string
  ) => void;
}

export const OrganizerKycModal: React.FC<OrganizerKycModalProps> = ({
  organizer,
  activeDocKey,
  imgError,
  rejectionNote,
  onSelectDocKey,
  onImgError,
  onChangeRejectionNote,
  onClose,
  onUpdateStatus,
}) => {
  if (!organizer) return null;

  const docItems: Array<{
    key: KycDocSlotKey;
    stepLabel: string;
    shortTitle: string;
    fullTitle: string;
    requirement: string;
    url?: string;
  }> = [
    {
      key: 'ktp',
      stepLabel: 'Berkas 1 · Wajib',
      shortTitle: 'e-KTP Asli',
      fullTitle: 'Dokumen e-KTP Dukcapil (≤250 KB)',
      requirement: 'Wajib diunggah seluruh penyelenggara Trip Go',
      url: organizer.doc_ktp_url,
    },
    {
      key: 'sk',
      stepLabel: 'Berkas 2 · Legalitas',
      shortTitle: 'SK Pokdarwis',
      fullTitle: 'SK Pokdarwis / Rekomendasi Nagari',
      requirement: 'Bukti naungan resmi komunitas atau asosiasi lokal',
      url: organizer.doc_sk_pokdarwis_url,
    },
    {
      key: 'cert',
      stepLabel: 'Berkas 3 · Kompetensi',
      shortTitle: 'Sertifikat HPI/BNSP',
      fullTitle: 'Sertifikat Pemandu HPI / BNSP / BST',
      requirement: 'Wajib untuk jalur berat (hard) & wisata bahari',
      url: organizer.doc_guide_cert_url,
    },
  ];

  const activeDoc = docItems.find((d) => d.key === activeDocKey) || docItems[0];
  const uploadedDocsCount = docItems.filter((d) => Boolean(d.url)).length;
  const missingDocNames = docItems.filter((d) => !d.url).map((d) => d.shortTitle);

  const publicCriteria = [
    {
      no: 1,
      title: 'Lisensi Kepemanduan HPI / Pokdarwis',
      value: organizer.license_number || 'Belum ada nomor lisensi terverifikasi',
    },
    {
      no: 2,
      title: 'Sertifikasi Kompetensi & P3K BNSP',
      value: organizer.special_competency || 'Belum melampirkan sertifikasi kompetensi',
    },
    {
      no: 3,
      title: 'Rating & Rekam Jejak Trip Go Selesai',
      value: `Rating ${organizer.rating || 4.95} ★ · ${organizer.completed_trips || 0} Perjalanan Selesai`,
    },
    {
      no: 4,
      title: 'Media Sosial & Jam Terbang Lapangan',
      value: `${organizer.social_media || '-'} · ${organizer.experience_years || '-'}`,
    },
    {
      no: 5,
      title: 'Perlindungan Rekening Penampung (Escrow)',
      value:
        organizer.escrow_protection_note ||
        'Dana peserta ditahan di Rekening Escrow WISGO dan diteruskan setelah perjalanan tuntas tanpa insiden.',
    },
  ];

  return (
    <ModalShell
      isOpen={true}
      onClose={onClose}
      headerTone="forest"
      maxWidthClass="max-w-4xl"
      title={organizer.name}
      subtitle={`${organizer.agency_name} · Kontak Internal: ${
        organizer.phone_number?.startsWith('+')
          ? organizer.phone_number
          : organizer.phone_number?.startsWith('62')
            ? `+${organizer.phone_number}`
            : organizer.phone_number || '-'
      }`}
      badge={
        <>
          <StatusBadge
            tone={
              organizer.status === 'Terverifikasi'
                ? 'success'
                : organizer.status === 'Menunggu'
                  ? 'warning'
                  : 'danger'
            }
          >
            {organizer.status}
          </StatusBadge>
          <span className="text-[10px] font-bold uppercase tracking-wider text-white/80">
            Pemeriksaan Berkas KYC ({uploadedDocsCount}/3 Dokumen)
          </span>
        </>
      }
      footer={
        <div className="w-full flex flex-col sm:flex-row sm:items-center justify-between gap-3">
          {organizer.status === 'Menunggu' ? (
            <input
              type="text"
              value={rejectionNote}
              onChange={(e) => onChangeRejectionNote(e.target.value)}
              placeholder="Catatan penolakan atau permintaan kelengkapan berkas (opsional)..."
              className="flex-1 min-h-[38px] px-3 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-xs text-[#1B1F1A]"
            />
          ) : (
            <span className="text-xs text-[#4A5248]">
              Status saat ini: <strong className="text-[#1B1F1A]">{organizer.status}</strong> ·{' '}
              {uploadedDocsCount}/3 berkas terunggah
            </span>
          )}
          <div className="flex items-center justify-end gap-2 shrink-0">
            <button
              type="button"
              onClick={onClose}
              className="px-4 py-2 rounded-xl bg-[#F6F3EC] hover:bg-[#234B24]/10 text-[#1B1F1A] text-xs font-bold transition whitespace-nowrap"
            >
              Tutup
            </button>
            {organizer.status !== 'Ditolak' && (
              <button
                type="button"
                onClick={() => {
                  onUpdateStatus(organizer.id, 'Ditolak', rejectionNote);
                  onClose();
                }}
                className="px-4 py-2 rounded-xl bg-red-600 hover:bg-red-700 text-white text-xs font-bold transition whitespace-nowrap"
              >
                Tolak
              </button>
            )}
            {organizer.status !== 'Terverifikasi' && (
              <button
                type="button"
                onClick={() => {
                  onUpdateStatus(organizer.id, 'Terverifikasi');
                  onClose();
                }}
                className="px-5 py-2 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-bold transition whitespace-nowrap shadow-xs"
              >
                Setujui Penyelenggara
              </button>
            )}
          </div>
        </div>
      }
    >
      <div className="grid grid-cols-1 lg:grid-cols-12 gap-5 text-xs items-start">
        <section className="lg:col-span-7 bg-white rounded-2xl p-4 sm:p-5 border border-[#234B24]/12 space-y-4">
          <div className="flex items-center justify-between gap-2 flex-wrap border-b border-[#234B24]/8 pb-3">
            <div>
              <span className="text-[10px] font-extrabold uppercase tracking-wider text-amber-800 block">
                Seksi 1 · Rahasia Internal Admin
              </span>
              <h4 className="text-sm font-extrabold text-[#1B1F1A]">
                Berkas Legalitas Penyelenggara
              </h4>
            </div>
            <StatusBadge tone={uploadedDocsCount === 3 ? 'success' : 'warning'}>
              {uploadedDocsCount}/3 Berkas Terunggah
            </StatusBadge>
          </div>

          <div className="grid grid-cols-3 gap-2" role="tablist" aria-label="Pilih berkas legalitas">
            {docItems.map((doc) => {
              const isSelected = activeDocKey === doc.key;
              const hasFile = Boolean(doc.url);
              return (
                <button
                  key={doc.key}
                  type="button"
                  role="tab"
                  aria-selected={isSelected}
                  onClick={() => {
                    onSelectDocKey(doc.key);
                    onImgError(false);
                  }}
                  className={`p-2.5 rounded-xl border text-left transition space-y-1 ${
                    isSelected
                      ? 'bg-[#234B24] text-white border-[#234B24] shadow-xs'
                      : 'bg-[#F6F3EC] text-[#1B1F1A] border-[#CFD8BE] hover:border-[#234B24]/40'
                  }`}
                >
                  <div className="flex items-center justify-between gap-1">
                    <span
                      className={`text-[9px] font-bold uppercase tracking-wide ${
                        isSelected ? 'text-white/75' : 'text-[#4A5248]'
                      }`}
                    >
                      {doc.stepLabel.split(' · ')[0]}
                    </span>
                    <span
                      className={`px-1.5 py-0.5 rounded text-[9px] font-extrabold ${
                        hasFile
                          ? isSelected
                            ? 'bg-white/20 text-white'
                            : 'bg-[#1E9E5A]/15 text-[#166534]'
                          : isSelected
                            ? 'bg-amber-400/25 text-amber-100'
                            : 'bg-amber-100 text-amber-800'
                      }`}
                    >
                      {hasFile ? 'Ada' : 'Kosong'}
                    </span>
                  </div>
                  <div className="font-extrabold text-[11px] truncate">{doc.shortTitle}</div>
                </button>
              );
            })}
          </div>

          <div className="flex items-center justify-between gap-3 px-3.5 py-2.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE]">
            <div className="min-w-0">
              <div className="font-bold text-[#1B1F1A] truncate">{activeDoc.fullTitle}</div>
              <div className="text-[11px] text-[#4A5248] truncate">{activeDoc.requirement}</div>
            </div>
            {activeDoc.url ? (
              <button
                type="button"
                onClick={() => {
                  const popup = window.open('about:blank', '_blank');
                  void fetchProtectedKycImageBlobUrl(activeDoc.url).then((resolved) => {
                    const targetUrl = sanitizeSafeWindowOpenUrl(resolved || activeDoc.url);
                    if (targetUrl && popup && !popup.closed) {
                      popup.location.replace(targetUrl);
                      if (resolved && resolved.startsWith('blob:')) {
                        window.setTimeout(() => URL.revokeObjectURL(resolved), 60_000);
                      }
                    } else if (popup && !popup.closed) {
                      popup.close();
                    }
                  });
                }}
                className="px-2.5 py-1.5 rounded-lg bg-white hover:bg-[#234B24]/5 border border-[#234B24]/20 text-[#234B24] text-[11px] font-bold inline-flex items-center gap-1 shrink-0 transition"
              >
                <ExternalLink className="w-3 h-3" />
                <span>Buka Penuh</span>
              </button>
            ) : (
              <span className="px-2.5 py-1 rounded-lg bg-amber-100 text-amber-800 text-[10px] font-bold shrink-0">
                Belum Diunggah
              </span>
            )}
          </div>

          <div className="rounded-2xl overflow-hidden border border-[#234B24]/15 bg-[#F6F3EC]/60 h-[260px] sm:h-[300px] flex items-center justify-center">
            {activeDoc.url && !imgError ? (
              <ProtectedKycPreview
                url={activeDoc.url}
                alt={activeDoc.fullTitle}
                onError={() => onImgError(true)}
                className="w-full h-full object-contain bg-white p-2"
              />
            ) : (
              <div className="p-6 text-center space-y-2 max-w-xs">
                <div className="w-11 h-11 rounded-2xl bg-white border border-[#CFD8BE] flex items-center justify-center mx-auto">
                  <FileText className="w-5 h-5 text-[#4A5248]" />
                </div>
                <p className="text-xs font-extrabold text-[#1B1F1A]">{activeDoc.fullTitle}</p>
                <p className="text-[11px] text-[#4A5248] leading-relaxed">
                  {activeDoc.url
                    ? 'Pratinjau gambar tidak dapat dimuat langsung di browser. Gunakan tombol "Buka Penuh" di atas untuk memeriksa berkas asli.'
                    : 'Penyelenggara belum mengunggah berkas ini. Admin dapat meminta kelengkapan sebelum menyetujui.'}
                </p>
              </div>
            )}
          </div>

          {organizer.notes && (
            <div className="p-3 rounded-xl bg-[#F6F3EC]/70 border border-[#CFD8BE] flex items-start gap-2.5">
              <AlertCircle className="w-4 h-4 text-[#234B24] shrink-0 mt-0.5" />
              <div className="min-w-0">
                <span className="text-[10px] font-extrabold uppercase tracking-wider text-[#234B24] block">
                  Catatan Pemeriksaan Berkas
                </span>
                <p className="text-[11px] text-[#4A5248] mt-0.5 leading-relaxed">
                  {organizer.notes}
                </p>
              </div>
            </div>
          )}
        </section>

        <div className="lg:col-span-5 space-y-4">
          <section className="bg-white rounded-2xl p-4 border border-[#234B24]/12 space-y-3">
            <div className="flex items-center justify-between gap-2 border-b border-[#234B24]/8 pb-2.5">
              <h4 className="text-xs font-extrabold uppercase tracking-wider text-[#234B24]">
                Ringkasan Kelayakan KYC
              </h4>
              <span className="text-[10px] font-bold text-[#4A5248]">Khusus Admin</span>
            </div>

            <div className="space-y-2">
              <div className="p-2.5 rounded-xl bg-[#F6F3EC] border border-[#234B24]/10 flex items-start gap-2.5">
                {organizer.doc_ktp_url && organizer.status === 'Terverifikasi' ? (
                  <CheckCircle2 className="w-4 h-4 text-[#1E9E5A] shrink-0 mt-0.5" />
                ) : (
                  <Clock className="w-4 h-4 text-amber-600 shrink-0 mt-0.5" />
                )}
                <div className="min-w-0">
                  <strong className="text-[#1B1F1A] block">Identitas e-KTP</strong>
                  <span className="text-[11px] text-[#4A5248] block">
                    {organizer.doc_ktp_url
                      ? organizer.status === 'Terverifikasi'
                        ? organizer.ktp_status || 'e-KTP terverifikasi admin'
                        : 'Berkas e-KTP terunggah — menunggu verifikasi admin'
                      : 'Berkas e-KTP belum diunggah'}
                  </span>
                </div>
              </div>

              <div className="p-2.5 rounded-xl bg-[#F6F3EC] border border-[#234B24]/10 flex items-start gap-2.5">
                {missingDocNames.length === 0 ? (
                  <CheckCircle2 className="w-4 h-4 text-[#1E9E5A] shrink-0 mt-0.5" />
                ) : (
                  <AlertCircle className="w-4 h-4 text-amber-600 shrink-0 mt-0.5" />
                )}
                <div className="min-w-0">
                  <strong className="text-[#1B1F1A] block">Kelengkapan Lampiran</strong>
                  <span className="text-[11px] text-[#4A5248] block">
                    {missingDocNames.length === 0
                      ? 'Semua berkas (e-KTP, SK, Sertifikat) telah diunggah.'
                      : `Belum melampirkan: ${missingDocNames.join(' & ')}.`}
                  </span>
                </div>
              </div>
            </div>
          </section>

          <section className="bg-white rounded-2xl p-4 border border-[#234B24]/12 space-y-2.5">
            <div className="flex items-center justify-between gap-2 border-b border-[#234B24]/8 pb-2.5">
              <div>
                <span className="text-[10px] font-extrabold uppercase tracking-wider text-[#234B24] block">
                  Seksi 2 · Profil Publik Wisatawan
                </span>
                <h4 className="text-xs font-extrabold text-[#1B1F1A]">
                  5 Informasi Profil Penyelenggara
                </h4>
              </div>
              <StatusBadge tone="brand">5 Poin</StatusBadge>
            </div>

            <ol className="divide-y divide-[#234B24]/8">
              {publicCriteria.map((item) => (
                <li key={item.no} className="py-2 flex items-start gap-2.5">
                  <span className="w-5 h-5 rounded-full bg-[#234B24]/10 text-[#234B24] text-[10px] font-extrabold flex items-center justify-center shrink-0 mt-0.5">
                    {item.no}
                  </span>
                  <div className="min-w-0">
                    <strong className="text-[#1B1F1A] text-[11px] block">{item.title}</strong>
                    <span className="text-[#4A5248] text-[11px] leading-snug block mt-0.5">
                      {item.value}
                    </span>
                  </div>
                </li>
              ))}
            </ol>
          </section>
        </div>
      </div>
    </ModalShell>
  );
};
