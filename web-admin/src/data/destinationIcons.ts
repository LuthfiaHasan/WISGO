// ============================================================================
// REGISTRY TERPUSAT ICON PACK 3D FRONTEND WISGO
// Sinkron 100% dengan origin/dev (4bbae3b / 08841b4):
// mobile/assets/images/{ikon-peta, ikon-fasilitas, ikon-kategori}/*.png
// ============================================================================

export type DestinationIconGroup =
  | 'Pin Destinasi'
  | 'Fasilitas & Landmark'
  | 'Kategori & Fitur';

export interface DestinationIconItem {
  key: string;
  label: string;
  group: DestinationIconGroup;
  webPath: string;
  mobileAssetPath: string;
  keywords: string[];
}

export const DESTINATION_ICON_PACK: readonly DestinationIconItem[] = [
  // 1. PIN DESTINASI & SEKITAR (ikon-peta — 10 ikon)
  {
    key: 'pin_gunung',
    label: 'Gunung & Geopark',
    group: 'Pin Destinasi',
    webPath: '/assets/icons/ikon-peta/pin_gunung.png',
    mobileAssetPath: 'assets/images/ikon-peta/pin_gunung.png',
    keywords: ['gunung', 'bukit', 'lembah', 'ngarai', 'geopark', 'alam', 'tebing'],
  },
  {
    key: 'pin_airterjun',
    label: 'Air Terjun & Danau',
    group: 'Pin Destinasi',
    webPath: '/assets/icons/ikon-peta/pin_airterjun.png',
    mobileAssetPath: 'assets/images/ikon-peta/pin_airterjun.png',
    keywords: ['air terjun', 'danau', 'sungai', 'sarasah', 'nyarai', 'lubuk', 'hidden gem'],
  },
  {
    key: 'pin_pantai',
    label: 'Pantai & Bahari',
    group: 'Pin Destinasi',
    webPath: '/assets/icons/ikon-peta/pin_pantai.png',
    mobileAssetPath: 'assets/images/ikon-peta/pin_pantai.png',
    keywords: ['pantai', 'pulau', 'bahari', 'mandeh', 'laut', 'carocok'],
  },
  {
    key: 'pin_budaya',
    label: 'Budaya & Nagari',
    group: 'Pin Destinasi',
    webPath: '/assets/icons/ikon-peta/pin_budaya.png',
    mobileAssetPath: 'assets/images/ikon-peta/pin_budaya.png',
    keywords: ['budaya', 'nagari', 'istano', 'pagaruyung', 'jam gadang', 'sejarah', 'adat'],
  },
  {
    key: 'pin_religi',
    label: 'Wisata Religi',
    group: 'Pin Destinasi',
    webPath: '/assets/icons/ikon-peta/pin_religi.png',
    mobileAssetPath: 'assets/images/ikon-peta/pin_religi.png',
    keywords: ['religi', 'masjid', 'surau', 'islam', 'dakwah'],
  },
  {
    key: 'pin_kuliner',
    label: 'Sentra Kuliner',
    group: 'Pin Destinasi',
    webPath: '/assets/icons/ikon-peta/pin_kuliner.png',
    mobileAssetPath: 'assets/images/ikon-peta/pin_kuliner.png',
    keywords: ['kuliner', 'kapau', 'rendang', 'sate', 'kawa', 'pasar', 'makan'],
  },
  {
    key: 'nearby_masjid',
    label: 'Masjid Sekitar',
    group: 'Pin Destinasi',
    webPath: '/assets/icons/ikon-peta/nearby_masjid.png',
    mobileAssetPath: 'assets/images/ikon-peta/nearby_masjid.png',
    keywords: ['masjid', 'ibadah', 'sholat', 'sekitar'],
  },
  {
    key: 'nearby_rm_padang',
    label: 'Rumah Makan Padang',
    group: 'Pin Destinasi',
    webPath: '/assets/icons/ikon-peta/nearby_rm_padang.png',
    mobileAssetPath: 'assets/images/ikon-peta/nearby_rm_padang.png',
    keywords: ['rumah makan', 'padang', 'restoran', 'kuliner'],
  },
  {
    key: 'nearby_spbu',
    label: 'SPBU & Rest Area',
    group: 'Pin Destinasi',
    webPath: '/assets/icons/ikon-peta/nearby_spbu.png',
    mobileAssetPath: 'assets/images/ikon-peta/nearby_spbu.png',
    keywords: ['spbu', 'bensin', 'rest area', 'kendaraan'],
  },
  {
    key: 'nearby_atm',
    label: 'ATM & Perbankan',
    group: 'Pin Destinasi',
    webPath: '/assets/icons/ikon-peta/nearby_atm.png',
    mobileAssetPath: 'assets/images/ikon-peta/nearby_atm.png',
    keywords: ['atm', 'bank', 'uang', 'tunai'],
  },

  // 2. FASILITAS & LANDMARK 3D (ikon-fasilitas — 14 ikon)
  {
    key: 'fac_rumahgadang',
    label: 'Rumah Gadang',
    group: 'Fasilitas & Landmark',
    webPath: '/assets/icons/ikon-fasilitas/fac_rumahgadang.png',
    mobileAssetPath: 'assets/images/ikon-fasilitas/fac_rumahgadang.png',
    keywords: ['rumah gadang', 'adat', 'cagar', 'nagari'],
  },
  {
    key: 'fac_airpanas',
    label: 'Pemandian Air Panas',
    group: 'Fasilitas & Landmark',
    webPath: '/assets/icons/ikon-fasilitas/fac_airpanas.png',
    mobileAssetPath: 'assets/images/ikon-fasilitas/fac_airpanas.png',
    keywords: ['air panas', 'pemandian', 'kolam', 'relaksasi'],
  },
  {
    key: 'fac_kapal',
    label: 'Dermaga & Kapal',
    group: 'Fasilitas & Landmark',
    webPath: '/assets/icons/ikon-fasilitas/fac_kapal.png',
    mobileAssetPath: 'assets/images/ikon-fasilitas/fac_kapal.png',
    keywords: ['kapal', 'dermaga', 'perahu', 'bahari'],
  },
  {
    key: 'fac_rakit',
    label: 'Rakit & Sampan',
    group: 'Fasilitas & Landmark',
    webPath: '/assets/icons/ikon-fasilitas/fac_rakit.png',
    mobileAssetPath: 'assets/images/ikon-fasilitas/fac_rakit.png',
    keywords: ['rakit', 'bambu', 'sampan', 'danau', 'sungai'],
  },
  {
    key: 'fac_trekking',
    label: 'Jalur Trekking',
    group: 'Fasilitas & Landmark',
    webPath: '/assets/icons/ikon-fasilitas/fac_trekking.png',
    mobileAssetPath: 'assets/images/ikon-fasilitas/fac_trekking.png',
    keywords: ['trekking', 'hiking', 'pendakian', 'hutan'],
  },
  {
    key: 'fac_foto',
    label: 'Spot Foto & Gardu',
    group: 'Fasilitas & Landmark',
    webPath: '/assets/icons/ikon-fasilitas/fac_foto.png',
    mobileAssetPath: 'assets/images/ikon-fasilitas/fac_foto.png',
    keywords: ['foto', 'spot', 'gardu', 'panorama'],
  },
  {
    key: 'fac_gazebo',
    label: 'Gazebo & Pondok',
    group: 'Fasilitas & Landmark',
    webPath: '/assets/icons/ikon-fasilitas/fac_gazebo.png',
    mobileAssetPath: 'assets/images/ikon-fasilitas/fac_gazebo.png',
    keywords: ['gazebo', 'pondok', 'lesehan', 'istirahat'],
  },
  {
    key: 'fac_bajuadat',
    label: 'Sewa Baju Adat',
    group: 'Fasilitas & Landmark',
    webPath: '/assets/icons/ikon-fasilitas/fac_bajuadat.png',
    mobileAssetPath: 'assets/images/ikon-fasilitas/fac_bajuadat.png',
    keywords: ['baju adat', 'suntiang', 'pakaian', 'budaya'],
  },
  {
    key: 'fac_kuliner',
    label: 'Area Kuliner',
    group: 'Fasilitas & Landmark',
    webPath: '/assets/icons/ikon-fasilitas/fac_kuliner.png',
    mobileAssetPath: 'assets/images/ikon-fasilitas/fac_kuliner.png',
    keywords: ['kuliner', 'warung', 'kopi', 'makan'],
  },
  {
    key: 'fac_pemandu',
    label: 'Pemandu Lokal',
    group: 'Fasilitas & Landmark',
    webPath: '/assets/icons/ikon-fasilitas/fac_pemandu.png',
    mobileAssetPath: 'assets/images/ikon-fasilitas/fac_pemandu.png',
    keywords: ['pemandu', 'guide', 'pokdarwis'],
  },
  {
    key: 'fac_loket',
    label: 'Loket Tiket',
    group: 'Fasilitas & Landmark',
    webPath: '/assets/icons/ikon-fasilitas/fac_loket.png',
    mobileAssetPath: 'assets/images/ikon-fasilitas/fac_loket.png',
    keywords: ['loket', 'tiket', 'karcis', 'gerbang'],
  },
  {
    key: 'fac_parkir',
    label: 'Area Parkir',
    group: 'Fasilitas & Landmark',
    webPath: '/assets/icons/ikon-fasilitas/fac_parkir.png',
    mobileAssetPath: 'assets/images/ikon-fasilitas/fac_parkir.png',
    keywords: ['parkir', 'mobil', 'motor', 'bus'],
  },
  {
    key: 'fac_musholla',
    label: 'Musholla',
    group: 'Fasilitas & Landmark',
    webPath: '/assets/icons/ikon-fasilitas/fac_musholla.png',
    mobileAssetPath: 'assets/images/ikon-fasilitas/fac_musholla.png',
    keywords: ['musholla', 'musala', 'sholat'],
  },
  {
    key: 'fac_toilet',
    label: 'Toilet & Ruang Bilas',
    group: 'Fasilitas & Landmark',
    webPath: '/assets/icons/ikon-fasilitas/fac_toilet.png',
    mobileAssetPath: 'assets/images/ikon-fasilitas/fac_toilet.png',
    keywords: ['toilet', 'wc', 'bilas'],
  },

  // 3. KATEGORI & FITUR (ikon-kategori — 13 ikon)
  {
    key: 'cat_wisata',
    label: 'Wisata Umum',
    group: 'Kategori & Fitur',
    webPath: '/assets/icons/ikon-kategori/cat_wisata.png',
    mobileAssetPath: 'assets/images/ikon-kategori/cat_wisata.png',
    keywords: ['wisata', 'destinasi', 'umum'],
  },
  {
    key: 'cat_peta',
    label: 'Eksplor Peta',
    group: 'Kategori & Fitur',
    webPath: '/assets/icons/ikon-kategori/cat_peta.png',
    mobileAssetPath: 'assets/images/ikon-kategori/cat_peta.png',
    keywords: ['peta', 'map', 'lokasi'],
  },
  {
    key: 'cat_tripgo',
    label: 'Trip Go Open Trip',
    group: 'Kategori & Fitur',
    webPath: '/assets/icons/ikon-kategori/cat_tripgo.png',
    mobileAssetPath: 'assets/images/ikon-kategori/cat_tripgo.png',
    keywords: ['trip', 'tripgo', 'open trip', 'rombongan'],
  },
  {
    key: 'cat_tur360',
    label: 'Panorama 360°',
    group: 'Kategori & Fitur',
    webPath: '/assets/icons/ikon-kategori/cat_tur360.png',
    mobileAssetPath: 'assets/images/ikon-kategori/cat_tur360.png',
    keywords: ['360', 'panorama', 'virtual'],
  },
  {
    key: 'cat_event',
    label: 'Event & Festival',
    group: 'Kategori & Fitur',
    webPath: '/assets/icons/ikon-kategori/cat_event.png',
    mobileAssetPath: 'assets/images/ikon-kategori/cat_event.png',
    keywords: ['event', 'festival', 'budaya', 'acara'],
  },
  {
    key: 'cat_kamus',
    label: 'Kamus Minang',
    group: 'Kategori & Fitur',
    webPath: '/assets/icons/ikon-kategori/cat_kamus.png',
    mobileAssetPath: 'assets/images/ikon-kategori/cat_kamus.png',
    keywords: ['kamus', 'bahasa', 'minang'],
  },
  {
    key: 'cat_paspor',
    label: 'Spot Paspor Minang',
    group: 'Kategori & Fitur',
    webPath: '/assets/icons/ikon-kategori/cat_paspor.png',
    mobileAssetPath: 'assets/images/ikon-kategori/cat_paspor.png',
    keywords: ['paspor', 'stempel', 'challenge'],
  },
  {
    key: 'cat_checkin',
    label: 'Check-In GPS',
    group: 'Kategori & Fitur',
    webPath: '/assets/icons/ikon-kategori/cat_checkin.png',
    mobileAssetPath: 'assets/images/ikon-kategori/cat_checkin.png',
    keywords: ['checkin', 'gps', 'spot'],
  },
  {
    key: 'cat_shunlu',
    label: 'Rute Shunlu',
    group: 'Kategori & Fitur',
    webPath: '/assets/icons/ikon-kategori/cat_shunlu.png',
    mobileAssetPath: 'assets/images/ikon-kategori/cat_shunlu.png',
    keywords: ['shunlu', 'rute', 'jalur'],
  },
  {
    key: 'cat_offline',
    label: 'Area Offline',
    group: 'Kategori & Fitur',
    webPath: '/assets/icons/ikon-kategori/cat_offline.png',
    mobileAssetPath: 'assets/images/ikon-kategori/cat_offline.png',
    keywords: ['offline', 'peta', 'sinyal'],
  },
  {
    key: 'cat_darurat',
    label: 'Posko Darurat',
    group: 'Kategori & Fitur',
    webPath: '/assets/icons/ikon-kategori/cat_darurat.png',
    mobileAssetPath: 'assets/images/ikon-kategori/cat_darurat.png',
    keywords: ['darurat', 'sos', 'posko'],
  },
  {
    key: 'cat_simpan',
    label: 'Favorit Tersimpan',
    group: 'Kategori & Fitur',
    webPath: '/assets/icons/ikon-kategori/cat_simpan.png',
    mobileAssetPath: 'assets/images/ikon-kategori/cat_simpan.png',
    keywords: ['simpan', 'favorit', 'bookmark'],
  },
  {
    key: 'cat_usul',
    label: 'Usulan Komunitas',
    group: 'Kategori & Fitur',
    webPath: '/assets/icons/ikon-kategori/cat_usul.png',
    mobileAssetPath: 'assets/images/ikon-kategori/cat_usul.png',
    keywords: ['usul', 'komunitas', 'baru'],
  },
  {
    key: 'cat_lainnya',
    label: 'Lainnya',
    group: 'Kategori & Fitur',
    webPath: '/assets/icons/ikon-kategori/cat_lainnya.png',
    mobileAssetPath: 'assets/images/ikon-kategori/cat_lainnya.png',
    keywords: ['lainnya', 'umum'],
  },
] as const;

export const DESTINATION_ICON_GROUPS: readonly ('Semua' | DestinationIconGroup)[] = [
  'Semua',
  'Pin Destinasi',
  'Fasilitas & Landmark',
  'Kategori & Fitur',
] as const;

export function findDestinationIconByKey(key?: string | null): DestinationIconItem | undefined {
  if (!key) return undefined;
  const trimmed = key.trim();
  return DESTINATION_ICON_PACK.find(
    (item) => item.key === trimmed || item.mobileAssetPath === trimmed || item.webPath === trimmed
  );
}

/**
 * Smart default icon key berdasarkan nama kategori & nama destinasi
 * (selaras dengan resolveNatureCategoryAsset & sumbar_real_map_widget.dart di mobile/)
 */
export function getDefaultIconKeyForCategory(
  categoryName?: string | null,
  destinationName?: string | null
): string {
  const nameLower = (destinationName || '').toLowerCase();
  const catLower = (categoryName || '').toLowerCase();

  if (catLower.includes('religi') || nameLower.includes('masjid') || nameLower.includes('surau')) {
    return 'pin_religi';
  }
  if (catLower.includes('kuliner') || nameLower.includes('kapau') || nameLower.includes('rendang')) {
    return 'pin_kuliner';
  }
  if (
    catLower.includes('budaya') ||
    catLower.includes('nagari') ||
    nameLower.includes('pagaruyung') ||
    nameLower.includes('jam gadang') ||
    nameLower.includes('pariangan')
  ) {
    return 'pin_budaya';
  }
  if (
    nameLower.includes('pantai') ||
    nameLower.includes('mandeh') ||
    nameLower.includes('pulau') ||
    nameLower.includes('bahari') ||
    catLower.includes('bahari')
  ) {
    return 'pin_pantai';
  }
  if (
    nameLower.includes('air terjun') ||
    nameLower.includes('sarasah') ||
    nameLower.includes('nyarai') ||
    nameLower.includes('lubuk') ||
    nameLower.includes('danau') ||
    catLower.includes('hidden')
  ) {
    return 'pin_airterjun';
  }
  return 'pin_gunung';
}

export function resolveDestinationIconItem(
  iconKey?: string | null,
  categoryName?: string | null,
  destinationName?: string | null
): DestinationIconItem {
  const direct = findDestinationIconByKey(iconKey);
  if (direct) return direct;
  const fallbackKey = getDefaultIconKeyForCategory(categoryName, destinationName);
  return findDestinationIconByKey(fallbackKey) || DESTINATION_ICON_PACK[0];
}
