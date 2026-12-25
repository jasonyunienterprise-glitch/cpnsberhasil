-- Uji migrasi v3.32 (rumpun dan topik SKB)
\set ON_ERROR_STOP on
set client_min_messages = warning;
create or replace function pg_temp.sebagai(p uuid) returns void language sql as $$ select set_config('uji.uid', coalesce(p::text, ''), false) $$;
create or replace function pg_temp.galat(q text) returns text language plpgsql as $$ begin execute q; return 'TIDAK ADA GALAT'; exception when others then return sqlerrm; end $$;
insert into public.categories (id, program, nama, slug) values ('32000000-0000-0000-0000-0000000000c1', 'SKB', 'Hukum  Uji', 'uji-32') on conflict do nothing;
insert into public.learning_materials (id, category_id, judul, tipe, isi, status) values ('32000000-0000-0000-0000-0000000000b1', '32000000-0000-0000-0000-0000000000c1', 'Terbit', 'artikel', 'x', 'published'), ('32000000-0000-0000-0000-0000000000b2', '32000000-0000-0000-0000-0000000000c1', 'Draf', 'artikel', 'x', 'draft');
insert into public.tryouts (id, judul, program, tipe, jenis, mode_akses, pakai_jadwal, durasi_menit, aktif) values
 ('32000000-0000-0000-0000-0000000000f1', 'RS 1', 'SKB', 'MINI', 'MINI', 'berbayar', false, 20, true), ('32000000-0000-0000-0000-0000000000f2', 'RS 2', 'SKB', 'FULL', 'SKB', 'berbayar', false, 90, false);
insert into public.questions (id, tryout_id, nomor, subtes, soal, opsi, kunci) select ('32000000-0000-0000-0000-0000000000a' || n)::uuid, '32000000-0000-0000-0000-0000000000f1', n, 'HUKUM', 'Soal ' || n, '{"A":"a","B":"b"}', 'A' from generate_series(1, 3) n;

\echo '981. Pohon: 10 rumpun + campuran, setiap topik punya rumpun, urut'
do $$ declare j json := public.taksonomi_publik('SKB'); begin
  assert (select count(*) from public.taksonomi where induk is null) = 11 and not exists (select 1 from public.taksonomi t join public.taksonomi i on i.id = t.induk where i.induk is not null);
  assert j->'pohon'->0->>'id' = 'pengantar' and j->'pohon'->1->>'induk' = 'pengantar' and j->'pohon'->-1->>'id' = 'campuran', j::text;
  assert json_array_length(public.taksonomi_publik('SKD')->'pohon') = 0;
end $$;

\echo '982. Hanya admin yang menyimpan; masukan salah ditolak tanpa mengubah apa pun'
do $$ declare b text := '[{"id":"32000000-0000-0000-0000-0000000000f1","t":"pidana/kuhp"}]'; begin
  perform pg_temp.sebagai(null); assert pg_temp.galat(format('select public.admin_simpan_klasifikasi(''paket'', %L)', b)) = 'KHUSUS_ADMIN';
  perform pg_temp.sebagai('31000000-0000-0000-0000-000000000001'); assert pg_temp.galat(format('select public.admin_simpan_klasifikasi(''paket'', %L)', b)) = 'KHUSUS_ADMIN';
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  assert pg_temp.galat(format('select public.admin_simpan_klasifikasi(''lain'', %L)', b)) = 'KLASIFIKASI_SALAH';
  assert pg_temp.galat($q$select public.admin_simpan_klasifikasi('paket', '[{"id":"32000000-0000-0000-0000-0000000000f1","t":"tidak-ada"}]')$q$) = 'KLASIFIKASI_SALAH';
  assert pg_temp.galat($q$select public.admin_simpan_klasifikasi('soal', '[{"id":"32000000-0000-0000-0000-0000000000a1","t":"campuran"}]')$q$) = 'KLASIFIKASI_SALAH', 'soal tidak boleh campuran';
  assert not exists (select 1 from public.klasifikasi where tryout_id = '32000000-0000-0000-0000-0000000000f1');
end $$;

\echo '983. Simpan, ganti, hapus; nilai lama tercatat; soal dan versinya tidak berubah'
do $$ declare s0 text; begin
  select md5(string_agg(q::text, '|' order by id)) into s0 from public.questions q;
  assert public.admin_simpan_klasifikasi('soal', '[{"id":"32000000-0000-0000-0000-0000000000a1","t":"pidana/kuhp","s":"otomatis"},{"id":"32000000-0000-0000-0000-0000000000a2","t":"peradilan/tun","s":"perlu_dicek"}]') = 2;
  perform public.admin_simpan_klasifikasi('soal', '[{"id":"32000000-0000-0000-0000-0000000000a1","t":"perdata"},{"id":"32000000-0000-0000-0000-0000000000a2","t":null}]');
  assert (select string_agg(taksonomi_id || ':' || status, ',') from public.klasifikasi where question_id::text like '32000000%') = 'perdata:dicek';
  assert (select md5(string_agg(q::text, '|' order by id)) from public.questions q) = s0, 'tabel soal tidak boleh berubah';
  perform public.admin_simpan_klasifikasi('paket', '[{"id":"32000000-0000-0000-0000-0000000000f1","t":"campuran"},{"id":"32000000-0000-0000-0000-0000000000f2","t":"han"}]');
  perform public.admin_simpan_klasifikasi('materi', '[{"id":"32000000-0000-0000-0000-0000000000b1","t":"islam"},{"id":"32000000-0000-0000-0000-0000000000b2","t":"islam"}]');
end $$;

\echo '984. Publik: paket tersembunyi, materi draf, dan kelompok soal tidak bocor; tamu tidak melihat materi'
do $$ declare j json; begin
  perform pg_temp.sebagai(null); j := public.taksonomi_publik('SKB');
  assert j->'paket'->>'32000000-0000-0000-0000-0000000000f1' = 'campuran' and j->'paket'->>'32000000-0000-0000-0000-0000000000f2' is null and j->>'materi' = '{}';
  perform pg_temp.sebagai('31000000-0000-0000-0000-000000000001'); j := public.taksonomi_publik('SKB');
  assert j->'materi'->>'32000000-0000-0000-0000-0000000000b1' = 'islam' and j->'materi'->>'32000000-0000-0000-0000-0000000000b2' is null and j::text not like '%0000000000a1%';
  assert not has_table_privilege('anon', 'public.klasifikasi', 'select') and not has_table_privilege('authenticated', 'public.klasifikasi', 'insert') and not has_function_privilege('anon', 'public.admin_simpan_klasifikasi(text, jsonb)', 'execute');
end $$;
set role authenticated;
do $$ begin assert (select count(*) from public.klasifikasi) = 0, 'peserta tidak membaca tabel'; end $$;
reset role;

\echo '985. Menghapus soal atau paket ikut membersihkan kelompoknya; akses kategori tidak tersentuh'
do $$ begin
  delete from public.questions where id = '32000000-0000-0000-0000-0000000000a1'; assert not exists (select 1 from public.klasifikasi where question_id is not null and question_id::text like '32000000%');
  assert (select category_id from public.learning_materials where id = '32000000-0000-0000-0000-0000000000b1') = '32000000-0000-0000-0000-0000000000c1';
  delete from public.tryouts where id::text like '32000000%'; delete from public.learning_materials where id::text like '32000000%'; delete from public.categories where id::text like '32000000%';
  assert not exists (select 1 from public.klasifikasi where tryout_id::text like '32000000%' or material_id::text like '32000000%');
end $$;
\echo 'SEMUA uji v3.32 lulus'
