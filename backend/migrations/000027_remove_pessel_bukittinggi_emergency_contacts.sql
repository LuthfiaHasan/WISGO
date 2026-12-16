-- =============================================================================
-- MIGRATION: 000027_remove_pessel_bukittinggi_emergency_contacts.sql
-- DOMAIN: Spatial / Emergency Contacts Cleanup
-- Deskripsi: Menghapus kontak darurat BPBD Pesisir Selatan (emg-005) dan
--            Damkar Bukittinggi (emg-006) dari daftar kontak darurat aktif.
-- =============================================================================

DELETE FROM emergency_contacts
WHERE LOWER(id) IN ('emg-005', 'emg-006')
   OR phone_number IN ('085269380950', '085355157883');
