import React, { useEffect, useRef } from 'react';
import type { Destination } from '../../types/contract';

interface DestinationDeleteDialogProps {
  destination: Destination | null;
  origin: 'directory' | 'submission';
  isDeleting: boolean;
  onClose: () => void;
  onConfirmDelete: (dest: Destination, isRejectedSubmission: boolean) => Promise<void>;
}

export const DestinationDeleteDialog: React.FC<DestinationDeleteDialogProps> = ({
  destination,
  origin,
  isDeleting,
  onClose,
  onConfirmDelete,
}) => {
  const dialogRef = useRef<HTMLDialogElement>(null);

  useEffect(() => {
    const dialog = dialogRef.current;
    if (!dialog) return;
    if (destination && !dialog.open) dialog.showModal();
    else if (!destination && dialog.open) dialog.close();
  }, [destination]);

  return (
    <dialog
      ref={dialogRef}
      aria-labelledby="delete-dest-title"
      onClose={() => {
        if (!isDeleting) onClose();
      }}
      className="w-full max-w-md rounded-[28px] p-0 bg-transparent backdrop:bg-black/60"
    >
      {destination &&
        (() => {
          const isRejectedSub =
            origin === 'submission' &&
            (destination.verification_status || '').toLowerCase() === 'rejected';
          const isApprovedSub = origin === 'submission' && !isRejectedSub;

          const dialogTitle = isRejectedSub
            ? 'Hapus Riwayat Usulan Ditolak?'
            : isApprovedSub
              ? 'Hapus Usulan yang Sudah Disetujui?'
              : 'Hapus Destinasi dari Direktori?';

          return (
            <div className="bg-[#F6F3EC] text-[#1B1F1A] p-6 lg:p-7 rounded-[28px] border border-[#CFD8BE] shadow-2xl">
              <h3 id="delete-dest-title" className="text-lg font-extrabold text-[#1B1F1A]">
                {dialogTitle}
              </h3>
              <p className="mt-2 text-xs text-[#4A5248] leading-relaxed">
                {isRejectedSub ? (
                  <>
                    Apakah Anda yakin ingin menghapus permanen riwayat usulan{' '}
                    <strong className="text-[#1B1F1A]">{destination.name}</strong> (
                    {destination.city_regency}) dari database? Data ini juga akan hilang dari daftar
                    riwayat usulan pengaju.
                  </>
                ) : isApprovedSub ? (
                  <>
                    Apakah Anda yakin ingin menghapus permanen{' '}
                    <strong className="text-[#1B1F1A]">{destination.name}</strong> (
                    {destination.city_regency})? Karena usulan ini sudah disetujui, penghapusan
                    permanen akan sekaligus menghapus destinasi ini dari{' '}
                    <strong>Direktori Destinasi</strong>, aplikasi wisatawan, dan riwayat pengusul.
                  </>
                ) : (
                  <>
                    Apakah Anda yakin ingin menghapus destinasi{' '}
                    <strong className="text-[#1B1F1A]">{destination.name}</strong> (
                    {destination.city_regency}) beserta seluruh indikator medan, denah 2D, dan
                    galeri fotonya?
                  </>
                )}
              </p>
              <div className="mt-6 flex items-center justify-end gap-3">
                <button
                  type="button"
                  autoFocus
                  disabled={isDeleting}
                  onClick={onClose}
                  className="min-h-[44px] px-5 rounded-pill bg-white border border-[#767676] text-xs font-bold text-[#1B1F1A] disabled:opacity-60"
                >
                  Batal
                </button>
                <button
                  type="button"
                  disabled={isDeleting}
                  onClick={() => void onConfirmDelete(destination, isRejectedSub)}
                  className="min-h-[44px] px-5 rounded-pill bg-[#F26B4B] hover:bg-[#D95637] disabled:opacity-60 text-white text-xs font-bold shadow-sm transition"
                >
                  {isDeleting ? 'Menghapus...' : 'Ya, Hapus Permanen'}
                </button>
              </div>
            </div>
          );
        })()}
    </dialog>
  );
};
