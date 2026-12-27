// Admin → Psikotes: pengaturan tes, kunci dan pembahasan, serta hasil peserta. Setiap perubahan tercatat di Log Audit.
const PsiAdmin = (() => {
  const esc = App.esc, M = PsiMesin, $ = (q, r = document) => r.querySelector(q);
  let box, tes = [], tab = "tes", fTes = "", fJenis = "cek", hTes = "", hCari = "", hMulai = 0;
  const BATAS = { cepat: ["Kecepatan", "jawaban per menit"], teliti: ["Ketelitian", "% benar"], goyang: ["Naik turun", "%, makin kecil makin stabil"], tahan: ["Ketahanan", "% paruh akhir"], skor: ["Nilai", "0 sampai 100"], aspek: ["Aspek", "kali dipilih, dari 9"] };
  const galat = (e) => /PGRST20|schema cache|does not exist|could not find/i.test(((e && e.message) || "") + " " + ((e && e.code) || "")) ? "Menu ini aktif setelah migrations/v3_33_psikotes.sql dijalankan di Supabase (SQL Editor)." : App.pesanError(e);
  const ambil = async (q) => { const { data, error } = await q; if (error) throw error; return data || []; };

  async function buka(el) {
    box = el; box.innerHTML = '<div class="loading">Memuat…</div>';
    try {
      const [t, s] = await Promise.all([ambil(App.sb.from("psikotes_tes").select("*").order("urutan")), semuaSoal("tes_id,kunci,cek")]);
      tes = t.map((x) => { const l = s.filter((y) => y.tes_id === x.id); return { ...x, jumlah: l.length, kosong: l.filter((y) => y.kunci == null).length, cek: l.filter((y) => y.cek && y.kunci != null).length }; });
      kerangka();
    } catch (e) { box.innerHTML = `<div class="card"><div class="alert alert-warn" style="margin:0">${esc(galat(e))}</div></div>`; }
  }
  // Supabase mengirim paling banyak 1000 baris sekali ambil
  async function semuaSoal(kolom) { const r = []; for (let i = 0; ; i += 1000) { const x = await ambil(App.sb.from("psikotes_soal").select(kolom).order("id").range(i, i + 999)); r.push(...x); if (x.length < 1000) return r; } }

  function kerangka() {
    if (!tes.length) { box.innerHTML = '<div class="card"><p style="margin:0">Belum ada tes. Jalankan ketiga berkas isi psikotes di Supabase (SQL Editor), lalu buka menu ini lagi.</p></div>'; return; }
    box.innerHTML = `<div class="seg" role="group" aria-label="Bagian psikotes" style="margin-bottom:14px">${[["tes", "Tes"], ["soal", "Soal dan kunci"], ["hasil", "Hasil peserta"]].map(([k, n]) => `<button type="button" data-k="${k}" class="${tab === k ? "on" : ""}" aria-pressed="${tab === k}">${n}</button>`).join("")}</div><div class="card" id="paBagian" aria-live="polite"></div>`;
    $(".seg", box).onclick = (e) => { const b = e.target.closest("button"); if (b) { tab = b.dataset.k; kerangka(); $(`[data-k=${tab}]`, box).focus(); } };
    ({ tes: daftarTes, soal: daftarSoal, hasil: daftarHasil })[tab]();
  }

  // ---------- tes ----------
  function daftarTes() {
    const el = $("#paBagian"), cek = tes.reduce((a, t) => a + t.cek, 0), kosong = tes.reduce((a, t) => a + t.kosong, 0);
    el.innerHTML = `${cek || kosong ? `<div class="alert alert-warn">${[cek && `${cek} kunci perlu dicek`, kosong && `${kosong} soal belum punya kunci dan tidak tampil ke peserta`].filter(Boolean).join(". ")}. <button type="button" class="btn btn-ghost btn-sm" id="paKeSoal">Periksa kunci</button></div>` : ""}
      <p class="small muted">Tes gratis terbuka untuk semua akun. Tes lainnya terbuka dengan Full Akses SKB Hukum. Perubahan batas ikut mengubah tingkat pada hasil lama, nilainya tetap.</p>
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

  // ---------- soal dan kunci ----------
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
        $("#paH").innerHTML = r.hasil.map((h) => { const t = tes.find((x) => x.id === h.tes_id) || {}; return `<tr><td><b>${esc(h.nama || "Tanpa nama")}</b><br><span class="small muted">${esc(h.email || "")}</span></td><td>${esc(t.nama || h.tes_id)}${h.mode ? `<br><span class="small muted">${esc(h.mode.nama)}</span>` : ""}</td><td>${esc(M.ringkas(t.jenis, h.hasil))}</td><td class="num">${App.fmtTgl(h.selesai)}</td><td><a class="btn btn-ghost btn-sm" target="_blank" rel="noopener" href="psikotes.html?program=skb&hasil=${h.id}" aria-label="Lihat hasil ${esc(h.nama || "")}, ${esc(t.nama || "")}">Lihat</a></td></tr>`; }).join("");
        $("#paHInfo").textContent = r.total ? `${hMulai + 1} sampai ${hMulai + r.hasil.length} dari ${r.total} hasil.` : hTes || hCari ? "Tidak ada hasil di saringan ini." : "Belum ada peserta yang mengerjakan psikotes."; $("#paSeb").disabled = !hMulai; $("#paBer").disabled = hMulai + 50 >= r.total;
      } catch (e) { if (g === giliran) $("#paHInfo").textContent = galat(e); } };
    let tm; $("#paHTes").onchange = (e) => { hTes = e.target.value; hMulai = 0; muat(); }; $("#paHCari").oninput = (e) => { clearTimeout(tm); tm = setTimeout(() => { hCari = e.target.value.trim(); hMulai = 0; muat(); }, 350); };
    $("#paSeb").onclick = () => { hMulai = Math.max(0, hMulai - 50); muat(); }; $("#paBer").onclick = () => { hMulai += 50; muat(); };
    muat();
  }
  return { buka };
})();
