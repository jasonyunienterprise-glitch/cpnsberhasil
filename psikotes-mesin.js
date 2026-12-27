// Mesin Latihan Psikotes: murni hitungan dan kalimat hasil, tanpa tampilan. Dipakai psikotes.js (peserta) dan psikotes-admin.js.
// Benar/salah dan profil dihitung di server (psikotes_selesai). Di sini hanya diterjemahkan menjadi tingkat, analisis, dan saran.
const PsiMesin = (() => {
  // Batas cadangan bila pengaturan tes belum punya. Nilai yang dipakai diatur admin per tes.
  const BATAS = { cepat: [20, 35], teliti: [85, 95], goyang: [10, 20], tahan: [85, 95], skor: [60, 80], aspek: [4, 7] };
  const rata = (a) => a.length ? a.reduce((x, y) => x + y, 0) / a.length : 0;
  const naik = (x, [a, b]) => x >= b ? 2 : x >= a ? 1 : 0;

  // lajur: [[benar, salah], …], detik: lama tiap lajur atau interval
  function kreplin(lajur, detik, batas) {
    const B = { ...BATAS, ...batas }, n = lajur.map(([b, s]) => b + s), total = n.reduce((a, b) => a + b, 0), benar = lajur.reduce((a, x) => a + x[0], 0);
    if (!total) return null;
    const m = rata(n), cepat = m * 60 / detik, teliti = benar / total * 100;
    const goyang = m ? Math.sqrt(rata(n.map((x) => (x - m) ** 2))) / m * 100 : 0;
    const t = Math.floor(n.length / 2), awal = rata(n.slice(0, t)), tahan = awal ? rata(n.slice(-t)) / awal * 100 : 0;
    return { total, benar, salah: total - benar, n, rata: m, cukup: n.length >= 4,
      cepat: { nilai: Math.round(cepat), tingkat: naik(cepat, B.cepat) }, teliti: { nilai: Math.round(teliti), tingkat: naik(teliti, B.teliti) },
      goyang: { nilai: Math.round(goyang), tingkat: goyang <= B.goyang[0] ? 2 : goyang <= B.goyang[1] ? 1 : 0 }, tahan: { nilai: Math.round(tahan), tingkat: naik(tahan, B.tahan) } };
  }
  function saranKreplin(h, satu) {
    return [h.teliti.tingkat < 2 && "Kurangi kecepatan sedikit sampai ketelitian membaik, baru tambah lagi.",
      h.cukup && h.goyang.tingkat < 2 && `Jaga irama yang sama di setiap ${satu}. Hindari mulai terlalu cepat.`,
      h.cukup && h.tahan.tingkat < 2 && "Latih durasi lengkap supaya tenaga tidak habis di paruh akhir.",
      h.cepat.tingkat < 2 && "Hafalkan pasangan angka yang berjumlah 10 untuk mempercepat hitungan."].filter(Boolean);
  }
  // hasil pilihan/isian dari server: { jumlah, benar, salah, kosong, skor, lama }
  function nilai(h, menit, batas) {
    const B = { ...BATAS, ...batas }, jawab = h.benar + h.salah, tepat = jawab ? Math.round(h.benar / jawab * 100) : 0, tingkat = naik(h.skor, B.skor);
    const saran = [];
    if (!jawab) saran.push("Belum ada soal yang dijawab. Coba lagi dan kerjakan soal yang mudah lebih dulu.");
    else {
      if (h.kosong >= h.jumlah * 0.15) saran.push(`${h.kosong} soal belum dijawab. Lewati soal yang sulit, lalu kembali di akhir.`);
      if (tepat < B.skor[0]) saran.push("Banyak jawaban belum tepat. Baca pembahasannya, lalu ulangi dengan lebih pelan.");
      else if (tepat < B.skor[1]) saran.push("Pelajari pembahasan soal yang salah sebelum mengulang.");
      if (!saran.length) saran.push(menit && h.lama > menit * 60 * 0.9 ? "Hasilnya sudah baik. Berikutnya, coba selesai lebih cepat." : "Hasilnya sudah baik. Lanjutkan ke tes lain.");
    }
    return { tingkat, tepat, jawab, perSoal: jawab ? Math.round(h.lama / jawab) : 0, saran };
  }
  const HURUF_DISC = ["D", "I", "S", "C"], NAMA_DISC = { D: "Dominan", I: "Interaktif", S: "Stabil", C: "Cermat" };
  const puncakDisc = (p) => { const x = Math.max(...HURUF_DISC.map((k) => p[k] || 0)); return HURUF_DISC.filter((k) => (p[k] || 0) === x).map((k) => NAMA_DISC[k]); };
  // satu kalimat pendek untuk riwayat dan tabel admin
  function ringkas(jenis, hasil, batas) {
    if (!hasil) return "";
    if (jenis === "kreplin" || jenis === "pauli") { const h = kreplin(hasil.lajur || [], hasil.detik, batas); return h ? `${h.cepat.nilai} per menit, ${h.teliti.nilai}% benar` : ""; }
    if (jenis === "pasangan") return Object.entries(hasil.profil || {}).sort((a, b) => b[1] - a[1]).slice(0, 2).map((x) => x[0]).join(", ");
    if (jenis === "disc") return puncakDisc(hasil.profil || {}).join(" dan ");
    return "Nilai " + hasil.skor;
  }
  return { BATAS, kreplin, saranKreplin, nilai, naik, ringkas, puncakDisc, HURUF_DISC, NAMA_DISC };
})();
if (typeof module !== "undefined") module.exports = PsiMesin;
