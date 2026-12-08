# WISGO Web Admin & Portal Eksekutif Pariwisata

Portal administrasi berbasis **Vite + React + TypeScript + Tailwind CSS** untuk pengelolaan Ekosistem Wisata Pintar (**WISGO**):

1. **Manajemen Destinasi, Master Kategori/Fasilitas & Kesiapan Medan**: CRUD destinasi lengkap dengan Master Kategori & Master Fasilitas dinamis (multi-select), galeri multi-foto + pemilihan thumbnail utama, Highlight Lokasi Baru otomatis 14 hari, validasi koordinat & radius Check-In GPS, radius peta offline, info cuaca BMKG Nowcast & Open-Meteo, moderasi laporan penutupan destinasi, pemantauan ulasan wisatawan, dan Kamus Audio Minang.
2. **Trip Go, KYC Penyelenggara & Escrow**: Moderasi paket Trip Go (5 tab terstruktur), verifikasi e-KTP penyelenggara, E-Tiket, titik kumpul peta, dan pemantauan saldo Escrow khusus Trip Go.
3. **Challenge Lokasi Terdekat, Grading Bintang (1–5 ★) & Paspor Digital**: Pengelolaan misi Check-In GPS radius terdekat, Grading Kontributor berbasis bintang, Paspor Digital 10 Spot Minang, dan riwayat Jejak WISGO.
4. **Pusat Komando SOS & Kontak Darurat (Direct Call)**: Pengelolaan direktori kontak darurat & pengaduan hal negatif (sinkron menu Search SOS Mobile untuk panggilan langsung 1-ketuk), antrean sinyal darurat SOS GPS, dan Berita Wisata & Bencana.
5. **Sinkronisasi Otomatis**: Terhubung dengan API Go Gin (`/api/v1`) dengan persistensi `localStorage` otomatis saat server bekerja pada mode lokal.

## Menjalankan Aplikasi Web Admin
```bash
cd web-admin
npm install
npm run dev
# Terbuka di http://localhost:3000
```
