# Dokumen Handoff FE: Integrasi Lanjutan Open Trip (BE-2 `community`)

> **Status Dokumen:** Living Handoff pasca reintegrasi *FE-first* UI Open Trip (`536e9f0`) pada cabang `Backend-2`.  
> **Snapshot Referensi UX BE-2:** Branch [`backup/be2-pre-opentrip-fe-reset-20261205`](file:///D:/WISGO) (menyimpan implementasi UI lama sebelum reset, termasuk [`host_escrow_sheet.dart`](file:///D:/WISGO/mobile/lib/features/trip_planner/presentation/widgets/host_escrow_sheet.dart) dan `arrival_photo_preview.dart`).  
> **Kontrak Backend Utama:** [`backend/internal/modules/community/handler.go`](file:///D:/WISGO/backend/internal/modules/community/handler.go#L25-L63) & [`backend/internal/modules/community/dto.go`](file:///D:/WISGO/backend/internal/modules/community/dto.go).

---

## 0. Status Integrasi yang Sudah Aktif (Tahap 1–4)

Integrasi berikut sudah terhubung penuh pada UI FE [`536e9f0`] tanpa mengubah desain visual, lengkap dengan *offline fallback* dan *auth guard*:

1. **Discovery & Kategori Dinamis** ([`saved_places_screen.dart`](file:///D:/WISGO/mobile/lib/features/saved/presentation/screens/saved_places_screen.dart), [`open_trip_model.dart`](file:///D:/WISGO/mobile/lib/features/trip_planner/models/open_trip_model.dart)):
   - `GET /api/v1/community/categories?module_type=destination`
   - `GET /api/v1/community/shared-trips?user_id=<uid>` (hydrasi `joined_trip_ids`, `user_payments`, serta pencocokan katalog destinasi via `resolveTripDestination`).
2. **Buat Open Trip Penyelenggara** ([`open_trip_organizer_hub_sheet.dart`](file:///D:/WISGO/mobile/lib/features/trip_planner/presentation/widgets/open_trip_organizer_hub_sheet.dart), [`open_trip_create_sheet.dart`](file:///D:/WISGO/mobile/lib/features/trip_planner/presentation/widgets/open_trip_create_sheet.dart)):
   - `AuthGuard.check` pada tombol buka form buat trip (`Buat Open Trip`)
   - `POST /api/v1/community/shared-trips` mengembalikan ID live server dan status `isLive: true`.
3. **Pendaftaran & Checkout 1-Langkah Atomik** ([`open_trip_card.dart`](file:///D:/WISGO/mobile/lib/features/trip_planner/presentation/widgets/open_trip_card.dart), [`open_trip_payment_sheet.dart`](file:///D:/WISGO/mobile/lib/features/trip_planner/presentation/widgets/open_trip_payment_sheet.dart)):
   - `AuthGuard.check` pada tombol `Daftar & Bayar`
   - Panggilan berurutan `POST .../payments` -> `POST .../payments/:payment_id/confirm` sebelum menerbitkan e-Tiket ke [`TripETicketStore`](file:///D:/WISGO/mobile/lib/features/trip_planner/services/trip_eticket_store.dart).
4. **Smart Trip Planner (Read Live + Sync Dasar)** ([`trip_planner_detail_sheet.dart`](file:///D:/WISGO/mobile/lib/features/trip_planner/presentation/widgets/trip_planner_detail_sheet.dart)):
   - Hidrasi `initState`: `GET .../rundown`, `GET .../readiness`, `GET .../packing?user_id=<uid>`
   - Mutasi Host: `PUT .../rundown`, `PUT .../readiness`, `PUT .../packing`
   - Centang Peserta Barang Bawaan: `PUT .../packing/checks`.

---

## 1. Pekerjaan UI FE-2 yang Belum Terhubung ke BE-2

### 1.1 Panel Host Escrow & Peserta Lunas (`HostEscrowSheet`)
- **Referensi UX Backup:** `backup/be2-pre-opentrip-fe-reset-20261205` -> `mobile/lib/features/trip_planner/presentation/widgets/host_escrow_sheet.dart`.
- **Endpoint 1 — Daftar Pembayaran Peserta:** `GET /api/v1/community/shared-trips/:id/payments?user_id=<host_user_id>`
  - **Response `200 OK`:**
    ```json
    {
      "status": "success",
      "message": "Daftar transaksi pembayaran Open Trip berhasil dimuat",
      "data": {
        "trip_id": "srv-trip-1",
        "total": 2,
        "payments": [
          {
            "id": "pay-001",
            "user_id": "usr-p-1",
            "full_name": "Siti Rahma",
            "seats": 1,
            "amount": 150000,
            "payment_method": "QRIS",
            "status": "ESCROW_LOCKED",
            "qr_ticket_code": "TKT-ABCD1234"
          }
        ]
      }
    }
    ```
  - **Error:** `404` (`ErrSharedTripNotFound`).
- **Endpoint 2 — Validasi QR E-Ticket & Pencairan Escrow per Peserta:** `POST /api/v1/community/shared-trips/:id/payments/:payment_id/redeem`
  - **Method `ApiService` tersedia:** `ApiService.redeemOpenTripEscrow(...)`
  - **Request JSON (`RedeemOpenTripEscrowRequest`):**
    ```json
    {
      "user_id": "usr-host-01",
      "qr_ticket_code": "TKT-ABCD1234"
    }
    ```
  - **Response `200 OK`:** `{"status": "success", "data": {"payment": {..., "status": "RELEASED"}}}`
  - **Error Status:**
    - `404`: Trip atau Payment tidak ditemukan (`ErrSharedTripNotFound`, `ErrPaymentNotFound`)
    - `403`: Bukan Host trip tersebut (`ErrUnauthorizedRedeem`)
    - `400`: Payload kosong, status pembayaran belum `ESCROW_LOCKED`, atau `qr_ticket_code` tidak cocok (`ErrRedeemPayloadRequired`, `ErrPaymentNotEscrowLocked`, `ErrInvalidQRTicketCode`).

---

### 1.2 Bukti Kedatangan Host ($\le 200\text{ m}$ + Foto) & Konfirmasi Peserta
- **Referensi UX Backup:** `host_escrow_sheet.dart` dan `arrival_photo_preview.dart` pada branch `backup/be2-pre-opentrip-fe-reset-20261205`.
- **Endpoint 1 — Status Kedatangan Host & Ringkasan Escrow:** `GET /api/v1/community/shared-trips/:id/host-arrival`
  - **Response `200 OK` (`HostArrivalStatusResponse`):**
    ```json
    {
      "status": "success",
      "data": {
        "trip_id": "srv-trip-1",
        "arrival_report": null,
        "target_latitude": -0.1095,
        "target_longitude": 100.6721,
        "target_name": "Lembah Harau",
        "escrow_locked_count": 3,
        "escrow_locked_amount": 450000,
        "released_count": 0,
        "released_amount": 0
      }
    }
    ```
  - **Error:** `404` (`ErrSharedTripNotFound`).
- **Endpoint 2 — Host Kirim Bukti Tiba di Titik Kumpul:** `POST /api/v1/community/shared-trips/:id/host-arrival`
  - **Request JSON (`SubmitHostArrivalRequest`):**
    ```json
    {
      "user_id": "usr-host-01",
      "latitude": -0.1095,
      "longitude": 100.6721,
      "notes": "Host sudah tiba di gerbang utama memakai rompi WISGO",
      "photo_url": "data:image/jpeg;base64,..."
    }
    ```
  - **Response `200 OK` (`SubmitHostArrivalResponse`):** `{"arrival_report": {...}, "target_latitude": ..., "target_longitude": ...}`
  - **Error Status:**
    - `404`: `ErrSharedTripNotFound`
    - `403`: Bukan Host (`ErrUnauthorizedHostArrival`)
    - `400`: Jarak GPS melampaui radius geofence $\le 200\text{ m}$ (`GeofenceError`), koordinat invalid (`ErrInvalidGPSCoordinates`), payload kosong (`ErrHostArrivalInvalidPayload`), atau dana sudah dicairkan (`ErrArrivalAlreadyReleased`).
- **Endpoint 3 — Peserta Konfirmasi Kehadiran Host (Pencairan Escrow Massal):** `POST /api/v1/community/shared-trips/:id/confirm-host-arrival`
  - **Request JSON (`ConfirmHostArrivalRequest`):**
    ```json
    {
      "user_id": "usr-p-1",
      "full_name": "Siti Rahma"
    }
    ```
  - **Response `200 OK` (`ConfirmHostArrivalResponse`):** `{"arrival_report": {...}, "released_count": 3, "released_amount": 450000, "payments": [...]}`
  - **Error Status:**
    - `404`: `ErrSharedTripNotFound`
    - `403`: Host mengonfirmasi trip sendiri (`ErrHostCannotConfirmOwnArrival`) atau peserta tidak memiliki pembayaran `ESCROW_LOCKED` (`ErrParticipantNotEscrowLocked`)
    - `400`: `user_id` kosong (`ErrConfirmArrivalUserIDRequired`), Host belum mengirim laporan tiba (`ErrHostArrivalNotSubmitted`), atau sudah dikonfirmasi (`ErrHostArrivalAlreadyConfirmed`).

---

### 1.3 Alur Checkout 2-Langkah, Pembatalan/Refund Peserta & Tombol E-Ticket
- **Kondisi Saat Ini:** [`open_trip_payment_sheet.dart`](file:///D:/WISGO/mobile/lib/features/trip_planner/presentation/widgets/open_trip_payment_sheet.dart) menggabungkan `createOpenTripPayment` -> `confirmOpenTripPayment` secara atomik dalam satu tekan tombol `Bayar Sekarang`, dan [`open_trip_card.dart`](file:///D:/WISGO/mobile/lib/features/trip_planner/presentation/widgets/open_trip_card.dart#L882-L966) bagi peserta terdaftar hanya menampilkan tombol `'Lengkapi Persiapan'`/`'Siap Berangkat ✓'` & `'Buka Chat'`.
- **Pekerjaan UI FE-2:**
  1. Pisahkan (atau tambahkan tab/layar instruksi pembayaran) untuk status `PENDING_PAYMENT` -> konfirmasi simulasi bayar (`ESCROW_LOCKED`).
  2. Tambahkan tombol **`'Lihat E-Ticket ✓'`** di baris aksi peserta terdaftar pada [`open_trip_card.dart`](file:///D:/WISGO/mobile/lib/features/trip_planner/presentation/widgets/open_trip_card.dart#L882-L966) agar membuka [`TripETicketSheet`](file:///D:/WISGO/mobile/lib/features/trip_planner/presentation/widgets/trip_eticket_sheet.dart).
  3. Tambahkan dialog/tombol **Batalkan & Refund** yang memanggil `ApiService.refundOpenTripPayment(...)`.
- **Kontrak JSON & Error:**
  - `POST /api/v1/community/shared-trips/:id/payments` (`CreateOpenTripPaymentRequest`): `{"user_id", "full_name", "phone_number", "seats", "payment_method"}` (`QRIS` | `WISGO_PAY` | `VIRTUAL_ACCOUNT`) -> `201`; error `404`, `400` (`ErrPaymentUserIDRequired`, `ErrPaymentInvalidSeats`, `ErrPaymentInvalidMethod`, `ErrHostCannotPayOwnTrip`, `ErrSharedTripFull`, `ErrAlreadyJoined`).
  - `POST /api/v1/community/shared-trips/:id/payments/:payment_id/confirm` (`ConfirmOpenTripPaymentRequest`): `{"user_id"}` -> `200`; error `404`, `403` (`ErrPaymentUnauthorized`), `400` (`ErrPaymentUserIDRequired`, `ErrPaymentAlreadyProcessed`, `ErrSharedTripFull`).
  - `POST /api/v1/community/shared-trips/:id/payments/:payment_id/refund` (`RefundOpenTripPaymentRequest`): `{"user_id", "reason"}` -> `200` (`{"payment": {...}, "trip": {...}}`); error `404`, `403` (`ErrPaymentUnauthorized`), `400` (`ErrPaymentUserIDRequired`, `ErrPaymentCannotRefund`).

---

### 1.4 Kolaborasi Rundown (Usulan Peserta + Review Host)
- **Endpoint 1 — Peserta Ajukan Usulan Rundown:** `POST /api/v1/community/shared-trips/:id/rundown/proposals`
  - **Method `ApiService` tersedia:** `ApiService.proposeOpenTripRundown(...)`
  - **Request JSON (`CreateRundownProposalRequest`):**
    ```json
    {
      "user_id": "usr-p-1",
      "proposer_name": "Siti Rahma",
      "time": "11.30 - 12.15 WIB",
      "activity": "Singgah Kafe Kopi Kawa Daun",
      "location": "Tanah Datar",
      "notes": "Istirahat minum kopi kawa sebelum naik bukit"
    }
    ```
  - **Response `201 Created`:** `{"status": "success", "data": {"proposal": {...}}}`
  - **Error Status:** `404` (`ErrSharedTripNotFound`), `403` (`ErrNotTripParticipant`), `400` (`ErrProposalInvalidPayload`, `ErrHostCannotProposeRundown`).
- **Endpoint 2 — Host Setujui / Tolak Usulan:** `POST /api/v1/community/shared-trips/:id/rundown/proposals/:proposal_id/review`
  - **Request JSON (`ReviewRundownProposalRequest`):**
    ```json
    {
      "user_id": "usr-host-01",
      "action": "approve"
    }
    ```
    *(Nilai `action`: `"approve"` atau `"reject"`)*
  - **Response `200 OK`:** `{"proposal": {...}, "rundown": [...]}`
  - **Error Status:** `404` (`ErrSharedTripNotFound`, `ErrProposalNotFound`), `403` (`ErrUnauthorizedReviewProposal`), `400` (`ErrInvalidProposalReview`, `ErrProposalAlreadyReviewed`).

---

### 1.5 Resolusi Konflik Peran `Kesiapan Trip` (Host-Only) & Bukti `Barang Bawaan`
- **Konflik UI `536e9f0` vs Kontrak BE-2:**
  - Di [`trip_planner_detail_sheet.dart`](file:///D:/WISGO/mobile/lib/features/trip_planner/presentation/widgets/trip_planner_detail_sheet.dart#L1871-L1888), Tab 2 (`Persiapan`) saat ini mengizinkan peserta yang bergabung untuk mencentang item readiness (`canToggle = !widget.isOrganizerMode && widget.isJoinedParticipant`). Agar UI FE `536e9f0` tidak memicu error `403`, centang peserta Tab 2 sementara dipertahankan **state lokal saja** pada kode saat ini.
  - **Kontrak BE-2 yang Sebenarnya:** `PUT /api/v1/community/shared-trips/:id/readiness` (`UpdateReadinessRequest`) adalah **Host-Only** (server memvalidasi host & Bearer UID -> `403 ErrUnauthorizedReadiness`). FE-2 perlu memindahkan kontrol centang/ubah/reorder `readiness` khusus ke mode Host dengan filter kategori dari `GET /api/v1/community/categories?module_type=trip_readiness`, dan membuat tampilan peserta pada Tab 2 bersifat *read-only progress*.
- **Barang Bawaan (`Wajib` vs `Opsional`), `NEEDS_RECONFIRM`, Rekap Host & Konfirmasi Peserta:**
  - `PUT /api/v1/community/shared-trips/:id/packing` (`UpdatePackingListRequest`): mendukung `sort_order`, `category_id`, `category` (dari `module_type=trip_packing`), serta flag `is_required` (`true`/`false`).
  - `GET /api/v1/community/shared-trips/:id/packing?user_id=<uid>` (`SharedTripPackingResponse`): mengembalikan `items`, `my_checks`, `my_confirmation` (`status`: `CONFIRMED` | `NEEDS_RECONFIRM` | `BELUM_LENGKAP`), dan `participant_summaries` (`ParticipantPackingSummary` — rekap untuk tampilan Host). Bila Host menambah item `is_required: true` baru, `my_confirmation.status` berubah menjadi `NEEDS_RECONFIRM` sehingga UI peserta harus menampilkan prompt konfirmasi ulang.
  - `POST /api/v1/community/shared-trips/:id/packing/confirm` (`ApiService.confirmOpenTripPacking`):
    - **Request JSON (`ConfirmPackingRequest`):** `{"user_id": "usr-p-1", "full_name": "Siti Rahma", "disclaimer_text": "Saya siap membawa seluruh perlengkapan wajib."}`
    - **Response `200 OK`:** `{"status": "success", "data": {"my_confirmation": {...}}}`
    - **Error Status:** `404` (`ErrSharedTripNotFound`), `403` (`ErrPackingNotParticipant`), `400` (`ErrPackingUserIDRequired`, `ErrHostCannotCheckPacking`, `ErrPackingListEmpty`, `ErrPackingIncompleteRequired`).

---

### 1.6 Penyelarasan Form `Buat Open Trip` (`OpenTripCreateSheet`) & Tombol Uji Admin
- **Katalog Destinasi Live:** Pada [`open_trip_create_sheet.dart`](file:///D:/WISGO/mobile/lib/features/trip_planner/presentation/widgets/open_trip_create_sheet.dart#L29-L40), `_availableSingleDestinations` masih berisi 10 nama destinasi statis. FE-2 perlu menggantinya dengan data live dari `GET /api/v1/destinations` agar `destination_id` valid ikut terkirim pada `POST /api/v1/community/shared-trips`.
- **Checkbox Perjanjian Host:** Tambahkan checkbox persetujuan SOP/perjanjian Host pada wizard Step 3 sebelum submit live.
- **Pencabutan Tombol Uji Coba Admin:** Tombol `'ACC Admin (Uji)'` di [`open_trip_organizer_hub_sheet.dart`](file:///D:/WISGO/mobile/lib/features/trip_planner/presentation/widgets/open_trip_organizer_hub_sheet.dart#L444) dan `'Simulasi ACC Admin (Uji Coba)'` di [`open_trip_card.dart`](file:///D:/WISGO/mobile/lib/features/trip_planner/presentation/widgets/open_trip_card.dart#L775) wajib diganti/dihapus begitu alur moderasi Admin FS-1 live selesai.
- **Tautan `GroundConditionSheet` dari Detail Planner:** [`trip_planner_detail_sheet.dart`](file:///D:/WISGO/mobile/lib/features/trip_planner/presentation/widgets/trip_planner_detail_sheet.dart#L960-L995) saat ini menyediakan tombol cepat `DestinationWeatherSheet` namun belum memanggil [`GroundConditionSheet`](file:///D:/WISGO/mobile/lib/features/trip_planner/presentation/widgets/ground_condition_sheet.dart#L12-L20) (`destinationName`, `destinationId`). Jika tim FE ingin menampilkan laporan kondisi lapangan langsung di sheet planner, panggil widget tersebut dengan meneruskan `widget.trip.destinationId` & `widget.trip.singleDestination`.

---

### 1.7 Celah Backend untuk Diskusi Tim (Belum Tersedia di Modul `community` BE-2)
1. **Chat Grup In-App (`TripGroupChatSheet`):** Saat ini masih menyimpan pesan di memori widget lokal; belum ada tabel & endpoint HTTP chat grup Open Trip di modul `community` BE-2.
2. **Rating & Ulasan Penyelenggara (`OrganizerRatingDialog`):** Ulasan destinasi sudah memiliki endpoint terpisah, namun rating/ulasan khusus penyelenggara (organizer) pada Open Trip belum memiliki endpoint persistent di modul `community` BE-2.

---

## 2. Catatan Tambahan Berkas FE yang Dipertahankan Utuh (0 Diff)

Sesuai kesepakatan pengerjaan agar tidak memodifikasi file FE di luar scope Open Trip reintegration, 3 pekerjaan berikut dicatat untuk dikerjakan oleh pemilik modul masing-masing:

### 2.1 Moderasi Admin Web pada [`web-admin/src/components/OpenTripsSubTab.tsx`](file:///D:/WISGO/web-admin/src/components/OpenTripsSubTab.tsx)
- **Temuan Saat Ini (0 diff):** Komponen masih mengandalkan penyimpanan repo lokal/mock (`OpenTripsRepo`, `OpenTripOrganizersRepo`, `OpenTripTransactionsRepo`, `PackingTemplatesRepo` dari `../services/dbRepository` dan `MASTER_DESTINATION_CATEGORIES` dari `../data/mockDestinations`). Hanya jembatan chat (`fetchTripChatMessagesWithBridge`, `purgeExpiredTripChatsWithBridge`) yang memanggil `../services/api`.
- **Aksi Lanjutan (FS-1 + BE-2):**
  1. Sambungkan tab `monitoring_cards`, `organizers_verification`, dan `transactions_recap` ke endpoint BE-2 (`GET /api/v1/community/shared-trips`, `GET /api/v1/community/shared-trips/:id`, `GET /api/v1/community/shared-trips/:id/payments`, `GET /api/v1/community/shared-trips/:id/host-arrival`).
  2. Sambungkan tab `packing_templates` ke endpoint kategori RBAC Admin BE-2 (`GET/POST/PUT/DELETE /api/v1/admin/community/categories` dengan header `Authorization: Bearer <admin_dispar|pokdarwis JWT>`).
  3. Selaraskan mekanisme moderasi status trip/organizer (`pending_admin` -> `approved`/`rejected`) dengan endpoint verifikasi Admin BE-2 saat endpoint moderasi di backend disepakati tim.

### 2.2 Scan QR E-Ticket Open Trip pada [`mobile/lib/features/qr_scanner/presentation/widgets/qr_scanner_sheet.dart`](file:///D:/WISGO/mobile/lib/features/qr_scanner/presentation/widgets/qr_scanner_sheet.dart)
- **Temuan Saat Ini (0 diff):** [`QrScannerSheet`](file:///D:/WISGO/mobile/lib/features/qr_scanner/presentation/widgets/qr_scanner_sheet.dart#L19-L41) saat ini hanya melayani check-in Paspor Digital Minang berdasarkan QR plakat destinasi (`GamificationService.instance`, `PassportSpotItem`, validasi GPS $\le 200\text{ m}$). Belum ada deteksi kode E-Ticket Open Trip (`TKT-...`) atau integrasi ke pencairan Escrow Host.
- **Aksi Lanjutan (FE-2):**
  - Tambahkan mode scan khusus E-Ticket peserta (baik melalui parameter mode pada `QrScannerSheet` maupun scanner terdedikasi di panel Host `HostEscrowSheet`) yang mengirim kode hasil scan (`qr_ticket_code`) ke `ApiService.redeemOpenTripEscrow(...)` (`POST /api/v1/community/shared-trips/:id/payments/:payment_id/redeem`).

### 2.3 Reset `TripETicketStore` saat Logout ([`saved_places_screen.dart`](file:///D:/WISGO/mobile/lib/features/saved/presentation/screens/saved_places_screen.dart#L11089-L11100) & [`trip_eticket_store.dart`](file:///D:/WISGO/mobile/lib/features/trip_planner/services/trip_eticket_store.dart))
- **Temuan Saat Ini (0 diff pada flow logout):** Pada `onConfirmLogout` di `saved_places_screen.dart` baris `11089-11100`, aplikasi memanggil `ApiService.logout()`, `AuthSession.instance.setGuestMode()`, dan `_joinedOpenTripIds.clear()`, namun **belum mereset `TripETicketStore.instance`** dan [`TripETicketStore`](file:///D:/WISGO/mobile/lib/features/trip_planner/services/trip_eticket_store.dart#L43-L68) belum memiliki method `clear()`.
- **Risiko:** E-Ticket yang pernah diterbitkan pada sesi sebelumnya dapat tetap tampil di tab Profil/Notifikasi setelah pengguna logout atau berpindah akun di perangkat yang sama.
- **Aksi Lanjutan (FE-2):**
  1. Tambahkan `void clear()` di [`trip_eticket_store.dart`](file:///D:/WISGO/mobile/lib/features/trip_planner/services/trip_eticket_store.dart) untuk mengosongkan `_tickets`, menyetel `_lastIssuedTicket = null`, lalu memanggil `notifyListeners()`.
  2. Panggil `TripETicketStore.instance.clear()` serta `_userOpenTripPayments.clear()` di dalam callback `onConfirmLogout` pada `saved_places_screen.dart`.
