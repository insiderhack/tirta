# Audit Tirta 0.3.4

Diperiksa 31 Desember 2026, pada versi yang diterbitkan sebagai 0.3.4 beta (commit [d61926b](https://github.com/insiderhack/tirta/commit/d61926bfd887f36d3c38066463cf492d638b3a41)).

<picture>
<source media="(prefers-color-scheme: dark)" srcset="gambar/ringkasan-gelap.svg">
<img src="gambar/ringkasan.svg" width="720" alt="Tiga tangki air. Performa: 4 sedang, 4 rendah. Keamanan: 1 tinggi, 4 sedang, 6 rendah. UI/UX: 1 tinggi, 8 sedang, 3 rendah.">
</picture>

Tinggi airnya adalah jumlah temuan. Tujuannya: ketiga tangki ini kosong.

## Kesimpulan

**Tirta sehat untuk dipakai sehari-hari.** Tidak ada laporan berhenti mendadak, tidak ada kebocoran memori, dan tidak ditemukan celah yang bisa dipakai dari internet. Dari 31 hal yang bisa diperbaiki, dua bertingkat tinggi.

Lima yang paling berpengaruh:

1. **Jam Mac yang sempat salah menghapus catatan lama**, lalu menghentikan pencatatan berjam-jam tanpa pesan ([K1](2-keamanan.md#k1)).
2. **Fitur utama tidak bisa dijalankan tanpa tetikus**, termasuk garis waktu 24 jam dan memilih hari ([U1](3-ui-ux.md#u1)).
3. **Jendela mini adalah pemakai CPU terbesar sepanjang hari**, dan tetap bekerja saat layarnya mati ([P1](1-performa.md#p1), [P2](1-performa.md#p2)).
4. **Halaman 24 jam berkata "sedang sibuk" untuk keadaan kemarin**, dan **Esc tidak membatalkan dialog** dalam bahasa Indonesia ([U3](3-ui-ux.md#u3), [U2](3-ui-ux.md#u2)).
5. **Cek versi ikut mengirim daftar bahasa Mac**, padahal Pengaturan berkata tidak ada data yang dikirim ([K4](2-keamanan.md#k4)).

Kabar baiknya, semua perbaikan di tahap pertama kecil, dan sudah dikerjakan di 0.3.5 beta. Urutannya ada di [Rencana perbaikan](4-rencana.md).

**Keadaan sekarang.** Per 31 Desember 2026, 26 dari 31 temuan sudah beres. Empat sudah dikerjakan sebagian atau menunggu pemeriksaan (P1, P2, K6, K9), dan satu menunggu pengaturan di GitHub (K5).

## Isi

| Dokumen | Isinya |
| --- | --- |
| [Performa](1-performa.md) | Hasil pengukuran, yang masih boros, dan cara mengulang pengukurannya |
| [Keamanan dan privasi](2-keamanan.md) | Ketahanan catatan, privasi, dan cara Tirta dibagikan |
| [UI/UX](3-ui-ux.md) | Kemudahan pakai dan aksesibilitas |
| [Rencana perbaikan](4-rencana.md) | Urutan pengerjaan dengan kotak centang |

## Semua temuan

| | Temuan | Tingkat | Ukuran |
| --- | --- | --- | --- |
| [K1](2-keamanan.md#k1) | Jam Mac yang sempat salah menghapus catatan lama dan menghentikan yang baru | **tinggi** | kecil |
| [U1](3-ui-ux.md#u1) | Fitur utama tidak bisa dijalankan dengan keyboard | **tinggi** | sedang |
| [P1](1-performa.md#p1) | Jendela mini adalah pemakai terbesar sepanjang hari | sedang | sedang |
| [P2](1-performa.md#p2) | Jendela mini tetap bekerja saat tidak ada yang melihat | sedang | kecil |
| [P3](1-performa.md#p3) | Menggeser garis waktu 24 jam hampir menghabiskan jatah waktu satu gambar | sedang | kecil |
| [P4](1-performa.md#p4) | Riwayat dibaca utuh setiap kali dibutuhkan | sedang | sedang |
| [K2](2-keamanan.md#k2) | File catatan yang rusak membuat Tirta tertutup sendiri | sedang | kecil |
| [K3](2-keamanan.md#k3) | Catatan hilang diam-diam kalau gagal ditulis | sedang | kecil |
| [K4](2-keamanan.md#k4) | Cek versi ikut mengirim daftar bahasa Mac | sedang | kecil |
| [K5](2-keamanan.md#k5) | Kepercayaan pada unduhan sepenuhnya bergantung pada akun GitHub | sedang | sedang |
| [U2](3-ui-ux.md#u2) | Esc tidak membatalkan dialog dalam bahasa Indonesia | sedang | kecil |
| [U3](3-ui-ux.md#u3) | Halaman 24 jam bicara tentang masa lalu seolah-olah sekarang | sedang | kecil |
| [U4](3-ui-ux.md#u4) | Tanpa warna, lapisan yang disorot menyatu dengan yang lain | sedang | kecil |
| [U5](3-ui-ux.md#u5) | Tulisan jingga kurang kontras di mode terang | sedang | kecil |
| [U6](3-ui-ux.md#u6) | VoiceOver melewatkan beberapa hal penting | sedang | kecil |
| [U7](3-ui-ux.md#u7) | Sebagian angka hanya muncul saat ditunjuk tetikus | sedang | sedang |
| [U8](3-ui-ux.md#u8) | Beberapa petunjuk berakhir di jalan buntu | sedang | kecil |
| [U9](3-ui-ux.md#u9) | Dashboard tidak muat di layar kecil | sedang | sedang |
| [P5](1-performa.md#p5) | Kode gambar baru disusun di Mac pengguna | rendah | sedang |
| [P6](1-performa.md#p6) | Tirta menyebut dua angka memori untuk dirinya sendiri | rendah | kecil |
| [P7](1-performa.md#p7) | "Kurangi gerakan" masih menggambar lima kali per detik | rendah | kecil |
| [P8](1-performa.md#p8) | README belum menyebut biaya jendela mini | rendah | kecil |
| [K6](2-keamanan.md#k6) | Program lain bisa menitipkan kode ke dalam Tirta | rendah | kecil |
| [K7](2-keamanan.md#k7) | "Langsung dihapus" belum sepenuhnya benar | rendah | kecil |
| [K8](2-keamanan.md#k8) | Dua jawaban macOS yang tidak biasa bisa menutup Tirta | rendah | kecil |
| [K9](2-keamanan.md#k9) | Belum ada jalur pribadi untuk melaporkan celah | rendah | kecil |
| [K10](2-keamanan.md#k10) | Rekaman sesi ikut masuk Time Machine | rendah | kecil |
| [K11](2-keamanan.md#k11) | README berkata "Open Anyway" hanya perlu sekali | rendah | kecil |
| [U10](3-ui-ux.md#u10) | "Jangan ingatkan" tidak bisa langsung dibatalkan | rendah | kecil |
| [U11](3-ui-ux.md#u11) | Banyak tulisan dan sasaran klik yang kecil | rendah | sedang |
| [U12](3-ui-ux.md#u12) | Beberapa warna air samar di mode terang | rendah | sedang |

**Tingkat.** *Tinggi*: data bisa hilang, atau sebagian orang tidak bisa memakai fitur utama. *Sedang*: terasa oleh pengguna, atau melemahkan perlindungan. *Rendah*: perapian.

**Ukuran.** *Kecil*: beberapa baris di satu atau dua file. *Sedang*: beberapa file, atau hasilnya harus dinilai di layar.

## Cara memeriksa

- **Aplikasi yang sedang berjalan** diukur tanpa diubah: CPU, memori, kebocoran, dan seberapa sering ia bangun, saat layar menyala dan saat mati.
- **Catatan 24 jam milik Tirta** dipakai untuk melihat pemakaian yang sebenarnya, bukan hanya saat diuji.
- **Program uji terpisah** memakai kode Tirta yang asli dengan data contoh: jam yang salah, file yang rusak, folder yang tidak bisa ditulis, dan nilai yang mustahil.
- **Permintaan ke internet** ditangkap di server uji untuk melihat apa saja yang benar-benar terkirim.
- **Susunan aksesibilitas** dibaca dari dalam aplikasinya, dan kontras setiap warna dihitung di semua latar.
- **Kode sumbernya** (69 file, 10.606 baris), pengaturan GitHub, dan setiap janji di README dicocokkan satu per satu.

Diukur di iMac Intel Core i5-10500T (12 thread) dengan macOS 15. Nomor baris merujuk ke commit di atas, jadi tetap cocok walaupun kodenya berubah.

## Yang belum diuji

- **Mac Apple Silicon dengan 0.3.x**, terutama sensor dan hardened runtime.
- **Menyala semalaman dengan 0.3.4.** Kebocoran kecil di 0.3.3 baru terlihat setelah 7 jam, sedangkan versi ini baru diperiksa sampai 1 jam 28 menit.
- **Hemat CPU jendela mini** pada laju gambar yang lebih rendah. Layarnya sudah terkunci saat bagian ini akan diuji.
- **Urutan Tab dan lingkaran fokusnya**, serta VoiceOver dengan suara. Yang dibaca baru susunannya.
- **Orang lain yang memakainya.** Semua penilaian UI/UX berasal dari pemeriksaan, bukan dari pengamatan pengguna.

## Batasan

Kode Tirta ditulis dengan bantuan AI (Claude), dan AI yang sama mengerjakan audit ini. Bagian keamanan diperiksa ulang oleh pemeriksa AI terpisah tanpa diberi tahu hasil yang pertama. Ini tidak menggantikan audit oleh ahli keamanan.
