import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import {
  AlertTriangle,
  Check,
  Edit3,
  FolderKanban,
  Layers,
  Loader2,
  Mountain,
  Plus,
  RefreshCw,
  RotateCcw,
  Trash2,
  Upload,
  X,
} from 'lucide-react';
import { Category, Destination } from '../types/contract';
import {
  PRESET_CATEGORY_ICONS,
  PRESET_FACILITY_ICONS,
  resolveSafeCategoryIconUrl,
  toDestinationSlug,
} from '../data/mockDestinations';
import { CategoriesRepo } from '../services/dbRepository';
import {
  createAdminCategoryWithBridge,
  deleteAdminCategoryWithBridge,
  fetchAdminCategoriesWithBridge,
  updateAdminCategoryWithBridge,
} from '../services/api';
import {
  inspectImageFileMagicBytes,
  isAllowedRasterIconFile,
  sanitizePlainText,
  sanitizeSafeImageUrl,
} from '../utils/inputSecurity';
import { wisgoConfirm } from './ui/WisgoDialogHost';

interface CategoryManagerModalProps {
  isOpen: boolean;
  onClose: () => void;
  destinations: Destination[];
  onCategoriesUpdated: (reassignedOrRenamed: boolean) => void;
  showToast: (message: string, type?: 'success' | 'info' | 'warning' | 'error') => void;
  initialTab?: 'destination' | 'facility';
  canDeleteCategories?: boolean;
}

const MAX_ICON_BYTES = 1024 * 1024; // 1 MB

export const CategoryManagerModal: React.FC<CategoryManagerModalProps> = ({
  isOpen,
  onClose,
  destinations,
  onCategoriesUpdated,
  showToast,
  initialTab = 'destination',
  canDeleteCategories = true,
}) => {
  const [activeModule, setActiveModule] = useState<'destination' | 'facility'>(initialTab);
  const activeModuleRef = useRef<'destination' | 'facility'>(initialTab);
  activeModuleRef.current = activeModule;
  const [items, setItems] = useState<Category[]>(() =>
    CategoriesRepo.getByModule(initialTab)
  );
  const [editingId, setEditingId] = useState<string | null>(null);
  const [nameInput, setNameInput] = useState('');
  const [slugInput, setSlugInput] = useState('');
  const [slugManual, setSlugManual] = useState(false);
  const [descriptionInput, setDescriptionInput] = useState('');
  const [requiresTrekkingInput, setRequiresTrekkingInput] = useState<boolean>(false);
  const [iconUrl, setIconUrl] = useState<string>(
    initialTab === 'facility' ? PRESET_FACILITY_ICONS[0].url : PRESET_CATEGORY_ICONS[0].url
  );
  const [uploadError, setUploadError] = useState<string>('');
  const [isSyncing, setIsSyncing] = useState<boolean>(false);
  const [isSaving, setIsSaving] = useState<boolean>(false);
  const [syncedRemote, setSyncedRemote] = useState<boolean | null>(null);

  // Safe Delete state
  const [deleteTarget, setDeleteTarget] = useState<{
    item: Category;
    usedCount: number;
  } | null>(null);
  const [reassignTargetId, setReassignTargetId] = useState<string>('');

  const fileInputRef = useRef<HTMLInputElement>(null);

  const isFacility = activeModule === 'facility';
  const presetIcons = isFacility ? PRESET_FACILITY_ICONS : PRESET_CATEGORY_ICONS;
  const entityLabel = isFacility ? 'Fasilitas' : 'Kategori';

  const loadLiveDestinationCategories = useCallback(
    async (silent = true) => {
      setIsSyncing(true);
      const res = await fetchAdminCategoriesWithBridge(true);
      setSyncedRemote(res.syncedRemote);
      if (activeModuleRef.current === 'destination') {
        setItems(res.categories);
      }
      setIsSyncing(false);
      onCategoriesUpdated(false);
      if (!silent) {
        showToast(
          res.syncedRemote
            ? `Master Kategori disinkronkan dari database (${res.categories.length} kategori).`
            : 'Server offline — menampilkan cache lokal Master Kategori.',
          res.syncedRemote ? 'success' : 'info'
        );
      }
    },
    [onCategoriesUpdated, showToast]
  );

  useEffect(() => {
    if (!isOpen) return;
    setActiveModule(initialTab);
    setItems(CategoriesRepo.getByModule(initialTab));
    if (initialTab === 'destination') {
      void loadLiveDestinationCategories(true);
    }
  }, [isOpen, initialTab]);

  const usageMap = useMemo(() => {
    const map: Record<string, number> = {};
    for (const item of items) {
      if (isFacility) {
        map[item.id] = destinations.filter((d) =>
          (d.medan_indicator?.facilities_list || []).some(
            (f) => f.toLowerCase() === item.name.toLowerCase()
          )
        ).length;
      } else {
        map[item.id] = destinations.filter(
          (d) =>
            d.category_id === item.id ||
            d.category.toLowerCase() === item.name.toLowerCase()
        ).length;
      }
    }
    return map;
  }, [items, destinations, isFacility]);

  if (!isOpen) return null;

  const switchModule = (nextModule: 'destination' | 'facility') => {
    setActiveModule(nextModule);
    setItems(CategoriesRepo.getByModule(nextModule));
    setEditingId(null);
    setNameInput('');
    setSlugInput('');
    setSlugManual(false);
    setDescriptionInput('');
    setRequiresTrekkingInput(false);
    setIconUrl(
      nextModule === 'facility' ? PRESET_FACILITY_ICONS[0].url : PRESET_CATEGORY_ICONS[0].url
    );
    setUploadError('');
    setDeleteTarget(null);
    if (fileInputRef.current) fileInputRef.current.value = '';
    if (nextModule === 'destination') {
      void loadLiveDestinationCategories(true);
    }
  };

  const refreshLocalItems = () => {
    setItems(CategoriesRepo.getByModule(activeModule));
  };

  const resetForm = () => {
    setEditingId(null);
    setNameInput('');
    setSlugInput('');
    setSlugManual(false);
    setDescriptionInput('');
    setRequiresTrekkingInput(false);
    setIconUrl(presetIcons[0].url);
    setUploadError('');
    if (fileInputRef.current) fileInputRef.current.value = '';
  };

  const handleStartEdit = (item: Category) => {
    setEditingId(item.id);
    setNameInput(item.name);
    setSlugInput(item.slug || toDestinationSlug(item.name));
    setSlugManual(true);
    setDescriptionInput(item.description || '');
    setRequiresTrekkingInput(Boolean(item.requires_trekking));
    setIconUrl(item.icon_url || presetIcons[0].url);
    setUploadError('');
    setDeleteTarget(null);
  };

  const handleNameChange = (val: string) => {
    setNameInput(val);
    if (!slugManual) {
      setSlugInput(toDestinationSlug(val));
    }
  };

  const handleIconUpload = async (e: React.ChangeEvent<HTMLInputElement>) => {
    setUploadError('');
    const file = e.target.files?.[0];
    if (!file) return;

    // Blokir file SVG demi mencegah XSS; hanya izinkan ikon raster aman (PNG, WebP, JPG)
    if (!isAllowedRasterIconFile(file)) {
      setUploadError('Format file harus PNG, WebP, atau JPG (file SVG diblokir demi keamanan XSS).');
      e.target.value = '';
      return;
    }

    if (file.size > MAX_ICON_BYTES) {
      setUploadError('Ukuran file ikon maksimal 1 MB.');
      e.target.value = '';
      return;
    }

    try {
      await inspectImageFileMagicBytes(file, {
        maxBytes: MAX_ICON_BYTES,
        allowedFormats: ['image/png', 'image/webp', 'image/jpeg'],
      });
    } catch (err: unknown) {
      setUploadError(
        err instanceof Error
          ? err.message
          : 'Isi file tidak cocok dengan format gambar PNG, WebP, atau JPG asli.'
      );
      e.target.value = '';
      return;
    }

    const reader = new FileReader();
    reader.onload = () => {
      if (typeof reader.result === 'string') {
        const safeDataUrl = sanitizeSafeImageUrl(reader.result);
        if (!safeDataUrl) {
          setUploadError('Konten gambar tidak valid atau diblokir oleh kebijakan keamanan.');
          return;
        }
        setIconUrl(safeDataUrl);
      }
    };
    reader.onerror = () => {
      setUploadError('Gagal membaca file ikon. Silakan coba lagi.');
    };
    reader.readAsDataURL(file);
  };

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (isSaving) return;
    const trimmedName = sanitizePlainText(nameInput, 80);
    if (!trimmedName) {
      showToast(`Nama ${entityLabel.toLowerCase()} wajib diisi.`, 'warning');
      return;
    }
    const cleanDescription = sanitizePlainText(descriptionInput, 260);
    const computedSlug = toDestinationSlug(sanitizePlainText(slugInput, 80) || trimmedName);
    const safeIconUrl = sanitizeSafeImageUrl(iconUrl) || presetIcons[0].url;
    const duplicate = items.find(
      (c) =>
        c.id !== editingId &&
        (c.name.toLowerCase() === trimmedName.toLowerCase() ||
          (c.slug || '').toLowerCase() === computedSlug)
    );
    if (duplicate) {
      showToast(`${entityLabel} atau kode "${trimmedName}" sudah terdaftar.`, 'warning');
      return;
    }

    const wasRename = Boolean(
      editingId && items.find((c) => c.id === editingId)?.name !== trimmedName
    );

    if (!isFacility) {
      setIsSaving(true);
      const res = editingId
        ? await updateAdminCategoryWithBridge(editingId, {
            name: trimmedName,
            description: cleanDescription,
            icon_url: safeIconUrl,
            requires_trekking: requiresTrekkingInput,
            slug: computedSlug,
          })
        : await createAdminCategoryWithBridge({
            name: trimmedName,
            description: cleanDescription,
            icon_url: safeIconUrl,
            requires_trekking: requiresTrekkingInput,
            slug: computedSlug,
          });
      setIsSaving(false);

      if (!res.ok) {
        showToast(res.error || `Gagal menyimpan ${entityLabel.toLowerCase()}.`, 'error');
        return;
      }

      setSyncedRemote(res.syncedRemote);
      if (res.syncedRemote) {
        const refreshed = await fetchAdminCategoriesWithBridge(true);
        setItems(refreshed.categories);
      } else {
        refreshLocalItems();
      }
      onCategoriesUpdated(wasRename);
      const suffix = res.syncedRemote ? ' (Tersimpan ke database)' : ' (Cache lokal)';
      showToast(
        editingId
          ? `Kategori "${trimmedName}" berhasil diperbarui${suffix}.`
          : `Kategori "${trimmedName}" berhasil ditambahkan${suffix}.`,
        'success'
      );
      resetForm();
      return;
    }

    const payload: Category = {
      id: editingId || `fac-${computedSlug}-${Date.now().toString(36).slice(-4)}`,
      slug: computedSlug,
      name: trimmedName,
      icon_url: safeIconUrl || presetIcons[0].url,
      module_type: 'facility',
    };

    CategoriesRepo.save(payload);
    refreshLocalItems();
    onCategoriesUpdated(wasRename);
    showToast(
      editingId
        ? `${entityLabel} "${trimmedName}" berhasil diperbarui.`
        : `${entityLabel} "${trimmedName}" berhasil ditambahkan.`,
      'success'
    );
    resetForm();
  };

  const handleToggleCategoryActive = async (item: Category, nextActive: boolean) => {
    if (isSaving) return;
    if (!nextActive) {
      const confirmed = await wisgoConfirm({
        title: `Nonaktifkan Kategori "${item.name}"?`,
        message:
          'Kategori akan dinonaktifkan (soft-delete) agar tidak muncul pada pilihan publik, namun destinasi yang sudah terdaftar tetap aman. Anda dapat mengaktifkannya kembali kapan saja.',
        confirmLabel: 'Ya, Nonaktifkan',
        tone: 'danger',
      });
      if (!confirmed) return;
    }

    setIsSaving(true);
    const res = nextActive
      ? await updateAdminCategoryWithBridge(item.id, { is_active: true })
      : await deleteAdminCategoryWithBridge(item.id);
    setIsSaving(false);

    if (!res.ok) {
      showToast(res.error || 'Gagal memperbarui status kategori.', 'error');
      return;
    }
    setSyncedRemote(res.syncedRemote);
    if (res.syncedRemote) {
      const refreshed = await fetchAdminCategoriesWithBridge(true);
      setItems(refreshed.categories);
    } else {
      refreshLocalItems();
    }
    onCategoriesUpdated(false);
    if (editingId === item.id && !nextActive) resetForm();
    const suffix = res.syncedRemote ? ' di database' : ' di cache lokal';
    showToast(
      nextActive
        ? `Kategori "${item.name}" berhasil diaktifkan kembali${suffix}.`
        : `Kategori "${item.name}" berhasil dinonaktifkan${suffix}.`,
      nextActive ? 'success' : 'info'
    );
  };

  const handleQuickToggleRequiresTrekking = async (item: Category) => {
    if (isSaving) return;
    const nextVal = !Boolean(item.requires_trekking);
    setIsSaving(true);
    const res = await updateAdminCategoryWithBridge(item.id, {
      requires_trekking: nextVal,
    });
    setIsSaving(false);
    if (!res.ok) {
      showToast(res.error || 'Gagal mengubah pengaturan trekking kategori.', 'error');
      return;
    }
    setSyncedRemote(res.syncedRemote);
    refreshLocalItems();
    if (editingId === item.id) {
      setRequiresTrekkingInput(nextVal);
    }
    onCategoriesUpdated(false);
    showToast(
      `Kategori "${item.name}" diatur ke ${nextVal ? 'Wajib Trekking' : 'Non-Trekking'}${res.syncedRemote ? ' (Tersimpan ke database)' : ' (Cache lokal)'}.`,
      'success'
    );
  };

  const handleRequestDelete = async (item: Category) => {
    if (!isFacility) {
      if (!canDeleteCategories) {
        showToast('Hanya Administrator Utama (Dispar) yang dapat menonaktifkan kategori master.', 'warning');
        return;
      }
      void handleToggleCategoryActive(item, false);
      return;
    }

    const usedCount = usageMap[item.id] ?? CategoriesRepo.countDestinationsUsing(item.id);
    const confirmed = await wisgoConfirm({
      title: `Hapus Fasilitas "${item.name}"?`,
      message:
        usedCount > 0
          ? `Fasilitas ini sedang dipakai oleh ${usedCount} destinasi. Menghapusnya akan membersihkan pilihan tersebut dari destinasi terkait.`
          : 'Fasilitas ini akan dihapus dari daftar Master Fasilitas.',
      confirmLabel: 'Ya, Hapus',
      tone: 'danger',
    });
    if (!confirmed) return;

    const res = CategoriesRepo.delete(item.id);
    if (res.ok) {
      refreshLocalItems();
      onCategoriesUpdated(usedCount > 0);
      showToast(
        usedCount > 0
          ? `Fasilitas "${item.name}" dihapus dan dibersihkan dari ${usedCount} destinasi.`
          : `Fasilitas "${item.name}" berhasil dihapus.`,
        'info'
      );
      if (editingId === item.id) resetForm();
    } else {
      showToast(res.error || 'Gagal menghapus fasilitas.', 'error');
    }
  };

  const handleConfirmReassignDelete = () => {
    if (!deleteTarget) return;
    if (!reassignTargetId) {
      showToast('Pilih kategori tujuan pemindahan destinasi terlebih dahulu.', 'warning');
      return;
    }
    const res = CategoriesRepo.delete(deleteTarget.item.id, reassignTargetId);
    if (res.ok) {
      const targetName =
        items.find((c) => c.id === reassignTargetId)?.name || 'kategori tujuan';
      refreshLocalItems();
      onCategoriesUpdated(true);
      showToast(
        `${deleteTarget.usedCount} destinasi dipindahkan ke "${targetName}" dan kategori "${deleteTarget.item.name}" dihapus.`,
        'success'
      );
      if (editingId === deleteTarget.item.id) resetForm();
      setDeleteTarget(null);
    } else {
      showToast(res.error || 'Gagal menghapus kategori.', 'error');
    }
  };

  const destCount = CategoriesRepo.getByModule('destination').length;
  const facCount = CategoriesRepo.getByModule('facility').length;

  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-labelledby="category-manager-title"
      className="fixed inset-0 z-50 flex items-center justify-center p-3 sm:p-4 bg-black/55 backdrop-blur-sm"
    >
      <div className="bg-white rounded-3xl w-full max-w-3xl max-h-[90vh] flex flex-col overflow-hidden border border-[#234B24]/15 shadow-2xl">
        {/* Sticky Modal Header */}
        <div className="sticky top-0 z-10 px-5 sm:px-6 py-4 bg-[#234B24] text-[#F6F3EC] flex items-center justify-between gap-3 shrink-0">
          <div className="flex items-center gap-2.5 min-w-0">
            <div className="w-9 h-9 rounded-xl bg-white/10 border border-white/20 flex items-center justify-center shrink-0">
              <FolderKanban className="w-4 h-4 text-[#A7F3D0]" />
            </div>
            <div className="min-w-0">
              <h2
                id="category-manager-title"
                className="text-sm sm:text-base font-extrabold tracking-tight truncate"
              >
                Kelola Master Kategori &amp; Fasilitas
              </h2>
              <p className="text-[11px] text-[#F6F3EC]/80 truncate">
                {destCount} kategori destinasi · {facCount} fasilitas tersedia
              </p>
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label="Tutup modal master kategori dan fasilitas"
            className="p-2 rounded-xl text-[#F6F3EC]/80 hover:text-white hover:bg-white/10 transition"
          >
            <X className="w-4 h-4" />
          </button>
        </div>

        {/* Switcher 2 Tab: Master Kategori | Master Fasilitas */}
        <div className="px-5 sm:px-6 py-3 bg-white border-b border-[#234B24]/10 flex flex-wrap items-center justify-between gap-2 shrink-0">
          <div className="flex items-center gap-2">
            <button
              type="button"
              onClick={() => switchModule('destination')}
              className={`h-9 px-4 rounded-xl text-xs font-bold inline-flex items-center gap-2 transition ${
                activeModule === 'destination'
                  ? 'bg-[#234B24] text-white shadow-sm'
                  : 'bg-[#F6F3EC] text-[#4A5248] hover:text-[#234B24]'
              }`}
            >
              <FolderKanban className="w-3.5 h-3.5" />
              <span>Master Kategori ({destCount})</span>
            </button>
            <button
              type="button"
              onClick={() => switchModule('facility')}
              className={`h-9 px-4 rounded-xl text-xs font-bold inline-flex items-center gap-2 transition ${
                activeModule === 'facility'
                  ? 'bg-[#234B24] text-white shadow-sm'
                  : 'bg-[#F6F3EC] text-[#4A5248] hover:text-[#234B24]'
              }`}
            >
              <Layers className="w-3.5 h-3.5" />
              <span>Master Fasilitas ({facCount})</span>
            </button>
          </div>

          {!isFacility && (
            <div className="flex items-center gap-2">
              <span
                className={`text-[11px] font-bold px-2.5 py-1 rounded-full inline-flex items-center gap-1.5 ${
                  syncedRemote === true
                    ? 'bg-[#1E9E5A]/15 text-[#166534]'
                    : syncedRemote === false
                      ? 'bg-amber-100 text-amber-800'
                      : 'bg-[#F6F3EC] text-[#4A5248]'
                }`}
              >
                {isSyncing && <Loader2 className="w-3 h-3 animate-spin" />}
                {syncedRemote === true
                  ? 'Live Database'
                  : syncedRemote === false
                    ? 'Cache Lokal'
                    : 'Memeriksa...'}
              </span>
              <button
                type="button"
                disabled={isSyncing}
                onClick={() => void loadLiveDestinationCategories(false)}
                className="h-8 px-2.5 rounded-lg bg-[#F6F3EC] hover:bg-[#E4E9DA] border border-[#CFD8BE] text-[#234B24] text-[11px] font-bold inline-flex items-center gap-1 transition disabled:opacity-60"
              >
                <RefreshCw className={`w-3 h-3 ${isSyncing ? 'animate-spin' : ''}`} />
                <span>Sinkronkan</span>
              </button>
            </div>
          )}
        </div>

        {/* Scrollable Content */}
        <div className="flex-1 overflow-y-auto overscroll-contain p-5 sm:p-6 space-y-6 bg-[#F6F3EC]/50">
          {/* Form Tambah / Edit */}
          <form
            onSubmit={handleSubmit}
            className="bg-white rounded-2xl p-4 sm:p-5 border border-[#234B24]/10 space-y-4"
          >
            <div className="flex items-center justify-between gap-2">
              <h3 className="text-xs font-extrabold uppercase tracking-wider text-[#234B24]">
                {editingId ? `Edit ${entityLabel}` : `Tambah ${entityLabel} Baru`}
              </h3>
              {editingId && (
                <button
                  type="button"
                  onClick={resetForm}
                  className="text-[11px] font-bold text-[#5A655A] hover:text-[#1B1F1A] underline"
                >
                  Batal Edit
                </button>
              )}
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3.5">
              <div className="space-y-1">
                <label htmlFor="cat-name-input" className="block text-xs font-bold text-[#1B1F1A]">
                  Nama {entityLabel} *
                </label>
                <input
                  id="cat-name-input"
                  name="category_name"
                  type="text"
                  autoComplete="off"
                  required
                  value={nameInput}
                  onChange={(e) => handleNameChange(e.target.value)}
                  placeholder={isFacility ? 'Contoh: Area Kemah / Camping' : 'Contoh: Wisata Bahari'}
                  className="w-full h-10 px-3.5 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-xs font-semibold text-[#1B1F1A] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#234B24]"
                />
              </div>

              <div className="space-y-1">
                <label htmlFor="cat-slug-input" className="block text-xs font-bold text-[#1B1F1A]">
                  Kode / Slug (Otomatis)
                </label>
                <input
                  id="cat-slug-input"
                  name="category_slug"
                  type="text"
                  autoComplete="off"
                  spellCheck={false}
                  value={slugInput}
                  onChange={(e) => {
                    setSlugManual(true);
                    setSlugInput(toDestinationSlug(e.target.value));
                  }}
                  placeholder={isFacility ? 'area-kemah' : 'wisata-bahari'}
                  className="w-full h-10 px-3.5 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-xs font-mono text-[#4A5248] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#234B24]"
                />
              </div>
            </div>

            {!isFacility && (
              <div className="space-y-3">
                <div className="space-y-1">
                  <label htmlFor="cat-desc-input" className="block text-xs font-bold text-[#1B1F1A]">
                    Deskripsi Singkat Kategori (Opsional)
                  </label>
                  <input
                    id="cat-desc-input"
                    name="category_description"
                    type="text"
                    autoComplete="off"
                    value={descriptionInput}
                    onChange={(e) => setDescriptionInput(e.target.value)}
                    placeholder="Contoh: Pegunungan, bukit, ngarai, dan jalur pendakian alam Sumbar"
                    className="w-full h-10 px-3.5 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-xs font-medium text-[#1B1F1A] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#234B24]"
                  />
                </div>

                {/* Toggle requires_trekking */}
                <div className="p-3.5 rounded-2xl bg-[#F6F3EC] border border-[#CFD8BE] flex items-start justify-between gap-3">
                  <div className="space-y-0.5 min-w-0">
                    <div className="flex items-center gap-1.5 text-xs font-extrabold text-[#1B1F1A]">
                      <Mountain className="w-3.5 h-3.5 text-[#234B24] shrink-0" />
                      <span>Memerlukan Jalur Trekking</span>
                      <span
                        className={`ml-1 px-2 py-0.5 rounded-full text-[10px] font-extrabold ${
                          requiresTrekkingInput
                            ? 'bg-[#234B24] text-white'
                            : 'bg-white border border-[#CFD8BE] text-[#4A5248]'
                        }`}
                      >
                        {requiresTrekkingInput ? 'Wajib Trekking' : 'Non-Trekking'}
                      </span>
                    </div>
                    <p className="text-[11px] text-[#4A5248] leading-relaxed">
                      {requiresTrekkingInput
                        ? 'Destinasi di kategori ini wajib mengisi Tingkat Kesulitan Trekking (Datar / Mudah, Sedang, atau Curam / Ekstrem).'
                        : 'Field Tingkat Kesulitan Trekking disembunyikan & dikosongkan otomatis (cocok untuk Kuliner, Religi, Budaya, dll).'}
                    </p>
                  </div>
                  <button
                    type="button"
                    role="switch"
                    aria-checked={requiresTrekkingInput}
                    aria-label="Memerlukan Jalur Trekking"
                    onClick={() => setRequiresTrekkingInput((prev) => !prev)}
                    className={`relative inline-flex h-6 w-11 shrink-0 cursor-pointer rounded-full border-2 border-transparent transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#234B24] focus-visible:ring-offset-1 ${
                      requiresTrekkingInput ? 'bg-[#234B24]' : 'bg-[#CFD8BE]'
                    }`}
                  >
                    <span
                      className={`pointer-events-none inline-block h-5 w-5 transform rounded-full bg-white shadow transition ${
                        requiresTrekkingInput ? 'translate-x-5' : 'translate-x-0'
                      }`}
                    />
                  </button>
                </div>
              </div>
            )}

            {/* Pemilih Ikon Preset atau Upload PNG/WebP/JPG <= 1MB */}
            <div className="space-y-2.5">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <span className="text-xs font-bold text-[#1B1F1A]">
                  Ikon {entityLabel} (Pilih Ikon Resmi atau Upload PNG/WebP/JPG maks 1 MB)
                </span>
                <div className="inline-flex items-center gap-2 px-2.5 py-1 rounded-lg bg-[#F6F3EC] border border-[#234B24]/10 text-[11px] font-semibold text-[#234B24]">
                  <img src={iconUrl} alt="Pratinjau ikon" className="w-5 h-5 object-contain" />
                  <span>Pratinjau Aktif</span>
                </div>
              </div>

              <div className="flex flex-wrap items-center gap-2">
                {presetIcons.map((preset) => {
                  const selected = iconUrl === preset.url;
                  return (
                    <button
                      key={preset.url}
                      type="button"
                      onClick={() => {
                        setIconUrl(preset.url);
                        setUploadError('');
                      }}
                      className={`inline-flex items-center gap-2 px-3 py-2 rounded-xl border text-xs font-semibold transition ${
                        selected
                          ? 'bg-[#234B24] text-white border-[#234B24] shadow-sm'
                          : 'bg-[#F6F3EC] text-[#1B1F1A] border-[#234B24]/15 hover:border-[#234B24]/40'
                      }`}
                    >
                      <span className="w-6 h-6 rounded-lg bg-white p-1 flex items-center justify-center shrink-0">
                        <img
                          src={preset.url}
                          alt={preset.label}
                          className="w-full h-full object-contain"
                        />
                      </span>
                      <span>{preset.label}</span>
                      {selected && <Check className="w-3.5 h-3.5 text-[#A7F3D0]" />}
                    </button>
                  );
                })}

                <label className="inline-flex items-center gap-2 px-3 py-2 rounded-xl border border-dashed border-[#234B24]/35 bg-white hover:bg-[#F6F3EC] text-xs font-bold text-[#234B24] cursor-pointer transition">
                  <Upload className="w-3.5 h-3.5" />
                  <span>Upload Ikon (PNG/WebP/JPG)</span>
                  <input
                    ref={fileInputRef}
                    type="file"
                    accept=".png,.webp,.jpg,.jpeg,image/png,image/webp,image/jpeg"
                    onChange={handleIconUpload}
                    className="sr-only"
                  />
                </label>
              </div>

              {uploadError && (
                <p className="text-xs font-semibold text-[#D95637] flex items-center gap-1.5">
                  <AlertTriangle className="w-3.5 h-3.5 shrink-0" />
                  <span>{uploadError}</span>
                </p>
              )}
            </div>

            <div className="flex justify-end pt-1">
              <button
                type="submit"
                disabled={isSaving}
                className="h-10 px-4 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] disabled:opacity-60 text-white text-xs font-bold inline-flex items-center gap-1.5 shadow-sm transition"
              >
                {isSaving ? (
                  <Loader2 className="w-4 h-4 animate-spin" />
                ) : (
                  <Plus className="w-4 h-4" />
                )}
                <span>
                  {isSaving
                    ? 'Menyimpan...'
                    : editingId
                      ? `Simpan Perubahan ${entityLabel}`
                      : `Tambah ${entityLabel}`}
                </span>
              </button>
            </div>
          </form>

          {/* Safe Delete Warning Banner (Kategori) */}
          {deleteTarget && !isFacility && (
            <div className="p-4 rounded-2xl bg-[#FEF3C7] border border-[#F59E0B]/50 space-y-3">
              <div className="flex items-start gap-2.5">
                <AlertTriangle className="w-5 h-5 text-[#B45309] shrink-0 mt-0.5" />
                <div className="text-xs text-[#78350F] space-y-1">
                  <p className="font-extrabold">
                    Safe Delete: Kategori &ldquo;{deleteTarget.item.name}&rdquo; masih dipakai oleh{' '}
                    {deleteTarget.usedCount} destinasi aktif.
                  </p>
                  <p>
                    Pilih kategori pengganti untuk memindahkan {deleteTarget.usedCount} destinasi tersebut sebelum menghapus agar tidak ada data yatim.
                  </p>
                </div>
              </div>

              <div className="flex flex-wrap items-center gap-2">
                <select
                  value={reassignTargetId}
                  onChange={(e) => setReassignTargetId(e.target.value)}
                  className="h-9 px-3 rounded-xl bg-white border border-[#D97706]/40 text-xs font-bold text-[#1B1F1A] flex-1 min-w-[200px]"
                >
                  {items
                    .filter((c) => c.id !== deleteTarget.item.id)
                    .map((alt) => (
                      <option key={alt.id} value={alt.id}>
                        Pindahkan ke: {alt.name}
                      </option>
                    ))}
                </select>
                <button
                  type="button"
                  onClick={handleConfirmReassignDelete}
                  className="h-9 px-3.5 rounded-xl bg-[#D95637] hover:bg-[#B91C1C] text-white text-xs font-bold transition"
                >
                  Pindahkan {deleteTarget.usedCount} Destinasi &amp; Hapus
                </button>
                <button
                  type="button"
                  onClick={() => setDeleteTarget(null)}
                  className="h-9 px-3 rounded-xl bg-white border border-[#234B24]/15 text-xs font-bold text-[#4A5248]"
                >
                  Batal
                </button>
              </div>
            </div>
          )}

          {/* Daftar Aktif */}
          <div className="space-y-2.5">
            <h3 className="text-xs font-extrabold uppercase tracking-wider text-[#4A5248]">
              {isFacility
                ? `Daftar Fasilitas Aktif (${items.length})`
                : `Daftar Master Kategori (${items.filter((i) => i.is_active !== false).length} Aktif · ${items.length} Total)`}
            </h3>
            <div className="divide-y divide-[#234B24]/10 bg-white rounded-2xl border border-[#234B24]/10 overflow-hidden">
              {items.map((item) => {
                const count =
                  !isFacility && typeof item.destination_count === 'number'
                    ? item.destination_count
                    : usageMap[item.id] ?? 0;
                const isInactive = !isFacility && item.is_active === false;
                const activeCount = items.filter((i) => i.is_active !== false).length;
                return (
                  <div
                    key={item.id}
                    className={`p-3.5 sm:px-4 flex flex-wrap items-center justify-between gap-3 transition ${
                      isInactive ? 'bg-[#F6F3EC]/70 opacity-75' : 'hover:bg-[#F6F3EC]/50'
                    }`}
                  >
                    <div className="flex items-center gap-3 min-w-0">
                      <div className="w-10 h-10 rounded-xl bg-[#F6F3EC] border border-[#234B24]/10 p-1.5 flex items-center justify-center shrink-0">
                        <img
                          src={
                            isFacility
                              ? item.icon_url || presetIcons[0].url
                              : resolveSafeCategoryIconUrl(item.icon_url, item.name)
                          }
                          alt={item.name}
                          onError={(e) => {
                            const fallback = isFacility
                              ? presetIcons[0].url
                              : resolveSafeCategoryIconUrl('', item.name);
                            if (e.currentTarget.src !== window.location.origin + fallback) {
                              e.currentTarget.src = fallback;
                            }
                          }}
                          className="w-full h-full object-contain"
                        />
                      </div>
                      <div className="min-w-0 space-y-0.5">
                        <div className="flex flex-wrap items-center gap-1.5">
                          <span className="text-xs sm:text-sm font-extrabold text-[#1B1F1A] truncate">
                            {item.name}
                          </span>
                          {!isFacility && (
                            <button
                              type="button"
                              disabled={isSaving || isInactive}
                              onClick={() => void handleQuickToggleRequiresTrekking(item)}
                              title="Klik untuk ubah status Wajib Trekking / Non-Trekking"
                              className={`inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-[10px] font-extrabold border transition disabled:cursor-not-allowed ${
                                item.requires_trekking
                                  ? 'bg-[#E4E9DA] text-[#234B24] border-[#234B24]/25 hover:bg-[#D5DFC4]'
                                  : 'bg-[#F6F3EC] text-[#5A655A] border-[#CFD8BE] hover:bg-[#ECE6D8]'
                              }`}
                            >
                              <Mountain className="w-2.5 h-2.5 shrink-0" />
                              <span>{item.requires_trekking ? 'Wajib Trekking' : 'Non-Trekking'}</span>
                            </button>
                          )}
                          {isInactive && (
                            <span className="px-2 py-0.5 rounded-full text-[10px] font-extrabold bg-amber-100 text-amber-800 border border-amber-300">
                              Non-Aktif
                            </span>
                          )}
                        </div>
                        <div className="text-[11px] text-[#5A655A] flex flex-wrap items-center gap-2">
                          <span className="font-mono">{item.slug || item.id}</span>
                          <span>·</span>
                          <span className="font-bold text-[#234B24]">
                            Dipakai di {count} destinasi
                          </span>
                        </div>
                      </div>
                    </div>

                    <div className="flex items-center gap-2 shrink-0">
                      <button
                        type="button"
                        disabled={isSaving}
                        onClick={() => handleStartEdit(item)}
                        className="h-8 px-2.5 rounded-lg bg-[#F6F3EC] hover:bg-[#E4E9DA] disabled:opacity-50 text-[#234B24] text-xs font-bold inline-flex items-center gap-1 transition"
                      >
                        <Edit3 className="w-3.5 h-3.5" />
                        <span>Edit</span>
                      </button>
                      {isInactive ? (
                        <button
                          type="button"
                          disabled={isSaving}
                          onClick={() => void handleToggleCategoryActive(item, true)}
                          className="h-8 px-2.5 rounded-lg bg-[#E4E9DA] hover:bg-[#D5DFC4] disabled:opacity-50 text-[#234B24] text-xs font-bold inline-flex items-center gap-1 transition"
                        >
                          <RotateCcw className="w-3.5 h-3.5" />
                          <span>Aktifkan</span>
                        </button>
                      ) : isFacility || canDeleteCategories ? (
                        <button
                          type="button"
                          onClick={() => void handleRequestDelete(item)}
                          disabled={isSaving || (!isFacility && activeCount <= 1)}
                          title={
                            !isFacility && activeCount <= 1
                              ? 'Minimal harus ada 1 kategori aktif'
                              : !isFacility
                                ? 'Nonaktifkan kategori (soft-delete)'
                                : count > 0
                                  ? `Dipakai oleh ${count} destinasi`
                                  : `Hapus ${entityLabel.toLowerCase()}`
                          }
                          className="h-8 px-2.5 rounded-lg bg-[#FEE2E2] hover:bg-[#FECACA] disabled:opacity-40 text-[#B91C1C] text-xs font-bold inline-flex items-center gap-1 transition"
                        >
                          <Trash2 className="w-3.5 h-3.5" />
                          <span>{isFacility ? 'Hapus' : 'Nonaktifkan'}</span>
                        </button>
                      ) : null}
                    </div>
                  </div>
                );
              })}
            </div>
          </div>
        </div>
      </div>
    </div>
  );
};
