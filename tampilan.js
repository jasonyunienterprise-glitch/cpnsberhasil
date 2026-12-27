// Saklar tampilan baru (Dashboard SKD & SKB Hukum, katalog Try Out SKD, dan halaman setelah ujian).
// Untuk kembali ke tampilan lama, ubah nilainya menjadi false. Tidak ada data yang ikut berubah.
// Berkas ini tidak dimuat di ruang ujian. Untuk membandingkan satu halaman: tambahkan ?tampilan=lama di alamatnya.
window.TAMPILAN = {
  halaman: true,   // Dashboard SKD, Dashboard SKB Hukum, Mini Try Out SKD, Try Out Lengkap SKD
  hasil: true,     // Hasil dan Pembahasan
  analisis: true,  // Analisis per topik dan Materi terkait
  latihan: true,   // Latihan lanjutan
};
(function () {
  const T = window.TAMPILAN;
  if (new URLSearchParams(location.search).get("tampilan") === "lama") Object.keys(T).forEach((k) => (T[k] = false));
  const hal = location.pathname.split("/").pop();
  if (/^hasil/.test(hal) ? T.hasil : /^latihan/.test(hal) ? T.latihan : T.halaman) document.documentElement.classList.add("tb");
})();
