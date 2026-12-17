import React from 'react';
import { CreditCard } from 'lucide-react';
import type { OpenTripTransaction } from '../../types/contract';
import { TablePagination, usePagination } from '../ui/TablePagination';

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
  const txPagination = usePagination(tripGoTransactions, 10);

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

        <div className="grid grid-cols-1 sm:grid-cols-3 gap-4">
          <div className="p-4 rounded-2xl bg-[#F6F3EC]/80 border border-[#CFD8BE] wisgo-card-interactive">
            <span className="text-[11px] font-bold text-[#4A5248] block">
              Total Transaksi Trip Go
            </span>
            <span className="text-2xl font-black text-[#1B1F1A] mt-1.5 block tabular-nums tracking-tight">
              {tripGoTransactions.length} <span className="text-xs font-bold text-[#4A5248]">Transaksi</span>
            </span>
          </div>
          <div className="p-4 rounded-2xl bg-white border border-[#1E9E5A]/25 shadow-[0_2px_10px_rgba(30,158,90,0.05)] wisgo-card-interactive">
            <span className="text-[11px] font-bold text-[#146C3A] block">
              Pembayaran Lunas
            </span>
            <span className="text-2xl font-black text-[#1E9E5A] mt-1.5 block tabular-nums tracking-tight">
              {tripGoSuccessCount} <span className="text-xs font-bold text-[#146C3A]">Sukses</span>
            </span>
          </div>
          <div className="p-4 rounded-2xl bg-white border border-[#B5892B]/25 shadow-[0_2px_10px_rgba(181,137,43,0.05)] wisgo-card-interactive">
            <span className="text-[11px] font-bold text-[#8A6518] block">
              Kuota Trip Go Terjadwal
            </span>
            <span className="text-2xl font-black text-[#B5892B] mt-1.5 block tabular-nums tracking-tight">
              {scheduledTripGoPax} <span className="text-xs font-bold text-[#8A6518]">Kuota</span>
            </span>
          </div>
        </div>

        <div className="overflow-x-auto rounded-2xl border border-[#234B24]/10">
          <table className="w-full text-left text-xs">
            <thead className="bg-[#F6F3EC] text-[#4A5248] font-bold border-b border-[#CFD8BE]">
              <tr>
                <th className="py-3 px-3.5">Kode</th>
                <th className="py-3 px-3.5">Agenda Trip Go</th>
                <th className="py-3 px-3.5">Peserta</th>
                <th className="py-3 px-3.5">Kuota</th>
                <th className="py-3 px-3.5">Nominal</th>
                <th className="py-3 px-3.5">Kanal</th>
                <th className="py-3 px-3.5 text-right">Status</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-[#E4E9DA]/80">
              {tripGoTransactions.length === 0 ? (
                <tr>
                  <td colSpan={7} className="py-8 text-center text-[#767676]">
                    Belum ada transaksi Escrow Trip Go tercatat.
                  </td>
                </tr>
              ) : (
                txPagination.paginatedItems.map((tx) => (
                <tr key={tx.id} className="hover:bg-[#F6F3EC]/60 transition-colors">
                  <td className="py-3 px-3.5 font-mono font-bold text-[#234B24]">
                    {tx.transaction_code}
                  </td>
                  <td className="py-3 px-3.5 font-semibold text-[#1B1F1A]">{tx.trip_title}</td>
                  <td className="py-3 px-3.5 font-medium text-[#1B1F1A]">
                    {tx.participant_name}
                  </td>
                  <td className="py-3 px-3.5 text-[#4A5248] tabular-nums">{tx.seats_booked} Orang</td>
                  <td className="py-3 px-3.5 font-mono font-bold text-[#1B1F1A] tabular-nums">
                    Rp {tx.amount_idr.toLocaleString('id-ID')}
                  </td>
                  <td className="py-3 px-3.5 font-mono text-[10px] text-[#767676]">
                    {tx.payment_channel}
                  </td>
                  <td className="py-3 px-3.5 text-right">
                    <span
                      className={`px-2.5 py-0.5 rounded-full text-[10px] font-bold ${
                        tx.status === 'BERHASIL'
                          ? 'bg-[#1E9E5A]/15 text-[#146C3A]'
                          : 'bg-[#B5892B]/15 text-[#8A6518]'
                      }`}
                    >
                      {tx.status}
                    </span>
                  </td>
                </tr>
              ))
              )}
            </tbody>
          </table>
          <TablePagination
            currentPage={txPagination.currentPage}
            pageSize={txPagination.pageSize}
            totalItems={txPagination.totalItems}
            totalPages={txPagination.totalPages}
            startIndex={txPagination.startIndex}
            endIndex={txPagination.endIndex}
            onPageChange={txPagination.setCurrentPage}
            onPageSizeChange={txPagination.setPageSize}
            itemLabel="transaksi Escrow"
          />
        </div>
      </section>
    </div>
  );
};
