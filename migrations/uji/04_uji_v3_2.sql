-- Uji migrasi v3.2 (cek profil dengan nomor WA lama + harga paket)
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

\echo '21. Profil lengkap dengan nomor WA format lama (08...) boleh mulai TO'
-- tiru data lama: nomor tersimpan sebelum trigger perapian ada
alter table profiles disable trigger profiles_cek;
update profiles set nama = 'Peserta B', provinsi = 'Bali', instansi = 'Kejaksaan', program_minat = 'SKD', no_wa = '0812 7777 6666' where email = 'b@uji.id';
alter table profiles enable trigger profiles_cek;
insert into tryouts (id, judul, program, tipe, mode_akses, pakai_jadwal, durasi_menit)
values ('10000000-0000-0000-0000-0000000000f8', 'TO uji WA lama', 'SKD', 'MINI', 'gratis', false, 10);
insert into questions (tryout_id, nomor, subtes, soal, opsi, kunci)
values ('10000000-0000-0000-0000-0000000000f8', 1, 'TIU', 'Soal', '{"A":"a","B":"b","C":"c","D":"d","E":"e"}', 'A');
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000b');
set role authenticated;
do $$ begin
  assert (public.mulai_tryout('10000000-0000-0000-0000-0000000000f8')) is not null, 'nomor lama tidak boleh memblokir';
end $$;
reset role;

\echo '22. Menjalankan ulang migrasi merapikan nomor WA lama'
\ir ../v3_2_harga_profil.sql
do $$ begin
  assert (select no_wa from profiles where email = 'b@uji.id') = '6281277776666', 'nomor dirapikan ke 628';
end $$;

\echo '23. Harga: semua orang bisa membaca, harga promo & coret benar'
select pg_temp.sebagai(null);
set role anon;
do $$ declare j json; begin
  j := public.daftar_harga();
  assert json_array_length(j) = 4, 'empat harga';
  assert (select (x->>'harga')::int from json_array_elements(j) x where x->>'kode' = 'FULL_KOMBO') = 250000, 'kombo 250rb';
  assert (select (x->>'harga_dasar')::int from json_array_elements(j) x where x->>'kode' = 'FULL_KOMBO') = 300000, 'harga coret 300rb';
  assert (select (x->>'promo_aktif')::boolean from json_array_elements(j) x where x->>'kode' = 'FULL_KOMBO'), 'promo aktif';
end $$;
do $$ begin assert (select count(*) from harga_paket) = 0, 'tabel tidak terbaca anon'; end $$;
reset role;

\echo '24. Hanya admin yang bisa mengubah harga; validasi berjalan'
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000b');
set role authenticated;
select pg_temp.harap_error($$select public.admin_atur_harga('FULL_SKD', 'Full Akses SKD', 1000)$$, 'KHUSUS_ADMIN');
select pg_temp.harap_error($$update harga_paket set harga_dasar = 1$$, 'permission');
do $$ begin assert (select count(*) from harga_paket) = 0, 'peserta tidak bisa membaca tabel'; end $$;
reset role;
select pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
set role authenticated;
select pg_temp.harap_error($$select public.admin_atur_harga('FULL_SKD', 'Full Akses SKD', 150000, 150000)$$, 'HARGA_PROMO_TIDAK_VALID');
select pg_temp.harap_error($$select public.admin_atur_harga('FULL_SKD', 'Full Akses SKD', -5)$$, 'HARGA_TIDAK_VALID');
select pg_temp.harap_error($$select public.admin_atur_harga('FULL_SKD', 'Full Akses SKD', 150000, 99000, 'Flash', now() + interval '2 day', now() + interval '1 day')$$, 'PERIODE_PROMO_TIDAK_VALID');
-- flash sale yang sedang berjalan
select public.admin_atur_harga('FULL_SKD', 'Full Akses SKD', 150000, 99000, 'Flash Sale', now() - interval '1 hour', now() + interval '1 day');
-- flash sale yang baru mulai besok: harga belum turun
select public.admin_atur_harga('FULL_SKB', 'Full Akses SKB Hukum', 150000, 99000, 'Flash Sale', now() + interval '1 day', now() + interval '2 day');
do $$ declare j json; begin
  j := public.daftar_harga();
  assert (select (x->>'harga')::int from json_array_elements(j) x where x->>'kode' = 'FULL_SKD') = 99000, 'flash sale berlaku';
  assert (select x->>'promo_label' from json_array_elements(j) x where x->>'kode' = 'FULL_SKD') = 'Flash Sale', 'label promo';
  assert (select (x->>'harga')::int from json_array_elements(j) x where x->>'kode' = 'FULL_SKB') = 150000, 'promo terjadwal belum berlaku';
  assert (select x->>'promo_label' from json_array_elements(j) x where x->>'kode' = 'FULL_SKB') is null, 'label belum tampil';
  assert json_array_length(public.admin_daftar_harga()) = 4, 'admin melihat semua';
end $$;
-- promo dihapus: kembali ke harga dasar; paket dinonaktifkan: hilang dari daftar
select public.admin_atur_harga('FULL_SKD', 'Full Akses SKD', 150000, null);
select public.admin_atur_harga('PER_TO', 'Beli per Try Out', 25000, null, null, null, null, false);
do $$ declare j json; begin
  j := public.daftar_harga();
  assert (select (x->>'harga')::int from json_array_elements(j) x where x->>'kode' = 'FULL_SKD') = 150000, 'kembali normal';
  assert json_array_length(j) = 3, 'paket nonaktif disembunyikan';
end $$;
reset role;
do $$ begin
  assert (select count(*) from audit_log where aksi = 'ubah_harga') = 4, 'perubahan harga tercatat di audit';
end $$;

\echo 'SEMUA UJI v3.2 LULUS'
