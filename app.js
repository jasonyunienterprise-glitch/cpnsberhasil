// Fungsi bersama untuk semua halaman
// Mode malam/siang: dipasang sebelum halaman tampil supaya tidak berkedip.
try { if (localStorage.getItem("cb_tema") === "gelap") document.documentElement.classList.add("gelap"); } catch (e) {}
// Supaya halaman tidak "melompat" saat dimuat: bila ada sesi tersimpan di perangkat ini, ruang untuk sidebar
// (laptop) sudah disiapkan sebelum menu digambar. Kelas ini dilepas lagi oleh App.topbar().
try {
  const hlm = location.pathname.split("/").pop() || "index.html";
  const adaSesi = Object.keys(localStorage).some((k) => /^sb-.+-auth-token$/.test(k));
  if (adaSesi && !/^(masuk|reset|ujian|admin|syarat|privasi|404)\.html$/.test(hlm)) {
    document.documentElement.classList.add("pra-sb");
    if (localStorage.getItem("cb_sidebar") === "mini") document.documentElement.classList.add("pra-sb-mini");
  }
} catch (e) {}
(function () {
  const K = window.KONFIG;
  if (!K || K.SUPABASE_URL.includes("XXXX")) {
    document.addEventListener("DOMContentLoaded", () => {
      document.body.innerHTML =
        '<div style="max-width:560px;margin:60px auto;padding:20px;font-family:sans-serif">' +
        "<h2>Website belum dihubungkan ke database</h2>" +
        "<p>Buka file <b>config.js</b> lalu isi <b>SUPABASE_URL</b> dan <b>SUPABASE_ANON_KEY</b>.</p></div>";
    });
    throw new Error("config.js belum diisi");
  }
  const URL_SB = K.SUPABASE_URL.replace(/\/rest\/v1\/?$/, "").replace(/\/+$/, "");

  const sb = window.supabase.createClient(URL_SB, K.SUPABASE_ANON_KEY, {
    auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true },
  });

  const PESAN = {
    BELUM_LOGIN: "Silakan masuk terlebih dahulu.",
    TRYOUT_TIDAK_ADA: "Try out tidak ditemukan.",
    BELUM_DIMULAI: "Try out belum dimulai.",
    SUDAH_DITUTUP: "Periode try out sudah ditutup.",
    PERLU_VOUCHER: "Try out ini butuh kode voucher. Masukkan kodenya di kolom voucher.",
    PERLU_BELI: "Try out ini berbayar. Beli dulu untuk membuka akses.",
    AKSES_KEDALUWARSA: "Masa aktif akses Anda untuk try out ini sudah habis.",
    AKSES_DICABUT: "Akses Anda untuk try out ini sudah dicabut.",
    VOUCHER_BELUM_BERLAKU: "Kode voucher belum berlaku.",
    TERLALU_BANYAK_PERCOBAAN: "Terlalu banyak kode salah. Coba lagi dalam 15 menit.",
    MATERI_TERKUNCI: "Materi ini terbuka untuk pembeli paket terkait.",
    MENIT_TIDAK_VALID: "Jumlah menit harus antara 1 dan 180.",
    ATTEMPT_SUDAH_SELESAI: "Ujian peserta ini sudah selesai.",
    LENGKAPI_PROFIL: "Lengkapi nama dan provinsi di profil dulu.",
    SOAL_BELUM_ADA: "Soal belum tersedia.",
    TIDAK_DITEMUKAN: "Data tidak ditemukan.",
    SUDAH_SELESAI: "Ujian sudah selesai.",
    WAKTU_HABIS: "Waktu habis.",
    BELUM_SELESAI: "Ujian belum selesai.",
    VOUCHER_TIDAK_VALID: "Kode voucher tidak valid.",
    VOUCHER_KEDALUWARSA: "Kode voucher sudah kedaluwarsa.",
    VOUCHER_HABIS: "Kuota voucher sudah habis.",
    KHUSUS_ADMIN: "Khusus admin.",
    AKTIVASI_NAMA: "Isi nama pembeli dulu.",
    AKTIVASI_TIDAK_ADA: "Tautan aktivasi tidak dikenali.",
    AKTIVASI_TERPAKAI: "Tautan ini sudah dipakai akun lain. Hubungi admin bila ini keliru.",
    AKTIVASI_BATAL: "Tautan ini sudah dibatalkan. Minta tautan baru ke admin.",
    AKTIVASI_KEDALUWARSA: "Tautan ini sudah kedaluwarsa. Minta tautan baru ke admin.",
    AKTIVASI_SUDAH_PUNYA: "Akunmu sudah punya akses yang sama atau lebih lama. Tautan ini belum terpakai.",
    AKTIVASI_ADMIN: "Kamu masuk sebagai admin, jadi tautan tidak dipakai. Tautannya siap dikirim ke pembeli.",
    AKTIVASI_TIDAK_BISA_BATAL: "Tautan ini sudah dipakai atau sudah dibatalkan.",
    ULASAN_BELUM_SELESAI: "Review bisa diisi setelah Try Out selesai dikerjakan.",
    ULASAN_BELUM_LENGKAP: "Lengkapi bintang, tiga penilaian, dan izin tampil.",
    ULASAN_PANJANG: "Tulisan maksimal 500 huruf.",
    ULASAN_TERLALU_SERING: "Review hari ini sudah banyak. Coba lagi besok.",
    ULASAN_TANPA_IZIN: "Peserta tidak mengizinkan review ini ditampilkan.",
    ULASAN_TANPA_KOMENTAR: "Review tanpa komentar tidak bisa ditampilkan.",
    ULASAN_TIDAK_ADA: "Review ini sudah tidak ada. Muat ulang halaman.",
    POTONGAN_BUKAN_FULL: "Potongan review hanya untuk Full Akses.",
    POTONGAN_TIDAK_ADA: "Akun ini belum punya potongan review.",
    POTONGAN_TERPAKAI: "Potongan review sudah dipakai.",
    POTONGAN_SUDAH_PUNYA: "Peserta sudah punya akses yang sama atau lebih lama. Potongannya belum terpakai; batalkan pesanan ini.",
    POTONGAN_LEWAT: "Masa berlaku potongan review sudah lewat.",
    KETERANGAN_PANJANG: "Keterangan harus 3 sampai 110 huruf.",
    BUNDLING_JUMLAH: "Jumlah Try Out yang dipilih belum sesuai isi paket.",
    BUNDLING_ISI: "Ada Try Out yang tidak bisa masuk paket ini. Muat ulang halaman, lalu pilih lagi.",
    BUNDLING_SUDAH_PUNYA: "Salah satu Try Out di paket ini sudah kamu miliki. Pilih Try Out lain.",
    BUNDLING_TIDAK_ADA: "Paket ini sudah tidak dijual. Muat ulang halaman untuk melihat paket terbaru.",
    BUNDLING_TEKS: "Periksa teks paket: nama 3–60, label maks. 24, deskripsi 10–240, dan maks. 6 poin berisi 85 karakter.",
    BUNDLING_ANGKA: "Periksa harga, jumlah Try Out, dan masa aktif.",
    PESANAN_SUDAH_DIPROSES: "Pesanan ini sudah diproses atau digantikan pesanan baru. Muat ulang daftarnya.",
    KONTEN_BENTROK: "Konten ini baru saja diubah admin lain. Muat ulang untuk melihat versi terbaru; isianmu belum hilang.",
    KONTEN_NAMA_KOSONG: "Isi nama tampilan (minimal 3 karakter) sebelum menerbitkan.",
    KONTEN_DESKRIPSI_KOSONG: "Isi deskripsi singkat sebelum menerbitkan.",
    KONTEN_FASILITAS_KOSONG: "Tampilkan minimal satu fasilitas sebelum menerbitkan.",
    KONTEN_NAMA_PANJANG: "Nama tampilan maksimal 54 karakter.",
    KONTEN_LABEL_PANJANG: "Label maksimal 24 karakter.",
    KONTEN_DESKRIPSI_PANJANG: "Deskripsi maksimal 180 karakter.",
    KONTEN_FASILITAS_PANJANG: "Setiap fasilitas maksimal 85 karakter.",
    KONTEN_FASILITAS_BANYAK: "Maksimal 12 fasilitas.",
    KONTEN_HTML: "Kode HTML tidak diizinkan. Tulis teks biasa saja.",
    KONTEN_TANPA_DRAF: "Simpan draf dulu sebelum menerbitkan.",
    REVISI_TIDAK_ADA: "Versi itu tidak ditemukan.",
    MODE_TIDAK_VALID: "Mode kartu tidak dikenal.", SLOT_TIDAK_VALID: "Kartu tidak dikenal.",
    LABEL_TERLALU_PANJANG: "Label maksimal 40 karakter.", JUDUL_TERLALU_PANJANG: "Judul maksimal 90 karakter.",
    DESKRIPSI_TERLALU_PANJANG: "Deskripsi maksimal 200 karakter.", TOMBOL_TERLALU_PANJANG: "Teks tombol maksimal 28 karakter.",
    DATA_KARTU_TIDAK_VALID: "Isian kartu tidak valid. Periksa tujuan dan jadwal tayang.",
    JADWAL_TAYANG_TIDAK_VALID: "Waktu selesai tayang harus setelah waktu mulai.",
    JADWAL_SUDAH_LEWAT: "Jadwal selesai tayang sudah lewat. Ubah atau kosongkan jadwalnya.",
    TUJUAN_TIDAK_TERSEDIA: "Tujuan kartu tidak tersedia: belum terbit, nonaktif, atau dari program lain.",
    JUDUL_IKLAN_WAJIB: "Iklan ke halaman Paket & Pembelian wajib punya judul.",
    TUJUAN_WAJIB: "Pilih tujuan kartu (materi atau paket) sebelum menerbitkan.",
    GAMBAR_TERLALU_KECIL: "Gambar lebih kecil dari ukuran minimum.", RASIO_GAMBAR_TIDAK_SESUAI: "Rasio gambar tidak sesuai slot. Atur crop lagi.",
    LOKASI_GAMBAR_TIDAK_VALID: "Gambar harus diunggah lewat form ini (WebP, PNG, atau JPG).",
    GAMBAR_TIDAK_DITEMUKAN: "File gambar tidak ditemukan di penyimpanan. Unggah ulang.",
    GAMBAR_TERLALU_BESAR: "File gambar lebih dari 2 MB.", FORMAT_GAMBAR_TIDAK_VALID: "Format gambar harus WebP, PNG, atau JPG.",
    DRAF_BELUM_ADA: "Simpan draf dulu sebelum menerbitkan.", KARTU_TIDAK_ADA: "Kartu ini belum pernah diatur.",
    SUDAH_ADA_PESERTA: "Soal tidak bisa diganti atau dihapus karena masih ada peserta yang sedang mengerjakan atau sudah selesai. Reset dulu hasil mereka di tab Peserta & Hasil.",
    TIDAK_BISA_HAPUS_DIRI: "Akun yang sedang dipakai tidak bisa dihapus.",
    CABUT_ADMIN_DULU: "Akun admin tidak bisa dihapus. Cabut status adminnya dulu.",
    PUNYA_PEMBAYARAN: "Ada catatan pembayaran terkait, jadi tidak bisa dihapus.",
    JUDUL_WAJIB: "Judul paket minimal 3 huruf.",
    SOAL_TIDAK_LENGKAP: "Soal belum lengkap: isi kategori, teks soal, minimal 2 opsi, dan kunci atau bobot.",
    DIPAKAI_PRODUK: "Paket ini termasuk isi produk berbayar, jadi tidak bisa dihapus. Sembunyikan saja paketnya.",
    ALASAN_WAJIB: "Alasan wajib diisi.",
    HARGA_TIDAK_VALID: "Harga normal tidak valid.",
    HARGA_PROMO_TIDAK_VALID: "Harga promo harus lebih murah dari harga normal.",
    PERIODE_PROMO_TIDAK_VALID: "Waktu berakhir promo harus setelah waktu mulai.",
    NAMA_PAKET_TIDAK_VALID: "Nama paket minimal 3 huruf.",
    PAKET_TIDAK_ADA: "Paket tidak ditemukan.",
    PROFIL_BELUM_LENGKAP: "Lengkapi profil dulu (nama, WhatsApp, provinsi, instansi, dan program) sebelum mulai try out.",
    WA_TIDAK_VALID: "Nomor WhatsApp tidak valid. Tulis nomor HP aktif yang diawali 08 atau +62, contoh: 0812 3456 7890.",
    TIDAK_VALID: "Data tidak valid.",
    TIDAK_BISA_DIRI_SENDIRI: "Tidak bisa mencabut status admin akun sendiri.",
    TIDAK_BERHAK: "Soal ini hanya bisa dilaporkan oleh peserta Try Out-nya.",
    CATATAN_WAJIB: "Tulis catatan singkat untuk laporan jenis Lainnya.",
    CATATAN_TERLALU_PANJANG: "Catatan maksimal 500 karakter.",
    TERLALU_BANYAK: "Batas 30 laporan per hari sudah tercapai. Coba lagi besok.",
    BATAS_TERSIMPAN: "Batas 500 soal tersimpan sudah tercapai. Hapus beberapa soal dulu.",
    PSIKOTES_TERKUNCI: "Tes ini belum terbuka di akun Anda. Lihat halaman Paket & Pembelian untuk membukanya.",
    ATUR_DI_PSIKOTES: "Buka atau tutup penjualan paket ini lewat menu Psikotes, bagian Penjualan.",
    BELUM_SETUJU: "Setujui penyimpanan hasil dulu sebelum membuat laporan.",
    LAPORAN_TERLALU_BANYAK: "Batas 30 laporan per hari sudah tercapai. Coba lagi besok.",
    BELUM_ADA_HASIL: "Kerjakan minimal satu tes dulu, lalu buat laporan.",
    TUJUAN_TIDAK_VALID: "Isi nama tujuan dan minimal satu kompetensi. Batas Selaras harus lebih besar dari batas Mendekati, paling besar 2.",
    PENINJAU_WAJIB: "Status ini butuh nama peninjau. Untuk sumber resmi, isi juga tautan dokumennya.",
    JAWABAN_TIDAK_VALID: "Jawaban tidak bisa dibaca. Muat ulang halaman, lalu coba lagi.",
    JAWABAN_BELUM_LENGKAP: "Masih ada nomor yang belum diisi.",
    BATAS_TIDAK_VALID: "Batas harus dua angka 0 sampai 200, dan batas Tinggi lebih besar dari batas Sedang.",
    SOAL_TIDAK_VALID: "Teks soal dan semua pilihan harus diisi.",
    KUNCI_TIDAK_VALID: "Kunci jawaban harus salah satu huruf pilihan yang ada.",
    SOAL_BERUBAH: "Soal ini baru saja diubah di tempat lain. Muat ulang daftar, lalu coba lagi.",
    SOAL_TERAKHIR: "Ini satu-satunya soal aktif di tes ini. Sembunyikan tesnya saja lewat bagian Tes.",
    SARAN_TIDAK_ADA: "Soal ini tidak punya rekomendasi.",
    TIDAK_BERLAKU: "Soal gaya kerja dan gaya perilaku tidak bisa diubah di sini supaya hitungan aspeknya tetap utuh.",
    BOBOT_TIDAK_VALID: "Bobot TKP harus angka 1–5 untuk setiap pilihan.",
    HURUF_OPSI_TETAP: "Huruf pilihan tidak bisa ditambah atau dihapus karena sudah ada peserta. Ubah teksnya saja.",
    OPSI_KURANG: "Minimal 2 pilihan jawaban.",
    SOAL_KOSONG: "Teks soal tidak boleh kosong.",
    TIDAK_ADA_PERUBAHAN: "Tidak ada yang berubah dari versi sekarang.",
    ALASAN_TERLALU_PANJANG: "Alasan maksimal 500 karakter.",
    KONFIRMASI_SALAH: "Ketik NILAI ULANG persis untuk konfirmasi.",
    SUDAH_DIBATALKAN: "Penilaian ulang ini sudah dibatalkan.",
    BUKAN_YANG_TERAKHIR: "Hanya penilaian ulang terakhir yang bisa dibatalkan. Batalkan yang lebih baru dulu.",
    "Invalid login credentials": "Email atau password salah.",
    "Email not confirmed": "Email belum dikonfirmasi. Cek kotak masuk email Anda.",
    "User already registered": "Email ini sudah terdaftar. Silakan masuk.",
    "Password should be at least": "Password minimal 6 karakter.",
    "maximum allowed size": "File melebihi batas ukuran penyimpanan (gambar kartu maks. 2 MB).",
    "mime type": "Format file ditolak penyimpanan. Gunakan WebP, PNG, atau JPG.",
    "rate limit": "Terlalu banyak percobaan. Tunggu beberapa menit lalu coba lagi.",
  };

  function kodeError(e) {
    const m = (e && (e.message || e.error_description || String(e))) || "";
    // kode terpanjang dulu: BATAS_TIDAK_VALID juga memuat TIDAK_VALID
    return Object.keys(PESAN).filter((x) => m.toLowerCase().includes(x.toLowerCase())).sort((a, b) => b.length - a.length)[0] || null;
  }
  function pesanError(e) {
    const k = kodeError(e);
    if (k) return PESAN[k];
    const m = (e && e.message) || String(e);
    if (/fetch|network/i.test(m)) return "Koneksi internet bermasalah. Coba lagi.";
    return m;
  }

  async function rpc(nama, args) {
    const { data, error } = await sb.rpc(nama, args || {});
    if (error) throw error;
    return data;
  }

  async function sesi() {
    const { data } = await sb.auth.getSession();
    return data.session;
  }

  async function wajibLogin() {
    const s = await sesi();
    if (!s) { location.href = "masuk.html?lanjut=" + encodeURIComponent(location.pathname + location.search); throw new Error("redirect"); }
    return s;
  }

  async function profil() {
    const s = await sesi();
    if (!s) return null;
    const { data } = await sb.from("profiles").select("*").eq("id", s.user.id).maybeSingle();
    return data;
  }

  function tujuanSetelahLogin() {
    const l = new URLSearchParams(location.search).get("lanjut");
    return l && l.startsWith("/") && !l.startsWith("//") ? l : "/dashboard.html";
  }

  // Tautan aktivasi: bila Google mengembalikan ke dashboard (bukan ke halaman aktivasi), lanjutkan dari sana.
  async function lanjutkanAktivasi() {
    if (!/(^|\/)(dashboard\.html|index\.html)?$/.test(location.pathname)) return;
    let d = null;
    try { d = JSON.parse(localStorage.getItem("cb_aktivasi") || "null"); } catch (e) {}
    if (!d || !/^\/aktivasi\.html\?/.test(d.l || "") || Date.now() - d.t > 36e5) return;
    if (!(await sesi())) return;
    localStorage.removeItem("cb_aktivasi");
    location.replace(d.l);
  }
  lanjutkanAktivasi();

  async function masukGoogle() {
    const l = tujuanSetelahLogin();
    if (l.startsWith("/aktivasi.html?")) try { localStorage.setItem("cb_aktivasi", JSON.stringify({ l, t: Date.now() })); } catch (e) {}
    const { error } = await sb.auth.signInWithOAuth({
      provider: "google",
      options: { redirectTo: location.origin + tujuanSetelahLogin() },
    });
    if (error) toast(pesanError(error));
  }

  // Keluar harus selalu berhasil di perangkat ini. signOut() tidak menghapus sesi bila server lambat atau galat,
  // jadi setelah 4 detik sesi tersimpan dihapus sendiri sebelum pindah halaman.
  let sedangKeluar = false;
  async function keluar() {
    if (sedangKeluar) return;
    sedangKeluar = true; toast("Sedang keluar…", 5000);
    try { sb.auth.stopAutoRefresh && sb.auth.stopAutoRefresh(); await Promise.race([sb.auth.signOut(), new Promise((r) => setTimeout(r, 4000))]); } catch (e) {}
    try { Object.keys(localStorage).filter((k) => /^sb-.+-auth-token/.test(k)).forEach((k) => localStorage.removeItem(k)); } catch (e) {}
    location.replace("index.html");
  }

  function toast(msg, ms) {
    let t = document.getElementById("toast");
    if (!t) { t = document.createElement("div"); t.id = "toast"; t.setAttribute("role", "status"); document.body.appendChild(t); }
    t.textContent = msg;
    t.classList.add("show");
    clearTimeout(t._h);
    t._h = setTimeout(() => t.classList.remove("show"), ms || 3200);
  }

  const fmtTgl = (d) => !d ? "-" :
    new Date(d).toLocaleString("id-ID", { timeZone: "Asia/Jakarta", day: "numeric", month: "short", year: "numeric", hour: "2-digit", minute: "2-digit" }) + " WIB";
  const fmtDurasi = (detik) => { const m = Math.floor(detik / 60), s = detik % 60; return m + " menit" + (s ? " " + s + " detik" : ""); };

  function esc(s) {
    return String(s == null ? "" : s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
  }
  function param(n) { return new URLSearchParams(location.search).get(n); }
  // Nama paket untuk peserta: singkatan subtes di awal judul dipanjangkan, mis. "TWK 1" -> "Tes Wawasan Kebangsaan 1".
  // Judul di database tidak diubah; admin tetap melihat nama aslinya.
  const SUBTES_PANJANG = { TWK: "Tes Wawasan Kebangsaan", TIU: "Tes Intelegensia Umum", TKP: "Tes Karakteristik Pribadi" };
  // Nama paket ditampilkan persis seperti yang ditulis admin (mis. "TWK 1"); nama panjang dipakai untuk judul kelompok topik.
  // Admin boleh menulis topik di depan nama paket: "Topik | Nama paket" (mis. "Kekuasaan Kehakiman | UU Mahkamah Agung").
  // Peserta hanya melihat nama paketnya; topiknya dipakai untuk mengelompokkan Mini Try Out.
  const RE_TOPIK_JUDUL = /^\s*([^|]{2,60}?)\s+\|\s+(\S.*)$/;
  // Judul generik "TWK 1", "TIU 2", "TKP 3" tampil sebagai "Latihan TWK 01" dst.; "SKD Campuran 1" (atau "Campuran 1" di program SKD)
  // tampil "Latihan SKD Campuran 01". Judul yang sudah spesifik (mis. "Pancasila & UUD 1945") tidak diubah. ID paket tetap.
  const namaTO = (j, program) => {
    const s = String(j == null ? "" : j), m = s.match(RE_TOPIK_JUDUL), n = (m ? m[2] : s).trim();
    const g = n.match(/^(TWK|TIU|TKP)\s*[-–.]?\s*0*(\d{1,3})$/i);
    if (g) return "Latihan " + g[1].toUpperCase() + " " + g[2].padStart(2, "0");
    const c = n.match(/^(SKD\s+)?Campuran\s*[-–.]?\s*0*(\d{1,3})$/i);
    if (c && (c[1] || String(program || "").toLowerCase() === "skd")) return "Latihan SKD Campuran " + c[2].padStart(2, "0");
    return m ? n : s;
  };
  // Judul kelompok topik Mini Try Out, disamakan dengan nama kategori di halaman Materi bila ada
  const namaTopik = (k, kategori) => {
    if (!SUBTES_PANJANG[k]) return k;
    const c = (kategori || []).find((x) => topikMini({ judul: x.nama, program: "SKD" }) === k);
    return (c && c.nama) || SUBTES_PANJANG[k];
  };
  // Teks soal untuk peserta: catatan untuk admin seperti "(Lihat gambar: TIU_Analogi_TO01_1.png)" tidak ditampilkan.
  const RE_CATATAN_GAMBAR = /[ \t]*\(\s*lihat\s+gambar\s*:[^)\n]*\)[ \t]*|[ \t]*\blihat\s+gambar\s*:\s*\S+\.(?:png|jpe?g|webp|gif|svg)\b[ \t]*/gi;
  const teksSoal = (s) => String(s == null ? "" : s).replace(RE_CATATAN_GAMBAR, " ").replace(/[ \t]+\n/g, "\n").replace(/\n{3,}/g, "\n\n").trim();
  // ======================= MathText: rumus LaTeX (KaTeX) =======================
  // Teks biasa dan rumus boleh bercampur dalam satu kolom. Delimiter: $…$ dan \(…\) (sebaris), $$…$$ dan \[…\] (baris sendiri).
  // Isi database tidak diubah: sintaks asli disimpan apa adanya dan hanya dirender di tampilan.
  // Keamanan: teks di luar rumus di-escape; rumus dirender KaTeX dengan trust:false, maxExpand & maxSize dibatasi.
  // Teks tanpa delimiter menghasilkan HTML yang sama persis dengan esc() (soal lama tidak berubah).
  // "\$" ditulis untuk tanda dolar biasa. "$" tunggal (mis. "$5 dan $10") tidak dianggap rumus.
  const MATH_MAKS = 2000;   // rumus lebih panjang dari ini tampil sebagai teks
  const KATEX_DIR = (() => {
    try { const s = document.currentScript && document.currentScript.src; if (s) return new URL("vendor/katex-0.19.1/", s).href; } catch (e) {}
    return "vendor/katex-0.19.1/";
  })();
  const adaMath = (s) => { s = String(s == null ? "" : s); return s.includes("$") || s.includes("\\(") || s.includes("\\["); };
  function pecahMath(src) {
    const s = String(src == null ? "" : src), out = []; let teks = "", i = 0;
    const dorong = (tex, d, raw) => { if (teks) out.push({ t: 0, v: teks }); teks = ""; out.push({ t: 1, tex, d, raw }); };
    while (i < s.length) {
      const c = s[i];
      if (c === "\\" && s[i + 1] === "$") { teks += "$"; i += 2; continue; }
      if (c === "\\" && (s[i + 1] === "(" || s[i + 1] === "[")) {
        const tutup = s[i + 1] === "(" ? "\\)" : "\\]", j = s.indexOf(tutup, i + 2);
        if (j > i + 2 && j - i <= MATH_MAKS) { dorong(s.slice(i + 2, j), s[i + 1] === "[", s.slice(i, j + 2)); i = j + 2; continue; }
      }
      if (c === "$" && s[i + 1] === "$") {
        const j = s.indexOf("$$", i + 2);
        if (j > i + 2 && j - i <= MATH_MAKS && s.slice(i + 2, j).trim()) { dorong(s.slice(i + 2, j), true, s.slice(i, j + 2)); i = j + 2; continue; }
      }
      if (c === "$" && s[i + 1] && !/\s/.test(s[i + 1]) && s[i + 1] !== "$") {
        // penutup: "$" yang tidak didahului spasi/backslash, tidak diikuti angka, dan masih dalam paragraf yang sama
        let j = i + 1, ok = -1;
        while ((j = s.indexOf("$", j)) > 0 && j - i <= MATH_MAKS) {
          if (s.slice(i, j).includes("\n\n")) break;
          if (s[j - 1] !== "\\" && !/\s/.test(s[j - 1]) && !/\d/.test(s[j + 1] || "") && s[j + 1] !== "$") { ok = j; break; }
          j++;
        }
        if (ok > 0) { dorong(s.slice(i + 1, ok), false, s.slice(i, ok + 1)); i = ok + 1; continue; }
      }
      teks += c; i++;
    }
    if (teks) out.push({ t: 0, v: teks });
    return out;
  }
  const memoMath = new Map();
  const OPSI_KATEX = { throwOnError: false, trust: false, strict: "ignore", maxExpand: 500, maxSize: 20, output: "htmlAndMathml", errorColor: "#B42318" };
  function htmlRumus(tex, d) {
    const k = (d ? "D" : "I") + tex;
    if (memoMath.has(k)) return memoMath.get(k);
    let h;
    try { h = window.katex.renderToString(tex, Object.assign({ displayMode: !!d }, OPSI_KATEX)); }
    catch (e) { h = `<span class="mt-galat" title="Rumus tidak bisa ditampilkan">${esc(tex)}</span>`; }
    if (memoMath.size > 800) memoMath.clear();
    memoMath.set(k, h);
    return h;
  }
  // MathText: teks (+ rumus) -> HTML aman. fmt = pengubah teks biasa (bawaan: esc), mis. untuk artikel materi.
  function mt(src, fmt) {
    fmt = fmt || esc;
    if (!adaMath(src)) return fmt(src);
    const seg = pecahMath(src);
    if (!seg.some((x) => x.t)) return fmt(seg.map((x) => x.v).join(""));
    const siap = !!window.katex;
    if (!siap) muatKatex();
    return seg.map((x, n) => {
      if (!x.t) {
        // rumus baris sendiri sudah membuat baris baru: buang satu baris kosong di sekitarnya agar jarak tidak dobel
        let v = x.v;
        if (seg[n + 1] && seg[n + 1].t && seg[n + 1].d) v = v.replace(/\n$/, "");
        if (seg[n - 1] && seg[n - 1].t && seg[n - 1].d) v = v.replace(/^\n/, "");
        return fmt(v);
      }
      const kls = "mt" + (x.d ? " mt-d" : "");
      return siap ? `<span class="${kls} mt-ok">${htmlRumus(x.tex, x.d)}</span>`
        : `<span class="${kls}" data-tex="${esc(x.tex)}">${esc(x.raw)}</span>`;
    }).join("");
  }
  // Potong teks untuk cuplikan tanpa memotong rumus di tengah (rumus utuh atau dilewati seluruhnya)
  function potongMath(src, n) {
    const s = String(src == null ? "" : src);
    if (s.length <= n) return s;
    if (!adaMath(s)) return s.slice(0, n - 1).trimEnd() + "…";
    let out = "";
    for (const x of pecahMath(s)) {
      const v = x.t ? x.raw : x.v.replace(/\$/g, "\\$");
      if (out.length + v.length <= n - 1) { out += v; continue; }
      if (!x.t) out += v.slice(0, n - 1 - out.length);
      break;
    }
    return out.trimEnd() + "…";
  }
  // ---------- Math Equation Editor (admin): toolbar template LaTeX di posisi kursor ----------
  // Penanda ‹…› = bagian yang langsung terpilih setelah disisipkan, agar admin tinggal mengetik penggantinya.
  const RUMUS_GRUP = [
    ["Pecahan", [["a/b", "Pecahan biasa", "\\frac{‹a›}{b}"], ["2 a/b", "Pecahan campuran", "‹2›\\frac{a}{b}"]]],
    ["Pangkat & akar", [["x²", "Pangkat", "x^{‹2›}"], ["x₁", "Subscript", "x_{‹1›}"], ["√x", "Akar kuadrat", "\\sqrt{‹x›}"], ["∛x", "Akar pangkat tiga", "\\sqrt[3]{‹x›}"], ["ⁿ√x", "Akar pangkat n", "\\sqrt[‹n›]{x}"]]],
    ["Operasi", [["×", "Kali", "\\times "], ["÷", "Bagi", "\\div "], ["±", "Plus minus", "\\pm "], ["·", "Titik kali", "\\cdot "], ["%", "Persen", "\\%"]]],
    ["Relasi", [["=", "Sama dengan", " = "], ["≠", "Tidak sama dengan", "\\neq "], ["≈", "Kira-kira", "\\approx "], ["<", "Kurang dari", " < "], [">", "Lebih dari", " > "], ["≤", "Kurang dari atau sama dengan", "\\le "], ["≥", "Lebih dari atau sama dengan", "\\ge "]]],
    ["Kurung", [["( )", "Kurung biasa", "\\left( ‹x› \\right)"], ["[ ]", "Kurung siku", "\\left[ ‹x› \\right]"], ["{ }", "Kurung kurawal", "\\left\\{ ‹x› \\right\\}"], ["|x|", "Nilai mutlak", "\\left| ‹x› \\right|"]]],
    ["Persamaan", [["ax+b", "Persamaan", "‹2x+5›=15"], ["{ ⋮", "Sistem persamaan", "\\begin{cases} ‹x+y=5› \\\\ x-y=1 \\end{cases}"], ["⊞", "Matriks 2×2", "\\begin{pmatrix} ‹a› & b \\\\ c & d \\end{pmatrix}"], ["¶", "Rumus di baris sendiri", "$$‹x›$$"]]],
    ["Geometri", [["∠", "Sudut", "\\angle "], ["△", "Segitiga", "\\triangle "], ["°", "Derajat", "^{\\circ}"], ["π", "Pi", "\\pi "], ["∥", "Sejajar", "\\parallel "], ["⊥", "Tegak lurus", "\\perp "], ["≅", "Kongruen", "\\cong "], ["∼", "Sebangun", "\\sim "]]],
  ];
  // posisi kursor sedang di dalam rumus? (hitung delimiter yang belum ditutup sebelum kursor)
  function dalamRumus(teks, pos) {
    const p = teks.slice(0, pos); let buka = "";
    for (let i = 0; i < p.length; i++) {
      const c = p[i], d = p[i + 1];
      if (c === "\\") {
        if (d === "$") { i++; continue; }
        if (!buka && (d === "(" || d === "[")) { buka = d; i++; continue; }
        if ((buka === "(" && d === ")") || (buka === "[" && d === "]")) { buka = ""; i++; continue; }
        i++; continue;
      }
      if (c === "$") {
        const dd = d === "$";
        if (!buka) buka = dd ? "$$" : "$";
        else if (buka === (dd ? "$$" : "$")) buka = "";
        if (dd) i++;
      }
    }
    return !!buka;
  }
  function sisipRumus(el, tpl) {
    if (!el) return;
    const a = el.selectionStart ?? el.value.length, b = el.selectionEnd ?? a, pilih = el.value.slice(a, b);
    let t = tpl;
    const baris = t.startsWith("$$");
    if (!baris && !dalamRumus(el.value, a)) t = "$" + t.trim() + "$";
    // teks yang dipilih admin menggantikan bagian ‹…› pertama
    let i = t.indexOf("‹"), j = t.indexOf("›");
    if (pilih && i > -1) { t = t.slice(0, i) + pilih + t.slice(j + 1); i = j = -1; }
    const bersih = t.replace(/[‹›]/g, "");
    el.setRangeText(bersih, a, b, "end");
    el.focus();
    if (i > -1) el.setSelectionRange(a + i, a + j - 1);
    el.dispatchEvent(new Event("input", { bubbles: true }));
  }
  // toolbar: elemen penampung; ambilTarget(): kolom teks yang terakhir difokuskan
  function editorRumus(toolbar, ambilTarget) {
    toolbar.classList.add("rumus-bar");
    toolbar.setAttribute("role", "toolbar");
    toolbar.setAttribute("aria-label", "Sisipkan rumus");
    toolbar.innerHTML = RUMUS_GRUP.map(([g, isi]) => `<div class="rumus-grup" role="group" aria-label="${esc(g)}"><span class="rumus-gl">${esc(g)}</span>${isi.map(([l, ket, tpl]) =>
      `<button type="button" class="rumus-btn" data-tpl="${esc(tpl)}" title="${esc(ket)}: ${esc(tpl.replace(/[‹›]/g, ""))}" aria-label="${esc(ket)}">${esc(l)}</button>`).join("")}</div>`).join("");
    // jangan curi fokus dari kolom teks saat tombol diklik
    toolbar.addEventListener("mousedown", (e) => { if (e.target.closest(".rumus-btn")) e.preventDefault(); });
    toolbar.addEventListener("click", (e) => { const btn = e.target.closest(".rumus-btn"); if (btn) sisipRumus(ambilTarget(), btn.dataset.tpl); });
    muatKatex();
  }
  const CONTOH_RUMUS = [
    ["Pecahan biasa", "$\\frac{3}{5}$"], ["Pecahan campuran", "$2\\frac{3}{4}$"], ["Akar kuadrat", "$\\sqrt{144}$"],
    ["Akar pangkat tiga", "$\\sqrt[3]{27}$"], ["Pangkat", "$x^{2}$"], ["Subscript", "$U_{n}$"], ["Persamaan", "$2x+5=15$"],
    ["Operasi pecahan", "$\\frac{3}{4}+\\frac{2}{5}$"], ["Kali & bagi", "$12 \\times 3 \\div 4$"], ["Pertidaksamaan", "$x \\le 5$, $y \\ge 2$, $a \\neq b$"],
    ["Persen", "$25\\%$"], ["Sudut & derajat", "$\\angle ABC = 90^{\\circ}$"], ["Matriks", "$\\begin{pmatrix} 1 & 2 \\\\ 3 & 4 \\end{pmatrix}$"],
    ["Rumus di baris sendiri", "$$L = \\frac{1}{2} \\times a \\times t$$"], ["Tanda dolar biasa (bukan rumus)", "\\$5"],
  ];
  function panduanRumus() {
    return `<div class="tbl-wrap"><table class="rumus-panduan"><thead><tr><th>Jenis</th><th>Tulis di sel</th><th>Tampil</th></tr></thead><tbody>${CONTOH_RUMUS.map(([n, src]) =>
      `<tr><td>${esc(n)}</td><td><code>${esc(src)}</code></td><td>${mt(src)}</td></tr>`).join("")}</tbody></table></div>`;
  }
  // Daftar rumus yang sintaksnya salah (untuk peringatan admin; peserta tetap melihat rumus berwarna merah, halaman tidak rusak)
  function cekRumus(src) {
    if (!window.katex || !adaMath(src)) return [];
    return pecahMath(src).filter((x) => x.t).map((x) => {
      try { window.katex.renderToString(x.tex, Object.assign({}, OPSI_KATEX, { throwOnError: true, displayMode: x.d })); return null; }
      catch (e) { return { raw: x.raw, pesan: String(e && e.message || e).replace(/^KaTeX parse error:\s*/, "") }; }
    }).filter(Boolean);
  }
  let janjiKatex = null;
  function muatKatex() {
    if (window.katex) return Promise.resolve(true);
    if (janjiKatex) return janjiKatex;
    janjiKatex = new Promise((ok) => {
      if (!document.querySelector("link[data-katex]")) {
        const l = document.createElement("link"); l.rel = "stylesheet"; l.href = KATEX_DIR + "katex.min.css"; l.dataset.katex = "1"; document.head.appendChild(l);
      }
      const sc = document.createElement("script"); sc.src = KATEX_DIR + "katex.min.js"; sc.async = true;
      sc.onload = () => { ok(true); renderMath(document.body); };
      sc.onerror = () => { janjiKatex = null; ok(false); };   // gagal dimuat: rumus tetap tampil sebagai teks aslinya
      document.head.appendChild(sc);
    });
    return janjiKatex;
  }
  // Muat KaTeX lebih dulu bila ada teks yang berisi rumus (dipakai sebelum soal pertama tampil, supaya tidak berkedip)
  function siapMath(daftar) {
    if (!(daftar || []).some(adaMath)) return Promise.resolve(false);
    // jaringan lambat: jangan tahan soal lebih dari 3 detik; rumus dirender begitu KaTeX tiba
    return Promise.race([muatKatex(), new Promise((ok) => setTimeout(() => ok(false), 3000))]);
  }
  // Render placeholder rumus yang belum dirender di dalam root
  function renderMath(root) {
    if (!root || !window.katex) return;
    const el = root.classList && root.classList.contains("mt") && !root.classList.contains("mt-ok") ? [root] : [...(root.querySelectorAll ? root.querySelectorAll(".mt:not(.mt-ok)") : [])];
    el.forEach((x) => { if (x.dataset.tex == null) return; x.innerHTML = htmlRumus(x.dataset.tex, x.classList.contains("mt-d")); x.classList.add("mt-ok"); x.removeAttribute("data-tex"); });
    if (el.length) cekLebar(el);
  }
  // Rumus sebaris yang lebih lebar dari kolomnya digulir menyamping (halaman tidak ikut melebar)
  function cekLebar(daftar) {
    requestAnimationFrame(() => {
      const vw = document.documentElement.clientWidth;
      daftar.forEach((x) => {
        if (x.classList.contains("mt-d") || !x.parentElement || !x.isConnected) return;
        const p = x.parentElement, batas = Math.min(p.clientWidth, vw - Math.max(0, p.getBoundingClientRect().left) - 12);
        if (batas > 0 && Math.max(x.scrollWidth, x.getBoundingClientRect().width) > batas + 1) x.classList.add("mt-lebar");
      });
    });
  }
  const punyaRumus = (s) => adaMath(s) && pecahMath(s).some((x) => x.t);
  const adaCatatanGambar = (s) => { RE_CATATAN_GAMBAR.lastIndex = 0; const r = RE_CATATAN_GAMBAR.test(String(s || "")); RE_CATATAN_GAMBAR.lastIndex = 0; return r; };

  // urutan subtes untuk tampilan: TWK, TIU, TKP dulu, sisanya sesuai abjad
  function urutSubtes(keys) {
    const u = ["TWK", "TIU", "TKP"];
    return keys.slice().sort((a, b) => {
      const ia = u.indexOf(a), ib = u.indexOf(b);
      if (ia > -1 || ib > -1) return (ia < 0 ? 99 : ia) - (ib < 0 ? 99 : ib);
      return a.localeCompare(b);
    });
  }

  // ikon garis konsisten (stroke 2)
  const IK = {
    home: '<path d="M3 11l9-8 9 8"/><path d="M5 10v10h14V10"/>',
    search: '<circle cx="11" cy="11" r="7"/><path d="M20 20l-3.5-3.5"/>',
    up: '<path d="M12 19V5M6 11l6-6 6 6"/>',
    phone: '<path d="M21 12a9 9 0 01-13.6 7.7L3 21l1.3-4.4A9 9 0 1121 12z"/><path d="M9 9.5c.5 2 2 3.5 5 5l1.5-1.5 2 1-1 2c-4 0-8-4-8-8l2-1 1 2z"/>',
    menu: '<path d="M4 6h16M4 12h16M4 18h16"/>',
    eye: '<path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/>',
    down: '<path d="M12 5v14M6 13l6 6 6-6"/>',
    trash: '<path d="M4 7h16M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3"/>',
    bolt: '<path d="M13 2L4 14h7l-1 8 9-12h-7z"/>',
    clipboard: '<rect x="5" y="5" width="14" height="16" rx="2"/><rect x="9" y="3" width="6" height="4" rx="1"/><path d="M9 12h6M9 16h6"/>',
    gift: '<rect x="3" y="8" width="18" height="4" rx="1"/><path d="M5 12v9h14v-9M12 8v13M12 8S10 3 7.5 4.5 9 8 12 8zM12 8s2-5 4.5-3.5S15 8 12 8z"/>',
    book: '<path d="M4 4h10a4 4 0 014 4v12H8a4 4 0 01-4-4z"/><path d="M8 20V8"/>',
    scale: '<path d="M12 3v18M5 7h14M5 7l-3 7a3 3 0 006 0zM19 7l-3 7a3 3 0 006 0z"/>',
    file: '<path d="M6 3h8l4 4v14H6z"/><path d="M14 3v4h4M9 13h6M9 17h6"/>',
    trophy: '<path d="M8 4h8v5a4 4 0 01-8 0zM8 6H4v1a3 3 0 003 3M16 6h4v1a3 3 0 01-3 3M12 13v4M8 21h8M10 17h4"/>',
    user: '<circle cx="12" cy="8" r="4"/><path d="M4 21a8 8 0 0116 0"/>',
    ticket: '<path d="M3 8a2 2 0 002-2h14a2 2 0 002 2v2a2 2 0 000 4v2a2 2 0 00-2 2H5a2 2 0 00-2-2v-2a2 2 0 000-4z"/><path d="M13 6v12" stroke-dasharray="2 2"/>',
    clock: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
    list: '<path d="M8 6h12M8 12h12M8 18h12M4 6h.01M4 12h.01M4 18h.01"/>',
    cal: '<rect x="3" y="5" width="18" height="16" rx="2"/><path d="M3 10h18M8 3v4M16 3v4"/>',
    check: '<circle cx="12" cy="12" r="9"/><path d="M8 12l3 3 5-6"/>',
    play: '<circle cx="12" cy="12" r="9"/><path d="M10 8.5l5 3.5-5 3.5z"/>',
    lock: '<rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V7a4 4 0 018 0v4"/>',
    chart: '<path d="M4 20V10M10 20V4M16 20v-8M22 20H2"/>',
    star: '<path d="M12 3l2.7 5.6 6.1.9-4.4 4.3 1 6.1L12 17l-5.4 2.9 1-6.1L3.2 9.5l6.1-.9z"/>',
    out: '<path d="M10 4H5v16h5M15 8l4 4-4 4M19 12H9"/>',
    shield: '<path d="M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z"/>',
    info: '<circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 8h.01"/>',
    flag: '<path d="M5 21V4M5 4h11l-2 4 2 4H5"/>',
    video: '<rect x="3" y="5" width="14" height="14" rx="2"/><path d="M17 10l4-2v8l-4-2"/>',
    text: '<path d="M4 6h16M4 10h16M4 14h10M4 18h12"/>',
    grad: '<path d="M22 10 12 5 2 10l10 5 10-5z"/><path d="M6 12v5c3 2 9 2 12 0v-5"/>',
    layers: '<path d="m12 2 9 5-9 5-9-5z"/><path d="m3 12 9 5 9-5"/><path d="m3 17 9 5 9-5"/>',
    panel: '<rect x="3" y="4" width="18" height="16" rx="2"/><path d="M9 4v16"/>',
    moon: '<path d="M21 12.8A9 9 0 1111.2 3a7 7 0 009.8 9.8z"/>',
    edit: '<path d="M4 20h4L19 9l-4-4L4 16z"/><path d="M13 7l4 4"/>',
    minus: '<path d="M5 12h14"/>',
    plus: '<path d="M12 5v14M5 12h14"/>',
    centang: '<path d="M5 12.5l4.5 4.5L19 7.5"/>',
    sun: '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/>',
  };
  const ico = (n) => '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + (IK[n] || "") + "</svg>";

  // ---------- Mode malam / siang ----------
  // Tombol apa pun dengan atribut data-tema-btn menjadi pengalih. Isinya: ikon (.tm-ico) dan teks (.tm-teks, boleh tidak ada).
  const temaGelap = () => document.documentElement.classList.contains("gelap");
  function segarkanTombolTema() {
    const g = temaGelap();
    document.querySelectorAll("[data-tema-btn]").forEach((b) => {
      const label = g ? "Mode siang" : "Mode malam";
      if (b.getAttribute("role") === "switch") {
        // geser kanan = siang, geser kiri = malam
        b.setAttribute("aria-checked", String(!g));
        b.setAttribute("aria-label", "Mode siang");
        b.title = g ? "Mode malam aktif. Geser ke kanan untuk mode siang" : "Mode siang aktif. Geser ke kiri untuk mode malam";
      } else {
        b.setAttribute("aria-label", "Ganti ke " + label.toLowerCase());
        b.setAttribute("aria-pressed", String(g));
      }
      if (b.hasAttribute("data-tip")) b.setAttribute("data-tip", label);
      const i = b.querySelector(".tm-ico"), t = b.querySelector(".tm-teks");
      if (i) i.innerHTML = ico(g ? "sun" : "moon");
      if (t) t.textContent = label;
    });
    const m = document.querySelector('meta[name="theme-color"]');
    if (m) m.setAttribute("content", g ? "#0B1220" : "#ffffff");
  }
  function aturTema(gelap) {
    document.documentElement.classList.toggle("gelap", gelap);
    try { localStorage.setItem("cb_tema", gelap ? "gelap" : "terang"); } catch (e) {}
    segarkanTombolTema();
  }
  document.addEventListener("click", (e) => {
    const b = e.target.closest && e.target.closest("[data-tema-btn]");
    if (b) { e.preventDefault(); aturTema(!temaGelap()); }
  });
  document.addEventListener("DOMContentLoaded", segarkanTombolTema);
  // ---------- Perlindungan soal: tidak bisa diblok, disalin, klik kanan, atau dicetak ----------
  // Berlaku untuk elemen dengan class "tanpa-salin" (soal ujian dan halaman pembahasan).
  const diLindungi = (n) => !!(n && (n.nodeType === 1 ? n : n.parentElement) && (n.nodeType === 1 ? n : n.parentElement).closest(".tanpa-salin"));
  ["copy", "cut"].forEach((jenis) => document.addEventListener(jenis, (e) => {
    const sel = document.getSelection && document.getSelection();
    if (diLindungi(e.target) || (sel && (diLindungi(sel.anchorNode) || diLindungi(sel.focusNode)))) {
      e.preventDefault();
      if (window.App && App.toast) App.toast("Soal dan pembahasan tidak dapat disalin");
    }
  }, true));
  ["contextmenu", "dragstart", "selectstart"].forEach((jenis) => document.addEventListener(jenis, (e) => {
    if (diLindungi(e.target)) e.preventDefault();
  }, true));

  const tombolTema = (kelas, teks) => '<button type="button" class="' + kelas + '" data-tema-btn' + (teks === "tip" ? ' data-tip=""' : "") + '><span class="tm-ico"></span>' +
    (teks ? '<span class="tm-teks' + (teks === "tip" ? " sb-teks" : "") + '"></span>' : "") + "</button>";

  const jenisLabel = (j) => (j === "MINI" ? "Mini Try Out" : j);
  const badgeJenis = (j) => '<span class="badge ' + (j === "SKB" ? "b-skb" : j === "MINI" ? "b-mini" : "b-skd") + '">' + esc(jenisLabel(j)) + "</span>";


  // ---------- Program (SKD / SKB Hukum / Psikotes) ----------
  const PROGRAM = {
    skd: { kode: "SKD", nama: "SKD", panjang: "Seleksi Kompetensi Dasar", sub: "TWK, TIU, TKP" },
    skb: { kode: "SKB", nama: "SKB Hukum", panjang: "Seleksi Kompetensi Bidang Hukum", sub: "Hukum Perdata, Pidana, Tata Negara, dan lainnya" },
    psi: { kode: "PSI", nama: "Psikotes + TPA", panjang: "Latihan Psikotes dan TPA", sub: "Kraepelin, Pauli, verbal, numerik, dan lainnya" },
  };
  const keyProgram = (v) => { v = String(v || "").toLowerCase(); return PROGRAM[v] ? v : null; };
  // Psikotes hanya punya halaman tes dan halaman paket; di halaman lain dipakai program SKD atau SKB Hukum
  const halamanPsi = () => /\/(paket|psikotes)(\.html)?$/.test(location.pathname);
  // urutan: ?program= di URL, pilihan terakhir, minat di profil, lalu SKD
  function programAktif(prof) {
    let p = keyProgram(param("program"));
    if (p === "psi") { if (halamanPsi()) return p; p = null; }
    if (!p && param("jenis") === "SKB") p = "skb";
    // pratinjau kartu di halaman admin tidak mengubah program pilihan admin
    if (p) { if (param("pratinjau") !== "kartu") try { localStorage.setItem("cb_program", p); } catch (e) {} return p; }
    try { p = keyProgram(localStorage.getItem("cb_program")); } catch (e) {}
    if (p) return p;
    return prof && prof.program_minat === "SKB" ? "skb" : "skd";
  }
  // program SKD/SKB terakhir, untuk menu utama saat berada di Psikotes
  function programUtama() { let p = null; try { p = keyProgram(localStorage.getItem("cb_program")); } catch (e) {} return p === "skb" ? "skb" : "skd"; }
  function simpanProgram(p) { if (p === "psi") return; try { localStorage.setItem("cb_program", keyProgram(p) || "skd"); } catch (e) {} }
  function pasangTema(p) {
    p = keyProgram(p) || "skd";
    document.body.classList.remove("tema-skd", "tema-skb", "tema-psi");
    document.body.classList.add("tema-" + p);
    return p;
  }
  const programDariKode = (kode) => ({ SKB: "skb", PSI: "psi" }[String(kode || "").toUpperCase()] || "skd");


  // ---------- WhatsApp admin ----------
  function nomorWa() {
    let d = String(K.WHATSAPP || "").replace(/\D/g, "");
    if (d.startsWith("0")) d = "62" + d.slice(1); else if (d.startsWith("8")) d = "62" + d;
    return /^628\d{7,12}$/.test(d) ? d : "";
  }
  function waLink(pesan) { const n = nomorWa(); return n ? "https://wa.me/" + n + "?text=" + encodeURIComponent(pesan || K.WA_PESAN || "") : ""; }
  const WA_SVG = '<svg viewBox="0 0 32 32" aria-hidden="true" fill="currentColor"><path d="M16 3a13 13 0 00-11.2 19.6L3 29l6.6-1.7A13 13 0 1016 3zm0 23.6a10.6 10.6 0 01-5.4-1.5l-.4-.2-3.9 1 1-3.8-.2-.4A10.6 10.6 0 1116 26.6zm5.8-7.9c-.3-.2-1.9-.9-2.2-1s-.5-.2-.7.2-.8 1-1 1.2-.4.2-.7.1a8.7 8.7 0 01-2.6-1.6 9.6 9.6 0 01-1.8-2.2c-.2-.3 0-.5.1-.7l.5-.6.3-.5a.6.6 0 000-.6l-1-2.4c-.3-.6-.5-.5-.7-.5h-.6a1.2 1.2 0 00-.9.4 3.6 3.6 0 00-1.1 2.7 6.3 6.3 0 001.3 3.3 14.3 14.3 0 005.5 4.9c2 .9 2.8.9 3.8.8a3.2 3.2 0 002.1-1.5 2.6 2.6 0 00.2-1.5c-.1-.1-.3-.2-.6-.3z"/></svg>';
  // Tombol bantuan WhatsApp sekarang ada di topbar (kiri tombol mode). Tombol melayang lama dihapus.
  const waTampil = () => !!waLink() && !/admin\.html|ujian\.html/.test(location.pathname);
  const tombolWa = () => waTampil() ? '<a class="tb-wa" href="' + esc(waLink()) + '" target="_blank" rel="noopener" aria-label="Butuh bantuan? Chat admin lewat WhatsApp" title="Chat admin lewat WhatsApp">' + WA_SVG + '<span>Bantuan</span></a>' : "";
  const tombolSwitch = () => '<button type="button" class="tema-switch" role="switch" data-tema-btn><span class="ts-knob" aria-hidden="true"><span class="ts-sun">' + ico("sun") + '</span><span class="ts-moon">' + ico("moon") + '</span></span></button>';
  function pasangWa() {
    const b = document.getElementById("waFloat"); if (b) b.remove();
  }

  // Pemilih program (SKD / SKB Hukum): tetap di halaman setara, parameter lain dipertahankan
  // kecuali m (materi tertentu) dan t (paket tertentu) yang hanya berlaku untuk satu program.
  // Psikotes tidak ada di pemilih atas: masuknya lewat sidebar (di HP lewat menu profil). Dari halaman Psikotes, pemilih ini membawa ke Dashboard program.
  function alamatProgram(k, hal) {
    if (hal === "psikotes.html") return "dashboard.html?program=" + k;
    const u = new URLSearchParams(location.search); u.delete("m"); u.delete("t"); u.delete("topik"); u.set("program", k);
    return hal + "?" + u.toString();
  }
  function pemilihProgram(prog, path, kelas) {
    return '<nav class="prog-seg ' + kelas + '" aria-label="Pilih program">' + ["skd", "skb"].map((k) => {
      return '<a href="' + esc(alamatProgram(k, path)) + '" data-prog="' + k + '" class="ps-' + k + (k === prog ? " on" : "") + '"' + (k === prog ? ' aria-current="true"' : "") + '><span class="ps-dot" aria-hidden="true"></span>' + PROGRAM[k].nama + "</a>";
    }).join("") + "</nav>";
  }

  // perbarui tautan pemilih program setelah halaman mengubah URL tanpa muat ulang (tab, filter, cari)
  function segarkanPemilihProgram() {
    const hal = location.pathname.split("/").pop() || "index.html";
    document.querySelectorAll(".prog-seg a[data-prog]").forEach((a) => {
      a.href = alamatProgram(a.dataset.prog, hal);
    });
  }

  async function topbar(el, opts) {
    opts = opts || {};
    const s = opts.sesi !== undefined ? opts.sesi : await sesi();
    const path = location.pathname.split("/").pop() || "index.html";
    const cur = (ok) => (ok ? ' aria-current="page"' : "");
    const nama = (opts.nama || (s && s.user && (s.user.user_metadata && (s.user.user_metadata.full_name || s.user.user_metadata.name))) || (s && s.user && s.user.email) || "?");
    const inisial = String(nama).trim().charAt(0).toUpperCase() || "?";
    const prog = keyProgram(opts.program);
    const q = prog ? "?program=" + prog : "";
    const v = param("v") || "";
    // tautan lama dashboard.html?t=<paket> atau #tryout (tanpa v) dibuka di halaman Try Out
    const keTryout = !["tryout", "riwayat"].includes(v) && (location.hash === "#tryout" || !!param("t"));
    // opts.adminShell: halaman admin memakai bilah atas sendiri (breadcrumb, cari, Peserta) tanpa navigasi peserta
    const bg = param("bagian") || "", psi = "psikotes.html?program=psi", diPsi = path === "psikotes.html", lap = bg === "laporan" || !!param("laporan"), riw = bg === "riwayat" || !!param("hasil");
    // menu utama satu program: Dashboard, Materi, Try Out, Riwayat, Ranking.
    // "Try Out" = dashboard.html?v=tryout (tab Mini Try Out / Try Out Lengkap); tautan lama tetap berlaku
    // dan menu tetap aktif di kedua tab (tipe= tidak ikut diperiksa).
    const menuProgram = (g) => {
      const gq = g ? "?program=" + g : "", gv = (x) => (g ? "?program=" + g + "&v=" + x : "?v=" + x);
      return [
        ["dashboard.html" + gq, "home", "Dashboard", path === "dashboard.html" && !v && !keTryout],
        ["materi.html" + gq, "book", "Materi", path === "materi.html"],
        ["dashboard.html" + gv("tryout"), "clipboard", "Try Out", path === "dashboard.html" && (v === "tryout" || keTryout)],
        ["dashboard.html" + gv("riwayat"), "clock", "Riwayat", (path === "dashboard.html" && v === "riwayat") || path === "hasil.html" || path === "latihan.html"],
        ["ranking.html" + gq, "trophy", "Ranking", path === "ranking.html"],
      ];
    };
    const items = opts.adminShell ? [] : s && prog === "psi"
      ? [
          [psi, "edit", "Tes", diPsi && !lap && !riw],
          [psi + "&bagian=laporan", "chart", "Laporan", diPsi && lap],
          [psi + "&bagian=riwayat", "clock", "Riwayat", diPsi && riw],
          ["paket.html" + q, "ticket", "Paket", path === "paket.html", true],   // hanya di bilah bawah HP; di sidebar sudah ada Paket & Pembelian
        ]
      : s
      ? menuProgram(prog)
      : [
          ["index.html#program", "book", "Program", false],
          ["index.html#tryout", "file", "Try Out", false],
          ["ranking.html", "trophy", "Ranking", path === "ranking.html"],
          ["paket.html", "ticket", "Harga", path === "paket.html"],
        ];
    el.innerHTML =
      '<div class="wrap"><a class="brand" href="' + (s ? "dashboard.html" : "index.html") + '" aria-label="' + esc(K.NAMA_SITUS) + '"><img class="brand-logo" src="logo-sm.png" alt="' + esc(K.NAMA_SITUS) + '" width="75" height="40"></a>' +
      (opts.adminKiri || "") +
      (s && prog ? (opts.switcher !== false ? pemilihProgram(prog, path, "tb-prog") : '<div class="tb-ctx"><span class="tb-dot"></span>Program ' + PROGRAM[prog].nama + "</div>") : "") +
      '<nav class="topnav" aria-label="Navigasi utama">' +
      items.filter((i) => !i[4]).map((i) => '<a href="' + i[0] + '"' + cur(i[3]) + ' class="nav-text">' + i[2] + "</a>").join("") +
      '<div class="tb-aksi">' + (opts.adminKanan || "") + (opts.adminShell ? "" : tombolWa()) + tombolSwitch() +
      (s
        ? '<div class="menu-wrap"><button class="avatar" id="btnAvatar" aria-haspopup="true" aria-expanded="false" aria-label="Menu profil">' + esc(inisial) + "</button>" +
          '<div class="menu hidden" id="menuProfil" role="menu"><div class="who">' + esc(nama) + "</div>" +
          '<a href="dashboard.html' + q + '#profil" role="menuitem">' + ico("user") + "Profil &amp; privasi</a>" +
          '<a href="paket.html' + q + '" role="menuitem">' + ico("ticket") + "Paket &amp; Pembelian</a>" +
          // layar tanpa sidebar: pintu masuk Psikotes ada di sini
          (prog ? '<a href="psikotes.html?program=psi" role="menuitem" class="menu-psi"' + cur(diPsi) + ">" + ico("edit") + "Psikotes + TPA</a>" : "") +
          (opts.admin ? '<a href="admin.html" role="menuitem">' + ico("shield") + "Admin</a>" : "") +
          '<button id="btnKeluar" role="menuitem">' + ico("out") + "Keluar</button></div></div>"
        : path === "masuk.html" ? "" : '<a href="masuk.html" class="btn btn-amber btn-sm">Masuk</a>') +
      "</div></nav></div>";
    // navigasi bawah untuk HP (hanya bila sudah masuk)
    let bn = document.getElementById("bottomnav");
    if (bn) bn.remove();
    if (s && !opts.adminShell) {
      bn = document.createElement("nav");
      bn.id = "bottomnav"; bn.className = "bottomnav"; bn.setAttribute("aria-label", "Navigasi bawah");
      bn.innerHTML = items.map((i) => '<a href="' + i[0] + '"' + cur(i[3]) + ">" + ico(i[1]) + i[2] + "</a>").join("");
      document.body.appendChild(bn);
      document.body.classList.add("has-bottomnav");
    }
    pasangWa();
    // sidebar kiri untuk laptop/desktop (setelah masuk). Di HP disembunyikan lewat CSS.
    let sb = document.getElementById("sidebar");
    if (sb) sb.remove();
    document.body.classList.remove("has-sidebar");
    if (s && opts.sidebar !== false) {
      const sbItem = (i) => '<a href="' + i[0] + '"' + cur(i[3]) + ' data-tip="' + i[2] + '">' + ico(i[1]) + '<span class="sb-teks">' + i[2] + "</span></a>";
      let mini = false; try { mini = localStorage.getItem("cb_sidebar") === "mini"; } catch (e) {}
      sb = document.createElement("aside");
      sb.id = "sidebar"; sb.className = "sidebar"; sb.setAttribute("aria-label", "Navigasi samping");
      sb.innerHTML =
        '<div class="sb-head"><a class="sb-brand" href="dashboard.html"><img src="logo-sm.png" alt="' + esc(K.NAMA_SITUS) + '" width="75" height="40"></a>' +
        '<button type="button" class="sb-toggle" id="sbToggle" aria-controls="sidebar"></button></div>' +
        // pemilih program dipindah ke bagian atas (topbar); sidebar berisi menu utama dan akun
        '<nav class="sb-nav sb-utama" aria-label="Menu utama">' + (prog === "psi" ? menuProgram(programUtama()) : items).map(sbItem).join("") + "</nav>" +
        // Psikotes: di bawah menu utama; rinciannya terbuka saat berada di Psikotes
        (prog ? '<hr class="sb-garis" aria-hidden="true"><nav class="sb-nav" aria-label="Psikotes"><a href="' + psi + '" class="sb-psi' + (prog === "psi" ? " buka" : "") + '"' + (diPsi && !lap && !riw ? ' aria-current="page"' : "") + ' data-tip="Psikotes + TPA">' + ico("edit") + '<span class="sb-teks">Psikotes + TPA</span></a>' +
          (prog === "psi" ? items.filter((i) => !i[4]).slice(1).map((i) => sbItem(i).replace("<a ", '<a class="sb-anak" ')).join("") : "") + "</nav>" : "") +
        '<hr class="sb-garis" aria-hidden="true"><nav class="sb-nav" aria-label="Akun">' +
        sbItem(["paket.html" + q, "ticket", "Paket &amp; Pembelian", path === "paket.html"]) +
        sbItem(["dashboard.html" + q + "#profil", "user", "Profil &amp; privasi", false]) +
        (opts.admin ? sbItem(["admin.html", "shield", "Admin", path === "admin.html"]) : "") + "</nav>" +
        '<div class="sb-foot">' +
        '<button class="sb-out" id="sbKeluar" data-tip="Keluar">' + ico("out") + '<span class="sb-teks">Keluar</span></button></div>';
      document.body.appendChild(sb);
      document.body.classList.add("has-sidebar");
      // buka/tutup sidebar; pilihan diingat di perangkat ini
      const tg = sb.querySelector("#sbToggle");
      const aturMini = (v, simpan) => {
        mini = v; document.body.classList.toggle("sb-mini", v);
        tg.setAttribute("aria-expanded", String(!v));
        tg.setAttribute("aria-label", v ? "Buka menu samping" : "Tutup menu samping");
        tg.setAttribute("data-tip", v ? "Buka menu" : "Tutup menu");
        tg.innerHTML = ico("panel");
        if (simpan) try { localStorage.setItem("cb_sidebar", v ? "mini" : "penuh"); } catch (e) {}
      };
      aturMini(mini, false);
      // animasi hanya saat tombol ditekan, supaya halaman tidak bergeser ketika dimuat
      tg.onclick = () => { document.body.classList.add("sb-anim"); aturMini(!mini, true); clearTimeout(tg._t); tg._t = setTimeout(() => document.body.classList.remove("sb-anim"), 320); };
      sb.querySelector("#sbKeluar").onclick = keluar;
      // tombol Kembali setelah keluar menampilkan salinan halaman lama; muat ulang supaya menu ikut hilang
      if (!topbar.jaga) { topbar.jaga = true; addEventListener("pageshow", async (e) => { if (e.persisted && !(await sesi())) location.reload(); }); }
      sb.querySelectorAll("[data-prog]").forEach((a) => a.addEventListener("click", () => simpanProgram(a.dataset.prog)));
    }
    // tab program besar di bawah navbar (halaman per program)
    let pt = document.getElementById("progTabs");
    if (pt) pt.remove();
    if (s && prog && opts.switcher !== false) {
      pt = document.createElement("div");
      pt.id = "progTabs"; pt.className = "prog-tabs";
      pt.innerHTML = '<div class="wrap">' + pemilihProgram(prog, path, "pt-seg") + "</div>";
      el.insertAdjacentElement("afterend", pt);
    }
    document.querySelectorAll("#progTabs [data-prog], .tb-prog [data-prog]").forEach((a) => a.addEventListener("click", () => simpanProgram(a.dataset.prog)));
    document.documentElement.classList.remove("pra-sb", "pra-sb-mini");
    segarkanTombolTema();
    const b = el.querySelector("#btnKeluar");
    if (b) b.onclick = keluar;
    const av = el.querySelector("#btnAvatar"), mn = el.querySelector("#menuProfil");
    if (av) {
      const tutup = () => { mn.classList.add("hidden"); av.setAttribute("aria-expanded", "false"); };
      av.onclick = (e) => { e.stopPropagation(); const buka = mn.classList.toggle("hidden") === false; av.setAttribute("aria-expanded", String(buka)); };
      document.addEventListener("click", (e) => { if (!el.contains(e.target)) tutup(); });
      document.addEventListener("keydown", (e) => { if (e.key === "Escape" && !mn.classList.contains("hidden")) { tutup(); av.focus(); } });
    }
  }

  function footer(el) {
    // Footer lengkap di semua halaman. Setelah masuk, tautan mengarah ke halaman aplikasi.
    const hlm = location.pathname.split("/").pop() || "index.html";
    const diApp = hlm !== "index.html" && (document.body.classList.contains("has-sidebar") || document.body.classList.contains("has-bottomnav"));
    el.classList.remove("site-foot-ringkas");
    const tautan = diApp
      ? `<a href="dashboard.html">Dashboard</a><br><a href="materi.html">Materi</a><br><a href="dashboard.html?v=tryout">Try Out</a><br><a href="dashboard.html?v=riwayat">Riwayat</a><br><a href="ranking.html">Ranking</a><br><a href="paket.html">Paket &amp; Pembelian</a><br><a href="index.html#faq">FAQ</a>`
      : `<a href="index.html#tryout">Try Out</a><br><a href="paket.html">Harga paket</a><br><a href="ranking.html">Ranking</a><br><a href="index.html#faq">FAQ</a>`;
    el.innerHTML = `<div class="wrap">
      <div class="foot-grid">
        <div><div class="brand" style="color:#fff"><img class="brand-logo" src="logo-sm.png" alt="${esc(K.NAMA_SITUS)}" width="75" height="40"></div>
          <p class="small" style="margin-top:10px">Platform latihan mandiri untuk persiapan CPNS. Bukan lembaga resmi dan tidak berafiliasi dengan BKN atau instansi pemerintah mana pun.</p></div>
        <div class="small"><b style="color:#fff">Tautan</b><br>${tautan}</div>
        <div class="small"><b style="color:#fff">Informasi</b><br><a href="privasi.html">Kebijakan Privasi</a><br><a href="syarat.html">Syarat & Ketentuan</a><br>${waLink() ? `<a href="${esc(waLink())}" target="_blank" rel="noopener">WhatsApp admin</a><br>` : ""}<a href="${esc(K.INSTAGRAM)}" target="_blank" rel="noopener">Instagram</a></div>
      </div>
      <p class="small" style="margin-top:20px;opacity:.85">Soal disusun berdasarkan kisi-kisi dan laporan pengalaman peserta (FR), bukan soal resmi atau bocoran.</p>
    </div>`;
  }

  const PROVINSI = ["Aceh","Sumatera Utara","Sumatera Barat","Riau","Kepulauan Riau","Jambi","Sumatera Selatan","Kepulauan Bangka Belitung","Bengkulu","Lampung","DKI Jakarta","Jawa Barat","Banten","Jawa Tengah","DI Yogyakarta","Jawa Timur","Bali","Nusa Tenggara Barat","Nusa Tenggara Timur","Kalimantan Barat","Kalimantan Tengah","Kalimantan Selatan","Kalimantan Timur","Kalimantan Utara","Sulawesi Utara","Gorontalo","Sulawesi Tengah","Sulawesi Barat","Sulawesi Selatan","Sulawesi Tenggara","Maluku","Maluku Utara","Papua","Papua Barat","Papua Barat Daya","Papua Selatan","Papua Tengah","Papua Pegunungan"];

  const DISCLAIMER_RANKING = "Ranking ini hanya membandingkan pengguna CPNS Berhasil yang mengerjakan paket yang sama. Bukan peringkat resmi pemerintah, bukan seluruh peserta CPNS Indonesia, dan bukan prediksi kelulusan.";


  // tombol lihat/sembunyikan password untuk semua kolom password
  const MATA = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/></svg>';
  const MATA_TUTUP = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M3 3l18 18M10.6 5.1A10.8 10.8 0 0112 5c6.5 0 10 7 10 7a17.6 17.6 0 01-3.2 4.1M6.6 6.6A17.4 17.4 0 002 12s3.5 7 10 7a9.9 9.9 0 005.4-1.6M9.9 9.9a3 3 0 004.2 4.2"/></svg>';
  function pasangLihatPassword() {
    document.querySelectorAll('input[type="password"]:not([data-pw])').forEach((inp) => {
      inp.dataset.pw = "1";
      const w = document.createElement("span"); w.className = "pw";
      inp.parentNode.insertBefore(w, inp); w.appendChild(inp);
      const b = document.createElement("button");
      b.type = "button"; b.className = "pw-btn"; b.setAttribute("aria-label", "Tampilkan password"); b.setAttribute("aria-pressed", "false");
      b.innerHTML = MATA;
      b.onclick = () => {
        const lihat = inp.type === "password";
        inp.type = lihat ? "text" : "password";
        b.innerHTML = lihat ? MATA_TUTUP : MATA;
        b.setAttribute("aria-label", lihat ? "Sembunyikan password" : "Tampilkan password");
        b.setAttribute("aria-pressed", String(lihat));
      };
      w.appendChild(b);
    });
  }
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", pasangLihatPassword); else pasangLihatPassword();


  // ---------- Excel (.xlsx) tanpa pustaka luar ----------
  // rows: array baris; baris pertama = judul kolom. Teks tetap teks (nomor WA tidak berubah jadi angka).
  function buatXlsx(rows, namaSheet) {
    const enc = new TextEncoder();
    const x = (v) => String(v).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;").replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F]/g, "");
    const kol = (i) => { let s = ""; i++; while (i) { const m = (i - 1) % 26; s = String.fromCharCode(65 + m) + s; i = (i - m - 1) / 26; } return s; };
    const nCol = Math.max(1, ...rows.map((r) => r.length));
    const lebar = Array.from({ length: nCol }, (_, c) => Math.min(50, Math.max(8, ...rows.slice(0, 500).map((r) => String(r[c] ?? "").length + 2))));
    const sel = (v, ref, gaya) => {
      if (v === null || v === undefined || v === "") return "";
      if (typeof v === "number" && isFinite(v)) return `<c r="${ref}"${gaya}><v>${v}</v></c>`;
      return `<c r="${ref}" t="inlineStr"${gaya}><is><t xml:space="preserve">${x(v)}</t></is></c>`;
    };
    const sheetNama = x(String(namaSheet || "Data").slice(0, 31).replace(/[\\\/?*\[\]:']/g, " "));
    const area = `A1:${kol(nCol - 1)}${Math.max(1, rows.length)}`;
    const data = rows.map((r, i) => `<row r="${i + 1}">${r.map((v, c) => sel(v, kol(c) + (i + 1), i === 0 ? ' s="1"' : "")).join("")}</row>`).join("");
    const xmlH = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
    const M = "http://schemas.openxmlformats.org/spreadsheetml/2006/main", R = "http://schemas.openxmlformats.org/officeDocument/2006/relationships", P = "http://schemas.openxmlformats.org/package/2006/relationships";
    const sheet = `${xmlH}<worksheet xmlns="${M}"><sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>` +
      `<cols>${lebar.map((w, i) => `<col min="${i + 1}" max="${i + 1}" width="${w}" customWidth="1"/>`).join("")}</cols>` +
      `<sheetData>${data}</sheetData>${rows.length > 1 ? `<autoFilter ref="${area}"/>` : ""}</worksheet>`;
    const files = [
      ["[Content_Types].xml", `${xmlH}<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/></Types>`],
      ["_rels/.rels", `${xmlH}<Relationships xmlns="${P}"><Relationship Id="rId1" Type="${R}/officeDocument" Target="xl/workbook.xml"/></Relationships>`],
      ["xl/workbook.xml", `${xmlH}<workbook xmlns="${M}" xmlns:r="${R}"><sheets><sheet name="${sheetNama}" sheetId="1" r:id="rId1"/></sheets>` +
        (rows.length > 1 ? `<definedNames><definedName name="_xlnm._FilterDatabase" localSheetId="0" hidden="1">'${sheetNama}'!${area.replace(/([A-Z]+)(\d+)/g, "$$$1$$$2")}</definedName></definedNames>` : "") + `</workbook>`],
      ["xl/_rels/workbook.xml.rels", `${xmlH}<Relationships xmlns="${P}"><Relationship Id="rId1" Type="${R}/worksheet" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Type="${R}/styles" Target="styles.xml"/></Relationships>`],
      ["xl/styles.xml", `${xmlH}<styleSheet xmlns="${M}"><fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font></fonts><fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill><fill><patternFill patternType="solid"><fgColor rgb="FF0A2A66"/><bgColor indexed="64"/></patternFill></fill></fills><borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders><cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs><cellXfs count="2"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/><xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/></cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>`],
      ["xl/worksheets/sheet1.xml", sheet],
    ].map(([n, t]) => [enc.encode(n), enc.encode(t)]);
    // ZIP tanpa kompresi (stored)
    const crcT = Array.from({ length: 256 }, (_, n) => { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1; return c >>> 0; });
    const crc32 = (b) => { let c = 0xFFFFFFFF; for (let i = 0; i < b.length; i++) c = crcT[(c ^ b[i]) & 0xFF] ^ (c >>> 8); return (c ^ 0xFFFFFFFF) >>> 0; };
    const d = new Date(), tgl = ((d.getFullYear() - 1980) << 9) | ((d.getMonth() + 1) << 5) | d.getDate(), jam = (d.getHours() << 11) | (d.getMinutes() << 5) | (d.getSeconds() >> 1);
    const tulis = (len, isian) => { const v = new DataView(new ArrayBuffer(len)); isian.forEach(([o, val, n]) => (n === 4 ? v.setUint32(o, val, true) : v.setUint16(o, val, true))); return v; };
    const bagian = [], pusat = []; let off = 0;
    for (const [nama, isi] of files) {
      const crc = crc32(isi);
      bagian.push(tulis(30, [[0, 0x04034b50, 4], [4, 20, 2], [6, 0x0800, 2], [8, 0, 2], [10, jam, 2], [12, tgl, 2], [14, crc, 4], [18, isi.length, 4], [22, isi.length, 4], [26, nama.length, 2], [28, 0, 2]]), nama, isi);
      pusat.push(tulis(46, [[0, 0x02014b50, 4], [4, 20, 2], [6, 20, 2], [8, 0x0800, 2], [10, 0, 2], [12, jam, 2], [14, tgl, 2], [16, crc, 4], [20, isi.length, 4], [24, isi.length, 4], [28, nama.length, 2], [30, 0, 2], [32, 0, 2], [34, 0, 2], [36, 0, 2], [38, 0, 4], [42, off, 4]]), nama);
      off += 30 + nama.length + isi.length;
    }
    const ukPusat = pusat.reduce((a, b) => a + b.byteLength, 0);
    const akhir = tulis(22, [[0, 0x06054b50, 4], [4, 0, 2], [6, 0, 2], [8, files.length, 2], [10, files.length, 2], [12, ukPusat, 4], [16, off, 4], [20, 0, 2]]);
    return new Blob([...bagian, ...pusat, akhir], { type: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" });
  }
  function unduhXlsx(namaFile, rows, namaSheet) {
    const blob = buatXlsx(rows, namaSheet);
    const link = document.createElement("a");
    link.href = URL.createObjectURL(blob); link.download = namaFile;
    document.body.appendChild(link); link.click();
    setTimeout(() => { URL.revokeObjectURL(link.href); document.body.removeChild(link); }, 1000);
  }


  // Teks artikel sederhana -> HTML aman. Mendukung: ## judul, ### subjudul, - daftar, 1. daftar, > kutipan,
  // **tebal**, *miring*, [teks](https://tautan). Semua teks di-escape lebih dulu.
  function mdRingan(src) {
    // rumus LaTeX ($…$) dipisah dulu supaya tanda * di dalam rumus tidak dibaca sebagai miring/tebal
    const inline = (t) => mt(t, (x) => esc(x)
      .replace(/\*\*(.+?)\*\*/g, "<b>$1</b>")
      .replace(/(^|[^*])\*(?!\s)(.+?)\*(?!\*)/g, "$1<i>$2</i>")
      .replace(/\[([^\]]+)\]\((https?:\/\/[^\s)]+)\)/g, (m, a, h) => `<a href="${h}" target="_blank" rel="noopener">${a}</a>`));
    const out = []; let list = null, para = [];
    const tutupPara = () => { if (para.length) { out.push("<p>" + para.map(inline).join("<br>") + "</p>"); para = []; } };
    const tutupList = () => { if (list) { out.push(`<${list.tag}>${list.items.map((i) => "<li>" + inline(i) + "</li>").join("")}</${list.tag}>`); list = null; } };
    String(src || "").replace(/\r/g, "").split("\n").forEach((baris) => {
      const l = baris.trimEnd(); let m;
      if (!l.trim()) { tutupPara(); tutupList(); return; }
      if ((m = l.match(/^(#{2,3})\s+(.*)$/))) { tutupPara(); tutupList(); out.push(`<h${m[1].length}>${inline(m[2])}</h${m[1].length}>`); return; }
      if ((m = l.match(/^>\s?(.*)$/))) { tutupPara(); tutupList(); out.push(`<blockquote>${inline(m[1])}</blockquote>`); return; }
      if ((m = l.match(/^\s*[-*]\s+(.*)$/)) || (m = l.match(/^\s*\d+[.)]\s+(.*)$/))) {
        const tag = /^\s*\d/.test(l) ? "ol" : "ul"; tutupPara();
        if (!list || list.tag !== tag) { tutupList(); list = { tag, items: [] }; }
        list.items.push(m[1]); return;
      }
      tutupList(); para.push(l);
    });
    tutupPara(); tutupList();
    return out.join("");
  }

  // ----- Harga paket: dari database (diatur admin), cadangan dari config.js -----
  let _harga = null;
  async function harga() {
    if (_harga) return _harga;
    try {
      const d = await rpc("daftar_harga");
      if (Array.isArray(d)) { _harga = {}; d.forEach((h) => (_harga[h.kode] = h)); return _harga; }
    } catch (e) { /* migrasi v3.2 belum dijalankan: pakai config.js */ }
    _harga = {};
    (K.PAKET || []).forEach((pk) => {
      const dasar = pk.harga_dasar || pk.harga;
      _harga[pk.kode] = { kode: pk.kode, nama: pk.nama, cakupan: pk.program.toUpperCase(), harga_dasar: dasar, harga: pk.harga, promo_aktif: pk.harga < dasar, promo_label: null, promo_berakhir: null };
    });
    if (K.HARGA_PER_TO) _harga.PER_TO = { kode: "PER_TO", nama: "Beli per Try Out", cakupan: "SATUAN", harga_dasar: K.HARGA_PER_TO, harga: K.HARGA_PER_TO, promo_aktif: false };
    return _harga;
  }
  const rupiah = (n) => "Rp" + Number(n || 0).toLocaleString("id-ID");
  // ----- Konten pemasaran paket (Admin → Harga Paket → Deskripsi & fasilitas) -----
  // Bawaan = teks lama halaman Paket & Pembelian; dipakai selama admin belum menerbitkan versi baru.
  const BLN_AKTIF = () => K.MASA_AKTIF_BULAN || 12;
  function kontenBawaan(kode, nama) {
    const b = BLN_AKTIF(), f = (l) => l.map((teks) => ({ teks, tampil: true }));
    const D = {
      FULL_SKD: { nama: "Full Akses SKD", label: "Fokus SKD",
        deskripsi: "Simulasi 110 soal dalam 100 menit, lengkap dengan skor TWK, TIU, dan TKP. Untuk kamu yang baru mulai maupun yang ingin mencoba lagi.",
        fasilitas: f(["Simulasi penuh: 15+ Try Out Lengkap, termasuk batch baru", "Latihan singkat: 20+ Mini Try Out untuk memperbaiki satu bagian", "Skor per kategori: tahu materi mana yang perlu diulang lebih dulu", "Pembahasan soal dan bank materi untuk memahami yang masih keliru", "Peringkat: lihat posisimu di antara peserta paket"]) },
      FULL_SKB: { nama: "Full Akses SKB Hukum", label: "Fokus SKB",
        deskripsi: "Dari pidana dan perdata sampai peradilan agama. Pilih rumpun yang kamu butuhkan, kerjakan latihannya, lalu pelajari pembahasannya.",
        fasilitas: f(["Simulasi penuh: 10 Try Out Lengkap, 100 soal dalam 90 menit, termasuk batch baru", "Latihan per rumpun: 60+ Mini Try Out, dari KUHP Nasional sampai hukum acara", "Pembahasan soal, banyak yang disertai dasar hukumnya", "Bank materi per rumpun, mudah dicari saat kamu mengulang", "Peringkat: lihat posisimu di antara peserta paket"]) },
      FULL_KOMBO: { nama: "Full Akses SKD + SKB Hukum", label: "Dua program",
        deskripsi: "Mulai dari TWK, TIU, dan TKP, lalu lanjut ke materi hukum untuk SKB. Cukup satu kali beli.",
        fasilitas: f(["Semua isi Full Akses SKD", "Semua isi Full Akses SKB Hukum", "Pembahasan, skor per kategori, dan peringkat peserta paket"]) },
      FULL_PSI: { nama: "Psikotes + TPA", label: "Semua formasi",
        deskripsi: "Latih kecepatan, ketelitian, verbal, numerik, dan penalaran dalam satu paket. Bisa dipakai pelamar semua formasi.",
        fasilitas: f(["Tes Potensi Akademik (TPA): analogi, sinonim, antonim, deret, dan penalaran", "Psikotes: Kraepelin, Pauli, ketelitian, pola gambar, dan gaya kerja", "31 latihan yang bisa kamu ulang selama masa aktif", "Analisis hasil dan riwayat untuk memantau perkembanganmu"]) },
      FULL_SKBPSI: { nama: "SKB Hukum + Psikotes", label: "Termasuk TPA",
        deskripsi: "Perdalam materi hukum sekaligus asah ketelitian dan penalaranmu. Sudah termasuk latihan Tes Potensi Akademik (TPA).",
        fasilitas: f(["Semua isi Full Akses SKB Hukum: Try Out, Mini Try Out, dan bank materi", "31 latihan psikotes dan TPA, dari Kraepelin sampai penalaran", "Pembahasan soal hukum serta analisis hasil psikotes"]) },
      PER_TO: { nama: "Beli per Try Out", label: "Satu sesi",
        deskripsi: "Cocok untuk mencoba dulu. Akses satu TO beserta pembahasan dan ranking.",
        fasilitas: f(["Satu Try Out Lengkap pilihanmu", "Pembahasan per soal", "Ranking peserta di paket yang sama", `Akses aktif selama ${b} bulan`]) },
    };
    // setelah penjualan Psikotes dibuka, Paket Komplit berisi tiga program
    if (kode === "FULL_KOMBO" && _harga && _harga.FULL_PSI) {
      D.FULL_KOMBO = { nama: "Paket Komplit SKD + SKB Hukum", label: "Termasuk Psikotes + TPA", deskripsi: "Mulai dari TWK, TIU, dan TKP, lanjut ke materi hukum, psikotes, dan Tes Potensi Akademik (TPA). Cukup satu kali beli.",
        fasilitas: f(["Semua isi Full Akses SKD", "Semua isi Full Akses SKB Hukum", "31 latihan psikotes dan Tes Potensi Akademik (TPA)", "Pembahasan, skor per kategori, dan peringkat peserta paket"]) };
      if (!/psikotes/i.test(nama || "")) nama = "";
    }
    if (nama === { FULL_PSI: "Psikotes", FULL_SKBPSI: "SKB Hukum + Psikotes" }[kode]) nama = "";   // nama awal di Harga Paket, belum diganti admin
    const r = JSON.parse(JSON.stringify(D[kode] || { nama: kode, label: "", deskripsi: "", fasilitas: [] }));
    if (nama) r.nama = nama;   // nama lama dari Harga Paket
    return r;
  }
  // Kalimat manfaat dan penjelasan rincian tiap paket Full Akses. "pilih" melanjutkan kalimat "Pilih paket ini jika".
  const MANFAAT_PAKET = {
    FULL_SKD: { judul: "Temukan titik lemahmu di SKD sebelum hari ujian",
      cocok: "Kamu yang baru pertama ikut CPNS, atau pernah gagal di SKD dan ingin memperbaiki bagian yang paling menahan skormu.",
      cara: ["Kerjakan satu Try Out Lengkap tanpa jeda selama 100 menit.", "Lihat skor TWK, TIU, dan TKP, lalu baca pembahasan soal yang salah.", "Perbaiki bagian terlemah lewat materi dan Mini Try Out, lalu uji lagi."],
      alasan: "Skor per kategori memberi arah, jadi waktu belajarmu dipakai untuk materi yang memang perlu.",
      pilih: "fokusmu sekarang adalah melewati SKD." },
    FULL_SKB: { judul: "Latihan hukum yang mengikuti kebutuhan formasimu",
      cocok: "Pelamar formasi hukum yang ingin mendalami rumpun tertentu, termasuk peradilan umum, agama, dan tata usaha negara.",
      cara: ["Mulai dari rumpun yang paling dekat dengan formasimu.", "Kerjakan Mini Try Out per topik dan pelajari pembahasannya.", "Uji pemahaman lintas rumpun lewat Try Out Lengkap 100 soal."],
      alasan: "Banyak pembahasan disertai dasar hukumnya, jadi kamu tahu aturan mana yang perlu dibaca ulang.",
      pilih: "kamu melamar formasi hukum dan ingin fokus pada materi bidangnya." },
    FULL_PSI: { judul: "Kenali soal psikotes dan TPA sebelum hari tes",
      cocok: "Pelamar formasi apa pun yang seleksinya memuat psikotes atau Tes Potensi Akademik (TPA).",
      cara: ["Coba satu tes untuk merasakan bentuk soal dan tekanan waktunya.", "Baca hasil dan analisisnya.", "Ulangi, lalu bandingkan perkembanganmu di Riwayat."],
      alasan: "Dari Kraepelin sampai penalaran, latihan psikotes dan TPA sudah ada dalam satu paket.",
      catatan: "Hasilnya untuk latihan, bukan hasil psikotes resmi.",
      pilih: "kamu ingin terbiasa dengan soal psikotes dan TPA, apa pun formasimu." },
    FULL_SKBPSI: { judul: "Latih hukum, psikotes, dan TPA dalam satu paket",
      cocok: "Pelamar formasi hukum yang SKB-nya juga memuat psikotes dan TPA, misalnya Calon Hakim.",
      cara: ["Latih satu rumpun hukum lewat Mini Try Out.", "Selingi dengan satu latihan TPA atau psikotes.", "Akhiri dengan satu Try Out Lengkap SKB Hukum."],
      alasan: "Kamu berlatih materi hukum dan kemampuan penalaran secara seimbang, cukup dengan satu pembelian.",
      catatan: "Hasil psikotes untuk latihan, bukan hasil resmi.",
      pilih: "ujian SKB kamu memuat hukum sekaligus psikotes dan TPA." },
    FULL_KOMBO: { judul: "Satu paket untuk menemanimu dari SKD sampai SKB",
      cocok: "Pelamar formasi hukum yang ingin menyiapkan SKD dan SKB sejak awal.",
      cara: ["Bangun skor TWK, TIU, dan TKP lewat Try Out SKD.", "Lanjutkan ke rumpun hukum yang sesuai formasimu.", "Tambahkan latihan psikotes dan TPA menjelang SKB."],
      alasan: "Saat berpindah dari SKD ke SKB, latihan berikutnya sudah terbuka di akunmu.",
      catatan: "Hasil psikotes untuk latihan, bukan hasil resmi.",
      pilih: "kamu melamar formasi hukum dan ingin menyiapkan SKD sekaligus SKB." },
  };
  // versi terbit dari server, digabung dengan bawaan; selalu berhasil (cadangan = bawaan)
  let _konten = null;
  async function kontenPaket() {
    if (_konten) return _konten;
    let terbit = {};
    try { const d = await rpc("konten_paket_publik"); if (d && typeof d === "object") terbit = d; } catch (e) { /* migrasi v3.23 belum dijalankan */ }
    const H = await harga().catch(() => ({}));
    _konten = {};
    ["FULL_SKD", "FULL_SKB", "FULL_PSI", "FULL_SKBPSI", "FULL_KOMBO", "PER_TO"].forEach((k) => (_konten[k] = terbit[k] && terbit[k].nama ? terbit[k] : kontenBawaan(k, H[k] && H[k].nama)));
    return _konten;
  }
  const GAYA_PRODUK = { FULL_SKD: ["skd", "grad"], FULL_SKB: ["skb", "scale"], FULL_KOMBO: ["kombo", "layers"], FULL_PSI: ["psi", "edit"], FULL_SKBPSI: ["skbpsi", "layers"], PER_TO: ["satuan", "ticket"] };
  // Satu komponen kartu produk untuk halaman peserta, pratinjau admin, dan perbandingan.
  // h = harga dari daftar_harga; o: { tombol: html, hemat: angka rupiah (Paket Komplit), satuan: true untuk "/ Try Out" }
  // Kartu iklan (Admin → Tampilan Dashboard, tujuan "Halaman pembelian"). Dipakai di dashboard dan beranda.
  function urlIklan(k, prog) {
    const q = new URLSearchParams();
    if (prog) q.set("program", prog);
    if (k.tujuan_paket && k.tujuan_paket !== "SEMUA") q.set("produk", k.tujuan_paket);
    const s = q.toString(); return "paket.html" + (s ? "?" + s : "");
  }
  function kartuIklan(k, prog, o) {
    o = o || {};
    const g = k.gambar && k.gambar.path ? `<figure class="promo-gbr"><img src="${esc(urlGambarKartu(k.gambar.kecil || k.gambar.path))}" alt="" decoding="async" width="${k.gambar.w || 800}" height="${k.gambar.h || 800}" data-gbr-kartu></figure>` : "";
    const href = o.href || urlIklan(k, prog);
    return `<div class="promo-isi">${g}
      <p class="promo-tag">${ico("gift")}${esc(k.label || "Promo")}</p>
      <h2 id="${o.idJudul || "promoJudul"}">${esc(k.judul || "Paket & Pembelian")}</h2>
      ${k.deskripsi ? `<p class="promo-desk">${esc(k.deskripsi)}</p>` : ""}</div>
      <a class="btn promo-btn" href="${esc(href)}">${esc(k.tombol || "Lihat paket")}</a>`;
  }
  function kartuProduk(kode, isi, h, o) {
    o = o || {}; isi = isi || kontenBawaan(kode);
    const [gaya, ik] = GAYA_PRODUK[kode] || ["skd", "ticket"];
    const fas = (isi.fasilitas || []).filter((x) => x && x.tampil !== false && String(x.teks || "").trim());
    const promo = h && h.promo_aktif && h.harga < h.harga_dasar;
    const harga = h ? `<div class="pk2-harga">${promo ? `<s aria-label="Harga normal">${rupiah(h.harga_dasar)}</s>` : ""}<b>${rupiah(h.harga)}</b>${o.satuan ? '<span class="pk2-per">/ Try Out</span>' : ""}${promo ? `<span class="pk2-hemat">Hemat ${Math.round(100 * (h.harga_dasar - h.harga) / h.harga_dasar)}%</span>` : ""}</div>` : "";
    const promoInfo = promo && (h.promo_label || h.promo_berakhir) ? `<p class="pk2-promo">${ico("clock")}<span>${h.promo_label ? `<b>${esc(h.promo_label)}</b>` : "Promo"}${h.promo_berakhir ? " berakhir " + new Date(h.promo_berakhir).toLocaleString("id-ID", { timeZone: "Asia/Jakarta", day: "numeric", month: "short", hour: "2-digit", minute: "2-digit" }) + " WIB" : ""}</span></p>` : "";
    const li = (x) => `<li>${ico("check")}<span>${esc(x.teks)}</span></li>`;
    return `<article class="pk2 pk2-${gaya}" data-produk="${esc(kode)}">
      <header class="pk2-kepala"><span class="pk2-ic">${ico(ik)}</span>${isi.label ? `<span class="pk2-label">${esc(isi.label)}</span>` : ""}<h3>${esc(isi.nama || "")}</h3></header>
      <div class="pk2-badan">
        <div class="pk2-atas">${harga}<p class="pk2-masa">${ico("cal")}${o.satuan ? `Per Try Out, aktif ${BLN_AKTIF()} bulan` : `${BLN_AKTIF()} bulan sejak pembayaran`}</p>${promoInfo}
        ${o.soal ? `<p class="pk2-soal">${ico("edit")}<span><b>${esc(o.soal)} soal</b> latihan</span></p>` : ""}
        ${o.hemat > 0 ? `<p class="pk2-banding">Lebih hemat ${rupiah(o.hemat)} dibanding beli terpisah</p>` : ""}</div>
        ${MANFAAT_PAKET[kode] ? `<p class="pk2-manfaat">${esc(MANFAAT_PAKET[kode].judul)}</p>` : ""}
        ${isi.deskripsi ? `<p class="pk2-desk">${esc(isi.deskripsi)}</p>` : ""}
        <ul class="pk2-fas" aria-label="Fasilitas ${esc(isi.nama || "")}">${fas.slice(0, 3).map(li).join("")}</ul>
        ${fas.length > 3 ? `<details class="pk2-lagi"><summary>Fasilitas lainnya (${fas.length - 3})</summary><ul class="pk2-fas">${fas.slice(3).map(li).join("")}</ul></details>` : ""}
        ${o.tombol ? `<div class="pk2-aksi">${o.tombol}</div>` : ""}
      </div></article>`;
  }
  // ---------- Laporkan soal (dipakai di ujian, hasil, latihan) ----------
  const JENIS_LAPORAN = [["kunci", "Kunci jawaban keliru"], ["soal", "Teks soal atau pilihan keliru"],
    ["gambar", "Gambar tidak muncul atau tidak jelas"], ["pembahasan", "Pembahasan kurang jelas"], ["lain", "Lainnya"]];
  function laporSoal(idSoal, label, jenisAwal) {
    return new Promise((selesai) => {
      const asal = document.activeElement, bg = document.createElement("div");
      bg.className = "modal-bg"; bg.setAttribute("role", "dialog"); bg.setAttribute("aria-modal", "true"); bg.setAttribute("aria-labelledby", "lpJudul");
      bg.innerHTML = `<form class="modal modal-lapor" novalidate>
        <h2 id="lpJudul" style="margin:0 0 4px;font-size:20px">Laporkan soal${label ? " " + esc(label) : ""}</h2>
        <p class="small muted" style="margin:0 0 14px">Admin memeriksa setiap laporan. Statusnya tampil di halaman hasil.</p>
        <fieldset class="lp-jenis"><legend class="small" style="font-weight:700;margin-bottom:6px">Apa yang keliru?</legend>
          ${JENIS_LAPORAN.map(([v, t], i) => `<label class="lp-opsi"><input type="radio" name="lpJenis" value="${v}"${v === (jenisAwal || "kunci") ? " checked" : ""}> ${t}</label>`).join("")}</fieldset>
        <label for="lpCatatan" style="margin-top:12px">Catatan <span class="muted small" id="lpWajib">(opsional)</span></label>
        <textarea id="lpCatatan" maxlength="500" rows="3" style="min-height:84px;font-family:var(--font);font-size:15px" placeholder="Contoh: menurut Pasal 5 ayat 2 jawabannya C"></textarea>
        <div class="small muted" style="text-align:right"><span id="lpHitung">0</span>/500</div>
        <div id="lpPesan" aria-live="polite"></div>
        <div class="row modal-aksi"><button type="button" class="btn btn-ghost" data-batal>Batal</button><button type="submit" class="btn btn-primary">Kirim laporan</button></div>
      </form>`;
      document.body.appendChild(bg);
      const form = bg.querySelector("form"), cat = bg.querySelector("#lpCatatan");
      const tutup = (hasil) => { bg.remove(); document.removeEventListener("keydown", kunci); if (asal && asal.focus) asal.focus(); selesai(hasil); };
      const kunci = (e) => { if (e.key === "Escape") tutup(false); };
      document.addEventListener("keydown", kunci);
      bg.addEventListener("click", (e) => { if (e.target === bg) tutup(false); });
      bg.querySelector("[data-batal]").onclick = () => tutup(false);
      cat.oninput = () => { bg.querySelector("#lpHitung").textContent = cat.value.length; bg.querySelector("#lpPesan").innerHTML = ""; };
      bg.querySelectorAll("[name=lpJenis]").forEach((r) => (r.onchange = () => (bg.querySelector("#lpWajib").textContent = r.value === "lain" ? "(wajib)" : "(opsional)")));
      form.onsubmit = async (e) => {
        e.preventDefault();
        const jenis = form.querySelector("[name=lpJenis]:checked").value, btn = form.querySelector("[type=submit]");
        if (jenis === "lain" && !cat.value.trim()) { bg.querySelector("#lpPesan").innerHTML = `<div class="alert alert-bad">${PESAN.CATATAN_WAJIB}</div>`; cat.focus(); return; }
        btn.disabled = true;
        try { await rpc("lapor_soal", { p_question: idSoal, p_jenis: jenis, p_catatan: cat.value.trim() || null }); toast("Laporan terkirim. Terima kasih."); tutup(true); }
        catch (err) { bg.querySelector("#lpPesan").innerHTML = `<div class="alert alert-bad">${esc(pesanError(err))}</div>`; btn.disabled = false; }
      };
      bg.querySelector("[name=lpJenis]:checked").focus();
    });
  }

  // ---------- Gambar soal (ujian, hasil, latihan) ----------
  // Sinyal lemah sering membuat satu gambar gagal sesaat. Sebelum menyerah, gambar dicoba lagi 2×
  // (jeda 1,5 dan 4 detik) dengan penanda baru agar browser tidak memakai kegagalan yang tersimpan.
  const urlUlang = (u, n) => (n ? u + (u.includes("?") ? "&" : "?") + "ulang=" + n + "-" + Date.now() : u);
  function tahanGambar(img, url, gagal) {
    let n = 0;
    img.onerror = () => {
      if (!img.isConnected) return;
      if (n >= 2) { img.onerror = null; gagal(); return; }
      n++; setTimeout(() => { if (img.isConnected) img.src = urlUlang(url, n); }, n === 1 ? 1500 : 4000);
    };
  }
  // Unduh gambar lebih awal (maks. 3 sekaligus) supaya saat soalnya dibuka gambar sudah ada di cache.
  const _pramuat = [];
  function pramuatGambar(urls) {
    const antre = [...new Set(urls.filter(Boolean))];
    const jalan = () => { const u = antre.shift(); if (!u) return; const im = new Image(); _pramuat.push(im); im.onload = im.onerror = jalan; im.src = u; };
    for (let i = 0; i < 3; i++) jalan();
  }
  // Untuk daftar pembahasan: setiap img.rev-img yang tetap gagal diganti pesan + tombol muat ulang & lapor.
  function rapikanGambar(root, lapor) {
    root.querySelectorAll("img.rev-img:not([data-tahan])").forEach((img) => {
      img.dataset.tahan = "1";
      const url = img.getAttribute("src"), alt = img.alt;
      const pasang = (el) => tahanGambar(el, url, () => {
        const d = document.createElement("div");
        d.className = "alert alert-warn gbr-tak-muat"; d.setAttribute("role", "status");
        d.innerHTML = `${esc(alt || "Gambar soal")} belum dapat dimuat.<div class="row gbr-aksi"><button type="button" class="btn btn-ghost btn-sm" data-gbr-ulang>Muat ulang gambar</button>${lapor ? `<button type="button" class="btn btn-ghost btn-sm" data-gbr-lapor>Laporkan gambar</button>` : ""}</div>`;
        el.replaceWith(d);
        d.querySelector("[data-gbr-ulang]").onclick = () => { const baru = img.cloneNode(); baru.onerror = null; d.replaceWith(baru); pasang(baru); baru.src = urlUlang(url, 9); };
        if (lapor) d.querySelector("[data-gbr-lapor]").onclick = () => lapor(d);
      });
      pasang(img);
      if (img.complete && img.naturalWidth === 0 && url) img.src = urlUlang(url, 9); // sudah gagal sebelum dipasang
    });
  }

  // Rumpun dan topik SKB (v3_32). null = belum ada di server atau gagal dimuat: halaman kembali ke pengelompokan lama.
  let taksonomiMuat = {};
  function taksonomi(kode) {
    return (taksonomiMuat[kode] = taksonomiMuat[kode] || rpc("taksonomi_publik", { p_program: kode }).then((d) => {
      if (!d || !d.pohon || !d.pohon.length) return null;
      const no = new Map(d.pohon.map((x, i) => [x.id, i])), rumpun = (id) => (id || "").split("/")[0];
      return { ...d, paket: d.paket || {}, materi: d.materi || {}, rumpun, ada: (id) => no.has(id), urut: (id) => (no.has(id) ? no.get(id) : 1e6), nama: (id) => (no.has(id) ? d.pohon[no.get(id)].nama : "Lainnya"),
        // daftar pilihan berjenjang dari id yang dipakai: rumpun, lalu topiknya. Rumpun menghitung semua isinya.
        pilihan(ids) {
          const n = {}; ids.forEach((id) => { const r = rumpun(id); n[r] = (n[r] || 0) + 1; if (id !== r) n[id] = (n[id] || 0) + 1; });
          return Object.keys(n).sort((a, b) => this.urut(a) - this.urut(b)).map((k) => ({ k, label: this.nama(k), n: n[k], anak: k.includes("/") }));
        } };
    }).catch(() => null));
  }

  // Topik Mini Try Out. Tabel paket belum punya kolom topik, jadi topik dibaca dari judul paket:
  // SKD → TWK / TIU / TKP (lebih dari satu atau tidak ada → Campuran);
  // SKB → nama kategori materi yang katanya muncul di judul (tidak ada → Campuran).
  function topikMini(t, kategori) {
    const asli = String((t && t.judul) || ""), m = asli.match(RE_TOPIK_JUDUL);
    const pola = { TWK: /\bTWK\b|wawasan kebangsaan/i, TIU: /\bTIU\b|intelegensi|inteligensi/i, TKP: /\bTKP\b|karakteristik pribadi/i };
    const skd = programDariKode(t && (t.program || t.jenis)) === "skd";
    if (m) {
      // topik ditulis admin di judul: pakai apa adanya (SKD: "Tes Wawasan Kebangsaan" tetap dikenali sebagai TWK)
      const k = m[1].trim(), kena = skd ? Object.keys(pola).filter((x) => pola[x].test(k)) : [];
      return kena.length === 1 ? kena[0] : /^campuran$/i.test(k) ? "Campuran" : k;
    }
    const j = asli, low = j.toLowerCase();
    if (skd) {
      const kena = Object.keys(pola).filter((k) => pola[k].test(j));
      if (kena.length === 1) return kena[0];
      const pg = Object.keys((t && t.pg_rinci) || {});
      return !kena.length && pg.length === 1 && pola[pg[0]] ? pg[0] : "Campuran";
    }
    const UMUM = new Set(["hukum", "dasar", "dasar-dasar", "pengantar", "umum", "tentang", "dalam", "serta", "dengan", "materi"]);
    // pilih kategori materi dengan kata yang paling banyak cocok (bukan yang pertama ditemukan)
    let terbaik = null, skor = 0;
    for (const c of kategori || []) {
      const kata = String(c.nama || "").toLowerCase().split(/[^a-z0-9-]+/).filter((w) => w.length >= 5 && !UMUM.has(w));
      const n = kata.filter((w) => low.includes(w)).length;
      if (n > skor) { skor = n; terbaik = c.nama; }
    }
    return terbaik || "Campuran";
  }

  // ----- Dialog ringan: fokus masuk ke dialog, Tab berputar di dalam, Esc / klik latar menutup, fokus kembali ke pembuka -----
  const X_SVG = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" aria-hidden="true"><path d="M6 6l12 12M18 6L6 18"/></svg>';
  const PANAH_SVG = '<svg class="lt-panah" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M6 9l6 6 6-6"/></svg>';
  function bukaDialog(bg, o = {}) {
    const pembuka = o.pembuka || document.activeElement;
    bg.classList.remove("hidden"); document.body.classList.add("dialog-buka");
    const bisaFokus = () => [...bg.querySelectorAll('button:not([disabled]),input:not([disabled]),select:not([disabled]),textarea,a[href],[tabindex]:not([tabindex="-1"])')].filter((x) => x.offsetParent !== null);
    const tombol = (e) => {
      if (e.key === "Escape") { e.preventDefault(); e.stopPropagation(); tutup(); return; }
      if (e.key !== "Tab") return;
      const f = bisaFokus(); if (!f.length) return;
      if (e.shiftKey && document.activeElement === f[0]) { e.preventDefault(); f[f.length - 1].focus(); }
      else if (!e.shiftKey && document.activeElement === f[f.length - 1]) { e.preventDefault(); f[0].focus(); }
    };
    const dibuka = Date.now();   // ketukan kedua dari ketuk dua kali tidak menutup dialog yang baru muncul
    const latar = (e) => { if (e.target === bg && Date.now() - dibuka > 350) tutup(); };
    bg.addEventListener("keydown", tombol); bg.addEventListener("mousedown", latar);
    function tutup() {
      if (bg.classList.contains("hidden")) return;
      bg.classList.add("hidden"); document.body.classList.remove("dialog-buka");
      bg.removeEventListener("keydown", tombol); bg.removeEventListener("mousedown", latar);
      if (o.saatTutup) o.saatTutup();
      // pembuka bisa sudah digambar ulang (mis. tombol filter): pakai penggantinya
      const k = (o.kembali && o.kembali()) || pembuka;
      if (k && k.isConnected && k.focus) k.focus();
    }
    setTimeout(() => { const a = (o.awal && o.awal()) || bisaFokus()[0]; if (a) a.focus(); }, 30);
    return tutup;
  }

  // ----- Pemilih topik (SKB Hukum): satu tombol "Semua topik" → dialog dengan Cari topik dan daftar yang bisa digulir -----
  // opsi: [{ k, label, n, anak }], disusun menurut abjad (urut: true = urutan apa adanya); k "" = Semua topik; anak = topik di bawah rumpun.
  function pemilihTopik(o) {
    let bg = document.getElementById("tpDialog");
    if (!bg) { bg = document.createElement("div"); bg.id = "tpDialog"; bg.className = "modal-bg tp-bg hidden"; document.body.appendChild(bg); }
    const opsi = o.urut ? o.opsi : o.opsi.slice().sort((a, b) => String(a.label).localeCompare(String(b.label), "id", { sensitivity: "base" }));
    const total = o.total != null ? o.total : opsi.reduce((a, x) => a + (x.n || 0), 0);
    const item = (k, label, n, anak) => `<li><button type="button" class="tp-item${anak ? " tp-anak" : ""}" data-k="${esc(k)}" aria-pressed="${k === (o.aktif || "")}"><span class="tp-teks">${esc(label)}</span>${n != null ? `<span class="tp-n" aria-label="${n} ${esc(o.satuan || "paket")}">${n}</span>` : ""}</button></li>`;
    bg.innerHTML = `<div class="modal tp-modal" role="dialog" aria-modal="true" aria-labelledby="tpJudul">
      <div class="dlg-kepala"><h2 id="tpJudul">${esc(o.judul || "Pilih topik")}</h2><button type="button" class="dlg-tutup" aria-label="Tutup">${X_SVG}</button></div>
      <label class="cari tp-cari"><span class="sr-only">Cari topik</span>${ico("search")}<input type="search" placeholder="Cari topik" autocomplete="off"></label>
      <ul class="tp-list">${item("", "Semua topik", total)}${opsi.map((x) => item(x.k, x.label, x.n, x.anak)).join("")}</ul>
      <p class="tp-kosong small muted hidden" role="status">Topik tidak ditemukan. Coba kata lain.</p></div>`;
    const inp = bg.querySelector("input"), list = bg.querySelector(".tp-list");
    const terlihat = () => [...list.querySelectorAll(".tp-item")].filter((b) => !b.parentElement.hidden);
    const tutup = bukaDialog(bg, { pembuka: o.pembuka, kembali: o.kembali, awal: () => inp });
    bg.querySelector(".dlg-tutup").onclick = tutup;
    inp.oninput = () => {
      const q = inp.value.trim().toLowerCase();
      list.querySelectorAll(".tp-item").forEach((b) => { b.parentElement.hidden = !!q && b.dataset.k !== "" && !b.querySelector(".tp-teks").textContent.toLowerCase().includes(q); });
      bg.querySelector(".tp-kosong").classList.toggle("hidden", terlihat().length > 1 || !q);
    };
    inp.onkeydown = (e) => {
      if (e.key === "ArrowDown") { e.preventDefault(); const f = terlihat(); (f[1] || f[0]).focus(); }
      else if (e.key === "Enter") { e.preventDefault(); const f = terlihat(); if (q() && f[1]) f[1].click(); }
    };
    const q = () => inp.value.trim();
    list.onkeydown = (e) => {
      if (!["ArrowDown", "ArrowUp", "Home", "End"].includes(e.key)) return;
      e.preventDefault(); const f = terlihat(), i = f.indexOf(document.activeElement);
      const j = e.key === "Home" ? 0 : e.key === "End" ? f.length - 1 : e.key === "ArrowDown" ? Math.min(f.length - 1, i + 1) : i - 1;
      if (j < 0) inp.focus(); else f[j].focus();
    };
    list.onclick = (e) => { const b = e.target.closest(".tp-item"); if (!b) return; o.onPilih(b.dataset.k); tutup(); };
    const aktif = list.querySelector('.tp-item[aria-pressed="true"]'); if (aktif) setTimeout(() => aktif.scrollIntoView({ block: "nearest" }), 40);
    return tutup;
  }
  // tombol pembuka pemilih topik: "Semua topik" atau "Topik: Agraria"
  const tombolTopik = (id, label) => `<button type="button" class="lt-pilih${label ? " on" : ""}" id="${id}" aria-haspopup="dialog">${label ? `<span class="lt-pilih-k">Topik:</span> <span class="lt-pilih-v">${esc(label)}</span>` : "Semua topik"}${PANAH_SVG}</button>`;

  // URL publik gambar kartu dashboard (bucket "dashboard")
  const urlGambarKartu = (p) => p ? URL_SB + "/storage/v1/object/public/dashboard/" + String(p).split("/").map(encodeURIComponent).join("/") : "";

  // Render otomatis: placeholder rumus yang masuk ke halaman kapan pun (pindah soal, daftar admin, pratinjau) ikut dirender.
  // Hanya node elemen baru yang diperiksa, jadi perubahan teks timer tidak memicu render ulang.
  if (typeof MutationObserver !== "undefined") {
    new MutationObserver((ms) => {
      for (const m of ms) for (const n of m.addedNodes) {
        if (n.nodeType !== 1) continue;
        if (n.matches(".mt:not(.mt-ok)") || n.querySelector(".mt:not(.mt-ok)")) { if (window.katex) renderMath(n); else muatKatex(); }
        else if (n.matches(".mt-ok") || n.querySelector(".mt-ok")) cekLebar(n.matches(".mt-ok") ? [n] : [...n.querySelectorAll(".mt-ok:not(.mt-d)")]);
      }
    }).observe(document.documentElement, { childList: true, subtree: true });
  }

  // ukuran layar berubah (mis. HP diputar): periksa ulang rumus sebaris yang terlalu lebar
  let jedaLebar = 0;
  window.addEventListener("resize", () => { clearTimeout(jedaLebar); jedaLebar = setTimeout(() => {
    const el = [...document.querySelectorAll(".mt-ok:not(.mt-d)")]; el.forEach((x) => x.classList.remove("mt-lebar")); if (el.length) cekLebar(el); }, 200); });

  window.App = { taksonomi, kartuIklan, urlIklan, MANFAAT_PAKET, kontenBawaan, kontenPaket, kartuProduk, GAYA_PRODUK, mt, punyaRumus, cekRumus, potongMath, editorRumus, sisipRumus, panduanRumus, pecahMath, adaMath, siapMath, muatKatex, renderMath, namaTO, namaTopik, bukaDialog, pemilihTopik, tombolTopik, X_SVG, urlGambarKartu, topikMini, segarkanPemilihProgram, laporSoal, tahanGambar, pramuatGambar, rapikanGambar, urlUlang, tombolTema, aturTema, rupiah, harga, sb, rpc, sesi, wajibLogin, profil, masukGoogle, keluar, toast, fmtTgl, fmtDurasi, esc, param, topbar, footer, teksSoal, adaCatatanGambar,
                 pesanError, kodeError, waLink, mdRingan, unduhXlsx, PROGRAM, programAktif, simpanProgram, pasangTema, programDariKode, keyProgram, buatXlsx, ico, jenisLabel, badgeJenis, urutSubtes, tujuanSetelahLogin, PROVINSI, DISCLAIMER_RANKING, K };
})();
