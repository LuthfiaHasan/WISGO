import React, { useEffect, useRef, useState } from 'react';
import { Award, Camera, Check, Copy, Edit3, ExternalLink, MapPin, Radar, Sparkles, X } from 'lucide-react';
import type { Category, Destination } from '../../types/contract';
import {
  DEFAULT_CHECKIN_RADIUS_M,
  getCategorySvgPath,
  parseFacilitiesListFromText,
} from '../../data/mockDestinations';

interface DestinationDetailModalProps {
  destination: Destination | null;
  origin: 'directory' | 'submission';
  masterFacilities: Category[];
  resolveCategoryIcon: (categoryId?: string, categoryName?: string) => string;
  onClose: () => void;
  onEdit: (dest: Destination, origin: 'directory' | 'submission') => void;
}

export const DestinationDetailModal: React.FC<DestinationDetailModalProps> = ({
  destination,
  origin,
  masterFacilities,
  resolveCategoryIcon,
  onClose,
  onEdit,
}) => {
  const dialogRef = useRef<HTMLDialogElement>(null);
  const [copiedKey, setCopiedKey] = useState<'id' | 'coords' | null>(null);

  const handleCopyText = async (text: string, key: 'id' | 'coords') => {
    try {
      await navigator.clipboard.writeText(text);
      setCopiedKey(key);
      window.setTimeout(() => {
        setCopiedKey((prev) => (prev === key ? null : prev));
      }, 1800);
    } catch {
      // Abaikan bila clipboard dibatasi browser
    }
  };

  useEffect(() => {
    const dialog = dialogRef.current;
    if (!dialog) return;
    if (destination && !dialog.open) dialog.showModal();
    else if (!destination && dialog.open) dialog.close();
  }, [destination]);

  return (
    <dialog
      ref={dialogRef}
      aria-labelledby="detail-modal-title"
      onClose={onClose}
      className="w-full max-w-3xl rounded-[28px] p-0 bg-transparent backdrop:bg-black/60"
    >
      {destination && (
        <div className="bg-[#F6F3EC] text-[#1B1F1A] rounded-[28px] border border-[#CFD8BE] shadow-2xl overflow-hidden max-h-[90vh] overflow-y-auto overscroll-contain">
          <div className="relative h-52 bg-[#234B24]">
            <img
              src={destination.cover_image}
              alt=""
              className="w-full h-full object-cover opacity-80"
            />
            <div className="absolute inset-0 bg-gradient-to-t from-black/80 via-black/30 to-transparent p-6 flex flex-col justify-end text-white">
              <div className="flex flex-wrap items-center gap-2">
                <span className="px-2.5 py-0.5 rounded-full bg-[#1E9E5A] text-[11px] font-bold">
                  {destination.city_regency}
                </span>
                <span className="px-2.5 py-0.5 rounded-full bg-white/20 text-[11px] font-bold">
                  {destination.category}
                </span>
              </div>
              <div className="flex items-center gap-2.5 mt-1">
                <div className="w-9 h-9 rounded-xl bg-white/95 p-1 flex items-center justify-center shrink-0 shadow-sm">
                  <img
                    src={resolveCategoryIcon(destination.category_id, destination.category)}
                    alt={destination.category}
                    onError={(e) => {
                      const fallback = getCategorySvgPath(destination.category);
                      if (e.currentTarget.src !== window.location.origin + fallback) {
                        e.currentTarget.src = fallback;
                      }
                    }}
                    className="w-full h-full object-contain"
                  />
                </div>
                <h2 id="detail-modal-title" className="text-2xl font-extrabold">
                  {destination.name}
                </h2>
              </div>
            </div>
            <button
              type="button"
              aria-label="Tutup rincian destinasi"
              onClick={onClose}
              className="absolute top-4 right-4 w-10 h-10 rounded-full bg-black/50 hover:bg-[#F26B4B] text-white flex items-center justify-center transition"
            >
              <X className="w-5 h-5" aria-hidden="true" />
            </button>
          </div>

          <div className="p-6 lg:p-8 space-y-5">
            <p className="text-sm text-[#1B1F1A] leading-relaxed">{destination.description}</p>

            {/* Kredit Kontributor Komunitas ("Diusulkan oleh") */}
            {((destination.contributors && destination.contributors.length > 0) ||
              destination.contributor_name ||
              destination.submitted_by_user_id) && (
              <div className="p-4 rounded-2xl bg-[#E4E9DA]/70 border border-[#234B24]/20 space-y-2.5">
                <div className="text-xs font-extrabold text-[#234B24] flex items-center gap-1.5">
                  <Sparkles className="w-4 h-4 text-[#F26B4B]" />
                  <span>Kontributor Komunitas (Diusulkan Oleh)</span>
                </div>
                <div className="flex flex-wrap gap-2">
                  {destination.contributors && destination.contributors.length > 0 ? (
                    destination.contributors.map((c) => (
                      <span
                        key={`${c.submission_id}-${c.name}`}
                        className="px-3 py-1 rounded-full bg-white border border-[#234B24]/20 text-xs font-bold text-[#1B1F1A]"
                      >
                        {c.name}{' '}
                        <span className="text-[#234B24] font-extrabold">({c.role})</span>
                      </span>
                    ))
                  ) : (
                    <span className="px-3 py-1 rounded-full bg-white border border-[#234B24]/20 text-xs font-bold text-[#1B1F1A]">
                      {destination.contributor_name || destination.submitted_by_user_id}{' '}
                      <span className="text-[#234B24] font-extrabold">(Pengusul Utama)</span>
                    </span>
                  )}
                </div>
              </div>
            )}

            {/* Pratinjau Panorama 360° (termasuk dari usulan kontributor) */}
            {destination.scenes_360 && destination.scenes_360.length > 0 && (
              <div className="bg-white p-4 rounded-2xl border border-[#1E9E5A]/30 space-y-2.5">
                <div className="flex items-center justify-between gap-2">
                  <span className="text-[11px] font-extrabold uppercase tracking-wider text-[#234B24] inline-flex items-center gap-1.5">
                    <Camera className="w-3.5 h-3.5 text-[#1E9E5A]" />
                    <span>Panorama 360° Terlampir ({destination.scenes_360.length} Scene)</span>
                  </span>
                  <span className="text-[10px] font-bold px-2 py-0.5 rounded-full bg-[#DCFCE7] text-[#146C3A]">
                    Otomatis masuk Studio 360°
                  </span>
                </div>
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
                  {destination.scenes_360.map((scene, idx) => (
                    <div
                      key={scene.id || `scene-${idx}`}
                      className="rounded-xl overflow-hidden border border-[#CFD8BE] bg-[#F6F3EC]"
                    >
                      <div className="h-28 w-full bg-[#1B3B1C] overflow-hidden">
                        <img
                          src={scene.panorama_url}
                          alt={scene.title || `Panorama 360° ${idx + 1}`}
                          className="w-full h-full object-cover"
                        />
                      </div>
                      <div className="px-3 py-2 flex items-center justify-between gap-2 text-[11px]">
                        <span className="font-bold text-[#1B1F1A] truncate">
                          {scene.title || `Panorama 360° #${idx + 1}`}
                        </span>
                        <span className="px-2 py-0.5 rounded-full bg-[#E4E9DA] text-[#234B24] text-[10px] font-bold uppercase shrink-0">
                          {scene.scene_type === 'aerial' ? 'Aerial' : 'Ground'}
                        </span>
                      </div>
                    </div>
                  ))}
                </div>
              </div>
            )}

            {/* Galeri Multi-Foto Destinasi */}
            {destination.gallery_images && destination.gallery_images.length > 0 && (
              <div className="bg-white p-4 rounded-2xl border border-[#CFD8BE] space-y-2">
                <span className="text-[11px] font-extrabold uppercase tracking-wider text-[#234B24] block">
                  Galeri Foto Destinasi ({destination.gallery_images.length} Foto Tambahan)
                </span>
                <div className="flex gap-2.5 overflow-x-auto pb-1">
                  {destination.gallery_images.map((imgUrl, idx) => (
                    <img
                      key={`${imgUrl.slice(0, 48)}-${idx}`}
                      src={imgUrl}
                      alt={`Galeri destinasi ${idx + 1}`}
                      className="w-28 h-20 rounded-xl object-cover border border-[#CFD8BE] shrink-0"
                    />
                  ))}
                </div>
              </div>
            )}

            {/* Ringkasan Lokasi & Check-In GPS */}
            <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
              <div className="bg-white p-3.5 rounded-2xl border border-[#CFD8BE]">
                <div className="text-[11px] font-bold text-[#4A5248] flex items-center gap-1.5">
                  <Radar className="w-4 h-4 text-[#234B24]" />
                  <span>Radius Check-In</span>
                </div>
                <div className="text-base font-extrabold text-[#234B24] mt-1">
                  ≤ {destination.checkin_radius_m || DEFAULT_CHECKIN_RADIUS_M} m
                </div>
              </div>
              <div className="bg-white p-3.5 rounded-2xl border border-[#CFD8BE]">
                <div className="text-[11px] font-bold text-[#4A5248] flex items-center gap-1.5">
                  <MapPin className="w-4 h-4 text-[#F26B4B]" />
                  <span>Peta Offline</span>
                </div>
                <div className="text-base font-extrabold text-[#1B1F1A] mt-1">
                  {destination.offline_radius_km || 15} km
                </div>
              </div>
              <div className="bg-white p-3.5 rounded-2xl border border-[#CFD8BE]">
                <div className="text-[11px] font-bold text-[#4A5248] flex items-center gap-1.5">
                  <Sparkles className="w-4 h-4 text-[#234B24]" />
                  <span>Jam Operasional</span>
                </div>
                <div className="text-sm font-extrabold text-[#1B1F1A] mt-1.5">
                  {destination.opening_hours || '08:00 - 17:00 WIB'}
                </div>
              </div>
              <div className="bg-white p-3.5 rounded-2xl border border-[#CFD8BE]">
                <div className="text-[11px] font-bold text-[#4A5248] flex items-center gap-1.5">
                  <Award className="w-4 h-4 text-[#234B24]" />
                  <span>Poin Check-In</span>
                </div>
                <div className="text-base font-extrabold text-[#234B24] mt-1">
                  +{destination.checkin_points || 50} Poin
                </div>
              </div>
            </div>

            {/* Indikator Medan */}
            {destination.medan_indicator &&
              (() => {
                const detailFacilities =
                  destination.medan_indicator.facilities_list &&
                  destination.medan_indicator.facilities_list.length > 0
                    ? destination.medan_indicator.facilities_list
                    : parseFacilitiesListFromText(
                        destination.medan_indicator.facilities,
                        masterFacilities.map((f) => f.name)
                      );
                return (
                  <div className="bg-white p-5 rounded-3xl border border-[#CFD8BE] space-y-3">
                    <h3 className="text-xs font-extrabold uppercase tracking-wider text-[#234B24]">
                      Indikator Kesiapan Medan Lapangan
                    </h3>
                    <div className="grid grid-cols-1 sm:grid-cols-2 gap-3 text-xs">
                      <div className="p-3 rounded-xl bg-[#F6F3EC] flex items-center justify-between gap-2">
                        <span className="text-[#4A5248] inline-flex items-center gap-1.5">
                          <img
                            src="/assets/icons/ikon-detail/det_kendaraan.png"
                            alt=""
                            className="w-4 h-4 object-contain"
                          />
                          Akses Kendaraan:
                        </span>
                        <strong className="text-[#1B1F1A] text-right">
                          {destination.medan_indicator.vehicle_access}
                        </strong>
                      </div>
                      {destination.medan_indicator.trekking_level &&
                        destination.medan_indicator.trekking_level.trim() && (
                          <div className="p-3 rounded-xl bg-[#F6F3EC] flex items-center justify-between gap-2">
                            <span className="text-[#4A5248] inline-flex items-center gap-1.5">
                              <img
                                src="/assets/icons/ikon-fasilitas/fac_trekking.png"
                                alt=""
                                className="w-4 h-4 object-contain"
                              />
                              Tingkat Trekking:
                            </span>
                            <strong className="text-[#1B1F1A] text-right">
                              {destination.medan_indicator.trekking_level}
                            </strong>
                          </div>
                        )}
                      {destination.medan_indicator.cellular_signal &&
                        destination.medan_indicator.cellular_signal.trim() && (
                          <div className="p-3 rounded-xl bg-[#F6F3EC] flex items-center justify-between gap-2">
                            <span className="text-[#4A5248] inline-flex items-center gap-1.5">
                              <img
                                src="/assets/icons/ikon-detail/det_sinyal.png"
                                alt=""
                                className="w-4 h-4 object-contain"
                              />
                              Sinyal Seluler:
                            </span>
                            <strong className="text-[#1B1F1A] text-right">
                              {destination.medan_indicator.cellular_signal}
                            </strong>
                          </div>
                        )}
                      <div className="p-3 rounded-xl bg-[#F6F3EC] flex items-center justify-between gap-2">
                        <span className="text-[#4A5248] inline-flex items-center gap-1.5">
                          <img
                            src="/assets/icons/ikon-fasilitas/fac_gazebo.png"
                            alt=""
                            className="w-4 h-4 object-contain"
                          />
                          Fasilitas Resmi:
                        </span>
                        <strong className="text-[#1B1F1A] text-right">
                          {destination.medan_indicator.facilities}
                        </strong>
                      </div>
                      <div className="p-3 rounded-xl bg-[#F6F3EC] flex items-center justify-between gap-2">
                        <span className="text-[#4A5248] inline-flex items-center gap-1.5">
                          <img
                            src="/assets/icons/ikon-fasilitas/fac_pemandu.png"
                            alt=""
                            className="w-4 h-4 object-contain"
                          />
                          Kebutuhan Pemandu:
                        </span>
                        <strong className="text-[#234B24] text-right">
                          {destination.medan_indicator.guide_need}
                        </strong>
                      </div>
                    </div>
                    {detailFacilities.length > 0 && (
                      <div className="pt-1 flex flex-wrap gap-1.5">
                        {detailFacilities.map((fac) => (
                          <span
                            key={fac}
                            className="px-2.5 py-1 rounded-full bg-[#F6F3EC] border border-[#CFD8BE] text-[11px] font-semibold text-[#234B24]"
                          >
                            {fac}
                          </span>
                        ))}
                      </div>
                    )}
                    {(destination.medan_indicator.terrain_note ||
                      destination.medan_indicator.readiness_notes) && (
                      <p className="text-xs text-[#4A5248] pt-1">
                        <strong>Catatan Lapangan:</strong>{' '}
                        {destination.medan_indicator.terrain_note ||
                          destination.medan_indicator.readiness_notes}
                      </p>
                    )}
                  </div>
                );
              })()}

            {/* Tips Menjaga Tempat & Etika Adat */}
            {(() => {
              const detailTips =
                destination.tips && destination.tips.length > 0
                  ? destination.tips
                  : destination.aturan_destinasi || [];
              if (detailTips.length === 0) return null;
              return (
                <div className="bg-white p-5 rounded-3xl border border-[#CFD8BE] space-y-2.5">
                  <h3 className="text-xs font-extrabold uppercase tracking-wider text-[#234B24]">
                    Tips Kelestarian, Etika Adat &amp; Info Lokasi
                  </h3>
                  <div className="space-y-2">
                    {detailTips.map((tip, idx) => (
                      <div
                        key={tip.id || `detail-tip-${idx}`}
                        className="p-3 rounded-xl bg-[#F6F3EC] border border-[#E4E9DA] text-xs space-y-0.5"
                      >
                        <div className="font-extrabold text-[#234B24]">
                          {tip.title ||
                            (tip.category === 'etika_adat'
                              ? 'Etika Adat'
                              : tip.category === 'kelestarian_alam'
                                ? 'Kelestarian Alam'
                                : tip.category === 'keselamatan_medan'
                                  ? 'Keselamatan Medan'
                                  : 'Tips Menjaga Tempat')}
                        </div>
                        <p className="text-[#1B1F1A] leading-relaxed">
                          {tip.content || tip.aturan || '-'}
                        </p>
                      </div>
                    ))}
                  </div>
                </div>
              );
            })()}

            <div className="flex flex-wrap items-center justify-between gap-3 pt-2">
              <div className="flex flex-wrap items-center gap-2">
                <button
                  type="button"
                  onClick={() => void handleCopyText(destination.id, 'id')}
                  className="wisgo-press min-h-[38px] px-3 rounded-xl bg-white border border-[#CFD8BE] hover:border-[#234B24]/40 text-[#1B1F1A] font-bold text-[11px] inline-flex items-center gap-1.5"
                >
                  {copiedKey === 'id' ? (
                    <Check className="w-3.5 h-3.5 text-[#1E9E5A]" aria-hidden="true" />
                  ) : (
                    <Copy className="w-3.5 h-3.5 text-[#234B24]" aria-hidden="true" />
                  )}
                  <span className="font-mono">
                    {copiedKey === 'id' ? 'ID Tersalin' : `Salin ID (${destination.id})`}
                  </span>
                </button>
                <button
                  type="button"
                  onClick={() =>
                    void handleCopyText(
                      `${destination.latitude}, ${destination.longitude}`,
                      'coords'
                    )
                  }
                  className="wisgo-press min-h-[38px] px-3 rounded-xl bg-white border border-[#CFD8BE] hover:border-[#234B24]/40 text-[#1B1F1A] font-bold text-[11px] inline-flex items-center gap-1.5"
                >
                  {copiedKey === 'coords' ? (
                    <Check className="w-3.5 h-3.5 text-[#1E9E5A]" aria-hidden="true" />
                  ) : (
                    <Copy className="w-3.5 h-3.5 text-[#234B24]" aria-hidden="true" />
                  )}
                  <span>{copiedKey === 'coords' ? 'Koordinat Tersalin' : 'Salin Koordinat'}</span>
                </button>
              </div>
              <div className="flex flex-wrap items-center justify-end gap-3">
                <a
                  href={`https://www.google.com/maps/search/?api=1&query=${destination.latitude},${destination.longitude}`}
                  target="_blank"
                  rel="noopener noreferrer"
                  className="wisgo-press min-h-[46px] px-5 rounded-pill bg-white border border-[#234B24]/25 text-[#234B24] font-bold text-xs inline-flex items-center gap-2 hover:bg-[#E4E9DA]/50"
                >
                  <ExternalLink className="w-4 h-4" aria-hidden="true" />
                  <span>Buka di Google Maps</span>
                </a>
                <button
                  type="button"
                  onClick={() => {
                    const target = destination;
                    onClose();
                    onEdit(target, origin);
                  }}
                  className="wisgo-btn-shine wisgo-press h-[48px] px-6 rounded-pill bg-[#234B24] text-[#F6F3EC] font-bold text-xs inline-flex items-center gap-2"
                >
                  <Edit3 className="w-4 h-4" aria-hidden="true" />
                  <span>
                    {origin === 'submission'
                      ? 'Edit Usulan & Atur Poin'
                      : 'Edit Data Destinasi'}
                  </span>
                </button>
              </div>
            </div>
          </div>
        </div>
      )}
    </dialog>
  );
};
