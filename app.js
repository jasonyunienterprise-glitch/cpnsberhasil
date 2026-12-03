// Fungsi bersama untuk semua halaman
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
    SUDAH_ADA_PESERTA: "Soal tidak bisa diganti karena sudah ada peserta yang mengerjakan. Hapus dulu hasil peserta di tab Peserta & Hasil.",
    ALASAN_WAJIB: "Alasan wajib diisi.",
    TIDAK_VALID: "Data tidak valid.",
    TIDAK_BISA_DIRI_SENDIRI: "Tidak bisa mencabut status admin akun sendiri.",
    "Invalid login credentials": "Email atau password salah.",
    "Email not confirmed": "Email belum dikonfirmasi. Cek kotak masuk email Anda.",
    "User already registered": "Email ini sudah terdaftar. Silakan masuk.",
    "Password should be at least": "Password minimal 6 karakter.",
    "rate limit": "Terlalu banyak percobaan. Tunggu beberapa menit lalu coba lagi.",
  };

  function kodeError(e) {
    const m = (e && (e.message || e.error_description || String(e))) || "";
    return Object.keys(PESAN).find((x) => m.toLowerCase().includes(x.toLowerCase())) || null;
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

  async function masukGoogle() {
    const { error } = await sb.auth.signInWithOAuth({
      provider: "google",
      options: { redirectTo: location.origin + tujuanSetelahLogin() },
    });
    if (error) toast(pesanError(error));
  }

  async function keluar() {
    await sb.auth.signOut();
    location.href = "index.html";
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
  const fmtDurasi = (detik) => { const m = Math.floor(detik / 60), s = detik % 60; return m + "m " + String(s).padStart(2, "0") + "d"; };

  function esc(s) {
    return String(s == null ? "" : s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
  }
  function param(n) { return new URLSearchParams(location.search).get(n); }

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
  };
  const ico = (n) => '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + (IK[n] || "") + "</svg>";

  const jenisLabel = (j) => (j === "MINI" ? "Mini Test" : j);
  const badgeJenis = (j) => '<span class="badge ' + (j === "SKB" ? "b-skb" : j === "MINI" ? "b-mini" : "b-skd") + '">' + esc(jenisLabel(j)) + "</span>";

  async function topbar(el, opts) {
    opts = opts || {};
    const s = opts.sesi !== undefined ? opts.sesi : await sesi();
    const path = location.pathname.split("/").pop() || "index.html";
    const jenis = param("jenis");
    const cur = (ok) => (ok ? ' aria-current="page"' : "");
    const nama = (opts.nama || (s && s.user && (s.user.user_metadata && (s.user.user_metadata.full_name || s.user.user_metadata.name))) || (s && s.user && s.user.email) || "?");
    const inisial = String(nama).trim().charAt(0).toUpperCase() || "?";
    const items = s
      ? [
          ["dashboard.html", "home", "Dashboard", path === "dashboard.html" && !jenis],
          ["dashboard.html?jenis=SKD#tryout", "book", "SKD", path === "dashboard.html" && jenis === "SKD"],
          ["dashboard.html?jenis=SKB#tryout", "scale", "SKB", path === "dashboard.html" && jenis === "SKB"],
          ["dashboard.html?jenis=MINI#tryout", "list", "Mini Test", path === "dashboard.html" && jenis === "MINI"],
          ["ranking.html", "trophy", "Ranking", path === "ranking.html"],
        ]
      : [
          ["index.html#program", "book", "Program", false],
          ["index.html#tryout", "file", "Tryout", false],
          ["ranking.html", "trophy", "Ranking", path === "ranking.html"],
        ];
    el.innerHTML =
      '<div class="wrap"><a class="brand" href="' + (s ? "dashboard.html" : "index.html") + '" aria-label="' + esc(K.NAMA_SITUS) + '"><img class="brand-logo" src="logo-sm.png" alt="' + esc(K.NAMA_SITUS) + '" width="75" height="40"></a>' +
      '<nav class="topnav" aria-label="Navigasi utama">' +
      items.map((i) => '<a href="' + i[0] + '"' + cur(i[3]) + ' class="nav-text">' + i[2] + "</a>").join("") +
      (s
        ? '<div class="menu-wrap"><button class="avatar" id="btnAvatar" aria-haspopup="true" aria-expanded="false" aria-label="Menu profil">' + esc(inisial) + "</button>" +
          '<div class="menu hidden" id="menuProfil" role="menu"><div class="who">' + esc(nama) + "</div>" +
          '<a href="dashboard.html#profil" role="menuitem">' + ico("user") + "Profil &amp; privasi</a>" +
          (opts.admin ? '<a href="admin.html" role="menuitem">' + ico("shield") + "Admin</a>" : "") +
          '<button id="btnKeluar" role="menuitem">' + ico("out") + "Keluar</button></div></div>"
        : '<a href="masuk.html" class="btn btn-amber btn-sm">Masuk</a>') +
      "</nav></div>";
    // navigasi bawah untuk HP (hanya bila sudah masuk)
    let bn = document.getElementById("bottomnav");
    if (bn) bn.remove();
    if (s) {
      bn = document.createElement("nav");
      bn.id = "bottomnav"; bn.className = "bottomnav"; bn.setAttribute("aria-label", "Navigasi bawah");
      bn.innerHTML = items.map((i) => '<a href="' + i[0] + '"' + cur(i[3]) + ">" + ico(i[1]) + i[2] + "</a>").join("") +
        '<a href="dashboard.html#profil">' + ico("user") + "Profil</a>";
      document.body.appendChild(bn);
      document.body.classList.add("has-bottomnav");
    }
    const b = el.querySelector("#btnKeluar");
    if (b) b.onclick = keluar;
    const av = el.querySelector("#btnAvatar"), mn = el.querySelector("#menuProfil");
    if (av) {
      const tutup = () => { mn.classList.add("hidden"); av.setAttribute("aria-expanded", "false"); };
      av.onclick = (e) => { e.stopPropagation(); const buka = mn.classList.toggle("hidden") === false; av.setAttribute("aria-expanded", String(buka)); };
      document.addEventListener("click", (e) => { if (!el.contains(e.target)) tutup(); });
      document.addEventListener("keydown", (e) => { if (e.key === "Escape") { tutup(); av.focus(); } });
    }
  }

  function footer(el) {
    el.innerHTML = `<div class="wrap">
      <div class="foot-grid">
        <div><div class="brand" style="color:#fff"><img class="brand-logo" src="logo-sm.png" alt="${esc(K.NAMA_SITUS)}" width="75" height="40"></div>
          <p class="small" style="margin-top:10px">Platform latihan mandiri untuk persiapan CPNS. Bukan lembaga resmi dan tidak berafiliasi dengan BKN atau instansi pemerintah mana pun.</p></div>
        <div class="small"><b style="color:#fff">Tautan</b><br><a href="index.html#tryout">Tryout</a><br><a href="ranking.html">Ranking</a><br><a href="index.html#faq">FAQ</a></div>
        <div class="small"><b style="color:#fff">Informasi</b><br><a href="privasi.html">Kebijakan Privasi</a><br><a href="syarat.html">Syarat & Ketentuan</a><br><a href="${esc(K.INSTAGRAM)}" target="_blank" rel="noopener">Kontak (Instagram)</a></div>
      </div>
      <p class="small" style="margin-top:20px;opacity:.7">Soal disusun berdasarkan kisi-kisi dan laporan pengalaman peserta (FR), bukan soal resmi atau bocoran.</p>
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

  window.App = { sb, rpc, sesi, wajibLogin, profil, masukGoogle, keluar, toast, fmtTgl, fmtDurasi, esc, param, topbar, footer,
                 pesanError, kodeError, ico, jenisLabel, badgeJenis, urutSubtes, tujuanSetelahLogin, PROVINSI, DISCLAIMER_RANKING, K };
})();
