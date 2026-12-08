<<<<<<< HEAD
# PapiKost pada Firebase Spark

Flutter menggunakan Firebase Authentication dan Cloud Firestore pada proyek **papikost-913c2**. Foto baru dikirim langsung ke akun Cloudinary **u4uspioj**. Backend lama berada di `functions/` untuk pembandingan dan tes historis. Konfigurasi deployment utama hanya berisi Firestore. Hasil uji aktual tercatat di [PROGRESS.md](PROGRESS.md).

## Pengganti 20 endpoint

| No. | Endpoint lama | Jalur aplikasi saat ini |
|---:|---|---|
| 1 | GET /health | Dihapus dari runtime. Koneksi diuji dengan operasi Auth, Firestore, AI Logic dan Cloudinary yang sebenarnya. |
| 2 | POST /v1/bookings/lookup | Get dokumen roommateDirectory dengan email tepat. Penyewa terverifikasi mengaktifkan pencarian dari formulir patungan. List direktori ditolak. |
| 3 | POST /v1/bookings/submit | Solo memakai reservations dan reservationLocks. Patungan memakai transaksi bookings, bookingLocks, kartu biodata pemesan dan undangan. |
| 4 | POST /v1/bookings/answer | Transaksi penerima mencatat jawabannya sendiri, memperbarui undangan dan meneruskan status sesuai jumlah yang menerima. |
| 5 | POST /v1/bookings/review | Owner membaca snapshot solo atau kartu biodata peserta patungan yang dibagikan untuk pengajuan terkait. |
| 6 | POST /v1/bookings/document | Kartu review memuat referensi terenkripsi peserta. Akses server untuk owner terkait diperiksa sebelum dan sesudah dekripsi selama pengajuan menunggu keputusan. |
| 7 | POST /v1/bookings/decide | Keputusan owner, perubahan stok kost/rooms dan notifikasi dalam transaksi. Keputusan solo tetap di ReservationRepository. |
| 8 | POST /v1/bookings/report | Tiket patungan dibuat oleh penghuni kamar aktif. ID berasal dari UID dan request ID. |
| 9 | POST /v1/bookings/advanceTicket | Transaksi owner memeriksa urutan Menunggu, Diproses, Selesai dan memberi tahu pelapor. |
| 10 | POST /v1/photos/avatar | Unsigned image/upload, folder logis avatar. |
| 11 | POST /v1/photos/kost | Unsigned image/upload, folder logis kost. |
| 12 | POST /v1/photos/room | Unsigned image/upload, folder logis room. |
| 13 | POST /v1/photos/facility | Unsigned image/upload, folder logis facility. |
| 14 | POST /v1/photos/identity | File dari perangkat. Flutter mengenkripsi KTP, KK dan bukti kepemilikan sebelum unsigned image/upload. |
| 15 | POST /v1/photos/verification | Form verifikasi properti mengenkripsi KTP, sertifikat dan foto rumah pilihan perangkat dengan AES-256-GCM. |
| 16 | POST /v1/photos/ticket | Unggah publik opsional untuk foto kerusakan solo. |
| 17 | POST /v1/photos/roomTicket | Unggah publik opsional untuk foto kerusakan kamar patungan. |
| 18 | GET /v1/media/{purpose}/{uid}/{file} | Referensi historis tetap tersimpan. Dokumen authenticated asli hanya dapat diperiksa secara manual. |
| 19 | POST /v1/papibot/chat | FirebaseAI.googleAI melalui firebase_ai, pencarian dan rekomendasi katalog Firestore sebagai fallback. |
| 20 | DELETE /v1/admin/accounts/{uid} | Admin melakukan suspend/aktifkan kembali lewat transaksi users.isActive. |

## Kondisi produksi pada 6 Desember 2026

Pada proyek `papikost-913c2`, Rules aktif cocok dengan `firestore.rules` (rilis `83817422-c634-4a64-a3eb-ef2f21862219`), seluruh 11 indeks yang diperlukan berstatus READY, dan Firebase AI Logic serta Gemini Developer API berstatus ENABLED. Billing terakhir diperiksa tanpa akun tertaut. Cadangan Rules dan indeks ada di `rollback/`. Langkah konfigurasi di bawah berlaku untuk perubahan berikutnya. Pencocokan rilis, hasil uji produksi per fitur, dan batas pengujian perangkat dicatat di [PROGRESS.md](PROGRESS.md).

Build biasa dari `lib/main.dart` memakai preset unsigned `papikost_identity` untuk foto publik maupun PNG dokumen terenkripsi. Override preset publik dengan `CLOUDINARY_UPLOAD_PRESET`. Gambar identitas dienkripsi di perangkat sebelum klien memanggil Cloudinary.

## Konfigurasi dan pemeriksaan rilis

1. Periksa di Firebase Console bahwa proyek yang dipilih adalah **papikost-913c2**, paket **Spark**, aplikasi Android **com.example.papikost**, sign-in Email/Password dan Firestore aktif. Nama proyek di source tidak membuktikan paket atau konfigurasi aktual akun.
2. Tinjau `firestore.rules` dan `firestore.indexes.json` bersama indeks dan rules yang sedang aktif. Minta persetujuan pemilik sebelum perubahan produksi. Setelah persetujuan, gunakan `firebase deploy --only firestore:indexes --project papikost-913c2`, tunggu indeks siap, lalu `firebase deploy --only firestore:rules --project papikost-913c2`. Tinjau perbedaan jika CLI menawarkan penghapusan indeks. Rules mengikat harga, peserta, pembuat, pemilik, status dan stok ke dokumen sumber. Indeks patungan meliputi antrean owner, riwayat teman sekamar serta pencarian unit kedaluwarsa.
3. Di Cloudinary Console tinjau atau siapkan preset unsigned untuk resource **image**, format JPG/PNG/WebP, dan folder aset khusus PapiKost. Klien serta pencatatan metadata membatasi **5 MiB**. Periksa apakah akun mendukung batas server sekecil itu. Jika kontrol ukuran hanya tersedia di widget atau batas akun lebih tinggi, orang yang memanggil preset langsung tetap dapat menghabiskan kuota di atas batas aplikasi. Periksa batas di sisi Cloudinary dengan unggahan uji yang seharusnya ditolak. Upload unsigned memiliki overwrite false. Klien mengirim public ID `papikost/{purpose}/{uid}/{UUID}`. Pada dynamic folder mode tetapkan asset folder di preset serta pertahankan public ID yang dikirim klien. Cocokkan secure_url dan public_id hasil uji sebelum distribusi. Preset unsigned dapat dipakai siapa saja yang mengetahui namanya. Firestore membatasi siapa yang dapat mencatat dan menggunakan referensi di aplikasi. UID pada public ID sendiri bukan bukti identitas di Cloudinary. [Unsigned uploads](https://cloudinary.com/documentation/upload_images)
4. Di **Firebase AI Logic**, pilih Gemini Developer API dan periksa bahwa model teks `gemini-3.1-flash-lite` tersedia pada free tier proyek. Pilihan model bisa diubah melalui `PAPIBOT_MODEL`. Wizard Firebase mengelola integrasi kunci Gemini. APK hanya memakai konfigurasi klien Firebase. PapiBot mengirim topik terbatas dan atribut katalog terstruktur. Pertanyaan mentah, profil, email, URL media dan dokumen tidak dimasukkan ke prompt. Jika kuota habis atau jaringan gagal, daftar kamar dari Firestore tetap dapat disajikan. [Setup Flutter](https://firebase.google.com/docs/ai-logic/get-started) · [Harga](https://firebase.google.com/docs/ai-logic/pricing)
5. Daftarkan aplikasi Android dan sertifikat SHA-256 rilis di App Check dengan Play Integrity. Untuk web, siapkan konfigurasi aplikasi Web Firebase serta reCAPTCHA dan site key. Uji token dari build bertanda tangan yang sesuai sebelum menyetujui enforcement. Aktifkan integrasi klien dengan `--dart-define=FIREBASE_APP_CHECK=true` dan untuk web tambahkan `RECAPTCHA_SITE_KEY`. Konfigurasi distribusi dan Play Integrity harus cocok dengan cara pemasangan APK.
6. Uji dengan akun demonstrasi renter, teman, owner, dan admin di perangkat. Periksa lookup, persetujuan bersamaan, keputusan solo, lampiran, tiket, suspend, dan fallback kuota. Periksa di jaringan seluler setelah laptop dimatikan. Tunda distribusi hingga pengujian ini berhasil.

## Media dan akun

Penggantian mengunggah aset dengan ID unik sebelum mengganti referensi aplikasi. Dokumen `mediaUploads/{UUID}` menyimpan ownerUid, purpose, public_id, secure_url, ukuran, format, versi dan waktu. Untuk menyusun daftar pembersihan, cocokkan inventaris ini dengan URL pada profil, pengajuan owner, kost, kamar, reservasi, booking dan tiket termasuk riwayat. Periksa juga Media Library berdasarkan prefiks dan waktu untuk unggahan yang berhasil di Cloudinary tetapi gagal tercatat di Firestore. Tandai kandidat dan minta pemeriksaan manual sebelum tindakan di Cloudinary Console. Daftar awal ada di PROGRESS. Versi aplikasi ini tidak mempunyai alur bukti pembayaran.

Pada halaman **Upload Berkas**, penyewa atau pemilik memilih setiap foto dari perangkat. Flutter mengenkripsi byte asli dengan AES-256-GCM menggunakan kunci acak baru per berkas dan mengikatnya pada public ID. Piksel PNG yang dikirim ke preset unsigned `papikost_identity` berisi ciphertext. Preset harus mempertahankan PNG lossless tanpa transformasi, resize, atau watermark. Referensi privat di peta `dokumen` memuat kunci dekripsi. Perlakukan seluruh nilai berawalan `pkid1:` sebagai rahasia dan jangan menyalinnya ke log atau tautan. Metadata `mediaUploads` dan URL Cloudinary hanya merujuk ke ciphertext. Aplikasi meminta akses Firestore dari server saat membuka berkas. Admin dapat meninjau profil. Owner terkait dapat membaca kartu peninjauan selama pengajuan pending. Pengajuan yang dibuat sebelum migrasi tidak mendapat salinan dokumen baru secara otomatis.

Akun renter/owner aktif dapat mengirim dari status BELUM_UPLOAD atau DITOLAK. Rules produksi untuk sealedidentity, media publik dan kartu review sudah aktif. Versi rilis, hasil pengujian dan cadangan rollback tercatat di PROGRESS.md. Dokumen privat historis tetap ditinjau sesuai mekanisme sebelumnya. Hindari data pribadi dalam foto kerusakan publik.

Suspend memblokir akses aplikasi yang dilindungi Rules. Login Firebase Authentication serta riwayat tetap tersimpan. Data yang sebelumnya telah diunduh, disalin atau dibuka melalui URL publik tidak dapat ditarik kembali oleh Rules. Untuk penghapusan **permanen** periksa UID, semua reservasi sebagai renter/owner, keanggotaan patungan, pengajuan tertunda dan sewa aktif. Selesaikan relasi aktif dahulu. Setelah persetujuan dan suspend, admin Firebase dapat memilih UID yang tepat pada Authentication → Users dan menghapus login dari Console. Pemeriksaan lintas koleksi untuk penghapusan permanen adalah prosedur operator. Klien tidak menyediakan operasi penghapusan tersebut.

## Notifikasi dan waktu

Inbox dan jumlah belum dibaca memakai snapshots Firestore. Perubahan keputusan solo, patungan dan tiket solo maupun grup menulis notifikasi dalam transaksi aplikasi. Riwayat Kamar Saya membandingkan tanggal check-in/check-out; tiket grup divalidasi lagi dengan waktu server. Owner yang membuka antrean memicu pengembalian stok untuk maksimal 25 booking kedaluwarsa dengan inventoryHeld per akses. Saat semua klien ditutup, status berbasis waktu dapat lewat tanpa ada penulisan stok, push atau notifikasi baru. Pengajuan patungan historis yang masih menunggu teman memakai struktur undangan lama. Inventarisasikan dan selesaikan pengajuan itu secara manual sebelum cutover. Aset privat lama tetap memerlukan Console.

## Uji dan build

Untuk membuka tampilan PapiKost di Chrome dari direktori proyek, jalankan `flutter run -d chrome -t lib/main.dart`. Di Android Studio pilih konfigurasi `main.dart` dan perangkat Chrome. Konfigurasi SDK klien untuk aplikasi Firebase terdaftar `papikost_mobile (web)` tersedia sebagai nilai bawaan. Entry point `tool/spark_workflow_test.dart` menjalankan pengujian otomatis dan hanya melaporkan hasilnya di konsol.

Pakai JDK 21+ (misalnya JBR Android Studio) dan Firebase CLI untuk emulator. Suite memakai proyek demo-papikost dan boleh mengosongkan **hanya emulator khusus pengujian**. Sebagian tes baseline tetap memanggil modul Node arsip untuk pembandingan. Server Node tidak diperlukan saat aplikasi digunakan.

```powershell
flutter pub get
flutter analyze
flutter test --concurrency=2
=======
# PapiKost

**Aplikasi mobile pencarian, pemesanan, dan manajemen kost berbasis Flutter.**

Proyek Akhir Pemrograman Mobile | Semester Ganjil T.A. 2026/2027 | Program Studi Ilmu Komputer, Universitas Sumatera Utara

[![Flutter](https://img.shields.io/badge/Flutter-Mobile-02569B?logo=flutter&logoColor=white)](https://flutter.dev/)
[![Firebase](https://img.shields.io/badge/Firebase-Spark-FFCA28?logo=firebase&logoColor=black)](https://firebase.google.com/)
[![Release](https://img.shields.io/badge/Release-v1.0.1-238636)](https://github.com/fadlyhudayaaja/PapiKost/releases/tag/v1.0.1)

## Download Aplikasi

**[Unduh PapiKost - APK Android Release (68,1 MB)](https://github.com/fadlyhudayaaja/PapiKost/releases/download/v1.0.1/app-release.apk)**

[Halaman GitHub Release v1.0.1](https://github.com/fadlyhudayaaja/PapiKost/releases/tag/v1.0.1) | [Source code](https://github.com/fadlyhudayaaja/PapiKost)

### Instalasi Android

1. Unduh `app-release.apk` melalui tautan di atas.
2. Buka APK pada perangkat Android. Jika diminta, izinkan instalasi dari sumber tersebut.
3. Instal dan buka PapiKost. Pastikan perangkat terhubung ke internet.
4. Daftar atau masuk menggunakan akun yang sesuai dengan peran pengguna.

Tag distribusi GitHub adalah `v1.0.1`; versi internal aplikasi pada `pubspec.yaml` adalah `1.0.0+1`.

## Tentang PapiKost

PapiKost dikembangkan untuk mempermudah pencarian kost, pemesanan kamar, serta pengelolaan hunian dalam satu aplikasi. Proses pencarian informasi, komunikasi pemesanan, pengaturan ketersediaan kamar, dan pelaporan kerusakan yang sebelumnya dapat tersebar di berbagai media dikelola melalui alur terintegrasi.

PapiKost mendukung pemesanan individual (solo) dan bersama teman (patungan), sehingga pengguna dapat mengajukan hunian sesuai kebutuhannya. Aplikasi juga membantu pemilik kost mengelola properti dan pengajuan penyewa, serta menyediakan dashboard bagi administrator untuk menangani verifikasi dan status akun.

## Tujuan dan Target Pengguna

- Mempermudah mahasiswa, pekerja, dan masyarakat umum mencari serta memesan kamar kost.
- Membantu pemilik kost mengelola informasi properti, stok kamar, reservasi, dan laporan kerusakan.
- Mendukung pemesanan solo dan patungan dengan alur persetujuan yang terstruktur.
- Membantu administrator mengelola verifikasi dan akses akun pengguna.

## Fitur Utama

| Peran | Fitur | Deskripsi |
| --- | --- | --- |
| Penyewa | Autentikasi dan verifikasi | Registrasi, login, pengelolaan profil, serta pengajuan dokumen KTP/KK. |
| Penyewa | Katalog kost | Menjelajahi dan melihat informasi kost, kamar, harga, serta fasilitas. |
| Penyewa | Pemesanan solo | Mengajukan pemesanan kamar secara individual dan memantau statusnya. |
| Penyewa | Pemesanan patungan | Mengundang teman yang terdaftar, menanggapi undangan, dan mengajukan pemesanan bersama. |
| Penyewa | Kamar Saya | Melihat kamar yang disewa, informasi masa sewa, dan riwayat. |
| Penyewa | Laporan kerusakan | Membuat tiket kerusakan, melampirkan foto opsional, dan memantau status penanganan. |
| Penyewa | PapiBot | Asisten berbasis Gemini AI dengan rekomendasi katalog Firestore sebagai fallback. |
| Pemilik | Verifikasi properti | Mengajukan dokumen untuk peninjauan kepemilikan properti. |
| Pemilik | Manajemen kost | Menambah dan mengelola properti, kamar, foto, fasilitas, dan stok. |
| Pemilik | Manajemen reservasi | Meninjau pengajuan penyewa dan menyetujui atau menolak pemesanan. |
| Pemilik | Penanganan tiket | Menangani laporan dengan status Menunggu, Diproses, dan Selesai. |
| Admin | Dashboard dan verifikasi | Meninjau dokumen identitas serta pengajuan verifikasi properti. |
| Admin | Manajemen pengguna | Menangguhkan atau mengaktifkan kembali akses akun melalui aplikasi. |
| Pengguna | Notifikasi | Menerima notifikasi dalam aplikasi terkait keputusan pemesanan, verifikasi, dan status tiket sesuai peran. |

## Alur Penggunaan

```mermaid
flowchart TD
    A[Registrasi atau Login] --> B{Peran pengguna}
    B -->|Penyewa| C[Verifikasi identitas]
    C --> D[Cari dan pilih kost]
    D --> E{Jenis pemesanan}
    E -->|Solo| G[Pengajuan reservasi]
    E -->|Patungan| F[Undangan dan persetujuan teman]
    F --> G
    B -->|Pemilik| H[Verifikasi dan kelola properti]
    H --> I[Peninjauan pengajuan]
    G --> I
    I --> J{Keputusan pemilik}
    J -->|Disetujui| K[Kamar Saya dan stok diperbarui]
    J -->|Ditolak| L[Notifikasi keputusan]
    K --> M[Laporan kerusakan jika diperlukan]
    M --> N[Pemilik menangani tiket]
    B -->|Admin| O[Dashboard dan verifikasi pengguna atau properti]
```

## Teknologi yang Digunakan

| Teknologi | Peran dalam aplikasi |
| --- | --- |
| Flutter dan Dart | Antarmuka dan logika aplikasi lintas platform. |
| Firebase Authentication | Autentikasi pengguna dengan email dan kata sandi. |
| Cloud Firestore | Basis data, transaksi, aturan akses, dan pembaruan data melalui snapshots. |
| Cloudinary | Penyimpanan foto publik dan ciphertext dokumen identitas. |
| Firebase AI Logic / Gemini | Integrasi kecerdasan buatan pada PapiBot. |
| Provider | Pengelolaan state antarmuka. |
| GoRouter | Navigasi serta pengaturan rute aplikasi. |
| AES-256-GCM | Enkripsi dokumen tertentu sebelum unggah ke Cloudinary. |
| Flutter Test dan Firebase Emulator | Pengujian aplikasi serta aturan keamanan dan transaksi. |

## Arsitektur Sistem

```mermaid
flowchart LR
    U[Penyewa / Pemilik / Admin] --> UI[Flutter UI]
    UI --> P[Provider / State]
    P --> R[Repository dan service]
    R --> A[Firebase Authentication]
    R --> F[Cloud Firestore]
    R --> C[Cloudinary]
    R --> AI[Firebase AI Logic / Gemini]
    AI -. Fallback katalog .-> F
```

Arsitektur memisahkan antarmuka, pengelolaan state, repository, dan service. Flutter berkomunikasi dengan layanan cloud melalui SDK dan API yang digunakan aplikasi. Firestore Rules mengatur akses berdasarkan identitas dan peran pengguna. Transaksi Firestore digunakan untuk menjaga konsistensi perubahan pemesanan, stok, dan notifikasi terkait. Backend Node di `functions/` merupakan arsip untuk pengujian dan pembandingan, bukan layanan yang wajib dijalankan saat menggunakan aplikasi saat ini.

## Struktur Proyek

```text
PapiKost/
|-- android/                 # Konfigurasi dan build Android
|-- assets/                  # Gambar, ikon, animasi
|-- lib/
|   |-- core/                # Konfigurasi, router, service, tema, widget
|   |-- data/                # Model dan repository
|   |-- features/            # Modul autentikasi, penyewa, pemilik, admin, dll.
|   `-- main.dart             # Entry point aplikasi
|-- test/                    # Pengujian Flutter
|-- firebase_tests/          # Pengujian Firestore dan workflow
|-- functions/               # Backend lama untuk pembandingan dan tes
|-- tool/                    # Alat pengujian
|-- web/                     # Konfigurasi Flutter Web
|-- firestore.rules          # Aturan akses database
|-- firestore.indexes.json   # Indeks Firestore
|-- firebase.json            # Konfigurasi deployment Firebase
|-- pubspec.yaml             # Dependensi dan aset Flutter
|-- PROGRESS.md              # Catatan pengembangan dan pengujian
`-- README.md                # Dokumentasi proyek
```

## Menjalankan Source Code

### Prasyarat

- Flutter SDK yang kompatibel dengan Dart `^3.10.7` (SDK Flutter 3.47.2 tercatat pada build terakhir dalam laporan proyek).
- Android Studio atau VS Code dengan Android SDK untuk menjalankan Android.
- Perangkat Android atau emulator; Chrome untuk pengujian Web.
- Konfigurasi Firebase dan Cloudinary yang sesuai. Akses pengelolaan layanan diberikan hanya kepada pengelola yang berwenang.

```bash
git clone https://github.com/fadlyhudayaaja/PapiKost.git
cd PapiKost
flutter pub get
flutter devices
flutter run -t lib/main.dart
```

Untuk menjalankan pada Chrome:

```bash
flutter run -d chrome -t lib/main.dart
```

### Build Android Release

```bash
flutter pub get
flutter build apk --release
```

Hasil build: `build/app/outputs/flutter-apk/app-release.apk`.

Untuk distribusi resmi, gunakan keystore pemilik yang sesuai dan konfigurasi `android/key.properties` lokal. Tanpa konfigurasi tersebut, proyek saat ini menggunakan sertifikat debug sebagai fallback untuk build mode release. Jangan memasukkan keystore, kata sandi, atau file `.env` ke repository.

## Pengujian dan Status Pengembangan

Berdasarkan catatan [PROGRESS.md](PROGRESS.md), penerimaan produksi pada 7 Desember 2026 mencatat 12 dari 12 kelompok fitur telah tervalidasi melalui kombinasi pengujian Web dan Android, termasuk pengujian admin melalui Web. Build APK mode release pada tanggal tersebut juga tercatat berhasil. Catatan ini bukan jaminan bahwa setiap kombinasi input atau APK GitHub terbaru telah diuji ulang.

| Kelompok pengujian | Status menurut laporan proyek |
| --- | --- |
| Foto publik, bukti properti, dan metadata media | Lulus |
| KTP/KK dan peninjauan admin | Lulus |
| Pengelolaan akun admin | Lulus |
| Pemesanan solo dan patungan | Lulus |
| Pengelolaan stok dan Kamar Saya | Lulus |
| Tiket kerusakan dan notifikasi | Lulus |
| Navigasi halaman pemilik | Lulus |
| PapiBot | Lulus |

```bash
flutter analyze
flutter test --concurrency=2
```

Pengujian Firebase pada emulator (Windows PowerShell, JDK 21+, Node.js, Firebase CLI):

```powershell
>>>>>>> 70265f373e1598a3d03bf912c7b29f738aefd322
npm.cmd ci --prefix firebase_tests
npm.cmd ci --prefix functions
firebase.cmd emulators:exec --config firebase.test.json --project demo-papikost --only firestore "npm.cmd test --prefix firebase_tests"
```

<<<<<<< HEAD
Uji integrasi berikut menjalankan repository Flutter yang sama melalui Chrome headless dengan akun sintetis pada emulator khusus. Untuk menyertakan dua unggahan nyata berisi gambar uji terenkripsi, tambahkan `--dart-define=SPARK_LIVE_DEMO_UPLOAD=true` pada perintah build dan set `$env:SPARK_LIVE_DEMO_UPLOAD='1'` sebelum menjalankan emulator. Mode ini memeriksa kedua metadata, login ulang, review admin serta akses owner solo dan patungan. Pengujian biasa dapat berjalan tanpa mengunggah ke Cloudinary. `CHROME_EXECUTABLE` dapat menunjuk ke executable Chrome lokal. Berkas web uji hanya dilayani di loopback selama pengujian.

```powershell
flutter build web --debug --no-web-resources-cdn --output=.dart_tool/spark-web --target tool/spark_workflow_test.dart --dart-define=SPARK_EMULATOR_TEST=true --dart-define=AUTH_EMULATOR_PORT=19199 --dart-define=FIRESTORE_EMULATOR_PORT=18086
firebase.cmd emulators:exec --config firebase.test.json --project demo-papikost --only auth,firestore "node firebase_tests/run-spark-browser.mjs"
```

Untuk build distribusi, siapkan keystore rilis yang sama dengan APK sebelumnya dan `android/key.properties` lokal. Ganti nama contoh preset berikut dengan preset yang sudah lolos verifikasi. Tinjau sertifikat APK memakai apksigner.

```powershell
flutter build apk --release --dart-define=CLOUDINARY_UPLOAD_PRESET=nama_preset_publik --dart-define=FIREBASE_APP_CHECK=true
```

Artefak berada di `build/app/outputs/flutter-apk/app-release.apk`. Tanpa konfigurasi signing pemilik, build lokal menggunakan sertifikat debug. Arsip tahap sebelumnya di `rollback/` dan `functions/` tidak digunakan oleh APK.

APK uji 6 Desember 2026 berukuran 68,1 MB dan memakai sertifikat Android Debug. SHA-256 `058080B17E432298353FC65A45F487C9827AE8061EB093717E6670D61C207B9F` cocok dengan paket utama yang terpasang di Infinix X6728. Skenario produksi memakai data sintetis pada Flutter Web dan paket QA Android terpisah. Tabel penerimaan di akhir PROGRESS.md mencatat cakupan per role, termasuk pengujian admin yang masih tertunda.
=======
Gunakan data sintetis dan emulator khusus pengujian. Jangan mengosongkan basis data produksi. Rincian pengujian, keterbatasan, dan konfigurasi rilis terdapat dalam [PROGRESS.md](PROGRESS.md) dan [Dokumentasi pengujian Firebase](firebase_tests/README.md).

## Keamanan dan Batasan Sistem

- Akses data dibatasi melalui Firebase Authentication dan Firestore Rules.
- Dokumen identitas baru dan dokumen verifikasi tertentu dienkripsi di perangkat menggunakan AES-256-GCM. Metadata media dan URL Cloudinary dokumen tersebut merujuk pada ciphertext; akses kunci dekripsi harus dibatasi.
- Foto publik, termasuk lampiran tiket tertentu, tidak memiliki perlindungan yang sama dengan dokumen terenkripsi. Hindari memasukkan data pribadi dalam foto publik.
- Preset unggahan unsigned Cloudinary dapat digunakan oleh pihak yang mengetahui namanya; batas ukuran dan kontrol kuota di sisi layanan perlu diperiksa. Firebase Rules tidak mengendalikan akses langsung ke preset Cloudinary.
- Notifikasi menggunakan inbox Firestore. Ketika semua klien tertutup, tidak ada jaminan pembaruan stok kedaluwarsa atau notifikasi otomatis dari server.
- Penangguhan akun membatasi akses melalui Rules, tetapi tidak menghapus permanen akun Authentication. Penghapusan permanen memerlukan prosedur operator.
- Pemesanan patungan bukan layanan pembayaran bersama; versi ini tidak menyediakan alur bukti pembayaran.
- PapiBot dapat beralih ke katalog Firestore jika model AI tidak tersedia atau kuota habis.
- Pengujian APK yang baru dipublikasikan dan skenario laptop dimatikan perlu dipastikan sebelum live demo; laporan sebelumnya belum mencakup skenario tersebut.
>>>>>>> 70265f373e1598a3d03bf912c7b29f738aefd322
