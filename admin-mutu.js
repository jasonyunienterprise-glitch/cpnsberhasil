// Admin: Kotak Masuk Prioritas, Mutu Soal (kesamaan dan klasifikasi), Lihat sebagai peserta, Kesiapan Acara, status Telegram ulasan.
// Membutuhkan migrasi v3.43. Bila belum dijalankan, tiap bagian hanya menampilkan pemberitahuan dan menu lama tetap berjalan.
// Matikan semuanya dengan AKTIF = false.
window.AdminMutu = (function () {
  const AKTIF = true;
  function buat(cx) {
    const App = window.App, esc = App.esc, $ = (id) => document.getElementById(id), { sb } = cx, I = App.ico;
    const belumAda = (e) => /PGRST202|could not find the function|schema cache/i.test(((e && e.message) || "") + " " + ((e && e.code) || ""));
    const PASANG = '<div class="alert alert-warn">Bagian ini aktif setelah berkas SQL v3_43 dijalankan di Supabase. Menu lain tetap berjalan seperti biasa.</div>';
    const galat = (e, ulang) => belumAda(e) ? PASANG : `<div class="alert alert-bad" role="alert">${esc(App.pesanError(e))} ${ulang ? `<button type="button" class="btn btn-ghost btn-sm" data-ulang>Coba lagi</button>` : ""}</div>`;
    const jeda = (ms) => new Promise((r) => setTimeout(r, ms));
    const waktu = (d) => (d ? App.fmtTgl(d) : "");
    const paket = (id) => cx.tryouts().find((t) => t.id === id) || {};
    const lencana = (t) => (t.aktif ? '<span class="badge b-ok">Tampil</span>' : '<span class="badge b-info">Draf</span>');

    // ================= KESAMAAN SOAL =================
    // satu paket dipindai sampai server bilang selesai (400 sidik soal per panggilan)
    async function pindai(id, batal) {
      try {
        for (let i = 0; i < 200; i++) { if (batal && batal()) return { batal: true }; const r = await App.rpc("admin_pindai_paket", { p_tryout: id }); if (r.status !== "lanjut") return r; await jeda(60); }
        throw new Error("Pemindaian terlalu lama. Coba lagi.");
      } catch (e) {
        if (!belumAda(e)) await App.rpc("admin_pindai_gagal", { p_tryout: id, p_galat: String(App.pesanError(e)).slice(0, 200) }).catch(() => {});
        throw e;
      }
    }
    // Pemeriksaan sebelum paket ditampilkan. Hasil: { ok, tahan, tanya }
    async function gerbang(id) {
      try { await pindai(id); } catch (e) { return belumAda(e) ? { ok: true } : { tahan: `Pemeriksaan kesamaan gagal: ${App.pesanError(e)}` }; }
      let k; try { k = await App.rpc("admin_kesamaan", { p_tryout: id }); } catch (e) { return { tahan: `Pemeriksaan kesamaan gagal: ${App.pesanError(e)}` }; }
      const nm = new Map(k.paket.map((p) => [p.id, p])), saya = nm.get(id) || { n: 0, berulang: 0 }, lain = (x) => (nm.get(x.a === id ? x.b : x.a) || {}).judul || "paket lain";
      const l = k.pasangan.filter((x) => (x.a === id || x.b === id) && x.keputusan !== "sah"), berat = l.filter((x) => x.konflik_kunci > 0 || x.sama * 2 >= saya.n);
      if (berat.length) return { tahan: berat.slice(0, 3).map((x) => x.konflik_kunci > 0 ? `${x.konflik_kunci} soal sama dengan "${lain(x)}" tetapi kuncinya berbeda` : `${x.sama} dari ${saya.n} soal sama dengan "${lain(x)}"`).join("; ") + "." };
      const ringan = l.filter((x) => (x.sama + x.mirip) * 10 >= saya.n);
      if (ringan.length || saya.berulang) return { tanya: [...ringan.slice(0, 3).map((x) => `${x.sama} soal sama dan ${x.mirip} mirip dengan "${lain(x)}"`), saya.berulang ? `${saya.berulang} soal berulang di paket ini` : ""].filter(Boolean).join("; ") + "." };
      return { ok: true };
    }

    const mt = { sub: "sama", data: null, saring: "perhatian", cari: "", jalan: false, stop: false, pilih: null };
    const ST = { belum: ["Belum diperiksa", "b-info"], jalan: ["Memeriksa", "b-warn"], gagal: ["Pemeriksaan gagal", "b-bad"], kosong: ["Belum ada soal", "b-info"] };
    const nama = (id) => (mt.data.paket.find((p) => p.id === id) || {}).judul || "";
    const paketData = (id) => mt.data.paket.find((p) => p.id === id) || {};
    function ringkasPaket(p) {
      const l = mt.data.pasangan.filter((x) => x.a === p.id || x.b === p.id), buka = l.filter((x) => x.keputusan !== "sah"), top = buka.slice().sort((x, y) => (y.konflik_kunci > 0) - (x.konflik_kunci > 0) || y.sama - x.sama || y.mirip - x.mirip)[0] || l[0];
      return { l, buka, top, status: ST[p.status] && p.status !== "selesai" ? ST[p.status] : l.length || p.berulang ? ["Ditemukan kesamaan", buka.length || p.berulang ? "b-warn" : "b-ok"] : ["Tidak ditemukan kesamaan", "b-ok"] };
    }
    function bukaMutu(ref) {
      const el = $("mutuIsi");
      el.innerHTML = `<div class="pb-sub" role="group" aria-label="Bagian mutu soal">${[["sama", "Kesamaan soal"], ["kelas", "Klasifikasi soal"]].map(([k, l]) => `<button type="button" data-ms="${k}" class="${mt.sub === k ? "on" : ""}" aria-pressed="${mt.sub === k}">${l}</button>`).join("")}</div><div id="mutuBadan"></div>`;
      el.querySelectorAll("[data-ms]").forEach((b) => (b.onclick = () => { mt.sub = b.dataset.ms; bukaMutu(); }));
      if (ref) mt.pilih = ref;
      return mt.sub === "sama" ? muatSama() : bukaKelas();
    }
    async function muatSama() {
      const b = $("mutuBadan"); if (!mt.data) b.innerHTML = '<div class="card"><div class="loading">Membaca hasil pemeriksaan…</div></div>';
      try { mt.data = await App.rpc("admin_kesamaan"); } catch (e) { b.innerHTML = galat(e, true); const u = b.querySelector("[data-ulang]"); if (u) u.onclick = muatSama; return; }
      // yang tampil ke peserta dan paling banyak samanya lebih dulu
      const tayang = (k) => k.anggota.filter((i) => paketData(i).aktif).length;
      mt.data.kelompok.sort((x, y) => !!x.sah - !!y.sah || (tayang(y) > 0) - (tayang(x) > 0) || y.n - x.n);
      gambarSama();
    }
    const saran = (p) => (!p.aktif ? (p.dikerjakan ? "Sudah tidak tampil. Biarkan sebagai arsip hasil peserta." : "Masih draf. Ganti soal yang sama sebelum ditampilkan.")
      : p.dikerjakan ? `Sudah dikerjakan ${p.dikerjakan} kali. Jangan mengganti soal di paket ini. Siapkan paket pengganti dan beri label Latihan ulang pada paket ini.`
      : p.berbayar ? "Tampil dan berbayar, belum dikerjakan. Ganti soal setelah pemilik menyetujui rencananya." : "Tampil, belum dikerjakan. Sembunyikan sebentar, lalu ganti soalnya.");
    function gambarSama() {
      const d = mt.data, b = $("mutuBadan"), isi = d.paket.filter((p) => p.status !== "kosong"), cek = isi.filter((p) => p.status === "selesai"), gagal = isi.filter((p) => p.status === "gagal"), penuh = cek.length === isi.length;
      const perlu = isi.filter((p) => { const r = ringkasPaket(p); return p.status === "gagal" || r.buka.length || p.berulang; });
      const q = mt.cari.toLowerCase(), l = d.paket.filter((p) => (!q || p.judul.toLowerCase().includes(q)) && (mt.saring === "semua" || (mt.saring === "belum" ? p.status === "belum" || p.status === "gagal" : mt.saring === "aktif" ? p.aktif && p.n : perlu.includes(p))));
      b.innerHTML = `<div class="card"><div class="mu-atas"><div><h2>Kesamaan soal antarpaket</h2>
          <p class="muted" id="muCakupan">${cek.length} dari ${isi.length} paket berisi soal sudah diperiksa.${gagal.length ? ` ${gagal.length} gagal.` : ""}${penuh ? (d.pasangan_total ? "" : " Tidak ditemukan kesamaan.") : " Jumlah kesamaan belum lengkap sampai semua paket diperiksa."}</p></div>
          <div class="mu-tombol"><button type="button" class="btn btn-primary btn-sm" id="muPindai">${penuh ? "Periksa ulang semua" : cek.length ? "Lanjutkan pemeriksaan" : "Periksa semua paket"}</button><button type="button" class="btn btn-ghost btn-sm" id="muUnduh"${cek.length ? "" : " disabled"}>Unduh laporan</button></div></div>
        <div id="muJalan" role="status" aria-live="polite"></div>
        <p class="small muted" style="margin:10px 0 0">Pemeriksaan hanya membaca. Tidak ada soal, paket, atau hasil peserta yang diubah, dan ruang ujian tidak ikut dipakai.</p></div>
      ${d.kelompok.length ? `<div class="card"><h2>Paket dengan isi yang sama</h2>${d.kelompok.map((k, i) => `<article class="mu-kel"><div class="mu-kel-k"><b>${k.anggota.length} paket, ${k.n} soal yang sama</b>${k.sah ? '<span class="badge b-ok">Penggunaan ulang disetujui</span>' : '<span class="badge b-bad">Perlu keputusan</span>'}${k.konflik_kunci ? '<span class="badge b-bad">Kunci berbeda</span>' : ""}</div>
          <ul class="mu-rencana">${k.anggota.map((id) => { const p = paketData(id); return `<li><span><b>${esc(p.judul)}</b> ${lencana(p)}${p.berbayar ? ' <span class="badge b-info">Berbayar</span>' : ""}</span><span class="small muted">${esc(saran(p))}</span></li>`; }).join("")}</ul>
          <div class="mu-tombol"><button type="button" class="btn btn-ghost btn-sm" data-kb="${i}">Tinjau perbedaan</button>${k.sah ? "" : `<button type="button" class="btn btn-ghost btn-sm" data-ks="${i}">Tandai penggunaan ulang yang sah</button>`}</div></article>`).join("")}</div>` : ""}
      <div class="card"><div class="mu-saring"><label>Tampilkan<select id="muSaring">${[["perhatian", `Perlu perhatian (${perlu.length})`], ["belum", `Belum selesai diperiksa (${isi.length - cek.length})`], ["aktif", "Tampil ke peserta"], ["semua", `Semua paket (${d.paket.length})`]].map(([k, n]) => `<option value="${k}"${mt.saring === k ? " selected" : ""}>${n}</option>`).join("")}</select></label>
        <label>Cari paket<input type="search" id="muCari" value="${esc(mt.cari)}" autocomplete="off"></label></div>
        <div class="tbl-wrap"><table class="mu-tabel"><thead><tr><th>Paket</th><th class="num">Soal</th><th>Pemeriksaan</th><th>Paling mirip dengan</th><th></th></tr></thead><tbody>${l.map((p) => { const r = ringkasPaket(p), x = r.top, o = x && (x.a === p.id ? x.b : x.a);
          return `<tr data-p="${p.id}"><td><b>${esc(p.judul)}</b> ${lencana(p)}</td><td class="num">${p.n}</td><td><span class="badge ${r.status[1]}">${r.status[0]}</span>${p.galat && p.status === "gagal" ? `<div class="small muted">${esc(p.galat)}</div>` : p.diperiksa_at && p.status === "selesai" ? `<div class="small muted">${waktu(p.diperiksa_at)}</div>` : ""}</td>
            <td class="small">${p.status !== "selesai" ? "Belum bisa disimpulkan" : x ? `${esc(nama(o))}<br>${x.sama} sama, ${x.mirip} mirip dari ${p.n}${x.konflik_kunci ? `, <b>${x.konflik_kunci} kunci berbeda</b>` : ""}` : "–"}${p.berulang ? `<br>${p.berulang} soal berulang di paket ini` : ""}</td>
            <td><div class="mu-tombol">${r.l.length ? `<button type="button" class="btn btn-ghost btn-sm" data-rinci="${p.id}">Rincian</button>` : ""}${p.n ? `<button type="button" class="btn btn-ghost btn-sm" data-satu="${p.id}">${p.status === "gagal" ? "Coba lagi" : "Periksa"}</button>` : ""}</div></td></tr>`; }).join("") || `<tr><td colspan="5" class="muted">${mt.saring === "perhatian" && !penuh ? "Belum ada temuan. Selesaikan pemeriksaan dulu untuk memastikan." : "Tidak ada paket untuk pilihan ini."}</td></tr>`}</tbody></table></div></div>`;
      $("muSaring").onchange = (e) => { mt.saring = e.target.value; gambarSama(); };
      let tm; $("muCari").oninput = (e) => { clearTimeout(tm); tm = setTimeout(() => { mt.cari = e.target.value; gambarSama(); const c = $("muCari"); c.focus(); c.setSelectionRange(c.value.length, c.value.length); }, 250); };
      $("muPindai").onclick = () => pindaiSemua(penuh ? isi : isi.filter((p) => p.status !== "selesai"));
      $("muUnduh").onclick = unduhLaporan;
      b.querySelectorAll("[data-satu]").forEach((x) => (x.onclick = () => pindaiSemua([paketData(x.dataset.satu)])));
      b.querySelectorAll("[data-rinci]").forEach((x) => (x.onclick = () => pilihPasangan(x.dataset.rinci, x)));
      b.querySelectorAll("[data-kb]").forEach((x) => (x.onclick = () => { const k = d.kelompok[+x.dataset.kb]; bandingkan(k.anggota[0], k.anggota[1], x, k.anggota); }));
      b.querySelectorAll("[data-ks]").forEach((x) => (x.onclick = () => { const k = d.kelompok[+x.dataset.ks], ps = []; k.anggota.forEach((a, i) => k.anggota.slice(i + 1).forEach((c) => ps.push([a, c]))); formSah(ps, x, `${k.anggota.length} paket`); }));
      if (mt.pilih) { const id = mt.pilih; mt.pilih = null; if (d.paket.some((p) => p.id === id)) { mt.saring = "semua"; mt.cari = nama(id); gambarSama(); } }
    }
    async function pindaiSemua(l) {
      if (mt.jalan || !l.length) return; mt.jalan = true; mt.stop = false; const el = $("muJalan"); document.querySelectorAll("#mutuBadan [data-satu],#muPindai").forEach((x) => (x.disabled = true));
      el.innerHTML = `<div class="mu-jalan"><p>Memeriksa <b id="muNm"></b></p><div class="progress"><i style="width:0"></i></div><button type="button" class="btn btn-ghost btn-sm" id="muStop">Hentikan</button></div>`;
      $("muStop").onclick = () => { mt.stop = true; $("muStop").disabled = true; };
      let ok = 0, gagal = 0;
      for (const [i, p] of l.entries()) {
        if (mt.stop) break; if ($("muNm")) { $("muNm").textContent = `${p.judul} (${i + 1} dari ${l.length})`; el.querySelector("i").style.width = Math.round((100 * i) / l.length) + "%"; }
        try { const r = await pindai(p.id, () => mt.stop); if (!r.batal) ok++; } catch (e) { gagal++; if (belumAda(e)) break; }
        await jeda(120);   // beri ruang untuk lalu lintas peserta
      }
      mt.jalan = false; const berhenti = mt.stop;
      if ($("mutuBadan") && mt.sub === "sama") await muatSama();
      App.toast(`${ok} paket selesai diperiksa${gagal ? `, ${gagal} gagal` : ""}${berhenti ? ". Dihentikan, sisanya belum diperiksa" : ""}.`, 6000);
    }
    function unduhLaporan() {
      const d = mt.data, b = [["paket_a", "paket_b", "soal_a", "soal_b", "sama", "mirip", "kunci_berbeda", "urutan_opsi_berbeda", "pembahasan_berbeda", "keputusan", "a_tampil", "b_tampil", "a_dikerjakan", "b_dikerjakan", "saran_a", "saran_b"]];
      d.pasangan.forEach((x) => { const a = paketData(x.a), c = paketData(x.b); b.push([a.judul, c.judul, x.na, x.nb, x.sama, x.mirip, x.konflik_kunci, x.urutan_beda, x.beda_bahas, x.keputusan || "", a.aktif ? "ya" : "tidak", c.aktif ? "ya" : "tidak", a.dikerjakan, c.dikerjakan, saran(a), saran(c)]); });
      d.paket.filter((p) => p.n && p.status !== "selesai").forEach((p) => b.push([p.judul, "", p.n, "", "", "", "", "", "", ST[p.status] ? ST[p.status][0] : ""]));
      cx.unduh("kesamaan-soal.csv", b);
    }
    // ---------- dialog bersama ----------
    function dialog(judul, isi, pembuka, lebar) {
      const bg = document.createElement("div"); bg.className = "modal-bg hidden"; bg.innerHTML = `<div class="modal mu-dialog${lebar ? " mu-lebar" : ""}" role="dialog" aria-modal="true" aria-labelledby="muDJ"><div class="mu-dk"><h2 id="muDJ">${judul}</h2><button type="button" class="btn btn-ghost btn-sm" data-tutup>Tutup</button></div><div class="mu-di">${isi}</div></div>`;
      document.body.append(bg); const tutup = App.bukaDialog(bg, { pembuka, saatTutup: () => setTimeout(() => bg.remove(), 0) }); bg.querySelector("[data-tutup]").onclick = tutup;
      return { bg, isi: bg.querySelector(".mu-di"), tutup };
    }
    function pilihPasangan(id, pembuka) {
      const p = paketData(id), l = mt.data.pasangan.filter((x) => x.a === id || x.b === id);
      const dl = dialog(`Kesamaan ${esc(p.judul)}`, `<ul class="mu-pas">${l.map((x, i) => { const o = paketData(x.a === id ? x.b : x.a); return `<li><div><b>${esc(o.judul)}</b> ${lencana(o)}<p class="small muted">${x.sama} sama dan ${x.mirip} mirip. Itu ${Math.round((100 * x.sama) / Math.max(1, p.n))}% dari paket ini dan ${Math.round((100 * x.sama) / Math.max(1, o.n))}% dari ${esc(o.judul)}.${x.konflik_kunci ? ` <b>${x.konflik_kunci} kunci berbeda.</b>` : ""}${x.urutan_beda ? ` ${x.urutan_beda} hanya berbeda urutan pilihan.` : ""}${x.keputusan === "sah" ? " Penggunaan ulang disetujui." : ""}</p></div><button type="button" class="btn btn-ghost btn-sm" data-i="${i}">Tinjau perbedaan</button></li>`; }).join("")}</ul>`, pembuka);
      dl.isi.querySelectorAll("[data-i]").forEach((b) => (b.onclick = () => { const x = l[+b.dataset.i]; dl.tutup(); bandingkan(id, x.a === id ? x.b : x.a, pembuka); }));
    }
    // beda kata per kata; teks berumus ditampilkan utuh supaya rumusnya tidak rusak
    function beda(a, b) {
      a = String(a || ""); b = String(b || ""); if (a === b || App.punyaRumus(a) || App.punyaRumus(b)) return [App.mt(a), App.mt(b)];
      const x = a.split(/(\s+)/), y = b.split(/(\s+)/); if (x.length * y.length > 400000) return [esc(a), esc(b)];
      const m = Array.from({ length: x.length + 1 }, () => new Uint16Array(y.length + 1));
      for (let i = x.length - 1; i >= 0; i--) for (let j = y.length - 1; j >= 0; j--) m[i][j] = x[i] === y[j] ? m[i + 1][j + 1] + 1 : Math.max(m[i + 1][j], m[i][j + 1]);
      const p = [], q = []; let i = 0, j = 0; const tb = (l, t, s) => l.push(s && t.trim() ? `<mark>${esc(t)}</mark>` : esc(t));
      while (i < x.length || j < y.length) { if (i < x.length && j < y.length && x[i] === y[j]) { tb(p, x[i++]); tb(q, y[j++]); } else if (j >= y.length || (i < x.length && m[i + 1][j] >= m[i][j + 1])) tb(p, x[i++], 1); else tb(q, y[j++], 1); }
      return [p.join(""), q.join("")];
    }
    const JENIS = { kunci: ["Kunci berbeda", "b-bad"], negasi: ["Kata kecuali/bukan berbeda", "b-bad"], angka: ["Angka berbeda", "b-warn"], pembahasan: ["Pembahasan berbeda", "b-warn"], teks: ["Teks sedikit berbeda", "b-warn"], urutan: ["Urutan pilihan berbeda", "b-info"], sama: ["Sama persis", "b-info"] };
    const jawab = (q) => (q.bobot && Object.keys(q.bobot).length ? Object.entries(q.bobot).map(([k, v]) => k + v).join(", ") : q.kunci || "–");
    function duaKolom(c, la, lb) {
      const s = beda(c.a.soal, c.b.soal), pb = beda(c.a.pembahasan, c.b.pembahasan), H = [...new Set([...Object.keys(c.a.opsi || {}), ...Object.keys(c.b.opsi || {})])].sort(), op = H.map((k) => [k, ...beda((c.a.opsi || {})[k], (c.b.opsi || {})[k])]);
      const kol = (q, i, l) => `<div class="mu-kol"><p class="small muted">${l}</p><div class="mu-soal">${s[i]}</div>${q.gambar ? `<img src="${esc(q.gambar)}" alt="Gambar soal" loading="lazy">` : ""}<ol>${op.map((o) => (o[i + 1] ? `<li${q.kunci === o[0] ? ' class="kunci"' : ""}><b>${o[0]}</b><span>${o[i + 1]}</span></li>` : "")).join("")}</ol><p><b>${q.bobot && Object.keys(q.bobot).length ? "Bobot" : "Kunci"}:</b> ${jawab(c.a) !== jawab(c.b) ? `<mark>${esc(jawab(q))}</mark>` : esc(jawab(q))}</p><details><summary>Pembahasan</summary><div>${pb[i] || "Kosong"}</div></details></div>`;
      return `<article class="mu-beda"><p><span class="badge ${(JENIS[c.jenis] || JENIS.teks)[1]}">${(JENIS[c.jenis] || JENIS.teks)[0]}</span>${c.mirip < 1 ? ` <span class="small muted">Mirip ${Math.round(c.mirip * 100)}%</span>` : ""}</p><div class="mu-dua">${kol(c.a, 0, la)}${kol(c.b, 1, lb)}</div></article>`;
    }
    async function bandingkan(a, b, pembuka, anggota) {
      const dl = dialog("Tinjau perbedaan", '<div class="loading">Membandingkan soal…</div>', pembuka, true);
      const muat = async () => {
        let r; try { r = await App.rpc("admin_banding_paket", { p_a: a, p_b: b }); } catch (e) { dl.isi.innerHTML = galat(e, true); const u = dl.isi.querySelector("[data-ulang]"); if (u) u.onclick = muat; return; }
        await App.muatKatex().catch(() => {});
        const pa = paketData(a), pb = paketData(b), n = {}; r.cocok.forEach((c) => (n[c.jenis] = (n[c.jenis] || 0) + 1)); let f = "", tampil = 20;
        const gambar = () => {
          const l = r.cocok.filter((c) => !f || c.jenis === f);
          dl.isi.innerHTML = `${anggota ? `<div class="mu-saring">${[a, b].map((v, i) => `<label>${i ? "Dengan" : "Paket"}<select data-pa="${i}">${anggota.map((id) => `<option value="${id}"${id === v ? " selected" : ""}>${esc(nama(id))}</option>`).join("")}</select></label>`).join("")}</div>` : ""}
            <p><b>${esc(pa.judul)}</b> (${pa.n} soal) dan <b>${esc(pb.judul)}</b> (${pb.n} soal): ${r.cocok.length} soal berpasangan.</p>
            <div class="chips-f" role="group" aria-label="Saring perbedaan">${[["", "Semua", r.cocok.length], ...Object.keys(JENIS).filter((k) => n[k]).map((k) => [k, JENIS[k][0], n[k]])].map(([k, t, x]) => `<button type="button" class="chip${f === k ? " on" : ""}" data-f="${k}" aria-pressed="${f === k}">${t} ${x}</button>`).join("")}</div>
            <div class="mu-tombol" style="margin:14px 0">${[pa, pb].some((p) => !p.aktif) ? '<button type="button" class="btn btn-ghost btn-sm" data-ak="draf">Pertahankan sebagai draf</button>' : ""}<button type="button" class="btn btn-ghost btn-sm" data-ak="ganti">Ganti soal</button><button type="button" class="btn btn-ghost btn-sm" data-ak="sah">Tandai penggunaan ulang yang sah</button></div>
            ${l.slice(0, tampil).map((c) => duaKolom(c, `${esc(pa.judul)}, no. ${c.a.nomor}`, `${esc(pb.judul)}, no. ${c.b.nomor}`)).join("") || '<p class="muted">Tidak ada soal untuk pilihan ini.</p>'}${l.length > tampil ? `<button type="button" class="btn btn-ghost btn-sm" data-lagi>Tampilkan ${Math.min(20, l.length - tampil)} soal lagi</button>` : ""}`;
          dl.isi.querySelectorAll("[data-f]").forEach((x) => (x.onclick = () => { f = x.dataset.f; tampil = 20; gambar(); dl.isi.querySelector(`[data-f="${f}"]`).focus(); }));
          dl.isi.querySelectorAll("[data-pa]").forEach((x) => (x.onchange = () => { const v = x.value; if (x.dataset.pa === "0") { if (v === b) b = a; a = v; } else { if (v === a) a = b; b = v; } muat(); }));
          const lg = dl.isi.querySelector("[data-lagi]"); if (lg) lg.onclick = () => { tampil += 20; gambar(); };
          dl.isi.querySelectorAll("[data-ak]").forEach((x) => (x.onclick = async () => {
            if (x.dataset.ak === "ganti") { const t = [pa, pb].sort((m, o) => m.aktif - o.aktif || m.dikerjakan - o.dikerjakan)[0]; if (t.dikerjakan || t.aktif) return App.toast(saran(t), 9000); dl.tutup(); return cx.bukaSoalPaket(t.id); }
            if (x.dataset.ak === "sah") { dl.tutup(); return formSah([[a, b]], pembuka, `${pa.judul} dan ${pb.judul}`); }
            x.disabled = true; try { await App.rpc("admin_putuskan_kesamaan", { p_a: a, p_b: b, p_keputusan: "draf", p_alasan: "Dipertahankan sebagai draf" }); App.toast("Dicatat. Paket draf tidak ditampilkan ke peserta."); dl.tutup(); muatSama(); } catch (e) { x.disabled = false; App.toast(App.pesanError(e), 6000); }
          }));
        };
        gambar();
      };
      muat();
    }
    function formSah(pas, pembuka, teks) {
      const ids = [...new Set(pas.flat())];
      const dl = dialog("Tandai penggunaan ulang yang sah", `<form><p>Untuk ${esc(teks)}. Keputusan ini tercatat di Log Audit dan otomatis gugur bila soalnya berubah.</p>
        <label for="msA">Alasan</label><textarea id="msA" rows="3" maxlength="300" required placeholder="Contoh: Batch 7 adalah latihan ulang Batch 6"></textarea>
        <label for="msU">Label Latihan ulang di katalog peserta</label><select id="msU"><option value="">Tidak memakai label</option>${ids.map((i) => `<option value="${i}">${esc(nama(i))}</option>`).join("")}</select>
        <p class="small muted">Peserta melihat label dan nama paket asalnya, supaya tahu soalnya pernah dipakai.</p><p class="mu-galat" role="alert"></p><button class="btn btn-primary" type="submit">Simpan keputusan</button></form>`, pembuka);
      const f = dl.isi.querySelector("form"), b = f.querySelector("button");
      f.onsubmit = async (e) => { e.preventDefault(); if (b.disabled) return; const al = $("msA").value.trim(), u = $("msU").value || null; if (al.length < 5) { f.querySelector(".mu-galat").textContent = "Tulis alasannya dulu, minimal 5 huruf."; return $("msA").focus(); }
        b.disabled = true; try { for (const [x, y] of pas) await App.rpc("admin_putuskan_kesamaan", { p_a: x, p_b: y, p_keputusan: "sah", p_alasan: al, p_ulang: u && (u === x || u === y) ? u : null }); App.toast("Keputusan tersimpan"); dl.tutup(); muatSama(); } catch (er) { f.querySelector(".mu-galat").textContent = App.pesanError(er); b.disabled = false; } };
    }

    // ---------- pemeriksaan saat import ----------
    // hasil: { status: "selesai" | "gagal" | "takada", html, tahan, perluSetuju }
    async function cekImport(tujuan, soal, baris, lanjut) {
      let r; try { for (let i = 0; i < 100; i++) { r = await App.rpc("admin_cek_kesamaan", { p_tryout: tujuan || null, p_soal: soal.map((q) => ({ soal: q.soal, opsi: q.opsi, gambar: q.gambar || "", kunci: q.kunci || null, bobot: q.bobot || null, pembahasan: q.pembahasan || "" })) }); if (r.status !== "lanjut") break; if (!lanjut()) return null; } if (r.status !== "selesai") throw new Error("Pemeriksaan belum selesai"); }
      catch (e) { if (belumAda(e)) return { status: "takada" };
        return { status: "gagal", html: `<div class="alert alert-bad" role="alert"><b>Pemeriksaan gagal.</b> Kesamaan soal belum diketahui: ${/TERLALU_BANYAK/.test(e.message || "") ? "Berkas berisi lebih dari 500 soal. Bagi menjadi beberapa berkas." : esc(App.pesanError(e))}<br>Soal boleh disimpan sebagai draf. Paket baru bisa ditampilkan setelah pemeriksaan berhasil.<div style="margin-top:8px"><button type="button" class="btn btn-ghost btn-sm" data-cek-lagi>Coba lagi</button></div></div>` }; }
      const n = r.jumlah, cak = `Dibandingkan dengan ${r.soal_dibandingkan} soal di ${r.paket_dibandingkan} paket.`;
      const berat = r.paket.filter((p) => p.konflik_kunci > 0 || p.sama * 2 >= n), sedang = r.paket.filter((p) => !berat.includes(p) && (p.sama + p.mirip) * 10 >= n);
      if (!r.paket.length && !r.dalam_berkas.length) return { status: "selesai", html: `<div class="alert alert-info"><b>Tidak ditemukan kesamaan.</b> ${cak}</div>` };
      return { status: "selesai", data: r, tahan: berat.length > 0, perluSetuju: berat.length > 0 || sedang.length > 0 || r.dalam_berkas.length > 0,
        html: `<div class="alert ${berat.length ? "alert-bad" : "alert-warn"}" role="alert"><b>Ditemukan kesamaan.</b> ${cak}
          ${r.dalam_berkas.length ? `<p style="margin:8px 0 0">Soal berulang di berkas ini: ${r.dalam_berkas.slice(0, 8).map((d) => `baris ${d.baris.map((b) => baris[b]).join(" dan ")}${d.beda_kunci ? " (kunci berbeda)" : ""}`).join("; ")}${r.dalam_berkas.length > 8 ? "; dan lainnya" : ""}.</p>` : ""}
          ${r.paket.length ? `<ul class="gd-daftar">${r.paket.slice(0, 12).map((p) => `<li><span><b>${esc(p.judul)}</b> ${lencana(p)}<br>${p.identik ? "Isi berkas sama persis dengan paket ini." : `${p.sama} sama dan ${p.mirip} mirip. Itu ${p.persen_file}% berkas dan ${p.persen_paket}% paket.`}${p.konflik_kunci ? ` <b>${p.konflik_kunci} kunci berbeda.</b>` : ""}</span><button type="button" class="btn btn-ghost btn-sm" data-tj="${p.tryout_id}">Tinjau perbedaan</button></li>`).join("")}</ul>${r.paket.length > 12 ? `<p class="small">Ada ${r.paket.length - 12} paket lain. Lihat semuanya di Mutu Soal setelah disimpan sebagai draf.</p>` : ""}` : ""}
          ${berat.length ? '<p style="margin:8px 0 0">Berkas ini hanya bisa masuk ke paket draf. Ganti soalnya, atau tandai penggunaan ulang yang sah di Mutu Soal sebelum paket ditampilkan.</p>' : ""}
          <label class="gd-setuju"><input type="checkbox" id="gdSetuju"> Saya sudah meninjau dan tetap ingin menyimpan soal ini${berat.length ? " sebagai draf" : ""}</label></div>` };
    }
    async function rincianImport(tujuan, soal, baris, idPaket, pembuka) {
      const t = paket(idPaket), dl = dialog(`Berkas dan ${esc(t.judul || "paket")}`, '<div class="loading">Membuka perbandingan…</div>', pembuka, true);
      try { const r = await App.rpc("admin_cek_kesamaan", { p_tryout: tujuan || null, p_soal: soal.map((q) => ({ soal: q.soal, opsi: q.opsi, gambar: q.gambar || "", kunci: q.kunci || null, bobot: q.bobot || null, pembahasan: q.pembahasan || "" })), p_rinci: idPaket }); await App.muatKatex().catch(() => {});
        dl.isi.innerHTML = (r.rinci || []).map((c) => duaKolom({ jenis: c.jenis, mirip: c.mirip, a: soal[c.baris], b: c }, `Berkas, baris ${baris[c.baris]}`, `${esc(t.judul || "Paket")}, no. ${c.nomor}`)).join("") || '<p class="muted">Tidak ada rincian.</p>';
      } catch (e) { dl.isi.innerHTML = galat(e); }
    }

    // ================= KLASIFIKASI SOAL =================
    const kl = { lingkup: "", grup: [], urung: [], info: "" };
    async function bukaKelas() {
      const b = $("mutuBadan"); await cx.rpSiap;
      if (!cx.rpAda()) { b.innerHTML = '<div class="alert alert-warn">Daftar rumpun belum tersedia.</div>'; return; }
      const l = cx.tryouts().filter((t) => t.program === "SKB");
      b.innerHTML = `<div class="card"><h2>Klasifikasi soal SKB Hukum</h2><p class="muted">Rumpun menentukan materi yang disarankan setelah ujian. Usulan dibaca dari kalimat soal, jawaban benar, dan pembahasan. Pilihan pengecoh tidak dipakai, dan label yang sudah kamu tandai benar tidak pernah diganti.</p>
        <div class="mu-saring"><label>Paket<select id="klPaket"><option value="semua">Semua paket tampil (laporan saja)</option>${l.map((t) => `<option value="${t.id}"${kl.lingkup === t.id ? " selected" : ""}>${esc(t.judul)}${t.aktif ? "" : " (draf)"}</option>`).join("")}</select></label><button type="button" class="btn btn-primary" id="klMulai">Periksa</button></div>
        <p class="small muted" style="margin:8px 0 0">Aturan versi ${esc(window.KelompokOtomatis.VERSI)}. Soal SKD memakai kolom kategori dan topik dari berkas, jadi tidak diklasifikasi di sini.</p></div><div id="klHasil" aria-live="polite"></div>`;
      $("klMulai").onclick = () => { kl.lingkup = $("klPaket").value; periksaKelas(); };
    }
    async function periksaKelas() {
      const el = $("klHasil"), semua = kl.lingkup === "semua", ids = semua ? cx.tryouts().filter((t) => t.program === "SKB" && t.aktif).map((t) => t.id) : [kl.lingkup]; $("klMulai").disabled = true;
      try {
        const RP = cx.RP; let soal = []; const mat = await materiPerRumpun();
        for (const [i, id] of ids.entries()) { el.innerHTML = `<div class="card"><div class="loading">Membaca ${i + 1} dari ${ids.length} paket…</div></div>`; const { data, error } = await sb.from("questions").select("id,tryout_id,nomor,subtes,topik,soal,opsi,kunci,bobot,pembahasan,gambar").eq("tryout_id", id).order("nomor"); if (error) throw error; soal = soal.concat(data || []); }
        const simpanSoal = RP.soal; await cx.rpMuat("soal", soal.map((q) => q.id)); const lama = RP.soal; RP.soal = Object.assign({}, simpanSoal, lama);
        const g = new Map(); let cocok = 0, bukan = 0;
        soal.forEach((q) => { const h = cx.rpTebak(q), k = lama[q.id]; if (h.sebab === "bukan") return bukan++;
          const kunciLabel = k && k.s === "dicek", bedaR = k && h.t && k.t !== h.t, bentrok = kunciLabel && bedaR && k.t.split("/")[0] !== h.t.split("/")[0] && h.keyakinan === "Tinggi";
          if (kunciLabel ? !bentrok : k ? !bedaR && k.s === "otomatis" && h.s === "otomatis" : false) return cocok++;
          const al = kunciLabel ? "Label sudah ditandai benar, tetapi isi soal menunjuk bidang lain" : !k ? (h.s === "otomatis" ? "Belum punya rumpun" : h.alasan) : bedaR ? h.alasan || "Usulan berbeda dari label tersimpan" : h.alasan || "Perlu dicek", id = [k ? k.t : "", h.t || "", al].join("|");
          if (!g.has(id)) g.set(id, { dari: k ? k.t : null, ke: h.t, alasan: al, terkunci: kunciLabel, l: [] }); g.get(id).l.push({ q, h, k, pilih: true }); });
        kl.grup = [...g.values()].sort((a, b) => b.l.length - a.l.length); kl.mat = mat; kl.semua = semua; kl.n = soal.length; kl.cocok = cocok; kl.bukan = bukan; gambarKelas();
      } catch (e) { el.innerHTML = galat(e, true); const u = el.querySelector("[data-ulang]"); if (u) u.onclick = periksaKelas; } finally { if ($("klMulai")) $("klMulai").disabled = false; }
    }
    async function materiPerRumpun() {
      const { data, error } = await sb.from("klasifikasi").select("taksonomi_id,status,material_id,learning_materials(judul,status)").not("material_id", "is", null); if (error) throw error;
      const m = {}; (data || []).forEach((x) => { if (x.learning_materials && x.learning_materials.status === "published") (m[x.taksonomi_id] = m[x.taksonomi_id] || []).push(x.learning_materials.judul); }); return m;
    }
    const ketMateri = (t) => { if (!t) return "–"; const p = kl.mat[t], r = t.split("/")[0], u = Object.keys(kl.mat).filter((k) => k.split("/")[0] === r); return p ? `Materi tepat: ${esc(p[0])}${p.length > 1 ? ` dan ${p.length - 1} lainnya` : ""}` : u.length ? "Materi topik ini belum tersedia. Peserta diarahkan ke materi rumpun yang sama." : "Materi terkait belum tersedia"; };
    function gambarKelas() {
      const el = $("klHasil"), total = kl.grup.reduce((a, g) => a + g.l.length, 0), nm = (t) => (t ? esc(cx.rpNama(t)) : "Belum ada");
      el.innerHTML = `<div class="card"><div class="mu-atas"><div><h2>${total} soal perlu dilihat</h2><p class="muted">Dari ${kl.n} soal: ${kl.cocok} sesuai${kl.bukan ? `, ${kl.bukan} bukan soal bidang hukum` : ""}. Dikelompokkan menurut pola yang sama.${kl.semua ? " Laporan ini tidak mengubah apa pun. Pilih satu paket untuk memperbaiki." : ""}</p></div>
          <div class="mu-tombol">${kl.urung.length ? '<button type="button" class="btn btn-ghost btn-sm" id="klUrung">Urungkan persetujuan terakhir</button>' : ""}<button type="button" class="btn btn-ghost btn-sm" id="klUnduh"${total ? "" : " disabled"}>Unduh laporan</button></div></div></div>
        ${kl.grup.slice(0, 60).map((g, i) => `<article class="card mu-kelas" data-g="${i}"><div class="mu-kel-k"><b>${g.l.length} soal</b><span class="badge ${g.terkunci ? "b-info" : "b-warn"}">${esc(g.alasan)}</span></div>
          <dl class="mu-dl"><div><dt>Label sekarang</dt><dd>${nm(g.dari)}</dd></div><div><dt>Usulan</dt><dd>${nm(g.ke)}</dd></div><div><dt>Tujuan materi</dt><dd>${ketMateri(g.ke)}</dd></div></dl>
          <p class="mu-contoh">Contoh, no. ${g.l[0].q.nomor}: ${esc(App.potongMath(g.l[0].q.soal || "", 200))}</p>${bukti(g.l[0].h)}
          <details><summary>Lihat ${g.l.length} soal</summary><div class="mu-list"></div></details>
          ${g.terkunci ? '<p class="small muted">Label ini ditandai benar oleh admin, jadi hanya dilaporkan. Ubah lewat Rumpun soal di menu Soal bila memang keliru.</p>' : kl.semua ? "" : `<div class="mu-saring"><label>Simpan sebagai<select data-ke>${cx.rpOpsi(g.ke || "")}</select></label><button type="button" class="btn btn-primary btn-sm" data-setuju>Setujui soal yang dicentang</button></div>`}</article>`).join("")}${kl.grup.length > 60 ? `<p class="muted">Menampilkan 60 dari ${kl.grup.length} kelompok. Unduh laporan untuk melihat semuanya.</p>` : ""}`;
      el.querySelectorAll("[data-g]").forEach((a) => { const g = kl.grup[+a.dataset.g], d = a.querySelector("details");
        d.ontoggle = () => { const x = d.querySelector(".mu-list"); if (d.open && !x.innerHTML) x.innerHTML = g.l.map((y, j) => `<label class="check"><input type="checkbox" data-j="${j}"${y.pilih ? " checked" : ""}${kl.semua || g.terkunci ? " disabled" : ""}><span><b>${kl.semua ? esc(paket(y.q.tryout_id).judul) + ", " : ""}no. ${y.q.nomor}</b> ${esc(App.potongMath(y.q.soal || "", 160))}${bukti(y.h)}</span></label>`).join(""); };
        d.onchange = (e) => { if (e.target.dataset.j) g.l[+e.target.dataset.j].pilih = e.target.checked; };
        const s = a.querySelector("[data-setuju]"); if (s) s.onclick = () => setujui(g, a.querySelector("[data-ke]").value, s); });
      if ($("klUrung")) $("klUrung").onclick = urungkan;
      $("klUnduh").onclick = () => cx.unduh("klasifikasi-soal.csv", [["paket", "nomor", "label_sekarang", "usulan", "alasan", "keyakinan", "bukti", "alternatif", "materi_tepat", "versi_aturan"]].concat(kl.grup.flatMap((g) => g.l.map((y) => [paket(y.q.tryout_id).judul, y.q.nomor, cx.rpNama(g.dari), cx.rpNama(g.ke), g.alasan, y.h.keyakinan, y.h.bukti.map((b) => `${b.kata} (${b.dari})`).join("; "), y.h.alternatif.map(cx.rpNama).join("; "), (kl.mat[g.ke] || []).join("; "), y.h.versi]))));
    }
    const bukti = (h) => `<span class="mu-bukti">${h.bukti.length ? "Bukti: " + h.bukti.map((b) => `“${esc(b.kata)}” di ${b.dari}`).join(", ") + "." : "Tidak ada bukti yang cukup."}${h.keyakinan ? ` Keyakinan ${h.keyakinan.toLowerCase()}.` : ""}${h.alternatif.length ? ` Alternatif: ${h.alternatif.map((t) => esc(cx.rpNama(t))).join(", ")}.` : ""}</span>`;
    async function setujui(g, t, b) {
      const l = g.l.filter((x) => x.pilih); if (!t) return App.toast("Pilih rumpunnya dulu"); if (!l.length) return App.toast("Belum ada soal yang dicentang");
      const p = paket(kl.lingkup); if (p.aktif && !confirm(`"${p.judul}" sedang tampil ke peserta. Menyetujui ini mengubah saran materi untuk ${l.length} soal. Soal, kunci, dan nilai tidak berubah. Lanjutkan?`)) return;
      b.disabled = true;
      try { await cx.rpSimpan("soal", l.map((x) => ({ id: x.q.id, t, s: "dicek" }))); kl.urung.push({ lingkup: kl.lingkup, baris: l.map((x) => ({ id: x.q.id, t: x.k ? x.k.t : null, s: x.k ? x.k.s : null })) });
        await App.rpc("admin_catat_klasifikasi", { p_tryout: kl.lingkup, p_versi: window.KelompokOtomatis.VERSI, p_ringkas: { aksi: "setujui", dari: g.dari, ke: t, alasan: g.alasan, soal: l.map((x) => x.q.nomor) } }).catch(() => {});
        App.toast(`${l.length} soal disimpan`); await periksaKelas(); } catch (e) { b.disabled = false; App.toast("Belum tersimpan: " + App.pesanError(e), 7000); }
    }
    async function urungkan() {
      const u = kl.urung.pop(); if (!u) return;
      try { await cx.rpSimpan("soal", u.baris); await App.rpc("admin_catat_klasifikasi", { p_tryout: u.lingkup, p_versi: window.KelompokOtomatis.VERSI, p_ringkas: { aksi: "urungkan", soal: u.baris.length } }).catch(() => {}); App.toast(`${u.baris.length} soal dikembalikan ke label sebelumnya`); kl.lingkup = u.lingkup; await periksaKelas(); } catch (e) { kl.urung.push(u); App.toast(App.pesanError(e), 7000); }
    }

    // ================= KOTAK MASUK =================
    const km = { d: null, status: "buka", jenis: "", cari: "" };
    const KJ = { laporan: "Laporan soal", kesamaan: "Kesamaan soal", klasifikasi: "Klasifikasi", telegram: "Telegram", sesi: "Sesi ujian" }, KS = { baru: "Belum ditangani", diproses: "Diproses", selesai: "Selesai" }, TK = { 1: ["Mendesak", "b-bad"], 2: ["Penting", "b-warn"], 3: ["Biasa", "b-info"] };
    async function bukaKotak() {
      const el = $("kotakIsi"); if (!km.d) el.innerHTML = '<div class="card"><div class="loading">Mengumpulkan pekerjaan…</div></div>';
      try { km.d = await App.rpc("admin_kotak_masuk"); } catch (e) { el.innerHTML = galat(e, true); const u = el.querySelector("[data-ulang]"); if (u) u.onclick = bukaKotak; return; }
      lencanaKotak(); gambarKotak();
    }
    function lencanaKotak() { const b = $("kmBadge"); if (!b || !km.d) return; const n = km.d.kasus.filter((k) => k.status === "baru" && k.tingkat < 3).length; b.textContent = n; b.classList.toggle("hidden", !n); }
    async function cekKotak() { try { km.d = await App.rpc("admin_kotak_masuk"); lencanaKotak(); } catch (e) {} }
    function gambarKotak() {
      const el = $("kotakIsi"), s = km.d.kasus, q = km.cari.toLowerCase(), l = s.filter((k) => (km.status === "semua" || (km.status === "buka" ? k.status !== "selesai" : k.status === km.status)) && (!km.jenis || k.jenis === km.jenis) && (!q || (k.judul + " " + k.rincian).toLowerCase().includes(q)));
      const n = (f) => s.filter(f).length;
      el.innerHTML = `<div class="card"><h2>Pekerjaan yang menunggu</h2><p class="muted">Kasus yang sama digabung. Diurutkan dari yang paling mendesak, jadwal terdekat, lalu jumlah peserta yang terdampak.</p>
        <div class="mu-saring"><label>Status<select id="kmS">${[["buka", `Belum selesai (${n((k) => k.status !== "selesai")})`], ...Object.keys(KS).map((k) => [k, `${KS[k]} (${n((x) => x.status === k)})`]), ["semua", "Semua"]].map(([k, t]) => `<option value="${k}"${km.status === k ? " selected" : ""}>${t}</option>`).join("")}</select></label>
          <label>Jenis<select id="kmJ"><option value="">Semua jenis</option>${Object.keys(KJ).map((k) => `<option value="${k}"${km.jenis === k ? " selected" : ""}>${KJ[k]} (${n((x) => x.jenis === k)})</option>`).join("")}</select></label><label>Cari<input type="search" id="kmC" value="${esc(km.cari)}" autocomplete="off"></label></div></div>
        ${l.map((k) => `<article class="card mu-kasus" data-k="${esc(k.kunci)}"><div class="mu-kel-k"><span class="badge ${TK[k.tingkat][1]}">${TK[k.tingkat][0]}</span><span class="small muted">${KJ[k.jenis]}</span></div><h3>${esc(k.judul)}</h3><p>${esc(k.rincian || "")}</p>
          <p class="small muted">${[k.terdampak ? `${k.terdampak} pengerjaan terkait` : "", k.tenggat ? `Tenggat ${waktu(k.tenggat)}` : "", k.waktu ? `Terakhir ${waktu(k.waktu)}` : ""].filter(Boolean).join(". ")}</p>
          <div class="mu-saring"><label>Status<select data-ks>${Object.keys(KS).map((x) => `<option value="${x}"${k.status === x ? " selected" : ""}>${KS[x]}</option>`).join("")}</select></label><label>Penanggung jawab<select data-kp><option value="">Belum ditentukan</option>${km.d.admin.map((a) => `<option value="${a.id}"${k.pemilik === a.id ? " selected" : ""}>${esc(a.nama)}</option>`).join("")}</select></label><button type="button" class="btn btn-primary btn-sm" data-kb>Buka</button></div></article>`).join("") || `<div class="card"><p class="muted" style="margin:0">${s.length ? "Tidak ada kasus untuk pilihan ini." : "Tidak ada pekerjaan yang menunggu."}</p></div>`}
        <p class="small muted">Menandai selesai hanya menutup kasus di daftar ini. Masalahnya tidak dihapus, dan kasus terbuka lagi bila ada perubahan baru.</p>`;
      $("kmS").onchange = (e) => { km.status = e.target.value; gambarKotak(); }; $("kmJ").onchange = (e) => { km.jenis = e.target.value; gambarKotak(); };
      let tm; $("kmC").oninput = (e) => { clearTimeout(tm); tm = setTimeout(() => { km.cari = e.target.value; gambarKotak(); const c = $("kmC"); c.focus(); c.setSelectionRange(c.value.length, c.value.length); }, 250); };
      el.querySelectorAll("[data-k]").forEach((a) => { const k = s.find((x) => x.kunci === a.dataset.k), st = a.querySelector("[data-ks]"), pj = a.querySelector("[data-kp]");
        const simpan = async () => { st.disabled = pj.disabled = true; try { await App.rpc("admin_kasus_atur", { p_kunci: k.kunci, p_status: st.value, p_pemilik: pj.value || null }); k.status = st.value; k.pemilik = pj.value || null; App.toast("Tersimpan"); lencanaKotak(); gambarKotak(); } catch (e) { st.value = k.status; pj.value = k.pemilik || ""; st.disabled = pj.disabled = false; App.toast(App.pesanError(e), 6000); } };
        st.onchange = pj.onchange = simpan;
        a.querySelector("[data-kb]").onclick = () => { if (k.tab === "tMutu") { mt.sub = "sama"; mt.pilih = k.ref || null; return cx.keTab("tMutu"); } if (k.tab === "tSoal") return cx.bukaSoalPaket(k.ref); if (k.tab === "tLaporan" && k.ref && cx.bukaLaporan) return cx.bukaLaporan(k.ref); cx.keTab(k.tab); }; });
    }

    // ================= LIHAT SEBAGAI PESERTA =================
    const SK = [["baru", "Peserta baru, belum punya akses"], ["tukar", "Sudah menukar voucher"], ["satuan", "Membeli paket ini satuan"], ["full", "Pemilik Full Akses"], ["habis", "Akses kedaluwarsa"], ["jalan", "Sesi ujian berjalan"], ["selesai", "Sudah selesai"]];
    async function lihatPeserta(id, pembuka) {
      const t = paket(id); let harga = null, vcr = null, n = cx.jumlahSoal(id);
      try { harga = (await App.harga()).PER_TO || null; } catch (e) {} try { vcr = (await App.rpc("katalog_tambahan")).voucher.find((x) => x.tryout_id === id) || null; } catch (e) {}
      const kini = new Date(Date.now() + 7 * 3600e3).toISOString().slice(0, 16), jd = t.pakai_jadwal !== false && t.mulai, lok = (d, m) => new Date(new Date(d).getTime() + 7 * 3600e3 + m * 6e4).toISOString().slice(0, 16);
      const dl = dialog(`Lihat sebagai peserta`, `<p><b>${esc(t.judul)}</b> ${lencana(t)}. Simulasi dengan data contoh. Tidak membuat akun, akses, atau pengerjaan.</p>
        <div class="mu-saring"><label>Keadaan peserta<select id="lpS">${SK.map(([k, l]) => `<option value="${k}">${l}</option>`).join("")}</select></label><label>Waktu simulasi (WIB)<input type="datetime-local" id="lpW" value="${kini}"></label><label>Layar<select id="lpL"><option value="375">HP</option><option value="1100">Desktop</option></select></label></div>
        <div class="mu-tombol" style="margin:10px 0">${jd ? `<button type="button" class="btn btn-ghost btn-sm" data-w="${lok(t.mulai, -60)}">Sebelum dibuka</button><button type="button" class="btn btn-ghost btn-sm" data-w="${lok(t.mulai, 1)}">Saat dibuka</button><button type="button" class="btn btn-ghost btn-sm" data-w="${lok(t.selesai, 1)}">Setelah ditutup</button>` : ""}<button type="button" class="btn btn-ghost btn-sm" data-w="${kini}">Sekarang</button></div>
        <p id="lpA" class="mu-alasan" role="status"></p><div class="mu-bingkai"><iframe id="lpF" title="Pratinjau tampilan peserta" src="simulasi.html"></iframe></div>`, pembuka, true);
      const fr = dl.bg.querySelector("#lpF"), kirim = () => {
        const s = $("lpS").value, w = new Date($("lpW").value + ":00+07:00"), gr = t.mode_akses === "gratis" || (!t.mode_akses && !t.perlu_voucher), punya = ["tukar", "satuan", "full", "jalan", "selesai"].includes(s) || gr;
        const x = { ...t, jumlah_soal: n || 0, punya_akses: punya, status_akses: ["tukar", "satuan", "full", "jalan", "selesai"].includes(s) ? "terbuka" : gr ? "gratis" : s === "habis" ? "kedaluwarsa" : "terkunci", akses_berakhir: null, attempt_id: ["jalan", "selesai"].includes(s) ? "simulasi" : null, attempt_selesai: s === "selesai" ? w.toISOString() : null, attempt_batas: s === "jalan" ? new Date(+w + 36e5).toISOString() : null,
          ranking_dibuka: t.mode_ranking === "langsung" || (t.mode_ranking === "tanggal" && t.pengumuman && new Date(t.pengumuman) <= w) || (t.mode_ranking === "setelah_tutup" && t.selesai && new Date(t.selesai) <= w), total: null };
        const g = window.AksesKatalog.golong(x, { sekarang: +w, voucher: new Map(vcr ? [[id, vcr]] : []) }), lebar = +$("lpL").value;
        $("lpA").innerHTML = `Kelompok: <b>${esc(window.AksesKatalog.judulGrup(g.grup, [x]))}</b>. ${esc(g.alasan)}${t.aktif ? "" : " Paket ini masih draf, jadi belum terlihat peserta."}`;
        fr.style.width = lebar + "px"; fr.classList.toggle("hp", lebar < 600); fr.contentWindow.postMessage({ simulasi: 1, t: x, sekarang: +w, voucher: vcr ? [[id, vcr]] : [], hargaTo: harga, topik: cx.namaRumpun(id) }, location.origin);
      };
      fr.onload = kirim; ["lpS", "lpW", "lpL"].forEach((i) => ($(i).onchange = kirim)); dl.isi.querySelectorAll("[data-w]").forEach((b) => (b.onclick = () => { $("lpW").value = b.dataset.w; kirim(); }));
      window.addEventListener("message", function tg(e) { if (!fr.isConnected) return window.removeEventListener("message", tg); if (e.source === fr.contentWindow && e.origin === location.origin && e.data && e.data.tinggi) fr.style.height = Math.min(1200, e.data.tinggi) + "px"; });
    }

    // ================= KESIAPAN ACARA =================
    const KA = [["hambat", "Menghambat rilis", "b-bad"], ["peringatan", "Peringatan", "b-warn"], ["belum", "Belum diperiksa", "b-info"], ["siap", "Siap", "b-ok"]];
    async function kesiapan(id, pembuka) {
      const t = paket(id), dl = dialog("Kesiapan acara", '<div class="loading">Memeriksa paket…</div>', pembuka);
      const muat = async () => {
        let r; try { r = await App.rpc("admin_kesiapan", { p_tryout: id }); } catch (e) { dl.isi.innerHTML = galat(e, true); const u = dl.isi.querySelector("[data-ulang]"); if (u) u.onclick = muat; return; }
        const p = r.periksa.slice(); let vcr = null; try { vcr = (await App.rpc("katalog_tambahan")).voucher.find((x) => x.tryout_id === id) || null; } catch (e) {}
        const w = t.pakai_jadwal !== false && t.mulai && new Date(t.mulai) > new Date() ? +new Date(t.mulai) + 6e4 : Date.now(), gr = t.mode_akses === "gratis", g = window.AksesKatalog.golong({ ...t, jumlah_soal: cx.jumlahSoal(id) || 0, punya_akses: gr, status_akses: gr ? "gratis" : "terkunci" }, { sekarang: w, voucher: new Map(vcr ? [[id, vcr]] : []) }), u = g.aksi.find((a) => /utama/.test(a.peran));
        p.push({ k: "Tombol utama peserta", s: u ? "siap" : "hambat", a: u ? `Peserta baru melihat "${u.label}" di kelompok ${window.AksesKatalog.judulGrup(g.grup, [t])} saat acara dibuka.` : `Peserta baru tidak punya tombol untuk masuk. ${g.alasan}`, ke: "lihat" });
        const pr = String(t.program || "").toLowerCase(), url = `dashboard.html?program=${pr}&v=tryout&t=${id}`; let ok = false; try { ok = (await fetch(url, { method: "HEAD", cache: "no-store" })).ok; } catch (e) {}
        p.push({ k: "Tautan masuk", s: ok ? (["SKD", "SKB"].includes(t.program) ? "siap" : "peringatan") : "belum", a: ok ? "Tautan membuka paket ini di katalog " + (t.program === "SKB" ? "SKB Hukum" : "SKD") + "." : "Halaman belum bisa dihubungi untuk diperiksa.", ke: "tautan" });
        const L = { paket: "Ubah paket", soal: "Buka soal", mutu: "Periksa kesamaan", voucher: "Buka voucher", lihat: "Lihat sebagai peserta", tautan: "Salin tautan" }, n = (s) => p.filter((x) => x.s === s).length;
        dl.isi.innerHTML = `<p><b>${esc(t.judul)}</b> ${lencana(t)}</p><p class="mu-alasan">${n("hambat") ? `${n("hambat")} hal menghambat rilis.` : n("belum") ? `Belum bisa dinyatakan siap. ${n("belum")} hal belum diperiksa.` : n("peringatan") ? `Tidak ada penghambat. ${n("peringatan")} peringatan perlu kamu lihat.` : "Semua pemeriksaan siap."}</p>
          ${KA.filter(([k]) => n(k)).map(([k, l, c]) => `<section class="mu-siap"><h3><span class="badge ${c}">${l}</span> ${n(k)}</h3><ul>${p.filter((x) => x.s === k).map((x) => `<li><div><b>${esc(x.k)}</b><span>${esc(x.a)}</span></div>${k !== "siap" || ["lihat", "tautan"].includes(x.ke) ? `<button type="button" class="btn btn-ghost btn-sm" data-ke="${x.ke}">${L[x.ke]}</button>` : ""}</li>`).join("")}</ul></section>`).join("")}
          <div class="mu-tombol"><button type="button" class="btn btn-ghost btn-sm" data-ke="salin">Salin pengaturan ke acara baru</button></div><p class="small muted">Pemeriksaan ini tidak menampilkan paket secara otomatis.</p>`;
        dl.isi.querySelectorAll("[data-ke]").forEach((b) => (b.onclick = async () => { const k = b.dataset.ke;
          if (k === "tautan") { const a = new URL(url, location.href).href; try { await navigator.clipboard.writeText(a); App.toast("Tautan disalin"); } catch (e) { prompt("Salin tautan ini:", a); } return; }
          if (k === "mutu") { b.disabled = true; b.textContent = "Memeriksa…"; try { await pindai(id); } catch (e) { App.toast(App.pesanError(e), 6000); } return muat(); }
          dl.tutup(); if (k === "lihat") return setTimeout(() => lihatPeserta(id, pembuka), 0); if (k === "salin") return salinAcara(id); if (k === "paket") return cx.bukaUbahPaket(id); if (k === "soal") return cx.bukaSoalPaket(id); cx.keTab("tVoucher"); }));
      };
      muat();
    }
    async function salinAcara(id) {
      const t = paket(id), j = prompt(`Salin pengaturan "${t.judul}" ke acara baru.\n\nDurasi, nilai minimal, aturan ranking, dan jenis akses ikut. Soal, voucher, peserta, dan jadwal lama tidak ikut. Acara baru disimpan sebagai draf.\n\nJudul acara baru:`); if (j == null) return;
      try { const b = await App.rpc("admin_salin_acara", { p_tryout: id, p_judul: j.trim() }); App.toast("Acara baru dibuat sebagai draf. Isi jadwal dan soalnya."); await cx.muatTo(); cx.bukaUbahPaket(b); } catch (e) { App.toast(belumAda(e) ? "Fitur ini aktif setelah SQL v3_43 dijalankan." : /JUDUL_WAJIB/.test(e.message) ? "Judul acara baru minimal 3 huruf" : App.pesanError(e), 6000); }
    }

    // ================= TELEGRAM ULASAN =================
    const TU = { antre: ["Menunggu", "b-info"], dikirim: ["Sedang dikirim", "b-info"], terkirim: ["Terkirim", "b-ok"], gagal: ["Gagal", "b-bad"], verifikasi: ["Perlu verifikasi", "b-warn"], lewati: ["Tidak dikirim", "b-info"] };
    async function telegramUlasan() {
      const el = $("uaTg"); if (!el) return; let r; try { r = await App.rpc("admin_ulasan_kirim"); } catch (e) { el.classList.toggle("hidden", !belumAda(e)); el.innerHTML = belumAda(e) ? PASANG : ""; return; }
      const j = r.jumlah || {}, masalah = (j.gagal || 0) + (j.verifikasi || 0); el.classList.remove("hidden");
      el.innerHTML = `<div class="mu-atas"><div><h3>Notifikasi Telegram untuk review baru</h3><p class="muted">${!r.bot ? "Bot Telegram belum disambungkan. Atur di Live Activity." : !r.aktif ? "Dimatikan. Review tetap tersimpan, tetapi tidak dikirim ke Telegram." : `Menyala. ${j.terkirim || 0} terkirim, ${(j.antre || 0) + (j.dikirim || 0)} menunggu${masalah ? `, <b>${masalah} perlu dilihat</b>` : ""}.`}</p></div><button type="button" class="btn btn-ghost btn-sm" data-tg>${r.aktif ? "Matikan" : "Nyalakan"}</button></div>
        ${r.daftar.length ? `<details${masalah ? " open" : ""}><summary>Riwayat pengiriman</summary><ul class="mu-pas">${r.daftar.map((x) => `<li><div><b>${x.bintang} bintang, ${esc(x.judul)}</b> <span class="badge ${TU[x.status][1]}">${TU[x.status][0]}</span><p class="small muted">${waktu(x.dibuat)}${x.coba ? `, ${x.coba} percobaan` : ""}${x.galat ? `. ${esc(x.galat)}` : ""}${x.status === "verifikasi" ? ". Cek dulu di Telegram sebelum mengirim ulang, supaya tidak dobel" : ""}</p></div>${["gagal", "verifikasi", "lewati"].includes(x.status) ? `<button type="button" class="btn btn-ghost btn-sm" data-ku="${x.ulasan_id}">Kirim ulang</button>` : ""}</li>`).join("")}</ul></details>` : ""}`;
      el.querySelector("[data-tg]").onclick = async (e) => { e.currentTarget.disabled = true; try { await App.rpc("admin_ulasan_kirim_atur", { p_aktif: !r.aktif }); App.toast(r.aktif ? "Notifikasi review dimatikan" : "Notifikasi review dinyalakan. Review lama tidak ikut dikirim."); } catch (er) { App.toast(App.pesanError(er)); } telegramUlasan(); };
      el.querySelectorAll("[data-ku]").forEach((b) => (b.onclick = async () => { b.disabled = true; try { await App.rpc("admin_ulasan_kirim_ulang", { p_ulasan: b.dataset.ku }); App.toast("Masuk antrean. Dikirim dalam sekitar satu menit."); } catch (er) { App.toast(App.pesanError(er)); } telegramUlasan(); }));
    }
    return { AKTIF, bukaMutu, bukaKotak, cekKotak, gerbang, cekImport, rincianImport, lihatPeserta, kesiapan, telegramUlasan };
  }
  return { AKTIF, buat };
})();
