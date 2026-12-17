<p align="center">
  <img src="assets/images/papikost_logo.png" alt="Logo PapiKost" width="128">
</p>

<h1 align="center">PapiKost</h1>

<p align="center">
  Cari kost, pesan kamar sendiri atau bersama teman, dan kelola masa sewa dalam satu aplikasi.
</p>

<p align="center">
  <a href="https://github.com/fadlyhudayaaja/PapiKost/releases/download/v1.0.3/app-release.apk"><strong>Unduh APK Android v1.0.3</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/fadlyhudayaaja/PapiKost/releases/tag/v1.0.3">Catatan rilis</a>
  &nbsp;·&nbsp;
  <a href="#menjalankan-proyek">Panduan pengembang</a>
</p>

## Anggota Kelompok

**Proyek Akhir Pemrograman Mobile** · Semester Ganjil T.A. 2026/2027  
Program Studi Ilmu Komputer, Universitas Sumatera Utara

| No. | Nama | NIM |
| ---: | --- | --- |
| 1 | Maruli Ricardo Sitanggang | 241401005 |
| 2 | Fadly Hudaya Simanjuntak | 241401017 |
| 3 | Rio Johanes | 241401020 |

## Fitur Utama

| Pengguna | Fitur |
| --- | --- |
| **Penyewa** | Mencari kost berdasarkan lokasi, harga, dan fasilitas. Mengajukan verifikasi KTP/KK, memesan kamar solo atau patungan, melihat masa sewa di **Kamar Saya**, serta melaporkan kerusakan dengan foto opsional. |
| **Pemilik kost** | Mengajukan verifikasi kepemilikan, mengelola foto, fasilitas, harga, dan stok kamar, meninjau pemesanan, serta memperbarui status perbaikan. |
| **Admin** | Memeriksa dokumen identitas dan kepemilikan properti, menangguhkan akun, serta mengaktifkan kembali akses pengguna. |

**PapiBot** membantu penyewa mencari dan membandingkan kamar dari katalog. Coba ajukan dua pertanyaan ini secara berurutan dalam satu percakapan.

> Cari kost dekat USU dengan Wi-Fi, maksimal Rp1 juta per bulan.  
> Kalau kamar pertama ditempati berdua, berapa biaya per orang?

**Notifikasi** memberi tahu pengguna tentang undangan patungan, hasil verifikasi, keputusan pemesanan, dan perkembangan laporan kerusakan sesuai perannya.

## Alur Pemesanan

Penyewa memilih kamar, tanggal masuk, dan durasi sewa. Untuk pemesanan **solo**, pemilik langsung menerima pengajuan. Untuk **patungan**, penyewa mengundang teman melalui email yang terdaftar. Aplikasi menghitung biaya per orang dengan membagi harga sewa bulanan dengan jumlah penghuni, termasuk pengaju.

```mermaid
flowchart TD
    A["Pilih kamar dan masa sewa"] --> B{"Jenis pemesanan"}
    B -->|Solo| C{"Pemilik menyetujui?"}
    B -->|Patungan| D["Kirim undangan ke teman"]
    D --> E{"Semua teman menerima?"}
    E -->|Ya| C
    E -->|Ada yang menolak| F["Pengajuan ditolak"]
    C -->|Tidak| F
    C -->|Ya| G["Stok diperbarui dan sewa tampil di Kamar Saya"]
```

Selama masa sewa, penyewa dapat membuat tiket kerusakan dari **Kamar Saya** dan memantau statusnya dari **Menunggu** ke **Diproses** hingga **Selesai**.

## Instalasi Android

1. [Unduh app-release.apk](https://github.com/fadlyhudayaaja/PapiKost/releases/download/v1.0.3/app-release.apk) dari GitHub Releases.
2. Buka berkas APK di perangkat Android dan ikuti petunjuk instalasi.
3. Pastikan perangkat terhubung ke internet, lalu buka PapiKost dan masuk atau buat akun.

<details>
<summary>Versi dan verifikasi APK</summary>

Tag rilis GitHub adalah `v1.0.3`. Versi internal yang tercatat di [pubspec.yaml](pubspec.yaml) pada cabang `main` adalah `1.0.0+1`.

Nilai SHA-256 untuk APK v1.0.3 di GitHub Releases adalah `bb092b703d6f4c7b921af2bc494a42fedfcf133fd034a6cb7c19864a588e1a9a`.

</details>

## Menjalankan Proyek

Siapkan Git dan Flutter SDK yang menyertakan Dart `^3.10.7`. Untuk Android, siapkan Android SDK dan perangkat atau emulator. Untuk web, gunakan Chrome.

```bash
git clone https://github.com/fadlyhudayaaja/PapiKost.git
cd PapiKost
flutter pub get
flutter devices
```

Jalankan perintah berikut dari folder yang berisi `pubspec.yaml`. Ganti `ID_PERANGKAT` dengan ID Android dari hasil `flutter devices`.

```bash
flutter run -d ID_PERANGKAT
```

Untuk menjalankan versi web di Chrome, gunakan `flutter run -d chrome`.

> [!IMPORTANT]
> Secara default, aplikasi terhubung ke layanan Firebase dan Cloudinary yang dikonfigurasi dalam proyek. Gunakan data contoh saat pengujian dan hindari mengunggah dokumen identitas asli.

### Uji lokal di Chrome

Dengan Firebase CLI dan Java terpasang, jalankan emulator Authentication dan Firestore dari folder utama proyek.

```bash
firebase emulators:start --only auth,firestore --project demo-papikost
```

Biarkan emulator berjalan. Buka terminal kedua di folder yang sama dan jalankan aplikasi dalam mode debug.

```bash
flutter run -d chrome --dart-define=PAPIKOST_LOCAL=true
```

Mode ini mengarahkan Authentication ke port `9099` dan Firestore ke port `8086` di komputer lokal. PapiBot menggunakan pencarian katalog tanpa Gemini. Emulator Firebase tidak mencakup Cloudinary.

### Pengujian otomatis

Jalankan pengujian Flutter dari folder utama proyek.

```bash
flutter test
```

Untuk menguji aturan Firestore dan alur pemesanan, gunakan Node.js 22, npm, dan Java. Pengujian ini memakai [konfigurasi emulator terpisah](firebase.test.json) di port `18086`.

```bash
npm ci --prefix functions
npm ci --prefix firebase_tests
npm run test:emulator --prefix firebase_tests
```

### Membuat APK

```bash
flutter build apk --release
```

Flutter menyimpan APK di `build/app/outputs/flutter-apk/app-release.apk`. Untuk distribusi resmi, siapkan keystore dan `android/key.properties` secara lokal. Jika berkas tersebut tidak tersedia, [konfigurasi Gradle](android/app/build.gradle.kts) menggunakan sertifikat debug. Simpan keystore dan kata sandi di luar repositori.

## Arsitektur dan Struktur Proyek

Antarmuka Flutter menggunakan **GoRouter** untuk navigasi dan **Provider** untuk mengelola perubahan data di layar. Lapisan repositori menangani akses data. Misalnya, saat pemilik menyetujui pemesanan, aplikasi menggunakan transaksi Firestore untuk memperbarui status dan ketersediaan kamar secara bersamaan.

| Komponen | Fungsi dan lokasi kode |
| --- | --- |
| Flutter dan Dart | [Titik masuk aplikasi](lib/main.dart), [navigasi](lib/core/router/app_router.dart), dan [fitur per peran](lib/features). |
| Firebase Authentication | [Autentikasi](lib/data/repositories/auth_repository.dart) dengan email dan kata sandi. |
| Cloud Firestore | [Model data](lib/data/models), [repositori](lib/data/repositories), [aturan akses](firestore.rules), dan [indeks](firestore.indexes.json). |
| Cloudinary | [Pengunggahan media](lib/data/repositories/cloudinary_repository.dart) dan [enkripsi dokumen identitas](lib/core/services/identity_document_cipher.dart) dengan AES-256-GCM di sisi aplikasi. |
| Firebase AI Logic dan Gemini | [PapiBot](lib/features/papibot/presentation/providers/papibot_provider.dart) menafsirkan permintaan penyewa dan mencari kecocokan di katalog. Jika Gemini tidak tersedia, PapiBot menggunakan aturan pencarian lokal. |
| Pengujian | [Tes Flutter](test), [tes Firestore](firebase_tests), dan [modul Node.js](functions) untuk pengujian. Aplikasi dapat dijalankan tanpa menyalakan server Node.js terpisah. |
