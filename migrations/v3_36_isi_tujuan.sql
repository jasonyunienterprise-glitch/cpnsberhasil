-- Isi v3.36: kaitan tes dengan kompetensi, dan dua tujuan pertama (Calon Hakim, Umum). Jalankan setelah v3_36_psikotes_laporan.sql.
-- Kedua tujuan masuk sebagai draf: hanya akun admin yang melihatnya sampai admin menekan Tampilkan di Admin, Psikotes, Tujuan.
-- Aman dijalankan ulang: yang sudah ada dibiarkan. Untuk mengubah naskah yang sudah terbit, tambahkan versi baru.
begin;
insert into public.psikotes_peta (tes_id, kompetensi, ukuran, alasan)
select v.* from (values
  ('kraepelin', 'teliti', 'teliti', 'Ketelitian, tempo, dan ketahanan kerja saat tugasnya berulang.'),
  ('kraepelin', 'tahan', 'tempo', 'Ketelitian, tempo, dan ketahanan kerja saat tugasnya berulang.'),
  ('pauli', 'teliti', 'teliti', 'Kestabilan tempo dan ketelitian pada tugas panjang tanpa jeda.'),
  ('pauli', 'tahan', 'tempo', 'Kestabilan tempo dan ketelitian pada tugas panjang tanpa jeda.'),
  ('ketelitian-1', 'teliti', 'skor', 'Kecepatan menemukan perbedaan kecil pada huruf, angka, dan tanda baca.'),
  ('ketelitian-2', 'teliti', 'skor', 'Kecepatan menemukan perbedaan kecil pada huruf, angka, dan tanda baca.'),
  ('analogi-1', 'verbal', 'skor', 'Kemampuan melihat hubungan antara dua kata.'),
  ('analogi-2', 'verbal', 'skor', 'Kemampuan melihat hubungan antara dua kata.'),
  ('kata', 'verbal', 'skor', 'Keluasan kosakata dan kemampuan mengelompokkan makna.'),
  ('antonim', 'verbal', 'skor', 'Ketepatan memahami makna kata.'),
  ('sinonim', 'verbal', 'skor', 'Ketepatan memahami makna kata.'),
  ('antonim-sinonim', 'verbal', 'skor', 'Ketepatan memahami makna kata.'),
  ('peribahasa', 'verbal', 'skor', 'Kemampuan menyusun kata dan mengenali ungkapan Indonesia.'),
  ('info-a', 'umum', 'skor', 'Pengetahuan umum dan kemampuan menemukan kata dari penjelasannya.'),
  ('info-b', 'umum', 'skor', 'Pengetahuan umum dan kemampuan menemukan kata dari penjelasannya.'),
  ('hitung-a', 'angka', 'skor', 'Kecepatan dan ketepatan berhitung tanpa alat bantu.'),
  ('hitung-b', 'angka', 'skor', 'Kecepatan dan ketepatan berhitung tanpa alat bantu.'),
  ('kuantitatif-a', 'angka', 'skor', 'Kemampuan mengubah soal cerita menjadi hitungan.'),
  ('kuantitatif-b', 'angka', 'skor', 'Kemampuan mengubah soal cerita menjadi hitungan.'),
  ('deret-huruf', 'pola', 'skor', 'Kemampuan menemukan aturan di balik susunan huruf atau angka.'),
  ('deret-angka', 'pola', 'skor', 'Kemampuan menemukan aturan di balik susunan huruf atau angka.'),
  ('pola-gambar', 'pola', 'skor', 'Penalaran lewat gambar, tanpa bergantung pada bahasa.'),
  ('logis-1', 'logis', 'skor', 'Kemampuan menarik kesimpulan yang sah dari pernyataan.'),
  ('logis-2', 'logis', 'skor', 'Kemampuan menarik kesimpulan yang sah dari pernyataan.'),
  ('logis-3', 'logis', 'skor', 'Kemampuan menarik kesimpulan yang sah dari pernyataan.'),
  ('analitik', 'logis', 'skor', 'Kemampuan memegang beberapa syarat sekaligus lalu menyimpulkannya.'),
  ('hafalan', 'ingat', 'skor', 'Daya ingat jangka pendek.'),
  ('teknikal', 'teknik', 'skor', 'Pemahaman ruang, jarak, kecepatan, dan cara kerja alat.')
) v(tes_id, kompetensi, ukuran, alasan) join public.psikotes_tes t on t.id = v.tes_id on conflict do nothing;
insert into public.psikotes_tujuan (kode, versi, nama, keterangan, kriteria, sumber, kompetensi, naskah, urutan, terbit) values
('calon-hakim', 1, 'Calon Hakim', 'Hasil dibandingkan dengan peta kompetensi latihan calon hakim.', 'internal', '[
 {
  "nama": "Keputusan Bersama Ketua MA dan Ketua KY 047/KMA/SKB/IV/2009 dan 02/SKB/P.KY/IV/2009 tentang Kode Etik dan Pedoman Perilaku Hakim",
  "url": "https://kepaniteraan.mahkamahagung.go.id/images/artikel/kode%20etik%20dan%20pedoman%20perilaku%20hakim%20ma%20ky.pdf",
  "untuk": "Prinsip perilaku hakim",
  "diakses": "2026-12-27",
  "catatan": "Dibaca lewat hasil pencarian"
 },
 {
  "nama": "Perma Nomor 5 Tahun 2025",
  "url": "https://peraturan.bpk.go.id/Details/349349/perma-no-5-tahun-2025",
  "untuk": "Psikotes sebagai bagian seleksi",
  "diakses": "2026-12-27",
  "catatan": "Dibaca lewat hasil pencarian"
 },
 {
  "nama": "CPNS Berhasil",
  "untuk": "Pengaitan tes, peran, dan target latihan",
  "catatan": "Belum ditinjau ahli"
 }
]'::jsonb, '[
 {
  "id": "logis",
  "nama": "Penalaran logis",
  "peran": "utama",
  "guna": "Menilai dalil, menguji alat bukti, dan menarik kesimpulan yang runtut.",
  "prinsip": "bersikap profesional",
  "target": {
   "selaras": 1.5,
   "dekat": 0.75
  }
 },
 {
  "id": "verbal",
  "nama": "Pemahaman kata dan bahasa",
  "peran": "utama",
  "guna": "Membaca berkas, memahami istilah, dan menulis pertimbangan yang jelas.",
  "prinsip": "bersikap profesional",
  "target": {
   "selaras": 1.5,
   "dekat": 0.75
  }
 },
 {
  "id": "teliti",
  "nama": "Ketelitian",
  "peran": "utama",
  "guna": "Memeriksa identitas, tanggal, pasal, dan isi berkas tanpa salah.",
  "prinsip": "bersikap profesional",
  "target": {
   "selaras": 1.5,
   "dekat": 0.75
  }
 },
 {
  "id": "tahan",
  "nama": "Tempo dan ketahanan kerja",
  "peran": "utama",
  "guna": "Menjaga mutu kerja saat berkas banyak dan sidang panjang.",
  "prinsip": "berdisiplin tinggi",
  "target": {
   "selaras": 1.5,
   "dekat": 0.75
  }
 },
 {
  "id": "pola",
  "nama": "Membaca pola",
  "peran": "pendukung",
  "guna": "Melihat hubungan di antara fakta yang tersebar.",
  "prinsip": "bersikap profesional",
  "target": {
   "selaras": 0.75,
   "dekat": 0.5
  }
 },
 {
  "id": "angka",
  "nama": "Kemampuan angka",
  "peran": "pendukung",
  "guna": "Memeriksa hitungan, misalnya ganti rugi, waris, atau tenggang waktu.",
  "prinsip": "bersikap profesional",
  "target": {
   "selaras": 0.75,
   "dekat": 0.5
  }
 },
 {
  "id": "ingat",
  "nama": "Daya ingat",
  "peran": "pendukung",
  "guna": "Mengingat rincian perkara selama persidangan.",
  "prinsip": "bersikap profesional",
  "target": {
   "selaras": 0.75,
   "dekat": 0.5
  }
 },
 {
  "id": "umum",
  "nama": "Pengetahuan umum",
  "peran": "pendukung",
  "guna": "Memahami konteks sosial perkara.",
  "prinsip": "arif dan bijaksana",
  "target": {
   "selaras": 0.75,
   "dekat": 0.5
  }
 }
]'::jsonb, '{
 "tes": {
  "kraepelin": {
   "lihat": "Ketelitian, tempo, dan ketahanan kerja saat tugasnya berulang.",
   "kaitan": "Hakim membaca banyak berkas dan memimpin sidang panjang. Mutu kerjanya perlu tetap sama dari awal sampai akhir.",
   "baca": "Perhatikan apakah jawaban tetap teliti, dan apakah jumlahnya turun di paruh akhir.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "pauli": {
   "lihat": "Kestabilan tempo dan ketelitian pada tugas panjang tanpa jeda.",
   "kaitan": "Membantu mengenali kapan fokus Anda menurun, supaya jeda bisa diatur saat berkas menumpuk.",
   "baca": "Lihat garis jawabannya. Garis yang rata berarti tempo terjaga.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "ketelitian-1": {
   "lihat": "Kecepatan menemukan perbedaan kecil pada huruf, angka, dan tanda baca.",
   "kaitan": "Satu angka yang keliru pada identitas, tanggal, atau pasal bisa mengganggu putusan.",
   "baca": "Bandingkan jumlah salah dan kosong. Banyak salah berarti terburu-buru, banyak kosong berarti terlalu lambat.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "ketelitian-2": {
   "lihat": "Kecepatan menemukan perbedaan kecil pada huruf, angka, dan tanda baca.",
   "kaitan": "Satu angka yang keliru pada identitas, tanggal, atau pasal bisa mengganggu putusan.",
   "baca": "Bandingkan jumlah salah dan kosong. Banyak salah berarti terburu-buru, banyak kosong berarti terlalu lambat.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "analogi-1": {
   "lihat": "Kemampuan melihat hubungan antara dua kata.",
   "kaitan": "Analogi dipakai saat menilai apakah sebuah perkara serupa dengan perkara sebelumnya.",
   "baca": "Jawaban yang salah biasanya berarti hubungan katanya tertukar, bukan arti katanya.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "analogi-2": {
   "lihat": "Kemampuan melihat hubungan antara dua kata.",
   "kaitan": "Analogi dipakai saat menilai apakah sebuah perkara serupa dengan perkara sebelumnya.",
   "baca": "Jawaban yang salah biasanya berarti hubungan katanya tertukar, bukan arti katanya.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "kata": {
   "lihat": "Keluasan kosakata dan kemampuan mengelompokkan makna.",
   "kaitan": "Makna kata menentukan isi pasal dan pertimbangan putusan.",
   "baca": "Lihat jenis kata yang sering keliru, lalu baca pembahasannya.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "antonim": {
   "lihat": "Ketepatan memahami makna kata.",
   "kaitan": "Beda tipis makna kata bisa mengubah tafsir sebuah aturan.",
   "baca": "Catat kata yang belum dikenal, lalu pakai dalam kalimat sendiri.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "sinonim": {
   "lihat": "Ketepatan memahami makna kata.",
   "kaitan": "Beda tipis makna kata bisa mengubah tafsir sebuah aturan.",
   "baca": "Catat kata yang belum dikenal, lalu pakai dalam kalimat sendiri.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "antonim-sinonim": {
   "lihat": "Ketepatan memahami makna kata.",
   "kaitan": "Beda tipis makna kata bisa mengubah tafsir sebuah aturan.",
   "baca": "Catat kata yang belum dikenal, lalu pakai dalam kalimat sendiri.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "peribahasa": {
   "lihat": "Kemampuan menyusun kata dan mengenali ungkapan Indonesia.",
   "kaitan": "Membantu memahami cara bicara para pihak dan saksi.",
   "baca": "Kesalahan menunjukkan ungkapan yang belum dikenal, bukan lemahnya penalaran.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "info-a": {
   "lihat": "Pengetahuan umum dan kemampuan menemukan kata dari penjelasannya.",
   "kaitan": "Perkara datang dari banyak bidang kehidupan, jadi wawasan luas memudahkan memahaminya.",
   "baca": "Kelompokkan yang salah menurut bidangnya, lalu pelajari satu bidang setiap kali.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "info-b": {
   "lihat": "Pengetahuan umum dan kemampuan menemukan kata dari penjelasannya.",
   "kaitan": "Perkara datang dari banyak bidang kehidupan, jadi wawasan luas memudahkan memahaminya.",
   "baca": "Kelompokkan yang salah menurut bidangnya, lalu pelajari satu bidang setiap kali.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "hitung-a": {
   "lihat": "Kecepatan dan ketepatan berhitung tanpa alat bantu.",
   "kaitan": "Berguna saat memeriksa kerugian, bagian waris, atau tenggang waktu.",
   "baca": "Jika banyak yang kosong, latih tempo. Jika banyak yang salah, latih urutan operasi.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "hitung-b": {
   "lihat": "Kecepatan dan ketepatan berhitung tanpa alat bantu.",
   "kaitan": "Berguna saat memeriksa kerugian, bagian waris, atau tenggang waktu.",
   "baca": "Jika banyak yang kosong, latih tempo. Jika banyak yang salah, latih urutan operasi.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "kuantitatif-a": {
   "lihat": "Kemampuan mengubah soal cerita menjadi hitungan.",
   "kaitan": "Membantu menguji angka dalam gugatan dan keterangan ahli.",
   "baca": "Periksa apakah salahnya di cara membaca soal atau di hitungannya.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "kuantitatif-b": {
   "lihat": "Kemampuan mengubah soal cerita menjadi hitungan.",
   "kaitan": "Membantu menguji angka dalam gugatan dan keterangan ahli.",
   "baca": "Periksa apakah salahnya di cara membaca soal atau di hitungannya.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "deret-huruf": {
   "lihat": "Kemampuan menemukan aturan di balik susunan huruf atau angka.",
   "kaitan": "Melatih kebiasaan mencari pola di antara keterangan yang tersebar.",
   "baca": "Lihat jenis pola yang sering terlewat, lalu latih jenis itu dulu.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "deret-angka": {
   "lihat": "Kemampuan menemukan aturan di balik susunan huruf atau angka.",
   "kaitan": "Melatih kebiasaan mencari pola di antara keterangan yang tersebar.",
   "baca": "Lihat jenis pola yang sering terlewat, lalu latih jenis itu dulu.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "pola-gambar": {
   "lihat": "Penalaran lewat gambar, tanpa bergantung pada bahasa.",
   "kaitan": "Menunjukkan cara Anda menemukan aturan pada hal yang belum pernah dilihat.",
   "baca": "Perhatikan apakah aturan baris atau kolom yang sering terlewat.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "logis-1": {
   "lihat": "Kemampuan menarik kesimpulan yang sah dari pernyataan.",
   "kaitan": "Putusan harus lahir dari fakta dan aturan yang tersedia, bukan dari dugaan.",
   "baca": "Jawaban salah sering terjadi karena memakai pengetahuan sendiri, bukan keterangan soal.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "logis-2": {
   "lihat": "Kemampuan menarik kesimpulan yang sah dari pernyataan.",
   "kaitan": "Putusan harus lahir dari fakta dan aturan yang tersedia, bukan dari dugaan.",
   "baca": "Jawaban salah sering terjadi karena memakai pengetahuan sendiri, bukan keterangan soal.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "logis-3": {
   "lihat": "Kemampuan menarik kesimpulan yang sah dari pernyataan.",
   "kaitan": "Putusan harus lahir dari fakta dan aturan yang tersedia, bukan dari dugaan.",
   "baca": "Jawaban salah sering terjadi karena memakai pengetahuan sendiri, bukan keterangan soal.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "analitik": {
   "lihat": "Kemampuan memegang beberapa syarat sekaligus lalu menyimpulkannya.",
   "kaitan": "Mirip dengan menguji setiap unsur pasal terhadap fakta perkara.",
   "baca": "Banyak soal kosong berarti waktu menjadi kendala. Buat tabel sebelum menjawab.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "hafalan": {
   "lihat": "Daya ingat jangka pendek.",
   "kaitan": "Membantu mengingat nama, tanggal, dan urutan kejadian selama sidang.",
   "baca": "Lihat apakah salahnya menumpuk pada satu kelompok kata.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "teknikal": {
   "lihat": "Pemahaman ruang, jarak, kecepatan, dan cara kerja alat.",
   "kaitan": "Tidak terkait langsung dengan tugas hakim. Kerjakan bila ingin latihan yang lengkap.",
   "baca": "Nilainya berdiri sendiri dan tidak dibandingkan dengan peta kompetensi tujuan ini.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "gaya-kerja": {
   "lihat": "Kebiasaan kerja yang lebih sering Anda pilih, dalam 10 aspek.",
   "kaitan": "Membantu mengenali modal dan hal yang perlu dijaga saat memimpin sidang dan memutus.",
   "baca": "Angka menunjukkan mana yang lebih Anda dahulukan, bukan mana yang lebih baik.",
   "bukan": "Menilai benar atau salah, atau menentukan layak tidaknya Anda."
  },
  "gaya-perilaku": {
   "lihat": "Kecenderungan perilaku: Dominan, Interaktif, Stabil, atau Cermat.",
   "kaitan": "Memberi bahan cerita diri untuk wawancara calon hakim.",
   "baca": "Gaya yang paling tinggi adalah yang paling mudah Anda pakai. Gaya lain tetap bisa dilatih.",
   "bukan": "Menilai benar atau salah, atau menentukan layak tidaknya Anda."
  },
  "wartegg": {
   "lihat": "Kelengkapan gambar sesuai petunjuk. Gambar tidak dinilai.",
   "kaitan": "Membiasakan diri dengan bentuk tesnya, supaya tidak canggung saat psikotes sungguhan.",
   "baca": "Gunakan daftar cek untuk memeriksa sendiri. Siapkan cerita singkat tentang gambar Anda.",
   "bukan": "Menafsirkan sifat atau kondisi kejiwaan."
  },
  "orang": {
   "lihat": "Kelengkapan gambar sesuai petunjuk. Gambar tidak dinilai.",
   "kaitan": "Membiasakan diri dengan bentuk tesnya, supaya tidak canggung saat psikotes sungguhan.",
   "baca": "Gunakan daftar cek untuk memeriksa sendiri. Siapkan cerita singkat tentang gambar Anda.",
   "bukan": "Menafsirkan sifat atau kondisi kejiwaan."
  },
  "pohon": {
   "lihat": "Kelengkapan gambar sesuai petunjuk. Gambar tidak dinilai.",
   "kaitan": "Membiasakan diri dengan bentuk tesnya, supaya tidak canggung saat psikotes sungguhan.",
   "baca": "Gunakan daftar cek untuk memeriksa sendiri. Siapkan cerita singkat tentang gambar Anda.",
   "bukan": "Menafsirkan sifat atau kondisi kejiwaan."
  }
 },
 "gaya": {
  "Ketelitian": [
   [
    "Anda lebih suka melihat gambaran besar daripada memeriksa rincian.",
    "Cepat menangkap inti perkara, tetapi salah tanggal, nama, atau pasal bisa terlewat.",
    "Biasakan memeriksa ulang dengan daftar cek sebelum menutup pekerjaan."
   ],
   [
    "Anda teliti saat tugas menuntutnya, dan melonggar pada hal yang terasa biasa.",
    "Cukup untuk pekerjaan umum. Berkas rutin justru paling sering menyimpan kesalahan kecil.",
    "Pakai standar pemeriksaan yang sama untuk berkas mudah dan sulit."
   ],
   [
    "Rincian adalah hal pertama yang Anda perhatikan. Anda tidak tenang sebelum semuanya diperiksa.",
    "Modal kuat untuk membaca berkas, mencocokkan bukti, dan menyusun putusan yang rapi.",
    "Tetapkan batas waktu pemeriksaan supaya ketelitian tidak menunda keputusan."
   ]
  ],
  "Kepatuhan pada aturan": [
   [
    "Anda lebih nyaman dengan keleluasaan daripada prosedur yang kaku.",
    "Hukum acara menuntut urutan yang pasti. Jalan pintas bisa membuat putusan dipersoalkan.",
    "Pelajari alasan di balik tiap tahap hukum acara, supaya prosedur terasa masuk akal."
   ],
   [
    "Anda mengikuti aturan yang alasannya Anda pahami.",
    "Sikap ini membantu saat menafsirkan aturan, selama prosedur wajib tetap dijalankan.",
    "Pisahkan mana prosedur wajib dan mana yang memberi ruang kebijaksanaan."
   ],
   [
    "Anda berpegang teguh pada prosedur dan merasa aman saat aturannya jelas.",
    "Sejalan dengan tertib hukum acara. Tantangannya muncul ketika aturan tidak lengkap dan hakim harus menemukan hukumnya.",
    "Latih soal kasus yang aturannya kabur, lalu tulis pertimbangan Anda sendiri."
   ]
  ],
  "Keteraturan": [
   [
    "Anda luwes dan tidak terpaku pada susunan atau jadwal.",
    "Mudah menyesuaikan diri, tetapi banyak perkara berjalan bersamaan mudah tercecer.",
    "Gunakan satu daftar perkara dan tenggat yang dibuka setiap pagi."
   ],
   [
    "Anda rapi pada hal yang penting dan longgar pada sisanya.",
    "Seimbang untuk kerja harian. Pastikan tenggat perkara selalu masuk kelompok penting.",
    "Tinjau jadwal mingguan setiap Jumat."
   ],
   [
    "Anda bekerja dengan susunan dan jadwal yang tertata.",
    "Memudahkan mengelola jadwal sidang, berkas, dan tenggat putusan.",
    "Siapkan waktu cadangan, karena sidang sering berubah mendadak."
   ]
  ],
  "Kemandirian": [
   [
    "Anda lebih nyaman bekerja dengan arahan yang jelas.",
    "Majelis memberi tempat berdiskusi, tetapi pendapat hukum akhirnya harus Anda pertanggungjawabkan sendiri.",
    "Tulis pendapat Anda lebih dulu sebelum mendengar pendapat orang lain."
   ],
   [
    "Anda mandiri pada tugas yang dikenal dan mencari arahan pada tugas baru.",
    "Wajar untuk masa pendidikan calon hakim, ketika bimbingan masih tersedia.",
    "Kurangi bertanya bertahap. Datang dengan usulan jawaban, bukan hanya pertanyaan."
   ],
   [
    "Anda terbiasa menyelesaikan pekerjaan tanpa pengawasan.",
    "Membantu saat menyusun pendapat sendiri. Ini gaya kerja, bukan ukuran independensi hakim.",
    "Tetap minta orang lain menguji alur pikir Anda pada perkara berat."
   ]
  ],
  "Ketenangan emosi": [
   [
    "Perasaan Anda mudah terlihat saat situasi menekan.",
    "Raut dan nada bicara hakim bisa dibaca para pihak sebagai keberpihakan.",
    "Latih jeda beberapa detik sebelum menanggapi, terutama saat simulasi wawancara."
   ],
   [
    "Anda umumnya terkendali, dan sesekali terbawa saat tekanan tinggi.",
    "Cukup untuk sidang biasa. Perkara yang menyentuh perasaan perlu persiapan lebih.",
    "Kenali pemicu Anda, lalu siapkan kalimat netral yang bisa dipakai."
   ],
   [
    "Anda memilih tetap tenang di bawah tekanan.",
    "Mendukung suasana sidang yang tertib. Hasil ini berasal dari pilihan Anda sendiri, bukan pengamatan.",
    "Sampaikan juga empati, supaya tenang tidak terbaca dingin."
   ]
  ],
  "Kerja sama": [
   [
    "Anda tidak bergantung pada kelompok saat bekerja.",
    "Putusan majelis lahir dari musyawarah, jadi mendengar tetap diperlukan.",
    "Dalam diskusi, ulangi dulu pendapat orang lain sebelum menyampaikan pendapat Anda."
   ],
   [
    "Anda seimbang antara bekerja dalam tim dan bekerja sendiri.",
    "Cocok dengan pola majelis: membaca berkas sendiri, lalu bermusyawarah.",
    "Pertahankan, dan biasakan mencatat perbedaan pendapat dengan jelas."
   ],
   [
    "Anda sangat berorientasi pada tim dan menjaga kebersamaan.",
    "Musyawarah berjalan lancar. Risikonya, Anda segan berbeda pendapat.",
    "Latih menyampaikan pendapat berbeda dengan alasan hukum yang santun."
   ]
  ],
  "Semangat berprestasi": [
   [
    "Anda puas dengan target yang wajar.",
    "Kerja stabil dan tidak mudah lelah, tetapi seleksi menuntut dorongan lebih.",
    "Tetapkan satu target latihan mingguan yang bisa diukur."
   ],
   [
    "Anda mengejar target bila terasa bermakna.",
    "Baik untuk karier panjang. Kaitkan target dengan alasan Anda menjadi hakim.",
    "Tulis alasan itu dalam tiga kalimat. Berguna juga untuk wawancara."
   ],
   [
    "Anda terdorong melampaui target.",
    "Membantu bertahan dalam seleksi dan pendidikan yang panjang.",
    "Jaga agar mengejar jumlah tidak mengurangi mutu."
   ]
  ],
  "Pengambilan keputusan": [
   [
    "Anda berhati-hati dan suka meminta pendapat sebelum memutuskan.",
    "Kehati-hatian penting dalam memutus perkara. Namun perkara punya tenggat, dan hakim tidak boleh menolak memutus.",
    "Latih keputusan dengan batas waktu: baca kasus 10 menit, tulis putusan dan dua alasan."
   ],
   [
    "Anda memutuskan setelah informasinya terasa cukup.",
    "Sejalan dengan cara kerja hakim yang menunggu pembuktian selesai.",
    "Tentukan sejak awal informasi apa yang wajib ada sebelum memutuskan."
   ],
   [
    "Anda berani dan cepat memutuskan.",
    "Berguna saat memimpin sidang. Risikonya, kesimpulan terbentuk sebelum semua bukti diperiksa.",
    "Sebelum menutup keputusan, tulis satu alasan yang menentangnya."
   ]
  ],
  "Kecepatan kerja": [
   [
    "Anda memilih bekerja dengan tempo tenang.",
    "Baik untuk menulis pertimbangan. Tumpukan berkas dan tes berwaktu akan terasa berat.",
    "Latih Kraepelin dan Hitung cepat secara rutin untuk membiasakan tempo."
   ],
   [
    "Anda menyesuaikan tempo dengan kebutuhan.",
    "Cocok untuk pekerjaan yang bergantian antara sidang dan menulis.",
    "Tentukan tempo sejak awal tugas, bukan di tengah."
   ],
   [
    "Anda suka tempo cepat dan tidak menunda.",
    "Membantu saat perkara menumpuk, asal pemeriksaan akhir tetap dilakukan.",
    "Sisihkan 10% waktu untuk memeriksa ulang."
   ]
  ],
  "Kepemimpinan": [
   [
    "Anda lebih nyaman mengikuti arahan daripada memimpin.",
    "Hakim memimpin jalannya sidang, jadi ketegasan berbicara perlu dibangun.",
    "Ambil peran moderator dalam diskusi kelompok belajar."
   ],
   [
    "Anda mau memimpin bila diminta.",
    "Cukup untuk anggota majelis. Ketua majelis memerlukan inisiatif lebih.",
    "Tawarkan diri memimpin satu kegiatan kecil setiap bulan."
   ],
   [
    "Anda punya dorongan kuat untuk memimpin.",
    "Membantu menjaga tertib sidang. Beri ruang yang sama bagi setiap pihak untuk berbicara.",
    "Latih mendengar sampai selesai sebelum mengarahkan."
   ]
  ]
 },
 "pola": [
  [
   "Cara menyelesaikan pekerjaan",
   "Ketelitian",
   "Kecepatan kerja",
   "Anda mendahulukan mutu. Pekerjaan jarang kembali karena salah, tetapi tenggat bisa terasa sempit. Tentukan sejak awal kapan hasil dianggap cukup.",
   "Anda menyesuaikan tempo dengan bobot pekerjaan. Ini memudahkan berpindah tugas, asalkan Anda memutuskan dari awal mana yang harus teliti dan mana yang harus cepat.",
   "Anda mendahulukan selesai lebih dulu. Pekerjaan cepat bergerak, tetapi kesalahan kecil bisa lolos. Sisihkan waktu untuk satu kali pemeriksaan sebelum menyerahkan."
  ],
  [
   "Cara mengambil keputusan",
   "Kepatuhan pada aturan",
   "Pengambilan keputusan",
   "Anda mencari pegangan aturan sebelum memutuskan. Keputusan Anda mudah dipertanggungjawabkan. Saat aturannya belum jelas, Anda cenderung menunda atau bertanya dulu.",
   "Anda memakai aturan sebagai pagar, lalu memutuskan sendiri di dalamnya. Pastikan alasan setiap keputusan tetap tertulis.",
   "Anda nyaman memutuskan walau keterangannya belum lengkap. Ini berguna dalam keadaan mendesak. Risikonya, prosedur terlewat, jadi periksa dasar aturannya sebelum bertindak."
  ],
  [
   "Cara bekerja dengan orang lain",
   "Kemandirian",
   "Kerja sama",
   "Anda paling lancar ketika memegang tugas sendiri. Orang lain bisa mengira Anda tertutup, padahal Anda sedang fokus. Beri kabar singkat secara rutin.",
   "Anda bisa bekerja sendiri maupun bersama tim. Sepakati sejak awal bagian mana yang dikerjakan bersama.",
   "Anda mendapat tenaga dari kerja bersama dan menjaga hubungan baik. Risikonya, Anda segan berbeda pendapat. Latih menyampaikan keberatan dengan alasan."
  ],
  [
   "Cara mengambil peran",
   "Kepemimpinan",
   "Keteraturan",
   "Anda lebih tertarik menggerakkan orang daripada mengurus susunan kerja. Dampingi diri dengan daftar tugas, supaya arahan Anda bisa dijalankan.",
   "Anda bisa mengarahkan orang sekaligus menjaga susunan kerja. Pilih satu peran utama di setiap kegiatan, supaya tidak memikul semuanya.",
   "Anda memengaruhi tim lewat susunan kerja yang rapi, bukan lewat tampil di depan. Peran ini penting, tetapi sering tidak terlihat. Latih menyampaikan hasil kerja Anda."
  ],
  [
   "Dorongan dan ketenangan",
   "Semangat berprestasi",
   "Ketenangan emosi",
   "Dorongan mengejar hasil lebih menonjol daripada kebiasaan menenangkan diri. Anda bisa cepat maju, tetapi kegagalan terasa berat. Siapkan cara memulihkan diri sesudah hasil yang mengecewakan.",
   "Anda mengejar hasil tanpa mudah terguncang. Pertahankan dengan target yang bisa diukur dan waktu istirahat yang tetap.",
   "Anda tenang saat keadaan sulit. Orang lain merasa aman bekerja dengan Anda. Risikonya, Anda cepat puas, jadi tetapkan target yang sedikit di atas kebiasaan."
  ]
 ],
 "tanya": {
  "Ketelitian": "Ceritakan saat Anda menemukan kesalahan kecil yang berdampak besar. Apa hubungannya dengan memeriksa berkas perkara?",
  "Kepatuhan pada aturan": "Apa yang Anda lakukan bila bunyi aturan terasa tidak adil bagi salah satu pihak?",
  "Keteraturan": "Bagaimana Anda mengatur puluhan berkas dengan tenggat putusan yang berdekatan?",
  "Kemandirian": "Anda bertugas di daerah dan tidak ada senior untuk bertanya. Bagaimana Anda menyelesaikan persoalan hukum yang baru?",
  "Ketenangan emosi": "Seorang pihak membentak Anda di ruang sidang. Apa yang Anda lakukan pada menit pertama?",
  "Kerja sama": "Dua anggota majelis tidak sependapat dengan Anda. Bagaimana Anda bermusyawarah tanpa mengorbankan keyakinan?",
  "Semangat berprestasi": "Mengapa Anda memilih menjadi hakim, dan apa ukuran keberhasilan Anda dalam lima tahun?",
  "Pengambilan keputusan": "Alat bukti kedua pihak sama kuat, dan tenggat sudah dekat. Bagaimana Anda sampai pada putusan?",
  "Kecepatan kerja": "Berkas menumpuk menjelang akhir tahun. Apa yang Anda dahulukan, dan bagaimana mutunya dijaga?",
  "Kepemimpinan": "Sidang menjadi gaduh. Bagaimana Anda mengembalikan ketertiban tanpa terlihat memihak?"
 },
 "disc": {
  "D": {
   "nama": "Dominan",
   "sifat": "tegas dan mengejar hasil",
   "modal": "berani mengarahkan jalannya sidang",
   "jaga": "mendengar semua pihak sampai selesai"
  },
  "I": {
   "nama": "Interaktif",
   "sifat": "ramah dan mudah mencairkan suasana",
   "modal": "komunikatif dengan para pihak",
   "jaga": "menjaga jarak dan bahasa yang netral"
  },
  "S": {
   "nama": "Stabil",
   "sifat": "sabar dan menjaga suasana tetap rukun",
   "modal": "telaten mengikuti sidang yang panjang",
   "jaga": "berani bersikap ketika pendapat terbelah"
  },
  "C": {
   "nama": "Cermat",
   "sifat": "teliti, berhati-hati, dan mengutamakan mutu",
   "modal": "kuat memeriksa berkas dan aturan",
   "jaga": "menutup analisis tepat waktu"
  }
 },
 "latih": {
  "logis": "Buat tabel atau urutan sebelum membaca pilihan jawaban. Lewati soal yang polanya belum terlihat dalam dua menit.",
  "verbal": "Catat lima kata baru setiap hari, lalu pakai dalam kalimat sendiri.",
  "teliti": "Kurangi tempo sedikit sampai jawaban salah berkurang, baru tambah lagi.",
  "tahan": "Latih durasi lengkap tiga kali seminggu, dengan tempo awal sedikit lebih pelan.",
  "pola": "Tulis selisih antarsuku setiap kali bertemu deret. Kenali jenis pola yang sering terlewat.",
  "angka": "Latih urutan operasi dan pecahan 10 menit setiap hari.",
  "ingat": "Kelompokkan daftar menjadi tiga atau empat bagian, lalu ulangi tanpa melihat.",
  "umum": "Baca satu bidang setiap minggu: sejarah, geografi, ilmu alam, atau ekonomi."
 },
 "tidak_diukur": "Kejujuran, integritas, keadilan, dan kemandirian hakim dari tekanan pihak lain. Siapkan lewat rekam jejak dan latihan wawancara.",
 "bidang": "tugas hakim"
}'::jsonb, 10, false),
('umum', 1, 'Umum, semua formasi', 'Untuk formasi yang belum punya peta sendiri. Hasil dibandingkan dengan kemampuan kerja dasar.', 'internal', '[
 {
  "nama": "CPNS Berhasil",
  "untuk": "Pengaitan tes, peran, dan target latihan",
  "catatan": "Belum ditinjau ahli"
 }
]'::jsonb, '[
 {
  "id": "logis",
  "nama": "Penalaran logis",
  "peran": "utama",
  "guna": "Memahami masalah dan mengambil kesimpulan dari keterangan yang ada.",
  "prinsip": null,
  "target": {
   "selaras": 1.5,
   "dekat": 0.75
  }
 },
 {
  "id": "verbal",
  "nama": "Pemahaman kata dan bahasa",
  "peran": "utama",
  "guna": "Membaca aturan, menulis surat dan laporan, serta melayani dengan bahasa yang jelas.",
  "prinsip": null,
  "target": {
   "selaras": 1.5,
   "dekat": 0.75
  }
 },
 {
  "id": "teliti",
  "nama": "Ketelitian",
  "peran": "utama",
  "guna": "Menjaga data, dokumen, dan laporan bebas dari salah.",
  "prinsip": null,
  "target": {
   "selaras": 1.5,
   "dekat": 0.75
  }
 },
 {
  "id": "angka",
  "nama": "Kemampuan angka",
  "peran": "utama",
  "guna": "Memeriksa anggaran, jumlah, dan data sederhana.",
  "prinsip": null,
  "target": {
   "selaras": 1.5,
   "dekat": 0.75
  }
 },
 {
  "id": "tahan",
  "nama": "Tempo dan ketahanan kerja",
  "peran": "pendukung",
  "guna": "Menjaga mutu saat pekerjaan menumpuk.",
  "prinsip": null,
  "target": {
   "selaras": 0.75,
   "dekat": 0.5
  }
 },
 {
  "id": "pola",
  "nama": "Membaca pola",
  "peran": "pendukung",
  "guna": "Menemukan pola pada data dan masalah baru.",
  "prinsip": null,
  "target": {
   "selaras": 0.75,
   "dekat": 0.5
  }
 },
 {
  "id": "ingat",
  "nama": "Daya ingat",
  "peran": "pendukung",
  "guna": "Mengingat arahan dan rincian pekerjaan.",
  "prinsip": null,
  "target": {
   "selaras": 0.75,
   "dekat": 0.5
  }
 },
 {
  "id": "umum",
  "nama": "Pengetahuan umum",
  "peran": "pendukung",
  "guna": "Memahami urusan lintas bidang.",
  "prinsip": null,
  "target": {
   "selaras": 0.75,
   "dekat": 0.5
  }
 }
]'::jsonb, '{
 "tes": {
  "kraepelin": {
   "lihat": "Ketelitian, tempo, dan ketahanan kerja saat tugasnya berulang.",
   "kaitan": "Banyak pekerjaan berisi tugas rutin yang harus tetap rapi walau dikerjakan berjam-jam.",
   "baca": "Perhatikan apakah jawaban tetap teliti, dan apakah jumlahnya turun di paruh akhir.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "pauli": {
   "lihat": "Kestabilan tempo dan ketelitian pada tugas panjang tanpa jeda.",
   "kaitan": "Membantu mengenali kapan fokus Anda menurun, supaya jadwal kerja bisa diatur.",
   "baca": "Lihat garis jawabannya. Garis yang rata berarti tempo terjaga.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "ketelitian-1": {
   "lihat": "Kecepatan menemukan perbedaan kecil pada huruf, angka, dan tanda baca.",
   "kaitan": "Salah satu angka pada data atau surat bisa berakibat pada layanan masyarakat.",
   "baca": "Bandingkan jumlah salah dan kosong. Banyak salah berarti terburu-buru, banyak kosong berarti terlalu lambat.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "ketelitian-2": {
   "lihat": "Kecepatan menemukan perbedaan kecil pada huruf, angka, dan tanda baca.",
   "kaitan": "Salah satu angka pada data atau surat bisa berakibat pada layanan masyarakat.",
   "baca": "Bandingkan jumlah salah dan kosong. Banyak salah berarti terburu-buru, banyak kosong berarti terlalu lambat.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "analogi-1": {
   "lihat": "Kemampuan melihat hubungan antara dua kata.",
   "kaitan": "Membantu memahami pola masalah baru dari masalah yang pernah ditangani.",
   "baca": "Jawaban yang salah biasanya berarti hubungan katanya tertukar, bukan arti katanya.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "analogi-2": {
   "lihat": "Kemampuan melihat hubungan antara dua kata.",
   "kaitan": "Membantu memahami pola masalah baru dari masalah yang pernah ditangani.",
   "baca": "Jawaban yang salah biasanya berarti hubungan katanya tertukar, bukan arti katanya.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "kata": {
   "lihat": "Keluasan kosakata dan kemampuan mengelompokkan makna.",
   "kaitan": "Kosakata yang luas memudahkan membaca peraturan dan menulis laporan.",
   "baca": "Lihat jenis kata yang sering keliru, lalu baca pembahasannya.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "antonim": {
   "lihat": "Ketepatan memahami makna kata.",
   "kaitan": "Membantu memilih kata yang tepat dalam surat, laporan, dan layanan.",
   "baca": "Catat kata yang belum dikenal, lalu pakai dalam kalimat sendiri.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "sinonim": {
   "lihat": "Ketepatan memahami makna kata.",
   "kaitan": "Membantu memilih kata yang tepat dalam surat, laporan, dan layanan.",
   "baca": "Catat kata yang belum dikenal, lalu pakai dalam kalimat sendiri.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "antonim-sinonim": {
   "lihat": "Ketepatan memahami makna kata.",
   "kaitan": "Membantu memilih kata yang tepat dalam surat, laporan, dan layanan.",
   "baca": "Catat kata yang belum dikenal, lalu pakai dalam kalimat sendiri.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "peribahasa": {
   "lihat": "Kemampuan menyusun kata dan mengenali ungkapan Indonesia.",
   "kaitan": "Membantu berkomunikasi dengan masyarakat dari berbagai latar.",
   "baca": "Kesalahan menunjukkan ungkapan yang belum dikenal, bukan lemahnya penalaran.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "info-a": {
   "lihat": "Pengetahuan umum dan kemampuan menemukan kata dari penjelasannya.",
   "kaitan": "Wawasan umum memudahkan memahami urusan lintas bidang.",
   "baca": "Kelompokkan yang salah menurut bidangnya, lalu pelajari satu bidang setiap kali.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "info-b": {
   "lihat": "Pengetahuan umum dan kemampuan menemukan kata dari penjelasannya.",
   "kaitan": "Wawasan umum memudahkan memahami urusan lintas bidang.",
   "baca": "Kelompokkan yang salah menurut bidangnya, lalu pelajari satu bidang setiap kali.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "hitung-a": {
   "lihat": "Kecepatan dan ketepatan berhitung tanpa alat bantu.",
   "kaitan": "Berguna saat memeriksa anggaran, jumlah barang, atau data sederhana.",
   "baca": "Jika banyak yang kosong, latih tempo. Jika banyak yang salah, latih urutan operasi.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "hitung-b": {
   "lihat": "Kecepatan dan ketepatan berhitung tanpa alat bantu.",
   "kaitan": "Berguna saat memeriksa anggaran, jumlah barang, atau data sederhana.",
   "baca": "Jika banyak yang kosong, latih tempo. Jika banyak yang salah, latih urutan operasi.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "kuantitatif-a": {
   "lihat": "Kemampuan mengubah soal cerita menjadi hitungan.",
   "kaitan": "Membantu menyusun rencana, anggaran, dan laporan kinerja.",
   "baca": "Periksa apakah salahnya di cara membaca soal atau di hitungannya.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "kuantitatif-b": {
   "lihat": "Kemampuan mengubah soal cerita menjadi hitungan.",
   "kaitan": "Membantu menyusun rencana, anggaran, dan laporan kinerja.",
   "baca": "Periksa apakah salahnya di cara membaca soal atau di hitungannya.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "deret-huruf": {
   "lihat": "Kemampuan menemukan aturan di balik susunan huruf atau angka.",
   "kaitan": "Melatih kebiasaan mencari pola pada data dan kejadian.",
   "baca": "Lihat jenis pola yang sering terlewat, lalu latih jenis itu dulu.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "deret-angka": {
   "lihat": "Kemampuan menemukan aturan di balik susunan huruf atau angka.",
   "kaitan": "Melatih kebiasaan mencari pola pada data dan kejadian.",
   "baca": "Lihat jenis pola yang sering terlewat, lalu latih jenis itu dulu.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "pola-gambar": {
   "lihat": "Penalaran lewat gambar, tanpa bergantung pada bahasa.",
   "kaitan": "Menunjukkan cara Anda menghadapi masalah yang belum pernah dilihat.",
   "baca": "Perhatikan apakah aturan baris atau kolom yang sering terlewat.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "logis-1": {
   "lihat": "Kemampuan menarik kesimpulan yang sah dari pernyataan.",
   "kaitan": "Keputusan kerja yang baik berangkat dari keterangan yang ada, bukan dari dugaan.",
   "baca": "Jawaban salah sering terjadi karena memakai pengetahuan sendiri, bukan keterangan soal.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "logis-2": {
   "lihat": "Kemampuan menarik kesimpulan yang sah dari pernyataan.",
   "kaitan": "Keputusan kerja yang baik berangkat dari keterangan yang ada, bukan dari dugaan.",
   "baca": "Jawaban salah sering terjadi karena memakai pengetahuan sendiri, bukan keterangan soal.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "logis-3": {
   "lihat": "Kemampuan menarik kesimpulan yang sah dari pernyataan.",
   "kaitan": "Keputusan kerja yang baik berangkat dari keterangan yang ada, bukan dari dugaan.",
   "baca": "Jawaban salah sering terjadi karena memakai pengetahuan sendiri, bukan keterangan soal.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "analitik": {
   "lihat": "Kemampuan memegang beberapa syarat sekaligus lalu menyimpulkannya.",
   "kaitan": "Mirip dengan menyusun jadwal atau penugasan yang punya banyak syarat.",
   "baca": "Banyak soal kosong berarti waktu menjadi kendala. Buat tabel sebelum menjawab.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "hafalan": {
   "lihat": "Daya ingat jangka pendek.",
   "kaitan": "Membantu mengingat arahan, nama, dan rincian pekerjaan.",
   "baca": "Lihat apakah salahnya menumpuk pada satu kelompok kata.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "teknikal": {
   "lihat": "Pemahaman ruang, jarak, kecepatan, dan cara kerja alat.",
   "kaitan": "Paling berguna bagi pelamar formasi teknis.",
   "baca": "Nilainya berdiri sendiri dan tidak dibandingkan dengan peta kompetensi tujuan ini.",
   "bukan": "Menilai kepribadian atau peluang lulus."
  },
  "gaya-kerja": {
   "lihat": "Kebiasaan kerja yang lebih sering Anda pilih, dalam 10 aspek.",
   "kaitan": "Membantu mengenali cara kerja Anda dan hal yang perlu dijaga saat bertugas.",
   "baca": "Angka menunjukkan mana yang lebih Anda dahulukan, bukan mana yang lebih baik.",
   "bukan": "Menilai benar atau salah, atau menentukan layak tidaknya Anda."
  },
  "gaya-perilaku": {
   "lihat": "Kecenderungan perilaku: Dominan, Interaktif, Stabil, atau Cermat.",
   "kaitan": "Memberi bahan cerita diri untuk wawancara kerja.",
   "baca": "Gaya yang paling tinggi adalah yang paling mudah Anda pakai. Gaya lain tetap bisa dilatih.",
   "bukan": "Menilai benar atau salah, atau menentukan layak tidaknya Anda."
  },
  "wartegg": {
   "lihat": "Kelengkapan gambar sesuai petunjuk. Gambar tidak dinilai.",
   "kaitan": "Membiasakan diri dengan bentuk tesnya, supaya tidak canggung saat psikotes sungguhan.",
   "baca": "Gunakan daftar cek untuk memeriksa sendiri. Siapkan cerita singkat tentang gambar Anda.",
   "bukan": "Menafsirkan sifat atau kondisi kejiwaan."
  },
  "orang": {
   "lihat": "Kelengkapan gambar sesuai petunjuk. Gambar tidak dinilai.",
   "kaitan": "Membiasakan diri dengan bentuk tesnya, supaya tidak canggung saat psikotes sungguhan.",
   "baca": "Gunakan daftar cek untuk memeriksa sendiri. Siapkan cerita singkat tentang gambar Anda.",
   "bukan": "Menafsirkan sifat atau kondisi kejiwaan."
  },
  "pohon": {
   "lihat": "Kelengkapan gambar sesuai petunjuk. Gambar tidak dinilai.",
   "kaitan": "Membiasakan diri dengan bentuk tesnya, supaya tidak canggung saat psikotes sungguhan.",
   "baca": "Gunakan daftar cek untuk memeriksa sendiri. Siapkan cerita singkat tentang gambar Anda.",
   "bukan": "Menafsirkan sifat atau kondisi kejiwaan."
  }
 },
 "gaya": {
  "Ketelitian": [
   [
    "Anda lebih suka melihat gambaran besar daripada memeriksa rincian.",
    "Cepat menangkap inti pekerjaan, tetapi kesalahan kecil pada data bisa terlewat.",
    "Pakai daftar cek sebelum menyerahkan pekerjaan."
   ],
   [
    "Anda teliti saat tugas menuntutnya, dan melonggar pada hal yang terasa biasa.",
    "Cukup untuk banyak tugas. Tugas rutin justru paling sering menyimpan kesalahan.",
    "Pakai standar pemeriksaan yang sama untuk tugas mudah dan sulit."
   ],
   [
    "Rincian adalah hal pertama yang Anda perhatikan. Anda tidak tenang sebelum semuanya diperiksa.",
    "Modal kuat untuk mengelola data, dokumen, dan laporan.",
    "Tetapkan batas waktu pemeriksaan supaya pekerjaan tidak tertunda."
   ]
  ],
  "Kepatuhan pada aturan": [
   [
    "Anda lebih nyaman dengan keleluasaan daripada prosedur yang kaku.",
    "Instansi bekerja dengan prosedur tertulis. Jalan pintas bisa menjadi temuan pemeriksaan.",
    "Pelajari alasan di balik prosedur, supaya terasa masuk akal."
   ],
   [
    "Anda mengikuti aturan yang alasannya Anda pahami.",
    "Membantu saat prosedur perlu dijelaskan kepada orang lain.",
    "Pisahkan mana prosedur wajib dan mana yang boleh disesuaikan."
   ],
   [
    "Anda berpegang teguh pada prosedur dan merasa aman saat aturannya jelas.",
    "Sejalan dengan tertib administrasi. Tantangannya muncul saat aturan belum mengatur keadaan baru.",
    "Latih mengusulkan perbaikan prosedur, bukan hanya menjalankannya."
   ]
  ],
  "Keteraturan": [
   [
    "Anda luwes dan tidak terpaku pada susunan atau jadwal.",
    "Mudah menyesuaikan diri, tetapi tugas yang berjalan bersamaan mudah tercecer.",
    "Gunakan satu daftar tugas dan tenggat yang dibuka setiap pagi."
   ],
   [
    "Anda rapi pada hal yang penting dan longgar pada sisanya.",
    "Seimbang untuk kerja harian. Pastikan tenggat selalu masuk kelompok penting.",
    "Tinjau jadwal mingguan setiap Jumat."
   ],
   [
    "Anda bekerja dengan susunan dan jadwal yang tertata.",
    "Memudahkan mengelola arsip, jadwal, dan pelaporan.",
    "Siapkan waktu cadangan untuk tugas mendadak."
   ]
  ],
  "Kemandirian": [
   [
    "Anda lebih nyaman bekerja dengan arahan yang jelas.",
    "Cocok pada awal masa kerja. Lama-lama Anda diharapkan bergerak tanpa menunggu.",
    "Datang dengan usulan jawaban, bukan hanya pertanyaan."
   ],
   [
    "Anda mandiri pada tugas yang dikenal dan mencari arahan pada tugas baru.",
    "Wajar untuk pegawai baru yang masih mendapat bimbingan.",
    "Ambil satu tugas kecil untuk diselesaikan sendiri setiap minggu."
   ],
   [
    "Anda terbiasa menyelesaikan pekerjaan tanpa pengawasan.",
    "Membantu saat pengawasan terbatas, misalnya di unit kecil atau daerah.",
    "Tetap laporkan kemajuan, supaya atasan tidak kehilangan informasi."
   ]
  ],
  "Ketenangan emosi": [
   [
    "Perasaan Anda mudah terlihat saat situasi menekan.",
    "Keluhan masyarakat atau rekan bisa terasa berat bila langsung ditanggapi dengan perasaan.",
    "Latih jeda beberapa detik sebelum menanggapi."
   ],
   [
    "Anda umumnya terkendali, dan sesekali terbawa saat tekanan tinggi.",
    "Cukup untuk situasi biasa. Hari yang padat perlu persiapan lebih.",
    "Kenali pemicu Anda, lalu siapkan kalimat netral."
   ],
   [
    "Anda memilih tetap tenang di bawah tekanan.",
    "Mendukung layanan yang tenang. Hasil ini berasal dari pilihan Anda sendiri, bukan pengamatan.",
    "Sampaikan juga empati, supaya tenang tidak terbaca dingin."
   ]
  ],
  "Kerja sama": [
   [
    "Anda tidak bergantung pada kelompok saat bekerja.",
    "Hampir semua layanan melibatkan beberapa unit, jadi koordinasi tetap diperlukan.",
    "Kabari rekan setiap kali tugas Anda memengaruhi pekerjaan mereka."
   ],
   [
    "Anda seimbang antara bekerja dalam tim dan bekerja sendiri.",
    "Cocok untuk pekerjaan yang bergantian antara tugas sendiri dan tugas tim.",
    "Sepakati pembagian tugas sejak awal."
   ],
   [
    "Anda sangat berorientasi pada tim dan menjaga kebersamaan.",
    "Suasana kerja lancar. Risikonya, Anda segan berbeda pendapat.",
    "Latih menyampaikan pendapat berbeda dengan alasan yang jelas."
   ]
  ],
  "Semangat berprestasi": [
   [
    "Anda puas dengan target yang wajar.",
    "Kerja stabil dan tidak mudah lelah, tetapi seleksi menuntut dorongan lebih.",
    "Tetapkan satu target latihan mingguan yang bisa diukur."
   ],
   [
    "Anda mengejar target bila terasa bermakna.",
    "Baik untuk karier panjang. Kaitkan target dengan alasan Anda memilih formasi ini.",
    "Tulis alasan itu dalam tiga kalimat. Berguna juga untuk wawancara."
   ],
   [
    "Anda terdorong melampaui target.",
    "Membantu mengejar sasaran kinerja dan bertahan dalam seleksi yang panjang.",
    "Jaga agar mengejar jumlah tidak mengurangi mutu."
   ]
  ],
  "Pengambilan keputusan": [
   [
    "Anda berhati-hati dan suka meminta pendapat sebelum memutuskan.",
    "Aman untuk keputusan berisiko. Layanan yang perlu cepat bisa tertunda.",
    "Latih keputusan kecil dengan batas waktu 5 menit."
   ],
   [
    "Anda memutuskan setelah informasinya terasa cukup.",
    "Sejalan dengan pekerjaan yang butuh dasar data.",
    "Tentukan sejak awal informasi apa yang wajib ada."
   ],
   [
    "Anda berani dan cepat memutuskan.",
    "Berguna saat keadaan mendesak. Risikonya, ada informasi yang terlewat.",
    "Sebelum memutuskan, tulis satu alasan yang menentangnya."
   ]
  ],
  "Kecepatan kerja": [
   [
    "Anda memilih bekerja dengan tempo tenang.",
    "Baik untuk tugas yang butuh kedalaman. Tes berwaktu akan terasa berat.",
    "Latih Kraepelin dan Hitung cepat secara rutin."
   ],
   [
    "Anda menyesuaikan tempo dengan kebutuhan.",
    "Cocok untuk pekerjaan yang temponya berubah-ubah.",
    "Tentukan tempo sejak awal tugas, bukan di tengah."
   ],
   [
    "Anda suka tempo cepat dan tidak menunda.",
    "Membantu saat pekerjaan menumpuk, asal hasilnya tetap diperiksa.",
    "Sisihkan 10% waktu untuk memeriksa ulang."
   ]
  ],
  "Kepemimpinan": [
   [
    "Anda lebih nyaman mengikuti arahan daripada memimpin.",
    "Cocok untuk peran pelaksana. Peran koordinasi memerlukan latihan bicara.",
    "Ambil peran moderator dalam kelompok belajar."
   ],
   [
    "Anda mau memimpin bila diminta.",
    "Cukup untuk memimpin tugas kecil saat dibutuhkan.",
    "Tawarkan diri memimpin satu kegiatan kecil setiap bulan."
   ],
   [
    "Anda punya dorongan kuat untuk memimpin.",
    "Membantu saat memimpin tim. Beri ruang bagi orang lain untuk berpendapat.",
    "Latih mendengar sampai selesai sebelum mengarahkan."
   ]
  ]
 },
 "pola": [
  [
   "Cara menyelesaikan pekerjaan",
   "Ketelitian",
   "Kecepatan kerja",
   "Anda mendahulukan mutu. Pekerjaan jarang kembali karena salah, tetapi tenggat bisa terasa sempit. Tentukan sejak awal kapan hasil dianggap cukup.",
   "Anda menyesuaikan tempo dengan bobot pekerjaan. Ini memudahkan berpindah tugas, asalkan Anda memutuskan dari awal mana yang harus teliti dan mana yang harus cepat.",
   "Anda mendahulukan selesai lebih dulu. Pekerjaan cepat bergerak, tetapi kesalahan kecil bisa lolos. Sisihkan waktu untuk satu kali pemeriksaan sebelum menyerahkan."
  ],
  [
   "Cara mengambil keputusan",
   "Kepatuhan pada aturan",
   "Pengambilan keputusan",
   "Anda mencari pegangan aturan sebelum memutuskan. Keputusan Anda mudah dipertanggungjawabkan. Saat aturannya belum jelas, Anda cenderung menunda atau bertanya dulu.",
   "Anda memakai aturan sebagai pagar, lalu memutuskan sendiri di dalamnya. Pastikan alasan setiap keputusan tetap tertulis.",
   "Anda nyaman memutuskan walau keterangannya belum lengkap. Ini berguna dalam keadaan mendesak. Risikonya, prosedur terlewat, jadi periksa dasar aturannya sebelum bertindak."
  ],
  [
   "Cara bekerja dengan orang lain",
   "Kemandirian",
   "Kerja sama",
   "Anda paling lancar ketika memegang tugas sendiri. Orang lain bisa mengira Anda tertutup, padahal Anda sedang fokus. Beri kabar singkat secara rutin.",
   "Anda bisa bekerja sendiri maupun bersama tim. Sepakati sejak awal bagian mana yang dikerjakan bersama.",
   "Anda mendapat tenaga dari kerja bersama dan menjaga hubungan baik. Risikonya, Anda segan berbeda pendapat. Latih menyampaikan keberatan dengan alasan."
  ],
  [
   "Cara mengambil peran",
   "Kepemimpinan",
   "Keteraturan",
   "Anda lebih tertarik menggerakkan orang daripada mengurus susunan kerja. Dampingi diri dengan daftar tugas, supaya arahan Anda bisa dijalankan.",
   "Anda bisa mengarahkan orang sekaligus menjaga susunan kerja. Pilih satu peran utama di setiap kegiatan, supaya tidak memikul semuanya.",
   "Anda memengaruhi tim lewat susunan kerja yang rapi, bukan lewat tampil di depan. Peran ini penting, tetapi sering tidak terlihat. Latih menyampaikan hasil kerja Anda."
  ],
  [
   "Dorongan dan ketenangan",
   "Semangat berprestasi",
   "Ketenangan emosi",
   "Dorongan mengejar hasil lebih menonjol daripada kebiasaan menenangkan diri. Anda bisa cepat maju, tetapi kegagalan terasa berat. Siapkan cara memulihkan diri sesudah hasil yang mengecewakan.",
   "Anda mengejar hasil tanpa mudah terguncang. Pertahankan dengan target yang bisa diukur dan waktu istirahat yang tetap.",
   "Anda tenang saat keadaan sulit. Orang lain merasa aman bekerja dengan Anda. Risikonya, Anda cepat puas, jadi tetapkan target yang sedikit di atas kebiasaan."
  ]
 ],
 "tanya": {
  "Ketelitian": "Ceritakan saat Anda menemukan kesalahan kecil yang berdampak besar pada pekerjaan. Apa yang Anda lakukan?",
  "Kepatuhan pada aturan": "Apa yang Anda lakukan bila atasan meminta jalan pintas yang tidak sesuai prosedur?",
  "Keteraturan": "Bagaimana Anda mengatur beberapa tugas dengan tenggat yang sama?",
  "Kemandirian": "Ceritakan pekerjaan yang Anda selesaikan tanpa bimbingan. Kapan Anda memutuskan untuk bertanya?",
  "Ketenangan emosi": "Seorang warga marah karena layanan terlambat. Apa yang Anda lakukan pada menit pertama?",
  "Kerja sama": "Ceritakan perbedaan pendapat dalam tim. Bagaimana kalian mencapai keputusan?",
  "Semangat berprestasi": "Mengapa Anda memilih formasi ini, dan apa ukuran keberhasilan Anda dalam lima tahun?",
  "Pengambilan keputusan": "Ceritakan keputusan sulit yang Anda ambil saat keterangannya belum lengkap. Apa alasannya?",
  "Kecepatan kerja": "Pekerjaan mendadak datang saat tugas lain belum selesai. Apa yang Anda dahulukan?",
  "Kepemimpinan": "Ceritakan saat Anda memimpin orang yang lebih senior. Bagaimana Anda mendapat dukungan mereka?"
 },
 "disc": {
  "D": {
   "nama": "Dominan",
   "sifat": "tegas dan mengejar hasil",
   "modal": "berani mengambil peran",
   "jaga": "mendengar sampai selesai"
  },
  "I": {
   "nama": "Interaktif",
   "sifat": "ramah dan mudah mencairkan suasana",
   "modal": "luwes melayani dan bekerja sama",
   "jaga": "menuntaskan rincian pekerjaan"
  },
  "S": {
   "nama": "Stabil",
   "sifat": "sabar dan menjaga suasana tetap rukun",
   "modal": "telaten pada tugas jangka panjang",
   "jaga": "berani bersikap ketika pendapat terbelah"
  },
  "C": {
   "nama": "Cermat",
   "sifat": "teliti, berhati-hati, dan mengutamakan mutu",
   "modal": "kuat memeriksa data dan aturan",
   "jaga": "menutup analisis tepat waktu"
  }
 },
 "latih": {
  "logis": "Buat tabel atau urutan sebelum membaca pilihan jawaban. Lewati soal yang polanya belum terlihat dalam dua menit.",
  "verbal": "Catat lima kata baru setiap hari, lalu pakai dalam kalimat sendiri.",
  "teliti": "Kurangi tempo sedikit sampai jawaban salah berkurang, baru tambah lagi.",
  "tahan": "Latih durasi lengkap tiga kali seminggu, dengan tempo awal sedikit lebih pelan.",
  "pola": "Tulis selisih antarsuku setiap kali bertemu deret. Kenali jenis pola yang sering terlewat.",
  "angka": "Latih urutan operasi dan pecahan 10 menit setiap hari.",
  "ingat": "Kelompokkan daftar menjadi tiga atau empat bagian, lalu ulangi tanpa melihat.",
  "umum": "Baca satu bidang setiap minggu: sejarah, geografi, ilmu alam, atau ekonomi."
 },
 "tidak_diukur": "Kejujuran, integritas, dan semangat melayani. Siapkan lewat rekam jejak dan latihan wawancara.",
 "bidang": "pekerjaan"
}'::jsonb, 90, false)
on conflict (kode, versi) do nothing;
-- Nama tes yang dikenal ditaruh di depan judul. Judul yang sudah pernah diubah admin tidak disentuh.
update public.psikotes_tes t set nama = v.baru, deskripsi = v.ket from (values
  ('pola-gambar', 'Pola gambar', 'Sejenis CFIT: pola gambar', 'Lengkapi pola visual'),
  ('gaya-kerja', 'Gaya kerja', 'Model PAPI Kostick: gaya kerja', 'Pilih satu dari dua pernyataan'),
  ('gaya-perilaku', 'Gaya perilaku', 'Model DISC: gaya perilaku', 'Pilih yang paling sesuai dan paling tidak sesuai'),
  ('wartegg', 'Melengkapi gambar', 'Model Wartegg: melengkapi gambar', 'Lanjutkan garis di delapan kotak'),
  ('orang', 'Menggambar orang', 'Model DAP: menggambar orang', 'Panduan, waktu, dan cek mandiri'),
  ('pohon', 'Menggambar pohon', 'Model BAUM: menggambar pohon', 'Panduan, waktu, dan cek mandiri')) v(id, lama, baru, ket) where t.id = v.id and t.nama = v.lama;
commit;
select (select count(*) from public.psikotes_peta) kaitan_tes, (select count(*) from public.psikotes_tujuan) tujuan, (select count(*) from public.psikotes_tujuan where terbit) tampil_ke_peserta;
