import React from 'react';
import {
  Camera,
  Car,
  Clock,
  CloudSun,
  Compass,
  Download,
  Lock,
  Map,
  MapPin,
  Mountain,
  Signal,
  Sparkles,
  Ticket,
} from 'lucide-react';
import { ModalShell } from './ui/ModalShell';
import { sanitizeSafeImageUrl } from '../utils/inputSecurity';

export interface PublicDestinationTeaser {
  id: string;
  name: string;
  city_regency: string;
  category: string;
  image: string;
  description: string;
  vehicle: string;
  trekking?: string;
  signal: string;
  weather: string;
  operatingHours?: string;
  radiusM: number;
  facilities: string[];
}

interface PublicDestinationTeaserModalProps {
  destination: PublicDestinationTeaser | null;
  onClose: () => void;
  onRequestDownloadApp: (reason?: string) => void;
}

const APP_ONLY_FEATURES = [
  {
    icon: Map,
    title: 'Peta Offline & Rute Searah',
    desc: 'Navigasi jalur tanpa sinyal + cari Masjid, SPBU, & kuliner searah rute.',
  },
  {
    icon: Camera,
    title: 'Panorama 360° & Denah Lokasi',
    desc: 'Keliling lokasi secara virtual dari sudut udara dan darat sebelum berangkat.',
  },
  {
    icon: Compass,
    title: 'Check-In GPS & Paspor Digital',
    desc: 'Klaim stempel resmi saat tiba di lokasi dan kumpulkan poin naik level.',
  },
  {
    icon: Ticket,
    title: 'Gabung Trip Go Ber-Escrow',
    desc: 'Daftar open trip pemandu resmi dengan e-Tiket QR & Grup Chat In-App.',
  },
] as const;

export const PublicDestinationTeaserModal: React.FC<PublicDestinationTeaserModalProps> = ({
  destination,
  onClose,
  onRequestDownloadApp,
}) => {
  if (!destination) return null;

  const safeImage = sanitizeSafeImageUrl(destination.image) || '/assets/scenery/harau.jpg';

  return (
    <ModalShell
      isOpen={true}
      onClose={onClose}
      headerTone="forest"
      maxWidthClass="max-w-2xl"
      title={destination.name}
      subtitle={`${destination.city_regency} · ${destination.category}`}
      badge={
        <>
          <span className="px-2.5 py-0.5 rounded-full bg-white/15 text-[#A7F3D0] text-[10px] font-extrabold uppercase tracking-wider">
            Pratinjau Wisata WISGO
          </span>
          <span className="px-2.5 py-0.5 rounded-full bg-[#F26B4B] text-white text-[10px] font-extrabold">
            Terverifikasi
          </span>
        </>
      }
      footer={
        <div className="w-full flex flex-col sm:flex-row sm:items-center justify-between gap-2.5">
          <span className="text-[11px] text-[#4A5248]">
            Ingin navigasi offline, Panorama 360°, dan Check-In GPS di sini?
          </span>
          <div className="flex items-center justify-end gap-2 shrink-0">
            <button
              type="button"
              onClick={onClose}
              className="px-4 py-2 rounded-full bg-[#F6F3EC] hover:bg-[#E4E9DA] text-[#1B1F1A] text-xs font-bold transition-colors"
            >
              Tutup
            </button>
            <button
              type="button"
              onClick={() => {
                onClose();
                onRequestDownloadApp(
                  `Buka "${destination.name}" secara penuh — Peta Offline, Panorama 360°, dan Check-In Stempel GPS — langsung di Aplikasi WISGO.`
                );
              }}
              className="px-5 py-2 rounded-full bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-extrabold inline-flex items-center gap-1.5 shadow-sm transition-colors"
            >
              <Download className="w-3.5 h-3.5" aria-hidden="true" />
              <span>Unduh Aplikasi WISGO</span>
            </button>
          </div>
        </div>
      }
    >
      <div className="space-y-5">
        {/* Foto Cover Pratinjau */}
        <div className="relative h-52 sm:h-60 rounded-2xl overflow-hidden border border-[#234B24]/15 bg-[#1B3B1C]">
          <img
            src={safeImage}
            alt={destination.name}
            width={800}
            height={420}
            className="w-full h-full object-cover"
            onError={(e) => {
              (e.target as HTMLImageElement).src = '/assets/scenery/harau.jpg';
            }}
          />
          <div className="absolute inset-0 bg-gradient-to-t from-[#163017]/80 via-transparent to-transparent" />
          <div className="absolute bottom-3 left-4 right-4 flex items-center justify-between gap-2 text-white">
            <span className="inline-flex items-center gap-1.5 text-xs font-bold">
              <MapPin className="w-3.5 h-3.5 text-[#A7F3D0] shrink-0" aria-hidden="true" />
              <span className="truncate">{destination.city_regency}</span>
            </span>
            <span className="px-2.5 py-0.5 rounded-full bg-white/95 text-[#234B24] text-[10px] font-extrabold shrink-0">
              Radius Check-In ≤ {destination.radiusM} m
            </span>
          </div>
        </div>

        {/* Deskripsi Singkat */}
        <div className="bg-white rounded-2xl p-4 border border-[#234B24]/10 space-y-2">
          <h3 className="text-xs font-extrabold uppercase tracking-wider text-[#234B24]">
            Sekilas Destinasi
          </h3>
          <p className="text-xs text-[#4A5248] leading-relaxed">
            {destination.description}
          </p>
          {destination.facilities.length > 0 && (
            <div className="flex flex-wrap gap-1.5 pt-1">
              {destination.facilities.slice(0, 6).map((fac) => (
                <span
                  key={fac}
                  className="px-2.5 py-0.5 rounded-full bg-[#EEF4EE] text-[#234B24] text-[10px] font-bold"
                >
                  {fac}
                </span>
              ))}
            </div>
          )}
        </div>

        {/* Ringkasan Kesiapan Medan (Teaser Informasi Nyata) */}
        <div className="grid grid-cols-2 sm:grid-cols-4 gap-2.5">
          <div className="p-3 rounded-2xl bg-white border border-[#234B24]/10 space-y-1">
            <div className="flex items-center gap-1 text-[10px] font-bold text-[#5A655A]">
              <Car className="w-3 h-3 text-[#234B24]" aria-hidden="true" />
              <span>Akses</span>
            </div>
            <div className="text-[11px] font-extrabold text-[#1B1F1A] leading-snug">
              {destination.vehicle}
            </div>
          </div>

          <div className="p-3 rounded-2xl bg-white border border-[#234B24]/10 space-y-1">
            <div className="flex items-center gap-1 text-[10px] font-bold text-[#5A655A]">
              <Signal className="w-3 h-3 text-[#234B24]" aria-hidden="true" />
              <span>Sinyal</span>
            </div>
            <div className="text-[11px] font-extrabold text-[#1B1F1A] leading-snug">
              {destination.signal}
            </div>
          </div>

          <div className="p-3 rounded-2xl bg-white border border-[#234B24]/10 space-y-1">
            <div className="flex items-center gap-1 text-[10px] font-bold text-[#5A655A]">
              <CloudSun className="w-3 h-3 text-[#B5892B]" aria-hidden="true" />
              <span>Cuaca</span>
            </div>
            <div className="text-[11px] font-extrabold text-[#1B1F1A] leading-snug">
              {destination.weather}
            </div>
          </div>

          <div className="p-3 rounded-2xl bg-white border border-[#234B24]/10 space-y-1">
            <div className="flex items-center gap-1 text-[10px] font-bold text-[#5A655A]">
              {destination.trekking ? (
                <>
                  <Mountain className="w-3 h-3 text-[#F26B4B]" aria-hidden="true" />
                  <span>Trekking</span>
                </>
              ) : (
                <>
                  <Clock className="w-3 h-3 text-[#234B24]" aria-hidden="true" />
                  <span>Jam Buka</span>
                </>
              )}
            </div>
            <div className="text-[11px] font-extrabold text-[#1B1F1A] leading-snug">
              {destination.trekking || destination.operatingHours || '08.00 – 17.30 WIB'}
            </div>
          </div>
        </div>

        {/* Panel Pancingan Fitur Eksklusif Aplikasi WISGO */}
        <div className="rounded-2xl bg-gradient-to-br from-[#234B24] via-[#1E4120] to-[#163017] text-white p-4 sm:p-5 space-y-3.5 shadow-sm">
          <div className="flex items-start justify-between gap-3">
            <div className="space-y-1">
              <span className="inline-flex items-center gap-1.5 px-2.5 py-0.5 rounded-full bg-white/15 text-[#A7F3D0] text-[10px] font-extrabold uppercase tracking-wider">
                <Lock className="w-3 h-3" aria-hidden="true" />
                <span>Fitur Lengkap di Aplikasi Wisatawan</span>
              </span>
              <h4 className="text-sm font-extrabold leading-snug">
                Penasaran jelajahi {destination.name} lebih dalam?
              </h4>
            </div>
            <Sparkles className="w-5 h-5 text-[#FDE68A] shrink-0" aria-hidden="true" />
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
            {APP_ONLY_FEATURES.map((feat) => {
              const IconComp = feat.icon;
              return (
                <div
                  key={feat.title}
                  className="p-2.5 rounded-xl bg-white/10 border border-white/15 flex items-start gap-2.5"
                >
                  <span className="w-7 h-7 rounded-lg bg-white/15 text-[#A7F3D0] flex items-center justify-center shrink-0">
                    <IconComp className="w-3.5 h-3.5" aria-hidden="true" />
                  </span>
                  <div className="min-w-0">
                    <div className="text-[11px] font-extrabold text-white leading-snug">
                      {feat.title}
                    </div>
                    <p className="text-[10px] text-white/75 leading-relaxed mt-0.5">
                      {feat.desc}
                    </p>
                  </div>
                </div>
              );
            })}
          </div>
        </div>
      </div>
    </ModalShell>
  );
};
