# Desain Perbaikan: UX Panel Penyelenggara Terverifikasi & Reuse e-KTP Open Trip

**Tanggal:** 2026-12-07  
**Status:** Menunggu Persetujuan  
**Ruang Lingkup:** `mobile/` (`open_trip_organizer_hub_sheet.dart`, `open_trip_create_sheet.dart`) + 1 guard kecil `backend/` (`community/postgres_repository.go`, `community/repository.go`)

---

## 1. Masalah yang Diselesaikan
1. Di `OpenTripOrganizerHubSheet`, stepper 5 langkah (*Data Diri -> Upload KTP -> Lisensi/Pengalaman -> Verifikasi Admin -> Atur & Kelola*) tetap tampil tercentang penuh setelah host memiliki trip yang disetujui Admin, sementara tombol di bawahnya masih bertuliskan *"Buat Open Trip & Ajukan Verifikasi"*. Hal ini membuat host ragu apakah trip baru tetap perlu verifikasi atau harus upload KTP ulang.
2. Di `OpenTripCreateSheet`, host yang sudah terverifikasi tetap dipaksa mengunggah ulang e-KTP di Langkah 2.
3. Di backend `UpsertOrganizerKYC`, saat host yang KYC-nya sudah `APPROVED` membuat Open Trip berikutnya, `kyc_status` ikut tertimpa balik ke `PENDING_ADMIN` meskipun `ktp_photo_url` lama dipertahankan.

---

## 2. Rancangan Perubahan

### A. Panel Penyelenggara (`open_trip_organizer_hub_sheet.dart`) — Opsi A
- **Host belum terverifikasi (`!hasApproved`):**
  - Tetap menampilkan kartu stepper 5 langkah dengan kondisi yang disederhanakan: `hasSubmitted = myTrips.isNotEmpty` (langkah 1–3 centang bila sudah mengajukan, langkah 4–5 belum).
  - Tombol CTA tetap **"Buat Open Trip & Ajukan Verifikasi"**.
- **Host sudah terverifikasi (`hasApproved`):**
  - Stepper 5 langkah **dihilangkan** dan diganti 1 kartu ringkas:
    - Badge: **`Penyelenggara Terverifikasi ✓`**
    - Subteks: *"Identitas & e-KTP Anda sudah tersimpan. Setiap Open Trip baru tetap ditinjau Admin sebelum tayang."*
  - Tombol CTA berubah menjadi **"Buat Open Trip Baru"**.
  - Meneruskan `isVerifiedOrganizer: hasApproved` saat membuka `OpenTripCreateSheet`.

### B. Form Buat Open Trip (`open_trip_create_sheet.dart`)
- Tambah parameter opsional `final bool isVerifiedOrganizer;` (default `false`).
- Saat `widget.isVerifiedOrganizer == true`:
  - Di `initState()`, set `_hasUploadedKtp = true` agar validasi Langkah 2 langsung terpenuhi tanpa wajib upload ulang.
  - Di Langkah 2 (*2. Upload KTP*), tampilkan kartu status hijau **"e-KTP Sudah Terverifikasi & Tersimpan"** dengan keterangan *"e-KTP dari verifikasi sebelumnya otomatis digunakan untuk Open Trip ini."*
  - Tombol di kartu tetap tersedia secara opsional sebagai **"Perbarui"** jika host memang ingin mengganti foto e-KTP.
  - Saat submit, jika host tidak memilih foto baru (`_ktpPhoto?.bytes == null`), langsung kirim `POST /api/v1/community/shared-trips` tanpa upload ulang.
  - Set `organizer.ktpStatus` & `ktpUploadStatus` mencerminkan status terverifikasi ketika `isVerifiedOrganizer == true` (tidak tertulis *"Menunggu Verifikasi Admin"* untuk KTP-nya).

### C. Guard Backend (`community/postgres_repository.go` & `community/repository.go`)
- Di `UpsertOrganizerKYC`:
  - Jika `open_trip_organizer_kyc.kyc_status` sudah `'APPROVED'`, pertahankan `'APPROVED'` (jangan turunkan kembali ke `'PENDING_ADMIN'`) saat host membuat trip berikutnya.
  - Trip baru di tabel `shared_trips` tetap dibuat dengan `verification_status = 'PENDING_ADMIN'` agar konten trip tetap ditinjau Admin sebelum tayang.

---

## 3. Rencana Verifikasi
- **Backend:** Unit test di `backend/internal/modules/community/` memastikan `UpsertOrganizerKYC` mempertahankan `KYCStatus == APPROVED` saat host terverifikasi membuat trip ke-2 (`go test ./internal/modules/community/...`).
- **Mobile:** Widget test di `mobile/test/features/trip_planner/`:
  1. Host belum terverifikasi -> stepper 5 langkah tampil & tombol *"Buat Open Trip & Ajukan Verifikasi"*.
  2. Host sudah terverifikasi (`hasApproved == true`) -> stepper 5 langkah **hilang**, muncul kartu ringkas *"Penyelenggara Terverifikasi ✓"* + keterangan peninjauan trip baru, tombol *"Buat Open Trip Baru"*.
  3. `OpenTripCreateSheet(isVerifiedOrganizer: true)` -> Langkah 2 menampilkan status e-KTP sudah terisi/tersimpan dan bisa langsung lanjut ke Langkah 3 tanpa upload ulang.
- `flutter analyze --no-pub lib/` + `flutter test` + `go test ./...` keluar dengan `exit code 0`.
