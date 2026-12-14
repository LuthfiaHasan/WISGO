import React, { useState } from 'react';
import {
  Home,
  Users,
  QrCode,
  Map as MapIcon,
  UserCircle2,
  Bell,
  Search,
  ArrowUpDown,
  Star,
  Calendar,
  MapPin,
  CheckCircle2,
  MessageCircle,
  CloudSun,
  Compass,
  HelpCircle,
  Zap,
  Share2,
  Edit3,
  Award,
  Volume2,
  PhoneCall,
  Flashlight,
  Siren,
  ChevronLeft,
  ShieldAlert,
  Camera,
  Navigation,
  Sparkles,
  WifiOff,
  ExternalLink,
  BookOpen,
  Ticket,
  Play,
  Square,
  PlusCircle,
  Radio,
} from 'lucide-react';

export type MobilePreviewScreen =
  | 'beranda'
  | 'tripgo'
  | 'checkin'
  | 'peta'
  | 'profil'
  | 'share'
  | 'kamus'
  | 'sos'
  | 'usul';

interface MobileAppMockupProps {
  activeScreen: MobilePreviewScreen;
  onChangeScreen: (screen: MobilePreviewScreen) => void;
  destinationCount?: number;
}

const NAV_TABS: Array<{
  id: 'beranda' | 'tripgo' | 'checkin' | 'peta' | 'profil';
  label: string;
  icon: React.ComponentType<{ className?: string }>;
}> = [
  { id: 'beranda', label: 'Beranda', icon: Home },
  { id: 'tripgo', label: 'Trip Go', icon: Users },
  { id: 'checkin', label: 'Check-In', icon: QrCode },
  { id: 'peta', label: 'Peta', icon: MapIcon },
  { id: 'profil', label: 'Profil', icon: UserCircle2 },
];

const SHARE_PRESET_PHOTOS = [
  { label: 'Pagaruyung', src: '/assets/scenery/activity_pagaruyung.jpg' },
  { label: 'Lembah Anai', src: '/assets/scenery/activity_lembah_anai.jpg' },
  { label: 'Kelok 9', src: '/assets/scenery/activity_kelok9.jpg' },
  { label: 'Pariangan', src: '/assets/scenery/activity_pariangan.jpg' },
];

const KAMUS_PHRASES = [
  {
    id: 'p1',
    phrase: 'Bara haragonyo ko, Uni?',
    phonetic: 'Ba-ra ha-ra-go-nyo ko, U-ni?',
    meaning: 'Berapa harganya ini, Kak?',
    note: 'Kato Mandata · Sopan',
  },
  {
    id: 'p2',
    phrase: 'Tarimo kasih banyak, Da',
    phonetic: 'Ta-ri-mo ka-sih ba-nyak, Da',
    meaning: 'Terima kasih banyak, Bang',
    note: 'Sapaan Harian',
  },
  {
    id: 'p3',
    phrase: 'Permisi, ambo nak lewat',
    phonetic: 'Per-mi-si, am-bo nak le-wat',
    meaning: 'Permisi, saya ingin lewat',
    note: 'Etika Adat Lokal',
  },
];

function getActiveNavIndex(screen: MobilePreviewScreen): number {
  switch (screen) {
    case 'tripgo':
      return 1;
    case 'checkin':
      return 2;
    case 'peta':
      return 3;
    case 'profil':
    case 'share':
      return 4;
    case 'beranda':
    case 'kamus':
    case 'sos':
    case 'usul':
    default:
      return 0;
  }
}

export const MobileAppMockup: React.FC<MobileAppMockupProps> = ({
  activeScreen,
  onChangeScreen,
  destinationCount = 28,
}) => {
  const [heroSlide, setHeroSlide] = useState<0 | 1>(0);
  const [profileSubTab, setProfileSubTab] = useState<'penjelajah' | 'kontributor' | 'tiket'>(
    'penjelajah'
  );
  const [shareMode, setShareMode] = useState<'penjelajah' | 'kontributor'>('penjelajah');
  const [sharePresetIdx, setSharePresetIdx] = useState<number>(0);
  const [playingPhraseId, setPlayingPhraseId] = useState<string | null>(null);
  const [sosToolActive, setSosToolActive] = useState<'sirine' | 'morse' | null>(null);
  const [petaFilter, setPetaFilter] = useState<string>('Semua');

  const activeNavIdx = getActiveNavIndex(activeScreen);
  const notchCenterX = 30 + activeNavIdx * 60; // viewBox width 300 => 5 slots of 60px (30, 90, 150, 210, 270)
  const activeTabItem = NAV_TABS[activeNavIdx];
  const ActiveNavIcon = activeTabItem.icon;

  // Concave curved notch SVG path matching Flutter _CurvedNotchBarPainter
  const buildNotchPath = (cx: number) => {
    const r = 18;
    const w = 300;
    const h = 58;
    const topY = 10;
    const dip = 32;
    const leftEdge = Math.max(r + 2, cx - 34);
    const rightEdge = Math.min(w - r - 2, cx + 34);
    return [
      `M ${r},${topY}`,
      `L ${leftEdge},${topY}`,
      `C ${leftEdge + 12},${topY} ${cx - 18},${dip} ${cx},${dip}`,
      `C ${cx + 18},${dip} ${rightEdge - 12},${topY} ${rightEdge},${topY}`,
      `L ${w - r},${topY}`,
      `Q ${w},${topY} ${w},${topY + r}`,
      `L ${w},${h - r}`,
      `Q ${w},${h} ${w - r},${h}`,
      `L ${r},${h}`,
      `Q 0,${h} 0,${h - r}`,
      `L 0,${topY + r}`,
      `Q 0,${topY} ${r},${topY}`,
      'Z',
    ].join(' ');
  };

  return (
    <div className="w-full max-w-[332px] mx-auto select-none">
      {/* Smartphone Outer Chassis */}
      <div className="rounded-[40px] bg-[#141A15] p-[10px] shadow-[0_28px_64px_rgba(20,38,24,0.28)] border-[3px] border-[#2A332B]">
        {/* Phone Screen Viewport (Exact Flutter AppColors.cream #FAF3E6) */}
        <div className="relative rounded-[31px] bg-[#FAF3E6] overflow-hidden h-[572px] flex flex-col text-[#142618]">
          {/* iOS/Android Status Bar + Dynamic Island */}
          <div className="h-7 px-5 bg-[#FAF3E6] flex items-center justify-between text-[10px] font-bold text-[#142618] shrink-0">
            <span>09:41</span>
            <div className="w-20 h-4 rounded-full bg-[#141A15]" />
            <div className="flex items-center gap-1 text-[9px] font-extrabold text-[#193D22]">
              <span>5G</span>
              <span className="inline-block w-4 h-2 rounded-[3px] border border-[#193D22] p-[1px]">
                <span className="block w-full h-full bg-[#193D22] rounded-[1px]" />
              </span>
            </div>
          </div>

          {/* Scrollable App Screen Body */}
          <div className="flex-1 overflow-y-auto overscroll-contain overflow-x-hidden pb-[74px] [scrollbar-width:none] [&::-webkit-scrollbar]:hidden">
            {/* ==================== TAB 0: BERANDA ==================== */}
            {activeScreen === 'beranda' && (
              <div>
                {/* Pinned Frosted Header (Exact saved_places_screen.dart L3396) */}
                <div className="sticky top-0 z-10 px-3.5 py-2.5 bg-[#FAF3E6]/92 backdrop-blur-md border-b border-[#E5DEC9]/80 flex items-center justify-between gap-2">
                  <div className="flex items-center gap-2 min-w-0">
                    <img
                      src="/assets/synced/logo_primary.png"
                      alt="WISGO"
                      className="w-8 h-8 object-contain shrink-0"
                    />
                    <div className="min-w-0">
                      <div className="text-[13px] font-extrabold text-[#142618] leading-tight truncate">
                        Jelajah Wisata
                      </div>
                      <div className="flex items-center gap-1 mt-0.5">
                        <span className="w-1.5 h-1.5 rounded-full bg-[#15803D]" />
                        <span className="text-[9.5px] font-semibold text-[#5A6B5D] truncate">
                          Online • {destinationCount} Destinasi
                        </span>
                      </div>
                    </div>
                  </div>
                  <div className="flex items-center gap-1.5 shrink-0">
                    <button
                      type="button"
                      onClick={() => onChangeScreen('sos')}
                      title="Darurat SOS & Info Bencana"
                      className="px-2 py-1 rounded-full bg-[#FEE2E2] border border-[#DC2626]/30 text-[#DC2626] text-[9px] font-black tracking-tight flex items-center gap-0.5 hover:bg-[#FECACA] transition"
                    >
                      <ShieldAlert className="w-3 h-3" />
                      <span>SOS</span>
                    </button>
                    <div className="relative w-7 h-7 rounded-full bg-white border border-[#E5DEC9] flex items-center justify-center">
                      <Bell className="w-3.5 h-3.5 text-[#142618]" />
                      <span className="absolute -top-1 -right-1 w-3.5 h-3.5 rounded-full bg-[#DC2626] text-white text-[8px] font-extrabold flex items-center justify-center border border-white">
                        2
                      </span>
                    </div>
                  </div>
                </div>

                <div className="px-3.5 pt-2.5 space-y-3">
                  {/* Search Bar + Urutkan (1 Baris Rapi) */}
                  <div className="flex items-center gap-1.5">
                    <div className="flex-1 h-8 px-2.5 rounded-xl bg-white border border-[#E5DEC9] flex items-center gap-1.5 shadow-[0_2px_6px_rgba(20,38,24,0.03)]">
                      <Search className="w-3.5 h-3.5 text-[#5A6B5D] shrink-0" />
                      <span className="text-[10px] text-[#5A6B5D]/80 truncate">
                        Cari destinasi, daerah, fasilitas...
                      </span>
                    </div>
                    <div className="h-8 px-2.5 rounded-xl bg-white border border-[#E5DEC9] flex items-center gap-1 text-[10px] font-extrabold text-[#142618] shrink-0">
                      <ArrowUpDown className="w-3 h-3 text-[#193D22]" />
                      <span>Urutkan</span>
                    </div>
                  </div>

                  {/* Hero Landmark Slider */}
                  <div className="relative h-[132px] rounded-2xl overflow-hidden shadow-sm border border-[#E5DEC9]">
                    <img
                      src={
                        heroSlide === 0
                          ? '/assets/scenery/harau.jpg'
                          : '/assets/scenery/pagaruyung.jpg'
                      }
                      alt="Hero Destinasi WISGO"
                      className="w-full h-full object-cover"
                    />
                    <div className="absolute inset-0 bg-gradient-to-t from-[#142618]/85 via-[#142618]/20 to-transparent" />
                    <div className="absolute top-2 left-2.5 right-2.5 flex items-center justify-between">
                      <span className="px-2 py-0.5 rounded-full bg-[#E65F2B] text-white text-[8.5px] font-extrabold shadow-xs">
                        Tur 360° Tersedia
                      </span>
                      <span className="px-1.5 py-0.5 rounded-full bg-black/45 backdrop-blur-sm text-white text-[8.5px] font-bold flex items-center gap-0.5">
                        <Star className="w-2.5 h-2.5 text-[#FBBF24] fill-[#FBBF24]" />
                        <span>{heroSlide === 0 ? '4.9' : '4.8'}</span>
                      </span>
                    </div>
                    <div className="absolute bottom-2.5 left-3 right-3 text-white flex items-end justify-between gap-2">
                      <div>
                        <div className="text-[12px] font-extrabold leading-tight">
                          {heroSlide === 0 ? 'Lembah Harau' : 'Istano Basa Pagaruyung'}
                        </div>
                        <div className="text-[9px] text-white/85 flex items-center gap-1 mt-0.5">
                          <MapPin className="w-2.5 h-2.5 text-[#E5C07B]" />
                          <span>
                            {heroSlide === 0
                              ? 'Alam & Geopark · 4G Kuat'
                              : 'Budaya & Nagari · Audio Lokal'}
                          </span>
                        </div>
                      </div>
                      <button
                        type="button"
                        onClick={() => setHeroSlide(heroSlide === 0 ? 1 : 0)}
                        className="px-2 py-1 rounded-full bg-white/20 hover:bg-white/30 backdrop-blur-sm text-[8.5px] font-bold text-white border border-white/25 shrink-0"
                      >
                        Geser →
                      </button>
                    </div>
                  </div>

                  {/* Kategori Layanan (Exact 5 Custom 3D Icons from _buildServiceCategoryGrid) */}
                  <div className="space-y-2">
                    <div className="flex items-center justify-between">
                      <span className="text-[11.5px] font-extrabold text-[#142618]">
                        Kategori Layanan
                      </span>
                      <span className="text-[9.5px] font-semibold text-[#5A6B5D]">9 Layanan</span>
                    </div>
                    <div className="grid grid-cols-5 gap-1.5">
                      {[
                        {
                          label: 'Wisata',
                          img: '/assets/icons/ikon-kategori/cat_wisata.png',
                          target: 'peta' as MobilePreviewScreen,
                        },
                        {
                          label: 'Trip Go',
                          img: '/assets/icons/ikon-kategori/cat_tripgo.png',
                          target: 'tripgo' as MobilePreviewScreen,
                        },
                        {
                          label: 'Kamus',
                          img: '/assets/icons/ikon-kategori/cat_kamus.png',
                          target: 'kamus' as MobilePreviewScreen,
                        },
                        {
                          label: 'Tur 360°',
                          img: '/assets/icons/ikon-kategori/cat_tur360.png',
                          target: 'beranda' as MobilePreviewScreen,
                        },
                        {
                          label: 'Usul',
                          img: '/assets/icons/ikon-kategori/cat_usul.png',
                          target: 'usul' as MobilePreviewScreen,
                        },
                      ].map((svc) => (
                        <button
                          key={svc.label}
                          type="button"
                          onClick={() => onChangeScreen(svc.target)}
                          className="flex flex-col items-center gap-1 group"
                        >
                          <div className="w-11 h-11 rounded-[14px] bg-white/90 border border-[#E5DEC9] shadow-[0_2px_8px_rgba(20,38,24,0.04)] flex items-center justify-center group-hover:border-[#193D22]/40 transition">
                            <img src={svc.img} alt={svc.label} className="w-7 h-7 object-contain" />
                          </div>
                          <span className="text-[9px] font-bold text-[#142618] leading-tight truncate max-w-full">
                            {svc.label}
                          </span>
                        </button>
                      ))}
                    </div>
                  </div>

                  {/* Rekomendasi Terdekat (2 Kartu Sejajar) */}
                  <div className="space-y-1.5">
                    <div className="flex items-center justify-between">
                      <span className="text-[11.5px] font-extrabold text-[#142618]">
                        Rekomendasi Terdekat
                      </span>
                      <span className="text-[9.5px] font-bold text-[#193D22]">Lihat Semua</span>
                    </div>
                    <div className="grid grid-cols-2 gap-2">
                      {[
                        {
                          title: 'Air Terjun Lembah Anai',
                          meta: '12 km · Mobil OK',
                          img: '/assets/scenery/activity_lembah_anai.jpg',
                        },
                        {
                          title: 'Nagari Pariangan',
                          meta: '18 km · 4G Kuat',
                          img: '/assets/scenery/activity_pariangan.jpg',
                        },
                      ].map((rec) => (
                        <div
                          key={rec.title}
                          className="rounded-xl bg-white border border-[#E5DEC9] overflow-hidden shadow-[0_2px_6px_rgba(20,38,24,0.03)]"
                        >
                          <img src={rec.img} alt={rec.title} className="w-full h-16 object-cover" />
                          <div className="p-2">
                            <div className="text-[10px] font-extrabold text-[#142618] truncate">
                              {rec.title}
                            </div>
                            <div className="text-[8.5px] font-semibold text-[#5A6B5D] truncate mt-0.5">
                              {rec.meta}
                            </div>
                          </div>
                        </div>
                      ))}
                    </div>
                  </div>
                </div>
              </div>
            )}

            {/* ==================== TAB 1: TRIP GO ==================== */}
            {activeScreen === 'tripgo' && (
              <div>
                {/* Header Trip Go (Exact saved_places_screen.dart L4122) */}
                <div className="px-3.5 pt-2.5 pb-2.5 bg-[#FAF3E6] border-b border-[#E5DEC9]">
                  <div className="flex items-center justify-between gap-2">
                    <span className="text-[17px] font-extrabold text-[#142618] tracking-tight">
                      Trip Go
                    </span>
                    <div className="flex items-center gap-1.5">
                      <span className="px-2 py-1 rounded-full bg-white border border-[#D5E2D7] text-[9px] font-bold text-[#193D22] inline-flex items-center gap-1">
                        <BookOpen className="w-2.5 h-2.5" />
                        Panduan
                      </span>
                      <span className="px-2 py-1 rounded-full bg-[#DFECE2] border border-[#D5E2D7] text-[9px] font-extrabold text-[#193D22] inline-flex items-center gap-1">
                        <Users className="w-2.5 h-2.5" />4 Aktif
                      </span>
                    </div>
                  </div>
                  <p className="text-[9.5px] text-[#5A6B5D] leading-snug mt-1">
                    Jelajahi destinasi impian bareng teman baru &amp; pemandu lokal berlisensi — aman
                    &amp; terarah.
                  </p>
                </div>

                <div className="px-3.5 pt-2.5 space-y-2.5">
                  {/* Search Trip Go */}
                  <div className="h-8 px-2.5 rounded-xl bg-white border border-[#E5DEC9] flex items-center gap-1.5">
                    <Search className="w-3.5 h-3.5 text-[#193D22]" />
                    <span className="text-[9.5px] text-[#5A6B5D]">
                      Cari Trip Go, destinasi, atau pemandu...
                    </span>
                  </div>

                  {/* Filter Chips */}
                  <div className="flex items-center gap-1.5 overflow-x-auto [scrollbar-width:none]">
                    {['Semua', 'Alam & Geopark', 'Budaya', 'Bahari'].map((cat, i) => (
                      <span
                        key={cat}
                        className={`px-2.5 py-1 rounded-full text-[9px] font-bold shrink-0 border ${
                          i === 0
                            ? 'bg-[#193D22] text-white border-[#193D22]'
                            : 'bg-white text-[#193D22] border-[#D5E2D7]'
                        }`}
                      >
                        {cat}
                      </span>
                    ))}
                  </div>

                  {/* Authentic OpenTripCard (open_trip_card.dart) */}
                  <div className="rounded-2xl bg-white border border-[#E5DEC9] overflow-hidden shadow-[0_4px_14px_rgba(20,38,24,0.05)]">
                    <div className="relative h-24">
                      <img
                        src="/assets/scenery/harau.jpg"
                        alt="Open Trip Lembah Harau"
                        className="w-full h-full object-cover"
                      />
                      <div className="absolute inset-0 bg-gradient-to-t from-black/60 via-transparent to-black/20" />
                      <div className="absolute top-2 left-2 right-2 flex items-center justify-between">
                        <span className="px-2 py-0.5 rounded-full bg-[#15803D] text-white text-[8.5px] font-extrabold">
                          Escrow Aktif
                        </span>
                        <span className="px-2 py-0.5 rounded-full bg-white/90 text-[#142618] text-[8.5px] font-extrabold">
                          Sisa 3 Kursi
                        </span>
                      </div>
                    </div>

                    <div className="p-3 space-y-2">
                      <div className="text-[12px] font-extrabold text-[#142618] leading-snug">
                        Eksplorasi Lembah Harau &amp; Kelok 9
                      </div>

                      <div className="space-y-1 text-[9.5px] text-[#5A6B5D] font-semibold">
                        <div className="flex items-center gap-1.5">
                          <Calendar className="w-3 h-3 shrink-0" />
                          <span>Sabtu, 19 Des 2026 • 07:00 WIB</span>
                        </div>
                        <div className="flex items-center justify-between gap-1 text-[#142618]">
                          <span className="flex items-center gap-1.5 truncate">
                            <MapPin className="w-3 h-3 text-[#2F663E] shrink-0" />
                            <span className="truncate">Titik Kumpul: Parkiran Utama</span>
                          </span>
                          <span className="text-[9px] font-extrabold text-[#193D22] shrink-0">
                            Peta ↗
                          </span>
                        </div>
                        <div className="flex items-center justify-between gap-1 text-[#142618]">
                          <span className="flex items-center gap-1.5 truncate font-bold">
                            <CheckCircle2 className="w-3 h-3 text-[#15803D] shrink-0" />
                            <span>Pokdarwis Harau (KYC)</span>
                          </span>
                          <span className="inline-flex items-center gap-0.5 font-extrabold">
                            <Star className="w-3 h-3 text-[#D97706] fill-[#D97706]" />
                            4.9
                          </span>
                        </div>
                      </div>

                      {/* Bilah Pintasan Fitur: Chat · Cuaca · Ulasan · 360° */}
                      <div className="grid grid-cols-4 gap-1 p-1 rounded-lg bg-[#F3EBDC] border border-[#E5DEC9] text-[8.5px] font-bold text-[#193D22]">
                        <div className="flex items-center justify-center gap-1 py-0.5">
                          <MessageCircle className="w-2.5 h-2.5" />
                          <span>Chat</span>
                        </div>
                        <div className="flex items-center justify-center gap-1 py-0.5">
                          <CloudSun className="w-2.5 h-2.5" />
                          <span>Cuaca</span>
                        </div>
                        <div className="flex items-center justify-center gap-1 py-0.5">
                          <Star className="w-2.5 h-2.5" />
                          <span>Ulasan</span>
                        </div>
                        <div className="flex items-center justify-center gap-1 py-0.5">
                          <Compass className="w-2.5 h-2.5" />
                          <span>360°</span>
                        </div>
                      </div>

                      {/* Price & CTA */}
                      <div className="pt-1 flex items-center justify-between gap-2 border-t border-[#E5DEC9]">
                        <div>
                          <div className="text-[8.5px] text-[#5A6B5D] font-semibold">
                            Biaya per orang
                          </div>
                          <div className="text-[12px] font-black text-[#193D22]">Rp 150.000</div>
                        </div>
                        <div className="px-3 py-1.5 rounded-xl bg-[#193D22] text-white text-[9.5px] font-extrabold">
                          Daftar &amp; Bayar
                        </div>
                      </div>
                    </div>
                  </div>
                </div>
              </div>
            )}

            {/* ==================== TAB 2: CHECK-IN ==================== */}
            {activeScreen === 'checkin' && (
              <div className="px-3.5 pt-2.5 space-y-3">
                {/* Header Check-In (Exact qr_scanner_sheet.dart L490) */}
                <div className="flex items-center justify-between gap-2">
                  <div>
                    <div className="text-[8.5px] font-extrabold tracking-wider uppercase text-[#2F663E]">
                      CHECK-IN GPS &amp; QR
                    </div>
                    <div className="text-[16px] font-extrabold text-[#142618] leading-tight">
                      Check-In Lokasi
                    </div>
                  </div>
                  <div className="flex items-center gap-1.5">
                    <button
                      type="button"
                      onClick={() => onChangeScreen('share')}
                      className="px-2.5 py-1 rounded-full bg-white/90 border border-[#E5DEC9] text-[9.5px] font-bold text-[#142618] inline-flex items-center gap-1 hover:border-[#C89242] transition"
                    >
                      <Award className="w-3 h-3 text-[#C89242]" />
                      <span>Paspor</span>
                    </button>
                    <span className="w-7 h-7 rounded-full bg-white/90 border border-[#E5DEC9] flex items-center justify-center">
                      <HelpCircle className="w-3.5 h-3.5 text-[#193D22]" />
                    </span>
                    <span className="w-7 h-7 rounded-full bg-white/90 border border-[#E5DEC9] flex items-center justify-center">
                      <Zap className="w-3.5 h-3.5 text-[#142618]" />
                    </span>
                  </div>
                </div>

                {/* Camera Scanner Viewport */}
                <div className="relative h-[225px] rounded-2xl bg-[#101C13] overflow-hidden border border-[#193D22]/40 flex flex-col items-center justify-center p-4">
                  <div className="absolute top-2.5 left-2.5 right-2.5 flex items-center justify-between">
                    <span className="px-2 py-0.5 rounded-full bg-[#15803D]/90 text-white text-[8.5px] font-extrabold inline-flex items-center gap-1">
                      <span className="w-1.5 h-1.5 rounded-full bg-[#A7F3D0]" />
                      GPS Terkunci · ≤ 200 m
                    </span>
                    <span className="px-2 py-0.5 rounded-full bg-white/15 text-white text-[8.5px] font-bold">
                      +150 XP
                    </span>
                  </div>

                  {/* Scanner Reticle */}
                  <div className="relative w-32 h-32 flex items-center justify-center">
                    <span className="absolute top-0 left-0 w-5 h-5 border-t-[3px] border-l-[3px] border-[#E5C07B] rounded-tl-lg" />
                    <span className="absolute top-0 right-0 w-5 h-5 border-t-[3px] border-r-[3px] border-[#E5C07B] rounded-tr-lg" />
                    <span className="absolute bottom-0 left-0 w-5 h-5 border-b-[3px] border-l-[3px] border-[#E5C07B] rounded-bl-lg" />
                    <span className="absolute bottom-0 right-0 w-5 h-5 border-b-[3px] border-r-[3px] border-[#E5C07B] rounded-br-lg" />
                    <QrCode className="w-14 h-14 text-white/30" />
                    <div className="absolute inset-x-2 top-1/2 h-[2px] bg-[#22C55E] shadow-[0_0_10px_#22C55E]" />
                  </div>

                  <p className="text-[9.5px] text-white/85 font-semibold text-center mt-3">
                    Arahkan kamera ke QR Plakat Fisik Destinasi
                  </p>
                </div>

                {/* Manual Placard Code & Stempel Progress */}
                <div className="p-3 rounded-2xl bg-white border border-[#E5DEC9] space-y-2">
                  <div className="flex items-center justify-between text-[9.5px]">
                    <span className="font-extrabold text-[#142618]">Input Kode Plakat Manual</span>
                    <span className="font-bold text-[#2F663E]">7 / 10 Stempel</span>
                  </div>
                  <div className="flex items-center gap-1.5">
                    <div className="flex-1 h-8 px-2.5 rounded-xl bg-[#FAF3E6] border border-[#E5DEC9] flex items-center text-[10px] font-mono font-bold text-[#142618]">
                      QR-WSG-LPK-001
                    </div>
                    <button
                      type="button"
                      onClick={() => onChangeScreen('share')}
                      className="h-8 px-3 rounded-xl bg-[#193D22] text-white text-[9.5px] font-extrabold shrink-0"
                    >
                      Check-In
                    </button>
                  </div>
                </div>
              </div>
            )}

            {/* ==================== TAB 3: PETA & SHUNLU ==================== */}
            {activeScreen === 'peta' && (
              <div>
                {/* Header Peta Wisata (Exact saved_places_screen.dart L6160) */}
                <div className="px-3.5 pt-2.5 pb-2.5 bg-[#FAF3E6] border-b border-[#E5DEC9] flex items-center justify-between gap-2">
                  <div>
                    <div className="text-[8.5px] font-extrabold tracking-widest uppercase text-[#2F663E]">
                      JELAJAH NUSANTARA
                    </div>
                    <div className="text-[16px] font-extrabold text-[#142618] leading-tight">
                      Peta Wisata
                    </div>
                  </div>
                  <span className="px-2.5 py-1 rounded-full bg-white border border-[#E5DEC9] text-[9.5px] font-bold text-[#142618] inline-flex items-center gap-1.5">
                    <span className="w-1.5 h-1.5 rounded-full bg-[#16A34A]" />
                    GPS Aktif
                  </span>
                </div>

                <div className="px-3.5 pt-2.5 space-y-2.5">
                  {/* Horizontal Category Pin Chips */}
                  <div className="flex items-center gap-1.5 overflow-x-auto [scrollbar-width:none]">
                    {[
                      { label: 'Semua', icon: '/assets/icons/ikon-kategori/cat_peta.png' },
                      { label: 'Gunung', icon: '/assets/icons/ikon-peta/pin_gunung.png' },
                      { label: 'Pantai', icon: '/assets/icons/ikon-peta/pin_pantai.png' },
                      { label: 'Budaya', icon: '/assets/icons/ikon-peta/pin_budaya.png' },
                    ].map((cat) => {
                      const active = petaFilter === cat.label;
                      return (
                        <button
                          key={cat.label}
                          type="button"
                          onClick={() => setPetaFilter(cat.label)}
                          className={`px-2.5 py-1 rounded-full text-[9.5px] font-bold inline-flex items-center gap-1 shrink-0 border transition ${
                            active
                              ? 'bg-[#193D22] text-white border-[#193D22]'
                              : 'bg-white text-[#142618] border-[#E5DEC9]'
                          }`}
                        >
                          <img src={cat.icon} alt="" className="w-3.5 h-3.5 object-contain" />
                          <span>{cat.label}</span>
                        </button>
                      );
                    })}
                  </div>

                  {/* Interactive Offline Trekking & Shunlu Map Canvas */}
                  <div className="relative h-[168px] rounded-2xl bg-[#E5EFE4] border border-[#D5E2D7] overflow-hidden">
                    {/* Stylized Topographic & Route SVG */}
                    <svg
                      viewBox="0 0 280 168"
                      className="absolute inset-0 w-full h-full"
                      aria-hidden="true"
                    >
                      <path
                        d="M-10,120 Q60,95 110,115 T290,80"
                        fill="none"
                        stroke="#FFFFFF"
                        strokeWidth="6"
                      />
                      <path
                        d="M35,170 Q85,105 140,86 T245,25"
                        fill="none"
                        stroke="#193D22"
                        strokeWidth="2.5"
                        strokeDasharray="5 4"
                      />
                      <circle cx="90" cy="108" r="18" fill="#DFECE2" opacity="0.7" />
                      <circle cx="215" cy="52" r="24" fill="#D5E2D7" opacity="0.6" />
                    </svg>

                    {/* Top Left Offline Badge */}
                    <div className="absolute top-2 left-2 px-2 py-0.5 rounded-full bg-white/95 border border-[#D5E2D7] text-[8.5px] font-extrabold text-[#193D22] inline-flex items-center gap-1 shadow-xs">
                      <WifiOff className="w-2.5 h-2.5 text-[#E65F2B]" />
                      <span>Peta Offline 15 km</span>
                    </div>

                    {/* 3D Map Pins */}
                    <div className="absolute top-10 left-12 flex flex-col items-center">
                      <img
                        src="/assets/icons/ikon-peta/pin_gunung.png"
                        alt="Pin Gunung"
                        className="w-7 h-7 object-contain drop-shadow"
                      />
                      <span className="px-1.5 py-0.5 rounded bg-white/95 text-[8px] font-extrabold text-[#142618] shadow-xs -mt-0.5">
                        Harau
                      </span>
                    </div>
                    <div className="absolute top-6 right-10 flex flex-col items-center">
                      <img
                        src="/assets/icons/ikon-peta/pin_budaya.png"
                        alt="Pin Budaya"
                        className="w-7 h-7 object-contain drop-shadow"
                      />
                      <span className="px-1.5 py-0.5 rounded bg-white/95 text-[8px] font-extrabold text-[#142618] shadow-xs -mt-0.5">
                        Pagaruyung
                      </span>
                    </div>
                    <div className="absolute bottom-9 left-28 flex flex-col items-center">
                      <img
                        src="/assets/icons/ikon-peta/pin_airterjun.png"
                        alt="Pin Air Terjun"
                        className="w-6 h-6 object-contain drop-shadow"
                      />
                    </div>

                    {/* Floating Shunlu CTA Pill */}
                    <div className="absolute bottom-2 right-2 px-2.5 py-1 rounded-full bg-[#193D22] text-white text-[8.5px] font-extrabold inline-flex items-center gap-1 shadow-md">
                      <Navigation className="w-2.5 h-2.5 text-[#E5C07B]" />
                      <span>Rute Searah (Shunlu)</span>
                    </div>
                  </div>

                  {/* Slim Forest Strip: Buka Google Maps */}
                  <div className="px-3 py-2 rounded-2xl bg-[#193D22] text-white flex items-center justify-between gap-2 shadow-xs">
                    <div className="flex items-center gap-2 min-w-0">
                      <MapPin className="w-3.5 h-3.5 text-[#E5C07B] shrink-0" />
                      <span className="text-[9.5px] font-extrabold truncate">
                        Buka Peta Wisata di Google Maps
                      </span>
                    </div>
                    <ExternalLink className="w-3 h-3 text-white/80 shrink-0" />
                  </div>

                  {/* 4 Pintasan Fasilitas Searah Rute (Exact nearby_*.png 3D icons) */}
                  <div className="space-y-1.5">
                    <div className="text-[10.5px] font-extrabold text-[#142618]">
                      Fasilitas Searah Rute (+5 mnt)
                    </div>
                    <div className="grid grid-cols-4 gap-1.5">
                      {[
                        { label: 'Kuliner', img: '/assets/icons/ikon-peta/nearby_rm_padang.png' },
                        { label: 'Masjid', img: '/assets/icons/ikon-peta/nearby_masjid.png' },
                        { label: 'SPBU', img: '/assets/icons/ikon-peta/nearby_spbu.png' },
                        { label: 'ATM', img: '/assets/icons/ikon-peta/nearby_atm.png' },
                      ].map((f) => (
                        <div
                          key={f.label}
                          className="p-2 rounded-xl bg-white border border-[#E5DEC9] flex flex-col items-center gap-1"
                        >
                          <img src={f.img} alt={f.label} className="w-6 h-6 object-contain" />
                          <span className="text-[8.5px] font-bold text-[#142618]">{f.label}</span>
                        </div>
                      ))}
                    </div>
                  </div>
                </div>
              </div>
            )}

            {/* ==================== TAB 4: PROFIL (3 TAB PERAN) ==================== */}
            {activeScreen === 'profil' && (
              <div>
                {/* Sticky Header Profil (Exact saved_places_screen.dart L8643) */}
                <div className="px-3.5 pt-2.5 pb-2 bg-[#FAF3E6] border-b border-[#E5DEC9] flex items-center justify-between gap-2">
                  <div>
                    <div className="text-[8.5px] font-extrabold tracking-widest uppercase text-[#2F663E]">
                      AKUN WISGO
                    </div>
                    <div className="text-[16px] font-extrabold text-[#142618] leading-tight">
                      Profil Saya
                    </div>
                  </div>
                  <button
                    type="button"
                    onClick={() => onChangeScreen('share')}
                    className="px-2.5 py-1 rounded-full bg-[#193D22] text-white text-[9.5px] font-extrabold inline-flex items-center gap-1 hover:bg-[#2F663E] transition"
                  >
                    <Share2 className="w-3 h-3" />
                    <span>Bagikan</span>
                  </button>
                </div>

                <div className="px-3.5 pt-2.5 space-y-2.5">
                  {/* Identity Hero Card (Exact _buildProfileIdentityHeroCard L9093) */}
                  <div className="p-3 rounded-[18px] bg-white border border-[#E5DEC9] shadow-[0_3px_10px_rgba(20,38,24,0.04)] space-y-2.5">
                    <div className="flex items-center gap-2.5">
                      <div className="relative shrink-0">
                        <div className="w-11 h-11 rounded-[14px] bg-[#193D22] text-[#FAF3E6] text-xs font-extrabold flex items-center justify-center">
                          RP
                        </div>
                        <span className="absolute -right-0.5 -bottom-0.5 w-4 h-4 rounded-full bg-[#15803D] border-2 border-white flex items-center justify-center">
                          <CheckCircle2 className="w-2.5 h-2.5 text-white" />
                        </span>
                      </div>
                      <div className="min-w-0 flex-1">
                        <div className="text-[12.5px] font-extrabold text-[#142618] truncate">
                          Rani Pesisir
                        </div>
                        <div className="text-[9.5px] text-[#5A6B5D] truncate">
                          0812••••8812 • Kota Padang
                        </div>
                        <div className="text-[9px] font-bold text-[#193D22] inline-flex items-center gap-1 mt-0.5">
                          <CheckCircle2 className="w-2.5 h-2.5" />
                          <span>OTP WhatsApp Terverifikasi</span>
                        </div>
                      </div>
                      <span className="px-2 py-1 rounded-lg bg-[#F3EBDC] border border-[#E5DEC9] text-[9px] font-bold text-[#193D22] inline-flex items-center gap-0.5 shrink-0">
                        <Edit3 className="w-2.5 h-2.5" />
                        Edit
                      </span>
                    </div>

                    {/* Dual Role Badges */}
                    <div className="flex flex-wrap gap-1.5">
                      <span className="px-2 py-0.5 rounded-full bg-[#FEF3C7] text-[#B45309] text-[9px] font-extrabold">
                        Penjelajah
                      </span>
                      <span className="px-2 py-0.5 rounded-full bg-[#DFECE2] text-[#193D22] text-[9px] font-extrabold">
                        Kontributor Aktif (Tier 2/3)
                      </span>
                    </div>

                    {/* XP Strip + 4 Metrics */}
                    <div className="p-2.5 rounded-xl bg-[#FAF3E6] border border-[#E5DEC9] space-y-2">
                      <div className="flex items-center justify-between text-[9.5px]">
                        <span className="font-extrabold text-[#142618]">
                          Grade 3/5 • Adventurer
                        </span>
                        <span className="font-extrabold text-[#193D22]">850 XP</span>
                      </div>
                      <div className="h-1.5 rounded-full bg-[#E5DEC9] overflow-hidden">
                        <div className="h-full w-[72%] rounded-full bg-[#193D22]" />
                      </div>
                      <div className="grid grid-cols-4 gap-1 text-center pt-0.5">
                        {[
                          { val: '7', lbl: 'Check-In' },
                          { val: '5', lbl: 'Kontribusi' },
                          { val: '2', lbl: 'Trip Go' },
                          { val: '850', lbl: 'XP' },
                        ].map((m) => (
                          <div
                            key={m.lbl}
                            className="py-1 rounded-lg bg-white border border-[#E5DEC9]/80"
                          >
                            <div className="text-[10.5px] font-black text-[#142618] leading-none">
                              {m.val}
                            </div>
                            <div className="text-[8px] font-semibold text-[#5A6B5D] mt-0.5">
                              {m.lbl}
                            </div>
                          </div>
                        ))}
                      </div>
                    </div>

                    {/* Primary CTA: Bagikan Pencapaian Lokasi (Foto Sendiri) */}
                    <button
                      type="button"
                      onClick={() => onChangeScreen('share')}
                      className="w-full py-2 rounded-xl bg-[#193D22] hover:bg-[#2F663E] text-white text-[9.5px] font-extrabold inline-flex items-center justify-center gap-1.5 transition"
                    >
                      <Camera className="w-3 h-3 text-[#E5C07B]" />
                      <span>Bagikan Pencapaian Lokasi (Foto Sendiri)</span>
                    </button>
                  </div>

                  {/* 3 Role Tabs (+Penjelajah | +Kontributor | Tiket & Akun) */}
                  <div className="grid grid-cols-3 gap-1 p-1 rounded-xl bg-[#F3EBDC] border border-[#E5DEC9]">
                    {(
                      [
                        { id: 'penjelajah', label: '+Penjelajah' },
                        { id: 'kontributor', label: '+Kontributor' },
                        { id: 'tiket', label: 'Tiket & Akun' },
                      ] as const
                    ).map((t) => (
                      <button
                        key={t.id}
                        type="button"
                        onClick={() => setProfileSubTab(t.id)}
                        className={`py-1.5 rounded-lg text-[9px] font-extrabold transition ${
                          profileSubTab === t.id
                            ? 'bg-[#193D22] text-white shadow-xs'
                            : 'text-[#5A6B5D]'
                        }`}
                      >
                        {t.label}
                      </button>
                    ))}
                  </div>

                  {/* Active Profile Sub-Tab Card */}
                  {profileSubTab === 'penjelajah' && (
                    <div className="relative h-24 rounded-2xl overflow-hidden border border-[#E5DEC9]">
                      <img
                        src="/assets/scenery/activity_pagaruyung.jpg"
                        alt="Paspor Digital WISGO"
                        className="w-full h-full object-cover"
                      />
                      <div className="absolute inset-0 bg-gradient-to-r from-[#142618]/90 via-[#142618]/65 to-transparent p-3 flex flex-col justify-between text-white">
                        <div className="text-[8.5px] font-extrabold uppercase tracking-wider text-[#E5C07B]">
                          Paspor Digital WISGO
                        </div>
                        <div>
                          <div className="text-[12px] font-extrabold">7 / 10 Stempel Ikonik</div>
                          <div className="text-[9px] text-white/80">
                            3 stempel lagi menuju E-Sertifikat Resmi
                          </div>
                        </div>
                      </div>
                    </div>
                  )}

                  {profileSubTab === 'kontributor' && (
                    <div className="p-2.5 rounded-2xl bg-white border border-[#E5DEC9] flex items-center justify-between gap-2">
                      <div>
                        <div className="text-[10.5px] font-extrabold text-[#142618]">
                          5 Usulan &amp; Ulasan Terverifikasi
                        </div>
                        <div className="text-[9px] text-[#5A6B5D]">
                          Usulkan hidden gem baru untuk naik ke Tier 3
                        </div>
                      </div>
                      <button
                        type="button"
                        onClick={() => onChangeScreen('usul')}
                        className="px-2.5 py-1.5 rounded-xl bg-[#193D22] text-white text-[9px] font-extrabold shrink-0"
                      >
                        + Usul
                      </button>
                    </div>
                  )}

                  {profileSubTab === 'tiket' && (
                    <div className="p-2.5 rounded-2xl bg-white border border-[#E5DEC9] flex items-center justify-between gap-2">
                      <div className="flex items-center gap-2 min-w-0">
                        <Ticket className="w-4 h-4 text-[#193D22] shrink-0" />
                        <div className="min-w-0">
                          <div className="text-[10px] font-extrabold text-[#142618] truncate">
                            e-Tiket Trip Go · WISGO-OT-261211
                          </div>
                          <div className="text-[8.5px] text-[#5A6B5D]">
                            Kamus Audio &amp; Darurat SOS tersedia
                          </div>
                        </div>
                      </div>
                    </div>
                  )}
                </div>
              </div>
            )}

            {/* ==================== SUB-SCREEN: KARTU SHARE FOTO 4:5 ==================== */}
            {activeScreen === 'share' && (
              <div className="px-3.5 pt-2 space-y-2.5">
                <div className="flex items-center justify-between">
                  <button
                    type="button"
                    onClick={() => onChangeScreen('profil')}
                    className="inline-flex items-center gap-1 text-[10.5px] font-extrabold text-[#193D22]"
                  >
                    <ChevronLeft className="w-4 h-4" />
                    <span>Bagikan Pencapaian 4:5</span>
                  </button>
                  <span className="text-[9px] font-bold text-[#5A6B5D]">PNG 4:5</span>
                </div>

                {/* Mode Switcher (+Penjelajah | +Kontributor) */}
                <div className="grid grid-cols-2 gap-1 p-1 rounded-xl bg-[#F3EBDC] border border-[#E5DEC9]">
                  {(
                    [
                      { id: 'penjelajah', label: '+Penjelajah' },
                      { id: 'kontributor', label: '+Kontributor' },
                    ] as const
                  ).map((m) => (
                    <button
                      key={m.id}
                      type="button"
                      onClick={() => setShareMode(m.id)}
                      className={`py-1 rounded-lg text-[9.5px] font-extrabold transition ${
                        shareMode === m.id ? 'bg-[#193D22] text-white' : 'text-[#5A6B5D]'
                      }`}
                    >
                      {m.label}
                    </button>
                  ))}
                </div>

                {/* 4:5 Photo-Backed Poster Card (Exact profile_achievement_share_sheet.dart L580) */}
                <div className="relative h-[296px] rounded-2xl overflow-hidden shadow-md border border-[#E5DEC9]">
                  <img
                    src={SHARE_PRESET_PHOTOS[sharePresetIdx].src}
                    alt="Kartu Share Pencapaian WISGO"
                    className="w-full h-full object-cover"
                  />
                  <div className="absolute inset-0 bg-gradient-to-t from-black/85 via-black/25 to-black/45 p-3 flex flex-col justify-between text-white">
                    {/* Top Row */}
                    <div className="flex items-center justify-between gap-1.5">
                      <div className="px-2 py-1 rounded-full bg-black/40 backdrop-blur-md border border-white/15 inline-flex items-center gap-1.5">
                        <img
                          src="/assets/synced/logo_icon.png"
                          alt=""
                          className="w-3.5 h-3.5 object-contain"
                        />
                        <span className="text-[8.5px] font-extrabold tracking-wider text-[#E5C07B]">
                          {shareMode === 'kontributor' ? 'KONTRIBUTOR WISGO' : 'PENJELAJAH WISGO'}
                        </span>
                      </div>
                      <span className="px-2 py-1 rounded-full bg-[#193D22]/85 border border-[#E5C07B]/50 text-[8.5px] font-extrabold">
                        {shareMode === 'kontributor' ? 'Tier 2/3' : 'Grade 3/5'}
                      </span>
                    </div>

                    {/* Bottom Content */}
                    <div className="space-y-2">
                      <div>
                        <div className="text-[8px] font-extrabold tracking-widest uppercase text-[#E5C07B]">
                          {shareMode === 'kontributor'
                            ? 'PENCAPAIAN KONTRIBUTOR LOKASI'
                            : 'PENCAPAIAN PENJELAJAH LOKASI'}
                        </div>
                        <div className="text-[16px] font-extrabold leading-tight">Rani Pesisir</div>
                        <div className="text-[9.5px] text-[#E6E1D5] font-semibold">
                          {shareMode === 'kontributor'
                            ? 'Kontributor Aktif • Kota Padang'
                            : 'Adventurer • Kota Padang'}
                        </div>
                      </div>

                      {/* 3 Translucent Glass Stat Boxes */}
                      <div className="grid grid-cols-3 gap-1.5">
                        {(shareMode === 'kontributor'
                          ? [
                              { v: '5', l: 'Lokasi Diusulkan' },
                              { v: '8', l: 'Ulasan & Lapor' },
                              { v: '2', l: 'Trip Dikelola' },
                            ]
                          : [
                              { v: '7', l: 'Check-In GPS' },
                              { v: '7/10', l: 'Stempel' },
                              { v: '850', l: 'Total XP' },
                            ]
                        ).map((s) => (
                          <div
                            key={s.l}
                            className="p-1.5 rounded-xl bg-white/15 backdrop-blur-md border border-white/20 text-center"
                          >
                            <div className="text-[11px] font-black">{s.v}</div>
                            <div className="text-[7.5px] text-white/80 leading-tight">{s.l}</div>
                          </div>
                        ))}
                      </div>

                      {/* Location Chips + Mini QR */}
                      <div className="flex items-center justify-between gap-2 pt-0.5">
                        <div className="flex flex-wrap gap-1">
                          {['Lembah Harau', 'Pagaruyung'].map((loc) => (
                            <span
                              key={loc}
                              className="px-2 py-0.5 rounded-full bg-white/15 border border-white/25 text-[8px] font-bold inline-flex items-center gap-0.5"
                            >
                              <MapPin className="w-2.5 h-2.5 text-[#E5C07B]" />
                              {loc}
                            </span>
                          ))}
                        </div>
                        <div className="w-7 h-7 rounded-md bg-white p-1 flex items-center justify-center shrink-0">
                          <QrCode className="w-full h-full text-[#142618]" />
                        </div>
                      </div>
                    </div>
                  </div>
                </div>

                {/* Preset Photo Switcher */}
                <div className="grid grid-cols-4 gap-1.5">
                  {SHARE_PRESET_PHOTOS.map((photo, idx) => (
                    <button
                      key={photo.label}
                      type="button"
                      onClick={() => setSharePresetIdx(idx)}
                      className={`rounded-lg overflow-hidden border-2 transition ${
                        sharePresetIdx === idx ? 'border-[#193D22]' : 'border-transparent'
                      }`}
                    >
                      <img src={photo.src} alt={photo.label} className="w-full h-9 object-cover" />
                    </button>
                  ))}
                </div>
              </div>
            )}

            {/* ==================== SUB-SCREEN: KAMUS AUDIO BUDAYA ==================== */}
            {activeScreen === 'kamus' && (
              <div>
                <div className="px-3.5 pt-2 pb-2.5 bg-[#FAF3E6] border-b border-[#E5DEC9] space-y-2">
                  <button
                    type="button"
                    onClick={() => onChangeScreen('beranda')}
                    className="inline-flex items-center gap-1 text-[11px] font-extrabold text-[#142618]"
                  >
                    <ChevronLeft className="w-4 h-4 text-[#193D22]" />
                    <span>Kamus Audio &amp; Budaya Lokal</span>
                  </button>
                  <div className="grid grid-cols-2 gap-1 p-1 rounded-xl bg-[#F3EBDC] border border-[#E5DEC9]">
                    <span className="py-1 rounded-lg bg-[#193D22] text-white text-[9px] font-extrabold text-center">
                      Kamus Bahasa
                    </span>
                    <span className="py-1 rounded-lg text-[#5A6B5D] text-[9px] font-bold text-center">
                      Kalender Budaya
                    </span>
                  </div>
                </div>

                <div className="px-3.5 pt-2.5 space-y-2">
                  <div className="flex items-center gap-1.5">
                    {['Semua', 'Sapaan', 'Kuliner', 'Etika'].map((c, idx) => (
                      <span
                        key={c}
                        className={`px-2.5 py-0.5 rounded-full text-[9px] font-bold border ${
                          idx === 0
                            ? 'bg-[#193D22] text-white border-[#193D22]'
                            : 'bg-white text-[#5A6B5D] border-[#E5DEC9]'
                        }`}
                      >
                        {c}
                      </span>
                    ))}
                  </div>

                  {KAMUS_PHRASES.map((item) => {
                    const isPlaying = playingPhraseId === item.id;
                    return (
                      <div
                        key={item.id}
                        className={`p-2.5 rounded-2xl bg-white border transition ${
                          isPlaying ? 'border-[#193D22] ring-1 ring-[#193D22]/20' : 'border-[#E5DEC9]'
                        }`}
                      >
                        <div className="flex items-start justify-between gap-2">
                          <div className="min-w-0">
                            <span className="px-1.5 py-0.5 rounded bg-[#FEF3C7] text-[#B45309] text-[8px] font-extrabold">
                              {item.note}
                            </span>
                            <div className="text-[11px] font-extrabold text-[#142618] mt-1">
                              &ldquo;{item.phrase}&rdquo;
                            </div>
                            <div className="text-[9px] font-semibold text-[#2F663E] italic">
                              Lafal: {item.phonetic}
                            </div>
                            <div className="text-[9.5px] text-[#5A6B5D] mt-0.5">{item.meaning}</div>
                          </div>
                          <button
                            type="button"
                            onClick={() => setPlayingPhraseId(isPlaying ? null : item.id)}
                            className={`w-8 h-8 rounded-full flex items-center justify-center shrink-0 transition ${
                              isPlaying
                                ? 'bg-[#E65F2B] text-white'
                                : 'bg-[#193D22] text-white hover:bg-[#2F663E]'
                            }`}
                            title="Putar audio pelafalan"
                          >
                            {isPlaying ? (
                              <Square className="w-3 h-3 fill-white" />
                            ) : (
                              <Play className="w-3.5 h-3.5 fill-white ml-0.5" />
                            )}
                          </button>
                        </div>
                        {isPlaying && (
                          <div className="mt-2 px-2 py-1 rounded-lg bg-[#193D22] text-white text-[8.5px] font-bold flex items-center gap-1.5">
                            <Volume2 className="w-3 h-3 text-[#E5C07B]" />
                            <span>Memutar suara pelafalan lokal...</span>
                          </div>
                        )}
                      </div>
                    );
                  })}
                </div>
              </div>
            )}

            {/* ==================== SUB-SCREEN: DARURAT SOS ==================== */}
            {activeScreen === 'sos' && (
              <div>
                <div className="px-3.5 pt-2 pb-2.5 bg-[#FAF3E6] border-b border-[#E5DEC9] flex items-center justify-between">
                  <button
                    type="button"
                    onClick={() => onChangeScreen('beranda')}
                    className="inline-flex items-center gap-1 text-[11px] font-extrabold text-[#142618]"
                  >
                    <ChevronLeft className="w-4 h-4 text-[#193D22]" />
                    <span>Darurat SOS &amp; Info Bencana</span>
                  </button>
                  <span className="px-2 py-0.5 rounded-full bg-[#FEE2E2] text-[#DC2626] text-[8.5px] font-extrabold">
                    24/7
                  </span>
                </div>

                <div className="px-3.5 pt-2.5 space-y-2.5">
                  {/* Search Cepat SOS (Exact hazard_sos_screen.dart L362) */}
                  <div className="h-8 px-2.5 rounded-xl bg-white border border-[#E5DEC9] flex items-center gap-1.5">
                    <Search className="w-3.5 h-3.5 text-[#193D22]" />
                    <span className="text-[9.5px] text-[#5A6B5D] truncate">
                      Cari nomor darurat, instansi, atau berita...
                    </span>
                  </div>

                  {/* 4 Hotline Darurat */}
                  <div className="grid grid-cols-2 gap-2">
                    {[
                      { title: 'SAR: 115', sub: 'Basarnas RI', color: 'text-[#DC2626] bg-[#FEE2E2]' },
                      { title: 'BPBD: 112', sub: 'BPBD & Damkar', color: 'text-[#D97706] bg-[#FEF3C7]' },
                      { title: 'Ambulans: 118', sub: 'Medis Darurat', color: 'text-[#193D22] bg-[#DFECE2]' },
                      { title: 'Polisi: 110', sub: 'Kepolisian RI', color: 'text-[#1E5B82] bg-[#EFF6FF]' },
                    ].map((h) => (
                      <div
                        key={h.title}
                        className="p-2.5 rounded-xl bg-white border border-[#E5DEC9] flex items-center gap-2"
                      >
                        <span
                          className={`w-7 h-7 rounded-lg flex items-center justify-center shrink-0 ${h.color}`}
                        >
                          <PhoneCall className="w-3.5 h-3.5" />
                        </span>
                        <div className="min-w-0">
                          <div className="text-[10px] font-extrabold text-[#142618] truncate">
                            {h.title}
                          </div>
                          <div className="text-[8px] text-[#5A6B5D] truncate">{h.sub}</div>
                        </div>
                      </div>
                    ))}
                  </div>

                  {/* Alat Bantu Darurat Offline (Sirine & Senter Morse) */}
                  <div className="p-2.5 rounded-2xl bg-[#F9E4DC]/70 border border-[#E65F2B]/30 space-y-2">
                    <div className="text-[9.5px] font-extrabold text-[#9A3412] flex items-center gap-1">
                      <WifiOff className="w-3 h-3" />
                      <span>Alat Bantu Blank Spot (Tanpa Sinyal)</span>
                    </div>
                    <div className="grid grid-cols-2 gap-2">
                      <button
                        type="button"
                        onClick={() =>
                          setSosToolActive(sosToolActive === 'sirine' ? null : 'sirine')
                        }
                        className={`p-2 rounded-xl border text-left transition ${
                          sosToolActive === 'sirine'
                            ? 'bg-[#DC2626] text-white border-[#DC2626]'
                            : 'bg-white text-[#142618] border-[#E5DEC9]'
                        }`}
                      >
                        <Siren className="w-3.5 h-3.5 mb-1" />
                        <div className="text-[9.5px] font-extrabold">Sirine SOS</div>
                        <div className="text-[8px] opacity-80">
                          {sosToolActive === 'sirine' ? 'Aktif (Simulasi)' : 'Ketuk untuk uji'}
                        </div>
                      </button>
                      <button
                        type="button"
                        onClick={() => setSosToolActive(sosToolActive === 'morse' ? null : 'morse')}
                        className={`p-2 rounded-xl border text-left transition ${
                          sosToolActive === 'morse'
                            ? 'bg-[#E65F2B] text-white border-[#E65F2B]'
                            : 'bg-white text-[#142618] border-[#E5DEC9]'
                        }`}
                      >
                        <Flashlight className="w-3.5 h-3.5 mb-1" />
                        <div className="text-[9.5px] font-extrabold">Senter Morse</div>
                        <div className="text-[8px] opacity-80">
                          {sosToolActive === 'morse' ? '··· --- ··· Aktif' : 'Sinyal kedip SOS'}
                        </div>
                      </button>
                    </div>
                  </div>

                  {/* Direct Call Instansi Daerah */}
                  <div className="p-2.5 rounded-2xl bg-white border border-[#E5DEC9] flex items-center justify-between gap-2">
                    <div className="min-w-0">
                      <div className="text-[10px] font-extrabold text-[#142618] truncate">
                        Posko BPBD &amp; SAR Daerah
                      </div>
                      <div className="text-[8.5px] text-[#5A6B5D]">
                        Direct Call Terdekat · Info BMKG Live
                      </div>
                    </div>
                    <span className="px-2.5 py-1 rounded-full bg-[#193D22] text-white text-[8.5px] font-extrabold shrink-0">
                      Hubungi
                    </span>
                  </div>
                </div>
              </div>
            )}

            {/* ==================== SUB-SCREEN: USUL DESTINASI HIDDEN GEM ==================== */}
            {activeScreen === 'usul' && (
              <div>
                <div className="px-3.5 pt-2 pb-2.5 bg-[#FAF3E6] border-b border-[#E5DEC9] flex items-center justify-between">
                  <button
                    type="button"
                    onClick={() => onChangeScreen('beranda')}
                    className="inline-flex items-center gap-1 text-[11px] font-extrabold text-[#142618]"
                  >
                    <ChevronLeft className="w-4 h-4 text-[#193D22]" />
                    <span>Usul Destinasi Baru</span>
                  </button>
                  <span className="px-2 py-0.5 rounded-full bg-[#DFECE2] text-[#193D22] text-[8px] font-extrabold">
                    +Kontributor
                  </span>
                </div>

                <div className="px-3.5 pt-2.5 space-y-2.5">
                  {/* Cover Photo Upload Box */}
                  <div className="relative h-24 rounded-2xl overflow-hidden border border-[#E5DEC9]">
                    <img
                      src="/assets/scenery/activity_lembah_anai.jpg"
                      alt="Foto Usulan Destinasi"
                      className="w-full h-full object-cover"
                    />
                    <div className="absolute inset-0 bg-black/35 flex flex-col items-center justify-center text-white">
                      <Camera className="w-5 h-5 mb-0.5" />
                      <span className="text-[9.5px] font-extrabold">
                        Foto Sampul Terunggah (≤ 2 MB)
                      </span>
                    </div>
                  </div>

                  {/* Nama & Kategori */}
                  <div className="p-2.5 rounded-2xl bg-white border border-[#E5DEC9] space-y-2">
                    <div className="flex items-center justify-between text-[9px]">
                      <span className="font-bold text-[#5A6B5D]">Nama Lokasi</span>
                      <span className="font-extrabold text-[#15803D]">1 Lokasi = 1 Pengusul</span>
                    </div>
                    <div className="px-2.5 py-1.5 rounded-xl bg-[#FAF3E6] border border-[#E5DEC9] text-[10.5px] font-extrabold text-[#142618]">
                      Air Terjun Sarasah Tersembunyi
                    </div>

                    <div className="flex flex-wrap gap-1">
                      {['Hidden Gem', 'Alam & Geopark', 'Budaya'].map((c, idx) => (
                        <span
                          key={c}
                          className={`px-2 py-0.5 rounded-full text-[8.5px] font-bold border ${
                            idx === 0
                              ? 'bg-[#193D22] text-white border-[#193D22]'
                              : 'bg-[#FAF3E6] text-[#5A6B5D] border-[#E5DEC9]'
                          }`}
                        >
                          {c}
                        </span>
                      ))}
                    </div>
                  </div>

                  {/* GPS & Indikator Medan */}
                  <div className="p-2.5 rounded-2xl bg-white border border-[#E5DEC9] space-y-2">
                    <div className="flex items-center justify-between text-[9px]">
                      <span className="font-extrabold text-[#142618] inline-flex items-center gap-1">
                        <MapPin className="w-3 h-3 text-[#193D22]" />
                        GPS: -0.1068, 100.6642
                      </span>
                      <span className="text-[#15803D] font-extrabold">Terdeteksi ✓</span>
                    </div>

                    <div className="space-y-1">
                      <div className="text-[8.5px] font-bold text-[#5A6B5D]">
                        Akses Kendaraan &amp; Sinyal
                      </div>
                      <div className="flex flex-wrap gap-1">
                        <span className="px-2 py-0.5 rounded-lg bg-[#DFECE2] text-[#193D22] text-[8.5px] font-bold">
                          Motor ✓
                        </span>
                        <span className="px-2 py-0.5 rounded-lg bg-[#DFECE2] text-[#193D22] text-[8.5px] font-bold">
                          Mobil Pribadi ✓
                        </span>
                        <span className="px-2 py-0.5 rounded-lg bg-[#FEF3C7] text-[#B45309] text-[8.5px] font-bold inline-flex items-center gap-0.5">
                          <Radio className="w-2.5 h-2.5" />
                          Sinyal Lemah
                        </span>
                      </div>
                    </div>
                  </div>

                  <button
                    type="button"
                    onClick={() => onChangeScreen('profil')}
                    className="w-full py-2 rounded-xl bg-[#193D22] text-white text-[10px] font-extrabold inline-flex items-center justify-center gap-1.5"
                  >
                    <PlusCircle className="w-3.5 h-3.5 text-[#E5C07B]" />
                    <span>Kirim Usulan ke Kurasi Admin</span>
                  </button>
                </div>
              </div>
            )}
          </div>

          {/* ==================== SIGNATURE 5-TAB CURVED-NOTCH BOTTOM NAV BAR ==================== */}
          <div className="absolute bottom-2 left-2.5 right-2.5 h-[62px] z-20">
            <div className="relative w-full h-full">
              {/* 1. Curved Bar Surface with Smooth Concave Notch */}
              <svg
                viewBox="0 0 300 58"
                preserveAspectRatio="none"
                className="w-full h-full drop-shadow-[0_6px_14px_rgba(20,38,24,0.14)]"
                aria-hidden="true"
              >
                <path
                  d={buildNotchPath(notchCenterX)}
                  fill="#FFFFFF"
                  stroke="#E5DEC9"
                  strokeWidth="1"
                />
              </svg>

              {/* 2. Floating Active Circle Icon inside the Notch (Exact Flutter L12292) */}
              <div
                className="absolute -top-[10px] w-[42px] h-[42px] rounded-full bg-white border-[3px] border-[#193D22] shadow-[0_6px_14px_rgba(25,61,34,0.28)] flex items-center justify-center transition-[left,transform] duration-300 ease-out pointer-events-none"
                style={{
                  left: `calc(${((activeNavIdx * 2 + 1) / 10) * 100}% - 21px)`,
                }}
              >
                <div className="w-[26px] h-[26px] rounded-full bg-[#DFECE2] flex items-center justify-center">
                  <ActiveNavIcon className="w-4 h-4 text-[#193D22]" />
                </div>
              </div>

              {/* 3. 5 Navigation Columns (Beranda, Trip Go, Check-In, Peta, Profil) */}
              <div className="absolute inset-0 pt-[14px] pb-[6px] grid grid-cols-5">
                {NAV_TABS.map((tab, idx) => {
                  const isSelected = idx === activeNavIdx;
                  const TabIcon = tab.icon;
                  return (
                    <button
                      key={tab.id}
                      type="button"
                      onClick={() => onChangeScreen(tab.id)}
                      className="flex flex-col items-center justify-end gap-0.5 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#193D22] rounded-lg"
                    >
                      <TabIcon
                        className={`w-[16px] h-[16px] transition-opacity duration-200 ${
                          isSelected ? 'opacity-0' : 'opacity-100 text-[#5A6B5D]'
                        }`}
                      />
                      <span
                        className={`text-[9px] leading-none tracking-tight transition-colors ${
                          isSelected
                            ? 'font-extrabold text-[#193D22]'
                            : 'font-semibold text-[#5A6B5D]'
                        }`}
                      >
                        {tab.label}
                      </span>
                    </button>
                  );
                })}
              </div>
            </div>
          </div>
        </div>
      </div>

      {/* Subtle Interactive Hint */}
      <div className="mt-3 flex flex-wrap items-center justify-center gap-1.5">
        <span className="inline-flex items-center gap-1 text-[11px] font-semibold text-[#5A655A]">
          <Sparkles className="w-3 h-3 text-[#B5892B]" />
          Ketuk tab di dalam ponsel atau kartu fitur di samping untuk ganti layar
        </span>
      </div>
    </div>
  );
};
