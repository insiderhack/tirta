# Rencana perbaikan

[Kembali ke ringkasan](README.md)

Urutannya menurut manfaat dibanding usahanya. Tandai kotaknya setelah selesai.

## Tahap 1: versi berikutnya

Semuanya kecil, dan tidak ada yang mengubah tampilan sehari-hari.

Dikerjakan 31 Desember 2026 dan diterbitkan sebagai 0.3.5 beta. Dua butir belum dicentang karena syaratnya belum teruji seluruhnya:

- **K6** sudah menyala dan sensornya terbaca di Mac Intel, tetapi belum dicoba di Apple Silicon.
- **P2** sudah setara saat jendelanya tertutup jendela lain: 1,89%, dibanding 1,83% tanpa jendela (versi uji yang belum dioptimalkan). Keadaan layar mati belum sempat diukur.

- [x] **[K1](2-keamanan.md#k1)** Catatan tahan terhadap jam yang berubah. *Selesai kalau* setelah jamnya mundur 7 jam, catatan berikutnya muncul dalam 20 detik, dan jam yang sempat maju 40 hari tidak menghapus apa pun.
- [x] **[K2](2-keamanan.md#k2)** File yang rusak disisihkan. *Selesai kalau* Tirta tetap terbuka dengan file yang sengaja dirusak.
- [x] **[K3](2-keamanan.md#k3)** Catatan yang gagal ditulis dicoba lagi. *Selesai kalau* tidak ada yang hilang setelah foldernya bisa ditulis lagi.
- [x] **[K8](2-keamanan.md#k8)** Jawaban macOS yang kosong atau aneh dilewati.
- [x] **[K4](2-keamanan.md#k4)** Daftar bahasa tidak ikut terkirim. *Selesai kalau* server uji hanya melihat nilai yang tetap.
- [ ] **[K6](2-keamanan.md#k6)** Hardened runtime menyala. *Selesai kalau* `codesign -dv` menunjukkan `runtime`, dan sensornya tetap terbaca di Mac Intel maupun Apple Silicon.
- [ ] **[P2](1-performa.md#p2)** Jendela mini istirahat saat tidak terlihat. *Selesai kalau* dengan layar mati, CPU Tirta sama dengan keadaan tanpa jendela.
- [x] **[U2](3-ui-ux.md#u2)** Esc membatalkan dialog dalam bahasa Indonesia.
- [x] **[U3](3-ui-ux.md#u3)** Judul halaman 24 jam menyebut waktunya.
- [x] **[U4](3-ui-ux.md#u4)** Garis pemisah di samping lapisan yang disorot.
- [x] **[U5](3-ui-ux.md#u5)** Warna tulisan jingga yang lebih tua di mode terang.

## Tahap 2: yang paling terasa bagi pengguna

Lima butir pertama dikerjakan 31 Desember 2026 dan diterbitkan sebagai 0.4.0 beta. Kecepatannya diukur dengan riwayat 24 jam yang sama (8.529 catatan), kode lama dan baru bergantian, tiga kali, dan isi yang terbaca sama persis:

| | Sebelum | Sesudah |
| --- | --- | --- |
| Satu langkah geser, nilai tengah | 8,7 milidetik | 0,02 milidetik |
| Satu langkah geser, paling lama | 10,6 milidetik | 0,18 milidetik |
| Membaca 24 jam | 1,2 detik | 0,25 detik |

- [x] **[U1](3-ui-ux.md#u1)** dan **[U7](3-ui-ux.md#u7)** Semua fitur bisa dijalankan dengan keyboard, dan keterangan grafik tidak hanya muncul saat ditunjuk.
- [x] **[U6](3-ui-ux.md#u6)** VoiceOver menyebut hal yang selama ini terlewat. Diperiksa dari susunan dan tindakan aksesibilitasnya, belum didengarkan dengan VoiceOver sungguhan.
- [x] **[U8](3-ui-ux.md#u8)** Kejadian mingguan bisa diklik.
- [x] **[P3](1-performa.md#p3)** Geseran garis waktu lebih ringan. *Selesai kalau* satu langkah di bawah 3 milidetik.
- [x] **[P4](1-performa.md#p4)** Riwayat terbuka lebih cepat. *Selesai kalau* 24 jam terbaca di bawah setengah detik.
- [ ] **[P1](1-performa.md#p1)** Laju gambar jendela mini mengikuti arusnya. Perlu dinilai dengan mata.
- [ ] **[K7](2-keamanan.md#k7)** Penghapusan yang tuntas, dan cara menghapus Tirta.

## Tahap 3: penyempurnaan

- [ ] **[U9](3-ui-ux.md#u9)** dan **[U11](3-ui-ux.md#u11)** Muat di layar kecil, dengan tulisan yang bisa diperbesar.
- [ ] **[P5](1-performa.md#p5)** dan **[P6](1-performa.md#p6)** Shader disusun saat build. Angka memorinya ikut beres.
- [ ] **[U10](3-ui-ux.md#u10)** "Jangan ingatkan" bisa diurungkan.
- [ ] **[U12](3-ui-ux.md#u12)** Mengikuti **Tingkatkan kontras** di macOS.
- [ ] **[P7](1-performa.md#p7)** "Kurangi gerakan" benar-benar diam.

## Tanpa mengubah aplikasi

- [ ] **[K5](2-keamanan.md#k5)** Passkey, immutable releases, dan aturan cabang di GitHub.
- [ ] **[K9](2-keamanan.md#k9)** `SECURITY.md` dan jalur lapor pribadi.
- [ ] **[K11](2-keamanan.md#k11)** dan **[P8](1-performa.md#p8)** README: "sekali untuk setiap versi", biaya jendela mini, dan gambar terbaru.

## Yang perlu diputuskan dulu

1. **Rekaman sesi di Time Machine ([K10](2-keamanan.md#k10)).** Tetap ikut dicadangkan, atau disamakan dengan riwayat?
2. **Kehalusan jendela mini ([P1](1-performa.md#p1)).** Seberapa rendah laju gambarnya sampai airnya mulai terasa patah-patah? Ini hanya bisa dijawab dengan melihatnya.
3. **Notarisasi ([K5](2-keamanan.md#k5)).** Butuh akun Apple Developer berbayar. Manfaatnya baru terasa kalau penggunanya bertambah.
