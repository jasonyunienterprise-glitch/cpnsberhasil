-- Uji migrasi v3.4 (topik soal + Full Akses per program)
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

\echo '26. Import soal menyimpan topik; ujian dan hasil membawa topik + ringkasan per topik'
select pg_temp.sebagai(null);
insert into tryouts (id, judul, program, tipe, mode_akses, pakai_jadwal, mode_ranking, durasi_menit, pembahasan) values
  ('10000000-0000-0000-0000-0000000000c1', 'SKD Topik', 'SKD', 'FULL', 'gratis', false, 'langsung', 100, 'langsung');
select pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
set role authenticated;
do $$ begin
  assert public.admin_import_soal('10000000-0000-0000-0000-0000000000c1', '[
    {"subtes":"TWK","topik":"Nasionalisme","soal":"S1","opsi":{"A":"a","B":"b"},"kunci":"A"},
    {"subtes":"TWK","topik":"Nasionalisme","soal":"S2","opsi":{"A":"a","B":"b"},"kunci":"B"},
    {"subtes":"TIU","topik":" ","soal":"S3","opsi":{"A":"a","B":"b"},"kunci":"A"},
    {"subtes":"TKP","topik":"Pelayanan Publik","soal":"S4","opsi":{"A":"a","B":"b"},"bobot":{"A":5,"B":2}}]') = 4, 'import 4 soal';
end $$;
reset role;
do $$ begin
  assert (select count(*) from questions where tryout_id = '10000000-0000-0000-0000-0000000000c1' and topik = 'Nasionalisme') = 2, 'topik tersimpan';
  assert (select topik from questions where tryout_id = '10000000-0000-0000-0000-0000000000c1' and soal = 'S3') is null, 'topik kosong jadi null';
end $$;
-- jawaban disiapkan sebelum berganti peran (peserta tidak bisa membaca tabel soal langsung)
select set_config('uji.jwb', (select jsonb_object_agg(id::text, case soal when 'S1' then 'A' when 'S2' then 'A' else 'B' end)
  from questions where tryout_id = '10000000-0000-0000-0000-0000000000c1' and soal in ('S1','S2','S4'))::text, false);
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000c');
set role authenticated;
do $$
declare a uuid; s json; h json; tw json; tk json;
begin
  a := public.mulai_tryout('10000000-0000-0000-0000-0000000000c1');
  s := public.ambil_soal(a);
  assert (select count(*) from json_array_elements(s->'soal') x where x->>'topik' = 'Nasionalisme') = 2, 'ambil_soal membawa topik';
  -- jawab: S1 benar, S2 salah, S4 = B (2 poin)
  perform public.simpan_jawaban(a, current_setting('uji.jwb')::jsonb);
  perform public.selesaikan(a);
  h := public.hasil(a);
  assert (select count(*) from json_array_elements(h->'soal') x where x->>'topik' is not null) = 3, 'pembahasan membawa topik';
  select x into tw from json_array_elements(h->'topik') x where x->>'topik' = 'Nasionalisme';
  select x into tk from json_array_elements(h->'topik') x where x->>'topik' = 'Pelayanan Publik';
  assert (tw->>'jumlah')::int = 2 and (tw->>'benar')::int = 1, 'TWK Nasionalisme 1 dari 2 benar';
  assert (tk->>'poin')::int = 2 and (tk->>'maks')::int = 5, 'TKP poin 2 dari 5';
  assert json_array_length(h->'topik') = 2, 'soal tanpa topik tidak masuk ringkasan';
end $$;
reset role;

\echo '27. Full Akses SKD: membuka semua TO & materi SKD (termasuk TO baru), tidak membuka SKB'
select pg_temp.sebagai(null);
insert into tryouts (id, judul, program, tipe, mode_akses, pakai_jadwal, mode_ranking, durasi_menit, pembahasan) values
  ('10000000-0000-0000-0000-0000000000c2', 'SKB Premium', 'SKB', 'FULL', 'berbayar', false, 'langsung', 90, 'langsung');
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000c');
set role authenticated;
select pg_temp.harap_error($$select public.admin_beri_full_akses(array['00000000-0000-0000-0000-00000000000c'::uuid], 'SKD', 365, 'curang')$$, 'KHUSUS_ADMIN');
reset role;
do $$ begin
  assert public._status_akses('00000000-0000-0000-0000-00000000000c', '10000000-0000-0000-0000-000000000005')->>'status' = 'terkunci', 'sebelum hadiah: terkunci';
  assert not public._akses_kategori('00000000-0000-0000-0000-00000000000c', (select id from categories where program = 'SKD' and slug = 'twk')), 'materi terkunci';
end $$;
select pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
set role authenticated;
select pg_temp.harap_error($$select public.admin_beri_full_akses(array['00000000-0000-0000-0000-00000000000c'::uuid], 'SKD', 365, ' ')$$, 'ALASAN_WAJIB');
select pg_temp.harap_error($$select public.admin_beri_full_akses(array['00000000-0000-0000-0000-00000000000c'::uuid], 'XYZ', 365, 'x')$$, 'TIDAK_VALID');
do $$
declare r json;
begin
  r := public.admin_beri_full_akses(array['00000000-0000-0000-0000-00000000000c'::uuid, '00000000-0000-0000-0000-00000000000b'::uuid], 'SKD', 365, 'Hadiah peringkat 1-2 TO Gratis');
  assert (r->>'diberikan')::int = 2 and (r->>'dilewati')::int = 0, 'dua peserta diberi';
  r := public.admin_beri_full_akses(array['00000000-0000-0000-0000-00000000000c'::uuid], 'SKD', 365, 'klik dua kali');
  assert (r->>'diberikan')::int = 0 and (r->>'dilewati')::int = 1, 'tidak dobel';
end $$;
reset role;
select pg_temp.sebagai(null);
insert into tryouts (id, judul, program, tipe, mode_akses, pakai_jadwal, mode_ranking, durasi_menit, pembahasan) values
  ('10000000-0000-0000-0000-0000000000c3', 'SKD Batch Baru', 'SKD', 'MINI', 'berbayar', false, 'langsung', 15, 'langsung');
do $$ begin
  assert public._status_akses('00000000-0000-0000-0000-00000000000c', '10000000-0000-0000-0000-000000000005')->>'status' = 'terbuka', 'TO SKD lama terbuka';
  assert public._status_akses('00000000-0000-0000-0000-00000000000c', '10000000-0000-0000-0000-0000000000c3')->>'status' = 'terbuka', 'Mini TO SKD baru ikut terbuka';
  assert public._status_akses('00000000-0000-0000-0000-00000000000c', '10000000-0000-0000-0000-0000000000c2')->>'status' = 'terkunci', 'SKB tetap terkunci';
  assert public._akses_kategori('00000000-0000-0000-0000-00000000000c', (select id from categories where program = 'SKD' and slug = 'twk')), 'materi SKD terbuka';
  assert (select berakhir::date from entitlements where user_id = '00000000-0000-0000-0000-00000000000c' and program = 'SKD') = (now() + interval '365 days')::date, 'berlaku 12 bulan';
end $$;
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000c');
set role authenticated;
do $$ begin
  assert (select count(*) from json_array_elements(public.akses_saya()) x where x->>'judul' = 'Full Akses SKD CPNS') = 1, 'akses_saya menampilkan Full Akses';
  assert public.mulai_tryout('10000000-0000-0000-0000-000000000005') is not null, 'bisa mulai TO berbayar';
end $$;
reset role;
-- dicabut dan kedaluwarsa
update entitlements set berakhir = now() - interval '1 second', mulai = now() - interval '2 days' where user_id = '00000000-0000-0000-0000-00000000000b' and program = 'SKD';
do $$ begin
  assert public._status_akses('00000000-0000-0000-0000-00000000000b', '10000000-0000-0000-0000-0000000000c3')->>'status' = 'kedaluwarsa', 'Full Akses kedaluwarsa terbaca';
  assert (select count(*) from harga_paket where nama in ('Full Akses SKD CPNS', 'Paket Komplit SKD + SKB Hukum')) = 2, 'nama paket diperbarui';
end $$;
-- aturan tepat satu sasaran tetap berlaku
select pg_temp.harap_error($$insert into entitlements (user_id, tryout_id, program, sumber) values ('00000000-0000-0000-0000-00000000000c', '10000000-0000-0000-0000-000000000005', 'SKD', 'admin')$$, 'entitlements_satu_sasaran');

\echo 'SEMUA UJI v3.4 LULUS'
