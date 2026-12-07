-- Uji migrasi v3.8 (hapus catatan "(Lihat gambar: ...)" dari teks soal)
\set ON_ERROR_STOP on
set client_min_messages = warning;
\echo '33. Catatan "(Lihat gambar: …)" terhapus dari teks soal, teks lain utuh'
do $$ declare t uuid; a text; b text; c text; begin
  select id into t from public.tryouts limit 1;
  update public.questions set soal = 'Carilah pengganti tanda tanya!' || chr(10) || '(Lihat gambar: TIU_Analogi_TO01_1.png)' where tryout_id = t and nomor = 1;
  update public.questions set soal = 'Perhatikan gambar (lihat GAMBAR : a b.jpg) berikut.' where tryout_id = t and nomor = 2;
  update public.questions set soal = 'Soal biasa tanpa catatan (A dan B).' where tryout_id = t and nomor = 3;
end $$;
\i ../v3_8_bersihkan_catatan_gambar.sql
\i ../v3_8_bersihkan_catatan_gambar.sql
do $$ declare t uuid; begin
  select id into t from public.tryouts limit 1;
  assert (select soal from public.questions where tryout_id = t and nomor = 1) = 'Carilah pengganti tanda tanya!', 'baris catatan terhapus';
  assert (select soal from public.questions where tryout_id = t and nomor = 2) = 'Perhatikan gambar berikut.', 'catatan di tengah kalimat';
  assert (select soal from public.questions where tryout_id = t and nomor = 3) = 'Soal biasa tanpa catatan (A dan B).', 'soal lain tidak berubah';
end $$;
\echo 'SEMUA UJI v3.8 LULUS'
