-- Uji migrasi v3.43 (akses, ulasan ke Telegram, kesamaan soal, alat Admin). Telegram memakai net tiruan dari uji 20.
\set ON_ERROR_STOP on
set client_min_messages = error;
create or replace function pg_temp.sebagai(n uuid) returns void language sql as $$ select set_config('uji.uid', coalesce(n::text, ''), false), set_config('request.jwt.claims', case when n is null then '' else json_build_object('sub', n, 'role', 'authenticated')::text end, false), set_config('request.jwt.claim.sub', coalesce(n::text, ''), false) $$;
create or replace function pg_temp.galat(q text) returns text language plpgsql as $$ begin execute q; return 'TIDAK ADA GALAT'; exception when others then return sqlerrm; end $$;
create or replace function pg_temp.adm() returns uuid language sql as $$ select '00000000-0000-0000-0000-0000000000ad'::uuid $$;
insert into auth.users (id, email) values ('43000000-0000-0000-0000-0000000000a1', 'mutu@uji.id') on conflict do nothing;
insert into public.profiles (id, nama) values ('43000000-0000-0000-0000-0000000000a1', 'Uji Mutu') on conflict (id) do nothing;
create or replace function pg_temp.paket(p uuid, j text, aktif boolean default true) returns void language sql as $$
  insert into public.tryouts (id, judul, program, tipe, jenis, mode_akses, durasi_menit, aktif, pakai_jadwal) values (p, j, 'SKB', 'FULL', 'SKB', 'berbayar', 90, aktif, false) $$;
create or replace function pg_temp.soal(p uuid, dari int, sampai int, urut text default 'naik', geser int default 0) returns void language sql as $$
  insert into public.questions (tryout_id, nomor, subtes, topik, soal, opsi, kunci, pembahasan)
  select p, row_number() over (order by case urut when 'naik' then i else -i end), 'HUKUM PERDATA', 'T', 'Mutu ' || md5((i + geser)::text) || ' ' || md5('z' || (i + geser)) || ' adalah …',
    jsonb_build_object('A', 'a ' || md5('a' || i + geser), 'B', 'b ' || md5('b' || i + geser), 'C', 'c ' || md5('c' || i + geser), 'D', 'd ' || md5('d' || i + geser), 'E', 'e ' || md5('e' || i + geser)), 'B', 'Bahas ' || i + geser from generate_series(dari, sampai) i $$;
create or replace function pg_temp.id(n int) returns uuid language sql as $$ select ('43430000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
create or replace function pg_temp.berkas(p uuid) returns jsonb language sql as $$ select jsonb_agg(jsonb_build_object('soal', soal, 'opsi', opsi, 'kunci', kunci, 'bobot', bobot, 'pembahasan', pembahasan, 'gambar', gambar) order by nomor) from public.questions where tryout_id = p $$;

\echo '1041. Semua tabel baru terkunci dan fungsi Admin menolak peserta serta tamu'
do $$ declare f text; begin
  assert (select bool_and(relrowsecurity) from pg_class where relname in ('notif_ulasan', 'sidik_soal', 'pindai_paket', 'soal_mirip', 'keputusan_kemiripan', 'kasus_admin'));
  foreach f in array array['notif_ulasan', 'sidik_soal', 'pindai_paket', 'soal_mirip', 'keputusan_kemiripan', 'kasus_admin'] loop
    assert not has_table_privilege('authenticated', 'public.' || f, 'select') and not has_table_privilege('anon', 'public.' || f, 'select'), f; end loop;
  perform pg_temp.sebagai('43000000-0000-0000-0000-0000000000a1');
  foreach f in array array['admin_kotak_masuk()', 'admin_kesamaan()', 'admin_ulasan_kirim()', 'admin_ulasan_kirim_atur(false)', 'admin_kasus_atur(''x'',''selesai'')', 'admin_kesiapan(gen_random_uuid())', 'admin_salin_acara(gen_random_uuid(),''abc'')', 'admin_pindai_paket(gen_random_uuid())', 'admin_pindai_gagal(gen_random_uuid(),'''')',
    'admin_banding_paket(gen_random_uuid(),gen_random_uuid())', 'admin_cek_kesamaan(null,''[{}]'')', 'admin_putuskan_kesamaan(gen_random_uuid(),gen_random_uuid(),''sah'',''alasan'')', 'admin_catat_klasifikasi(gen_random_uuid(),''v'',null)', 'admin_ulasan_kirim_ulang(gen_random_uuid())'] loop
    assert pg_temp.galat('select public.' || f) = 'KHUSUS_ADMIN', f; end loop;
  assert not has_function_privilege('authenticated', 'public.ulasan_tg_proses()', 'execute') and not has_function_privilege('authenticated', 'public._segarkan_sidik(uuid,int)', 'execute') and not has_function_privilege('anon', 'public.katalog_tambahan()', 'execute');
end $$;

\echo '1042. Normalisasi menjaga negasi, angka, desimal, dan tanda hitung; format dan spasi diabaikan'
do $$ begin
  assert public._norma_soal('Undang-Undang  <b>Nomor 12</b> Tahun 2011 adalah …') = public._norma_soal('undang undang nomor 12 tahun 2011 ADALAH ....');
  assert public._norma_soal('x > 3') = public._norma_soal('x>3') and public._norma_soal('x > 3') <> public._norma_soal('x < 3');
  assert public._norma_soal('nilai -5') <> public._norma_soal('nilai 5') and public._norma_soal('1,5') <> public._norma_soal('15') and public._norma_soal('x²') <> public._norma_soal('x2') and public._norma_soal('5 m') <> public._norma_soal('5 km');
  assert public._norma_soal('yang bukan') <> public._norma_soal('yang');
  assert public._beda_soal(public._norma_soal('semua sah kecuali'), public._norma_soal('semua sah')) = 'negasi' and public._beda_soal('pasal 10 uu', 'pasal 11 uu') = 'angka';
end $$;

\echo '1043. Sepuluh paket identik 100 soal dengan urutan berbeda menjadi satu kelompok, 100/100 per pasangan'
select pg_temp.sebagai(pg_temp.adm()) \g /dev/null
do $$ declare i int; v json; k json; begin
  for i in 1..10 loop perform pg_temp.paket(pg_temp.id(i), 'Uji Paket ' || i || ' nama lain'); perform pg_temp.soal(pg_temp.id(i), 1, 100, case when i % 2 = 0 then 'turun' else 'naik' end); end loop;
  v := public.admin_kesamaan(pg_temp.id(1));
  assert (select x->>'status' from json_array_elements(v->'paket') x where x->>'id' = pg_temp.id(1)::text) = 'belum', 'belum diperiksa sebelum dipindai';
  for i in 1..10 loop loop exit when public.admin_pindai_paket(pg_temp.id(i))->>'status' = 'selesai'; end loop; end loop;
  v := public.admin_kesamaan();
  select x into k from json_array_elements(v->'kelompok') x where (x->'anggota')::jsonb ? pg_temp.id(1)::text;
  assert json_array_length(k->'anggota') = 10 and (k->>'n')::int = 100, 'satu kelompok: ' || k::text;
  assert (select count(*) from json_array_elements(v->'pasangan') x where (x->>'a') like '43430000%' and (x->>'b') like '43430000%' and (x->>'sama')::int = 100 and (x->>'na')::int = 100 and (x->>'nb')::int = 100 and (x->>'mirip')::int = 0) = 45, '45 pasangan 100/100';
end $$;

\echo '1044. Cek import: paket berbeda, hasil Salin, dan sebagian kecil soal tetap terdeteksi; versi paket sendiri tidak dihitung'
do $$ declare v json; p json; b jsonb; s uuid; begin
  b := pg_temp.berkas(pg_temp.id(1));
  v := public.admin_cek_kesamaan(null, b);
  assert json_array_length(v->'paket') = 10 and (select bool_and((x->>'sama')::int = 100 and (x->>'identik')::boolean) from json_array_elements(v->'paket') x);
  assert (select count(*) from json_array_elements(public.admin_cek_kesamaan(pg_temp.id(1), b)->'paket') x where x->>'tryout_id' = pg_temp.id(1)::text) = 0, 'diri sendiri';
  s := public.admin_salin_paket(pg_temp.id(1), 'Uji hasil salin');
  assert (select count(*) from json_array_elements(public.admin_cek_kesamaan(null, b)->'paket') x where x->>'tryout_id' = s::text) = 1, 'paket hasil salin terlihat';
  delete from public.tryouts where id = s;
  -- 40 dari 100 soal: 100% paket kecil, 40% file besar
  perform pg_temp.paket(pg_temp.id(20), 'Uji kecil'); perform pg_temp.soal(pg_temp.id(20), 1, 40, 'naik', 5000);
  perform pg_temp.paket(pg_temp.id(21), 'Uji besar', false); perform pg_temp.soal(pg_temp.id(21), 1, 100, 'turun', 5000);
  select x into p from json_array_elements(public.admin_cek_kesamaan(null, pg_temp.berkas(pg_temp.id(21)))->'paket') x where x->>'tryout_id' = pg_temp.id(20)::text;
  assert (p->>'sama')::int = 40 and (p->>'persen_file')::int = 40 and (p->>'persen_paket')::int = 100 and not (p->>'identik')::boolean, p::text;
end $$;

\echo '1045. Dua puluh soal diganti: 80/100 tetap identik dan versi lama tidak berlaku lagi'
do $$ declare v json; begin
  update public.questions set soal = 'Pengganti ' || md5('g' || nomor) || ' ' || md5('h' || nomor), opsi = jsonb_build_object('A', md5('p' || nomor), 'B', md5('q' || nomor)) where tryout_id = pg_temp.id(10) and nomor <= 20;
  assert (select x->>'status' from json_array_elements(public.admin_kesamaan(pg_temp.id(10))->'paket') x where x->>'id' = pg_temp.id(10)::text) = 'belum', 'hasil lama batal';
  perform public.admin_pindai_paket(pg_temp.id(10));
  v := public.admin_kesamaan(pg_temp.id(10));
  assert (select count(*) from json_array_elements(v->'pasangan') x where (x->>'sama')::int = 80 and (x->>'mirip')::int = 0) = 9, v->>'pasangan';
  assert json_array_length(v->'kelompok') = 0;
end $$;

\echo '1046. Variasi opsi, negasi, konflik kunci, angka, pembahasan, dan soal berulang dibedakan'
do $$ declare b jsonb; v json; r json; q jsonb; begin
  q := (select jsonb_build_object('soal', soal, 'opsi', opsi, 'kunci', kunci, 'pembahasan', pembahasan) from public.questions where tryout_id = pg_temp.id(1) and nomor = 1);
  b := jsonb_build_array(
    q || jsonb_build_object('opsi', jsonb_build_object('A', q->'opsi'->'B', 'B', q->'opsi'->'A', 'C', q->'opsi'->'C', 'D', q->'opsi'->'D', 'E', q->'opsi'->'E'), 'kunci', 'A'),           -- urutan opsi, isi kunci sama
    (select jsonb_build_object('soal', soal, 'opsi', opsi, 'kunci', 'C', 'pembahasan', pembahasan) from public.questions where tryout_id = pg_temp.id(1) and nomor = 2),                   -- kunci bentrok
    (select jsonb_build_object('soal', replace(soal, ' adalah', ' kecuali'), 'opsi', opsi, 'kunci', kunci, 'pembahasan', pembahasan) from public.questions where tryout_id = pg_temp.id(1) and nomor = 3),
    (select jsonb_build_object('soal', soal, 'opsi', opsi, 'kunci', kunci, 'pembahasan', 'Pembahasan lain') from public.questions where tryout_id = pg_temp.id(1) and nomor = 4),
    (select jsonb_build_object('soal', soal, 'opsi', opsi, 'kunci', kunci, 'pembahasan', pembahasan) from public.questions where tryout_id = pg_temp.id(1) and nomor = 5),
    (select jsonb_build_object('soal', soal, 'opsi', opsi, 'kunci', kunci, 'pembahasan', pembahasan) from public.questions where tryout_id = pg_temp.id(1) and nomor = 5));
  v := public.admin_cek_kesamaan(null, b, pg_temp.id(1));
  select x into r from json_array_elements(v->'paket') x where x->>'tryout_id' = pg_temp.id(1)::text;
  -- baris 5 dan 6 kembar, tetapi di paket hanya ada satu: cocok satu lawan satu
  assert (r->>'sama')::int = 4 and (r->>'urutan_beda')::int = 1 and (r->>'konflik_kunci')::int = 1 and (r->>'beda_bahas')::int = 1 and (r->>'mirip')::int = 1, r::text;
  assert json_array_length(v->'dalam_berkas') = 1 and (v->'dalam_berkas'->0->'baris')::text = '[4,5]', v->>'dalam_berkas';
  assert (select x->>'jenis' from json_array_elements(v->'rinci') x where (x->>'baris')::int = 2) = 'negasi' and (v->'rinci'->0->>'jenis') = 'kunci';
end $$;

\echo '1047. Bobot TKP dibandingkan menurut isi opsi'
do $$ declare a text; b text; c text; begin
  select jawab into a from public._sidik('s', '{"A":"satu","B":"dua"}', null, null, '{"A":5,"B":1}', '');
  select jawab into b from public._sidik('s', '{"A":"dua","B":"satu"}', null, null, '{"A":1,"B":5}', '');
  select jawab into c from public._sidik('s', '{"A":"dua","B":"satu"}', null, null, '{"A":5,"B":1}', '');
  assert a = b and a <> c;
end $$;

\echo '1048. Gambar yang isinya sama dikenali walau nama file berbeda'
do $$ declare a text; b text; c text; u text := 'https://x.supabase.co/storage/v1/object/public/uji43/'; begin
  if to_regclass('storage.objects') is null or not exists (select 1 from information_schema.columns where table_schema = 'storage' and table_name = 'objects' and column_name = 'metadata') then raise notice 'storage tiruan tidak tersedia'; return; end if;
  execute $q$insert into storage.buckets (id, name) values ('uji43', 'uji43')$q$;
  execute $q$insert into storage.objects (bucket_id, name, metadata) values ('uji43', 'lama satu.png', '{"eTag":"\"abc\""}'), ('uji43', 'baru.png', '{"eTag":"\"abc\""}'), ('uji43', 'lain.png', '{"eTag":"\"xyz\""}')$q$;
  a := public._kunci_gambar(u || 'lama%20satu.png'); b := public._kunci_gambar(u || 'baru.png'); c := public._kunci_gambar(u || 'lain.png');
  assert a = b and a <> c and a = 'sidik:abc', a; assert public._kunci_gambar(u || 'hilang.png') like 'nama:%';
end $$;

\echo '1049. Keputusan sah berlaku untuk versi yang ditinjau dan batal ketika soal berubah'
do $$ declare v json; begin
  assert pg_temp.galat(format('select public.admin_putuskan_kesamaan(%L,%L,''sah'','''')', pg_temp.id(1), pg_temp.id(2))) = 'ALASAN_WAJIB';
  perform public.admin_putuskan_kesamaan(pg_temp.id(2), pg_temp.id(1), 'sah', 'Latihan ulang resmi', pg_temp.id(2));
  assert (select x->>'keputusan' from json_array_elements(public.admin_kesamaan(pg_temp.id(1))->'pasangan') x where x->>'b' = pg_temp.id(2)::text) = 'sah';
  assert exists (select 1 from public.audit_log where aksi = 'putusan_kesamaan');
  perform pg_temp.sebagai('43000000-0000-0000-0000-0000000000a1');
  assert (select x->>'asal' from json_array_elements(public.katalog_tambahan()->'ulang') x where x->>'tryout_id' = pg_temp.id(2)::text) = 'Uji Paket 1 nama lain';
  perform pg_temp.sebagai(pg_temp.adm());
  update public.questions set pembahasan = 'diubah' where tryout_id = pg_temp.id(2) and nomor = 1;
  assert (select x->>'keputusan' from json_array_elements(public.admin_kesamaan(pg_temp.id(1))->'pasangan') x where x->>'b' = pg_temp.id(2)::text) is null;
  assert json_array_length(public.katalog_tambahan()->'ulang') = 0;
end $$;

\echo '1050. Pemindaian gagal tidak pernah tampil sebagai nol'
do $$ begin
  perform public.admin_pindai_gagal(pg_temp.id(3), 'koneksi putus');
  assert (select x->>'status' from json_array_elements(public.admin_kesamaan(pg_temp.id(3))->'paket') x where x->>'id' = pg_temp.id(3)::text) = 'gagal';
  assert (select x->>'s' from json_array_elements(public.admin_kesiapan(pg_temp.id(3))->'periksa') x where x->>'k' = 'Kesamaan soal') = 'hambat';
end $$;

\echo '1051. Kotak Masuk: kelompok identik satu kasus, selesai tidak menghapus masalah, dan terbuka lagi bila berubah'
do $$ declare v json; k text; begin
  v := public.admin_kotak_masuk();
  assert (select count(*) from json_array_elements(v->'kasus') x where x->>'kunci' like 'identik:%' and (x->>'jumlah')::int = 9) = 1, 'satu kasus untuk sembilan paket identik';
  assert (select count(*) from json_array_elements(v->'kasus') x where x->>'kunci' = 'pindai:' || pg_temp.id(3)) = 1;
  k := 'pindai:' || pg_temp.id(3);
  perform public.admin_kasus_atur(k, 'selesai', pg_temp.adm());
  assert (select x->>'status' from json_array_elements(public.admin_kotak_masuk()->'kasus') x where x->>'kunci' = k) = 'selesai';
  assert (select status from public.pindai_paket where tryout_id = pg_temp.id(3)) = 'gagal', 'hasil pemeriksaan tetap gagal';
  update public.pindai_paket set diperiksa_at = now() + interval '1 second' where tryout_id = pg_temp.id(3);
  assert (select x->>'status' from json_array_elements(public.admin_kotak_masuk()->'kasus') x where x->>'kunci' = k) = 'baru';
  assert pg_temp.galat('select public.admin_kasus_atur(''tidak:ada'',''selesai'')') = 'TIDAK_DITEMUKAN';
  assert pg_temp.galat(format('select public.admin_kasus_atur(%L,''diproses'',''43000000-0000-0000-0000-0000000000a1'')', k)) = 'TIDAK_VALID';
end $$;

\echo '1052. Kesiapan acara dan salin pengaturan tanpa soal, voucher, atau peserta'
do $$ declare v uuid; t public.tryouts; n json; begin
  insert into public.tryouts (id, judul, program, tipe, jenis, mode_akses, perlu_voucher, pakai_jadwal, mulai, selesai, durasi_menit, aktif) values (pg_temp.id(30), 'Acara Uji', 'SKB', 'FULL', 'SKB', 'voucher', true, true, now() + interval '1 day', now() + interval '2 day', 90, true);
  n := public.admin_kesiapan(pg_temp.id(30));
  assert (select x->>'s' from json_array_elements(n->'periksa') x where x->>'k' = 'Voucher') = 'hambat' and (select x->>'s' from json_array_elements(n->'periksa') x where x->>'k' = 'Jumlah soal') = 'hambat', n::text;
  perform pg_temp.soal(pg_temp.id(30), 1, 10, 'naik', 9000); insert into public.vouchers (kode, tryout_id, kuota) values ('UJIACARA43', pg_temp.id(30), 5);
  update public.questions set kunci = null where tryout_id = pg_temp.id(30) and nomor = 1;
  n := public.admin_kesiapan(pg_temp.id(30));
  assert (select x->>'s' from json_array_elements(n->'periksa') x where x->>'k' = 'Voucher') = 'siap' and (select x->>'s' from json_array_elements(n->'periksa') x where x->>'k' = 'Kesamaan soal') = 'belum' and (select x->>'s' from json_array_elements(n->'periksa') x where x->>'k' = 'Kunci dan bobot') = 'hambat', n::text;
  assert n::text not like '%UJIACARA43%', 'kode tidak ditampilkan';
  v := public.admin_salin_acara(pg_temp.id(30), 'Acara Uji 2'); select * into t from public.tryouts where id = v;
  assert not t.aktif and t.mode_akses = 'voucher' and t.pakai_jadwal and t.durasi_menit = 90 and not exists (select 1 from public.questions where tryout_id = v) and not exists (select 1 from public.vouchers where tryout_id = v) and not exists (select 1 from public.attempts where tryout_id = v);
end $$;

\echo '1053. Katalog peserta: hanya voucher yang masih bisa ditukar, tanpa kode dan kuota'
do $$ declare v json; begin
  perform pg_temp.sebagai('43000000-0000-0000-0000-0000000000a1');
  v := public.katalog_tambahan();
  assert (select count(*) from json_array_elements(v->'voucher') x where x->>'tryout_id' = pg_temp.id(30)::text) = 1 and v::text not like '%UJIACARA%' and v::text not like '%kuota%';
  update public.vouchers set terpakai = kuota where kode = 'UJIACARA43';
  assert (select count(*) from json_array_elements(public.katalog_tambahan()->'voucher') x where x->>'tryout_id' = pg_temp.id(30)::text) = 0;
  insert into public.vouchers (kode, tryout_id, kuota) values ('UJIBAYAR43', pg_temp.id(1), 5);
  assert (select count(*) from json_array_elements(public.katalog_tambahan()->'voucher') x where x->>'tryout_id' = pg_temp.id(1)::text) = 1, 'voucher paket berbayar tetap opsi sekunder';
  update public.vouchers set berlaku_sampai = now() - interval '1 minute' where kode = 'UJIBAYAR43';
  assert (select count(*) from json_array_elements(public.katalog_tambahan()->'voucher') x where x->>'tryout_id' = pg_temp.id(1)::text) = 0;
  perform pg_temp.sebagai(null); assert pg_temp.galat('select public.katalog_tambahan()') = 'BELUM_LOGIN';
end $$;

\echo '1054. Ulasan: satu antrean per ulasan, rollback tidak meninggalkan antrean, edit dan moderasi tidak mengirim ulang'
update public.live_atur set tg_aktif = true, tg_chat_id = coalesce(tg_chat_id, '-1'), tg_lapor_ulasan = true, tg_maks_per_menit = 5 where id = 1;
truncate public.notif_ulasan;
create or replace function pg_temp.ulas(n int, b int, k text, izin boolean default true) returns uuid language sql as $$
  insert into public.ulasan (id, user_id, nama_publik, program, tipe, judul, bintang, nilai_soal, nilai_bahas, nilai_web, komentar, izin, sentimen, status)
  values (pg_temp.id(800 + n), '43000000-0000-0000-0000-0000000000a1', 'Uji M.', 'SKB', 'FULL', 'TO <Uji> & Co', b, 2, 2, 2, k, izin, case when b >= 4 then 'positif' when b = 3 then 'netral' else 'negatif' end, case when b >= 4 and izin then 'pending' else 'internal_only' end) returning id $$;
do $$ begin
  perform pg_temp.ulas(1, 1, 'Buruk <script> & "aneh" email a.b@c.com WA 0812-3456-7890 kode UJIACARA43 lihat https://x.id/a?token=1 dan bit.ly/abc'); perform pg_temp.ulas(2, 5, null, false); perform pg_temp.ulas(3, 4, repeat('panjang ', 60));
  begin perform pg_temp.ulas(4, 5, 'batal'); raise exception 'mundur'; exception when others then null; end;
  assert (select count(*) from public.notif_ulasan) = 3 and (select bool_and(status = 'antre') from public.notif_ulasan);
  update public.ulasan set status = 'approved' where id = pg_temp.id(803); update public.ulasan set catatan_admin = 'x';
  assert (select count(*) from public.notif_ulasan) = 3;
end $$;

\echo '1055. Isi pesan: bintang tepat, karakter aman, data pribadi dan kode dibuang, panjang dibatasi'
do $$ declare a text := public._teks_ulasan(pg_temp.id(801)); b text := public._teks_ulasan(pg_temp.id(802)); c text := public._teks_ulasan(pg_temp.id(803)); begin
  assert a like '%★☆☆☆☆  1/5%' and b like '%★★★★★  5/5%Tanpa komentar%Anonim%' and c like '%★★★★☆  4/5%';
  assert a like '%&lt;script&gt; &amp;%' and a like '%TO &lt;Uji&gt; &amp; Co%', a;
  assert a not like '%a.b@c%' and a not like '%3456%' and a not like '%UJIACARA43%' and a not like '%x.id%' and a not like '%bit.ly%' and a like '%[email]%' and a like '%[nomor]%' and a like '%[kode]%' and a like '%[tautan]%', a;
  assert length(c) < 700 and c like '%…”%' and a like '%Masukan internal%' and a like '%tab=tUlasan&amp;ulasan=%' and a like '%WIB%', c;
end $$;

\echo '1056. Pengiriman: sukses menyimpan ID pesan, 429 dan 500 diulang bertahap, 400 gagal, tanpa jawaban perlu verifikasi'
select public.ulasan_tg_proses() as terkirim \gset
select public.ulasan_tg_proses() as ulang \gset
\if :{?terkirim}
do $$ declare r bigint; begin
  assert (select count(*) from public.notif_ulasan where status = 'dikirim' and coba = 1) = 3, 'tiga dikirim sekali walau diproses dua kali';
  insert into net._http_response (id, status_code, content) select request_id, 200, '{"ok":true,"result":{"message_id":4321}}' from public.notif_ulasan where ulasan_id = pg_temp.id(801);
  insert into net._http_response (id, status_code, content) select request_id, 429, '{"ok":false,"parameters":{"retry_after":120}}' from public.notif_ulasan where ulasan_id = pg_temp.id(802);
  update public.notif_ulasan set dikirim_at = now() - interval '6 minutes' where ulasan_id = pg_temp.id(803);
  perform public.ulasan_tg_proses();
  assert (select status = 'terkirim' and pesan_id = 4321 from public.notif_ulasan where ulasan_id = pg_temp.id(801));
  assert (select status = 'antre' and berikut_at >= now() + interval '119 seconds' from public.notif_ulasan where ulasan_id = pg_temp.id(802));
  assert (select status = 'verifikasi' from public.notif_ulasan where ulasan_id = pg_temp.id(803));
  update public.notif_ulasan set coba = 5, status = 'dikirim', request_id = 990001, dikirim_at = now() where ulasan_id = pg_temp.id(802);
  insert into net._http_response (id, status_code, content) values (990001, 500, 'x'); perform public.ulasan_tg_proses();
  assert (select status = 'gagal' and coba = 5 from public.notif_ulasan where ulasan_id = pg_temp.id(802));
  update public.notif_ulasan set coba = 1, status = 'dikirim', request_id = 990002, dikirim_at = now() where ulasan_id = pg_temp.id(802);
  insert into net._http_response (id, status_code, content) values (990002, 400, 'x'); perform public.ulasan_tg_proses();
  assert (select status = 'gagal' and coba = 1 from public.notif_ulasan where ulasan_id = pg_temp.id(802));
  perform pg_temp.sebagai(pg_temp.adm());
  assert (select count(*) from json_array_elements(public.admin_kotak_masuk()->'kasus') x where x->>'kunci' like 'tgulasan:%') = 2;
  assert pg_temp.galat(format('select public.admin_ulasan_kirim_ulang(%L)', pg_temp.id(801))) = 'TIDAK_VALID', 'yang terkirim tidak dikirim lagi';
  perform public.admin_ulasan_kirim_ulang(pg_temp.id(802)); assert (select status = 'antre' and coba = 0 from public.notif_ulasan where ulasan_id = pg_temp.id(802));
  delete from public.notif_ulasan where ulasan_id = pg_temp.id(802);
end $$;
\endif

\echo '1057. Bot rusak atau dimatikan tidak menggagalkan ulasan, dan ulasan lama tidak ikut terkirim saat dihidupkan'
do $$ begin
  perform public.admin_ulasan_kirim_atur(false); perform pg_temp.ulas(5, 5, 'saat mati');
  assert (select status from public.notif_ulasan where ulasan_id = pg_temp.id(805)) = 'lewati';
  perform public.admin_ulasan_kirim_atur(true); perform public.ulasan_tg_proses();
  assert (select status from public.notif_ulasan where ulasan_id = pg_temp.id(805)) = 'lewati';
  alter table public.notif_ulasan rename to notif_ulasan_x; perform pg_temp.ulas(6, 2, 'tabel antrean rusak'); alter table public.notif_ulasan_x rename to notif_ulasan;
  assert exists (select 1 from public.ulasan where id = pg_temp.id(806)), 'ulasan tetap tersimpan';
end $$;

delete from public.ulasan where id::text like '43430000%'; delete from public.vouchers where kode like 'UJI%43'; delete from public.tryouts where id::text like '43430000%' or judul = 'Acara Uji 2';
\echo 'SEMUA UJI v3.43 LULUS'
