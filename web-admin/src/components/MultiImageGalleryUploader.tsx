import React, { useMemo, useRef, useState } from 'react';
import { ImagePlus, Link2, Loader2, Star, Trash2, UploadCloud } from 'lucide-react';
import {
  ALLOWED_IMAGE_ACCEPT,
  MAX_IMAGE_UPLOAD_BYTES,
  optimizeImageFile,
  validateImageUploadFile,
} from '../utils/imageOptimizer';
import { sanitizeSafeImageUrl } from '../utils/inputSecurity';

interface MultiImageGalleryUploaderProps {
  coverImage?: string;
  galleryImages?: string[];
  onChange: (nextCover: string, nextGallery: string[]) => void;
  maxPhotos?: number;
  label?: string;
  helperText?: string;
}

export const MultiImageGalleryUploader: React.FC<MultiImageGalleryUploaderProps> = ({
  coverImage = '',
  galleryImages = [],
  onChange,
  maxPhotos = 8,
  label = 'Galeri Multi-Foto & Thumbnail Utama',
  helperText = 'Unggah beberapa foto sekaligus. Pilih 1 foto sebagai Thumbnail Utama untuk kartu katalog & halaman detail destinasi.',
}) => {
  const inputRef = useRef<HTMLInputElement>(null);
  const [urlDraft, setUrlDraft] = useState('');
  const [isProcessing, setIsProcessing] = useState(false);
  const [errorMsg, setErrorMsg] = useState('');

  const allPhotos = useMemo(() => {
    const merged: string[] = [];
    const seen = new Set<string>();
    const add = (u?: string) => {
      const clean = (u || '').trim();
      if (!clean || seen.has(clean)) return;
      seen.add(clean);
      merged.push(clean);
    };
    add(coverImage);
    for (const g of galleryImages) add(g);
    return merged;
  }, [coverImage, galleryImages]);

  const emitPhotos = (photos: string[]) => {
    const deduped = Array.from(new Set(photos.map((p) => p.trim()).filter(Boolean)));
    const nextCover = deduped[0] || '';
    const nextGallery = deduped.slice(1);
    onChange(nextCover, nextGallery);
  };

  const handleFiles = async (files: FileList | null) => {
    if (!files || files.length === 0) return;
    setErrorMsg('');
    const remainingSlots = Math.max(0, maxPhotos - allPhotos.length);
    if (remainingSlots === 0) {
      setErrorMsg(`Maksimal ${maxPhotos} foto per destinasi. Hapus foto lama terlebih dahulu.`);
      return;
    }

    setIsProcessing(true);
    try {
      const selectedFiles = Array.from(files).slice(0, remainingSlots);
      const uploadedUrls: string[] = [];
      const rejectedReasons: string[] = [];
      for (const file of selectedFiles) {
        const check = await validateImageUploadFile(file, MAX_IMAGE_UPLOAD_BYTES);
        if (!check.valid) {
          rejectedReasons.push(`${file.name}: ${check.error || 'Format/ukuran ditolak'}`);
          continue;
        }
        const optimized = await optimizeImageFile(file, {
          maxWidth: 1600,
          maxHeight: 1200,
          quality: 0.86,
          minQuality: 0.78,
          targetMaxOutputBytes: 650 * 1024,
          format: 'image/webp',
        });
        uploadedUrls.push(optimized.dataUrl);
      }
      if (uploadedUrls.length > 0) {
        emitPhotos([...allPhotos, ...uploadedUrls]);
      }
      if (rejectedReasons.length > 0) {
        setErrorMsg(rejectedReasons[0]);
      } else if (uploadedUrls.length === 0) {
        setErrorMsg('Tidak ada file gambar valid (JPG, PNG, WebP maks. 5 MB) yang dipilih.');
      }
    } catch (err: unknown) {
      setErrorMsg(
        err instanceof Error
          ? err.message
          : 'Sebagian foto gagal diproses. Pastikan format JPG, PNG, atau WebP valid (maks. 5 MB).'
      );
    } finally {
      setIsProcessing(false);
      if (inputRef.current) inputRef.current.value = '';
    }
  };

  const handleAddUrl = () => {
    const clean = urlDraft.trim();
    if (!clean) return;
    setErrorMsg('');
    if (allPhotos.length >= maxPhotos) {
      setErrorMsg(`Maksimal ${maxPhotos} foto per destinasi.`);
      return;
    }
    const safeUrl = sanitizeSafeImageUrl(clean);
    if (!safeUrl) {
      setErrorMsg(
        'Tautan gambar tidak valid atau diblokir (gunakan https://..., /assets/..., atau gambar raster PNG/JPG/WebP; SVG & javascript: ditolak).'
      );
      return;
    }
    emitPhotos([...allPhotos, safeUrl]);
    setUrlDraft('');
  };

  const handleSetThumbnail = (targetUrl: string) => {
    const rest = allPhotos.filter((u) => u !== targetUrl);
    emitPhotos([targetUrl, ...rest]);
  };

  const handleRemovePhoto = (targetUrl: string) => {
    emitPhotos(allPhotos.filter((u) => u !== targetUrl));
  };

  return (
    <div className="space-y-3">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div>
          <label className="block text-xs font-extrabold text-[#1B1F1A]">{label}</label>
          <p className="text-[11px] text-[#5A655A] mt-0.5">{helperText}</p>
        </div>
        <span className="px-2.5 py-1 rounded-full bg-[#E4E9DA] text-[#234B24] text-[11px] font-bold">
          {allPhotos.length} / {maxPhotos} Foto
        </span>
      </div>

      {/* Dropzone & Multi-File Picker */}
      <div
        onDragOver={(e) => e.preventDefault()}
        onDrop={(e) => {
          e.preventDefault();
          handleFiles(e.dataTransfer.files);
        }}
        className="rounded-2xl border-2 border-dashed border-[#234B24]/25 bg-[#F6F3EC]/70 hover:bg-[#F6F3EC] p-4 transition"
      >
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
          <div className="flex items-center gap-3">
            <div className="w-10 h-10 rounded-xl bg-white border border-[#234B24]/15 flex items-center justify-center shrink-0">
              {isProcessing ? (
                <Loader2 className="w-5 h-5 text-[#234B24] animate-spin" />
              ) : (
                <UploadCloud className="w-5 h-5 text-[#234B24]" />
              )}
            </div>
            <div className="text-xs">
              <div className="font-bold text-[#1B1F1A]">
                {isProcessing
                  ? 'Mengompres & menyiapkan foto...'
                  : 'Tarik & lepas beberapa foto di sini, atau pilih dari perangkat'}
              </div>
              <div className="text-[11px] text-[#5A655A]">
                JPG, PNG, WebP (maks. 5 MB) · Verifikasi Magic Bytes &amp; kompres tajam
              </div>
            </div>
          </div>

          <button
            type="button"
            disabled={isProcessing || allPhotos.length >= maxPhotos}
            onClick={() => inputRef.current?.click()}
            className="min-h-[38px] px-4 py-2 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] disabled:opacity-50 text-white text-xs font-bold inline-flex items-center justify-center gap-1.5 shrink-0 transition"
          >
            <ImagePlus className="w-4 h-4" />
            <span>Pilih Multi-Foto</span>
          </button>
          <input
            ref={inputRef}
            type="file"
            accept={ALLOWED_IMAGE_ACCEPT}
            multiple
            onChange={(e) => handleFiles(e.target.files)}
            className="sr-only"
          />
        </div>

        {/* Tambah lewat URL */}
        <div className="mt-3 pt-3 border-t border-[#234B24]/10 flex flex-col sm:flex-row gap-2">
          <div className="relative flex-1">
            <Link2 className="w-3.5 h-3.5 text-[#5A655A] absolute left-3 top-1/2 -translate-y-1/2" />
            <input
              type="text"
              value={urlDraft}
              onChange={(e) => setUrlDraft(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === 'Enter') {
                  e.preventDefault();
                  handleAddUrl();
                }
              }}
              placeholder="Atau tempel tautan foto (https://...)"
              className="w-full h-9 pl-8 pr-3 rounded-xl bg-white border border-[#CFD8BE] text-xs"
            />
          </div>
          <button
            type="button"
            onClick={handleAddUrl}
            disabled={!urlDraft.trim() || allPhotos.length >= maxPhotos}
            className="h-9 px-3.5 rounded-xl bg-white hover:bg-[#E4E9DA] disabled:opacity-50 border border-[#234B24]/20 text-[#234B24] text-xs font-bold transition shrink-0"
          >
            + Tambah Tautan
          </button>
        </div>
      </div>

      {errorMsg && (
        <p className="text-xs font-semibold text-[#D95637]">{errorMsg}</p>
      )}

      {/* Grid Pratinjau Galeri & Pemilihan Thumbnail */}
      {allPhotos.length > 0 && (
        <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 gap-3">
          {allPhotos.map((photoUrl, idx) => {
            const isThumbnail = idx === 0;
            return (
              <div
                key={`${photoUrl.slice(0, 64)}-${idx}`}
                className={`group relative rounded-2xl overflow-hidden border-2 bg-white transition ${
                  isThumbnail
                    ? 'border-[#234B24] ring-2 ring-[#234B24]/15'
                    : 'border-[#CFD8BE] hover:border-[#234B24]/50'
                }`}
              >
                <div className="aspect-[4/3] bg-[#F6F3EC] relative">
                  <img
                    src={photoUrl}
                    alt={isThumbnail ? 'Thumbnail Utama' : `Foto galeri ${idx + 1}`}
                    className="w-full h-full object-cover"
                  />
                  {isThumbnail && (
                    <span className="absolute top-2 left-2 px-2 py-0.5 rounded-full bg-[#234B24] text-white text-[10px] font-extrabold inline-flex items-center gap-1 shadow-sm">
                      <Star className="w-2.5 h-2.5 fill-amber-400 text-amber-400" />
                      Thumbnail Utama
                    </span>
                  )}
                </div>

                <div className="p-2 flex items-center justify-between gap-1 bg-white">
                  {isThumbnail ? (
                    <span className="text-[10px] font-bold text-[#234B24]">Foto Sampul</span>
                  ) : (
                    <button
                      type="button"
                      onClick={() => handleSetThumbnail(photoUrl)}
                      className="text-[10px] font-bold text-[#234B24] hover:underline inline-flex items-center gap-1"
                    >
                      <Star className="w-3 h-3 text-amber-500" />
                      <span>Jadikan Thumbnail</span>
                    </button>
                  )}

                  <button
                    type="button"
                    onClick={() => handleRemovePhoto(photoUrl)}
                    aria-label="Hapus foto"
                    className="p-1 rounded-lg text-[#B91C1C] hover:bg-red-50 transition"
                  >
                    <Trash2 className="w-3.5 h-3.5" />
                  </button>
                </div>
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
};
