-- Uji migrasi v3.30 (keterangan memilih Try Out)
\set ON_ERROR_STOP on
set client_min_messages = warning;
create or replace function pg_temp.sebagai(p uuid) returns void language sql as $$ select set_config('uji.uid', coalesce(p::text, ''), false) $$;
create or replace function pg_temp.galat(q text) returns text language plpgsql as $$ begin execute q; return 'TIDAK ADA GALAT'; exception when others then return sqlerrm; end $$;
insert into public.tryouts (id, judul, program, tipe, jenis, mode_akses, pakai_jadwal, durasi_menit, aktif, deskripsi)
select ('30000000-0000-0000-0000-0000000000f' || n)::uuid, 'KT TO ' || n, 'SKD', 'FULL', 'SKD', 'berbayar', false, 100, true, 'Deskripsi yang sama' from generate_series(1, 4) n;
-- TO 1: deret angka menonjol (8 banding 4). TO 2: bela negara. TO 3: rata. TO 4: tanpa topik.
insert into public.questions (tryout_id, nomor, subtes, topik, soal, opsi, kunci)
select ('30000000-0000-0000-0000-0000000000f' || t)::uuid, row_number() over (partition by t), 'TIU', nullif(topik, ''), 'RAHASIA', '{"A":"a","B":"b"}'::jsonb, 'A'
from (values (1, 'Deret Angka', 8), (1, 'Silogisme', 4), (1, 'Bela Negara', 4), (2, 'deret angka ', 4), (2, 'Silogisme', 4), (2, 'Bela Negara', 9),
  (3, 'Deret Angka', 4), (3, 'Silogisme', 4), (3, 'Bela Negara', 5), (4, '', 6)) v(t, topik, n), generate_series(1, v.n);

\echo '961. Keterangan dihitung dari topik soal; beda huruf besar/spasi dianggap sama; tanpa topik tidak mengarang'
do $$ declare j json; f text := '30000000-0000-0000-0000-0000000000f';
begin
  perform pg_temp.sebagai(null); j := public.keterangan_to_publik();
  assert j->>(f||1) like 'Deret Angka 8 soal%', j::text;
  assert j->>(f||2) like 'Bela Negara 9 soal%' and j->>(f||2) not ilike '%deret%', j->>(f||2);
  assert j->>(f||3) = 'Porsi topiknya merata', j->>(f||3);
  assert j->>(f||4) is null and j::text not like '%RAHASIA%';
  assert not has_table_privilege('anon', 'public.keterangan_to', 'select') and not has_function_privilege('authenticated', 'public._keterangan_to()', 'execute');
end $$;

\echo '962. Admin menimpa dan mengembalikan; peserta tidak bisa'
do $$ declare f uuid := '30000000-0000-0000-0000-0000000000f4';
begin
  perform pg_temp.sebagai('29000000-0000-0000-0000-000000000001');
  assert pg_temp.galat(format('select public.admin_simpan_keterangan_to(%L, %L)', f, 'abc')) = 'KHUSUS_ADMIN' and pg_temp.galat('select public.admin_keterangan_to()') = 'KHUSUS_ADMIN';
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  assert pg_temp.galat(format('select public.admin_simpan_keterangan_to(%L, %L)', f, repeat('x', 111))) = 'KETERANGAN_PANJANG';
  assert pg_temp.galat(format('select public.admin_simpan_keterangan_to(%L, %L)', f, '<b>x</b>')) = 'KONTEN_HTML';
  perform public.admin_simpan_keterangan_to(f, '  Banyak   soal cerita '); assert public.keterangan_to_publik()->>f::text = 'Banyak soal cerita';
  perform public.admin_simpan_keterangan_to(f, ''); assert public.keterangan_to_publik()->>f::text is null;
end $$;
\echo 'SEMUA UJI v3.30 LULUS'
