-- v3.8 — Hapus catatan "(Lihat gambar: nama-file.png)" dari teks soal.
-- Catatan itu terbawa dari file Excel dan sempat tampil ke peserta di antara soal dan pilihan jawaban.
-- Gambar soal tidak terpengaruh: gambar disimpan di kolom "gambar", bukan di teks soal.
-- Aman dijalankan berulang kali.

-- 1) (Opsional) lihat dulu soal yang akan dibersihkan:
-- select t.judul, q.nomor, q.soal, q.gambar
--   from public.questions q join public.tryouts t on t.id = q.tryout_id
--  where q.soal ~* '\(\s*lihat\s+gambar\s*:'
--  order by t.judul, q.nomor;

-- 2) Bersihkan
update public.questions
   set soal = btrim(regexp_replace(
                regexp_replace(soal, '[ \t]*\(\s*lihat\s+gambar\s*:[^)\n]*\)[ \t]*', ' ', 'gi'),
                '[ \t]+(\n|$)', '\1', 'g'), E' \t\n')
 where soal ~* '\(\s*lihat\s+gambar\s*:';

-- 3) Soal yang menyebut gambar tapi kolom gambarnya masih kosong (perlu diisi lewat import ulang):
select t.judul, q.nomor, q.subtes, left(q.soal, 80) as soal
  from public.questions q join public.tryouts t on t.id = q.tryout_id
 where coalesce(q.gambar, '') = ''
   and q.soal ~* '\m(gambar|tabel|grafik|diagram|figur)\M'
 order by t.judul, q.nomor;
