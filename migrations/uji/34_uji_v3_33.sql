-- Uji migrasi v3.33 (latihan psikotes)
\set ON_ERROR_STOP on
set client_min_messages = warning;
create or replace function pg_temp.sebagai(n int) returns void language sql as $$ select set_config('uji.uid', case n when 0 then '' when 99 then '00000000-0000-0000-0000-0000000000ad' else '33000000-0000-0000-0000-00000000000' || n end, false) $$;
create or replace function pg_temp.galat(q text) returns text language plpgsql as $$ begin execute q; return 'TIDAK ADA GALAT'; exception when others then return sqlerrm; end $$;
insert into auth.users (id, email, raw_user_meta_data) select ('33000000-0000-0000-0000-00000000000' || n)::uuid, 'ps' || n || '@uji.id', jsonb_build_object('full_name', 'Ps ' || n) from generate_series(1, 4) n;
-- 1 = tanpa akses, 2 = Full Akses SKB, 3 = Full Akses SKB kedaluwarsa, 4 = Full Akses SKD
insert into public.entitlements (user_id, program, sumber, mulai, berakhir) values ('33000000-0000-0000-0000-000000000002', 'SKB', 'admin', now(), null),
  ('33000000-0000-0000-0000-000000000003', 'SKB', 'admin', now() - interval '9 days', now() - interval '1 day'), ('33000000-0000-0000-0000-000000000004', 'SKD', 'admin', now(), null);
insert into public.psikotes_tes (id, grup, nama, jenis, menit, gratis, aktif, urutan, pengaturan) values
 ('u-kre', 'G', 'Kraepelin', 'kreplin', null, true, true, 1, '{"mode":[{"nama":"S","n":3,"d":15}],"batas":{"cepat":[20,35]}}'),
 ('u-pau', 'G', 'Pauli', 'pauli', null, false, true, 2, '{"mode":[{"nama":"S","n":2,"d":15}],"batas":{"cepat":[20,35]}}'),
 ('u-pil', 'G', 'Pilihan', 'pilihan', 10, false, true, 3, '{"batas":{"skor":[60,80]}}'),
 ('u-isi', 'G', 'Isian', 'isian', 10, false, true, 4, '{"batas":{"skor":[60,80]}}'),
 ('u-pas', 'G', 'Pasangan', 'pasangan', null, false, true, 5, '{"batas":{"aspek":[4,7]}}'),
 ('u-dis', 'G', 'Disc', 'disc', null, false, true, 6, '{}'),
 ('u-pan', 'G', 'Panduan', 'panduan', 10, false, true, 7, '{"panduan":{"cara":["x"]}}'),
 ('u-mati', 'G', 'Mati', 'pilihan', 10, true, false, 8, '{}');
insert into public.psikotes_soal (tes_id, nomor, soal, opsi, kunci, pembahasan, cek) values
 ('u-pil', 1, 'p1', '["a","b","c"]', 'A', 'alasan', false), ('u-pil', 2, 'p2', '["a","b","c"]', 'B|C', '', true), ('u-pil', 3, 'p3', '["a","b"]', null, 'tanpa kunci', true), ('u-pil', 4, 'p4', '["a","b"]', 'B', '', false),
 ('u-isi', 1, '1 - 1 x 1 - 1', null, '-1', '', false), ('u-isi', 2, 'kata', null, 'GUA|GOA', '', false), ('u-isi', 3, 'x', null, '2.5', '', false),
 ('u-pas', 1, '', '["a","b"]', 'Teliti|Tenang', '', false), ('u-pas', 2, '', '["a","b"]', 'Tenang|Teliti', '', false),
 ('u-dis', 1, '', '["a","b","c","d"]', 'S|D|C|I', '', false);

\echo '991. Tabel tertutup untuk peserta, fungsi pembantu tidak bisa dipanggil'
do $$ begin
  assert not has_table_privilege('anon', 'public.psikotes_soal', 'select') and not has_table_privilege('authenticated', 'public.psikotes_hasil', 'select');
  assert not has_function_privilege('authenticated', 'public._psikotes_benar(text,text)', 'execute') and not has_function_privilege('anon', 'public.psikotes_mulai(text,int)', 'execute');
  assert (select bool_and(relrowsecurity) from pg_class where relname in ('psikotes_tes', 'psikotes_soal', 'psikotes_hasil'));
end $$;
grant usage on schema public to authenticated;
select pg_temp.sebagai(2); set role authenticated;
do $$ begin assert (select count(*) from public.psikotes_soal) = 0 and (select count(*) from public.psikotes_tes) = 0, 'peserta tidak boleh membaca soal langsung'; end $$;
reset role;

\echo '992. Akses: gratis untuk semua, sisanya Full Akses SKB yang masih berlaku; tes nonaktif hanya admin'
do $$ declare n int; j json; begin
  perform pg_temp.sebagai(0); assert pg_temp.galat('select public.psikotes_daftar()') = 'BELUM_LOGIN' and pg_temp.galat($q$select public.psikotes_mulai('u-kre')$q$) = 'BELUM_LOGIN';
  foreach n in array array[1, 3, 4] loop
    perform pg_temp.sebagai(n);
    assert pg_temp.galat($q$select public.psikotes_mulai('u-pil')$q$) = 'PSIKOTES_TERKUNCI' and pg_temp.galat($q$select public.psikotes_mulai('u-pan')$q$) = 'PSIKOTES_TERKUNCI';
    assert public.psikotes_mulai('u-kre')->>'id' is not null;
    j := public.psikotes_daftar(); assert (j->>'akses')::boolean = false and json_array_length(j->'tes') = 7;
  end loop;
  perform pg_temp.sebagai(2); j := public.psikotes_daftar();
  assert (j->>'akses')::boolean and j->'tes'->2->>'jumlah' = '3', 'soal tanpa kunci tidak dihitung';
  assert j::text not like '%panduan":{%' and j::text not like '%alasan%';
  assert pg_temp.galat($q$select public.psikotes_mulai('u-mati')$q$) = 'TIDAK_DITEMUKAN' and pg_temp.galat($q$select public.psikotes_mulai('u-kre', 5)$q$) = 'TIDAK_DITEMUKAN';
  perform pg_temp.sebagai(99); assert json_array_length(public.psikotes_daftar()->'tes') = 8 and pg_temp.galat($q$select public.psikotes_mulai('u-mati')$q$) = 'SOAL_BELUM_ADA';
end $$;

\echo '993. Pilihan: soal tanpa kunci jawaban, pengerjaan dilanjutkan, nilai benar, kirim ulang tidak menilai ulang'
do $$ declare j json; k json; id0 uuid; begin
  perform pg_temp.sebagai(2); j := public.psikotes_mulai('u-pil'); id0 := (j->>'id')::uuid;
  assert json_array_length(j->'soal') = 3 and j::text not like '%kunci%' and j::text not like '%alasan%', j::text;
  assert (j->>'sisa')::int between 595 and 600 and (public.psikotes_mulai('u-pil')->>'id')::uuid = id0;
  assert pg_temp.galat(format('select public.psikotes_lihat(%L)', id0)) = 'TIDAK_DITEMUKAN', 'kunci tidak boleh terbuka sebelum selesai';
  perform pg_temp.sebagai(4); assert pg_temp.galat(format('select public.psikotes_selesai(%L, ''{}'')', id0)) = 'TIDAK_DITEMUKAN';
  perform pg_temp.sebagai(2); assert pg_temp.galat(format('select public.psikotes_selesai(%L, ''[]'')', id0)) = 'JAWABAN_TIDAK_VALID';
  k := public.psikotes_selesai(id0, '{"1":"a","2":"C","3":"A","9":"A"}');
  assert (k->'hasil')::jsonb - 'lama' = '{"jumlah":3,"benar":2,"salah":0,"kosong":1,"skor":67}', k::text;
  assert k->'soal'->0->>'pembahasan' = 'alasan' and k->'soal'->1->>'cek' = 'false' and k->'soal'->1->>'catatan' = '' and k->'soal'->2->>'benar' = 'false';
  assert (public.psikotes_selesai(id0, '{"1":"C"}')->'hasil')::text = (k->'hasil')::text;
  perform pg_temp.sebagai(4); assert pg_temp.galat(format('select public.psikotes_lihat(%L)', id0)) = 'TIDAK_DITEMUKAN', 'hasil orang lain tertutup';
  perform pg_temp.sebagai(99); assert public.psikotes_lihat(id0)->'soal'->1->>'cek' = 'true';
end $$;

\echo '994. Isian: angka, koma, kata dengan dua ejaan'
do $$ declare j json; begin
  perform pg_temp.sebagai(2); j := public.psikotes_selesai((public.psikotes_mulai('u-isi')->>'id')::uuid, '{"1":"-1","2":" goa ","3":"2,50"}');
  assert j->'hasil'->>'benar' = '3', j::text;
  j := public.psikotes_selesai((public.psikotes_mulai('u-isi')->>'id')::uuid, '{"1":"1","2":"gu","3":"abc"}'); assert j->'hasil'->>'salah' = '3';
end $$;

\echo '995. Kraepelin dan Pauli dinilai dari angka server'
do $$ declare j json; h public.psikotes_hasil; a text; b text; d text; k json; begin
  perform pg_temp.sebagai(1); j := public.psikotes_mulai('u-kre'); d := j->'angka'->>0;
  assert json_array_length(j->'angka') = 3 and d ~ '^[1-9]{70}$' and d <> j->'angka'->>1;
  a := ((substr(d,1,1)::int + substr(d,2,1)::int) % 10)::text || ((substr(d,2,1)::int + substr(d,3,1)::int) % 10)::text || ((substr(d,3,1)::int + substr(d,4,1)::int + 1) % 10)::text;
  d := j->'angka'->>1; b := ((substr(d,1,1)::int + substr(d,2,1)::int) % 10)::text;
  assert pg_temp.galat(format('select public.psikotes_selesai(%L, ''["",""]'')', j->>'id')) = 'JAWABAN_KOSONG' and pg_temp.galat(format('select public.psikotes_selesai(%L, ''["1x"]'')', j->>'id')) = 'JAWABAN_TIDAK_VALID'
    and pg_temp.galat(format('select public.psikotes_selesai(%L, ''["1","1","1","1"]'')', j->>'id')) = 'JAWABAN_TIDAK_VALID';
  k := public.psikotes_selesai((j->>'id')::uuid, jsonb_build_array(a, b)); assert (k->'hasil'->'lajur')::text = '[[2, 1], [1, 0]]', k::text;
  assert (select angka is null and jawaban is null from public.psikotes_hasil where id = (j->>'id')::uuid);
  perform pg_temp.sebagai(2); j := public.psikotes_mulai('u-pau'); d := j->'angka'->>0; assert json_array_length(j->'angka') = 1 and length(d) = 130;
  a := ((substr(d,1,1)::int + substr(d,2,1)::int) % 10)::text; b := ((substr(d,2,1)::int + substr(d,3,1)::int) % 10)::text;   -- interval kedua melanjutkan deret
  assert (public.psikotes_selesai((j->>'id')::uuid, jsonb_build_array(a, b))->'hasil'->'lajur')::text = '[[1, 0], [1, 0]]';
end $$;

\echo '996. Gaya kerja dan gaya perilaku'
do $$ declare j json; i text; begin
  perform pg_temp.sebagai(2); i := public.psikotes_mulai('u-pas')->>'id';
  assert public.psikotes_mulai('u-pas')->'soal'->0->>'kunci' is null and public.psikotes_mulai('u-pas')->>'sisa' is null;
  assert pg_temp.galat(format('select public.psikotes_selesai(%L, ''{"1":"A"}'')', i)) = 'JAWABAN_BELUM_LENGKAP' and pg_temp.galat(format('select public.psikotes_selesai(%L, ''{"1":"C","2":"A"}'')', i)) = 'JAWABAN_TIDAK_VALID';
  assert (public.psikotes_selesai(i::uuid, '{"1":"A","2":"B"}')->'hasil'->'profil')::text = '{"Teliti": 2}';
  i := public.psikotes_mulai('u-dis')->>'id'; assert pg_temp.galat(format('select public.psikotes_selesai(%L, ''{"1":"AA"}'')', i)) = 'JAWABAN_TIDAK_VALID';
  assert (public.psikotes_selesai(i::uuid, '{"1":"AD"}')->'hasil'->'profil')::jsonb = '{"S":1,"I":-1}';
  assert public.psikotes_mulai('u-pan')->'panduan'->'cara'->>0 = 'x';
  assert json_array_length(public.psikotes_daftar()->'riwayat') = 6, json_array_length(public.psikotes_daftar()->'riwayat')::text;
end $$;

\echo '997. Admin: pengaturan, kunci, dan hasil; peserta ditolak; tercatat di log'
do $$ declare s bigint; n int; h0 text; begin
  select id into s from public.psikotes_soal where tes_id = 'u-pil' and nomor = 3;
  perform pg_temp.sebagai(2);
  assert pg_temp.galat($q$select public.admin_psikotes_tes('u-pil', '{"gratis":true}')$q$) = 'KHUSUS_ADMIN' and pg_temp.galat(format('select public.admin_psikotes_soal(%s, ''x'', ''["a","b"]'', ''A'', '''', false)', s)) = 'KHUSUS_ADMIN' and pg_temp.galat('select public.admin_psikotes_hasil()') = 'KHUSUS_ADMIN';
  perform pg_temp.sebagai(99); select count(*) into n from public.audit_log; select md5(string_agg(x::text, '|' order by id)) into h0 from public.psikotes_hasil x;
  assert pg_temp.galat($q$select public.admin_psikotes_tes('u-pil', '{"batas":{"skor":[80,60]}}')$q$) = 'BATAS_TIDAK_VALID' and pg_temp.galat($q$select public.admin_psikotes_tes('u-pil', '{"batas":{"lain":[1,2]}}')$q$) = 'BATAS_TIDAK_VALID'
    and pg_temp.galat($q$select public.admin_psikotes_tes('u-dis', '{"batas":{"skor":[1,2]}}')$q$) = 'BATAS_TIDAK_VALID' and pg_temp.galat($q$select public.admin_psikotes_tes('u-pil', '{"menit":0}')$q$) = 'MENIT_TIDAK_VALID' and pg_temp.galat($q$select public.admin_psikotes_tes('u-pas', '{"menit":5}')$q$) = 'MENIT_TIDAK_VALID';
  perform public.admin_psikotes_tes('u-pil', '{"gratis":true,"menit":12,"batas":{"skor":[50,75]}}');
  assert (select gratis and aktif and menit = 12 and pengaturan->'batas'->'skor' = '[50,75]' from public.psikotes_tes where id = 'u-pil');
  assert pg_temp.galat(format('select public.admin_psikotes_soal(%s, ''x'', ''["a","b"]'', ''C'', '''', false)', s)) = 'KUNCI_TIDAK_VALID' and pg_temp.galat(format('select public.admin_psikotes_soal(%s, ''x'', ''["a"]'', ''A'', '''', false)', s)) = 'SOAL_TIDAK_VALID';
  perform public.admin_psikotes_soal(s, 'p3 baru', '["a","b"]', 'b', 'karena', false);
  assert (select kunci = 'B' and not cek and soal = 'p3 baru' from public.psikotes_soal where id = s);
  assert (select count(*) from public.audit_log) = n + 2;
  assert (select md5(string_agg(x::text, '|' order by id)) from public.psikotes_hasil x) = h0, 'hasil lama tidak dinilai ulang';
  assert public.admin_psikotes_hasil('u-pil', 'ps2')->>'total' = '1' and public.admin_psikotes_hasil(null, 'tidak ada')->>'total' = '0';
  perform pg_temp.sebagai(1); assert json_array_length(public.psikotes_mulai('u-pil')->'soal') = 4;
end $$;

\echo '998. Menghapus akun ikut menghapus hasil latihannya'
delete from auth.users where id::text like '33000000%';
do $$ begin assert (select count(*) from public.psikotes_hasil where user_id::text like '33000000%') = 0; end $$;
delete from public.psikotes_tes where id like 'u-%';
\echo '999. SEMUA UJI v3.33 LULUS'
