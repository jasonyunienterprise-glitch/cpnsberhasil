-- Uji migrasi v3.9 (selesaikan atomik + disimpan_at + kolom admin)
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
create or replace function pg_temp.q(n int) returns text language sql as $$
  select id::text from public.questions where tryout_id = '10000000-0000-0000-0000-000000000099' and nomor = n $$;

-- TO khusus uji: 2 soal TWK (kunci A) + 1 soal TKP (bobot E=5)
insert into public.tryouts (id, judul, jenis, mulai, selesai, pengumuman, durasi_menit, perlu_voucher, pembahasan)
values ('10000000-0000-0000-0000-000000000099', 'Uji kirim aman', 'SKD', now() - interval '1 day', now() + interval '5 days', null, 100, false, 'langsung');
insert into public.questions (tryout_id, nomor, subtes, soal, opsi, kunci, bobot)
select '10000000-0000-0000-0000-000000000099', n, case when n <= 2 then 'TWK' else 'TKP' end, 'Soal ' || n,
       '{"A":"a","B":"b","C":"c","D":"d","E":"e"}'::jsonb,
       case when n <= 2 then 'A' end, case when n > 2 then '{"A":1,"B":2,"C":3,"D":4,"E":5}'::jsonb end
from generate_series(1, 3) n;
alter table public.attempts disable trigger attempts_wajib_profil;   -- data uji saja (profil uji tidak lengkap)
insert into public.attempts (id, tryout_id, user_id, batas) values
  ('30000000-0000-0000-0000-00000000000a', '10000000-0000-0000-0000-000000000099', '00000000-0000-0000-0000-00000000000a', now() + interval '1 hour'),
  ('30000000-0000-0000-0000-00000000000b', '10000000-0000-0000-0000-000000000099', '00000000-0000-0000-0000-00000000000b', now() - interval '1 minute'),
  ('30000000-0000-0000-0000-00000000000c', '10000000-0000-0000-0000-000000000099', '00000000-0000-0000-0000-00000000000c', now() + interval '1 hour');
alter table public.attempts enable trigger attempts_wajib_profil;

\echo '34. simpan_jawaban mengisi disimpan_at'
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000a');
do $$ declare a uuid := '30000000-0000-0000-0000-00000000000a'; begin
  perform simpan_jawaban(a, jsonb_build_object(pg_temp.q(1), 'A'));
  assert (select disimpan_at from attempts where id = a) is not null, 'disimpan_at terisi';
end $$;

\echo '35. selesaikan dengan sisa jawaban: jawaban terakhir ikut dinilai dalam satu panggilan'
do $$ declare a uuid := '30000000-0000-0000-0000-00000000000a'; r json; begin
  r := selesaikan(a, jsonb_build_object(pg_temp.q(2), 'b', pg_temp.q(3), 'E'), '[]'::jsonb);
  assert (r->>'sisa_diterima')::boolean, 'sisa jawaban diterima';
  assert (r->>'jumlah_jawaban')::int = 3, 'tiga jawaban tersimpan';
  assert (select jawaban->>pg_temp.q(2) from attempts where id = a) = 'B', 'huruf kecil dinormalkan';
  assert (select total from attempts where id = a) = 10, 'skor: 5 (benar) + 0 (salah) + 5 (TKP E) = 10';
  assert (select status from attempts where id = a) = 'selesai', 'status selesai';
end $$;

\echo '36. Kirim kedua tidak mengubah hasil (satu sesi, satu hasil akhir)'
do $$ declare a uuid := '30000000-0000-0000-0000-00000000000a'; r json; t1 timestamptz; begin
  select selesai into t1 from attempts where id = a;
  r := selesaikan(a, jsonb_build_object(pg_temp.q(2), 'A'));
  assert not (r->>'sisa_diterima')::boolean, 'jawaban setelah selesai ditolak';
  assert (r->>'total')::int = 10, 'skor tetap';
  assert (select jawaban->>pg_temp.q(2) from attempts where id = a) = 'B', 'jawaban tidak berubah';
  assert (select selesai from attempts where id = a) = t1, 'waktu selesai tidak berubah';
  r := selesaikan(a);   -- panggilan lama (satu argumen) tetap berjalan
  assert (r->>'total')::int = 10, 'panggilan satu argumen';
end $$;
select pg_temp.harap_error($$select simpan_jawaban('30000000-0000-0000-0000-00000000000a', '{}'::jsonb)$$, 'SUDAH_SELESAI');

\echo '37. Lewat batas waktu + 15 detik: sisa jawaban diabaikan, attempt tetap dinilai'
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000b');
do $$ declare a uuid := '30000000-0000-0000-0000-00000000000b'; r json; begin
  r := selesaikan(a, jsonb_build_object(pg_temp.q(1), 'A'));
  assert not (r->>'sisa_diterima')::boolean, 'terlambat: tidak diterima';
  assert (select status from attempts where id = a) = 'selesai', 'tetap dinilai';
  assert (select coalesce(total, 0) from attempts where id = a) = 0, 'skor 0 tanpa jawaban';
end $$;

\echo '38. Peserta lain tidak bisa mengirim untuk attempt orang lain'
select pg_temp.harap_error($$select selesaikan('30000000-0000-0000-0000-00000000000c', '{}'::jsonb)$$, 'TIDAK_DITEMUKAN');
do $$ begin assert (select status from attempts where id = '30000000-0000-0000-0000-00000000000c') = 'berjalan', 'attempt C tidak tersentuh'; end $$;

\echo '39. Admin melihat jumlah jawaban tersimpan dan waktu simpan terakhir'
select pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
do $$ declare j json; x json; begin
  j := admin_peserta('10000000-0000-0000-0000-000000000099');
  assert (j->>'jumlah_soal')::int = 3, 'jumlah soal';
  select e into x from json_array_elements(j->'daftar') e where e->>'attempt_id' = '30000000-0000-0000-0000-00000000000a';
  assert (x->>'jumlah_jawaban')::int = 3, 'jumlah jawaban';
  assert x->>'disimpan_at' is not null, 'disimpan_at ada';
end $$;
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000a');
select pg_temp.harap_error($$select admin_peserta('10000000-0000-0000-0000-000000000099')$$, 'KHUSUS_ADMIN');

\echo '40. Fungsi bantu tidak bisa dipanggil dari browser'
do $$ begin
  assert not has_function_privilege('authenticated', 'public._terapkan_jawaban(uuid, jsonb, jsonb)', 'execute'), '_terapkan_jawaban tertutup';
  assert not has_function_privilege('anon', 'public.selesaikan(uuid, jsonb, jsonb)', 'execute'), 'anon tidak bisa selesaikan';
  assert has_function_privilege('authenticated', 'public.selesaikan(uuid, jsonb, jsonb)', 'execute'), 'peserta bisa selesaikan';
end $$;
\echo 'SEMUA UJI v3.9 LULUS'
