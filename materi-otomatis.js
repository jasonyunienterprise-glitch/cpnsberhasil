// Perkiraan waktu baca + ringkasan singkat materi, dihitung di browser admin (Admin → Materi).
// Tanpa layanan luar: isi PDF tidak dikirim ke mana pun. Ringkasan disusun dari judul bagian materi;
// bila tidak ada judul bagian, dipakai satu kalimat inti. Admin tetap bisa mengubahnya sebelum disimpan.
(function () {
  "use strict";
  const KATA_PER_MENIT = 180;   // membaca untuk belajar, lebih pelan dari membaca santai
  const MAKS = 200;             // sama dengan batas kolom Ringkasan
  const rapi = (t) => String(t || "").replace(/[\u00ad\u200b]/g, "").replace(/\s+/g, " ").trim();
  const kunci = (t) => rapi(t).toLowerCase().replace(/[^a-z0-9 ]/g, "").trim();
  const jumlahKata = (t) => (rapi(t).match(/[A-Za-zÀ-ÿ0-9]+/g) || []).length;
  const menit = (kata) => Math.max(1, Math.round(kata / KATA_PER_MENIT));
  // judul bagian yang tidak menjelaskan isi
  const UMUM = /^(daftar (isi|pustaka|gambar|tabel)|pendahuluan|pengantar|kata pengantar|penutup|kesimpulan|rangkuman|ringkasan|referensi|sumber|tujuan( pembelajaran)?|latihan( soal)?|contoh( soal)?|soal( latihan)?|pembahasan|kunci jawaban|catatan( penting)?|tips|penting|materi|halaman|bab|bagian|cheat ?sheet|dasar hukum|definisi|pengertian|umum|lainnya)( \w)?$/i;
  const tanpaNomor = (t) => rapi(t)
    .replace(/^(bab|bagian|topik|modul|materi)\s+([ivxlc]+|\d+|[a-z])\b\s*[.:)–—-]*\s*/i, "")
    .replace(/^(\d+(\.\d+)*|[A-Z]|[IVXLC]+)\s*[.)]\s+/, "").replace(/[\s:.;,–—-]+$/, "");
  const wajar = (t) => { const h = jumlahKata(t); return t.length >= 4 && t.length <= 70 && h >= 1 && h <= 9 && /[a-z]{3}/i.test(t) && !/[?!]$/.test(t); };
  // JUDUL KAPITAL → Judul biasa; singkatan pendek (TWK, UUD) dibiarkan
  const normalHuruf = (t) => {
    const huruf = t.replace(/[^A-Za-z]/g, "");
    if (huruf.length < 6 || huruf !== huruf.toUpperCase()) return t;
    return t.split(" ").map((w, i) => (/^(TWK|TIU|TKP|SKD|SKB|CPNS|ASN|PNS|UUD|UU|NKRI|KUHP|KUHAP|PTUN|MK|MA|KY|DPR|DPD|MPR|BPK|HAM|RI|NRI|PP|HAN|HTN|PIH|PHI|AUPB|KUHPER|BW)$/.test(w.replace(/[^A-Z]/g, "")) || /\d/.test(w) ? w
      : i ? w.toLowerCase() : w[0] + w.slice(1).toLowerCase())).join(" ");
  };

  function dariJudulBagian(daftar, judul) {
    const jd = kunci(judul), ada = new Set(), hasil = [];
    for (const x of daftar) {
      const t = normalHuruf(tanpaNomor(x)), k = kunci(t);
      if (!k || ada.has(k) || !wajar(t) || UMUM.test(t) || k === jd || jd.includes(k)) continue;
      ada.add(k); hasil.push(t);
    }
    if (hasil.length < 2) return "";
    const susun = (l, sisa) => "Membahas " + (l.length < 2 ? l[0] : l.length === 2 && !sisa ? l.join(" dan ") : l.slice(0, sisa ? undefined : -1).join(", ") + (sisa ? ", dan lainnya" : ", dan " + l[l.length - 1])) + ".";
    let n = Math.min(hasil.length, 5);
    while (n > 1 && susun(hasil.slice(0, n), n < hasil.length).length > MAKS) n--;
    const s = susun(hasil.slice(0, n), n < hasil.length);
    return s.length <= MAKS ? s : "";
  }
  function dariKalimat(teks, judul) {
    const kj = kunci(judul).split(" ").filter((w) => w.length > 3);
    // titik setelah singkatan (No., Pasal 1 ayat (2).) tidak dianggap akhir kalimat
    const kal = rapi(teks).slice(0, 20000).replace(/\b(No|Nomor|hlm|dll|dsb|dst|Prof|Dr|jo)\./g, "$1\u0001").split(/(?<=[.!?])\s+(?=[A-Z“"])/).map((x) => rapi(x.replace(/\u0001/g, ".")));
    let baik = null, nilai = 0;
    kal.forEach((x, i) => {
      if (x.length < 50 || x.length > 320 || !/^[A-Z]/.test(x)) return;
      const k = kunci(x), kena = kj.filter((w) => k.includes(w)).length;
      const v = kena * 2 + (/\b(adalah|merupakan|yaitu|ialah|mengatur|meliputi|terdiri)\b/i.test(x) ? 3 : 0) + Math.max(0, 2 - i / 12) - (x.length > MAKS ? 1 : 0);
      if (v > nilai) { nilai = v; baik = x; }
    });
    if (!baik || nilai < 3) return "";
    if (baik.length <= MAKS) return baik;
    return baik.slice(0, MAKS - 1).replace(/[\s,;:(]+\S*$/, "") + "…";
  }

  function dariArtikel(isi, judul) {
    const baris = String(isi || "").split(/\r?\n/);
    const bagian = baris.filter((b) => /^#{1,4}\s/.test(b)).map((b) => b.replace(/^#+\s*/, "").replace(/[*_`]/g, ""));
    const teks = baris.filter((b) => !/^#{1,4}\s/.test(b)).join(" ").replace(/\[([^\]]*)\]\([^)]*\)/g, "$1").replace(/[*_`>#]/g, " ");
    return { durasi: rapi(isi) ? menit(jumlahKata(isi)) : null, ringkasan: dariJudulBagian(bagian, judul) || dariKalimat(teks, judul), ket: "" };
  }

  function muatPdfJs() {
    const P = "vendor/pdfjs-3.11.174/";
    if (window.pdfjsLib) return Promise.resolve(window.pdfjsLib);
    return new Promise((ok, gagal) => {
      const s = document.createElement("script");
      s.src = P + "pdf.min.js";
      s.onload = () => { window.pdfjsLib.GlobalWorkerOptions.workerSrc = P + "pdf.worker.min.js"; ok(window.pdfjsLib); };
      s.onerror = () => gagal(new Error("Pembaca PDF gagal dimuat"));
      document.head.appendChild(s);
    });
  }
  // potongan teks PDF → baris (posisi vertikal sama) beserta ukuran hurufnya
  function susunBaris(items) {
    const out = []; let b = null;
    for (const it of items) {
      if (!it.str) continue;
      const y = it.transform[5], uk = Math.hypot(it.transform[2], it.transform[3]) || it.height || 0, x = it.transform[4];
      if (!it.str.trim()) { if (b && Math.abs(b.y - y) < 3) b.teks += " "; continue; }
      if (b && Math.abs(b.y - y) < Math.max(2, uk * 0.35)) {
        b.teks += (x - b.x2 > uk * 0.15 && !/\s$/.test(b.teks) ? " " : "") + it.str;
        b.x2 = x + it.width; b.uk = Math.max(b.uk, uk); if (!b.font.includes(it.fontName)) b.font.push(it.fontName);
      } else { b = { y, x2: x + it.width, teks: it.str, uk, font: [it.fontName] }; out.push(b); }
    }
    return out.map((q) => ({ ...q, teks: rapi(q.teks) })).filter((q) => q.teks);
  }
  // sumber: ArrayBuffer / Uint8Array
  async function dariPdf(sumber, judul) {
    const lib = await muatPdfJs();
    const tugas = lib.getDocument({ data: sumber instanceof Uint8Array ? sumber : new Uint8Array(sumber) });
    const doc = await tugas.promise;
    try {
      const semua = [], muncul = new Map(), hurufUk = new Map(), hurufFont = new Map();
      for (let n = 1; n <= doc.numPages; n++) {
        const hal = await doc.getPage(n), brs = susunBaris((await hal.getTextContent()).items);
        const diHal = new Set();
        brs.forEach((b) => {
          b.hal = n; semua.push(b);
          const k = kunci(b.teks).replace(/\d+/g, ""); if (!diHal.has(k)) { diHal.add(k); muncul.set(k, (muncul.get(k) || 0) + 1); }
          const u = Math.round(b.uk * 2) / 2; hurufUk.set(u, (hurufUk.get(u) || 0) + b.teks.length);
          hurufFont.set(b.font[0], (hurufFont.get(b.font[0]) || 0) + b.teks.length);
        });
        hal.cleanup();
      }
      const halaman = doc.numPages, kata = semua.reduce((a, b) => a + jumlahKata(b.teks), 0);
      if (kata < 40 * Math.min(halaman, 3)) return { durasi: Math.max(1, halaman * 2), ringkasan: "", halaman, ket: "PDF berisi gambar atau hasil pindai, jadi teksnya tidak terbaca. Waktu baca dihitung dari jumlah halaman; ringkasan perlu ditulis sendiri." };
      const terbanyak = (m) => [...m].sort((a, b) => b[1] - a[1])[0][0];
      const isiUk = terbanyak(hurufUk), isiFont = terbanyak(hurufFont);
      const berulang = (b) => halaman > 2 && muncul.get(kunci(b.teks).replace(/\d+/g, "")) >= Math.max(3, halaman * 0.4);   // kepala / kaki halaman
      const badan = semua.filter((b) => !berulang(b));
      const besar = badan.filter((b) => b.uk > isiUk * 1.12 && b.teks.length <= 90);
      const nomor = badan.filter((b) => b.font[0] !== isiFont && b.uk >= isiUk * 0.98 && /^([A-Z]|[IVX]+|\d+)[.)]\s+\S/.test(b.teks) && b.teks.length <= 80);
      const cari = (l) => dariJudulBagian(l.map((b) => b.teks), judul);
      return { durasi: menit(kata), halaman, ket: "",
        ringkasan: cari(besar) || cari(nomor) || dariKalimat(badan.filter((b) => b.uk <= isiUk * 1.12 && b.uk >= isiUk * 0.9).map((b) => b.teks).join(" "), judul) };
    } finally { tugas.destroy(); }
  }

  window.MateriOtomatis = { dariArtikel, dariPdf, MAKS };
})();
