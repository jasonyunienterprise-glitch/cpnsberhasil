// Aturan tampil katalog Try Out: satu fungsi murni untuk Mini Try Out dan Try Out Lengkap, SKD dan SKB Hukum,
// dipakai juga oleh "Lihat sebagai peserta" di Admin (simulasi.html). Tidak memanggil server dan tidak memberi izin apa pun:
// masukannya keputusan akses resmi dari daftar_tryout, dan server tetap memeriksa hak pada setiap tindakan.
(function (akar) {
  const GRUP = [
    ["lanjut", "Lanjutkan ujian", "play"], ["siap", "Siap dikerjakan", "bolt"], ["voucher", "Gratis dengan voucher", "ticket"],
    ["beli", "Buka akses", "lock"], ["lain", "Jadwal dan paket lainnya", "cal"], ["selesai", "Selesai", "check"],
  ];
  const urutGrup = (g) => GRUP.findIndex((x) => x[0] === g);
  const tipe = (t) => t.tipe || (t.jenis === "MINI" ? "MINI" : "FULL");
  // jenis produk, terpisah dari status akses peserta
  const produk = (t) => t.mode_akses === "berbayar" ? { k: "bayar", t: "Berbayar" } : t.mode_akses === "voucher" ? { k: "voucher", t: "Gratis dengan voucher" }
    : t.perlu_voucher ? { k: "voucher", t: "Akses dengan voucher" } : { k: "gratis", t: "Gratis" };
  const waktu = (d) => d ? new Date(d).getTime() : NaN;

  // ctx: { sekarang, voucher: Map(id → {sampai}) | null (belum tersedia), bisaBeli: boleh dibeli satuan }
  function golong(t, ctx) {
    const c = ctx || {}, now = c.sekarang == null ? Date.now() : +c.sekarang, jadwal = t.pakai_jadwal !== false, mini = tipe(t) === "MINI", p = produk(t);
    const belum = jadwal && now < waktu(t.mulai), lewat = jadwal && now > waktu(t.selesai);
    const tukar = c.voucher ? c.voucher.has(t.id) : null;   // null = data kampanye belum tersedia
    const h = (keadaan, grup, alasan, status, aksi) => ({ keadaan, grup, alasan, status: { ikon: status[0], label: status[1], nada: status[2] }, aksi: aksi || [] });
    const A = (jenis, label, peran) => ({ jenis, label, peran });
    if (t.attempt_id && t.attempt_selesai) return h("selesai", "selesai", "Peserta sudah mengirim jawaban. Setiap paket dikerjakan satu kali.", ["check", mini && t.total != null ? "Selesai, nilai " + t.total : "Selesai", "ok"],
      [A("hasil", "Lihat hasil", "utama")].concat(t.ranking_dibuka ? A("ranking", "Lihat ranking", "kedua") : []));
    if (t.attempt_id) return h("lanjut", "lanjut", "Sesi ujian masih berjalan.", ["clock", "Sedang dikerjakan", "jalan"], [A("lanjut", "Lanjutkan", "utama")]);
    if (Number(t.jumlah_soal) === 0) return h("kosong", "lain", "Paket belum berisi soal.", ["cal", "Segera hadir", "netral"]);
    if (lewat) return h("tutup", "lain", "Waktu ujian sudah berakhir.", ["lock", "Ujian ditutup", "netral"], t.ranking_dibuka ? [A("ranking", "Lihat ranking", "kedua")] : []);
    if (t.status_akses === "dicabut") return h("dicabut", "lain", "Akses paket ini dicabut. Hubungi admin bila kamu merasa ini keliru.", ["lock", "Akses dicabut", "netral"]);
    const vcr = A("voucher", "Gunakan voucher", "voucher"), jdw = A("jadwal", "Lihat jadwal", "kedua");
    const habis = t.status_akses === "kedaluwarsa";
    if (t.punya_akses) return belum
      ? h("soon", "lain", p.k === "gratis" ? "Gratis, menunggu jadwal dibuka." : "Akses sudah aktif, menunggu jadwal dibuka.", ["cal", "Belum dibuka", "netral"], [jdw])
      : h("siap", "siap", p.k === "gratis" ? "Gratis tanpa syarat dan bisa dimulai sekarang." : "Akses aktif dan bisa dimulai sekarang.", ["check", p.k === "gratis" ? "Siap dikerjakan" : "Akses aktif", "ok"], [A("mulai", "Mulai", "utama")]);
    if (p.k === "voucher") {
      // penukaran masih dibuka: tetap di kelompok voucher walau ujiannya belum mulai
      if (tukar || (tukar === null && !belum)) return h(belum ? "soon" : "kunci", "voucher", belum ? "Voucher sudah bisa ditukar. Ujian menunggu jadwal dibuka." : "Terbuka setelah kode voucher diterima.",
        belum ? ["cal", "Belum dibuka", "netral"] : ["lock", "Terkunci", "netral"], [{ ...vcr, peran: "voucher-utama" }].concat(belum ? jdw : []));
      return h(belum ? "soon" : "kunci", "lain", "Saat ini tidak ada voucher yang bisa ditukar untuk paket ini.", belum ? ["cal", "Belum dibuka", "netral"] : ["lock", "Terkunci", "netral"], belum ? [jdw] : []);
    }
    if (belum) return h("soon", "lain", "Menunggu jadwal dibuka.", ["cal", "Belum dibuka", "netral"], [jdw]);
    if (p.k === "bayar") return h(habis ? "berakhir" : "kunci", "beli", habis ? "Masa akses sudah berakhir. Riwayat dan hasil tetap tersimpan." : mini ? "Terbuka dengan paket Full Akses." : "Terbuka dengan pembelian satuan atau paket Full Akses.",
      habis ? ["clock", "Akses berakhir", "netral"] : ["lock", "Terkunci", "netral"], [A("beli", habis ? "Perbarui akses" : "Buka akses", "utama")].concat(tukar || (tukar === null && !mini && !habis) ? vcr : []));
    return h("kunci", "lain", "Paket belum bisa dibuka dari akun ini.", ["lock", "Terkunci", "netral"]);
  }
  // judul kelompok voucher hanya menyebut "gratis" bila semua anggotanya kampanye akses gratis
  const judulGrup = (g, list) => g === "voucher" && list.some((t) => t.mode_akses !== "voucher") ? "Akses dengan voucher" : (GRUP.find((x) => x[0] === g) || [, ""])[1];

  // ---------- kartu ----------
  const tgl = (d) => new Date(d).toLocaleDateString("id-ID", { timeZone: "Asia/Jakarta", day: "numeric", month: "short", year: "numeric" });
  const jam = (d) => new Date(d).toLocaleString("id-ID", { timeZone: "Asia/Jakarta", day: "numeric", month: "short", year: "numeric", hour: "2-digit", minute: "2-digit" }) + " WIB";
  const status = (s) => `<span class="ak-status ak-${s.nada}">${akar.App.ico(s.ikon)}${akar.App.esc(s.label)}</span>`;
  // k: { prog, namaProg, topik, hargaTo, ulang (judul asal | null), nilai (html) }
  function kartu(t, g, k) {
    const App = akar.App, esc = App.esc, mini = tipe(t) === "MINI", nama = App.namaTO(t.judul, k.prog), p = produk(t);
    const harga = !mini && k.hargaTo ? " " + App.rupiah(k.hargaTo.harga) : "";
    const tombol = g.aksi.map((a) => {
      const nm = ` aria-label="${esc(a.label + (a.jenis === "beli" ? harga : "") + ", " + nama)}"`, kls = `btn ak-btn ak-${a.peran}`;
      if (a.jenis === "mulai") return `<button type="button" class="${kls}" data-mulai="${t.id}"${nm}>${a.label}</button>`;
      if (a.jenis === "voucher") return `<button type="button" class="${kls}" data-voucher="${t.id}" aria-haspopup="dialog"${nm}>${App.ico("ticket")}${a.label}</button>`;
      if (a.jenis === "jadwal") return `<button type="button" class="${kls}" data-jadwal="${t.id}" aria-haspopup="dialog"${nm}>${a.label}</button>`;
      const ke = a.jenis === "lanjut" ? `ujian.html?a=${t.attempt_id}` : a.jenis === "hasil" ? `hasil.html?a=${t.attempt_id}` : a.jenis === "ranking" ? `ranking.html?t=${t.id}` : `paket.html?program=${k.prog}${harga ? "&to=" + t.id : ""}`;
      return `<a class="${kls}" href="${ke}"${nm}>${a.label}${a.jenis === "beli" && harga ? `<span class="ak-harga">${harga}</span>` : ""}</a>`;
    }).join("");
    const w = t.pakai_jadwal !== false ? tgl(t.mulai) + " – " + tgl(t.selesai) : t.akses_berakhir && t.punya_akses ? "Akses s.d. " + tgl(t.akses_berakhir) : "Tanpa batas waktu";
    const batas = k.voucher && k.voucher.get(t.id) && k.voucher.get(t.id).sampai;
    const ket = g.grup === "voucher" ? (g.keadaan === "soon" ? `Ujian dibuka ${jam(t.mulai)}. ` : "") + (batas ? `Tukar kode sebelum ${jam(batas)}.` : "Kode dibagikan di grup komunitas.")
      : g.keadaan === "soon" ? `${p.k !== "gratis" && t.punya_akses ? "Aksesmu sudah aktif. " : ""}Dibuka ${jam(t.mulai)}.${g.grup === "lain" && p.k === "voucher" && !t.punya_akses ? " " + g.alasan : ""}`
      : g.grup === "beli" ? (g.keadaan === "berakhir" ? "Riwayat dan hasilmu tetap tersimpan." : mini ? `Terbuka dengan paket Full Akses ${k.namaProg}.` : k.hargaTo ? `Beli satuan atau buka semua Try Out ${k.namaProg} dengan Full Akses.` : `Buka semua Try Out ${k.namaProg} dengan Full Akses.`)
      : g.keadaan === "tutup" && !t.ranking_dibuka && t.pengumuman && new Date(t.pengumuman) > new Date() ? `Ranking diumumkan ${jam(t.pengumuman)}.`
      : ["dicabut", "kunci", "kosong"].includes(g.keadaan) ? g.alasan : "";
    return `<article class="ak-kartu ak-g-${g.grup}" data-to="${t.id}" data-keadaan="${g.keadaan}" data-grup="${g.grup}">
      <div class="ak-info"><h3>${esc(nama)}</h3><p class="ak-sub">${esc(mini ? k.topik : "Try Out Lengkap")}<span class="ak-produk">${p.t}</span>${k.ulang !== undefined ? `<span class="ak-produk">Latihan ulang</span>` : ""}</p>
        <ul class="ak-meta" aria-label="Rincian paket"><li>${App.ico("list")}${t.jumlah_soal} soal</li><li>${App.ico("clock")}${t.durasi_menit} menit</li><li>${App.ico("cal")}${w}</li></ul>
        ${k.nilai || ""}${ket ? `<p class="ak-ket">${esc(ket)}</p>` : ""}${k.ulang !== undefined ? `<p class="ak-ket">${k.ulang ? "Soal diambil dari " + esc(App.namaTO(k.ulang, k.prog)) + "." : "Berisi soal dari paket sebelumnya."}</p>` : ""}</div>
      <div class="ak-st">${status(g.status)}</div>${tombol ? `<div class="ak-aksi">${tombol}</div>` : ""}</article>`;
  }
  const api = { GRUP, golong, produk, tipe, urutGrup, judulGrup, kartu, status, jam };
  akar.AksesKatalog = api;
  if (typeof module !== "undefined") module.exports = api;
})(typeof window !== "undefined" ? window : globalThis);
