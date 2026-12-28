// Admin → Psikotes → Bank soal: periksa, perbaiki, verifikasi, dan pulihkan soal. Butuh migrations/v3_39_audit_soal.sql.
const PsiBank = (() => {
  const esc = App.esc, $ = (q, r = document) => r.querySelector(q), HF = "ABCDE", PER = 50;
  const teks = (s) => App.mt(s == null ? "" : s, (x) => esc(x).replace(/_([^_]+)_/g, "<em>$1</em>"));
  const STATUS = { VERIFIED: ["Terverifikasi", "b-ok"], REVISED_VERIFIED: ["Direvisi, terverifikasi", "b-ok"], NEEDS_MANUAL_REVIEW: ["Perlu dicek", "b-warn"], MISSING_ASSET: ["Gambar tidak ada", "b-bad"], INVALID: ["Tidak valid", "b-bad"], NOT_APPLICABLE: ["Tanpa kunci benar atau salah", "b-info"] };
  const MASALAH = ["Kunci meragukan", "Jawaban ganda", "Tidak ada jawaban benar", "Redaksi ambigu", "Pembahasan belum sesuai", "Informasi tidak lengkap", "Kesalahan matematika", "Pola tidak konsisten", "Gambar bermasalah", "Duplikasi soal", "Perlu verifikasi sumber", "Scoring perlu diperiksa", "Kesalahan ejaan"];
  const PRIORITAS = { 1: "Tinggi", 2: "Sedang", 3: "Biasa" }, PERLU = ["NEEDS_MANUAL_REVIEW", "MISSING_ASSET", "INVALID"];
  const BAGIAN = [["semua", "Seluruh soal"], ["cek", "Perlu dicek"], ["beres", "Terverifikasi"], ["riwayat", "Riwayat revisi"], ["ringkas", "Ringkasan audit"]];
  const kosong = () => ({ grup: "", tes: "", masalah: "", status: "", prioritas: "", aktif: "", bahas: "", gambar: "", cari: "" });
  let el, tes = [], data = [], lapor = () => {}, bagian = "cek", F = kosong();
  const ambil = async (q) => { const { data: d, error } = await q; if (error) throw error; return d || []; };
  const tabel = (kolom) => App.sb.from("psikotes_soal").select(kolom);
  const T = (id) => tes.find((t) => t.id === id) || { nama: id, grup: "" }, objektif = (id) => ["pilihan", "isian"].includes(T(id).jenis);
  const perlu = (s) => objektif(s.tes_id) && (s.cek || s.kunci == null || !s.status || PERLU.includes(s.status)), jumlahCek = () => data.filter(perlu).length;
  const galat = (e) => App.pesanError(e);

  function buka(wadah, semuaTes, ringan, ubah) {
    el = wadah; tes = semuaTes.filter((t) => t.jumlah); data = ringan; lapor = ubah || lapor;
    el.innerHTML = `<nav class="pb-sub" aria-label="Bank soal psikotes">${BAGIAN.map(([k, n]) => `<button type="button" data-k="${k}">${n}${k === "cek" ? ' <span class="pb-n" id="pbN"></span>' : ""}</button>`).join("")}</nav><div id="pbIsi"></div>`;
    $(".pb-sub", el).onclick = (e) => { const b = e.target.closest("button"); if (b) { bagian = b.dataset.k; F = { ...kosong(), grup: F.grup, tes: F.tes }; tampil(); } };
    tampil();
  }
  const hitung = () => { const n = jumlahCek(); $("#pbN").textContent = n || ""; $("#pbN").hidden = !n; lapor(n); };
  function tampil() {
    el.querySelectorAll(".pb-sub button").forEach((b) => { const on = b.dataset.k === bagian; b.classList.toggle("on", on); b.setAttribute("aria-current", on ? "page" : "false"); });
    hitung(); bagian === "ringkas" ? ringkasan() : bagian === "riwayat" ? riwayat() : daftar();
  }

  // ---------- saringan ----------
  const pilih = (k, label, isi) => `<label><span>${label}</span><select data-f="${k}"><option value="">Semua</option>${isi.map(([v, n]) => `<option value="${esc(v)}" ${F[k] === String(v) ? "selected" : ""}>${esc(n)}</option>`).join("")}</select></label>`;
  const pilihTes = () => { const g = [...new Set(tes.map((t) => t.grup))]; return pilih("grup", "Kelompok", g.map((x) => [x, x])) + pilih("tes", "Subtes", tes.filter((t) => !F.grup || t.grup === F.grup).map((t) => [t.id, t.nama])); };
  function pasangSaring(wadah, muat) {
    let tm; wadah.oninput = (e) => { if (e.target.type !== "search") return; clearTimeout(tm); tm = setTimeout(() => { F.cari = e.target.value.trim(); muat(); }, 350); };
    wadah.onchange = (e) => { const k = e.target.dataset.f; if (!k) return; F[k] = e.target.value;
      if (k === "grup") { if (F.tes && T(F.tes).grup !== F.grup && F.grup) F.tes = ""; const s = $('[data-f="tes"]', wadah).closest("label"); s.outerHTML = pilih("tes", "Subtes", tes.filter((t) => !F.grup || t.grup === F.grup).map((t) => [t.id, t.nama])); } muat(); };
  }

  // ---------- daftar soal ----------
  function daftar() {
    const isi = $("#pbIsi"), lain = ["masalah", "status", "prioritas", "aktif", "bahas", "gambar"].some((k) => F[k]);
    isi.innerHTML = `<div class="pb-saring"><div>${pilihTes()}<label><span>Cari</span><input type="search" placeholder="Isi soal, nomor, atau ID" value="${esc(F.cari)}"></label></div>
      <details ${lain ? "open" : ""}><summary>Saringan lain</summary><div>${pilih("masalah", "Jenis masalah", MASALAH.map((x) => [x, x]))}${bagian === "semua" ? pilih("status", "Status verifikasi", [...Object.entries(STATUS).map(([k, v]) => [k, v[0]]), ["belum", "Belum diaudit"]]) : ""}${pilih("prioritas", "Prioritas", Object.entries(PRIORITAS))}${pilih("aktif", "Status tampil", [["ya", "Aktif"], ["tidak", "Nonaktif"]])}${pilih("bahas", "Pembahasan", [["ada", "Ada"], ["tidak", "Belum ada"]])}${pilih("gambar", "Gambar", [["ada", "Ada"], ["tidak", "Tanpa gambar"]])}</div></details></div>
      <p class="small muted" id="pbInfo" role="status"></p><ul class="pa-list pb-list" id="pbSoal"></ul><button type="button" class="btn btn-ghost" id="pbLagi" hidden>Muat lagi</button>`;
    let giliran = 0, dari = 0;
    const muat = async (tambah) => {
      const g = ++giliran; if (!tambah) { dari = 0; $("#pbSoal").innerHTML = ""; $("#pbLagi").hidden = true; } $("#pbInfo").textContent = "Memuat…";
      const boleh = tes.filter((t) => (!F.grup || t.grup === F.grup) && (!F.tes || t.id === F.tes) && (bagian === "semua" || ["pilihan", "isian"].includes(t.jenis))).map((t) => t.id);
      try {
        let q = App.sb.from("psikotes_soal").select("*", { count: "exact" }).in("tes_id", boleh);
        if (bagian === "cek") q = q.or(`cek.eq.true,kunci.is.null,status.is.null,status.in.(${PERLU.join(",")})`);
        if (bagian === "beres") q = q.in("status", ["VERIFIED", "REVISED_VERIFIED"]).eq("cek", false);
        if (F.masalah) q = q.eq("masalah", F.masalah); if (F.prioritas) q = q.eq("prioritas", +F.prioritas); if (F.aktif) q = q.eq("aktif", F.aktif === "ya");
        if (F.status) q = F.status === "belum" ? q.is("status", null) : q.eq("status", F.status);
        if (F.bahas) q = F.bahas === "ada" ? q.neq("pembahasan", "") : q.eq("pembahasan", "");
        if (F.gambar) q = F.gambar === "ada" ? q.not("gambar", "is", null) : q.is("gambar", null);
        if (F.cari) q = /^\d{1,9}$/.test(F.cari) ? q.or(`nomor.eq.${F.cari},id.eq.${F.cari}`) : q.ilike("soal", "%" + F.cari.replace(/[\\%_]/g, "\\$&") + "%");
        const { data: l, error, count } = await q.order("prioritas").order("tes_id").order("nomor").range(dari, dari + PER - 1); if (error) throw error; if (g !== giliran) return;
        dari += l.length; $("#pbSoal").insertAdjacentHTML("beforeend", l.map(baris).join("")); l.forEach((s) => ($(`#pbSoal [data-id="${s.id}"]`)._s = s));
        $("#pbLagi").hidden = l.length < PER || dari >= count; const saring = Object.values(F).some(Boolean);
        $("#pbInfo").textContent = dari ? `${dari} dari ${count} soal.` : bagian === "cek" && !saring ? "Semua soal sudah diperiksa. Tidak ada yang menunggu." : "Tidak ada soal di saringan ini.";
      } catch (e) { if (g === giliran) $("#pbInfo").textContent = galat(e); }
    };
    pasangSaring($(".pb-saring", isi), () => muat()); $("#pbLagi").onclick = () => muat(true);
    $("#pbSoal").onclick = klik; $("#pbSoal").onsubmit = simpan; muat();
  }

  const lencana = (s) => { const [n, k] = STATUS[s.status] || ["Belum diaudit", "b-warn"]; return `<span class="badge ${k}">${n}</span>${s.masalah && perlu(s) ? `<span class="badge b-info">${esc(s.masalah)}</span>` : ""}${s.kunci == null ? '<span class="badge b-bad">Tanpa kunci</span>' : !s.aktif ? '<span class="badge b-bad">Nonaktif</span>' : ""}`; };
  const potong = (x) => { const t = x.replace(/\s+/g, " "); return App.adaMath(t) || t.length < 150 ? t : t.slice(0, 147).replace(/\s+\S*$/, "") + "…"; };
  const baris = (s, buka) => `<li class="pb-soal" data-id="${s.id}">${ringkasBaris(s, buka === true)}${buka === true ? rinci(s) : ""}</li>`;
  const ringkasBaris = (s, buka) => `<button type="button" class="pb-judul" data-a="buka" aria-expanded="${buka}"><span class="pb-asal">${esc(T(s.tes_id).nama)}, nomor ${s.nomor}</span><span class="pb-tanya">${teks(potong(s.soal))}</span><span class="pb-tanda">${lencana(s)}</span></button>`;
  const hurufKunci = (s) => (s.kunci || "").split("|");
  const kunciTeks = (s) => s.kunci == null ? "Belum ada" : hurufKunci(s).map((k) => s.opsi && !s.gambar && s.opsi[HF.indexOf(k)] != null ? `${k}. ${teks(s.opsi[HF.indexOf(k)])}` : esc(k)).join(" atau ");
  const isiSoal = (s, judul) => `<div class="pb-versi">${judul ? `<h4>${judul}</h4>` : ""}<p class="pb-teks">${teks(s.soal)}</p>${s.gambar ? `<img src="${esc(s.gambar)}" alt="Gambar soal" loading="lazy">` : ""}
    ${s.opsi && !s.gambar ? `<ol class="pb-opsi">${s.opsi.map((o, i) => `<li class="${hurufKunci(s).includes(HF[i]) && objektif(s.tes_id) ? "kunci" : ""}"><b>${HF[i]}</b><span>${teks(o)}</span></li>`).join("")}</ol>` : ""}
    <p><b>${objektif(s.tes_id) ? "Kunci" : "Aspek"}:</b> ${kunciTeks(s)}</p><p><b>Pembahasan:</b> ${s.pembahasan ? teks(s.pembahasan) : '<span class="muted">Belum ada</span>'}</p></div>`;
  function rinci(s) {
    const o = objektif(s.tes_id), r = s.saran && { ...s, ...s.saran };
    return `<div class="pb-rinci">${s.alasan ? `<p class="pb-alasan${perlu(s) ? " cek" : ""}"><b>${perlu(s) ? "Alasan diperiksa" : "Catatan audit"}:</b> ${esc(s.alasan)}</p>` : ""}${s.catatan ? `<p class="small muted">Catatan lama: ${esc(s.catatan)}</p>` : ""}
      <div class="${r ? "pb-banding" : ""}">${isiSoal(s, r ? "Sekarang" : "")}${r ? isiSoal(r, "Rekomendasi") : ""}</div>
      <p class="small muted">ID ${s.id}. Kelompok ${esc(T(s.tes_id).grup)}. ${o ? `Prioritas ${PRIORITAS[s.prioritas].toLowerCase()}. ` : ""}Versi ${s.versi}. ${s.diperiksa ? `Terakhir diperiksa ${App.fmtTgl(s.diperiksa)}.` : "Belum pernah diperiksa."}</p>
      <div class="pb-aksi">${o ? `${r ? '<button type="button" class="btn btn-primary btn-sm" data-a="saran">Gunakan rekomendasi</button>' : ""}${s.kunci && perlu(s) ? `<button type="button" class="btn ${r ? "btn-ghost" : "btn-primary"} btn-sm" data-a="benar">Kunci sudah benar</button>` : ""}<button type="button" class="btn btn-ghost btn-sm" data-a="ubah">Ubah soal</button><button type="button" class="btn btn-ghost btn-sm" data-a="${s.aktif ? "nonaktif" : "aktif"}">${s.aktif ? "Nonaktifkan sementara" : "Aktifkan lagi"}</button>` : ""}<button type="button" class="btn btn-ghost btn-sm" data-a="riwayat">Lihat riwayat perubahan</button></div><div class="pb-lama" aria-live="polite"></div></div>`;
  }
  const formulir = (s) => `<form class="pa-form"><label>Soal<textarea name="soal" rows="4" required>${esc(s.soal)}</textarea></label>${s.gambar ? `<img src="${esc(s.gambar)}" alt="Gambar soal">` : ""}
    ${s.opsi ? `${s.gambar ? "" : `<div class="pa-opsi">${s.opsi.map((o, i) => `<label>Pilihan ${HF[i]}<input name="o${i}" required value="${esc(o)}"></label>`).join("")}</div>`}<fieldset class="pa-kunci"><legend>Kunci</legend>${s.opsi.map((_, i) => `<label><input type="checkbox" name="k" value="${HF[i]}" ${hurufKunci(s).includes(HF[i]) ? "checked" : ""}>${HF[i]}</label>`).join("")}</fieldset>` : `<label>Kunci <span class="muted">(pisahkan dengan | bila ada dua ejaan yang benar)</span><input name="kunci" value="${esc(s.kunci || "")}"></label>`}
    <label>Pembahasan<textarea name="bahas" rows="4">${esc(s.pembahasan)}</textarea></label><div class="pa-opsi"><label>Jenis masalah<select name="masalah"><option value="">Tidak ada</option>${MASALAH.map((m) => `<option ${m === s.masalah ? "selected" : ""}>${m}</option>`).join("")}</select></label><label>Catatan pemeriksaan<input name="alasan" maxlength="600" value="${esc(s.alasan)}"></label></div>
    <p class="small muted" style="margin:0">Rumus ditulis di antara tanda $, contohnya $\\frac{1}{2}$. Peserta yang sedang mengerjakan tetap memakai soal lama, dan nilai yang sudah keluar tidak berubah.</p><div class="pa-galat" aria-live="polite"></div>
    <div class="pb-aksi"><button type="submit" class="btn btn-primary btn-sm" value="ya">Simpan dan verifikasi</button><button type="submit" class="btn btn-ghost btn-sm" value="nanti">Simpan, periksa nanti</button><button type="button" class="btn btn-ghost btn-sm" data-a="batal">Batal</button></div></form>`;

  const lukis = (li, s, fokus) => { li._s = s; li.innerHTML = ringkasBaris(s, true) + rinci(s); if (fokus !== false) $(".pb-judul", li).focus(); };
  function terima(li, s) { const r = data.find((x) => x.id === s.id); if (r) ["kunci", "cek", "status", "aktif", "masalah"].forEach((k) => (r[k] = s[k])); hitung(); if (li) lukis(li, s); }
  const kirim = (s, aksi, isi) => App.rpc("admin_psikotes_audit", { p_id: s.id, p_aksi: aksi, p_isi: { ...isi, versi: s.versi } });
  const PESAN = { benar: "Kunci ditandai sudah benar.", saran: "Rekomendasi dipakai dan diverifikasi.", nonaktif: "Soal dinonaktifkan untuk pengerjaan baru.", aktif: "Soal aktif lagi.", pulihkan: "Versi lama dipulihkan dan masuk Perlu dicek." };
  async function klik(e) {
    const b = e.target.closest("button[data-a]"), li = e.target.closest(".pb-soal"); if (!b || !li) return; const s = li._s, a = b.dataset.a;
    if (a === "buka") { const ada = $(".pb-rinci, .pa-form", li); if (ada) { ada.remove(); b.setAttribute("aria-expanded", "false"); } else { li.insertAdjacentHTML("beforeend", rinci(s)); b.setAttribute("aria-expanded", "true"); } return; }
    if (a === "ubah") { $(".pb-rinci", li).outerHTML = formulir(s); $("textarea", li).focus(); return; }
    if (a === "batal") return lukis(li, s);
    if (a === "riwayat") return riwayatSoal(li, s, b);
    if (a === "pulihkan" && !confirm("Pulihkan versi ini? Isi sekarang tetap tersimpan di riwayat.")) return;
    b.disabled = true;
    try { const n = await kirim(s, a, a === "pulihkan" ? { arsip: +b.dataset.v } : {}); App.toast(PESAN[a]); terima(li, n); } catch (x) { b.disabled = false; App.toast(galat(x)); }
  }
  async function simpan(e) {
    e.preventDefault(); const f = e.target, li = f.closest(".pb-soal"), s = li._s, tb = [...f.querySelectorAll("[type=submit]")]; tb.forEach((x) => (x.disabled = true));
    const isi = { soal: f.soal.value.trim(), opsi: s.opsi ? (s.gambar ? s.opsi : s.opsi.map((_, i) => f["o" + i].value.trim())) : null, kunci: s.opsi ? [...f.querySelectorAll("[name=k]:checked")].map((x) => x.value).join("|") : f.kunci.value.trim().toUpperCase(), pembahasan: f.bahas.value.trim(), masalah: f.masalah.value, alasan: f.alasan.value.trim(), verifikasi: !e.submitter || e.submitter.value === "ya" };
    const salah = isi.verifikasi && !isi.kunci ? "Pilih kuncinya dulu, atau simpan untuk diperiksa nanti." : App.cekRumus && [isi.soal, isi.pembahasan, ...(isi.opsi || [])].some((x) => App.adaMath(x) && window.katex && App.cekRumus(x).length) ? "Ada rumus yang belum benar penulisannya." : "";
    if (!salah) try { const n = await kirim(s, "simpan", isi); App.toast(isi.verifikasi ? "Soal tersimpan dan terverifikasi." : "Soal tersimpan. Masih di daftar Perlu dicek."); return terima(li, n); } catch (x) { tb.forEach((y) => (y.disabled = false)); $(".pa-galat", f).innerHTML = `<div class="alert alert-bad" style="margin:0">${esc(galat(x))}</div>`; return; }
    tb.forEach((x) => (x.disabled = false)); $(".pa-galat", f).innerHTML = `<div class="alert alert-bad" style="margin:0">${salah}</div>`;
  }

  // ---------- riwayat ----------
  const versi = (v, s) => `<li><p><b>Versi ${v.versi}</b> <span class="small muted">diganti ${App.fmtTgl(v.diganti)}. ${esc(v.sebab)}</span></p>${isiSoal({ ...v, tes_id: s.tes_id, gambar: v.gambar_ubah ? v.gambar : s.gambar })}${objektif(s.tes_id) ? `<button type="button" class="btn btn-ghost btn-sm" data-a="pulihkan" data-v="${v.id}">Pulihkan versi ini</button>` : ""}</li>`;
  async function riwayatSoal(li, s, b) {
    const k = $(".pb-lama", li); if (k.innerHTML) { k.innerHTML = ""; return; } b.disabled = true;
    try { const l = await ambil(App.sb.from("psikotes_soal_versi").select("*").eq("soal_id", s.id).order("id", { ascending: false })); k.innerHTML = l.length ? `<ul>${l.map((v) => versi(v, s)).join("")}</ul>` : '<p class="small muted">Belum pernah berubah.</p>'; } catch (x) { App.toast(galat(x)); } b.disabled = false;
  }
  function riwayat() {
    const isi = $("#pbIsi"); isi.innerHTML = `<div class="pb-saring"><div>${pilihTes()}</div></div><p class="small muted" id="pbInfo" role="status"></p><ul class="pa-list pb-list" id="pbSoal"></ul><button type="button" class="btn btn-ghost" id="pbLagi" hidden>Muat lagi</button>`;
    let giliran = 0, dari = 0;
    const muat = async (tambah) => {
      const g = ++giliran; if (!tambah) { dari = 0; $("#pbSoal").innerHTML = ""; $("#pbLagi").hidden = true; } $("#pbInfo").textContent = "Memuat…";
      const boleh = tes.filter((t) => (!F.grup || t.grup === F.grup) && (!F.tes || t.id === F.tes)).map((t) => t.id);
      try { const { data: l, error, count } = await App.sb.from("psikotes_soal_versi").select("*, kini:psikotes_soal!inner(*)", { count: "exact" }).in("kini.tes_id", boleh).order("id", { ascending: false }).range(dari, dari + PER - 1); if (error) throw error; if (g !== giliran) return; dari += l.length;
        $("#pbSoal").insertAdjacentHTML("beforeend", l.map((v) => { const s = v.kini, ganti = [v.soal !== s.soal && "soal", JSON.stringify(v.opsi) !== JSON.stringify(s.opsi) && "pilihan", v.kunci !== s.kunci && "kunci", v.pembahasan !== s.pembahasan && "pembahasan"].filter(Boolean);
          return `<li class="pb-soal" data-v="${v.id}"><button type="button" class="pb-judul" data-a="lihat" aria-expanded="false"><span class="pb-asal">${esc(T(s.tes_id).nama)}, nomor ${s.nomor}, versi ${v.versi}</span><span class="pb-tanya">${teks(potong(v.soal))}</span><span class="small muted">${App.fmtTgl(v.diganti)}. ${esc(v.sebab)}. ${ganti.length ? "Beda dengan sekarang: " + ganti.join(", ") + "." : "Isinya sama dengan sekarang."}</span></button></li>`; }).join(""));
        l.forEach((v) => ($(`#pbSoal [data-v="${v.id}"]`)._v = v)); $("#pbLagi").hidden = l.length < PER || dari >= count; $("#pbInfo").textContent = dari ? `${dari} dari ${count} perubahan, terbaru di atas.` : "Belum ada perubahan.";
      } catch (e) { if (g === giliran) $("#pbInfo").textContent = galat(e); }
    };
    pasangSaring($(".pb-saring", isi), () => muat()); $("#pbLagi").onclick = () => muat(true);
    $("#pbSoal").onclick = async (e) => { const b = e.target.closest("button[data-a]"); if (!b) return; const li = b.closest(".pb-soal"), v = li._v, s = v.kini;
      if (b.dataset.a === "lihat") { const ada = $(".pb-rinci", li); b.setAttribute("aria-expanded", !ada); if (ada) return ada.remove(); li.insertAdjacentHTML("beforeend", `<div class="pb-rinci"><div class="pb-banding">${isiSoal({ ...v, tes_id: s.tes_id, gambar: v.gambar_ubah ? v.gambar : s.gambar }, `Versi ${v.versi}`)}${isiSoal(s, "Sekarang")}</div>${objektif(s.tes_id) ? `<div class="pb-aksi"><button type="button" class="btn btn-ghost btn-sm" data-a="pulihkan">Pulihkan versi ${v.versi}</button></div>` : ""}</div>`); return; }
      if (!confirm("Pulihkan versi ini? Isi sekarang tetap tersimpan di riwayat.")) return; b.disabled = true;
      try { const n = await kirim(s, "pulihkan", { arsip: v.id }); App.toast(PESAN.pulihkan); terima(null, n); muat(); } catch (x) { b.disabled = false; App.toast(galat(x)); } };
    muat();
  }

  // ---------- ringkasan ----------
  async function ringkasan() {
    const isi = $("#pbIsi"); isi.innerHTML = '<div class="loading">Memuat…</div>'; let tanpa = [];
    try { tanpa = await ambil(tabel("id,tes_id").eq("pembahasan", "")); } catch (e) { isi.innerHTML = `<div class="alert alert-warn">${esc(galat(e))}</div>`; return; } if (bagian !== "ringkas") return;
    const o = data.filter((s) => objektif(s.tes_id)), h = (l, f) => l.filter(f).length, tb = tanpa.filter((s) => objektif(s.tes_id));
    const kolom = (l, id) => [l.length, h(l, (s) => s.status === "VERIFIED" && !perlu(s)), h(l, (s) => s.status === "REVISED_VERIFIED" && !perlu(s)), h(l, perlu), h(l, (s) => !s.aktif || s.kunci == null), h(tb, (s) => !id || s.tes_id === id)];
    const per = tes.filter((t) => ["pilihan", "isian"].includes(t.jenis)).map((t) => [t, kolom(o.filter((s) => s.tes_id === t.id), t.id)]), total = kolom(o), mas = MASALAH.map((m) => [m, h(o, (s) => s.masalah === m), h(o, (s) => s.masalah === m && perlu(s))]).filter((x) => x[1]).sort((a, b) => b[1] - a[1]);
    isi.innerHTML = `<p>${total[1] + total[2]} dari ${total[0]} soal berkunci sudah terverifikasi${total[3] ? `, ${total[3]} masih perlu dicek` : ""}. ${data.length - o.length} soal gaya kerja dan gaya perilaku tidak punya jawaban benar atau salah, jadi tidak dihitung di sini.</p>
      <div class="tbl-wrap"><table class="pb-tabel"><thead><tr><th>Subtes</th><th>Soal</th><th>Kunci tetap</th><th>Direvisi</th><th>Perlu dicek</th><th>Tidak tampil</th><th>Tanpa pembahasan</th></tr></thead><tbody>${per.map(([t, k]) => `<tr><td>${esc(t.nama)}</td>${k.map((n) => `<td>${n || "–"}</td>`).join("")}</tr>`).join("")}</tbody><tfoot><tr><th>Jumlah</th>${total.map((n) => `<th>${n || "–"}</th>`).join("")}</tr></tfoot></table></div>
      ${mas.length ? `<h3>Jenis masalah yang ditemukan</h3><div class="tbl-wrap"><table class="pb-tabel"><thead><tr><th>Jenis masalah</th><th>Ditemukan</th><th>Belum selesai</th></tr></thead><tbody>${mas.map(([m, a, b]) => `<tr><td>${m}</td><td>${a}</td><td>${b || "–"}</td></tr>`).join("")}</tbody></table></div>` : ""}`;
  }
  return { buka, perlu: (s, t) => ["pilihan", "isian"].includes(t.jenis) && (s.cek || s.kunci == null || !s.status || PERLU.includes(s.status)) };
})();
