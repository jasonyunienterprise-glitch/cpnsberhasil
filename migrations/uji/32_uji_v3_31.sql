-- Uji migrasi v3.31 (review peserta dan potongan)
\set ON_ERROR_STOP on
set client_min_messages = warning;
create or replace function pg_temp.sebagai(p uuid) returns void language sql as $$ select set_config('uji.uid', coalesce(p::text, ''), false) $$;
create or replace function pg_temp.galat(q text) returns text language plpgsql as $$ begin execute q; return 'TIDAK ADA GALAT'; exception when others then return sqlerrm; end $$;
insert into auth.users (id, email, raw_user_meta_data) select ('31000000-0000-0000-0000-00000000000' || n)::uuid, 'rv' || n || '@uji.id', jsonb_build_object('full_name', case n when 1 then 'andi budi pratama' else 'Rv ' || n end) from generate_series(1, 5) n;
update public.profiles set provinsi = 'Bali', instansi = 'Kejaksaan', program_minat = 'SKD', no_wa = '08127777666' || right(id::text, 1) where id::text like '31000000%';
insert into public.tryouts (id, judul, program, tipe, jenis, mode_akses, pakai_jadwal, durasi_menit, aktif)
select ('31000000-0000-0000-0000-0000000000f' || n)::uuid, 'RV TO ' || n, case n when 2 then 'SKB' else 'SKD' end, case n when 3 then 'MINI' else 'FULL' end, case n when 2 then 'SKB' when 3 then 'MINI' else 'SKD' end, 'berbayar', false, 100, true from generate_series(1, 4) n;
insert into public.attempts (id, tryout_id, user_id, batas, selesai, status, jawaban)
select ('31000000-0000-0000-0000-0000000000' || u || t)::uuid, ('31000000-0000-0000-0000-0000000000f' || t)::uuid, ('31000000-0000-0000-0000-00000000000' || u)::uuid, now(), case when t < 4 then now() end, case when t < 4 then 'selesai' else 'berjalan' end, '{"x":"A"}'
from generate_series(1, 5) u, generate_series(1, 4) t;

\echo '971. Hanya pengerjaan selesai milik sendiri; isian wajib diperiksa server'
do $$ declare k text := 'select public.kirim_ulasan(%L, %s, %s, %s, %s, %L, %s)'; a text := '31000000-0000-0000-0000-0000000000';
begin
  perform pg_temp.sebagai(null); assert pg_temp.galat(format(k, a||'11', 5,3,3,3,'x','true')) = 'BELUM_LOGIN';
  perform pg_temp.sebagai('31000000-0000-0000-0000-000000000001');
  assert pg_temp.galat(format(k, a||'21', 5,3,3,3,'x','true')) = 'ULASAN_BELUM_SELESAI', 'milik orang lain';
  assert pg_temp.galat(format(k, a||'14', 5,3,3,3,'x','true')) = 'ULASAN_BELUM_SELESAI', 'masih berjalan';
  assert pg_temp.galat(format(k, a||'11', 6,3,3,3,'x','true')) = 'ULASAN_BELUM_LENGKAP' and pg_temp.galat(format(k, a||'11', 5,'null',3,3,'x','true')) = 'ULASAN_BELUM_LENGKAP' and pg_temp.galat(format(k, a||'11', 5,3,3,3,'x','null')) = 'ULASAN_BELUM_LENGKAP';
  assert pg_temp.galat(format(k, a||'11', 5,3,3,3,repeat('x',501),'true')) = 'ULASAN_PANJANG';
  assert (select count(*) from public.potongan_ulasan) = 0 and (select count(*) from public.ulasan) = 0;
end $$;

\echo '972. Potongan terbit apa pun nilainya, 7 hari, sekali per akun; kirim ulang tidak menggandakan'
do $$ declare r json; a text := '31000000-0000-0000-0000-0000000000';
begin
  perform pg_temp.sebagai('31000000-0000-0000-0000-000000000001');
  r := public.kirim_ulasan((a||'11')::uuid, 5,3,3,3, 'Bagus <script>', true);
  assert (r->>'potongan_baru')::boolean and r->'potongan'->>'status' = 'aktif' and (r->'potongan'->>'nominal')::int = 20000 and (r->'potongan'->>'berakhir')::timestamptz = now() + interval '7 days', r::text;
  r := public.kirim_ulasan((a||'11')::uuid, 1,1,1,1, null, false); assert (r->>'sudah')::boolean and not (r->>'potongan_baru')::boolean;
  assert (select bintang from public.ulasan where attempt_id = (a||'11')::uuid) = 5, 'review lama tidak tertimpa';
  r := public.kirim_ulasan((a||'13')::uuid, 4,3,1,3, 'Pembahasan kurang', true); assert not (r->>'potongan_baru')::boolean and not (r->>'sudah')::boolean;
  assert (public.status_ulasan((a||'13')::uuid)->>'sudah')::boolean and public.status_ulasan((a||'12')::uuid)->>'nama_publik' = 'Andi P.';
  perform pg_temp.sebagai('31000000-0000-0000-0000-000000000002');
  r := public.kirim_ulasan((a||'21')::uuid, 1,1,1,1, 'Buruk', true); assert (r->>'potongan_baru')::boolean, 'nilai rendah tetap dapat';
  r := public.kirim_ulasan((a||'22')::uuid, 5,3,3,3, 'Rahasia tanpa izin', false);
  assert (select string_agg(status || ':' || sentimen, ',' order by attempt_id) from public.ulasan) = 'pending:positif,pending:netral,internal_only:negatif,internal_only:positif', (select string_agg(status || ':' || sentimen, ',' order by attempt_id) from public.ulasan);
end $$;

\echo '973. Publik hanya melihat yang disetujui dan diizinkan, tanpa data pribadi'
do $$ declare j json; id1 uuid; id4 uuid;
begin
  select id into id1 from public.ulasan where attempt_id = '31000000-0000-0000-0000-000000000011'; select id into id4 from public.ulasan where attempt_id = '31000000-0000-0000-0000-000000000022';
  perform pg_temp.sebagai(null); assert (public.ulasan_publik()->>'total')::int = 0;
  perform pg_temp.sebagai('31000000-0000-0000-0000-000000000002');
  assert pg_temp.galat(format('select public.admin_ubah_ulasan(%L, ''approved'')', id1)) = 'KHUSUS_ADMIN' and pg_temp.galat('select public.admin_ulasan()') = 'KHUSUS_ADMIN';
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  assert pg_temp.galat(format('select public.admin_ubah_ulasan(%L, ''approved'')', id4)) = 'ULASAN_TANPA_IZIN';
  assert pg_temp.galat(format('select public.admin_ubah_ulasan(%L, null)', id1)) = 'TIDAK_VALID';
  perform public.admin_ubah_ulasan(id1, 'approved'); perform public.admin_ubah_ulasan(id1, 'catatan', 'cek no 4'); perform public.admin_ubah_ulasan(id1, 'tindak');
  assert (select moderator is not null and dimoderasi_at is not null and ditindak_at is not null from public.ulasan where id = id1);
  j := public.admin_ulasan('{"program":"SKD","status":""}'); assert (j->>'jumlah')::int = 3 and (j->'bintang'->>'5')::int = 1 and json_array_length(j->'daftar') = 3 and (j->'aspek'->'bahas'->>0)::int = 2, j::text;
  assert json_array_length(public.admin_ulasan('{"bintang":"1"}')->'daftar') = 1;
  perform pg_temp.sebagai(null); j := public.ulasan_publik();
  assert (j->>'total')::int = 1 and j->'daftar'->0->>'nama' = 'Andi P.' and (j->'daftar'->0->>'terverifikasi')::boolean and j::text !~ 'uji.id|cek no 4|user_id|budi', j::text;
  assert (public.ulasan_publik('SKB')->>'total')::int = 0;
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad'); perform public.admin_ubah_ulasan(id1, 'hidden'); assert (public.ulasan_publik()->>'total')::int = 0;
  assert not has_table_privilege('authenticated', 'public.ulasan', 'select') and not has_table_privilege('anon', 'public.potongan_ulasan', 'select') and not has_table_privilege('authenticated', 'public.potongan_ulasan', 'update')
    and not has_function_privilege('anon', 'public.kirim_ulasan(uuid, int, int, int, int, text, boolean)', 'execute') and not has_function_privilege('authenticated', 'public._potongan_json(uuid)', 'execute');
end $$;

\echo '974. Pesanan: server menghitung harga promo dikurangi potongan; terpakai sekali saat akses dibuka'
do $$ declare r json; r2 json; v_id uuid; h int; u uuid := '31000000-0000-0000-0000-000000000001';
begin
  update public.harga_paket set harga_dasar = 250000, harga_promo = 149000, promo_mulai = null, promo_berakhir = null, aktif = true where kode = 'FULL_SKD';
  perform pg_temp.sebagai('31000000-0000-0000-0000-000000000003'); assert pg_temp.galat('select public.pesan_dengan_potongan(''FULL_SKD'')') = 'POTONGAN_TIDAK_ADA';
  perform pg_temp.sebagai(u); assert pg_temp.galat('select public.pesan_dengan_potongan(''PER_TO'')') = 'POTONGAN_BUKAN_FULL';
  r := public.pesan_dengan_potongan('FULL_SKD'); assert (r->>'total')::int = 129000 and (r->>'harga')::int = 149000, r::text;
  r2 := public.pesan_dengan_potongan('FULL_SKD'); assert r->>'kode' = r2->>'kode', 'kode tetap';
  assert not exists (select 1 from public.entitlements where user_id = u) and public.potongan_saya()->>'status' = 'aktif', 'memesan tidak membuka akses';
  r2 := public.pesan_dengan_potongan('FULL_SKB'); assert (select count(*) from public.pesanan_potongan where user_id = u and status = 'menunggu') = 1;
  r := public.pesan_dengan_potongan('FULL_KOMBO'); select id into v_id from public.pesanan_potongan where kode = r->>'kode';
  assert pg_temp.galat(format('select public.admin_proses_pesanan_potongan(%L, ''aktifkan'')', v_id)) = 'KHUSUS_ADMIN';
  update public.potongan_ulasan set berakhir = now() - interval '1 hour' where user_id = u; assert pg_temp.galat('select public.pesan_dengan_potongan(''FULL_SKD'')') = 'POTONGAN_LEWAT';
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad'); assert json_array_length(public.admin_pesanan_potongan()) = 1 and json_array_length(public.admin_pesanan_potongan('rv1@')) = 3;
  r := public.admin_proses_pesanan_potongan(v_id, 'aktifkan'); assert (r->>'dibuka')::int = 2;
  assert pg_temp.galat(format('select public.admin_proses_pesanan_potongan(%L, ''aktifkan'')', v_id)) = 'PESANAN_SUDAH_DIPROSES';
  perform pg_temp.sebagai(u); assert public.potongan_saya()->>'status' = 'dipakai' and pg_temp.galat('select public.pesan_dengan_potongan(''FULL_SKD'')') = 'POTONGAN_TERPAKAI';
  perform pg_temp.sebagai('31000000-0000-0000-0000-000000000002'); r := public.pesan_dengan_potongan('FULL_SKD'); select id into v_id from public.pesanan_potongan where kode = r->>'kode';
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad'); perform public.admin_proses_pesanan_potongan(v_id, 'batal');
  perform pg_temp.sebagai('31000000-0000-0000-0000-000000000002'); assert public.potongan_saya()->>'status' = 'aktif', 'batal mengembalikan potongan';
end $$;

\echo '975. Nama publik dan penghapusan'
do $$ begin
  assert public._nama_publik('SITI') = 'Siti' and public._nama_publik('a@b.id') = 'Peserta' and public._nama_publik(null) = 'Peserta' and public._nama_publik('  nur   aini ') = 'Nur A.' and public._nama_publik('123') = 'Peserta';
  delete from public.attempts where id = '31000000-0000-0000-0000-000000000011'; assert (select count(*) from public.ulasan where attempt_id is null) = 1;
  delete from public.profiles where id = '31000000-0000-0000-0000-000000000002'; assert not exists (select 1 from public.ulasan where user_id = '31000000-0000-0000-0000-000000000002');
end $$;
\echo 'SEMUA UJI v3.31 LULUS'
