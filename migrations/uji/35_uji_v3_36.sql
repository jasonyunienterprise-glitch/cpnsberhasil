-- Uji migrasi v3.36 (laporan psikotes)
\set ON_ERROR_STOP on
set client_min_messages = warning;
create or replace function pg_temp.sebagai(n int) returns void language sql as $$ select set_config('uji.uid', case n when 0 then '' when 99 then '00000000-0000-0000-0000-0000000000ad' else '33000000-0000-0000-0000-00000000000' || n end, false) $$;
create or replace function pg_temp.galat(q text) returns text language plpgsql as $$ begin execute q; return 'TIDAK ADA GALAT'; exception when others then return sqlerrm; end $$;
insert into auth.users (id, email, raw_user_meta_data) select ('33000000-0000-0000-0000-00000000000' || n)::uuid, 'ps' || n || '@uji.id', jsonb_build_object('full_name', 'Ps ' || n) from unnest(array[2, 4]) n;
insert into public.entitlements (user_id, program, sumber, mulai, berakhir) values ('33000000-0000-0000-0000-000000000002', 'SKB', 'admin', now(), null), ('33000000-0000-0000-0000-000000000004', 'SKD', 'admin', now(), null);
insert into public.psikotes_tes (id, grup, nama, jenis, menit, gratis, aktif, urutan, pengaturan) values
 ('u-kre', 'G', 'Kraepelin', 'kreplin', null, true, true, 1, '{"mode":[{"nama":"S","n":3,"d":15}],"batas":{"cepat":[20,35]}}'), ('u-pau', 'G', 'Pauli', 'pauli', null, false, true, 2, '{"mode":[{"nama":"S","n":2,"d":15}]}'),
 ('u-pil', 'G', 'Pilihan', 'pilihan', 10, false, true, 3, '{"batas":{"skor":[60,80]}}'), ('u-isi', 'G', 'Isian', 'isian', 10, false, true, 4, '{"batas":{"skor":[60,80]}}');
insert into public.psikotes_soal (tes_id, nomor, soal, opsi, kunci, pembahasan, cek) values
 ('u-pil', 1, 'p1', '["a","b","c"]', 'A', 'alasan', false), ('u-pil', 2, 'p2', '["a","b","c"]', 'B|C', '', true), ('u-pil', 4, 'p4', '["a","b"]', 'B', '', false),
 ('u-isi', 1, '1 - 1 x 1 - 1', null, '-1', '', false), ('u-isi', 2, 'kata', null, 'GUA|GOA', '', false), ('u-isi', 3, 'x', null, '2.5', '', false);
insert into public.psikotes_peta (tes_id, kompetensi, ukuran) values ('u-kre', 'teliti', 'teliti'), ('u-kre', 'tahan', 'tempo'), ('u-pau', 'teliti', 'teliti'), ('u-pau', 'tahan', 'tempo'), ('u-pil', 'logis', 'skor'), ('u-isi', 'ingat', 'skor') on conflict do nothing;

\echo '1001. Tabel tertutup untuk peserta dan pengunjung; fungsi pembantu tidak bisa dipanggil'
do $$ begin
  assert (select bool_and(relrowsecurity) from pg_class where relname in ('psikotes_peta', 'psikotes_tujuan', 'psikotes_izin', 'psikotes_laporan'));
  assert not has_table_privilege('authenticated', 'public.psikotes_laporan', 'select') and not has_table_privilege('authenticated', 'public.psikotes_izin', 'select');
  assert not has_function_privilege('anon', 'public.psikotes_buat_laporan(text,text)', 'execute') and not has_function_privilege('authenticated', 'public._psikotes_tingkat(jsonb,jsonb,text)', 'execute');
end $$;

\echo '1002. P0: skor, benar per soal, dan batas nilai tidak berubah saat admin mengubah kunci atau batas'
do $$ declare id0 uuid; a json; b json; begin
  perform pg_temp.sebagai(2); id0 := (public.psikotes_mulai('u-pil')->>'id')::uuid; a := public.psikotes_selesai(id0, '{"1":"A","2":"B","4":"A"}');
  assert a->'hasil'->>'skor' = '67' and (a->>'versi_hitung')::int = 1 and not (a->>'terlambat')::boolean, a::text;
  update public.psikotes_soal set kunci = 'B' where tes_id = 'u-pil' and nomor = 1; update public.psikotes_tes set pengaturan = jsonb_set(pengaturan, '{batas,skor}', '[10,20]') where id = 'u-pil';
  b := public.psikotes_lihat(id0);
  assert b->'pengaturan'->'batas'->>'skor' = '[60, 80]' and (select count(*) from json_array_elements(b->'soal') s where (s->>'benar')::boolean) = 2, b::text;
  assert (select string_agg(s->>'n', ',') from json_array_elements(b->'soal') s where (s->>'kunci_berubah')::boolean) = '1';
  update public.psikotes_soal set kunci = 'A' where tes_id = 'u-pil' and nomor = 1; update public.psikotes_tes set pengaturan = jsonb_set(pengaturan, '{batas,skor}', '[60,80]') where id = 'u-pil';
end $$;

\echo '1003. Kiriman terlambat tetap dinilai, tetapi ditandai; hasil lama tanpa versi tetap terbuka'
do $$ declare id0 uuid; a json; begin
  perform pg_temp.sebagai(2); id0 := (public.psikotes_mulai('u-isi')->>'id')::uuid; update public.psikotes_hasil set mulai = now() - interval '3 hours', batas = now() - interval '2 hours' where id = id0;
  a := public.psikotes_selesai(id0, '{"1":"-1","2":"gua","3":"2,5"}'); assert (a->>'terlambat')::boolean and a->'hasil'->>'skor' = '100';
  insert into public.psikotes_hasil (user_id, tes_id, mulai, selesai, jawaban, hasil) values ('33000000-0000-0000-0000-000000000004', 'u-pil', now(), now(), '{"1":"A"}', '{"jumlah":3,"benar":1,"salah":0,"kosong":2,"skor":33,"lama":60}') returning id into id0;
  perform pg_temp.sebagai(4); a := public.psikotes_lihat(id0); assert a->>'versi_hitung' is null and a->'pengaturan'->'batas'->>'skor' = '[60, 80]' and (a->'soal'->0->>'benar')::boolean and a->'soal'->0->>'kunci_berubah' is null;
end $$;

\echo '1004. Laporan: perlu login, akses, persetujuan, tujuan terbit, dan minimal satu hasil'
do $$ begin
  perform pg_temp.sebagai(99);
  perform public.admin_psikotes_tujuan('uji', '{"nama":"Uji tujuan","kompetensi":[{"id":"logis","nama":"Logis","peran":"utama","target":{"selaras":1.5,"dekat":0.75}},{"id":"teliti","nama":"Teliti","peran":"utama","target":{"selaras":1.5,"dekat":0.75}},{"id":"tahan","nama":"Tahan","peran":"pendukung","target":{"selaras":0.75,"dekat":0.5}},{"id":"ingat","nama":"Ingat","peran":"pendukung","target":{"selaras":0.75,"dekat":0.5}}]}', true);
  perform public.admin_psikotes_tujuan('uji-draf', '{"nama":"Uji draf","kompetensi":[{"id":"logis","nama":"Logis","peran":"utama","target":{"selaras":1.5,"dekat":0.75}}]}');
  assert pg_temp.galat($q$select public.admin_psikotes_tujuan('uji-b', '{"nama":"Salah","kompetensi":[{"id":"tidakada","nama":"X","peran":"utama","target":{"selaras":1.5,"dekat":0.75}}]}')$q$) = 'TUJUAN_TIDAK_VALID';
  assert pg_temp.galat($q$select public.admin_psikotes_tujuan('uji-b', '{"nama":"Salah","kompetensi":[{"id":"logis","nama":"X","peran":"utama","target":{"selaras":0.5,"dekat":0.75}}]}')$q$) = 'TUJUAN_TIDAK_VALID';
  perform pg_temp.sebagai(0); assert pg_temp.galat($q$select public.psikotes_buat_laporan('uji')$q$) = 'BELUM_LOGIN';
  perform pg_temp.sebagai(4); assert pg_temp.galat($q$select public.psikotes_buat_laporan('uji')$q$) = 'PSIKOTES_TERKUNCI' and pg_temp.galat($q$select public.admin_psikotes_tujuan('z', '{}')$q$) = 'KHUSUS_ADMIN';
  perform pg_temp.sebagai(2); assert pg_temp.galat($q$select public.psikotes_buat_laporan('uji')$q$) = 'BELUM_SETUJU';
  perform public.psikotes_izin('v1', true); perform public.psikotes_izin('v1', true); assert (select count(*) from public.psikotes_izin where user_id = '33000000-0000-0000-0000-000000000002') = 1;
  assert pg_temp.galat($q$select public.psikotes_buat_laporan('uji-draf')$q$) = 'TIDAK_DITEMUKAN' and public.psikotes_tujuan_daftar()::text not like '%Uji draf%' and public.psikotes_tujuan_daftar()->'izin'->>'versi' = 'v1';
end $$;

\echo '1005. Isi laporan: hasil terlambat tidak dipakai, satu tes utama belum cukup data, kunci dan jawaban tidak ikut'
do $$ declare l json; k jsonb; n int; begin
  perform pg_temp.sebagai(2); update public.psikotes_hasil set hasil = hasil || '{"lama":60}' where user_id = '33000000-0000-0000-0000-000000000002';
  insert into public.psikotes_hasil (user_id, tes_id, selesai, hasil) values ('33000000-0000-0000-0000-000000000002', 'u-kre', now(), '{"lajur":[[9,0],[11,0],[10,1],[10,0],[9,1],[9,0],[8,0],[8,1],[7,0],[7,1]],"detik":15,"lama":150}');
  l := public.psikotes_buat_laporan('uji', '  Formasi X '); k := (l->'isi'->'kompetensi')::jsonb;
  assert (select x->>'status' from jsonb_array_elements(k) x where x->>'id' = 'logis') = 'kurang' or (select (x->>'semua')::int from jsonb_array_elements(k) x where x->>'id' = 'logis') = 1, k::text;
  assert (select x->>'status' || (x->>'ada') from jsonb_array_elements(k) x where x->>'id' = 'teliti') = 'data1' and (select x->>'status' || (x->>'ada') from jsonb_array_elements(k) x where x->>'id' = 'ingat') = 'data0', k::text;
  assert (select t->'mutu'->>0 from json_array_elements(l->'isi'->'tes') t where t->>'tes' = 'u-isi') = 'terlambat' and l->>'formasi' = 'Formasi X' and l->>'review' = 'belum';
  assert l::text not like '%jawaban%' and l::text not like '%kunci%' and l::text not like '%alasan%';
  assert l->'isi'->'berikutnya'->0->>'tes' in ('u-pau', 'u-isi');
  assert (select count(*) = count(distinct x->>'tes') from json_array_elements(l->'isi'->'berikutnya') x), 'saran tes tidak boleh ganda';
  perform public.psikotes_buat_laporan('uji', 'Formasi X'); assert json_array_length(public.psikotes_laporan_daftar()) = 1, 'data sama tidak membuat laporan ganda';
end $$;

\echo '1006. Laporan dan tujuan terbit tidak bisa diubah; versi baru tidak mengubah laporan lama'
do $$ declare id0 uuid; a text; begin
  select id into id0 from public.psikotes_laporan; perform pg_temp.sebagai(2); a := public.psikotes_laporan_lihat(id0)::text;
  assert pg_temp.galat($q$update public.psikotes_laporan set isi = '{}'$q$) = 'LAPORAN_TETAP' and pg_temp.galat($q$update public.psikotes_tujuan set nama = 'Berubah' where kode = 'uji'$q$) = 'TUJUAN_SUDAH_TERBIT';
  perform pg_temp.sebagai(99); assert public.admin_psikotes_tujuan('uji', '{"nama":"Uji versi dua","kompetensi":[{"id":"logis","nama":"Logis","peran":"utama","target":{"selaras":1,"dekat":0.5}}]}', true) = 2;
  update public.psikotes_tes set pengaturan = jsonb_set(pengaturan, '{batas}', '{"cepat":[90,95]}') where id = 'u-kre';
  perform pg_temp.sebagai(2); assert public.psikotes_laporan_lihat(id0)::text = a and json_array_length(public.psikotes_tujuan_daftar()->'tujuan') >= 1;
  assert (public.psikotes_buat_laporan('uji')->'tujuan'->>'versi')::int = 2;
end $$;

\echo '1007. Laporan orang lain tertutup; admin boleh membuka dan tercatat'
do $$ declare id0 uuid; h uuid; n int; begin
  select id into id0 from public.psikotes_laporan where versi_tujuan = 1 and tujuan = 'uji'; select id into h from public.psikotes_hasil where user_id = '33000000-0000-0000-0000-000000000002' limit 1;
  perform pg_temp.sebagai(4); assert pg_temp.galat(format('select public.psikotes_laporan_lihat(%L)', id0)) = 'TIDAK_DITEMUKAN' and pg_temp.galat(format('select public.psikotes_hapus(%L)', id0)) = 'TIDAK_DITEMUKAN' and pg_temp.galat(format('select public.psikotes_hapus(%L)', h)) = 'TIDAK_DITEMUKAN';
  perform pg_temp.sebagai(99); select count(*) into n from public.audit_log; perform public.psikotes_laporan_lihat(id0); perform public.psikotes_lihat(h); assert (select count(*) from public.audit_log) = n + 2;
  perform pg_temp.sebagai(2); perform public.psikotes_laporan_lihat(id0); perform public.psikotes_lihat(h); assert (select count(*) from public.audit_log) = n + 2, 'membuka milik sendiri tidak dicatat';
end $$;

\echo '1010. Admin: status ditinjau butuh nama peninjau, tarik dan terbit, daftar laporan; peserta ditolak'
do $$ declare k text := '"kompetensi":[{"id":"logis","nama":"Logis","peran":"utama","target":{"selaras":1.5,"dekat":0.75}}]'; j json; begin
  perform pg_temp.sebagai(99);
  assert pg_temp.galat(format('select public.admin_psikotes_tujuan(''uji-c'', %L)', '{"nama":"Uji c","kriteria":"ahli",' || k || '}')) = 'PENINJAU_WAJIB';
  assert pg_temp.galat(format('select public.admin_psikotes_tujuan(''uji-c'', %L)', '{"nama":"Uji c","kriteria":"resmi","sumber":[{"nama":"Tanpa tautan","untuk":"x"}],' || k || '}')) = 'PENINJAU_WAJIB';
  assert public.admin_psikotes_tujuan('uji-c', ('{"nama":"Uji c","kriteria":"ahli","sumber":[{"nama":"Nama Psikolog","untuk":"Peninjauan"}],' || k || '}')::jsonb) = 1;
  perform public.admin_psikotes_tujuan_terbit('uji-c', 1, true); assert public.psikotes_tujuan_daftar()::text like '%Uji c%';
  perform public.admin_psikotes_tujuan_terbit('uji-c', 1, false); perform pg_temp.sebagai(2); assert public.psikotes_tujuan_daftar()::text not like '%Uji c%'; perform pg_temp.sebagai(99);
  assert pg_temp.galat($q$select public.admin_psikotes_tujuan_terbit('tidak-ada', 1, true)$q$) = 'TIDAK_DITEMUKAN';
  j := public.admin_psikotes_laporan('ps2'); assert (j->>'total')::int = 2 and json_array_length(j->'laporan') = 2 and j::text not like '%"isi"%';
  assert public.admin_psikotes_laporan('%')->>'total' = '0';
  assert pg_temp.galat($q$select public.admin_psikotes_peta('u-kre', 'teliti', 'ditinjau ahli', ' ')$q$) = 'PENINJAU_WAJIB';
  perform public.admin_psikotes_peta('u-kre', 'teliti', 'ditinjau ahli', 'Nama Psikolog'); assert (select validasi || peninjau from public.psikotes_peta where tes_id = 'u-kre' and kompetensi = 'teliti') = 'ditinjau ahliNama Psikolog';
  perform public.admin_psikotes_peta('u-kre', 'teliti', 'belum tervalidasi', null);
  perform pg_temp.sebagai(2); assert pg_temp.galat($q$select public.admin_psikotes_peta('u-kre', 'teliti', 'tervalidasi', 'x')$q$) = 'KHUSUS_ADMIN';
  assert pg_temp.galat('select public.admin_psikotes_laporan()') = 'KHUSUS_ADMIN' and pg_temp.galat($q$select public.admin_psikotes_tujuan_terbit('uji-c', 1, true)$q$) = 'KHUSUS_ADMIN';
end $$;

\echo '1011. Draf hanya untuk admin, batas 30 laporan per hari, sifat peserta tidak ada di daftar admin'
do $$ declare k text := '"kompetensi":[{"id":"logis","nama":"Logis","peran":"utama","target":{"selaras":1.5,"dekat":0.75}}]'; u uuid; n int; begin
  perform pg_temp.sebagai(99); perform public.admin_psikotes_tujuan('uji-d', ('{"nama":"Uji d",' || k || '}')::jsonb);
  assert public.psikotes_tujuan_daftar()::text like '%Uji d%', 'admin melihat draf';
  assert pg_temp.galat($q$select public.psikotes_buat_laporan('uji-d')$q$) in ('BELUM_SETUJU', 'BELUM_ADA_HASIL'), 'admin boleh mencoba draf';
  perform pg_temp.sebagai(2); assert public.psikotes_tujuan_daftar()::text not like '%Uji d%';
  perform public.psikotes_izin('v1', true); assert pg_temp.galat($q$select public.psikotes_buat_laporan('uji-d')$q$) = 'TIDAK_DITEMUKAN';
  u := auth.uid();
  insert into public.psikotes_laporan (user_id, tujuan, versi_tujuan, versi_hitung, isi) select u, 'uji-d', 1, 1, '{"tes":[],"kompetensi":[]}' from generate_series(1, 30);
  assert pg_temp.galat($q$select public.psikotes_buat_laporan('uji', 'formasi lain sekali')$q$) = 'LAPORAN_TERLALU_BANYAK';
  delete from public.psikotes_laporan where tujuan = 'uji-d';
  insert into public.psikotes_hasil (user_id, tes_id, selesai, hasil) values (u, 'u-pil', now(), '{"profil":{"Ketelitian":9}}');
  perform pg_temp.sebagai(99); assert public.admin_psikotes_hasil()::text like '%tertutup%' and public.admin_psikotes_hasil()::text not like '%Ketelitian": 9%';
  delete from public.psikotes_hasil where hasil = '{"profil":{"Ketelitian":9}}';
end $$;

\echo '1007b. Masa simpan: hanya hasil dan laporan yang lebih tua dari 24 bulan yang terhapus'
do $$ declare n int; begin
  insert into public.psikotes_hasil (user_id, tes_id, mulai, selesai, hasil) values ('33000000-0000-0000-0000-000000000004', 'u-kre', now() - interval '25 months', now() - interval '25 months', '{}'), ('33000000-0000-0000-0000-000000000004', 'u-kre', now() - interval '23 months', now() - interval '23 months', '{}');
  select count(*) into n from public.psikotes_hasil; assert public._psikotes_kedaluwarsa() = 1 and not has_function_privilege('authenticated', 'public._psikotes_kedaluwarsa()', 'execute');
  assert (select count(*) from public.psikotes_hasil) = n - 1; delete from public.psikotes_hasil where selesai < now() - interval '1 month';
end $$;

\echo '1008. Peserta bisa mencabut persetujuan dan menghapus datanya sendiri saja'
do $$ declare h uuid; begin
  perform pg_temp.sebagai(2); perform public.psikotes_izin('v1', false); assert pg_temp.galat($q$select public.psikotes_buat_laporan('uji')$q$) = 'BELUM_SETUJU';
  select id into h from public.psikotes_hasil where user_id = '33000000-0000-0000-0000-000000000002' and tes_id = 'u-kre'; assert public.psikotes_hapus(h) = 3, 'laporan yang memuat hasil itu ikut terhapus'; assert json_array_length(public.psikotes_laporan_daftar()) = 0;
  assert public.psikotes_hapus() = 2; assert (select count(*) from public.psikotes_hasil where user_id = '33000000-0000-0000-0000-000000000004') = 1;
end $$;
delete from auth.users where id::text like '33000000%';
do $$ begin assert (select count(*) from public.psikotes_laporan) = 0 and (select count(*) from public.psikotes_izin) = 0, 'menghapus akun ikut menghapus laporannya'; end $$;
delete from public.psikotes_tes where id like 'u-%';
\echo '1009. SEMUA uji v3.36 lulus'
