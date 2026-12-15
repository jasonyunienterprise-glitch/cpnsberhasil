-- Uji migrasi v3.20 (pemeriksa gambar soal). Hanya membaca.
\set ON_ERROR_STOP on
set client_min_messages = warning;
create or replace function pg_temp.sebagai(p uuid) returns void language sql as $$ select set_config('uji.uid', coalesce(p::text, ''), false) $$;
create or replace function pg_temp.m(u text) returns text language sql as $$ select public._cek_gambar(u)->>'masalah' $$;

\echo '401. Jenis masalah link gambar terdeteksi'
do $$ declare B text := 'https://abc.supabase.co/storage/v1/object/public/';
begin
  assert pg_temp.m(B || 'soal/SKD1%2057.png') is null, 'file ada (spasi di-encode)';
  assert pg_temp.m(B || 'soal/TO1/SKD1%2058.PNG') is null, 'file di folder';
  assert pg_temp.m(B || 'soal/SKD1%2099.png') = 'file_hilang', 'hilang';
  assert pg_temp.m(B || 'soal/skd1%2057.PNG') = 'file_hilang' or pg_temp.m(B || 'soal/skd1%2057.PNG') = 'beda_huruf', 'beda huruf';
  assert pg_temp.m(B || 'soal/skd1%2057.png') = 'beda_huruf', pg_temp.m(B || 'soal/skd1%2057.png');
  assert pg_temp.m(B || 'privat/rahasia.png') = 'bucket_privat', 'privat';
  assert pg_temp.m(B || 'lain/x.png') = 'bucket_tidak_ada', 'bucket lain';
  assert pg_temp.m('https://drive.google.com/file/d/abc/view') = 'bukan_link_gambar', 'drive';
  assert pg_temp.m('https://i.postimg.cc/x.png') = 'link_luar', 'luar';
  assert pg_temp.m('SKD1 57.png') = 'bukan_link', 'nama file saja';
  assert pg_temp.m(null) is null and pg_temp.m(' ') is null, 'kosong';
end $$;

\echo '402. Saran link pengganti bila file ada di tempat lain'
do $$ declare c jsonb;
begin
  c := public._cek_gambar('https://abc.supabase.co/storage/v1/object/public/soal/lama/SKD1%2058.png');
  assert c->>'masalah' = 'file_hilang' and c->>'saran' = 'https://abc.supabase.co/storage/v1/object/public/soal/TO1/SKD1%2058.PNG', c::text;
  assert public._cek_gambar(c->>'saran')->>'masalah' is null, 'saran bisa dibuka';
end $$;

\echo '403. periksa_gambar per paket & admin_cek_gambar (khusus admin, tanpa mengubah soal)'
update public.questions set gambar = 'https://abc.supabase.co/storage/v1/object/public/soal/SKD1%2099.png' where tryout_id = '10000000-0000-0000-0000-0000000000b1' and nomor = 2;
update public.questions set gambar = 'https://abc.supabase.co/storage/v1/object/public/soal/SKD1%2057.png' where tryout_id = '10000000-0000-0000-0000-0000000000b1' and nomor = 3;
do $$ declare v json; n int; sblm text;
begin
  select string_agg(coalesce(gambar, '-'), ',' order by nomor) into sblm from public.questions where tryout_id = '10000000-0000-0000-0000-0000000000b1';
  select count(*) into n from public.periksa_gambar('Live uji');
  assert n = 1, 'satu soal bermasalah: ' || n;
  assert (select masalah from public.periksa_gambar('Live uji')) = 'file_hilang' and (select nomor from public.periksa_gambar('Live uji')) = 2, 'no. 2';
  assert exists (select 1 from public.periksa_gambar() where paket = 'Live uji'), 'paket aktif ikut diperiksa';
  perform pg_temp.sebagai('00000000-0000-0000-0000-00000000000b');
  begin perform public.admin_cek_gambar(); assert false, 'harus khusus admin';
  exception when others then assert sqlerrm like '%KHUSUS_ADMIN%', sqlerrm; end;
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  v := public.admin_cek_gambar('10000000-0000-0000-0000-0000000000b1');
  assert json_array_length(v->'soal') = 1 and (v->'soal'->0->>'nomor')::int = 2, v::text;
  v := public.admin_cek_gambar(null, array['https://abc.supabase.co/storage/v1/object/public/privat/rahasia.png', 'https://abc.supabase.co/storage/v1/object/public/soal/SKD1%2057.png']);
  assert v->'url'->'https://abc.supabase.co/storage/v1/object/public/privat/rahasia.png'->>'masalah' = 'bucket_privat', v::text;
  assert v->'url'->'https://abc.supabase.co/storage/v1/object/public/soal/SKD1%2057.png'->>'masalah' is null, v::text;
  assert (select string_agg(coalesce(gambar, '-'), ',' order by nomor) from public.questions where tryout_id = '10000000-0000-0000-0000-0000000000b1') = sblm, 'soal tidak berubah';
  assert not has_function_privilege('authenticated', 'public.periksa_gambar(text)', 'execute'), 'periksa_gambar hanya SQL Editor';
end $$;

\echo 'SEMUA UJI v3.20 LULUS'
