-- Membatalkan v3.32. Soal, paket, materi, skor, dan akses tidak terpengaruh.
begin;
drop function if exists public.taksonomi_publik(text);
drop function if exists public.admin_simpan_klasifikasi(text, jsonb);
drop table if exists public.klasifikasi;
drop table if exists public.taksonomi;
commit;
notify pgrst, 'reload schema';
