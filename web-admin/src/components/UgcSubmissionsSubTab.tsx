import React, { useCallback, useEffect, useMemo, useState } from 'react';
import {
  Camera,
  Check,
  CheckCircle2,
  Clock,
  Eye,
  EyeOff,
  GitMerge,
  Image as ImageIcon,
  Inbox,
  MapPin,
  Plus,
  RefreshCw,
  Search,
  Sparkles,
  Star,
  Users,
  X,
  XCircle,
} from 'lucide-react';
import { Category, NewTour, NewTourStatus } from '../types/contract';
import {
  SUMBAR_REGENCIES,
  categoryNameToId,
  normalizeDestinationCategory,
} from '../data/mockDestinations';
import {
  CategoriesRepo,
  DestinationsRepo,
  NewTourRepo,
  NotifikasiRepo,
} from '../services/dbRepository';
import { buildGoogleMapsUrl } from '../utils/formatters';
import {
  approveNewTourWithBridge,
  createNewTourWithBridge,
  fetchNewToursWithBridge,
  mergeNewToursWithBridge,
  rejectNewTourWithBridge,
} from '../services/api';
import { MultiImageGalleryUploader } from './MultiImageGalleryUploader';

interface UgcSubmissionsSubTabProps {
  onRefreshDestinations: () => void;
  showToast: (message: string, type?: 'success' | 'info' | 'warning' | 'error') => void;
}

export const UgcSubmissionsSubTab: React.FC<UgcSubmissionsSubTabProps> = ({
  onRefreshDestinations,
  showToast,
}) => {
  const [submissions, setSubmissions] = useState<NewTour[]>(() => NewTourRepo.getAll());
  const [masterCategories] = useState<Category[]>(() => CategoriesRepo.getByModule('destination'));
  const [masterFacilities] = useState<Category[]>(() => CategoriesRepo.getByModule('facility'));
  const [searchTerm, setSearchTerm] = useState('');
  const [statusFilter, setStatusFilter] = useState<'ALL' | NewTourStatus>('ALL');
  const [regencyFilter, setRegencyFilter] = useState('Semua Kab/Kota');
  const [categoryFilter, setCategoryFilter] = useState<string>('ALL');
  const [isSyncingBackend, setIsSyncingBackend] = useState(false);
  const [backendSynced, setBackendSynced] = useState(false);
  const [inspectingTour, setInspectingTour] = useState<NewTour | null>(null);

  const loadFromBackend = useCallback(
    async (notify = false) => {
      setIsSyncingBackend(true);
      try {
        const res = await fetchNewToursWithBridge();
        setSubmissions(res.submissions);
        setBackendSynced(res.online);
        if (notify) {
          showToast(
            res.online
              ? 'Daftar usulan destinasi berhasil disinkronkan dengan server.'
              : 'Menampilkan antrean usulan destinasi dari penyimpanan lokal.',
            res.online ? 'success' : 'info'
          );
        }
      } finally {
        setIsSyncingBackend(false);
      }
    },
    [showToast]
  );

  useEffect(() => {
    void loadFromBackend(false);
  }, [loadFromBackend]);

  // Create New Submission Modal
  const [isAddModalOpen, setIsAddModalOpen] = useState(false);
  const [formName, setFormName] = useState('');
  const [formSubmitterName, setFormSubmitterName] = useState('');
  const [formSubmitterPhone, setFormSubmitterPhone] = useState('');
  const [formRegency, setFormRegency] = useState('Kab. Lima Puluh Kota');
  const [formCategory, setFormCategory] = useState<string>('Hidden Gem');
  const [formLat, setFormLat] = useState(-0.1023);
  const [formLng, setFormLng] = useState(100.6728);
  const [formDescription, setFormDescription] = useState('');
  const [formTips, setFormTips] = useState('');
  const [formFacilities, setFormFacilities] = useState<string[]>(['Jalur Trekking', 'Spot Foto Alami']);
  const [formPhotoUrl, setFormPhotoUrl] = useState('');
  const [formGalleryImages, setFormGalleryImages] = useState<string[]>([]);
  const [formPhoto360Url, setFormPhoto360Url] = useState('');
  const [formSignalLevel, setFormSignalLevel] = useState('Sinyal Lemah');
  const [formVehicleAccess, setFormVehicleAccess] = useState('Mobil Pribadi');
  const [formTrailLevel, setFormTrailLevel] = useState('Sedang');
  const [formGuideNeed, setFormGuideNeed] = useState('Disarankan');
  const [formSensitive, setFormSensitive] = useState(false);

  // Merge Duplicate Submissions Modal
  const [mergeGroup, setMergeGroup] = useState<NewTour[] | null>(null);
  const [primaryDataId, setPrimaryDataId] = useState<string>('');
  const [coverPhotoId, setCoverPhotoId] = useState<string>('');
  const [mergeName, setMergeName] = useState<string>('');
  const [mergeDescription, setMergeDescription] = useState<string>('');
  const [mergeTips, setMergeTips] = useState<string>('');

  const duplicateGroups = useMemo(
    () => NewTourRepo.findDuplicateGroups(submissions),
    [submissions]
  );

  const duplicateGroupById = useMemo(() => {
    const map = new Map<string, NewTour[]>();
    duplicateGroups.forEach((group) => {
      group.forEach((item) => map.set(item.id, group));
    });
    return map;
  }, [duplicateGroups]);

  const openMergeModal = (group: NewTour[]) => {
    const first = group[0];
    const second = group[1] || first;
    setMergeGroup(group);
    setPrimaryDataId(first.id);
    setCoverPhotoId(second.photo_url ? second.id : first.id);
    setMergeName(first.name);
    setMergeDescription(first.description);
    const combinedTips = Array.from(
      new Set(group.map((g) => g.tips_menjaga.trim()).filter(Boolean))
    ).join(' ');
    setMergeTips(combinedTips);
  };

  const handleSelectPrimaryData = (sub: NewTour) => {
    setPrimaryDataId(sub.id);
    setMergeName(sub.name);
    setMergeDescription(sub.description);
  };

  const handleConfirmMerge = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!mergeGroup || mergeGroup.length < 2) return;

    const { mergedDestination: mergedDest, submissions: nextSubs, syncedRemote } =
      await mergeNewToursWithBridge({
        submissions: mergeGroup,
        primaryDataSubmissionId: primaryDataId,
        coverPhotoSubmissionId: coverPhotoId,
        customName: mergeName,
        customDescription: mergeDescription,
        customTips: mergeTips,
      });

    setSubmissions(nextSubs);
    if (syncedRemote) setBackendSynced(true);
    setMergeGroup(null);
    onRefreshDestinations();
    const creditNames = (mergedDest.contributors || [])
      .map((c) => `${c.name} (${c.role})`)
      .join(' & ');
    showToast(
      `Destinasi "${mergedDest.name}" terbit hasil penggabungan ${mergeGroup.length} usulan! Kredit: ${creditNames}.`,
      'success'
    );
  };

  const toggleFacility = (label: string) => {
    setFormFacilities((prev) =>
      prev.includes(label) ? prev.filter((item) => item !== label) : [...prev, label]
    );
  };

  const handleApproveSubmission = async (sub: NewTour) => {
    const { createdDestination: created, submissions: nextSubs, syncedRemote } =
      await approveNewTourWithBridge(sub);
    // Pastikan nama pengusul, highlight Lokasi Baru, & Pop-Up Notifikasi Provinsi tercatat
    const enriched = {
      ...created,
      province: created.province || 'Sumatera Barat',
      province_code: created.province_code || '13',
      submitted_by_name: sub.submitter_name,
      operational_status: 'active' as const,
      is_new_highlight: true,
      new_until: new Date(Date.now() + 14 * 24 * 60 * 60 * 1000).toISOString(),
    };
    DestinationsRepo.save(enriched);
    NotifikasiRepo.broadcastNewDestination(enriched, {
      scope: 'province',
      province: enriched.province,
    });
    setSubmissions(nextSubs);
    if (syncedRemote) setBackendSynced(true);
    if (inspectingTour?.id === sub.id) setInspectingTour(null);
    onRefreshDestinations();
    showToast(
      `Usulan "${created.name}" (Pengusul: ${sub.submitter_name}) disetujui, masuk Highlight Lokasi Baru, & Pop-Up Notifikasi Provinsi Sumatera Barat dipicu.`,
      'success'
    );
  };

  const handleRejectSubmission = async (sub: NewTour) => {
    const reason = window.prompt(
      `Masukkan alasan penolakan untuk usulan "${sub.name}":`,
      'Belum memenuhi kriteria akses aman & kelengkapan foto lokasi.'
    );
    if (reason === null) return;
    const { submissions: updated, syncedRemote } = await rejectNewTourWithBridge(
      sub.id,
      reason.trim() || 'Belum memenuhi kriteria kurasi Dispar Sumbar.'
    );
    setSubmissions(updated);
    if (syncedRemote) setBackendSynced(true);
    if (inspectingTour?.id === sub.id) setInspectingTour(null);
    showToast(`Usulan "${sub.name}" ditolak dan notifikasi dikirim ke pengusul.`, 'info');
  };

  const handleSaveNewTour = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!formName.trim() || !formSubmitterName.trim() || !formTips.trim()) {
      showToast('Nama destinasi, nama pengusul, dan Tips Menjaga Tempat wajib diisi.', 'warning');
      return;
    }

    const matchedCat = masterCategories.find(
      (c) => c.name.toLowerCase() === formCategory.toLowerCase()
    );
    const primaryPhoto =
      formPhotoUrl ||
      'https://images.unsplash.com/photo-1596401057633-54a8fe8ef647?auto=format&fit=crop&w=900&q=80';
    const galleryClean = formGalleryImages.filter((u) => u && u !== primaryPhoto);

    const newItem: NewTour = {
      id: `nt-${Date.now().toString(36)}`,
      user_id: 'usr-tourist-01',
      name: formName.trim(),
      category_id: matchedCat?.id || categoryNameToId(normalizeDestinationCategory(formCategory)),
      category: matchedCat?.name || formCategory,
      city_regency: formRegency,
      description: formDescription.trim(),
      latitude: Number(formLat),
      longitude: Number(formLng),
      tips_menjaga: formTips.trim(),
      facilities: formFacilities,
      photo_url: primaryPhoto,
      gallery_images: galleryClean,
      photo_360_url: formPhoto360Url.trim() || undefined,
      signal_level: formSignalLevel,
      vehicle_access: formVehicleAccess.trim() || undefined,
      trail_level: formTrailLevel,
      guide_need: formGuideNeed,
      is_sensitive: formSensitive,
      status: 'pending',
      submitter_name: formSubmitterName.trim(),
      submitter_phone: formSubmitterPhone.trim() || '6281234567890',
      created_at: new Date().toISOString(),
    };

    const { submissions: updated, syncedRemote } = await createNewTourWithBridge(newItem);
    setSubmissions(updated);
    if (syncedRemote) setBackendSynced(true);
    setIsAddModalOpen(false);
    showToast(
      `Usulan destinasi "${newItem.name}" berhasil masuk antrean Meja Kurasi.`,
      'success'
    );
  };

  const handleSelectInspectThumbnail = (tour: NewTour, chosenUrl: string) => {
    const allPhotos = Array.from(
      new Set([tour.photo_url, ...(tour.gallery_images || [])].filter((u): u is string => Boolean(u)))
    );
    const nextGallery = allPhotos.filter((u) => u !== chosenUrl);
    const updatedTour: NewTour = {
      ...tour,
      photo_url: chosenUrl,
      gallery_images: nextGallery,
    };
    const nextList = NewTourRepo.save(updatedTour);
    setSubmissions(nextList);
    setInspectingTour(updatedTour);
    showToast('Thumbnail Utama usulan berhasil diperbarui.', 'success');
  };

  const filtered = submissions.filter((sub) => {
    const q = searchTerm.trim().toLowerCase();
    const matchesSearch =
      !q ||
      sub.name.toLowerCase().includes(q) ||
      sub.submitter_name.toLowerCase().includes(q) ||
      sub.description.toLowerCase().includes(q) ||
      sub.tips_menjaga.toLowerCase().includes(q);
    const matchesStatus = statusFilter === 'ALL' || sub.status === statusFilter;
    const matchesRegency =
      regencyFilter === 'Semua Kab/Kota' || sub.city_regency === regencyFilter;
    const matchesCat =
      categoryFilter === 'ALL' ||
      sub.category === categoryFilter ||
      sub.category_id === categoryFilter;
    return matchesSearch && matchesStatus && matchesRegency && matchesCat;
  });

  const pendingCount = submissions.filter((s) => s.status === 'pending').length;
  const approvedCount = submissions.filter((s) => s.status === 'approved').length;
  const rejectedCount = submissions.filter((s) => s.status === 'rejected').length;

  return (
    <div className="space-y-6">
      {/* HEADER MEJA KURASI USULAN DESTINASI WISATAWAN (TABEL new_tour) */}
      <div className="bg-white rounded-2xl p-5 border border-[#234B24]/15 flex flex-col md:flex-row md:items-center justify-between gap-4 shadow-sm">
        <div className="space-y-1">
          <div className="flex items-center gap-2 flex-wrap">
            <span
              className={`px-2.5 py-0.5 rounded-full text-[10px] font-extrabold border inline-flex items-center gap-1 ${
                backendSynced
                  ? 'bg-emerald-50 text-emerald-800 border-emerald-300'
                  : 'bg-amber-50 text-amber-800 border-amber-300'
              }`}
            >
              <span
                className={`w-1.5 h-1.5 rounded-full ${
                  backendSynced ? 'bg-emerald-600 animate-pulse' : 'bg-amber-500'
                }`}
              />
              {backendSynced ? 'Server Terhubung' : 'Mode Offline'}
            </span>
          </div>
          <h2 className="text-base font-extrabold text-[#1B1F1A]">
            Kurasi Usulan Destinasi Wisatawan
          </h2>
          <p className="text-xs text-[#4A5248]">
            Tinjau usulan destinasi baru dari komunitas. Usulan yang disetujui otomatis masuk ke Direktori Destinasi lengkap dengan indikator medan dan panduan etika.
          </p>
        </div>

        <div className="flex items-center gap-2 shrink-0">
          <button
            type="button"
            onClick={() => void loadFromBackend(true)}
            disabled={isSyncingBackend}
            className="min-h-[38px] px-3.5 py-1.5 rounded-xl bg-[#F6F3EC] hover:bg-[#E4E9DA] border border-[#CFD8BE] text-[#234B24] text-xs font-bold inline-flex items-center gap-1.5 transition"
          >
            <RefreshCw className={`w-3.5 h-3.5 ${isSyncingBackend ? 'animate-spin' : ''}`} />
            <span>Segarkan Usulan</span>
          </button>
        </div>
      </div>

      <div className="grid grid-cols-1 sm:grid-cols-3 gap-4">
        <div className="p-4 rounded-2xl bg-[#FFEDD5]/60 border border-[#FDBA74] flex items-center justify-between">
          <div>
            <span className="text-[11px] font-extrabold text-[#C2410C] uppercase tracking-wider">
              Menunggu Kurasi (Pending)
            </span>
            <div className="text-2xl font-black text-[#C2410C] mt-1">{pendingCount} Usulan</div>
            <p className="text-[11px] text-[#9A3412] mt-0.5">
              Satu pintu kurasi dari form Usul Destinasi Mobile
            </p>
          </div>
          <div className="w-10 h-10 rounded-xl bg-[#F26B4B] text-white flex items-center justify-center shadow-sm">
            <Clock className="w-5 h-5" />
          </div>
        </div>

        <div className="p-4 rounded-2xl bg-[#CCFBF1]/60 border border-[#99F6E4] flex items-center justify-between">
          <div>
            <span className="text-[11px] font-extrabold text-[#0D9488] uppercase tracking-wider">
              Disetujui &amp; Terbit
            </span>
            <div className="text-2xl font-black text-[#0D9488] mt-1">{approvedCount} Usulan</div>
            <p className="text-[11px] text-[#0F766E] mt-0.5">
              Otomatis masuk Direktori Utama + Kredit Kontributor
            </p>
          </div>
          <div className="w-10 h-10 rounded-xl bg-[#0D9488] text-white flex items-center justify-center shadow-sm">
            <CheckCircle2 className="w-5 h-5" />
          </div>
        </div>

        <div className="p-4 rounded-2xl bg-white border border-[#234B24]/10 flex items-center justify-between">
          <div>
            <span className="text-[11px] font-extrabold text-[#767676] uppercase tracking-wider">
              Ditolak / Belum Layak
            </span>
            <div className="text-2xl font-black text-[#1B1F1A] mt-1">{rejectedCount} Usulan</div>
            <p className="text-[11px] text-[#4A5248] mt-0.5">
              Notifikasi alasan penolakan dikirim ke pengguna
            </p>
          </div>
          <div className="w-10 h-10 rounded-xl bg-gray-200 text-[#4A5248] flex items-center justify-center">
            <XCircle className="w-5 h-5" />
          </div>
        </div>
      </div>

      {/* BANNER DETEKSI OTOMATIS USULAN DUPLIKAT */}
      {duplicateGroups.length > 0 && (
        <div className="p-4 rounded-2xl bg-amber-50 border border-amber-300 space-y-3">
          <div className="flex items-start gap-3">
            <div className="w-9 h-9 rounded-xl bg-amber-500 text-white flex items-center justify-center shrink-0 mt-0.5">
              <GitMerge className="w-5 h-5" />
            </div>
            <div className="flex-1 text-xs">
              <h3 className="font-extrabold text-amber-950">
                Terdeteksi {duplicateGroups.length} Kelompok Usulan Tempat yang Sama (Duplikat)
              </h3>
              <p className="text-amber-900/90 mt-0.5 leading-relaxed">
                Anda dapat menggabungkan usulan serupa: pilih <strong>deskripsi/data terbaik</strong> dari satu pengusul dan <strong>foto terbaik</strong> dari pengusul lain. Semua nama pengusul otomatis dicantumkan sebagai <strong>Kontributor</strong> tanpa ada yang ditolak.
              </p>
            </div>
          </div>

          <div className="space-y-2">
            {duplicateGroups.map((group, idx) => (
              <div
                key={idx}
                className="p-3 rounded-xl bg-white border border-amber-200 flex flex-col sm:flex-row sm:items-center justify-between gap-3 text-xs"
              >
                <div>
                  <div className="font-extrabold text-[#1B1F1A]">
                    {group.map((g) => `"${g.name}"`).join(' + ')}
                  </div>
                  <div className="text-[11px] text-[#4A5248] mt-0.5">
                    {group.length} Pengusul:{' '}
                    <strong className="text-[#234B24]">
                      {group.map((g) => g.submitter_name).join(', ')}
                    </strong>{' '}
                    · {group[0].city_regency}
                  </div>
                </div>
                <button
                  type="button"
                  onClick={() => openMergeModal(group)}
                  className="min-h-[38px] px-4 py-1.5 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-[#F6F3EC] text-xs font-bold inline-flex items-center gap-1.5 shadow-sm shrink-0 transition"
                >
                  <GitMerge className="w-3.5 h-3.5 text-[#F26B4B]" />
                  <span>Gabungkan &amp; Pilih Terbaik</span>
                </button>
              </div>
            ))}
          </div>
        </div>
      )}

      <div className="bg-white rounded-2xl p-4 border border-[#234B24]/10 flex flex-col md:flex-row md:items-center justify-between gap-3">
        <div className="flex items-center gap-2 flex-wrap flex-1">
          <div className="relative min-w-[220px] flex-1 max-w-sm">
            <Search className="w-3.5 h-3.5 text-[#767676] absolute left-3 top-1/2 -translate-y-1/2" />
            <input
              type="text"
              value={searchTerm}
              onChange={(e) => setSearchTerm(e.target.value)}
              placeholder="Cari usulan, pengusul, atau tips menjaga..."
              className="w-full min-h-[40px] pl-9 pr-3.5 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-medium text-[#1B1F1A]"
            />
          </div>

          <select
            value={statusFilter}
            onChange={(e) => setStatusFilter(e.target.value as 'ALL' | NewTourStatus)}
            className="min-h-[40px] px-3 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold text-[#1B1F1A]"
          >
            <option value="ALL">Semua Status ({submissions.length})</option>
            <option value="pending">Pending ({pendingCount})</option>
            <option value="approved">Approved ({approvedCount})</option>
            <option value="rejected">Rejected ({rejectedCount})</option>
          </select>

          <select
            value={regencyFilter}
            onChange={(e) => setRegencyFilter(e.target.value)}
            className="min-h-[40px] px-3 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold text-[#1B1F1A]"
          >
            {SUMBAR_REGENCIES.map((reg) => (
              <option key={reg} value={reg}>
                {reg}
              </option>
            ))}
          </select>

          <select
            value={categoryFilter}
            onChange={(e) => setCategoryFilter(e.target.value)}
            className="min-h-[40px] px-3 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold text-[#1B1F1A]"
          >
            <option value="ALL">Semua Kategori ({masterCategories.length})</option>
            {masterCategories.map((cat) => (
              <option key={cat.id} value={cat.name}>
                {cat.name}
              </option>
            ))}
          </select>
        </div>

        <button
          type="button"
          onClick={() => {
            setFormName('');
            setFormSubmitterName('');
            setFormSubmitterPhone('');
            setFormRegency('Kab. Lima Puluh Kota');
            setFormCategory(masterCategories.find((c) => c.name === 'Hidden Gem')?.name || masterCategories[0]?.name || 'Hidden Gem');
            setFormLat(-0.1023);
            setFormLng(100.6728);
            setFormDescription('');
            setFormTips('');
            setFormFacilities(['Jalur Trekking', 'Spot Foto']);
            setFormPhotoUrl('');
            setFormGalleryImages([]);
            setFormSensitive(false);
            setIsAddModalOpen(true);
          }}
          className="min-h-[40px] px-4 py-2 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-[#F6F3EC] text-xs font-bold flex items-center gap-1.5 shadow-sm transition"
        >
          <Plus className="w-3.5 h-3.5" />
          <span>Input Usulan Destinasi</span>
        </button>
      </div>

      <div className="bg-white rounded-2xl border border-[#234B24]/10 overflow-hidden shadow-sm">
        <div className="overflow-x-auto">
          <table className="w-full text-left text-xs">
            <thead className="bg-[#F6F3EC] text-[#234B24] font-extrabold uppercase text-[10px] tracking-wider border-b border-[#CFD8BE]">
              <tr>
                <th className="py-3.5 px-4">Foto &amp; Destinasi Usulan</th>
                <th className="py-3.5 px-4">Wilayah, Kategori &amp; GPS</th>
                <th className="py-3.5 px-4">Tips Menjaga &amp; Fasilitas</th>
                <th className="py-3.5 px-4">Pengusul</th>
                <th className="py-3.5 px-4">Status</th>
                <th className="py-3.5 px-4 text-right">Kurasi Admin</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-[#E4E9DA]">
              {filtered.length === 0 ? (
                <tr>
                  <td colSpan={6} className="py-10 text-center text-[#767676]">
                    Tidak ada usulan destinasi yang sesuai filter.
                  </td>
                </tr>
              ) : (
                filtered.map((sub) => {
                  const dupGroup = duplicateGroupById.get(sub.id);
                  return (
                    <tr key={sub.id} className="hover:bg-[#F6F3EC]/40 transition align-top">
                      <td className="py-3.5 px-4 max-w-xs">
                        <div className="flex items-start gap-3">
                          <div className="relative w-14 h-12 rounded-lg overflow-hidden bg-gray-100 shrink-0 border border-black/5">
                            {sub.photo_url ? (
                              <img
                                src={sub.photo_url}
                                alt={sub.name}
                                className="w-full h-full object-cover"
                              />
                            ) : (
                              <div className="w-full h-full flex items-center justify-center text-gray-400">
                                <ImageIcon className="w-4 h-4" />
                              </div>
                            )}
                            {(sub.gallery_images?.length || 0) > 0 && (
                              <span className="absolute bottom-0.5 right-0.5 px-1 py-0.2 rounded bg-black/70 text-white text-[9px] font-bold">
                                +{(sub.gallery_images || []).length}
                              </span>
                            )}
                          </div>
                          <div>
                            <div className="flex items-center gap-1.5 flex-wrap">
                              <span className="font-extrabold text-[#1B1F1A]">{sub.name}</span>
                              {dupGroup && sub.status === 'pending' && (
                                <span className="px-2 py-0.5 rounded-full text-[9px] font-black bg-amber-100 text-amber-800 border border-amber-300 inline-flex items-center gap-1">
                                  <GitMerge className="w-2.5 h-2.5" />
                                  Duplikat ({dupGroup.length})
                                </span>
                              )}
                            </div>
                            <div className="text-[11px] text-[#4A5248] line-clamp-2 mt-0.5">
                              {sub.description}
                            </div>
                          </div>
                        </div>
                      </td>

                      <td className="py-3.5 px-4">
                        <div className="font-semibold text-[#1B1F1A]">{sub.city_regency}</div>
                        <div className="text-[10px] text-[#234B24] font-bold mt-0.5">
                          {sub.category}
                        </div>
                        <div className="mt-1 inline-flex items-center gap-1 text-[10px] font-mono text-[#4A5248]">
                          {sub.is_sensitive ? (
                            <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-full bg-purple-100 text-purple-800 font-bold">
                              <EyeOff className="w-3 h-3" />
                              GPS Terlindungi (Sensitif)
                            </span>
                          ) : (
                            <a
                              href={buildGoogleMapsUrl(sub.latitude, sub.longitude)}
                              target="_blank"
                              rel="noopener noreferrer"
                              title={`Koordinat: ${sub.latitude.toFixed(4)}, ${sub.longitude.toFixed(4)}`}
                              className="inline-flex items-center gap-1 text-[#234B24] font-bold hover:underline"
                            >
                              <MapPin className="w-3 h-3 text-[#F26B4B]" />
                              <span>Buka Maps ↗</span>
                            </a>
                          )}
                        </div>
                      </td>

                      <td className="py-3.5 px-4 max-w-xs">
                        <div className="p-2 rounded-xl bg-[#E4E9DA]/60 border border-[#CFD8BE] text-[11px] text-[#1B1F1A]">
                          <div className="font-bold text-[#234B24] flex items-center gap-1 mb-0.5">
                            <Sparkles className="w-3 h-3" /> Tips Menjaga Tempat:
                          </div>
                          <p className="line-clamp-2">{sub.tips_menjaga}</p>
                        </div>
                        {sub.facilities && sub.facilities.length > 0 && (
                          <div className="flex flex-wrap gap-1 mt-1.5">
                            {sub.facilities.map((fac) => (
                              <span
                                key={fac}
                                className="px-1.5 py-0.5 rounded bg-[#F6F3EC] border border-[#CFD8BE] text-[10px] font-semibold text-[#4A5248]"
                              >
                                {fac}
                              </span>
                            ))}
                          </div>
                        )}
                      </td>

                      <td className="py-3.5 px-4">
                        <div className="font-bold text-[#1B1F1A]">{sub.submitter_name}</div>
                        <div className="text-[10px] font-mono text-[#767676]">
                          {sub.submitter_phone}
                        </div>
                      </td>

                      <td className="py-3.5 px-4">
                        {sub.status === 'pending' && (
                          <span className="px-2.5 py-1 rounded-full text-[10px] font-extrabold bg-[#FFEDD5] text-[#C2410C] inline-flex items-center gap-1">
                            <Clock className="w-3 h-3" /> Pending
                          </span>
                        )}
                        {sub.status === 'approved' && (
                          <div className="space-y-1">
                            <span className="px-2.5 py-1 rounded-full text-[10px] font-bold bg-[#CCFBF1] text-[#0D9488] inline-flex items-center gap-1">
                              <CheckCircle2 className="w-3 h-3" /> Approved
                            </span>
                            {sub.merged_role && (
                              <div className="text-[10px] font-bold text-[#234B24]">
                                {sub.merged_role}
                              </div>
                            )}
                          </div>
                        )}
                        {sub.status === 'rejected' && (
                          <span className="px-2.5 py-1 rounded-full text-[10px] font-bold bg-red-100 text-red-700 inline-flex items-center gap-1">
                            <XCircle className="w-3 h-3" /> Rejected
                          </span>
                        )}
                      </td>

                      <td className="py-3.5 px-4 text-right whitespace-nowrap">
                        <div className="inline-flex items-center justify-end gap-1.5 whitespace-nowrap">
                          <button
                            type="button"
                            onClick={() => setInspectingTour(sub)}
                            className="px-2.5 py-1.5 rounded-lg bg-[#F6F3EC] hover:bg-[#E4E9DA] text-[#234B24] border border-[#CFD8BE] font-bold text-[11px] inline-flex items-center gap-1 whitespace-nowrap"
                            title="Tinjau detail usulan destinasi"
                          >
                            <Eye className="w-3.5 h-3.5" /> Tinjau
                          </button>
                          {sub.status === 'pending' ? (
                            <>
                              {dupGroup && (
                                <button
                                  type="button"
                                  onClick={() => openMergeModal(dupGroup)}
                                  className="px-2.5 py-1.5 rounded-lg bg-amber-500 hover:bg-amber-600 text-white font-bold text-[11px] inline-flex items-center gap-1"
                                  title="Gabungkan dengan usulan serupa"
                                >
                                  <GitMerge className="w-3.5 h-3.5" /> Gabungkan
                                </button>
                              )}
                              <button
                                type="button"
                                onClick={() => void handleApproveSubmission(sub)}
                                className="px-3 py-1.5 rounded-lg bg-[#234B24] hover:bg-[#1B3B1C] text-white font-bold text-[11px] inline-flex items-center gap-1"
                              >
                                <Check className="w-3.5 h-3.5" /> Setujui
                              </button>
                              <button
                                type="button"
                                onClick={() => void handleRejectSubmission(sub)}
                                className="px-2.5 py-1.5 rounded-lg bg-red-100 hover:bg-red-200 text-red-700 font-bold text-[11px] inline-flex items-center gap-1"
                              >
                                <X className="w-3.5 h-3.5" /> Tolak
                              </button>
                            </>
                          ) : sub.status === 'approved' ? (
                            <span className="text-[11px] text-[#0D9488] font-bold inline-flex items-center gap-1">
                              <CheckCircle2 className="w-3.5 h-3.5" /> Terbit di Direktori
                            </span>
                          ) : (
                            <button
                              type="button"
                              onClick={() => void handleApproveSubmission(sub)}
                              className="px-2.5 py-1 rounded-lg text-[10px] font-bold text-[#234B24] border border-[#234B24]/20 hover:bg-[#234B24]/10"
                            >
                              Tinjau Ulang &amp; Setujui
                            </button>
                          )}
                        </div>
                      </td>
                    </tr>
                  );
                })
              )}
            </tbody>
          </table>
        </div>
      </div>

      {/* ==================================================================== */}
      {/* MODAL GABUNGKAN USULAN DUPLIKAT (PICK BEST DATA + BEST PHOTO)        */}
      {/* ==================================================================== */}
      {mergeGroup && (
        <div
          role="dialog"
          aria-modal="true"
          className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm"
        >
          <div className="bg-white rounded-[28px] w-full max-w-3xl shadow-2xl border border-[#234B24]/10 max-h-[92vh] flex flex-col overflow-hidden">
            <div className="p-5 bg-[#234B24] text-[#F6F3EC] flex items-center justify-between shrink-0">
              <div className="flex items-center gap-3">
                <div className="w-9 h-9 rounded-xl bg-white/10 flex items-center justify-center">
                  <GitMerge className="w-5 h-5 text-[#F26B4B]" />
                </div>
                <div>
                  <span className="text-[10px] font-bold uppercase tracking-wider text-[#A7F3D0]">
                    Kurasi Kolaboratif · {mergeGroup.length} Usulan Serupa
                  </span>
                  <h3 className="text-base font-extrabold">
                    Gabungkan Usulan &amp; Cantumkan Kredit Kontributor
                  </h3>
                </div>
              </div>
              <button
                type="button"
                onClick={() => setMergeGroup(null)}
                className="w-8 h-8 rounded-full bg-white/10 hover:bg-white/20 flex items-center justify-center text-white"
              >
                <X className="w-4 h-4" />
              </button>
            </div>

            <form onSubmit={handleConfirmMerge} className="p-6 overflow-y-auto space-y-5 text-xs">
              {/* LANGKAH 1: PILIH DATA & DESKRIPSI TERBAIK */}
              <div className="space-y-2.5">
                <h4 className="font-extrabold text-[#234B24] uppercase tracking-wider text-[11px]">
                  1. Pilih Sumber Data, Deskripsi &amp; Koordinat Terbaik
                </h4>
                <div className="grid grid-cols-1 md:grid-cols-2 gap-3">
                  {mergeGroup.map((sub) => {
                    const selected = primaryDataId === sub.id;
                    return (
                      <button
                        key={sub.id}
                        type="button"
                        onClick={() => handleSelectPrimaryData(sub)}
                        className={`text-left p-3.5 rounded-2xl border-2 transition ${
                          selected
                            ? 'border-[#234B24] bg-[#E4E9DA]/50'
                            : 'border-[#CFD8BE] bg-[#F6F3EC]/60 hover:border-[#234B24]/40'
                        }`}
                      >
                        <div className="flex items-center justify-between gap-2">
                          <span className="font-extrabold text-[#1B1F1A]">{sub.name}</span>
                          <span
                            className={`px-2 py-0.5 rounded-full text-[10px] font-black ${
                              selected
                                ? 'bg-[#234B24] text-white'
                                : 'bg-white text-[#4A5248] border border-[#CFD8BE]'
                            }`}
                          >
                            {selected ? 'Dipilih (Data)' : 'Pilih Data'}
                          </span>
                        </div>
                        <p className="text-[11px] text-[#4A5248] mt-1 line-clamp-2">
                          {sub.description}
                        </p>
                        <div className="mt-2 text-[10px] font-bold text-[#234B24]">
                          Pengusul: {sub.submitter_name} · {sub.city_regency}
                        </div>
                      </button>
                    );
                  })}
                </div>
              </div>

              {/* LANGKAH 2: PILIH FOTO COVER TERBAIK */}
              <div className="space-y-2.5">
                <h4 className="font-extrabold text-[#234B24] uppercase tracking-wider text-[11px] flex items-center gap-1.5">
                  <Camera className="w-3.5 h-3.5 text-[#F26B4B]" />
                  <span>
                    2. Pilih Foto Utama (Cover) Terbaik — Foto lain otomatis tersimpan ke galeri
                  </span>
                </h4>
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                  {mergeGroup.map((sub) => {
                    const selected = coverPhotoId === sub.id;
                    return (
                      <button
                        key={sub.id}
                        type="button"
                        onClick={() => setCoverPhotoId(sub.id)}
                        className={`text-left rounded-2xl overflow-hidden border-2 transition ${
                          selected
                            ? 'border-[#F26B4B] ring-2 ring-[#F26B4B]/20'
                            : 'border-[#CFD8BE] opacity-85 hover:opacity-100'
                        }`}
                      >
                        <div className="aspect-[16/9] bg-black/10 relative">
                          {sub.photo_url ? (
                            <img
                              src={sub.photo_url}
                              alt={sub.name}
                              className="w-full h-full object-cover"
                            />
                          ) : (
                            <div className="w-full h-full flex items-center justify-center text-gray-400">
                              <ImageIcon className="w-6 h-6" />
                            </div>
                          )}
                          {selected && (
                            <span className="absolute top-2 right-2 px-2.5 py-1 rounded-full bg-[#F26B4B] text-white text-[10px] font-black shadow-sm">
                              ✓ Foto Cover Terpilih
                            </span>
                          )}
                        </div>
                        <div className="p-2.5 bg-[#F6F3EC] flex items-center justify-between text-[11px]">
                          <span className="font-bold text-[#1B1F1A]">
                            Foto oleh {sub.submitter_name}
                          </span>
                          <span className="text-[10px] text-[#4A5248]">
                            {selected ? 'Utama' : 'Masuk Galeri'}
                          </span>
                        </div>
                      </button>
                    );
                  })}
                </div>
              </div>

              {/* LANGKAH 3: SUNTHING HASIL GABUNGAN */}
              <div className="space-y-3 p-4 rounded-2xl bg-[#F6F3EC] border border-[#CFD8BE]">
                <h4 className="font-extrabold text-[#234B24] uppercase tracking-wider text-[11px]">
                  3. Hasil Final Destinasi &amp; Gabungan Tips
                </h4>
                <div>
                  <label className="block font-bold text-[#1B1F1A] mb-1">Nama Final Destinasi *</label>
                  <input
                    type="text"
                    required
                    value={mergeName}
                    onChange={(e) => setMergeName(e.target.value)}
                    className="w-full min-h-[40px] px-3 py-2 rounded-xl bg-white border border-[#CFD8BE] font-bold"
                  />
                </div>
                <div>
                  <label className="block font-bold text-[#1B1F1A] mb-1">Deskripsi Final</label>
                  <textarea
                    rows={2}
                    value={mergeDescription}
                    onChange={(e) => setMergeDescription(e.target.value)}
                    className="w-full p-3 rounded-xl bg-white border border-[#CFD8BE]"
                  />
                </div>
                <div>
                  <label className="block font-bold text-[#1B1F1A] mb-1">
                    Tips Menjaga Tempat Ini (Otomatis Digabung dari Semua Pengusul)
                  </label>
                  <textarea
                    rows={2}
                    value={mergeTips}
                    onChange={(e) => setMergeTips(e.target.value)}
                    className="w-full p-3 rounded-xl bg-white border border-[#CFD8BE]"
                  />
                </div>
              </div>

              {/* PRATINJAU KREDIT KONTRIBUTOR ("DIUSULKAN OLEH") */}
              <div className="p-4 rounded-2xl bg-[#E4E9DA]/70 border border-[#234B24]/20 space-y-2">
                <div className="font-extrabold text-[#234B24] flex items-center gap-1.5">
                  <Users className="w-4 h-4" />
                  <span>Pratinjau Kredit Kontributor (Tampil di Detail Destinasi)</span>
                </div>
                <div className="flex flex-wrap gap-2">
                  {mergeGroup.map((sub) => {
                    const isPrimary = sub.id === primaryDataId;
                    const isPhoto = sub.id === coverPhotoId;
                    const role =
                      isPrimary && isPhoto
                        ? 'Pengusul Utama'
                        : isPrimary
                        ? 'Kontributor Data & Tips'
                        : isPhoto
                        ? 'Kontributor Foto'
                        : 'Pengusul Bersama';
                    return (
                      <span
                        key={sub.id}
                        className="px-3 py-1 rounded-full bg-white border border-[#234B24]/20 text-[11px] font-bold text-[#1B1F1A]"
                      >
                        {sub.submitter_name}{' '}
                        <span className="text-[#234B24] font-extrabold">({role})</span>
                      </span>
                    );
                  })}
                </div>
                <p className="text-[10.5px] text-[#4A5248]">
                  Semua pengusul di atas akan berstatus <strong>Approved (Digabungkan)</strong> dan menerima notifikasi apresiasi.
                </p>
              </div>

              <div className="pt-2 flex items-center justify-end gap-2.5 border-t border-[#234B24]/10">
                <button
                  type="button"
                  onClick={() => setMergeGroup(null)}
                  className="min-h-[42px] px-4 py-2 rounded-xl text-xs font-bold text-[#4A5248] hover:bg-[#F6F3EC]"
                >
                  Batal
                </button>
                <button
                  type="submit"
                  className="min-h-[42px] px-5 py-2 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-[#F6F3EC] text-xs font-bold inline-flex items-center gap-2 shadow-sm"
                >
                  <GitMerge className="w-4 h-4 text-[#F26B4B]" />
                  <span>Gabungkan &amp; Terbitkan 1 Destinasi</span>
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* MODAL INPUT USULAN DESTINASI BARU */}
      {isAddModalOpen && (
        <div
          role="dialog"
          aria-modal="true"
          className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm"
        >
          <div className="bg-white rounded-[28px] w-full max-w-2xl p-6 shadow-2xl border border-[#234B24]/10 max-h-[92vh] flex flex-col overflow-hidden">
            <div className="flex items-center justify-between pb-3 border-b border-[#234B24]/10 shrink-0">
              <div className="flex items-center gap-2.5">
                <div className="w-9 h-9 rounded-xl bg-[#234B24] text-[#F6F3EC] flex items-center justify-center">
                  <Inbox className="w-5 h-5" />
                </div>
                <div>
                  <h3 className="text-base font-extrabold text-[#1B1F1A]">
                    Formulir Usulan Destinasi Baru
                  </h3>
                  <p className="text-[11px] text-[#4A5248]">
                    {masterCategories.length} Master Kategori · {masterFacilities.length} Master Fasilitas · Multi-Foto &amp; Tips Menjaga
                  </p>
                </div>
              </div>
              <button
                type="button"
                onClick={() => setIsAddModalOpen(false)}
                className="w-8 h-8 rounded-full flex items-center justify-center text-[#767676] hover:bg-gray-100"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            <form onSubmit={handleSaveNewTour} className="mt-4 space-y-4 overflow-y-auto pr-1">
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                <div>
                  <label className="block text-xs font-bold text-[#1B1F1A] mb-1">
                    Nama Destinasi *
                  </label>
                  <input
                    type="text"
                    required
                    value={formName}
                    onChange={(e) => setFormName(e.target.value)}
                    placeholder="Contoh: Air Terjun Sarasah Barasok"
                    className="w-full min-h-[42px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold"
                  />
                </div>
                <div>
                  <label className="block text-xs font-bold text-[#1B1F1A] mb-1">
                    Master Kategori *
                  </label>
                  <select
                    value={formCategory}
                    onChange={(e) => setFormCategory(e.target.value)}
                    className="w-full min-h-[42px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold"
                  >
                    {masterCategories.map((cat) => (
                      <option key={cat.id} value={cat.name}>
                        {cat.name}
                      </option>
                    ))}
                  </select>
                </div>
              </div>

              <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
                <div>
                  <label className="block text-xs font-bold text-[#1B1F1A] mb-1">Kab/Kota *</label>
                  <select
                    value={formRegency}
                    onChange={(e) => setFormRegency(e.target.value)}
                    className="w-full min-h-[42px] px-3 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold"
                  >
                    {SUMBAR_REGENCIES.filter((r) => r !== 'Semua Kab/Kota').map((reg) => (
                      <option key={reg} value={reg}>
                        {reg}
                      </option>
                    ))}
                  </select>
                </div>
                <div>
                  <label className="block text-xs font-bold text-[#1B1F1A] mb-1">Latitude GPS</label>
                  <input
                    type="number"
                    step="0.0001"
                    value={formLat}
                    onChange={(e) => setFormLat(Number(e.target.value))}
                    className="w-full min-h-[42px] px-3 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-mono"
                  />
                </div>
                <div>
                  <label className="block text-xs font-bold text-[#1B1F1A] mb-1">
                    Longitude GPS
                  </label>
                  <input
                    type="number"
                    step="0.0001"
                    value={formLng}
                    onChange={(e) => setFormLng(Number(e.target.value))}
                    className="w-full min-h-[42px] px-3 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-mono"
                  />
                </div>
              </div>

              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                <div>
                  <label className="block text-xs font-bold text-[#1B1F1A] mb-1">
                    Nama Pengusul *
                  </label>
                  <input
                    type="text"
                    required
                    value={formSubmitterName}
                    onChange={(e) => setFormSubmitterName(e.target.value)}
                    placeholder="Contoh: Ilham Fathoni"
                    className="w-full min-h-[42px] px-3 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs"
                  />
                </div>
                <div>
                  <label className="block text-xs font-bold text-[#1B1F1A] mb-1">WhatsApp</label>
                  <input
                    type="tel"
                    value={formSubmitterPhone}
                    onChange={(e) => setFormSubmitterPhone(e.target.value)}
                    placeholder="6281234567890"
                    className="w-full min-h-[42px] px-3 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-mono"
                  />
                </div>
              </div>

              <div>
                <label className="block text-xs font-bold text-[#1B1F1A] mb-1.5">
                  Fasilitas Tersedia di Lokasi (Multi-Select Sinkron Mobile)
                </label>
                <div className="flex flex-wrap gap-1.5">
                  {masterFacilities.map((fac) => {
                    const active = formFacilities.includes(fac.name);
                    return (
                      <button
                        key={fac.id}
                        type="button"
                        onClick={() => toggleFacility(fac.name)}
                        className={`px-3 py-1.5 rounded-full text-[11px] font-bold border transition inline-flex items-center gap-1.5 ${
                          active
                            ? 'bg-[#234B24] text-white border-[#234B24]'
                            : 'bg-[#F6F3EC] text-[#4A5248] border-[#CFD8BE] hover:border-[#234B24]/40'
                        }`}
                      >
                        {fac.icon_url && (
                          <img
                            src={fac.icon_url}
                            alt=""
                            className="w-3.5 h-3.5 object-contain shrink-0"
                          />
                        )}
                        <span>{fac.name}</span>
                      </button>
                    );
                  })}
                </div>
              </div>

              <div>
                <label className="block text-xs font-bold text-[#1B1F1A] mb-1">
                  Tips Menjaga Tempat Ini (Wajib) *
                </label>
                <textarea
                  rows={2}
                  required
                  value={formTips}
                  onChange={(e) => setFormTips(e.target.value)}
                  placeholder="Contoh: Bawa pulang sampah plastik dan lapor Pokdarwis sebelum masuk hutan..."
                  className="w-full p-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs"
                />
              </div>

              <div>
                <label className="block text-xs font-bold text-[#1B1F1A] mb-1">
                  Deskripsi Keindahan &amp; Akses
                </label>
                <textarea
                  rows={2}
                  value={formDescription}
                  onChange={(e) => setFormDescription(e.target.value)}
                  className="w-full p-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs"
                />
              </div>

              <label className="flex items-center gap-2 text-xs font-bold text-purple-900 bg-purple-50 p-3 rounded-xl border border-purple-200 cursor-pointer">
                <input
                  type="checkbox"
                  checked={formSensitive}
                  onChange={(e) => setFormSensitive(e.target.checked)}
                  className="w-4 h-4 accent-purple-700"
                />
                <span>
                  Lindungi Koordinat GPS (Kawasan Alam Sensitif / Hidden Gem sebelum kurasi)
                </span>
              </label>

              <MultiImageGalleryUploader
                label="Galeri Multi-Foto & Thumbnail Utama Usulan"
                helperText="Unggah beberapa foto sekaligus dan tetapkan 1 foto sebagai Thumbnail Utama."
                coverImage={formPhotoUrl}
                galleryImages={formGalleryImages}
                onChange={(nextCover, nextGallery) => {
                  setFormPhotoUrl(nextCover);
                  setFormGalleryImages(nextGallery);
                }}
              />

              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3 pt-1">
                <div>
                  <label className="block text-[11px] font-bold text-[#1B1F1A] mb-1">
                    URL Foto Panorama 360° (Opsional · Rasio 2:1)
                  </label>
                  <input
                    type="url"
                    value={formPhoto360Url}
                    onChange={(e) => setFormPhoto360Url(e.target.value)}
                    placeholder="https://.../panorama-360.jpg (otomatis ke Studio 360°)"
                    className="w-full h-10 px-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs"
                  />
                </div>
                <div>
                  <label className="block text-[11px] font-bold text-[#1B1F1A] mb-1">
                    Sinyal Seluler di Lokasi
                  </label>
                  <select
                    value={formSignalLevel}
                    onChange={(e) => setFormSignalLevel(e.target.value)}
                    className="w-full h-10 px-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-semibold"
                  >
                    <option value="4G Kuat">4G Kuat</option>
                    <option value="Sinyal Lemah">Sinyal Lemah</option>
                    <option value="Blank Spot">Blank Spot</option>
                  </select>
                </div>
                <div>
                  <label className="block text-[11px] font-bold text-[#1B1F1A] mb-1">
                    Akses Kendaraan
                  </label>
                  <input
                    type="text"
                    value={formVehicleAccess}
                    onChange={(e) => setFormVehicleAccess(e.target.value)}
                    placeholder="Motor, Mobil Pribadi, Jalan Kaki..."
                    className="w-full h-10 px-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs"
                  />
                </div>
                <div className="grid grid-cols-2 gap-2">
                  <div>
                    <label className="block text-[11px] font-bold text-[#1B1F1A] mb-1">
                      Level Jalur
                    </label>
                    <select
                      value={formTrailLevel}
                      onChange={(e) => setFormTrailLevel(e.target.value)}
                      className="w-full h-10 px-2.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-semibold"
                    >
                      <option value="Datar / Mudah">Datar / Mudah</option>
                      <option value="Sedang">Sedang</option>
                      <option value="Curam / Ekstrem">Curam / Ekstrem</option>
                    </select>
                  </div>
                  <div>
                    <label className="block text-[11px] font-bold text-[#1B1F1A] mb-1">
                      Pemandu
                    </label>
                    <select
                      value={formGuideNeed}
                      onChange={(e) => setFormGuideNeed(e.target.value)}
                      className="w-full h-10 px-2.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-semibold"
                    >
                      <option value="Mandiri">Mandiri</option>
                      <option value="Disarankan">Disarankan</option>
                      <option value="Wajib Pemandu">Wajib Pemandu</option>
                    </select>
                  </div>
                </div>
              </div>

              <div className="pt-3 flex items-center justify-end gap-2.5 border-t border-[#234B24]/10">
                <button
                  type="button"
                  onClick={() => setIsAddModalOpen(false)}
                  className="min-h-[42px] px-4 py-2 rounded-xl text-xs font-bold text-[#4A5248] hover:bg-[#F6F3EC]"
                >
                  Batal
                </button>
                <button
                  type="submit"
                  className="min-h-[42px] px-5 py-2 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-[#F6F3EC] text-xs font-bold flex items-center gap-2"
                >
                  <Plus className="w-4 h-4" />
                  <span>Kirim Usulan</span>
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* MODAL INSPEKSI DETAIL USULAN DESTINASI (MULTI-FOTO & PILIH THUMBNAIL) */}
      {inspectingTour && (() => {
        const inspectPhotos = Array.from(
          new Set(
            [inspectingTour.photo_url, ...(inspectingTour.gallery_images || [])].filter(
              (u): u is string => Boolean(u && u.trim())
            )
          )
        );
        return (
          <div
            role="dialog"
            aria-modal="true"
            className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm"
          >
            <div className="bg-white rounded-[28px] w-full max-w-2xl shadow-2xl border border-[#234B24]/10 max-h-[92vh] flex flex-col overflow-hidden">
              <div className="p-5 bg-[#234B24] text-[#F6F3EC] flex items-center justify-between shrink-0">
                <div>
                  <span className="text-[10px] font-bold uppercase tracking-wider text-[#A7F3D0]">
                    Inspeksi Kurasi Usulan · {inspectPhotos.length} Foto Terlampir
                  </span>
                  <h3 className="text-base font-extrabold">{inspectingTour.name}</h3>
                </div>
                <button
                  type="button"
                  onClick={() => setInspectingTour(null)}
                  className="w-8 h-8 rounded-full bg-white/10 hover:bg-white/20 flex items-center justify-center text-white"
                >
                  <X className="w-4 h-4" />
                </button>
              </div>

              <div className="p-6 overflow-y-auto space-y-4 text-xs">
                {inspectPhotos.length > 0 && (
                  <div className="space-y-2.5">
                    <div className="relative aspect-[16/9] rounded-2xl overflow-hidden bg-gray-100 border border-[#CFD8BE]">
                      <img
                        src={inspectPhotos[0]}
                        alt={inspectingTour.name}
                        className="w-full h-full object-cover"
                      />
                      <span className="absolute top-3 left-3 px-2.5 py-1 rounded-full bg-[#234B24] text-white text-[10px] font-extrabold inline-flex items-center gap-1 shadow-sm">
                        <Star className="w-3 h-3 fill-amber-400 text-amber-400" />
                        Thumbnail Utama
                      </span>
                    </div>

                    {inspectPhotos.length > 1 && (
                      <div className="space-y-1.5">
                        <div className="text-[11px] font-bold text-[#4A5248]">
                          Galeri Foto Pengusul ({inspectPhotos.length} foto) — Klik foto untuk menjadikannya Thumbnail Utama:
                        </div>
                        <div className="grid grid-cols-3 sm:grid-cols-4 gap-2">
                          {inspectPhotos.map((photoUrl, idx) => {
                            const isThumb = idx === 0;
                            return (
                              <button
                                key={`${photoUrl.slice(0, 48)}-${idx}`}
                                type="button"
                                onClick={() => {
                                  if (!isThumb) {
                                    handleSelectInspectThumbnail(inspectingTour, photoUrl);
                                  }
                                }}
                                className={`group relative rounded-xl overflow-hidden border-2 text-left transition ${
                                  isThumb
                                    ? 'border-[#234B24] ring-2 ring-[#234B24]/20'
                                    : 'border-[#CFD8BE] hover:border-[#234B24]'
                                }`}
                              >
                                <div className="aspect-[4/3] bg-gray-100">
                                  <img
                                    src={photoUrl}
                                    alt={`Foto ${idx + 1}`}
                                    className="w-full h-full object-cover"
                                  />
                                </div>
                                <div className="px-1.5 py-1 bg-white text-[10px] font-bold text-center truncate text-[#234B24]">
                                  {isThumb ? '★ Thumbnail' : 'Jadikan Thumbnail'}
                                </div>
                              </button>
                            );
                          })}
                        </div>
                      </div>
                    )}
                  </div>
                )}

                {inspectingTour.photo_360_url && (
                  <div className="p-3.5 rounded-2xl bg-[#E4E9DA]/60 border border-[#234B24]/20 flex flex-col sm:flex-row items-start sm:items-center gap-3">
                    <img
                      src={inspectingTour.photo_360_url}
                      alt="Pratinjau Panorama 360°"
                      className="w-28 h-14 rounded-xl object-cover border border-[#234B24]/20 shrink-0"
                    />
                    <div className="space-y-0.5">
                      <div className="text-[11px] font-extrabold text-[#234B24]">
                        Foto Panorama 360° Terlampir (dari Usul Destinasi Mobile)
                      </div>
                      <p className="text-[11px] text-[#4A5248]">
                        Saat usulan disetujui, panorama ini otomatis masuk sebagai scene pembuka di menu <strong>Panorama 360°</strong>.
                      </p>
                    </div>
                  </div>
                )}

                {(inspectingTour.signal_level ||
                  inspectingTour.vehicle_access ||
                  inspectingTour.trail_level ||
                  inspectingTour.guide_need) && (
                  <div className="flex flex-wrap gap-2">
                    {inspectingTour.vehicle_access && (
                      <span className="px-2.5 py-1 rounded-full bg-[#F6F3EC] border border-[#CFD8BE] text-[11px] font-bold text-[#1B1F1A]">
                        Kendaraan: {inspectingTour.vehicle_access}
                      </span>
                    )}
                    {inspectingTour.trail_level && (
                      <span className="px-2.5 py-1 rounded-full bg-[#F6F3EC] border border-[#CFD8BE] text-[11px] font-bold text-[#1B1F1A]">
                        Jalur: {inspectingTour.trail_level}
                      </span>
                    )}
                    {inspectingTour.signal_level && (
                      <span className="px-2.5 py-1 rounded-full bg-[#F6F3EC] border border-[#CFD8BE] text-[11px] font-bold text-[#1B1F1A]">
                        Sinyal: {inspectingTour.signal_level}
                      </span>
                    )}
                    {inspectingTour.guide_need && (
                      <span className="px-2.5 py-1 rounded-full bg-[#F6F3EC] border border-[#CFD8BE] text-[11px] font-bold text-[#1B1F1A]">
                        Pemandu: {inspectingTour.guide_need}
                      </span>
                    )}
                  </div>
                )}

                <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
                  <div className="p-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE]">
                    <div className="text-[10px] font-bold text-[#767676] uppercase">Kategori</div>
                    <div className="font-extrabold text-[#234B24] mt-0.5">{inspectingTour.category}</div>
                  </div>
                  <div className="p-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE]">
                    <div className="text-[10px] font-bold text-[#767676] uppercase">Wilayah &amp; Lokasi</div>
                    <div className="font-extrabold text-[#1B1F1A] mt-0.5">{inspectingTour.city_regency}</div>
                    {inspectingTour.is_sensitive ? (
                      <div className="text-[10px] font-bold text-purple-800 mt-0.5 inline-flex items-center gap-1">
                        <EyeOff className="w-3 h-3" /> GPS Terlindungi (Sensitif)
                      </div>
                    ) : (
                      <a
                        href={buildGoogleMapsUrl(inspectingTour.latitude, inspectingTour.longitude)}
                        target="_blank"
                        rel="noopener noreferrer"
                        className="text-[10px] font-bold text-[#234B24] hover:underline mt-0.5 inline-flex items-center gap-1"
                      >
                        <MapPin className="w-3 h-3 text-[#F26B4B]" /> Buka Google Maps ↗
                      </a>
                    )}
                  </div>
                  <div className="p-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE]">
                    <div className="text-[10px] font-bold text-[#767676] uppercase">Pengusul Komunitas</div>
                    <div className="font-extrabold text-[#1B1F1A] mt-0.5">{inspectingTour.submitter_name}</div>
                    <div className="text-[10px] font-mono text-[#4A5248]">{inspectingTour.submitter_phone}</div>
                  </div>
                </div>

                {inspectingTour.facilities && inspectingTour.facilities.length > 0 && (
                  <div className="p-3.5 rounded-2xl bg-[#F6F3EC] border border-[#CFD8BE] space-y-2">
                    <div className="font-extrabold text-[#1B1F1A]">Fasilitas Terpantau ({inspectingTour.facilities.length})</div>
                    <div className="flex flex-wrap gap-1.5">
                      {inspectingTour.facilities.map((fac) => (
                        <span
                          key={fac}
                          className="px-2.5 py-1 rounded-full bg-white border border-[#CFD8BE] text-[11px] font-semibold text-[#234B24]"
                        >
                          {fac}
                        </span>
                      ))}
                    </div>
                  </div>
                )}

                <div className="p-3.5 rounded-2xl bg-[#F6F3EC] border border-[#CFD8BE] space-y-1">
                  <div className="font-extrabold text-[#1B1F1A]">Deskripsi Lokasi Usulan</div>
                  <p className="text-[#4A5248] leading-relaxed">{inspectingTour.description}</p>
                </div>

                <div className="p-3.5 rounded-2xl bg-[#E4E9DA]/70 border border-[#234B24]/20 space-y-1">
                  <div className="font-extrabold text-[#234B24] flex items-center gap-1.5">
                    <Sparkles className="w-4 h-4" />
                    <span>Tips Menjaga Tempat Ini</span>
                  </div>
                  <p className="text-[#1B1F1A] leading-relaxed">{inspectingTour.tips_menjaga}</p>
                </div>

                {inspectingTour.admin_notes && (
                  <div className="p-3 rounded-xl bg-amber-50 border border-amber-300 text-amber-900">
                    <strong>Catatan Kurator:</strong> {inspectingTour.admin_notes}
                  </div>
                )}

                <div className="pt-3 flex items-center justify-end gap-2 border-t border-[#234B24]/10">
                  <button
                    type="button"
                    onClick={() => setInspectingTour(null)}
                    className="min-h-[40px] px-4 py-2 rounded-xl font-bold text-[#4A5248] hover:bg-[#F6F3EC]"
                  >
                    Tutup
                  </button>
                  {inspectingTour.status !== 'rejected' && (
                    <button
                      type="button"
                      onClick={() => void handleRejectSubmission(inspectingTour)}
                      className="min-h-[40px] px-4 py-2 rounded-xl bg-red-100 hover:bg-red-200 text-red-700 font-bold inline-flex items-center gap-1.5"
                    >
                      <X className="w-4 h-4" /> Tolak Usulan
                    </button>
                  )}
                  {inspectingTour.status !== 'approved' && (
                    <button
                      type="button"
                      onClick={() => void handleApproveSubmission(inspectingTour)}
                      className="min-h-[40px] px-5 py-2 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-white font-bold inline-flex items-center gap-1.5 shadow-sm"
                    >
                      <Check className="w-4 h-4" /> Setujui &amp; Terbitkan ke Direktori
                    </button>
                  )}
                </div>
              </div>
            </div>
          </div>
        );
      })()}
    </div>
  );
};
