// Saklar tampilan baru (Dashboard SKD & SKB Hukum, katalog Try Out, halaman setelah ujian, dan tombol).
// Untuk kembali ke tampilan lama, ubah nilainya menjadi false. Tidak ada data yang ikut berubah.
// Berkas ini tidak dimuat di ruang ujian. Untuk membandingkan satu halaman: tambahkan ?tampilan=lama di alamatnya.
window.TAMPILAN = {
  halaman: true,   // Dashboard SKD, Dashboard SKB Hukum, Mini Try Out dan Try Out Lengkap keduanya
  hasil: true,     // Hasil dan Pembahasan
  analisis: true,  // Analisis per topik dan Materi terkait
  latihan: true,   // Latihan lanjutan
  tombol: true,    // Bentuk tombol baru di semua halaman peserta (tombol.css)
  akses: true,     // Urutan akses, jalur voucher, dan kartu katalog (akses-katalog.js)
  materi: true,    // Kartu materi terbuka dan terkunci
};
(function () {
  const T = window.TAMPILAN;
  if (new URLSearchParams(location.search).get("tampilan") === "lama") Object.keys(T).forEach((k) => (T[k] = false));
  const hal = location.pathname.split("/").pop();
  if (T.tombol) document.documentElement.classList.add("tmb");
  if (/^hasil/.test(hal) ? T.hasil : /^latihan/.test(hal) ? T.latihan : /^dashboard/.test(hal) && T.halaman) document.documentElement.classList.add("tb");
})();
