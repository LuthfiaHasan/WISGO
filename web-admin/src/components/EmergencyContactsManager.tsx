import React, { useEffect, useId, useMemo, useState } from 'react';
import { TablePagination, usePagination } from './ui/TablePagination';
import {
  AlertTriangle,
  CheckCircle2,
  Clock,
  Edit3,
  Flame,
  LifeBuoy,
  MapPin,
  MessageCircle,
  Phone,
  Plus,
  Search,
  ShieldCheck,
  Trash2,
} from 'lucide-react';
import { EmergencyAgencyType, EmergencyContact } from '../types/contract';
import { EMERGENCY_AGENCY_TYPES, SUMBAR_REGENCIES } from '../data/mockDestinations';
import { EmergencyContactsRepo } from '../services/dbRepository';
import {
  deleteEmergencyContact,
  fetchEmergencyContacts,
  saveEmergencyContact,
} from '../services/api';
import { sanitizeMultilineText, sanitizePlainText } from '../utils/inputSecurity';
import { SearchableSelect } from './ui/SearchableSelect';
import { ModalShell } from './ui/ModalShell';
import { wisgoConfirm } from './ui/WisgoDialogHost';

interface EmergencyContactsManagerProps {
  showToast?: (message: string, type?: 'success' | 'info' | 'warning' | 'error') => void;
}

export const EmergencyContactsManager: React.FC<EmergencyContactsManagerProps> = ({
  showToast,
}) => {
  const [contacts, setContacts] = useState<EmergencyContact[]>(() =>
    EmergencyContactsRepo.getAll()
  );
  const [searchQuery, setSearchQuery] = useState('');
  const [agencyFilter, setAgencyFilter] = useState<string>('all');
  const [regencyFilter, setRegencyFilter] = useState<string>('all');
  const [showMissingRegions, setShowMissingRegions] = useState(false);

  const all19Regencies = useMemo(
    () => SUMBAR_REGENCIES.filter((r) => r !== 'Semua Kab/Kota'),
    []
  );

  const coverageSummary = useMemo(() => {
    const activeContacts = contacts.filter((c) => c.is_active);
    const normalizeRegion = (raw: string) =>
      raw
        .toLowerCase()
        .replace(/^kab\.?\s+|^kabupaten\s+|^kota\s+/i, '')
        .trim();

    const provinceWideCount = activeContacts.filter((c) =>
      c.city_regency.toLowerCase().includes('provinsi') ||
      c.city_regency.toLowerCase().includes('sumatera barat')
    ).length;

    const covered: string[] = [];
    const missing: string[] = [];

    for (const reg of all19Regencies) {
      const targetFull = reg.toLowerCase();
      const targetCore = normalizeRegion(reg);
      const hasContact = activeContacts.some((c) => {
        const cityLow = c.city_regency.toLowerCase();
        const cityCore = normalizeRegion(c.city_regency);
        return cityLow === targetFull || (targetCore.length > 0 && cityCore === targetCore);
      });
      if (hasContact) covered.push(reg);
      else missing.push(reg);
    }

    return {
      total: all19Regencies.length,
      covered,
      missing,
      provinceWideCount,
    };
  }, [contacts, all19Regencies]);

  useEffect(() => {
    let active = true;
    void fetchEmergencyContacts().then((res) => {
      if (active) setContacts(res.contacts);
    });
    return () => {
      active = false;
    };
  }, []);

  const [isModalOpen, setIsModalOpen] = useState(false);
  const [editingContact, setEditingContact] = useState<EmergencyContact | null>(null);
  const [formAgencyName, setFormAgencyName] = useState('');
  const [formAgencyType, setFormAgencyType] = useState<EmergencyAgencyType>('BPBD');
  const [formPhone, setFormPhone] = useState('');
  const [formWhatsapp, setFormWhatsapp] = useState('');
  const [formRegency, setFormRegency] = useState('Provinsi Sumatera Barat');
  const [formAddress, setFormAddress] = useState('');
  const [formDescription, setFormDescription] = useState('');
  const [formIs24Hours, setFormIs24Hours] = useState(true);
  const [formIsActive, setFormIsActive] = useState(true);
  const [isSaving, setIsSaving] = useState(false);

  const searchInputId = useId();

  const filteredContacts = contacts.filter((c) => {
    const q = searchQuery.trim().toLowerCase();
    const matchesSearch =
      !q ||
      c.agency_name.toLowerCase().includes(q) ||
      c.phone_number.toLowerCase().includes(q) ||
      c.city_regency.toLowerCase().includes(q) ||
      (c.description || '').toLowerCase().includes(q);
    const matchesType = agencyFilter === 'all' || c.agency_type === agencyFilter;
    const matchesReg =
      regencyFilter === 'all' ||
      c.city_regency.trim().toLowerCase() === regencyFilter.trim().toLowerCase();
    return matchesSearch && matchesType && matchesReg;
  });

  const contactsPagination = usePagination(filteredContacts, 9);

  const handleOpenCreate = (prefillRegency = 'Provinsi Sumatera Barat') => {
    setEditingContact(null);
    setFormAgencyName('');
    setFormAgencyType('BPBD');
    setFormPhone('');
    setFormWhatsapp('');
    setFormRegency(prefillRegency);
    setFormAddress('');
    setFormDescription('');
    setFormIs24Hours(true);
    setFormIsActive(true);
    setIsModalOpen(true);
  };

  const handleOpenEdit = (contact: EmergencyContact) => {
    setEditingContact(contact);
    setFormAgencyName(contact.agency_name);
    setFormAgencyType(contact.agency_type);
    setFormPhone(contact.phone_number);
    setFormWhatsapp(contact.whatsapp_number || '');
    setFormRegency(contact.city_regency);
    setFormAddress(contact.address || '');
    setFormDescription(contact.description || '');
    setFormIs24Hours(contact.is_24_hours);
    setFormIsActive(contact.is_active);
    setIsModalOpen(true);
  };

  const handleSave = async (e: React.FormEvent) => {
    e.preventDefault();
    if (isSaving) return;
    const cleanAgencyName = sanitizePlainText(formAgencyName, 140);
    const cleanPhone = sanitizePlainText(formPhone, 40);
    if (!cleanAgencyName || !cleanPhone) {
      showToast?.('Nama instansi dan nomor darurat wajib diisi.', 'warning');
      return;
    }

    setIsSaving(true);
    try {
      const res = await saveEmergencyContact({
        id: editingContact ? editingContact.id : `emg-${Date.now().toString(36)}`,
        agency_name: cleanAgencyName,
        agency_type: formAgencyType,
        phone_number: cleanPhone,
        whatsapp_number: sanitizePlainText(formWhatsapp, 40) || null,
        city_regency: sanitizePlainText(formRegency, 100) || 'Provinsi Sumatera Barat',
        address: sanitizePlainText(formAddress, 240) || undefined,
        description: sanitizeMultilineText(formDescription, 600) || undefined,
        is_24_hours: formIs24Hours,
        is_active: formIsActive,
        latitude: editingContact?.latitude ?? -0.9471,
        longitude: editingContact?.longitude ?? 100.3543,
        created_by_admin_id: 'usr-admin-01',
      });
      if (!res.syncedRemote) {
        showToast?.(
          res.errorMessage || 'Gagal menyimpan kontak darurat ke server.',
          'error'
        );
        return;
      }
      setContacts(res.contacts);
      setIsModalOpen(false);
      showToast?.(
        editingContact
          ? 'Kontak darurat diperbarui di server.'
          : 'Kontak darurat baru ditambahkan ke server.',
        'success'
      );
    } finally {
      setIsSaving(false);
    }
  };

  const handleDelete = async (contact: EmergencyContact) => {
    const confirmed = await wisgoConfirm({
      title: 'Hapus Kontak Darurat',
      message: `Hapus kontak darurat "${contact.agency_name}" dari direktori layanan darurat WISGO?`,
      confirmLabel: 'Ya, Hapus',
      tone: 'danger',
    });
    if (!confirmed) return;
    const res = await deleteEmergencyContact(contact.id);
    if (!res.syncedRemote) {
      showToast?.(
        res.errorMessage || 'Gagal menghapus kontak darurat di server.',
        'error'
      );
      return;
    }
    setContacts(res.contacts);
    showToast?.(`Kontak "${contact.agency_name}" dihapus permanen dari server.`, 'info');
  };

  const handleToggleActive = async (contact: EmergencyContact) => {
    const nextActive = !contact.is_active;
    const res = await saveEmergencyContact({ ...contact, is_active: nextActive });
    if (!res.syncedRemote) {
      showToast?.(
        res.errorMessage || 'Gagal mengubah status aktif kontak darurat di server.',
        'error'
      );
      return;
    }
    setContacts(res.contacts);
    showToast?.(
      `Kontak ${contact.agency_name} ${nextActive ? 'diaktifkan' : 'dinonaktifkan'} di server.`,
      'info'
    );
  };

  const getAgencyMeta = (type: EmergencyAgencyType) => {
    switch (type) {
      case 'BPBD':
        return { bg: 'bg-amber-100 text-amber-900 border-amber-300', icon: AlertTriangle };
      case 'PMI':
      case 'Medis':
        return { bg: 'bg-emerald-100 text-emerald-900 border-emerald-300', icon: CheckCircle2 };
      case 'Damkar':
        return { bg: 'bg-red-100 text-red-900 border-red-300', icon: Flame };
      case 'Kepolisian':
        return { bg: 'bg-blue-100 text-blue-900 border-blue-300', icon: ShieldCheck };
      case 'Satpol PP / Pengaduan':
        return { bg: 'bg-purple-100 text-purple-900 border-purple-300', icon: ShieldCheck };
      case 'Basarnas':
      default:
        return { bg: 'bg-[#F26B4B]/15 text-[#D95637] border-[#F26B4B]/40', icon: LifeBuoy };
    }
  };

  return (
    <div className="space-y-5">
      <div className="bg-white rounded-2xl p-5 border border-[#234B24]/10 shadow-[0_2px_12px_rgba(35,75,36,0.04)] space-y-4">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
          <div>
            <h3 className="text-base font-extrabold text-[#1B1F1A] flex items-center gap-2">
              <Phone className="w-5 h-5 text-[#234B24]" aria-hidden="true" />
              <span className="tabular-nums">
                Direktori Kontak Darurat &amp; Pengaduan ({contacts.length} Instansi)
              </span>
            </h3>
            <p className="text-xs text-[#4A5248] mt-0.5">
              Tampil pada menu Pencarian SOS. Saat ditekan wisatawan, langsung menelepon instansi berwenang (Direct Call) tanpa antrean tiket Admin.
            </p>
          </div>

          <button
            type="button"
            onClick={() => handleOpenCreate()}
            className="min-h-[40px] px-4 py-2 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-[#F6F3EC] text-xs font-bold inline-flex items-center gap-1.5 shrink-0 shadow-xs transition-colors"
          >
            <Plus className="w-4 h-4 text-[#F26B4B]" aria-hidden="true" />
            <span>Tambah Kontak Darurat</span>
          </button>
        </div>

        {/* Indikator Cakupan Pencarian SOS per Kota/Kabupaten (19 Kab/Kota Sumbar) */}
        <div className="p-3.5 rounded-2xl bg-[#FAF8F3] border border-[#CFD8BE] space-y-2.5">
          <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2 text-xs">
            <div className="flex items-center gap-2 flex-wrap">
              <MapPin className="w-4 h-4 text-[#234B24] shrink-0" aria-hidden="true" />
              <span className="font-extrabold text-[#1B1F1A]">
                Cakupan Pencarian SOS Wilayah:
              </span>
              <span
                className={`tabular-nums px-2.5 py-0.5 rounded-full text-[11px] font-extrabold ${
                  coverageSummary.missing.length === 0
                    ? 'bg-[#1E9E5A]/15 text-[#166534]'
                    : 'bg-amber-100 text-amber-800'
                }`}
              >
                {coverageSummary.covered.length} / {coverageSummary.total} Kab/Kota terisi
              </span>
              {coverageSummary.provinceWideCount > 0 && (
                <span className="px-2.5 py-0.5 rounded-full text-[11px] font-bold bg-white border border-[#CFD8BE] text-[#234B24]">
                  +{coverageSummary.provinceWideCount} Kontak Tingkat Provinsi
                </span>
              )}
            </div>

            {coverageSummary.missing.length > 0 && (
              <button
                type="button"
                onClick={() => setShowMissingRegions((prev) => !prev)}
                className="text-[11px] font-extrabold text-[#234B24] hover:underline self-start sm:self-auto"
              >
                {showMissingRegions
                  ? 'Sembunyikan daftar belum terisi'
                  : `Lihat ${coverageSummary.missing.length} Kab/Kota belum terisi`}
              </button>
            )}
          </div>

          <div className="h-2 w-full rounded-full bg-white border border-[#CFD8BE] overflow-hidden">
            <div
              className="h-full rounded-full bg-[#234B24] transition-[width] duration-300"
              style={{
                width: `${Math.round(
                  (coverageSummary.covered.length / Math.max(1, coverageSummary.total)) * 100
                )}%`,
              }}
            />
          </div>

          {showMissingRegions && coverageSummary.missing.length > 0 && (
            <div className="pt-1 space-y-1.5">
              <p className="text-[11px] text-[#4A5248]">
                Klik nama daerah di bawah untuk langsung menambah kontak darurat wilayah tersebut:
              </p>
              <div className="flex flex-wrap gap-1.5">
                {coverageSummary.missing.map((reg) => (
                  <button
                    key={reg}
                    type="button"
                    onClick={() => handleOpenCreate(reg)}
                    className="px-2.5 py-1 rounded-lg bg-white hover:bg-[#234B24] hover:text-white border border-[#CFD8BE] text-[11px] font-bold text-[#234B24] inline-flex items-center gap-1 transition"
                  >
                    <Plus className="w-3 h-3" />
                    <span>{reg}</span>
                  </button>
                ))}
              </div>
            </div>
          )}
        </div>

        <div className="pt-3 border-t border-[#234B24]/10 flex flex-col md:flex-row gap-3">
          <div className="relative flex-1">
            <label htmlFor={searchInputId} className="sr-only">
              Cari kontak darurat atau layanan pengaduan
            </label>
            <Search className="w-4 h-4 absolute left-3.5 top-1/2 -translate-y-1/2 text-[#767676]" />
            <input
              id={searchInputId}
              type="search"
              value={searchQuery}
              onChange={(e) => setSearchQuery(e.target.value)}
              placeholder="Cari Polisi, Satpol PP, BPBD, PMI, Damkar, layanan pengaduan, wilayah, atau nomor..."
              className="w-full min-h-[40px] pl-10 pr-4 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs"
            />
          </div>
          <select
            value={agencyFilter}
            onChange={(e) => setAgencyFilter(e.target.value)}
            className="min-h-[40px] px-3 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold"
          >
            <option value="all">Semua Instansi</option>
            {EMERGENCY_AGENCY_TYPES.map((t) => (
              <option key={t} value={t}>
                {t}
              </option>
            ))}
          </select>
          <SearchableSelect
            ariaLabel="Filter wilayah kontak darurat"
            value={regencyFilter}
            onChange={(val) => setRegencyFilter(val)}
            searchPlaceholder="Cari kab/kota atau provinsi…"
            emptyText="Wilayah tidak ditemukan."
            align="right"
            className="w-full md:w-56"
            buttonClassName="min-h-[40px] px-3 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] hover:border-[#234B24]/40 text-xs font-bold text-[#1B1F1A]"
            options={[
              { value: 'all', label: 'Semua Wilayah' },
              { value: 'Provinsi Sumatera Barat', label: 'Provinsi Sumatera Barat' },
              ...SUMBAR_REGENCIES.slice(1).map((r) => ({ value: r, label: r })),
            ]}
          />
        </div>
      </div>

      <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-4">
        {contactsPagination.paginatedItems.map((contact) => {
          const meta = getAgencyMeta(contact.agency_type);
          const IconComp = meta.icon;
          const cleanTel = contact.phone_number.replace(/[^\d+]/g, '');

          return (
            <article
              key={contact.id}
              className={`group relative overflow-hidden rounded-2xl bg-white border shadow-[0_2px_10px_rgba(35,75,36,0.03)] wisgo-card-interactive flex flex-col justify-between ${
                contact.is_active
                  ? 'border-[#234B24]/10'
                  : 'border-[#CFD8BE] opacity-65'
              }`}
            >
              <div
                className={`h-1 w-full ${
                  contact.is_active
                    ? 'bg-gradient-to-r from-[#234B24] to-[#1E9E5A]'
                    : 'bg-[#CFD8BE]'
                }`}
                aria-hidden="true"
              />
              <div className="p-5 flex flex-col justify-between flex-1 space-y-3.5">
                <div>
                  <div className="flex items-center justify-between gap-2">
                    <span
                      className={`px-2.5 py-0.5 rounded-full text-[10px] font-bold border inline-flex items-center gap-1 ${meta.bg}`}
                    >
                      <IconComp className="w-3 h-3" /> {contact.agency_type}
                    </span>
                    <div className="flex items-center gap-1.5">
                      {contact.is_24_hours && (
                        <span className="px-2 py-0.5 rounded-full bg-[#E4F7EC] text-[#146C3A] text-[10px] font-bold inline-flex items-center gap-1">
                          <Clock className="w-3 h-3" /> 24 Jam
                        </span>
                      )}
                      <button
                        type="button"
                        onClick={() => handleToggleActive(contact)}
                        className={`px-2 py-0.5 rounded-full text-[10px] font-bold transition-colors ${
                          contact.is_active
                            ? 'bg-[#1E9E5A]/15 text-[#146C3A] hover:bg-[#1E9E5A]/25'
                            : 'bg-[#F6F3EC] text-[#767676] hover:bg-[#E4E9DA]'
                        }`}
                      >
                        {contact.is_active ? 'Aktif' : 'Nonaktif'}
                      </button>
                    </div>
                  </div>

                  <h4 className="text-[15px] font-extrabold text-[#1B1F1A] mt-3 tracking-tight group-hover:text-[#234B24] transition-colors">
                    {contact.agency_name}
                  </h4>

                  <div className="mt-2.5 flex items-center justify-between gap-2 p-2.5 rounded-xl bg-[#F6F3EC]/85 border border-[#CFD8BE]/80">
                    <span className="font-mono text-sm font-extrabold text-[#234B24] truncate tabular-nums">
                      {contact.phone_number}
                    </span>
                    <div className="flex items-center gap-1.5 shrink-0">
                      {contact.whatsapp_number && (
                        <a
                          href={`https://wa.me/${contact.whatsapp_number.replace(/[^\d]/g, '')}`}
                          target="_blank"
                          rel="noopener noreferrer"
                          title={`WhatsApp ${contact.whatsapp_number}`}
                          className="px-2.5 py-1 rounded-lg bg-[#1E9E5A] hover:bg-[#146C3A] text-white text-[11px] font-bold inline-flex items-center gap-1 transition-colors"
                        >
                          <MessageCircle className="w-3 h-3" /> WA
                        </a>
                      )}
                      <a
                        href={`tel:${cleanTel}`}
                        className="px-2.5 py-1 rounded-lg bg-[#234B24] hover:bg-[#193D22] text-white text-[11px] font-bold inline-flex items-center gap-1 transition-colors"
                      >
                        <Phone className="w-3 h-3" /> Panggil
                      </a>
                    </div>
                  </div>

                  <div className="mt-3 text-xs text-[#4A5248] space-y-1">
                    <div className="flex items-center gap-1.5 font-bold text-[#1B1F1A]">
                      <MapPin className="w-3.5 h-3.5 text-[#F26B4B] shrink-0" />
                      <span>{contact.city_regency}</span>
                    </div>
                    {contact.address && <p className="text-[11px] text-[#767676] leading-relaxed">{contact.address}</p>}
                    {contact.description && (
                      <p className="text-[11px] italic text-[#4A5248]">{contact.description}</p>
                    )}
                  </div>
                </div>

                <div className="pt-3 border-t border-[#234B24]/10 flex items-center justify-end gap-2">
                  <button
                    type="button"
                    onClick={() => handleOpenEdit(contact)}
                    className="px-3 py-1.5 rounded-xl bg-white hover:bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold text-[#234B24] inline-flex items-center gap-1.5 transition-colors"
                  >
                    <Edit3 className="w-3.5 h-3.5" /> Ubah
                  </button>
                  <button
                    type="button"
                    onClick={() => handleDelete(contact)}
                    className="px-3 py-1.5 rounded-xl bg-[#F26B4B]/10 hover:bg-[#F26B4B]/20 text-[#D95637] text-xs font-bold inline-flex items-center gap-1.5 transition-colors"
                  >
                    <Trash2 className="w-3.5 h-3.5" /> Hapus
                  </button>
                </div>
              </div>
            </article>
          );
        })}
      </div>

      {filteredContacts.length > 0 && (
        <div className="bg-white rounded-2xl border border-[#234B24]/10 overflow-hidden shadow-sm">
          <TablePagination
            currentPage={contactsPagination.currentPage}
            pageSize={contactsPagination.pageSize}
            totalItems={contactsPagination.totalItems}
            totalPages={contactsPagination.totalPages}
            startIndex={contactsPagination.startIndex}
            endIndex={contactsPagination.endIndex}
            onPageChange={contactsPagination.setCurrentPage}
            onPageSizeChange={contactsPagination.setPageSize}
            itemLabel="kontak darurat"
            pageSizeOptions={[6, 9, 18, 36]}
            className="border-t-0"
          />
        </div>
      )}

      <ModalShell
        isOpen={isModalOpen}
        onClose={() => setIsModalOpen(false)}
        title={editingContact ? 'Ubah Kontak Darurat' : 'Tambah Kontak Darurat Resmi'}
        subtitle="Kontak ini akan tersinkron langsung ke Direktori Direct Call SOS di aplikasi mobile WISGO."
        maxWidthClass="max-w-lg"
        footer={
          <div className="flex justify-end gap-2 w-full">
            <button
              type="button"
              onClick={() => setIsModalOpen(false)}
              className="px-4 py-2 rounded-xl text-xs font-bold text-[#4A5248] hover:bg-[#F6F3EC] transition"
            >
              Batal
            </button>
            <button
              type="submit"
              form="emergency-contact-form"
              disabled={isSaving}
              className="px-5 py-2 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] disabled:opacity-60 text-white text-xs font-bold transition"
            >
              {isSaving ? 'Menyimpan...' : 'Simpan Kontak'}
            </button>
          </div>
        }
      >
        <form id="emergency-contact-form" onSubmit={handleSave} className="space-y-3 text-xs">
          <div>
            <label className="block font-bold mb-1 text-[#1B1F1A]">Nama Instansi / Posko *</label>
            <input
              type="text"
              required
              value={formAgencyName}
              onChange={(e) => setFormAgencyName(e.target.value)}
              placeholder="Contoh: BPBD Provinsi Sumatera Barat"
              className="w-full px-3.5 py-2.5 rounded-xl bg-white border border-[#CFD8BE] font-semibold"
            />
          </div>
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
            <div>
              <label className="block font-bold mb-1 text-[#1B1F1A]">Nomor Telepon *</label>
              <input
                type="text"
                required
                value={formPhone}
                onChange={(e) => setFormPhone(e.target.value)}
                placeholder="(0751) 890721"
                className="w-full px-3.5 py-2.5 rounded-xl bg-white border border-[#CFD8BE] font-mono font-bold"
              />
            </div>
            <div>
              <label className="block font-bold mb-1 text-[#1B1F1A]">Jenis Instansi *</label>
              <select
                value={formAgencyType}
                onChange={(e) => setFormAgencyType(e.target.value as EmergencyAgencyType)}
                className="w-full px-3.5 py-2.5 rounded-xl bg-white border border-[#CFD8BE] font-bold"
              >
                {EMERGENCY_AGENCY_TYPES.map((t) => (
                  <option key={t} value={t}>
                    {t}
                  </option>
                ))}
              </select>
            </div>
          </div>
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
            <div>
              <label className="block font-bold mb-1 text-[#1B1F1A]">WhatsApp (Opsional)</label>
              <input
                type="text"
                value={formWhatsapp}
                onChange={(e) => setFormWhatsapp(e.target.value)}
                placeholder="628116606113"
                className="w-full px-3.5 py-2.5 rounded-xl bg-white border border-[#CFD8BE] font-mono"
              />
            </div>
            <div>
              <label className="block font-bold mb-1 text-[#1B1F1A]">Wilayah *</label>
              <SearchableSelect
                ariaLabel="Pilih wilayah kontak darurat"
                value={formRegency}
                onChange={(val) => setFormRegency(val)}
                searchPlaceholder="Cari kab/kota atau provinsi…"
                emptyText="Wilayah tidak ditemukan."
                className="w-full"
                buttonClassName="w-full px-3.5 py-2.5 rounded-xl bg-white border border-[#CFD8BE] hover:border-[#234B24]/40 text-xs font-bold text-[#1B1F1A]"
                options={[
                  { value: 'Provinsi Sumatera Barat', label: 'Provinsi Sumatera Barat' },
                  ...SUMBAR_REGENCIES.slice(1).map((r) => ({ value: r, label: r })),
                ]}
              />
            </div>
          </div>
          <div>
            <label className="block font-bold mb-1 text-[#1B1F1A]">Alamat Posko</label>
            <input
              type="text"
              value={formAddress}
              onChange={(e) => setFormAddress(e.target.value)}
              placeholder="Jl. Jend. Sudirman No. 47, Padang"
              className="w-full px-3.5 py-2.5 rounded-xl bg-white border border-[#CFD8BE]"
            />
          </div>
          <div>
            <label className="block font-bold mb-1 text-[#1B1F1A]">Deskripsi Layanan</label>
            <textarea
              rows={2}
              value={formDescription}
              onChange={(e) => setFormDescription(e.target.value)}
              placeholder="Ringkasan cakupan respon cepat atau layanan pengaduan…"
              className="w-full p-3 rounded-xl bg-white border border-[#CFD8BE]"
            />
          </div>
          <div className="flex items-center gap-5 pt-1">
            <label className="flex items-center gap-2 font-bold cursor-pointer text-[#1B1F1A]">
              <input
                type="checkbox"
                checked={formIs24Hours}
                onChange={(e) => setFormIs24Hours(e.target.checked)}
              />
              <span>Siaga 24 Jam</span>
            </label>
            <label className="flex items-center gap-2 font-bold cursor-pointer text-[#1B1F1A]">
              <input
                type="checkbox"
                checked={formIsActive}
                onChange={(e) => setFormIsActive(e.target.checked)}
              />
              <span>Aktif Tampil</span>
            </label>
          </div>
        </form>
      </ModalShell>
    </div>
  );
};
