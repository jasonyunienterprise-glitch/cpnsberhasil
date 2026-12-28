// Admin → Psikotes: pengaturan tes, kunci dan pembahasan, serta hasil peserta. Setiap perubahan tercatat di Log Audit.
const PsiAdmin = (() => {
  const esc = App.esc, M = PsiMesin, $ = (q, r = document) => r.querySelector(q);
  let box, bank = null, tes = [], tab = "tes", fTes = "", fJenis = "cek", hTes = "", hCari = "", hMulai = 0, lCari = "", lMulai = 0;
  const BATAS = { cepat: ["Kecepatan", "jawaban per menit"], teliti: ["Ketelitian", "% benar"], goyang: ["Naik turun", "%, makin kecil makin stabil"], tahan: ["Ketahanan", "% paruh akhir"], skor: ["Nilai", "0 sampai 100"], aspek: ["Aspek", "kali dipilih, dari 9"] };
  const galat = (e) => /PGRST20|schema cache|does not exist|could not find/i.test(((e && e.message) || "") + " " + ((e && e.code) || "")) ? "Menu ini aktif setelah migrations/v3_33_psikotes.sql dijalankan di Supabase (SQL Editor)." : App.pesanError(e);
  const ambil = async (q) => { const { data, error } = await q; if (error) throw error; return data || []; };

  async function buka(el) {
    box = el; box.innerHTML = '<div class="loading">Memuat…</div>';
    try {
      const [t, s] = await Promise.all([ambil(App.sb.from("psikotes_tes").select("*").order("urutan")), semuaSoal("id,tes_id,kunci,cek,status,aktif,masalah").then((x) => ((bank = x), x)).catch(() => ((bank = null), semuaSoal("tes_id,kunci,cek")))]);   // tanpa v3_39: daftar kunci lama
      tes = t.map((x) => { const l = s.filter((y) => y.tes_id === x.id); return { ...x, jumlah: l.length, kosong: l.filter((y) => y.kunci == null).length, cek: l.filter((y) => y.kunci != null && (bank ? PsiBank.perlu(y, x) : y.cek)).length }; });
      kerangka();
    } catch (e) { box.innerHTML = `<div class="card"><div class="alert alert-warn" style="margin:0">${esc(galat(e))}</div></div>`; }
  }
  // Supabase mengirim paling banyak 1000 baris sekali ambil
  async function semuaSoal(kolom) { const r = []; for (let i = 0; ; i += 1000) { const x = await ambil(App.sb.from("psikotes_soal").select(kolom).order("id").range(i, i + 999)); r.push(...x); if (x.length < 1000) return r; } }

  function kerangka() {
    if (!tes.length) { box.innerHTML = '<div class="card"><p style="margin:0">Belum ada tes. Jalankan ketiga berkas isi psikotes di Supabase (SQL Editor), lalu buka menu ini lagi.</p></div>'; return; }
    box.innerHTML = `<div class="seg pa-bagian" role="group" aria-label="Bagian psikotes" style="margin-bottom:14px">${[["tes", "Tes"], ["soal", "Bank soal"], ["hasil", "Hasil peserta"], ["laporan", "Laporan peserta"], ["tujuan", "Tujuan"], ["peta", "Peninjauan"], ["jual", "Penjualan"]].map(([k, n]) => `<button type="button" data-k="${k}" class="${tab === k ? "on" : ""}" aria-pressed="${tab === k}">${n}${k === "soal" ? ' <span class="pb-n" id="paN" hidden></span>' : ""}</button>`).join("")}</div><div class="card" id="paBagian" aria-live="polite"></div>`;
    $(".seg", box).onclick = (e) => { const b = e.target.closest("button"); if (b) { tab = b.dataset.k; kerangka(); $(`[data-k=${tab}]`, box).focus(); } };
    lencanaCek(tes.reduce((a, t) => a + t.cek + t.kosong, 0));
    ({ tes: daftarTes, soal: bank ? bankSoal : daftarSoal, hasil: daftarHasil, laporan: daftarLaporan, tujuan: daftarTujuan, peta: daftarPeta, jual: penjualan })[tab]();
  }

  const lencanaCek = (n) => { const x = $("#paN"); if (x) { x.textContent = n; x.hidden = !n; x.title = `${n} soal perlu dicek`; } };
  const bankSoal = () => PsiBank.buka($("#paBagian"), tes, bank, (n) => { lencanaCek(n); tes.forEach((t) => { const l = bank.filter((y) => y.tes_id === t.id); t.cek = l.filter((y) => y.kunci != null && PsiBank.perlu(y, t)).length; t.kosong = l.filter((y) => y.kunci == null).length; }); });

  // ---------- tes ----------
  function daftarTes() {
    const el = $("#paBagian"), cek = tes.reduce((a, t) => a + t.cek, 0), kosong = tes.reduce((a, t) => a + t.kosong, 0);
    el.innerHTML = `${cek || kosong ? `<div class="alert alert-warn">${[cek && `${cek} kunci perlu dicek`, kosong && `${kosong} soal belum punya kunci dan tidak tampil ke peserta`].filter(Boolean).join(". ")}. <button type="button" class="btn btn-ghost btn-sm" id="paKeSoal">Periksa kunci</button></div>` : ""}
      <p class="small muted">Tes gratis terbuka untuk semua akun. Tes lainnya mengikuti aturan di bagian Penjualan. Batas baru dipakai untuk tes yang dikerjakan setelahnya. Hasil lama yang belum menyimpan batas ikut memakai batas baru, nilainya tetap.</p>
      <ul class="pa-list">${tes.map((t) => { const b = t.pengaturan.batas; return `<li data-id="${t.id}"><div class="pa-baris"><div><b>${esc(t.nama)}</b><br><span class="small muted">${esc(t.grup)}${t.jumlah ? `. ${t.jumlah} soal${t.cek ? `, ${t.cek} perlu dicek` : ""}${t.kosong ? `, ${t.kosong} tanpa kunci` : ""}` : ""}</span></div>
        <label><input type="checkbox" data-f="aktif" ${t.aktif ? "checked" : ""}>Tampil</label><label><input type="checkbox" data-f="gratis" ${t.gratis ? "checked" : ""}>Gratis</label>
        ${t.menit || b ? `<button type="button" class="btn btn-ghost btn-sm" data-atur aria-expanded="false" aria-label="Atur ${esc(t.nama)}">Atur</button>` : ""}</div>
        <form class="pa-atur" hidden>${t.menit ? `<label>Waktu (menit)<input type="number" name="menit" min="1" max="180" required value="${t.menit}"></label>` : ""}${Object.entries(b || {}).map(([k, [x, y]]) => `<fieldset><legend>${BATAS[k][0]} <span class="muted">(${BATAS[k][1]})</span></legend>${[x, y].map((v, i) => `<label>${k === "goyang" ? ["Stabil sampai", "Cukup sampai"][i] : ["Sedang mulai", "Tinggi mulai"][i]}<input type="number" name="${k}${i}" min="0" max="200" required value="${v}"></label>`).join("")}</fieldset>`).join("")}<button class="btn btn-primary btn-sm">Simpan</button></form></li>`; }).join("")}</ul>`;
    const k = $("#paKeSoal"); if (k) k.onclick = () => { tab = "soal"; fTes = ""; fJenis = cek ? "cek" : "kosong"; kerangka(); };
    const simpan = async (id, ubah) => { await App.rpc("admin_psikotes_tes", { p_id: id, p_ubah: ubah }); const t = tes.find((x) => x.id === id), { batas, ...sisa } = ubah; Object.assign(t, sisa); if (batas) t.pengaturan.batas = { ...t.pengaturan.batas, ...batas }; App.toast("Tersimpan."); };
    el.onclick = (e) => { const b = e.target.closest("[data-atur]"); if (!b) return; const f = $("form", b.closest("li")); f.hidden = !f.hidden; b.setAttribute("aria-expanded", !f.hidden); if (!f.hidden) $("input", f).focus(); };
    el.onchange = async (e) => { const c = e.target.closest("[data-f]"); if (!c) return; c.disabled = true; try { await simpan(c.closest("li").dataset.id, { [c.dataset.f]: c.checked }); } catch (x) { c.checked = !c.checked; App.toast(galat(x)); } c.disabled = false; };
    el.onsubmit = async (e) => { e.preventDefault(); const f = e.target, id = f.closest("li").dataset.id, t = tes.find((x) => x.id === id), u = {}, b = $("button", f);
      if (f.menit) u.menit = +f.menit.value; if (t.pengaturan.batas) u.batas = Object.fromEntries(Object.keys(t.pengaturan.batas).map((k) => [k, [+f[k + 0].value, +f[k + 1].value]]));
      b.disabled = true; try { await simpan(id, u); f.hidden = true; const a = $("[data-atur]", f.closest("li")); a.setAttribute("aria-expanded", "false"); a.focus(); } catch (x) { App.toast(galat(x)); } b.disabled = false; };
  }

  // ---------- penjualan (v3_38) ----------
  async function penjualan() {
    const el = $("#paBagian"); el.innerHTML = '<div class="loading">Memuat…</div>';
    let j, k; try { [j, k] = await Promise.all([App.rpc("admin_psikotes_jual"), App.rpc("admin_konten_paket").catch(() => [])]); }
    catch (e) { el.innerHTML = `<div class="alert alert-warn" style="margin:0">${/PGRST20|schema cache|does not exist|could not find/i.test(((e && e.message) || "") + ((e && e.code) || "")) ? "Bagian ini aktif setelah migrations/v3_38_program_psikotes.sql dijalankan di Supabase (SQL Editor)." : esc(App.pesanError(e))}</div>`; return; }
    const rp = App.rupiah, h = j.paket || {}, buka = !!j.sejak;
    // teks paket yang sudah diterbitkan admin tidak diubah otomatis, jadi diingatkan di sini
    const teks = (kode) => { const x = (k || []).find((y) => y.kode === kode); return x && x.terbit ? JSON.stringify(x.terbit) : ""; }, ingat = [];
    if (teks("FULL_KOMBO") && !/psikotes/i.test(teks("FULL_KOMBO"))) ingat.push("Teks Paket Komplit belum menyebut Psikotes.");
    if (/psikotes/i.test(teks("FULL_SKB"))) ingat.push("Teks Full Akses SKB Hukum masih menyebut Psikotes.");
    el.innerHTML = `<h2>${buka ? "Penjualan Psikotes terbuka" : "Penjualan Psikotes belum dibuka"}</h2>
      <p>${buka ? `Dibuka ${App.fmtTgl(j.sejak)}. ${j.pemilik_psi} akun punya akses Psikotes, dan ${j.pemilik_lama} pemilik Full Akses SKB Hukum lama tetap bisa membuka psikotes.` : "Sekarang psikotes masih ikut Full Akses SKB Hukum, dan paket Psikotes belum terlihat peserta."}</p>
      <ul class="pa-aturan"><li>Psikotes ${rp(h.FULL_PSI)}, SKB Hukum + Psikotes ${rp(h.FULL_SKBPSI)}, Paket Komplit ${rp(h.FULL_KOMBO)} berisi ketiga program. Harga diubah di menu Harga Paket.</li>
        <li>${buka ? "Pembeli" : "Setelah dibuka, pembeli"} baru Full Akses SKB Hukum tidak lagi mendapat psikotes, kecuali tes gratis.</li>
        <li>${buka ? "Pemilik" : `${j.pemilik_lama} pemilik`} Full Akses SKB Hukum yang lama tetap mendapat psikotes sampai masa aktifnya habis. Tautan aktivasi dan pesanan lama juga.</li></ul>
      ${ingat.length ? `<div class="alert alert-warn">${ingat.join(" ")} Ubah di Harga Paket, bagian Deskripsi &amp; fasilitas.</div>` : ""}
      <button type="button" class="btn ${buka ? "btn-ghost" : "btn-primary"}" id="paJual">${buka ? "Tutup penjualan" : "Buka penjualan"}</button>`;
    $("#paJual").onclick = async (e) => {
      if (!confirm(buka ? "Tutup penjualan Psikotes?\n\nPaket Psikotes hilang dari halaman pembelian, dan psikotes kembali ikut semua Full Akses SKB Hukum. Pembeli Psikotes tetap punya aksesnya." : "Buka penjualan Psikotes sekarang?\n\nPaket Psikotes langsung terlihat peserta. Pembeli baru Full Akses SKB Hukum tidak lagi mendapat psikotes.")) return;
      const b = e.currentTarget; b.disabled = true;
      try { await App.rpc("admin_psikotes_jual", { p_buka: !buka }); App.toast(buka ? "Penjualan ditutup." : "Penjualan dibuka."); await penjualan(); $("#paJual").focus(); } catch (x) { b.disabled = false; App.toast(galat(x)); }
    };
  }

  // ---------- soal dan kunci (dipakai selama v3_39 belum dijalankan) ----------
  async function daftarSoal() {
    const el = $("#paBagian"), pakai = tes.filter((t) => ["pilihan", "isian"].includes(t.jenis));
    el.innerHTML = `<div class="pa-sar"><select id="paTes" aria-label="Tes"><option value="">Semua tes</option>${pakai.map((t) => `<option value="${t.id}">${esc(t.nama)} (${t.jumlah})</option>`).join("")}</select><select id="paJenis" aria-label="Status kunci"><option value="cek">Perlu dicek</option><option value="kosong">Belum ada kunci</option><option value="semua">Semua soal</option></select></div><p class="small muted" id="paInfo"></p><ul class="pa-list" id="paSoal"></ul><button type="button" class="btn btn-ghost" id="paLagi" hidden>Muat lagi</button>`;
    $("#paTes").value = fTes; $("#paJenis").value = fJenis; let mulai = 0, giliran = 0;
    const muat = async (tambah) => {
      const g = ++giliran;   // jawaban dari saringan lama diabaikan
      if (!tambah) { mulai = 0; $("#paSoal").innerHTML = ""; } $("#paInfo").textContent = "Memuat…";
      try {
        let q = App.sb.from("psikotes_soal").select("*").in("tes_id", fTes ? [fTes] : pakai.map((t) => t.id)); if (fJenis === "cek") q = q.eq("cek", true).not("kunci", "is", null); if (fJenis === "kosong") q = q.is("kunci", null);
        const l = await ambil(q.order("tes_id").order("nomor").range(mulai, mulai + 49)); if (g !== giliran) return; mulai += l.length;
        $("#paSoal").insertAdjacentHTML("beforeend", l.map(barisSoal).join("")); l.forEach((s) => ($(`#paSoal [data-id="${s.id}"]`)._s = s)); $("#paLagi").hidden = l.length < 50;
        $("#paInfo").textContent = mulai ? `${mulai} soal ditampilkan.` : fJenis === "cek" ? "Tidak ada kunci yang perlu dicek." : "Tidak ada soal di saringan ini.";
      } catch (e) { if (g === giliran) $("#paInfo").textContent = galat(e); }
    };
    $("#paTes").onchange = (e) => { fTes = e.target.value; muat(); }; $("#paJenis").onchange = (e) => { fJenis = e.target.value; muat(); }; $("#paLagi").onclick = () => muat(true);
    $("#paSoal").onclick = async (e) => { const li = e.target.closest("li"), b = e.target.closest("button[data-a]"); if (!b) return; const s = li._s;
      if (b.dataset.a === "ubah") { li.innerHTML = formSoal(s); $("textarea", li).focus(); }
      if (b.dataset.a === "batal") ganti(li, s);
      if (b.dataset.a === "benar") { b.disabled = true; try { await simpan(li, s, { ...s, cek: false }); App.toast("Kunci ditandai sudah benar."); } catch (x) { b.disabled = false; App.toast(galat(x)); } } };
    $("#paSoal").onsubmit = async (e) => { e.preventDefault(); const f = e.target, li = f.closest("li"), s = li._s, b = $("[type=submit]", f); b.disabled = true;
      const baru = { ...s, soal: f.soal.value.trim(), opsi: s.opsi ? s.opsi.map((_, i) => f["o" + i].value.trim()) : null, kunci: s.opsi ? [...f.querySelectorAll("[name=k]:checked")].map((x) => x.value).join("|") : f.kunci.value.trim().toUpperCase(), pembahasan: f.bahas.value.trim(), cek: f.cek.checked };
      try { await simpan(li, s, baru); App.toast("Soal tersimpan."); } catch (x) { b.disabled = false; $(".pa-galat", f).innerHTML = `<div class="alert alert-bad" style="margin:0">${esc(galat(x))}</div>`; } };
    muat();
  }
  async function simpan(li, lama, baru) {
    baru.kunci = baru.kunci || null; await App.rpc("admin_psikotes_soal", { p_id: lama.id, p_soal: baru.soal, p_opsi: baru.opsi, p_kunci: baru.kunci, p_pembahasan: baru.pembahasan, p_cek: baru.cek });
    const t = tes.find((x) => x.id === lama.tes_id); t.cek += (baru.cek && baru.kunci ? 1 : 0) - (lama.cek && lama.kunci ? 1 : 0); t.kosong += (baru.kunci ? 0 : 1) - (lama.kunci ? 0 : 1); ganti(li, baru);
  }
  const ganti = (li, s) => { const d = document.createElement("ul"); d.innerHTML = barisSoal(s); const n = d.firstElementChild; n._s = s; li.replaceWith(n); $("button", n).focus(); };
  const nama = (id) => (tes.find((t) => t.id === id) || {}).nama || id;
  const kunciTeks = (s) => s.kunci == null ? '<span class="badge b-bad">Belum ada kunci</span>' : "Kunci: <b>" + s.kunci.split("|").map((k) => s.opsi && !s.gambar ? k + ". " + esc(s.opsi["ABCDE".indexOf(k)] || "") : esc(k)).join(" atau ") + "</b>";
  const barisSoal = (s) => `<li class="pa-soal" data-id="${s.id}"><span class="small muted">${esc(nama(s.tes_id))}, nomor ${s.nomor}</span> ${s.cek ? '<span class="badge b-warn">Perlu dicek</span>' : ""}<p><b>${esc(s.soal)}</b></p>${s.gambar ? `<img src="${esc(s.gambar)}" alt="Gambar soal" loading="lazy">` : ""}${s.opsi && !s.gambar ? `<p class="small">${s.opsi.map((o, i) => "ABCDE"[i] + ". " + esc(o)).join("<br>")}</p>` : ""}<p>${kunciTeks(s)}</p>${s.pembahasan ? `<p class="small">${esc(s.pembahasan)}</p>` : ""}${s.catatan ? `<p class="small muted">Catatan: ${esc(s.catatan)}</p>` : ""}<div class="row" style="margin-top:8px"><button type="button" class="btn btn-ghost btn-sm" data-a="ubah">Ubah</button>${s.cek && s.kunci ? '<button type="button" class="btn btn-ghost btn-sm" data-a="benar">Kunci sudah benar</button>' : ""}</div></li>`;
  const formSoal = (s) => `<form class="pa-form"><b>${esc(nama(s.tes_id))}, nomor ${s.nomor}</b><label>Soal<textarea name="soal" rows="3" required>${esc(s.soal)}</textarea></label>${s.gambar ? `<img src="${esc(s.gambar)}" alt="Gambar soal">` : ""}
    ${s.opsi ? `<div class="pa-opsi">${s.opsi.map((o, i) => `<label>Pilihan ${"ABCDE"[i]}<input name="o${i}" required value="${esc(o)}"></label>`).join("")}</div><fieldset class="pa-kunci"><legend>Kunci (boleh lebih dari satu)</legend>${s.opsi.map((_, i) => `<label><input type="checkbox" name="k" value="${"ABCDE"[i]}" ${(s.kunci || "").split("|").includes("ABCDE"[i]) ? "checked" : ""}>${"ABCDE"[i]}</label>`).join("")}</fieldset>` : `<label>Kunci <span class="muted">(pisahkan dengan | bila ada dua jawaban benar)</span><input name="kunci" value="${esc(s.kunci || "")}"></label>`}
    <label>Pembahasan<textarea name="bahas" rows="2">${esc(s.pembahasan)}</textarea></label><label class="pa-cek"><input type="checkbox" name="cek" ${s.cek ? "checked" : ""}>Masih perlu dicek</label><p class="small muted" style="margin:0">Soal tanpa kunci tidak tampil ke peserta. Nilai yang sudah keluar tidak dihitung ulang.</p><div class="pa-galat" aria-live="polite"></div><div class="row"><button type="button" class="btn btn-ghost" data-a="batal">Batal</button><button type="submit" class="btn btn-primary">Simpan</button></div></form>`;

  // ---------- hasil peserta ----------
  async function daftarHasil() {
    const el = $("#paBagian");
    el.innerHTML = `<div class="pa-sar"><select id="paHTes" aria-label="Tes"><option value="">Semua tes</option>${tes.filter((t) => t.jenis !== "panduan").map((t) => `<option value="${t.id}">${esc(t.nama)}</option>`).join("")}</select><input id="paHCari" type="search" placeholder="Cari nama atau email" aria-label="Cari peserta" value="${esc(hCari)}"></div><p class="small muted" id="paHInfo"></p><div class="tbl-wrap"><table><thead><tr><th>Peserta</th><th>Tes</th><th>Hasil</th><th>Selesai</th><th><span class="sr-only">Aksi</span></th></tr></thead><tbody id="paH"></tbody></table></div><div class="row" style="justify-content:space-between;margin-top:12px"><button type="button" class="btn btn-ghost btn-sm" id="paSeb">Sebelumnya</button><button type="button" class="btn btn-ghost btn-sm" id="paBer">Berikutnya</button></div>`;
    $("#paHTes").value = hTes;
    let giliran = 0; const muat = async () => { const g = ++giliran; $("#paHInfo").textContent = "Memuat…";
      try { const r = await App.rpc("admin_psikotes_hasil", { p_tes: hTes || null, p_cari: hCari || null, p_mulai: hMulai }); if (g !== giliran) return;
        $("#paH").innerHTML = r.hasil.map((h) => { const t = tes.find((x) => x.id === h.tes_id) || {}; return `<tr><td><b>${esc(h.nama || "Tanpa nama")}</b><br><span class="small muted">${esc(h.email || "")}</span></td><td>${esc(t.nama || h.tes_id)}${h.mode ? `<br><span class="small muted">${esc(h.mode.nama)}</span>` : ""}</td><td>${h.hasil.tertutup ? '<span class="muted">Buka untuk melihat</span>' : esc(M.ringkas(t.jenis, h.hasil))}</td><td class="num">${App.fmtTgl(h.selesai)}</td><td><a class="btn btn-ghost btn-sm" target="_blank" rel="noopener" href="psikotes.html?program=psi&hasil=${h.id}" aria-label="Lihat hasil ${esc(h.nama || "")}, ${esc(t.nama || "")}">Lihat</a></td></tr>`; }).join("");
        $("#paHInfo").textContent = r.total ? `${hMulai + 1} sampai ${hMulai + r.hasil.length} dari ${r.total} hasil.` : hTes || hCari ? "Tidak ada hasil di saringan ini." : "Belum ada peserta yang mengerjakan psikotes."; $("#paSeb").disabled = !hMulai; $("#paBer").disabled = hMulai + 50 >= r.total;
      } catch (e) { if (g === giliran) $("#paHInfo").textContent = galat(e); } };
    let tm; $("#paHTes").onchange = (e) => { hTes = e.target.value; hMulai = 0; muat(); }; $("#paHCari").oninput = (e) => { clearTimeout(tm); tm = setTimeout(() => { hCari = e.target.value.trim(); hMulai = 0; muat(); }, 350); };
    $("#paSeb").onclick = () => { hMulai = Math.max(0, hMulai - 50); muat(); }; $("#paBer").onclick = () => { hMulai += 50; muat(); };
    muat();
  }

  // ---------- laporan, tujuan, dan peninjauan (v3.36) ----------
  const galat36 = (e) => /PGRST20|schema cache|does not exist|could not find/i.test(((e && e.message) || "") + " " + ((e && e.code) || "")) ? "Bagian ini aktif setelah migrations/v3_36_psikotes_laporan.sql dan v3_36_isi_tujuan.sql dijalankan di Supabase (SQL Editor)." : App.pesanError(e);
  const salah36 = (el, e) => (el.innerHTML = `<div class="alert alert-warn" style="margin:0">${esc(galat36(e))}</div>`);
  async function daftarLaporan() {
    const el = $("#paBagian");
    el.innerHTML = `<p class="small muted">Setiap laporan yang Anda buka tercatat di Log Audit.</p><div class="pa-sar"><input id="paLCari" type="search" placeholder="Cari nama atau email" aria-label="Cari peserta" value="${esc(lCari)}"></div><p class="small muted" id="paLInfo"></p><div class="tbl-wrap"><table><thead><tr><th>Peserta</th><th>Tujuan</th><th>Isi</th><th>Dibuat</th><th><span class="sr-only">Aksi</span></th></tr></thead><tbody id="paL"></tbody></table></div><div class="row" style="justify-content:space-between;margin-top:12px"><button type="button" class="btn btn-ghost btn-sm" id="paLSeb">Sebelumnya</button><button type="button" class="btn btn-ghost btn-sm" id="paLBer">Berikutnya</button></div>`;
    let giliran = 0, tm; const muat = async () => { const g = ++giliran; $("#paLInfo").textContent = "Memuat…";
      try { const r = await App.rpc("admin_psikotes_laporan", { p_cari: lCari || null, p_mulai: lMulai }); if (g !== giliran || !$("#paL")) return;
        $("#paL").innerHTML = r.laporan.map((l) => `<tr><td><b>${esc(l.nama || "Tanpa nama")}</b><br><span class="small muted">${esc(l.email || "")}</span></td><td>${esc(l.tujuan_nama)}, versi ${l.versi_tujuan}${l.formasi ? `<br><span class="small muted">${esc(l.formasi)}</span>` : ""}</td><td>${l.jumlah} tes</td><td class="num">${App.fmtTgl(l.dibuat)}</td><td><a class="btn btn-ghost btn-sm" target="_blank" rel="noopener" href="psikotes.html?program=psi&laporan=${l.id}" aria-label="Lihat laporan ${esc(l.nama || "")}, ${esc(l.tujuan_nama)}">Lihat</a></td></tr>`).join("");
        $("#paLInfo").textContent = r.total ? `${lMulai + 1} sampai ${lMulai + r.laporan.length} dari ${r.total} laporan.` : lCari ? "Tidak ada laporan di pencarian ini." : "Belum ada peserta yang membuat laporan."; $("#paLSeb").disabled = !lMulai; $("#paLBer").disabled = lMulai + 50 >= r.total;
      } catch (e) { if (g === giliran) salah36(el, e); } };
    $("#paLCari").oninput = (e) => { clearTimeout(tm); tm = setTimeout(() => { lCari = e.target.value.trim(); lMulai = 0; muat(); }, 350); };
    $("#paLSeb").onclick = () => { lMulai = Math.max(0, lMulai - 50); muat(); }; $("#paLBer").onclick = () => { lMulai += 50; muat(); };
    muat();
  }

  const STATUS = { internal: "Latihan internal, belum ditinjau", ahli: "Sudah ditinjau ahli", resmi: "Mengacu sumber resmi" }, SASAR = { tinggi: ["Tingkat Tinggi", { selaras: 1.5, dekat: 0.75 }], sedang: ["Minimal tingkat Sedang", { selaras: 0.75, dekat: 0.5 }] };
  const sasar = (t) => Object.keys(SASAR).find((k) => SASAR[k][1].selaras === t.selaras && SASAR[k][1].dekat === t.dekat) || "lain";
  const barisSumber = (s) => s.filter((x) => x.untuk !== "Peninjauan").map((x) => [x.nama, x.untuk, x.url].filter(Boolean).join(" | ")).join("\n"), peninjau = (t) => (t.sumber.find((x) => x.untuk === "Peninjauan") || {}).nama || "";
  async function daftarTujuan() {
    const el = $("#paBagian"); el.innerHTML = "Memuat…"; let T, P;
    try { [T, P] = await Promise.all([ambil(App.sb.from("psikotes_tujuan").select("*").order("urutan")), ambil(App.sb.from("psikotes_peta").select("*").order("tes_id"))]); } catch (e) { return salah36(el, e); }
    if (tab !== "tujuan") return;
    const kode = [...new Set(T.map((t) => t.kode))], semua = (k) => T.filter((t) => t.kode === k).sort((a, b) => b.versi - a.versi), jml = (id) => P.filter((p) => p.kompetensi === id).length, NAMA = {}; T.forEach((t) => t.kompetensi.forEach((k) => (NAMA[k.id] = NAMA[k.id] || k)));
    el.innerHTML = `<p class="small muted">Tujuan yang belum tampil hanya terlihat akun admin di halaman Psikotes, jadi bisa dicoba dulu. Setiap perubahan disimpan sebagai versi baru. Laporan lama tetap memakai versinya sendiri.</p>
      ${kode.length ? "" : '<div class="alert alert-warn">Belum ada tujuan. Jalankan migrations/v3_36_isi_tujuan.sql di Supabase (SQL Editor).</div>'}
      <ul class="pa-list">${kode.map((k) => { const v = semua(k), t = v[0], tampil = v.find((x) => x.terbit); return `<li data-kode="${k}"><div class="pa-baris"><div><b>${esc(t.nama)}</b> ${tampil ? `<span class="badge b-ok">Tampil, versi ${tampil.versi}</span>` : '<span class="badge b-warn">Belum tampil</span>'}<br><span class="small muted">${t.kompetensi.length} kompetensi. ${STATUS[t.kriteria]}${peninjau(t) ? `: ${esc(peninjau(t))}` : ""}.${tampil && tampil !== t ? ` Versi ${t.versi} masih draf.` : ""}</span></div>
        ${!tampil || tampil !== t ? `<button type="button" class="btn btn-primary btn-sm" data-a="terbit" aria-label="Tampilkan versi ${t.versi} ${esc(t.nama)}">Tampilkan versi ${t.versi}</button>` : ""}${tampil ? `<button type="button" class="btn btn-ghost btn-sm" data-a="tarik" aria-label="Sembunyikan ${esc(t.nama)}">Sembunyikan</button>` : ""}<button type="button" class="btn btn-ghost btn-sm" data-a="ubah" aria-label="Ubah ${esc(t.nama)}">Ubah</button></div><div class="pa-wadah"></div></li>`; }).join("")}</ul>
      ${T.length ? '<div class="row" style="margin-top:14px"><button type="button" class="btn btn-ghost" id="paTBaru">Tambah tujuan</button></div><div id="paTBaruIsi"></div>' : ""}`;
    const form = (t, baru) => { const pakai = Object.fromEntries(t.kompetensi.map((k) => [k.id, k])), semuaK = [...t.kompetensi.map((k) => k.id), ...Object.keys(NAMA).filter((id) => !pakai[id])];
      return `<form class="pa-form" ${baru ? "data-baru" : ""}><label>Nama tujuan<input name="nama" required minlength="3" maxlength="80" value="${baru ? "" : esc(t.nama)}" placeholder="Contoh: Hukum selain hakim"></label><label>Keterangan singkat<input name="keterangan" maxlength="200" value="${esc(t.keterangan)}"></label>
        <label>Sebutan bidang kerja <span class="muted">(dipakai di kalimat laporan, contoh: pekerjaan hakim)</span><input name="bidang" required maxlength="60" value="${esc(t.naskah.bidang || "")}"></label><label>Yang tidak diukur<textarea name="tidak" rows="2">${esc(t.naskah.tidak_diukur || "")}</textarea></label>
        <fieldset class="pa-komp"><legend>Kompetensi yang dibandingkan</legend>${semuaK.map((id) => { const k = pakai[id] || NAMA[id], s = sasar(k.target); return `<div data-id="${id}"><label class="pa-cek"><input type="checkbox" name="pk" ${pakai[id] ? "checked" : ""}>${esc(k.nama)} <span class="muted">(${jml(id)} tes)</span></label><select name="peran" aria-label="Peran ${esc(k.nama)}"><option value="utama" ${k.peran === "utama" ? "selected" : ""}>Utama</option><option value="pendukung" ${k.peran === "pendukung" ? "selected" : ""}>Pendukung</option></select><select name="sasar" aria-label="Target ${esc(k.nama)}">${Object.entries(SASAR).map(([a, [n]]) => `<option value="${a}" ${a === s ? "selected" : ""}>${n}</option>`).join("")}${s === "lain" ? '<option value="lain" selected>Target lain</option>' : ""}</select><textarea name="guna" rows="2" aria-label="Kaitan ${esc(k.nama)} dengan pekerjaan">${esc(k.guna || "")}</textarea></div>`; }).join("")}</fieldset>
        <label>Status target<select name="kriteria">${Object.entries(STATUS).map(([a, n]) => `<option value="${a}" ${!baru && a === t.kriteria ? "selected" : ""}>${n}</option>`).join("")}</select></label><label>Nama peninjau dan keahliannya <span class="muted">(wajib bila sudah ditinjau ahli)</span><input name="peninjau" maxlength="120" value="${baru ? "" : esc(peninjau(t))}"></label>
        <label>Sumber <span class="muted">(satu baris satu sumber: nama | kegunaan | tautan https)</span><textarea name="sumber" rows="4">${esc(baru ? "" : barisSumber(t.sumber))}</textarea></label>
        ${baru ? '<p class="small muted" style="margin:0">Penjelasan tiap tes dan saran latihan disalin dari tujuan Umum.</p>' : ""}<div class="pa-galat" aria-live="polite"></div><div class="row"><button type="button" class="btn btn-ghost" data-a="batal">Batal</button><button type="submit" class="btn btn-primary">Simpan sebagai draf</button></div></form>`; };
    const dasar = () => { const v = semua("umum"); return v[0] || T[0]; };
    const nb = $("#paTBaru"); if (nb) nb.onclick = () => { $("#paTBaruIsi").innerHTML = form(dasar(), true); $("#paTBaruIsi input").focus(); };
    el.onchange = el.onclick = null;
    el.onclick = async (e) => { const b = e.target.closest("[data-a]"); if (!b) return; const li = b.closest("[data-kode]"), a = b.dataset.a, v = li && semua(li.dataset.kode);
      if (a === "ubah") { const w = $(".pa-wadah", li); w.innerHTML = w.innerHTML ? "" : form(v[0]); if (w.innerHTML) $("input", w).focus(); }
      if (a === "batal") { b.closest("form").remove(); (li ? $("[data-a=ubah]", li) : nb).focus(); }
      if (a === "terbit" || a === "tarik") { if (a === "tarik" && !confirm(`Sembunyikan tujuan "${v[0].nama}" dari peserta? Laporan yang sudah jadi tetap bisa dibuka.`)) return; b.disabled = true;
        try { await App.rpc("admin_psikotes_tujuan_terbit", { p_kode: li.dataset.kode, p_versi: v[0].versi, p_terbit: a === "terbit" }); App.toast(a === "terbit" ? "Tujuan tampil ke peserta." : "Tujuan disembunyikan."); daftarTujuan(); } catch (x) { b.disabled = false; App.toast(galat36(x)); } } };
    el.onsubmit = async (e) => { e.preventDefault(); const f = e.target, baru = "baru" in f.dataset, t = baru ? dasar() : semua(f.closest("[data-kode]").dataset.kode)[0], b = $("[type=submit]", f), pg = $(".pa-galat", f);
      const nama = f.nama.value.trim(), kd = baru ? nama.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "").slice(0, 40) : t.kode, salah = (m) => (pg.innerHTML = `<div class="alert alert-bad" style="margin:0">${esc(m)}</div>`);
      if (baru && (kd.length < 3 || kode.includes(kd))) return salah("Nama ini sudah dipakai atau terlalu pendek. Pakai nama lain.");
      const komp = [...f.querySelectorAll("[data-id]")].filter((d) => $("[name=pk]", d).checked).map((d) => { const k = t.kompetensi.find((x) => x.id === d.dataset.id) || NAMA[d.dataset.id], s = $("[name=sasar]", d).value; return { ...k, peran: $("[name=peran]", d).value, target: s === "lain" ? k.target : SASAR[s][1], guna: $("[name=guna]", d).value.trim() }; });
      const sumber = f.sumber.value.split("\n").map((x) => x.split("|").map((y) => y.trim())).filter((x) => x[0]).map(([n, u, url]) => { const l = baru ? null : t.sumber.find((x) => x.nama === n && (x.url || "") === (url || "")); return { ...l, nama: n, untuk: u || "Rujukan", ...(url ? { url } : {}) }; }); if (f.peninjau.value.trim()) sumber.push({ nama: f.peninjau.value.trim(), untuk: "Peninjauan" });
      if (sumber.some((x) => x.url && !/^https:\/\//.test(x.url))) return salah("Tautan sumber harus diawali https://");
      b.disabled = true; try { const v = await App.rpc("admin_psikotes_tujuan", { p_kode: kd, p_terbit: false, p_isi: { nama, keterangan: f.keterangan.value.trim(), kriteria: f.kriteria.value, sumber, kompetensi: komp, naskah: { ...t.naskah, bidang: f.bidang.value.trim(), tidak_diukur: f.tidak.value.trim() }, urutan: baru ? Math.max(...T.map((x) => x.urutan)) + 1 : t.urutan } }); App.toast(`Versi ${v} tersimpan sebagai draf.`); daftarTujuan(); } catch (x) { b.disabled = false; salah(galat36(x)); } };
  }

  async function daftarPeta() {
    const el = $("#paBagian"); el.innerHTML = "Memuat…"; let P, T; const V = { "belum tervalidasi": "Belum tervalidasi", "ditinjau ahli": "Ditinjau ahli", "tervalidasi": "Tervalidasi dengan data uji" };
    try { [P, T] = await Promise.all([ambil(App.sb.from("psikotes_peta").select("*").order("tes_id")), ambil(App.sb.from("psikotes_tujuan").select("*").order("urutan"))]); } catch (e) { return salah36(el, e); }
    if (tab !== "peta") return;
    const NAMA = {}; T.forEach((t) => t.kompetensi.forEach((k) => (NAMA[k.id] = k.nama))); P.sort((a, b) => tes.findIndex((t) => t.id === a.tes_id) - tes.findIndex((t) => t.id === b.tes_id));
    el.onclick = null; el.innerHTML = `<p class="small muted">Kaitan tes dengan kompetensi disusun CPNS Berhasil. Ubah statusnya hanya setelah ahli benar-benar memeriksanya, karena status ini memengaruhi kalimat di laporan baru.</p><ul class="pa-list">${P.map((p, i) => `<li data-i="${i}"><div><b>${esc(nama(p.tes_id))}</b> <span class="muted">untuk ${esc((NAMA[p.kompetensi] || p.kompetensi).toLowerCase())}</span><br><span class="small muted">${esc(p.alasan)}</span></div><form class="pa-tinjau"><label>Status<select name="v">${Object.entries(V).map(([a, n]) => `<option value="${a}" ${a === p.validasi ? "selected" : ""}>${n}</option>`).join("")}</select></label><label>Peninjau<input name="p" maxlength="120" value="${esc(p.peninjau || "")}"></label><button class="btn btn-ghost btn-sm" aria-label="Simpan status ${esc(nama(p.tes_id))}, ${esc(NAMA[p.kompetensi] || p.kompetensi)}">Simpan</button></form></li>`).join("")}</ul>`;
    el.onsubmit = async (e) => { e.preventDefault(); const f = e.target, p = P[f.closest("li").dataset.i], b = $("button", f); b.disabled = true; try { await App.rpc("admin_psikotes_peta", { p_tes: p.tes_id, p_kompetensi: p.kompetensi, p_validasi: f.v.value, p_peninjau: f.p.value }); App.toast("Status tersimpan."); } catch (x) { App.toast(galat36(x), 5000); } b.disabled = false; };
  }
  return { buka };
})();
