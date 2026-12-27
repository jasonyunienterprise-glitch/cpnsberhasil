# DESIGN.md — CPNS Berhasil (v4 "Lembar Jawaban")

Ide pokok: dunia ujian CAT — lembar jawaban, bulatan pilihan, nomor soal. Tenang dan tegas, bukan ramai.
Semua nilai di bawah sudah ada sebagai variabel CSS di `style.css` (`:root`, mode malam di `html.gelap`,
tema SKB di `body.tema-skb`). Halaman memakai nama variabel, bukan nilai mentah.

## Warna

| Token | Terang | Malam | Peran |
|---|---|---|---|
| `--navy` | #0A2A66 | #2D5BC4 | Merek, tombol utama, judul, tab aktif |
| `--navy-900` | #061A44 | #0F1A33 | Judul halaman |
| `--blue` | #1F5FE0 | #8DB0FF | Tautan, fokus kolom isian |
| `--yellow` | #F7B500 | #FBBF24 | Aksen tunggal: tombol penting (CTA), sorotan. Bukan untuk teks di atas putih |
| `--sky` / `--sky-2` | #EDF3FF / #D6E3FF | #18243D / #25365A | Latar info, cincin fokus |
| `--bg` | #F5F7FB | #0B1220 | Latar halaman |
| `--card` | #FFFFFF | #131C2E | Kartu, modal |
| `--ink` | #0E1A33 | #E4EAF5 | Teks utama |
| `--muted` | #55627A | #9BA8C0 | Teks pendukung (kontras ≥ 4.5:1 di `--bg` dan `--card`) |
| `--line` / `--line-2` | #DCE3EF / #C5D0E2 | #25314A / #36445F | Garis kartu / garis kontrol |
| `--ok` / `--ok-bg` | #0D7A4A / #E4F5EC | #4CC38A / #11291E | Berhasil, tersimpan, lulus |
| `--warn` / `--warn-bg` | #865600 / #FFF4D6 | #F2C25B / #2C230E | Perlu dicek, belum lengkap |
| `--bad` / `--bad-bg` | #B3261E / #FDECEA | #F27B72 / #33171A | Gagal, hapus, harus ditangani |

Tema SKB mengganti `--navy`/`--blue` dengan hijau tua (#1F7A63 di malam); komponen tidak berubah.

### Kondisi sesi (Live Activity)

Kondisi sesi selalu tampil sebagai **label teks + titik warna**, tidak pernah warna saja.

| Token | Nilai | Kondisi |
|---|---|---|
| `--sesi-jalan` | `var(--blue)` | Sedang mengerjakan (titik berdenyut pelan; berhenti bila `prefers-reduced-motion`) |
| `--sesi-tunda` | `var(--warn)` | Koneksi belum terkonfirmasi |
| `--sesi-pulih` | `var(--ok)` | Koneksi pulih |
| `--sesi-gagal` | `var(--bad)` | Submit perlu diperiksa |
| `--sesi-selesai` | `var(--muted)` | Selesai |

Status penanganan (Belum / Sudah ditangani) dan status kirim WhatsApp memakai `.badge` netral (`b-info`) atau
`b-ok`, supaya tidak tertukar dengan kondisi sesi.

## Tipografi

Satu keluarga: **Plus Jakarta Sans** (400, 500, 600, 700, 800), cadangan `system-ui`.

| Peran | Ukuran / tinggi baris | Tebal |
|---|---|---|
| h1 | 28px (34px ≥ 760px) / 1.2 | 800 |
| h2 | 21px / 1.2 | 800 |
| h3 | 17px / 1.2 | 700 |
| Isi | 16px / 1.6 | 400 |
| Kecil (`.small`) | 14px | 400–700 |
| Label badge | 12px | 700 |
| Angka ringkasan | 24–28px / 1.1 | 800 |

Angka di tabel, timer, dan skor memakai `font-variant-numeric: tabular-nums` (`.num`). Paragraf maks. 68ch.

## Jarak

Skala 4px: 4 · 6 · 8 · 10 · 12 · 16 · 22 · 32. Kartu `padding:22px`, jarak antarkartu 16px.
Lebar konten `.wrap` 1120px, padding samping 20px. Admin: menu kiri 220px (≥ 900px), di HP menu satu baris yang bisa digeser.

## Bentuk dan kedalaman

Sudut: `--r-xs` 6px (chip kecil) · `--r-sm` 10px (kolom isian, tombol kecil) · 12px (tombol) · `--r` 16px (kartu) · `--r-lg` 24px (panel utama saja) · 999px (badge, tab).
Bayangan: `--shadow-sm` untuk kartu biasa, `--shadow` untuk yang mengambang, `--shadow-lg` hanya untuk modal. Mode malam tanpa bayangan kartu.

## Komponen

- **Tombol**: `.btn-primary` (navy, satu per area), `.btn-ghost` (sekunder), `.btn-amber` (CTA peserta), `.btn-danger` / `.btn-hapus` (merusak). Tinggi 46px (kecil 38px, di HP ≥ 44px). Nonaktif = opasitas .5.
- **Kolom isian**: tinggi 48px, garis `--line-2`, fokus garis `--blue` + cincin `--sky-2`. Setiap kolom punya `<label>` yang terhubung.
- **Kartu**: `.card`; daftar admin memakai tabel di dalam `.tbl-wrap` (bisa digeser), di HP berubah jadi baris bertumpuk bila kolom > 4.
- **Badge**: `.badge` + `.b-ok/.b-warn/.b-bad/.b-info`.
- **Ringkasan admin**: `.rk-kotak` (angka besar + label + keterangan). Kotak bisa diklik untuk menyaring; kotak yang butuh tindakan diberi latar kuning muda, yang tidak, netral.
- **Antrean peringatan**: baris `.rk-list` — ikon bulat (! berat, i ringan), isi, satu tombol aksi.
- **Toast**: `#toast` untuk konfirmasi singkat; kesalahan yang harus dibaca memakai `.alert`.
- **Keadaan**: memuat (`.loading`), kosong (kalimat yang mengajak bertindak), gagal (`.alert-bad` + tombol Coba lagi), data basi ("Data terakhir diperbarui hh:mm:ss WIB").

## Ikon dan gambar

Satu set ikon garis (`App.ico`, gaya stroke 1.8, 18px di tombol). Tanpa emoji sebagai ikon di antarmuka
(emoji hanya boleh di isi pesan WhatsApp). Gambar hanya untuk soal, materi, dan kartu promo dashboard.

## Yang dihindari

Gradasi ungu-biru, efek kaca, semua elemen di tengah, kartu kembar tiga, teks bergradasi, warna sebagai satu-satunya pembeda status.

## Review peserta (`ulasan.js`, prefiks `ul-`)
- Kepala bergradasi seperti kartu Full Akses: biru untuk SKD Mini TO, ungu untuk SKD Full Try Out, hijau untuk SKB Hukum. Bintang kuning `#FFC53A` di atas gradasi, `#E0A000` di atas latar terang.
- `Ulasan.kartu(x)` dipakai di beranda dan tampilan publik di admin. `Ulasan.tiket(p)` satu-satunya bentuk potongan: halaman hasil, Paket & Pembelian, dan ringkasan pesanan.
- Pilihan memakai radio asli di dalam pil `.ul-pil` (tinggi 44px), jadi bisa dioperasikan lewat keyboard.
- Komponen admin memakai prefiks `ua-`.

## Rumpun SKB (admin, prefiks `rp-`)
- `rpTinjau()` satu-satunya daftar tinjauan rumpun: import, daftar soal, dan materi. Yang perlu dicek tampil di atas, sisanya di dalam rincian.
- `.rp-isi` = pilihan rumpun + kotak "Sudah benar". Usulan otomatis tidak pernah mengganti pilihan admin.
- Peserta: topik menjorok di bawah rumpunnya (`.tp-anak`) dan nama topik kecil di kartu materi (`.mk-topik`).

## Latihan Psikotes (`ps-`, `kr-`, `wt-`, `ds-` di psikotes.css; `pa-` untuk admin)
- Daftar tes berupa baris per kelompok, bukan kartu. Satu tombol utama per baris.
- Garis, angka hasil, dan kontrol memakai `--ps-tinta` (navy di mode terang, `--aksen` di mode gelap). Jangan memakai `--navy` langsung untuk teks atau garis.
- Kraepelin tanpa animasi: angka langsung berpindah supaya ketukan cepat tetap terbaca.
- Tingkat selalu ditulis dengan kata di `.badge`, tidak hanya warna.
- Menu Psikotes ada di sidebar SKB. Di HP dibuka dari pintasan dashboard supaya menu bawah tetap lima.
