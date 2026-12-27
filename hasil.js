// Halaman setelah ujian: Hasil, Pembahasan, Analisis, Materi, Latihan.
// Hanya membaca hasil final yang sudah dikirim server (RPC hasil). Tidak menilai ulang dan tidak menulis ke tabel ujian.
// Bila berkas ini gagal, hasil.html kembali memakai tampilan lama.
(() => {
  "use strict";
  const HURUF = ["A", "B", "C", "D", "E"];
  const esc = App.esc, I = App.ico;
  const ST = { penuh: "Poin penuh", sebagian: "Poin sebagian", salah: "Salah", kosong: "Kosong", tanpa: "Belum ada kunci" };

  // ---------- data tiap soal (nomor mengikuti urutan peserta) ----------
  function nilaiSoal(q, h) {
    if (q.bobot && Object.keys(q.bobot).length) {
      const maks = Math.max(...Object.values(q.bobot).map(Number)), poin = q.jawab ? Number(q.bobot[q.jawab]) || 0 : 0;
      return { maks, poin, st: !q.jawab ? "kosong" : poin >= maks ? "penuh" : poin > 0 ? "sebagian" : "salah", berbobot: true };
    }
    const maks = Number(h.nilai_benar) || 0;
    if (!q.kunci) return { maks: 0, poin: 0, st: "tanpa", berbobot: false };
    const ok = q.jawab === q.kunci;
    return { maks, poin: !q.jawab ? 0 : ok ? maks : Number(h.nilai_salah) || 0, st: !q.jawab ? "kosong" : ok ? "penuh" : "salah", berbobot: false };
  }
  const siapkanSoal = (h) => (Array.isArray(h.soal) ? h.soal : []).map((q, i) => ({ ...q, no: i + 1, ...nilaiSoal(q, h) }));

  // ---------- analisis per topik ----------
  // Persentase poin = poin yang diperoleh / poin maksimum. Urutan: yang cukup terukur dan paling rendah lebih dulu,
  // lalu yang baru dijawab 1–2 soal, lalu yang seluruhnya kosong, lalu yang sudah penuh.
  const MIN_TERUKUR = 3;
  function analisis(h, soal, subtes) {
    if (!Array.isArray(h.topik)) throw new Error("data topik tidak terbaca");
    const urutS = (s) => { const i = subtes.indexOf(s); return i < 0 ? 99 : i; };
    const penalti = Number(h.nilai_salah) < 0;
    const topik = h.topik.map((t, idx) => {
      const milik = soal.filter((q) => q.subtes === t.subtes && q.topik === t.topik);
      const jumlah = Number(t.jumlah) || 0, maks = Number(t.maks), poin = Number(t.poin), benar = Number(t.benar) || 0;
      const berbobot = milik.length ? milik.some((q) => q.berbobot) : t.subtes === "TKP" || (benar === 0 && poin > 0);
      const kosong = milik.length ? milik.filter((q) => q.st === "kosong").length : null, dijawab = kosong == null ? null : milik.length - kosong;
      // nilai minus untuk jawaban salah tidak bisa dijadikan persen poin: pakai jumlah soal benar dari server
      const pakaiSoal = penalti && !berbobot;
      const sah = pakaiSoal ? jumlah > 0 : Number.isFinite(maks) && maks > 0 && Number.isFinite(poin);
      const pct = !sah ? null : Math.max(0, Math.min(100, Math.round(100 * (pakaiSoal ? benar / jumlah : poin / maks))));
      const n = dijawab == null ? jumlah : dijawab;
      const kel = pct == null ? "kurang" : dijawab === 0 ? "kosong" : pct >= 100 ? "penuh" : n < MIN_TERUKUR ? "awal" : "utama";
      return { id: t.subtes + "|" + t.topik, subtes: t.subtes, topik: t.topik, jumlah, maks, poin, benar, kosong, dijawab, pct, kel, pakaiSoal, idx,
        tinjau: milik.filter((q) => ["salah", "sebagian", "kosong"].includes(q.st)).map((q) => q.no) };
    });
    const URUT = { utama: 0, awal: 1, kosong: 2, kurang: 3, penuh: 4 };
    topik.sort((a, b) => URUT[a.kel] - URUT[b.kel] || (a.pct ?? 0) - (b.pct ?? 0) || urutS(a.subtes) - urutS(b.subtes) || a.idx - b.idx);
    const terpetakan = topik.reduce((a, t) => a + t.jumlah, 0), total = Number(h.jumlah_soal) || soal.length;
    return { topik, tanpaTopik: Math.max(0, total - terpetakan), semuaKosong: topik.length > 0 && topik.every((t) => t.kel === "kosong"), fokus: topik.length && topik.every((t) => t.kel === "kosong") ? null : topik.find((t) => t.kel === "utama") || topik.find((t) => t.kel === "awal") || topik.find((t) => t.kel === "kosong") || null };
  }
  const nilaiTopik = (t) => t.pct == null ? "Data belum cukup" : t.pakaiSoal ? `${t.benar} dari ${t.jumlah} soal benar` : `${t.poin} dari ${t.maks} poin`;
  function penjelasan(t) {
    const n = t.tinjau.length;
    if (t.kel === "kosong") return `${t.jumlah === 1 ? "Soal ini belum dijawab" : `Semua ${t.jumlah} soal topik ini kosong`}, jadi kemampuanmu belum bisa diukur. Baca materinya, lalu coba latihan singkat.`;
    if (t.kel === "kurang") return "Nilai maksimum topik ini belum tersedia, jadi persentasenya tidak dihitung.";
    if (t.kel === "penuh") return `${t.jumlah === 1 ? "Soal ini" : `Semua ${t.jumlah} soal`} mendapat poin penuh. Lanjutkan dengan soal yang lebih sulit.`;
    const dasar = t.pakaiSoal ? `Kamu menjawab benar ${t.benar} dari ${t.jumlah} soal.` : `Kamu memperoleh ${t.poin} dari ${t.maks} poin pada ${t.jumlah} soal.`;
    return dasar + (n ? ` Tinjau ${n} soal yang belum mendapat poin penuh.` : "") + (t.kel === "awal" ? ` Baru ${t.dijawab ?? t.jumlah} soal yang dijawab, jadi ini indikasi awal.` : "");
  }
  const LABEL = { awal: "Indikasi awal", kosong: "Belum terukur", kurang: "Data belum cukup", penuh: "Poin penuh" };

  // ---------- halaman ----------
  function tampil({ h, box, prog, attempt }) {
    const T = window.TAMPILAN || {}, PG = App.PROGRAM[prog], sk = h.skor || {}, rinci = sk.rinci || {}, maks = h.maks || {}, pg = h.pg_rinci || {};
    const subtes = App.urutSubtes(Object.keys(maks).length ? Object.keys(maks) : Object.keys(rinci));
    const totalMaks = subtes.reduce((a, k) => a + (Number(maks[k]) || 0), 0);
    const tipe = h.tipe || (h.jenis === "MINI" ? "MINI" : "FULL"), judul = App.namaTO(h.judul);
    const buka = !!h.pembahasan_dibuka && Array.isArray(h.soal), soal = buka ? siapkanSoal(h) : [];
    const durasi = h.mulai && h.selesai ? Math.round((new Date(h.selesai) - new Date(h.mulai)) / 1000) : null;
    const jmlSoal = Number(h.jumlah_soal) || soal.length;
    const berbobot = soal.some((q) => q.berbobot) || rinci.TKP != null;
    const kosong = sk.kosong, dijawab = jmlSoal && kosong != null ? jmlSoal - kosong : null;
    const hit = (st) => soal.filter((q) => q.st === st).length;
    let an = null; const kosongSemua = jmlSoal > 0 && kosong === jmlSoal || soal.length > 0 && soal.every((q) => q.st === "kosong");
    if (T.analisis) try { an = analisis(h, soal, subtes); } catch (e) { console.warn("Analisis dilewati:", e.message); }
    // kunci yang dikoreksi setelah ujian bisa membuat rincian berbeda dari skor resmi: jangan diam-diam
    const beda = buka && soal.length && soal.every((q) => q.st !== "tanpa") && soal.reduce((a, q) => a + q.poin, 0) !== Number(sk.total);

    const u0 = new URLSearchParams(location.search), ADA = ["hasil", "pembahasan", ...(T.analisis ? ["analisis", "materi"] : []), ...(T.latihan ? ["latihan"] : [])];
    const NAMA = { hasil: "Hasil", pembahasan: "Pembahasan", analisis: "Analisis", materi: "Materi", latihan: "Latihan" };
    const FILTER = [["", "Semua"], ["belum", "Belum poin penuh"], ["penuh", "Poin penuh"], ["sebagian", "Poin sebagian"], ["salah", "Salah"], ["kosong", "Kosong"], ["ragu", "Ragu-ragu"], ["tersimpan", "Tersimpan"]];
    // keadaan halaman disimpan di alamat, supaya tombol Kembali dari Materi membuka nomor dan filter yang sama
    const S = { bagian: "hasil", no: 1, f: "", topik: "", daftar: false };
    function bacaAlamat() {
      const u = new URLSearchParams(location.search), l = u.get("lihat") || "";
      S.bagian = l === "salah" ? "pembahasan" : ADA.includes(l) ? l : "hasil";
      S.f = l === "salah" ? "belum" : FILTER.some(([k]) => k === u.get("f")) ? u.get("f") || "" : "";
      S.no = Math.min(Math.max(1, parseInt(u.get("no"), 10) || 1), Math.max(1, soal.length));
      S.topik = u.get("topik") || ""; S.daftar = u.get("mode") === "daftar";
      // tautan lama "lihat=salah" membuka soal pertama yang belum penuh
      if (!u.get("no") && soal.length) { const l2 = cocok(); if (l2.length) S.no = l2[0].no; }
    }
    function tulisAlamat(baru) {
      const u = new URL(location.href), set = (k, v) => (v ? u.searchParams.set(k, v) : u.searchParams.delete(k));
      set("lihat", S.bagian === "hasil" ? "" : S.bagian);
      set("no", S.bagian === "pembahasan" ? String(S.no) : ""); set("f", S.bagian === "pembahasan" ? S.f : "");
      set("topik", ["pembahasan", "materi", "latihan"].includes(S.bagian) ? S.topik : ""); set("mode", S.bagian === "pembahasan" && S.daftar ? "daftar" : "");
      if (u.href !== location.href) history[baru ? "pushState" : "replaceState"](null, "", u);
    }
    const cocokF = (q, f) => !f || (f === "belum" ? ["salah", "sebagian", "kosong"].includes(q.st) : f === "ragu" ? !!q.ragu : f === "tersimpan" ? !!q.tersimpan : q.st === f);
    const cocokT = (q) => !S.topik || q.subtes + "|" + (q.topik || "") === S.topik || q.subtes === S.topik;
    const cocok = () => soal.filter((q) => cocokF(q, S.f) && cocokT(q));

    // ----- kerangka -----
    box.innerHTML = `<a class="hb-balik" href="dashboard.html?program=${prog}&v=riwayat">‹ Riwayat</a>
      <header class="hb-kepala"><h1>${esc(judul)}</h1>
        <ul class="hb-meta"><li>${esc(PG.nama)}</li><li>${tipe === "MINI" ? "Mini Try Out" : "Try Out Lengkap"}</li><li>Selesai ${App.fmtTgl(h.selesai)}</li></ul></header>
      <nav class="hb-tab" aria-label="Bagian hasil">${ADA.map((k) => `<a href="#" data-ke="${k}"${k === "materi" ? ' aria-label="Materi terkait"' : ""}>${NAMA[k]}</a>`).join("")}</nav>
      <div id="hbIsi" tabindex="-1"></div><div id="ulasanKotak"></div>`;
    const isi = document.getElementById("hbIsi");

    // ----- 1. Hasil -----
    const bubble = (q, aktif) => `<button type="button" class="bl bl-${q.st}${q.ragu ? " bl-ragu" : ""}" data-no="${q.no}"${aktif ? ' aria-current="true"' : ""} aria-label="Nomor ${q.no}, ${ST[q.st].toLowerCase()}${q.ragu ? ", ragu-ragu" : ""}">${q.no}</button>`;
    const rapatkan = (l) => l.length > 6 ? l.slice(0, 6).join(", ") + ` dan ${l.length - 6} lainnya` : l.length > 1 ? l.slice(0, -1).join(", ") + " dan " + l[l.length - 1] : String(l[0] ?? "");
    function kartuFokus() {
      const f = an && an.fokus;
      if (kosongSemua) return `<aside class="hb-fokus" aria-labelledby="fkJ"><p class="hb-tanda">Belum terukur</p><h2 id="fkJ">Kemampuanmu belum dapat diukur</h2>
          <p>Kamu belum menjawab soal pada simulasi ini. Coba latihan singkat agar kami bisa memberikan rekomendasi yang lebih akurat.</p>
          <div class="hb-aksi" id="fkKosong"><a class="btn btn-primary" href="dashboard.html?program=${prog}&v=tryout&tipe=MINI">Jelajahi Mini Try Out</a></div></aside>`;
      if (!f) {
        const n = soal.filter((q) => cocokF(q, "belum")).length, sempurna = an && an.topik.length && an.topik.every((t) => t.kel === "penuh");
        return `<aside class="hb-fokus" aria-labelledby="fkJ"><p class="hb-tanda">${sempurna ? "Pengayaan" : "Langkah berikutnya"}</p>
          <h2 id="fkJ">${sempurna ? "Semua topik mendapat poin penuh" : n ? `Tinjau ${n} soal yang belum poin penuh` : "Lanjutkan latihanmu"}</h2>
          <p>${sempurna ? "Pertahankan dengan paket yang lebih sulit atau topik yang belum pernah kamu coba." : n ? "Baca pembahasannya satu per satu, lalu simpan soal yang ingin kamu ulang." : "Pilih Try Out berikutnya dari katalog."}</p>
          <div class="hb-aksi">${n && buka ? `<button type="button" class="btn btn-primary" data-buka-f="belum">Tinjau soalnya</button>` : `<a class="btn btn-primary" href="dashboard.html?program=${prog}&v=tryout">Pilih Try Out berikutnya</a>`}</div></aside>`;
      }
      const kurang = pg[f.subtes] != null && (rinci[f.subtes] || 0) < pg[f.subtes] ? ` Nilai ${esc(f.subtes)} masih kurang ${pg[f.subtes] - (rinci[f.subtes] || 0)} poin dari nilai minimal.` : "";
      return `<aside class="hb-fokus" aria-labelledby="fkJ"><p class="hb-tanda">Fokus berikutnya${f.kel !== "utama" ? `, ${LABEL[f.kel].toLowerCase()}` : ""}</p>
        <h2 id="fkJ">${esc(f.topik)}</h2><p class="hb-angka"><b>${nilaiTopik(f)}</b><span>${esc(f.subtes)}</span></p>
        <p>${f.kel === "kosong" ? penjelasan(f) : buka && f.tinjau.length ? `Periksa kembali soal ${rapatkan(f.tinjau)}.${kurang}` : penjelasan(f) + kurang}</p>
        <div class="hb-aksi"><button type="button" class="btn btn-primary" data-ke="analisis">Analisis hasil</button>
          ${buka && f.tinjau.length ? `<button type="button" class="btn btn-ghost" data-buka-t="${esc(f.id)}">Buka soalnya</button>` : `<button type="button" class="btn btn-ghost" data-materi="${esc(f.id)}">Baca materi</button>`}</div></aside>`;
    }
    function barisKat(k) {
      const v = Number(rinci[k]) || 0, m = Number(maks[k]) || 0, ada = pg[k] != null, ok = ada && v >= pg[k], p = (x) => m > 0 ? Math.max(0, Math.min(100, 100 * x / m)) : 0;
      return `<li><div class="hb-kb"><span>${esc(k)}</span><span><b>${v}</b>${m ? ` / ${m}` : ""}</span></div>
        <div class="hb-bar" aria-hidden="true"><i style="width:${p(v)}%"></i>${ada && m ? `<u style="left:${p(pg[k])}%"></u>` : ""}</div>
        ${ada ? `<p class="${ok ? "" : "kur"}">${ok ? `${I("check")}Memenuhi nilai minimal ${pg[k]}` : `${I("flag")}Kurang ${pg[k] - v} dari nilai minimal ${pg[k]}`}</p>` : ""}</li>`;
    }
    function lembar() {
      if (!soal.length) return "";
      const grup = App.urutSubtes([...new Set(soal.map((q) => q.subtes))]);
      const L = [["penuh", "Poin penuh"], ["sebagian", "Poin sebagian"], ["salah", "Salah"], ["kosong", "Kosong"], ["tanpa", "Belum ada kunci"]].filter(([k]) => hit(k) || (k !== "tanpa" && (k !== "sebagian" || berbobot)));
      return `<section class="hb-lembar" aria-labelledby="ljJ"><div class="hb-lk"><h2 id="ljJ">Lembar jawabanmu</h2><p>Pilih nomor untuk membuka pembahasannya.</p></div>
        <div class="hb-legenda">${L.map(([k, l]) => `<button type="button" data-buka-f="${k}"${hit(k) && k !== "tanpa" ? "" : " disabled"}><i class="bl bl-${k}" aria-hidden="true"></i><b>${hit(k)}</b> ${l}</button>`).join("")}${adaRagu() ? `<button type="button" data-buka-f="ragu"><i class="bl bl-kosong bl-ragu" aria-hidden="true"></i><b>${soal.filter((q) => q.ragu).length}</b> Ragu-ragu</button>` : ""}</div>
        <div class="hb-grup">${grup.map((g) => `<div role="group" aria-label="${esc(g)}"><h3>${esc(g)}</h3><div class="hb-no">${soal.filter((q) => q.subtes === g).map((q) => bubble(q)).join("")}</div></div>`).join("")}</div>
        ${sk.benar != null && sk.benar + sk.salah > 0 ? `<p class="hb-kecil">Ketepatan ${Math.round(100 * sk.benar / (sk.benar + sk.salah))}% dari soal berkunci yang dijawab (${sk.benar} benar, ${sk.salah} salah).${berbobot ? " Soal berbobot tidak termasuk, karena setiap pilihannya bernilai." : ""}</p>` : ""}</section>`;
    }
    function hHasil() {
      const lulus = sk.lulus === true ? `<p class="hb-status ok">${I("check")}Memenuhi nilai minimal</p>` : sk.lulus === false ? `<p class="hb-status kur">${I("flag")}Belum memenuhi nilai minimal</p>` : "";
      const rank = h.status === "diarsipkan" ? `<div class="alert alert-warn">Hasil ini sudah di-reset admin dan tidak masuk ranking.</div>`
        : h.ranking ? `<div class="hb-rank"><div><b>Peringkat ${h.ranking.rnk}</b><span>dari ${h.ranking.dari} peserta paket yang sama. Bukan peringkat resmi pemerintah.</span></div><a class="btn btn-ghost" href="ranking.html?t=${h.tryout_id}">Lihat ranking</a></div>`
        : h.ranking_dibuka ? `<div class="hb-rank"><div><b>Ranking paket ini</b><span>Hanya membandingkan peserta paket yang sama.</span></div><a class="btn btn-ghost" href="ranking.html?t=${h.tryout_id}">Lihat ranking</a></div>`
        : `<div class="hb-rank"><div><b>Ranking belum dibuka</b><span>${h.mode_ranking === "setelah_tutup" && h.selesai_tryout ? "Dibuka setelah Try Out ditutup, " + App.fmtTgl(h.selesai_tryout) : h.pengumuman ? "Dibuka " + App.fmtTgl(h.pengumuman) : "Jadwalnya menyusul"}.</span></div></div>`;
      return `${h.nilai_ulang ? `<div class="alert alert-info"><b>Skor dinilai ulang ${App.fmtTgl(h.nilai_ulang.waktu)}: ${h.nilai_ulang.total_lama} → ${h.nilai_ulang.total_baru}.</b> ${esc(h.nilai_ulang.alasan || "")} Ranking ikut menyesuaikan.</div>` : ""}
        <div class="hb-atas"><section class="hb-skor" aria-label="Skor"><div class="hb-total"><p>Total skor</p><div><strong>${sk.total ?? "–"}</strong>${totalMaks ? `<span>dari ${totalMaks}</span>` : ""}</div>${lulus}
          <dl>${dijawab != null ? `<div><dt>Dijawab</dt><dd>${dijawab} dari ${jmlSoal}</dd></div>` : ""}${kosong != null ? `<div><dt>Kosong</dt><dd>${kosong}</dd></div>` : ""}${durasi > 0 ? `<div><dt>Durasi</dt><dd>${App.fmtDurasi(durasi)}</dd></div>` : ""}</dl>${buka ? `<button type="button" class="btn hb-emas" data-buka-f="">Lihat pembahasan</button>` : ""}</div>
          <ul class="hb-kat">${subtes.map(barisKat).join("")}${h.pg_total != null ? `<li class="hb-pgt">Nilai minimal total ${h.pg_total}</li>` : ""}</ul></section>
        ${kartuFokus()}</div>
        ${buka ? "" : tundaan()}
        ${!buka && sk.benar != null ? `<p class="hb-kecil">${sk.benar} benar, ${sk.salah} salah, ${sk.kosong} kosong.${berbobot ? " Benar dan salah tidak termasuk TKP, karena setiap pilihannya bernilai." : ""}</p>` : ""}
        ${lembar()}${rank}`;
    }
    const tundaan = () => `<div class="hb-tunda" role="status">${I("clock")}<div><b>Pembahasan belum dibuka</b><p>Pembahasan dibuka setelah periode Try Out ditutup${h.selesai_tryout ? ` (${App.fmtTgl(h.selesai_tryout)})` : ""}, supaya adil untuk peserta lain. Kembali ke halaman ini setelah itu.</p></div></div>`;

    // ----- 2. Pembahasan -----
    function kartuSoal(q) {
      // huruf yang dilihat peserta saat ujian (opsi bisa diacak); kunci dan jawaban disimpan dengan huruf asli
      const opsi = q.opsi || {}, urut = (Array.isArray(q.urutan_opsi) && q.urutan_opsi.length ? q.urutan_opsi : HURUF).filter((k) => opsi[k]);
      const label = (k) => HURUF[urut.indexOf(k)] || k, diacak = urut.some((k, x) => HURUF[x] !== k);
      const kunci = q.berbobot ? urut.filter((k) => Number(q.bobot[k]) === q.maks) : q.kunci ? [q.kunci] : [];
      const daftar = urut.map((k) => {
        const pilih = k === q.jawab, tepat = kunci.includes(k);
        return `<li class="${tepat ? "tepat" : pilih ? (q.berbobot && q.st !== "salah" ? "sebagian" : "salah") : ""}"><b>${label(k)}</b><div>${App.mt(opsi[k])}
          ${pilih || tepat ? `<p>${[pilih ? "Jawabanmu" : "", tepat ? (q.berbobot ? "Poin tertinggi" : "Jawaban benar") : ""].filter(Boolean).join(", ")}</p>` : ""}${diacak && label(k) !== k ? `<small>Huruf asli ${k}</small>` : ""}</div>${q.berbobot ? `<span class="hb-bobot">${Number(q.bobot[k]) || 0} poin</span>` : ""}</li>`;
      }).join("");
      const status = q.st === "tanpa" ? ST.tanpa : q.st === "kosong" ? `Kosong, 0 dari ${q.maks} poin` : `${ST[q.st]}, ${q.poin} dari ${q.maks} poin`;
      return `<article class="hb-soal" data-i="${q.no}" data-q="${esc(q.id || "")}" aria-labelledby="rv${q.no}">
        <div class="hb-sk"><h2 id="rv${q.no}" tabindex="-1">Nomor ${q.no}</h2><span class="hb-st st-${q.st}"><i class="bl bl-${q.st}" aria-hidden="true"></i>${status}</span></div>
        <p class="hb-tp">${esc(q.subtes)}${q.topik ? `, ${esc(q.topik)}` : ""}${q.ragu ? `<span>${I("flag")}Ditandai ragu-ragu</span>` : ""}</p>
        ${q.gambar ? `<img src="${esc(q.gambar)}" alt="Gambar soal nomor ${q.no}" class="rev-img">` : ""}
        <div class="rsoal">${App.mt(App.teksSoal(q.soal))}</div><ol class="hb-opsi">${daftar}</ol>
        ${!q.jawab ? `<p class="hb-kecil">Kamu tidak menjawab soal ini.</p>` : ""}
        ${q.pembahasan ? `<div class="hb-pemb"><h3>Pembahasan</h3>${diacak ? `<p class="hb-kecil">Pilihan di ujianmu diacak. Huruf di pembahasan mengikuti huruf asli.</p>` : ""}<div class="isi">${App.mt(q.pembahasan)}</div></div>` : `<p class="hb-kecil">Pembahasan tertulis untuk soal ini belum tersedia.</p>`}
        ${q.koreksi ? `<p class="koreksi-info"><b>Soal ini dikoreksi ${App.fmtTgl(q.koreksi.waktu)}.</b> ${q.koreksi.alasan ? esc(q.koreksi.alasan) : ""}${q.koreksi.pengaruh_skor ? (h.nilai_ulang_tryout && new Date(h.nilai_ulang_tryout) >= new Date(q.koreksi.waktu) ? " Skor sudah dihitung ulang dengan kunci baru." : " Skor Try Out ini belum dihitung ulang.") : ""}</p>` : ""}
        ${q.id ? `<div class="hb-alat"><button type="button" class="btn btn-ghost btn-sm" data-simpan="${esc(q.id)}" aria-pressed="${!!q.tersimpan}">${q.tersimpan ? "★ Tersimpan" : "☆ Simpan soal"}</button>
          ${T.analisis && q.topik ? `<button type="button" class="btn btn-ghost btn-sm" data-materi="${esc(q.subtes + "|" + q.topik)}">Baca materi</button>` : ""}<button type="button" class="btn btn-ghost btn-sm" data-lapor="${esc(q.id)}" data-no-lapor="${q.no}">Laporkan soal</button></div>
          <p class="rev-lapor${q.laporan ? "" : " hidden"}">${q.laporan ? `Laporanmu: <b>${{ baru: "terkirim, menunggu admin", ditinjau: "sedang ditinjau admin", selesai: "selesai" }[q.laporan.status] || esc(q.laporan.status)}</b>${q.laporan.tanggapan ? ". Tanggapan admin: " + esc(q.laporan.tanggapan) : ""}` : ""}</p>` : ""}</article>`;
    }
    const adaRagu = () => soal.some((q) => q.ragu);
    function hPembahasan() {
      if (!buka) return tundaan();
      const l = cocok(); if (l.length && !l.some((q) => q.no === S.no)) S.no = l[0].no;
      const i = l.findIndex((q) => q.no === S.no), q = l[i];
      const chip = FILTER.filter(([k]) => (k !== "ragu" || adaRagu()) && (k !== "sebagian" || berbobot)).map(([k, t]) => { const n = soal.filter((x) => cocokF(x, k) && cocokT(x)).length;
        return `<button type="button" data-f="${k}" aria-pressed="${k === S.f}">${t} <span>${n}</span></button>`; }).join("");
      const kat = App.urutSubtes([...new Set(soal.map((x) => x.subtes))]);
      const pilih = `<label class="hb-pilih"><span class="sr-only">Kategori atau topik</span><select id="hbTopik"><option value="">Semua kategori</option>${kat.map((k) => { const tp = [...new Set(soal.filter((x) => x.subtes === k && x.topik).map((x) => x.topik))];
        return `<optgroup label="${esc(k)}"><option value="${esc(k)}">Semua ${esc(k)}</option>${tp.map((t) => `<option value="${esc(k + "|" + t)}">${esc(t)}</option>`).join("")}</optgroup>`; }).join("")}</select></label>`;
      const nav = (atas) => `<div class="hb-nav${atas ? " atas" : ""}"><button type="button" class="btn btn-ghost" data-geser="-1"${i > 0 ? "" : " disabled"}>Sebelumnya</button><span aria-live="${atas ? "off" : "polite"}">${i + 1} dari ${l.length}</span><button type="button" class="btn btn-primary" data-geser="1"${i < l.length - 1 ? "" : " disabled"}>Berikutnya</button></div>`;
      return `<div class="hb-saring"><div class="hb-chip" role="group" aria-label="Saring soal">${chip}</div><div class="hb-sr2">${pilih}<div class="hb-mode" role="group" aria-label="Cara menampilkan"><button type="button" data-mode="" aria-pressed="${!S.daftar}">Satu per satu</button><button type="button" data-mode="daftar" aria-pressed="${S.daftar}">Daftar</button></div></div></div>
        ${!l.length ? `<div class="hb-kosong"><b>Tidak ada soal pada saringan ini</b><p>Pilih saringan lain untuk melanjutkan.</p><button type="button" class="btn btn-ghost" data-reset>Tampilkan semua soal</button></div>`
          : S.daftar ? `<div class="hb-daftar tanpa-salin">${l.map(kartuSoal).join("")}</div>`
          : `<div class="hb-dua"><div class="tanpa-salin" id="hbSoal">${kartuSoal(q)}${nav()}</div>
            <details class="hb-sisi"${matchMedia("(min-width:1024px)").matches ? " open" : ""}><summary>Nomor soal</summary><div class="hb-no">${l.map((x) => bubble(x, x.no === S.no)).join("")}</div></details></div>`}`;
    }

    // ----- 3. Analisis -----
    const KL = "cb_lipat_" + attempt; let lipat = new Set(); try { lipat = new Set(JSON.parse(sessionStorage.getItem(KL) || "[]")); } catch (e) {}
    const catatLipat = () => isi.querySelectorAll("[data-lipat]").forEach((d) => (d.ontoggle = () => { lipat[d.open ? "add" : "delete"](d.dataset.lipat); try { sessionStorage.setItem(KL, JSON.stringify([...lipat])); } catch (e) {} }));
    // semua soal kosong dan tidak ada Mini Try Out yang terbuka: arahkan ke pembahasan
    const cekMini = () => { const el = document.getElementById("fkKosong"); if (el && buka) App.rpc("daftar_tryout").then((l) => { if (!(l || []).some((t) => (t.tipe || t.jenis) === "MINI" && t.punya_akses && !t.attempt_id && App.programDariKode(t.program || t.jenis) === prog)) { el.innerHTML = `<button type="button" class="btn btn-primary" data-ke="pembahasan">Lihat pembahasan</button>`; ikat(); } }).catch(() => {}); };
    function hAnalisis() {
      if (!an || !an.topik.length) return `<div class="hb-kosong"><b>${an ? "Topik belum dipetakan" : "Analisis belum bisa disiapkan"}</b><p>${an ? "Soal pada paket ini belum dikelompokkan per topik. " : ""}Hasil dan pembahasan tetap bisa dibuka.</p><button type="button" class="btn btn-ghost" data-ke="pembahasan">Buka pembahasan</button></div>`;
      const kel = [["utama", "Perlu ditinjau", "Urut dari persentase poin terendah."], ["awal", "Indikasi awal", "Baru satu atau dua soal yang dijawab. Coba latihan singkat untuk memastikan."], ["kosong", "Belum terukur", "Semua soalnya kosong, jadi belum bisa disebut kelemahan."], ["kurang", "Data belum cukup", ""], ["penuh", "Poin penuh", ""]];
      const baris = (t, utama) => `<li class="hb-topik${utama ? " utama" : ""}"><div class="hb-t1"><h3>${esc(t.topik)}</h3><span>${esc(t.subtes)}, ${t.jumlah} soal${t.dijawab != null ? `, ${t.dijawab} dijawab` : ""}</span></div>
        <div class="hb-t2"><b>${t.kel === "kosong" || t.pct == null ? "–" : t.pct + "%"}</b><span>${nilaiTopik(t)}</span><div class="hb-meter" aria-hidden="true"><i style="width:${t.kel === "kosong" ? 0 : t.pct || 0}%"></i></div></div>
        <div class="hb-t3"><p>${penjelasan(t)}</p>${t.tinjau.length ? `<div class="hb-no" role="group" aria-label="Soal yang perlu ditinjau">${t.tinjau.map((n) => bubble(soal[n - 1])).join("")}</div>` : ""}
          <div class="hb-aksi"><button type="button" class="btn ${utama ? "btn-primary" : "btn-ghost"} btn-sm" data-materi="${esc(t.id)}">Baca materi</button>${T.latihan ? `<button type="button" class="btn btn-ghost btn-sm" data-latih="${esc(t.id)}">Latihan</button>` : ""}</div></div></li>`;
      return `<div class="hb-pengantar"><h2>Analisis per topik</h2><p>${an.topik.some((t) => t.pakaiSoal) ? "Paket ini memakai nilai minus, jadi persentase dihitung dari jumlah soal benar." : "Persentase poin adalah poin yang kamu peroleh dibagi poin maksimum pada topik itu."} Ini petunjuk belajar dari satu sesi, bukan ukuran kemampuan tetap.</p>
        ${beda ? `<p class="alert alert-info">Beberapa kunci dikoreksi setelah ujianmu, jadi rincian di sini memakai kunci terbaru. Skor resmimu tetap ${sk.total}.</p>` : ""}</div>
        ${kel.map(([k, j, d]) => { const l = an.topik.filter((t) => t.kel === k); if (!l.length) return "";
          // daftar panjang: prioritas tampil dulu, sisanya bisa dibuka. Pilihan buka/tutup diingat saat kembali dari materi atau pembahasan.
          const n = an.topik.length <= 8 ? l.length : k === "utama" ? 5 : k === "awal" ? 3 : 0, ul = (x) => `<ul>${x.map((t) => baris(t, t === an.fokus)).join("")}</ul>`, sisa = l.slice(n);
          return `<section class="hb-kel"><div class="hb-kj"><h2>${j}</h2>${d ? `<p>${d}</p>` : ""}</div>${n ? ul(l.slice(0, n)) : ""}${sisa.length ? `<details class="hb-lipat" data-lipat="${k}"${lipat.has(k) ? " open" : ""}><summary>${n ? `${sisa.length} topik lainnya` : `${sisa.length} topik`}</summary>${ul(sisa)}</details>` : ""}</section>`; }).join("")}
        ${an.tanpaTopik ? `<p class="hb-kecil">Topik belum dipetakan: ${an.tanpaTopik} soal. Soal ini tidak ikut dihitung per topik, tetapi tetap ada di pembahasan.</p>` : ""}`;
    }

    // ----- 4 & 5. Materi dan Latihan: hanya membaca daftar yang memang boleh dilihat akun ini -----
    let muat = null;
    const dataLanjut = () => (muat = muat || Promise.all([App.rpc("daftar_materi", { p_program: PG.kode }), prog === "skb" ? App.taksonomi(PG.kode) : null, App.rpc("daftar_tryout").catch(() => [])])
      .then(([kat, TX, to]) => ({ kat: kat || [], TX, to: (to || []).filter((t) => (t.tipe || (t.jenis === "MINI" ? "MINI" : "FULL")) === "MINI" && App.programDariKode(t.program || t.jenis) === prog) })).catch((e) => { muat = null; throw e; }));
    const topikAktif = () => (an && (an.topik.find((t) => t.id === S.topik) || an.fokus || an.topik[0])) || null;
    // topik di taksonomi SKB: hanya bila namanya sama persis dan tunggal, atau paketnya memang satu topik
    function simpul(TX, t) {
      if (!TX) return null;
      const sama = (x) => String(x || "").trim().toLowerCase(), c = TX.pohon.filter((x) => sama(x.nama) === sama(t && t.topik));
      if (c.length === 1) return c[0].id;
      const s = TX.pohon.filter((x) => sama(x.nama) === sama(t && t.subtes)); if (s.length === 1) return s[0].id;
      return tipe === "MINI" && TX.ada(TX.paket[h.tryout_id]) ? TX.paket[h.tryout_id] : null;
    }
    const pilihTopik = (id) => an && an.topik.length > 1 ? `<label class="hb-pilih"><span>Topik</span><select id="${id}">${an.topik.map((t) => `<option value="${esc(t.id)}"${t === topikAktif() ? " selected" : ""}>${esc(t.topik)} (${esc(t.subtes)})</option>`).join("")}</select></label>` : "";
    const kepala = (j, d, id) => `<div class="hb-pengantar sisi"><div><h2>${j}</h2><p>${d}</p></div>${pilihTopik(id)}</div>`;
    const gagalMuat = (e) => `<div class="hb-kosong" role="alert"><b>Belum bisa dimuat</b><p>${esc(App.pesanError(e))} Hasil dan pembahasanmu tetap aman.</p><button type="button" class="btn btn-ghost" data-ulang>Coba lagi</button></div>`;

    function isiMateri({ kat, TX }) {
      const t = topikAktif(), LB = { artikel: "Artikel", pdf: "PDF", video: "Video" };
      const semua = kat.flatMap((c) => (c.materi || []).map((m) => ({ ...m, buka: c.terbuka || m.gratis, kat: c })));
      let cocokM = [], lain = [], tautan = `materi.html?program=${prog}`, catatan = "";
      if (TX) {
        const id = simpul(TX, t);
        if (id) { const r = TX.rumpun(id); cocokM = semua.filter((m) => TX.materi[m.id] === id || (id === r && TX.rumpun(TX.materi[m.id]) === r)); lain = semua.filter((m) => !cocokM.includes(m) && TX.rumpun(TX.materi[m.id]) === r); tautan += "&k=" + encodeURIComponent(id); catatan = TX.nama(id); }
      } else {
        const k = t ? t.subtes : "", dl = semua.filter((m) => App.topikMini({ judul: m.kat.nama, program: "SKD" }) === k), cari = String(t ? t.topik : "").toLowerCase();
        cocokM = cari ? dl.filter((m) => (m.judul + " " + (m.ringkasan || "")).toLowerCase().includes(cari)) : []; lain = dl.filter((m) => !cocokM.includes(m)); if (k) tautan += "&k=" + encodeURIComponent(k); catatan = k;
      }
      const kembali = "&dari=" + encodeURIComponent(attempt);
      let utama = true;   // hanya materi terbuka pertama yang memakai tombol utama
      const kartu = (m) => { const kls = utama && m.buka ? "btn-primary" : "btn-ghost"; if (m.buka) utama = false; return `<li class="hb-materi"><div><h3>${esc(m.judul)}</h3><p>${[LB[m.tipe], m.durasi_menit ? m.durasi_menit + " menit" : "", m.selesai ? "Sudah dipelajari" : ""].filter(Boolean).join(", ")}</p>${m.ringkasan ? `<p class="r">${esc(m.ringkasan)}</p>` : ""}
        ${m.buka ? "" : `<p class="k">${I("lock")}Terbuka untuk pemilik paket Full Akses ${esc(PG.nama)}</p>`}</div>${m.buka ? `<a class="btn ${kls} btn-sm" href="materi.html?program=${prog}&m=${encodeURIComponent(m.id)}${kembali}">Buka materi</a>` : `<a class="btn btn-ghost btn-sm" href="paket.html?program=${prog}">Lihat paket</a>`}</li>`; };
      const urut = (l) => l.slice().sort((a, b) => b.buka - a.buka);
      const adaBuka = [...cocokM, ...lain].some((m) => m.buka);
      return `${cocokM.length ? `<section class="hb-kel"><div class="hb-kj"><h2>${TX ? esc(catatan) : `Materi yang memuat “${esc(t.topik)}”`}</h2></div><ul>${urut(cocokM).map(kartu).join("")}</ul></section>` : ""}
        ${lain.length ? `<section class="hb-kel"><div class="hb-kj"><h2>Materi ${esc(TX ? "lain di rumpun ini" : catatan + (cocokM.length ? " lainnya" : ""))}</h2>${cocokM.length ? "" : `<p>Belum ada materi khusus untuk ${esc(t ? t.topik : "topik ini")}. Ini materi di kategori yang sama.</p>`}</div><ul>${urut(lain).slice(0, 6).map(kartu).join("")}</ul></section>` : ""}
        ${!cocokM.length && !lain.length ? `<div class="hb-kosong"><b>Materi topik ini belum tersedia</b><p>Kamu tetap bisa belajar dari pembahasan soalnya.</p><button type="button" class="btn btn-ghost" ${t && buka ? `data-buka-t="${esc(t.id)}"` : 'data-ke="pembahasan"'}>Kembali ke pembahasan</button></div>` : !adaBuka ? `<p class="hb-kecil">Belum ada materi di topik ini yang terbuka untuk akunmu. Pembahasan soalmu tetap bisa dibaca.</p>` : ""}
        <div class="hb-aksi hb-bawah"><a class="btn btn-ghost" href="${tautan}">Semua materi${catatan ? " " + esc(catatan) : ""}</a>${T.latihan ? `<button type="button" class="btn btn-ghost" data-latih="${t ? esc(t.id) : ""}">Latihan lanjutan</button>` : ""}</div>`;
    }
    function isiLatihan({ TX, to, kat }) {
      const t = topikAktif(), belum = soal.filter((q) => cocokF(q, "belum")), dt = t ? belum.filter((q) => q.subtes + "|" + q.topik === t.id) : [];
      const r = TX ? (simpul(TX, t) ? TX.rumpun(simpul(TX, t)) : null) : t ? t.subtes : null;
      const mini = r ? to.filter((x) => x.id !== h.tryout_id && (TX ? TX.rumpun(TX.paket[x.id]) === r : App.topikMini(x, kat) === r)) : [];
      const siap = mini.filter((x) => !x.attempt_id && x.punya_akses && (x.pakai_jadwal === false || (new Date(x.mulai) <= new Date() && (!x.selesai || new Date(x.selesai) > new Date())))).length, nm = r ? (TX ? TX.nama(r) : r) : "";
      const url = (x) => `latihan.html?a=${encodeURIComponent(attempt)}&mode=salah${x ? "&topik=" + encodeURIComponent(x) : ""}`;
      return `<ul class="hb-latih">
        ${dt.length ? `<li><div><h3>Ulangi ${dt.length} soal ${esc(t.topik)}</h3><p>Kerjakan lagi soal topik ini yang belum mendapat poin penuh. Pembahasan muncul setelah kamu menjawab.</p></div><a class="btn btn-primary" href="${esc(url(t.id))}">Mulai latihan ulang</a></li>` : ""}
        ${belum.length > dt.length ? `<li><div><h3>Ulangi semua ${belum.length} soal yang belum poin penuh</h3><p>Dari semua topik di Try Out ini.</p></div><a class="btn btn-ghost" href="${esc(url())}">Latihan ulang semua</a></li>` : ""}
        ${mini.length ? `<li><div><h3>Mini Try Out ${esc(nm)}</h3><p>${mini.length} paket lain${siap ? `, ${siap} siap dikerjakan` : ", belum ada yang siap untuk akunmu"}. Setiap paket hanya bisa dikerjakan satu kali dan nilainya tercatat di Riwayat. Ujian baru berjalan setelah kamu membaca instruksi dan menekan Mulai.</p></div><a class="btn btn-ghost" href="dashboard.html?program=${prog}&v=tryout&tipe=MINI&topik=${encodeURIComponent(r)}">Lihat Mini Try Out terkait</a></li>` : ""}
        <li><div><h3>Soal tersimpan</h3><p>Latih lagi soal yang pernah kamu simpan dari pembahasan.</p></div><a class="btn btn-ghost" href="latihan.html?mode=tersimpan">Buka soal tersimpan</a></li></ul>
        <p class="hb-kecil">Latihan ulang tidak mengubah skor, ranking, dan kesempatan ujianmu. Skor Try Out ini tetap ${sk.total}${totalMaks ? " dari " + totalMaks : ""}.</p>`;
    }
    let giliran = 0;
    async function lanjutan(jenis) {
      const g = ++giliran, t = topikAktif();
      const kep = jenis === "materi" ? kepala(t && !kosongSemua ? `Materi untuk ${esc(t.topik)}` : "Materi terkait", kosongSemua ? "Pilih topik yang ingin kamu baca." : "Baca ulang bagian ini, lalu kembali ke soal yang belum poin penuh.", "hbTm") : kepala("Latihan lanjutan", "Uji lagi pemahamanmu tanpa mengubah hasil Try Out.", "hbTm");
      isi.innerHTML = kep + `<div id="hbLanjut" aria-busy="true"><div class="loading">Memuat…</div></div>`; ikat();
      let html; try { const d = await dataLanjut(); html = jenis === "materi" ? isiMateri(d) : isiLatihan(d); } catch (e) { html = gagalMuat(e); }
      if (g !== giliran) return;
      const el = document.getElementById("hbLanjut"); el.innerHTML = html; el.removeAttribute("aria-busy"); ikat();
    }

    // ----- gambar bagian aktif -----
    function gambar() {
      giliran++;
      box.querySelectorAll(".hb-tab [data-ke]").forEach((a) => { const ini = a.dataset.ke === S.bagian; if (ini) a.setAttribute("aria-current", "page"); else a.removeAttribute("aria-current");
        const u = new URL(location.href); ["no", "f", "topik", "mode", "lihat"].forEach((k) => u.searchParams.delete(k)); if (a.dataset.ke !== "hasil") u.searchParams.set("lihat", a.dataset.ke); a.href = u.pathname.split("/").pop() + u.search;
        if (ini) a.parentElement.scrollLeft = Math.max(0, a.offsetLeft - 24); });
      document.getElementById("ulasanKotak").classList.toggle("hidden", S.bagian !== "hasil");
      if (S.bagian === "materi" || S.bagian === "latihan") return lanjutan(S.bagian);
      isi.innerHTML = S.bagian === "pembahasan" ? hPembahasan() : S.bagian === "analisis" ? hAnalisis() : hHasil();
      if (S.bagian === "pembahasan") App.rapikanGambar(isi, (el) => { const b = el.closest("article.hb-soal")?.querySelector("[data-lapor]"); if (b) App.laporSoal(b.dataset.lapor, "no. " + b.dataset.noLapor, "gambar"); });
      ikat(); catatLipat(); cekMini(); liveAmati();
    }
    function ke(bagian, ubah, fokus) { Object.assign(S, { bagian }, ubah || {}); tulisAlamat(true); gambar(); if (fokus !== false) { const y = box.querySelector(".hb-tab").getBoundingClientRect().top + scrollY - 76; if (scrollY > y) scrollTo({ top: y, behavior: "instant" }); isi.focus({ preventScroll: true }); } }
    function pindah(no) { S.no = no; tulisAlamat(false); gambar(); const j = document.getElementById("rv" + no); if (j) { const y = j.closest("article").getBoundingClientRect().top + scrollY - 84; if (scrollY > y || y - scrollY > innerHeight * 0.6) scrollTo({ top: y, behavior: "instant" }); j.focus({ preventScroll: true }); } }
    const geser = (d) => { const l = cocok(), i = l.findIndex((q) => q.no === S.no); if (l[i + d]) pindah(l[i + d].no); };

    function ikat() {
      const semua = (sel, fn) => box.querySelectorAll(sel).forEach((b) => fn(b));
      semua("[data-ke]", (b) => (b.onclick = (e) => { if (e.metaKey || e.ctrlKey || e.shiftKey) return; e.preventDefault(); ke(b.dataset.ke, b.closest(".hb-tab") ? { topik: "", f: S.bagian === "pembahasan" ? S.f : "" } : {}); }));
      semua("[data-buka-f]", (b) => (b.onclick = () => { S.topik = ""; S.f = b.dataset.bukaF; const l = cocok(); ke("pembahasan", { no: l[0] ? l[0].no : 1 }); }));
      semua("[data-buka-t]", (b) => (b.onclick = () => { S.topik = b.dataset.bukaT; S.f = "belum"; let l = cocok(); if (!l.length) { S.f = ""; l = cocok(); } ke("pembahasan", { no: l[0] ? l[0].no : 1 }); }));
      semua("button.bl[data-no]", (b) => (b.onclick = () => { if (S.bagian === "pembahasan") return pindah(+b.dataset.no); ke("pembahasan", { no: +b.dataset.no, f: "", topik: "", daftar: false }, false); pindah(+b.dataset.no); }));
      semua("[data-materi]", (b) => (b.onclick = () => ke("materi", { topik: b.dataset.materi })));
      semua("[data-latih]", (b) => (b.onclick = () => ke("latihan", { topik: b.dataset.latih })));
      semua("[data-f]", (b) => (b.onclick = () => { S.f = b.dataset.f; tulisAlamat(false); gambar(); isi.querySelector(`[data-f="${S.f}"]`).focus(); }));
      semua("[data-mode]", (b) => (b.onclick = () => { S.daftar = b.dataset.mode === "daftar"; tulisAlamat(false); gambar(); isi.querySelector(`[data-mode="${S.daftar ? "daftar" : ""}"]`).focus(); }));
      semua("[data-reset]", (b) => (b.onclick = () => { S.f = ""; S.topik = ""; tulisAlamat(false); gambar(); isi.focus({ preventScroll: true }); }));
      semua("[data-geser]", (b) => (b.onclick = () => geser(+b.dataset.geser)));
      semua("[data-ulang]", (b) => (b.onclick = () => gambar()));
      const st = document.getElementById("hbTopik"); if (st) { st.value = S.topik; if (st.selectedIndex < 0) st.value = ""; st.onchange = () => { S.topik = st.value; tulisAlamat(false); gambar(); document.getElementById("hbTopik").focus(); }; }
      const tm = document.getElementById("hbTm"); if (tm) tm.onchange = () => { S.topik = tm.value; tulisAlamat(false); gambar(); document.getElementById("hbTm").focus(); };
      semua("[data-simpan]", (b) => (b.onclick = async () => {
        const mau = b.getAttribute("aria-pressed") !== "true"; b.disabled = true;
        try {
          await App.rpc("simpan_soal", { p_attempt: attempt, p_question: b.dataset.simpan, p_simpan: mau });
          const q = soal.find((x) => x.id === b.dataset.simpan); if (q) q.tersimpan = mau;
          b.setAttribute("aria-pressed", String(mau)); b.textContent = mau ? "★ Tersimpan" : "☆ Simpan soal";
          const c = isi.querySelector('[data-f="tersimpan"] span'); if (c) c.textContent = soal.filter((x) => x.tersimpan && cocokT(x)).length;
          App.toast(mau ? "Soal disimpan. Buka lagi di Soal tersimpan." : "Soal dihapus dari Soal tersimpan.");
        } catch (e) { App.toast(App.pesanError(e)); } finally { b.disabled = false; }
      }));
      semua("[data-lapor]", (b) => (b.onclick = async () => {
        if (await App.laporSoal(b.dataset.lapor, "no. " + b.dataset.noLapor)) {
          const q = soal.find((x) => x.id === b.dataset.lapor); if (q) q.laporan = { status: "baru" };
          const p = b.closest("article").querySelector(".rev-lapor"); p.classList.remove("hidden"); p.innerHTML = "Laporanmu: <b>terkirim, menunggu admin</b>";
        }
      }));
    }
    // Live Activity: sinyal yang sama seperti sebelumnya (nomor pembahasan yang sedang tampil). Gagal = diabaikan.
    let liveNo = null, liveQ = null, liveMati = !buka, jeda = null, io = null;
    const kirim = () => { if (liveMati || document.hidden) return;
      App.rpc("live_jejak", { p_jenis: "pembahasan", p_ref: attempt, p_nomor: liveNo, p_soal: liveQ }).catch((e) => { liveMati = /PGRST202|could not find the function|TIDAK_DITEMUKAN|BELUM_DIBUKA/i.test(((e && e.message) || "") + " " + ((e && e.code) || "")); }); };
    function liveAmati() {
      if (io) io.disconnect(); clearTimeout(jeda);
      if (liveMati || S.bagian !== "pembahasan" || !("IntersectionObserver" in window)) return;
      io = new IntersectionObserver((es) => es.forEach((e) => { if (!e.isIntersecting) return; liveNo = +e.target.dataset.i; liveQ = e.target.dataset.q || null; clearTimeout(jeda); jeda = setTimeout(kirim, 3000); }), { rootMargin: "-45% 0px -45% 0px" });
      isi.querySelectorAll(".hb-soal").forEach((el) => io.observe(el));
    }

    bacaAlamat(); gambar();
    document.addEventListener("keydown", (e) => {
      if (S.bagian !== "pembahasan" || S.daftar || e.ctrlKey || e.metaKey || e.altKey || e.shiftKey || e.target.closest("input,textarea,select,.modal-bg,[role=dialog]")) return;
      if (e.key === "ArrowRight") geser(1); else if (e.key === "ArrowLeft") geser(-1);
    });
    addEventListener("popstate", () => { bacaAlamat(); gambar(); });
    if (h.status !== "diarsipkan") Ulasan.hasil({ attempt, judul: h.judul, program: prog === "skb" ? "SKB" : "SKD", tipe, selesai: h.selesai, kotak: document.getElementById("ulasanKotak"), diam: !!u0.get("lihat") });
    if (buka) {
      kirim(); setInterval(kirim, 60000);
      document.addEventListener("visibilitychange", () => { if (!document.hidden) kirim(); });
      // tanda ragu-ragu milik peserta sendiri (dibaca setelah hasil final). Gagal = saringan Ragu-ragu tidak ditampilkan.
      Promise.resolve(App.sb.from("attempts").select("ragu").eq("id", attempt).maybeSingle()).then(({ data }) => {
        const r = data && data.ragu; if (!Array.isArray(r) || !r.length) return;
        soal.forEach((q) => { q.ragu = r.includes(q.id); });
        if (adaRagu() && ["hasil", "pembahasan"].includes(S.bagian) && !document.querySelector(".modal-bg:not(.hidden)")) {
          const a = document.activeElement, dalam = isi.contains(a) && a !== isi;
          if (S.bagian === "hasil" || !dalam) { const y = scrollY; bacaAlamat(); gambar(); scrollTo({ top: y, behavior: "instant" }); }
        }
      }).catch(() => {});
    }
  }
  window.HasilBaru = { tampil, analisis, nilaiSoal, siapkanSoal };
})();
