import React from 'react';
import { Destination } from '../types/contract';
import { OpenTripsSubTab } from '../components/OpenTripsSubTab';

interface TripGoPageProps {
  destinations: Destination[];
  onShowToast: (message: string, type?: 'success' | 'info' | 'warning' | 'error') => void;
  onTripsChanged?: () => void;
}

export const TripGoPage: React.FC<TripGoPageProps> = ({
  destinations,
  onShowToast,
  onTripsChanged,
}) => {
  return (
    <div className="space-y-6 pb-6">
      <header className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3">
        <div>
          <h1 className="text-xl lg:text-2xl font-extrabold tracking-tight text-[#1B1F1A]">
            Manajemen Trip Go &amp; Escrow
          </h1>
          <p className="mt-0.5 text-xs text-[#4A5248]">
            Persetujuan pengajuan open trip, verifikasi KYC penyelenggara, e-Tiket, dan pengawasan rekening Escrow.
          </p>
        </div>
      </header>

      <OpenTripsSubTab
        destinations={destinations}
        showToast={onShowToast}
        onTripsChanged={onTripsChanged}
      />
    </div>
  );
};
