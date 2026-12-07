-- Uji migrasi v3.11 (nilai ulang setelah koreksi kunci + pembatalan)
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
create or replace function pg_temp.q(n int) returns uuid language sql as $$
  select id from public.questions where tryout_id = '10000000-0000-0000-0000-000000000099' and nomor = n $$;
create or replace function pg_temp.skor(x text) returns int language sql as $$
  select total from public.attempts where id = ('30000000-0000-0000-0000-00000000000' || x)::uuid $$;
-- Keadaan dari uji v3.10: kunci soal 2 sudah dikoreksi A → C. A tercatat 10 (tetap 10), B tercatat 0 (seharusnya 15).
\set T '''10000000-0000-0000-0000-000000000099'''

\echo '51. Nilai ulang hanya untuk admin, dengan alasan dan konfirmasi yang diketik'
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000a');
select pg_temp.harap_error($$select admin_nilai_ulang('10000000-0000-0000-0000-000000000099', 'Kunci no 2 dikoreksi', 'NILAI ULANG')$$, 'KHUSUS_ADMIN');
select pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
select pg_temp.harap_error($$select admin_nilai_ulang('10000000-0000-0000-0000-000000000099', 'Kunci no 2 dikoreksi', 'ya')$$, 'KONFIRMASI_SALAH');
select pg_temp.harap_error($$select admin_nilai_ulang('10000000-0000-0000-0000-000000000099', ' ', 'NILAI ULANG')$$, 'ALASAN_WAJIB');
do $$ begin assert pg_temp.skor('b') = 0, 'belum ada yang berubah'; end $$;

\echo '52. Nilai ulang: hanya skor yang berbeda yang diubah, sebelum/sesudah tersimpan'
do $$ declare r json; begin
  r := admin_nilai_ulang('10000000-0000-0000-0000-000000000099', 'Kunci no 2 dikoreksi A ke C', 'NILAI ULANG');
  assert (r->>'diperiksa')::int = 2 and (r->>'berubah')::int = 1, 'dua diperiksa, satu berubah';
  assert pg_temp.skor('b') = 15 and pg_temp.skor('a') = 10, 'B 0 → 15, A tetap 10';
  assert (select benar || '/' || salah || '/' || kosong from attempts where id = '30000000-0000-0000-0000-00000000000b') = '2/0/0', 'benar/salah/kosong ikut';
  assert (select skor_twk || '/' || skor_tkp from attempts where id = '30000000-0000-0000-0000-00000000000b') = '10/5', 'skor per kategori ikut';
  assert (select dinilai_ulang_at is not null from attempts where id = '30000000-0000-0000-0000-00000000000b'), 'waktu nilai ulang tercatat';
  assert (select dinilai_ulang_at is null from attempts where id = '30000000-0000-0000-0000-00000000000a'), 'A tidak ditandai';
  assert (select count(*) from nilai_ulang_detail) = 1, 'satu baris detail';
  assert (select (lama->>'total')::int = 0 and (baru->>'total')::int = 15 from nilai_ulang_detail), 'sebelum/sesudah';
  assert exists (select 1 from audit_log where aksi = 'nilai_ulang'), 'log audit';
  assert (select status from attempts where id = '30000000-0000-0000-0000-00000000000c') = 'berjalan', 'attempt yang berjalan tidak disentuh';
end $$;

\echo '53. Setelah nilai ulang, dampak koreksi nol; nilai ulang kedua ditolak'
do $$ begin assert (admin_dampak_koreksi('10000000-0000-0000-0000-000000000099')->>'skor_berubah')::int = 0, 'dampak nol'; end $$;
select pg_temp.harap_error($$select admin_nilai_ulang('10000000-0000-0000-0000-000000000099', 'Ulang lagi saja', 'NILAI ULANG')$$, 'TIDAK_ADA_PERUBAHAN');

\echo '54. Peserta melihat skor lama dan baru di hasil'
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000b');
do $$ declare h json; begin
  h := hasil('30000000-0000-0000-0000-00000000000b');
  assert (h->'skor'->>'total')::int = 15, 'skor baru tampil';
  assert (h->'nilai_ulang'->>'total_lama')::int = 0 and (h->'nilai_ulang'->>'total_baru')::int = 15, 'info nilai ulang';
  assert h->'nilai_ulang'->>'alasan' like 'Kunci no 2%', 'alasan ikut';
  assert h->>'nilai_ulang_tryout' is not null, 'waktu nilai ulang Try Out';
  assert hasil('30000000-0000-0000-0000-00000000000b')->>'nilai_ulang_tryout' is not null, 'ada untuk peserta lain juga';
end $$;
set role authenticated;
do $$ begin assert (select count(*) from nilai_ulang) = 0, 'peserta tidak membaca tabel nilai ulang'; end $$;
reset role;

\echo '55. Pembatalan mengembalikan skor sebelumnya'
select pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
select pg_temp.harap_error($$select admin_batal_nilai_ulang((select max(id) from nilai_ulang), '')$$, 'ALASAN_WAJIB');
do $$ declare r json; begin
  r := admin_batal_nilai_ulang((select max(id) from nilai_ulang), 'Uji pembatalan');
  assert (r->>'dikembalikan')::int = 1, 'satu dikembalikan';
  assert pg_temp.skor('b') = 0, 'B kembali 0';
  assert (select dinilai_ulang_at is null from attempts where id = '30000000-0000-0000-0000-00000000000b'), 'tanda dihapus';
  assert hasil('30000000-0000-0000-0000-00000000000b')->'nilai_ulang' is null or json_typeof(hasil('30000000-0000-0000-0000-00000000000b')->'nilai_ulang') = 'null', 'info hilang dari hasil';
end $$;
select pg_temp.harap_error($$select admin_batal_nilai_ulang((select max(id) from nilai_ulang), 'Batal lagi')$$, 'SUDAH_DIBATALKAN');

\echo '56. Hanya penilaian ulang terakhir yang bisa dibatalkan'
do $$ declare n2 bigint; n3 bigint; begin
  n2 := (admin_nilai_ulang('10000000-0000-0000-0000-000000000099', 'Kunci no 2 = C', 'NILAI ULANG')->>'id')::bigint;
  assert pg_temp.skor('b') = 15, 'B 15';
  perform admin_koreksi_soal(pg_temp.q(2), '{"kunci":"A"}', 'Kembali ke kunci A setelah ditinjau');
  n3 := (admin_nilai_ulang('10000000-0000-0000-0000-000000000099', 'Kunci no 2 kembali A', 'NILAI ULANG')->>'id')::bigint;
  assert pg_temp.skor('b') = 10, 'B 10 (soal 2 salah lagi)';
  begin
    perform admin_batal_nilai_ulang(n2, 'Coba batalkan yang lama');
    raise exception 'GAGAL UJI: seharusnya ditolak';
  exception when others then
    if sqlerrm not like '%BUKAN_YANG_TERAKHIR%' then raise; end if;
  end;
  perform admin_batal_nilai_ulang(n3, 'Batalkan yang terakhir');
  assert pg_temp.skor('b') = 15, 'kembali ke 15';
  assert (select dinilai_ulang_at is not null from attempts where id = '30000000-0000-0000-0000-00000000000b'), 'masih tertanda dari n2';
  perform admin_batal_nilai_ulang(n2, 'Batalkan berikutnya');
  assert pg_temp.skor('b') = 0, 'kembali ke 0';
end $$;

\echo '57. Fungsi bantu tertutup'
do $$ begin
  assert not has_function_privilege('authenticated', 'public._skor_ulang(uuid)', 'execute'), '_skor_ulang tertutup';
  assert not has_function_privilege('anon', 'public.admin_nilai_ulang(uuid, text, text)', 'execute'), 'anon ditolak';
end $$;
\echo 'SEMUA UJI v3.11 LULUS'
