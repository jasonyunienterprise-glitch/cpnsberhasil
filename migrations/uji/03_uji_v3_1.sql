-- Uji migrasi v3.1 (profil wajib lengkap + database peserta)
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

\echo '17. Nomor WA dirapikan ke 628... dan ditolak bila tidak valid'
do $$ begin
  update profiles set no_wa = '0812-3456 7890' where email = 'b@uji.id';
  assert (select no_wa from profiles where email = 'b@uji.id') = '6281234567890', 'format 08 jadi 628';
  update profiles set no_wa = '+62 813 1111 2222' where email = 'b@uji.id';
  assert (select no_wa from profiles where email = 'b@uji.id') = '6281311112222', 'format +62 dirapikan';
end $$;
select pg_temp.harap_error($$update profiles set no_wa = '12345' where email = 'b@uji.id'$$, 'WA_TIDAK_VALID');
select pg_temp.harap_error($$update profiles set program_minat = 'XYZ' where email = 'b@uji.id'$$, 'check');

\echo '18. Profil belum lengkap tidak bisa memulai TO baru'
insert into tryouts (id, judul, program, tipe, mode_akses, pakai_jadwal, durasi_menit)
values ('10000000-0000-0000-0000-0000000000f9', 'TO uji profil', 'SKD', 'MINI', 'gratis', false, 10);
insert into questions (tryout_id, nomor, subtes, soal, opsi, kunci)
values ('10000000-0000-0000-0000-0000000000f9', 1, 'TIU', 'Soal', '{"A":"a","B":"b","C":"c","D":"d","E":"e"}', 'A');
-- C belum mengisi WA / instansi / minat
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000c');
set role authenticated;
select pg_temp.harap_error($$select public.mulai_tryout('10000000-0000-0000-0000-0000000000f9')$$, 'PROFIL_BELUM_LENGKAP');
reset role;
update profiles set nama = 'Peserta C', no_wa = '081299990000', instansi = 'Kemenkumham', program_minat = 'SKB' where email = 'c@uji.id';
set role authenticated;
do $$ begin
  assert (public.mulai_tryout('10000000-0000-0000-0000-0000000000f9')) is not null, 'profil lengkap boleh mulai';
end $$;
reset role;

\echo '19. Peserta bisa mengisi kolom baru sendiri, bukan milik orang lain'
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000c');
set role authenticated;
update profiles set wa_info = true, program_minat = 'KEDUANYA' where id = '00000000-0000-0000-0000-00000000000c';
update profiles set wa_info = true where id = '00000000-0000-0000-0000-00000000000b';   -- RLS: tidak berpengaruh
reset role;
do $$ begin
  assert (select wa_info from profiles where email = 'c@uji.id'), 'C menyimpan persetujuan';
  assert not (select wa_info from profiles where email = 'b@uji.id'), 'tidak bisa mengubah profil orang lain';
  assert (select profil_diperbarui from profiles where email = 'c@uji.id') is not null, 'waktu pembaruan tercatat';
end $$;

\echo '20. Database peserta khusus admin, filter minat'
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000c');
set role authenticated;
select pg_temp.harap_error($$select public.admin_database_peserta(null)$$, 'KHUSUS_ADMIN');
select pg_temp.harap_error($$select public._rapikan_wa('08')$$, 'permission');
reset role;
select pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
set role authenticated;
do $$ declare j json; begin
  j := public.admin_database_peserta(null);
  assert json_array_length(j) = 4, 'semua akun tampil';
  j := public.admin_database_peserta('SKD');
  assert json_array_length(j) = 1, 'filter SKD menyertakan KEDUANYA saja (C)';
  assert (j->0->>'lengkap')::boolean, 'C lengkap';
end $$;
reset role;

\echo 'SEMUA UJI v3.1 LULUS'
