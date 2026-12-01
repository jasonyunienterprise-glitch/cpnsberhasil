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

  const fmtTgl = (d) =>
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

  async function topbar(el, opts) {
    opts = opts || {};
    const s = opts.sesi !== undefined ? opts.sesi : await sesi();
    el.innerHTML =
      '<div class="wrap"><a class="brand" href="index.html"><span class="logo">B</span><span>' + esc(K.NAMA_SITUS) + "</span></a>" +
      '<nav class="topnav">' +
      '<a href="index.html#program" class="hide-sm">Program</a>' +
      '<a href="index.html#tryout">Tryout</a>' +
      '<a href="ranking.html">Ranking</a>' +
      (s
        ? '<a href="dashboard.html" class="btn btn-amber btn-sm">Dashboard</a>' + (opts.admin ? '<a href="admin.html">Admin</a>' : "") + '<button id="btnKeluar" class="hide-sm">Keluar</button>'
        : '<a href="masuk.html" class="btn btn-amber btn-sm">Masuk</a>') +
      "</nav></div>";
    const b = el.querySelector("#btnKeluar");
    if (b) b.onclick = keluar;
  }

  function footer(el) {
    el.innerHTML = `<div class="wrap">
      <div class="foot-grid">
        <div><div class="brand" style="color:#fff"><span class="logo">B</span>${esc(K.NAMA_SITUS)}</div>
          <p class="small" style="margin-top:10px">Platform latihan mandiri untuk persiapan CPNS. Bukan lembaga resmi dan tidak berafiliasi dengan BKN atau instansi pemerintah mana pun.</p></div>
        <div class="small"><b style="color:#fff">Tautan</b><br><a href="index.html#tryout">Tryout</a><br><a href="ranking.html">Ranking</a><br><a href="index.html#faq">FAQ</a></div>
        <div class="small"><b style="color:#fff">Informasi</b><br><a href="privasi.html">Kebijakan Privasi</a><br><a href="syarat.html">Syarat & Ketentuan</a><br><a href="${esc(K.INSTAGRAM)}" target="_blank" rel="noopener">Kontak (Instagram)</a></div>
      </div>
      <p class="small" style="margin-top:20px;opacity:.7">Soal disusun berdasarkan kisi-kisi dan laporan pengalaman peserta (FR), bukan soal resmi atau bocoran.</p>
    </div>`;
  }

  const PROVINSI = ["Aceh","Sumatera Utara","Sumatera Barat","Riau","Kepulauan Riau","Jambi","Sumatera Selatan","Kepulauan Bangka Belitung","Bengkulu","Lampung","DKI Jakarta","Jawa Barat","Banten","Jawa Tengah","DI Yogyakarta","Jawa Timur","Bali","Nusa Tenggara Barat","Nusa Tenggara Timur","Kalimantan Barat","Kalimantan Tengah","Kalimantan Selatan","Kalimantan Timur","Kalimantan Utara","Sulawesi Utara","Gorontalo","Sulawesi Tengah","Sulawesi Barat","Sulawesi Selatan","Sulawesi Tenggara","Maluku","Maluku Utara","Papua","Papua Barat","Papua Barat Daya","Papua Selatan","Papua Tengah","Papua Pegunungan"];

  const DISCLAIMER_RANKING = "Ranking ini hanya membandingkan pengguna CPNS Berhasil yang mengerjakan paket yang sama. Bukan peringkat resmi pemerintah, bukan seluruh peserta CPNS Indonesia, dan bukan prediksi kelulusan.";

  window.App = { sb, rpc, sesi, wajibLogin, profil, masukGoogle, keluar, toast, fmtTgl, fmtDurasi, esc, param, topbar, footer,
                 pesanError, kodeError, urutSubtes, tujuanSetelahLogin, PROVINSI, DISCLAIMER_RANKING, K };
})();
