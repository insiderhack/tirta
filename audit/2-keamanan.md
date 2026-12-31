# Keamanan dan privasi

[Kembali ke ringkasan](README.md)

Tidak ditemukan celah yang bisa dipakai dari internet, cara bagi akun lain di Mac yang sama untuk membaca catatan Tirta, atau jalan untuk menutup aplikasi tanpa persetujuan. Yang perlu dibenahi adalah **ketahanan catatannya** saat jam Mac berubah, disk penuh, atau filenya rusak, dan beberapa **janji di README** yang belum sepenuhnya ditepati.

Bagian ini diperiksa dua kali. Pemeriksa kedua bekerja terpisah, tanpa diberi tahu hasil yang pertama. Temuan keduanya digabung setelah diuji ulang. Yang belum bisa dibuktikan diberi keterangan.

## Temuan

### <a id="k1"></a>K1. Jam Mac yang sempat salah menghapus catatan lama dan menghentikan yang baru

Tingkat: **tinggi**. Ukuran perbaikan: kecil.

Tirta mengukur jarak waktu, dan menentukan catatan mana yang sudah basi, dengan jam dinding. Kalau jam itu sempat terlalu maju lalu dibetulkan, misalnya setelah memakai Windows di Mac yang sama atau setelah tanggalnya diubah dengan tangan, inilah hasil ujinya:

| Jamnya sempat maju | Yang terhapus | Yang tidak tercatat setelah dibetulkan |
| --- | --- | --- |
| 7 jam | sekitar 7 jam tertua dari riwayat 24 jam | **7 jam berikutnya**: riwayat, catatan mingguan, saran, dan peringatan aplikasi yang terus sibuk. Dalam 9 jam hanya ada 720 catatan, seharusnya sekitar 3.240 |
| 40 hari | **seluruh** riwayat 24 jam dan **seluruh** catatan mingguan | catatan mingguan, **sampai tanggal itu tiba**, meskipun Tirta dibuka ulang |

Tidak ada pesan apa pun. Halaman Minggu ini hanya terlihat seperti minggu yang santai.

Peringatan gawat tetap bekerja, kecuali untuk jenis yang sedang dihitung atau sudah muncul sebelum jamnya dibetulkan. Yang itu ikut tertunda sekitar 7 jam.

Letaknya: [HistoryStore.swift:102], [HistoryStore.swift:189], [WeekBook.swift:75], [WeekBook.swift:114-116], [Alerts.swift:20], dan [SystemMonitor.swift:21].

**Saran.**

1. Ukur jarak waktu dengan `ContinuousClock`, yang tidak ikut berubah. Pembaca jaringan dan disk sudah memakainya ([IOSamplers.swift:34-37]).
2. Kalau waktu terakhir yang tersimpan ternyata di masa depan, berarti jamnya tadi salah. Buang catatan bertanggal itu, lalu lanjutkan dari sekarang.
3. Jangan langsung menghapus yang lama begitu tanggalnya melompat. Tunggu sampai jamnya tetap selama satu jam, supaya jam yang salah sempat dibetulkan dulu.

### <a id="k2"></a>K2. File catatan yang rusak membuat Tirta tertutup sendiri

Tingkat: **sedang**. Ukuran perbaikan: kecil.

| File | Yang tidak diperiksa | Akibatnya |
| --- | --- | --- |
| Catatan mingguan | jumlah jam per hari, harus 24 ([WeekReport.swift:51]) | Tirta tertutup sendiri **setiap kali** dibuka, sampai filenya dihapus dengan tangan |
| Riwayat 24 jam | angka yang mustahil besarnya ([Replay.swift:140], [Replay.swift:154], [Theme.swift:57-59]) | Tirta tertutup sendiri saat halaman 24 jam dibuka |

Kemungkinannya kecil, karena filenya hanya bisa ditulis oleh akun pemiliknya. Tetapi kalau terjadi, pengguna tidak punya cara memperbaikinya dari dalam Tirta.

**Saran.** Periksa isinya setelah dibaca: 24 angka per hari, semuanya wajar dan tidak negatif. Kalau tidak lolos, sisihkan filenya dan mulai yang baru.

### <a id="k3"></a>K3. Catatan hilang diam-diam kalau gagal ditulis

Tingkat: **sedang**. Ukuran perbaikan: kecil.

Catatan yang menunggu dikosongkan **sebelum** penulisannya berhasil ([HistoryStore.swift:112]), dan kegagalannya diabaikan ([HistoryStore.swift:119-127]). Dalam uji dengan folder yang sementara tidak bisa ditulis, 6 dari 18 catatan hilang tanpa pemberitahuan. Menurut kodenya, disk yang penuh berakibat sama, padahal saat itulah riwayatnya paling berguna.

**Saran.** Kosongkan setelah berhasil ditulis, dan simpan paling banyak satu jam catatan yang menunggu.

### <a id="k4"></a>K4. Cek versi ikut mengirim daftar bahasa Mac

Tingkat: **sedang**. Ukuran perbaikan: kecil.

Pengaturan berkata "Data Mac Anda tidak ikut dikirim" ([SettingsView.swift:103]), dan README berkata sama. Isinya memang tidak ada. Tetapi macOS otomatis menambahkan daftar bahasa pengguna ke setiap permintaan (`Accept-Language`), dan Tirta tidak menghapusnya ([Updates.swift:50-53]). Ini terlihat saat permintaannya ditangkap di server uji.

Dua hal lain juga belum disebut: GitHub melihat alamat internet (IP) pengguna, seperti situs mana pun, dan "sekali sehari" menjadi sekali sejam selama pengecekannya gagal ([Updates.swift:36]).

**Saran.** Isi `Accept-Language` dengan nilai tetap, lalu lengkapi kalimatnya: "Yang terlihat oleh GitHub hanya alamat internet Anda, sama seperti saat membuka situsnya."

### <a id="k5"></a>K5. Kepercayaan pada unduhan sepenuhnya bergantung pada akun GitHub

Tingkat: **sedang**. Ukuran perbaikan: sedang.

Tirta belum disahkan Apple (notarisasi), jadi pengguna diajari menekan **Open Anyway**. Siapa pun yang menguasai akun GitHub-nya bisa mengganti zip atau menerbitkan versi palsu, dan setiap Tirta yang terpasang akan mengabarkannya dalam sehari. SHA-256 tidak menolong, karena tertulis di halaman yang sama.

| Perlindungan | Sekarang |
| --- | --- |
| Rilis tidak bisa diubah setelah terbit | menyala sejak 1 Januari 2027, untuk rilis setelah 0.5.0 |
| Aturan untuk cabang `main` | menyala sejak 1 Januari 2027: tidak bisa ditimpa paksa atau dihapus |
| Zip dibuat oleh GitHub, dengan bukti asalnya | tidak, dibuat di Mac pembuatnya |
| Notarisasi Apple | tidak, butuh akun berbayar |
| Pemindaian kunci rahasia | sudah menyala |

**Saran.**

1. Pakai passkey untuk akun GitHub, dan hapus token yang tidak terpakai.
2. Nyalakan **immutable releases** dan aturan yang melarang force push ke `main`.
3. Bangun zip-nya di GitHub Actions dengan *artifact attestation*, supaya siapa pun bisa memeriksa bahwa zip itu berasal dari kode ini.
4. Kalau penggunanya bertambah, pertimbangkan notarisasi. Itu satu-satunya pemeriksaan yang dilakukan macOS sendiri untuk pengguna.

Saat menerima pull request, periksa juga file yang baru ditambahkan. Semua file di folder `Tirta/` otomatis ikut dibangun.

### <a id="k6"></a>K6. Program lain bisa menitipkan kode ke dalam Tirta

Tingkat: **rendah**. Ukuran perbaikan: kecil.

Hardened runtime belum dinyalakan. Dalam uji, sebuah library asing berhasil dimuat ke dalam Tirta. Dampaknya terbatas: program itu harus sudah berjalan di Mac tersebut, dan Tirta tidak punya izin khusus yang bisa dicuri.

**Saran.** Tambahkan `ENABLE_HARDENED_RUNTIME = YES` di [project.pbxproj:156] dan [project.pbxproj:179]. Ini sudah dicoba di salinan terpisah: library asing ditolak, sedangkan sensor, daftar aplikasi, dan gambarnya tetap berjalan. Baru diuji di Mac Intel. Setelah ini, `leaks` tidak bisa lagi dipakai pada versi rilis; `sample` dan `footprint` masih bisa.

### <a id="k7"></a>K7. "Langsung dihapus" belum sepenuhnya benar

Tingkat: **rendah**. Ukuran perbaikan: kecil.

- Kalau riwayat dimatikan tepat saat pembacaan berlangsung, satu catatan bisa tersimpan sesudah penghapusan dan tidak pernah dibersihkan ([SystemMonitor.swift:327-337]). Celahnya hanya beberapa milidetik. Ini dari membaca kode, belum dibuktikan.
- File riwayat yang bertanggal masa depan, akibat K1, baru terhapus sehari setelah tanggal itu lewat ([HistoryStore.swift:138-140]).
- Riwayat hanya dibersihkan selama Tirta berjalan. Setelah Tirta dihapus, riwayat, catatan mingguan, rekaman, dan pengaturannya tetap ada di Mac. README belum menjelaskan cara menghapusnya.

**Saran.** Periksa pilihannya sekali lagi tepat sebelum menyimpan, hapus sisa foldernya saat Tirta dibuka kalau pencatatannya mati, dan tambahkan tombol **Hapus semua catatan** serta bagian "Menghapus Tirta" di README.

### <a id="k8"></a>K8. Dua jawaban macOS yang tidak biasa bisa menutup Tirta

Tingkat: **rendah**. Ukuran perbaikan: kecil.

- macOS boleh menjawab "tidak ada" saat ditanya soal daya, dan Tirta tidak siap menerimanya ([PowerSampler.swift:29-30]). Ini dibaca di setiap pembacaan.
- Program lain bisa mencantumkan nomor proses sembarangan saat menahan Mac tetap menyala. Nomor yang terlalu besar menghentikan Tirta ([AwakeSampler.swift:32-34]). Terbukti pada fungsinya; belum dicoba apakah macOS meneruskan nomor seperti itu.

**Saran.** Pakai `?.takeRetainedValue()` dan `Int32(exactly:)`, lalu lewati kalau kosong.

### <a id="k9"></a>K9. Belum ada jalur pribadi untuk melaporkan celah

Tingkat: **rendah**. Ukuran perbaikan: kecil.

Orang yang menemukan celah hanya bisa menulisnya di Issues, yang terbuka untuk umum.

**Saran.** Nyalakan **Private vulnerability reporting** di GitHub, lalu tambahkan `SECURITY.md` yang pendek.

### <a id="k10"></a>K10. Rekaman sesi ikut masuk Time Machine

Tingkat: **rendah**. Ukuran perbaikan: kecil.

Riwayat dan catatan mingguan sengaja tidak ikut dicadangkan, tetapi rekaman sesi ikut ([Sessions.swift:87-94]). Bisa jadi itu yang diinginkan, karena rekaman memang untuk disimpan. Hanya saja hal ini tidak tertulis di mana pun.

**Saran.** Putuskan salah satu, lalu tulis di Pengaturan dan README.

### <a id="k11"></a>K11. README berkata "Open Anyway" hanya perlu sekali

Tingkat: **rendah**. Ukuran perbaikan: kecil.

Karena belum dinotarisasi, macOS menganggap setiap versi sebagai aplikasi baru, jadi langkah itu kemungkinan besar perlu diulang di setiap pembaruan. Ini kesimpulan dari cara kerja macOS, belum dicoba di Mac yang bersih.

**Saran.** Ubah [README.md:132] menjadi "sekali untuk setiap versi", juga di README Inggris.

### Catatan kecil

- Ukuran jawaban dari GitHub tidak dibatasi ([Updates.swift:54]). Risikonya kecil, karena alamatnya tetap.
- Daftar aplikasi yang sudah diminta menutup diri menyimpan nomor proses, yang bisa dipakai ulang oleh macOS ([AppCloser.swift:10]). Paling buruk, **Tutup Paksa** ditawarkan terlalu cepat.
- Riwayat menyimpan letak aplikasi, bukan hanya namanya. Untuk aplikasi di folder pribadi, letak itu memuat nama akun. Catatannya tidak pernah keluar dari Mac.

## Yang sudah baik

- Satu-satunya hubungan ke internet adalah cek versi: lewat HTTPS, ke satu alamat tetap, tanpa cookie, dan bisa dimatikan. Tidak ada pintu jaringan yang dibuka.
- Tirta tidak pernah mengunduh atau memasang apa pun sendiri. Nomor versi dari GitHub diperiksa dulu, dan tautannya disusun di Mac, jadi jawaban palsu tidak bisa mengarahkan ke situs lain.
- Riwayat, catatan mingguan, dan rekaman hanya bisa dibaca oleh akun pemiliknya.
- Menutup aplikasi selalu bertanya dulu, dan tujuh bagian penting macOS tidak bisa ditutup dari Tirta.
- Sensor hanya dibaca, tidak pernah diubah. Pintasan keyboard memakai cara resmi macOS, jadi Tirta tidak membaca ketikan.
- Tidak ada library luar, dan tidak ada kunci rahasia, jalur folder pribadi, atau alamat surel di riwayat git.
- App Sandbox memang harus mati. Tanpa itu, daftar proses, sensor, dan menutup aplikasi tidak bisa bekerja.

[Alerts.swift:20]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Alerts.swift#L20
[AppCloser.swift:10]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/AppCloser.swift#L10
[AwakeSampler.swift:32-34]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Metrics/AwakeSampler.swift#L32-L34
[HistoryStore.swift:102]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/History/HistoryStore.swift#L102
[HistoryStore.swift:112]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/History/HistoryStore.swift#L112
[HistoryStore.swift:119-127]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/History/HistoryStore.swift#L119-L127
[HistoryStore.swift:138-140]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/History/HistoryStore.swift#L138-L140
[HistoryStore.swift:189]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/History/HistoryStore.swift#L189
[IOSamplers.swift:34-37]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Metrics/IOSamplers.swift#L34-L37
[PowerSampler.swift:29-30]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Metrics/PowerSampler.swift#L29-L30
[README.md:132]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/README.md?plain=1#L132
[Replay.swift:140]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/History/Replay.swift#L140
[Replay.swift:154]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/History/Replay.swift#L154
[Sessions.swift:87-94]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/History/Sessions.swift#L87-L94
[SettingsView.swift:103]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Views/SettingsView.swift#L103
[SystemMonitor.swift:21]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/SystemMonitor.swift#L21
[SystemMonitor.swift:327-337]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/SystemMonitor.swift#L327-L337
[Theme.swift:57-59]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Views/Theme.swift#L57-L59
[Updates.swift:36]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Updates.swift#L36
[Updates.swift:50-53]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Updates.swift#L50-L53
[Updates.swift:54]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Updates.swift#L54
[WeekBook.swift:114-116]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Week/WeekBook.swift#L114-L116
[WeekBook.swift:75]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Week/WeekBook.swift#L75
[WeekReport.swift:51]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Week/WeekReport.swift#L51
[project.pbxproj:156]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta.xcodeproj/project.pbxproj#L156
[project.pbxproj:179]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta.xcodeproj/project.pbxproj#L179
