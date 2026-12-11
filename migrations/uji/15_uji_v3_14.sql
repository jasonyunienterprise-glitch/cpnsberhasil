-- Uji migrasi v3.14 (follow up WhatsApp)
\set ON_ERROR_STOP on
set client_min_messages = warning;
create or replace function pg_temp.sebagai(p uuid) returns void language sql as $$ select set_config('uji.uid', coalesce(p::text, ''), false) $$;

\echo '71. admin_followup: hanya admin; peserta ditolak'
do $$ declare adm uuid := (select id from public.profiles where email = 'admin@uji.id');
  psr uuid := (select id from public.profiles where not is_admin order by created_at limit 1); j json; ok boolean := false;
begin
  perform pg_temp.sebagai(psr);
  begin perform public.admin_followup(null); exception when others then ok := sqlerrm like '%KHUSUS_ADMIN%'; end;
  assert ok, 'peserta harus ditolak';
  perform pg_temp.sebagai(adm);
  j := public.admin_followup(null);
  assert json_array_length(j) = (select count(*) from public.profiles where not is_admin), 'semua peserta non-admin';
  assert not exists (select 1 from json_array_elements(j) e where e->>'email' = 'admin@uji.id'), 'admin tidak ikut';
end $$;

\echo '72. admin_followup per paket: satu baris per peserta walau ada hasil diarsipkan; skor hanya bila selesai'
do $$ declare adm uuid := (select id from public.profiles where email = 'admin@uji.id'); t uuid; u uuid; j json; n int;
begin
  select tryout_id, user_id into t, u from public.attempts where status = 'selesai' limit 1;
  insert into public.attempts (tryout_id, user_id, mulai, batas, selesai, jawaban, total, status)
    values (t, u, now() - interval '9 days', now() - interval '9 days', now() - interval '9 days', '{}', 1, 'diarsipkan');
  perform pg_temp.sebagai(adm);
  j := public.admin_followup(t);
  select count(*) into n from json_array_elements(j) e where (e->>'id')::uuid = u;
  assert n = 1, 'duplikat baris peserta: ' || n;
  assert (select (e->>'to_total')::int from json_array_elements(j) e where (e->>'id')::uuid = u)
       = (select total from public.attempts where tryout_id = t and user_id = u and status = 'selesai'), 'skor = hasil aktif';
  assert not exists (select 1 from json_array_elements(j) e where e->>'to_total' is not null and e->>'to_selesai' is null), 'skor tanpa selesai';
  delete from public.attempts where tryout_id = t and user_id = u and status = 'diarsipkan';
end $$;

\echo '73. admin_followup_tandai: kirim, status, catatan tercatat di riwayat; data lain tidak berubah'
do $$ declare adm uuid := (select id from public.profiles where email = 'admin@uji.id');
  psr uuid := (select id from public.profiles where not is_admin order by created_at limit 1);
  sk text := (select md5(string_agg(a::text, ',' order by id)) from public.attempts a);
begin
  perform pg_temp.sebagai(adm);
  perform public.admin_followup_tandai(psr, p_kirim => true, p_template => 'Sambutan', p_pesan => 'Halo');
  assert (select status from public.followup_wa where user_id = psr) = 'dihubungi';
  perform public.admin_followup_tandai(psr, p_status => 'dibalas');
  perform public.admin_followup_tandai(psr, p_catatan => 'minta info SKB');
  assert (select jumlah from public.followup_wa where user_id = psr) = 1;
  assert (select count(*) from public.followup_riwayat where user_id = psr) = 3, 'riwayat 3';
  assert sk = (select md5(string_agg(a::text, ',' order by id)) from public.attempts a), 'attempts tidak berubah';
  assert (select count(*) from public.followup_template) = 4, 'template bawaan 4';
end $$;

\echo 'SEMUA UJI v3.14 LULUS'
