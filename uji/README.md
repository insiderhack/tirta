# Alat uji Tirta

Jalankan dari folder proyek. Yang dibutuhkan hanya Xcode.

```sh
uji/uji.sh               # semua uji, sekitar dua sampai tiga menit
uji/uji.sh klik panah    # hanya yang disebut
uji/banding.sh           # CPU dan memori: kode sekarang dibanding rilis terakhir
uji/gambar.sh            # membuat ulang gambar README
```

## Uji

| Nama | Yang diperiksa |
| --- | --- |
| `catatan` | Riwayat, catatan mingguan, dan rekaman tetap selamat saat jam Mac berubah, berkasnya rusak, atau foldernya tidak bisa ditulis |
| `minggu` | Hitungan halaman Minggu ini |
| `saran` | Kapan Tirta menegur dan kapan diam, judul yang ditahan, dan rekaman sesi |
| `jendela-mini` | Semua susunan jendela mini: muat, pipanya tidak bersilangan, dan airnya tidak ada yang hilang |
| `panah` | Tombol panah dan Esc di setiap halaman |
| `klik` | Klik di setiap hari dan jam, dan keterangan momen yang tidak berkedip |
| `tombol` | Setiap tombol ditemukan lewat susunan aksesibilitasnya, lalu diklik |
| `gerak` | Laju gambar jendela mini, hapus semua catatan, dan urungkan saran |
| `layar-mati` | Pembacaan yang lebih jarang selama layarnya mati. Layar Mac tidak ikut dimatikan |
| `sensor` | Pembacaan yang dijarangkan tetap benar, dan penghitung jaringan tahan terhadap jawaban yang aneh |

- **Layarnya harus menyala dan tidak terkunci.** Jendela ujinya tembus pandang, tetapi sesekali menjadi jendela aktif, jadi ketikan Anda bisa terputus sebentar.
- **Kalau semua "ada tombol …" gagal,** izinkan Terminal di **System Settings → Privacy & Security → Accessibility**, lalu ulangi.
- **Catatan Anda tidak disentuh.** Semua uji memakai data contoh di folder sementara.
- Hasil lengkapnya ada di `uji/.hasil/log/`, dan tidak ikut diunggah.

Menambah uji: buat `uji/kasus/<nama>/main.swift`, lalu tulis namanya di salah satu daftar di awal `uji.sh`. Fungsi `cek`, `tunggu`, dan `selesai` ada di `bantu/`, begitu juga data contohnya.

## Membandingkan CPU

`uji/banding.sh v0.5.0-beta` membandingkan dengan versi tertentu. Kedua versi dibangun, lalu dijalankan tersembunyi pada waktu yang sama, masing-masing dengan salinan riwayat Anda. Angkanya untuk Tirta di latar belakang, tanpa jendela.

Selisih kecil bisa berubah dari satu pengukuran ke pengukuran lain. Ukur lebih lama dengan `DETIK=300 uji/banding.sh`, dan tutup dulu aplikasi yang berat.

## Gambar README

`uji/gambar.sh` memotret Tirta berisi data contoh: tujuh gambar dan `demo.gif`. Hasilnya di `uji/.hasil/gambar/`, supaya bisa dilihat dulu. Kalau sudah cocok, `uji/gambar.sh --pasang` menyalinnya ke `docs/`.

- **Mac Anda tidak ikut terpotret.** Selama memotret, Tirta tidak membaca Mac ini sama sekali.
- **Jalankan setelah pukul 10 pagi.** Sebelum itu, "Hari ini" di halaman Minggu ini masih kosong.
- **Butuh izin merekam layar** untuk Terminal di **System Settings → Privacy & Security → Screen & System Audio Recording**.
