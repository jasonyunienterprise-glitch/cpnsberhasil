-- Uji migrasi v3.3 (import soal setelah hasil di-reset)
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

\echo '25. Import soal ditolak bila ada hasil aktif, boleh setelah hasil di-reset'
-- TO f8 dari uji 21 sudah punya attempt aktif milik peserta B
select pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
set role authenticated;
select pg_temp.harap_error($$select public.admin_import_soal('10000000-0000-0000-0000-0000000000f8',
  '[{"subtes":"TIU","soal":"Baru","opsi":{"A":"a","B":"b"},"kunci":"A"}]')$$, 'SUDAH_ADA_PESERTA');
select public.admin_reset_attempt(a.id, 'uji coba admin') from attempts a where a.tryout_id = '10000000-0000-0000-0000-0000000000f8';
do $$ begin
  assert public.admin_import_soal('10000000-0000-0000-0000-0000000000f8',
    '[{"subtes":"TIU","soal":"Baru 1","opsi":{"A":"a","B":"b"},"kunci":"A"},{"subtes":"TKP","soal":"Baru 2","opsi":{"A":"a","B":"b"},"bobot":{"A":5,"B":1}}]') = 2, 'import berhasil';
end $$;
reset role;
do $$ begin
  assert (select count(*) from questions where tryout_id = '10000000-0000-0000-0000-0000000000f8') = 2, 'soal lama terganti';
  assert (select count(*) from attempts where tryout_id = '10000000-0000-0000-0000-0000000000f8' and status = 'diarsipkan') = 1, 'riwayat tetap tersimpan';
end $$;

\echo 'SEMUA UJI v3.3 LULUS'
