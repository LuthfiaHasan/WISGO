import React from 'react';
import { CreditCard } from 'lucide-react';
import type { OpenTripTransaction } from '../../types/contract';

interface AnalyticsTripEscrowTabProps {
  tripGoTransactions: OpenTripTransaction[];
  tripGoTotalRevenue: number;
  tripGoSuccessCount: number;
  scheduledTripGoPax: number;
}

export const AnalyticsTripEscrowTab: React.FC<AnalyticsTripEscrowTabProps> = ({
  tripGoTransactions,
  tripGoTotalRevenue,
  tripGoSuccessCount,
  scheduledTripGoPax,
}) => {
  return (
    <div className="space-y-6 no-print">
      <section className="bg-white rounded-3xl p-6 lg:p-7 shadow-sm border border-[#234B24]/10 space-y-5">
        <div className="flex flex-col lg:flex-row lg:items-center justify-between gap-4 border-b border-[#234B24]/10 pb-5">
          <div>
            <div className="flex items-center gap-2 flex-wrap">
              <span className="px-2.5 py-0.5 rounded-full text-[10px] font-black uppercase tracking-wider bg-[#234B24] text-white">
                REKENING ESCROW WISGO
              </span>
              <span className="text-xs font-bold text-[#F26B4B]">KHUSUS TRIP GO</span>
            </div>
            <h3 className="text-base lg:text-lg font-extrabold text-[#1B1F1A] mt-1 flex items-center gap-2">
              <CreditCard className="w-5 h-5 text-[#234B24]" />
              <span>Rekapitulasi Transaksi Escrow Trip Go</span>
            </h3>
            <p className="text-xs text-[#4A5248] mt-0.5">
              Transaksi Escrow dalam aplikasi berlaku khusus untuk paket Trip Go resmi terverifikasi.
            </p>
          </div>

          <div className="p-3 rounded-2xl bg-[#234B24]/10 border border-[#234B24]/20 text-right">
            <span className="text-[10px] font-bold text-[#4A5248] block uppercase">
              Total Omset Escrow Trip Go
            </span>
            <strong className="text-lg font-black text-[#234B24] font-mono">
              Rp {tripGoTotalRevenue.toLocaleString('id-ID')}
            </strong>
          </div>
        </div>

        <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
          <div className="p-4 rounded-2xl bg-[#F6F3EC] border border-[#CFD8BE]">
            <span className="text-[10px] font-extrabold uppercase text-[#767676] block">
              Total Transaksi Trip Go
            </span>
            <span className="text-xl font-black text-[#1B1F1A] mt-1 block font-mono">
              {tripGoTransactions.length} Transaksi
            </span>
          </div>
          <div className="p-4 rounded-2xl bg-[#DCFCE7] border border-[#86EFAC]">
            <span className="text-[10px] font-extrabold uppercase text-[#166534] block">
              Pembayaran Lunas
            </span>
            <span className="text-xl font-black text-[#166534] mt-1 block font-mono">
              {tripGoSuccessCount} Sukses
            </span>
          </div>
          <div className="p-4 rounded-2xl bg-[#FEF3C7] border border-[#FCD34D]">
            <span className="text-[10px] font-extrabold uppercase text-[#92400E] block">
              Kuota Trip Go Terjadwal
            </span>
            <span className="text-xl font-black text-[#92400E] mt-1 block font-mono">
              {scheduledTripGoPax} Kuota
            </span>
          </div>
        </div>

        <div className="overflow-x-auto rounded-2xl border border-[#CFD8BE]">
          <table className="w-full text-left text-xs">
            <thead className="bg-[#234B24] text-[#F6F3EC] font-bold">
              <tr>
                <th className="py-2.5 px-3">Kode</th>
                <th className="py-2.5 px-3">Agenda Trip Go</th>
                <th className="py-2.5 px-3">Peserta</th>
                <th className="py-2.5 px-3">Kuota</th>
                <th className="py-2.5 px-3">Nominal</th>
                <th className="py-2.5 px-3">Kanal</th>
                <th className="py-2.5 px-3 text-right">Status</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-[#E4E9DA]">
              {tripGoTransactions.slice(0, 6).map((tx) => (
                <tr key={tx.id} className="hover:bg-[#F6F3EC]/50">
                  <td className="py-2.5 px-3 font-mono font-bold text-[#234B24]">
                    {tx.transaction_code}
                  </td>
                  <td className="py-2.5 px-3 font-medium text-[#1B1F1A]">{tx.trip_title}</td>
                  <td className="py-2.5 px-3 font-medium text-[#1B1F1A]">
                    {tx.participant_name}
                  </td>
                  <td className="py-2.5 px-3 text-[#4A5248]">{tx.seats_booked} Orang</td>
                  <td className="py-2.5 px-3 font-mono font-bold text-[#1B1F1A]">
                    Rp {tx.amount_idr.toLocaleString('id-ID')}
                  </td>
                  <td className="py-2.5 px-3 font-mono text-[10px] text-[#767676]">
                    {tx.payment_channel}
                  </td>
                  <td className="py-2.5 px-3 text-right">
                    <span
                      className={`px-2 py-0.5 rounded-full text-[10px] font-black ${
                        tx.status === 'BERHASIL'
                          ? 'bg-emerald-100 text-emerald-800'
                          : 'bg-amber-100 text-amber-800'
                      }`}
                    >
                      {tx.status}
                    </span>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </section>
    </div>
  );
};
