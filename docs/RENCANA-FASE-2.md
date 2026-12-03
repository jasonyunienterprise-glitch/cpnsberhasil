# Rencana Implementasi — CPNS Berhasil v3

Status: **draf untuk disetujui**. Disusun dari audit Fase 1 dan jawaban pemilik tanggal 3 Des 2026.

## 1. Keputusan bisnis yang sudah final

| Topik | Keputusan |
|---|---|
| TO gratis | Default lewat voucher. Admin bisa memilih mode akses per TO: **voucher**, **gratis terbuka**, atau **berbayar**. |
| Jadwal TO berbayar | Tanpa jadwal. TO selalu aktif, bisa dikerjakan kapan saja selama masa aktif akses. |
| Jadwal TO gratis | Boleh punya jadwal buka–tutup (seperti sekarang). |
| Pembahasan | Langsung terbuka setelah selesai mengerjakan. |
| Ranking | Admin memilih per TO: **langsung**, **setelah TO ditutup**, atau **tanggal tertentu**. Default: gratis = setelah ditutup, berbayar = langsung. |
| Refund | 100%, hanya diproses admin. Item yang di-refund langsung tidak aktif. Item lain dalam paket tetap aktif. |
| Masa aktif habis saat ujian | Peserta tetap boleh menyelesaikan attempt yang sedang berjalan. |
| Materi LMS | Campuran: artikel, PDF, video YouTube. |
| Mini TO | Ada yang gratis terbuka, ada yang berbayar. Tanpa voucher. |
| Hosting | Frontend tetap di Hostinger (file statis). Backend tetap Supabase. |

## 2. Arsitektur target

```
Browser (Hostinger, HTML + JS biasa)
   │  supabase-js (anon key, aman publik)
   ▼
Supabase
   ├─ Auth (email/password, Google)          — tidak diubah
   ├─ Postgres + RLS + fungsi RPC            — semua aturan akses di sini
   └─ Edge Functions (Deno, server-side)
        ├─ checkout            buat order + token Snap (harga dari DB)
        ├─ midtrans-notify     webhook: verifikasi signature + cek status ke API Midtrans
        ├─ rekonsiliasi        terjadwal: cocokkan order pending dengan Midtrans
        └─ admin-refund        refund lewat API Midtrans (khusus admin)
   ▲
Midtrans (Snap)  ── HTTP Notification ──► midtrans-notify
```

- Tidak ganti framework. Tidak ada server baru. Hostinger cukup melayani file statis.
- **Server Key Midtrans hanya disimpan di Supabase Secrets**, tidak pernah masuk ke repo atau ke browser. Client Key (memang publik) masuk ke `config.js`.
- Akses tidak pernah dibuka dari redirect browser. Halaman "Pembayaran berhasil" hanya membaca status order dari database.

## 3. Rencana database (migrasi `v3`)

Prinsip: tabel lama **tidak dihapus dan tidak dibuat ulang**. Migrasi bersifat menambah, aman dijalankan ulang, dan diuji dulu di Postgres lokal.

### 3a. Tabel yang dipertahankan (diperluas)

| Tabel | Perubahan |
|---|---|
| `profiles` | Tetap. `is_admin` tetap berfungsi, disinkronkan ke `user_roles`. |
| `tryouts` | + `program_id`, `tipe` (MINI/FULL), `mode_akses` (voucher/gratis/berbayar), `pakai_jadwal`, `mode_ranking` (langsung/setelah_tutup/tanggal), `status` (draft/published). `mulai`/`selesai` jadi opsional untuk TO tanpa jadwal. |
| `questions` | Tetap. Opsi tetap disimpan sebagai `jsonb` (lebih sederhana dan atomik daripada tabel `question_options`). |
| `attempts` | + `status` (berjalan/selesai/diarsipkan), `diarsipkan_oleh`, `alasan_arsip`. Constraint unik diganti **unique index parsial**: satu attempt aktif per peserta per TO. |
| `vouchers` | + `aktif`, `mulai_berlaku`, `durasi_akses_hari` (opsional). |
| `akses` | Dipertahankan sementara untuk kompatibilitas. Isinya dipindahkan ke `entitlements`. |
| `audit_log` | Tetap, dipakai untuk semua aksi admin dan sistem. |

Tabel `answers`, `results`, dan `leaderboard_entries` **tidak dibuat**. Jawaban, skor, dan ranking sudah tersimpan konsisten di `attempts`. Ranking dihitung dari query dengan index, tanpa salinan data ganda.

### 3b. Tabel baru

| Tabel | Isi pokok | Constraint penting |
|---|---|---|
| `programs` | SKD, SKB_HUKUM (kode, nama, tema warna) | unik `kode` |
| `roles`, `user_roles` | admin (struktur siap untuk peran lain) | PK (user, role) |
| `categories` | kategori materi per program (TWK, TIU, TKP, kategori hukum) | unik (program, slug) |
| `learning_materials` | judul, tipe (artikel/pdf/video), isi, url PDF (Supabase Storage), id YouTube, urutan, status, akses (gratis/produk) | FK kategori |
| `material_progress` | progres belajar peserta | PK (user, materi) |
| `products` | nama, program, jenis (satuan/paket), harga, durasi_hari, status, deskripsi, info | harga ≥ 0, durasi > 0 |
| `product_items` | TO yang ada di dalam produk | PK (produk, tryout) |
| `orders` | order_id unik, user, total, status | unik `order_code` |
| `order_items` | **salinan saat beli**: nama, harga, durasi, daftar TO | supaya perubahan paket tidak berlaku mundur |
| `payments` | data transaksi Midtrans per order | unik `transaction_id` |
| `payment_events` | setiap notifikasi mentah dari Midtrans | unik (order, transaksi, status, waktu) |
| `entitlements` | hak akses peserta ke TO: sumber, mulai, berakhir, status | unik (order_item, tryout) dan (voucher_redemption) — mencegah akses ganda |
| `voucher_redemptions` | pemakaian voucher | unik (voucher, user) |

Waktu disimpan sebagai `timestamptz` (UTC), ditampilkan sesuai zona waktu perangkat peserta.

### 3c. Status akses (dihitung di server)

`Free` · `Paid` · `Locked` · `Unlocked` · `Expired` · `Revoked` · `Published` · `Draft`

Satu fungsi server `status_akses(user, tryout)` menjadi satu-satunya sumber kebenaran. Tombol di layar hanya mengikuti hasil fungsi ini, dan setiap RPC (`mulai_tryout`, `ambil_soal`) memeriksanya lagi.

## 4. Alur penting

### Pembelian (satuan atau paket)
1. Peserta klik **Beli Sekarang** → Edge Function `checkout` menerima **hanya `product_id`**.
2. Server membaca harga dan isi produk dari database, membuat `orders` + `order_items` (salinan), lalu meminta token Snap ke Midtrans.
3. Peserta membayar di popup Snap.
4. Midtrans mengirim notifikasi ke `midtrans-notify`:
   - verifikasi `signature_key` (SHA-512 dari order_id + status_code + gross_amount + server key),
   - cek ulang status ke API Midtrans,
   - simpan ke `payment_events`,
   - jika `settlement`, atau `capture` dengan `fraud_status = accept` → panggil `berikan_akses(order)` dalam satu transaksi.
5. `berikan_akses` idempoten: jika order sudah lunas, tidak melakukan apa-apa. Semua TO dalam paket mendapat entitlement dengan tanggal mulai dan berakhir yang sama.

| Status Midtrans | Tindakan |
|---|---|
| pending | order tetap menunggu |
| settlement | lunas → akses dibuka |
| capture + accept | lunas → akses dibuka |
| capture + challenge | ditahan, admin meninjau |
| deny / cancel / expire | order gagal, tidak ada akses |
| refund / partial_refund | entitlement item terkait dicabut (Revoked) |

### Refund (oleh admin)
Admin memilih order atau item → `admin-refund` memanggil API refund Midtrans (untuk kartu, GoPay, QRIS, dll.). Untuk metode yang tidak mendukung refund otomatis (misalnya transfer VA), admin mencatat refund manual dengan alasan. Akses dicabut **setelah** refund terverifikasi. Riwayat order, attempt, dan hasil tetap tersimpan. Semua tercatat di audit log.

### Satu attempt & reset
- Unique index parsial + `on conflict` mencegah dua attempt aktif, termasuk dari dua tab sekaligus.
- **Reset admin mengarsipkan attempt lama** (tidak menghapus), wajib alasan, dan tercatat di audit. Peserta lalu bisa memulai satu attempt baru.
- **Gangguan teknis:** admin bisa memperpanjang batas waktu attempt yang masih berjalan, dengan alasan. Tidak ada kesempatan tambahan otomatis.

### Voucher
Validasi di server: aktif, dalam masa berlaku, kuota tersedia, belum pernah dipakai peserta ini. Hasilnya entitlement gratis untuk satu TO, tanpa Midtrans. Ada pembatasan percobaan untuk mencegah tebak kode.

## 5. Daftar file

| File | Perubahan |
|---|---|
| `database.sql` | Tetap sebagai skema v2 (riwayat). |
| `migrations/v3_*.sql` | **Baru.** Migrasi bertahap + skrip uji. |
| `supabase/functions/*` | **Baru.** `checkout`, `midtrans-notify`, `rekonsiliasi`, `admin-refund`. |
| `config.js` | + `MIDTRANS_CLIENT_KEY`, `MIDTRANS_SANDBOX`. |
| `app.js` | + program switcher, helper status akses, format rupiah, zona waktu peserta. |
| `style.css` | + tema SKD dan tema SKB Hukum (variabel warna terpisah), komponen katalog/checkout/materi. |
| `dashboard.html` | Dashboard per program (`?program=skd` / `?program=skb`). |
| `materi.html` | **Baru.** Daftar dan isi materi. |
| `katalog.html`, `produk.html` | **Baru.** Katalog dan detail produk. |
| `checkout.html`, `pembayaran.html` | **Baru.** Checkout + status (menunggu/berhasil/gagal). |
| `transaksi.html` | **Baru.** Riwayat transaksi peserta. |
| `ujian.html`, `hasil.html`, `ranking.html` | Disesuaikan dengan status akses, mode ranking, dan tema program. |
| `admin.html` | + produk, paket, materi, pembayaran, refund, akses peserta, statistik, export CSV. |
| `index.html`, `masuk.html`, `reset.html` | Penyesuaian kecil. |

## 6. Tema warna

| Program | Warna |
|---|---|
| SKD | Navy `#0B3B8C`, Blue `#2563EB`, Light Blue `#EFF6FF`, Yellow `#FBBF24`, Warm White `#FAFAF8` |
| SKB Hukum | Dark Green `#0F3D33`, Gold `#D4AF37`, pendukung: hijau muda `#EAF3EF`, krem `#FBF8EF` |

Tema dipasang lewat class di `<body>` (`tema-skd` / `tema-skb`) yang mengganti variabel CSS. Kedua tema tidak pernah tercampur dalam satu halaman program.

## 7. Urutan pengerjaan

| Tahap | Isi | Hasil yang bisa dicek |
|---|---|---|
| A | Migrasi database v3 + RPC akses, attempt, voucher | Uji SQL lulus di Postgres lokal |
| B | Dashboard SKD & SKB Hukum, program switcher, materi | Screenshot + data nyata |
| C | Katalog, produk, paket, checkout, Edge Functions (sandbox) | Pembayaran sandbox membuka akses |
| D | Refund, rekonsiliasi, statistik, export | Uji refund sandbox |
| E | QA menyeluruh | Daftar uji acceptance criteria |

Database dan akses dikerjakan **sebelum** dashboard, supaya dashboard langsung memakai data nyata (tanpa fitur dummy).

## 8. Strategi pengujian

- **Database:** migrasi dijalankan di Postgres 16 lokal dengan stub `auth`, lalu skrip uji memeriksa: attempt ganda bersamaan, voucher dipakai dua kali, akses kedaluwarsa, refund mencabut akses, webhook ganda tidak membuat akses ganda, kunci jawaban tidak bocor.
- **Edge Functions:** uji unit untuk verifikasi signature dan pemetaan status Midtrans, lalu uji end-to-end di sandbox.
- **UI:** screenshot desktop dan HP, keyboard navigation, kontras warna.
- **Rilis:** backup database → jalankan migrasi saat tidak ada ujian berjalan → upload file ke Hostinger → uji sandbox → baru ganti ke production key.

## 9. Yang dibutuhkan dari pemilik

1. Akun Midtrans **sandbox**. Server Key dimasukkan sendiri ke Supabase Secrets (jangan dikirim lewat chat).
2. Akses Supabase untuk menjalankan migrasi dan deploy Edge Functions. Langkahnya akan dipandu.
3. GitHub dihubungkan, supaya hasil bisa di-push ke branch.
