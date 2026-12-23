-- Uji migrasi v3.29 (bundling Try Out)
\set ON_ERROR_STOP on
set client_min_messages = warning;
create or replace function pg_temp.sebagai(p uuid) returns void language sql as $$ select set_config('uji.uid', coalesce(p::text, ''), false) $$;
create or replace function pg_temp.galat(q text) returns text language plpgsql as $$ begin execute q; return 'TIDAK ADA GALAT'; exception when others then return sqlerrm; end $$;
insert into auth.users (id, email, raw_user_meta_data) select ('29000000-0000-0000-0000-00000000000' || n)::uuid, 'bd' || n || '@uji.id', jsonb_build_object('full_name', 'Bd ' || n) from generate_series(1, 4) n;
insert into public.tryouts (id, judul, program, tipe, jenis, mode_akses, pakai_jadwal, durasi_menit, aktif)
select ('29000000-0000-0000-0000-0000000000f' || n)::uuid, 'BD TO ' || n, case when n = 6 then 'SKB' else 'SKD' end, case when n = 5 then 'MINI' else 'FULL' end,
  case when n = 6 then 'SKB' when n = 5 then 'MINI' else 'SKD' end, 'berbayar', false, 100, true from generate_series(1, 6) n;
insert into public.questions (tryout_id, nomor, subtes, soal, opsi, kunci) select id, 1, case when program = 'SKB' then 'SKB' else 'TWK' end, 'x', '{"A":"a","B":"b"}'::jsonb, 'A' from public.tryouts where judul like 'BD TO %';

\echo '951. Paket bawaan tampil untuk umum; Mini dan SKB tidak ikut di bundling SKD'
do $$ declare j jsonb;
begin
  perform pg_temp.sebagai(null); j := public.bundling_publik()::jsonb;
  assert jsonb_array_length(j) = 1 and j->0->>'nama' = 'Bundling 3 Try Out SKD' and (j->0->>'harga')::int = 39000 and (j->0->>'jumlah')::int = 3, j::text;
  assert j->0->'tryout_ids' @> '["29000000-0000-0000-0000-0000000000f1"]' and not j->0->'tryout_ids' @> '["29000000-0000-0000-0000-0000000000f5"]' and not j->0->'tryout_ids' @> '["29000000-0000-0000-0000-0000000000f6"]', j::text;
  assert not has_table_privilege('authenticated', 'public.pesanan_bundling', 'select') and not has_function_privilege('anon', 'public.pesan_bundling(uuid, uuid[])', 'execute');
  assert not has_function_privilege('authenticated', 'public._buka_bundling(uuid, uuid[], timestamptz, uuid, text)', 'execute'), 'pembuka akses tertutup';
end $$;

\echo '952. Memesan: jumlah, isi, kepemilikan diperiksa server; pesanan tidak membuka akses; kode tetap untuk pesanan sama'
do $$ declare b uuid := (select id from public.bundling); r json; r2 json; f text := '29000000-0000-0000-0000-0000000000f';
begin
  perform pg_temp.sebagai(null); assert pg_temp.galat(format('select public.pesan_bundling(%L, null)', b)) = 'BELUM_LOGIN';
  perform pg_temp.sebagai('29000000-0000-0000-0000-000000000001');
  assert pg_temp.galat(format('select public.pesan_bundling(%L, %L)', b, array[f||1, f||2])) = 'BUNDLING_JUMLAH', 'kurang';
  assert pg_temp.galat(format('select public.pesan_bundling(%L, %L)', b, array[f||1, f||2, f||2])) = 'BUNDLING_JUMLAH', 'dobel';
  assert pg_temp.galat(format('select public.pesan_bundling(%L, %L)', b, array[f||1, f||2, f||5])) = 'BUNDLING_ISI', 'mini';
  assert pg_temp.galat(format('select public.pesan_bundling(%L, %L)', b, array[f||1, f||2, f||6])) = 'BUNDLING_ISI', 'skb';
  r := public.pesan_bundling(b, array[f||1, f||2, f||3]::uuid[]); r2 := public.pesan_bundling(b, array[f||3, f||1, f||2]::uuid[]);
  assert r->>'kode' = r2->>'kode' and (r->>'harga')::int = 39000 and json_array_length(r->'isi') = 3, r::text;
  r2 := public.pesan_bundling(b, array[f||1, f||2, f||4]::uuid[]); assert r->>'kode' <> r2->>'kode';
  assert (select count(*) from public.pesanan_bundling where user_id = '29000000-0000-0000-0000-000000000001' and status = 'menunggu') = 1, 'satu menunggu';
  assert not exists (select 1 from public.entitlements where user_id = '29000000-0000-0000-0000-000000000001'), 'belum ada akses';
  assert pg_temp.galat('select public.admin_pesanan_bundling()') = 'KHUSUS_ADMIN';
  assert pg_temp.galat(format('select public.admin_proses_pesanan_bundling(%L, %L)', (select id from public.pesanan_bundling where status = 'menunggu' limit 1), 'aktifkan')) = 'KHUSUS_ADMIN';
end $$;

\echo '953. Admin membuka akses tepat 3 Try Out, sekali saja; yang sudah punya tidak bisa memesan lagi'
do $$ declare u uuid := '29000000-0000-0000-0000-000000000001'; o uuid := (select id from public.pesanan_bundling where user_id = u and status = 'menunggu'); r json; b uuid := (select id from public.bundling); f text := '29000000-0000-0000-0000-0000000000f';
begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  assert (public.admin_pesanan_bundling()->0->>'email') = 'bd1@uji.id';
  r := public.admin_proses_pesanan_bundling(o, 'aktifkan'); assert (r->>'dibuka')::int = 3, r::text;
  assert pg_temp.galat(format('select public.admin_proses_pesanan_bundling(%L, %L)', o, 'aktifkan')) = 'PESANAN_SUDAH_DIPROSES';
  assert (select count(*) from public.entitlements where user_id = u and status = 'aktif' and program is null and berakhir between now() + interval '364 days' and now() + interval '366 days') = 3;
  assert public._status_akses(u, (f||4)::uuid)->>'status' = 'terbuka' and public._status_akses(u, (f||3)::uuid)->>'status' <> 'terbuka';
  assert exists (select 1 from public.audit_log where aksi = 'aktifkan_bundling');
  perform pg_temp.sebagai(u); assert pg_temp.galat(format('select public.pesan_bundling(%L, %L)', b, array[f||1, f||3, f||2])) = 'BUNDLING_SUDAH_PUNYA';
end $$;

\echo '954. Paket admin (isi tetap) dan campuran: validasi, sembunyi otomatis bila isinya tidak aktif'
do $$ declare f text := '29000000-0000-0000-0000-0000000000f'; p jsonb; x uuid;
begin
  p := jsonb_build_object('nama', 'Paket Campur', 'deskripsi', 'Dua SKD dan satu SKB Hukum.', 'poin', '["a","b"]'::jsonb, 'jenis', 'tetap', 'program', 'CAMPUR', 'jumlah', 3, 'harga', 45000, 'hari', 365, 'aktif', true, 'tryout_ids', jsonb_build_array(f||1, f||2, f||6));
  perform pg_temp.sebagai('29000000-0000-0000-0000-000000000002'); assert pg_temp.galat(format('select public.admin_simpan_bundling(%L)', p)) = 'KHUSUS_ADMIN';
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  assert pg_temp.galat(format('select public.admin_simpan_bundling(%L)', p || '{"program":"SKD"}')) = 'BUNDLING_ISI';
  assert pg_temp.galat(format('select public.admin_simpan_bundling(%L)', p || '{"harga":0}')) = 'BUNDLING_ANGKA';
  assert pg_temp.galat(format('select public.admin_simpan_bundling(%L)', p || '{"nama":"<b>x</b>"}')) = 'KONTEN_HTML';
  x := public.admin_simpan_bundling(p); assert json_array_length(public.bundling_publik()) = 2;
  perform public.admin_simpan_bundling(p || jsonb_build_object('id', x, 'harga', 44000)); assert (select count(*) from public.bundling) = 2 and (select harga from public.bundling where id = x) = 44000;
  perform pg_temp.sebagai('29000000-0000-0000-0000-000000000002'); assert (public.pesan_bundling(x, null)->>'harga')::int = 44000;
  update public.tryouts set aktif = false where id = (f||6)::uuid; assert json_array_length(public.bundling_publik()) = 1, 'sembunyi'; update public.tryouts set aktif = true where id = (f||6)::uuid;
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad'); perform public.admin_proses_pesanan_bundling((select id from public.pesanan_bundling where status = 'menunggu'), 'batal');
  assert not exists (select 1 from public.entitlements where user_id = '29000000-0000-0000-0000-000000000002'), 'batal tidak membuka';
end $$;

\echo '955. Tautan aktivasi bundling: satu tautan membuka 3 Try Out; tautan produk lama tetap jalan; iklan menerima BUNDLING'
do $$ declare f text := '29000000-0000-0000-0000-0000000000f'; b uuid := (select id from public.bundling where jenis = 'racik'); a json; c json;
begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  a := public.admin_buat_aktivasi_bundling(b, array[f||1, f||2, f||3]::uuid[], null, 30, 'Pembeli', null, null); assert (a->>'hari')::int = 365;
  assert (public.admin_daftar_aktivasi('Pembeli')->0->>'paket') = 'Bundling 3 Try Out SKD';
  perform pg_temp.sebagai(null); c := public.cek_aktivasi(a->>'kode'); assert c->>'status' = 'siap' and c->>'program' = 'SKD' and json_array_length(c->'isi') = 3, c::text;
  perform pg_temp.sebagai('29000000-0000-0000-0000-000000000003'); assert public.pakai_aktivasi(a->>'kode')->>'status' = 'aktif';
  assert (select count(*) from public.entitlements where user_id = '29000000-0000-0000-0000-000000000003') = 3;
  perform pg_temp.sebagai('29000000-0000-0000-0000-000000000004'); assert pg_temp.galat(format('select public.pakai_aktivasi(%L)', a->>'kode')) = 'AKTIVASI_TERPAKAI';
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad'); a := public.admin_buat_aktivasi('FULL_SKD', null, 30, 30, 'Lama', null, null);
  perform pg_temp.sebagai('29000000-0000-0000-0000-000000000004'); perform public.pakai_aktivasi(a->>'kode');
  assert (select program from public.entitlements where user_id = '29000000-0000-0000-0000-000000000004') = 'SKD';
  assert public._cek_kartu_v2('SKD', 'latihan', '{"mode":"manual","judul":"Promo","tujuan_paket":"BUNDLING"}', true)->>'tujuan_paket' = 'BUNDLING';
end $$;
\echo 'SEMUA UJI v3.29 LULUS'
