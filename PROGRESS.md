# Perkembangan PapiKost Mobile

**Status terbaru 4 Desember 2026** — [Migrasi Spark dan bukti pengujian](#migrasi-spark--audit-lokal). Tahap Functions dan angka 367 di bawah adalah baseline historis. Panduan operasional sekarang berada di [README.md](README.md).

## Tahap 0 · Analisis awal

Master requirement dipetakan ke proyek root. Pengguna kemudian menyetujui implementasi Tahap 1. Keputusan D1–D5 untuk tahap berikut masih terbuka.

### Peta proyek

| Bagian | Hasil pemeriksaan |
| --- | --- |
| Root aplikasi | `pubspec.yaml` dan `lib/main.dart` di root menjadi acuan. `PapiKost/` merupakan repositori bersarang (gitlink) dengan kode dan konfigurasi sendiri. Working tree root telah berisi modifikasi dan file belum terlacak, termasuk backend media dan tes yang dilampirkan. |
| Flutter | `main.dart` memasang MultiProvider. Halaman di `lib/features/` menggunakan Provider/ChangeNotifier dan repository di `lib/data/`. `lib/core/router/app_router.dart` mengatur GoRouter, shell, dan navigasi per peran. Tema, validasi, gambar serta widget bersama berada di `lib/core/`. |
| Platform dan aset | Ada folder Android, iOS, web, Linux, macOS, dan Windows. Inisialisasi Firebase di entri aktif hanya berjalan pada Android. Aset konfigurasi media dibundel melalui pubspec. |
| Firebase Auth | Plugin Google Services terpasang di Android. ID proyek di `android/app/google-services.json` cocok dengan `.firebaserc` (papikost-913c2). AuthRepository menggunakan email/password dan membaca profil berbasis UID. Status provider pada Firebase Console belum diverifikasi. |
| Firestore | Rules mencakup users, ownerVerifications, kost, reservations, reservationLocks per pengguna dan kost, serta tickets. Aturan lain ditolak secara default. Persetujuan reservasi dan pengurangan stok diperiksa bersama. Indeks deklaratif tickets memakai ownerId dan imageUrls. Status rules dan indeks yang terpasang di server belum diverifikasi. |
| Media | Repository Flutter memakai Dio dan ImagePicker. Backend Node di `backend/cloudinary/` memeriksa Firebase ID token, role serta hubungan berkas dengan pengajuan/tiket melalui Firestore. Foto katalog memakai delivery publik, foto verifikasi dan laporan memakai authenticated. `storage.rules` juga ada untuk Firebase Storage, sedangkan `firebase.json` hanya mendeklarasikan deployment Firestore. |
| QA dan arsip | `test/` memuat tes aplikasi, repository, provider, widget dan utilitas. `firebase_tests/` memuat tes rules emulator. Backend media memiliki tes Node tersendiri. `docs/legacy/renter-verification/` menyimpan demo verifikasi penyewa berbentuk teks. |

### Status fitur dan prioritas

| Fitur | Bukti dan status awal | Pemeriksaan atau keputusan berikutnya |
| --- | --- | --- |
| Akun, sesi, profil dan daftar pengguna admin | Repository, provider, halaman dan tes tersedia. Pendaftaran klien dibatasi ke RENTER/OWNER. | Uji ketiga peran, pergantian akun dan penolakan perubahan hak akses. |
| Verifikasi pemilik dan kamar, katalog | Alur pemilik/admin dan model tersedia. Pengajuan pemilik memuat KTP, sertifikat dan foto rumah. | Uji persetujuan, penolakan, pengajuan ulang, serta visibilitas sebelum/sesudah persetujuan. |
| Reservasi, patungan, riwayat, laporan | Alur aktif memakai repository Firebase. Rules mengaitkan tiket ke reservasi APPROVED. | Uji stok terakhir, reservasi ganda dan isolasi riwayat serta tiket antarakun. |
| Upload dan baca foto | Pada aset lokal root, cloud name dan preset terisi, alamat backend kosong. Tanpa override saat build, unggah privat tidak tersedia. Keabsahan preset dan deployment backend belum diuji. | Verifikasi konfigurasi efektif pada build uji. Tes repository yang dilampirkan mencakup unsigned publik, penolakan upload privat, tujuan token, redirect, validasi berkas dan logout saat unduh. |
| Privasi tautan manual | Form pengajuan dan `validImageUrl` pada rules menerima URL HTTPS eksternal. Membatasi pembaca metadata Firestore belum menjamin kerahasiaan berkas pada host asal. | Prioritaskan asal dan otorisasi dokumen baru serta penanganan referensi lama. Jangan menyalin URL dokumen asli ke log atau laporan uji. |
| Verifikasi penyewa dan KK | Demo verifikasi penyewa diarsipkan. Belum ditemukan alur KK aktif di lib. | Tetapkan kebutuhan, peran pemeriksa, dan relasi dengan reservasi dari spesifikasi baru. |
| Data simulasi dan PapiBot | MockService dan MockRepository masih ada di lib, tanpa import langsung yang ditemukan di lib. Halaman detail kost lama memuat simulasi reservasi; router memakai detail katalog di features/renter. PapiBot mengambil saran dari KostRepository, tetapi fallback menyebut harga awal tetap. | Telusuri jalur produksi dan sesuaikan klaim harga dengan data katalog bila fitur dipertahankan. |
| UX unggah dan kondisi gagal | Widget pemilihan foto dan form mendukung kamera/galeri, pratinjau dan coba ulang. | Periksa izin ditolak, batal pilih, koneksi terputus, sesi berakhir dan keterbacaan status pada perangkat. |

### Pemetaan setelah master requirement diterima

| Area master | Titik perubahan pada proyek root | Kesenjangan yang teridentifikasi |
| --- | --- | --- |
| F01, F03, F05, F06 | lib/data/models/user_model.dart, auth_repository.dart, admin_user_repository.dart, auth_provider.dart, firestore.rules | Model memakai name/phone/isVerified. Profil sesi dibaca sekali melalui getCurrentUser; daftar admin sudah memakai stream. Perlu stream profil sendiri, isActive, status verifikasi dan perlindungan perubahan field per peran. |
| F02 | lib/core/config/cloudinary_config.dart, lib/data/repositories/cloudinary_repository.dart, backend/cloudinary/, test/backend/repositories/cloudinary_repository_test.dart | Ada picker, validasi byte, Dio multipart dan backend terautentikasi. Mode unsigned sekarang hanya untuk kost. Parser menerima secure_url atau url. Kontrak publik baru meminta secure_url. Test penolakan privat unsigned dan penolakan URL publik dari backend merupakan syarat regresi untuk desain D1 yang direkomendasikan. |
| F03, F04 | owner_verification_repository.dart, features/owner/, features/admin/, core/widgets/verification_document_image.dart | Verifikasi owner dan moderasi kost terhubung ke koleksi lama. Belum ada pasangan halaman renter/admin untuk pengajuan KK renter di alur aktif. Pengajuan owner lama menyimpan foto rumah; dokumen itu tidak setara KK. |
| F06–F09 | kost_repository.dart, reservation_repository.dart, fitur renter/reservation dan owner/presentation | Query memakai kost/reservations dan pengajuan terikat pemesan utama. Belum ada persetujuan individual, query roommateUids, antrean MENUNGGU_OWNER atau akses dokumen per booking. |
| F10–F12 | ticket_repository.dart, renter_shell_page.dart, core/router/app_router.dart, firestore.indexes.json | Tiket memiliki stream pemesan/owner serta syarat reservasi disetujui. Rute tiket renter berdiri sendiri. Perlu Kamar Saya, inbox/badge, koleksi notifications, rules dan indeks baru. Indeks tickets lama terkait akses owner ke lampiran masih diperlukan untuk data lama. |

Ketergantungan utama adalah identitas aktif → hak akses dokumen → verifikasi → publikasi kamar → undangan → keputusan owner → kamar aktif → tiket. Notifikasi dimulai saat verifikasi sehingga undangan dan status tiket dapat memakai mekanisme yang sama. Keputusan D1–D5 dan pemetaan F01–F13 ada di PLANS.md dan REQUIREMENTS.md.

### Bukti pemeriksaan

Analisis dilakukan pada kode dan konfigurasi lokal. Log historis `verification-flutter-test.log` mencatat 143 tes lulus pada eksekusi terdahulu. Hasil itu tidak menetapkan status working tree saat ini. Analyzer, tes Flutter, emulator rules, tes Node dan alur perangkat belum dijalankan pada tahap analisis ini. Tidak ada akses ke data pengguna atau perubahan pada layanan produksi.

| Tahap | Status pemeriksaan | Persetujuan pengguna |
| --- | --- | --- |
| 0 | Inventaris, pemetaan kebutuhan, konflik, dependensi dan kriteria QA tersedia. | Roadmap diterima sebagai dasar Tahap 1 |
| 1 | Implementasi lokal dan pemeriksaan selesai. | Hasil disetujui pengguna |
| 2 | Media dan pengajuan dokumen. Rincian implementasi dan pemeriksaan ada di bawah. | Hasil lokal disetujui pengguna |
| 3 | Implementasi dan pemeriksaan lokal. Hasil di bawah. | Pengerjaan diizinkan, menunggu tinjauan hasil |
| 4–7 | Belum dimulai. | Menunggu persetujuan tahap berikutnya |

Untuk setiap tahap berikutnya, catat tanggal, kebutuhan yang dikerjakan, file dan alur terdampak, lingkungan, perintah uji, hasil aktual, masalah terbuka, uji ulang dan keputusan pengguna.

## Tahap 1 · Fondasi dan kompatibilitas

### Perubahan dan file

| File | Hasil |
| --- | --- |
| `lib/core/services/auth_service.dart`, `lib/core/services/firestore_service.dart` | Akses SDK Auth dan referensi profil Firestore dipakai AuthRepository. Firebase tetap diinisialisasi lewat entri Android yang sudah ada. |
| `lib/data/models/user_model.dart`, `lib/data/repositories/auth_repository.dart` | Registrasi menulis schemaVersion 2, UID, nama/noHp, pekerjaan/kota asal, status aktif, status verifikasi, alasan dan map dokumen kosong. Field lama tetap tersedia untuk alur aktif. Pembaca mendukung nama/telepon lama dan baru serta Timestamp. |
| `lib/features/auth/presentation/providers/auth_provider.dart` | Setelah login/pemulihan sesi, AuthProvider mendengarkan profil UID tersebut. Profil server yang berubah memperbarui UI. Profil hilang, ditangguhkan, atau identitas Auth berganti mengakhiri sesi aplikasi. Langganan dibatalkan pada logout/dispose dan hasil sesi terdahulu diabaikan. |
| `firestore.rules`, `backend/cloudinary/photo-service.mjs` | Akses bisnis Firestore dan permintaan ke backend foto memerlukan profil aktif. Pengguna dapat membaca profil sendiri untuk menerima status suspend. Field hak akses dan verifikasi tidak dapat diubah lewat edit profil sendiri. |
| `test/backend/repositories/auth_repository_test.dart`, `test/providers/auth_provider_test.dart`, `test/support/fixtures/auth_fixtures.dart` | Regresi pendaftaran, profil lama/baru, pemulihan sesi, perubahan live, suspend, logout dan pergantian UID. |
| `firebase_tests/kost.rules.test.mjs`, `backend/cloudinary/test/photo-service.test.mjs` | Kasus emulator profil transisi, batas perubahan profil dan akses setelah suspend; tes backend menolak unggah serta baca lampiran saat suspend. |

### Kontrak kompatibilitas dan indeks

- Dokumen lama tanpa schemaVersion dibaca sebagai versi 1; isActive yang belum ada dianggap true. Status dokumen baru memiliki default BELUM_UPLOAD. isVerified lama tetap digunakan oleh alur lama. Menulis profil baru mengisi kedua pasangan nama/noHp dan name/phone; edit dari aplikasi ini memperbarui keduanya. Jika nilai alias berbeda akibat klien lama, pembaca transisi mengutamakan name/phone.
- Identitas pengguna berasal dari UID Firebase dan ID dokumen. Pembacaan awal sesi/server serta listener snapshot server menghindari pemulihan hak akses dari cache. Snapshot lokal yang masih menunggu konfirmasi server tidak mengubah hak aplikasi.
- Tahap 1 memakai listener dokumen langsung `users/{uid}` tanpa indeks komposit baru. Indeks aktif `tickets(ownerId, imageUrls ARRAY_CONTAINS)` tetap untuk lampiran lama. Daftar indeks kandidat role/status, antrean owner, dua query kamar aktif dan notifikasi ada di PLANS.md. Koleksi bisnis masih memakai skema lama; peralihan rooms/bookings beserta indeksnya menunggu tahap fitur masing-masing.
- Pembatasan suspend berlaku di aplikasi, Firestore dan backend media yang memeriksa token. Preset Cloudinary unsigned katalog berada di luar otorisasi Firebase. Media privat dan keputusan D1 tetap dijadwalkan pada Tahap 2.

### Pemeriksaan lokal

| Pemeriksaan | Hasil |
| --- | --- |
| Baseline | Backend foto 15/15; Firestore Emulator 92/92. Run Flutter awal mencatat 172 lulus dan satu file tes widget verifikasi gagal dimuat. Analyzer awal melaporkan diagnostik info berulang. |
| `flutter test --no-pub --reporter expanded` | **180/180 lulus** pada working tree akhir. Termasuk tes Cloudinary yang dilampirkan, auth repository/provider, startup dan regresi UI. File widget yang gagal dimuat pada baseline juga lulus saat dijalankan terpisah dan dalam suite akhir. |
| `npm run test:emulator` di firebase_tests | **94/94 lulus**, proyek lokal demo-papikost. Run perantara menemukan batas 1.000 ekspresi saat ACC reservasi. Pemeriksaan tipe perubahan dan status review diprioritaskan sebelum validasi kamar penuh; kasus persetujuan, perebutan stok terakhir, tiket serta rules suspend lulus pada uji ulang. |
| `npm test` di backend/cloudinary | **16/16 lulus**, termasuk penolakan baca/unggah akun suspend dan regresi otorisasi media lama. |
| `flutter analyze --no-pub` | Exit 1 karena 69 info lint di luar file Dart Tahap 1: 61 unnecessary_underscores, 7 curly_braces_in_flow_control_structures, 1 unnecessary_import. **0 error, 0 warning**. Pemeriksaan tambahan sesuai README, `flutter analyze --no-pub --no-fatal-infos`, selesai dengan exit 0. |

Pengujian memakai cache dependensi lokal, emulator Firestore dan layanan media terisolasi. Firebase CLI memerlukan akses konfigurasi lokal di luar sandbox dan dijalankan dengan JDK Android Studio. Hasil ini belum mencakup uji Android dengan akun nyata atau deployment rules/backend. Aktivasi build baru perlu mengoordinasikan rilis rules yang menerima profil versi 2 sebelum klien mulai mendaftar. Tidak ada migrasi, penghapusan data atau deployment produksi. Tahap 2 menunggu persetujuan pengguna.

## Tahap 2 · Media dan pengajuan dokumen

**Cakupan.** Persetujuan melanjutkan sesuai roadmap diterapkan dengan desain D1 dan D3 yang direkomendasikan. Dari Profil → Upload Berkas, renter memilih KTP dan KK; owner juga memilih sertifikat/bukti kepemilikan. Keduanya memakai kamera atau galeri, pratinjau lokal, dan satu tombol kirim. Form menampilkan status dari listener profil Tahap 1, alasan penolakan, dan pengajuan ulang. Verifikasi properti lama tetap tersedia bagi pemilik. Keputusan admin untuk pengajuan profil baru adalah pekerjaan Tahap 3.

**Perilaku saat gagal.** Unggahan privat memakai token Firebase dan delivery Cloudinary authenticated. Form menahan referensi sukses per berkas dalam memori selama halaman terbuka. Retry melanjutkan dari berkas yang gagal. Penggantian foto membatalkan referensi lokal untuk slot itu. Firestore memeriksa UID dan status terbaru dalam transaksi sebelum memperbarui dokumen, status dan alasan sekaligus. Keluar halaman membatalkan permintaan aktif. Aset yang telanjur sampai ke Cloudinary dapat tertinggal dan tidak otomatis dihapus. Folder papikost/identity/{uid} dan referensi final pada profil menjadi acuan rekonsiliasi manual.

**Akses dan kompatibilitas.** Rules membatasi penulis ke UID sendiri dengan role dan status yang tepat. Referensi privat baru harus berasal dari backend tepercaya, jalur jenis media dan UID yang benar. URL absolut eksternal baru ditolak pada pengajuan properti lama dan bukti tiket. Referensi lama yang tidak berubah tetap dapat diproses. Dokumen pengguna lama tanpa status memakai BELUM_UPLOAD. Dalam pengajuan, hanya dokumen, verificationStatus dan rejectionReason yang ditulis; field lain termasuk isVerified lama tetap tersedia. Backend mengizinkan pemohon membaca identitasnya sendiri; admin aktif hanya dapat membaca berkas yang saat itu direferensikan profil pemohon. Otorisasi diperiksa pada permintaan media. Unggah katalog dengan preset publik memakai multipart dan mensyaratkan secure_url dari cloud yang dikonfigurasi.

### Inventaris file Tahap 2

| Status | File |
| --- | --- |
| Baru · media | `lib/core/services/cloudinary_service.dart` |
| Baru · layar profil | `lib/features/auth/presentation/pages/identity_documents_page.dart` |
| Baru · uji UI | `test/widgets/verification/identity_documents_page_test.dart` |
| Diubah · media Flutter | `lib/core/config/cloudinary_config.dart`, `lib/data/models/picked_photo.dart`, `lib/data/repositories/cloudinary_repository.dart`, `lib/core/widgets/photo_upload_field.dart` |
| Diubah · sesi dan pengajuan | `lib/data/repositories/auth_repository.dart`, `lib/features/auth/presentation/providers/auth_provider.dart` |
| Diubah · navigasi dan form | `lib/core/router/app_router.dart`, `lib/features/renter/profile/pages/renter_profile_page.dart`, `lib/features/owner/presentation/pages/owner_profile_page.dart`, `lib/features/owner/presentation/pages/owner_verification_form_page.dart`, `lib/features/renter/ticket/pages/ticket_form_page.dart` |
| Diubah · otorisasi | `firestore.rules`, `backend/cloudinary/photo-service.mjs` |
| Diubah · tes | `firebase_tests/kost.rules.test.mjs`, `backend/cloudinary/test/photo-service.test.mjs`, `test/backend/repositories/cloudinary_repository_test.dart`, `test/widgets/verification/verification_document_upload_test.dart` |
| Diubah · dokumentasi | `README.md`, `PROGRESS.md` |

### Kesiapan lingkungan dan rilis

1. Konfigurasi Flutter lokal memiliki cloud name dan preset publik. Alamat backend kosong pada aset yang diperiksa. Isi `CLOUDINARY_BACKEND_URL` di aset lokal atau build define dengan alamat backend HTTPS yang dapat dijangkau perangkat.
2. Pada backend Node 22+, siapkan `PUBLIC_BASE_URL`, `FIREBASE_PROJECT_ID=papikost-913c2`, `CLOUDINARY_CLOUD_NAME`, `CLOUDINARY_API_KEY` dan `CLOUDINARY_API_SECRET`. Simpan key/secret di server. Preset unsigned dipakai untuk katalog dengan batas JPG/PNG/WebP dan 5 MB. Backend mengunggah berkas privat sebagai authenticated.
3. Operator perlu membuat dokumen konfigurasi Firestore `config/media` dengan field string `backendBase` yang persis sama dengan PUBLIC_BASE_URL tanpa garis miring terakhir. Akun aplikasi tidak mendapat hak menulis konfigurasi ini. Uji layanan, config dan rules pada lingkungan uji bersama build Flutter yang sesuai. Keperluan rilis adalah backend yang mendukung identity serta publikasi firestore.rules; tahap ini tidak menambah indeks. Tidak ada deployment, migrasi, penghapusan, atau penulisan ke Firebase produksi.
4. **Tertunda:** pengujian Android dengan akun nyata. Setelah lingkungan uji siap, periksa kamera/galeri, pengajuan kedua role, kegagalan jaringan, pergantian akun saat preview, dan akses media privat menggunakan dokumen uji nonpribadi. Tes otomatis menggunakan data terisolasi khusus pengujian.

### Hasil QA akhir

| Pemeriksaan | Hasil |
| --- | --- |
| `flutter analyze --no-pub` | 0 error, 0 warning, 69 info lint, sama jumlahnya dengan baseline Tahap 1. Exit 1 pada mode standar; `--no-fatal-infos` menghasilkan exit 0. |
| `flutter test --no-pub --reporter expanded` | **185/185 lulus**. Mencakup pemilihan dibatalkan, retry parsial, status live/ditolak, secure_url wajib pada unsigned, sesi tidak valid, koneksi gagal, penolakan lintas host dan logout saat unduhan. |
| `npm run test:emulator` di firebase_tests | **98/98 lulus**, emulator lokal demo-papikost. Meliputi role, status, UID, asal/jenis lampiran, kelengkapan berkas, kompatibilitas referensi lama dan regresi transaksi Tahap 1. |
| `npm test` di backend/cloudinary | **18/18 lulus**. Meliputi unggah identitas kedua role, penolakan akun menunggu, isolasi antar-pengguna dan hak baca admin berbasis referensi. |

Perbaikan selama QA mencakup pencarian tombol pada tes pemilih lampiran privat, kesalahan sintaks pada validasi URL respons backend yang ditangkap formatter, dan tujuh info lint dari kode baru. Setelah perbaikan, seluruh suite akhir lulus dan jumlah info analyzer kembali ke baseline.

**Kemajuan roadmap: 2 dari 7 tahap implementasi selesai secara lokal (28,6%, bobot sama per tahap, analisis Tahap 0 dikecualikan).** Tahap 3 menunggu persetujuan pengguna.


## Tahap 3 · Verifikasi admin, manajemen akun, notifikasi

**Persetujuan dan cakupan.** Pengguna menyetujui hasil lokal Tahap 2 dan pengerjaan Tahap 3. Dashboard admin membuka Verifikasi Owner, Verifikasi Renter, dan Manajemen Akun. Pada Verifikasi Owner tersedia pintasan ke pemeriksaan properti/kamar lama. Halaman antrean memakai query role dan verificationStatus; profil lama tanpa pengajuan identitas baru tetap ada di Manajemen Akun.

**Keputusan verifikasi.** Admin aktif memeriksa biodata dan gambar privat KTP, KK, serta sertifikat untuk owner. Preview mendukung zoom dan memanggil backend dengan token Firebase. Sebelum ACC, aplikasi memeriksa kembali keterbacaan semua gambar wajib. PROSES adalah status saat menunggu keputusan. Penolakan memerlukan alasan setelah trim, maksimal 500 karakter. Transaksi memeriksa status, referensi dokumen dan ID keputusan sebelumnya, lalu menulis keputusan dan notifikasi bersama. Rules memeriksa kedua sisi transaksi. Riwayat keputusan baru tidak menimpa isVerified pada verifikasi properti lama.

**Notifikasi.** Lonceng pada header katalog renter menunjukkan jumlah belum dibaca dari stream penerima. Menu profil renter dan owner membuka inbox yang diurutkan menurut createdAt. Penerima hanya dapat membaca miliknya dan menandai isRead. Peristiwa yang sudah dihasilkan pada tahap ini adalah keputusan verifikasi; pengirim booking, undangan dan tiket dijadwalkan pada tahap fiturnya.

**Manajemen akun dan keputusan D5.** Pencarian, filter role/status, biodata dan status akun memakai stream pengguna asli. Admin dapat suspend/aktifkan akun lain dengan konfirmasi. Hapus profil memerlukan konfirmasi kedua berupa dialog tindakan hapus untuk akun yang sudah disuspend. Endpoint DELETE /v1/admin/accounts/{uid} memvalidasi token Firebase termasuk pencabutan, membaca kembali peran/status admin dan memeriksa relasi di transaksi Firestore server. Penghapusan diblokir untuk akun sendiri, pengajuan tertunda, pemilik listing, reservasi/booking aktif (termasuk roommate) atau tiket terbuka. Admin terakhir terlindungi karena pemanggil harus admin aktif yang berbeda dari target. Transaksi menghapus hanya profil dan mencatat UID, admin serta waktu di removedAccounts. Identitas Firebase Auth tetap tersimpan; rules menolak pendaftaran ulang profil untuk UID tersebut. Riwayat transaksi serta aset privat tidak dihapus. Ini adalah penghapusan profil aplikasi, bukan penghapusan seluruh data pribadi. Tombstone tidak dapat ditulis klien.

### File Tahap 3

| Area | File baru atau diperbarui |
| --- | --- |
| Admin Flutter | lib/features/admin/presentation/pages/admin_dashboard_page.dart, admin_users_page.dart, identity_queue_page.dart (baru); lib/features/admin/presentation/providers/admin_users_provider.dart |
| Data Flutter | lib/data/repositories/admin_user_repository.dart, lib/data/repositories/notification_repository.dart (baru), lib/data/models/user_model.dart |
| Navigasi dan notifikasi | lib/main.dart, lib/core/router/app_router.dart, lib/features/notifications/notifications_page.dart (baru), lib/features/renter/catalog/pages/catalog_page.dart, lib/features/renter/profile/pages/renter_profile_page.dart, lib/features/owner/presentation/pages/owner_profile_page.dart |
| Akses dan backend | firestore.rules, firestore.indexes.json, backend/cloudinary/index.mjs, backend/cloudinary/account-removal.mjs (baru) |
| QA dan catatan | firebase_tests/package.json, firebase_tests/admin-workflows.test.mjs (baru), backend/cloudinary/test/account-removal.test.mjs (baru), test/widgets/admin/admin_users_test.dart, test/widgets/admin/stage3_workflows_test.dart (baru), PROGRESS.md |

### Konfigurasi dan risiko yang masih perlu diperiksa

- **Backend HTTPS, CLOUDINARY_BACKEND_URL, config/media dan uji Android dengan akun nyata tetap tertunda.** Gunakan alamat HTTPS yang sama untuk PUBLIC_BASE_URL, CLOUDINARY_BACKEND_URL dan config/media.backendBase. API key/secret Cloudinary tetap di server. Tanpa backend, pratinjau dokumen, ACC yang memerlukan dokumen terbaca, dan penghapusan melalui endpoint tidak dapat diverifikasi ujung ke ujung di perangkat.
- Endpoint penghapusan membutuhkan kredensial server Firebase Admin (ADC dari identitas workload) dengan izin memeriksa status pengguna Firebase Auth, membaca relasi, dan melakukan transaksi profil/tombstone. Aturan klien tidak berlaku pada Firebase Admin SDK; pemeriksaan admin dan relasi berada di server dan diuji terhadap emulator. Batasi IAM ke kebutuhan backend dan jangan bundel kredensial ke Flutter.
- Rilis kelak membutuhkan backend terbaru, rules (termasuk larangan pembuatan profil bertanda removedAccounts) dan indeks users(role, verificationStatus) serta notifications(recipientUid, createdAt DESC). Aktifkan rules terlebih dahulu sebelum mengizinkan endpoint penghapusan/klien baru. Uji kesiapan indeks pada lingkungan uji; emulator tidak membuktikan bahwa indeks telah tersedia di Firebase produksi.
- Data historis dan berkas Cloudinary memiliki masa simpan tersendiri; penghapusan profil tidak menjalankan pembersihan aset. Kueri relasi di backend membaca status relasi target; akun dengan riwayat besar memerlukan pengukuran latensi/beban di lingkungan uji. Penambahan jenis relasi baru perlu disertai pembaruan pemeriksaan penghapusan.

### Hasil QA lokal Tahap 3

| Pemeriksaan | Hasil |
| --- | --- |
| `flutter analyze --no-pub` | 0 error, 0 warning, 69 info lint; jumlahnya sama dengan baseline Tahap 2. Analyzer standar keluar dengan kode 1 karena info tersebut. |
| `flutter test --no-pub --reporter expanded` | 188 tes lulus. Termasuk validasi alasan kosong, badge yang berubah setelah notifikasi dibaca, konfirmasi/batal hapus, tautan verifikasi properti lama, serta regresi Tahap 1 dan 2. |
| `npm run test:emulator` di firebase_tests | 102/102 lulus pada demo-papikost. Dua keputusan admin bersamaan menghasilkan satu notifikasi; transaksi tanpa notifikasi, akses lintas penerima, pemberitahuan palsu, suspend diri sendiri dan pembuatan ulang profil terhapus ditolak. |
| `npm test` di backend/cloudinary | 19/19 lulus. Mencakup persyaratan metode HTTP dan token pada endpoint hapus serta regresi media privat. |

Saat pemeriksaan awal, tes navigasi detail pengguna gagal karena penambahan biodata menempatkan tombol verifikasi properti di luar layar. Tes kini menggulir ke tombol tersebut dan memastikan halaman lama terbuka. Lint baru pada kode Tahap 3 juga diperbaiki.

**Status: Tahap 3 selesai secara lokal, menunggu tinjauan pengguna.** Tiga dari tujuh tahap implementasi selesai (42,9%, bobot sama per tahap). Tidak ada deployment, migrasi, penghapusan, atau penulisan Firebase produksi. Tahap 4 menunggu persetujuan tersendiri.


## Tahap 4 · Katalog kamar dan verifikasi identitas

**Cakupan lokal.** Renter dapat melihat katalog yang mendapat ACC admin. Di detail kamar, Pesan Kamar dan Patungan mengikuti stream profil aktif. Sebelum verifikasi, banner mengarahkan renter ke Upload Berkas. Untuk owner, tombol Tambahkan Kamar, halaman manajemen dan formulir edit mengikuti status identitas. Tautan langsung ke formulir pengajuan atau tambah kamar mengarahkan pengguna yang belum terverifikasi ke halaman berkas perannya. Repository dan Security Rules memeriksa hak akses saat data ditulis. Riwayat reservasi lama dan menu moderasi admin tetap memakai ID listing yang sama.

**Keputusan kerja D4.** Satu listing mewakili tipe kamar dengan beberapa unit. Harga merupakan tarif bulanan per unit. Sewa solo menggunakan satu tempat dan formulir patungan menyediakan kapasitas dua sampai empat orang sesuai batas alur lama. Setiap persetujuan mengurangi stok satu unit. Untuk booking berdurasi pada tahap berikut, asumsi perencanaannya adalah periode sejak tanggal masuk sampai awal hari yang sama setelah durasi dalam bulan kalender, dengan penyesuaian ke hari terakhir bulan jika perlu. Reservasi lama dengan checkOutDate kosong tetap mengikuti alur lama. Pengujian saat ini mencakup stok dan kapasitas; penutupan masa sewa serta pelepasan stok menunggu alur booking.

**Penyimpanan dan kompatibilitas.** Aplikasi menulis metadata rooms/{id}, termasuk fotoUrls dan kapasitas, bersama kost/{id} dalam batch atau transaksi. Koleksi kost tetap menjadi sumber stok unit, moderasi dan stream katalog. Rules memeriksa kesesuaian nilai di kedua dokumen. Edit mengembalikan listing ke antrean moderasi, menjaga jumlah unit yang sudah terisi, dan mempertahankan createdAt. Persetujuan unit terakhir mengubah rooms.isAvailable dalam transaksi reservasi. Penghapusan kamar kosong membersihkan kedua dokumen; kamar berpenghuni dilindungi. Reservasi pending lama pada kamar yang sudah dihapus tetap memiliki snapshot dan dapat ditolak. Data lama tanpa kapasitas tetap terbaca, dengan asumsi satu orang untuk solo dan batas historis empat untuk patungan. Dokumen rooms untuk listing lama baru ditulis ketika owner menyimpan perubahan.

**File Tahap 4**

| Area | File yang diperbarui |
| --- | --- |
| Model dan akses data | lib/data/models/user_model.dart, lib/data/models/kost_model.dart, lib/data/repositories/kost_repository.dart, lib/data/repositories/reservation_repository.dart |
| Navigasi dan UI | lib/core/router/app_router.dart, lib/features/owner/presentation/providers/owner_provider.dart, lib/features/owner/presentation/pages/owner_dashboard_page.dart, lib/features/owner/presentation/pages/kost_management_page.dart, lib/features/renter/catalog/pages/kost_detail_page.dart, lib/features/renter/reservation/pages/reservation_form_page.dart |
| Otorisasi dan media | firestore.rules, backend/cloudinary/photo-service.mjs |
| Pengujian dan catatan | firebase_tests/kost.rules.test.mjs, backend/cloudinary/test/photo-service.test.mjs, test/backend/repositories/kost_repository_test.dart, test/backend/repositories/reservation_repository_test.dart, test/providers/owner_kost_provider_test.dart, test/widgets/kost/kost_catalog_test.dart, test/widgets/kost/kost_photo_form_test.dart, PROGRESS.md |

**Persiapan rilis yang masih tertunda.** Uji Android dengan akun nyata, backend HTTPS, CLOUDINARY_BACKEND_URL dan config/media tetap tertunda. Rilis memerlukan koordinasi versi aplikasi, rules dan layanan media. Klien lama yang mengambil seluruh koleksi kost tanpa filter ACC akan ditolak oleh rules baru untuk renter. Klien lama juga perlu diperbarui untuk mengubah listing yang sudah memiliki pasangan rooms. Foto katalog tetap mendukung unggahan Cloudinary dan tautan HTTPS lama. Preset unsigned bersifat publik; rules melindungi publikasi listing, sedangkan pembatasan ukuran dan format unggahan unsigned perlu diperiksa di Cloudinary. Dokumen identitas tetap menggunakan layanan privat. Semua pengujian memakai fixture lokal atau emulator pada demo-papikost.

### Hasil QA lokal Tahap 4

| Pemeriksaan | Hasil akhir |
| --- | --- |
| `flutter analyze --no-pub` | 0 error, 0 warning, 69 info lint, sama dengan baseline Tahap 3. Analyzer standar keluar dengan kode 1 karena info lint. |
| `flutter test --no-pub --reporter expanded` | 192 tes lulus. Termasuk rute langsung kedua peran, perubahan hak pesan dari belum terverifikasi ke terverifikasi lalu ditolak pada halaman yang sama, editor owner terkunci, penyimpanan foto serta regresi fitur lama. |
| `npm run test:emulator` di firebase_tests | 106/106 lulus di demo-papikost. Mencakup edit foto dan hapus kamar kosong secara atomik, penolakan perubahan sepihak dan benturan ID lintas owner, pembatasan identitas, moderasi, kapasitas, stok terakhir serta perlindungan kamar berpenghuni. |
| `npm test` di backend/cloudinary | 20/20 lulus. Endpoint foto katalog menolak owner yang belum terverifikasi. Tes media privat turut lulus. |

Pada pengujian awal, analyzer menemukan pemeriksaan null yang berlebih pada profil renter. Pemeriksaan diperbaiki. Pengujian widget perubahan status sempat tertahan pada fixture asinkron. Setelah font tes dimuat sebelum render dan stream status dikendalikan secara sinkron, suite penuh selesai. Formulir mempertahankan satu foto katalog per listing sesuai batas data versi lama, tersimpan sebagai daftar fotoUrls.

**Kemajuan lokal 4 dari 7 tahap (57,1%).** Tahap 4 siap ditinjau. Tahap 5 menunggu persetujuan. Tidak ada deployment atau perubahan data produksi.

## Tahap 5 · Booking dan undangan patungan (27 November 2026)

Pengguna menyetujui pengerjaan F07 dan F08. Formulir sewa solo dan patungan kini memakai koleksi `bookings`. Untuk patungan, renter menambahkan teman melalui email, melihat tarif bulanan per orang dan total berdasarkan durasi, lalu mengirim undangan. Ringkasan dan riwayat menampilkan status sebenarnya. Tab reservasi lama tetap menyediakan riwayat serta tindakan lama. Penghitung dashboard dan tab Pengajuan owner membaca booking baru setelah masuk status `MENUNGGU_OWNER`.

### Keputusan akses dan transaksi

- **D2.** Tiga endpoint POST di backend HTTPS yang ada menangani `/v1/bookings/lookup`, `/submit` dan `/answer` di bawah prefiks yang sama. Backend memeriksa Firebase ID token termasuk pencabutan dan memeriksa profil peran aktif. Pencarian email tepat hanya mengembalikan UID, nama, dan email kandidat. Untuk kapitalisasi lama backend dapat mencocokkan UID dari Firebase Auth, lalu memeriksa ulang email profil. Kuota pencarian 15 per akun per menit tersimpan di Firestore dan berlaku lintas instans. Hak baca profil dan dokumen identitas tetap privat.
- **Pengajuan.** Transaksi server membaca kembali profil peserta dan pemilik, harga, moderasi, kapasitas dan stok dari listing. Transaksi yang sama membuat booking, penanda pengajuan aktif pemesan utama per kamar, serta satu notifikasi per undangan. Sewa solo langsung menunggu owner. Tarif bulanan dibagi jumlah peserta, termasuk pemesan. Tanggal masuk dan akhir eksklusif disimpan sebagai tanggal kalender UTC. Jika bulan tujuan lebih pendek, tanggal akhir jatuh pada hari terakhir bulan tersebut.
- **Persetujuan.** Kartu undangan dapat dijawab meskipun telah dibaca. Hanya penerima dapat menjawab. Semua ACC memindahkan booking ke antrean owner setelah pemeriksaan kelayakan terakhir. Satu Tolak menutup pengajuan dan undangan lain, melepas penanda pengajuan aktif, serta mengirim satu notifikasi pembatalan kepada pemesan. ID permintaan dan notifikasi stabil serta pembacaan ulang di dalam transaksi menangani klik ulang dan respons bersamaan. Stok tetap mengikuti aturan persetujuan sewa.
- **Kompatibilitas.** Saat nantinya dirilis, aplikasi baru mengirim seluruh pengajuan melalui backend. Rules menutup pembuatan patungan manual versi lama yang melewati persetujuan teman. Reservasi lama yang sudah tersimpan tetap dapat ditinjau melalui tab lama. Pemeriksaan penanda kedua alur mencegah pemesan membuat pengajuan solo lama dan booking baru yang sama-sama aktif pada kamar yang sama.

### File Tahap 5

| Area | File |
| --- | --- |
| Backend dan keamanan | backend/cloudinary/bookings.mjs (baru), backend/cloudinary/index.mjs, firestore.rules, firestore.indexes.json |
| Data dan navigasi Flutter | lib/data/repositories/booking_repository.dart (baru), lib/data/repositories/notification_repository.dart, lib/main.dart, lib/core/router/app_router.dart |
| Layar | lib/features/renter/reservation/pages/reservation_form_page.dart, reservation_success_page.dart dan booking_list.dart (baru) pada direktori yang sama, lib/features/notifications/notifications_page.dart, lib/features/kost/presentation/pages/reservation_history_page.dart, lib/features/owner/presentation/pages/owner_dashboard_page.dart dan reservation_management_page.dart |
| QA | test/widgets/reservation/booking_flow_test.dart (baru), backend/cloudinary/test/bookings.test.mjs (baru), firebase_tests/bookings.test.mjs (baru), firebase_tests/kost.rules.test.mjs, firebase_tests/package.json, PROGRESS.md |

### Kebutuhan sebelum rilis

Uji Android lintas akun nyata, backend HTTPS dan kesiapan indeks produksi masih tertunda. Backend membutuhkan Firebase Admin melalui identitas workload yang dapat memverifikasi pencabutan token, menemukan UID melalui email, dan menjalankan transaksi terkait booking. Aplikasi memakai `CLOUDINARY_BACKEND_URL` yang menunjuk ke `PUBLIC_BASE_URL` layanan tersebut. Konfigurasi `config/media` tetap diperlukan untuk media privat. Rilis terkoordinasi memerlukan backend, rules dan indeks booking untuk riwayat pemesan serta antrean owner, disusul aplikasi baru. Tanpa backend HTTPS aktif, pencarian, pengajuan, dan jawaban undangan akan menampilkan pesan kegagalan. Tidak ada deployment, migrasi, atau penulisan data produksi pada tahap ini.

### Hasil QA lokal Tahap 5

| Pemeriksaan | Hasil akhir |
| --- | --- |
| `flutter analyze --no-pub` | 0 error, 0 warning, 69 info lint. Setelah memperbaiki lint pada perubahan Tahap 5, jumlahnya kembali ke baseline Tahap 4. Analyzer standar keluar dengan kode 1 karena info tersebut. |
| `flutter test --no-pub --reporter expanded` | 194 tes lulus. Tes baru memeriksa penambahan dan penghapusan email, harga bulanan dan total durasi, batas kapasitas, serta aksi pada kartu undangan yang sudah dibaca atau ditutup. |
| `npm run test:emulator` di firebase_tests | 113/113 lulus pada demo-papikost. Termasuk pencarian email sendiri, ganda dan tidak layak, data minimum, kuota, perubahan kelayakan sesudah pencarian, harga dan kapasitas, klik ulang, balasan bersamaan, pembatalan tunggal, isolasi antrean owner dan konflik dengan reservasi lama. |
| `npm test` di backend/cloudinary | 22/22 lulus. Mencakup metode HTTP, sesi tidak sah, validasi permintaan, akhir sewa pada bulan pendek dan regresi media privat. |

**Status lokal 5 dari 7 tahap selesai (71,4%, bobot sama per tahap).** Tahap 5 siap ditinjau. Tahap 6 menunggu persetujuan pengguna.

## Tahap 6 · Keputusan owner dan Kamar Saya (27 November 2026)

**Review owner.** Dari antrean Pengajuan, owner membuka detail sewa solo atau patungan, memeriksa tanggal, harga per orang, catatan, biodata pemesan dan teman sekamar, serta melihat KTP/KK per peserta. Endpoint POST `review`, `document` dan `decide` menggunakan backend booking dengan Firebase ID token. Backend memeriksa role dan status aktif owner, kepemilikan booking, status MENUNGGU_OWNER serta hubungan peserta. Hanya biodata peserta terverifikasi dan aktif yang tersedia. Backend mengambil aset authenticated melalui referensi privat peserta dan memeriksa ulang akses serta referensi sesudah unduhan. Respons foto memakai no-store. Layar melepas preview saat akses berakhir atau aplikasi masuk latar belakang.

**Keputusan, stok, dan notifikasi.** Persetujuan memeriksa kelayakan semua peserta, masa sewa, harga, moderasi, kapasitas dan stok terbaru dalam satu transaksi. Persetujuan mengurangi satu unit kost, menyelaraskan isAvailable pada rooms untuk listing berpasangan, serta menyimpan detail kamar dan status DISETUJUI. Penolakan melepas penanda pengajuan tanpa mengurangi stok. Pemesan dan setiap teman menerima notifikasi STATUS_BOOKING dalam commit yang sama. Pengulangan keputusan yang sama aman. Listing lama tetap memakai sumber stok sebelumnya.

**Kamar Saya.** Tab renter menggabungkan dua stream booking DISETUJUI melalui mainRenterId dan roommateUids, dengan deduplikasi per ID dokumen. Rules membatasi pembacaan oleh teman sekamar pada peserta yang tercantum di booking yang disetujui. Halaman menampilkan foto, alamat dan fasilitas yang tersedia, harga, tanggal sewa, pemesan utama dan teman sekamar. Kamar yang akan ditempati tampil terpisah. Tanggal check-out merupakan batas eksklusif; tampilan memperbarui hari pada tengah malam WIB dan saat aplikasi kembali aktif. Alur tiket lama tetap tersedia; integrasi tiket baru dijadwalkan pada Tahap 7.

**Pelepasan stok.** Job server `npm run leases:release` memproses booking yang telah jatuh tempo dan ditandai inventoryHeld pada saat persetujuan. Stok unit, ketersediaan katalog, penanda booking dan waktu pelepasan diperbarui secara atomik. Penjadwal dapat mengulang job setelah gagal. Persetujuan lama tanpa penanda pengurangan stok tidak diubah oleh job.

| Area | File Tahap 6 |
| --- | --- |
| Backend | backend/cloudinary/bookings.mjs, index.mjs, photo-service.mjs, package.json, release-expired.mjs (baru) |
| Firebase | firestore.rules, firestore.indexes.json |
| Flutter | lib/data/repositories/booking_repository.dart, lib/core/router/app_router.dart, lib/features/kost/presentation/pages/renter_shell_page.dart, lib/features/renter/reservation/pages/booking_list.dart dan my_rooms_page.dart (baru), lib/features/owner/presentation/pages/booking_review_page.dart (baru) |
| QA dan catatan | firebase_tests/bookings.test.mjs, test/widgets/reservation/stage6_rooms_test.dart (baru), PROGRESS.md |

**Pekerjaan sebelum rilis.** Uji Android dengan akun nyata, aset privat Cloudinary, backend HTTPS, CLOUDINARY_BACKEND_URL dan config/media tetap tertunda. Rilis memerlukan backend, rules, indeks baru dan penjadwal job pelepasan stok dengan identitas server berizin, FIREBASE_PROJECT_ID yang sesuai, serta pemantauan job gagal. Acuan hari sewa yang dipakai adalah WIB. Jika job tertunda, kamar kedaluwarsa hilang dari daftar aktif pada waktunya tetapi stok baru kembali setelah job berhasil. Pengembangan hanya menggunakan lingkungan lokal dan emulator demo-papikost.

### Hasil QA lokal Tahap 6

| Pemeriksaan | Hasil akhir |
| --- | --- |
| `flutter analyze --no-pub` | 0 error, 0 warning, 69 info lint, sama dengan baseline Tahap 5. Empat lint baru pada pemeriksaan awal sudah diperbaiki. Analyzer standar keluar dengan kode 1 karena info lint. |
| `flutter test --no-pub --reporter expanded` | 197/197 lulus. Termasuk deduplikasi dua stream, daftar kosong, sewa aktif/mendatang/berakhir, serta penutupan layar biodata dan kontrol dokumen ketika akses dicabut saat unduhan berjalan. |
| `npm run test:emulator` di firebase_tests | 118/118 lulus pada demo-papikost. Mencakup dua pemesan memperebutkan unit terakhir, keputusan ulang, notifikasi semua peserta, akses lintas akun, penolakan preview sesudah keputusan, respons HTTP foto privat, kompatibilitas stok lama dan pelepasan stok serentak pada akhir sewa. |
| `npm test` di backend/cloudinary | 22/22 lulus, termasuk regresi autentikasi dan media privat. |

**Status lokal 6 dari 7 tahap selesai (85,7%).** Tidak ada deployment atau perubahan data produksi. Tahap 7 menunggu persetujuan pengguna.

## Tahap 7 · Tiket kerusakan dan penerimaan lintas peran

**Perubahan lokal.** Pemesan solo, pemesan patungan dan teman yang diterima dapat membuka **Kamar Saya → Tiket kerusakan** selama sewa aktif. Setiap laporan menyimpan identitas kamar, owner dan pelapor dari Firestore. Semua penghuni aktif pada booking yang sama dapat memantau riwayatnya. Owner dapat menyelesaikan perbaikan yang sudah dilaporkan meskipun masa sewa kemudian berakhir. Pembuatan tiket mengirim pemberitahuan ke owner. Pada tiket booking baru, setiap perubahan status oleh owner mengirim pemberitahuan kepada pelapor. Transaksi menyimpan tiket dan notifikasinya bersama, termasuk saat permintaan diulang.

**Media dan akses.** Endpoint `/v1/photos/roomTicket` menggunakan token Firebase serta header `X-Booking-Id`. Server memeriksa role, akun aktif, keanggotaan dan tanggal sewa WIB. Foto opsional disimpan sebagai aset Cloudinary authenticated. Referensinya terikat pada booking dan UID pengunggah. Sebelum tiket dikirim, hanya pengunggah yang masih berhak yang dapat membuka foto. Sesudah foto ditautkan, owner terkait dan penghuni aktif dapat melihatnya. Backend memeriksa kembali izin sebelum mengirim byte. Firestore Rules membatasi pembacaan tiket dan menyerahkan mutasi format baru kepada backend. UI menunggu konfirmasi server sebelum membuka formulir.

**Kompatibilitas.** Ikon riwayat pada Kamar Saya membuka tiket reservasi lama, termasuk daftar lampiran dan catatan pemilik. Rute lama tetap tersedia, termasuk pembuatan laporan melalui reservasi lama yang memenuhi syarat. Sesuai keputusan D4, reservasi lama `APPROVED` tanpa check-out mengikuti perilaku sebelumnya. Reservasi lama bertanggal akhir hanya menerima laporan baru di dalam periode itu. Tautan edit/detail tanpa argumen kembali ke arsip. Arsip sekarang memfilter UID dan status lama agar kuerinya tetap diizinkan ketika akses tiket baru berakhir. Klien lama dengan kueri hanya berdasarkan renterId memerlukan pembaruan terkoordinasi sebelum rules baru diaktifkan.

| Area | File yang dibuat atau diperbarui pada Tahap 7 |
| --- | --- |
| Navigasi dan tampilan | `lib/features/renter/ticket/pages/room_tickets.dart` (baru), `ticket_form_page.dart`, `ticket_detail_page.dart`, `lib/features/renter/reservation/pages/my_rooms_page.dart`, `lib/features/kost/presentation/pages/renter_shell_page.dart`, `lib/core/router/app_router.dart` |
| Data dan status owner | `lib/data/models/ticket_model.dart`, `picked_photo.dart`, `lib/data/repositories/booking_repository.dart`, `ticket_repository.dart`, `cloudinary_repository.dart`, `lib/core/widgets/photo_upload_field.dart`, `lib/features/owner/presentation/providers/owner_provider.dart`, `lib/main.dart` |
| Backend dan akses | `backend/cloudinary/bookings.mjs`, `index.mjs`, `photo-service.mjs`, `firestore.rules`, `firestore.indexes.json` |
| Pengujian dan progres | `test/widgets/ticket/room_tickets_test.dart` (baru), `test/backend/repositories/cloudinary_repository_test.dart`, `test/app/widget_test.dart`, `test/widgets/reservation/stage6_rooms_test.dart`, `test/widgets/shared/photo_upload_field_test.dart`, `test/widgets/verification/identity_documents_page_test.dart`, `firebase_tests/bookings.test.mjs`, `firebase_tests/kost.rules.test.mjs`, `backend/cloudinary/test/photo-service.test.mjs`, `PROGRESS.md` |

### Pemetaan penerimaan akhir

| Kebutuhan | Bukti lokal dari rangkaian regresi | Penerimaan pada perangkat yang masih tertunda |
| --- | --- | --- |
| F01, F13 | Startup tanggal Indonesia, stream profil, batas role, data lama/v2, loading/empty/error dan retry | Login, logout, pergantian akun dan suspend saat aplikasi terbuka |
| F02, F03 | Validasi foto publik/privat, unggah parsial, pengajuan ulang dan pencabutan akses | Kamera/galeri Android, izin perangkat, unggahan ke akun Cloudinary uji dan preview setelah logout |
| F04, F05, F12 | Antrean admin, keputusan dan notifikasi atomik, isolasi penerima, akun aktif dan proteksi relasi | Verifikasi/tolak dengan alasan, notifikasi antarperangkat, suspend/aktifkan dan uji hapus pada akun khusus lingkungan uji |
| F06 | Gate renter/owner, moderasi, stok dan katalog lama/baru | Cek navigasi langsung, perubahan izin saat layar terbuka dan foto listing |
| F07, F08 | Validasi email/kapasitas, harga patungan, undangan, respons serentak dan retry | Dua perangkat renter, penolakan dan penerimaan semua undangan |
| F09, F10 | Keputusan owner, stok terakhir, penutupan preview, deduplikasi peserta dan batas hari WIB | Review dokumen sebelum keputusan, Kamar Saya solo/patungan, check-out dan job pelepasan stok |
| F11 | Tiket solo/patungan, foto privat, riwayat lama, akses peserta dan transisi owner dengan notifikasi | Laporkan kerusakan dari akun teman sekamar dengan kamera, putus/sambung jaringan, cek notifikasi pelapor dan penutupan akses setelah sewa |

### Konfigurasi manual dan uji yang masih tertunda

1. Siapkan **lingkungan uji terpisah** dengan Firebase Authentication Email/Password aktif, konfigurasi Google Services yang cocok dengan aplikasi Android, profil UID nyata untuk admin, owner, renter utama dan teman sekamar, serta data kamar yang sah. Periksa profil lama dan v2. Uji perangkat nyata belum dijalankan. `adb devices -l` tidak menemukan perangkat dan `emulator -list-avds` tidak menemukan AVD.
2. Siapkan backend Node HTTPS yang terjangkau perangkat. Atur `FIREBASE_PROJECT_ID`, identitas workload/ADC untuk pemeriksaan token termasuk pencabutan, akses Firebase Auth dan transaksi Firestore, serta `PUBLIC_BASE_URL`. Teruskan Authorization dan X-Booking-Id melalui proxy. Samakan URL HTTPS ini dengan `CLOUDINARY_BACKEND_URL` pada build Flutter dan field string `backendBase` di dokumen Firestore `config/media` (tanpa garis miring akhir).
3. Pasang `CLOUDINARY_CLOUD_NAME`, `CLOUDINARY_API_KEY` dan `CLOUDINARY_API_SECRET` di server. Pada klien hanya isi konfigurasi publik katalog (cloud name dan unsigned preset) serta URL backend. Batasi preset katalog untuk gambar sesuai format/ukuran. Verifikasi akses authenticated Cloudinary untuk dokumen dan bukti tiket termasuk turunan, serta pastikan akses tanpa token gagal. Tetapkan retensi unggahan privat yang ditinggalkan sebelum formulir terkirim.
4. Rencanakan aktivasi terkoordinasi backend, build aplikasi, Firestore Rules dan seluruh indeks dalam `firestore.indexes.json`. Tambahan tahap ini adalah `tickets(renterId, status)` untuk arsip. Verifikasi kesiapan indeks di proyek uji termasuk query foto, booking, notifikasi, arsip dan administrasi. Jadwalkan serta pantau job server `npm run leases:release` sesuai batas hari WIB. Rilis, migrasi dan tindakan terhadap data produksi memerlukan keputusan terpisah.

### Hasil pengujian Tahap 7

| Pemeriksaan | Hasil akhir |
| --- | --- |
| `flutter analyze --no-pub` | 0 error, 0 warning, 69 info lint. Jumlahnya sama dengan baseline Tahap 6. Kode keluar 1 karena info lint. |
| `flutter test --no-pub --reporter expanded` | 199/199 lulus. Termasuk formulir dari kamar aktif, konfirmasi pengiriman, status dan penutupan form saat akses dicabut, rute arsip tanpa argumen, penolakan referensi foto booking lain, serta regresi tahap sebelumnya. |
| `npm run test:emulator` di firebase_tests | 121/121 lulus pada demo-papikost. Mencakup solo dan patungan, akses lintas pengguna, akun suspend, pembatalan/penolakan, batas awal/akhir sewa, penolakan penulisan tiket baru secara langsung, retry serentak, notifikasi tunggal per transisi, foto per kamar, akses arsip, serta perbaikan yang diselesaikan setelah check-out. |
| `npm test` di backend/cloudinary | 23/23 lulus. Pengujian HTTP membuktikan unggahan bukti memerlukan izin atas kamar, memakai delivery authenticated dan menolak pengiriman byte bila hak akses berubah selama proses unduh. Cloudinary nyata belum diuji. |

Saat pemeriksaan, satu info lint baru pada header booking dan kesalahan sintaks sementara pada validasi ID foto diperbaiki. Formatter, analyzer dan seluruh tes Flutter kemudian dijalankan ulang. Pengembangan dan pengujian hanya menyentuh lingkungan lokal. Tidak ada deployment, migrasi, penghapusan atau penulisan data produksi.

**Implementasi lokal 7 dari 7 tahap selesai (100%).** Penerimaan akhir lintas peran menunggu konfigurasi layanan uji dan pengujian Android dengan akun nyata sebagaimana dirinci di atas.

### Perbaikan setelah Tahap 7 · Pemilihan berkas identitas di Android

Form Upload Berkas sebelumnya menonaktifkan pemilih kamera dan galeri ketika alamat backend privat belum dikonfigurasi. Pemohon kini dapat memilih dan melihat pratinjau foto di HP. Pilihan hanya disimpan di memori formulir dan dilepas saat halaman ditutup. Pengiriman tetap memerlukan backend HTTPS, sesi yang sah dan semua berkas wajib. Tanpa konfigurasi, tombol kirim nonaktif dan formulir menjelaskan alasannya.

Perubahan ada di `lib/features/auth/presentation/pages/identity_documents_page.dart` dan `test/widgets/verification/identity_documents_page_test.dart`. Seluruh 200 tes Flutter lulus, termasuk pemilihan KTP dan KK tanpa permintaan unggah atau penulisan profil. Analyzer mencatat 69 info lint seperti baseline. Pengujian kamera/galeri pada HP nyata dan unggah ujung ke ujung masih tertunda.

### Mode lokal Android dan unggah file KTP/KK

Form Upload Berkas menyediakan kamera, galeri, dan pemilih file JPG, PNG atau WebP dengan batas 5 MB. Setelah pemohon menekan Kirim berkas, backend mengunggah gambar sebagai aset authenticated di Cloudinary. Profil baru masuk antrean verifikasi setelah semua unggahan berhasil. Pesan konfigurasi panjang di formulir dihapus. Jika layanan belum tersedia saat pengiriman, pilihan berkas tetap dapat dicoba kembali selama formulir terbuka.

Mode debug `PAPIKOST_LOCAL=true` menggunakan akun serta data terpisah di Firebase Emulator proyek demo-papikost. Kamar Saya, manajemen reservasi, serta verifikasi owner/renter memakai aturan lokal. Skrip `tool/local.ps1` dan bagian Mode lokal Android di README menjelaskan cara menjalankan Firebase, backend dan aplikasi lewat USB, serta menyiapkan admin uji.

Pengujian lokal mencakup 200 tes Flutter, 121 tes Firestore Emulator dan 23 tes backend. Pemeriksaan integrasi memakai token asli dari Auth Emulator untuk membaca profil melalui rules Firestore lokal dan mencapai validasi file di endpoint identitas. APK debug lokal berhasil dibangun. Pengujian pada HP dan pengiriman gambar sampai tersimpan di akun Cloudinary masih menunggu perangkat serta kredensial Cloudinary uji.

## Tahap 8 — pemulihan checkpoint, 4 Desember 2026

Workspace aktif di Downloads/ok memuat migrasi, manifest .dart_tool/stage8-manifest.txt dan arsip rollback/stage8-before.zip. Workspace ini tidak mempunyai .git. Salinan asal yang memuat tool/start-phone-backend.ps1 memiliki HEAD e8aa272 dan perubahan lokal (78 entri modified, 37 untracked pada status ringkas). Riwayat Tahap 1–7 di atas disalin dari sana. Skrip laptop termasuk implementasi lama.

- Sudah terpasang pada workspace aktif: Auth, Firestore, Functions api dan releaseExpired, upload Cloudinary signed dan penyajian privat authenticated. Konfigurasi Firebase tidak mendeploy Storage.
- Bukti di .dart_tool: stage8-analyze-result.log bersih, stage8-flutter-result.log 194 lulus, stage8-rules-verified.log 124 lulus, stage8-node22.log 26 lulus, stage8-node22-smoke.log 1 lulus dan integrasi penyedia dilewati, stage8-apk-result.log sukses. Percobaan berikutnya stage8-node22-rules.log terputus setelah emulator Firestore keluar dengan kode 1. Angka 200 pada Tahap 7 berasal dari suite di salinan asal.
- File checkpoint: PROGRESS.md. Berikutnya: lepaskan hostname historis dari klien dan server, periksa alur dokumen lama, validasi bagian yang berubah dan build Android. Pengujian penyedia nyata, signing distribusi, deployment dan uji HP dengan laptop mati masih terbuka.

### Kompatibilitas dokumen historis

- lib/core/config/cloudinary_config.dart memetakan path privat lama ke endpoint Functions. functions/photo-service.mjs, functions/runtime.mjs dan functions/bookings.mjs mencocokkan referensi dengan basis historis dari konfigurasi Firestore. Token dikirim ke Functions dan pembacaan berkas memakai public ID Cloudinary. README.md mencatat prasyarat untuk arsip lama.
- Pengujian terdampak: 19/19 tes Flutter (config dan repository), 18/18 tes layanan foto pada Node 22. Fixture di test/core/config/cloudinary_config_test.dart dan functions/test/photo-service.test.mjs memakai hostname sintetis.
- Bukti tambahan ditemukan di .dart_tool/stage8-integration.log: integrasi sebelumnya 12/12 lulus pada Node 24, mencakup Cloudinary nyata (termasuk KTP/KK dan pemeriksaan akses) dan Gemini. Panggilan penyedia tersebut sudah teruji.
- Berikutnya: jalankan regresi historis baru dalam functions/test-emulator.mjs dan selesaikan build APK dari klien terbaru.

### Validasi akhir lokal, 4 Desember 2026

- Pada Node 22, tool/test-stage8.ps1 berhasil menjalankan Auth, Firestore dan Functions di emulator demo sementara. Kedua tes lokal lulus: rute HTTP dan autentikasi, serta akses KK historis untuk owner reservasi yang benar dengan pemeriksaan ulang sesudah unduh. Suite penyedia langsung dilewati karena hasil 12/12 sudah tersedia. Berkas override secret sementara sudah dibersihkan oleh skrip.
- flutter build apk --release --no-pub berhasil menghasilkan build/app/outputs/flutter-apk/app-release.apk (66,3 MB menurut Flutter). SHA-256 APK: 04C8BEBD79A5145DEEE01BE37DBE7B80431FC9252F0C784BBD0DB34C6659AE4F. apksigner memverifikasi sertifikat Android Debug. Build distribusi harus memakai kunci pemilik. Gradle memberi peringatan dukungan mendatang untuk AGP 8.11.1.
- Pemindaian lib, functions, tool, firebase.json dan dependensi Flutter tidak menemukan hostname tunnel atau pemakaian Firebase Storage. Pembandingan dengan rollback/stage8-before.zip dan manifest menunjukkan perubahan frontend, endpoint media, konfigurasi dan rules. Hasil 124/124 Firestore sebelumnya tetap menjadi baseline untuk rules yang sama; percobaan penuh Node 22 sebelumnya terputus, dan tidak diulang. Dua tes integrasi Node 22 di atas memakai emulator baru tanpa mengosongkan database.
- File bagian ini: functions/test-emulator.mjs, PROGRESS.md dan APK hasil build. Status: implementasi lokal selesai, siap masuk proses deployment setelah persetujuan. Sebelum rilis periksa konfigurasi media historis jika digunakan, secrets, indeks, billing, dan signing sebagaimana README.md. Sesudah deployment, uji akun renter/owner/admin lewat HP dengan laptop mati dan periksa jadwal releaseExpired pada Cloud Scheduler. Tidak dilakukan deployment, reset database atau penghapusan data pengguna.

### Perbaikan build Android debug

- Manifest debug merujuk ke resource yang hilang. File android/app/src/debug/res/xml/local_network_security.xml dipulihkan dari konfigurasi proyek lama untuk koneksi emulator di 127.0.0.1 dan localhost.
- Verifikasi: flutter build apk --debug --no-pub berhasil (exit 0); artefak build/app/outputs/flutter-apk/app-debug.apk tersedia. Gradle masih menampilkan peringatan native access dan AGP 8.11.1.
- Langkah berikutnya: jalankan aplikasi debug pada perangkat Android untuk memeriksa startup.

## Kesiapan produksi — 4 Desember 2026
### Tahap 1 — diagnosis selesai, deployment tertahan
Audit baca-saja terhadap papikost-913c2: billingEnabled=false. Cloud Functions, Run, Build, Scheduler dan Secret Manager DISABLED. Metadata ketiga secret dan inventaris fungsi ditolak SERVICE_DISABLED, sehingga keberadaan versinya tidak dapat dikonfirmasi. 20 probe di URL Functions Jakarta mengembalikan HTML 404, termasuk GET /health, delapan POST booking, delapan POST foto, GET media, POST chat dan OPTIONS akun dummy. Tidak ada penghapusan atau mutasi produksi.
Export onRequest bernama api di asia-southeast2 dan prefix /api Flutter cocok. Handler Node meneruskan metode asli, menambahkan /api sekali, tanpa router Express terpisah. Health check yang sudah tersedia hanya mengembalikan {ok:true}. Build produksi memakai URL HTTPS kanonis, flag emulator hanya berlaku dalam debug. CLOUDINARY_BACKEND_URL dan PAPIKOST_API_ORIGIN tidak dipakai oleh build ini. config/media.backendBase produksi masih origin tunnel historis; legacyBackendBase kosong. Pertahankan origin lama sebagai metadata pencocokan, jangan hubungi origin tersebut. Setelah persetujuan, migrasikan field tersebut melalui write atomik yang juga mengisi legacyBackendBase. Cloud Functions produksi memerlukan Blaze.

### Tahap 2 — kode lokal media
Unggah baru untuk KTP/KK memakai POST identity dengan ID token dan delivery authenticated. Admin membaca melalui endpoint privat. Owner mendapat byte dari handler document dengan pemeriksaan transaksi sebelum dan setelah unduh. Rules lokal menolak URL publik baru bahkan pada folder UID sendiri. Foto katalog, avatar, kamar dan fasilitas menggunakan layanan signed dengan delivery upload. Bukti dan sertifikat tetap authenticated. Aset lama yang sudah publik memerlukan inventarisasi serta migrasi terpisah di Cloudinary; perubahan APK/rules tidak mencabut URL lama. Belum ada penulisan ke penyedia produksi.

### Tahap 3 — patungan lokal
Handler lookup, submit, answer, decide dan lock/stok transaksional sudah ada. Ditambahkan notifikasi pemilik tepat saat peserta terakhir menerima undangan, dalam transaksi yang sama. Undangan duplikat dan keputusan ulang tetap idempoten. Pengujian regresi lengkap dijalankan pada tahap 7; endpoint transaksi produksi masih 404.

### Tahap 4 — review booking lokal
Form owner menggunakan halaman review yang sama untuk solo berjadwal dan booking patungan. Handler review/document membatasi koleksi, memeriksa owner aktif, status pending dan UID peserta, serta memeriksa kembali izin setelah unduh. Persetujuan solo tetap memakai transaksi Firestore yang ada. Trigger notifySoloDecision mengirim notifikasi hasil ke renter dan menahan duplikasi saat event diulang. Trigger memerlukan deployment dan Eventarc di produksi.

### Tahap 5 — tiket lokal
Upload roomTicket sudah mengikat UID dan bookingId ke bukti authenticated. Query baca bukti kini mencari tiket dengan bookingId, uploader dan referensi foto sekaligus. Renter hanya dapat mengirim pada masa sewa aktif. Owner mengubah MENUNGGU → DIPROSES → SELESAI melalui transaksi yang juga menulis notifikasi. Menu Kamar Saya mempertahankan jalur tiket reservasi Firestore untuk solo dan roomTicket untuk booking patungan. Regresi dan hasil provider dicatat pada tahap 7.

### Tahap 6 — admin dan PapiBot lokal
Hapus akun kini memeriksa admin aktif, suspend dan relasi, lalu menyimpan penanda privat PENDING_AUTH beserta referensi media. Akun tetap terlihat dalam kondisi suspend untuk retry jika Auth gagal. Backend menggunakan Admin SDK deleteUser dan menyelesaikan penghapusan profil secara batch; auth/user-not-found dapat diselesaikan setelah retry. UI menginformasikan penghapusan login dan profil. Tidak ada akun atau aset produksi yang dihapus. Chat menggunakan secret GEMINI_API_KEY di server. Pencarian harga deterministik dapat bekerja tanpa memanggil Gemini. Integrasi Gemini produksi masih menunggu konfigurasi dan persetujuan.

### Tahap 7 - hasil verifikasi lokal dan batas produksi
- Empat suite lulus: Flutter 200/200, Firestore Rules dan workflow 126/126, unit backend 26/26, integrasi HTTP/Auth/Firestore 15/15. Unit backend dan integrasi HTTP menggunakan Node 22.23.5. Flutter analyze selesai tanpa temuan setelah perbaikan gaya di reservation_repository.dart.
- Emulator: GET /health 200 dengan {"ok":true}. Seluruh 19 rute privat merespons 401 tanpa token. Dengan akun dummy, delapan rute booking, delapan tujuan unggah, media privat, chat katalog dan DELETE akun dummy menjalankan handler yang sesuai. Percobaan admin meliputi penolakan admin tanpa suspend, penolakan nonadmin, pemeriksaan Auth sesudah penghapusan, penyimpanan referensi dan retry.
- Tes media mengirim PNG dummy melalui HTTP, mengganti hanya pemanggilan SDK Cloudinary dengan simulasi lokal, menyimpan kedua referensi KTP/KK melalui Rules menggunakan token renter, dan mengunduh dengan token admin dan owner pengajuan. Uji patungan mencakup persetujuan dua kali, stok dan ketersediaan, tiket, serta sesi login baru yang membaca kembali kamar dan status SELESAI. Pengujian ini menggunakan demo-papikost. Panggilan Gemini dan Cloudinary aktual, restart APK pada perangkat produksi, eksekusi Scheduler produksi serta penandatanganan distribusi belum diverifikasi untuk revisi ini.
- Produksi: 0/20 probe berhasil (0%). Pemeriksaan awal tahap 1 tetap berlaku. Tindakan yang memerlukan persetujuan dan perintah PowerShell ada di README.md. Prioritas: Blaze, APIs/IAM, secrets, migrasi konfigurasi historis, deployment, validasi dengan dummy, migrasi identitas publik lama dan uji perangkat sebelum distribusi.
- Berkas implementasi: firestore.rules; functions/{index,runtime,photo-service,bookings,papibot,account-removal}.mjs; lib/core/config/cloudinary_config.dart; lib/data/models/picked_photo.dart; repositories Cloudinary, booking dan reservasi; halaman dokumen identitas, antrean verifikasi admin, akun admin, pengelolaan dan review booking owner. Berkas pengujian: functions/test-emulator.mjs, firebase_tests/{admin-workflows,bookings,kost.rules}.test.mjs, serta tes Flutter repository media, form identitas dan workflow admin.


- Pemeriksaan akhir mencakup reservasi solo historis tanpa tanggal selesai, termasuk notifikasi Firestore dari trigger notifySoloDecision yang diterima renter. Pemeriksaan setelah login ulang membaca data dengan ID token baru. adb devices dan emulator -list-avds tidak menemukan perangkat maupun AVD terdaftar.
- APK mode release lokal berhasil dibangun (66,4 MB menurut Flutter). apksigner memverifikasi sertifikat Android Debug. SHA-256: 1E98BD89CBDECE1F773E95917056F425A34CFB6B32D1F43CD2CA5B245346EB59. Distribusi masih memerlukan kunci pemilik. Perubahan sumber setelah build hanya menambahkan kurung kurawal pada blok lifecycle yang sama.


Berkas Flutter yang diubah pada tahap ini (path relatif terhadap proyek):
- lib/core/config/cloudinary_config.dart
- lib/data/models/picked_photo.dart
- lib/data/repositories/{cloudinary_repository,booking_repository,reservation_repository}.dart
- lib/features/auth/presentation/pages/identity_documents_page.dart
- lib/features/admin/presentation/pages/{identity_queue_page,admin_users_page}.dart
- lib/features/owner/presentation/pages/{booking_review_page,reservation_management_page}.dart
- test/backend/repositories/cloudinary_repository_test.dart
- test/widgets/verification/identity_documents_page_test.dart
- test/widgets/admin/stage3_workflows_test.dart

Konfigurasi, dokumentasi, backend dan tes backend: firestore.rules, README.md, PROGRESS.md, functions/{account-removal,bookings,index,papibot,photo-service,runtime,test-emulator}.mjs, firebase_tests/{admin-workflows,bookings,kost.rules}.test.mjs.


## Migrasi Spark — audit lokal
Workspace aktif tanpa .git. git status dan git diff tidak tersedia. Baseline historis 200 Flutter + 126 Rules + 26 unit Node + 15 integrasi HTTP = 367. Sewa solo, listener notifikasi, dan tiket solo sudah menggunakan Firestore. functions/ dipertahankan sebagai arsip.

Admin: aksi hapus login/profil dilepas dari aplikasi. Suspend dan aktifkan kembali tetap melalui transaksi isActive dengan validasi admin di Rules. Penghapusan permanen perlu pemeriksaan reservasi manual di Console.

Media: unggahan publik langsung dengan public_id baru dan catatan mediaUploads. Aset privat tidak diunduh atau diubah. Preset dan unggah nyata belum terverifikasi.

Patungan dan tiket: delapan pemanggil booking HTTP diganti dengan repository Firestore, direktori exact-get opt-in, snapshot biodata terbatas, transaksi keputusan/stok/tiket serta notifikasi. Rules dan konkurensi memerlukan uji emulator.

PapiBot: SDK firebase_ai googleAI menggunakan konteks katalog terbatas dan fallback Firestore. App Check opsional setelah registrasi aplikasi.

Trigger hasil solo dipindahkan ke transaksi respond dengan ID notifikasi deterministik. Uji emulator ditambahkan untuk klien renter/teman/owner, manipulasi harga/status, konkurensi, akses tiket dan suspend.

releaseExpired: pengecekan checkout berbasis waktu pada akses antrean owner mengembalikan stok patungan secara transaksional (maksimal 25 entri per akses). Indeks lokal ditambahkan. Tidak ada worker saat semua klien ditutup.

Demo identitas: mode debug emulator dengan PAPIKOST_DEMO_DOCUMENTS memakai aset bawaan bertuliskan DEMO. Repository mengabaikan byte pemilih untuk identity/verification dan Rules membatasi folder demo ke akun fixture demoAccounts. Dokumen asli lama tetap memerlukan peninjauan manual.

Review patungan: peserta membagikan snapshot biodata saat pengajuan/penerimaan. Hanya owner terkait dapat mengambil kartu per peserta selama MENUNGGU_OWNER. Berkas dummy dibaca ulang izinnya sesudah unduh. Referensi dokumen asli historis tetap privat.

Cloudinary nyata: preset historis papikost_identity menerima PNG DEMO 335 byte (HTTP 200), secure_url dan public_id sesuai. Asset baru papikost/demoidentity/spark-demo/23533d42-5ae3-4950-b006-6d08864565ef masuk daftar pemeriksaan Console. asset_folder kosong; pembatasan preset produksi masih perlu diperiksa pemilik.

Tiket solo: ID permintaan stabil dari formulir, retry mencocokkan payload. Pembuatan dan progres tiket menulis notifikasi deterministik lewat transaksi yang sama.

Firebase produksi, pemeriksaan baca-saja: Cloud Billing billingEnabled=false. Service Usage mengembalikan DISABLED untuk firebasevertexai.googleapis.com (layanan Firebase AI Logic) dan generativelanguage.googleapis.com. Dua aplikasi Web terdaftar. Uji Gemini produksi terhalang konfigurasi tersebut; tidak ada API yang diaktifkan.

Riwayat tiket penyewa mencakup laporannya sendiri sesudah checkout. Pembuatan laporan dan pembacaan laporan teman tetap memerlukan hunian aktif.

### Inventaris perubahan migrasi Spark

Berkas source, konfigurasi, dokumentasi, pengujian, dan registrasi plugin yang ditulis pada sesi ini. Workspace tidak memiliki metadata Git. Cache Flutter/Gradle, log emulator, `.flutter-plugins-dependencies`, bundle web uji sementara dan APK hasil build adalah keluaran tooling.

- `PROGRESS.md`
- `README.md`
- `android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java`
- `assets/images/demo_document.png`
- `firebase.json`
- `firebase_tests/bookings.test.mjs`
- `firebase_tests/kost.rules.test.mjs`
- `firebase_tests/run-spark-browser.mjs`
- `firebase_tests/seed-spark-flutter.mjs`
- `firestore.indexes.json`
- `firestore.rules`
- `lib/core/config/cloudinary_config.dart`
- `lib/core/config/local_firebase.dart`
- `lib/core/widgets/photo_upload_field.dart`
- `lib/data/models/picked_photo.dart`
- `lib/data/repositories/admin_user_repository.dart`
- `lib/data/repositories/booking_repository.dart`
- `lib/data/repositories/cloudinary_repository.dart`
- `lib/data/repositories/reservation_repository.dart`
- `lib/data/repositories/ticket_repository.dart`
- `lib/features/admin/presentation/pages/admin_users_page.dart`
- `lib/features/admin/presentation/providers/admin_users_provider.dart`
- `lib/features/auth/presentation/pages/identity_documents_page.dart`
- `lib/features/auth/presentation/providers/auth_provider.dart`
- `lib/features/owner/presentation/pages/owner_ticket_page.dart`
- `lib/features/papibot/presentation/providers/papibot_provider.dart`
- `lib/features/renter/reservation/pages/reservation_form_page.dart`
- `lib/features/renter/ticket/pages/room_tickets.dart`
- `lib/features/renter/ticket/pages/ticket_detail_page.dart`
- `lib/features/renter/ticket/pages/ticket_form_page.dart`
- `lib/features/renter/ticket/pages/ticket_list_page.dart`
- `lib/features/renter/ticket/providers/renter_ticket_provider.dart`
- `macos/Flutter/GeneratedPluginRegistrant.swift`
- `pubspec.lock`
- `pubspec.yaml`
- `test/backend/repositories/cloudinary_repository_test.dart`
- `test/backend/repositories/reservation_repository_test.dart`
- `test/backend/repositories/ticket_repository_test.dart`
- `test/core/config/cloudinary_config_test.dart`
- `test/providers/papibot_provider_test.dart`
- `test/widgets/admin/stage3_workflows_test.dart`
- `test/widgets/shared/private_photo_image_test.dart`
- `test/widgets/ticket/ticket_form_test.dart`
- `test/widgets/verification/identity_documents_page_test.dart`
- `tool/spark_workflow_test.dart`
- `windows/flutter/generated_plugin_registrant.cc`
- `windows/flutter/generated_plugins.cmake`

### Bukti lokal dan produksi — revisi Spark

- Flutter analyze selesai tanpa temuan. Suite Flutter 195/195 lulus; 17/17 pengujian tiket yang terkena perubahan riwayat juga lulus. Angka 17 adalah subset. Suite sebelumnya menghitung integrasi HTTP lama dan memakai kontrak upload signed yang sudah diganti. Pengujian AI dengan generator uji mencakup konteks tanpa data identitas dan fallback saat kuota gagal.
- APK release lokal 67,0 MB: `build/app/outputs/flutter-apk/app-release.apk`. SHA-256 `04C683609DAD8FE9FEA847AE99E227453C4367163B0BFE54134E7BEB4CA4B7D8`. apksigner memverifikasi Android Debug, SHA-256 sertifikat `586e0b4fd10d1ab85fd153a06fab8e8f8a7ae523a4add41ff2a81e1a7c790110`. Build uji memakai preset historis yang diuji dan App Check belum diaktifkan. Build distribusi perlu preset yang dibatasi, registrasi App Check, persetujuan Rules/indexes dan kunci signing pemilik.
- Tidak ada perangkat Android atau AVD terdaftar saat pemeriksaan. Pemindaian lib, android/app/src dan pubspec tidak menemukan host Functions, ngrok, Render, dependensi Storage, API secret Cloudinary, kunci Gemini atau private key. Tes signed dari tahap lama tidak dihitung sebagai bukti upload unsigned produksi. Seluruh 20 pengganti endpoint dan batasan migrasi tertulis pada tabel README.
- Produksi: uji Cloudinary langsung berhasil untuk satu PNG dummy baru. Pemeriksaan Firebase bersifat baca-saja. Firestore Rules dan indeks belum dipublikasikan. Login lintas peran, transaksi, media melalui APK dan notifikasi pada proyek produksi belum diterima. Tidak ada deployment, billing, pemberian akses publik pada berkas privat, atau penghapusan akun/aset.

### Penerimaan akhir lokal Spark

- Chrome headless menjalankan bundle debug Flutter melalui repository aplikasi dengan Firebase Auth Emulator dan Firestore Emulator pada proyek demo-papikost. Teman mengaktifkan direktori dan menerima undangan. Owner membaca biodata. Dua permintaan persetujuan bersamaan menghasilkan satu pengurangan stok. Pelapor membaca kembali tiket sesudah owner mengubah status menjadi SELESAI. Hasil PASS dan exit 0 tercatat dalam `.dart_tool/spark-device-workflow.log`.
- Pada revisi Rules akhir, 126 dari 127 kasus lulus dalam satu eksekusi. Satu ekspektasi historis mengharuskan pelapor kehilangan akses ke laporannya sendiri setelah checkout. Tes diperbarui untuk memastikan pelapor dapat membaca riwayat dan pengguna lain ditolak. Pengujian ulang kasus tersebut lulus. Total 127 kasus tervalidasi lintas dua eksekusi. Rules sama pada kedua eksekusi itu.
- Runner awal flutter test --platform chrome pada Windows gagal memuat CanvasKit. Uji integrasi berhasil dengan build web debug dan CanvasKit lokal. Perintah reproduksi tersedia di README. APK release lokal menggunakan sertifikat Android Debug.
- Penerimaan produksi menunggu persetujuan untuk publikasi Rules/indexes dan konfigurasi penyedia, pengujian APK dengan beberapa akun, serta uji jaringan seluler dengan laptop mati. Status Firebase AI Logic dan Gemini Developer API masih DISABLED pada pemeriksaan terakhir. Pengujian ini tidak mengubah konfigurasi produksi.

### Startup Web dan layar putih

Konfigurasi Run main.dart tidak memberikan tiga dart-define Firebase Web yang sebelumnya kosong. lib/core/config/local_firebase.dart kini memakai konfigurasi SDK publik dari aplikasi terdaftar papikost_mobile (web) sebagai nilai bawaan. lib/main.dart menampilkan indikator saat memulai aplikasi serta pesan dan tombol coba lagi bila inisialisasi gagal. README.md memuat perintah untuk membuka aplikasi utama di Chrome.

Uji widget startup lulus. Build debug lib/main.dart tanpa dart-define Firebase dijalankan di Chrome headless dengan profil baru. Rute /login tercapai dan tangkapan layar .dart_tool/startup-screen.png memperlihatkan kolom email, password dan tombol Masuk. Verifikasi ini hanya mencakup startup Web sampai halaman login.

### Perbaikan unggah contoh KTP/KK dan lifecycle dashboard owner — 5 Desember 2026

- **Unggah.** Form identitas sebelumnya memanggil `AuthFailure` sebelum mengirim HTTP karena konfigurasi dokumen contoh mengharuskan emulator dan flag build. Form kini memilih PNG DEMO bawaan. Repository memeriksa akun demo milik operator di server, memakai preset unsigned `papikost_identity`, mengganti input dokumen dengan aset bawaan dan mencatat `secure_url`, `public_id`, pemilik, ukuran, format, versi dan waktu di `mediaUploads`. Setelah kedua URL tersedia, transaksi profil menyimpan peta dokumen dan status MENUNGGU_VERIFIKASI. Referensi dokumen privat lama tidak dikonversi. Kartu review solo baru hanya tersedia untuk owner reservasi PENDING. Kartu patungan mengikuti status MENUNGGU_OWNER.
- **Dio.** Header User-Agent manual berasal dari resolver tautan Google. Dua klien Dio diperiksa. Request Cloudinary memakai FormData dengan file, upload_preset dan public_id. Pesan kesalahan JSON dari Cloudinary kini disertai kode HTTP. Seluruh delapan PhotoPurpose melalui repository yang sama. Preset foto publik masih diberikan lewat CLOUDINARY_UPLOAD_PRESET.
- **Owner.** Regresi sebelum perbaikan memicu `Bad state: Stream has already been listened to` dari SliverGrid dashboard lama baris 159, StreamBuilder.initState dan _subscribe (async.dart 107/133). Refresh melepas dan memasang ulang widget penghitung pada stream yang sudah didengarkan. Listener baru berada di atas Scaffold dan bertahan saat statistik sedang dimuat.
- **Flutter dan Rules.** 82 pengujian widget/repository lulus. Setelah menambah uji kunjungan ulang, 14 pengujian terarah lulus, sebagian tumpang tindih. Dashboard dimuat ulang, lalu halaman dashboard, booking, manajemen kamar/kost, tiket dan notifikasi dibuka dua kali. 111 pengujian dalam kost.rules.test.mjs lulus, termasuk penolakan akses lintas owner, kartu reservasi selesai, dan penanda demo lintas akun.
- **Chrome + Cloudinary nyata + Firebase Emulator.** Dua aset dari sesi uji yang lulus mendapat HTTP 200. Public ID di folder `papikost/demoidentity/spark-main/` berakhiran `81233a74-f308-4456-bba0-e1ea341ec1ed` (KTP) dan `55c73a64-ef0b-404f-ae4f-932213b5b7ac` (KK). Log lokal `.dart_tool/fix-upload-live.log`. Test membaca metadata dari server emulator, membandingkan isi masing-masing gambar dengan PNG DEMO, memverifikasi perubahan status oleh admin, login ulang, dan akses owner untuk solo/patungan. Sesi awal juga mengunggah dua PNG sebelum fixture mencoba memesan kamar yang sama melalui jalur solo dan patungan. Kunci reservasi menolak percobaan itu. Fixture akhir memakai dua kamar. Semua objek uji dapat ditinjau operator di folder tersebut dan tetap tersimpan.
- **Produksi.** Pengujian Firebase memakai demo-papikost pada emulator. Rules untuk papikost-913c2 belum dipublikasikan. Perlu persetujuan sebelum deployment dan pembuatan marker di produksi. URL Cloudinary unsigned dapat dibuka oleh pemegang URL. Hanya fixture sintetis yang dipakai. ADB melaporkan tidak ada perangkat tersambung.
- **Pemeriksaan akhir.** Flutter analyze selesai tanpa temuan. 12 tes repository Cloudinary lulus, termasuk batas multipart yang dibentuk Dio, respons HTTP 400 beserta pesan penyedia dan kebijakan kedelapan jenis foto. APK debug berhasil dibangun di `build/app/outputs/flutter-apk/app-debug.apk`. Unggah dari perangkat Android fisik dan alur pada Firestore produksi masih perlu diuji.

### Unggah KTP/KK pilihan perangkat — 5 Desember 2026

Halaman Upload Berkas sebelumnya memilih aset DEMO tetap dan meminta izin membaca demoAccounts sebelum mengirim. Pesan pada tangkapan layar berasal dari pemetaan permission-denied Firestore. Pesan lama tidak menunjukkan operasi yang ditolak. Tombol Pilih/Ganti kini memanggil file picker Android/Web. Membatalkan pilihan mempertahankan berkas sebelumnya. Pengiriman identitas tidak memerlukan penanda demo.

KTP, KK dan bukti kepemilikan pada halaman ini memakai AES-256-GCM dengan kunci dan nonce baru per unggahan. Hanya ciphertext yang dikemas sebagai PNG untuk preset unsigned Cloudinary. Dokumen mediaUploads memuat secure_url, public_id, pemilik, ukuran, format dan versi. Kunci ada dalam referensi privat Firestore. Aplikasi memeriksa izin server saat membuka profil/kartu peninjauan. Kesalahan pencatatan metadata dan kesalahan pengiriman status memiliki pesan berbeda. Form verifikasi properti lama terpisah dari halaman Upload Berkas ini.

Dua gambar sintetis yang berbeda diterima Cloudinary nyata (HTTP 200) dari Chrome pada akun tanpa penanda demo. ID aset di papikost/sealedidentity/spark-main/ adalah d20b973e-1647-42d6-85a6-b175bf3f010a dan 1f1d87e0-09ad-4c16-b603-6dda9005e1da. Chrome membandingkan hasil dekripsi dengan kedua file masukan, memeriksa metadata, status verifikasi, login ulang, dan akses owner pengajuan solo maupun patungan pada Firebase Emulator. Lihat .dart_tool/sealed-integration.log. Sebanyak 29 tes Flutter terarah lulus (.dart_tool/sealed-serial.log). Pengujian memakai gambar sintetis dan tidak mengubah Rules atau profil pada papikost-913c2. Publikasi Rules produksi memerlukan persetujuan.

Pemeriksaan baca-saja rilis Firestore aktif papikost-913c2 melalui Firebase CLI mendapati bahwa aturan spesifik demoAccounts, mediaUploads, dan sealedidentity belum ada. Perubahan lokal masih menunggu persetujuan untuk produksi. Flutter analyze tanpa temuan dan 113 tes Rules lulus, termasuk penolakan referensi lintas UID, versi aset keliru dan pemakaian satu aset untuk dua jenis dokumen. Lihat .dart_tool/sealed-rules-final.log.

APK debug lokal diperbarui di build/app/outputs/flutter-apk/app-debug.apk. Isi kernel APK diperiksa untuk memastikan pemilih berkas dan jalur sealedidentity sudah terkompilasi. Upload dari perangkat Android fisik belum diuji pada revisi ini.

### Verifikasi rilis aktif — 5 Desember 2026
API Firebase Rules mengonfirmasi rilis cloud.firestore untuk papikost-913c2 sudah menunjuk ke 8576727f-9e50-42ff-a419-6a83b20063f7 sejak 03.45 WIB. SHA-256 3d214023eb19239608279f786b705ac04ef7f1a0189996472421390268c81144 cocok dengan candidate.rules yang lulus sembilan tes terarah. Cadangan rollback/firestore-papikost-913c2-e3ef2b19.rules sama persis dengan isi ruleset sebelumnya e3ef2b19-cc4f-48a7-916b-58fd413610a0 dari API. Rollback dapat dilakukan dengan mengarahkan rilis cloud.firestore ke ID sebelumnya. Deployment ulang dilewati. firestore.rules di root memuat migrasi Spark yang lebih luas daripada rilis produksi ini. Rilis aktif membatasi mediaUploads ke sealedidentity dan mempertahankan booking patungan induk sebagai koleksi baca-saja bagi klien. ADB mendeteksi perangkat fisik.
Uji produksi Flutter Web (sesi Firebase Auth baru) berhasil membuat profil renter sintetis, mengunggah dua PNG terenkripsi ke Cloudinary, mencatat kedua media, mengajukan verifikasi, logout dan login ulang, lalu membandingkan isi terdekripsi dengan masing-masing file masukan. Owner sintetis lain mendapat permission-denied pada profil dan dua metadata. Tidak ada IAM/Admin SDK pada alur ini. Pengujian ulang: 19/19 Flutter, 9/9 Rules kandidat terpublikasi, flutter analyze tanpa temuan.
APK debug aplikasi utama dibangun dengan preset publik historis papikost_identity di build/app/outputs/flutter-apk/app-debug.apk, SHA-256 9174AA75A43E468F497A0CF73244C4AF51811860EA163985E4CC773EAD88A2CB. Instalasi pembaruan pada Infinix X6728 berhasil dan cold start Activity berstatus OK. ADB mengonfirmasi proses aktif dan label Dashboard/Profil. Data aplikasi dan sesi yang sudah login dipertahankan. Uji produksi unggah sebelumnya dijalankan di Chrome desktop. Pemilihan file melalui Android masih menunggu sesi uji di perangkat.
Sepuluh tes tambahan terhadap salinan persis Rules aktif lulus di emulator: referensi fasilitas dan URL listing, pembuatan reservasi solo dengan lock, kueri riwayat, persetujuan stok satu kali, tiket reservasi lama dan lampirannya, proses hingga selesai, pengajuan verifikasi pemilik model lama, dan daftar akun khusus admin. Uji ini tidak mengunggah foto katalog ke produksi. Pemeriksaan Service Usage mengembalikan DISABLED untuk firebasevertexai.googleapis.com dan generativelanguage.googleapis.com.
Penerimaan produksi tertunda untuk dekripsi oleh admin dan owner terkait, pemilihan berkas native Android, booking patungan, unggahan foto publik dan alur tiket/notifikasi Spark. Form lama verifikasi properti memeriksa demoAccounts, sedangkan halaman Upload Berkas owner mendukung sertifikat terenkripsi. Tidak ada deployment tambahan, perubahan paket, aktivasi API, penghapusan profil maupun penghapusan media.

### Integrasi produksi 6 Desember 2026
API Firebase mengonfirmasi baseline 8576727f-9e50-42ff-a419-6a83b20063f7. Cadangan persis tersedia di rollback/firestore-papikost-913c2-8576727f.rules. Untuk rollback arahkan rilis cloud.firestore ke ID tersebut. Infinix X6728 masih terhubung.
Cloud Billing API mengonfirmasi billing tidak tertaut. Kedua API diaktifkan melalui enableProvider(gemini-developer-api) dari Firebase CLI. Uji respons model masih diperlukan.
Firestore Rules Spark sudah aktif: a801eed1-9d4d-4565-bca7-60e9832a8511, SHA-256 77a10bbf4f196c49da0e284bab675dd10e007c39bdfcf4ba662c3da3452860ce. Kompilasi hosted dan 132/132 tes emulator lulus, sumber Rules aktif diperiksa ulang byte per byte. Metadata media membatasi UID, purpose, format dan versi. Bukti verifikasi properti menggunakan dokumen terenkripsi yang dipilih di perangkat. Pembatalan undangan oleh pemohon menutup undangan tertunda dan kunci peserta baru menghalangi booking ganda untuk kamar yang sama. Profil dan listing QA yang baru akan disiapkan sebagai fixture produksi untuk menguji transaksi dengan hak klien sebenarnya.
Uji produksi pertama membuktikan penggantian avatar renter serta dekripsi KTP/KK sesudah login ulang. Transaksi form properti dengan tiga lampiran ditolak. Regresi baru mereproduksi batas 1.000 ekspresi Firestore. Setelah validasi referensi dideduplikasi, 133/133 tes Rules lulus. Rilis final diverifikasi baku byte demi byte: 83817422-c634-4a64-a3eb-ef2f21862219 (SHA-256 f39112a28a579604076c2846f2d2fe20d288f630b9c7ecae605634ba64ca21bf). Cadangan perantara rollback/firestore-papikost-913c2-a801eed1.rules. Sebanyak 199 tes Flutter lulus dan flutter analyze tanpa temuan. Inferensi nyata melalui SDK Firebase AI Logic menjawab 900000/2 dengan benar pada model gemini-3.1-flash-lite. Konfigurasi server kemudian dibatasi ke pemanggil Firebase Auth.
### Lanjutan penerimaan 6 Desember 2026 malam

Log produksi Web `.dart_tool/final-spark/web-final.log` berakhir QA_DONE. Tervalidasi melalui repository Flutter dengan akun sintetis: avatar, identitas setelah login ulang, sertifikat properti terenkripsi, foto katalog, pencarian teman, pembatalan dan penolakan, review dokumen solo dan patungan, persetujuan patungan idempoten, stok, Kamar Saya, tiket grup hingga selesai dan notifikasi persetujuan. Runner operator menyiapkan status fixture. Review admin melalui aplikasi masih harus diuji.

Pemeriksaan Firebase malam ini mengonfirmasi 11 indeks READY, kedua API AI ENABLED, ruleset 83817422-c634-4a64-a3eb-ef2f21862219 dan kecocokan SHA-256 lokal. Cadangan persis ruleset ini kini tersedia di rollback/. Tidak diperlukan publikasi baru. ADB tidak mendeteksi perangkat. Direktori proyek tidak memiliki metadata Git.

File terakhir: lib/core/config/cloudinary_config.dart dan test/core/config/cloudinary_config_test.dart. Run main.dart tanpa dart-define sebelumnya menghasilkan preset foto publik kosong. Default kini memakai preset unsigned yang dipakai build uji. Override build tetap tersedia. Berikutnya verifikasi regresi dan APK.

Flutter analyze bersih. Suite regresi revisi ini lulus 199/199, termasuk pemeriksaan preset bawaan. Log: `.dart_tool/final-spark/regression-evening.log`. Identitas, pemesanan, tiket, notifikasi dan dashboard mendapat cakupan widget/repository. Sebanyak 133 pengujian Rules pada revisi yang sama telah lulus sebelum publikasi.

APK release 68,1 MB berhasil dibangun dan diverifikasi apksigner. Lokasi `build/app/outputs/flutter-apk/app-release.apk`, SHA-256 `058080B17E432298353FC65A45F487C9827AE8061EB093717E6670D61C207B9F`, sertifikat Android Debug. Belum dipasang di HP pada sesi ini. Uji produksi tambahan berada di `.dart_tool/solo-acceptance/`. Percobaan pertama belum membuktikan respons Gemini lewat PapibotProvider, walau uji SDK sebelumnya lulus. Fixture berikutnya membedakan fallback, respons AI dan kegagalan katalog serta melanjutkan pengujian solo secara independen.

Uji lanjutan Web mencapai QA_DONE. PapibotProvider mengembalikan jawaban model dengan saran kamar, Firebase AI Logic HTTP 200. APPROVED solo mengurangi stok dari satu ke nol. Upload lampiran tiket solo mendapat HTTP 200 dari Cloudinary dengan preset bawaan aplikasi. Owner memproses tiket sampai DONE. Renter login ulang, membaca riwayat beserta URL foto dan notifikasi selesai. Reload aplikasi Web memulihkan sesi Firebase Auth dan pembacaan tiket yang sama dari server. Bukti: `.dart_tool/solo-acceptance/web-live.txt`.

Infinix X6728 terdeteksi kembali. Pembaruan APK release di atas pada paket `com.example.papikost` berhasil dengan adb install -r dan am start -W berstatus OK. Sesi aplikasi utama dipertahankan. Uji produksi otomatis Android dijalankan pada paket QA terpisah.

Di HP, registrasi sempat gagal dengan network-request-failed. Percobaan berikutnya memakai koneksi perangkat, berhasil login, mengganti avatar, membaca kembali KTP/KK terdekripsi sesudah login ulang dan menyiapkan entri teman. Percobaan berhenti pada tahap dokumen properti dengan AuthFailure. Runner lanjutan menggunakan UID yang sama dan memberi label per operasi untuk diagnosis. Pemilih foto Android belum diuji karena layar terkunci.

Percobaan lanjutan pada Infinix lulus pengajuan/dekripsi bukti properti, isolasi profil, foto katalog kost/kamar/fasilitas, pencarian teman, pembatalan, penolakan oleh teman/owner, peninjauan dokumen solo dan grup, persetujuan patungan idempoten, stok, Kamar Saya, tiket grup bergambar sampai selesai, notifikasi dan respons model. Listing QA ditarik kembali dari katalog aktif. Bukti Android: `.dart_tool/final-spark/native-resume.log`. Pengujian memakai byte gambar sintetis pada paket QA dan hak akses SDK klien. Alur admin produksi dan pemilihan file native masih menunggu akses uji.

Runner Android mencapai QA_DONE. Dengan sesi owner, delapan halaman berhasil dibuka dua kali melalui router aplikasi: dashboard (termasuk refresh), reservasi, tiket, profil, notifikasi, berkas identitas, pengajuan properti dan tambah kost. Pemeriksaan widget mendeteksi ErrorWidget dan pesan penolakan yang tampak. Ini mencakup navigasi dan refresh, bukan setiap kombinasi input formulir. Uji berikutnya membuka Kelola Properti dari tombol dashboard dan memilih dua PNG khusus QA dari pemilih Android. File uji: `.dart_tool/final-spark/native-picker.cjs`.

**Penerimaan akhir sesi.** Runner kedua membuka halaman Kelola Properti lewat tombol dashboard. Setelah layar aktif, pemilih berkas Android memilih dua PNG sintetis berbeda dari Downloads. Untuk setiap pilihan, byte diperiksa sebelum upload kemudian dibandingkan dengan hasil dekripsi dari Cloudinary setelah pemeriksaan metadata Firestore. Kedua pemeriksaan lulus dan runner mencapai QA_DONE. Bukti `.dart_tool/final-spark/picker-result.log`. Hash APK utama yang terpasang sama dengan APK release lokal. Aplikasi utama dikembalikan ke foreground. Kegagalan jaringan saat layar memasuki doze tercatat terpisah dari hasil lulus saat layar aktif.

| Kelompok fitur | Bukti produksi |
|---|---|
| Foto publik dan bukti properti | Web dan Android, termasuk foto tiket solo di Web dan tiket grup di Android |
| mediaUploads | Penulisan melalui SDK klien dan pembacaan metadata sebelum dekripsi |
| KTP/KK dan review | Picker, dekripsi, login ulang, review owner solo/grup lulus. Admin menunggu sesi QA |
| Patungan | Lookup, undangan, batal, tolak dan setujui lulus |
| Booking | Solo disetujui/ditolak, patungan disetujui/ditolak |
| Stok | Solo 1 ke 0. Keputusan patungan berulang hanya mengurangi sekali |
| Kamar Saya | Peserta membaca kamar dan bagian sewa sesudah persetujuan |
| Tiket | Solo dan grup, lampiran, status akhir dan riwayat |
| Notifikasi | Dokumen keputusan booking dan status tiket terbaca oleh penerima |
| Pengelolaan akun admin | Regresi lokal lulus. Suspend/aktifkan ulang melalui klien admin produksi menunggu |
| Halaman owner | Delapan rute dua kali, refresh dashboard dan tombol Kelola Properti di Infinix |
| PapiBot | Provider Web, HTTP 200 pada AI Logic. Model juga menjawab di Android |

Progres uji alur utama produksi: 10/12 kelompok (83%). Dua kelompok parsial adalah identitas lintas semua role dan pengelolaan akun. Pengujian HP memakai paket QA terpisah dengan layanan produksi. Pemuatan ulang aplikasi diuji di Web. Skenario laptop dimatikan belum dijalankan. File terakhir proyek: README.md dan PROGRESS.md. Berikutnya: dengan sesi admin QA, buka hanya dua dokumen sintetis, uji putusan verifikasi, suspend/aktifkan kembali target QA serta cek hasil login ulang target. Jangan ulangi deployment atau alur renter/owner yang sudah lulus.

## Penerimaan admin produksi — 7 Desember 2026

### Pengujian keputusan verifikasi dan hak akses

Runner `.dart_tool/admin-acceptance/admin.dart` dijalankan sebagai build web debug di `http://127.0.0.1:65179`. Admin login menggunakan sesi akun admin yang sudah ada. Seluruh tahapan lulus dalam ~2 detik setelah autentikasi admin:

| Tahap | Event | Waktu |
|---|---|---|
| Login admin | `READY_LOGIN` | 03:10:23 |
| Admin membaca dan mendekripsi KTP + KK sintetis | `PASS_ADMIN_DECRYPT` | 03:12:41 |
| Tolak pengajuan + verifikasi notifikasi | `PASS_REJECTION` | 03:12:42 |
| Submit ulang + setujui + verifikasi notifikasi | `PASS_APPROVAL` | 03:12:43 |
| Suspend → akses Firestore ditolak + sesi renter berakhir | `PASS_SUSPENDED` | 03:12:44 |
| Aktifkan kembali → akses dipulihkan + status terverifikasi | `PASS_REACTIVATED` | 03:12:45 |
| Selesai | `DONE` | 03:12:45 |

Bukti: `.dart_tool/admin-acceptance/result-61a8964e-54cc-495d-ba9b-f131477ff9e5.log`

Pengujian memakai akun renter sintetis baru (`qa-review-{uuid}@example.test`) dengan dua PNG terenkripsi yang diunggah ke Cloudinary, kemudian dihapus dari antrean setelah selesai. Akun target dikembalikan ke status aktif. Tidak ada data produksi yang dihapus atau akun lama yang dimodifikasi.

**Kelompok fitur yang kini tervalidasi produksi: 12/12 (100%).**

| Kelompok | Status |
|---|---|
| Foto publik dan bukti properti | ✓ Web + Android |
| mediaUploads | ✓ SDK klien |
| KTP/KK dan review admin | ✓ Dekripsi, tolak, setujui, notifikasi |
| Pengelolaan akun admin | ✓ Suspend, aktifkan, isolasi akses |
| Patungan | ✓ Lookup, undangan, batal, tolak, setujui |
| Booking | ✓ Solo + patungan disetujui/ditolak |
| Stok | ✓ Solo 1→0, idempoten |
| Kamar Saya | ✓ Solo + patungan |
| Tiket | ✓ Solo + grup, lampiran, riwayat |
| Notifikasi | ✓ Keputusan booking + tiket |
| Halaman owner | ✓ 8 rute × 2 di Infinix |
| PapiBot | ✓ HTTP 200 AI Logic, Web + Android |

### Build APK release final — 7 Desember 2026

Build sebelumnya gagal karena `archive 4.7.1` memperkenalkan file zstd multi-threaded yang menguras file handle Windows saat kompilasi kernel Dart. Perbaikan: `dependency_overrides: archive: 4.6.0` di `pubspec.yaml`. Flutter SDK tetap 3.47.2.

- `flutter pub get` → `archive 4.6.0` terkonfirmasi di `pubspec.lock` sebagai `direct overridden`
- `flutter build apk --release --no-pub` → sukses, 175 detik
- Artefak: `build/app/outputs/flutter-apk/app-release.apk` (68,1 MB)
- SHA-256: `9ADA3D65A6F7506E0682B6903EA51FD027E0D9268A4735172170CE3ABB81580A`
- apksigner: sertifikat Android Debug, SHA-256 `586e0b4fd10d1ab85fd153a06fab8e8f8a7ae523a4add41ff2a81e1a7c790110`

Distribusi produksi tetap memerlukan kunci signing pemilik. Peringatan AGP 8.11.1 masih muncul tetapi bukan error. Tidak ada perubahan fungsional; satu-satunya modifikasi adalah pin versi `archive`.

## Integrasi GitHub 10 Desember 2026

Branch lokal `integrasi-papikost-20261210` berbasis main `3d27e50`. Branch asal anggota-2 tetap di `f17eb8a`. Cadangan lengkap ada di folder sejajar PapiKost-backup-20261210-221916 beserta arsip PapiKost-plugin-links-221916.tar.

Branch anggota-3 (ffdfa03) memasok widget, halaman auth, renter, owner, admin, tiket, notifikasi, PapiBot dan wiring aplikasi. Branch feat/firebase-backend (059ac79) memasok repository, aturan akses, transaksi reservasi, verifikasi dan alur admin. Keduanya sudah masuk riwayat main. Commit 089d046 menambahkan versi workflow Spark dengan perbaikan direktori patungan, booking dan tiket. Merge e87c158 menyimpan marker sebagai isi file. Commit setelah merge menghapus dokumentasi serta memperbarui README di 4139f94. Perubahan terakhir 3d27e50 menghapus UTS_DOKUMENTASI.md.

| File konflik di main | Blok |
| --- | ---: |
| firebase_tests/package-lock.json | 15 |
| firestore.rules | 6 |
| lib/core/services/firestore_service.dart | 1 |
| lib/data/repositories/admin_user_repository.dart | 2 |
| lib/data/repositories/auth_repository.dart | 5 |
| lib/data/repositories/booking_repository.dart | 8 |
| lib/data/repositories/notification_repository.dart | 1 |
| lib/data/repositories/owner_verification_repository.dart | 1 |
| lib/data/repositories/ticket_repository.dart | 8 |
| lib/features/owner/presentation/providers/owner_provider.dart | 2 |
| lib/features/renter/reservation/pages/reservation_form_page.dart | 5 |
| lib/features/renter/ticket/pages/ticket_form_page.dart | 7 |
| lib/features/renter/ticket/pages/ticket_list_page.dart | 1 |
| lib/features/renter/ticket/providers/renter_ticket_provider.dart | 2 |
| test/backend/repositories/owner_verification_repository_test.dart | 1 |
| test/backend/repositories/ticket_repository_test.dart | 9 |

Resolusi mempertahankan UI lokal, model booking toleran data lama, direktori roommate tanpa pembacaan profil pribadi, alur review owner dan tiket solo/patungan. Pemeriksaan masa huni solo diselaraskan dengan Rules, dan penulisan direktori oleh admin memvalidasi role, email serta nama profil. Panduan konfigurasi dan emulator lokal ditambahkan ke README GitHub. Tes lama di root test memiliki suite terorganisasi di subdirektori test. Skenario lama input URL dokumen manual telah digantikan alur upload dokumen. Klien Dio backend lama dan aturan Storage tidak dipakai oleh aplikasi Spark.

Hasil verifikasi branch integrasi

| Pemeriksaan | Hasil |
| --- | --- |
| git diff --check dan pemeriksaan indeks | Lulus |
| Marker konflik | 74 blok di 16 file pada main, 0 tersisa di file proyek integrasi |
| flutter pub get | Berhasil, archive tetap 4.6.0 |
| flutter analyze | Lulus tanpa temuan |
| flutter test | 200 lulus |
| Firestore Emulator demo-papikost | 133 lulus, 0 gagal, 0 dilewati |
| APK release lib/main.dart | Berhasil, 71.443.499 byte, 273,2 detik |
| SHA-256 APK | 01A104A827207D8EA1061EE5267EFE762124319C3B62B7606CDA241538760DC5 |
| Penandatangan | Android Debug, sertifikat terverifikasi oleh apksigner |

Build tersedia di build/app/outputs/flutter-apk/app-release.apk. Upload Cloudinary, dekripsi dokumen dan respons AI Logic dengan akun produksi tidak diuji ulang pada sesi ini. Suite dan build lokal lulus untuk peninjauan push. Push dan deployment Rules menunggu persetujuan terpisah. AGP 8.11.1 menghasilkan peringatan kompatibilitas ke depan. Audit npm melaporkan kerentanan pada dependensi alat uji dan modul Node arsip.

## Jawaban undangan patungan di Notifikasi — 10 Desember 2026

Pesan “Jawaban belum terkonfirmasi. Coba lagi.” berasal dari penanganan exception umum pada halaman Notifikasi. Sebelumnya transaksi menyusun ID notifikasi dari ID booking dan UID. Undangan yang ID dokumennya berbeda membuat pembaruan mengarah ke dokumen lain dan seluruh transaksi gagal. Pada booking yang telah mencatat ACC, cabang retry juga dapat selesai tanpa memperbaiki undangan yang masih PENDING. Exception atau data dari insiden produksi tertentu tidak diperiksa.

UI sekarang mengirim ID dokumen inbox. Transaksi memeriksa penerima, jenis, referensi, dan status sebelum menulis. Jawaban yang sama aman diulang. ACC yang sudah tercatat dapat menyinkronkan notifikasi tertinggal. ACC baru juga membuat pemberitahuan untuk pemohon dalam transaksi yang sama. Tolak tetap mengirim status DITOLAK ke pemohon dan melepaskan lock. Tombol hilang setelah server mengonfirmasi atau stream inbox menerima status akhir.

Booking Spark skema 2 didukung. Backend arsip memakai ID booking SHA-256, status per peserta dan notifikasi tanpa akhiran MENUNGGU_TEMAN. Emulator mengonfirmasi penerima dapat membaca notifikasinya tetapi tidak dapat membaca booking arsip yang masih pending. UI menandainya sebagai undangan versi lama. Pengajuan arsip yang masih aktif perlu ditangani terpisah sebelum diterbitkan kembali.

Dua tes widget terarah lulus (ACC dan Tolak), termasuk tombol setelah konfirmasi. Dua tes emulator Firestore lulus. Cakupan meliputi commit atomik, penerima notifikasi, retry, penolakan akses pihak luar, penolakan bukti ACC palsu, rollback saat penerima salah, dan privasi booking arsip. Pengujian emulator memakai klien Firestore JavaScript. Tidak ada uji akun produksi, build APK, push, atau deployment. Rules baru untuk pemberitahuan ACC ke pemohon perlu disetujui dan dirilis sebelum aplikasi baru digunakan di produksi.

Deployment Rules ACC disetujui dan selesai pada 10 Desember 2026 untuk papikost-913c2 (cloud.firestore). Kandidat dibuat langsung dari ruleset produksi 57ffb590-a2cc-4e94-94fc-746f7756947f dengan 14 baris tambahan khusus pemberitahuan ACC. Dua tes undangan pada emulator demo-papikost lulus menggunakan kandidat ini, termasuk penolakan penerima palsu dan isolasi booking arsip. Setelah aktivasi, Rules API mengembalikan ruleset b100d41b-1ebd-4d29-a734-c30621b4e4fa dengan isi identik dengan kandidat, SHA-256 c40a0fc6d16e4ba5f6ed9e4a6724d925a9c3c6686600e7458ca6dd85270e29e1. Pengujian transaksi memakai emulator. Aplikasi klien dengan perbaikan undangan belum dibangun atau dirilis.

### Diagnosis undangan 23.16 WIB dan pemulihan konflik kamar

Pembacaan terbatas pada produksi mengonfirmasi penerima aktif serta terverifikasi. Saat undangan masih pending, lock kamar penerima menunjuk ke pengajuan berbeda berstatus MENUNGGU_TEMAN. Pemohon pengajuan lama adalah penerima undangan baru. ACC mencoba membuat lock yang sudah ada sehingga transaksi ditolak; Tolak kemudian tersimpan sebagai TOLAK pada notifikasi dan DITOLAK pada booking. Pemeriksaan produksi hanya membaca data.

Pada penolakan ACC, klien sekarang memeriksa pengajuan milik pengguna untuk kamar tersebut. Jika pengajuan sendiri masih menunggu teman, dialog menawarkan mempertahankannya atau secara eksplisit membatalkannya. Setelah pembatalan berhasil, pengguna dapat menekan ACC lagi. Tiga tes widget dan dua tes emulator terarah dengan salinan Rules produksi lulus. Skenario konflik menolak ACC awal, membatalkan pengajuan lama dan menutup undangannya, kemudian mengizinkan ACC. Tidak memerlukan deployment Rules baru. Perubahan klien belum dibangun menjadi APK.
