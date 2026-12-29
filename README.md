<div align="center">

<img src="docs/icon.png" width="128" alt="Ikon Tirta">

# Tirta

**Lihat aplikasi mana yang memenuhi Mac Anda, seperti melihat air di dalam tangki.**

[![Unduh beta](https://img.shields.io/github/v/release/insiderhack/tirta?include_prereleases&label=unduh&color=E76624)](https://github.com/insiderhack/tirta/releases)
[![Lisensi: MIT](https://img.shields.io/badge/lisensi-MIT-257DE0)](LICENSE)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-12202E?logo=apple)
![Swift](https://img.shields.io/badge/SwiftUI%20%2B%20Metal-F47230?logo=swift&logoColor=white)
![Tanpa library luar](https://img.shields.io/badge/library%20luar-0-00B894)

<img src="docs/demo.gif" width="700" alt="Demo Tirta: air mengalir ke tangki CPU dan memori saat Xcode sibuk, lalu mengalir ke panel di bawahnya dan berakhir di pusaran">

<sub>Gambar di halaman ini memakai data contoh.</sub>

</div>

> **English:** Tirta is a native macOS system monitor that shows CPU, memory, swap, GPU and storage as tanks of water, with each layer being one of your apps. Pipes fill the tanks when usage rises and drain them when it falls. Built with SwiftUI and Metal, no dependencies, MIT licensed. The interface is currently in Indonesian.

## Kenapa berbeda

Kebanyakan monitor sistem memberi Anda angka, lalu Anda sendiri yang mencari penyebabnya. Tirta langsung menyimpulkan dalam satu kalimat, misalnya *"Mac Anda sedang sibuk, terutama karena Xcode"*, lalu menunjukkan buktinya.

- 🫧 **Tangki berisi aplikasi.** Setiap lapisan air adalah satu aplikasi. Puluhan proses Safari digabung menjadi satu "Safari".
- 🚰 **Pipa dari hulu ke hilir.** Air masuk dari chip, mengisi tangki, mengalir ke panel yang berhubungan, dan berakhir di pusaran.
- 🌐 **Jaringan dan disk yang hidup.** Air di pipanya bergerak sesuai arah dan derasnya data.
- 🌡️ **Suhu dan kipas.** Tampil hanya kalau Mac Anda melaporkannya. Tirta hanya membaca, tidak mengatur kipas.
- 🔋 **Baterai dan daya.** MacBook menampilkan isi baterai dan watt yang terpakai; Mac tanpa baterai langsung wattnya.
- 👆 **Bisa diklik.** Klik lapisan untuk menyorot aplikasinya, atau **Aplikasi lain** untuk melihat semua isinya.
- 🫧 **Fisika sungguhan.** Gelembung, riak, pancuran, dan arus pipa mengikuti rumus aliran air, hanya diperlambat.
- 🔢 **Angka yang terisi air.** Tinggi air di dalam angka mengikuti nilainya.
- 🎯 **Klik untuk menyorot.** Pilih satu aplikasi dan lihat jejaknya di CPU dan memori sekaligus.
- 🌗 **Terang dan gelap.** Mengikuti tampilan macOS, dengan warna utama yang diuji untuk buta warna.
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

## Memasang

> [!NOTE]
> Tirta masih **beta**. Tampilan dan perilakunya masih bisa berubah.

### Unduh app

Butuh macOS 14 atau lebih baru, Intel maupun Apple Silicon.

1. Unduh file `Tirta-….zip` dari [halaman rilis](https://github.com/insiderhack/tirta/releases), lalu buka zip-nya.
2. Pindahkan **Tirta** ke folder **Applications**.
3. Buka Tirta. macOS akan memblokirnya, karena app ini belum disahkan (notarisasi) oleh Apple.
4. Buka **System Settings → Privacy & Security**, gulir ke bawah, lalu klik **Open Anyway** di sebelah nama Tirta. Ini hanya perlu sekali.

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

## Seberapa ringan

Diukur di iMac Intel Core i5-10500T (12 thread), diperbarui tiap 2 detik:

| Kondisi | Pemakaian |
| --- | --- |
| Dashboard terbuka | sekitar 13% dari **satu** thread, atau 1,1% dari seluruh CPU |
| Dashboard ditutup | sekitar 0,5% dari satu thread |
| Memori | 50-70 MB |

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
| `Views/Lettering.swift` | Gaya huruf |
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
- **Suhu dan kecepatan kipas belum ada.**

## Ikut membantu

Laporan masalah dan pull request dipersilakan. Yang paling dibutuhkan saat ini: hasil uji di Mac lain, terjemahan bahasa Inggris, serta suhu dan kipas.

## Lisensi

[MIT](LICENSE) © 2026 Muhammad Rizki Perdana Putra. Semua data dibaca di Mac Anda dan tidak dikirim ke mana pun.

<sub>*Tirta* berarti air, dari bahasa Sanskerta.</sub>
