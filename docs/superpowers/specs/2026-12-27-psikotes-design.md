# Latihan Psikotes

**Tujuan.** Peserta SKB Hukum berlatih psikotes calon hakim, lalu membaca hasil dan analisisnya. Admin mengatur batas penilaian, akses, dan kunci tanpa menyentuh kode.

**Isi.** 31 tes, 1.145 soal. Soal Buku I dan III dipakai dengan izin, nama penyusun dan daftar sumber tampil di halaman. Butir asli IST, PAPI Kostick, dan DISC tidak dipakai. Gaya kerja (10 aspek) dan Gaya perilaku (4 dimensi) memakai pernyataan buatan sendiri.

**Pendekatan yang dipilih.** Tabel sendiri (`psikotes_tes`, `psikotes_soal`, `psikotes_hasil`) dan fungsi sendiri, terpisah dari paket Try Out. Menumpang pada tabel Try Out ditolak karena bisa memengaruhi ranking dan riwayat. Penilaian hanya di peramban ditolak karena kunci akan terbuka.

**Aturan.**
- Soal berbayar hanya ada di basis data. Berkas isi tidak masuk repo.
- Soal, deret angka, waktu, kunci, dan penilaian dari server. Peramban hanya menerjemahkan angka menjadi tingkat dan saran (`psikotes-mesin.js`).
- Soal tanpa kunci tidak tampil ke peserta. Tanda "perlu dicek" dan catatannya hanya untuk admin.
- Tes gratis terbuka untuk semua akun, selebihnya mengikuti Full Akses SKB yang sudah ada.
- Tes menggambar tidak diberi skor, tidak dikirim, dan tidak disimpan.
- Setiap hasil diberi keterangan latihan, bukan hasil psikotes resmi.
- Batas rendah, sedang, dan tinggi adalah usulan awal sampai pemilik mengirim kriterianya.

**Berkas.** `psikotes.html`, `psikotes.js`, `psikotes-mesin.js`, `psikotes.css`, `psikotes-admin.js`, `migrations/v3_33_psikotes.sql`, `migrations/v3_33_batal.sql`, `migrations/uji/34_uji_v3_33.sql`.
