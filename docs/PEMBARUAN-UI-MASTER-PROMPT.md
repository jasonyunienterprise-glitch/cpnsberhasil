# Pembaruan UI/UX sesuai Master Prompt & Preview

Branch kerja: `admin-mudah`. Belum dipublikasikan ke produksi.
Cache aset naik ke `?v=53`. Migrasi baru: `migrations/v3_23_konten_paket.sql`. Migrasi ini hanya menambah, dan dijalankan oleh pemilik di Supabase SQL Editor.

Urutan acuan, sesuai §1 master prompt:
1. aturan bisnis, data, dan hak akses yang sudah berjalan;
2. keputusan pemilik di master prompt;
3. Preview, untuk visual saja.

Data contoh, pemilih demo, "Catatan UX", dan "Sebelum & sesudah" dari Preview **tidak** ikut dibawa ke produksi.

## 1. Matriks perubahan (lama → baru)

| Area | Sebelum | Sesudah | Sumber data | Cara uji |
|---|---|---|---|---|
| Token visual (§3) | Font Google, navy/hijau lama | Plus Jakarta Sans di-*host* sendiri (`vendor/plus-jakarta-sans`, lisensi OFL). Warna SKD #123E91/#F6F8FC/#102545, SKB #0A503C/#F8FAF7/#10362D, admin #F5F7FC/#102447 | — | Screenshot terang/gelap |
| Sidebar peserta | Grup "Akun" | Garis pemisah. "Profil & privasi". Urutan Dashboard, Materi, Try Out, Riwayat, Ranking, lalu Paket & Pembelian, Profil & privasi | — | Screenshot |
| Katalog Try Out (§4) | Banner navy, grup "Bisa/Belum bisa dikerjakan" | Panel tab, urutan, cari, topik, dan filter. Grup prioritas: Lanjutkan → Siap → topik/status. Satu ID tampil sekali. Dialog jadwal (WIB) dan filter (lembar bawah di HP). Parameter URL lama dipetakan ke yang baru | `daftar_tryout` (urutan server = urutan admin) | `kat-prio.js` 40/40 |
| Paket & Pembelian (§6) | Kartu lama, teks di kode | "Paket saya" di atas (hanya bila ada) dengan tombol "Buka Try Out". "Bandingkan paket" dan "Punya Voucher?" di dekat judul. Tiga kartu berwarna (SKD navy, SKB hijau, Komplit ungu) dengan baris harga, masa aktif, dan tombol yang sejajar. "Lihat rincian" → ketentuan → checkout. Beli per Try Out dibuat ringkas dengan "Pilih Try Out". Produk yang sudah dimiliki tidak bisa dibeli ulang | `daftar_harga`, `konten_paket_publik` (v3.23, cadangan = teks lama), `akses_saya`, `daftar_tryout`, `tukar_voucher` | `pp.js` 41/41 |
| Checkout | WhatsApp admin (Midtrans belum aktif) | Tetap sama. Nama yang tampil = nama publik produk | — | `pp.js` |
| Admin → Harga Paket (§6) | Satu halaman harga | Sub-tab "Deskripsi & fasilitas" (editor baru) dan "Harga & promo" (kontrol lama utuh) | v3.23 `admin_konten_paket` dkk. | `kp.js` 50/50, SQL 701–708 |
| Kerangka admin (§8) | Daftar tombol di kiri, menu peserta di atas | Menu gelap 5 grup/13 menu. Breadcrumb. "Cari apa saja…" (Ctrl/⌘+K). Tombol "Peserta". Tema. Menu geser di HP. Navigasi peserta disembunyikan. `?tab=`, `?sub=harga`, dan `?live=1` tetap berlaku | — | `adm.js` 32/32 |
| Pengguna > 200 | Hanya 200 terbaru | Halaman per 200 dengan total. Tanpa migrasi, kembali ke 200 terbaru | v3.23 `admin_pengguna_hal` (hanya membaca) | `adm-hal.js` 6/6, SQL 709 |
| Status simpan ujian (§7) | Menyimpan / Tersimpan / Belum tersimpan | Ditambah **Koneksi terputus** (perangkat offline). Jawaban tetap dicatat di perangkat dan dikirim saat online | — | `uji-kirim.js` (tidak ada jawaban hilang), `nav-ujian.js` 58/58 |

## 2. Keputusan

- Urutan kartu katalog tetap judul lebih dulu, mengikuti keputusan pemilik sebelumnya. Preview menaruh label lebih dulu.
- Mini Try Out: grup per topik di bawah "Siap dikerjakan", sesuai Preview.
- Hijau SKB diganti dari #0F3D33 menjadi #0A503C, sesuai §3.
- Font di-*host* sendiri, tidak memakai Google Fonts. Alasannya privasi peserta dan tidak ada permintaan ke pihak ketiga. Glyph →, ≤, ≥ tidak ada di font ini, jadi memakai font sistem.
- Deskripsi lama SKD, SKB, dan Komplit lebih panjang dari batas 180 karakter. Sesuai §6 ("jangan potong data lama"), peserta tetap melihat teks lama utuh sampai admin menerbitkan versi yang sudah diringkas. Editor menampilkan penghitung merah dan catatan untuk hal ini.
- "Terbitkan" selalu menyimpan draf ke server lebih dulu. Server hanya menerbitkan draf yang sudah tersimpan, bukan isian dari browser.
- "Ambil versi sebelumnya" menjadikan versi lama sebagai **draf**, tidak langsung terbit.
- Paket Komplit untuk pemilik salah satu Full Akses tetap bisa dibeli, dengan catatan untuk menghubungi admin soal harga penyesuaian (sesuai FAQ lama).
- Progres jawaban pada kartu "Lanjutkan" belum ditampilkan, karena `daftar_tryout` belum memberi jumlah jawaban tersimpan.

## 3. Ditunda (P1/P2, perlu keputusan atau tahap berikutnya)

- Panel samping bertab pada Paket Try Out admin, dan tampilan Soal dua kolom (§8 rinci per menu).
- Analisis hasil (P2, §7).
- Midtrans: checkout tetap lewat WhatsApp admin sampai kunci server diatur di Supabase Secrets.

## 4. Risiko

| Risiko | Mitigasi |
|---|---|
| Migrasi v3.23 belum dijalankan | Halaman peserta memakai teks lama. Editor menampilkan pesan "jalankan v3_23". Pengguna kembali ke 200 terbaru |
| Dua admin menyunting produk yang sama | Nomor versi: penyimpanan dengan versi lama ditolak (`KONTEN_BENTROK`). Isian tidak hilang dan ada tombol "Muat versi terbaru" |
| Cache peramban menampilkan aset lama | `?v=53` di semua HTML |
| Uji lama memeriksa UI lama | `katalog-akses.js` diganti `kat-prio.js`. Dua pemeriksaan di `adminmudah.js` ("menu admin ringkas ≤60px") diganti menu geser yang diuji di `adm.js` |

## 5. Rollback

1. Kode: kembalikan `redesign-lembar-jawaban` ke cadangan yang dibuat saat publish (`cadangan-sebelum-<nama>`).
2. Basis data, bila perlu. Perintahnya ada di kepala `v3_23_konten_paket.sql`:
   - `drop function` untuk konten_paket_publik, admin_konten_paket, admin_simpan_draf_konten, admin_terbitkan_konten, admin_batalkan_draf_konten, admin_revisi_konten, admin_pulihkan_konten, _cek_konten, _catat_konten, _kunci_konten, admin_pengguna_hal;
   - `drop table` konten_paket_revisi, konten_paket.

   Harga, akses, transaksi, skor, dan ranking tidak tersentuh.

## 6. Panduan admin singkat

**Mengubah teks kartu paket**
1. Buka Admin → Penjualan → Harga Paket → Deskripsi & fasilitas.
2. Pilih produk: Full Akses SKD, SKB Hukum, Paket Komplit, atau Beli per Try Out.
3. Ubah nama (≤54), label (≤24), deskripsi (≤180), dan fasilitas (≤12 × 85). Pratinjau kartu di kanan berubah langsung. Di HP, pakai "Lihat kartu".
4. Fasilitas:
   - centang = tampil;
   - panah = ubah urutan;
   - tiga fasilitas tampil teratas di kartu, sisanya masuk "Fasilitas lainnya".
5. **Simpan draf** boleh dilakukan walau isian belum lengkap. Peserta belum melihat draf.
6. **Terbitkan** butuh nama, deskripsi, dan minimal satu fasilitas tampil. Ada konfirmasi sebelum terbit.
7. **Batalkan perubahan** mengembalikan isian. Bila draf sudah tersimpan, tombol ini menghapus draf.
8. **Ambil versi sebelumnya** menjadikan versi lama sebagai draf. Terbitkan lagi untuk menampilkannya ke peserta.

**Harga dan promo**
- Tetap di sub-tab "Harga & promo", sama seperti sebelumnya.

**Mencari cepat**
- Tekan Ctrl+K (⌘K di Mac) atau "Cari apa saja…".
- Bisa mencari menu, paket (ubah paket atau buka soal), materi, dan pengguna.
- Panah atas/bawah untuk memilih, Enter untuk membuka.

## 7. Hasil uji (lingkungan lokal: Postgres 16 + Playwright dengan data tiruan)

- Uji SQL v3 sampai v3.23: semua lulus, termasuk 701–709 (konten paket + daftar pengguna berhalaman). v3_23 dijalankan dua kali tanpa galat.
- Uji browser baru: Paket & Pembelian 41/41, editor konten paket 50/50, admin shell + cari Ctrl+K 32/32, halaman Pengguna 6/6, katalog prioritas 40/40.
- Regresi: navigasi ujian 58/58, urutan SKB 34/34, gambar 16/16, cek soal ganda 17/17, dashboard (kd1 30/30, kd2 41/41, kd4 23/23), berkas 12/12, bawaan 8/8, hapus paket 9/9, hapus soal & pengguna 19/19, Live Activity 39/39, LaTeX 98/98, materi tanpa galat, alur Tahap 1 (simpan/kirim jawaban, pratinjau, periksa paket) lulus semua.
- Pengiriman jawaban (uji-kirim): semua skenario, jawaban yang hilang tidak ada, selesaikan dipanggil satu kali.
- Sapuan responsif: 9 halaman × 360/375/768/1024/1366/1440 px, terang & gelap (144 kombinasi): 0 masalah (tidak melebar ke samping, tidak ada galat JS, target sentuh ≥ 24 px).
- Uji lama yang sengaja digantikan: 2 cek "menu admin ringkas ≤ 60 px di HP" (kini menu geser), dan katalog-akses.js (nama kelompok lama; digantikan kat-prio.js).
- Belum bisa diuji dari sini: Supabase asli, jaringan nyata, dan beban banyak peserta.
