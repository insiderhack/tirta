<div align="center">

<img src="docs/icon.png" width="128" alt="Ikon Tirta">

<h1><picture>
<source media="(prefers-color-scheme: dark)" srcset="docs/brand/wordmark-dark.svg">
<img src="docs/brand/wordmark.svg" width="240" alt="Tirta">
</picture></h1>

**Lihat aplikasi mana yang memenuhi Mac Anda, seperti melihat air di dalam tangki.**

[![Unduh beta](https://img.shields.io/github/v/release/insiderhack/tirta?include_prereleases&label=unduh&color=E76624)](https://github.com/insiderhack/tirta/releases)
[![Lisensi: MIT](https://img.shields.io/badge/lisensi-MIT-257DE0)](LICENSE)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-12202E?logo=apple)
![Swift](https://img.shields.io/badge/SwiftUI%20%2B%20Metal-F47230?logo=swift&logoColor=white)
![Tanpa library luar](https://img.shields.io/badge/library%20luar-0-00B894)

**Bahasa Indonesia** | [English](README.en.md)

<img src="docs/demo.gif" width="700" alt="Demo Tirta: air mengalir ke tangki CPU dan memori saat Xcode sibuk, lalu mengalir ke panel di bawahnya dan berakhir di pusaran">

<sub>Gambar di halaman ini memakai data contoh.</sub>

</div>

## Kenapa berbeda

Kebanyakan monitor sistem memberi Anda angka, lalu Anda sendiri yang mencari penyebabnya. Tirta langsung menyimpulkan dalam satu kalimat, misalnya *"Mac Anda sedang sibuk, terutama karena Xcode"*, lalu menunjukkan buktinya.

- 🫧 **Tangki berisi aplikasi.** Setiap lapisan air adalah satu aplikasi. Puluhan proses Safari digabung menjadi satu "Safari".
- 🚰 **Pipa dari hulu ke hilir.** Air masuk dari chip, mengisi tangki, mengalir ke panel yang berhubungan, dan berakhir di pusaran.
- ⏪ **Putar ulang 24 jam.** Geser garis waktu untuk melihat aplikasi mana yang membuat Mac sibuk tadi malam. Datanya hanya ada di Mac Anda.
- 🚩 **Momen penting.** Tirta menandai kejadian yang layak dilihat, misalnya *"Xcode memakai 62% CPU, selama 12 menit"*. Klik untuk melompat ke sana.
- 📅 **Minggu ini.** Tujuh tangki untuk tujuh hari, setinggi lamanya Mac sibuk. Ringkasannya juga ada di panel menu bar.
- 💡 **Saran seperlunya.** Tirta menyebut aplikasi yang sibuk tanpa henti, yang memorinya tidak seperti biasa, atau yang lama tidak dibuka tetapi masih memegang banyak memori.
- ⏺️ **Rekam sesi.** Rekam satu pekerjaan, misalnya ekspor video, lalu bandingkan CPU, suhu, dan dayanya dengan rekaman lain.
- 🪟 **Jendela mini.** Mesin air kecil yang selalu di atas jendela lain. Pilih sendiri isinya: CPU, GPU, memori, jaringan, suhu, dan daya, dalam bentuk kotak atau baris.
- 🔎 **Riwayat satu aplikasi.** Lihat CPU, memori, dan disk satu aplikasi selama 24 jam. Klik kanan namanya, lalu pilih **Riwayat 24 jam**.
- 🛑 **Tutup dari sini.** Klik aplikasi yang berat, lalu tutup dari Tirta. Selalu bertanya dulu.
- 🌐 **Jaringan dan disk yang hidup.** Air di pipanya bergerak sesuai arah dan derasnya data, dan panel Disk menyebut aplikasi yang paling banyak memakainya.
- 📈 **Memori yang terus naik ketahuan.** Tirta memberi tahu kalau memori satu aplikasi naik terus berjam-jam, atau saat macOS sibuk memindahkan memori ke disk.
- ⚡ **Paham Apple Silicon.** Kerja latar di core hemat tidak disebut "sibuk"; yang dinilai core cepatnya.
- ☕ **Siapa yang menahan Mac menyala.** Aplikasi yang membuat Mac tidak bisa tidur disebut namanya.
- 🔔 **Notifikasi seperlunya.** Saat memori hampir habis, Mac kepanasan, atau satu aplikasi terlalu lama sibuk. Mati sampai Anda menyalakannya.
- 🌡️ **Suhu dan kipas.** Tampil hanya kalau Mac Anda melaporkannya. Tirta hanya membaca, tidak mengatur kipas.
- 🔋 **Baterai dan daya.** MacBook menampilkan isi baterai dan watt yang terpakai; klik untuk melihat kesehatan baterainya. Mac tanpa baterai langsung wattnya.
- 🫧 **Fisika sungguhan.** Gelembung, riak, pancuran, dan arus pipa mengikuti rumus aliran air, hanya diperlambat.
- 🔢 **Angka yang terisi air.** Tinggi air di dalam angka mengikuti nilainya.
- 🎯 **Klik untuk menyorot.** Pilih satu aplikasi untuk melihat jejaknya di CPU dan memori sekaligus, atau **Aplikasi lain** untuk melihat semua isinya.
- 🗣️ **Indonesia dan Inggris.** Mengikuti bahasa Mac, atau pilih sendiri di Pengaturan.
- 💧 **Menu bar sesuai pilihan.** Tampilkan CPU, memori, suhu, daya, atau ikonnya saja. Angkanya bisa dibuat lebih jarang berganti supaya lebih hemat.
- ⌨️ **Bisa tanpa tetikus.** Semua halaman punya [tombolnya sendiri](#keyboard), dan isinya terbaca oleh VoiceOver. Tirta juga bisa dimunculkan dari aplikasi mana pun dengan pintasan pilihan Anda.
- ⬇️ **Kabar versi baru.** Tirta memberi tahu dan membukakan halaman unduhannya. Tidak memasang apa pun sendiri.
- 🌗 **Terang dan gelap.** Mengikuti tampilan macOS atau pilihan Anda, dengan warna utama yang diuji untuk buta warna.
- 👓 **Mudah dibaca.** Tulisan kecilnya bisa dibesarkan di Pengaturan, dan warnanya menguat kalau **Tingkatkan kontras** menyala di macOS.
- 🪶 **Berhenti saat tidak dilihat.** Animasi mati total ketika jendelanya ditutup.

## Cara membacanya

| Yang terlihat | Artinya |
| --- | --- |
| Tinggi air | Seberapa penuh, dengan skala 0-100% yang sama di semua tangki |
| Lapisan bergelembung | Aplikasi itu sedang bekerja |
| Lapisan tenang | Aplikasi itu hanya menempati memori |
| Warna jingga | Aplikasi yang sedang disorot |
| Pipa atas mengalir | Pemakaian sedang naik: jingga ke CPU dan memori, biru ke GPU dan penyimpanan |
| Tangki CPU → rak thread → riwayat CPU | Beban dikerjakan thread, lalu tercatat |
| Tangki memori ↔ jaringan | Unduhan (biru) dan unggahan (toska), yang memang lewat memori |
| Tangki penyimpanan ↔ disk | Baca (biru) dan tulis (toska) |
| Pipa buang di dasar menuju pusaran | Memori dan GPU yang dilepas, serta riwayat yang sudah lewat |
| Rak tabung di samping riwayat CPU | Beban setiap thread saat ini, jadi terlihat apakah kerjanya merata |
| Tangki ramping **Swap** | Isi memori yang dipindahkan ke disk, diukur terhadap RAM |
| Jaringan dan disk, di atas garis tengah | Masuk ke Mac: unduh, baca |
| Jaringan dan disk, di bawah garis tengah | Keluar: unggah, tulis |

<table>
<tr>
<td width="74%"><img src="docs/dashboard-light.png" alt="Dashboard Tirta dalam mode terang"></td>
<td><img src="docs/menubar.png" alt="Ringkasan Tirta di menu bar"></td>
</tr>
<tr>
<td align="center"><sub>Mode terang</sub></td>
<td align="center"><sub>Ringkasan di menu bar</sub></td>
</tr>
</table>

## Minggu ini

<img src="docs/week.png" alt="Tujuh tangki untuk tujuh hari terakhir, dengan rincian per jam, penyebab, dan kejadian penting di bawahnya">

- Tinggi air adalah lamanya Mac sibuk hari itu. Bagian jingga adalah aplikasi yang paling lama membuat Mac sibuk minggu ini.
- Garis putus-putus adalah hari yang sama minggu lalu. Garis ini muncul setelah Tirta mencatat dua minggu.
- Klik satu hari untuk melihat jam sibuknya, penyebabnya, dan kejadian pentingnya. Kejadian dalam 24 jam terakhir bisa diklik untuk melihat seluruh Mac pada waktu itu.
- Setelah tujuh hari tercatat, ringkasannya bisa disimpan sebagai gambar lewat tombol **⋯**. Nama aplikasi bisa disembunyikan.
- Yang disimpan hanya satu catatan kecil per hari, selama 14 hari, di Mac Anda. Bisa dimatikan di **Pengaturan**, dan catatannya langsung dihapus.

## Putar ulang

<img src="docs/replay.png" alt="Dashboard menampilkan keadaan pagi tadi, dengan garis waktu 24 jam di atasnya">

<table>
<tr>
<td width="50%"><img src="docs/moments.png" alt="Daftar momen penting, masing-masing dengan waktu dan lamanya"></td>
<td><img src="docs/app-history.png" alt="Grafik CPU, memori, dan disk Xcode selama 24 jam"></td>
</tr>
<tr>
<td align="center"><sub>Momen penting</sub></td>
<td align="center"><sub>Riwayat satu aplikasi</sub></td>
</tr>
</table>

Klik **24 jam**, lalu geser garis waktunya atau tekan tombol putar. Bagian jingga berarti Mac sedang sibuk, dan bagian kosong berarti Tirta tidak berjalan.

- **Momen penting** ditandai di atas garis waktu, dan daftarnya ada di tombol bertanda bendera: CPU sibuk lebih dari satu menit, memori hampir habis, memori dipindah ke disk, Mac kepanasan, atau memori satu aplikasi yang terus naik. Paling banyak 12, dan yang gawat didahulukan.
- **Riwayat satu aplikasi** terbuka dari klik kanan pada namanya. Klik grafiknya untuk melihat seluruh Mac pada waktu itu.
- Tirta mencatat rata-rata setiap 10 detik: pemakaian, sensor, dan nama aplikasi yang paling banyak memakai CPU, memori, dan disk.
- Catatannya disimpan di `~/Library/Application Support/io.github.insiderhack.Tirta/History`, sekitar 5-10 MB. Tidak dikirim ke mana pun, dan yang lewat 24 jam terhapus sendiri setelah Tirta menyala sejam.
- Bisa dimatikan di **Pengaturan**; riwayat yang ada langsung dihapus.
- Riwayat dan ringkasan mingguan tidak ikut dicadangkan Time Machine. Rekaman sesi ikut, karena memang untuk disimpan.
- Supaya riwayatnya lengkap, nyalakan **Buka Tirta saat login** di tempat yang sama.

## Keyboard

| Tombol | Sekarang | 24 jam | Minggu ini |
| --- | --- | --- | --- |
| ⌘1, ⌘2, ⌘3 | Membuka halamannya | Membuka halamannya | Membuka halamannya |
| ← → | Menggeser keterangan grafik | Mundur atau maju 5 menit | Pindah hari |
| ↓ ↑ | Memilih grafik | Memilih grafik | Masuk ke rincian per jam, atau kembali |
| Spasi | | Memutar atau berhenti | |
| Esc | Melepas keterangan | Kembali ke Sekarang | Kembali ke Sekarang |

Klik grafiknya juga menahan keterangannya. Selama ada yang ditahan, ← → menggeser keterangan itu di halaman mana pun, dan Esc melepasnya dulu. Semua tombol ini juga tertulis di menu **View**.

## Memasang

> [!NOTE]
> Tirta masih **beta**. Tampilan dan perilakunya masih bisa berubah.

### Unduh app

Butuh macOS 14 atau lebih baru, Intel maupun Apple Silicon.

1. Dari [halaman rilis](https://github.com/insiderhack/tirta/releases), unduh file yang cocok dengan Mac Anda, lalu buka zip-nya. Chip Mac Anda tertulis di menu Apple → **About This Mac**.
   - **Apple Silicon** (M1 atau lebih baru): `Tirta-…-AppleSilicon.zip`
   - **Intel**: `Tirta-…-Intel.zip`
   - Sampai 0.5.1 filenya hanya satu, dan cocok untuk keduanya.
2. Pindahkan **Tirta** ke folder **Applications**.
3. Buka Tirta. macOS akan memblokirnya, karena app ini belum disahkan (notarisasi) oleh Apple.
4. Buka **System Settings → Privacy & Security**, gulir ke bawah, lalu klik **Open Anyway** di sebelah nama Tirta. Ini perlu sekali untuk setiap versi, jadi juga setelah memperbarui.

Kalau ragu, bangun sendiri dari kode sumbernya dengan cara di bawah.

### Bangun sendiri

Butuh Xcode 16 atau lebih baru.

```sh
git clone https://github.com/insiderhack/tirta.git
cd tirta
open Tirta.xcodeproj
```

Tekan **⌘R** di Xcode. Tidak perlu akun Apple Developer.

### Menutup app

Menutup jendela tidak mematikan app; ikonnya tetap ada di menu bar. Pilih **Keluar** di sana untuk berhenti.

### Menghapus Tirta

1. Di **Pengaturan → Catatan**, klik **Hapus…** di sebelah **Hapus semua catatan**. Riwayat, ringkasan mingguan, dan rekaman sesi hilang sekaligus.
2. Di **Pengaturan → Umum**, matikan **Buka Tirta saat login**.
3. Pilih **Keluar** di menu bar, lalu pindahkan Tirta dari folder **Applications** ke Tong Sampah.

Yang tersisa hanya pilihan Anda di Pengaturan. Untuk menghapusnya juga, jalankan ini di Terminal:

```sh
defaults delete io.github.insiderhack.Tirta
```

Kalau Tirta sudah telanjur dihapus, catatannya ada di folder `io.github.insiderhack.Tirta` di dalam `~/Library/Application Support`. Folder itu boleh dibuang.

### Internet

Tirta hanya memakai internet untuk satu hal: sekali sehari menanyakan daftar rilis ke GitHub. Tidak ada data Mac Anda yang ikut dikirim. GitHub hanya melihat alamat internet (IP) Anda, sama seperti saat membuka situsnya. Kalau gagal, pertanyaannya diulang sejam kemudian. Ini bisa dimatikan di **Pengaturan**.

## Seberapa ringan

Diukur di iMac Intel Core i5-10500T (12 thread), diperbarui tiap 2 detik:

| Kondisi | Pemakaian |
| --- | --- |
| Dashboard terbuka | 12-18% dari **satu** thread, atau 1-1,5% dari seluruh CPU |
| Dashboard ditutup | 0,5-0,8% dari satu thread, termasuk mencatat riwayat |
| Ditambah jendela mini | 3-3,5% saat airnya tenang, sekitar 5% saat deras |
| Memori | 50-80 MB |

## Di balik layar

```mermaid
flowchart LR
    K[Kernel macOS<br/>Mach, sysctl, IOKit, libproc] --> S[Metrics/<br/>pembaca sensor]
    S --> M[SystemMonitor<br/>riwayat dan jadwal]
    M --> V[Verdict<br/>satu kalimat kesimpulan]
    M --> T[Tanks/<br/>fisika air dan pipa]
    M --> F[Flow/<br/>jaringan dan disk]
    V --> D[Dashboard dan menu bar]
    T --> D
    F --> D
```

| File | Isi |
| --- | --- |
| `Metrics/` | Pembaca sensor, satu struct per resource |
| `SystemMonitor.swift` | Loop pembacaan dan riwayat data |
| `Tanks/Verdict.swift` | Kalimat kesimpulan dan batas "sibuk" |
| `Tanks/TankModel.swift` | Isi dan posisi tangki |
| `Tanks/FluidSimulation.swift` | Fisika air: gelombang, gelembung, percikan |
| `Tanks/TankCanvas.swift`, `TankShader.swift` | Menggambar tangki dan pipa (Metal) |
| `Flow/` | Riwayat CPU, rak thread, jaringan, dan disk |
| `Flow/Plumbing.swift` | Jalur pipa dari tangki sampai pusaran |
| `Views/Liquid.swift` | Kaca dan air yang dipakai semua gambar Metal |
| `History/` | Catatan 24 jam dan putar ulang |
| `History/Episode.swift` | Mencari momen penting |
| `History/Sessions.swift` | Rekaman sesi |
| `History/AppTrace.swift` | Riwayat satu aplikasi |
| `Week/` | Catatan harian, halaman Minggu ini, dan kartu gambarnya |
| `Advice/Advisor.swift` | Mencari aplikasi yang layak ditegur |
| `Preferences.swift` | Bahasa, tampilan, dan buka saat login |
| `Alerts.swift` | Notifikasi |
| `Updates.swift` | Cek versi baru di GitHub |
| `AppCloser.swift` | Menutup aplikasi, dengan bertanya dulu |
| `Views/Header.swift` | Judul, saran, dan pilihan halaman |
| `Views/MorphLine.swift` | Kalimat yang berganti kata demi kata |
| `Mini/` | Mesin air jendela mini: susunan pipa, aliran air, dan gambarnya |
| `Views/MiniPanel.swift` | Jendela mini dan pintasan keyboard |
| `Views/Splash.swift` | Animasi pembuka |
| `Views/Lettering.swift` | Gaya huruf |
| `Views/Wordmark.swift` | Tulisan TIRTA; versi SVG-nya di `docs/brand/` |
| `Tanks/Physics.swift` | Rumus gelembung dan aliran pipa |
| `Views/MiniTank.swift` | Tangki kecil dan ikon di menu bar |
| `Views/FrostedGlass.swift` | Kaca buram di belakang panel menu bar |
| `Views/Plate.swift` | Papan angka di atas tangki |
| `Views/OthersList.swift` | Daftar isi "Aplikasi lain" |
| `Views/Credits.swift` | Versi, pembuat, dan tautan GitHub |
| `Views/MetalAnimationView.swift` | Menjalankan animasi Metal di thread sendiri |
| `Views/Theme.swift` | Semua warna dan format angka; mulai dari sini untuk mengubah tampilan |

File baru di folder `Tirta/` otomatis masuk ke project.

## Batasan

- **Baru dicoba di dua Mac:** iMac Intel dan MacBook Air M4. Laporan dari Mac lain sangat membantu.
- **Persen CPU dihitung dari seluruh Mac.** Activity Monitor menghitung per thread, jadi angkanya di sana lebih besar.
- **Proses di luar akun Anda digabung sebagai "Sistem"**, karena rinciannya butuh hak admin.
- **Tidak bisa masuk Mac App Store.** App Sandbox dimatikan supaya proses lain bisa dibaca, dan pengelompokan per aplikasi memakai fungsi macOS yang tidak didokumentasikan.
- **Sensor di Apple Silicon baru dicoba di MacBook Air M4.** Suhu, kipas, daya, dan baterai hanya tampil kalau Mac melaporkannya.

## Ikut membantu

Laporan masalah dan pull request dipersilakan. Untuk celah keamanan, ikuti [SECURITY.md](SECURITY.md). Yang paling dibutuhkan saat ini: hasil uji di Mac lain, terutama Apple Silicon. Sebelum mengirim perubahan, jalankan [`uji/uji.sh`](uji/README.md).

## Pembuat

Halo, saya **Muhammad Rizki Perdana Putra** ([@insiderhack](https://github.com/insiderhack)), developer dari Indonesia yang cinta Indonesia. 🇮🇩

Karena itu Tirta memakai nama dari bahasa kita sendiri, dan bahasa Indonesia adalah bahasa pertamanya, bukan sekadar terjemahan.

## Lisensi

[MIT](LICENSE) © 2026 Muhammad Rizki Perdana Putra. Semua data dibaca di Mac Anda dan tidak dikirim ke mana pun.

<sub>*Tirta* berarti air, dari bahasa Sanskerta. Dibuat dengan cinta di Indonesia. 🇮🇩</sub>
