# UI/UX

[Kembali ke ringkasan](README.md)

Kesan pertamanya kuat: kesimpulan dalam satu kalimat terbaca dalam hitungan detik, dan tidak ada layar kosong yang membingungkan. Yang masih kurang adalah jalan bagi orang yang **tidak memakai tetikus**, **tidak bisa mengandalkan warna**, atau **memakai layar kecil**.

Patokannya WCAG 2.2 tingkat AA untuk aksesibilitas, dan 10 heuristik Nielsen untuk kemudahan pakai.

## Temuan

### <a id="u1"></a>U1. Fitur utama tidak bisa dijalankan dengan keyboard

Tingkat: **tinggi**. Ukuran perbaikan: sedang. Dasar: WCAG 2.1.1, Nielsen 7.

| Yang tidak bisa | Letak | Jalan satu-satunya |
| --- | --- | --- |
| Menggeser garis waktu 24 jam | [Timeline.swift:98] | geser dengan tetikus |
| Memilih hari di Minggu ini | [WeekPage.swift:86] | klik |
| Melompat ke satu waktu dari riwayat aplikasi | [AppTrace.swift:112] | klik |
| Melihat kesehatan baterai | [DashboardView.swift:145] | klik |
| Membuka dashboard dari jendela mini | [MiniPanel.swift:94] | klik dua kali |

Selain pintasan bawaan macOS dan pintasan untuk memanggil dashboard, hanya ada empat: Batal dan Simpan di kartu mingguan, Simpan di nama rekaman, dan Esc untuk kembali ([Header.swift:204]). Pindah halaman pun harus dengan tetikus.

**Saran.** Tambah menu **Tampilan** berisi ⌘1, ⌘2, dan ⌘3 untuk tiga halaman, spasi untuk memutar, dan panah kiri-kanan untuk menggeser lima menit. Menaruhnya di menu membuat pintasannya sekaligus terlihat dan mudah dihafal. Hari dan papan baterai cukup dijadikan tombol sungguhan.

### <a id="u2"></a>U2. Esc tidak membatalkan dialog dalam bahasa Indonesia

Tingkat: **sedang**. Ukuran perbaikan: kecil. Dasar: Nielsen 3 dan 4.

macOS memasangkan Esc hanya dengan tombol bertulisan "Cancel", bukan "Batal". Ini hasil ujinya:

| Dialog | Return | Esc |
| --- | --- | --- |
| "Tutup Xcode?" | menutup aplikasinya | tidak terjadi apa-apa |
| "Hapus rekaman?" | tidak terjadi apa-apa | tidak terjadi apa-apa |
| Yang sama dalam bahasa Inggris | sama seperti di atas | membatalkan |

Esc adalah jalan keluar yang ditekan orang tanpa berpikir. Di dialog yang menutup aplikasi lain, jalan keluar itu harus selalu ada.

**Saran.** Tambahkan `.keyEquivalent = "\u{1b}"` pada tombol Batal di [AppCloser.swift:34] dan [Header.swift:289]. Sudah dicoba di program terpisah, dan Esc langsung bekerja.

### <a id="u3"></a>U3. Halaman 24 jam bicara tentang masa lalu seolah-olah sekarang

Tingkat: **sedang**. Ukuran perbaikan: kecil. Dasar: Nielsen 1 dan 2.

[Gambar di README](../docs/replay.png) menunjukkannya: judulnya "Mac Anda **sedang** sibuk", padahal yang tampil adalah keadaan kemarin pukul 21.13. Waktunya memang tertulis, tetapi dengan huruf kecil di bawah judul yang besar. Orang yang hanya membaca judul akan salah paham.

Judulnya memakai kalimat yang sama untuk sekarang dan masa lalu ([DashboardView.swift:17], [Verdict.swift:59]).

**Saran.** Beri kalimat sendiri untuk masa lalu, misalnya "Kemarin 21.13, Mac Anda sibuk". Waktunya naik ke judul, jadi tidak perlu ditulis dua kali.

### <a id="u4"></a>U4. Tanpa warna, lapisan yang disorot menyatu dengan yang lain

Tingkat: **sedang**. Ukuran perbaikan: kecil. Dasar: WCAG 1.4.1.

Kiri berwarna, kanan hanya terang-gelapnya:

![Tangki CPU dan memori di mode terang. Tanpa warna, batas lapisan jingga dan biru hampir hilang](gambar/tanpa-warna-terang.png)

![Tangki yang sama di mode gelap](gambar/tanpa-warna-gelap.png)

Jingga dan biru utama hampir sama terangnya: selisihnya hanya 1,43 banding 1 di mode terang dan 1,03 di mode gelap. Lapisan lain dipisahkan garis tipis, tetapi di samping lapisan yang disorot garis itu sengaja dihilangkan ([TankShader.swift:271-274]). Batas yang paling penting justru yang paling sulit dilihat.

Warnanya sudah diuji untuk buta warna yang umum. Yang belum tertolong adalah yang tidak melihat warna sama sekali, layar dengan filter hitam putih, dan hasil cetak.

**Saran.** Gambar garis pemisah yang sama di samping lapisan yang disorot.

### <a id="u5"></a>U5. Tulisan jingga kurang kontras di mode terang

Tingkat: **sedang**. Ukuran perbaikan: kecil. Dasar: WCAG 1.4.3.

Tulisan kecil butuh kontras 4,5 banding 1. Warna `inkHeat` di mode terang belum sampai:

| Latar | Sekarang `C2480C` | Usulan `AD3F09` |
| --- | --- | --- |
| Permukaan | 4,38 | 5,30 |
| Kaca | 3,84 | 4,65 |
| Arus terang | 3,78 | 4,58 |
| Bagian teduh | 4,75 | 5,75 |

Warna ini dipakai untuk pesan gagal menyimpan ([WeekCard.swift:113]), segitiga peringatan ([WeekPage.swift:59]), dan suhu yang panas ([MiniPanel.swift:119], [MenuBarView.swift:83]). Semuanya justru hal yang perlu diperhatikan.

**Saran.** Ganti satu nilai di [Theme.swift:47]. Semua tulisan lain sudah lolos di kedua mode.

### <a id="u6"></a>U6. VoiceOver melewatkan beberapa hal penting

Tingkat: **sedang**. Ukuran perbaikan: kecil. Dasar: WCAG 1.1.1, 1.3.1, dan 4.1.3.

Ini dibaca langsung dari susunan aksesibilitas aplikasinya:

| Yang terbaca | Yang seharusnya | Letak |
| --- | --- | --- |
| "Globe" dan "internaldrive" di samping Jaringan dan Disk | tidak dibaca, atau dalam bahasa Indonesia | [FlowPanels.swift:163] |
| "Rabu, sibuk 6 jam 30 menit" untuk hari dengan tanda peringatan | tanda peringatannya ikut disebut | [WeekPage.swift:58-60] |
| "Sibuk 47 menit per jam:", lalu tidak ada apa-apa | jam mana saja yang sibuk | [WeekPage.swift:278] |
| Isi jendela mini, tanpa tindakan | "Buka dashboard" bisa dipilih | [MiniPanel.swift:103-104] |

Dua hal lagi: tidak ada bagian yang ditandai sebagai judul, jadi pengguna VoiceOver tidak bisa melompat antarbagian. Dan saat keadaan menjadi gawat, misalnya memori hampir habis, perubahannya tidak diumumkan.

**Saran.** Semuanya perbaikan satu sampai tiga baris: `accessibilityHidden`, `accessibilityLabel`, `accessibilityAddTraits(.isHeader)`, `accessibilityAction`, dan satu pengumuman untuk keadaan gawat.

### <a id="u7"></a>U7. Sebagian angka hanya muncul saat ditunjuk tetikus

Tingkat: **sedang**. Ukuran perbaikan: sedang. Dasar: Nielsen 6.

Angka di setiap titik grafik ([FlowPanels.swift:172-181]), jam sibuk per jam ([WeekPage.swift:274-276]), dan nama momen di garis waktu ([Timeline.swift:133-147]) baru terlihat kalau penunjuknya tepat di atasnya. Tidak ada petunjuk bahwa bagian itu bisa ditunjuk, dan tidak ada jalan lain untuk melihatnya.

**Saran.** Klik menahan keterangannya tetap tampil, dan panah kiri-kanan menggesernya. Ini sejalan dengan U1.

### <a id="u8"></a>U8. Beberapa petunjuk berakhir di jalan buntu

Tingkat: **sedang**. Ukuran perbaikan: kecil. Dasar: Nielsen 3 dan 9.

- **Kejadian penting** di Minggu ini tidak bisa diklik ([WeekPage.swift:211-218]). Untuk kejadian hari ini dan kemarin, halaman 24 jam sebenarnya bisa langsung dibuka di waktu itu.
- **"dan 3 kejadian sebelumnya"** ([WeekPage.swift:220]) memberi tahu ada yang lain, tetapi tidak bisa dibuka.
- Kalau riwayat dimatikan, halaman 24 jam hanya berkata "sedang dimatikan di Pengaturan" ([Timeline.swift:28]). Halaman Minggu ini sudah lebih baik: ada tombol **Nyalakan** ([Header.swift:73]).

**Saran.** Jadikan kejadian dan sisanya bisa diklik, dan pakai tombol **Nyalakan** yang sama di kedua halaman.

### <a id="u9"></a>U9. Dashboard tidak muat di layar kecil

Tingkat: **sedang**. Ukuran perbaikan: sedang. Dasar: WCAG 1.4.10.

Ukuran terkecil jendelanya 1040 x 828 titik. Layar 1280 x 800, yaitu pilihan "teks lebih besar" di sebagian MacBook 13 inci, hanya menyisakan 776 titik di bawah menu bar, dan lebih sedikit lagi kalau Dock tampil. Bagian bawah dashboard terpotong. Yang memilih ukuran layar itu biasanya justru orang yang butuh tulisan lebih besar.

**Saran.** Kalau tingginya kurang, sembunyikan kalimat bantuan di dasar dan pendekkan tangkinya, supaya muat mulai 700 titik ([DashboardView.swift:37]).

### <a id="u10"></a>U10. "Jangan ingatkan" tidak bisa langsung dibatalkan

Tingkat: **rendah**. Ukuran perbaikan: kecil. Dasar: Nielsen 3.

Sekali terklik, saran itu hilang untuk seterusnya ([Header.swift:131]). Mengembalikannya harus lewat Pengaturan, dan itu menyalakan semua saran sekaligus ([SettingsView.swift:187]).

**Saran.** Setelah diklik, ganti sarannya dengan "Tidak akan diingatkan lagi. **Urungkan**" selama beberapa detik.

### <a id="u11"></a>U11. Banyak tulisan dan sasaran klik yang kecil

Tingkat: **rendah**. Ukuran perbaikan: sedang. Dasar: WCAG 2.5.8.

Ada 20 tempat yang memakai tulisan 11 titik, dan 13 tempat di bawah itu, sampai 8,5 titik. Tautan versi dan pembuat tingginya 14 titik, dan tanda momen di garis waktu 17 x 17, di bawah anjuran 24 x 24. Tirta juga tidak punya pilihan ukuran tulisan.

**Saran.** Naikkan yang di bawah 11 titik, perluas daerah kliknya tanpa mengubah gambarnya, lalu pertimbangkan pilihan "Tulisan besar" di Pengaturan bersama U9.

### <a id="u12"></a>U12. Beberapa warna air samar di mode terang

Tingkat: **rendah**. Ukuran perbaikan: sedang. Dasar: WCAG 1.4.11.

Bentuk yang bermakna sebaiknya berkontras 3 banding 1 dengan latarnya. Di mode terang, jingga 2,2-2,5 dan toska 2,0-2,2. Biru utama lolos. Semua tinggi air juga ditulis sebagai angka, jadi tidak ada keterangan yang hilang. Itu sebabnya tingkatnya rendah.

**Saran.** Ikuti pilihan **Tingkatkan kontras** di macOS: warna lebih tua dan garis tepi tangki lebih tegas hanya untuk yang memintanya, sehingga tampilan biasa tidak berubah.

## Yang sudah baik

- Kesimpulan tampil sebagai satu kalimat, lalu buktinya. Tidak perlu menafsirkan angka sendiri.
- Keadaan kosong dijelaskan dengan jelas, termasuk kapan catatan mingguan akan penuh.
- Menutup aplikasi selalu bertanya dulu, dan tutup paksa baru ditawarkan setelah cara biasa gagal.
- Semua pilihan di Pengaturan punya nama yang terbaca VoiceOver.
- Garis waktu 24 jam bisa digeser dengan VoiceOver, dan halaman yang sedang dibuka disebut.
- **Kurangi gerakan** dipatuhi di 12 tempat, dan **Kurangi transparansi** di kaca buram.
- Semua susunan jendela mini (126 kemungkinan) muat, dan airnya selalu mengalir dari hulu ke hilir.
- Kedua bahasa ditulis berdampingan di kode, jadi tidak ada kalimat yang lupa diterjemahkan.

[AppCloser.swift:34]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/AppCloser.swift#L34
[AppTrace.swift:112]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/History/AppTrace.swift#L112
[DashboardView.swift:145]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Views/DashboardView.swift#L145
[DashboardView.swift:17]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Views/DashboardView.swift#L17
[DashboardView.swift:37]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Views/DashboardView.swift#L37
[FlowPanels.swift:163]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Flow/FlowPanels.swift#L163
[FlowPanels.swift:172-181]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Flow/FlowPanels.swift#L172-L181
[Header.swift:131]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Views/Header.swift#L131
[Header.swift:204]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Views/Header.swift#L204
[Header.swift:289]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Views/Header.swift#L289
[Header.swift:73]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Views/Header.swift#L73
[MenuBarView.swift:83]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Views/MenuBarView.swift#L83
[MiniPanel.swift:103-104]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Views/MiniPanel.swift#L103-L104
[MiniPanel.swift:119]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Views/MiniPanel.swift#L119
[MiniPanel.swift:94]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Views/MiniPanel.swift#L94
[SettingsView.swift:187]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Views/SettingsView.swift#L187
[TankShader.swift:271-274]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Tanks/TankShader.swift#L271-L274
[Theme.swift:47]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Views/Theme.swift#L47
[Timeline.swift:133-147]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/History/Timeline.swift#L133-L147
[Timeline.swift:28]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/History/Timeline.swift#L28
[Timeline.swift:98]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/History/Timeline.swift#L98
[Verdict.swift:59]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Tanks/Verdict.swift#L59
[WeekCard.swift:113]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Week/WeekCard.swift#L113
[WeekPage.swift:211-218]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Week/WeekPage.swift#L211-L218
[WeekPage.swift:220]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Week/WeekPage.swift#L220
[WeekPage.swift:274-276]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Week/WeekPage.swift#L274-L276
[WeekPage.swift:278]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Week/WeekPage.swift#L278
[WeekPage.swift:58-60]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Week/WeekPage.swift#L58-L60
[WeekPage.swift:59]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Week/WeekPage.swift#L59
[WeekPage.swift:86]: https://github.com/insiderhack/tirta/blob/d61926bfd887f36d3c38066463cf492d638b3a41/Tirta/Week/WeekPage.swift#L86
