-- Uji migrasi v3.39 (audit bank soal psikotes).
\set ON_ERROR_STOP on
set client_min_messages = warning;
create or replace function pg_temp.sebagai(n int) returns void language sql as $$ select set_config('uji.uid', case n when 0 then '' when 99 then '00000000-0000-0000-0000-0000000000ad' else '33000000-0000-0000-0000-00000000000' || n end, false) $$;
create or replace function pg_temp.galat(q text) returns text language plpgsql as $$ begin execute q; return 'TIDAK ADA GALAT'; exception when others then return sqlerrm; end $$;
insert into auth.users (id, email, raw_user_meta_data) values ('33000000-0000-0000-0000-000000000002', 'ps2@uji.id', '{"full_name":"Ps 2"}') on conflict do nothing;
insert into public.psikotes_tes (id, grup, nama, jenis, menit, gratis, aktif, urutan, pengaturan) values ('v-pil', 'G', 'Versi', 'pilihan', 10, true, true, 9, '{"batas":{"skor":[60,80]}}');
insert into public.psikotes_soal (tes_id, nomor, soal, opsi, kunci, pembahasan, cek) values ('v-pil', 1, 'lama1', '["a","b"]', 'A', '', true), ('v-pil', 2, 'lama2', '["a","b"]', 'B', '', false), ('v-pil', 3, 'tanpa kunci', '["a","b"]', null, '', false);

\echo '1031. Riwayat, cadangan, dan fungsi admin tertutup untuk peserta'
do $$ begin
  assert (select bool_and(relrowsecurity) from pg_class where relname in ('psikotes_soal', 'psikotes_soal_versi', 'cadangan_psikotes_soal_v3_39'));
  assert not has_table_privilege('authenticated', 'public.cadangan_psikotes_soal_v3_39', 'select') and not has_table_privilege('anon', 'public.psikotes_soal_versi', 'select') and not has_table_privilege('authenticated', 'public.psikotes_soal_versi', 'insert');
  assert not has_function_privilege('authenticated', 'public._psikotes_soal_pada(text,timestamptz)', 'execute') and not has_function_privilege('anon', 'public.admin_psikotes_audit(bigint,text,jsonb)', 'execute');
  perform pg_temp.sebagai(2);
  assert pg_temp.galat(format('select public.admin_psikotes_audit(%s, ''benar'')', (select id from public.psikotes_soal where tes_id = 'v-pil' and nomor = 1))) = 'KHUSUS_ADMIN';
end $$;

-- perubahan di bawah ini berjalan di transaksi terpisah, seperti di produksi (waktu now() berbeda)
create temp table t (k text primary key, id uuid, j jsonb);
select pg_temp.sebagai(2);
insert into t select 'selesai', (public.psikotes_mulai('v-pil')->>'id')::uuid;
update t set j = public.psikotes_selesai(id, '{"1":"A","2":"A"}')::jsonb where k = 'selesai';
insert into t select 'jalan', (public.psikotes_mulai('v-pil')->>'id')::uuid;
select pg_sleep(0.01), pg_temp.sebagai(99);
select public.admin_psikotes_audit(id, 'simpan', '{"soal":"baru1","opsi":["a","b"],"kunci":"B","pembahasan":"p1","verifikasi":true}') from public.psikotes_soal where tes_id = 'v-pil' and nomor = 1 \g /dev/null
select public.admin_psikotes_audit(id, 'simpan', '{"soal":"baru3","opsi":["a","b"],"kunci":"A","pembahasan":"p3"}') from public.psikotes_soal where tes_id = 'v-pil' and nomor = 3 \g /dev/null
select pg_sleep(0.01), pg_temp.sebagai(2);

\echo '1032. Hasil selesai tidak berubah: soal, kunci, nilai, dan jumlahnya tetap yang lama'
do $$ declare b jsonb := public.psikotes_lihat((select id from t where k = 'selesai'))::jsonb; a jsonb := (select j from t where k = 'selesai'); begin
  assert b->'hasil' = a->'hasil' and jsonb_array_length(b->'soal') = 2, b::text;
  assert b->'soal'->0->>'soal' = 'lama1' and b->'soal'->0->>'kunci' = 'A' and (b->'soal'->0->>'benar')::boolean and (b->'soal'->0->>'diperbarui')::boolean and not (b->'soal'->1->>'diperbarui')::boolean, b::text;
end $$;

\echo '1033. Pengerjaan yang sedang berjalan memakai soal dan kunci saat dimulai; pengerjaan baru memakai isi baru'
do $$ declare m jsonb := public.psikotes_mulai('v-pil')::jsonb; a jsonb; begin
  assert (m->>'id')::uuid = (select id from t where k = 'jalan') and m->'soal'->0->>'soal' = 'lama1' and jsonb_array_length(m->'soal') = 2, m::text;
  a := public.psikotes_selesai((m->>'id')::uuid, '{"1":"A","2":"B","3":"A"}'); assert a->'hasil'->>'skor' = '100' and a->'hasil'->>'jumlah' = '2', a::text;
  m := public.psikotes_mulai('v-pil')::jsonb; assert m->'soal'->0->>'soal' = 'baru1' and jsonb_array_length(m->'soal') = 3 and m::text !~ 'kunci|pembahasan', m::text;
  a := public.psikotes_selesai((m->>'id')::uuid, '{"1":"B","2":"B","3":"A"}'); assert a->'hasil'->>'skor' = '100' and a->'soal'->0->>'pembahasan' = 'p1', a::text;
end $$;

\echo '1034. Tindakan admin: status, bentrok versi, nonaktif, pulihkan, rekomendasi'
do $$ declare i bigint := (select id from public.psikotes_soal where tes_id = 'v-pil' and nomor = 1); r json; m json; begin
  perform pg_temp.sebagai(99);
  assert (select status = 'REVISED_VERIFIED' and versi = 2 and not cek and diperiksa is not null from public.psikotes_soal where id = i);
  assert pg_temp.galat(format('select public.admin_psikotes_audit(%s, ''benar'', ''{"versi":1}'')', i)) = 'SOAL_BERUBAH';
  assert pg_temp.galat(format('select public.admin_psikotes_audit(%s, ''saran'')', i)) = 'SARAN_TIDAK_ADA';
  assert pg_temp.galat(format('select public.admin_psikotes_audit(%s, ''simpan'', ''{"soal":"x","opsi":["a","b"],"kunci":"E"}'')', i)) = 'KUNCI_TIDAK_VALID';
  assert pg_temp.galat(format('select public.admin_psikotes_audit(%s, ''hapus'')', i)) = 'AKSI_TIDAK_DIKENAL';
  r := public.admin_psikotes_audit(i, 'nonaktif'); assert not (r->>'aktif')::boolean;
  perform pg_temp.sebagai(2); m := public.psikotes_mulai('v-pil'); assert json_array_length(m->'soal') = 2;
  assert (select (x->>'jumlah')::int from json_array_elements(public.psikotes_daftar()->'tes') x where x->>'id' = 'v-pil') = 2;
  perform pg_temp.sebagai(99); r := public.admin_psikotes_audit(i, 'aktif'); assert (r->>'aktif')::boolean;
  r := public.admin_psikotes_audit(i, 'pulihkan', json_build_object('arsip', (select id from public.psikotes_soal_versi where soal_id = i order by id limit 1))::jsonb);
  assert r->>'soal' = 'lama1' and r->>'kunci' = 'A' and r->>'status' = 'NEEDS_MANUAL_REVIEW' and (r->>'cek')::boolean, r::text;
  update public.psikotes_soal set saran = '{"soal":"saran1","kunci":"B"}' where id = i;
  r := public.admin_psikotes_audit(i, 'saran'); assert r->>'soal' = 'saran1' and r->>'kunci' = 'B' and r->'opsi'->>0 = 'a' and r->>'status' = 'REVISED_VERIFIED' and r->>'saran' is null, r::text;
  assert (select count(*) from public.audit_log where aksi in ('ubah_soal_psikotes', 'pulihkan_soal_psikotes', 'nonaktif_soal_psikotes', 'aktif_soal_psikotes') and entitas like '%v-pil#1') >= 5;
end $$;

\echo '1035. Verifikasi tanpa perubahan tidak menambah versi; soal terakhir tidak bisa dinonaktifkan'
do $$ declare i bigint := (select id from public.psikotes_soal where tes_id = 'v-pil' and nomor = 2); r json; begin
  r := public.admin_psikotes_audit(i, 'benar'); assert r->>'status' = 'VERIFIED' and (r->>'versi')::int = 1 and not exists (select 1 from public.psikotes_soal_versi where soal_id = i);
  update public.psikotes_soal set aktif = false where tes_id = 'v-pil' and nomor <> 2;
  assert pg_temp.galat(format('select public.admin_psikotes_audit(%s, ''nonaktif'')', i)) = 'SOAL_TERAKHIR';
end $$;
\echo '1036. SEMUA uji v3.39 lulus'
