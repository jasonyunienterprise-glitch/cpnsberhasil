-- Uji migrasi v3.10 (laporan soal, riwayat koreksi, dampak skor, soal tersimpan)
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
-- TO uji dari v3.9: soal 1–2 TWK kunci A, soal 3 TKP. Attempt A selesai (skor 10), B selesai (0), C berjalan.
create or replace function pg_temp.q(n int) returns uuid language sql as $$
  select id from public.questions where tryout_id = '10000000-0000-0000-0000-000000000099' and nomor = n $$;
-- Data uji dampak: B tercatat skor 0, tetapi jawabannya (1:A, 2:C, 3:E) bernilai 15 dengan kunci baru soal 2 = C
update public.attempts set jawaban = jsonb_build_object(pg_temp.q(1)::text, 'A', pg_temp.q(2)::text, 'C', pg_temp.q(3)::text, 'E')
 where id = '30000000-0000-0000-0000-00000000000b';

\echo '41. Peserta melaporkan soal; laporan sama yang masih terbuka tidak dobel'
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000a');
do $$ declare x uuid; y uuid; begin
  x := lapor_soal(pg_temp.q(2), 'kunci', 'Menurut saya jawabannya C');
  y := lapor_soal(pg_temp.q(2), 'kunci', 'Pasal 5 ayat 2');
  assert x = y, 'laporan yang sama diperbarui, bukan dobel';
  assert (select catatan from laporan_soal where id = x) = 'Pasal 5 ayat 2', 'catatan diperbarui';
  assert (select count(*) from laporan_soal) = 1, 'satu laporan';
  assert (select status from laporan_soal where id = x) = 'baru', 'status awal Baru';
end $$;
select pg_temp.harap_error($$select lapor_soal(pg_temp.q(1), 'lain', '  ')$$, 'CATATAN_WAJIB');
select pg_temp.harap_error($$select lapor_soal(pg_temp.q(1), 'asal', null)$$, 'JENIS_TIDAK_VALID');
select pg_temp.harap_error($$select lapor_soal(pg_temp.q(1), 'soal', repeat('x', 501))$$, 'CATATAN_TERLALU_PANJANG');

\echo '42. Hanya peserta paket itu yang bisa melapor; peserta hanya melihat laporannya sendiri'
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000d');
select pg_temp.harap_error($$select lapor_soal(pg_temp.q(1), 'soal', 'x')$$, 'TIDAK_BERHAK');
select pg_temp.sebagai(null);
select pg_temp.harap_error($$select lapor_soal(pg_temp.q(1), 'soal', 'x')$$, 'BELUM_LOGIN');
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000b');
do $$ begin perform lapor_soal(pg_temp.q(1), 'gambar', null); end $$;
set role authenticated;
do $$ begin assert (select count(*) from laporan_soal) = 1, 'B hanya melihat laporannya sendiri'; end $$;
select pg_temp.harap_error($$update laporan_soal set status = 'selesai'$$, 'permission denied');
reset role;

\echo '43. Antrean admin: jumlah per status, ubah status, peserta lain ditolak'
select pg_temp.harap_error($$select admin_laporan()$$, 'KHUSUS_ADMIN');
select pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
do $$ declare j json; ids uuid[]; begin
  j := admin_laporan();
  assert (j->'jumlah'->>'baru')::int = 2, 'dua laporan baru';
  assert json_array_length(j->'daftar') = 2, 'dua baris';
  assert (select count(*) from json_array_elements(j->'daftar') e where e->>'soal' = 'Soal 2' and e->>'pelapor' is not null) = 1, 'soal dan pelapor ikut';
  select array_agg(id) into ids from laporan_soal where jenis = 'gambar';
  assert admin_ubah_laporan(ids, 'ditinjau') = 1, 'satu diubah';
  assert (admin_laporan('ditinjau')->'jumlah'->>'ditinjau')::int = 1, 'filter status';
  assert json_array_length(admin_laporan('ditinjau')->'daftar') = 1, 'daftar tersaring';
  assert exists (select 1 from audit_log where aksi = 'ubah_laporan'), 'tercatat di log audit';
end $$;
select pg_temp.harap_error($$select admin_ubah_laporan(array[gen_random_uuid()], 'hapus')$$, 'STATUS_TIDAK_VALID');

\echo '44. Koreksi soal: alasan wajib, versi naik, riwayat sebelum/sesudah, laporan terkait selesai'
select pg_temp.harap_error($$select admin_koreksi_soal(pg_temp.q(2), '{"kunci":"C"}', 'ok')$$, 'ALASAN_WAJIB');
select pg_temp.harap_error($$select admin_koreksi_soal(pg_temp.q(2), '{"kunci":"Z"}', 'Kunci keliru')$$, 'KUNCI_TIDAK_VALID');
select pg_temp.harap_error($$select admin_koreksi_soal(pg_temp.q(2), '{"opsi":{"A":"a","B":"b"}}', 'Hapus opsi')$$, 'HURUF_OPSI_TETAP');
select pg_temp.harap_error($$select admin_koreksi_soal(pg_temp.q(3), '{"bobot":{"A":1,"B":2,"C":3,"D":4,"E":9}}', 'Bobot baru')$$, 'BOBOT_TIDAK_VALID');
do $$ declare r json; skor_a int; skor_b int; lap uuid; id_lama uuid := pg_temp.q(2); begin
  select total into skor_a from attempts where id = '30000000-0000-0000-0000-00000000000a';
  select total into skor_b from attempts where id = '30000000-0000-0000-0000-00000000000b';
  select id into lap from laporan_soal where jenis = 'kunci';
  r := admin_koreksi_soal(pg_temp.q(2), '{"kunci":"c","pembahasan":"Kunci diperbaiki ke C."}', 'Kunci keliru, dasar: Pasal 5 ayat 2', array[lap]);
  assert (r->>'versi')::int = 2 and (r->>'pengaruh_skor')::boolean, 'versi 2, berpengaruh ke skor';
  assert pg_temp.q(2) = id_lama, 'id soal tetap (jawaban peserta tetap terhubung)';
  assert (select kunci from questions where id = id_lama) = 'C', 'kunci huruf besar';
  assert (select sebelum->>'kunci' || '>' || (sesudah->>'kunci') from soal_riwayat where question_id = id_lama) = 'A>C', 'riwayat sebelum/sesudah';
  assert (select alasan from soal_riwayat where question_id = id_lama) like 'Kunci keliru%', 'alasan tersimpan';
  assert (select oleh_email from soal_riwayat where question_id = id_lama) = 'admin@uji.id', 'admin tercatat';
  assert (select status || '|' || tanggapan from laporan_soal where id = lap) like 'selesai|Kunci keliru%', 'laporan selesai + tanggapan';
  assert (select total from attempts where id = '30000000-0000-0000-0000-00000000000a') = skor_a, 'skor lama TIDAK berubah (A)';
  assert (select total from attempts where id = '30000000-0000-0000-0000-00000000000b') is not distinct from skor_b, 'skor lama TIDAK berubah (B)';
  assert exists (select 1 from audit_log where aksi = 'koreksi_soal'), 'tercatat di log audit';
end $$;
select pg_temp.harap_error($$select admin_koreksi_soal(pg_temp.q(2), '{"kunci":"C"}', 'Tidak ada yang berubah')$$, 'TIDAK_ADA_PERUBAHAN');

\echo '45. Perubahan langsung lewat SQL juga tercatat; perubahan tanpa isi baru tidak'
do $$ begin
  update questions set soal = 'Soal 1 (diperbaiki)' where id = pg_temp.q(1);
  assert (select versi from questions where id = pg_temp.q(1)) = 2, 'versi naik';
  assert (select alasan is null and not pengaruh_skor from soal_riwayat where question_id = pg_temp.q(1)), 'tanpa alasan, tidak memengaruhi skor';
  update questions set soal = soal where id = pg_temp.q(1);
  assert (select versi from questions where id = pg_temp.q(1)) = 2, 'tidak naik bila isi sama';
end $$;

\echo '46. Dampak koreksi: hanya membaca, menunjukkan skor dan peringkat yang akan berubah'
do $$ declare j json; sebelum text; begin
  select string_agg(id || ':' || coalesce(total, -1) || ':' || coalesce(lulus::text, '-'), ',' order by id) into sebelum from attempts;
  j := admin_dampak_koreksi('10000000-0000-0000-0000-000000000099');
  assert (j->>'diperiksa')::int = 2, 'dua attempt selesai diperiksa';
  assert (j->>'skor_berubah')::int = 1, 'hanya B yang berubah (0 → 15); A tetap 10';
  assert (j->>'peringkat_berubah')::int = 2, 'B naik ke peringkat 1, A turun ke 2';
  assert (j->'contoh'->0->>'baru')::int = 15, 'contoh memuat skor baru';
  assert (select string_agg(id || ':' || coalesce(total, -1) || ':' || coalesce(lulus::text, '-'), ',' order by id) from attempts) = sebelum, 'tidak ada skor yang berubah';
end $$;
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000a');
select pg_temp.harap_error($$select admin_dampak_koreksi('10000000-0000-0000-0000-000000000099')$$, 'KHUSUS_ADMIN');
select pg_temp.harap_error($$select admin_koreksi_soal(pg_temp.q(1), '{"soal":"x"}', 'Coba ubah')$$, 'KHUSUS_ADMIN');

\echo '47. Soal tersimpan: simpan, hapus, hanya dari attempt sendiri yang sudah selesai'
do $$ begin
  assert simpan_soal('30000000-0000-0000-0000-00000000000a', pg_temp.q(2)), 'tersimpan';
  assert simpan_soal('30000000-0000-0000-0000-00000000000a', pg_temp.q(2)), 'simpan ulang aman';
  assert (select count(*) from soal_tersimpan) = 1, 'satu baris';
  assert json_array_length(soal_tersimpan_saya()) = 1, 'muncul di daftar';
  assert (soal_tersimpan_saya()->0->>'kunci') = 'C', 'kunci ikut (pembahasan langsung dibuka)';
  assert (soal_tersimpan_saya()->0->>'jawab') = 'B', 'jawaban peserta ikut';
  assert not simpan_soal('30000000-0000-0000-0000-00000000000a', pg_temp.q(2), false), 'dihapus';
  assert json_array_length(soal_tersimpan_saya()) = 0, 'daftar kosong';
  perform simpan_soal('30000000-0000-0000-0000-00000000000a', pg_temp.q(3));
end $$;
select pg_temp.harap_error($$select simpan_soal('30000000-0000-0000-0000-00000000000b', pg_temp.q(1))$$, 'TIDAK_DITEMUKAN');
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000c');
select pg_temp.harap_error($$select simpan_soal('30000000-0000-0000-0000-00000000000c', pg_temp.q(1))$$, 'BELUM_SELESAI');

\echo '48. Hasil memuat id, nomor, versi, tersimpan, status laporan, dan catatan koreksi'
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000a');
do $$ declare h json; s2 json; s3 json; begin
  h := hasil('30000000-0000-0000-0000-00000000000a');
  select e into s2 from json_array_elements(h->'soal') e where (e->>'nomor')::int = 2;
  select e into s3 from json_array_elements(h->'soal') e where (e->>'nomor')::int = 3;
  assert (s2->>'id')::uuid = pg_temp.q(2) and (s2->>'versi')::int = 2, 'id dan versi';
  assert s2->'laporan'->>'status' = 'selesai', 'status laporan';
  assert s2->'koreksi'->>'alasan' like 'Kunci keliru%', 'catatan koreksi';
  assert (s2->'koreksi'->>'pengaruh_skor')::boolean, 'koreksi memengaruhi skor';
  assert (s3->>'tersimpan')::boolean and not (s2->>'tersimpan')::boolean, 'tanda tersimpan';
  assert (h->'skor'->>'total')::int = 10, 'skor yang ditampilkan tetap skor lama';
end $$;

\echo '49. daftar_tryout memuat nilai minimal untuk grafik'
do $$ declare d json; begin
  select e into d from json_array_elements(daftar_tryout()) e where e->>'id' = '10000000-0000-0000-0000-000000000099';
  assert d is not null, 'TO ada';
  assert (d::jsonb) ? 'pg_rinci' and (d::jsonb) ? 'pg_total', 'kolom nilai minimal ada';
end $$;

\echo '50. Tabel baru tidak bisa ditulis langsung dari browser; riwayat hanya untuk admin'
set role authenticated;
select pg_temp.harap_error($$insert into soal_tersimpan (user_id, tryout_id, nomor) values ('00000000-0000-0000-0000-00000000000a', '10000000-0000-0000-0000-000000000099', 1)$$, 'permission denied');
select pg_temp.harap_error($$insert into laporan_soal (user_id, tryout_id, nomor, jenis) values ('00000000-0000-0000-0000-00000000000a', '10000000-0000-0000-0000-000000000099', 1, 'soal')$$, 'permission denied');
do $$ begin assert (select count(*) from soal_riwayat) = 0, 'peserta tidak melihat riwayat'; end $$;
reset role;
do $$ begin
  assert not has_function_privilege('authenticated', 'public._riwayat_soal()', 'execute'), 'fungsi trigger tertutup';
  assert not has_function_privilege('anon', 'public.lapor_soal(uuid, text, text)', 'execute'), 'anon tidak bisa melapor';
end $$;
\echo 'SEMUA UJI v3.10 LULUS'
