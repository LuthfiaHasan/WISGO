# 📋 PANDUAN FOKUS KERJA & LIVING CONTRACT — BE-2
# Ekosistem Wisata Pintar Sumatera Barat (Rancak.in)

> **Status Dokumen**: *Living Document* (Dapat diperbarui sewaktu-waktu mengikuti kesepakatan integrasi tim).
> **Terakhir Diperbarui**: 2026-11-30
> **Pemegang Peran**: **BE-2 (Backend 2 — Grup, Mitra, Escrow & Gamifikasi)**
> **Branch Git**: `Backend-2`  
> **Direktori Kerja Utama**: [`backend/internal/modules/`](file:///D:/WISGO/backend/internal/modules/) (Clean Architecture Vertical Slices)  
> **Stack Teknologi**: Go 1.22+ (Gin Web Framework v1.10.0) + PostgreSQL

---

## 01. Batasan Tanggung Jawab (Zero Merge Conflict)

Untuk menjaga prinsip zero merge conflict dan konsistensi arsitektur sistem:
- **Arsitektur Modul Terpadu**: Seluruh modul backend kini terstandarisasi di folder [`backend/internal/modules/`](file:///D:/WISGO/backend/internal/modules/), [`backend/internal/common/`](file:///D:/WISGO/backend/internal/common/), [`backend/internal/middleware/`](file:///D:/WISGO/backend/internal/middleware/) dengan arsitektur 3-Layer (DTO, Repository, Service, Handler) dan test suite lengkap.
- **Area Eksklusif BE-2**: Modul `auth`, `partner`, `itinerary`, `group`, `booking_escrow`, `community`, `gamification`, `analytics`, `reviews`.
- **Modul Domain BE-1 (Direfaktor & Teruji)**: Modul `destination`, `scenes360`, `spatial`, `pungli`, `culture_ranking`, `system_core`.
- **Area Bersama (Terpusat)**: 
  - [`backend/cmd/api/main.go`](file:///D:/WISGO/backend/cmd/api/main.go) (Registrasi route terpadu v1 Gin)
  - [`backend/internal/models/models.go`](file:///D:/WISGO/backend/internal/models/models.go) (Entitas domain backend)
  - [`backend/internal/database/db.go`](file:///D:/WISGO/backend/internal/database/db.go) (Pool koneksi PostgreSQL)
- **Status Legacy Code**: Folder `backend/internal/be1_core/` dan `backend/internal/be2_group/` telah sepenuhnya dihapus dan dimigrasi secara aman tanpa regresi.

---

## 02. Log Perubahan Fitur & Sinkronisasi Tim (Change Log)

*Tabel ini wajib diperbarui setiap kali ada penyesuaian request endpoint atau payload dari rekan tim (FE-2, FS-1, atau BE-1).*

| Tanggal | Fitur / Endpoint Terdampak | Rekan Terkait | Ringkasan Perubahan & Alasan | Status |
| :--- | :--- | :--- | :--- | :--- |
| 2026-11-13 | Inisialisasi Kontrak 24 Endpoint | Tim 5 Dev | Pemetaan awal sesuai PRD v1.0 & API Contract | **Aktif** |
| 2026-11-13 | Penyelesaian Sprint Minggu 3 (Escrow & WA Bot) | BE-2 | Integrasi Escrow state machine, Bot WA 1/0, Split-bill, & Group Radar (18 Unit Tests PASS) | **Selesai 100%** |
| 2026-11-13 | Penyelesaian Sprint Minggu 4 & Finalisasi Kontrak 24 Endpoint | BE-2 | Integrasi Paspor Digital Minang (Haversine Anti-Fake GPS <= 200m), Sertifikat Gubernur Sumbar & Analitik Dispar 19 Kab/Kota (22 Unit Tests PASS) | **Selesai 100% (Final)** |
| 2026-11-13 | Refactoring Clean Architecture & Gin Framework (BE-2) | BE-2 | Refactoring menyeluruh modul BE-2 ke Gin Framework v1.10.0 dengan 3-Layer Architecture (DTO, Repo, Service, Handler) terbagi dalam 8 modul vertikal terisolasi. 52 Unit Tests PASS 100%. | **Selesai 100% (Production-Ready)** |
| 2026-11-15 | Refactoring Menyeluruh Modul BE-1 ke Clean 3-Layer Gin (Tahap 1 - 8) | BE-1 & BE-2 | Eksekusi bertahap migrasi BE-1: Tahap 1 (Security/JWT/Rate-Limiter/Cache ETag), Tahap 2 (`destination`), Tahap 3 (`scenes360`), Tahap 4 (`spatial`/Shunlu/Hazard/SOS), Tahap 5 (`pungli`), Tahap 6 (`culture_ranking`/Gaode/Kato Nan Ampek), Tahap 7 (`system_core`/Benchmark SLA/Catalog), Tahap 8 (Pembersihan legacy `be1_core/` & migrasi DDL). 100% Unit Tests PASS di seluruh package (`go test ./...`) dan `go build ./...` Exit Code 0. | **Selesai 100% (Production-Ready)** |
| 2026-11-15 | Audit Menyeluruh Fitur Backend & Sinkronisasi Kontrak API Lengkap | Tim BE & FE | Pengujian komprehensif end-to-end seluruh 48 endpoint BE-1 dan BE-2. Menemukan dan menuntaskan 17 potensi ketidaksesuaian/bug (route alias kontrak, anti-fake GPS validator bug pada equator 0.0, perbaikan ID mapping, dan implementasi endpoint hilang seperti /nearby & /optimize-tsp). Seluruh unit test PASS 100% (0 errors). | **Selesai 100% (Verified)** |
| 2026-11-16 | Sentralisasi Database ke Supabase PostgreSQL + PostGIS Cloud & Strict Guard | Tim 5 Dev | Migrasi penuh seluruh 27 tabel BE-1 & BE-2 ke Supabase PostgreSQL Cloud terpusat (Singapore ap-southeast-1 Pooler). Implementasi PostgreSQL Repository Layer untuk seluruh modul BE-2 (`auth`, `booking_escrow`, `partner`, `itinerary`, `group`, `community`, `gamification`) dan modul utama BE-1 (`destination`). Menambahkan `DatabaseGuardMiddleware` strictly offline handler (HTTP 503 jika koneksi terputus, no phantom mock). `go build ./...` Exit Code 0 & 100% PASS Unit Test. | **Selesai 100% (Production-Ready)** |
| 2026-11-18 | Fondasi Auth WhatsApp OTP, In-Memory Session, & Profile Reactivity | BE-2 & FE-2 | Implementasi multi-agent teamwork fondasi autentikasi: (1) Backend Go normalisasi nomor Indonesia E.164 (`628...`), cryptographic random 4-digit OTP dengan TTL 300s & anti-replay, visual console banner `[AUTH OTP]`, bypass whitelist QA (`1234` & `2486`); (2) Flutter in-memory zero-dependency session (`ApiConfig.authNotifier` & `UserProfile`); (3) Integrasi UI `LoginScreen` & `OtpVerificationScreen` tap-to-autofill banner; (4) Surgical wrap reaktif di `SavedPlacesScreen._buildProfileView()` (Guest Mode vs Mode Terverifikasi tanpa reload). 100% PASS Unit & Widget Tests di backend dan mobile. | **Selesai 100% (Production-Ready)** |
| 2026-11-21 | Penerapan Skema DBML v2 Baru (Safe Evolutionary Migration) ke Supabase Cloud | BE-1 & BE-2 | Sukses menerapkan migrasi `000003_v2_new_schema.sql` ke Supabase Cloud: (1) Master `categories` terpusat (22 core categories seeded across 5 modules); (2) Ulasan terverifikasi GPS `destination_reviews` dengan integritas `stemp_visit_id`; (3) Sistem misi gamifikasi dinamis `challenges` & `challenge_destinations` & `user_challenge_rewards`; (4) Tabel offline `offline_bundles`, `api_telemetry_logs`, `emergency_contacts`, `notifikasi`, `visit_point`, `open_trips`, `new_tour`, `aturan_destinasi`, `indikator_medan`; (5) Backward-compatible penuh, 0 broken code di Go (100% PASS Unit Tests) dan 0 breaking changes untuk Frontend. Total 42 tabel terverifikasi di Supabase. | **Selesai 100% (Live on Supabase)** |
| 2026-11-21 | Eksekusi Fase 2: Migrasi Kueri Repositori Backend Go ke Tabel Baru v2 | BE-2 | Sukses mengalihkan kueri repositori backend Go ke tabel-tabel baru v2 di Supabase: (1) `community`: kueri dialihkan dari `community_places` ke `new_tour` (dengan JOIN `categories`) & `shared_trips` ke `open_trips`; (2) `gamification`: kueri dialihkan dari `digital_passports` ke `stemp_visit`; (3) `destination`: relasi dialihkan dari `medan_indicators` ke `indikator_medan` & `local_tips` ke `aturan_destinasi` (dengan JOIN `categories`); (4) Seeder destinasi menyinkronkan kedua versi tabel. Seluruh 22/22 unit tests PASS 100% dan `go build ./...` Exit Code 0. | **Selesai 100% (Production-Ready)** |
| 2026-11-21 | Eksekusi Fase 3: Contract & Cleanup Tabel Legacy di Supabase Cloud | BE-1 & BE-2 | Sukses mengeksekusi migrasi `000004_v2_contract_cleanup.sql` di Supabase Cloud: Menghapus 7 tabel legacy (`medan_indicators`, `local_tips`, `shunlu_pois`, `digital_passports`, `community_places`, `shared_trips`, `scenic_micro_maps`) secara bersih (CASCADE). Skema Supabase kini ramping, terstruktur rapi dengan 35 tabel aktif (26 tabel DBML baru + tabel relasi + klaster rombongan & escrow BE-2). Seluruh unit tests 100% PASS dan `go build ./...` Exit Code 0. | **Selesai 100% (Production-Clean)** |
| 2026-11-21 | Penyesuaian Scope Proyek: Penghapusan Klaster Rombongan & Escrow (Presisi 26 Tabel DBML) | Tim 5 Dev | Sesuai kesepakatan tim, Klaster Rombongan (`group_rooms`, `group_members`, `group_votes`), Itinerary (`itineraries`, `itinerary_items`), dan Escrow & Mitra (`partners`, `booking_escrows`) resmi ditiadakan dari scope proyek. Tabel di-drop dari Supabase dan rutenya dinonaktifkan di API. Database Supabase kini 100% presisi menyisakan 26 tabel murni DBML (+1 tabel sistem PostGIS). `go build ./...` Exit Code 0 & 100% PASS Unit Tests. | **Selesai 100% (Aligned 26 Tables)** |
| 2026-11-21 | Penggabungan (Merge) origin/dev ke Backend-2 & Penyelarasan Penuh ERD v2 | Tim 5 Dev | Berhasil menggabungkan branch `origin/dev` ke `Backend-2` (Commit `348e05b`). Menyelesaikan seluruh 8 titik merge conflict: (1) `auth` (DTO, Handler, Service dengan variadic options, support role tourist/vendor, dev bypass QA & anti-replay); (2) `destination` (resilient query indikator_medan & aturan_destinasi v2 dengan fallback); (3) `mobile` (UI Frosted Glassmorphism, Google Sign-In, OtpVerification, QrisPayment offline fallback, dan SavedPlaces multi-bahasa Minang dari FE). Verifikasi kompilasi `go build ./...` Exit Code 0 dan 100% Unit Tests PASS. | **Selesai 100% (Merged & Synchronized)** |
| 2026-11-21 | Peresmian Squad 8 Agen Terpadu BE-2 & Single File Ownership Matrix | BE-2 | Sukses mendefinisikan dan mengaktifkan protokol 8 Agen Terpadu BE-2 (PM Analyst, Architect, Logic Engineer, DB Specialist, Shadow FE, QA Bug Hunter, Security Guard, Tech Lead) dengan Single File Ownership Matrix dan Staged Wave Pipeline untuk menjamin Zero Merge Conflict & Zero Bug. Protokol tersimpan di `docs/BE2_Squad_8_Agents_Protocol.md`. | **Aktif & Siap Tempur** |
| 2026-11-22 | Penyelarasan Final Endpoint & Database (Scope Cleanup) | BE-2 & Tim | Konfirmasi resmi kesepakatan tim atas penghapusan 3 klaster fitur (Private Group Room, Smart Trip Planner 7 Hari, Mitra Nagari & Escrow). Merapikan router `backend/cmd/api/main.go` dan matriks dokumen BE-2: mengklasifikasikan secara tegas 10 Endpoint Aktif (Live di Supabase 26 tabel) vs 14 Endpoint Non-Aktif / Archived (kode Go utuh di internal/modules/ tetapi tabel di-drop via 000004_v2_contract_cleanup.sql). | **Selesai 100% (Terdokumentasi Rapi)** |
| 2026-11-22 | Integrasi Tahap 1: Autentikasi OTP WhatsApp & Sesi JWT Flutter ↔ Go | BE-2 & FE-2 | Eksekusi Squad Multi-Agen (VICTORY CONFIRMED): (1) `login_screen.dart` terhubung ke `ApiService.requestOtp()` dengan mode Strict Real-Only & anti-double-tap loading; (2) `otp_verification_screen.dart` terhubung ke `ApiService.verifyOtp()` dengan mode manual terminal log OTP, penyimpanan token JWT/profil ke `ApiConfig.setAuthSession()`, dan SnackBar sukses ke `SavedPlacesScreen`; (3) Zero boundary conflict (web-admin & be1_core 100% clean); (4) 100% PASS Go tests (16/16), Flutter analyze (0 issues), & Flutter tests (19/19). | **Selesai 100% (Production-Verified)** |
| 2026-11-23 | Perbaikan Alur Logout & Guest Mode Flutter (Anti-App-Termination di Windows Desktop) | BE-2 & FE-2 | Eksekusi Squad Multi-Agen: (1) Dialog konfirmasi 'Keluar' di `saved_places_screen.dart` memanggil `ApiService.logout()` secara atomik untuk membersihkan `ApiConfig.authToken` dan `currentUser`; (2) Menghilangkan navigasi destruktif `pushAndRemoveUntil(SplashScreen)` yang menyebabkan crash/exit pada desktop Windows; (3) State Profil beralih mulus ke Guest Mode (`_isGuestMode = true`) dengan menampilkan floating SnackBar sukses dan tombol 'Masuk ke Akun WISGO' menuju `LoginScreen`; (4) Menghilangkan 2 warning linter (`qris_payment_sheet.dart` & `destination_adapter.dart`), `flutter analyze` exit 0 (0 issues); (5) Verifikasi menyeluruh: 100% PASS Go backend build & tests, serta 22/22 Flutter tests lulus tanpa regresi. | **Selesai 100% (Production-Verified)** |
| 2026-11-23 | Pemetaan Kerja BE-1 & BE-2 Sinkron FE Terbaru (13 Catatan Revisi) | BE-1 & BE-2 | Perumusan dokumen teknis panduan resmi `docs/Pemetaan_Kerja_BE1_BE2_Sinkron_FE.md` yang menyinkronkan 13 Catatan Revisi dengan 4 Tab FE Flutter (`SavedPlacesScreen`), matriks kepemilikan tabel DBML v2 Supabase, kontrak sinergi data BE-1 ➔ BE-2, dan acceptance criteria terukur. 100% Zero Merge Conflict. | **Dokumen Resmi Aktif** |
| 2026-11-23 | Auth Guard Interaktif Flutter & Hardening Sesi Backend Go | BE-2 & FE-2 | Implementasi Auth Guard Interaktif (`AuthGuard.check()` bottom sheet khas Minangkabau radius 28px palet forest/cream/terracotta) pada 3 fitur kunci Flutter: (1) Paspor Minang (GPS check-in & Sertifikat Gubernur); (2) Usulan Destinasi (autofill nama/kontak & submit guard); (3) Saved Places (bookmark offline instant, notifikasi ajakan cloud sync, & reaktivitas sesi). Serta hardening backend Go (`/gamification/checkin`, `/users/saved`, `/destinations/hidden-gem`) menolak request tanpa `user_id` yang valid. Zero merge conflict, 15/15 Go test packages PASS, `flutter analyze` 0 issues, dan 28/28 Flutter tests PASS. | **Selesai 100% (VICTORY CONFIRMED)** |
| 2026-11-23 | Perbaikan Crash Fatal Siklus "Login -> Logout -> Re-Login" Flutter | BE-2 & FE-2 | Investigasi & perbaikan tuntas crash saat re-login: (1) Mengganti destruktif `pushAndRemoveUntil((route) => false)` di `otp_verification_screen.dart` dan `login_screen.dart` dengan alur pop gracefully `canPop() ? pop(true) : pushReplacement()`, menjaga integritas root navigation tree; (2) Menambahkan safety guard `if (!mounted) return;` pada callback async `DigitalPassportSheet` (`_verifyGpsCheckIn` & `_showDigitalCertificateModal`) dan `UsulDestinasiSheet` untuk mencegah `setState() called after dispose`; (3) Menjaga navigator context di `AuthGuardDialog`; (4) Menambahkan test suite `relogin_crash_test.dart` (3 cycles PASS). 100% PASS Go backend (15 pkgs), `flutter analyze` 0 issues, dan 31/31 Flutter tests PASS. | **Selesai 100% (Production-Verified)** |
| 2026-11-24 | Penyelesaian Siklus Penuh Open Trip (`GET`, `POST`, `JOIN`, `DELETE`) | BE-2 & FE-2 | Menambahkan endpoint `POST /api/v1/community/shared-trips/:id/join` (pengurangan `available_seats` atomik di PostgreSQL & in-memory mutex, validasi user_id/host/kuota) dan `DELETE /api/v1/community/shared-trips/:id` (penghapusan khusus host dengan validasi 400/403/404) beserta unit test lengkap di modul `community`. | **Selesai 100% (Verified)** |
| 2026-11-24 | Fitur Rundown Host-Only & Usulan Rundown Peserta Open Trip (3 Tabel Relasional) | BE-2 & FE-2 | Menambahkan migrasi `000005_open_trip_rundown_tables.sql` (`open_trip_participants`, `open_trip_rundowns`, `open_trip_rundown_proposals`) + DDL idempotent di `postgres_repository.go`, pembaruan `JoinSharedTrip` (cek duplikasi `ErrAlreadyJoined` + simpan peserta & lookup `users`), serta 4 endpoint baru (`GET/PUT .../rundown`, `POST .../rundown/proposals`, `POST .../rundown/proposals/:proposal_id/review`) lengkap dengan proteksi peran (Host vs Peserta vs Tamu) dan unit test penuh di modul `community`. | **Selesai 100% (Verified)** |
| 2026-11-24 | Endpoint Detail & Edit Open Trip oleh Host (`GET /:id` & `PUT /:id`) | BE-2 | Menambahkan `GET /api/v1/community/shared-trips/:id` (detail trip + daftar `participants` + `total_participants` dalam 1 request) dan `PUT /api/v1/community/shared-trips/:id` (khusus Host, bebas edit seluruh field termasuk ganti `destination_id` dengan auto-update `category` & `destination_route` dari BE-1, proteksi 400/403/404) lengkap dengan unit test Go sesuai kontrak handoff FE-2. | **Selesai 100% (Verified)** |
| 2026-11-24 | Sistem Pembayaran & Ledger Escrow Open Trip (Opsi 1 — 5 Endpoint & Tabel `open_trip_payments`) | BE-2 & FE-2 | Menambahkan migrasi `000006_open_trip_payments.sql` + DDL idempotent di `postgres_repository.go`, model `models.OpenTripPayment`, serta 5 endpoint escrow di modul `community` (`POST /payments`, `POST /payments/:payment_id/confirm`, `POST /payments/:payment_id/redeem`, `POST /payments/:payment_id/refund`, `GET /payments`) dengan eksekusi atomik `FOR UPDATE` / mutex (pengurangan & pengembalian kursi + sinkronisasi `open_trip_participants` + penerbitan & validasi `qr_ticket_code`), lengkap dengan unit test siklus penuh. | **Selesai 100% (Verified)** |
| 2026-11-25 | Pencairan 100% Escrow via Laporan GPS Host (<= 200m) & Konfirmasi Peserta | BE-2 & FE-2 | Menambahkan migrasi `000007_host_arrival_escrow_release.sql` (`open_trip_arrival_reports`) + DDL idempotent, model `models.OpenTripArrivalReport`, serta 3 endpoint (`POST .../host-arrival` validasi Haversine <= 200m, `POST .../confirm-host-arrival` pencairan atomik 100% seluruh `ESCROW_LOCKED` menjadi `RELEASED`, dan `GET .../host-arrival`) sambil mempertahankan `/redeem` lama, lengkap dengan unit test Go. | **Selesai 100% (Verified)** |
| 2026-11-25 | Fitur Kesiapan Trip (Host-Only), Barang Bawaan (Bukti Konfirmasi Peserta), & Kategori Dinamis Master `categories` | BE-2 & FE-2 | Menambahkan migrasi `000009_open_trip_readiness.sql` (`open_trip_readiness_items` + seed `trip_readiness`) & `000010_open_trip_packing.sql` (`open_trip_packing_items`, `open_trip_packing_checks`, `open_trip_packing_confirmations` + seed `trip_packing`) beserta DDL idempotent; endpoint kategori dinamis `GET /api/v1/community/categories?module_type=...`, `GET/PUT .../readiness` (Host-Only), dan 4 endpoint `packing` (`GET/PUT .../packing` upsert preservasi centang + auto `NEEDS_RECONFIRM`, `PUT .../packing/checks`, `POST .../packing/confirm` bukti tanggung jawab peserta + rekap Host); serta integrasi UI Flutter Tab `Kesiapan Trip` & Tab `Barang Bawaan` lengkap dengan unit & widget tests. | **Selesai 100% (Verified)** |
| 2026-11-25 | Hardening 5 Tahap & Ponytail Cleanup Fitur Kesiapan Trip | BE-2 & FE-2 | Menutup seluruh celah audit pada `Kesiapan Trip`: (1) Anti-collision Primary Key lintas trip (`id: ''` di template `open_trip_create_sheet.dart` + guard auto-regenerate ID bentrok di PostgreSQL & in-memory); (2) Validasi konsistensi header `Authorization: Bearer` (tolak `403` saat token user ≠ body `user_id`, tetap backward-compatible); (3) Sequence guard + antrean serial in-flight mencegah race condition rapid-tap Host; (4) Dialog konfirmasi hapus item & `RefreshIndicator`; (5) Eliminasi N+1 query kategori di `service.go`, hapus field mati `SortOrder` di DTO, dan penyederhanaan parser kategori Flutter. | **Selesai 100% (Verified)** |
| 2026-11-26 | Sinkronisasi & Surgical Merge `origin/dev` (`b386afa` — PR #17) ke `Backend-2` | Tim 5 Dev | Mengamankan 100% pekerjaan lokal BE-2 ke snapshot `backup/be2-pre-sync-20261125` & `backup/be2-final-pre-sync-20261125`, lalu menyatukan seluruh pembaruan BE-1, FE-1, FE-2, dan FS-1 dari `origin/dev`: (1) Backend: menyatukan urutan migrasi BE-1 (`000004_seed_real_emergency_contacts.sql`, `000005_be1_production_alignment.sql`, `seedBE1ModulesToDB`) dan BE-2 (`000005`..`000010`) tanpa menimpa modul `auth`, `community`, `gamification`; (2) Mobile: menyatukan token konstitusi `desain.md` (`AppColors`, `AppTokens`, radius 28, font >= 11px), dual `AuthGuard` (`core/network/auth_guard.dart` & `core/widgets/auth_guard_dialog.dart`), sinkronisasi `ApiConfig` + `AuthSession` anti-crash logout, serta integrasi penuh Open Trip ("Trip Go" FE-2 + Rundown, Kesiapan Trip, Barang Bawaan, Escrow QRIS Payment, Host Arrival, dan Paspor Digital Minang BE-2). Lulus 100%: `go build ./...`, 17 paket `go test ./...`, `flutter analyze` (0 issues), dan 87/87 `flutter test` PASS. | **Selesai 100% (Merged & Verified)** |
| 2026-11-27 | Sinkronisasi & Surgical Merge `origin/dev` (`1c893fa` — PR #20/#21/#24/#25) ke `Backend-2` | Tim 5 Dev | Mengamankan seluruh pekerjaan lokal BE-2 (`reviews`, migrasi `000011`..`000012` di `cmd/migrate`, kategori dinamis `community`, `ground_condition_sheet.dart`) ke `backup/be2-pre-sync-20261127`, lalu menggabungkan `origin/dev` tanpa menghilangkan fitur tim maupun BE-2: (1) Backend (`jwt.go`): penyatuan `decodeBase64Segment`, `normalizeRole` (`admin_dispar`/`pokdarwis`/`admin_utama`), dan signature ganda (`.wisgo_sig_`, `.wisgo-komando-sig`, `.rancakin_sig_`) — 100% `go build ./...` & `go test ./...` PASS; (2) Web Admin (`contract.ts`, `api.ts`, `ChallengePage.tsx`): mempertahankan 4-Tab live API gamifikasi BE-2 sekaligus mengadopsi nama level Indonesia (`Pemula..Pengelana`), `buildBackendCompatibleJWT`, copy non-sertifikat dinamis, dan `shadow-sm` FS-1 — `tsc && vite build` PASS; (3) Mobile (13 file konflik + relokasi ulasan): mengadopsi shell 5-tab FE-1/FE-2 (`Check-In` di Tab 2, `Peta` di Tab 3, grid 3D + `Lainnya`, `DestinationDetailScreen` 3-tab, `TripGroupChatSheet` in-app, `TripGoAgreementDialog`, KYC KTP/Wajah) sembari mempertahankan & memindahkan ulasan live BE-2 (`ApiService` reviews, `AddReviewModal`, `ReviewPhotoImage`, pratinjau foto, toggle `Bermanfaat`), live `QrScannerSheet` (`embedded` + GPS `<= 200m`), `AuthGuard`, anti-crash logout, dan Escrow 3-step/Readiness/Jobdesk/Packing/Rundown Host-Only — `flutter analyze` 0 issues & seluruh 112/112 `flutter test` PASS. | **Selesai 100% (Merged & Verified)** |
| 2026-11-26 | Endpoint Admin CRUD Kategori BE-2 (`trip_readiness` & `trip_packing`) & Dynamic Lookup `new_tour` | BE-2 & FS-1 | Menambahkan 4 endpoint terproteksi JWT RBAC (`admin_dispar` & `pokdarwis`) khusus `module_type` BE-2: `GET/POST /api/v1/admin/community/categories`, `PUT/DELETE /api/v1/admin/community/categories/:id` (soft-delete `is_active = false`, `409 Conflict` untuk duplikat nama/slug, proteksi `400/403` terhadap modul BE-1); memperbaiki `ListCategoriesByModule` agar modul yang seluruh kategorinya dinonaktifkan Admin tidak membangkitkan fallback default; serta mengganti hardcode `cat_dst_*` pada `SaveCommunityPlace` (`new_tour`) dengan lookup dinamis ke tabel `categories`. | **Selesai 100% (Verified)** |
| 2026-11-26 | Implementasi Modul Ulasan Destinasi (`destination_reviews` — Hybrid GPS, Bukti Foto Nyata, & Overhaul UI Flutter) | BE-2, FE-2 & FS-1 | (1) Backend Go: migrasi `000011_destination_reviews_alignment.sql`, struct `models.DestinationReview`, modul `backend/internal/modules/reviews/` (6 endpoint publik + RBAC admin `admin_dispar`/`pokdarwis`, Hybrid GPS `stemp_visit`, minimal 30 karakter UTF-8, validasi foto `data:image/(jpeg\|png\|webp);base64` maks. 2 MB & penolakan SVG/korup, anti-spam helpful, & notifikasi `review_moderation` ke tabel `notifikasi`); (2) Flutter Mobile: menyambungkan `ApiService`, mengekstrak `AddReviewModal` & `ReviewPhotoImage` (`add_review_modal.dart`, `review_photo_helper.dart`, hapus preset Unsplash & chip quick-text spam, dukungan `ImagePicker` Kamera/Galeri opsional, `WisgoBottomSheetShell`, `WisgoButton`, `WisgoTap` >= 44px, nol emoji bintang, validasi inline aktif), kartu ringkasan live `avg_rating`/`verified_count` & anti-overflow `_openImagePreview` di `saved_places_screen.dart`, serta penyelarasan 8 tag kanonik (`kCanonicalReviewConditionTags`) di `ground_condition_sheet.dart`. | **Selesai 100% (Verified)** |
| 2026-11-27 | Audit & Perbaikan Tuntas Alur Login -> OTP -> Profil (Pasca-Merge `origin/dev`) | BE-2 & FE-2 | (1) P0 Flutter (`saved_places_screen.dart`): menghapus kunci permanen `widget.isGuest` dari `_isCurrentGuest`, menambahkan `await` hasil `LoginScreen` pada tap Tab Profil agar langsung mendarat di Tab 4 pasca-verifikasi OTP, serta menghapus banner tamu duplikat (`_buildGuestLoginCtaBanner` & `_buildGuestFeatureRow`); (2) P1 Konsolidasi State & UI (`auth_session.dart`, `otp_verification_screen.dart`, `login_screen.dart`, `saved_places_screen.dart`): menambahkan `AuthSession.syncFromApiUser()` agar `role`/`avatarUrl`/`createdAt` dari backend tidak tertimpa `'tourist'`, menghapus listener ganda `AuthSession` penyebab quadruple-fetch, menghapus tombol `'Kembali'` duplikat hasil merge, menyelaraskan pesan error minimal 8 digit, menyelaraskan navigasi non-destruktif Apple Sign-In, serta membersihkan `_showWaBanner` mati; (3) P2 Backend Go (`internal/modules/auth`): menambahkan endpoint `GET /api/v1/auth/me` (validasi Bearer token & resolusi user terbaru) dan menegakkan pemeriksaan `whitelistedDev` pada kode bypass OTP `1234`/`2486`; (4) P3 Cleanup: menghapus file mati `complete_profile_screen.dart` (0 caller) dan mempertahankan `auth_guard.dart` (masih dipakai `fe1_visual_map`). | **Selesai 100% (Verified)** |
| 2026-11-30 | Location-Based Push Notification & New Destination Discovery (Tasks 1–6) | BE-2, FE-2 & FS-1 | Implementasi lintas stack end-to-end notifikasi push berbasis radius (200 km, jendela 14 hari): (1) Backend Go (`000013_device_tokens_and_discovery_push.sql`, modul `push`, `POST /api/v1/devices/register`, `GET /api/v1/destinations?newly_approved=true&recent_days=14&lat=&lng=&radius_km=200`, `GET /api/v1/notifications?lat=&lng=&radius_km=200`, FCM HTTP v1 & auto-trigger saat approve Hidden Gem / tambah destinasi admin); (2) Web Admin React (`contract.ts`, `api.ts`, `UgcSubmissionsSubTab.tsx`, `DestinationsPage.tsx`, `App.tsx`): antrean kurasi pending live (`GET /admin/destinations/pending` & `PATCH /admin/destinations/:id/verify`) dengan pemilih radius notifikasi serta toggle push & input radius pada form tambah destinasi admin; (3) Flutter Mobile (`push_notification_service.dart`, `api_service.dart`, `api_client.dart`, `new_destinations_showcase.dart`, `saved_places_screen.dart`, `location_onboarding_screen.dart`, `usul_destinasi_sheet.dart`): layanan Android FCM + anti-spam once-per-ID `NewDestinationDiscoveryPopup`, sinkronisasi GPS perangkat ke `/devices/register`, showcase Beranda `Baru Disetujui di Sekitarmu` dengan graceful fallback tanpa GPS, penggabungan lonceng notifikasi live `GET /api/v1/notifications`, serta deep-link destinasi belum di-cache via `GET /api/v1/destinations/:id`. Lulus penuh lintas stack (`go test`/`go build`, `npm run build`, `flutter analyze` & `flutter test`). | **Selesai 100% (Verified)** |
| 2026-12-01 | Histori Pengajuan & Pengelolaan Usulan Destinasi di Web Admin | BE-1, BE-2 & FS-1 | Menambahkan histori pengajuan lengkap di tab **Usulan Destinasi** & sinkronisasi pengusul di **Direktori Destinasi**: (1) Backend Go (`destination`): endpoint admin `GET /api/v1/admin/destinations/submissions` (`?status=all\|pending\|verified\|rejected`, `counts`, filter khusus usulan wisatawan, urutan aktivitas terbaru) serta kelengkapan `UpdateCMS` (`estimated_cost`, `opening_hours`, `elevation_m`, `indikator_medan` preservasi `cellular_signal`, & normalisasi `aturan_destinasi.category_id` ke `cat_rul_*`); (2) Web Admin (`dbRepository.ts`, `api.ts`, `UgcSubmissionsSubTab.tsx`, `DestinationsPage.tsx`): pill tab status `Menunggu Kurasi \| Disetujui \| Ditolak \| Semua`, tampilan tanggal & alasan penolakan (`admin_notes`), aksi `Detail`/`Edit`/`Setujui Ulang`/`Hapus Permanen` dengan isolasi edit `pending`/`rejected` agar tidak bocor ke Direktori, serta badge `"Diusulkan oleh"` dari `contributor_name` di Direktori Destinasi & Modal Detail. Lulus `go test ./...`, `go build ./...`, dan `npm run build` (`tsc && vite build`). | **Selesai 100% (Verified)** |

---

## 03. Kepemilikan 12 Tabel Database PostgreSQL & Status Supabase v2

| No | Nama Tabel Asal | Status di Supabase Cloud v2 | Keterangan & Tindakan Arsitektural |
| :---: | :--- | :---: | :--- |
| 1 | `users` | ✅ **Aktif (Live)** | Tabel akun wisatawan, nomor HP, peran, dan kolom baru `jenis_input`. |
| 2 | `saved_places` | ✅ **Aktif (Live)** | Tabel destinasi favorit/bookmark wisatawan. |
| 3 | `community_places`| 🔄 **Berevolusi ke v2** | Digantikan oleh tabel PostGIS [`new_tour`](file:///d:/WISGO/backend/migrations/000003_v2_new_schema.sql) & `destination_reviews`. |
| 4 | `shared_trips` | 🔄 **Berevolusi ke v2** | Digantikan oleh tabel [`open_trips`](file:///d:/WISGO/backend/migrations/000003_v2_new_schema.sql) untuk papan cari barengan / tebengan. |
| 5 | `digital_passports`| 🔄 **Berevolusi ke v2** | Digantikan oleh tabel [`stemp_visit`](file:///d:/WISGO/backend/migrations/000003_v2_new_schema.sql), `challenges`, dan `user_challenge_rewards`. |
| 6 | `itineraries` | ❌ **Non-Aktif / Di-Drop** | Di-drop dari Supabase via `000004_v2_contract_cleanup.sql` per konsensus 26 tabel murni DBML. |
| 7 | `itinerary_items` | ❌ **Non-Aktif / Di-Drop** | Di-drop dari Supabase via `000004_v2_contract_cleanup.sql` per konsensus 26 tabel murni DBML. |
| 8 | `group_rooms` | ❌ **Non-Aktif / Di-Drop** | Di-drop dari Supabase via `000004_v2_contract_cleanup.sql` per konsensus 26 tabel murni DBML. |
| 9 | `group_members` | ❌ **Non-Aktif / Di-Drop** | Di-drop dari Supabase via `000004_v2_contract_cleanup.sql` per konsensus 26 tabel murni DBML. |
| 10 | `group_votes` | ❌ **Non-Aktif / Di-Drop** | Di-drop dari Supabase via `000004_v2_contract_cleanup.sql` per konsensus 26 tabel murni DBML. |
| 11 | `partners` | ❌ **Non-Aktif / Di-Drop** | Di-drop dari Supabase via `000004_v2_contract_cleanup.sql` per konsensus 26 tabel murni DBML. |
| 12 | `booking_escrows` | ❌ **Non-Aktif / Di-Drop** | Di-drop dari Supabase via `000004_v2_contract_cleanup.sql` per konsensus 26 tabel murni DBML. |

> **Catatan Integritas Data**: Seluruh kode Go DTO, repository, service, handler, dan unit test untuk ke-7 tabel yang di-drop tetap tersimpan utuh di [`backend/internal/modules/`](file:///d:/WISGO/backend/internal/modules/) untuk kemudahan reaktivasi jika scope diaktifkan kembali.

---

## 04. Matriks Status 24 Endpoint REST API (Kontrak Kerja BE-2)

### 🟢 KELOMPOK 1: ENDPOINT AKTIF (Live di Router `main.go` & Supabase Cloud)
*Seluruh endpoint ini berstatus produksi, aktif terdaftar di router Gin, dan terhubung langsung ke skema 26 tabel Supabase v2:*

#### A. Klaster Autentikasi & Simpan Tempat (Pilar 4 & 5 — Modul `auth`)
- [x] `POST /api/v1/auth/request-otp` — Normalisasi nomor E.164 (`628...`), cryptographic random 4-digit OTP dengan TTL 300s & anti-replay.
- [x] `POST /api/v1/auth/verify-otp` — Verifikasi kode OTP, pemusnahan kode, dan cetak JWT Bearer token (tourist/vendor).
- [x] `POST /api/v1/auth/refresh-token` — Perpanjang masa berlaku token autentikasi JWT wisatawan.
- [x] `GET /api/v1/auth/me` — Ambil profil lengkap wisatawan aktif dari tabel `users`.
- [x] `GET /api/v1/users/saved` — Ambil daftar destinasi tersimpan wisatawan dari tabel `saved_places`.
- [x] `POST /api/v1/users/saved` & `POST /api/v1/users/saved/:destination_id` — Toggle simpan/hapus tempat favorit.

#### B. Klaster Komunitas & Cari Barengan (Pilar 6 — Modul `community`)
- [x] `POST /api/v1/community/places` — Pengajuan tempat wisata baru / hidden gem ke tabel `new_tour` (PostGIS `geom_point` + sanitasi).
- [x] `GET /api/v1/community/places` — Ambil daftar tempat wisata komunitas terkurasi.
- [x] `POST /api/v1/shared-trips` (alias `/api/v1/community/shared-trips`) — Pasang ajakan tebengan armada ke tabel `open_trips`.
- [x] `GET /api/v1/shared-trips` (alias `/api/v1/community/shared-trips`) — Ambil feed tebengan armada aktif.

#### C. Klaster Gamifikasi Paspor Minang & Sertifikat (Pilar 6 — Modul `gamification`)
- [x] `GET /api/v1/gamification/spots` — Ambil daftar spot bersejarah untuk misi stempel Paspor Minang.
- [x] `POST /api/v1/gamification/check-in` — Validasi stempel check-in GPS $\le 200\text{ m}$ (Anti-Fake GPS) ke tabel `stemp_visit`.
- [x] `GET /api/v1/gamification/passport/:userId` — Rekapitulasi perolehan stempel digital paspor wisatawan.
- [x] `GET /api/v1/gamification/certificate/:userId` — Penerbitan dan klaim Sertifikat Digital Resmi Gubernur Sumbar.

#### D. Klaster Analitik Eksekutif Dispar (Pilar 8 — Modul `analytics`)
- [x] `GET /api/v1/analytics/dispar/heatmaps` (alias `/api/v1/analytics/dispar/summary`) — Agregasi metrik kepadatan wisatawan 19 Kab/Kota dan perputaran ekonomi UMKM.

#### D2. Klaster Ulasan Destinasi & Moderasi Admin (Pilar 2 & 6 — Modul `reviews`) [Baru]
- [x] `GET /api/v1/destinations/:id/reviews` — Ambil ulasan publik destinasi (`is_hidden = false`) + ringkasan (`avg_rating`, `total_reviews`, `verified_count`).
- [x] `POST /api/v1/destinations/:id/reviews` — Kirim ulasan destinasi (min. 30 karakter UTF-8, rating 1–5) dengan tautan otomatis **Hybrid GPS** ke `stemp_visit_id` yang belum terpakai.
- [x] `POST /api/v1/reviews/:review_id/helpful` — Toggle vote bermanfaat anti-spam per `(review_id, user_id)` via tabel `destination_review_helpfuls`.
- [x] `GET /api/v1/admin/reviews` — Daftar seluruh ulasan (termasuk `is_hidden = true`) untuk panel moderasi Admin FS-1 *(RBAC `admin_dispar`/`pokdarwis`)*.
- [x] `PATCH /api/v1/admin/reviews/:review_id/moderate` — Toggle `is_hidden` / `is_important` beserta `admin_moderation_reason` *(RBAC `admin_dispar`/`pokdarwis`)*.
- [x] `DELETE /api/v1/admin/reviews/:review_id` — Hapus ulasan beserta pengiriman notifikasi moderasi (`review_moderation`) ke tabel `notifikasi` *(RBAC `admin_dispar`/`pokdarwis`)*.

---

### ⚪ KELOMPOK 2: ENDPOINT NON-AKTIF / ARCHIVED (Ditiadakan Mengikuti Kesepakatan Scope DBML v2)
*Seluruh logika Go telah selesai 100% dan lulus unit test di `backend/internal/modules/*`, namun rutenya sengaja dinonaktifkan di `main.go` karena tabel fisiknya di-drop dari Supabase Cloud untuk memenuhi kuota presisi 26 tabel murni:*

#### E. Klaster Private Group Room (Pilar 4 — Modul `group`) — Non-Aktif
*Tabel terkait (`group_rooms`, `group_members`, `group_votes`) telah di-drop via `000004_v2_contract_cleanup.sql`.*
- [ ] `POST /api/v1/groups` — Buat Group Room baru & terbitkan `room_code` tautan WhatsApp.
- [ ] `GET /api/v1/groups/{code}` — Ambil info rombongan, leader, dan anggota.
- [ ] `POST /api/v1/groups/{code}/join` — Gabung ke ruang rombongan via tautan link WA.
- [ ] `POST /api/v1/groups/{code}/vote` — Submit voting destinasi/homestay live.
- [ ] `GET /api/v1/groups/{code}/results` (alias `/votes`) — Rekapitulasi voting persentase real-time.
- [ ] `POST /api/v1/groups/{code}/split-bill` — Kalkulator bagi rata tagihan (homestay/sewa mobil).
- [ ] `POST & GET /api/v1/groups/{code}/radar` — Menerima ping lokasi koordinat anggota & monitor Group Radar.

#### F. Klaster Smart Trip Planner 7 Hari (Pilar 4 — Modul `itinerary`) — Non-Aktif
*Tabel terkait (`itineraries`, `itinerary_items`) telah di-drop via `000004_v2_contract_cleanup.sql`.*
- [ ] `POST /api/v1/itineraries/auto-generate` — Generator itinerary pintar sesuai preferensi rombongan.
- [ ] `GET /api/v1/itineraries` — Riwayat rencana trip pengguna.
- [ ] `POST /api/v1/itineraries` — Simpan rencana trip 7 hari manual.

#### G. Klaster Mitra Nagari, Quick Booking & Escrow (Pilar 5 — Modul `partner` & `booking_escrow`) — Non-Aktif
*Tabel terkait (`partners`, `booking_escrows`) telah di-drop via `000004_v2_contract_cleanup.sql`.*
- [ ] `GET /api/v1/partners` — Katalog mitra 5 kategori (+ level pedas kuliner).
- [ ] `GET /api/v1/partners/detail` (alias `/:id`) — Detail profil mitra & tarif resmi paket.
- [ ] `POST /api/v1/bookings/create` (alias `/api/v1/escrow/bookings`) — Booking via Quick Drawer 360° (Dana dikunci di Escrow).
- [ ] `POST /api/v1/bookings/wa-webhook` — Simulator respon WhatsApp mitra (`1` Terima, `0` Tolak).
- [ ] `GET /api/v1/bookings/{id}/ticket-qr` — Terbitkan QR E-Ticket setelah dikonfirmasi mitra.
- [ ] `POST /api/v1/escrow/scan-redeem` — Scan QR oleh mitra saat tamu tiba untuk pencairan dana.
- [ ] `GET /api/v1/escrow/currency/myr-rate` — Kurs konversi MYR ke IDR (Wisatawan Malaysia).

---

## 05. Checklist Roadmap Sprint 4 Minggu

### 🚀 MINGGU 1 (Fondasi & Auth) — Target Selesai 100%
- [x] Setup skrip DDL SQL untuk 12 tabel BE-2 (termasuk 4 tabel utama: `users`, `saved_places`, `itineraries`, `partners` di `backend/migrations/000002_be2_schema.sql`).
- [x] Buat data seeder untuk 5 kategori mitra nagari (Homestay, Kuliner, Transport, Baju Adat, Pokdarwis di `backend/migrations/000002_be2_seeders.sql`).
- [x] Implementasi service & handler fungsional `RequestOTP` & `VerifyOTP` (Lolos Unit Test).
- [x] Implementasi endpoint `GET /api/v1/partners` & `GET /api/v1/partners/detail` (Lolos Unit Test).
- [x] Implementasi endpoint `GET & POST /api/v1/users/saved` (Lolos Unit Test).

### 📦 MINGGU 2 (Itinerary & Private Group Room) — Target Selesai 100%
- [x] Implementasi algoritma `POST /api/v1/itineraries/auto-generate` (Lolos Unit Test).
- [x] Implementasi alur Group Room (`POST /api/v1/groups` & `GET /api/v1/groups/detail`) (Lolos Unit Test).
- [x] Implementasi live voting rombongan (`/vote` & `/results`) (Lolos Unit Test).
- [x] Implementasi `POST /api/v1/community/places` dengan algoritma masking koordinat sensitif (Lolos Unit Test).

### 💰 MINGGU 3 (Escrow, Bot WhatsApp 1/0 & Split-Bill) — Target Selesai 100%
- [x] Implementasi state machine Escrow: `PENDING_WA` $\to$ `CONFIRMED` $\to$ `ESCROW_LOCKED` $\to$ `REDEEMED` / `REFUNDED` (Lolos Unit Test).
- [x] Implementasi Webhook Bot WhatsApp (`1` Terima, `0` Tolak) (Lolos Unit Test).
- [x] Integrasi Scan QR E-Ticket untuk pencairan dana escrow (`scan-redeem`) (Lolos Unit Test).
- [x] Implementasi logika Split-Bill rombongan dan feed Group Live Radar (Lolos Unit Test).
- [x] Implementasi Papan Shared Trips & konversi kurs MYR/IDR (Lolos Unit Test).

### 🏆 MINGGU 4 (Paspor Digital $\le 200\text{ m}$, Sertifikat & Analitik Dispar) — Target Selesai 100% (Final)
- [x] Validasi formula Haversine geofence $\le 200\text{ m}$ pada `gamification/checkin` (Anti-Fake GPS) (Lolos Unit Test).
- [x] Logika penentuan kelulusan 10 stempel & penerbitan sertifikat digital resmi Gubernur Sumbar (Lolos Unit Test).
- [x] Agregasi kueri analitik Dispar (total transaksi UMKM, heatmap kepadatan 19 Kab/Kota, scan QR) (Lolos Unit Test).
- [x] Uji performa & penutupan sprint 4 Minggu (22/22 Unit Tests PASS, Go Build Exit Code 0).

---

## 06. Protokol Manajemen Perubahan (Bila Ada Penyesuaian Tim)

Jika rekan tim meminta perubahan:
1. **Perubahan Field/JSON**: Perbarui struct di `models.go`, lalu catat perubahannya di tabel **02. Log Perubahan Fitur**.
2. **Penambahan Endpoint Baru**: Tambahkan ke sub-bab **04. Matriks 24 Endpoint REST API** dengan label `[Baru - Permintaan FE-2/FS-1]`.
3. **Konflik Scope**: Rujuk kembali ke batasan modular di sub-bab **01**. Pastikan tidak menimpa logika BE-1 di `be1_core/`.

