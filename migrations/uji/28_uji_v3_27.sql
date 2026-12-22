-- Uji migrasi v3.27 (tautan aktivasi)
\set ON_ERROR_STOP on
set client_min_messages = warning;
create or replace function pg_temp.sebagai(p uuid) returns void language sql as $$ select set_config('uji.uid', coalesce(p::text, ''), false) $$;
create or replace function pg_temp.harap_error(p_sql text, p_kode text) returns void language plpgsql as $$
begin
  execute p_sql;
  raise exception 'GAGAL UJI: diharapkan error % dari: %', p_kode, p_sql;
exception when others then
  if sqlerrm like 'GAGAL UJI%' then raise; end if;
  if position(p_kode in sqlerrm) = 0 then raise exception 'GAGAL UJI: error salah. Diharapkan %, didapat: %', p_kode, sqlerrm; end if;
end $$;
create or replace function pg_temp.buat(p text, h int default 365, t uuid default null) returns text language plpgsql as $$
declare v text; begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  v := public.admin_buat_aktivasi(p, t, h, 30, 'Pembeli Uji', '0812-3456-7890', 'transfer')->>'kode'; return v; end $$;
insert into auth.users (id, email, raw_user_meta_data) select ('27000000-0000-0000-0000-00000000000' || n)::uuid, 'akt' || n || '@uji.id', jsonb_build_object('full_name', 'Akt ' || n) from generate_series(1, 5) n;
insert into public.tryouts (id, judul, program, tipe, jenis, mode_akses, pakai_jadwal, durasi_menit, aktif) values
  ('27000000-0000-0000-0000-0000000000f1', 'TO Berbayar 27', 'SKB', 'FULL', 'SKB', 'berbayar', false, 90, true),
  ('27000000-0000-0000-0000-0000000000f2', 'TO SKD 27', 'SKD', 'FULL', 'SKD', 'berbayar', false, 90, true);

\echo '931. Izin: hanya admin yang membuat, melihat, membatalkan; tabel tertutup; isian diperiksa'
do $$ begin
  perform pg_temp.sebagai('27000000-0000-0000-0000-000000000001');
  perform pg_temp.harap_error($q$select public.admin_buat_aktivasi('FULL_SKD', null, 365, 30, 'x', null, null)$q$, 'KHUSUS_ADMIN');
  perform pg_temp.harap_error('select public.admin_daftar_aktivasi()', 'KHUSUS_ADMIN');
  perform pg_temp.harap_error('select public.admin_batal_aktivasi(gen_random_uuid())', 'KHUSUS_ADMIN');
  assert not has_table_privilege('authenticated', 'public.aktivasi', 'select') and not has_table_privilege('anon', 'public.aktivasi', 'select'), 'tabel tertutup';
  assert not has_function_privilege('anon', 'public.pakai_aktivasi(text)', 'execute') and has_function_privilege('anon', 'public.cek_aktivasi(text)', 'execute'), 'izin fungsi';
  assert not has_function_privilege('anon', 'public.admin_buat_aktivasi(text, uuid, int, int, text, text, text)', 'execute'), 'anon tidak bisa membuat';
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  perform pg_temp.harap_error($q$select public.admin_buat_aktivasi('FULL_SKD', null, null, 30, 'x', null, null)$q$, 'TIDAK_VALID');
  perform pg_temp.harap_error($q$select public.admin_buat_aktivasi('SEMUA', null, 365, 30, 'x', null, null)$q$, 'TIDAK_VALID');
  perform pg_temp.harap_error($q$select public.admin_buat_aktivasi('PER_TO', null, null, 30, 'x', null, null)$q$, 'TRYOUT_TIDAK_ADA');
  perform pg_temp.harap_error($q$select public.admin_buat_aktivasi('FULL_SKD', null, 365, 30, ' ', null, null)$q$, 'AKTIVASI_NAMA');
end $$;

\echo '932. Pakai: Full Akses SKD terbuka, sekali saja, akun lain ditolak, tercatat'
do $$ declare k text := pg_temp.buat('FULL_SKD'); v json; u1 uuid := '27000000-0000-0000-0000-000000000001'; u2 uuid := '27000000-0000-0000-0000-000000000002';
begin
  assert length(k) = 24, k;
  perform pg_temp.sebagai(null);
  v := public.cek_aktivasi(k); assert v->>'status' = 'siap' and v->>'paket' = 'Full Akses SKD' and v::text not like '%Pembeli%' and v::text not like '%0812%', v::text;
  assert public.cek_aktivasi('ngawur')->>'status' = 'tidak_ada';
  perform pg_temp.harap_error(format('select public.pakai_aktivasi(%L)', k), 'BELUM_LOGIN');
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  perform pg_temp.harap_error(format('select public.pakai_aktivasi(%L)', k), 'AKTIVASI_ADMIN');
  perform pg_temp.sebagai(u1);
  assert public._status_akses(u1, '27000000-0000-0000-0000-0000000000f2')->>'status' = 'terkunci';
  v := public.pakai_aktivasi(upper(k) || ' '); assert v->>'status' = 'aktif', v::text;
  assert public._status_akses(u1, '27000000-0000-0000-0000-0000000000f2')->>'status' = 'terbuka' and public._status_akses(u1, '27000000-0000-0000-0000-0000000000f1')->>'status' = 'terkunci', 'hanya SKD';
  assert (select berakhir from public.entitlements where user_id = u1) between now() + interval '364 days' and now() + interval '366 days';
  assert public.pakai_aktivasi(k)->>'status' = 'milik_saya' and (select count(*) from public.entitlements where user_id = u1) = 1, 'ulang tidak dobel';
  assert public.cek_aktivasi(k)->>'status' = 'milik_saya';
  perform pg_temp.sebagai(u2);
  assert public.cek_aktivasi(k)->>'status' = 'dipakai';
  perform pg_temp.harap_error(format('select public.pakai_aktivasi(%L)', k), 'AKTIVASI_TERPAKAI');
  assert not exists (select 1 from public.entitlements where user_id = u2);
  assert (select count(*) from public.audit_log where aksi in ('buat_aktivasi', 'pakai_aktivasi')) = 2, 'log';
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  v := public.admin_daftar_aktivasi('akt1@'); assert json_array_length(v) = 1 and v->0->>'akun_email' = 'akt1@uji.id' and v->0->>'kode' is null, v::text;
end $$;

\echo '933. SKD + SKB, sudah punya sebagian, sudah punya semua (tautan tidak hangus)'
do $$ declare k text; u1 uuid := '27000000-0000-0000-0000-000000000001'; u3 uuid := '27000000-0000-0000-0000-000000000003';
begin
  k := pg_temp.buat('FULL_KOMBO'); perform pg_temp.sebagai(u3); perform public.pakai_aktivasi(k);
  assert (select count(*) from public.entitlements where user_id = u3 and program in ('SKD', 'SKB') and status = 'aktif') = 2;
  k := pg_temp.buat('FULL_KOMBO', 200); perform pg_temp.sebagai(u1); perform public.pakai_aktivasi(k);
  assert (select array_agg(program order by program) from public.entitlements where user_id = u1) = array['SKB', 'SKD'], 'hanya SKB ditambah';
  k := pg_temp.buat('FULL_SKD', 30); perform pg_temp.sebagai(u1);
  perform pg_temp.harap_error(format('select public.pakai_aktivasi(%L)', k), 'AKTIVASI_SUDAH_PUNYA');
  assert public.cek_aktivasi(k)->>'status' = 'siap', 'tidak hangus';
end $$;

\echo '934. Per Try Out, dibatalkan, kedaluwarsa, akun dihapus'
do $$ declare k text; i uuid; u4 uuid := '27000000-0000-0000-0000-000000000004'; u5 uuid := '27000000-0000-0000-0000-000000000005';
begin
  k := pg_temp.buat('PER_TO', null, '27000000-0000-0000-0000-0000000000f1'); perform pg_temp.sebagai(u4);
  assert public.cek_aktivasi(k)->>'paket' = 'TO Berbayar 27' and public.cek_aktivasi(k)->>'program' = 'SKB'; perform public.pakai_aktivasi(k);
  assert public._status_akses(u4, '27000000-0000-0000-0000-0000000000f1')->>'status' = 'terbuka' and public._status_akses(u4, '27000000-0000-0000-0000-0000000000f2')->>'status' = 'terkunci';
  k := pg_temp.buat('FULL_SKB'); select id into i from public.aktivasi where kode = k; perform public.admin_batal_aktivasi(i);
  perform pg_temp.harap_error(format('select public.admin_batal_aktivasi(%L)', i), 'AKTIVASI_TIDAK_BISA_BATAL');
  perform pg_temp.sebagai(u5); perform pg_temp.harap_error(format('select public.pakai_aktivasi(%L)', k), 'AKTIVASI_BATAL');
  k := pg_temp.buat('FULL_SKB'); update public.aktivasi set berlaku_sampai = now() - interval '1 minute' where kode = k;
  perform pg_temp.sebagai(u5); perform pg_temp.harap_error(format('select public.pakai_aktivasi(%L)', k), 'AKTIVASI_KEDALUWARSA');
  delete from auth.users where id = u4; delete from public.profiles where id = u4;
  perform pg_temp.sebagai(u5);
  select kode into k from public.aktivasi where produk = 'PER_TO'; assert public.cek_aktivasi(k)->>'status' = 'dipakai', 'tautan bekas tetap tidak bisa dipakai';
  perform pg_temp.harap_error(format('select public.pakai_aktivasi(%L)', k), 'AKTIVASI_TERPAKAI');
end $$;
\echo 'SEMUA UJI v3.27 LULUS'
