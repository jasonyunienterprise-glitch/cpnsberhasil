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

  const sb = window.supabase.createClient(K.SUPABASE_URL, K.SUPABASE_ANON_KEY, {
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
    SUDAH_ADA_PESERTA: "Soal tidak bisa diganti karena sudah ada peserta yang mengerjakan.",
  };

  function kodeError(e) {
    const m = (e && (e.message || e.error_description || String(e))) || "";
    const k = Object.keys(PESAN).find((x) => m.includes(x));
    return k || null;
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
    if (!s) { location.href = "index.html"; throw new Error("redirect"); }
    return s;
  }

  async function profil() {
    const s = await sesi();
    if (!s) return null;
    const { data } = await sb.from("profiles").select("*").eq("id", s.user.id).maybeSingle();
    return data;
  }

  async function masukGoogle() {
    const { error } = await sb.auth.signInWithOAuth({
      provider: "google",
      options: { redirectTo: location.origin + "/dashboard.html" },
    });
    if (error) toast(pesanError(error));
  }

  async function keluar() {
    await sb.auth.signOut();
    location.href = "index.html";
  }

  function toast(msg, ms) {
    let t = document.getElementById("toast");
    if (!t) { t = document.createElement("div"); t.id = "toast"; document.body.appendChild(t); }
    t.textContent = msg;
    t.classList.add("show");
    clearTimeout(t._h);
    t._h = setTimeout(() => t.classList.remove("show"), ms || 3200);
  }

  const fmtTgl = (d) =>
    new Date(d).toLocaleString("id-ID", { timeZone: "Asia/Jakarta", day: "numeric", month: "short", year: "numeric", hour: "2-digit", minute: "2-digit" }) + " WIB";

  function esc(s) {
    return String(s == null ? "" : s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
  }

  function param(n) { return new URLSearchParams(location.search).get(n); }

  function topbar(el, opts) {
    opts = opts || {};
    el.innerHTML =
      '<div class="wrap"><a class="brand" href="index.html"><span class="logo">B</span>' + esc(K.NAMA_SITUS) + "</a>" +
      '<nav class="topnav">' +
      (opts.login ? '<a href="dashboard.html">Dashboard</a>' + (opts.admin ? '<a href="admin.html">Admin</a>' : "") + '<button id="btnKeluar">Keluar</button>' : "") +
      "</nav></div>";
    const b = el.querySelector("#btnKeluar");
    if (b) b.onclick = keluar;
  }

  const PROVINSI = ["Aceh","Sumatera Utara","Sumatera Barat","Riau","Kepulauan Riau","Jambi","Sumatera Selatan","Kepulauan Bangka Belitung","Bengkulu","Lampung","DKI Jakarta","Jawa Barat","Banten","Jawa Tengah","DI Yogyakarta","Jawa Timur","Bali","Nusa Tenggara Barat","Nusa Tenggara Timur","Kalimantan Barat","Kalimantan Tengah","Kalimantan Selatan","Kalimantan Timur","Kalimantan Utara","Sulawesi Utara","Gorontalo","Sulawesi Tengah","Sulawesi Barat","Sulawesi Selatan","Sulawesi Tenggara","Maluku","Maluku Utara","Papua","Papua Barat","Papua Barat Daya","Papua Selatan","Papua Tengah","Papua Pegunungan"];

  window.App = { sb, rpc, sesi, wajibLogin, profil, masukGoogle, keluar, toast, fmtTgl, esc, param, topbar, pesanError, kodeError, PROVINSI, K };
})();
