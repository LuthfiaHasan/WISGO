import React, { useMemo, useState } from 'react';
import {
  LogIn,
  Compass,
  MapPin,
  Plus,
  Minus,
  ArrowUp,
  ShieldCheck,
  Ticket,
  Smartphone,
  Sparkles,
  Volume2,
  Flashlight,
  Camera,
  Map,
  CheckCircle2,
  PhoneCall,
  Download,
} from 'lucide-react';
import { Destination } from '../types/contract';
import { MobileAppMockup, MobilePreviewScreen } from '../components/MobileAppMockup';

interface PublicLandingPageProps {
  destinations: Destination[];
  onNavigateToLogin: () => void;
}

interface HeroSpotlightItem {
  id: string;
  name: string;
  city_regency: string;
  category: string;
  image: string;
  vehicle: string;
  trekking: string;
  signal: string;
  weather: string;
  radiusM: number;
}

const DEFAULT_HERO_SPOTLIGHTS: HeroSpotlightItem[] = [
  {
    id: 'harau',
    name: 'Lembah Harau (Aka Barayun & Sarasah Bunta)',
    city_regency: 'Kab. Lima Puluh Kota',
    category: 'Gunung & Alam',
    image: '/assets/scenery/harau.jpg',
    vehicle: 'Motor, Mobil Pribadi, Bus',
    trekking: 'Datar / Mudah',
    signal: '4G Kuat',
    weather: '24°C · Cerah Berawan',
    radiusM: 200,
  },
  {
    id: 'pagaruyung',
    name: 'Istano Basa Pagaruyung',
    city_regency: 'Kab. Tanah Datar',
    category: 'Budaya & Nagari',
    image: '/assets/scenery/pagaruyung.jpg',
    vehicle: 'Motor, Mobil Pribadi, Bus',
    trekking: '',
    signal: '4G Kuat',
    weather: '26°C · Cerah',
    radiusM: 200,
  },
  {
    id: 'mandeh',
    name: 'Kawasan Bahari Terpadu Mandeh',
    city_regency: 'Kab. Pesisir Selatan',
    category: 'Pantai & Bahari',
    image: '/assets/scenery/mandeh.jpg',
    vehicle: 'Mobil Pribadi, Perahu / Boat',
    trekking: '',
    signal: 'Sinyal Lemah',
    weather: '29°C · Cerah Berawan',
    radiusM: 200,
  },
  {
    id: 'jam-gadang',
    name: 'Jam Gadang & Pasar Ateh',
    city_regency: 'Kota Bukittinggi',
    category: 'Budaya & Nagari',
    image: '/assets/scenery/jam_gadang.jpg',
    vehicle: 'Motor, Mobil Pribadi, Bus',
    trekking: '',
    signal: '4G Kuat',
    weather: '22°C · Sejuk Berawan',
    radiusM: 200,
  },
];

const SHOWCASE_CATEGORIES = [
  { name: 'Gunung & Alam', icon: '/assets/icons/ikon-peta/pin_gunung.png' },
  { name: 'Pantai & Bahari', icon: '/assets/icons/ikon-peta/pin_pantai.png' },
  { name: 'Air Terjun', icon: '/assets/icons/ikon-peta/pin_airterjun.png' },
  { name: 'Budaya & Nagari', icon: '/assets/icons/ikon-peta/pin_budaya.png' },
  { name: 'Hidden Gem', icon: '/assets/synced/cat_hidden_gem.svg' },
  { name: 'Religi', icon: '/assets/icons/ikon-peta/pin_religi.png' },
  { name: 'Kuliner', icon: '/assets/icons/ikon-peta/pin_kuliner.png' },
];

const FEATURED_GALLERY = [
  {
    name: 'Lembah Harau',
    region: 'Kab. Lima Puluh Kota',
    category: 'Gunung & Alam',
    tag: 'Panorama 360° & Jalur Trekking',
    image: '/assets/scenery/harau.jpg',
  },
  {
    name: 'Istano Basa Pagaruyung',
    region: 'Kab. Tanah Datar',
    category: 'Budaya & Nagari',
    tag: 'Paspor Digital & Audio Budaya',
    image: '/assets/scenery/activity_pagaruyung.jpg',
  },
  {
    name: 'Air Terjun Lembah Anai',
    region: 'Kab. Tanah Datar',
    category: 'Air Terjun',
    tag: 'Info Cuaca Live & Check-In GPS',
    image: '/assets/scenery/activity_lembah_anai.jpg',
  },
  {
    name: 'Nagari Pariangan',
    region: 'Kab. Tanah Datar',
    category: 'Budaya & Nagari',
    tag: 'Desa Terindah & Etika Adat',
    image: '/assets/scenery/activity_pariangan.jpg',
  },
];

const APP_HIGHLIGHTS: Array<{
  icon: React.ComponentType<{ className?: string }>;
  title: string;
  desc: string;
  targetScreen: MobilePreviewScreen;
  matchScreens: MobilePreviewScreen[];
}> = [
  {
    icon: Map,
    title: 'Peta Offline & Rute Searah (Shunlu)',
    desc: 'Jelajahi jalur trekking tanpa sinyal internet, lengkap dengan pengingat keluar jalur & pencarian RM Padang/SPBU/Masjid searah rute.',
    targetScreen: 'peta',
    matchScreens: ['peta'],
  },
  {
    icon: Camera,
    title: 'Paspor Digital & Kartu Share Foto 4:5',
    desc: 'Kumpulkan 10 stempel ikonik, naikkan 5 Level Petualang & 3 Tier Kontributor, lalu bagikan pencapaian memakai foto perjalananmu sendiri.',
    targetScreen: 'share',
    matchScreens: ['share', 'profil', 'checkin'],
  },
  {
    icon: Volume2,
    title: 'Kamus Audio Bahasa & Etika Lokal',
    desc: 'Pelajari sapaan sopan dan kearifan lokal setiap daerah lengkap dengan suara pelafalan instan agar makin akrab dengan warga setempat.',
    targetScreen: 'kamus',
    matchScreens: ['kamus'],
  },
  {
    icon: Flashlight,
    title: 'Siaga SOS Offline: Sirine, Morse & Direct Call',
    desc: 'Aktifkan sirine & senter sinyal SOS Morse meski tanpa sinyal, pantau info cuaca BMKG, atau hubungi langsung instansi darurat terdekat.',
    targetScreen: 'sos',
    matchScreens: ['sos'],
  },
  {
    icon: Sparkles,
    title: 'Usul Destinasi Hidden Gem',
    desc: 'Temukan tempat baru yang belum terdaftar? Usulkan langsung lengkap dengan foto, GPS, sinyal, akses kendaraan, dan tips kelestarian.',
    targetScreen: 'usul',
    matchScreens: ['usul'],
  },
  {
    icon: Ticket,
    title: 'Trip Go Ber-Escrow & e-Tiket Aman',
    desc: 'Gabung open trip penyelenggara terverifikasi KYC dengan perlindungan dana Escrow, Boarding Pass QR, dan Grup Chat In-App.',
    targetScreen: 'tripgo',
    matchScreens: ['tripgo'],
  },
];

const CORE_FEATURES = [
  {
    title: 'Direktori Destinasi & Indikator Medan',
    description:
      'Data lapangan transparan lintas daerah: akses kendaraan multi-opsi, tingkat trekking kontekstual, sinyal seluler, fasilitas, dan tips menjaga tempat.',
    icon: '/assets/icons/ikon-kategori/cat_wisata.png',
    tint: 'bg-[#EEF4EE]',
  },
  {
    title: 'Trip Go, KYC & Perlindungan Escrow',
    description:
      'Open trip resmi berverifikasi identitas penyelenggara, rekening Escrow aman, e-Tiket Boarding Pass, kontak darurat peserta, dan Grup Chat In-App.',
    icon: '/assets/icons/ikon-kategori/cat_tripgo.png',
    tint: 'bg-[#EDF5F1]',
  },
  {
    title: 'Panorama View 360° Aerial & Ground',
    description:
      'Eksplorasi visual imersif setiap sudut destinasi secara jernih sebelum wisatawan berangkat — terhubung langsung dengan CMS Studio 360°.',
    icon: '/assets/icons/ikon-kategori/cat_tur360.png',
    tint: 'bg-[#F8F3E6]',
  },
  {
    title: 'Paspor Digital, 5 Level & 3 Tier Kontributor',
    description:
      'Check-in GPS sesuai radius lokasi, kumpulkan poin menuju level Wanderer, bangun reputasi Kontributor Utama, dan klaim E-Sertifikat resmi.',
    icon: '/assets/icons/ikon-kategori/cat_paspor.png',
    tint: 'bg-[#EEF4EE]',
  },
  {
    title: 'Komando SOS, BMKG & Alat Bantu Offline',
    description:
      'Pencarian nomor darurat lintas wilayah siap panggil langsung (Direct Call), berita wisata & peringatan BMKG live, plus sirine & senter Morse offline.',
    icon: '/assets/icons/ikon-kategori/cat_darurat.png',
    tint: 'bg-[#FBF0EC]',
  },
  {
    title: 'Kamus Budaya Lokal & Analitik Pariwisata',
    description:
      'Kamus frasa bahasa daerah berbasis suara untuk wisatawan, berdampingan dengan dashboard analitik asal wisatawan & sebaran kunjungan untuk pengelola.',
    icon: '/assets/icons/ikon-kategori/cat_kamus.png',
    tint: 'bg-[#F8F3E6]',
  },
];

const GUIDE_STEPS = {
  wisatawan: [
    {
      step: '01',
      title: 'Jelajahi Destinasi & Cek Medan',
      description:
        'Pilih dari 7 kategori wisata, lihat Panorama 360°, cek akses kendaraan, sinyal seluler, cuaca BMKG, serta rute offline sebelum berangkat.',
    },
    {
      step: '02',
      title: 'Check-In GPS & Kumpulkan Stempel',
      description:
        'Lakukan check-in di dalam radius lokasi untuk meraih poin, stempel Paspor Digital, naik level, dan bagikan kartu pencapaian berlatar foto sendiri.',
    },
    {
      step: '03',
      title: 'Ikut Trip Go atau Usul Wisata Baru',
      description:
        'Gabung open trip ber-Escrow aman dengan e-Tiket & Grup Chat In-App, atau usulkan hidden gem baru untuk meraih lencana Kontributor.',
    },
    {
      step: '04',
      title: 'Siaga SOS & Kamus Budaya Lokal',
      description:
        'Gunakan Kamus Audio Bahasa Daerah saat berinteraksi dengan warga lokal, serta manfaatkan Direct Call darurat, sirine, dan senter Morse.',
    },
  ],
  admin: [
    {
      step: '01',
      title: 'Masuk Portal Command Center',
      description:
        'Login menggunakan kredensial resmi Dinas Pariwisata atau pengelola destinasi terverifikasi.',
    },
    {
      step: '02',
      title: 'Kurasi Destinasi, Kategori & Usulan',
      description:
        'Kelola direktori destinasi, master kategori & fasilitas, jalur trekking offline, kamus budaya lokal, serta setujui usulan destinasi wisatawan.',
    },
    {
      step: '03',
      title: 'Verifikasi Trip Go, Escrow & Challenge',
      description:
        'Periksa berkas KYC penyelenggara, awasi dana Escrow & roster peserta, serta atur 5 Level Petualang, 10 Spot Paspor, dan kartu share.',
    },
    {
      step: '04',
      title: 'Pantau SOS Daerah & Analitik',
      description:
        'Kelola direktori nomor darurat per wilayah, berita bencana RSS, moderasi laporan penutupan lokasi, serta pantau grafik asal wisatawan.',
    },
  ],
};

const FAQ_ITEMS = [
  {
    question: 'Apakah aplikasi WISGO gratis untuk wisatawan?',
    answer:
      'Ya. Wisatawan dapat mengunduh dan menggunakan seluruh fitur inti WISGO — direktori destinasi, Panorama 360°, peta offline, Kamus Audio Bahasa Daerah, Check-in Paspor Digital, Usul Destinasi, hingga menu Siaga SOS — secara gratis. Biaya hanya berlaku jika wisatawan mendaftar paket open trip berbayar di Trip Go.',
  },
  {
    question: 'Bisakah wisatawan mengusulkan destinasi baru atau hidden gem?',
    answer:
      'Tentu. Lewat fitur Usul Destinasi di aplikasi WISGO, wisatawan dapat mengirimkan lokasi baru lengkap dengan foto, titik GPS, kategori, akses kendaraan, kondisi sinyal, fasilitas, dan tips adat. Setelah dikurasi oleh admin Dispar, lokasi akan tayang dan pengusul memperoleh kredit Kontributor.',
  },
  {
    question: 'Bagaimana keamanan pembayaran dan koordinasi di Trip Go?',
    answer:
      'Setiap penyelenggara Trip Go wajib melewati verifikasi KYC (KTP, SK Pokdarwis, Sertifikat Pemandu). Dana peserta ditampung aman di rekening Escrow WISGO, tiket diterbitkan sebagai e-Tiket digital, kontak darurat tercatat, dan koordinasi berlangsung 100% di dalam Grup Chat In-App WISGO.',
  },
  {
    question: 'Bagaimana jika terjadi keadaan darurat di area tanpa sinyal (blank spot)?',
    answer:
      'Mode Siaga SOS di aplikasi WISGO tetap berfungsi tanpa internet dengan alat bantu fisik Sirine Darurat dan Senter Sinyal SOS Morse, serta menyediakan akses cepat panggilan langsung (Direct Call) ke 112, 115, dan nomor instansi darurat resmi di setiap daerah.',
  },
  {
    question: 'Siapa yang dapat masuk ke Portal Admin WISGO di website ini?',
    answer:
      'Portal Admin diperuntukkan bagi operator resmi Dinas Pariwisata, Pokdarwis, pengelola destinasi terverifikasi, serta tim pemantau keselamatan wisata untuk mengelola data secara terpadu dan real-time.',
  },
];

export const PublicLandingPage: React.FC<PublicLandingPageProps> = ({
  destinations,
  onNavigateToLogin,
}) => {
  const [openFaqIdx, setOpenFaqIdx] = useState<number | null>(0);
  const [guideTab, setGuideTab] = useState<'wisatawan' | 'admin'>('wisatawan');
  const [activeSpotlightIdx, setActiveSpotlightIdx] = useState<number>(0);
  const [activeAppScreen, setActiveAppScreen] = useState<MobilePreviewScreen>('beranda');
  const [downloadNotice, setDownloadNotice] = useState<string>('');

  const heroSpotlights: HeroSpotlightItem[] = useMemo(() => {
    if (!destinations || destinations.length === 0) return DEFAULT_HERO_SPOTLIGHTS;
    return DEFAULT_HERO_SPOTLIGHTS.map((preset, idx) => {
      const matched =
        destinations.find((d) =>
          d.name.toLowerCase().includes(preset.id.replace('-', ' '))
        ) || (idx === 0 ? destinations[0] : undefined);
      if (!matched) return preset;
      return {
        ...preset,
        name: matched.name || preset.name,
        city_regency: matched.city_regency || preset.city_regency,
        category: matched.category || preset.category,
        vehicle: matched.medan_indicator?.vehicle_access || preset.vehicle,
        trekking: matched.medan_indicator?.trekking_level ?? preset.trekking,
        signal: matched.medan_indicator?.cellular_signal || preset.signal,
        weather: matched.weather
          ? `${matched.weather.temperature_c}°C · ${matched.weather.condition}`
          : preset.weather,
        radiusM: matched.checkin_radius_m ?? preset.radiusM,
      };
    });
  }, [destinations]);

  const activeSpotlight = heroSpotlights[activeSpotlightIdx] || heroSpotlights[0];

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
      {/* 1. STICKY HEADER */}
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
                SMART TOURISM
              </span>
            </div>
          </button>

          <nav
            aria-label="Navigasi Utama WISGO"
            className="hidden md:flex items-center gap-6 text-xs font-semibold text-[#4A5248]"
          >
            <a
              href="#aplikasi"
              onClick={(e) => {
                e.preventDefault();
                scrollToSection('aplikasi');
              }}
              className="hover:text-[#234B24] transition-colors"
            >
              Aplikasi WISGO
            </a>
            <a
              href="#destinasi"
              onClick={(e) => {
                e.preventDefault();
                scrollToSection('destinasi');
              }}
              className="hover:text-[#234B24] transition-colors"
            >
              Destinasi
            </a>
            <a
              href="#tentang"
              onClick={(e) => {
                e.preventDefault();
                scrollToSection('tentang');
              }}
              className="hover:text-[#234B24] transition-colors"
            >
              Fitur
            </a>
            <a
              href="#trip-go"
              onClick={(e) => {
                e.preventDefault();
                scrollToSection('trip-go');
              }}
              className="hover:text-[#234B24] transition-colors"
            >
              Trip Go
            </a>
            <a
              href="#panduan"
              onClick={(e) => {
                e.preventDefault();
                scrollToSection('panduan');
              }}
              className="hover:text-[#234B24] transition-colors"
            >
              Panduan
            </a>
            <a
              href="#faq"
              onClick={(e) => {
                e.preventDefault();
                scrollToSection('faq');
              }}
              className="hover:text-[#234B24] transition-colors"
            >
              FAQ
            </a>
          </nav>

          <div className="flex items-center gap-2 shrink-0">
            <a
              href="#aplikasi"
              onClick={(e) => {
                e.preventDefault();
                scrollToSection('aplikasi');
              }}
              className="hidden sm:inline-flex px-3.5 py-2 rounded-full bg-[#F6F3EC] hover:bg-[#E4E9DA] text-[#234B24] border border-[#234B24]/15 text-xs font-bold transition-colors items-center gap-1.5"
            >
              <Smartphone className="w-3.5 h-3.5 text-[#F26B4B]" aria-hidden="true" />
              <span>Aplikasi</span>
            </a>
            <button
              type="button"
              onClick={onNavigateToLogin}
              className="px-4 sm:px-5 py-2 rounded-full bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-bold shadow-sm transition-colors inline-flex items-center gap-1.5"
            >
              <LogIn className="w-3.5 h-3.5" aria-hidden="true" />
              <span>Masuk Admin</span>
            </button>
          </div>
        </div>
      </header>

      {/* 2. HERO SECTION */}
      <section className="pt-10 pb-14 sm:pt-14 sm:pb-18 lg:pt-16 lg:pb-20">
        <div className="max-w-6xl mx-auto px-4 sm:px-6">
          <div className="grid grid-cols-1 lg:grid-cols-12 gap-10 lg:gap-12 items-start">
            {/* Kolom Kiri: Editorial Headline + Promosi Aplikasi & Portal */}
            <div className="lg:col-span-7 space-y-6 pt-1 sm:pt-3">
              <div className="inline-flex items-center gap-2 px-3.5 py-1.5 rounded-full bg-white/85 border border-[#234B24]/10 text-[11px] font-bold tracking-wider uppercase text-[#234B24]">
                <span className="w-2 h-2 rounded-full bg-[#1E9E5A]" />
                <span>Platform Ekosistem Pariwisata Cerdas Nusantara</span>
              </div>

              <h1 className="font-serif text-4xl sm:text-5xl lg:text-[52px] font-bold tracking-tight text-[#1E3B1F] leading-[1.12] text-balance">
                Jelajahi Nusantara Lebih Cerdas Bersama{' '}
                <span className="italic text-[#B5892B]">WISGO</span>
              </h1>

              <p className="text-sm sm:text-[15px] text-[#4A5248] leading-relaxed max-w-xl">
                Satu ekosistem terpadu yang menghubungkan <strong>Aplikasi Wisatawan</strong> dan{' '}
                <strong>Portal Command Center Pariwisata</strong>: peta offline &amp; Panorama 360°,
                Paspor Digital berhadiah, Trip Go ber-Escrow aman, Kamus Budaya Lokal, hingga
                Komando SOS 24/7 lintas daerah.
              </p>

              {/* Baris Tombol Aksi Promosi */}
              <div className="flex flex-wrap items-center gap-3 pt-1">
                <a
                  href="#aplikasi"
                  onClick={(e) => {
                    e.preventDefault();
                    scrollToSection('aplikasi');
                  }}
                  className="px-5 py-2.5 rounded-full bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-bold shadow-sm transition-colors inline-flex items-center gap-2"
                >
                  <Smartphone className="w-3.5 h-3.5 text-[#F26B4B]" aria-hidden="true" />
                  <span>Lihat Aplikasi WISGO</span>
                </a>
                <a
                  href="#destinasi"
                  onClick={(e) => {
                    e.preventDefault();
                    scrollToSection('destinasi');
                  }}
                  className="px-5 py-2.5 rounded-full bg-white hover:bg-[#F6F3EC] text-[#234B24] border border-[#234B24]/15 text-xs font-bold shadow-sm transition-colors inline-flex items-center gap-2"
                >
                  <Compass className="w-3.5 h-3.5" aria-hidden="true" />
                  <span>Jelajahi Destinasi</span>
                </a>
                <button
                  type="button"
                  onClick={onNavigateToLogin}
                  className="px-4 py-2.5 rounded-full text-[#234B24] hover:bg-[#234B24]/5 text-xs font-bold transition-colors inline-flex items-center gap-1.5"
                >
                  <LogIn className="w-3.5 h-3.5" aria-hidden="true" />
                  <span>Portal Admin</span>
                </button>
              </div>

              {/* 4 Kartu Statistik Ringkas */}
              <div className="grid grid-cols-2 sm:grid-cols-4 gap-3 pt-3">
                <div className="bg-white/95 rounded-2xl p-4 border border-[#234B24]/8 shadow-[0_4px_20px_rgba(35,75,36,0.04)]">
                  <div className="text-2xl font-extrabold text-[#234B24] leading-none tabular-nums">
                    {destinations.length}+
                  </div>
                  <div className="text-[11px] font-bold text-[#1B1F1A] mt-2">
                    Destinasi Aktif
                  </div>
                  <div className="text-[10px] text-[#5A655A] mt-0.5">
                    Terverifikasi Resmi
                  </div>
                </div>

                <div className="bg-white/95 rounded-2xl p-4 border border-[#234B24]/8 shadow-[0_4px_20px_rgba(35,75,36,0.04)]">
                  <div className="text-2xl font-extrabold text-[#234B24] leading-none tabular-nums">
                    360°
                  </div>
                  <div className="text-[11px] font-bold text-[#1B1F1A] mt-2">
                    Panorama Virtual
                  </div>
                  <div className="text-[10px] text-[#5A655A] mt-0.5">
                    Pratinjau Imersif
                  </div>
                </div>

                <div className="bg-white/95 rounded-2xl p-4 border border-[#234B24]/8 shadow-[0_4px_20px_rgba(35,75,36,0.04)]">
                  <div className="text-2xl font-extrabold text-[#234B24] leading-none tabular-nums">
                    5+3
                  </div>
                  <div className="text-[11px] font-bold text-[#1B1F1A] mt-2">
                    Level &amp; Kontributor
                  </div>
                  <div className="text-[10px] text-[#5A655A] mt-0.5">
                    Paspor &amp; Share Foto
                  </div>
                </div>

                <div className="bg-white/95 rounded-2xl p-4 border border-[#234B24]/8 shadow-[0_4px_20px_rgba(35,75,36,0.04)]">
                  <div className="text-2xl font-extrabold text-[#B5892B] leading-none tabular-nums">
                    112
                  </div>
                  <div className="text-[11px] font-bold text-[#1B1F1A] mt-2">
                    Siaga SOS 24/7
                  </div>
                  <div className="text-[10px] text-[#5A655A] mt-0.5">
                    Direct Call &amp; Morse
                  </div>
                </div>
              </div>
            </div>

            {/* Kolom Kanan: Kartu Showcase Destinasi Interaktif */}
            <div className="lg:col-span-5 space-y-3">
              <div className="bg-white rounded-3xl overflow-hidden border border-[#234B24]/10 shadow-[0_14px_40px_rgba(35,75,36,0.08)]">
                <div className="relative h-56 w-full overflow-hidden">
                  <img
                    src={activeSpotlight.image}
                    alt={activeSpotlight.name}
                    width={640}
                    height={360}
                    fetchPriority="high"
                    className="w-full h-full object-cover transition-opacity duration-300"
                  />
                  <div className="absolute inset-0 bg-gradient-to-t from-[#163017]/90 via-[#163017]/20 to-transparent" />
                  <div className="absolute top-4 left-4 right-4 flex items-center justify-between gap-2">
                    <span className="px-3 py-1 rounded-full text-[11px] font-bold bg-[#234B24]/90 text-white backdrop-blur-sm">
                      Terverifikasi Resmi
                    </span>
                    <span className="px-3 py-1 rounded-full text-[11px] font-extrabold bg-white/95 text-[#234B24] shadow-sm">
                      {activeSpotlight.category}
                    </span>
                  </div>
                  <div className="absolute bottom-4 left-5 right-5 text-white">
                    <h2 className="text-lg font-extrabold leading-tight">
                      {activeSpotlight.name}
                    </h2>
                    <p className="text-xs text-white/85 flex items-center gap-1.5 mt-1">
                      <MapPin className="w-3.5 h-3.5 text-[#A7F3D0] shrink-0" />
                      <span>
                        {activeSpotlight.city_regency} · {activeSpotlight.category}
                      </span>
                    </p>
                  </div>
                </div>

                <div className="p-6 space-y-4">
                  <div className="divide-y divide-[#234B24]/10 text-xs">
                    <div className="py-2 flex items-center justify-between gap-2">
                      <span className="text-[#5A655A] font-medium">Akses Kendaraan</span>
                      <span className="font-bold text-[#234B24] text-right">
                        {activeSpotlight.vehicle}
                      </span>
                    </div>
                    {activeSpotlight.trekking && (
                      <div className="py-2 flex items-center justify-between gap-2">
                        <span className="text-[#5A655A] font-medium">Tingkat Trekking</span>
                        <span className="font-bold text-[#234B24]">
                          {activeSpotlight.trekking}
                        </span>
                      </div>
                    )}
                    <div className="py-2 flex items-center justify-between gap-2">
                      <span className="text-[#5A655A] font-medium">Sinyal &amp; Cuaca</span>
                      <span className="font-bold text-[#234B24] text-right">
                        {activeSpotlight.signal} · {activeSpotlight.weather}
                      </span>
                    </div>
                    <div className="py-2 flex items-center justify-between gap-2">
                      <span className="text-[#5A655A] font-medium">Radius Check-In GPS</span>
                      <span className="font-bold text-[#1E9E5A]">
                        ≤ {activeSpotlight.radiusM} meter
                      </span>
                    </div>
                  </div>

                  {/* Switcher Destinasi Unggulan */}
                  <div className="grid grid-cols-4 gap-1.5 pt-1">
                    {heroSpotlights.map((spot, idx) => (
                      <button
                        key={spot.id}
                        type="button"
                        onClick={() => setActiveSpotlightIdx(idx)}
                        className={`px-2 py-1.5 rounded-xl text-[10px] font-bold truncate border transition ${
                          activeSpotlightIdx === idx
                            ? 'bg-[#234B24] text-white border-[#234B24]'
                            : 'bg-[#F6F3EC] text-[#4A5248] border-[#234B24]/10 hover:border-[#234B24]/30'
                        }`}
                      >
                        {spot.name.split(' ')[0]} {spot.name.split(' ')[1] || ''}
                      </button>
                    ))}
                  </div>

                  <button
                    type="button"
                    onClick={onNavigateToLogin}
                    className="w-full py-3 rounded-full bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-extrabold shadow-sm transition-colors flex items-center justify-center gap-2"
                  >
                    <LogIn className="w-3.5 h-3.5" />
                    <span>Masuk Portal Admin WISGO</span>
                  </button>
                </div>
              </div>
            </div>
          </div>
        </div>
      </section>

      {/* 3. SHOWCASE APLIKASI WISATAWAN (PROMOSI APLIKASI ANDROID / iOS) */}
      <section id="aplikasi" className="py-16 sm:py-20 bg-white/60 border-y border-[#234B24]/8">
        <div className="max-w-6xl mx-auto px-4 sm:px-6">
          <div className="max-w-2xl mx-auto text-center space-y-3 mb-12">
            <span className="text-[11px] font-extrabold tracking-widest uppercase text-[#B5892B] block">
              Aplikasi Wisatawan WISGO
            </span>
            <h2 className="font-serif text-3xl sm:text-4xl font-bold tracking-tight text-[#1E3B1F]">
              Teman Perjalanan Lengkap di Genggaman Wisatawan
            </h2>
            <p className="text-xs sm:text-sm text-[#5A655A] leading-relaxed">
              Dirancang untuk kebutuhan nyata wisatawan di berbagai daerah Nusantara — tetap siap
              dipakai saat sinyal melemah di pegunungan, lengkap dengan budaya lokal dan siaga darurat.
            </p>
          </div>

          <div className="grid grid-cols-1 lg:grid-cols-12 gap-10 items-center">
            {/* Kiri: Pratinjau Layar Aplikasi Mobile WISGO (1:1 dengan Flutter Mobile) */}
            <div className="lg:col-span-5 flex flex-col items-center">
              <MobileAppMockup
                activeScreen={activeAppScreen}
                onChangeScreen={setActiveAppScreen}
                destinationCount={destinations.length || 28}
              />
            </div>

            {/* Kanan: 6 Keunggulan Aplikasi Wisatawan + CTA Download */}
            <div className="lg:col-span-7 space-y-6">
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                {APP_HIGHLIGHTS.map((item) => {
                  const IconComp = item.icon;
                  const isActiveCard = item.matchScreens.includes(activeAppScreen);
                  return (
                    <button
                      key={item.title}
                      type="button"
                      onClick={() => setActiveAppScreen(item.targetScreen)}
                      className={`text-left p-4 rounded-2xl border transition-[background-color,border-color,box-shadow] space-y-2 ${
                        isActiveCard
                          ? 'bg-[#EEF4EE]/60 border-[#234B24] shadow-[0_8px_24px_rgba(35,75,36,0.12)] ring-1 ring-[#234B24]/20'
                          : 'bg-white border-[#234B24]/8 shadow-[0_4px_18px_rgba(35,75,36,0.04)] hover:border-[#234B24]/35 hover:-translate-y-0.5'
                      }`}
                    >
                      <div className="flex items-center justify-between gap-2">
                        <div
                          className={`w-9 h-9 rounded-xl flex items-center justify-center transition ${
                            isActiveCard
                              ? 'bg-[#234B24] text-white'
                              : 'bg-[#EEF4EE] text-[#234B24]'
                          }`}
                        >
                          <IconComp className="w-4 h-4" />
                        </div>
                        <span
                          className={`px-2 py-0.5 rounded-full text-[9.5px] font-extrabold transition ${
                            isActiveCard
                              ? 'bg-[#234B24] text-white'
                              : 'bg-[#F6F3EC] text-[#5A655A]'
                          }`}
                        >
                          {isActiveCard ? 'Ditampilkan' : 'Lihat Layar →'}
                        </span>
                      </div>
                      <h3 className="text-xs sm:text-sm font-extrabold text-[#1E3B1F]">
                        {item.title}
                      </h3>
                      <p className="text-[11px] sm:text-xs text-[#5A655A] leading-relaxed">
                        {item.desc}
                      </p>
                    </button>
                  );
                })}
              </div>

              {/* Kartu Unduh Aplikasi */}
              <div className="p-5 rounded-3xl bg-[#234B24] text-white flex flex-col sm:flex-row sm:items-center justify-between gap-4 shadow-[0_12px_32px_rgba(35,75,36,0.16)]">
                <div className="space-y-1">
                  <div className="inline-flex items-center gap-1.5 text-[10px] font-extrabold uppercase tracking-wider text-[#A7F3D0]">
                    <CheckCircle2 className="w-3.5 h-3.5" />
                    <span>Gratis untuk Wisatawan Nusantara &amp; Mancanegara</span>
                  </div>
                  <div className="text-base font-extrabold">
                    Siap Mencoba Aplikasi Wisatawan WISGO?
                  </div>
                  <p className="text-[11px] text-white/80">
                    Tersedia untuk perangkat Android (APK rilis resmi) dan persiapan rilis iOS.
                  </p>
                </div>
                <div className="flex flex-wrap items-center gap-2 shrink-0">
                  <button
                    type="button"
                    onClick={() =>
                      setDownloadNotice(
                        'Paket rilis Android WISGO tersedia melalui kanal distribusi resmi tim WISGO & mitra Dinas Pariwisata.'
                      )
                    }
                    className="px-4 py-2.5 rounded-full bg-white hover:bg-[#F6F3EC] text-[#234B24] text-xs font-extrabold inline-flex items-center gap-1.5 shadow-sm transition"
                  >
                    <Download className="w-3.5 h-3.5" />
                    <span>Unduh Android</span>
                  </button>
                </div>
              </div>

              {downloadNotice && (
                <div className="p-3.5 rounded-2xl bg-[#EEF4EE] border border-[#234B24]/20 text-xs text-[#1E3B1F] flex items-center justify-between gap-3">
                  <span>{downloadNotice}</span>
                  <button
                    type="button"
                    onClick={() => setDownloadNotice('')}
                    className="text-[11px] font-extrabold text-[#234B24] underline shrink-0"
                  >
                    Tutup
                  </button>
                </div>
              )}
            </div>
          </div>
        </div>
      </section>

      {/* 4. GALERI DESTINASI PILIHAN & 7 KATEGORI WISATA */}
      <section id="destinasi" className="py-16 sm:py-20">
        <div className="max-w-6xl mx-auto px-4 sm:px-6 space-y-10">
          <div className="max-w-2xl mx-auto text-center space-y-3">
            <span className="text-[11px] font-extrabold tracking-widest uppercase text-[#B5892B] block">
              Eksplorasi Destinasi Pilihan
            </span>
            <h2 className="font-serif text-3xl sm:text-4xl font-bold tracking-tight text-[#1E3B1F]">
              7 Kategori Wisata, Dari Puncak Gunung Hingga Desa Budaya
            </h2>
            <p className="text-xs sm:text-sm text-[#5A655A] leading-relaxed">
              Setiap destinasi dikurasi bersama indikator medan lapangan yang jujur agar wisatawan
              selalu siap sebelum melangkah.
            </p>
          </div>

          {/* 7 Kategori Chip */}
          <div className="flex flex-wrap items-center justify-center gap-2.5">
            {SHOWCASE_CATEGORIES.map((cat) => (
              <div
                key={cat.name}
                className="inline-flex items-center gap-2 px-4 py-2 rounded-full bg-white border border-[#234B24]/10 shadow-xs text-xs font-bold text-[#1E3B1F]"
              >
                <img src={cat.icon} alt="" className="w-4 h-4 object-contain shrink-0" />
                <span>{cat.name}</span>
              </div>
            ))}
          </div>

          {/* 4 Kartu Foto Asli Sumbar */}
          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-5">
            {FEATURED_GALLERY.map((spot) => (
              <div
                key={spot.name}
                className="group bg-white rounded-3xl overflow-hidden border border-[#234B24]/10 shadow-[0_8px_28px_rgba(35,75,36,0.06)] hover:shadow-[0_14px_36px_rgba(35,75,36,0.12)] transition-shadow"
              >
                <div className="relative h-48 overflow-hidden">
                  <img
                    src={spot.image}
                    alt={spot.name}
                    className="w-full h-full object-cover group-hover:scale-105 transition-transform duration-500"
                  />
                  <div className="absolute inset-0 bg-gradient-to-t from-[#163017]/80 via-transparent to-transparent" />
                  <span className="absolute top-3 left-3 px-2.5 py-0.5 rounded-full bg-white/95 text-[#234B24] text-[10px] font-extrabold shadow-xs">
                    {spot.category}
                  </span>
                  <div className="absolute bottom-3 left-3.5 right-3.5 text-white">
                    <div className="text-sm font-extrabold leading-tight">{spot.name}</div>
                    <div className="text-[10px] text-white/85 flex items-center gap-1 mt-0.5">
                      <MapPin className="w-3 h-3 text-[#A7F3D0]" />
                      <span>{spot.region}</span>
                    </div>
                  </div>
                </div>
                <div className="px-4 py-3 flex items-center justify-between text-[11px] font-bold text-[#234B24]">
                  <span>{spot.tag}</span>
                  <Sparkles className="w-3.5 h-3.5 text-[#B5892B] shrink-0" />
                </div>
              </div>
            ))}
          </div>
        </div>
      </section>

      {/* 5. FITUR INTI EKOSISTEM WISGO (Grid 3x2) */}
      <section id="tentang" className="py-14 sm:py-16">
        <div className="max-w-6xl mx-auto px-4 sm:px-6">
          <div className="max-w-2xl mx-auto text-center space-y-3 mb-12">
            <span className="text-[11px] font-extrabold tracking-widest uppercase text-[#B5892B] block">
              Ekosistem Terintegrasi
            </span>
            <h2 className="font-serif text-3xl sm:text-4xl font-bold tracking-tight text-[#1E3B1F]">
              Apa yang Bisa Dilakukan di WISGO?
            </h2>
            <p className="text-xs sm:text-sm text-[#5A655A] leading-relaxed">
              WISGO menyatukan pengalaman wisatawan di lapangan dan pengawasan Dinas Pariwisata
              dalam satu platform digital yang transparan, aman, dan real-time.
            </p>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-6">
            {CORE_FEATURES.map((feature) => (
              <div
                key={feature.title}
                className="bg-white rounded-2xl p-7 border border-[#234B24]/8 shadow-[0_6px_24px_rgba(35,75,36,0.05)] hover:shadow-[0_12px_32px_rgba(35,75,36,0.09)] transition-shadow space-y-4"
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

      {/* 6. SOROTAN LAYANAN: TRIP GO TERVERIFIKASI (3 Pilar) */}
      <section id="trip-go" className="py-14 sm:py-16">
        <div className="max-w-6xl mx-auto px-4 sm:px-6 space-y-8">
          <div className="max-w-2xl mx-auto text-center space-y-2.5">
            <span className="text-[11px] font-extrabold tracking-widest uppercase text-[#B5892B] block">
              Layanan Open Trip Resmi
            </span>
            <h2 className="font-serif text-2xl sm:text-3xl font-bold text-[#1E3B1F]">
              Trip Go Aman dengan KYC, Escrow &amp; Kontak Darurat
            </h2>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-3 gap-6">
            <div className="bg-white rounded-2xl p-7 border border-[#234B24]/8 shadow-[0_6px_24px_rgba(35,75,36,0.05)] space-y-4">
              <div className="flex items-center gap-3">
                <div className="w-10 h-10 rounded-xl bg-[#EEF4EE] text-[#234B24] flex items-center justify-center shrink-0">
                  <ShieldCheck className="w-5 h-5" />
                </div>
                <div>
                  <h3 className="text-sm font-extrabold text-[#1E3B1F]">
                    Verifikasi KYC &amp; Dana Escrow
                  </h3>
                  <span className="text-[11px] text-[#5A655A]">
                    Penyelenggara resmi tervalidasi
                  </span>
                </div>
              </div>
              <p className="text-xs text-[#4A5248] leading-relaxed">
                Setiap penyelenggara Open Trip melewati pemeriksaan e-KTP, SK Pokdarwis, dan
                sertifikat pemandu. Dana peserta ditahan aman di rekening Escrow WISGO hingga
                perjalanan terlaksana.
              </p>
            </div>

            <div className="bg-white rounded-2xl p-7 border border-[#234B24]/8 shadow-[0_6px_24px_rgba(35,75,36,0.05)] space-y-4">
              <div className="flex items-center gap-3">
                <div className="w-10 h-10 rounded-xl bg-[#F8F3E6] text-[#B5892B] flex items-center justify-center shrink-0">
                  <Ticket className="w-5 h-5" />
                </div>
                <div>
                  <h3 className="text-sm font-extrabold text-[#1E3B1F]">
                    e-Tiket &amp; Grup Chat In-App
                  </h3>
                  <span className="text-[11px] text-[#5A655A]">
                    Koordinasi 100% dalam aplikasi
                  </span>
                </div>
              </div>
              <p className="text-xs text-[#4A5248] leading-relaxed">
                Peserta yang melunasi pembayaran otomatis menerima e-Tiket digital berkode unik,
                daftar barang bawaan otomatis, serta akses Grup Chat In-App bersama penyelenggara.
              </p>
            </div>

            <div className="bg-white rounded-2xl p-7 border border-[#234B24]/8 shadow-[0_6px_24px_rgba(35,75,36,0.05)] space-y-4">
              <div className="flex items-center gap-3">
                <div className="w-10 h-10 rounded-xl bg-[#FBF0EC] text-[#D95637] flex items-center justify-center shrink-0">
                  <PhoneCall className="w-5 h-5" />
                </div>
                <div>
                  <h3 className="text-sm font-extrabold text-[#1E3B1F]">
                    Kontak Darurat &amp; Roster Aman
                  </h3>
                  <span className="text-[11px] text-[#5A655A]">
                    Keselamatan rombongan terjaga
                  </span>
                </div>
              </div>
              <p className="text-xs text-[#4A5248] leading-relaxed">
                Kontak darurat keluarga dan catatan khusus (seperti alergi/medis) setiap peserta
                tercatat rapi di daftar rombongan untuk kebutuhan keselamatan di lapangan.
              </p>
            </div>
          </div>
        </div>
      </section>

      {/* 7. PANDUAN PENGGUNAAN WISGO */}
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
              Alur ringkas untuk wisatawan di lapangan dan admin pengelola pariwisata di berbagai daerah.
            </p>
          </div>

          <div className="flex justify-center mb-8">
            <div className="inline-flex p-1 rounded-full bg-white border border-[#234B24]/10 shadow-sm">
              <button
                type="button"
                onClick={() => setGuideTab('wisatawan')}
                className={`px-5 py-2 rounded-full text-xs font-bold transition-colors ${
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
                className={`px-5 py-2 rounded-full text-xs font-bold transition-colors ${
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

      {/* 8. FAQ ACCORDION */}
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
                  className="bg-white rounded-2xl border border-[#234B24]/8 shadow-[0_4px_16px_rgba(35,75,36,0.04)] overflow-hidden transition-shadow"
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

      {/* 9. DARK FOREST GREEN CTA BANNER + FOOTER */}
      <section className="pt-6 pb-12 sm:pb-16">
        <div className="max-w-5xl mx-auto px-4 sm:px-6">
          <div className="rounded-3xl bg-gradient-to-r from-[#1A381B] via-[#234B24] to-[#2B592C] text-white px-6 py-12 sm:px-12 sm:py-14 text-center space-y-4 shadow-[0_14px_36px_rgba(35,75,36,0.18)]">
            <span className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full bg-white/10 text-[#A7F3D0] text-[10px] font-extrabold uppercase tracking-wider">
              <Sparkles className="w-3 h-3" />
              <span>Wisatawan &amp; Pengelola Pariwisata</span>
            </span>
            <h2 className="font-serif text-2xl sm:text-3xl font-bold tracking-tight text-white">
              Mulai Petualangan &amp; Kelola Wisata Cerdas Bersama WISGO
            </h2>
            <p className="text-xs sm:text-sm text-white/80 max-w-xl mx-auto leading-relaxed">
              Jelajahi destinasi Nusantara lewat Aplikasi WISGO atau masuk ke Portal Command
              Center untuk mengelola direktori, Trip Go, Challenge GPS, dan tanggap darurat SOS.
            </p>
            <div className="pt-2 flex flex-wrap items-center justify-center gap-3">
              <a
                href="#aplikasi"
                onClick={(e) => {
                  e.preventDefault();
                  scrollToSection('aplikasi');
                }}
                className="px-6 py-3 rounded-full bg-[#F26B4B] hover:bg-[#D95637] text-white text-xs font-extrabold shadow-sm transition-colors inline-flex items-center gap-2"
              >
                <Smartphone className="w-3.5 h-3.5" aria-hidden="true" />
                <span>Coba Aplikasi Wisatawan</span>
              </a>
              <button
                type="button"
                onClick={onNavigateToLogin}
                className="px-6 py-3 rounded-full bg-white hover:bg-[#F6F3EC] text-[#234B24] text-xs font-extrabold shadow-sm transition-colors inline-flex items-center gap-2"
              >
                <LogIn className="w-3.5 h-3.5" aria-hidden="true" />
                <span>Masuk Portal Admin</span>
              </button>
            </div>
          </div>

          <footer className="mt-10 pt-6 border-t border-[#234B24]/10 flex flex-col sm:flex-row items-center justify-between gap-4 text-[11px] text-[#5A655A]">
            <div className="flex items-center gap-2">
              <img
                src="/assets/synced/logo_icon.png"
                alt="Logo Resmi WISGO"
                width={20}
                height={20}
                className="w-5 h-5 object-contain"
                onError={(e) => {
                  (e.target as HTMLImageElement).src = '/logo_icon.png';
                }}
              />
              <span className="font-semibold text-[#234B24]">
                WISGO · Ekosistem Wisata Cerdas Nusantara
              </span>
            </div>

            <div className="flex flex-wrap items-center justify-center gap-5 font-semibold">
              <button
                type="button"
                onClick={() => scrollToSection('aplikasi')}
                className="hover:text-[#234B24] transition-colors"
              >
                Aplikasi WISGO
              </button>
              <button
                type="button"
                onClick={() => scrollToSection('destinasi')}
                className="hover:text-[#234B24] transition-colors"
              >
                Destinasi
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
        className="fixed bottom-5 right-5 z-30 w-10 h-10 rounded-full bg-[#234B24] hover:bg-[#1B3B1C] text-white shadow-lg flex items-center justify-center transition-colors"
      >
        <ArrowUp className="w-4 h-4" aria-hidden="true" />
      </button>
    </div>
  );
};
