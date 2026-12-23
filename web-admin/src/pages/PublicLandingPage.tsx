import React, { useEffect, useMemo, useState } from 'react';
import {
  Compass,
  MapPin,
  Plus,
  Pause,
  Play,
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
  Search,
  Lock,
  ArrowRight,
  Calendar,
  Users,
  Menu,
  X,
} from 'lucide-react';
import { Destination } from '../types/contract';
import { MobileAppMockup, MobilePreviewScreen } from '../components/MobileAppMockup';
import {
  PublicDestinationTeaser,
  PublicDestinationTeaserModal,
} from '../components/PublicDestinationTeaserModal';
import { sanitizeSafeImageUrl } from '../utils/inputSecurity';
import { ThemeToggleButton } from '../components/ThemeToggle';

interface PublicLandingPageProps {
  destinations: Destination[];
}

const DEFAULT_HERO_SPOTLIGHTS: PublicDestinationTeaser[] = [
  {
    id: 'harau',
    name: 'Lembah Harau (Aka Barayun & Sarasah Bunta)',
    city_regency: 'Kab. Lima Puluh Kota',
    category: 'Gunung & Alam',
    image: '/assets/scenery/harau.jpg',
    description:
      'Tebing granit menjulang tinggi dengan air terjun alami, hamparan sawah hijau, dan jalur jelajah santai untuk keluarga maupun petualang.',
    vehicle: 'Motor, Mobil Pribadi, Bus',
    trekking: 'Datar / Mudah',
    signal: '4G Kuat',
    weather: '24°C · Cerah Berawan',
    operatingHours: '07.00 – 18.00 WIB',
    radiusM: 200,
    facilities: ['Parkir Luas', 'Mushola', 'Toilet', 'Spot Foto', 'Kuliner'],
  },
  {
    id: 'pagaruyung',
    name: 'Istano Basa Pagaruyung',
    city_regency: 'Kab. Tanah Datar',
    category: 'Budaya & Nagari',
    image: '/assets/scenery/pagaruyung.jpg',
    description:
      'Ikon arsitektur Rumah Gadang megah penuh ukiran filosofis Minangkabau, koleksi pusaka sejarah, dan pengalaman busana adat.',
    vehicle: 'Motor, Mobil Pribadi, Bus',
    trekking: '',
    signal: '4G Kuat',
    weather: '26°C · Cerah',
    operatingHours: '08.00 – 17.30 WIB',
    radiusM: 200,
    facilities: ['Parkir Bus', 'Mushola', 'Toilet', 'Pusat Informasi', 'Kuliner'],
  },
  {
    id: 'mandeh',
    name: 'Kawasan Bahari Terpadu Mandeh',
    city_regency: 'Kab. Pesisir Selatan',
    category: 'Pantai & Bahari',
    image: '/assets/scenery/mandeh.jpg',
    description:
      'Gugusan pulau tropis berair jernih yang tenang, ideal untuk island hopping, snorkeling, dan menikmati panorama teluk dari puncak.',
    vehicle: 'Mobil Pribadi, Perahu / Boat',
    trekking: '',
    signal: 'Sinyal Lemah',
    weather: '29°C · Cerah Berawan',
    operatingHours: '07.30 – 17.30 WIB',
    radiusM: 200,
    facilities: ['Dermaga Boat', 'Mushola', 'Toilet', 'Gazebo', 'Kuliner Laut'],
  },
  {
    id: 'jam-gadang',
    name: 'Jam Gadang & Pasar Ateh',
    city_regency: 'Kota Bukittinggi',
    category: 'Budaya & Nagari',
    image: '/assets/scenery/jam_gadang.jpg',
    description:
      'Menara jam bersejarah di jantung kota sejuk Bukittinggi yang dikelilingi plaza pejalan kaki, kuliner khas, dan pusat oleh-oleh.',
    vehicle: 'Motor, Mobil Pribadi, Bus',
    trekking: '',
    signal: '4G Kuat',
    weather: '22°C · Sejuk Berawan',
    operatingHours: '24 Jam',
    radiusM: 200,
    facilities: ['Area Pejalan Kaki', 'Mushola', 'Toilet', 'Kuliner', 'Oleh-oleh'],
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

const FALLBACK_SCENERY_IMAGES = [
  '/assets/scenery/harau.jpg',
  '/assets/scenery/activity_pagaruyung.jpg',
  '/assets/scenery/mandeh.jpg',
  '/assets/scenery/activity_lembah_anai.jpg',
  '/assets/scenery/activity_pariangan.jpg',
  '/assets/scenery/maninjau.jpg',
  '/assets/scenery/jam_gadang.jpg',
  '/assets/scenery/activity_kelok9.jpg',
];

const TRIP_GO_TEASERS = [
  {
    id: 'tg-1',
    title: 'Eksplorasi Lembah Harau & Kelok 9',
    region: 'Kab. Lima Puluh Kota',
    schedule: 'Setiap Akhir Pekan · 1 Hari',
    priceLabel: 'Mulai Rp 150.000 / orang',
    seatsLabel: 'Tersisa 4 kursi',
    image: '/assets/scenery/harau.jpg',
    tag: 'Escrow Terverifikasi',
  },
  {
    id: 'tg-2',
    title: 'Island Hopping Kawasan Mandeh',
    region: 'Kab. Pesisir Selatan',
    schedule: 'Sabtu & Minggu · Full Day',
    priceLabel: 'Mulai Rp 275.000 / orang',
    seatsLabel: 'Tersisa 3 kursi',
    image: '/assets/scenery/mandeh.jpg',
    tag: 'Pemandu Bersertifikat',
  },
  {
    id: 'tg-3',
    title: 'Jejak Budaya Pagaruyung & Pariangan',
    region: 'Kab. Tanah Datar',
    schedule: 'Jumat – Minggu · 1 Hari',
    priceLabel: 'Mulai Rp 185.000 / orang',
    seatsLabel: 'Tersisa 5 kursi',
    image: '/assets/scenery/activity_pariangan.jpg',
    tag: 'e-Tiket & Grup Chat',
  },
] as const;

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
    desc: 'Jelajahi jalur trekking tanpa sinyal internet, lengkap dengan pengingat keluar jalur & pencarian RM/SPBU/Masjid searah rute.',
    targetScreen: 'peta',
    matchScreens: ['peta'],
  },
  {
    icon: Camera,
    title: 'Paspor Digital & Kartu Share Foto 4:5',
    desc: 'Kumpulkan stempel destinasi ikonik, naikkan 5 Level Petualang & 3 Tier Kontributor, lalu bagikan pencapaian memakai foto perjalananmu sendiri.',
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
      'Eksplorasi visual imersif setiap sudut destinasi secara jernih sebelum berangkat langsung dari layar ponselmu di Aplikasi WISGO.',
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
    title: 'Siaga SOS, BMKG & Alat Bantu Offline',
    description:
      'Pencarian nomor darurat lintas wilayah siap panggil langsung (Direct Call), berita wisata & peringatan cuaca live, plus sirine & senter Morse offline.',
    icon: '/assets/icons/ikon-kategori/cat_darurat.png',
    tint: 'bg-[#FBF0EC]',
  },
  {
    title: 'Kamus Audio Bahasa & Etika Lokal',
    description:
      'Kamus frasa bahasa daerah berbasis suara lengkap dengan panduan sopan santun dan adat setempat agar perjalanan lebih berkesan.',
    icon: '/assets/icons/ikon-kategori/cat_kamus.png',
    tint: 'bg-[#F8F3E6]',
  },
];

const GUIDE_STEPS = {
  wisatawan: [
    {
      step: '01',
      title: 'Intip Destinasi & Cek Medan di Web',
      description:
        'Cari destinasi tujuanmu di halaman ini untuk mengecek akses kendaraan, kondisi sinyal, cuaca, dan fasilitas utama secara cepat.',
    },
    {
      step: '02',
      title: 'Unduh Aplikasi WISGO (Gratis)',
      description:
        'Pasang aplikasi WISGO di ponselmu untuk membuka Peta Offline tanpa sinyal, Panorama 360° interaktif, dan Rute Searah (Shunlu).',
    },
    {
      step: '03',
      title: 'Check-In GPS & Kumpulkan Stempel',
      description:
        'Saat tiba di lokasi, lakukan check-in GPS untuk meraih poin XP, stempel Paspor Digital, naik level, dan bagikan kartu pencapaian berlatar foto sendiri.',
    },
    {
      step: '04',
      title: 'Jelajah Aman dengan SOS & Kamus',
      description:
        'Gunakan Kamus Audio Bahasa Daerah saat berinteraksi dengan warga lokal, serta manfaatkan Direct Call darurat, sirine, dan senter Morse.',
    },
  ],
  kontributor: [
    {
      step: '01',
      title: 'Usulkan Destinasi Hidden Gem',
      description:
        'Menemukan tempat wisata baru yang belum terdaftar? Kirim foto, titik GPS, akses jalan, dan tips kelestarian langsung dari aplikasi.',
    },
    {
      step: '02',
      title: 'Perbarui Info Kondisi Lapangan',
      description:
        'Bantu wisatawan lain lewat ulasan jujur atau laporan kondisi terkini (seperti penutupan sementara atau cuaca ekstrem).',
    },
    {
      step: '03',
      title: 'Raih 3 Tingkatan Tier Kontributor',
      description:
        'Setiap kontribusi terverifikasi menaikkan reputasimu dari Kontributor Pemula, Kontributor Aktif, hingga Kontributor Utama.',
    },
    {
      step: '04',
      title: 'Gabung atau Selenggarakan Trip Go',
      description:
        'Ikuti open trip ber-Escrow aman atau daftarkan diri sebagai penyelenggara Trip Go terverifikasi untuk memandu wisatawan.',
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
    question: 'Apa bedanya melihat di website ini dengan di Aplikasi WISGO?',
    answer:
      'Website ini memudahkan kamu mencari referensi awal destinasi, mengecek kesiapan medan (akses kendaraan, sinyal, cuaca), dan melihat cuplikan Trip Go. Untuk navigasi Peta Offline tanpa sinyal, Panorama 360° interaktif, Check-In Stempel Paspor GPS, Grup Chat Trip Go, Kamus Audio, dan Sirine/Morse SOS, seluruhnya tersedia penuh di Aplikasi Wisatawan WISGO.',
  },
  {
    question: 'Bisakah wisatawan mengusulkan destinasi baru atau hidden gem?',
    answer:
      'Tentu. Lewat fitur Usul Destinasi di aplikasi WISGO, wisatawan dapat mengirimkan lokasi baru lengkap dengan foto, titik GPS, kategori, akses kendaraan, kondisi sinyal, fasilitas, dan tips adat. Setelah diverifikasi, lokasi akan tayang dan pengusul memperoleh kredit Kontributor.',
  },
  {
    question: 'Bagaimana keamanan pembayaran dan koordinasi di Trip Go?',
    answer:
      'Setiap penyelenggara Trip Go wajib melewati verifikasi identitas (e-KTP, SK Pokdarwis, dan Sertifikat Pemandu). Dana peserta ditampung aman di rekening Escrow WISGO, tiket diterbitkan sebagai e-Tiket digital, kontak darurat tercatat, dan koordinasi berlangsung 100% di dalam Grup Chat In-App WISGO.',
  },
  {
    question: 'Bagaimana jika terjadi keadaan darurat di area tanpa sinyal (blank spot)?',
    answer:
      'Mode Siaga SOS di aplikasi WISGO tetap berfungsi tanpa internet dengan alat bantu fisik Sirine Darurat dan Senter Sinyal SOS Morse, serta menyediakan akses cepat panggilan langsung (Direct Call) ke 112, 115, dan nomor instansi darurat resmi di setiap daerah.',
  },
];

function mapCategoryBucket(rawCategory: string): string {
  const lower = (rawCategory || '').toLowerCase();
  if (lower.includes('air terjun')) return 'Air Terjun';
  if (lower.includes('pantai') || lower.includes('bahari') || lower.includes('pulau')) {
    return 'Pantai & Bahari';
  }
  if (lower.includes('budaya') || lower.includes('nagari') || lower.includes('sejarah')) {
    return 'Budaya & Nagari';
  }
  if (lower.includes('hidden')) return 'Hidden Gem';
  if (lower.includes('religi') || lower.includes('masjid')) return 'Religi';
  if (lower.includes('kuliner')) return 'Kuliner';
  return 'Gunung & Alam';
}

export const PublicLandingPage: React.FC<PublicLandingPageProps> = ({ destinations }) => {
  const [guideTab, setGuideTab] = useState<'wisatawan' | 'kontributor'>('wisatawan');
  const [activeSpotlightIdx, setActiveSpotlightIdx] = useState<number>(0);
  const [isSpotlightPaused, setIsSpotlightPaused] = useState<boolean>(false);
  const [isSpotlightHovered, setIsSpotlightHovered] = useState<boolean>(false);
  const [showIntroVideo, setShowIntroVideo] = useState<boolean>(false);
  const [mobileNavOpen, setMobileNavOpen] = useState<boolean>(false);
  const [activeAppScreen, setActiveAppScreen] = useState<MobilePreviewScreen>('beranda');
  const [downloadNotice, setDownloadNotice] = useState<string>('');
  const [heroSearchInput, setHeroSearchInput] = useState<string>('');
  const [gallerySearch, setGallerySearch] = useState<string>('');
  const [selectedCategory, setSelectedCategory] = useState<string>('Semua');
  const [showAllTeasers, setShowAllTeasers] = useState<boolean>(false);
  const [selectedTeaser, setSelectedTeaser] = useState<PublicDestinationTeaser | null>(null);
  const [isHeaderScrolled, setIsHeaderScrolled] = useState<boolean>(false);
  const [scrollProgress, setScrollProgress] = useState<number>(0);
  const [showBackToTop, setShowBackToTop] = useState<boolean>(false);
  const [activeNavSection, setActiveNavSection] = useState<string>('destinasi');

  useEffect(() => {
    const onScroll = () => {
      const y = window.scrollY;
      const docHeight = document.documentElement.scrollHeight - window.innerHeight;
      setIsHeaderScrolled(y > 28);
      setShowBackToTop(y > 380);
      setScrollProgress(docHeight > 0 ? Math.min(1, Math.max(0, y / docHeight)) : 0);
    };
    onScroll();
    window.addEventListener('scroll', onScroll, { passive: true });
    return () => window.removeEventListener('scroll', onScroll);
  }, []);

  useEffect(() => {
    if (!showIntroVideo && !mobileNavOpen) return;
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        setShowIntroVideo(false);
        setMobileNavOpen(false);
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [showIntroVideo, mobileNavOpen]);

  useEffect(() => {
    const nodes = Array.from(document.querySelectorAll<HTMLElement>('[data-reveal]'));
    if (nodes.length === 0) return;

    const prefersReduced =
      typeof window !== 'undefined' &&
      window.matchMedia?.('(prefers-reduced-motion: reduce)').matches;

    if (prefersReduced || typeof IntersectionObserver === 'undefined') {
      nodes.forEach((node) => node.setAttribute('data-revealed', 'true'));
      return;
    }

    const revealObserver = new IntersectionObserver(
      (entries) => {
        entries.forEach((entry) => {
          if (entry.isIntersecting) {
            entry.target.setAttribute('data-revealed', 'true');
            revealObserver.unobserve(entry.target);
          }
        });
      },
      { rootMargin: '0px 0px -8% 0px', threshold: 0.08 }
    );

    nodes.forEach((node) => {
      if (node.getAttribute('data-revealed') === 'true') return;
      const rect = node.getBoundingClientRect();
      if (rect.top < window.innerHeight * 0.96 && rect.bottom > 0) {
        node.setAttribute('data-revealed', 'true');
      } else {
        revealObserver.observe(node);
      }
    });

    return () => revealObserver.disconnect();
  }, [showAllTeasers, selectedCategory, gallerySearch, guideTab, destinations]);

  useEffect(() => {
    const sectionIds = ['destinasi', 'aplikasi', 'tentang', 'trip-go', 'panduan', 'faq'];
    const elements = sectionIds
      .map((id) => document.getElementById(id))
      .filter((el): el is HTMLElement => Boolean(el));
    if (elements.length === 0 || typeof IntersectionObserver === 'undefined') return;

    const observer = new IntersectionObserver(
      (entries) => {
        const visible = entries
          .filter((entry) => entry.isIntersecting)
          .sort((a, b) => b.intersectionRatio - a.intersectionRatio);
        if (visible[0]?.target?.id) {
          setActiveNavSection(visible[0].target.id);
        }
      },
      { rootMargin: '-25% 0px -55% 0px', threshold: [0.1, 0.35, 0.6] }
    );

    elements.forEach((el) => observer.observe(el));
    return () => observer.disconnect();
  }, []);

  useEffect(() => {
    if (isSpotlightPaused || isSpotlightHovered) return;
    if (
      typeof window !== 'undefined' &&
      window.matchMedia?.('(prefers-reduced-motion: reduce)').matches
    ) {
      return;
    }
    const timer = window.setInterval(() => {
      setActiveSpotlightIdx((prev) => (prev + 1) % DEFAULT_HERO_SPOTLIGHTS.length);
    }, 6000);
    return () => window.clearInterval(timer);
  }, [isSpotlightPaused, isSpotlightHovered]);

  const publicDestinations: PublicDestinationTeaser[] = useMemo(() => {
    const activeDests = (destinations || []).filter((d) => {
      if (d.operational_status === 'permanently_closed') return false;
      const status = (d.verification_status || '').trim().toLowerCase();
      return !status || status === 'verified' || status === 'approved';
    });

    if (activeDests.length === 0) return DEFAULT_HERO_SPOTLIGHTS;

    return activeDests.map((d, idx) => {
      const candidateImg =
        sanitizeSafeImageUrl(d.cover_image) ||
        sanitizeSafeImageUrl(d.gallery_images?.[0]) ||
        FALLBACK_SCENERY_IMAGES[idx % FALLBACK_SCENERY_IMAGES.length];

      return {
        id: d.id,
        name: d.name,
        city_regency: d.city_regency || 'Nusantara',
        category: d.category || mapCategoryBucket(d.category),
        image: candidateImg,
        description:
          d.description ||
          'Destinasi wisata pilihan yang dilengkapi panduan kesiapan medan, cuaca, dan akses lokasi di ekosistem WISGO.',
        vehicle: d.medan_indicator?.vehicle_access || 'Motor, Mobil Pribadi',
        trekking: d.medan_indicator?.trekking_level || '',
        signal: d.medan_indicator?.cellular_signal || '4G Kuat',
        weather: d.weather
          ? `${d.weather.temperature_c}°C · ${d.weather.condition}`
          : '26°C · Cerah Berawan',
        operatingHours: d.opening_hours || '08.00 – 17.30 WIB',
        radiusM: d.checkin_radius_m ?? 200,
        facilities: Array.isArray(d.medan_indicator?.facilities_list)
          ? d.medan_indicator.facilities_list
          : [],
      };
    });
  }, [destinations]);

  const heroSpotlights: PublicDestinationTeaser[] = useMemo(() => {
    if (!destinations || destinations.length === 0) return DEFAULT_HERO_SPOTLIGHTS;
    return DEFAULT_HERO_SPOTLIGHTS.map((preset, idx) => {
      const matched =
        publicDestinations.find((d) =>
          d.name.toLowerCase().includes(preset.id.replace('-', ' '))
        ) || (idx === 0 ? publicDestinations[0] : undefined);
      if (!matched) return preset;
      return {
        ...preset,
        id: matched.id,
        name: matched.name || preset.name,
        city_regency: matched.city_regency || preset.city_regency,
        category: matched.category || preset.category,
        description: matched.description || preset.description,
        vehicle: matched.vehicle || preset.vehicle,
        trekking: matched.trekking ?? preset.trekking,
        signal: matched.signal || preset.signal,
        weather: matched.weather || preset.weather,
        operatingHours: matched.operatingHours || preset.operatingHours,
        radiusM: matched.radiusM ?? preset.radiusM,
        facilities: matched.facilities.length > 0 ? matched.facilities : preset.facilities,
      };
    });
  }, [destinations, publicDestinations]);

  const filteredTeasers = useMemo(() => {
    const q = gallerySearch.trim().toLowerCase();
    return publicDestinations.filter((item) => {
      const matchCat =
        selectedCategory === 'Semua' ||
        item.category.toLowerCase() === selectedCategory.toLowerCase() ||
        mapCategoryBucket(item.category).toLowerCase() === selectedCategory.toLowerCase();
      if (!matchCat) return false;
      if (!q) return true;
      return (
        item.name.toLowerCase().includes(q) ||
        item.city_regency.toLowerCase().includes(q) ||
        item.category.toLowerCase().includes(q) ||
        item.description.toLowerCase().includes(q)
      );
    });
  }, [publicDestinations, gallerySearch, selectedCategory]);

  const visibleTeasers = showAllTeasers ? filteredTeasers : filteredTeasers.slice(0, 8);
  const hiddenRemainingCount = Math.max(0, filteredTeasers.length - visibleTeasers.length);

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

  const handleRequestDownloadApp = (customReason?: string) => {
    setDownloadNotice(
      customReason ||
        'Paket rilis Android WISGO tersedia gratis melalui kanal distribusi resmi tim WISGO & mitra pariwisata setempat.'
    );
    scrollToSection('unduh-aplikasi');
  };

  const handleHeroSearchSubmit = (e: React.FormEvent<HTMLFormElement>) => {
    e.preventDefault();
    setGallerySearch(heroSearchInput.trim());
    setSelectedCategory('Semua');
    scrollToSection('destinasi');
  };

  const navLinks = [
    { id: 'destinasi', label: 'Destinasi' },
    { id: 'aplikasi', label: 'Aplikasi WISGO' },
    { id: 'tentang', label: 'Fitur' },
    { id: 'trip-go', label: 'Trip Go' },
    { id: 'panduan', label: 'Panduan' },
    { id: 'faq', label: 'FAQ' },
  ] as const;

  return (
    <div className="min-h-screen bg-[linear-gradient(145deg,#DCEADF_0%,#F6F3EC_42%,#EFE8D6_100%)] text-[#1B1F1A] font-sans antialiased selection:bg-[#234B24]/15 selection:text-[#234B24] overflow-x-clip">
      {/* 1. MORPHING FLOATING CAPSULE HEADER DENGAN ANIMASI LOGO & PROGRESS */}
      <header
        className={`sticky top-0 z-40 transition-[padding] duration-500 ease-[cubic-bezier(0.22,1,0.36,1)] ${
          isHeaderScrolled ? 'pt-2.5 px-3 sm:px-5' : 'pt-0 px-0'
        }`}
      >
        <div
          className={`relative overflow-hidden mx-auto flex items-center justify-between gap-4 transition-[max-width,height,border-radius,background-color,box-shadow,border-color,padding] duration-500 ease-[cubic-bezier(0.22,1,0.36,1)] ${
            isHeaderScrolled
              ? 'max-w-5xl h-[58px] px-4 sm:px-5 rounded-full bg-white/90 backdrop-blur-xl border border-[#234B24]/15 shadow-[0_14px_38px_rgba(35,75,36,0.12)]'
              : 'max-w-full h-[74px] px-4 sm:px-8 rounded-none bg-[#F6F3EC]/85 backdrop-blur-md border-b border-[#234B24]/10 shadow-none'
          }`}
        >
          <div className="w-full max-w-6xl mx-auto flex items-center justify-between gap-4">
            <button
              type="button"
              onClick={scrollToTop}
              className="group flex items-center gap-3 shrink-0 text-left rounded-full pr-2 py-1"
            >
              <div className="wisgo-logo-wrap">
                <span className="wisgo-logo-halo" aria-hidden="true" />
                <span className="wisgo-logo-ring" aria-hidden="true" />
                <div
                  className={`wisgo-logo-emblem rounded-full bg-[#F6F3EC] border border-[#234B24]/20 flex items-center justify-center p-1.5 shadow-sm transition-[width,height] duration-300 ${
                    isHeaderScrolled ? 'w-9 h-9' : 'w-10 h-10'
                  }`}
                >
                  <img
                    src="/assets/synced/logo_icon.png"
                    alt="Logo Resmi WISGO"
                    width={26}
                    height={26}
                    className="w-full h-full object-contain"
                    onError={(e) => {
                      (e.target as HTMLImageElement).src = '/logo_icon.png';
                    }}
                  />
                </div>
              </div>
              <div className="flex flex-col">
                <span className="font-extrabold text-sm tracking-tight text-[#234B24] leading-none group-hover:text-[#193D22] group-hover:tracking-normal transition-[color,letter-spacing] duration-300">
                  WISGO
                </span>
                <span className="text-[10px] font-bold text-[#B5892B] tracking-[0.14em] uppercase mt-0.5">
                  SMART TOURISM
                </span>
              </div>
            </button>

            <nav
              aria-label="Navigasi Utama WISGO"
              className={`hidden md:flex items-center gap-1 p-1 rounded-full border text-xs font-semibold text-[#4A5248] transition-colors duration-300 ${
                isHeaderScrolled
                  ? 'bg-[#F6F3EC]/80 border-[#234B24]/10'
                  : 'bg-white/70 border-[#234B24]/10 shadow-xs'
              }`}
            >
              {navLinks.map((link) => {
                const isActive = activeNavSection === link.id;
                return (
                  <a
                    key={link.id}
                    href={`#${link.id}`}
                    aria-current={isActive ? 'location' : undefined}
                    onClick={(e) => {
                      e.preventDefault();
                      setActiveNavSection(link.id);
                      scrollToSection(link.id);
                    }}
                    className={`px-3.5 py-1.5 rounded-full transition-all duration-300 ${
                      isActive
                        ? 'bg-[#234B24] text-white shadow-[0_4px_12px_rgba(35,75,36,0.25)]'
                        : 'text-[#4A5248] hover:text-[#234B24] hover:bg-[#234B24]/5'
                    }`}
                  >
                    {link.label}
                  </a>
                );
              })}
            </nav>

            <div className="flex items-center gap-2 shrink-0">
              <ThemeToggleButton variant="header" />
              <a
                href="#unduh-aplikasi"
                onClick={(e) => {
                  e.preventDefault();
                  scrollToSection('unduh-aplikasi');
                }}
                className="wisgo-btn-shine px-3.5 sm:px-5 py-2 rounded-full bg-[#234B24] hover:bg-[#193D22] hover:-translate-y-0.5 active:scale-[0.98] text-white text-xs font-bold shadow-[0_6px_18px_rgba(35,75,36,0.22)] transition-[background-color,transform,box-shadow] duration-200 inline-flex items-center gap-1.5"
              >
                <Download className="w-3.5 h-3.5 text-[#A7F3D0]" aria-hidden="true" />
                <span className="hidden xs:inline sm:inline">Unduh Aplikasi</span>
                <span className="xs:hidden sm:hidden">Unduh</span>
              </a>
              <button
                type="button"
                aria-label={mobileNavOpen ? 'Tutup menu navigasi' : 'Buka menu navigasi'}
                aria-expanded={mobileNavOpen}
                onClick={() => setMobileNavOpen((prev) => !prev)}
                className="md:hidden w-9 h-9 rounded-full bg-white/90 border border-[#234B24]/15 text-[#234B24] flex items-center justify-center shadow-xs active:scale-95 transition-[background-color,transform]"
              >
                {mobileNavOpen ? (
                  <X className="w-4 h-4" aria-hidden="true" />
                ) : (
                  <Menu className="w-4 h-4" aria-hidden="true" />
                )}
              </button>
            </div>
          </div>

          {/* Reading progress hairline (forest → emerald → gold WISGO) */}
          <div
            aria-hidden="true"
            style={{ transform: `scaleX(${scrollProgress})` }}
            className="origin-left absolute bottom-0 inset-x-0 h-[2.5px] bg-gradient-to-r from-[#234B24] via-[#1E9E5A] to-[#B5892B] pointer-events-none transition-transform duration-150 ease-out"
          />
        </div>
      </header>

      {/* 2. HERO SECTION — CARI WISATA + INTIP DESTINASI + AJAKAN APLIKASI */}
      <section className="relative pt-10 pb-14 sm:pt-14 sm:pb-18 lg:pt-16 lg:pb-20 overflow-hidden bg-[radial-gradient(ellipse_80%_70%_at_12%_15%,rgba(30,158,90,0.14),transparent_60%),radial-gradient(ellipse_65%_60%_at_88%_18%,rgba(181,137,43,0.13),transparent_58%)]">
        {/* Ambient soft atmosphere strictly within WISGO forest & gold palette */}
        <div aria-hidden="true" className="pointer-events-none absolute inset-0 overflow-hidden">
          <div className="wisgo-ambient-orb absolute -top-24 -left-24 w-96 h-96 rounded-full bg-[#1E9E5A]/15 blur-3xl" />
          <div className="wisgo-ambient-orb absolute top-12 -right-24 w-[28rem] h-[28rem] rounded-full bg-[#B5892B]/14 blur-3xl" />
        </div>

        <div className="relative max-w-6xl mx-auto px-4 sm:px-6">
          <div className="grid grid-cols-1 lg:grid-cols-12 gap-10 lg:gap-12 items-start">
            {/* Kolom Kiri: Headline + Kotak Pencarian Wisata Cepat */}
            <div className="lg:col-span-7 space-y-6 pt-1 sm:pt-3">
              <div
                style={{ '--stagger': 0 } as React.CSSProperties}
                className="wisgo-hero-stagger inline-flex items-center gap-2 px-3.5 py-1.5 rounded-full bg-white/90 border border-[#234B24]/15 shadow-xs text-[11px] font-bold tracking-wider uppercase text-[#234B24]"
              >
                <span className="relative flex h-2 w-2">
                  <span className="animate-ping absolute inline-flex h-full w-full rounded-full bg-[#1E9E5A] opacity-60" />
                  <span className="relative inline-flex rounded-full h-2 w-2 bg-[#1E9E5A]" />
                </span>
                <span>Panduan &amp; Aplikasi Wisata Cerdas Nusantara</span>
              </div>

              <h1
                style={{ '--stagger': 1 } as React.CSSProperties}
                className="wisgo-hero-stagger text-4xl sm:text-5xl lg:text-[52px] font-extrabold tracking-[-0.03em] text-[#1E3B1F] leading-[1.08] text-balance"
              >
                Jelajahi Nusantara Lebih Cerdas Bersama{' '}
                <span className="wisgo-gold-text">WISGO</span>
              </h1>

              <p
                style={{ '--stagger': 2 } as React.CSSProperties}
                className="wisgo-hero-stagger text-sm sm:text-[15px] text-[#4A5248] leading-relaxed max-w-xl"
              >
                Intip destinasi impian lengkap dengan info akses kendaraan, kondisi sinyal, dan
                cuaca lapangan. Penasaran lebih jauh? Buka <strong className="text-[#1E3B1F]">Peta Offline</strong>,{' '}
                <strong className="text-[#1E3B1F]">Panorama 360°</strong>, <strong className="text-[#1E3B1F]">Paspor Digital</strong>, hingga{' '}
                <strong className="text-[#1E3B1F]">Trip Go ber-Escrow</strong> langsung di Aplikasi WISGO.
              </p>

              {/* Pencarian Wisata Cepat */}
              <form
                onSubmit={handleHeroSearchSubmit}
                style={{ '--stagger': 3 } as React.CSSProperties}
                className="wisgo-hero-stagger max-w-xl bg-white rounded-full p-1.5 border border-[#234B24]/15 shadow-[0_10px_30px_rgba(35,75,36,0.08)] focus-within:border-[#234B24]/45 focus-within:shadow-[0_12px_34px_rgba(35,75,36,0.14)] transition-[border-color,box-shadow] flex items-center gap-2"
              >
                <div className="flex-1 flex items-center gap-2.5 pl-3.5 min-w-0">
                  <Search className="w-4 h-4 text-[#5A655A] shrink-0" aria-hidden="true" />
                  <label htmlFor="hero-destination-search" className="visually-hidden">
                    Cari destinasi wisata
                  </label>
                  <input
                    id="hero-destination-search"
                    name="q"
                    type="search"
                    autoComplete="off"
                    value={heroSearchInput}
                    onChange={(e) => setHeroSearchInput(e.target.value)}
                    placeholder="Cari wisata: Lembah Harau, Mandeh, Pagaruyung…"
                    className="w-full bg-transparent text-xs sm:text-sm text-[#1B1F1A] placeholder:text-[#767676] focus-visible:outline-none"
                  />
                </div>
                <button
                  type="submit"
                  className="wisgo-btn-shine px-5 py-2.5 rounded-full bg-[#234B24] hover:bg-[#193D22] active:scale-[0.98] text-white text-xs font-bold transition-[background-color,transform] shrink-0 inline-flex items-center gap-1.5"
                >
                  <span>Cari Wisata</span>
                  <ArrowRight className="w-3.5 h-3.5" aria-hidden="true" />
                </button>
              </form>

              {/* Baris Tombol Aksi */}
              <div
                style={{ '--stagger': 4 } as React.CSSProperties}
                className="wisgo-hero-stagger flex flex-wrap items-center gap-3"
              >
                <a
                  href="#destinasi"
                  onClick={(e) => {
                    e.preventDefault();
                    scrollToSection('destinasi');
                  }}
                  className="px-5 py-2.5 rounded-full bg-white hover:bg-[#F6F3EC] text-[#234B24] border border-[#234B24]/15 text-xs font-bold shadow-xs transition-colors inline-flex items-center gap-2"
                >
                  <Compass className="w-3.5 h-3.5" aria-hidden="true" />
                  <span>Intip Destinasi Populer</span>
                </a>
                <a
                  href="#aplikasi"
                  onClick={(e) => {
                    e.preventDefault();
                    scrollToSection('aplikasi');
                  }}
                  className="px-5 py-2.5 rounded-full bg-[#F26B4B]/15 hover:bg-[#F26B4B]/20 text-[#C2410C] text-xs font-bold transition-colors inline-flex items-center gap-2"
                >
                  <Smartphone className="w-3.5 h-3.5" aria-hidden="true" />
                  <span>Lihat Tampilan Aplikasi</span>
                </a>
                <button
                  type="button"
                  onClick={() => setShowIntroVideo(true)}
                  className="wisgo-press px-5 py-2.5 rounded-full bg-[#234B24] hover:bg-[#193D22] text-white text-xs font-bold shadow-xs inline-flex items-center gap-2"
                >
                  <Play className="w-3.5 h-3.5 text-[#A7F3D0]" aria-hidden="true" />
                  <span>Tonton Video Pengenalan</span>
                </button>
              </div>

              {/* 4 Kartu Statistik Ringkas */}
              <div
                style={{ '--stagger': 5 } as React.CSSProperties}
                className="wisgo-hero-stagger grid grid-cols-2 sm:grid-cols-4 gap-3 pt-2"
              >
                <div className="wisgo-card-interactive bg-white/95 rounded-2xl p-4 border border-[#234B24]/10 shadow-[0_4px_20px_rgba(35,75,36,0.04)]">
                  <div className="text-2xl font-extrabold text-[#234B24] leading-none tabular-nums">
                    {publicDestinations.length}+
                  </div>
                  <div className="text-[11px] font-bold text-[#1B1F1A] mt-2">
                    Destinasi Aktif
                  </div>
                  <div className="text-[10px] text-[#5A655A] mt-0.5">
                    Terverifikasi Resmi
                  </div>
                </div>

                <div className="wisgo-card-interactive bg-white/95 rounded-2xl p-4 border border-[#234B24]/10 shadow-[0_4px_20px_rgba(35,75,36,0.04)]">
                  <div className="text-2xl font-extrabold text-[#234B24] leading-none tabular-nums">
                    360°
                  </div>
                  <div className="text-[11px] font-bold text-[#1B1F1A] mt-2">
                    Panorama Virtual
                  </div>
                  <div className="text-[10px] text-[#5A655A] mt-0.5">
                    Tersedia di Aplikasi
                  </div>
                </div>

                <div className="wisgo-card-interactive bg-white/95 rounded-2xl p-4 border border-[#234B24]/10 shadow-[0_4px_20px_rgba(35,75,36,0.04)]">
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

                <div className="wisgo-card-interactive bg-white/95 rounded-2xl p-4 border border-[#234B24]/10 shadow-[0_4px_20px_rgba(35,75,36,0.04)]">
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
            <div
              style={{ '--stagger': 2 } as React.CSSProperties}
              className="wisgo-hero-stagger lg:col-span-5 space-y-3"
              onMouseEnter={() => setIsSpotlightHovered(true)}
              onMouseLeave={() => setIsSpotlightHovered(false)}
              onFocusCapture={() => setIsSpotlightHovered(true)}
              onBlurCapture={() => setIsSpotlightHovered(false)}
            >
              <div className="bg-white rounded-3xl overflow-hidden border border-[#234B24]/10 shadow-[0_18px_46px_rgba(35,75,36,0.1)]">
                <div className="group relative h-56 w-full overflow-hidden bg-[#1B3B1C]">
                  <img
                    key={activeSpotlight.id}
                    src={activeSpotlight.image}
                    alt={activeSpotlight.name}
                    width={640}
                    height={360}
                    fetchPriority="high"
                    className="wisgo-page-enter w-full h-full object-cover group-hover:scale-105 transition-transform duration-700"
                  />
                  <div className="absolute inset-0 bg-gradient-to-t from-[#163017]/90 via-[#163017]/20 to-transparent" />
                  <div className="absolute top-4 left-4 right-4 flex items-center justify-between gap-2">
                    <span className="px-3 py-1 rounded-full text-[11px] font-bold bg-[#234B24]/90 text-white backdrop-blur-sm">
                      Terverifikasi Resmi
                    </span>
                    <div className="flex items-center gap-1.5">
                      <span className="px-3 py-1 rounded-full text-[11px] font-bold bg-white/95 text-[#234B24] shadow-sm">
                        {activeSpotlight.category}
                      </span>
                      <button
                        type="button"
                        onClick={() => setIsSpotlightPaused((prev) => !prev)}
                        aria-label={
                          isSpotlightPaused
                            ? 'Putar pergantian destinasi unggulan otomatis'
                            : 'Jeda pergantian destinasi unggulan otomatis'
                        }
                        title={isSpotlightPaused ? 'Putar slide' : 'Jeda slide'}
                        className="w-7 h-7 rounded-full bg-black/40 hover:bg-black/60 backdrop-blur-sm text-white flex items-center justify-center transition-colors"
                      >
                        {isSpotlightPaused ? (
                          <Play className="w-3 h-3" aria-hidden="true" />
                        ) : (
                          <Pause className="w-3 h-3" aria-hidden="true" />
                        )}
                      </button>
                    </div>
                  </div>
                  <div className="absolute bottom-4 left-5 right-5 text-white">
                    <h2 className="text-lg font-extrabold leading-tight">
                      {activeSpotlight.name}
                    </h2>
                    <p className="text-xs text-white/85 flex items-center gap-1.5 mt-1">
                      <MapPin className="w-3.5 h-3.5 text-[#A7F3D0] shrink-0" aria-hidden="true" />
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
                        className={`px-2 py-1.5 rounded-xl text-[10px] font-bold truncate border transition-colors ${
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
                    onClick={() => setSelectedTeaser(activeSpotlight)}
                    className="wisgo-btn-shine w-full py-3 rounded-full bg-[#234B24] hover:bg-[#193D22] text-white text-xs font-extrabold shadow-sm transition-colors flex items-center justify-center gap-2"
                  >
                    <Compass className="w-3.5 h-3.5 text-[#A7F3D0]" aria-hidden="true" />
                    <span>Intip Detail &amp; Fitur Destinasi</span>
                    <ArrowRight className="w-3.5 h-3.5" aria-hidden="true" />
                  </button>
                </div>
              </div>
            </div>
          </div>
        </div>
      </section>

      {/* 3. GALERI DESTINASI INTERAKTIF (TEASER: CARI, FILTER, KLIK UNTUK INTIP → UNDUH APP) */}
      <section id="destinasi" className="py-16 sm:py-20 bg-white/60 border-y border-[#234B24]/10">
        <div className="max-w-6xl mx-auto px-4 sm:px-6 space-y-8">
          <div data-reveal="" className="max-w-2xl mx-auto text-center space-y-3">
            <span className="text-[11px] font-extrabold tracking-widest uppercase text-[#B5892B] block">
              Eksplorasi Destinasi Pilihan
            </span>
            <h2 className="text-3xl sm:text-4xl font-extrabold tracking-[-0.025em] text-[#1E3B1F] text-balance">
              Intip Destinasi Wisata, Cek Medannya Sebelum Berangkat
            </h2>
            <p className="text-xs sm:text-sm text-[#5A655A] leading-relaxed">
              Pilih kategori atau cari lokasi incaranmu, lalu klik kartu untuk melihat pratinjau
              singkat. Peta Offline, Panorama 360°, dan Check-In GPS terbuka penuh di Aplikasi WISGO.
            </p>
          </div>

          {/* Filter Kategori + Input Pencarian Galeri */}
          <div className="space-y-4">
            <div className="max-w-md mx-auto relative">
              <Search
                className="w-4 h-4 text-[#5A655A] absolute left-4 top-1/2 -translate-y-1/2 pointer-events-none"
                aria-hidden="true"
              />
              <label htmlFor="gallery-destination-search" className="visually-hidden">
                Filter destinasi berdasarkan nama atau kabupaten/kota
              </label>
              <input
                id="gallery-destination-search"
                name="gallery_q"
                type="search"
                autoComplete="off"
                value={gallerySearch}
                onChange={(e) => setGallerySearch(e.target.value)}
                placeholder="Filter nama destinasi atau kab/kota…"
                className="w-full h-11 pl-10 pr-10 rounded-full bg-white border border-[#234B24]/15 text-xs font-medium text-[#1B1F1A] shadow-xs focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#234B24]"
              />
              {gallerySearch && (
                <button
                  type="button"
                  aria-label="Hapus pencarian destinasi"
                  onClick={() => setGallerySearch('')}
                  className="absolute right-3 top-1/2 -translate-y-1/2 p-1 rounded-full text-[#5A655A] hover:bg-[#F6F3EC]"
                >
                  <X className="w-3.5 h-3.5" aria-hidden="true" />
                </button>
              )}
            </div>

            <div className="flex flex-wrap items-center justify-center gap-2">
              <button
                type="button"
                onClick={() => {
                  setSelectedCategory('Semua');
                  setShowAllTeasers(false);
                }}
                className={`px-4 py-2 rounded-full text-xs font-bold border transition-colors ${
                  selectedCategory === 'Semua'
                    ? 'bg-[#234B24] text-white border-[#234B24] shadow-xs'
                    : 'bg-white text-[#1E3B1F] border-[#234B24]/15 hover:border-[#234B24]/35'
                }`}
              >
                <span className="tabular-nums">Semua ({publicDestinations.length})</span>
              </button>
              {SHOWCASE_CATEGORIES.map((cat) => {
                const isSelected = selectedCategory === cat.name;
                return (
                  <button
                    key={cat.name}
                    type="button"
                    onClick={() => {
                      setSelectedCategory(cat.name);
                      setShowAllTeasers(false);
                    }}
                    className={`inline-flex items-center gap-2 px-4 py-2 rounded-full border text-xs font-bold transition-all duration-200 ${
                      isSelected
                        ? 'bg-[#234B24] text-white border-[#234B24] shadow-xs'
                        : 'bg-white text-[#1E3B1F] border-[#234B24]/15 hover:border-[#234B24]/35 hover:-translate-y-0.5'
                    }`}
                  >
                    <img
                      src={cat.icon}
                      alt=""
                      width={16}
                      height={16}
                      className="w-4 h-4 object-contain shrink-0"
                    />
                    <span>{cat.name}</span>
                  </button>
                );
              })}
            </div>
          </div>

          {/* Grid Kartu Destinasi Interaktif (Maks 8 Teaser di Web) */}
          {visibleTeasers.length === 0 ? (
            <div className="p-8 rounded-3xl bg-white border border-dashed border-[#CFD8BE] text-center space-y-2">
              <p className="text-sm font-extrabold text-[#1E3B1F]">
                Destinasi &ldquo;{gallerySearch}&rdquo; belum ditemukan di pratinjau web
              </p>
              <p className="text-xs text-[#5A655A]">
                Coba kata kunci lain, atau jelajahi seluruh daftar &amp; usulkan destinasi baru langsung di Aplikasi WISGO.
              </p>
              <button
                type="button"
                onClick={() => {
                  setGallerySearch('');
                  setSelectedCategory('Semua');
                }}
                className="mt-2 px-4 py-2 rounded-full bg-[#234B24] text-white text-xs font-bold hover:bg-[#1B3B1C] transition-colors"
              >
                Tampilkan Semua Destinasi
              </button>
            </div>
          ) : (
            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-5">
              {visibleTeasers.map((spot, idx) => (
                <button
                  key={spot.id}
                  type="button"
                  data-reveal=""
                  style={{ '--reveal-delay': idx % 4 } as React.CSSProperties}
                  onClick={() => setSelectedTeaser(spot)}
                  className="wisgo-card-interactive group text-left bg-white rounded-3xl overflow-hidden border border-[#234B24]/10 shadow-[0_8px_28px_rgba(35,75,36,0.06)] hover:shadow-[0_16px_40px_rgba(35,75,36,0.13)] flex flex-col"
                >
                  <div className="relative h-44 w-full overflow-hidden bg-[#1B3B1C]">
                    <img
                      src={spot.image}
                      alt={spot.name}
                      width={400}
                      height={240}
                      loading="lazy"
                      onError={(e) => {
                        (e.target as HTMLImageElement).src = '/assets/scenery/harau.jpg';
                      }}
                      className="w-full h-full object-cover group-hover:scale-105 transition-transform duration-500"
                    />
                    <div className="absolute inset-0 bg-gradient-to-t from-[#163017]/85 via-transparent to-transparent" />
                    <span className="absolute top-3 left-3 px-2.5 py-0.5 rounded-full bg-white/95 text-[#234B24] text-[10px] font-extrabold shadow-xs">
                      {spot.category}
                    </span>
                    <div className="absolute bottom-3 left-3.5 right-3.5 text-white">
                      <div className="text-sm font-extrabold leading-tight line-clamp-1">
                        {spot.name}
                      </div>
                      <div className="text-[10px] text-white/85 flex items-center gap-1 mt-0.5">
                        <MapPin className="w-3 h-3 text-[#A7F3D0] shrink-0" aria-hidden="true" />
                        <span className="truncate">{spot.city_regency}</span>
                      </div>
                    </div>
                  </div>
                  <div className="p-3.5 flex-1 flex flex-col justify-between gap-2.5 w-full">
                    <div className="flex flex-wrap items-center gap-1.5 text-[10px] font-bold text-[#4A5248]">
                      <span className="px-2 py-0.5 rounded-full bg-[#F6F3EC] border border-[#234B24]/10 truncate max-w-[140px]">
                        {spot.vehicle}
                      </span>
                      <span className="px-2 py-0.5 rounded-full bg-[#EEF4EE] text-[#234B24]">
                        {spot.signal}
                      </span>
                    </div>
                    <div className="pt-2 border-t border-[#234B24]/10 flex items-center justify-between text-[11px] font-extrabold text-[#234B24]">
                      <span>Lihat Pratinjau</span>
                      <ArrowRight
                        className="w-3.5 h-3.5 group-hover:translate-x-0.5 transition-transform"
                        aria-hidden="true"
                      />
                    </div>
                  </div>
                </button>
              ))}
            </div>
          )}

          {filteredTeasers.length > 8 && (
            <div className="flex justify-center">
              <button
                type="button"
                onClick={() => setShowAllTeasers((prev) => !prev)}
                className="px-5 py-2.5 rounded-full bg-white hover:bg-[#F6F3EC] text-[#234B24] border border-[#234B24]/20 text-xs font-extrabold shadow-xs transition-colors inline-flex items-center gap-2 tabular-nums"
              >
                {showAllTeasers ? (
                  <span>Ringkas ke 8 Destinasi</span>
                ) : (
                  <span>Tampilkan Semua Destinasi (+{hiddenRemainingCount} lainnya)</span>
                )}
              </button>
            </div>
          )}

          {/* Banner Pancingan Sisa Destinasi + Fitur Eksklusif Aplikasi */}
          <div
            data-reveal=""
            className="rounded-3xl bg-white border border-[#234B24]/15 p-5 sm:p-6 shadow-[0_8px_28px_rgba(35,75,36,0.06)] flex flex-col md:flex-row md:items-center justify-between gap-4"
          >
            <div className="flex items-start gap-3.5 min-w-0">
              <div className="w-11 h-11 rounded-2xl bg-[#EEF4EE] text-[#234B24] flex items-center justify-center shrink-0">
                <Lock className="w-5 h-5" aria-hidden="true" />
              </div>
              <div className="space-y-1 min-w-0">
                <div className="text-sm font-extrabold text-[#1E3B1F]">
                  {hiddenRemainingCount > 0
                    ? `+${hiddenRemainingCount} Destinasi Lainnya, Peta Offline & Panorama 360° Ada di Aplikasi`
                    : 'Buka Peta Offline, Panorama 360°, & Check-In Stempel GPS di Aplikasi WISGO'}
                </div>
                <p className="text-xs text-[#5A655A] leading-relaxed">
                  Di website ini kamu baru melihat cuplikan awal. Pasang Aplikasi WISGO untuk
                  navigasi jalur tanpa sinyal, audio budaya lokal, dan klaim stempel Paspor Digital.
                </p>
              </div>
            </div>
            <button
              type="button"
              onClick={() =>
                handleRequestDownloadApp(
                  'Akses seluruh direktori destinasi, Peta Offline, Panorama 360°, dan Paspor Digital gratis di Aplikasi Wisatawan WISGO.'
                )
              }
              className="px-5 py-2.5 rounded-full bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-extrabold inline-flex items-center justify-center gap-2 shrink-0 shadow-sm transition-colors"
            >
              <Download className="w-3.5 h-3.5 text-[#A7F3D0]" aria-hidden="true" />
              <span>Buka Lengkap di Aplikasi</span>
            </button>
          </div>
        </div>
      </section>

      {/* 4. SHOWCASE APLIKASI WISATAWAN (INTERAKTIF 1:1 + KARTU UNDUH) */}
      <section id="aplikasi" className="py-16 sm:py-20">
        <div className="max-w-6xl mx-auto px-4 sm:px-6">
          <div data-reveal="" className="max-w-2xl mx-auto text-center space-y-3 mb-12">
            <span className="text-[11px] font-extrabold tracking-widest uppercase text-[#B5892B] block">
              Aplikasi Wisatawan WISGO
            </span>
            <h2 className="text-3xl sm:text-4xl font-extrabold tracking-[-0.025em] text-[#1E3B1F] text-balance">
              Teman Perjalanan Lengkap di Genggamanmu
            </h2>
            <p className="text-xs sm:text-sm text-[#5A655A] leading-relaxed">
              Klik fitur di sebelah kanan untuk melihat langsung tampilan asli di dalam Aplikasi
              WISGO — tetap siap dipakai bahkan saat sinyal melemah di pegunungan.
            </p>
          </div>

          <div className="grid grid-cols-1 lg:grid-cols-12 gap-10 items-center">
            {/* Kiri: Pratinjau Layar Aplikasi Mobile WISGO (1:1 dengan Flutter Mobile) */}
            <div data-reveal="left" className="lg:col-span-5 flex flex-col items-center">
              <div className="wisgo-float-gentle">
                <MobileAppMockup
                  activeScreen={activeAppScreen}
                  onChangeScreen={setActiveAppScreen}
                  destinationCount={publicDestinations.length || 28}
                />
              </div>
            </div>

            {/* Kanan: 6 Keunggulan Aplikasi Wisatawan + CTA Download */}
            <div className="lg:col-span-7 space-y-6">
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                {APP_HIGHLIGHTS.map((item, idx) => {
                  const IconComp = item.icon;
                  const isActiveCard = item.matchScreens.includes(activeAppScreen);
                  return (
                    <button
                      key={item.title}
                      type="button"
                      data-reveal=""
                      style={{ '--reveal-delay': idx } as React.CSSProperties}
                      onClick={() => setActiveAppScreen(item.targetScreen)}
                      className={`text-left p-4 rounded-2xl border transition-[background-color,border-color,box-shadow,transform] duration-300 space-y-2 ${
                        isActiveCard
                          ? 'bg-[#EEF4EE]/60 border-[#234B24] shadow-[0_8px_24px_rgba(35,75,36,0.12)] ring-1 ring-[#234B24]/20'
                          : 'bg-white border-[#234B24]/10 shadow-[0_4px_18px_rgba(35,75,36,0.04)] hover:border-[#234B24]/35 hover:-translate-y-0.5'
                      }`}
                    >
                      <div className="flex items-center justify-between gap-2">
                        <div
                          className={`w-9 h-9 rounded-xl flex items-center justify-center transition-colors ${
                            isActiveCard
                              ? 'bg-[#234B24] text-white'
                              : 'bg-[#EEF4EE] text-[#234B24]'
                          }`}
                        >
                          <IconComp className="w-4 h-4" />
                        </div>
                        <span
                          className={`px-2 py-0.5 rounded-full text-[9.5px] font-extrabold transition-colors ${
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
              <div
                id="unduh-aplikasi"
                className="p-5 sm:p-6 rounded-3xl bg-[#234B24] text-white flex flex-col sm:flex-row sm:items-center justify-between gap-4 shadow-[0_12px_32px_rgba(35,75,36,0.16)]"
              >
                <div className="space-y-1">
                  <div className="inline-flex items-center gap-1.5 text-[10px] font-extrabold uppercase tracking-wider text-[#A7F3D0]">
                    <CheckCircle2 className="w-3.5 h-3.5" aria-hidden="true" />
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
                        'Paket rilis Android WISGO tersedia gratis melalui kanal distribusi resmi tim WISGO & mitra pariwisata setempat.'
                      )
                    }
                    className="px-5 py-2.5 rounded-full bg-white hover:bg-[#F6F3EC] text-[#234B24] text-xs font-extrabold inline-flex items-center gap-1.5 shadow-sm transition-colors"
                  >
                    <Download className="w-3.5 h-3.5" aria-hidden="true" />
                    <span>Unduh Android</span>
                  </button>
                </div>
              </div>

              {downloadNotice && (
                <div
                  role="status"
                  aria-live="polite"
                  className="p-3.5 rounded-2xl bg-[#EEF4EE] border border-[#234B24]/20 text-xs text-[#1E3B1F] flex items-center justify-between gap-3"
                >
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

      {/* 5. FITUR INTI APLIKASI WISGO (Grid 3x2) */}
      <section id="tentang" className="py-14 sm:py-16">
        <div className="max-w-6xl mx-auto px-4 sm:px-6">
          <div data-reveal="" className="max-w-2xl mx-auto text-center space-y-3 mb-12">
            <span className="text-[11px] font-extrabold tracking-widest uppercase text-[#B5892B] block">
              Kenapa Memilih WISGO?
            </span>
            <h2 className="text-3xl sm:text-4xl font-extrabold tracking-[-0.025em] text-[#1E3B1F] text-balance">
              Semua Kebutuhan Perjalanan dalam Satu Aplikasi
            </h2>
            <p className="text-xs sm:text-sm text-[#5A655A] leading-relaxed">
              Dari riset lokasi, navigasi tanpa sinyal, budaya lokal, sampai keamanan darurat —
              semua dirancang agar perjalananmu lebih tenang dan bermakna.
            </p>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-6">
            {CORE_FEATURES.map((feature, idx) => (
              <div
                key={feature.title}
                data-reveal=""
                style={{ '--reveal-delay': idx % 3 } as React.CSSProperties}
                className="wisgo-card-interactive bg-white rounded-2xl p-7 border border-[#234B24]/10 shadow-[0_6px_24px_rgba(35,75,36,0.05)] hover:shadow-[0_14px_34px_rgba(35,75,36,0.1)] space-y-4"
              >
                <div
                  className={`w-11 h-11 rounded-xl ${feature.tint} p-2 flex items-center justify-center shrink-0`}
                >
                  <img
                    src={feature.icon}
                    alt=""
                    width={28}
                    height={28}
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

      {/* 6. SOROTAN LAYANAN: TRIP GO TERVERIFIKASI + TEASER JADWAL POPULER */}
      <section id="trip-go" className="py-14 sm:py-16">
        <div className="max-w-6xl mx-auto px-4 sm:px-6 space-y-8">
          <div data-reveal="" className="max-w-2xl mx-auto text-center space-y-2.5">
            <span className="text-[11px] font-extrabold tracking-widest uppercase text-[#B5892B] block">
              Layanan Open Trip Resmi
            </span>
            <h2 className="text-2xl sm:text-3xl font-extrabold tracking-[-0.025em] text-[#1E3B1F] text-balance">
              Trip Go Aman dengan KYC, Escrow &amp; Kontak Darurat
            </h2>
            <p className="text-xs sm:text-sm text-[#5A655A] leading-relaxed">
              Intip beberapa agenda open trip favorit di bawah ini — pendaftaran kursi, pembayaran
              Escrow, e-Tiket QR, dan Grup Chat peserta tersedia langsung di Aplikasi WISGO.
            </p>
          </div>

          {/* 3 Kartu Cuplikan Jadwal Trip Go Populer (Teaser Read-Only) */}
          <div className="grid grid-cols-1 md:grid-cols-3 gap-5">
            {TRIP_GO_TEASERS.map((trip, idx) => (
              <div
                key={trip.id}
                data-reveal=""
                style={{ '--reveal-delay': idx } as React.CSSProperties}
                className="wisgo-card-interactive group bg-white rounded-3xl overflow-hidden border border-[#234B24]/10 shadow-[0_6px_24px_rgba(35,75,36,0.06)] hover:shadow-[0_16px_38px_rgba(35,75,36,0.12)] flex flex-col justify-between"
              >
                <div>
                  <div className="relative h-40 overflow-hidden bg-[#1B3B1C]">
                    <img
                      src={trip.image}
                      alt={trip.title}
                      width={480}
                      height={240}
                      loading="lazy"
                      className="w-full h-full object-cover group-hover:scale-105 transition-transform duration-500"
                    />
                    <div className="absolute inset-0 bg-gradient-to-t from-[#163017]/80 via-transparent to-transparent" />
                    <span className="absolute top-3 left-3 px-2.5 py-0.5 rounded-full bg-[#234B24]/90 text-[#A7F3D0] text-[10px] font-extrabold">
                      {trip.tag}
                    </span>
                    <span className="absolute bottom-3 left-3.5 text-white text-xs font-extrabold">
                      {trip.region}
                    </span>
                  </div>
                  <div className="p-5 space-y-2.5">
                    <h3 className="text-sm font-extrabold text-[#1E3B1F] leading-snug">
                      {trip.title}
                    </h3>
                    <div className="flex flex-wrap items-center gap-3 text-[11px] text-[#5A655A]">
                      <span className="inline-flex items-center gap-1">
                        <Calendar className="w-3.5 h-3.5 text-[#234B24]" aria-hidden="true" />
                        <span>{trip.schedule}</span>
                      </span>
                      <span className="inline-flex items-center gap-1 font-bold text-[#C2410C]">
                        <Users className="w-3.5 h-3.5" aria-hidden="true" />
                        <span>{trip.seatsLabel}</span>
                      </span>
                    </div>
                  </div>
                </div>
                <div className="px-5 pb-5 pt-2 border-t border-[#234B24]/10 flex items-center justify-between gap-2">
                  <span className="text-xs font-extrabold text-[#234B24] tabular-nums">
                    {trip.priceLabel}
                  </span>
                  <button
                    type="button"
                    onClick={() =>
                      handleRequestDownloadApp(
                        `Ingin gabung "${trip.title}"? Pesan kursi dengan perlindungan dana Escrow & e-Tiket QR di Aplikasi WISGO.`
                      )
                    }
                    className="px-3.5 py-1.5 rounded-full bg-[#EEF4EE] hover:bg-[#234B24] text-[#234B24] hover:text-white text-[11px] font-extrabold transition-colors"
                  >
                    Pesan di App →
                  </button>
                </div>
              </div>
            ))}
          </div>

          {/* 3 Pilar Perlindungan Trip Go */}
          <div className="grid grid-cols-1 md:grid-cols-3 gap-6">
            <div
              data-reveal=""
              style={{ '--reveal-delay': 0 } as React.CSSProperties}
              className="wisgo-card-interactive bg-white rounded-2xl p-7 border border-[#234B24]/10 shadow-[0_6px_24px_rgba(35,75,36,0.05)] space-y-4"
            >
              <div className="flex items-center gap-3">
                <div className="w-10 h-10 rounded-xl bg-[#EEF4EE] text-[#234B24] flex items-center justify-center shrink-0">
                  <ShieldCheck className="w-5 h-5" aria-hidden="true" />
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

            <div
              data-reveal=""
              style={{ '--reveal-delay': 1 } as React.CSSProperties}
              className="wisgo-card-interactive bg-white rounded-2xl p-7 border border-[#234B24]/10 shadow-[0_6px_24px_rgba(35,75,36,0.05)] space-y-4"
            >
              <div className="flex items-center gap-3">
                <div className="w-10 h-10 rounded-xl bg-[#F8F3E6] text-[#B5892B] flex items-center justify-center shrink-0">
                  <Ticket className="w-5 h-5" aria-hidden="true" />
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

            <div
              data-reveal=""
              style={{ '--reveal-delay': 2 } as React.CSSProperties}
              className="wisgo-card-interactive bg-white rounded-2xl p-7 border border-[#234B24]/10 shadow-[0_6px_24px_rgba(35,75,36,0.05)] space-y-4"
            >
              <div className="flex items-center gap-3">
                <div className="w-10 h-10 rounded-xl bg-[#FBF0EC] text-[#D95637] flex items-center justify-center shrink-0">
                  <PhoneCall className="w-5 h-5" aria-hidden="true" />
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

      {/* 7. PANDUAN PENGGUNAAN WISGO (WISATAWAN & KONTRIBUTOR) */}
      <section id="panduan" className="py-14 sm:py-16">
        <div className="max-w-6xl mx-auto px-4 sm:px-6">
          <div data-reveal="" className="max-w-2xl mx-auto text-center space-y-3 mb-8">
            <span className="text-[11px] font-extrabold tracking-widest uppercase text-[#B5892B] block">
              Panduan Penggunaan
            </span>
            <h2 className="text-2xl sm:text-3xl font-extrabold tracking-[-0.025em] text-[#1E3B1F] text-balance">
              Langkah Cepat Mulai Petualanganmu
            </h2>
            <p className="text-xs sm:text-sm text-[#5A655A] leading-relaxed">
              Dari riset destinasi di website hingga eksplorasi penuh &amp; berbagi rekomendasi di
              Aplikasi WISGO.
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
                onClick={() => setGuideTab('kontributor')}
                className={`px-5 py-2 rounded-full text-xs font-bold transition-colors ${
                  guideTab === 'kontributor'
                    ? 'bg-[#234B24] text-white shadow-sm'
                    : 'text-[#4A5248] hover:text-[#234B24]'
                }`}
              >
                Untuk Kontributor &amp; Trip Go
              </button>
            </div>
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-5">
            {GUIDE_STEPS[guideTab].map((item, idx) => (
              <div
                key={`${guideTab}-${item.step}`}
                data-reveal=""
                style={{ '--reveal-delay': idx } as React.CSSProperties}
                className="wisgo-card-interactive bg-white rounded-2xl p-6 border border-[#234B24]/10 shadow-[0_6px_24px_rgba(35,75,36,0.05)] flex flex-col justify-between space-y-4"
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

      {/* 8. FAQ ACCORDION (Native <details> Smooth Slide) */}
      <section id="faq" aria-labelledby="landing-faq-heading" className="py-14 sm:py-16">
        <div className="max-w-3xl mx-auto px-4 sm:px-6">
          <div data-reveal="" className="text-center space-y-2.5 mb-10">
            <span className="text-[11px] font-extrabold tracking-widest uppercase text-[#B5892B] block">
              Pertanyaan Umum
            </span>
            <h2
              id="landing-faq-heading"
              className="text-2xl sm:text-3xl font-extrabold tracking-[-0.025em] text-[#1E3B1F] text-balance"
            >
              Pertanyaan yang Sering Diajukan
            </h2>
          </div>

          <div className="space-y-3">
            {FAQ_ITEMS.map((item, idx) => (
              <details
                key={item.question}
                open={idx === 0}
                data-reveal=""
                style={{ '--reveal-delay': idx } as React.CSSProperties}
                className="wisgo-faq-item bg-white rounded-2xl border border-[#234B24]/10 shadow-[0_4px_16px_rgba(35,75,36,0.04)] hover:border-[#234B24]/25 transition-colors overflow-hidden"
              >
                <summary className="px-6 py-4 flex items-center justify-between gap-4 text-xs sm:text-sm font-bold text-[#1E3B1F] hover:bg-[#F6F3EC]/50 transition-colors select-none">
                  <span>{item.question}</span>
                  <Plus
                    className="wisgo-faq-icon w-4 h-4 text-[#B5892B] shrink-0"
                    aria-hidden="true"
                  />
                </summary>
                <div className="px-6 pb-5 pt-2 text-xs text-[#4A5248] leading-relaxed border-t border-[#234B24]/10">
                  {item.answer}
                </div>
              </details>
            ))}
          </div>
        </div>
      </section>

      {/* 9. DARK FOREST GREEN CTA BANNER + FOOTER (100% WISATAWAN — 0 LINK ADMIN) */}
      <section className="pt-6 pb-12 sm:pb-16">
        <div className="max-w-5xl mx-auto px-4 sm:px-6">
          <div
            data-reveal=""
            className="rounded-3xl bg-gradient-to-r from-[#1A381B] via-[#234B24] to-[#2B592C] text-white px-6 py-12 sm:px-12 sm:py-14 text-center space-y-4 shadow-[0_18px_44px_rgba(35,75,36,0.2)]"
          >
            <span className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full bg-white/10 text-[#A7F3D0] text-[10px] font-extrabold uppercase tracking-wider">
              <Sparkles className="w-3 h-3" aria-hidden="true" />
              <span>Gratis untuk Wisatawan</span>
            </span>
            <h2 className="text-2xl sm:text-3xl font-extrabold tracking-[-0.025em] text-white text-balance">
              Sudah Ketemu Tujuan Liburanmu? Lanjutkan di Aplikasi WISGO
            </h2>
            <p className="text-xs sm:text-sm text-white/80 max-w-xl mx-auto leading-relaxed">
              Buka Peta Offline tanpa sinyal, Panorama 360°, Paspor Digital berhadiah, Kamus Audio
              Bahasa Daerah, hingga Trip Go ber-Escrow aman langsung dari ponselmu.
            </p>
            <div className="pt-2 flex flex-wrap items-center justify-center gap-3">
              <button
                type="button"
                onClick={() => handleRequestDownloadApp()}
                className="wisgo-btn-shine px-6 py-3 rounded-full bg-[#F26B4B] hover:bg-[#D95637] hover:-translate-y-0.5 text-white text-xs font-extrabold shadow-sm transition-[background-color,transform] inline-flex items-center gap-2"
              >
                <Download className="w-3.5 h-3.5" aria-hidden="true" />
                <span>Unduh Aplikasi WISGO</span>
              </button>
              <a
                href="#destinasi"
                onClick={(e) => {
                  e.preventDefault();
                  scrollToSection('destinasi');
                }}
                className="px-6 py-3 rounded-full bg-white hover:bg-[#F6F3EC] text-[#234B24] text-xs font-extrabold shadow-sm transition-colors inline-flex items-center gap-2"
              >
                <Compass className="w-3.5 h-3.5" aria-hidden="true" />
                <span>Cari Destinasi Lain</span>
              </a>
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
                href="#faq"
                onClick={(e) => {
                  e.preventDefault();
                  scrollToSection('faq');
                }}
                className="hover:text-[#234B24] transition-colors"
              >
                FAQ
              </a>
              <a href="tel:112" className="text-[#D95637] hover:underline">
                Darurat 112
              </a>
            </div>
          </footer>
        </div>
      </section>

      {/* Drawer Navigasi Mobile (< md) */}
      {mobileNavOpen && (
        <div
          role="dialog"
          aria-modal="true"
          aria-label="Menu Navigasi Mobile WISGO"
          className="fixed inset-0 z-50 md:hidden"
        >
          <div
            className="wisgo-modal-backdrop fixed inset-0 bg-black/50 backdrop-blur-xs"
            onClick={() => setMobileNavOpen(false)}
            aria-hidden="true"
          />
          <nav className="wisgo-popover-enter relative mx-3 mt-16 rounded-3xl bg-[#F6F3EC] border border-[#234B24]/15 shadow-2xl p-4 space-y-2">
            <div className="flex items-center justify-between px-2 pb-2 border-b border-[#234B24]/10">
              <span className="text-[11px] font-extrabold uppercase tracking-wider text-[#234B24]">
                Menu Navigasi WISGO
              </span>
              <button
                type="button"
                aria-label="Tutup menu"
                onClick={() => setMobileNavOpen(false)}
                className="p-1.5 rounded-full hover:bg-[#234B24]/10 text-[#234B24]"
              >
                <X className="w-4 h-4" aria-hidden="true" />
              </button>
            </div>
            <div className="grid grid-cols-2 gap-2">
              {navLinks.map((link) => {
                const isActive = activeNavSection === link.id;
                return (
                  <a
                    key={link.id}
                    href={`#${link.id}`}
                    onClick={(e) => {
                      e.preventDefault();
                      setActiveNavSection(link.id);
                      setMobileNavOpen(false);
                      scrollToSection(link.id);
                    }}
                    className={`wisgo-press px-3.5 py-2.5 rounded-2xl text-xs font-bold flex items-center justify-between border ${
                      isActive
                        ? 'bg-[#234B24] text-white border-[#234B24] shadow-xs'
                        : 'bg-white text-[#1B1F1A] border-[#234B24]/10 hover:border-[#234B24]/30'
                    }`}
                  >
                    <span>{link.label}</span>
                    <ArrowRight className="w-3.5 h-3.5 opacity-70" aria-hidden="true" />
                  </a>
                );
              })}
            </div>
            <div className="pt-2 border-t border-[#234B24]/10 flex items-center gap-2">
              <button
                type="button"
                onClick={() => {
                  setMobileNavOpen(false);
                  setShowIntroVideo(true);
                }}
                className="wisgo-press flex-1 px-3.5 py-2.5 rounded-2xl bg-white border border-[#234B24]/15 text-[#234B24] text-xs font-bold inline-flex items-center justify-center gap-1.5"
              >
                <Play className="w-3.5 h-3.5 text-[#F26B4B]" aria-hidden="true" />
                <span>Video Pengenalan</span>
              </button>
              <a
                href="#unduh-aplikasi"
                onClick={(e) => {
                  e.preventDefault();
                  setMobileNavOpen(false);
                  scrollToSection('unduh-aplikasi');
                }}
                className="wisgo-press flex-1 px-3.5 py-2.5 rounded-2xl bg-[#234B24] text-white text-xs font-bold inline-flex items-center justify-center gap-1.5"
              >
                <Download className="w-3.5 h-3.5 text-[#A7F3D0]" aria-hidden="true" />
                <span>Unduh Aplikasi</span>
              </a>
            </div>
          </nav>
        </div>
      )}

      {/* Tombol Floating Kembali ke Atas (muncul halus saat scroll) */}
      <button
        type="button"
        onClick={scrollToTop}
        aria-label="Kembali ke atas"
        tabIndex={showBackToTop ? 0 : -1}
        aria-hidden={!showBackToTop}
        className={`fixed bottom-5 right-5 z-30 w-11 h-11 rounded-full bg-[#234B24] hover:bg-[#1B3B1C] text-white shadow-[0_8px_24px_rgba(35,75,36,0.28)] flex items-center justify-center transition-[opacity,transform,background-color] duration-300 ${
          showBackToTop
            ? 'opacity-100 translate-y-0 pointer-events-auto'
            : 'opacity-0 translate-y-3 pointer-events-none'
        }`}
      >
        <ArrowUp className="w-4 h-4" aria-hidden="true" />
      </button>

      {/* Modal Pratinjau Destinasi (Teaser Web → Unduh Aplikasi) */}
      <PublicDestinationTeaserModal
        destination={selectedTeaser}
        onClose={() => setSelectedTeaser(null)}
        onRequestDownloadApp={handleRequestDownloadApp}
      />

      {/* Modal Video Pengenalan WISGO (Stick Motion) */}
      {showIntroVideo && (
        <div
          role="dialog"
          aria-modal="true"
          aria-label="Video Pengenalan WISGO"
          onClick={(e) => {
            if (e.target === e.currentTarget) setShowIntroVideo(false);
          }}
          className="wisgo-modal-backdrop fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/75 backdrop-blur-sm overscroll-contain"
        >
          <div className="wisgo-modal-panel w-full max-w-4xl rounded-3xl bg-[#121916] border border-white/15 shadow-2xl overflow-hidden">
            <div className="px-5 py-3.5 bg-[#18221E] border-b border-white/10 flex items-center justify-between gap-3">
              <div className="flex items-center gap-2.5 min-w-0">
                <span className="w-8 h-8 rounded-xl bg-[#234B24] text-[#A7F3D0] flex items-center justify-center shrink-0">
                  <Play className="w-4 h-4" aria-hidden="true" />
                </span>
                <div className="min-w-0">
                  <h3 className="text-sm font-extrabold text-white truncate">
                    Video Pengenalan Ekosistem WISGO
                  </h3>
                  <p className="text-[11px] text-[#9EB0A5] truncate">
                    Peta Offline, Panorama 360°, Paspor Digital, Trip Go Escrow &amp; Komando SOS 24/7
                  </p>
                </div>
              </div>
              <button
                type="button"
                aria-label="Tutup video pengenalan"
                onClick={() => setShowIntroVideo(false)}
                className="w-8 h-8 rounded-full bg-white/10 hover:bg-white/20 text-white flex items-center justify-center shrink-0 transition-[background-color,transform] duration-200 hover:rotate-90"
              >
                <X className="w-4 h-4" aria-hidden="true" />
              </button>
            </div>
            <div className="bg-black aspect-video w-full">
              <video
                src="/assets/wisgo-intro.mp4"
                poster="/assets/scenery/harau.jpg"
                controls
                autoPlay
                playsInline
                className="w-full h-full object-contain"
              />
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
