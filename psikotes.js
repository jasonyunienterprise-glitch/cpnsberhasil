// Latihan Psikotes (peserta): daftar tes, pengerjaan, dan hasil. Soal, waktu, dan penilaian dari server.
const Psikotes = (() => {
  const M = PsiMesin, esc = App.esc, $ = (q, r = document) => r.querySelector(q), $$ = (q, r = document) => [...r.querySelectorAll(q)];
  let box, D, H = {}, J = null, LAP = [], UID = "", jeda = null, tombolKey = null, jaga = false;

  const KET = { "Kecepatan dan ketelitian": "Kerja cepat dan stabil di bawah tekanan waktu", "Verbal": "Latihan TPA: hubungan kata, kosakata, dan pengetahuan", "Angka dan logika": "Latihan TPA: berhitung, membaca pola, menarik kesimpulan",
    "Gambar dan ingatan": "Pola visual, ruang, dan daya ingat", "Kepribadian": "Kecenderungan cara bekerja, tanpa jawaban benar atau salah", "Menggambar": "Latihan dan cek mandiri, tanpa skor" };
  const ARTI = { "Ketelitian": ["Lebih melihat gambaran besar daripada rincian", "Cukup teliti saat dibutuhkan", "Rincian menjadi perhatian utama"],
    "Kepemimpinan": ["Lebih nyaman mengikuti arahan", "Mau memimpin bila diminta", "Kuat dorongannya untuk memimpin"],
    "Kerja sama": ["Tidak bergantung pada kelompok", "Seimbang antara tim dan diri sendiri", "Sangat berorientasi pada tim"],
    "Kemandirian": ["Lebih nyaman dengan arahan yang jelas", "Mandiri pada tugas yang dikenal", "Terbiasa bekerja tanpa pengawasan"],
    "Semangat berprestasi": ["Puas dengan target yang wajar", "Mau mengejar target bila bermakna", "Terdorong melampaui target"],
    "Ketenangan emosi": ["Ekspresif, perasaan mudah terlihat", "Umumnya terkendali", "Tenang di bawah tekanan"],
    "Kecepatan kerja": ["Memilih bekerja dengan tempo tenang", "Menyesuaikan tempo dengan kebutuhan", "Suka tempo cepat dan tidak menunda"],
    "Keteraturan": ["Luwes, tidak terpaku pada susunan", "Rapi pada hal yang penting", "Sangat tertata dan terjadwal"],
    "Pengambilan keputusan": ["Berhati-hati dan suka meminta pendapat", "Memutuskan setelah cukup informasi", "Berani dan cepat memutuskan"],
    "Kepatuhan pada aturan": ["Lebih suka keleluasaan", "Mengikuti aturan yang dipahami alasannya", "Berpegang teguh pada prosedur"] };
  const ARTI_DISC = { D: "tegas, cepat memutuskan, mengejar hasil", I: "ramah, antusias, pandai memengaruhi", S: "sabar, setia, menjaga kerukunan", C: "teliti, taat aturan, mengutamakan mutu" };
  const TK = [["Rendah", "b-bad"], ["Sedang", "b-warn"], ["Tinggi", "b-ok"]], T_GOYANG = [["Goyah", "b-bad"], ["Cukup stabil", "b-warn"], ["Stabil", "b-ok"]], T_TAHAN = [["Menurun", "b-bad"], ["Sedikit menurun", "b-warn"], ["Terjaga", "b-ok"]];
  const lencana = (t, n = TK) => `<span class="badge ${n[t][1]}">${n[t][0]}</span>`;
  const jam = (d) => Math.floor(d / 60) + ":" + String(d % 60).padStart(2, "0"), lama = (d) => d < 60 ? d + " detik" : Math.floor(d / 60) + " menit" + (d % 60 ? " " + d % 60 + " detik" : "");
  const CATATAN = `<p class="ps-sumber">Hasil ini untuk latihan, bukan hasil psikotes resmi. Batas rendah, sedang, dan tinggi ditentukan CPNS Berhasil.</p>`;
  const URL0 = "psikotes.html?program=psi", tesnya = (id) => D.tes.find((t) => t.id === id);
  const ruang = { ambil: (id) => { try { return JSON.parse(localStorage.getItem("cb_psi_" + id)) || {}; } catch (e) { return {}; } }, simpan: (id, x) => { try { localStorage.setItem("cb_psi_" + id, JSON.stringify(x)); } catch (e) {} }, hapus: (id) => { try { localStorage.removeItem("cb_psi_" + id); } catch (e) {} } };

  function pasang(html, judul) {
    clearInterval(jeda); if (tombolKey) document.removeEventListener("keydown", tombolKey); tombolKey = null; jaga = false;
    box.innerHTML = html; scrollTo({ top: 0, behavior: "instant" }); document.title = (judul || "Latihan Psikotes dan TPA") + " — CPNS Berhasil";
    const h = $("h1", box); if (h) { h.tabIndex = -1; h.focus({ preventScroll: true }); }
  }
  const pergi = (q, ganti) => { history[ganti ? "replaceState" : "pushState"](null, "", URL0 + q); return rute(); };
  // menu yang aktif mengikuti halaman tanpa muat ulang
  function tandaiMenu() {
    const n = App.param("laporan") || App.param("bagian") === "laporan" ? "Laporan" : App.param("hasil") || App.param("bagian") === "riwayat" ? "Riwayat" : "Tes";
    $$("#sidebar .sb-utama a, #bottomnav a, .topnav .nav-text", document).forEach((a) => (a.textContent.trim() === n ? a.setAttribute("aria-current", "page") : a.removeAttribute("aria-current")));
  }
  async function rute() {
    tandaiMenu();
    const h = App.param("hasil"), t = App.param("tes"), l = App.param("laporan");
    if (h) return bukaHasil(h);
    if (J && l) return bukaLaporan(l);
    if (J && App.param("bagian") === "tujuan") return halTujuan();
    if (App.param("bagian") === "laporan") return halLaporan();
    if (App.param("bagian") === "riwayat") return halRiwayat();
    if (t && tesnya(t) && tesnya(t).terbuka) return siap(tesnya(t));
    return menu();
  }
  function mundur(akhir, habis) {
    const w = $(".ps-waktu"), awal = akhir - Date.now();
    const f = () => { const s = Math.max(0, Math.ceil((akhir - Date.now()) / 1000)); w.textContent = jam(s); w.classList.toggle("dikit", s <= 60 && awal > 120000); if (!s) { clearInterval(jeda); habis(); } };
    f(); if (akhir > Date.now()) jeda = setInterval(f, 250);
  }
  const bar = (j, waktu = true) => `<div class="ps-bar"><h1>${j}</h1>${waktu ? `<span class="ps-waktu" role="timer" aria-label="Sisa waktu"></span>` : ""}</div>`;
  const kaki = (id) => `<div class="ps-aksi"><a class="btn btn-primary" href="${URL0}&tes=${id}" data-ke="&tes=${id}">Ulangi latihan</a>${J && J.tujuan.length && D.akses && D.riwayat.length ? '<button type="button" class="btn btn-ghost" data-laporan>Buat laporan</button>' : ""}<a class="btn btn-ghost" href="${URL0}" data-ke="">Kembali ke daftar</a></div>`;
  // selama penjualan paket Psikotes belum dibuka, psikotes masih ikut Full Akses SKB Hukum
  const dijual = () => H.FULL_PSI, namaPaket = () => dijual() ? "paket Psikotes + TPA" : "Full Akses SKB Hukum";
  const tombolPaket = () => dijual() ? `<a class="btn btn-amber" href="paket.html?program=psi&produk=FULL_PSI">Lihat paket, mulai ${App.rupiah(H.FULL_PSI.harga)}</a>` : '<a class="btn btn-amber" href="paket.html?program=skb">Lihat Full Akses</a>';

  // ---------- daftar tes ----------
  const isiTes = (t) => [t.jumlah ? t.jumlah + (t.jenis === "pasangan" ? " pasangan" : t.jenis === "disc" ? " nomor" : " soal") : "", t.menit ? t.menit + " menit" : ""].filter(Boolean).join(", ");
  function menu() {
    const grup = [...new Set(D.tes.map((t) => t.grup))], akhir = (id) => D.riwayat.find((r) => r.tes_id === id), gratis = D.tes.filter((t) => t.gratis && t.aktif).map((t) => t.nama);
    pasang(`<header class="ph"><h1>Latihan Psikotes dan TPA</h1><p>Sudah termasuk latihan Tes Potensi Akademik (TPA). Pilih satu tes, kerjakan dengan waktu, lalu baca hasil dan analisisnya.</p></header>
      ${D.akses || !D.tes.length ? "" : `<div class="card ps-kunci"><p><b>${gratis.length ? esc(gratis.join(" dan ")) + " bisa dicoba gratis." : `Semua tes terbuka dengan ${namaPaket()}.`}</b>${gratis.length ? " Tes lainnya" + (J && J.tujuan.length ? " dan laporan lengkap" : "") + ` terbuka dengan ${namaPaket()}.` : ""}</p>${tombolPaket()}</div>`}
      ${kartuTujuan()}
      ${grup.map((g) => `<section class="ps-grup"><div><h2>${esc(g)}</h2><p>${KET[g] || ""}</p></div><ul>${D.tes.filter((t) => t.grup === g).map((t) => { const r = akhir(t.id), i = isiTes(t);
        return `<li class="ps-baris"><div><b>${esc(t.nama)}</b>${t.aktif ? "" : ' <span class="badge b-warn">Nonaktif</span>'}<span>${esc(t.deskripsi)}${i ? `. ${i}` : ""}</span>${r ? `<a href="${URL0}&hasil=${r.id}" data-ke="&hasil=${r.id}">Terakhir: ${esc(M.ringkas(t.jenis, r.hasil))}</a>` : ""}</div>${t.terbuka ? `<a class="btn btn-primary btn-sm" href="${URL0}&tes=${t.id}" data-ke="&tes=${t.id}" aria-label="Buka ${esc(t.nama)}">Buka</a>` : `<span class="ps-gembok">${App.ico("lock")}Terkunci</span>`}</li>`; }).join("")}</ul></section>`).join("") || '<div class="card"><p style="margin:0">Belum ada tes yang dibuka.</p></div>'}
      ${D.tes.some((t) => ["pasangan", "disc"].includes(t.jenis)) ? `<p class="ps-sumber">Pernyataan pada tes kepribadian ditulis CPNS Berhasil dan bukan butir PAPI Kostick atau DISC asli.</p>` : ""}`);
  }

  // ---------- daftar laporan dan riwayat ----------
  const kosong = (t, p, aksi) => `<div class="card ps-kosong"><h2>${t}</h2><p>${p}</p><div class="ps-aksi">${aksi}</div></div>`;
  const keTes = `<a class="btn btn-primary" href="${URL0}" data-ke="">Pilih tes</a>`;
  function halLaporan() {
    const bisa = J && J.tujuan.length && D.akses && D.riwayat.length;
    pasang(`<header class="ph"><h1>Laporan</h1><p>Gabungan hasil tes Anda, dibandingkan dengan tujuan yang Anda pilih.</p></header>
      ${LAP.length ? `${kartuTujuan()}<section class="ps-grup"><div><h2>Laporan Anda</h2><p>Isinya tetap seperti saat dibuat</p></div><ul>${LAP.map((l) => `<li class="ps-baris"><div><b>${esc(l.nama)}</b><span>${App.fmtTgl(l.dibuat)}${l.formasi ? ". " + esc(l.formasi) : ""}</span></div><a class="btn btn-ghost btn-sm" href="${URL0}&laporan=${l.id}" data-ke="&laporan=${l.id}" aria-label="Lihat laporan ${esc(l.nama)}, ${App.fmtTgl(l.dibuat)}">Lihat</a></li>`).join("")}</ul></section>`
        : !D.akses ? kosong("Belum ada laporan", J && J.tujuan.length ? `Laporan pribadi terbuka dengan ${namaPaket()}.` : "Laporan sedang disiapkan.", J && J.tujuan.length ? tombolPaket() : keTes)
        : bisa ? kartuTujuan() : kosong("Belum ada laporan", J && J.tujuan.length ? "Kerjakan minimal satu tes, lalu buat laporan dari hasilnya." : "Laporan sedang disiapkan. Hasil tes Anda tetap tersimpan di Riwayat.", keTes)}`, "Laporan Psikotes");
  }
  function halRiwayat() {
    pasang(`<header class="ph"><h1>Riwayat</h1><p>${D.riwayat.length ? (D.riwayat.length >= 60 ? "60 latihan terakhir Anda." : D.riwayat.length + " latihan yang sudah selesai.") : "Hasil setiap latihan tersimpan di sini."}</p></header>
      ${D.riwayat.length ? '<section class="ps-grup ps-penuh"><ul id="psRiwayat"></ul></section>' : kosong("Belum ada riwayat", "Kerjakan satu tes untuk melihat hasil dan analisisnya.", keTes)}`, "Riwayat Psikotes");
    const rw = $("#psRiwayat"); if (rw) { let n = 20; const f = () => { rw.innerHTML = D.riwayat.slice(0, n).map((r) => { const t = tesnya(r.tes_id); return t ? `<li class="ps-baris"><div><b>${esc(t.nama)}</b><span>${App.fmtTgl(r.selesai)}. ${esc(M.ringkas(t.jenis, r.hasil))}</span></div><a class="btn btn-ghost btn-sm" href="${URL0}&hasil=${r.id}" data-ke="&hasil=${r.id}" aria-label="Lihat hasil ${esc(t.nama)}, ${App.fmtTgl(r.selesai)}">Lihat</a></li>` : ""; }).join("") + (D.riwayat.length > n ? '<li><button type="button" class="btn btn-ghost btn-sm">Tampilkan semua</button></li>' : ""); const b = $("button", rw); if (b) b.onclick = () => { n = 60; f(); }; }; f(); }
  }

  // ---------- tujuan, persetujuan, dan laporan ----------
  const VERSI_IZIN = "v1", kunciT = () => "cb_psi_tujuan_" + UID;
  const pilihan = () => { try { return JSON.parse(localStorage.getItem(kunciT())) || {}; } catch (e) { return {}; } };
  const simpanT = (x) => { try { localStorage.setItem(kunciT(), JSON.stringify(x)); } catch (e) {} };
  // tujuan yang dipilih; bila belum memilih di perangkat ini, dari laporan terakhir
  function tujuanku() {
    if (!J || !J.tujuan.length) return null; const p = pilihan(), l = LAP[0] || {}, kode = p.kode || l.tujuan, t = J.tujuan.find((x) => x.kode === kode);
    return t ? { t, formasi: p.kode ? p.formasi || "" : l.formasi || "" } : null;
  }
  const kotakIzin = () => `<div class="card izin"><h2>Persetujuan</h2><ul><li>Yang disimpan: hasil tes, gaya kerja, gaya perilaku, dan laporan Anda. Gambar tidak disimpan.</li><li>Yang bisa membuka: Anda dan admin CPNS Berhasil. Setiap kali admin membuka hasil lengkap atau laporan, sistem mencatatnya. Daftar nilai tes terlihat admin tanpa dicatat.</li><li>Data tidak dikirim ke AI dan tidak dibagikan ke instansi.</li><li>Disimpan paling lama 24 bulan. Anda bisa menghapusnya kapan saja. <a href="privasi.html#psikotes" target="_blank" rel="noopener">Kebijakan privasi</a></li></ul><label><input type="checkbox" id="psIzin">Saya setuju hasil latihan saya disimpan untuk membuat laporan.</label></div>`;
  const setuju = async () => { await App.rpc("psikotes_izin", { p_versi: VERSI_IZIN, p_setuju: true }); J = await App.rpc("psikotes_tujuan_daftar"); };
  function kartuTujuan() {
    if (!J || !J.tujuan.length || !D.tes.length) return ""; const p = tujuanku(), n = new Set(D.riwayat.map((r) => r.tes_id)).size;
    if (!p) return `<section class="card ps-tujuan"><div><h2>Untuk apa Anda berlatih?</h2><p>Pilih tujuan, misalnya ${esc(J.tujuan[0].nama)}. Penjelasan tes${D.akses ? " dan laporan" : ""} akan mengikuti tujuan itu.</p></div><div class="ps-aksi"><a class="btn btn-primary" href="${URL0}&bagian=tujuan" data-ke="&bagian=tujuan">Pilih tujuan</a></div></section>`;
    return `<section class="card ps-tujuan"><div><h2>${esc(p.t.nama)}${p.formasi ? `, ${esc(p.formasi)}` : ""}${p.t.terbit === false ? ' <span class="badge b-warn">Draf, hanya admin</span>' : ""}</h2><p>${!D.akses ? "Penjelasan setiap tes mengikuti tujuan ini." : n ? `${n} tes sudah dikerjakan. Laporan memakai hasil terbaru dari setiap tes, dan makin lengkap bila tesnya bertambah.` : "Kerjakan minimal satu tes, lalu buat laporan."}</p></div><div class="ps-aksi">${D.akses && n ? '<button type="button" class="btn btn-primary" data-laporan>Buat laporan</button>' : ""}<a class="btn btn-ghost" href="${URL0}&bagian=tujuan" data-ke="&bagian=tujuan">Tujuan dan data</a></div></section>`;
  }
  function halTujuan(kodeAwal, formasiAwal, centang) {
    if (!J.tujuan.length) return menu();
    const asal = App.param("tes") ? "&tes=" + encodeURIComponent(App.param("tes")) : "", p = tujuanku(), kode = kodeAwal || (p ? p.t.kode : J.tujuan[0].kode), t = J.tujuan.find((x) => x.kode === kode), izin = J.izin, perlu = D.akses && !izin, ada = D.riwayat.length || LAP.length;
    const ket = t.kriteria === "internal" ? "Bukan standar seleksi resmi. Disusun CPNS Berhasil dan belum ditinjau psikolog." : t.kriteria === "ahli" ? "Bukan standar seleksi resmi. Disusun CPNS Berhasil dan sudah ditinjau ahli." : "Mengacu pada sumber resmi yang disebut di laporan. Pengaitannya ke tes dibuat CPNS Berhasil.";
    const y = scrollY; pasang(`<header class="ph"><h1>Untuk apa Anda berlatih psikotes?</h1><p>Tujuan menentukan cara hasil Anda dibaca. Bisa diganti kapan saja, dan laporan lama tidak berubah.</p></header>
      <fieldset class="tj-k"><legend class="sr-only">Tujuan</legend><div class="tj">${J.tujuan.map((x) => `<label class="card"><input type="radio" name="tj" value="${x.kode}" ${x === t ? "checked" : ""}><div><b>${esc(x.nama)}</b>${x.terbit === false ? ' <span class="badge b-warn">Draf, hanya admin</span>' : ""}<p>${esc(x.keterangan)}</p></div></label>`).join("")}</div></fieldset>
      <div class="card"><label for="psFormasi">Formasi yang Anda lamar (boleh kosong)</label><input id="psFormasi" maxlength="80" placeholder="Contoh: Analis Kebijakan Ahli Pertama" value="${esc(formasiAwal ?? (p ? p.formasi : ""))}"></div>
      <div class="card"><h2>Yang dibandingkan untuk ${esc(t.nama)}</h2><p class="small muted">${ket}</p><div class="tbl"><table><thead><tr><th>Kompetensi</th><th>Kaitannya dengan pekerjaan</th></tr></thead><tbody>${t.kompetensi.map((k) => `<tr><td><b>${esc(k.nama)}</b><br><span class="small muted">${k.peran === "utama" ? "Utama" : "Pendukung"}</span></td><td>${esc(k.guna)}</td></tr>`).join("")}</tbody></table></div></div>
      ${perlu ? kotakIzin() : ""}<div id="psGalat" aria-live="polite"></div><div class="ps-aksi"><button type="button" class="btn btn-primary" id="psSimpan" ${perlu ? "disabled" : ""}>Simpan tujuan</button><a class="btn btn-ghost" href="${URL0}${asal}" data-ke="${asal}">Kembali</a></div>
      ${izin || ada ? `<section class="ps-grup" style="margin-top:28px"><div><h2>Data psikotes Anda</h2><p>Hanya data latihan psikotes. Try Out tidak ikut terhapus.</p></div><ul>
        ${izin ? `<li class="ps-baris"><div><b>Persetujuan</b><span>Disetujui ${App.fmtTgl(izin.disetujui)}. Bila dicabut, laporan baru tidak bisa dibuat. Hasil lama tetap ada sampai Anda hapus.</span></div><button type="button" class="btn btn-ghost btn-sm" id="psCabut">Cabut</button></li>` : ""}
        ${ada ? `<li class="ps-baris"><div><b>Semua hasil dan laporan</b><span>Dihapus permanen dan tidak bisa dikembalikan.</span></div><button type="button" class="btn btn-danger btn-sm" id="psHapus">Hapus semua</button></li>` : ""}</ul></section>` : ""}`, "Tujuan latihan");
    if (kodeAwal) { scrollTo({ top: y, behavior: "instant" }); $("[name=tj]:checked").focus({ preventScroll: true }); }
    const iz = $("#psIzin"), b = $("#psSimpan"), gagal = (e) => { $("#psGalat").innerHTML = `<div class="alert alert-bad">${esc(App.pesanError(e))}</div>`; $("#psGalat").scrollIntoView({ block: "center" }); };
    $$("[name=tj]").forEach((r) => (r.onchange = () => halTujuan(r.value, $("#psFormasi").value, iz && iz.checked)));
    if (iz) { iz.checked = !!centang; b.disabled = !iz.checked; iz.onchange = () => (b.disabled = !iz.checked); }
    b.onclick = async () => { b.disabled = true; try { if (perlu) await setuju(); simpanT({ kode, formasi: $("#psFormasi").value.trim() }); await pergi(asal); App.toast("Tujuan tersimpan."); } catch (e) { b.disabled = false; gagal(e); } };
    const c = $("#psCabut"); if (c) c.onclick = async () => { if (!confirm("Cabut persetujuan? Laporan baru tidak bisa dibuat sampai Anda setuju lagi.")) return; c.disabled = true; try { await App.rpc("psikotes_izin", { p_versi: VERSI_IZIN, p_setuju: false }); J = await App.rpc("psikotes_tujuan_daftar"); halTujuan(); App.toast("Persetujuan dicabut."); } catch (e) { c.disabled = false; gagal(e); } };
    const h = $("#psHapus"); if (h) h.onclick = async () => { if (!confirm("Hapus semua hasil dan laporan psikotes Anda? Data tidak bisa dikembalikan.")) return; h.disabled = true; try { await App.rpc("psikotes_hapus", { p_id: null }); await segar(); halTujuan(); App.toast("Semua data psikotes dihapus."); } catch (e) { h.disabled = false; gagal(e); } };
  }
  const segar = async () => { [D, LAP] = await Promise.all([App.rpc("psikotes_daftar"), J ? App.rpc("psikotes_laporan_daftar") : []]); };
  async function buatLaporan(b) {
    const p = tujuanku(); if (!p || !J.izin) { await pergi("&bagian=tujuan"); App.toast(p ? "Setujui penyimpanan hasil dulu, lalu buat laporan." : "Pilih tujuan dulu, lalu buat laporan."); return; }
    b.disabled = true; try { const L = await App.rpc("psikotes_buat_laporan", { p_tujuan: p.t.kode, p_formasi: p.formasi }); LAP = await App.rpc("psikotes_laporan_daftar"); history.pushState(null, "", URL0 + "&laporan=" + L.id); laporan(L); }
    catch (e) { b.disabled = false; App.toast(App.pesanError(e), 5000); }
  }
  const galatHal = (j, e) => pasang(`<header class="ph"><h1>${j}</h1></header><div class="alert alert-bad">${esc(App.pesanError(e))}</div><div class="ps-aksi"><a class="btn btn-ghost" href="${URL0}" data-ke="">Kembali ke daftar</a></div>`);
  async function bukaLaporan(id) {
    pasang('<div class="loading">Memuat laporan…</div>');
    try { laporan(await App.rpc("psikotes_laporan_lihat", { p_id: id })); } catch (e) { galatHal("Laporan tidak bisa dibuka", e); }
  }
  function laporan(L) {
    const i = LAP.findIndex((x) => x.id === L.id), lama = i < 0 ? [] : LAP.slice(i + 1), lalu = lama.find((x) => x.tujuan === L.tujuan.kode && x.versi_tujuan === L.tujuan.versi) || lama[0];
    pasang(`<div class="ps-aksi no-cetak"><button type="button" class="btn btn-primary" id="psCetak">Simpan sebagai PDF</button><a class="btn btn-ghost" href="${URL0}" data-ke="">Kembali ke daftar</a>${i < 0 ? "" : '<button type="button" class="btn btn-ghost" id="psHapusL">Hapus laporan</button>'}</div><article class="lap">${PsiLaporan.susun(L, { logo: "logo-sm.png", lalu })}</article>`, "Laporan psikotes " + L.tujuan.nama);
    $("#psCetak").onclick = () => print();
    const h = $("#psHapusL"); if (h) h.onclick = () => hapus(h, L.id, "Hapus laporan ini? Hasil tesnya tetap ada.", "Laporan dihapus.");
  }
  async function hapus(b, id, tanyaan, pesan) {
    if (!confirm(tanyaan)) return; b.disabled = true;
    try { await App.rpc("psikotes_hapus", { p_id: id }); await segar(); await pergi("", true); App.toast(pesan); } catch (e) { b.disabled = false; App.toast(App.pesanError(e), 5000); }
  }

  // ---------- persiapan ----------
  function siap(t) {
    const mode = t.pengaturan.mode, i = isiTes(t), pk = tujuanku(), tj = J && J.tujuan.length ? (pk ? pk.t : J.tujuan.find((x) => x.kode === "umum") || J.tujuan[0]) : null, untuk = tj ? PsiLaporan.sebelum(tj, t.id) : "";
    const perlu = tj && !J.izin && ["pasangan", "disc"].includes(t.jenis);   // tes tentang diri sendiri: minta persetujuan dulu
    pasang(`<header class="ph"><h1>${esc(t.nama)}</h1><p>${esc(t.deskripsi)}</p></header>${untuk ? `<div class="card ps-untuk"><h2>Untuk apa tes ini</h2>${untuk}<p class="small" style="margin:10px 0 0"><a href="${URL0}&bagian=tujuan&tes=${t.id}" data-ke="&bagian=tujuan&tes=${t.id}">${pk ? "Ganti tujuan" : "Pilih tujuan Anda"}</a></p></div>` : ""}${perlu ? kotakIzin() : ""}<div class="card ps-siap"><h2>Cara mengerjakan</h2><ol>${esc(t.petunjuk).split("\n").map((x) => `<li>${x}</li>`).join("")}</ol>
      ${mode ? `<fieldset class="ps-durasi"><legend>Durasi</legend><div class="ps-opsi">${mode.map((m, k) => `<label><input type="radio" name="dur" value="${k}" ${k ? "" : "checked"}>${esc(m.nama)}: ${m.n} ${t.jenis === "pauli" ? "interval" : "lajur"} × ${m.d % 60 ? m.d + " detik" : m.d / 60 + " menit"}</label>`).join("")}</div></fieldset>` : i ? `<p><b>${i}</b>${t.menit ? ". Jawaban terkirim sendiri saat waktu habis." : ". Tanpa batas waktu."}</p>` : ""}
      <div id="psGalat" aria-live="polite"></div><div class="ps-aksi"><button type="button" class="btn btn-primary" id="psMulai">Mulai</button><a class="btn btn-ghost" href="${URL0}" data-ke="">Kembali</a></div></div>`, t.nama);
    const iz = $("#psIzin"); if (iz) { $("#psMulai").disabled = true; iz.onchange = () => ($("#psMulai").disabled = !iz.checked); }
    $("#psMulai").onclick = async (e) => {
      const b = e.currentTarget, m = $("[name=dur]:checked"); b.disabled = true;
      try { if (perlu && !J.izin) await setuju(); const s = await App.rpc("psikotes_mulai", { p_tes: t.id, p_mode: m ? +m.value : 0 });
        if (t.jenis === "panduan") panduan(t, s.panduan); else if (s.angka) jumlahkan(t, s); else if (t.jenis === "pasangan") gaya(t, s); else if (t.jenis === "disc") disc(t, s); else soal(t, s);
      } catch (x) { b.disabled = false; $("#psGalat").innerHTML = `<div class="alert alert-bad">${esc(App.pesanError(x))}</div>`; }
    };
  }
  // kirim jawaban; bila gagal, jawaban tetap tersimpan dan bisa dikirim ulang
  async function kirim(id, jawaban) {
    clearInterval(jeda); const k = $("#psKirim"); if (k) k.disabled = true;
    try { const h = await App.rpc("psikotes_selesai", { p_id: id, p_jawaban: jawaban }); ruang.hapus(id); D = await App.rpc("psikotes_daftar"); history.replaceState(null, "", URL0 + "&hasil=" + id); hasil(h); return true; }
    catch (e) {
      const kosong = /JAWABAN_KOSONG/.test((e && e.message) || ""); if (k) k.disabled = false;
      let g = $("#psGagal"); if (!g) { g = document.createElement("div"); g.id = "psGagal"; g.setAttribute("role", "alert"); $("h1", box).closest(".ps-bar, .ph").after(g); }
      g.innerHTML = `<div class="alert alert-bad">${kosong ? "Belum ada jawaban yang bisa dinilai." : esc(App.pesanError(e)) + " Jawaban Anda belum hilang."} <button type="button" class="btn btn-ghost btn-sm">${kosong ? "Ulangi" : "Kirim lagi"}</button></div>`;
      $("button", g).onclick = () => kosong ? rute() : kirim(id, jawaban); scrollTo({ top: 0, behavior: "instant" }); return false;
    }
  }

  // ---------- pilihan dan isian ----------
  const teks = (s) => App.mt(s, (x) => esc(x).replace(/_([^_]+)_/g, "<em>$1</em>"));   // $rumus$ dirender KaTeX, _kata_ jadi miring
  const tanya = (s) => { const [a, b] = s.soal.split(" ⇄ "); return b == null ? teks(s.soal) : `<span class="ps-banding"><span>${esc(a)}</span><span>${esc(b)}</span></span>`; };
  const gambar = (s) => s.gambar ? `<img class="ps-gambar" src="${esc(s.gambar)}" alt="Pola gambar nomor ${s.n} dengan pilihan A sampai ${"ABCDE"[s.opsi.length - 1]}">` : "";
  function soal(t, s) {
    const simpanan = ruang.ambil(s.id), J = simpanan.j || {}, batas = Date.now() + s.sisa * 1000, HF = "ABCDE";
    if (s.hafal && !simpanan.siap && s.sisa > t.menit * 60) return hafalan(t, s, () => { ruang.simpan(s.id, { ...simpanan, siap: 1 }); soal(t, { ...s, sisa: Math.min((batas - Date.now()) / 1000, t.menit * 60) }); });
    const angka = t.jenis === "isian" && s.soal.every((x) => /^[-+x:()., \d]+$/.test(x.soal)), n = s.soal.length;
    const satu = (x) => t.jenis === "isian" ? `<label><i>${x.n}.</i><span>${teks(x.soal)}</span><input name="q${x.n}" ${angka ? 'inputmode="text" class="num"' : 'autocapitalize="characters"'} maxlength="40" spellcheck="false" value="${esc(J[x.n] || "")}"></label>`
      : `<fieldset class="ps-soal"><legend>${x.n}. ${tanya(x)}</legend>${gambar(x)}<div class="ps-opsi${x.gambar ? " ps-huruf" : x.opsi.length === 2 ? " ps-dua" : ""}">${x.opsi.map((o, k) => `<label><input type="radio" name="q${x.n}" value="${HF[k]}" ${J[x.n] === HF[k] ? "checked" : ""}>${x.gambar || x.opsi.length === 2 ? "" : HF[k] + ". "}${teks(o)}</label>`).join("")}</div></fieldset>`;
    pasang(bar(esc(t.nama)) + `<form autocomplete="off" class="${t.jenis === "isian" ? angka ? "ps-hitung" : "ps-isian" : "ps-daftar"}"><div>${s.soal.map(satu).join("")}</div><div class="ps-kirim"><span id="psIsi" aria-live="off"></span><button class="btn btn-primary" id="psKirim">Selesai</button></div></form>`, t.nama);
    const f = $("form"), hitung = () => { const k = Object.values(J).filter((v) => String(v).trim()).length; $("#psIsi").textContent = `${k} dari ${n} terjawab`; return k; };
    f.oninput = (e) => { J[e.target.name.slice(1)] = e.target.value; ruang.simpan(s.id, { siap: 1, j: J }); hitung(); };
    f.onkeydown = (e) => { if (e.key === "Enter" && e.target.matches(".ps-hitung input, .ps-isian input")) { e.preventDefault(); const l = $$("input", f), k = l[l.indexOf(e.target) + 1]; (k || $("#psKirim")).focus(); } };
    f.onsubmit = async (e) => { e.preventDefault(); const k = hitung(); if (k < n && !confirm(`${n - k} soal belum dijawab. Selesaikan sekarang?`)) return; kirim(s.id, J); };
    hitung(); mundur(Date.now() + s.sisa * 1000, () => kirim(s.id, J));
  }
  function hafalan(t, s, lanjut) {
    pasang(bar("Hafalkan daftar ini") + `<div class="card ps-hafal"><dl>${Object.entries(s.hafal).map(([k, v]) => `<div><dt>${esc(k)}</dt><dd>${v.map(esc).join(", ")}</dd></div>`).join("")}</dl></div><div class="ps-aksi"><button type="button" class="btn btn-primary" id="psLanjut">Saya siap, mulai soal</button></div>`, t.nama);
    $("#psLanjut").onclick = lanjut; mundur(Date.now() + (s.sisa - t.menit * 60) * 1000, lanjut);
  }

  // ---------- kepribadian ----------
  const belum = (nama) => { const x = $$(`fieldset, table`, box).find((f) => nama(f)); if (x) { x.scrollIntoView({ block: "center" }); const i = $("input", x); if (i) i.focus({ preventScroll: true }); App.toast("Masih ada nomor yang belum diisi."); } return !!x; };
  function gaya(t, s) {
    const J = ruang.ambil(s.id).j || {}, n = s.soal.length;
    pasang(bar(esc(t.nama), false) + `<form class="ps-daftar" novalidate><div>${s.soal.map((x) => `<fieldset class="ps-soal"><legend>${x.n}. ${esc(x.soal)}</legend><div class="ps-opsi">${x.opsi.map((o, k) => `<label><input type="radio" name="q${x.n}" value="${"AB"[k]}" ${J[x.n] === "AB"[k] ? "checked" : ""}>${esc(o)}</label>`).join("")}</div></fieldset>`).join("")}</div><div class="ps-kirim"><span id="psIsi"></span><button class="btn btn-primary" id="psKirim">Lihat profil</button></div></form>`, t.nama);
    const f = $("form"), hitung = () => ($("#psIsi").textContent = `${Object.keys(J).length} dari ${n} terisi`); hitung();
    f.onchange = (e) => { J[e.target.name.slice(1)] = e.target.value; ruang.simpan(s.id, { j: J }); hitung(); };
    f.onsubmit = (e) => { e.preventDefault(); if (!belum((x) => !$(":checked", x))) kirim(s.id, J); };
  }
  function disc(t, s) {
    const J = ruang.ambil(s.id).j || {}, n = s.soal.length, HF = "ABCD";   // J[n] = [paling, tidak]
    pasang(bar(esc(t.nama), false) + `<form class="ps-daftar" novalidate>${s.soal.map((x) => `<table class="ds-tabel card"><thead><tr><th scope="col">Nomor ${x.n}</th><th scope="col">Paling sesuai</th><th scope="col">Paling tidak</th></tr></thead><tbody>${x.opsi.map((o, k) => `<tr><td>${esc(o)}</td>${[0, 1].map((z) => `<td><label><input type="radio" name="${"pk"[z]}${x.n}" value="${HF[k]}" ${(J[x.n] || [])[z] === HF[k] ? "checked" : ""} aria-label="${esc(o)}: ${z ? "paling tidak sesuai" : "paling sesuai"}"></label></td>`).join("")}</tr>`).join("")}</tbody></table>`).join("")}<div class="ps-kirim"><span id="psIsi"></span><button class="btn btn-primary" id="psKirim">Lihat profil</button></div></form>`, t.nama);
    const f = $("form"), hitung = () => ($("#psIsi").textContent = `${Object.values(J).filter((x) => x[0] && x[1]).length} dari ${n} terisi`); hitung();
    f.onchange = (e) => { const k = e.target.name.slice(1), z = e.target.name[0] === "p" ? 0 : 1, a = (J[k] = J[k] || [null, null]); a[z] = e.target.value;
      if (a[1 - z] === a[z]) { a[1 - z] = null; $(`[name=${"pk"[1 - z]}${k}]:checked`).checked = false; } ruang.simpan(s.id, { j: J }); hitung(); };
    f.onsubmit = (e) => { e.preventDefault(); if (!belum((x) => $$(":checked", x).length < 2)) kirim(s.id, Object.fromEntries(Object.entries(J).map(([k, v]) => [k, v.join("")]))); };
  }

  // ---------- Kraepelin dan Pauli ----------
  function jumlahkan(t, s) {
    const pauli = t.jenis === "pauli", { n: jumlah, d: detik } = s.mode, satu = pauli ? "Interval" : "Lajur", T = () => ($(".kr-a", box) || {}).offsetHeight || 62; let ke = -1, pos = 0, angka = "", akhir = 0, buka = 0; const jwb = [], garis = new Set(), JEDA = 1000;
    pasang(`<div class="ps-bar"><h1>${esc(t.nama)}<span id="krKe"></span></h1><span class="ps-waktu" role="timer" aria-label="Sisa waktu"></span></div><div class="ps-arena"><div class="kr-papan">${pauli ? "" : '<div class="kr-samping" id="krKiri" aria-hidden="true"></div>'}<div class="kr-lajur"><div class="kr-isi"></div></div>${pauli ? "" : '<div class="kr-samping" id="krKanan" aria-hidden="true"></div>'}<div class="kr-jendela"></div><div class="kr-pindah hidden" role="status"></div></div><div class="ps-panel"><div class="kr-tombol" role="group" aria-label="Angka satuan">${[1, 2, 3, 4, 5, 6, 7, 8, 9, 0].map((x) => `<button type="button" data-n="${x}">${x}</button>`).join("")}</div><button type="button" class="btn btn-ghost" id="krHenti">Hentikan</button></div></div><p class="ps-sumber ps-keyboard">Di laptop, jawab dengan tombol angka pada keyboard.</p>`, t.nama);
    jaga = true; const kolom = $(".kr-isi"), w = $(".ps-waktu");
    // angka pertama di bawah; urutan berjalan ke atas
    const lukis = () => { const a = Math.max(0, pos - 3), b = Math.min(angka.length, pos + 7); kolom.innerHTML = [...angka.slice(a, b)].map((x, i) => `<div class="kr-a${a + i < pos ? " kr-lewat" : ""}${garis.has(a + i) ? " kr-garis" : ""}">${x}</div>`).reverse().join(""); kolom.style.transform = `translateY(${(pos - a) * T()}px)`; };
    const samping = (q, x) => { $(q).innerHTML = [...(x || "").slice(0, 7)].map((y) => `<div>${y}</div>`).join(""); };
    const usai = (l) => { clearInterval(jeda); ke = jumlah; jaga = false; if (tombolKey) document.removeEventListener("keydown", tombolKey); tombolKey = null; $$(".ps-panel button").forEach((b) => (b.disabled = true)); kirim(s.id, l); };
    // Kraepelin: papan dan tombol dikunci satu detik saat pindah lajur, supaya ketukan untuk soal lama tidak masuk ke lajur baru.
    // Jeda itu tidak mengurangi waktu lajur. Pauli deretnya bersambung, jadi cukup diberi garis tanpa jeda.
    const kunci = (v) => { $(".kr-papan").classList.toggle("kr-kunci", v); $(".kr-tombol").classList.toggle("kr-kunci", v); const i = $(".kr-pindah"); i.classList.toggle("hidden", !v); if (v) i.textContent = `Pindah ke lajur ${ke + 1}`; };
    const pindah = () => { if (++ke >= jumlah) return usai(jwb); jwb.push(""); buka = !pauli && ke ? Date.now() + JEDA : 0; akhir = (buka || Date.now()) + detik * 1000; if (pauli && ke) { garis.add(pos); lukis(); } if (buka) kunci(true); if (!pauli || !ke) { angka = s.angka[ke]; pos = 0; if (!pauli) { samping("#krKiri", s.angka[ke - 1]); samping("#krKanan", s.angka[ke + 1]); } lukis(); } $("#krKe").textContent = `${satu} ${ke + 1} dari ${jumlah}`; };
    const jawab = (x) => { if (ke >= jumlah || buka || pos + 2 > angka.length - 1) return; jwb[ke] += x; pos++; lukis(); };
    const TB = $(".kr-tombol"); TB.onpointerdown = (e) => { const b = e.target.closest("button"); if (b) jawab(b.dataset.n); }; TB.onclick = (e) => { if (e.detail === 0 && e.target.dataset.n) jawab(e.target.dataset.n); };
    tombolKey = (e) => { if (/^\d$/.test(e.key) && !e.repeat && !e.ctrlKey && !e.metaKey && !e.altKey) { e.preventDefault(); jawab(e.key); } }; document.addEventListener("keydown", tombolKey);
    $("#krHenti").onclick = () => usai(jwb.length > 1 ? jwb.slice(0, -1) : jwb);   // lajur yang belum penuh tidak ikut dinilai
    pindah(); const f = () => { if (buka && Date.now() >= buka) { buka = 0; kunci(false); } if (Date.now() >= akhir) pindah(); if (ke < jumlah) { const s = Math.min(detik, Math.max(0, Math.ceil((akhir - Date.now()) / 1000))); w.textContent = jam(s); w.classList.toggle("dikit", s <= 3); } }; f(); jeda = setInterval(f, 100);
  }

  // ---------- menggambar: tidak ada yang dikirim ke server ----------
  function panduan(t, p) {
    pasang(`<header class="ph"><h1>${esc(t.nama)}</h1>${p.alat ? `<p>${esc(p.alat)}</p>` : ""}</header><div class="card ps-siap"><h2>Panduan</h2><ul>${p.cara.map((x) => `<li>${esc(x)}</li>`).join("")}</ul>${p.catatan ? `<p class="small muted">${esc(p.catatan)}</p>` : ""}<div class="ps-aksi"><button type="button" class="btn btn-primary" id="psGambar">Mulai ${t.menit} menit</button><a class="btn btn-ghost" href="${URL0}" data-ke="">Kembali</a></div></div>`, t.nama);
    $("#psGambar").onclick = () => t.id === "wartegg" ? wartegg(t, p) : kertas(t, p);
  }
  const cekMandiri = (p) => `<div class="card ps-cek"><h2>Periksa sendiri</h2>${p.cek.map((x) => `<label><input type="checkbox">${esc(x)}</label>`).join("")}</div>`;
  function kertas(t, p) {
    pasang(bar(esc(t.nama)) + `<div class="card ps-siap"><p>Gambar di kertas sampai waktunya habis.</p><ul>${p.cara.map((x) => `<li>${esc(x)}</li>`).join("")}</ul><div class="ps-aksi"><button type="button" class="btn btn-primary" id="psUsai">Selesai</button></div></div>`, t.nama);
    const u = () => pasang(`<header class="ph"><h1>Cek gambar Anda</h1><p>Gambar tidak diberi skor. Centang yang sudah terpenuhi.</p></header>${cekMandiri(p)}${kaki(t.id)}`, t.nama);
    $("#psUsai").onclick = u; mundur(Date.now() + t.menit * 60000, u);
  }
  function wartegg(t, p) {
    const urut = [], gores = Array(8).fill(0);
    pasang(bar(esc(t.nama)) + `<p>${esc(t.petunjuk)} Urutannya dicatat otomatis.</p><div class="wt-kisi">${[1, 2, 3, 4, 5, 6, 7, 8].map((n) => `<figure><canvas width="400" height="400" role="img" aria-label="Kotak ${n}"></canvas><figcaption><span>Kotak ${n}<span class="ur"></span></span><button type="button" hidden aria-label="Hapus gambar kotak ${n}">Hapus</button></figcaption></figure>`).join("")}</div><div class="ps-kirim"><span id="psIsi">0 dari 8 kotak digambar</span><button type="button" class="btn btn-primary" id="psUsai">Selesai</button></div>`, t.nama);
    jaga = true;
    const garis = (g, ...q) => { g.beginPath(); q.forEach(([x, y], i) => i ? g.lineTo(x, y) : g.moveTo(x, y)); g.stroke(); };
    const RANGSANG = [(g) => { g.beginPath(); g.arc(200, 200, 8, 0, 7); g.fill(); }, (g) => { g.beginPath(); g.moveTo(95, 125); g.bezierCurveTo(105, 85, 125, 135, 140, 90); g.stroke(); }, (g) => [[90, 60], [140, 95], [190, 135]].forEach(([x, h]) => garis(g, [x, 380], [x, 380 - h])), (g) => g.fillRect(290, 80, 46, 46),
      (g) => { garis(g, [60, 340], [145, 265]); garis(g, [100, 230], [128, 268]); }, (g) => { garis(g, [110, 110], [200, 110]); garis(g, [290, 160], [290, 225]); }, (g) => { for (let i = 0; i < 8; i++) { const a = .3 + i * .42; g.beginPath(); g.arc(280 + 34 * Math.cos(a), 260 + 34 * Math.sin(a), 4, 0, 7); g.fill(); } }, (g) => { g.beginPath(); g.arc(200, 190, 100, Math.PI * 1.2, Math.PI * 1.8); g.stroke(); }];
    const catat = () => { $("#psIsi").textContent = gores.filter(Boolean).length + " dari 8 kotak digambar"; $$(".wt-kisi figure").forEach((f, i) => { $(".ur", f).textContent = urut.includes(i) ? ", urutan ke-" + (urut.indexOf(i) + 1) : ""; $("button", f).hidden = !gores[i]; }); };
    $$(".wt-kisi canvas").forEach((c, i) => {
      const g = c.getContext("2d"); let a = null; g.lineCap = g.lineJoin = "round"; g.strokeStyle = g.fillStyle = "#111";
      const awal = () => { g.fillStyle = "#fff"; g.fillRect(0, 0, 400, 400); g.fillStyle = "#111"; g.lineWidth = 6; RANGSANG[i](g); }; awal();
      const titik = (e) => { const r = c.getBoundingClientRect(); return [(e.clientX - r.left) * 400 / r.width, (e.clientY - r.top) * 400 / r.height]; };
      c.onpointerdown = (e) => { c.setPointerCapture(e.pointerId); a = titik(e); g.lineWidth = 4; garis(g, a, a); gores[i]++; if (!urut.includes(i)) urut.push(i); catat(); };
      c.onpointermove = (e) => { if (!a) return; for (const k of (e.getCoalescedEvents && e.getCoalescedEvents().length ? e.getCoalescedEvents() : [e])) { const q = titik(k); garis(g, a, q); a = q; } }; c.onpointerup = c.onpointercancel = () => (a = null);
      $("button", c.parentNode).onclick = () => { awal(); gores[i] = 0; urut.splice(urut.indexOf(i), 1); catat(); };
    });
    const u = () => { const gb = $$(".wt-kisi canvas").map((c) => c.toDataURL()), n = gores.filter(Boolean).length;
      pasang(`<header class="ph"><h1>Cek gambar Anda</h1><p>${n} dari 8 kotak digambar${urut.length ? ", urutan: " + urut.map((x) => x + 1).join(", ") : ""}. Gambar tidak diberi skor dan tidak disimpan.</p></header><div class="wt-kisi">${gb.map((x, i) => `<figure><img src="${x}" alt="Gambar kotak ${i + 1}"><figcaption>Kotak ${i + 1}</figcaption></figure>`).join("")}</div>${cekMandiri(p)}${kaki(t.id)}`, t.nama); };
    $("#psUsai").onclick = u; mundur(Date.now() + t.menit * 60000, u);
  }

  // ---------- hasil ----------
  async function bukaHasil(id) {
    pasang('<div class="loading">Memuat hasil…</div>');
    try { hasil(await App.rpc("psikotes_lihat", { p_id: id })); } catch (e) { galatHal("Hasil tidak bisa dibuka", e); }
  }
  function hasil(h) {
    gambarHasil(h); const a = $(".ps-aksi");
    if (h.terlambat) $(".ph", box).insertAdjacentHTML("afterend", '<div class="alert alert-warn">Jawaban ini terkirim setelah waktu habis, jadi tidak dipakai untuk kesimpulan laporan.</div>');
    if (J && J.tujuan.length && a && D.riwayat.some((r) => r.id === h.id)) { a.insertAdjacentHTML("beforeend", '<button type="button" class="btn btn-ghost" id="psHapusH">Hapus hasil ini</button>'); $("#psHapusH").onclick = (e) => hapus(e.currentTarget, h.id, "Hapus hasil ini? Laporan yang memakai hasil ini ikut terhapus. Data tidak bisa dikembalikan.", "Hasil dihapus."); }
  }
  function gambarHasil(h) {
    const b = h.pengaturan.batas || {}, kepala = (p) => `<header class="ph"><h1>Hasil ${esc(h.nama)}</h1><p>${p}</p></header>`, tgl = App.fmtTgl(h.selesai);
    if (h.jenis === "kreplin" || h.jenis === "pauli") return hasilJumlah(h, b, kepala, tgl);
    if (h.jenis === "pasangan") { const p = h.hasil.profil, batas = b.aspek || M.BATAS.aspek;
      const muncul = {}; Object.keys(ARTI).forEach((a) => (muncul[a] = p[a] || 0)); Object.assign(muncul, p);
      return pasang(kepala(`Bulatan terisi menunjukkan berapa kali aspek itu Anda pilih dari 9 kesempatan. ${tgl}.`) + `<div class="card">${Object.keys(muncul).sort((x, y) => muncul[y] - muncul[x]).map((a) => `<div class="ps-skala"><b>${esc(a)}</b><div class="ps-titik" role="img" aria-label="${muncul[a]} dari 9">${Array.from({ length: 9 }, (_, i) => `<i class="${i < muncul[a] ? "isi" : ""}"></i>`).join("")}</div><p>${(ARTI[a] || [])[M.naik(muncul[a], batas)] || ""}</p></div>`).join("")}</div>${CATATAN}${kaki(h.tes_id)}`, h.nama); }
    if (h.jenis === "disc") { const p = h.hasil.profil, o = M.HURUF_DISC.map((k) => p[k] || 0), mx = Math.max(5, ...o.map(Math.abs)), W = Math.min(520, Math.max(260, innerWidth - 90)), y = (n) => 100 - n / mx * 75, x = (i) => W * (i + 0.5) / 4, pc = M.puncakDisc(p);
      return pasang(kepala(`Paling menonjol: <b>${pc.join(" dan ")}</b>. ${tgl}.`) + `<div class="card"><svg viewBox="0 0 ${W} 220" class="ps-grafik" style="max-width:520px" role="img" aria-label="${M.HURUF_DISC.map((k, i) => M.NAMA_DISC[k] + " " + o[i]).join(", ")}"><line x1="0" x2="${W}" y1="100" y2="100" stroke="var(--line-2)"/><polyline fill="none" stroke="var(--ps-tinta)" stroke-width="2" points="${o.map((n, i) => x(i) + "," + y(n)).join(" ")}"/>${o.map((n, i) => `<circle cx="${x(i)}" cy="${y(n)}" r="6" fill="var(--ps-tinta)"/><text x="${x(i)}" y="${n < 0 ? y(n) + 21 : y(n) - 11}" text-anchor="middle" font-size="14" font-weight="700" fill="var(--ink)">${n > 0 ? "+" + n : n}</text><text x="${x(i)}" y="212" text-anchor="middle" font-size="14" fill="var(--muted)">${M.NAMA_DISC[M.HURUF_DISC[i]]}</text>`).join("")}</svg>${M.HURUF_DISC.map((k) => `<p class="ps-arti"><b>${M.NAMA_DISC[k]}</b>: ${ARTI_DISC[k]}.</p>`).join("")}</div>${CATATAN}${kaki(h.tes_id)}`, h.nama); }
    const r = h.hasil, t = tesnya(h.tes_id), a = M.nilai(r, t && t.menit, b), sal = (s) => !s.benar;
    const jawabnya = (s, k) => s.opsi ? k + (s.gambar ? "" : ". " + teks(s.opsi["ABCDE".indexOf(k)] || "")) : esc(k);
    const satu = (s) => { const j = (h.jawaban || {})[s.n], k = s.kunci.split("|").map((x) => jawabnya(s, x)).join(" atau ");
      return `<div class="ps-soal"><div class="ps-tanya">${s.n}. ${tanya(s)}</div>${gambar(s)}<p>${s.benar ? '<span class="badge b-ok">Benar</span>' : j ? '<span class="badge b-bad">Salah</span>' : '<span class="badge b-warn">Kosong</span>'} ${s.benar ? jawabnya(s, j) : `${j ? `Jawaban Anda ${jawabnya(s, j)}. ` : ""}Kunci: ${k}`}</p>${s.pembahasan ? `<p>${teks(s.pembahasan)}</p>` : ""}${s.diperbarui ? '<p class="small muted">Soal ini sudah diperbarui setelah Anda mengerjakannya. Yang tampil di sini masih soal dan kunci saat Anda mengerjakan, dan nilai Anda tetap.</p>' : ""}${s.kunci_berubah ? '<p class="small muted">Kunci soal ini diperbaiki setelah Anda mengerjakannya. Nilai Anda tetap memakai kunci lama.</p>' : ""}${s.cek ? '<p><span class="badge b-warn">Kunci perlu dicek</span></p>' : ""}${s.catatan ? `<p class="small muted">Catatan admin: ${esc(s.catatan)}</p>` : ""}</div>`; };
    pasang(kepala(tgl + ".") + `<div class="ps-ukur"><div><strong>${r.skor}</strong><span>Nilai</span><br>${lencana(a.tingkat)}</div><div><strong>${r.benar}</strong><span>Benar</span></div><div><strong>${r.salah}</strong><span>Salah</span></div><div><strong>${r.kosong}</strong><span>Kosong</span></div></div>
      <div class="card"><h2>Analisis</h2>${a.jawab ? `<p>Dari ${a.jawab} soal yang dijawab, ${a.tepat}% benar. Selesai dalam ${lama(r.lama)}, sekitar ${a.perSoal} detik per jawaban.</p>` : ""}<ul>${a.saran.map((x) => `<li>${x}</li>`).join("")}</ul></div>${CATATAN}${kaki(h.tes_id)}
      <div class="ps-bahas"><h2>Pembahasan</h2>${r.benar && r.benar < r.jumlah ? `<div class="seg" role="group" aria-label="Saring pembahasan"><button type="button" class="on" aria-pressed="true" data-s="1">Belum benar</button><button type="button" aria-pressed="false" data-s="0">Semua</button></div>` : ""}</div><div id="psBahas"></div>`, h.nama);
    const isi = (hanya) => ($("#psBahas").innerHTML = h.soal.filter((s) => !hanya || sal(s)).map(satu).join("") || "<p>Semua jawaban benar.</p>"); isi(r.benar < r.jumlah && r.benar > 0);
    $$(".ps-bahas .seg button").forEach((x) => (x.onclick = () => { $$(".ps-bahas .seg button").forEach((y) => { y.classList.toggle("on", y === x); y.setAttribute("aria-pressed", y === x); }); isi(x.dataset.s === "1"); }));
  }
  function hasilJumlah(r, b, kepala, tgl) {
    const lajur = r.hasil.lajur, satu = r.jenis === "pauli" ? "interval" : "lajur", h = M.kreplin(lajur, r.hasil.detik, b); if (!h) return menu();
    const W = Math.min(720, Math.max(300, innerWidth - 90)), mx = Math.max(...h.n, 5), x = (i) => 40 + (h.n.length > 1 ? i * (W - 60) / (h.n.length - 1) : (W - 60) / 2), y = (n) => 185 - n / mx * 160, saran = M.saranKreplin(h, satu);
    pasang(kepala(`${h.total} penjumlahan dikerjakan, ${h.benar} benar, ${h.salah} salah. ${tgl}.`) + `<div class="ps-ukur"><div><strong>${h.cepat.nilai}</strong><span>Kecepatan, jawaban per menit</span><br>${lencana(h.cepat.tingkat)}</div><div><strong>${h.teliti.nilai}%</strong><span>Ketelitian, jawaban benar</span><br>${lencana(h.teliti.tingkat)}</div>${h.cukup ? `<div><strong>${h.goyang.nilai}%</strong><span>Naik turun antar${satu}</span><br>${lencana(h.goyang.tingkat, T_GOYANG)}</div><div><strong>${h.tahan.nilai}%</strong><span>Ketahanan, paruh akhir dibanding awal</span><br>${lencana(h.tahan.tingkat, T_TAHAN)}</div>` : `<div class="ps-lebar"><span>Kestabilan dan ketahanan baru bisa dihitung setelah minimal 4 ${satu}.</span></div>`}</div>
      <div class="card"><h2>Jawaban per ${satu}</h2><svg viewBox="0 0 ${W} 220" class="ps-grafik" role="img" aria-label="Jawaban per ${satu}: ${h.n.join(", ")}"><line x1="30" x2="${W - 10}" y1="${y(h.rata)}" y2="${y(h.rata)}" stroke="var(--yellow-700)" stroke-dasharray="5 5"/><text x="${W - 10}" y="${y(h.rata) - 6}" text-anchor="end" font-size="14" fill="var(--yellow-700)">rata-rata ${Math.round(h.rata * 10) / 10}</text><line x1="30" x2="${W - 10}" y1="185" y2="185" stroke="var(--line-2)"/><polyline fill="none" stroke="var(--ps-tinta)" stroke-width="2.5" points="${h.n.map((n, i) => x(i) + "," + y(n)).join(" ")}"/>${h.n.map((n, i) => `<circle cx="${x(i)}" cy="${y(n)}" r="4.5" fill="var(--ps-tinta)"><title>${satu} ${i + 1}: ${n} jawaban, ${lajur[i][1]} salah</title></circle>${h.n.length <= (W < 500 ? 10 : 20) || i % 5 === 4 || !i ? `<text x="${x(i)}" y="206" text-anchor="middle" font-size="14" fill="var(--muted)">${i + 1}</text>` : ""}`).join("")}</svg></div>
      ${saran.length ? `<div class="card"><h2>Yang perlu dilatih</h2><ul>${saran.map((s) => `<li>${s}</li>`).join("")}</ul></div>` : ""}${CATATAN}${kaki(r.tes_id)}`, r.nama);
  }

  async function mulai(el, uid) {
    box = el; UID = uid || "";
    try { D = await App.rpc("psikotes_daftar"); }
    catch (e) { const belumAda = /PGRST202|could not find the function/i.test(((e && e.message) || "") + " " + ((e && e.code) || ""));
      box.innerHTML = `<header class="ph"><h1>Latihan Psikotes</h1></header>${belumAda ? '<div class="card"><p style="margin:0">Latihan psikotes sedang disiapkan.</p></div>' : `<div class="alert alert-bad">${esc(App.pesanError(e))} <button type="button" class="btn btn-ghost btn-sm">Coba lagi</button></div>`}`; const b = $("button", box); if (b) b.onclick = () => mulai(el, uid); return; }
    H = await App.harga().catch(() => ({})) || {};
    // laporan butuh v3_36; bila belum ada, latihan tetap berjalan seperti biasa
    try { [J, LAP] = await Promise.all([App.rpc("psikotes_tujuan_daftar"), App.rpc("psikotes_laporan_daftar")]); } catch (e) { J = null; LAP = []; }
    box.addEventListener("click", (e) => { const l = e.target.closest("[data-laporan]"); if (l) return buatLaporan(l); const a = e.target.closest("[data-ke]"); if (!a || e.ctrlKey || e.metaKey || e.shiftKey) return; e.preventDefault(); pergi(a.dataset.ke); });
    addEventListener("popstate", rute); addEventListener("beforeunload", (e) => { if (jaga) e.preventDefault(); });
    // cetak selalu memakai warna terang
    const akar = document.documentElement.classList; let gelap = false; addEventListener("beforeprint", () => { gelap = gelap || akar.contains("gelap"); akar.remove("gelap"); }); addEventListener("afterprint", () => { if (gelap) akar.add("gelap"); gelap = false; });
    await rute();
  }
  return { mulai };
})();
