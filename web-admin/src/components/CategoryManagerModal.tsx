import React, { useMemo, useRef, useState } from 'react';
import {
  AlertTriangle,
  Check,
  Edit3,
  FolderKanban,
  Layers,
  Plus,
  Trash2,
  Upload,
  X,
} from 'lucide-react';
import { Category, Destination } from '../types/contract';
import {
  PRESET_CATEGORY_ICONS,
  PRESET_FACILITY_ICONS,
  toDestinationSlug,
} from '../data/mockDestinations';
import { CategoriesRepo } from '../services/dbRepository';

interface CategoryManagerModalProps {
  isOpen: boolean;
  onClose: () => void;
  destinations: Destination[];
  onCategoriesUpdated: (reassignedOrRenamed: boolean) => void;
  showToast: (message: string, type?: 'success' | 'info' | 'warning' | 'error') => void;
  initialTab?: 'destination' | 'facility';
}

const MAX_ICON_BYTES = 1024 * 1024; // 1 MB

export const CategoryManagerModal: React.FC<CategoryManagerModalProps> = ({
  isOpen,
  onClose,
  destinations,
  onCategoriesUpdated,
  showToast,
  initialTab = 'destination',
}) => {
  const [activeModule, setActiveModule] = useState<'destination' | 'facility'>(initialTab);
  const [items, setItems] = useState<Category[]>(() =>
    CategoriesRepo.getByModule(initialTab)
  );
  const [editingId, setEditingId] = useState<string | null>(null);
  const [nameInput, setNameInput] = useState('');
  const [slugInput, setSlugInput] = useState('');
  const [slugManual, setSlugManual] = useState(false);
  const [iconUrl, setIconUrl] = useState<string>(
    initialTab === 'facility' ? PRESET_FACILITY_ICONS[0].url : PRESET_CATEGORY_ICONS[0].url
  );
  const [uploadError, setUploadError] = useState<string>('');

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
    setIconUrl(
      nextModule === 'facility' ? PRESET_FACILITY_ICONS[0].url : PRESET_CATEGORY_ICONS[0].url
    );
    setUploadError('');
    setDeleteTarget(null);
    if (fileInputRef.current) fileInputRef.current.value = '';
  };

  const refreshLocalItems = () => {
    setItems(CategoriesRepo.getByModule(activeModule));
  };

  const resetForm = () => {
    setEditingId(null);
    setNameInput('');
    setSlugInput('');
    setSlugManual(false);
    setIconUrl(presetIcons[0].url);
    setUploadError('');
    if (fileInputRef.current) fileInputRef.current.value = '';
  };

  const handleStartEdit = (item: Category) => {
    setEditingId(item.id);
    setNameInput(item.name);
    setSlugInput(item.slug || toDestinationSlug(item.name));
    setSlugManual(true);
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

  const handleIconUpload = (e: React.ChangeEvent<HTMLInputElement>) => {
    setUploadError('');
    const file = e.target.files?.[0];
    if (!file) return;

    const isSvgOrPng =
      file.type === 'image/svg+xml' ||
      file.type === 'image/png' ||
      /\.svg$/i.test(file.name) ||
      /\.png$/i.test(file.name);

    if (!isSvgOrPng) {
      setUploadError('Format file harus SVG atau PNG.');
      e.target.value = '';
      return;
    }

    if (file.size > MAX_ICON_BYTES) {
      setUploadError('Ukuran file ikon maksimal 1 MB.');
      e.target.value = '';
      return;
    }

    const reader = new FileReader();
    reader.onload = () => {
      if (typeof reader.result === 'string') {
        setIconUrl(reader.result);
      }
    };
    reader.onerror = () => {
      setUploadError('Gagal membaca file ikon. Silakan coba lagi.');
    };
    reader.readAsDataURL(file);
  };

  const handleSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    const trimmedName = nameInput.trim();
    if (!trimmedName) {
      showToast(`Nama ${entityLabel.toLowerCase()} wajib diisi.`, 'warning');
      return;
    }
    const computedSlug = (slugInput.trim() || toDestinationSlug(trimmedName)).toLowerCase();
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

    const prefix = isFacility ? 'fac' : 'cat';
    const payload: Category = {
      id: editingId || `${prefix}-${computedSlug}-${Date.now().toString(36).slice(-4)}`,
      slug: computedSlug,
      name: trimmedName,
      icon_url: iconUrl || presetIcons[0].url,
      module_type: activeModule,
    };

    const wasRename = Boolean(
      editingId && items.find((c) => c.id === editingId)?.name !== trimmedName
    );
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

  const handleRequestDelete = (item: Category) => {
    const usedCount = usageMap[item.id] ?? CategoriesRepo.countDestinationsUsing(item.id);
    if (usedCount === 0) {
      const res = CategoriesRepo.delete(item.id);
      if (res.ok) {
        refreshLocalItems();
        onCategoriesUpdated(false);
        showToast(`${entityLabel} "${item.name}" berhasil dihapus.`, 'info');
        if (editingId === item.id) resetForm();
      } else {
        showToast(res.error || `Gagal menghapus ${entityLabel.toLowerCase()}.`, 'error');
      }
      return;
    }

    if (isFacility) {
      const res = CategoriesRepo.delete(item.id);
      if (res.ok) {
        refreshLocalItems();
        onCategoriesUpdated(true);
        showToast(
          `Fasilitas "${item.name}" dihapus dan dibersihkan dari ${usedCount} destinasi.`,
          'info'
        );
        if (editingId === item.id) resetForm();
      }
      return;
    }

    const alternatives = items.filter((c) => c.id !== item.id);
    setDeleteTarget({ item, usedCount });
    setReassignTargetId(alternatives[0]?.id || '');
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
                {destCount} kategori destinasi · {facCount} fasilitas sinkron dengan aplikasi Mobile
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
        <div className="px-5 sm:px-6 py-3 bg-white border-b border-[#234B24]/10 flex items-center gap-2 shrink-0">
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

        {/* Scrollable Content */}
        <div className="flex-1 overflow-y-auto p-5 sm:p-6 space-y-6 bg-[#F6F3EC]/50">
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
                  type="text"
                  required
                  value={nameInput}
                  onChange={(e) => handleNameChange(e.target.value)}
                  placeholder={isFacility ? 'Contoh: Area Kemah / Camping' : 'Contoh: Wisata Bahari'}
                  className="w-full h-10 px-3.5 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-xs font-semibold text-[#1B1F1A] focus:outline-none focus:ring-2 focus:ring-[#234B24]"
                />
              </div>

              <div className="space-y-1">
                <label htmlFor="cat-slug-input" className="block text-xs font-bold text-[#1B1F1A]">
                  Kode / Slug (Otomatis)
                </label>
                <input
                  id="cat-slug-input"
                  type="text"
                  value={slugInput}
                  onChange={(e) => {
                    setSlugManual(true);
                    setSlugInput(toDestinationSlug(e.target.value));
                  }}
                  placeholder={isFacility ? 'area-kemah' : 'wisata-bahari'}
                  className="w-full h-10 px-3.5 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-xs font-mono text-[#4A5248] focus:outline-none focus:ring-2 focus:ring-[#234B24]"
                />
              </div>
            </div>

            {/* Pemilih Ikon Preset atau Upload SVG/PNG <= 1MB */}
            <div className="space-y-2.5">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <span className="text-xs font-bold text-[#1B1F1A]">
                  Ikon {entityLabel} (Pilih Ikon Resmi atau Upload SVG/PNG maks 1 MB)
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
                  <span>Upload Ikon (SVG/PNG)</span>
                  <input
                    ref={fileInputRef}
                    type="file"
                    accept=".svg,.png,image/svg+xml,image/png"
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
                className="h-10 px-4 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-bold inline-flex items-center gap-1.5 shadow-sm transition"
              >
                <Plus className="w-4 h-4" />
                <span>{editingId ? `Simpan Perubahan ${entityLabel}` : `Tambah ${entityLabel}`}</span>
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
              Daftar {entityLabel} Aktif ({items.length})
            </h3>
            <div className="divide-y divide-[#234B24]/10 bg-white rounded-2xl border border-[#234B24]/10 overflow-hidden">
              {items.map((item) => {
                const count = usageMap[item.id] ?? 0;
                return (
                  <div
                    key={item.id}
                    className="p-3.5 sm:px-4 flex flex-wrap items-center justify-between gap-3 hover:bg-[#F6F3EC]/50 transition"
                  >
                    <div className="flex items-center gap-3 min-w-0">
                      <div className="w-10 h-10 rounded-xl bg-[#F6F3EC] border border-[#234B24]/10 p-1.5 flex items-center justify-center shrink-0">
                        <img
                          src={item.icon_url || presetIcons[0].url}
                          alt={item.name}
                          className="w-full h-full object-contain"
                        />
                      </div>
                      <div className="min-w-0">
                        <div className="text-xs sm:text-sm font-extrabold text-[#1B1F1A] truncate">
                          {item.name}
                        </div>
                        <div className="text-[11px] text-[#5A655A] flex items-center gap-2">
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
                        onClick={() => handleStartEdit(item)}
                        className="h-8 px-2.5 rounded-lg bg-[#F6F3EC] hover:bg-[#E4E9DA] text-[#234B24] text-xs font-bold inline-flex items-center gap-1 transition"
                      >
                        <Edit3 className="w-3.5 h-3.5" />
                        <span>Edit</span>
                      </button>
                      <button
                        type="button"
                        onClick={() => handleRequestDelete(item)}
                        disabled={!isFacility && items.length <= 1}
                        title={
                          !isFacility && items.length <= 1
                            ? 'Minimal harus ada 1 kategori aktif'
                            : count > 0
                              ? `Dipakai oleh ${count} destinasi`
                              : `Hapus ${entityLabel.toLowerCase()}`
                        }
                        className="h-8 px-2.5 rounded-lg bg-[#FEE2E2] hover:bg-[#FECACA] disabled:opacity-40 text-[#B91C1C] text-xs font-bold inline-flex items-center gap-1 transition"
                      >
                        <Trash2 className="w-3.5 h-3.5" />
                        <span>Hapus</span>
                      </button>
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
