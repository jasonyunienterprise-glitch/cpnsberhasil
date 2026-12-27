-- Membatalkan v3.33. PERHATIAN: soal dan hasil latihan psikotes ikut terhapus. Try out, skor, ranking, dan akses tidak terpengaruh.
begin;
drop function if exists public.admin_psikotes_hasil(text, text, int), public.admin_psikotes_soal(bigint, text, jsonb, text, text, boolean), public.admin_psikotes_tes(text, jsonb),
  public.psikotes_selesai(uuid, jsonb), public.psikotes_lihat(uuid), public.psikotes_mulai(text, int), public.psikotes_daftar(), public._psikotes_benar(text, text), public._psikotes_akses(uuid, boolean);
drop table if exists public.psikotes_hasil;
drop table if exists public.psikotes_soal;
drop table if exists public.psikotes_tes;
commit;
notify pgrst, 'reload schema';
