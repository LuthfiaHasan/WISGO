# LAPORAN PRAKTIK KERJA LAPANGAN

<div align="center">

*(Sisipkan Logo Politeknik Negeri Padang di sini)*

**PT Flash Tech Indonesia**

Pelaksanaan PKL: [Tanggal Mulai PKL] s/d [Tanggal Selesai PKL]

**Disusun Oleh:**  
**Luthfia Hasan** *(sesuaikan nama lengkap)*  
**[NIM Anda]**

**PROGRAM STUDI D4 TEKNOLOGI REKAYASA PERANGKAT LUNAK**  
**JURUSAN TEKNOLOGI INFORMASI**  
**POLITEKNIK NEGERI PADANG**  
**2026** *(sesuaikan tahun)*

</div>

---

## HALAMAN PENGESAHAN

**LAPORAN PRAKTIK KERJA LAPANGAN**

- **Judul:** Pengembangan Layanan Backend pada Aplikasi Travel.in dan WISGO di PT Flash Tech Indonesia

**Penyusun:**
- **Nama Lengkap:** Luthfia Hasan *(sesuaikan nama lengkap)*
- **NIM:** [NIM Anda]
- **Program Studi:** D4 Teknologi Rekayasa Perangkat Lunak
- **Jurusan:** Teknologi Informasi
- **No. Telp/HP:** [No. HP Anda]
- **Email:** luthfiahasana853@gmail.com

- **Waktu Pelaksanaan:** [Tanggal Mulai] s/d [Tanggal Selesai]

**Tempat Pelaksanaan:**
- **Nama Perusahaan:** PT Flash Tech Indonesia
- **Alamat Perusahaan:** Komplek Archivelo Residence Blok A.07, Kota Padang, Sumatera Barat

Padang, [Tanggal Pengesahan]

| Pembimbing Jurusan | Pembimbing Perusahaan |
| :---: | :---: |
| <br><br><br> | <br><br><br> |
| **[Nama Dosen Pembimbing Jurusan]**<br>NIP. [NIP Dosen Pembimbing] | **[Nama Pembimbing Perusahaan]** *(mis. Abdul Latif / Yudi Siswanto)*<br>[Jabatan, mis. Chief Technology Officer] |

<div align="center">

**Mengesahkan,**  
**Koordinator Program Studi**  
**Teknologi Rekayasa Perangkat Lunak**

<br><br><br>

**Meri Azmi, S.T., M.Cs**  
NIP. 19810629 200604 2 001

</div>

---

## HALAMAN PERNYATAAN

**LAPORAN PRAKTIK KERJA LAPANGAN**

**PENGEMBANGAN LAYANAN BACKEND PADA APLIKASI TRAVEL.IN DAN WISGO DI PT FLASH TECH INDONESIA**

**LUTHFIA HASAN** *(sesuaikan nama lengkap)*  
**[NIM Anda]**

Dinyatakan lulus setelah diseminarkan di depan tim penguji  
Pada tanggal: [Tanggal Seminar]

**Tim Penguji:**

| Dosen Pembimbing | Dosen Penguji |
| :---: | :---: |
| <br><br><br> | <br><br><br> |
| **[Nama Dosen Pembimbing]**<br>NIP. [NIP Dosen Pembimbing] | **[Nama Dosen Penguji]**<br>NIP. [NIP Dosen Penguji] |

<div align="center">

**Mengetahui,**  
**Ketua Jurusan Teknologi Informasi**

<br><br><br>

**Dr. Ir. Yuhefizar, S.Kom., M.Kom**  
NIP. 19760113 200604 1 002

</div>

---

## ABSTRAK

Praktik Kerja Lapangan (PKL) merupakan mata kuliah wajib di Politeknik Negeri Padang yang bertujuan untuk memberikan pengalaman praktis kepada mahasiswa dalam menerapkan ilmu yang telah dipelajari di bangku perkuliahan ke dalam dunia industri secara nyata. Laporan ini membahas pelaksanaan PKL yang dilaksanakan di **PT Flash Tech Indonesia**, sebuah perusahaan penyedia solusi teknologi informasi dan transformasi digital yang berfokus pada pengembangan perangkat lunak (*software & application development*), integrasi API, keamanan siber, serta infrastruktur digital. Perusahaan ini berlokasi di Komplek Archivelo Residence Blok A.07, Kota Padang, Sumatera Barat. Kegiatan PKL dilaksanakan secara *Work From Office* (WFO) pada periode [Tanggal Mulai] hingga [Tanggal Selesai].

Selama pelaksanaan PKL, penulis berperan sebagai **Backend Developer** yang terlibat dalam pengembangan dua proyek perangkat lunak, yaitu **Travel.in** dan **WISGO**. Pada proyek **Travel.in**, penulis berkontribusi dalam pengembangan layanan backend untuk aplikasi pemesanan tiket travel yang mencakup perancangan basis data, autentikasi pengguna, manajemen rute, jadwal, armada dan ketersediaan kursi, serta alur pemesanan tiket. Selanjutnya, pada proyek **WISGO** (*Ekosistem Wisata Pintar Sumatera Barat*), penulis berperan sebagai *Backend 1 (BE-1 — Core & Spasial)* menggunakan bahasa pemrograman **Go (Gin Framework)** dan **PostgreSQL/PostGIS (Supabase)** dengan penerapan *Clean 3-Layer Architecture* (*DTO, Repository, Service, Handler*). Modul yang dikembangkan meliputi katalog 20 destinasi prioritas dan master kategori, indikator medan, tarif resmi Perda, usulan destinasi *hidden gem* dan verifikasi admin, laporan penutupan destinasi (*closure report*), panorama 360° dan 4 pin *hotspot*, integrasi cuaca *real-time* (WeatherAPI.com), layanan spasial PostGIS (*along-the-route/Shunlu*, *nearby*, peta mikro, *TSP optimizer*), mitigasi bencana jalur ekstrem terintegrasi berita RSS Antara Sumbar, fitur darurat SOS dan peta *offline*, serta modul pelaporan pungli dan pengujian 38 *endpoint* API menggunakan Thunder Client. Hasil pelaksanaan PKL menunjukkan bahwa mahasiswa berhasil menerapkan keilmuan rekayasa perangkat lunak secara langsung, meningkatkan kompetensi teknis pengembangan *backend*, serta membangun kemampuan kolaborasi tim di lingkungan industri profesional.

**Kata Kunci:** Praktik Kerja Lapangan (PKL), Backend Developer, RESTful API, Go (Gin), PostgreSQL/PostGIS, Travel.in, WISGO

---

## KATA PENGANTAR

Puji dan syukur penulis panjatkan ke hadirat Allah SWT atas segala rahmat, taufik, dan hidayah-Nya sehingga penulis dapat menyelesaikan penyusunan Laporan Praktik Kerja Lapangan (PKL) ini dengan baik dan tepat waktu.

Laporan ini disusun sebagai bentuk pertanggungjawaban dan dokumentasi dari seluruh rangkaian kegiatan yang telah dilaksanakan selama mengikuti Praktik Kerja Lapangan di **PT Flash Tech Indonesia**. Penulis menyadari bahwa keberhasilan pelaksanaan PKL dan penyusunan laporan ini tidak terlepas dari bantuan, bimbingan, arahan, serta dukungan dari berbagai pihak. Oleh karena itu, pada kesempatan ini penulis menyampaikan ucapan terima kasih yang sebesar-besarnya kepada:

1. Bapak **Yudi Siswanto**, selaku *Chief Executive Officer* (CEO) PT Flash Tech Indonesia yang telah memberikan kesempatan kepada penulis untuk melaksanakan PKL.
2. Bapak **Abdul Latif**, selaku *Chief Technology Officer* (CTO) PT Flash Tech Indonesia, serta Bapak **Muhamad Ansorr**, selaku *Chief Product Officer* (CPO) PT Flash Tech Indonesia, atas arahan teknis dan bimbingan selama pengerjaan proyek.
3. Bapak/Ibu **[Nama Pembimbing Perusahaan]**, selaku pembimbing lapangan di PT Flash Tech Indonesia yang telah membimbing dan mengevaluasi kinerja penulis selama kegiatan PKL berlangsung.
4. Seluruh karyawan dan rekan tim pengembangan di PT Flash Tech Indonesia atas kerja sama, kolaborasi, serta suasana kerja yang suportif.
5. Bapak **Dr. Ir. Yuhefizar, S.Kom., M.Kom**, selaku Ketua Jurusan Teknologi Informasi Politeknik Negeri Padang.
6. Ibu **Meri Azmi, S.T., M.Cs**, selaku Koordinator Program Studi D4 Teknologi Rekayasa Perangkat Lunak Politeknik Negeri Padang.
7. Bapak/Ibu **[Nama Dosen Pembimbing Jurusan]**, selaku Dosen Pembimbing Praktik Kerja Lapangan yang telah memberikan arahan dalam penyusunan laporan ini.
8. Orang tua dan keluarga tercinta atas doa, dukungan moral, material, dan motivasi yang tiada henti selama penulis menempuh pendidikan dan melaksanakan PKL.
9. Rekan-rekan mahasiswa PKL yang telah berjuang dan berkolaborasi bersama dalam menyelesaikan proyek selama masa magang.

Penulis menyadari bahwa laporan ini masih memiliki kekurangan. Oleh karena itu, kritik dan saran yang membangun sangat penulis harapkan demi penyempurnaan di masa mendatang. Semoga laporan ini dapat memberikan manfaat bagi pembaca dan civitas akademika Politeknik Negeri Padang.

Padang, [Tanggal Penyusunan]

**Luthfia Hasan** *(sesuaikan nama lengkap)*

---

## DAFTAR ISI

*(Perbarui nomor halaman secara otomatis di Microsoft Word setelah layout selesai)*

- HALAMAN PENGESAHAN
- HALAMAN PERNYATAAN
- ABSTRAK
- KATA PENGANTAR
- DAFTAR ISI
- DAFTAR GAMBAR
- DAFTAR LAMPIRAN
- **BAB I PENDAHULUAN**
  - 1.1 Latar Belakang
  - 1.2 Tujuan dan Manfaat
  - 1.3 Informasi PKL
- **BAB II TINJAUAN PERUSAHAAN**
  - 2.1 Sejarah Perusahaan Tempat PKL
  - 2.2 Kegiatan Perusahaan Tempat PKL
  - 2.3 Portofolio Perusahaan Tempat PKL
  - 2.4 Struktur Perusahaan Tempat PKL
  - 2.5 Sistem Kerja di Tempat PKL
- **BAB III HASIL PELAKSANAAN PRAKTIK KERJA LAPANGAN**
  - 3.1 Aktivitas Selama Praktik Kerja Lapangan
  - 3.2 Keterlibatan Proyek
  - 3.3 Kendala yang Ditemui dan Pemecahannya
  - 3.4 Teori yang Diterapkan Selama Praktik Kerja Lapangan
  - 3.5 Analisis dan Pembahasan PKL
- **BAB IV PENUTUP**
  - 4.1 Kesimpulan
  - 4.2 Saran
- DAFTAR PUSTAKA
- LAMPIRAN

---

## DAFTAR GAMBAR

*(Sesuaikan dengan gambar/screenshot yang kamu sisipkan di Word)*

- Gambar II.1 Website Resmi PT Flash Tech Indonesia
- Gambar II.2 Portofolio Sistem Operasional Kopi Pablo
- Gambar II.3 Portofolio Proyek Travel.in
- Gambar II.4 Portofolio Ekosistem Wisata Pintar WISGO
- Gambar II.5 Struktur Organisasi PT Flash Tech Indonesia
- Gambar II.6 Dokumentasi Briefing Harian di PT Flash Tech Indonesia
- Gambar II.7 Dokumentasi Event Youth Festival (24–25 Oktober)
- Gambar II.8 Dokumentasi Presentasi Proyek
- Gambar III.1 Rancangan Skema Basis Data & Endpoint Aplikasi Travel.in
- Gambar III.2 Pengujian API Pemesanan Tiket Travel.in
- Gambar III.3 Struktur Proyek Clean 3-Layer Architecture Backend WISGO (Go Gin)
- Gambar III.4 Proses Migrasi Database & Seeder PostgreSQL/Supabase WISGO
- Gambar III.5 Hasil Pengujian Endpoint Katalog Destinasi, Indikator Medan & Cuaca Live WeatherAPI
- Gambar III.6 Hasil Pengujian Endpoint Usulan Hidden Gem & Verifikasi Admin
- Gambar III.7 Hasil Pengujian Endpoint Panorama 360° & 4 Hotspot Pin
- Gambar III.8 Hasil Pengujian Endpoint Spasial PostGIS (Shunlu, Nearby & TSP)
- Gambar III.9 Hasil Pengujian Endpoint Radar Jalur Ekstrem, Berita RSS Antara Sumbar & SOS Darurat
- Gambar III.10 Hasil Pengujian Endpoint Lapor Pungli & Smart QR
- Gambar III.11 Koleksi 38 Request Pengujian API Thunder Client & Hasil Automated Unit Test Go

---

## DAFTAR LAMPIRAN

- Lampiran 1. Surat Permohonan PKL
- Lampiran 2. Sertifikat / Surat Keterangan Telah Melaksanakan PKL
- Lampiran 3. Logbook Harian PKL
- Lampiran 4. Lembar Penilaian dari Pembimbing Lapangan
- Lampiran 5. Dokumentasi Kegiatan PKL (Briefing Harian, Event Youth Festival 24–25 Oktober, Presentasi Proyek)
- Lampiran 6. Peta Lokasi Tempat PKL (PT Flash Tech Indonesia)

---

# BAB I  
# PENDAHULUAN

## 1.1 Latar Belakang

Politeknik Negeri Padang merupakan institusi pendidikan vokasional yang berorientasi pada profesionalisme dalam penguasaan serta penerapan ilmu pengetahuan dan teknologi. Sistem pendidikan yang diterapkan mengintegrasikan pembelajaran teori di kelas, praktik terapan di laboratorium, serta praktik langsung di dunia industri. Pendekatan ini dirancang agar mahasiswa bersifat aplikatif dan adaptif terhadap perkembangan teknologi dan kebutuhan dunia usaha serta industri, sehingga mampu menghasilkan lulusan yang kompeten dan siap bersaing di dunia kerja.

Program Praktik Kerja Lapangan (PKL) pada Program Studi D4 Teknologi Rekayasa Perangkat Lunak (TRPL), Jurusan Teknologi Informasi, dilaksanakan sebagai sarana bagi mahasiswa untuk mengimplementasikan pengetahuan akademik pada lingkungan kerja yang sesungguhnya. Selain menjadi bagian integral dari kurikulum pendidikan vokasi, kegiatan PKL juga merupakan salah satu syarat akademik untuk memperoleh gelar Sarjana Terapan. Melalui PKL, mahasiswa tidak hanya mengasah keterampilan teknis (*hard skill*), tetapi juga melatih sikap profesional, manajemen waktu, komunikasi, serta kerja sama tim (*soft skill*).

Berdasarkan pertimbangan relevansi bidang keilmuan dengan kompetensi rekayasa perangkat lunak, penulis memilih untuk melaksanakan kegiatan Praktik Kerja Lapangan di **PT Flash Tech Indonesia**. Perusahaan ini merupakan perusahaan teknologi informasi yang berdomisili di Kota Padang, Sumatera Barat, dan berfokus pada penyediaan solusi transformasi digital meliputi *full-stack product engineering*, pengembangan aplikasi web dan seluler, perancangan *backend API* dan integrasi sistem, keamanan siber (*cyber security*), infrastruktur *cloud*, *data engineering*, serta konsultasi teknologi informasi.

Penulis memilih PT Flash Tech Indonesia sebagai tempat PKL karena bidang usaha perusahaan tersebut selaras dengan Program Studi D4 Teknologi Rekayasa Perangkat Lunak. Di perusahaan ini, mahasiswa dilibatkan secara langsung dalam proyek nyata dengan bimbingan praktisi berpengalaman, mulai dari proyek aplikasi pemesanan tiket travel (**Travel.in**) hingga pengembangan ekosistem wisata pintar Sumatera Barat (**WISGO**). Pengalaman menangani peran sebagai **Backend Developer** pada dua proyek tersebut memberikan pemahaman mendalam mengenai perancangan arsitektur layanan backend, pengelolaan basis data relasional maupun spasial, integrasi layanan pihak ketiga, pengujian API, serta kolaborasi lintas divisi dalam siklus pengembangan perangkat lunak di dunia industri.

## 1.2 Tujuan dan Manfaat

### 1.2.1 Tujuan PKL
Tujuan yang ingin dicapai dalam pelaksanaan Praktik Kerja Lapangan ini adalah sebagai berikut:
1. Meningkatkan kompetensi mahasiswa dalam merancang, membangun, dan menguji layanan perangkat lunak berdasarkan kebutuhan nyata di dunia industri.
2. Memberikan pengalaman kerja secara langsung kepada mahasiswa dalam menerapkan keilmuan perkuliahan, khususnya di bidang *backend development*, basis data, dan rekayasa perangkat lunak.
3. Mengembangkan kemampuan teknis mahasiswa dalam membangun *RESTful API*, mengelola basis data relasional dan spasial (PostgreSQL/PostGIS), menerapkan *clean architecture*, serta mengintegrasikan layanan eksternal pada proyek **Travel.in** dan **WISGO**.
4. Membiasakan mahasiswa dengan budaya kerja profesional di lingkungan kantor, meliputi disiplin jam kerja, pelaporan progres harian (*daily briefing*), komunikasi lintas tim (*frontend*, *fullstack*, dan *backend*), serta presentasi hasil proyek.
5. Menambah wawasan mahasiswa mengenai standar kualitas kode, manajemen versi (*version control*) menggunakan Git/GitHub, serta alur pengembangan perangkat lunak di perusahaan teknologi informasi.

### 1.2.2 Manfaat PKL
Manfaat yang diperoleh dari pelaksanaan Praktik Kerja Lapangan ini antara lain:
1. Mahasiswa memperoleh pengalaman dan keterampilan teknis baru dalam membangun layanan *backend* skala produksi menggunakan Go (Gin Framework), PostgreSQL/PostGIS (Supabase), migrasi database terstruktur, serta pengujian API otomatis dan manual.
2. Mahasiswa memahami secara langsung alur integrasi antara layanan *backend*, aplikasi *mobile*, dan *web admin* dalam dua domain bisnis yang berbeda, yaitu pemesanan tiket travel (**Travel.in**) dan pariwisata pintar (**WISGO**).
3. Mahasiswa mendapatkan gambaran nyata mengenai tantangan teknis dan non-teknis di dunia kerja serta cara memecahkannya secara sistematis.
4. Meningkatkan rasa percaya diri, kemampuan komunikasi saat presentasi proyek, serta kesiapan mahasiswa dalam bekerja secara kolaboratif di lingkungan tim pengembangan perangkat lunak profesional.

## 1.3 Informasi PKL

### 1.3.1 Nama Perusahaan
**PT Flash Tech Indonesia** merupakan perusahaan penyedia solusi teknologi informasi dan mitra transformasi digital (*Your Technology Partner*) yang bergerak di bidang pengembangan perangkat lunak (*web*, *mobile*, dan *backend API*), integrasi sistem dan otomasi, keamanan siber (*cyber security*), manajemen infrastruktur *cloud*, *data engineering*, desain UI/UX, serta konsultasi IT.

### 1.3.2 Alamat Tempat PKL
PT Flash Tech Indonesia beralamat di **Komplek Archivelo Residence Blok A.07, Kota Padang, Sumatera Barat**, dengan situs resmi [https://flashtech.co.id](https://flashtech.co.id), email `support@flashtech.co.id`, dan kontak telepon/WhatsApp `+62 811-6606-7776`.

### 1.3.3 Waktu Pelaksanaan PKL
Pelaksanaan Praktik Kerja Lapangan (PKL) dilaksanakan dari tanggal **[Tanggal Mulai PKL]** sampai dengan **[Tanggal Selesai PKL]** dengan jam kerja kantor pukul **09.00 hingga 17.00 WIB**.

### 1.3.4 Pembimbing PKL
Selama melaksanakan kegiatan Praktik Kerja Lapangan di PT Flash Tech Indonesia, penulis berada di bawah arahan manajemen perusahaan yang dipimpin oleh Bapak **Yudi Siswanto** selaku *Chief Executive Officer* (CEO), Bapak **Abdul Latif** selaku *Chief Technology Officer* (CTO), dan Bapak **Muhamad Ansorr** selaku *Chief Product Officer* (CPO), serta dibimbing secara langsung oleh **[Nama Pembimbing Lapangan & Jabatan]** selaku pembimbing perusahaan. Dari pihak kampus, penulis dibimbing oleh **[Nama Dosen Pembimbing Jurusan]** selaku Dosen Pembimbing PKL.

### 1.3.5 Jumlah Mahasiswa PKL
Jumlah mahasiswa Politeknik Negeri Padang Jurusan Teknologi Informasi yang melaksanakan PKL di PT Flash Tech Indonesia pada periode ini berjumlah **[Jumlah]** orang, yaitu:
1. **Luthfia Hasan** *(sesuaikan nama lengkap)* — [NIM], Program Studi D4 Teknologi Rekayasa Perangkat Lunak.
2. **[Nama Rekan PKL 2]** — [NIM], Program Studi [Prodi].
3. **[Nama Rekan PKL 3]** — [NIM], Program Studi [Prodi].
4. *(Tambahkan/hapus sesuai jumlah sebenarnya)*

---

# BAB II  
# TINJAUAN PERUSAHAAN

## 2.1 Sejarah Perusahaan Tempat PKL

**PT Flash Tech Indonesia** merupakan perusahaan teknologi informasi yang berkedudukan di Kota Padang, Sumatera Barat, beralamat di Komplek Archivelo Residence Blok A.07, Padang. Perusahaan ini hadir sebagai mitra transformasi digital (*Your Technology Partner*) dengan slogan *"Technology moves fast. We move with you."* yang berkomitmen membantu berbagai skala bisnis—mulai dari UMKM hingga perusahaan skala *enterprise* dan instansi—dalam mengadopsi solusi perangkat lunak, keamanan sistem, serta infrastruktur digital yang modern dan andal.

Sebagai entitas bisnis teknologi yang terdaftar secara resmi dan memiliki identitas bisnis global (nomor D-U-N-S), PT Flash Tech Indonesia terus memperluas kapabilitas rekayasa perangkat lunaknya, termasuk dalam pengujian implementasi standar Open API Pembayaran Nasional (SNAP) serta pembangunan berbagai platform digital kustom. Selain melayani kebutuhan klien, PT Flash Tech Indonesia juga aktif membuka program magang (*internship*) bagi mahasiswa dan talenta muda di bidang *software development*, *UI/UX design*, *digital marketing*, dan *multimedia* sebagai kontribusi dalam pengembangan SDM teknologi di Sumatera Barat dan Indonesia.

*(Sisipkan Gambar II.1 Website Resmi PT Flash Tech Indonesia di sini)*  
**Gambar II.1 Website Resmi PT Flash Tech Indonesia**

### Visi, Misi, dan Nilai Perusahaan
- **Visi PT Flash Tech Indonesia:**  
  *"Menjadi mitra teknologi terdepan bagi bisnis di Indonesia dan sekitarnya."*
- **Misi PT Flash Tech Indonesia:**  
  *"Memberdayakan bisnis dengan solusi digital inovatif yang mendorong pertumbuhan dan transformasi."*
- **Nilai-Nilai Perusahaan (*Core Values*):**
  1. ***Excellence* (Kualitas Terbaik):** Mengutamakan standar mutu tinggi dalam setiap produk dan layanan teknologi yang dihasilkan.
  2. ***Innovation* (Inovasi):** Terus beradaptasi dengan perkembangan teknologi terkini untuk menghadirkan solusi digital yang relevan.
  3. ***Integrity* (Integritas):** Menjunjung tinggi kejujuran, transparansi, keamanan data, dan profesionalisme dalam bermitra.
  4. ***Customer Focus* (Berfokus pada Pelanggan):** Memastikan setiap solusi dirancang sesuai kebutuhan nyata pengguna dan tujuan bisnis klien.

## 2.2 Kegiatan Perusahaan Tempat PKL

PT Flash Tech Indonesia memiliki fokus utama pada penyediaan layanan teknologi informasi yang menyeluruh (*end-to-end digital solutions*). Kegiatan dan layanan utama perusahaan meliputi:

1. ***Full-Stack Product Engineering & Software Development***  
   Layanan perancangan, pembangunan, dan peningkatan skala aplikasi modern yang mencakup pengembangan aplikasi web dan *enterprise*, aplikasi seluler (*mobile apps* berbasis Flutter dan React Native), pengembangan layanan *Backend API & Microservices*, hingga produk *Software as a Service* (SaaS) dengan dukungan *cloud-native architecture*, otomasi *CI/CD*, dan optimasi performa.
2. ***API Integration & System Automation***  
   Layanan integrasi sistem internal perusahaan maupun layanan pihak ketiga untuk mempercepat proses bisnis, seperti integrasi *payment gateway* (SNAP, Midtrans, Xendit), sistem ERP, POS, HRIS, serta otomasi alur operasional.
3. **Infrastruktur Digital & *Cloud Management***  
   Layanan pengelolaan server, pemantauan *cloud* (*cloud monitoring*), pemeliharaan sistem (*maintenance* dan dukungan teknis), serta manajemen *backup & disaster recovery* guna menjaga ketersediaan sistem bisnis klien.
4. ***Cybersecurity & Compliance***  
   Layanan perlindungan aset digital dan keamanan aplikasi meliputi audit keamanan sistem, *penetration testing*, pengamanan infrastruktur *cloud*, serta pendampingan kesiapan standar kepatuhan seperti ISO 27001 dan GDPR.
5. ***Data Engineering, UI/UX Design, & IT Consulting***  
   Layanan pengembangan *data pipeline* (ETL) dan analitik data untuk wawasan bisnis, riset pengguna beserta perancangan antarmuka (*wireframing* dan *prototyping* UI/UX), serta layanan konsultasi arsitektur teknologi dan perencanaan transformasi digital.

## 2.3 Portofolio Perusahaan Tempat PKL

PT Flash Tech Indonesia telah mengembangkan dan terlibat dalam berbagai proyek digital yang mencerminkan kompetensi perusahaan di bidang teknologi informasi. Beberapa portofolio dan proyek yang dikerjakan di perusahaan antara lain:

### 1. Sistem Operasional Tuktuk — Kopi Pablo
PT Flash Tech Indonesia menjalin kerja sama digital bersama **Kopi Pablo** dalam pengembangan sistem operasional Tuktuk yang mencakup manajemen transaksi, pengelolaan operasional lapangan, serta pemanfaatan data berbasis *barcode* untuk meningkatkan efisiensi pencatatan dan pelaporan bisnis secara *real-time*.

*(Sisipkan Gambar II.2 Portofolio Sistem Operasional Kopi Pablo di sini)*  
**Gambar II.2 Portofolio Sistem Operasional Kopi Pablo**

### 2. Integrasi Standar Open API Pembayaran (SNAP)
Sebagai bagian dari layanan *API Integration & System Automation*, PT Flash Tech Indonesia berpengalaman dalam integrasi *payment gateway* dan pengujian implementasi standar Open API Pembayaran Nasional (SNAP) sesuai rekomendasi ASPI untuk mendukung transaksi digital yang aman dan terstandarisasi.

### 3. Travel.in (Platform Pemesanan Tiket Travel)
**Travel.in** merupakan proyek aplikasi pemesanan tiket travel yang dikembangkan untuk mempermudah proses pencarian rute perjalanan, melihat jadwal keberangkatan serta ketersediaan kursi armada, hingga melakukan pemesanan tiket travel secara daring. Proyek ini menuntut keandalan layanan *backend* dalam mengelola data rute, armada, jadwal, kursi, dan transaksi pemesanan pengguna.

*(Sisipkan Gambar II.3 Portofolio Proyek Travel.in di sini)*  
**Gambar II.3 Portofolio Proyek Travel.in**

### 4. WISGO (Ekosistem Wisata Pintar Sumatera Barat)
**WISGO** merupakan platform ekosistem pariwisata pintar (*Smart Tourism*) untuk 19 Kabupaten/Kota di Sumatera Barat yang memadukan aplikasi *mobile* (Flutter), *Web Admin Dashboard* (TypeScript/React), dan layanan *Backend API* (Go Gin + PostgreSQL/PostGIS). Platform ini menyediakan eksplorasi destinasi wisata beserta 5 indikator medan, tarif resmi Perda (*Fair-Price Barometer*), tur virtual panorama 360° dengan 4 pin *hotspot*, informasi cuaca *real-time*, navigasi spasial searah rute (*Shunlu*), mitigasi bencana jalur ekstrem beserta fitur SOS dan peta *offline*, pelaporan pungli, serta fitur komunitas dan gamifikasi pariwisata.

*(Sisipkan Gambar II.4 Portofolio Ekosistem Wisata Pintar WISGO di sini)*  
**Gambar II.4 Portofolio Ekosistem Wisata Pintar WISGO**

## 2.4 Struktur Perusahaan Tempat PKL

Struktur organisasi PT Flash Tech Indonesia dirancang secara ramping dan kolaboratif agar mendukung kecepatan inovasi dan koordinasi antar tim dalam pengembangan produk digital.

```mermaid
flowchart TD
    CEO["Chief Executive Officer (CEO)<br/>Yudi Siswanto"]
    CTO["Chief Technology Officer (CTO)<br/>Abdul Latif"]
    CPO["Chief Product Officer (CPO)<br/>Muhamad Ansorr"]
    BD["Divisi Business Development"]
    DEV["Tim Software Development<br/>(Backend, Frontend, Mobile, QA)"]
    DM["Divisi Digital Marketing & Content"]
    CRE["Divisi Creative Graphic & Multimedia"]

    CEO --> CTO
    CEO --> CPO
    CEO --> BD
    CTO --> DEV
    CPO --> DEV
    CPO --> DM
    CPO --> CRE
```

*(Salin/ekspor bagan di atas sebagai gambar atau gunakan bagan resmi dari perusahaan)*  
**Gambar II.5 Struktur Organisasi PT Flash Tech Indonesia**

Adapun uraian tugas dan tanggung jawab masing-masing bagian di PT Flash Tech Indonesia adalah sebagai berikut:

1. ***Chief Executive Officer* (CEO) — Yudi Siswanto**  
   Bertanggung jawab atas arah strategis perusahaan secara keseluruhan, penentuan visi dan misi jangka panjang, pengambilan keputusan strategis, pengawasan operasional lintas divisi, serta menjalin hubungan kemitraan strategis dengan klien maupun pemangku kepentingan.
2. ***Chief Technology Officer* (CTO) — Abdul Latif**  
   Bertanggung jawab memimpin strategi teknologi, arsitektur sistem, pemilihan *tech stack*, standar keamanan siber, infrastruktur *cloud*, serta membimbing tim rekayasa perangkat lunak agar setiap proyek memenuhi standar kualitas, skalabilitas, dan keamanan industri.
3. ***Chief Product Officer* (CPO) — Muhamad Ansorr**  
   Bertanggung jawab atas perencanaan visi produk, penyusunan *roadmap* dan spesifikasi kebutuhan fitur (*Product Requirements Document*), evaluasi pengalaman pengguna (UX), serta memastikan produk yang dibangun tim pengembang selaras dengan kebutuhan pasar dan klien.
4. **Divisi *Software Development***  
   Bertanggung jawab dalam proses implementasi teknis perangkat lunak yang meliputi pengembangan *backend* (API dan basis data), *frontend web*, aplikasi *mobile*, integrasi sistem, pengujian perangkat lunak (*testing* dan *debugging*), serta pemeliharaan sistem (*maintenance*).
5. **Divisi *Business Development***  
   Bertanggung jawab menganalisis peluang pasar, membangun relasi bisnis baru, menyusun proposal kerja sama, serta mendukung pertumbuhan kemitraan jangka panjang perusahaan.
6. **Divisi *Digital Marketing & Content Creation***  
   Bertanggung jawab merencanakan dan menjalankan strategi pemasaran digital, pengelolaan media sosial, pembuatan konten edukatif dan promosi, serta peningkatan *brand awareness* perusahaan.
7. **Divisi *Creative Graphic & Multimedia***  
   Bertanggung jawab memproduksi aset visual, desain grafis, materi promosi, serta konten multimedia untuk mendukung kebutuhan *branding* perusahaan maupun proyek klien.

## 2.5 Sistem Kerja di Tempat PKL

### 2.5.1 Jam Kerja, Kehadiran, dan Etika Berpakaian
Sistem kerja yang diterapkan bagi pegawai dan mahasiswa PKL di PT Flash Tech Indonesia adalah sistem *Work From Office* (WFO) secara langsung di kantor perusahaan. Jam kerja berlangsung dari hari **Senin sampai Jumat, pukul 09.00 hingga 17.00 WIB**, dengan waktu istirahat pada pukul **12.00 hingga 13.00 WIB**. Terkait seragam, perusahaan menerapkan ketentuan berpakaian bebas namun tetap sopan, rapi, dan profesional sesuai etika lingkungan kerja. Adapun pencatatan kehadiran dan koordinasi jadwal menyesuaikan dengan ketentuan operasional kantor.

### 2.5.2 Sistem Monitoring, Komunikasi, dan Evaluasi Kerja
Dalam pelaksanaan proyek selama PKL, alur komunikasi, manajemen tugas, dan pelaporan progres dilakukan secara fleksibel menyesuaikan kebutuhan tim dan proyek yang sedang berjalan. Koordinasi tim meliputi:
- ***Daily Briefing* (Briefing Harian):** Dilaksanakan setiap hari kerja di kantor untuk menyampaikan capaian pekerjaan sebelumnya, rencana target pekerjaan hari berjalan, serta mendiskusikan kendala teknis maupun integrasi agar dapat segera diselesaikan bersama.
- **Kolaborasi Teknis & *Version Control*:** Pengelolaan kode sumber dilakukan secara kolaboratif menggunakan **Git dan GitHub** dengan pemisahan *branch* antar peran (*Backend*, *Frontend*, *Fullstack*) serta proses *Pull Request* dan *code review* untuk menjaga stabilitas kode dan mencegah *merge conflict*.
- **Dokumentasi & Pengujian API:** Pertukaran kontrak data antara tim *backend* dan *frontend* didukung oleh dokumen spesifikasi kontrak API (*API Contract*) serta koleksi pengujian API (*Thunder Client* / *Postman*) sehingga setiap fitur dapat dievaluasi secara terukur.
- **Evaluasi & Presentasi Progres:** Secara berkala, tim melakukan presentasi dan demonstrasi proyek di hadapan pembimbing dan pimpinan perusahaan untuk memvalidasi kesesuaian fitur dengan kebutuhan bisnis.

### 2.5.3 Kegiatan Lain di Tempat PKL
Selain aktivitas inti pengembangan perangkat lunak, mahasiswa PKL di PT Flash Tech Indonesia juga terlibat dalam beberapa kegiatan penunjang, antara lain:

1. ***Briefing* Harian (*Daily Briefing*)**  
   Kegiatan rutin setiap hari sebelum atau di sela aktivitas kerja yang diikuti oleh tim dan mahasiswa magang untuk menyelaraskan target harian, memantau progres masing-masing proyek, serta mempercepat penyelesaian hambatan teknis.
   *(Sisipkan Gambar II.6 Dokumentasi Briefing Harian di sini)*  
   **Gambar II.6 Dokumentasi Briefing Harian di PT Flash Tech Indonesia**

2. **Partisipasi *Event Youth Festival* (24–25 Oktober)**  
   Mahasiswa PKL turut berpartisipasi mendukung kegiatan **Youth Festival** yang berlangsung pada tanggal **24–25 Oktober**. Keterlibatan dalam acara ini melatih kemampuan komunikasi publik, kerja sama tim di luar lingkup pemrograman, serta memperkenalkan profil dan karya teknologi di hadapan pengunjung dan komunitas muda.
   *(Sisipkan Gambar II.7 Dokumentasi Event Youth Festival 24–25 Oktober di sini)*  
   **Gambar II.7 Dokumentasi Event Youth Festival (24–25 Oktober)**

3. **Presentasi Proyek (*Project Presentation / Demo*)**  
   Kegiatan pemaparan dan demonstrasi langsung hasil pengembangan proyek (**Travel.in** dan **WISGO**) di hadapan pembimbing, pimpinan, maupun pemangku kepentingan terkait. Pada sesi ini, penulis mempresentasikan arsitektur *backend*, alur data, hasil pengujian *endpoint* API, serta menerima masukan untuk perbaikan sistem lebih lanjut.
   *(Sisipkan Gambar II.8 Dokumentasi Presentasi Proyek di sini)*  
   **Gambar II.8 Dokumentasi Presentasi Proyek**

---

# BAB III  
# HASIL PELAKSANAAN PRAKTIK KERJA LAPANGAN

## 3.1 Aktivitas Selama Praktik Kerja Lapangan

Selama melaksanakan Praktik Kerja Lapangan (PKL) di PT Flash Tech Indonesia, penulis diberi kepercayaan untuk berkontribusi secara langsung sebagai **Backend Developer** pada dua proyek pengembangan aplikasi, yaitu **Travel.in** (aplikasi pemesanan tiket travel) dan **WISGO** (aplikasi ekosistem wisata pintar Sumatera Barat). Pada tahap awal PKL, penulis mengikuti orientasi lingkungan kerja, pengenalan alur kolaborasi tim, serta analisis kebutuhan sistem sebelum mulai merancang dan mengimplementasikan layanan *backend*.

Berikut rincian aktivitas utama yang dilaksanakan selama Praktik Kerja Lapangan berdasarkan urutan proyek dan riwayat pengerjaan:

---

### 3.1.1 Pengembangan Layanan Backend Aplikasi Pemesanan Tiket Travel (`Travel.in`)

#### a. Deskripsi
Pada tahap awal pelaksanaan PKL, penulis terlibat sebagai *Backend Developer* dalam proyek **Travel.in**, yaitu aplikasi pemesanan tiket travel secara daring. Sistem ini dirancang untuk mempermudah calon penumpang dalam mencari rute perjalanan, memeriksa jadwal keberangkatan, melihat ketersediaan kursi pada armada travel, melakukan pemesanan tiket (*booking*), serta memantau status transaksi dan e-tiket. Pada sisi *backend*, penulis bertanggung jawab dalam perancangan struktur basis data relasional, pembuatan *RESTful API* untuk kebutuhan autentikasi pengguna, pengelolaan data master (rute, jadwal, armada, dan kursi), pemrosesan alur pemesanan tiket, serta pengujian fungsionalitas API sebelum diintegrasikan oleh tim *frontend*.

#### b. Lokasi dan Waktu Pelaksanaan Kegiatan
- **Lokasi:** Kantor PT Flash Tech Indonesia
- **Alamat:** Komplek Archivelo Residence Blok A.07, Kota Padang, Sumatera Barat
- **Waktu Pelaksanaan:** 09.00 – 17.00 WIB (Hari Kerja Senin–Jumat, periode awal PKL sebelum proyek WISGO)

#### c. Alasan Melakukan Kegiatan
Proses pemesanan tiket travel secara konvensional sering mengalami kendala seperti pencatatan kursi manual yang rawan bentrok (*double booking*), keterbatasan informasi jadwal keberangkatan secara *real-time*, serta lambatnya konfirmasi ketersediaan armada. Oleh karena itu, diperlukan layanan *backend* yang terpusat, akurat, dan terstruktur agar aplikasi *frontend* (web maupun *mobile*) dapat menyajikan data jadwal, kursi, dan pemesanan tiket secara konsisten dan aman.

#### d. Sifat Pengerjaan
Dilaksanakan secara kolaboratif dalam tim pengembangan proyek (bersama tim *frontend* dan di bawah arahan pembimbing perusahaan), dengan pembagian tugas individu khusus pada modul-modul *backend*.

#### e. Langkah Kerja
1. Menganalisis kebutuhan bisnis dan alur pengguna (*user flow*) aplikasi pemesanan tiket travel, mulai dari pencarian jadwal hingga penerbitan tiket.
2. Merancang struktur skema basis data (*Entity Relationship Diagram*) meliputi tabel pengguna (*users*), rute perjalanan, armada/kendaraan, jadwal keberangkatan, konfigurasi kursi, serta transaksi pemesanan tiket (*bookings/orders*).
3. Membangun *endpoint* *RESTful API* menggunakan *[sebutkan stack Travel.in yang kamu pakai, mis. Laravel / Go / Node.js]* untuk fitur autentikasi & otorisasi pengguna, pencarian rute dan jadwal travel, pengecekan ketersediaan kursi, pembuatan pesanan tiket, serta riwayat pemesanan.
4. Menerapkan validasi input *request*, penanganan status transaksi pemesanan, serta pencegahan pemesanan kursi ganda pada jadwal yang sama.
5. Menyusun dokumentasi *endpoint* API dan melakukan pengujian *request/response* menggunakan *API client* (Postman / Thunder Client) bersama tim *frontend*.

#### f. Hasil Kegiatan
Terbangunnya layanan *backend* *RESTful API* untuk aplikasi pemesanan tiket travel **Travel.in** yang mencakup manajemen rute, jadwal, ketersediaan kursi, autentikasi, serta alur pemesanan tiket yang siap dikonsumsi oleh sisi *frontend* dan telah melalui tahap pengujian fungsionalitas.

*(Sisipkan Gambar III.1 Rancangan Skema Basis Data & Endpoint Aplikasi Travel.in di sini)*  
**Gambar III.1 Rancangan Skema Basis Data & Endpoint Aplikasi Travel.in**

*(Sisipkan Gambar III.2 Pengujian API Pemesanan Tiket Travel.in di sini)*  
**Gambar III.2 Pengujian API Pemesanan Tiket Travel.in**

#### g. Mata Kuliah yang Diimplementasikan
- **Basis Data & Pemrograman Basis Data:** Penerapan normalisasi tabel, relasi *primary key*–*foreign key*, serta kueri data jadwal dan transaksi pemesanan.
- **Pemrograman Web / Pemrograman Berbasis Kerangka Kerja:** Implementasi arsitektur *RESTful API*, *routing*, *controller/handler*, dan manajemen autentikasi.
- **Analisis dan Perancangan Perangkat Lunak:** Pemodelan kebutuhan fungsional, alur bisnis pemesanan tiket, serta kontrak pertukaran data JSON.

#### h. Ilmu yang Didapatkan
Melalui pengerjaan proyek **Travel.in**, penulis memperoleh pengalaman langsung dalam menerjemahkan alur bisnis pemesanan tiket travel ke dalam rancangan skema basis data dan *endpoint* API yang konsisten, memahami pentingnya integritas data transaksi (pencegahan *double booking* kursi), serta melatih komunikasi teknis dengan tim *frontend* terkait format *request* dan *response* API.

---

### 3.1.2 Perancangan Arsitektur Backend Clean 3-Layer & Migrasi Database CLI Proyek `WISGO`

#### a. Deskripsi
Memasuki pengembangan proyek kedua yaitu **WISGO** (*Ekosistem Wisata Pintar Sumatera Barat*), penulis ditugaskan pada peran **Backend 1 (BE-1 — Core & Spasial)** menggunakan bahasa pemrograman **Go (Gin Web Framework v1.10.0)** dan basis data **PostgreSQL dengan ekstensi PostGIS** yang di-hosting pada **Supabase Cloud**. Aktivitas ini mencakup inisialisasi struktur proyek backend, penerapan *Clean 3-Layer Architecture* (*DTO, Repository, Service, Handler*) yang modular di direktori `backend/internal/modules/`, implementasi *middleware* keamanan (*JWT Authentication*, RBAC, *CORS*, *Rate Limiter*, *ETag Caching*, dan *Database Guard*), pembuatan CLI *migration runner*, serta *seeder* data 20 destinasi prioritas Sumatera Barat beserta persistensi tabel `offline_bundles` dan `api_telemetry_logs`.

#### b. Lokasi dan Waktu Pelaksanaan Kegiatan
- **Lokasi:** Kantor PT Flash Tech Indonesia
- **Alamat:** Komplek Archivelo Residence Blok A.07, Kota Padang, Sumatera Barat
- **Waktu Pelaksanaan:** 09.00 – 17.00 WIB (November – Desember 2026)

#### c. Alasan Melakukan Kegiatan
Proyek WISGO dikembangkan secara paralel oleh lima peran pengembang (FE-1, FE-2, FS-1, BE-1, dan BE-2). Tanpa arsitektur yang terpisah secara modular dan sistem migrasi database yang terstandarisasi, pengembangan paralel berisiko tinggi menimbulkan *merge conflict*, ketidakkonsistenan skema tabel, serta kesulitan dalam pemeliharaan dan pengujian kode. Penerapan *Clean 3-Layer Architecture* dan CLI migrasi memastikan setiap modul terisolasi rapi, mudah diuji, dan konsisten di lingkungan pengembangan maupun *cloud* Supabase.

#### d. Sifat Pengerjaan
Dilaksanakan secara individu pada domain kepemilikan **BE-1**, sekaligus berkoordinasi erat dengan **BE-2**, **FE-1**, **FE-2**, dan **FS-1** melalui *GitHub Pull Request* dan sinkronisasi kontrak API.

#### e. Langkah Kerja
1. Menginisialisasi struktur modul Go (`backend/go.mod`, `cmd/api/main.go`, `cmd/migrate`) serta konfigurasi koneksi pool PostgreSQL/PostGIS (`internal/database/db.go`).
2. Membangun *middleware* keamanan terpusat (`internal/middleware/`) meliputi validasi token JWT berbasis peran (*Role-Based Access Control* untuk `tourist`, `vendor`, `admin_dispar`, `pokdarwis`), *rate limiting*, *CORS*, dan proteksi koneksi basis data.
3. Menyusun skrip migrasi SQL bertahap (`backend/migrations/000001_be1_sprint1.sql` hingga migrasi produksi lanjutan) dan *seeder* otomatis untuk 20 destinasi prioritas Sumatera Barat, 5 kategori induk, indikator medan, aturan destinasi, dan tarif resmi Perda.
4. Melakukan *refactoring* dari struktur awal `be1_core` ke *Clean 3-Layer Architecture* per modul domain (`destination`, `scenes360`, `spatial`, `pungli`, `culture_ranking`, `system_core`) lengkap dengan pemisahan *in-memory repository* (untuk pengujian cepat) dan *PostgreSQL repository* (untuk produksi Supabase).
5. Menyelesaikan konflik integrasi *branch* (`dev` dan `dev-integrated`) secara rutin melalui GitHub untuk menjaga kompatibilitas dengan tim FE dan BE-2.

#### f. Hasil Kegiatan
Terbangunnya fondasi *backend* WISGO berbasis Go (Gin) + PostgreSQL/PostGIS yang modular, aman, dan *production-ready*. Seluruh migrasi skema database dan *seeder* berhasil dijalankan pada Supabase Cloud, serta seluruh paket modul lulus kompilasi (`go build ./...`) dan *unit test* (`go test ./...`).

*(Sisipkan Gambar III.3 Struktur Proyek Clean 3-Layer Architecture Backend WISGO di sini)*  
**Gambar III.3 Struktur Proyek Clean 3-Layer Architecture Backend WISGO (Go Gin)**

*(Sisipkan Gambar III.4 Proses Migrasi Database & Seeder PostgreSQL/Supabase WISGO di sini)*  
**Gambar III.4 Proses Migrasi Database & Seeder PostgreSQL/Supabase WISGO**

#### g. Mata Kuliah yang Diimplementasikan
- **Arsitektur Perangkat Lunak & Rekayasa Perangkat Lunak:** Penerapan *Clean 3-Layer Architecture* dan prinsip *separation of concerns*.
- **Sistem Basis Data Lanjut:** Manajemen migrasi skema SQL, *seeding*, indeks spasial PostGIS, serta *connection pooling* PostgreSQL.
- **Keamanan Perangkat Lunak:** Implementasi autentikasi JWT, kontrol akses berbasis peran (RBAC), *rate limiting*, dan sanitasi input.

#### h. Ilmu yang Didapatkan
Penulis memperoleh penguasaan mendalam mengenai pengembangan *backend* menggunakan bahasa Go dan framework Gin, pola arsitektur berlapis yang mudah diuji (*testable*), pengelolaan basis data PostgreSQL *cloud* (Supabase), serta praktik terbaik manajemen *branch* dan resolusi konflik Git pada proyek tim multi-pengembang.

---

### 3.1.3 Pengembangan Modul Destinasi, Indikator Medan, Hidden Gem, Laporan Penutupan, & Integrasi Cuaca Real-Time (`WISGO`)

#### a. Deskripsi
Modul `destination` merupakan inti dari aplikasi WISGO yang menyajikan informasi akurat mengenai destinasi wisata di 19 Kabupaten/Kota Sumatera Barat. Penulis mengembangkan rangkaian *endpoint* CRUD direktori destinasi, pengelolaan 5 master kategori (`Alam & Geopark`, `Budaya & Nagari`, `Hidden Gem`, `Religi`, `Kuliner`), kalkulasi jarak spasial GPS, penyajian 5 indikator medan lapangan (akses kendaraan, tingkat trekking, sinyal seluler, fasilitas toilet/musala, dan kebutuhan pemandu), aturan menjaga tempat, serta *Fair-Price Barometer* (tarif resmi Perda). Selain itu, penulis mengimplementasikan fitur pengajuan destinasi *hidden gem* oleh wisatawan beserta alur verifikasi/kurasi oleh Admin Dispar, layanan laporan penutupan destinasi (*closure report*), serta integrasi informasi cuaca *real-time* (dimulai dari Open-Meteo dan dimigrasi ke **WeatherAPI.com** untuk akurasi dan kestabilan data produksi).

#### b. Lokasi dan Waktu Pelaksanaan Kegiatan
- **Lokasi:** Kantor PT Flash Tech Indonesia
- **Alamat:** Komplek Archivelo Residence Blok A.07, Kota Padang, Sumatera Barat
- **Waktu Pelaksanaan:** 09.00 – 17.00 WIB

#### c. Alasan Melakukan Kegiatan
Wisatawan di Sumatera Barat sering menghadapi ketidakpastian kondisi lapangan (seperti akses jalan, kualitas sinyal, cuaca mendadak, dan penutupan sementara lokasi wisata) serta kurangnya transparansi harga tiket resmi. Fitur usulan *hidden gem* dengan kurasi admin juga dibutuhkan agar potensi wisata baru dari masyarakat dapat terdata tanpa merusak kelestarian lokasi sensitif.

#### d. Sifat Pengerjaan
Dilaksanakan secara individu pada modul `backend/internal/modules/destination/` dengan sinkronisasi kontrak JSON bersama tim Flutter Mobile (FE-1 & FE-2) dan Web Admin (FS-1).

#### e. Langkah Kerja
1. Membangun kueri PostgreSQL lengkap (`postgres_repository.go`) untuk mengambil daftar destinasi, filter berdasarkan `category_id`, serta pengurutan otomatis berdasarkan jarak terdekat dari koordinat GPS pengguna.
2. Mengintegrasikan relasi tabel `indikator_medan`, `aturan_destinasi`, dan `official_tariffs` ke dalam respons detail destinasi (`GET /api/v1/destinations/:id`).
3. Membangun integrasi layanan cuaca *real-time* pada `weather.go` menggunakan Open-Meteo dan kemudian memigrasikannya ke **WeatherAPI.com** lengkap dengan mekanisme *fallback* saat koneksi eksternal terganggu.
4. Mengembangkan alur pengajuan *hidden gem* (`POST /api/v1/destinations/hidden-gem`), daftar antrean kurasi admin (`GET /api/v1/admin/destinations/pending`), serta verifikasi status (`PATCH /api/v1/admin/destinations/:id/verify`) dengan proteksi JWT RBAC.
5. Menambahkan layanan laporan penutupan destinasi (`closure_report.go`) lengkap dengan unggahan bukti gambar agar kondisi penutupan lokasi wisata dapat segera diinformasikan kepada wisatawan.

#### f. Hasil Kegiatan
Seluruh *endpoint* katalog destinasi, filter kategori, indikator medan, tarif resmi Perda, cuaca *real-time* WeatherAPI.com, alur pengajuan & verifikasi *hidden gem*, serta layanan *closure report* berhasil berjalan stabil, tersimpan persisten di PostgreSQL Supabase, dan telah terintegrasi dengan aplikasi Flutter Mobile serta Web Admin WISGO.

*(Sisipkan Gambar III.5 Hasil Pengujian Endpoint Katalog Destinasi, Indikator Medan & Cuaca Live WeatherAPI di sini)*  
**Gambar III.5 Hasil Pengujian Endpoint Katalog Destinasi, Indikator Medan & Cuaca Live WeatherAPI**

*(Sisipkan Gambar III.6 Hasil Pengujian Endpoint Usulan Hidden Gem & Verifikasi Admin di sini)*  
**Gambar III.6 Hasil Pengujian Endpoint Usulan Hidden Gem & Verifikasi Admin**

#### g. Mata Kuliah yang Diimplementasikan
- **Pemrograman Web & Integrasi API:** Konsumsi layanan API pihak ketiga (*third-party weather API*) dan penanganan *fallback* kegagalan jaringan.
- **Sistem Basis Data:** Pengelolaan relasi antar tabel (*JOIN*) untuk pengayaan data detail destinasi secara efisien.
- **Rekayasa Perangkat Lunak:** Implementasi alur moderasi (*workflow state*: `pending` → `verified` / `rejected`).

#### h. Ilmu yang Didapatkan
Penulis mempelajari teknik integrasi API eksternal secara andal di Go (termasuk migrasi penyedia API tanpa merusak kontrak *frontend*), perancangan alur kurasi konten buatan pengguna (*User-Generated Content*), serta penanganan unggahan berkas bukti lapangan secara aman.

---

### 3.1.4 Pengembangan Modul Panorama 360°, 4 Pin Hotspot, Spasial PostGIS, Mitigasi Bencana Jalur Ekstrem, Berita RSS, & Fitur SOS / Peta Offline (`WISGO`)

#### a. Deskripsi
Untuk menjawab kebutuhan navigasi cerdas, eksplorasi visual, dan keselamatan wisatawan di Sumatera Barat yang memiliki banyak kawasan perbukitan dan area *blank spot* sinyal, penulis mengembangkan dua modul strategis pada BE-1, yaitu `scenes360` dan `spatial`. Pada modul `scenes360`, penulis menyediakan API aset foto panorama 360° beserta 4 jenis pin *hotspot* interaktif (Navigasi, Audio Budaya, Fasilitas Resmi, dan Mitra Nagari) lengkap dengan *endpoint* CMS Admin untuk penempelan koordinat *pitch/yaw*. Pada modul `spatial`, penulis membangun *engine* pencarian searah rute (*Shunlu* / *along-the-route* dengan kalkulasi tambahan waktu *detour*), kueri destinasi terdekat berbasis PostGIS (`ST_DWithin`), peta mikro kawasan, pemicu audio GPS radius ≤15 meter, *Multi-Stop TSP Route Optimizer*, radar 4 koridor jalur ekstrem (Sitinjau Lauik, Lembah Anai, Kelok 9, dan Kelok 44) yang diperkaya cuaca *live* dan agregasi berita lokal **RSS Antara Sumbar** (`news_portal.go`) serta **BMKG Nowcast** (`bmkg_nowcast.go`), manajemen 6 kontak darurat resmi, penerimaan sinyal SOS GPS, dukungan paket peta *offline* (`offline_maps.go`), serta kontribusi integrasi fitur darurat **Offline Morse SOS** dan peta area *offline* pada sisi aplikasi *mobile*.

#### b. Lokasi dan Waktu Pelaksanaan Kegiatan
- **Lokasi:** Kantor PT Flash Tech Indonesia
- **Alamat:** Komplek Archivelo Residence Blok A.07, Kota Padang, Sumatera Barat
- **Waktu Pelaksanaan:** 09.00 – 17.00 WIB

#### c. Alasan Melakukan Kegiatan
Banyak destinasi unggulan di Sumatera Barat berada di lembah atau kawasan perbukitan yang rentan terhadap ketiadaan sinyal internet (*blank spot*) serta kondisi cuaca dan kontur jalur ekstrem seperti Sitinjau Lauik dan Lembah Anai. Oleh karena itu, sistem perlu menyediakan pratinjau lokasi 360° sebelum berangkat, navigasi rute yang efisien, informasi peringatan dini cuaca dan berita bencana aktual, serta mekanisme keselamatan SOS dan peta yang tetap dapat diandalkan dalam kondisi *offline*.

#### d. Sifat Pengerjaan
Dilaksanakan secara individu pada modul `scenes360`, `spatial`, dan *offline maps*, serta berkolaborasi dengan tim *mobile* (FE-1) dan *web admin* (FS-1) untuk integrasi *end-to-end*.

#### e. Langkah Kerja
1. Merancang dan mengimplementasikan endpoint panorama 360° (`GET /api/v1/destinations/:id/scenes-360`) dan endpoint CMS pemasangan pin *hotspot* (`POST /api/v1/admin/scenes-360/:scene_id/hotspots`).
2. Mengimplementasikan kueri spasial PostGIS dan perhitungan jarak *Haversine* untuk fitur pencarian searah rute *Shunlu* (`POST /api/v1/spatial/along-route`), pencarian destinasi terdekat (`GET /api/v1/spatial/nearby`), peta mikro, pemicu audio otomatis berbasis radius ≤15 meter, serta optimasi rute multi-tujuan (*TSP Optimizer*).
3. Membangun layanan radar peringatan jalur ekstrem (`GET /api/v1/spatial/hazards` & `POST /api/v1/admin/hazards/trigger`), mengintegrasikan umpan berita bencana/lalu lintas **RSS Antara Sumbar** (`news_portal.go`) dan **BMKG Nowcast** (`bmkg_nowcast.go`), serta manajemen kontak darurat resmi dan sinkronisasi sinyal SOS (`POST /api/v1/spatial/sos`).
4. Mengembangkan dukungan bundel data *offline* (`GET /api/v1/destinations/:id/offline-bundle`) dan layanan peta *offline*, serta turut membantu implementasi layar peta area *offline* (pelacakan GPS & rekam rute), pemantauan status jaringan/GPS, dan modal **Offline Morse SOS Flashlight** pada sisi aplikasi *mobile*.

#### f. Hasil Kegiatan
Berfungsinya seluruh layanan panorama 360°, navigasi spasial *Shunlu*, peta mikro, *TSP Optimizer*, radar jalur ekstrem dengan integrasi cuaca dan berita RSS Antara Sumbar, layanan SOS GPS, serta fitur peta *offline* dan sinyal lampu darurat *Morse SOS* untuk kondisi tanpa jaringan.

*(Sisipkan Gambar III.7 Hasil Pengujian Endpoint Panorama 360° & 4 Hotspot Pin di sini)*  
**Gambar III.7 Hasil Pengujian Endpoint Panorama 360° & 4 Hotspot Pin**

*(Sisipkan Gambar III.8 Hasil Pengujian Endpoint Spasial PostGIS — Shunlu, Nearby & TSP di sini)*  
**Gambar III.8 Hasil Pengujian Endpoint Spasial PostGIS (Shunlu, Nearby & TSP)**

*(Sisipkan Gambar III.9 Hasil Pengujian Endpoint Radar Jalur Ekstrem, Berita RSS Antara Sumbar & SOS Darurat di sini)*  
**Gambar III.9 Hasil Pengujian Endpoint Radar Jalur Ekstrem, Berita RSS Antara Sumbar & SOS Darurat**

#### g. Mata Kuliah yang Diimplementasikan
- **Sistem Informasi Geografis (SIG) / Komputasi Spasial:** Penerapan koordinat geografis, fungsi spasial PostGIS (`ST_DWithin`), rumus jarak *Haversine*, dan GeoJSON peta mikro.
- **Algoritma dan Struktur Data:** Penerapan algoritma *Traveling Salesperson Problem* (TSP) untuk optimasi urutan kunjungan destinasi.
- **Pemrograman Jaringan & Mobile:** *Parsing* RSS XML eksternal, manajemen *offline bundle*, serta pemanfaatan sensor GPS dan perangkat keras *flashlight* untuk darurat *Morse SOS*.

#### h. Ilmu yang Didapatkan
Penulis memperoleh pemahaman praktis dalam membangun sistem berbasis lokasi (*Location-Based Service*) menggunakan PostGIS, mengolah sumber data eksternal berupa RSS *feed* dan data cuaca, serta merancang arsitektur *offline-first* guna menjamin keselamatan pengguna pada area minim sinyal.

---

### 3.1.5 Pengembangan Modul Lapor Pungli, Smart QR, Budaya, & Pengujian API (Koleksi 38 Request Thunder Client & Unit Test Go)

#### a. Deskripsi
Untuk mendukung transparansi pariwisata dan pelestarian budaya daerah, penulis juga mengembangkan modul `pungli` (pelaporan pungutan liar anonim yang secara otomatis menghitung selisih pungutan terhadap tarif resmi Perda dan menerbitkan nomor tiket ke Dashboard Satgas Saber Pungli), resolusi plang fisik *Smart QR*, serta modul `culture_ranking` (kamus audio Minang *Kato Nan Ampek*, kalender budaya, dan *behavior-based ranking*). Untuk menjamin keandalan seluruh layanan backend sebelum digunakan tim *frontend* dan dipresentasikan, penulis menyusun paket dokumentasi pengujian **38-Request Thunder Client Collection** (`docs/thunder-collection_WISGO.json` dan `docs/PANDUAN_PENGUJIAN_THUNDER_CLIENT_BE1.md`) serta *automated unit test* di setiap modul Go.

#### b. Lokasi dan Waktu Pelaksanaan Kegiatan
- **Lokasi:** Kantor PT Flash Tech Indonesia
- **Alamat:** Komplek Archivelo Residence Blok A.07, Kota Padang, Sumatera Barat
- **Waktu Pelaksanaan:** 09.00 – 17.00 WIB

#### c. Alasan Melakukan Kegiatan
Layanan *backend* yang memiliki puluhan *endpoint* dan melibatkan berbagai peran pengguna membutuhkan pengujian sistematis guna memastikan setiap *endpoint* mengembalikan kode status HTTP yang tepat, validasi keamanan RBAC berjalan ketat, serta tidak terjadi regresi setiap kali ada pembaruan kode atau penggabungan *branch*.

#### d. Sifat Pengerjaan
Dilaksanakan secara individu pada pengembangan modul dan penyusunan koleksi uji BE-1, serta diuji bersama tim *frontend* dan *fullstack* sebelum sesi demonstrasi proyek.

#### e. Langkah Kerja
1. Mengimplementasikan *endpoint* pelaporan pungli (`POST /api/v1/pungli/report`) dengan perhitungan otomatis `overcharge_amount_idr`, unggahan bukti foto, dan pembaruan status penindakan oleh Admin Satgas (`PATCH /api/v1/admin/pungli/:id/status`), serta resolusi plang *Smart QR* (`GET /api/v1/qr/:code`).
2. Mengimplementasikan modul kamus audio Minang, kalender event budaya, dan rekalkulasi *Gaode Behavior Ranking*.
3. Menyusun skenario pengujian menyeluruh mencakup 8 kelompok uji (38 *request*) pada ekstensi **Thunder Client** beserta panduan langkah uji lengkap (token JWT `admin_dispar`, `tourist`, `vendor`, *payload* JSON, dan *expected response*).
4. Menulis dan menjalankan *automated unit test* pada seluruh paket modul (`destination_test.go`, `spatial_test.go`, `scenes360_test.go`, `pungli_test.go`, `culture_ranking_test.go`, `system_core_test.go`, dan `middleware_test.go`) menggunakan perintah `go test ./...`.

#### f. Hasil Kegiatan
Modul pelaporan pungli, *Smart QR*, dan budaya berjalan sesuai spesifikasi. Seluruh 38 *request* pada koleksi Thunder Client berhasil dijalankan dengan status lulus, disertai dokumen panduan pengujian yang memudahkan tim lain maupun pembimbing dalam menguji API secara mandiri. Seluruh *unit test* Go lulus 100% tanpa galat.

*(Sisipkan Gambar III.10 Hasil Pengujian Endpoint Lapor Pungli & Smart QR di sini)*  
**Gambar III.10 Hasil Pengujian Endpoint Lapor Pungli & Smart QR**

*(Sisipkan Gambar III.11 Koleksi 38 Request Pengujian API Thunder Client & Hasil Automated Unit Test Go di sini)*  
**Gambar III.11 Koleksi 38 Request Pengujian API Thunder Client & Hasil Automated Unit Test Go**

#### g. Mata Kuliah yang Diimplementasikan
- **Pengujian Perangkat Lunak (*Software Testing*):** Pembuatan *test case* fungsional, pengujian *API endpoint* (*integration testing*), serta *automated unit testing* di Go.
- **Keamanan Perangkat Lunak:** Pengujian otorisasi RBAC untuk memastikan *endpoint* admin menolak akses tanpa hak akses yang sah.
- **Rekayasa Perangkat Lunak:** Penyusunan dokumentasi teknis dan panduan pengujian sebagai artefak penyerahan perangkat lunak.

#### h. Ilmu yang Didapatkan
Penulis belajar menyusun dokumentasi pengujian API yang terstruktur dan siap pakai bagi anggota tim lain, menulis *unit test* terisolasi di Go untuk mencegah regresi kode, serta memastikan keandalan *Service Level Agreement* (SLA) respons API.

---

## 3.2 Keterlibatan Proyek

Selama melaksanakan Praktik Kerja Lapangan di PT Flash Tech Indonesia, penulis berpartisipasi aktif dalam dua proyek pengembangan aplikasi utama perusahaan dengan peran sebagai **Backend Developer**:

### 1. Proyek Aplikasi Pemesanan Tiket Travel (`Travel.in`)
**Travel.in** adalah aplikasi pemesanan tiket travel yang memudahkan pengguna dalam mencari rute, memeriksa jadwal dan ketersediaan kursi, serta melakukan pemesanan tiket secara digital. Dalam proyek ini, penulis bertanggung jawab merancang struktur basis data, membangun *RESTful API* untuk manajemen rute, armada, jadwal, kursi, autentikasi, dan transaksi pemesanan, serta memastikan integrasi data yang akurat antara server dan antarmuka pengguna.

### 2. Proyek Ekosistem Wisata Pintar Sumatera Barat (`WISGO`)
**WISGO** adalah platform *Smart Tourism* terpadu untuk 19 Kabupaten/Kota di Sumatera Barat yang terdiri dari aplikasi *mobile* Flutter, *Web Admin Dashboard* TypeScript/React, dan *Backend Service* berbasis Go (Gin) + PostgreSQL/PostGIS (Supabase). Dalam proyek ini, penulis berperan sebagai **Backend 1 (BE-1 — Core & Spasial)** yang bertanggung jawab atas:
- Fondasi arsitektur *Clean 3-Layer*, *middleware* keamanan JWT/RBAC, migrasi database CLI, dan *seeder* Supabase.
- Modul **Destinasi & Kurasi** (20 destinasi prioritas, 5 kategori induk, 5 indikator medan, tarif Perda, input *hidden gem* & verifikasi admin, laporan penutupan destinasi, dan cuaca *real-time* WeatherAPI.com).
- Modul **Visual 360° & Budaya** (panorama 360°, 4 pin *hotspot* CMS, kamus Minang, kalender event, dan ranking destinasi).
- Modul **Spasial, Mitigasi Bencana, & Keselamatan** (pencarian searah rute *Shunlu*, *nearby* PostGIS, peta mikro, *TSP optimizer*, radar 4 jalur ekstrem + berita RSS Antara Sumbar & BMKG, kontak darurat resmi, sinyal SOS, paket peta *offline*, hingga dukungan fitur darurat *Offline Morse SOS* dan pelacakan peta *offline* di *mobile*).
- Modul **Anti-Pungli & Pengujian** (lapor pungli anonim, resolusi *Smart QR*, koleksi uji 38 *request* Thunder Client, serta *unit test* Go).

Selain kontribusi pengkodean, penulis juga terlibat aktif dalam *daily briefing*, sinkronisasi integrasi lintas tim (*pull request* & resolusi konflik Git), mendukung kegiatan *Event Youth Festival* (24–25 Oktober), serta melakukan presentasi hasil proyek di hadapan pembimbing dan pimpinan perusahaan.

## 3.3 Kendala yang Ditemui dan Pemecahannya

Selama menjalankan Praktik Kerja Lapangan di PT Flash Tech Indonesia, penulis menghadapi beberapa kendala baik dari sisi teknis (*hard skill*) maupun non-teknis (*soft skill*):

### 1. Kendala Teknis (*Hard Skill*)
- **Perbedaan Kebutuhan Arsitektur Skala Proyek Nyata:** Pada pengembangan proyek WISGO yang dikerjakan paralel oleh beberapa pengembang, penyesuaian struktur proyek menuju *Clean 3-Layer Architecture*, pengelolaan migrasi database Supabase PostgreSQL/PostGIS, serta resolusi *merge conflict* di GitHub menjadi tantangan tersendiri dibandingkan proyek tugas perkuliahan yang berskala lebih kecil.
- **Integrasi & Stabilitas Layanan Eksternal:** Saat mengintegrasikan layanan cuaca *real-time* (migrasi dari Open-Meteo ke WeatherAPI.com), *parsing* RSS berita lokal (Antara Sumbar), serta memastikan fitur tetap berjalan ketika perangkat berada di wilayah tanpa sinyal (*offline*), ditemukan beberapa ketidaksesuaian format data maupun risiko *timeout* jaringan.

**Pemecahan:** Penulis secara aktif mempelajari dokumentasi resmi Go, Gin Framework, PostgreSQL/PostGIS, dan WeatherAPI.com; menerapkan pemisahan kepemilikan modul (*Single Ownership*) untuk meminimalkan konflik Git; menambahkan mekanisme *fallback* saat layanan eksternal tidak terjangkau; serta menyusun *unit test* otomatis dan koleksi 38 *request* Thunder Client guna mendeteksi dan memperbaiki *bug* lebih awal sebelum integrasi dengan tim *frontend*.

### 2. Kendala Non-Teknis (*Soft Skill*)
- **Sinkronisasi Kontrak API Lintas Tim & Pengelolaan Waktu:** Bekerja dalam dua proyek (**Travel.in** dan **WISGO**) serta berkoordinasi dengan tim *frontend* dan *fullstack* terkadang memunculkan ketidaksinkronan ekspektasi format JSON atau perubahan kebutuhan fitur di tengah jadwal pengembangan yang padat.

**Pemecahan:** Penulis memanfaatkan forum *daily briefing* setiap hari untuk menyampaikan progres dan hambatan secara terbuka, menyepakati dokumen *API Contract* secara tertulis bersama tim *frontend* dan *backend* lainnya sebelum implementasi, serta menyusun skala prioritas tugas harian agar target tiap *sprint* tercapai tepat waktu.

## 3.4 Teori yang Diterapkan Selama Praktik Kerja Lapangan

### 3.4.1 *RESTful API* dan *Clean Architecture*
*Representational State Transfer* (REST) merupakan gaya arsitektur perangkat lunak untuk sistem terdistribusi berbasis protokol HTTP yang memanfaatkan metode standar (`GET`, `POST`, `PUT`, `PATCH`, `DELETE`) dan pertukaran data berformat JSON yang ringan serta *stateless* [1]. Dalam pengembangan layanan *backend* skala menengah hingga besar, penerapan *Clean Architecture* memisahkan kode ke dalam lapisan tanggung jawab yang tegas (*Handler/Delivery*, *Service/Use Case*, *Repository/Data Access*, dan *Model/DTO*) [2]. Pemisahan ini membuat logika bisnis tidak bergantung langsung pada rincian basis data maupun kerangka kerja web, sehingga memudahkan pengujian (*unit testing*) dan pemeliharaan jangka panjang sebagaimana diterapkan pada proyek WISGO.

### 3.4.2 Bahasa Pemrograman Go (*Golang*) dan *Gin Web Framework*
Go adalah bahasa pemrograman kompilasi *open-source* yang dikembangkan oleh Google dengan keunggulan efisiensi eksekusi, dukungan konkurensi ringan (*goroutine*), pengetikan statis yang aman, serta kesederhanaan sintaks untuk pembangunan layanan *backend* dan *microservices* [3]. Dalam implementasi *RESTful API*, *Gin Web Framework* digunakan sebagai *HTTP web framework* berkinerja tinggi di ekosistem Go yang menyediakan *routing* cepat, dukungan *middleware* berantai (seperti autentikasi JWT, *CORS*, dan *rate limiting*), serta validasi *binding* JSON yang efisien [4].

### 3.4.3 Basis Data Relasional PostgreSQL dan Ekstensi Spasial PostGIS
PostgreSQL adalah sistem manajemen basis data objek-relasional (*Object-Relational Database Management System* / ORDBMS) *open-source* yang dikenal atas keandalan transaksi ACID, dukungan tipe data JSONB, serta ekstensibilitasnya [5]. Melalui ekstensi **PostGIS**, PostgreSQL mampu menyimpan dan memproses objek geografis (*point*, *linestring*, *polygon*) serta mengeksekusi kueri spasial kompleks seperti pencarian lokasi dalam radius tertentu (`ST_DWithin`) dan perhitungan koridor rute [6]. Teori ini diterapkan secara langsung dalam fitur pencarian destinasi terdekat, *along-the-route* (*Shunlu*), serta validasi spasial pada proyek WISGO.

### 3.4.4 Metodologi Pengembangan Perangkat Lunak *Agile*
*Agile Software Development* merupakan pendekatan pengembangan perangkat lunak yang bersifat iteratif (*iterative*) dan bertahap (*incremental*), menekankan kolaborasi lintas fungsi, komunikasi intensif, serta kesiapan beradaptasi terhadap perubahan kebutuhan [7]. Selama PKL di PT Flash Tech Indonesia, prinsip *Agile* diterapkan melalui pelaksanaan *daily briefing*, pembagian pengerjaan dalam siklus mingguan (*sprint*), integrasi berkelanjutan melalui GitHub, serta sesi demonstrasi dan presentasi proyek untuk memperoleh umpan balik cepat dari pimpinan dan tim.

## 3.5 Analisis dan Pembahasan PKL

### 3.5.1 Kekuatan (*Strengths*)
Bekal keilmuan dari Program Studi D4 Teknologi Rekayasa Perangkat Lunak—seperti perancangan basis data relasional, pemrograman *backend*, algoritma, dan pengujian perangkat lunak—menjadi fondasi kuat bagi penulis untuk cepat beradaptasi dalam dua proyek nyata (**Travel.in** dan **WISGO**). Kemampuan menyusun struktur kode yang bersih (*Clean 3-Layer Architecture*) serta mendokumentasikan pengujian API secara rapi mempercepat proses integrasi dengan tim *frontend* dan *fullstack*.

### 3.5.2 Kelemahan (*Weaknesses*)
Pada awal pelaksanaan PKL, terdapat beberapa teknologi dan praktik industri yang belum dipelajari secara mendalam di bangku perkuliahan, seperti pengolahan kueri spasial PostGIS tingkat lanjut, manajemen migrasi basis data *cloud* (Supabase) pada lingkungan kolaboratif multi-developer, *refactoring* arsitektur Go skala besar, serta penanganan *merge conflict* yang kompleks di GitHub. Hal ini menuntut penulis untuk belajar secara mandiri dengan cepat di sela pengerjaan tugas.

### 3.5.3 Peluang (*Opportunities*)
Pelaksanaan PKL di PT Flash Tech Indonesia membuka peluang besar bagi penulis untuk merasakan langsung seluruh siklus pengembangan produk teknologi di industri—mulai dari analisis kebutuhan, perancangan *backend* dua sistem berbeda domain (*travel booking* dan *smart tourism*), pengujian menyeluruh, hingga mempresentasikan proyek dan berpartisipasi dalam *event* seperti *Youth Festival*. Pengalaman ini sangat bernilai sebagai portofolio profesional dan memperluas jejaring di ekosistem teknologi informasi Sumatera Barat.

### 3.5.4 Tantangan (*Challenges*)
Tantangan terbesar selama PKL adalah menjaga konsistensi kualitas kode dan tenggat waktu ketika harus berpindah konteks proyek dari **Travel.in** ke **WISGO**, menangani perubahan kebutuhan fitur di tengah sprint (seperti migrasi penyedia API cuaca dan penyesuaian skema tabel database), serta memastikan sinkronisasi kontrak API tetap stabil agar tidak menghambat pekerjaan tim *frontend* dan *web admin*. Tantangan ini melatih ketelitian, ketangguhan dalam *debugging*, serta komunikasi profesional penulis.

---

# BAB IV  
# PENUTUP

## 4.1 Kesimpulan

Berdasarkan pelaksanaan kegiatan Praktik Kerja Lapangan (PKL) di PT Flash Tech Indonesia, dapat diambil beberapa kesimpulan sebagai berikut:

1. Kegiatan Praktik Kerja Lapangan memberikan pengalaman nyata bagi mahasiswa dalam menjalankan peran **Backend Developer** di lingkungan kerja profesional (*Work From Office*), mulai dari analisis kebutuhan, perancangan basis data, implementasi *RESTful API*, hingga pengujian dan presentasi proyek.
2. Penulis berhasil berkontribusi dalam pengembangan layanan *backend* pada dua proyek di PT Flash Tech Indonesia, yaitu aplikasi pemesanan tiket travel **Travel.in** dan ekosistem wisata pintar Sumatera Barat **WISGO** (sebagai *Backend 1 — Core & Spasial* menggunakan Go Gin dan PostgreSQL/PostGIS Supabase).
3. Penerapan keilmuan perkuliahan—seperti basis data, rekayasa perangkat lunak, keamanan aplikasi (JWT & RBAC), pengujian perangkat lunak, serta *Agile development*—terbukti sangat relevan dan diperkaya dengan keterampilan industri baru seperti *Clean 3-Layer Architecture* di Go, komputasi spasial PostGIS, integrasi layanan eksternal (WeatherAPI.com, RSS Antara Sumbar, BMKG), serta kolaborasi *version control* GitHub.
4. Kegiatan penunjang di perusahaan seperti *daily briefing*, keikutsertaan dalam *Event Youth Festival* (24–25 Oktober), dan presentasi proyek secara nyata meningkatkan kemampuan komunikasi, kedisiplinan, tanggung jawab, dan kerja sama tim mahasiswa.

## 4.2 Saran

### 4.2.1 Bagi Jurusan Teknologi Informasi Politeknik Negeri Padang
1. Memperluas dan mempererat kerja sama kemitraan PKL dengan perusahaan teknologi lokal maupun nasional seperti PT Flash Tech Indonesia agar mahasiswa memiliki akses lebih luas terhadap proyek industri yang relevan.
2. Menambahkan porsi praktik terkait pengembangan *backend* modern (*Go/Gin*, *Clean Architecture*, komputasi spasial *PostGIS*, manajemen *cloud database*, serta *automated testing* dan *Git workflow* tim) dalam mata kuliah atau *workshop* pendukung untuk mempersiapkan mahasiswa menghadapi standar industri terkini.

### 4.2.2 Bagi PT Flash Tech Indonesia
1. Mempertahankan budaya kerja yang terbuka, kolaboratif, dan komunikatif—seperti pelaksanaan *daily briefing* dan pelibatan mahasiswa magang dalam proyek nyata serta *event*—karena sangat efektif dalam mempercepat pertumbuhan kompetensi peserta magang.
2. Menjaga kelanjutan kerja sama program magang bersama Politeknik Negeri Padang serta terus memperkuat standarisasi dokumentasi kontrak API (*OpenAPI/Swagger* atau koleksi uji terpusat) agar proses *onboarding* dan integrasi lintas tim di proyek mendatang berjalan semakin cepat.

### 4.2.3 Bagi Mahasiswa
1. Mempersiapkan bekal keterampilan teknis sebelum memulai PKL, khususnya pemahaman dasar *RESTful API*, basis data relasional, penggunaan Git/GitHub secara kolaboratif, serta kebiasaan membaca dokumentasi teknis resmi.
2. Menjaga nama baik almamater Politeknik Negeri Padang dengan bersikap aktif, disiplin, inisiatif dalam bertanya saat menghadapi kendala, serta bertanggung jawab penuh terhadap setiap tugas dan tenggat waktu yang diberikan perusahaan.

---

# DAFTAR PUSTAKA

[1] R. T. Fielding, *Architectural Styles and the Design of Network-based Software Architectures*, Ph.D. dissertation, University of California, Irvine, CA, USA, 2000.

[2] R. C. Martin, *Clean Architecture: A Craftsman's Guide to Software Structure and Design*. Boston, MA, USA: Prentice Hall, 2017.

[3] A. A. A. Donovan and B. W. Kernighan, *The Go Programming Language*. New York, NY, USA: Addison-Wesley Professional, 2015.

[4] Gin Web Framework, "Gin Web Framework Documentation," 2025. [Online]. Available: https://gin-gonic.com/docs/

[5] The PostgreSQL Global Development Group, "PostgreSQL Documentation," 2025. [Online]. Available: https://www.postgresql.org/docs/

[6] R. O. Obe and L. S. Hsu, *PostGIS in Action*, 3rd ed. Shelter Island, NY, USA: Manning Publications, 2021.

[7] K. Beck et al., "Manifesto for Agile Software Development," 2001. [Online]. Available: https://agilemanifesto.org/

[8] PT Flash Tech Indonesia, "Company Profile & Services," 2025. [Online]. Available: https://flashtech.co.id

---

# LAMPIRAN

*(Lampirkan dokumen-dokumen berikut pada halaman akhir laporan Word/PDF)*

- **Lampiran 1:** Scan Surat Permohonan PKL dari Politeknik Negeri Padang ke PT Flash Tech Indonesia.
- **Lampiran 2:** Scan Sertifikat / Surat Keterangan Telah Melaksanakan PKL dari PT Flash Tech Indonesia.
- **Lampiran 3:** Logbook Harian PKL *(tabel Mingguan berisi kolom: Hari/Tanggal | Kegiatan | Langkah Kerja | Hasil & Bukti Screenshot — meliputi pengerjaan Travel.in, Event Youth Festival 24–25 Oktober, pengembangan BE-1 WISGO berdasarkan riwayat commit 11 November s.d. 9 Desember, serta Presentasi Proyek)*.
- **Lampiran 4:** Scan Lembar Penilaian PKL dari Pembimbing Perusahaan.
- **Lampiran 5:** Dokumentasi Foto Kegiatan PKL (*Daily Briefing*, *Event Youth Festival* 24–25 Oktober, Presentasi Proyek, dan Foto Bersama Tim PT Flash Tech Indonesia).
- **Lampiran 6:** Peta Lokasi Kantor PT Flash Tech Indonesia (Komplek Archivelo Residence Blok A.07, Padang, Sumatera Barat) dari Google Maps.
