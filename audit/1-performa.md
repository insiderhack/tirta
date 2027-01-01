# Performa

[Kembali ke ringkasan](README.md)

Tirta ringan saat jendelanya ditutup, dan memorinya stabil. Yang masih bisa dihemat ada di dua tempat: **jendela mini**, karena menyala sepanjang hari, dan **halaman 24 jam**, karena membaca seluruh riwayat setiap kali dibuka.

## Hasil pengukuran

| Keadaan | CPU, dari **satu** core | Dari seluruh Mac | Sumber |
| --- | --- | --- | --- |
| Tanpa jendela | 0,5-0,8% | di bawah 0,1% | catatan 24 jam milik Tirta |
| Layar mati, jendela mini menyala | 1,4-1,6% | 0,1% | diukur langsung |
| Jendela mini terlihat | 4,5-5,8% | 0,4-0,5% | diukur langsung |
| Dashboard terbuka | 14,8-17% | 1,2-1,4% | catatan 24 jam milik Tirta |

| Ukuran lain | Hasil |
| --- | --- |
| Memori | 58-60 MB, puncaknya 76 MB |
| Kebocoran memori | 0, setelah 1 jam 28 menit |
| Berhenti mendadak | tidak ada laporannya di macOS |
| Menulis ke disk | sekali semenit |
| Catatan riwayat yang rusak | 0 dari 10.618 baris |

Catatan 24 jam itu mencakup beberapa versi 0.3.x, bukan hanya 0.3.4. Menyusun jendela di layar juga menambah kerja macOS (proses WindowServer), yang tidak ikut terhitung di angka Tirta.

## Temuan

### <a id="p1"></a>P1. Jendela mini adalah pemakai terbesar sepanjang hari

Tingkat: **sedang**. Ukuran perbaikan: sedang.

Selama terlihat, jendela mini memakai sekitar tujuh kali lipat CPU Tirta tanpa jendela. Dashboard memang lebih berat, tetapi hanya dibuka sebentar. Jendela mini menyala berjam-jam.

Penyebabnya bukan rumitnya gambar. Ini rekaman 2,4 detik dari aplikasi yang sedang berjalan (versi 0.3.3, gambar jendela mininya hampir sama):

| Bagian | CPU, dari satu core |
| --- | --- |
| Menyiapkan gambar | 1,52%, dan hanya 0,45% di antaranya kode Tirta |
| Kerja macOS untuk menampilkan setiap gambar | 1,27% |
| Membaca sensor dan memperbarui tulisan | 0,45% |
| Lain-lain | 0,38% |

Hampir 80% kerjanya berulang di setiap gambar, 30 kali per detik ([MiniCanvas.swift:11]). Menyederhanakan airnya hampir tidak menghemat apa pun. Yang menghemat adalah mengurangi jumlah gambarnya.

**Saran.** Biarkan laju gambar mengikuti airnya: 30 per detik saat arus deras atau angkanya berubah, 20 atau 15 saat tenang. Perkiraan hematnya seperempat pada 20 gambar per detik, dan hampir 40% pada 15. Ini hitungan dari tabel di atas, belum diukur. Kehalusan airnya harus dinilai dengan mata sebelum dipakai.

**Lanjutan, 1 Januari 2027.** Laju gambarnya tetap, tetapi menyusun titiknya diringankan: setiap bentuk ditulis sekaligus, bukan satu titik demi satu titik. Gambarnya sama persis; semua titik di 44.800 gambar contoh dicocokkan dengan kode lama, di kedua arsitektur. Diukur di MacBook Air M4, hanya jendela mininya, empat kali bergantian:

| | Sebelum | Sesudah |
| --- | --- | --- |
| Instruksi untuk menyusun satu gambar, Apple Silicon | 925 ribu | 433 ribu |
| Instruksi untuk menyusun satu gambar, kode Intel | 1,77 juta | 0,86 juta |

- Daya prosesnya turun sekitar 10%, tetapi waktu CPU-nya hampir tidak berubah (0-3%, sebesar selisih antarpengukuran). Sisanya kerja Metal dan macOS untuk menampilkan setiap gambar.
- Kode Intel dihitung lewat Rosetta. Pengaruhnya pada CPU di Mac Intel sungguhan belum diukur.
- **Metal 4 sudah dicoba dan tidak dipakai:** instruksinya naik 14-15%, dayanya 5-8%, dan memorinya 5 MB, tanpa menurunkan CPU.

### <a id="p2"></a>P2. Jendela mini tetap bekerja saat tidak ada yang melihat

Tingkat: **sedang**. Ukuran perbaikan: kecil.

Saat layar mati, animasinya sudah berhenti. Tetapi angka dan tulisannya tetap disusun ulang setiap pembacaan, sehingga Tirta memakai 1,4-1,6%, dua sampai tiga kali lipat keadaan tanpa jendela. Di MacBook, ini terjadi setiap kali layarnya mati tetapi Mac-nya belum tidur.

Penyebabnya, `updateMini()` dipanggil tanpa syarat ([SystemMonitor.swift:347]), sedangkan `publish()` satu baris di bawahnya sudah memeriksa apakah ada yang terlihat.

**Saran.** Lewati pembaruan selama panelnya tertutup, lalu perbarui sekali saat terlihat lagi.

### <a id="p3"></a>P3. Menggeser garis waktu 24 jam hampir menghabiskan jatah waktu satu gambar

Tingkat: **sedang**. Ukuran perbaikan: kecil.

Supaya gerakannya halus, semua pekerjaan untuk satu gambar harus selesai dalam 16,7 milidetik. Satu langkah geser memakai 10,3 milidetik, dan paling lama 13,9, sebelum tangkinya digambar. Di Mac yang lebih lambat, geserannya bisa tersendat.

Setiap langkah menghitung ulang "memori yang terus naik" dari tiga jam catatan ([Replay.swift:148-152]), padahal hasilnya hanya dipakai di judul.

**Saran.** Hitung bagian itu setelah geserannya berhenti.

### <a id="p4"></a>P4. Riwayat dibaca utuh setiap kali dibutuhkan

Tingkat: **sedang**. Ukuran perbaikan: sedang.

Membaca 24 jam (8.527 catatan) butuh 1,7-1,8 detik dan 22 MB tambahan. Tampilannya tidak macet karena ini berjalan di belakang, tetapi pengguna menunggu hampir dua detik di "Membaca riwayat…". Ini terjadi:

- dua kali setiap Tirta dibuka: 24 jam untuk catatan mingguan ([WeekLog.swift:25]) dan 3 jam untuk pengawas memori ([SystemMonitor.swift:247]);
- setiap halaman 24 jam dibuka ([Replay.swift:30]);
- setiap riwayat satu aplikasi dibuka ([AppTrace.swift:71]).

**Saran.**

1. Baca file per jamnya bersamaan. File-file itu tidak saling bergantung.
2. Saat Tirta dibuka, cukup baca catatan sesudah yang terakhir masuk ke ringkasan mingguan.
3. Bedakan baris nama dan baris catatan sebelum diurai. Sekarang setiap baris nama dicoba dulu sebagai catatan, gagal, lalu diurai lagi ([HistoryStore.swift:158], [HistoryStore.swift:164]).

### <a id="p5"></a>P5. Kode gambar baru disusun di Mac pengguna

Tingkat: **rendah**. Ukuran perbaikan: sedang.

Kode gambar (shader) dikirim sebagai teks, lalu disusun saat Tirta pertama kali dibuka setelah dipasang atau diperbarui. Itu menahan thread utama 1,2 detik, tepat saat animasi pembuka seharusnya mulus. Sesudahnya hanya 0,02 detik, karena macOS menyimpan hasilnya.

Akibat lainnya, proses pembantu macOS bernama `MTLCompilerService` (43 MB) ikut hidup selama Tirta menyala.

**Saran.** Susun shader saat build menjadi `.metallib`. Xcode perlu komponen tambahan untuk ini:

```bash
xcodebuild -downloadComponent MetalToolchain
```

**Koreksi, 31 Desember 2026.** Setelah dicoba, saran itu ternyata hampir tidak menolong. Dari 3,2 detik di pembukaan pertama, shader yang sudah jadi masih butuh 2,7 detik, karena sebagian besar waktunya dipakai GPU menerjemahkan kode itu untuk dirinya sendiri. Pembukaan berikutnya sama cepatnya, 0,01 detik, dan tidak membutuhkan proses pembantu di kedua cara.

Yang dikerjakan: shader tetap berupa teks, tetapi disusun di luar thread utama. Animasi pembukanya tidak lagi tertahan, tangkinya muncul begitu siap, dan siapa pun tetap bisa membangun Tirta tanpa komponen tambahan.

### <a id="p6"></a>P6. Tirta menyebut dua angka memori untuk dirinya sendiri

Tingkat: **rendah**. Ukuran perbaikan: kecil.

Di daftar aplikasi, Tirta tertulis sekitar 102 MB. Di baris paling bawah, 59 MB. Dua-duanya benar: yang pertama ikut menghitung proses pembantu dari P5 ([ProcessSampler.swift:71-76]). Tetapi untuk aplikasi yang tugasnya menghitung memori, dua angka yang berbeda mengurangi kepercayaan.

**Saran.** Pakai angka yang sama di kedua tempat, atau selesaikan P5.

### <a id="p7"></a>P7. "Kurangi gerakan" masih menggambar lima kali per detik

Tingkat: **rendah**. Ukuran perbaikan: kecil.

Kalau **Kurangi gerakan** dinyalakan di macOS, airnya sudah diam. Tetapi gambarnya tetap dibuat ulang lima kali per detik ([MetalAnimationView.swift:154]).

**Saran.** Gambar ulang hanya saat angkanya berubah.

### <a id="p8"></a>P8. README belum menyebut biaya jendela mini

Tingkat: **rendah**. Ukuran perbaikan: kecil.

Tabel "Seberapa ringan" di [README](../README.md#seberapa-ringan) hanya memuat dashboard terbuka dan tertutup. Pengguna yang menyalakan jendela mini akan melihat sekitar 5%, bukan 0,5-0,8%. Gambar-gambarnya juga masih dari 0.3.0.

**Saran.** Tambah satu baris di tabel itu, di README Indonesia dan Inggris, lalu perbarui gambarnya.

### Catatan kecil

- Selama ada animasi yang terlihat, thread-nya bangun sekali per detik hanya untuk memeriksa apakah harus berhenti ([MetalAnimationView.swift:114-118]).
- Simpanan ikon ([TankLabels.swift:252]) dan nama aplikasi tidak pernah menyusut selama Tirta menyala. Ukurannya kecil, sekitar 6 KB per ikon.

## Yang sudah baik

Tidak ada pembacaan yang perlu dipercepat:

| Yang dibaca | Biasanya | Terlama | Seberapa sering |
| --- | --- | --- | --- |
| Daftar proses | 7,4 ms | 9,5 ms | tiap 2 detik saat jendela terbuka, selain itu tiap 10 detik |
| Penyimpanan | 9,4 ms | 31,9 ms | tiap 30 detik |
| Aplikasi yang menahan Mac menyala | 1,1 ms | - | tiap 15 detik |
| Jaringan, suhu, GPU, disk, daya | 0,2-0,8 ms | - | setiap pembacaan |
| CPU dan memori | 0,02 ms | - | setiap pembacaan |

**Lanjutan, 1 Januari 2027.** Tabel di atas diukur di iMac Intel. Di MacBook Air M4, tiga pembacaan ternyata masih bisa dihemat:

| Yang dibaca | Sebelum | Sesudah |
| --- | --- | --- |
| Jaringan | 2,2 ms, menanyakan nama 24 antarmuka satu per satu | sekitar 0,4 ms, namanya diambil dari jawaban yang sama |
| Suhu, hanya Apple Silicon | 1,9 ms setiap pembacaan, 24 sensor | tiap 4 detik, kecuali saat merekam sesi |
| Penyimpanan | 8,3 ms tiap 30 detik | tiap 5 menit, atau 30 detik selama dashboard atau panel menu bar terlihat |

Dibandingkan dengan 0.5.2 di latar belakang tanpa jendela, pada waktu yang sama selama empat menit: CPU turun dari 1,03% menjadi 0,85% dari satu core, instruksinya turun 31%, dan daya prosesnya 12%. Di Mac Intel belum diukur.

**Sisanya menu bar.** Di latar belakang, sekitar 0,6% dari satu core terpakai untuk menggambar ulang ikon dan angka di menu bar setiap kali berganti. Dengan menu bar dibekukan, Tirta hanya memakai 0,41%. Diukur di MacBook Air M4, versinya dijalankan bersamaan:

| | Sebelum | Sesudah |
| --- | --- | --- |
| **Ikon saja**: digambar ulang hanya saat tinggi airnya berubah (tiga putaran) | 0,87% | 0,51% |
| **Angkanya lebih jarang berganti**, pilihan baru yang mati secara bawaan (dua putaran) | 0,70% dan 0,96% | 0,55% dan 0,67% |

- Sebagian besar biayanya milik macOS: tombol menu bar polos tanpa SwiftUI pun memakai 0,36% kalau gambarnya berganti tiap 2 detik.
- Menggabungkan ikon dan angka menjadi satu gambar sudah dicoba dan tidak dipakai, karena tidak terbukti lebih hemat.

- Fisika air di tangki hanya butuh 0,014 ms per gambar, dengan 40 gelembung.
- Animasi berhenti total saat jendelanya tidak terlihat, lalu memorinya dilepas setelah satu menit.
- Memorinya tidak bertambah selama diperiksa. Menyala semalaman dengan versi ini belum diuji.

## Mengulang pengukuran

Memori yang dipakai:

```bash
footprint $(pgrep -x Tirta) | grep "Footprint:"
```

Kebocoran memori:

```bash
leaks $(pgrep -x Tirta) | grep "leaks for"
```

Setelah [K6](2-keamanan.md#k6) dikerjakan, perintah ini hanya bekerja pada build Debug. Dua perintah lainnya tetap bisa.

Rekaman lima detik tentang apa yang sedang dikerjakan Tirta:

```bash
sample $(pgrep -x Tirta) 5 -file ~/Desktop/tirta-profil.txt
```

[AppTrace.swift:71]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/History/AppTrace.swift#L71
[HistoryStore.swift:158]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/History/HistoryStore.swift#L158
[HistoryStore.swift:164]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/History/HistoryStore.swift#L164
[MetalAnimationView.swift:114-118]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Views/MetalAnimationView.swift#L114-L118
[MetalAnimationView.swift:154]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Views/MetalAnimationView.swift#L154
[MiniCanvas.swift:11]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Mini/MiniCanvas.swift#L11
[ProcessSampler.swift:71-76]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Metrics/ProcessSampler.swift#L71-L76
[Replay.swift:148-152]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/History/Replay.swift#L148-L152
[Replay.swift:30]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/History/Replay.swift#L30
[SystemMonitor.swift:247]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/SystemMonitor.swift#L247
[SystemMonitor.swift:347]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/SystemMonitor.swift#L347
[TankLabels.swift:252]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Tanks/TankLabels.swift#L252
[WeekLog.swift:25]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Week/WeekLog.swift#L25
