import React, { useState } from 'react';
import {
  QrCode,
  LogIn,
  Compass,
  MapPin,
  CheckCircle2,
  Plus,
  Minus,
  ArrowUp,
  ArrowRight,
  ShieldCheck,
  Ticket,
} from 'lucide-react';
import { Destination } from '../types/contract';

interface PublicLandingPageProps {
  destinations: Destination[];
  onNavigateToLogin: () => void;
  onNavigateToQR: (destination?: Destination) => void;
}

const CORE_FEATURES = [
  {
    title: 'Direktori Destinasi & Budaya Minang',
    description:
      'Katalog destinasi terverifikasi dengan 4 indikator medan nyata, Kalender Event Nagari, serta Kamus Budaya Minangkabau.',
    icon: '/assets/icons/ikon-kategori/cat_wisata.png',
    tint: 'bg-[#EEF4EE]',
  },
  {
    title: 'Trip Go & Smart Trip Planner',
    description:
      'Open trip resmi berverifikasi KYC penyelenggara, rekening Escrow aman, e-Tiket Boarding Pass, dan Grup Chat In-App.',
    icon: '/assets/icons/ikon-kategori/cat_tripgo.png',
    tint: 'bg-[#EDF5F1]',
  },
  {
    title: 'Panorama View 360°',
    description:
      'Eksplorasi visual imersif sudut Aerial & Ground Sumatera Barat secara bersih sebelum wisatawan memulai perjalanan.',
    icon: '/assets/icons/ikon-kategori/cat_tur360.png',
    tint: 'bg-[#F8F3E6]',
  },
  {
    title: 'Challenge Paspor Minang',
    description:
      'Check-in GPS destinasi, sistem level petualang dan lencana otomatis, hingga klaim E-Sertifikat resmi saat 10/10 stempel.',
    icon: '/assets/icons/ikon-kategori/cat_paspor.png',
    tint: 'bg-[#EEF4EE]',
  },
  {
    title: 'Komando SOS & Cuaca Real-Time',
    description:
      'Tanggap darurat GPS Online & Offline Fallback 112/115, cuaca Open-Meteo live, serta pantauan jalur ekstrem rawan bencana.',
    icon: '/assets/icons/ikon-kategori/cat_darurat.png',
    tint: 'bg-[#FBF0EC]',
  },
  {
    title: 'Tarif Perda & Smart QR',
    description:
      'Transparansi tarif resmi tiket, parkir, kapal, dan pemandu berbasis scan QR di lokasi lengkap dengan kanal lapor pungli.',
    icon: '/assets/icons/ikon-detail/det_tiket.png',
    tint: 'bg-[#F8F3E6]',
  },
];

const GUIDE_STEPS = {
  wisatawan: [
    {
      step: '01',
      title: 'Cek Destinasi & Panorama 360°',
      description:
        'Periksa akses kendaraan, tingkat trekking, cuaca live Open-Meteo, dan pratinjau Panorama 360° sebelum berangkat.',
    },
    {
      step: '02',
      title: 'Scan Plang Smart QR di Lokasi',
      description:
        'Arahkan kamera ponsel ke plang Smart QR untuk memastikan tarif resmi Perda tanpa getok harga.',
    },
    {
      step: '03',
      title: 'Trip Go & Paspor Minang',
      description:
        'Daftar open trip ber-Escrow aman dengan Grup Chat In-App serta kumpulkan 10 stempel GPS untuk E-Sertifikat.',
    },
    {
      step: '04',
      title: 'Siaga SOS Online & Offline',
      description:
        'Akses pelacakan GPS darurat, sirene/senter fisik, serta kontak 6 instansi resmi Sumbar (112/115) kapan saja.',
    },
  ],
  admin: [
    {
      step: '01',
      title: 'Masuk Portal Command Center',
      description:
        'Login menggunakan kredensial resmi Dinas Pariwisata Provinsi Sumatera Barat atau operator terverifikasi.',
    },
    {
      step: '02',
      title: 'Kelola Destinasi & Tarif Perda',
      description:
        'Tambah atau perbarui profil destinasi, ikon peta 3D, 4 indikator medan, serta unduh plang Smart QR siap cetak.',
    },
    {
      step: '03',
      title: 'Verifikasi Trip Go & Gamifikasi',
      description:
        'Validasi KYC penyelenggara open trip, pantau kesiapan rombongan, dan atur progresi level Paspor Minang.',
    },
    {
      step: '04',
      title: 'Tindak Lanjut SOS & Pungli',
      description:
        'Pantau laporan pungli, kondisi destinasi, dan status 4 jalur ekstrem secara real-time dalam satu dasbor.',
    },
  ],
};

const FAQ_ITEMS = [
  {
    question: 'Siapa yang dapat masuk ke Portal Admin WISGO?',
    answer:
      'Portal Admin WISGO diperuntukkan bagi operator resmi Dinas Pariwisata Provinsi Sumatera Barat, Pokdarwis terverifikasi, serta tim pemantau Satgas Saber Pungli dan siaga darurat.',
  },
  {
    question: 'Bagaimana wisatawan mengecek tarif resmi melalui Smart QR?',
    answer:
      'Wisatawan cukup memindai plang Smart QR di loket atau gerbang destinasi menggunakan kamera ponsel tanpa perlu mengunduh aplikasi, lalu rincian tarif Perda dan cuaca live langsung tampil.',
  },
  {
    question: 'Apakah grup koordinasi Trip Go menggunakan WhatsApp?',
    answer:
      'Tidak. Seluruh koordinasi peserta lunas dan penyelenggara Trip Go berjalan 100% di dalam Grup Chat In-App WISGO dengan verifikasi KYC penyelenggara dan perlindungan Escrow.',
  },
  {
    question: 'Bagaimana jika terjadi keadaan darurat di area tanpa sinyal?',
    answer:
      'Aplikasi WISGO menyediakan mode Siaga SOS dengan pelacakan GPS Online maupun Offline Fallback, sirene & senter darurat fisik, serta daftar 6 instansi darurat resmi Sumatera Barat (112/115).',
  },
];

export const PublicLandingPage: React.FC<PublicLandingPageProps> = ({
  destinations,
  onNavigateToLogin,
  onNavigateToQR,
}) => {
  const sampleDest = destinations[0];
  const [openFaqIdx, setOpenFaqIdx] = useState<number | null>(0);
  const [guideTab, setGuideTab] = useState<'wisatawan' | 'admin'>('wisatawan');

  const scrollToSection = (id: string) => {
    const el = document.getElementById(id);
    if (el) {
      el.scrollIntoView({ behavior: 'smooth' });
    }
  };

  const scrollToTop = () => {
    window.scrollTo({ top: 0, behavior: 'smooth' });
  };

  return (
    <div className="min-h-screen bg-gradient-to-b from-[#EDF3EE] via-[#F6F3EC] to-[#F6F3EC] text-[#1B1F1A] font-sans antialiased selection:bg-[#234B24]/15 selection:text-[#234B24] overflow-x-clip">
      {/* 1. STICKY HEADER (Struktur bersih mengacu SITA PNP, palet WISGO) */}
      <header className="sticky top-0 z-40 h-16 bg-white/90 backdrop-blur-md border-b border-[#234B24]/10 shadow-[0_2px_12px_rgba(35,75,36,0.04)] flex items-center">
        <div className="w-full max-w-6xl mx-auto px-4 sm:px-6 flex items-center justify-between gap-4">
          <button
            type="button"
            onClick={scrollToTop}
            className="flex items-center gap-2.5 shrink-0 text-left"
          >
            <div className="w-9 h-9 rounded-full bg-[#F6F3EC] border border-[#234B24]/15 flex items-center justify-center p-1.5">
              <img
                src="/assets/synced/logo_icon.png"
                alt="Logo Resmi WISGO"
                className="w-full h-full object-contain"
                onError={(e) => {
                  (e.target as HTMLImageElement).src = '/logo_icon.png';
                }}
              />
            </div>
            <div className="flex flex-col">
              <span className="font-extrabold text-sm tracking-tight text-[#234B24] leading-none">
                WISGO
              </span>
              <span className="text-[10px] font-bold text-[#B5892B] tracking-widest uppercase mt-0.5">
                SUMATERA BARAT
              </span>
            </div>
          </button>

          <nav
            aria-label="Navigasi Utama WISGO"
            className="hidden md:flex items-center gap-7 text-xs font-semibold text-[#4A5248]"
          >
            <button
              type="button"
              onClick={() => scrollToSection('tentang')}
              className="hover:text-[#234B24] transition-colors"
            >
              Tentang
            </button>
            <button
              type="button"
              onClick={() => scrollToSection('smart-qr')}
              className="hover:text-[#234B24] transition-colors"
            >
              Smart QR
            </button>
            <button
              type="button"
              onClick={() => scrollToSection('trip-go')}
              className="hover:text-[#234B24] transition-colors"
            >
              Trip Go
            </button>
            <button
              type="button"
              onClick={() => scrollToSection('panduan')}
              className="hover:text-[#234B24] transition-colors"
            >
              Panduan
            </button>
            <button
              type="button"
              onClick={() => scrollToSection('faq')}
              className="hover:text-[#234B24] transition-colors"
            >
              FAQ
            </button>
          </nav>

          <button
            type="button"
            onClick={onNavigateToLogin}
            className="px-4 sm:px-5 py-2 rounded-full bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-bold shadow-sm transition-all inline-flex items-center gap-1.5 shrink-0"
          >
            <LogIn className="w-3.5 h-3.5" />
            <span>Masuk</span>
          </button>
        </div>
      </header>

      {/* 2. HERO SECTION (Proporsi 2 kolom + 4 kartu metrik ala SITA, Login tetap di /login) */}
      <section className="pt-10 pb-16 sm:pt-14 sm:pb-20 lg:pt-16 lg:pb-24">
        <div className="max-w-6xl mx-auto px-4 sm:px-6">
          <div className="grid grid-cols-1 lg:grid-cols-12 gap-10 lg:gap-12 items-start">
            {/* Kolom Kiri: Eyebrow, Headline Editorial, Subheadline, 3 Aksi, 4 Stat Cards */}
            <div className="lg:col-span-7 space-y-6 pt-1 sm:pt-3">
              <div className="inline-flex items-center gap-2 px-3.5 py-1.5 rounded-full bg-white/80 border border-[#234B24]/10 text-[11px] font-bold tracking-wider uppercase text-[#234B24]">
                <span>Dinas Pariwisata · Provinsi Sumatera Barat</span>
              </div>

              <h1 className="font-serif text-4xl sm:text-5xl lg:text-[52px] font-bold tracking-tight text-[#1E3B1F] leading-[1.12]">
                Ekosistem Wisata Cerdas{' '}
                <span className="italic text-[#B5892B]">Ranah Minang</span>
              </h1>

              <p className="text-sm sm:text-[15px] text-[#4A5248] leading-relaxed max-w-xl">
                Satu platform terpadu untuk menjelajahi dan mengelola pariwisata Sumatera Barat:
                direktori destinasi &amp; budaya Minang, Trip Go terverifikasi, Panorama 360°,
                Paspor Minang, Smart QR Tarif Perda, hingga Komando SOS 19 Kab/Kota.
              </p>

              {/* Baris Tombol Aksi */}
              <div className="flex flex-wrap items-center gap-3 pt-1">
                <button
                  type="button"
                  onClick={() => scrollToSection('tentang')}
                  className="px-5 py-2.5 rounded-full bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-bold shadow-sm transition-all inline-flex items-center gap-2"
                >
                  <Compass className="w-3.5 h-3.5" />
                  <span>Jelajahi Fitur</span>
                </button>
                <button
                  type="button"
                  onClick={() => onNavigateToQR(sampleDest)}
                  className="px-5 py-2.5 rounded-full bg-white hover:bg-[#F6F3EC] text-[#234B24] border border-[#234B24]/15 text-xs font-bold shadow-sm transition-all inline-flex items-center gap-2"
                >
                  <QrCode className="w-3.5 h-3.5" />
                  <span>Coba Smart QR</span>
                </button>
                <button
                  type="button"
                  onClick={onNavigateToLogin}
                  className="px-3.5 py-2.5 text-xs font-bold text-[#234B24] hover:text-[#1B3B1C] transition-colors inline-flex items-center gap-1.5"
                >
                  <LogIn className="w-3.5 h-3.5" />
                  <span>Masuk Admin</span>
                </button>
              </div>

              {/* 4 Kartu Statistik Ringkas */}
              <div className="grid grid-cols-2 sm:grid-cols-4 gap-3 pt-4">
                <div className="bg-white/95 rounded-2xl p-4 border border-[#234B24]/8 shadow-[0_4px_20px_rgba(35,75,36,0.04)]">
                  <div className="text-2xl font-extrabold text-[#234B24] leading-none">
                    {destinations.length}
                  </div>
                  <div className="text-[11px] font-bold text-[#1B1F1A] mt-2">
                    Destinasi Aktif
                  </div>
                  <div className="text-[10px] text-[#5A655A] mt-0.5">
                    Terverifikasi Perda
                  </div>
                </div>

                <div className="bg-white/95 rounded-2xl p-4 border border-[#234B24]/8 shadow-[0_4px_20px_rgba(35,75,36,0.04)]">
                  <div className="text-2xl font-extrabold text-[#234B24] leading-none">
                    19
                  </div>
                  <div className="text-[11px] font-bold text-[#1B1F1A] mt-2">
                    Kabupaten / Kota
                  </div>
                  <div className="text-[10px] text-[#5A655A] mt-0.5">
                    Cakupan Sumbar
                  </div>
                </div>

                <div className="bg-white/95 rounded-2xl p-4 border border-[#234B24]/8 shadow-[0_4px_20px_rgba(35,75,36,0.04)]">
                  <div className="text-2xl font-extrabold text-[#234B24] leading-none">
                    10
                  </div>
                  <div className="text-[11px] font-bold text-[#1B1F1A] mt-2">
                    Stempel Paspor
                  </div>
                  <div className="text-[10px] text-[#5A655A] mt-0.5">
                    Klaim E-Sertifikat
                  </div>
                </div>

                <div className="bg-white/95 rounded-2xl p-4 border border-[#234B24]/8 shadow-[0_4px_20px_rgba(35,75,36,0.04)]">
                  <div className="text-2xl font-extrabold text-[#B5892B] leading-none">
                    112
                  </div>
                  <div className="text-[11px] font-bold text-[#1B1F1A] mt-2">
                    Siaga SOS 24/7
                  </div>
                  <div className="text-[10px] text-[#5A655A] mt-0.5">
                    Online &amp; Offline GPS
                  </div>
                </div>
              </div>
            </div>

            {/* Kolom Kanan: Kartu Showcase Destinasi Asli Sumbar & Akses Cepat Portal Admin */}
            <div className="lg:col-span-5">
              <div className="bg-white rounded-3xl overflow-hidden border border-[#234B24]/10 shadow-[0_14px_40px_rgba(35,75,36,0.08)]">
                <div className="relative h-56 w-full overflow-hidden">
                  <img
                    src="/assets/scenery/harau.jpg"
                    alt={sampleDest?.name || 'Lembah Harau Sumatera Barat'}
                    className="w-full h-full object-cover"
                  />
                  <div className="absolute inset-0 bg-gradient-to-t from-[#163017]/90 via-[#163017]/20 to-transparent" />
                  <div className="absolute top-4 left-4 right-4 flex items-center justify-between gap-2">
                    <span className="px-3 py-1 rounded-full text-[11px] font-bold bg-[#234B24]/90 text-white backdrop-blur-sm">
                      Terverifikasi Pemprov
                    </span>
                    <span className="px-3 py-1 rounded-full text-[11px] font-extrabold bg-white/95 text-[#234B24] shadow-sm">
                      {sampleDest?.ticket_price_summary || 'Rp 15.000 / org'}
                    </span>
                  </div>
                  <div className="absolute bottom-4 left-5 right-5 text-white">
                    <h2 className="text-lg font-extrabold leading-tight">
                      {sampleDest?.name || 'Lembah Harau & Sarasah Bunta'}
                    </h2>
                    <p className="text-xs text-white/85 flex items-center gap-1.5 mt-1">
                      <MapPin className="w-3.5 h-3.5 text-[#A7F3D0] shrink-0" />
                      <span>
                        {sampleDest?.city_regency || 'Kab. Lima Puluh Kota'} ·{' '}
                        {sampleDest?.category || 'Alam & Geopark'}
                      </span>
                    </p>
                  </div>
                </div>

                <div className="p-6 space-y-4">
                  <div className="divide-y divide-[#234B24]/10 text-xs">
                    <div className="py-2.5 flex items-center justify-between">
                      <span className="text-[#5A655A] font-medium">Akses Kendaraan</span>
                      <span className="font-bold text-[#234B24]">
                        {sampleDest?.medan_indicator?.vehicle_access || 'Mobil & Bus OK'}
                      </span>
                    </div>
                    <div className="py-2.5 flex items-center justify-between">
                      <span className="text-[#5A655A] font-medium">Tingkat Trekking</span>
                      <span className="font-bold text-[#234B24]">
                        {sampleDest?.medan_indicator?.trekking_level || 'Mudah (Datar)'}
                      </span>
                    </div>
                    <div className="py-2.5 flex items-center justify-between">
                      <span className="text-[#5A655A] font-medium">Cuaca Live</span>
                      <span className="font-bold text-[#234B24]">
                        {sampleDest?.weather?.temperature_c ?? 26}°C ·{' '}
                        {sampleDest?.weather?.condition || 'Cerah Berawan'}
                      </span>
                    </div>
                    <div className="py-2.5 flex items-center justify-between">
                      <span className="text-[#5A655A] font-medium">Plang Smart QR</span>
                      <span className="font-bold text-[#1E9E5A]">
                        {sampleDest?.qr_placard_code || 'Aktif di Loket'}
                      </span>
                    </div>
                  </div>

                  <button
                    type="button"
                    onClick={onNavigateToLogin}
                    className="w-full py-3 rounded-full bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-extrabold shadow-sm transition-all flex items-center justify-center gap-2"
                  >
                    <LogIn className="w-3.5 h-3.5" />
                    <span>Masuk Portal Admin WISGO</span>
                  </button>

                  <p className="text-[11px] text-center text-[#5A655A]">
                    Akses khusus admin Dinas Pariwisata &amp; pengelola resmi Sumatera Barat.
                  </p>
                </div>
              </div>
            </div>
          </div>
        </div>
      </section>

      {/* 3. FITUR INTI WISGO ("Apa yang bisa dilakukan di WISGO?" — Grid 3x2 Kartu Putih Bersih) */}
      <section id="tentang" className="py-16 sm:py-20">
        <div className="max-w-6xl mx-auto px-4 sm:px-6">
          <div className="max-w-2xl mx-auto text-center space-y-3 mb-12">
            <span className="text-[11px] font-extrabold tracking-widest uppercase text-[#B5892B] block">
              Tentang WISGO
            </span>
            <h2 className="font-serif text-3xl sm:text-4xl font-bold tracking-tight text-[#1E3B1F]">
              Apa yang bisa dilakukan di WISGO?
            </h2>
            <p className="text-xs sm:text-sm text-[#5A655A] leading-relaxed">
              WISGO menyatukan data lapangan, layanan wisatawan, dan pengawasan Dinas Pariwisata
              dalam satu ekosistem digital yang transparan dan siap pakai.
            </p>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-6">
            {CORE_FEATURES.map((feature) => (
              <div
                key={feature.title}
                className="bg-white rounded-2xl p-7 border border-[#234B24]/8 shadow-[0_6px_24px_rgba(35,75,36,0.05)] hover:shadow-[0_12px_32px_rgba(35,75,36,0.09)] transition-all space-y-4"
              >
                <div
                  className={`w-11 h-11 rounded-xl ${feature.tint} p-2 flex items-center justify-center shrink-0`}
                >
                  <img
                    src={feature.icon}
                    alt=""
                    className="w-full h-full object-contain"
                  />
                </div>
                <div className="space-y-2">
                  <h3 className="text-base font-extrabold text-[#1E3B1F]">
                    {feature.title}
                  </h3>
                  <p className="text-xs text-[#5A655A] leading-relaxed">
                    {feature.description}
                  </p>
                </div>
              </div>
            ))}
          </div>
        </div>
      </section>

      {/* 4. SOROTAN LAYANAN: SMART QR & TRIP GO */}
      <section id="smart-qr" className="py-14 sm:py-16">
        <div className="max-w-6xl mx-auto px-4 sm:px-6 space-y-14">
          {/* Smart QR Split */}
          <div className="bg-white rounded-3xl p-6 sm:p-10 border border-[#234B24]/8 shadow-[0_8px_30px_rgba(35,75,36,0.05)] grid grid-cols-1 lg:grid-cols-12 gap-8 items-center">
            <div className="lg:col-span-6 space-y-4">
              <span className="text-[11px] font-extrabold tracking-widest uppercase text-[#B5892B] block">
                Transparansi Tarif Perda
              </span>
              <h2 className="font-serif text-2xl sm:text-3xl font-bold text-[#1E3B1F] leading-snug">
                Smart QR Resmi Tanpa Getok Harga
              </h2>
              <p className="text-xs sm:text-sm text-[#4A5248] leading-relaxed">
                Plang QR fisik di gerbang retribusi nagari menampilkan rincian resmi tiket masuk,
                parkir, sewa kapal, dan jasa pemandu lengkap dengan tombol lapor pungli.
              </p>

              <div className="space-y-2.5 pt-1 text-xs text-[#1B1F1A]">
                <div className="flex items-start gap-2.5">
                  <CheckCircle2 className="w-4 h-4 text-[#1E9E5A] shrink-0 mt-0.5" />
                  <span>Langsung terbuka lewat kamera ponsel tanpa instalasi aplikasi.</span>
                </div>
                <div className="flex items-start gap-2.5">
                  <CheckCircle2 className="w-4 h-4 text-[#1E9E5A] shrink-0 mt-0.5" />
                  <span>Terhubung ke hotline darurat 112/115 dan Satgas Saber Pungli Sumbar.</span>
                </div>
              </div>

              <div className="pt-2">
                <button
                  type="button"
                  onClick={() => onNavigateToQR(sampleDest)}
                  className="px-5 py-2.5 rounded-full bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-bold shadow-sm transition-all inline-flex items-center gap-2"
                >
                  <span>Lihat Contoh Plang Smart QR</span>
                  <ArrowRight className="w-3.5 h-3.5" />
                </button>
              </div>
            </div>

            <div className="lg:col-span-6 divide-y divide-[#234B24]/10 border-t lg:border-t-0 lg:border-l border-[#234B24]/10 pt-5 lg:pt-0 lg:pl-8 text-xs">
              <div className="pb-3 flex items-center justify-between">
                <span className="font-extrabold text-[#234B24]">Barometer Tarif Resmi</span>
                <span className="text-[11px] font-bold text-[#1E9E5A]">Perda Sumbar</span>
              </div>
              <div className="py-3 flex items-center justify-between">
                <span className="text-[#4A5248]">Tiket Masuk Dewasa</span>
                <strong className="text-[#1E3B1F]">Rp 15.000 / org</strong>
              </div>
              <div className="py-3 flex items-center justify-between">
                <span className="text-[#4A5248]">Parkir Kendaraan Roda 4</span>
                <strong className="text-[#1E3B1F]">Rp 5.000 / unit</strong>
              </div>
              <div className="py-3 flex items-center justify-between">
                <span className="text-[#4A5248]">Jasa Pemandu Pokdarwis</span>
                <strong className="text-[#1E3B1F]">Rp 150.000 / grup</strong>
              </div>
              <div className="pt-3 flex items-center justify-between text-[11px] text-[#5A655A]">
                <span>Hotline Darurat: <strong className="text-[#1B1F1A]">112 / 115</strong></span>
                <span className="font-bold text-[#D95637]">Anti-Pungli</span>
              </div>
            </div>
          </div>

          {/* Trip Go 2-Column Clean Summary */}
          <div id="trip-go" className="grid grid-cols-1 md:grid-cols-2 gap-6">
            <div className="bg-white rounded-2xl p-7 border border-[#234B24]/8 shadow-[0_6px_24px_rgba(35,75,36,0.05)] space-y-4">
              <div className="flex items-center gap-3">
                <div className="w-10 h-10 rounded-xl bg-[#EEF4EE] text-[#234B24] flex items-center justify-center shrink-0">
                  <ShieldCheck className="w-5 h-5" />
                </div>
                <div>
                  <h3 className="text-base font-extrabold text-[#1E3B1F]">
                    Trip Go Terverifikasi KYC &amp; Escrow
                  </h3>
                  <span className="text-xs text-[#5A655A]">
                    Standar keselamatan penyelenggara resmi
                  </span>
                </div>
              </div>
              <p className="text-xs text-[#4A5248] leading-relaxed">
                Setiap penyelenggara Open Trip melewati verifikasi identitas, kelayakan jalur, dan
                perlindungan dana peserta melalui rekening Escrow WISGO hingga keberangkatan selesai.
              </p>
            </div>

            <div className="bg-white rounded-2xl p-7 border border-[#234B24]/8 shadow-[0_6px_24px_rgba(35,75,36,0.05)] space-y-4">
              <div className="flex items-center gap-3">
                <div className="w-10 h-10 rounded-xl bg-[#F8F3E6] text-[#B5892B] flex items-center justify-center shrink-0">
                  <Ticket className="w-5 h-5" />
                </div>
                <div>
                  <h3 className="text-base font-extrabold text-[#1E3B1F]">
                    e-Tiket &amp; Grup Chat In-App
                  </h3>
                  <span className="text-xs text-[#5A655A]">
                    Koordinasi rombongan 100% di dalam aplikasi
                  </span>
                </div>
              </div>
              <p className="text-xs text-[#4A5248] leading-relaxed">
                Peserta yang telah melunasi pembayaran otomatis menerima Boarding Pass digital,
                checklist Smart Trip Planner, dan akses Grup Chat In-App terpantau.
              </p>
            </div>
          </div>
        </div>
      </section>

      {/* 5. PANDUAN PENGGUNAAN WISGO */}
      <section id="panduan" className="py-14 sm:py-16">
        <div className="max-w-6xl mx-auto px-4 sm:px-6">
          <div className="max-w-2xl mx-auto text-center space-y-3 mb-8">
            <span className="text-[11px] font-extrabold tracking-widest uppercase text-[#B5892B] block">
              Panduan Penggunaan
            </span>
            <h2 className="font-serif text-2xl sm:text-3xl font-bold text-[#1E3B1F]">
              Langkah Cepat Menggunakan WISGO
            </h2>
            <p className="text-xs sm:text-sm text-[#5A655A] leading-relaxed">
              Alur ringkas untuk wisatawan di lapangan dan admin pengelola Dinas Pariwisata Sumatera Barat.
            </p>
          </div>

          <div className="flex justify-center mb-8">
            <div className="inline-flex p-1 rounded-full bg-white border border-[#234B24]/10 shadow-sm">
              <button
                type="button"
                onClick={() => setGuideTab('wisatawan')}
                className={`px-5 py-2 rounded-full text-xs font-bold transition-all ${
                  guideTab === 'wisatawan'
                    ? 'bg-[#234B24] text-white shadow-sm'
                    : 'text-[#4A5248] hover:text-[#234B24]'
                }`}
              >
                Untuk Wisatawan
              </button>
              <button
                type="button"
                onClick={() => setGuideTab('admin')}
                className={`px-5 py-2 rounded-full text-xs font-bold transition-all ${
                  guideTab === 'admin'
                    ? 'bg-[#234B24] text-white shadow-sm'
                    : 'text-[#4A5248] hover:text-[#234B24]'
                }`}
              >
                Untuk Admin &amp; Operator
              </button>
            </div>
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-5">
            {GUIDE_STEPS[guideTab].map((item) => (
              <div
                key={item.step}
                className="bg-white rounded-2xl p-6 border border-[#234B24]/8 shadow-[0_6px_24px_rgba(35,75,36,0.05)] flex flex-col justify-between space-y-4"
              >
                <div className="space-y-3">
                  <span className="inline-flex items-center justify-center w-9 h-9 rounded-xl bg-[#EEF4EE] text-xs font-extrabold text-[#234B24]">
                    {item.step}
                  </span>
                  <h3 className="text-sm font-extrabold text-[#1E3B1F] leading-snug">
                    {item.title}
                  </h3>
                  <p className="text-xs text-[#5A655A] leading-relaxed">
                    {item.description}
                  </p>
                </div>
              </div>
            ))}
          </div>
        </div>
      </section>

      {/* 6. FAQ ACCORDION (Struktur bersih 1 kolom ala SITA PNP) */}
      <section id="faq" className="py-14 sm:py-16">
        <div className="max-w-3xl mx-auto px-4 sm:px-6">
          <div className="text-center space-y-2.5 mb-10">
            <span className="text-[11px] font-extrabold tracking-widest uppercase text-[#B5892B] block">
              Pertanyaan Umum
            </span>
            <h2 className="font-serif text-2xl sm:text-3xl font-bold text-[#1E3B1F]">
              Pertanyaan yang Sering Diajukan
            </h2>
          </div>

          <div className="space-y-3">
            {FAQ_ITEMS.map((item, idx) => {
              const isOpen = openFaqIdx === idx;
              return (
                <div
                  key={item.question}
                  className="bg-white rounded-2xl border border-[#234B24]/8 shadow-[0_4px_16px_rgba(35,75,36,0.04)] overflow-hidden transition-all"
                >
                  <button
                    type="button"
                    onClick={() => setOpenFaqIdx(isOpen ? null : idx)}
                    aria-expanded={isOpen}
                    className="w-full px-6 py-4 text-left flex items-center justify-between gap-4 text-xs sm:text-sm font-bold text-[#1E3B1F] hover:bg-[#F6F3EC]/40 transition-colors"
                  >
                    <span>{item.question}</span>
                    {isOpen ? (
                      <Minus className="w-4 h-4 text-[#B5892B] shrink-0" />
                    ) : (
                      <Plus className="w-4 h-4 text-[#B5892B] shrink-0" />
                    )}
                  </button>
                  {isOpen && (
                    <div className="px-6 pb-5 pt-1 text-xs text-[#4A5248] leading-relaxed border-t border-[#234B24]/5">
                      {item.answer}
                    </div>
                  )}
                </div>
              );
            })}
          </div>
        </div>
      </section>

      {/* 6. DARK FOREST GREEN CTA BANNER + MINIMALIST FOOTER (Ala SITA PNP) */}
      <section className="pt-6 pb-12 sm:pb-16">
        <div className="max-w-5xl mx-auto px-4 sm:px-6">
          <div className="rounded-3xl bg-gradient-to-r from-[#1A381B] via-[#234B24] to-[#2B592C] text-white px-6 py-12 sm:px-12 sm:py-14 text-center space-y-4 shadow-[0_14px_36px_rgba(35,75,36,0.18)]">
            <h2 className="font-serif text-2xl sm:text-3xl font-bold tracking-tight text-white">
              Siap Mengelola Ekosistem Wisata Sumatera Barat?
            </h2>
            <p className="text-xs sm:text-sm text-white/80 max-w-xl mx-auto leading-relaxed">
              Masuk ke Portal Command Center WISGO untuk memantau destinasi, Trip Go, Smart QR,
              dan tanggap darurat SOS di 19 Kabupaten/Kota.
            </p>
            <div className="pt-2">
              <button
                type="button"
                onClick={onNavigateToLogin}
                className="px-6 py-3 rounded-full bg-white hover:bg-[#F6F3EC] text-[#234B24] text-xs font-extrabold shadow-sm transition-all inline-flex items-center gap-2"
              >
                <LogIn className="w-3.5 h-3.5" />
                <span>Masuk ke WISGO</span>
              </button>
            </div>
          </div>

          <footer className="mt-10 pt-6 border-t border-[#234B24]/10 flex flex-col sm:flex-row items-center justify-between gap-4 text-[11px] text-[#5A655A]">
            <div className="flex items-center gap-2">
              <img
                src="/assets/synced/logo_icon.png"
                alt="Logo Resmi WISGO"
                className="w-5 h-5 object-contain"
                onError={(e) => {
                  (e.target as HTMLImageElement).src = '/logo_icon.png';
                }}
              />
              <span className="font-semibold text-[#234B24]">
                Dinas Pariwisata Provinsi Sumatera Barat · WISGO v3.0
              </span>
            </div>

            <div className="flex items-center gap-5 font-semibold">
              <button
                type="button"
                onClick={() => onNavigateToQR(sampleDest)}
                className="hover:text-[#234B24] transition-colors"
              >
                Smart QR
              </button>
              <button
                type="button"
                onClick={onNavigateToLogin}
                className="hover:text-[#234B24] transition-colors"
              >
                Portal Admin
              </button>
              <a href="tel:112" className="text-[#D95637] hover:underline">
                Darurat 112
              </a>
            </div>
          </footer>
        </div>
      </section>

      {/* Tombol Floating Kembali ke Atas */}
      <button
        type="button"
        onClick={scrollToTop}
        aria-label="Kembali ke atas"
        className="fixed bottom-5 right-5 z-30 w-10 h-10 rounded-full bg-[#234B24] hover:bg-[#1B3B1C] text-white shadow-lg flex items-center justify-center transition-all"
      >
        <ArrowUp className="w-4 h-4" />
      </button>
    </div>
  );
};
