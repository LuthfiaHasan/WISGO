import React from 'react';
import { Destination } from '../types/contract';
import { OpenTripsSubTab, type TripGoModuleSubTab } from '../components/OpenTripsSubTab';

interface TripGoPageProps {
  destinations: Destination[];
  onShowToast: (message: string, type?: 'success' | 'info' | 'warning' | 'error') => void;
  onTripsChanged?: () => void;
  subTabRequest?: { tab: TripGoModuleSubTab; seq: number } | null;
  canPurgeChats?: boolean;
}

export const TripGoPage: React.FC<TripGoPageProps> = ({
  destinations,
  onShowToast,
  onTripsChanged,
  subTabRequest,
  canPurgeChats = true,
}) => {
  return (
    <div className="space-y-6 pb-6">
      <header className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3">
        <div className="min-w-0 space-y-1">
          <h1 className="text-xl lg:text-2xl font-extrabold tracking-[-0.02em] text-[#1B1F1A] leading-tight">
            Manajemen Trip Go &amp; Escrow
          </h1>
          <p className="text-xs text-[#4A5248] leading-relaxed">
            Persetujuan pengajuan open trip, verifikasi KYC penyelenggara, e-Tiket, dan pengawasan rekening Escrow.
          </p>
        </div>
      </header>

      <OpenTripsSubTab
        destinations={destinations}
        showToast={onShowToast}
        onTripsChanged={onTripsChanged}
        subTabRequest={subTabRequest}
        canPurgeChats={canPurgeChats}
      />
    </div>
  );
};
