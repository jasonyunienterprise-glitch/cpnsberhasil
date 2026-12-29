-- Membatalkan v3.43. Paket, soal, ulasan, akses, sesi, dan nilai tidak tersentuh.
-- Yang hilang: antrean notifikasi ulasan, hasil pindai, keputusan kesamaan, status kasus Kotak Masuk.
begin;
do $c$ begin execute $j$select cron.unschedule(jobid) from cron.job where jobname = 'cpns-ulasan-telegram'$j$; exception when others then null; end $c$;
drop trigger if exists ulasan_tg on public.ulasan;
do $$ declare f text; begin for f in select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname in
  ('katalog_tambahan', '_bersihkan_komentar', '_teks_ulasan', '_ulasan_antre', 'ulasan_tg_proses', 'admin_ulasan_kirim', 'admin_ulasan_kirim_ulang', 'admin_ulasan_kirim_atur', '_norma_soal', '_kunci_gambar', '_negasi', '_angka', '_sketsa', '_sidik',
   '_segarkan_sidik', '_versi_paket', '_beda_soal', '_pasangan_paket', 'admin_pindai_paket', 'admin_pindai_gagal', 'admin_kesamaan', 'admin_banding_paket', 'admin_cek_kesamaan', 'admin_putuskan_kesamaan', 'admin_catat_klasifikasi',
   '_kasus_sumber', 'admin_kotak_masuk', 'admin_kasus_atur', 'admin_kesiapan', 'admin_salin_acara') loop execute 'drop function ' || f; end loop; end $$;
drop table if exists public.kasus_admin, public.keputusan_kemiripan, public.soal_mirip, public.pindai_paket, public.sidik_soal, public.notif_ulasan;
alter table public.live_atur drop column if exists tg_lapor_ulasan;
notify pgrst, 'reload schema';
commit;
