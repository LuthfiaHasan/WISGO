import React, { useMemo, useRef, useState } from 'react';
import {
  AlertTriangle,
  Check,
  Edit3,
  FolderKanban,
  Plus,
  Trash2,
  Upload,
  X,
} from 'lucide-react';
import { Category, Destination } from '../types/contract';
import { PRESET_CATEGORY_ICONS, toDestinationSlug } from '../data/mockDestinations';
import { CategoriesRepo } from '../services/dbRepository';

interface CategoryManagerModalProps {
  isOpen: boolean;
  onClose: () => void;
  destinations: Destination[];
  onCategoriesUpdated: (reassignedOrRenamed: boolean) => void;
  showToast: (message: string, type?: 'success' | 'info' | 'warning' | 'error') => void;
}

const MAX_ICON_BYTES = 1024 * 1024; // 1 MB

export const CategoryManagerModal: React.FC<CategoryManagerModalProps> = ({
  isOpen,
  onClose,
  destinations,
  onCategoriesUpdated,
  showToast,
}) => {
  const [categories, setCategories] = useState<Category[]>(() =>
    CategoriesRepo.getByModule('destination')
  );
  const [editingId, setEditingId] = useState<string | null>(null);
  const [nameInput, setNameInput] = useState('');
  const [slugInput, setSlugInput] = useState('');
  const [slugManual, setSlugManual] = useState(false);
  const [iconUrl, setIconUrl] = useState<string>(PRESET_CATEGORY_ICONS[0].url);
  const [uploadError, setUploadError] = useState<string>('');

  // Safe Delete state
  const [deleteTarget, setDeleteTarget] = useState<{
    category: Category;
    usedCount: number;
  } | null>(null);
  const [reassignTargetId, setReassignTargetId] = useState<string>('');

  const fileInputRef = useRef<HTMLInputElement>(null);

  const usageMap = useMemo(() => {
    const map: Record<string, number> = {};
    for (const cat of categories) {
      map[cat.id] = destinations.filter(
        (d) =>
          d.category_id === cat.id ||
          d.category.toLowerCase() === cat.name.toLowerCase()
      ).length;
    }
    return map;
  }, [categories, destinations]);

  if (!isOpen) return null;

  const refreshLocalCategories = () => {
    setCategories(CategoriesRepo.getByModule('destination'));
  };

  const resetForm = () => {
    setEditingId(null);
    setNameInput('');
    setSlugInput('');
    setSlugManual(false);
    setIconUrl(PRESET_CATEGORY_ICONS[0].url);
    setUploadError('');
    if (fileInputRef.current) fileInputRef.current.value = '';
  };

  const handleStartEdit = (cat: Category) => {
    setEditingId(cat.id);
    setNameInput(cat.name);
    setSlugInput(cat.slug || toDestinationSlug(cat.name));
    setSlugManual(true);
    setIconUrl(cat.icon_url || PRESET_CATEGORY_ICONS[0].url);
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
      showToast('Nama kategori wajib diisi.', 'warning');
      return;
    }
    const computedSlug = (slugInput.trim() || toDestinationSlug(trimmedName)).toLowerCase();
    const duplicate = categories.find(
      (c) =>
        c.id !== editingId &&
        (c.name.toLowerCase() === trimmedName.toLowerCase() ||
          (c.slug || '').toLowerCase() === computedSlug)
    );
    if (duplicate) {
      showToast(`Kategori atau slug "${trimmedName}" sudah terdaftar.`, 'warning');
      return;
    }

    const catPayload: Category = {
      id: editingId || `cat-${computedSlug}-${Date.now().toString(36).slice(-4)}`,
      slug: computedSlug,
      name: trimmedName,
      icon_url: iconUrl || PRESET_CATEGORY_ICONS[0].url,
      module_type: 'destination',
    };

    const wasRename = Boolean(
      editingId && categories.find((c) => c.id === editingId)?.name !== trimmedName
    );
    CategoriesRepo.save(catPayload);
    refreshLocalCategories();
    onCategoriesUpdated(wasRename);
    showToast(
      editingId
        ? `Kategori "${trimmedName}" berhasil diperbarui.`
        : `Kategori "${trimmedName}" berhasil ditambahkan.`,
      'success'
    );
    resetForm();
  };

  const handleRequestDelete = (cat: Category) => {
    const usedCount = usageMap[cat.id] ?? CategoriesRepo.countDestinationsUsing(cat.id);
    if (usedCount === 0) {
      const res = CategoriesRepo.delete(cat.id);
      if (res.ok) {
        refreshLocalCategories();
        onCategoriesUpdated(false);
        showToast(`Kategori "${cat.name}" berhasil dihapus.`, 'info');
        if (editingId === cat.id) resetForm();
      } else {
        showToast(res.error || 'Gagal menghapus kategori.', 'error');
      }
      return;
    }

    const alternatives = categories.filter((c) => c.id !== cat.id);
    setDeleteTarget({ category: cat, usedCount });
    setReassignTargetId(alternatives[0]?.id || '');
  };

  const handleConfirmReassignDelete = () => {
    if (!deleteTarget) return;
    if (!reassignTargetId) {
      showToast('Pilih kategori tujuan pemindahan destinasi terlebih dahulu.', 'warning');
      return;
    }
    const res = CategoriesRepo.delete(deleteTarget.category.id, reassignTargetId);
    if (res.ok) {
      const targetName =
        categories.find((c) => c.id === reassignTargetId)?.name || 'kategori tujuan';
      refreshLocalCategories();
      onCategoriesUpdated(true);
      showToast(
        `${deleteTarget.usedCount} destinasi dipindahkan ke "${targetName}" dan kategori "${deleteTarget.category.name}" dihapus.`,
        'success'
      );
      if (editingId === deleteTarget.category.id) resetForm();
      setDeleteTarget(null);
    } else {
      showToast(res.error || 'Gagal menghapus kategori.', 'error');
    }
  };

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
                Kelola Kategori Destinasi &amp; Ikon
              </h2>
              <p className="text-[11px] text-[#F6F3EC]/80 truncate">
                {categories.length} kategori aktif · Ikon otomatis diterapkan ke destinasi terkait
              </p>
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label="Tutup modal kategori"
            className="p-2 rounded-xl text-[#F6F3EC]/80 hover:text-white hover:bg-white/10 transition"
          >
            <X className="w-4 h-4" />
          </button>
        </div>

        {/* Scrollable Content */}
        <div className="flex-1 overflow-y-auto p-5 sm:p-6 space-y-6 bg-[#F6F3EC]/50">
          {/* Form Tambah / Edit Kategori */}
          <form
            onSubmit={handleSubmit}
            className="bg-white rounded-2xl p-4 sm:p-5 border border-[#234B24]/10 space-y-4"
          >
            <div className="flex items-center justify-between gap-2">
              <h3 className="text-xs font-extrabold uppercase tracking-wider text-[#234B24]">
                {editingId ? 'Edit Kategori Destinasi' : 'Tambah Kategori Baru'}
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
                  Nama Kategori *
                </label>
                <input
                  id="cat-name-input"
                  type="text"
                  required
                  value={nameInput}
                  onChange={(e) => handleNameChange(e.target.value)}
                  placeholder="Contoh: Wisata Bahari"
                  className="w-full h-10 px-3.5 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-xs font-semibold text-[#1B1F1A] focus:outline-none focus:ring-2 focus:ring-[#234B24]"
                />
              </div>

              <div className="space-y-1">
                <label htmlFor="cat-slug-input" className="block text-xs font-bold text-[#1B1F1A]">
                  Slug / Kode (Otomatis)
                </label>
                <input
                  id="cat-slug-input"
                  type="text"
                  value={slugInput}
                  onChange={(e) => {
                    setSlugManual(true);
                    setSlugInput(toDestinationSlug(e.target.value));
                  }}
                  placeholder="wisata-bahari"
                  className="w-full h-10 px-3.5 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-xs font-mono text-[#4A5248] focus:outline-none focus:ring-2 focus:ring-[#234B24]"
                />
              </div>
            </div>

            {/* Pemilih Ikon Preset SVG atau Upload File SVG/PNG <= 1MB */}
            <div className="space-y-2.5">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <span className="text-xs font-bold text-[#1B1F1A]">
                  Ikon Kategori (Pilih Preset SVG atau Upload SVG/PNG maks 1 MB)
                </span>
                <div className="inline-flex items-center gap-2 px-2.5 py-1 rounded-lg bg-[#F6F3EC] border border-[#234B24]/10 text-[11px] font-semibold text-[#234B24]">
                  <img src={iconUrl} alt="Pratinjau ikon" className="w-5 h-5 object-contain" />
                  <span>Pratinjau Aktif</span>
                </div>
              </div>

              <div className="flex flex-wrap items-center gap-2">
                {PRESET_CATEGORY_ICONS.map((preset) => {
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
                <span>{editingId ? 'Simpan Perubahan Kategori' : 'Tambah Kategori'}</span>
              </button>
            </div>
          </form>

          {/* Safe Delete Warning Banner */}
          {deleteTarget && (
            <div className="p-4 rounded-2xl bg-[#FEF3C7] border border-[#F59E0B]/50 space-y-3">
              <div className="flex items-start gap-2.5">
                <AlertTriangle className="w-5 h-5 text-[#B45309] shrink-0 mt-0.5" />
                <div className="text-xs text-[#78350F] space-y-1">
                  <p className="font-extrabold">
                    Safe Delete: Kategori &ldquo;{deleteTarget.category.name}&rdquo; masih dipakai oleh{' '}
                    {deleteTarget.usedCount} destinasi aktif.
                  </p>
                  <p>
                    Agar tidak terjadi <em>broken icon</em> atau data yatim, pilih kategori pengganti untuk memindahkan {deleteTarget.usedCount} destinasi tersebut sebelum menghapus.
                  </p>
                </div>
              </div>

              <div className="flex flex-wrap items-center gap-2">
                <select
                  value={reassignTargetId}
                  onChange={(e) => setReassignTargetId(e.target.value)}
                  className="h-9 px-3 rounded-xl bg-white border border-[#D97706]/40 text-xs font-bold text-[#1B1F1A] flex-1 min-w-[200px]"
                >
                  {categories
                    .filter((c) => c.id !== deleteTarget.category.id)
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

          {/* Daftar Kategori Aktif */}
          <div className="space-y-2.5">
            <h3 className="text-xs font-extrabold uppercase tracking-wider text-[#4A5248]">
              Daftar Kategori Aktif ({categories.length})
            </h3>
            <div className="divide-y divide-[#234B24]/10 bg-white rounded-2xl border border-[#234B24]/10 overflow-hidden">
              {categories.map((cat) => {
                const count = usageMap[cat.id] ?? 0;
                return (
                  <div
                    key={cat.id}
                    className="p-3.5 sm:px-4 flex flex-wrap items-center justify-between gap-3 hover:bg-[#F6F3EC]/50 transition"
                  >
                    <div className="flex items-center gap-3 min-w-0">
                      <div className="w-10 h-10 rounded-xl bg-[#F6F3EC] border border-[#234B24]/10 p-1.5 flex items-center justify-center shrink-0">
                        <img
                          src={cat.icon_url || PRESET_CATEGORY_ICONS[0].url}
                          alt={cat.name}
                          className="w-full h-full object-contain"
                        />
                      </div>
                      <div className="min-w-0">
                        <div className="text-xs sm:text-sm font-extrabold text-[#1B1F1A] truncate">
                          {cat.name}
                        </div>
                        <div className="text-[11px] text-[#5A655A] flex items-center gap-2">
                          <span className="font-mono">{cat.slug || cat.id}</span>
                          <span>·</span>
                          <span className="font-bold text-[#234B24]">{count} destinasi</span>
                        </div>
                      </div>
                    </div>

                    <div className="flex items-center gap-2 shrink-0">
                      <button
                        type="button"
                        onClick={() => handleStartEdit(cat)}
                        className="h-8 px-2.5 rounded-lg bg-[#F6F3EC] hover:bg-[#E4E9DA] text-[#234B24] text-xs font-bold inline-flex items-center gap-1 transition"
                      >
                        <Edit3 className="w-3.5 h-3.5" />
                        <span>Edit</span>
                      </button>
                      <button
                        type="button"
                        onClick={() => handleRequestDelete(cat)}
                        disabled={categories.length <= 1}
                        title={
                          categories.length <= 1
                            ? 'Minimal harus ada 1 kategori aktif'
                            : count > 0
                              ? `Dipakai oleh ${count} destinasi`
                              : 'Hapus kategori'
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
