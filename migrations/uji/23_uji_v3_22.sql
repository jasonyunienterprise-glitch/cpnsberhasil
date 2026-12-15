-- Uji migrasi v3.22 (urutan Excel untuk Try Out SKB Hukum + pulihkan urutan)
\set ON_ERROR_STOP on
set client_min_messages = warning;
create or replace function pg_temp.sebagai(p uuid) returns void language sql as $$ select set_config('uji.uid', coalesce(p::text, ''), false) $$;

insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000e7', 'urut1@uji.id', '{"full_name":"Peserta Urut Satu"}'),
  ('00000000-0000-0000-0000-0000000000e8', 'urut2@uji.id', '{"full_name":"Peserta Urut Dua"}')
on conflict do nothing;
update public.profiles set nama = 'Peserta Urut', provinsi = 'DKI Jakarta', no_wa = '6281234567801', instansi = 'Uji', program_minat = 'SKB'
 where id in ('00000000-0000-0000-0000-0000000000e7', '00000000-0000-0000-0000-0000000000e8');

-- Try Out SKB lama: diimport dengan urutan dikelompokkan (nomor 1-3 HAPER, 4-6 PIDANA, 7-9 HTN, 10 HAPER kembar)
-- Urutan Excel asli: HAPER-1, PIDANA-1, HTN-1, HAPER-2, PIDANA-2, HTN-2, HAPER-3, PIDANA-3, HTN-3, HAPER-kembar
insert into public.tryouts (id, judul, jenis, program, tipe, mode_akses, pakai_jadwal, durasi_menit, pembahasan, aktif, acak_soal, acak_opsi) values
  ('10000000-0000-0000-0000-0000000002a1', 'TO SKB Urut', 'SKB', 'SKB', 'FULL', 'gratis', false, 100, 'langsung', true, true, false),
  ('10000000-0000-0000-0000-0000000002a2', 'Mini SKB Urut', 'SKB', 'SKB', 'MINI', 'gratis', false, 30, 'langsung', true, false, false)
on conflict (id) do nothing;
create temp table excel (urut int, kat text, soal text);
insert into excel values
  (1, 'HUKUM ACARA PERDATA', 'Pihak ketiga yang masuk perkara untuk membela kepentingannya sendiri disebut'),
  (2, 'HUKUM PIDANA', 'Asas tiada pidana tanpa ketentuan pidana yang mendahuluinya disebut asas'),
  (3, 'HUKUM TATA NEGARA', 'Lembaga yang berwenang menguji undang-undang terhadap UUD 1945 adalah'),
  (4, 'HUKUM ACARA PERDATA', 'Alat bukti tertulis dalam perkara perdata diatur dalam pasal'),
  (5, 'HUKUM PIDANA', 'Percobaan melakukan kejahatan dapat dipidana apabila niat telah ternyata dari'),
  (6, 'HUKUM TATA NEGARA', 'Masa jabatan hakim konstitusi menurut undang-undang terbaru adalah'),
  (7, 'HUKUM ACARA PERDATA', 'Gugatan balik yang diajukan tergugat kepada penggugat disebut'),
  (8, 'HUKUM PIDANA', 'Daluwarsa penuntutan untuk kejahatan dengan ancaman pidana mati adalah'),
  (9, 'HUKUM TATA NEGARA', 'Perubahan UUD 1945 dilakukan oleh lembaga'),
  (10, 'HUKUM ACARA PERDATA', 'Pihak ketiga yang masuk perkara untuk membela kepentingannya sendiri disebut');
insert into public.questions (tryout_id, nomor, subtes, topik, soal, opsi, kunci)
select '10000000-0000-0000-0000-0000000002a1', row_number() over (order by case kat when 'HUKUM ACARA PERDATA' then 1 when 'HUKUM PIDANA' then 2 else 3 end, urut),
       kat, 'Topik ' || urut, soal, '{"A":"satu","B":"dua","C":"tiga","D":"empat","E":"lima"}'::jsonb, 'B'
from excel
on conflict do nothing;
-- Mini: nomor berselang-seling, harus tetap dikelompokkan
insert into public.questions (tryout_id, nomor, subtes, soal, opsi, kunci)
select '10000000-0000-0000-0000-0000000002a2', urut, kat, soal, '{"A":"a","B":"b"}'::jsonb, 'A' from excel where urut <= 6
on conflict do nothing;

create temp table p_excel as
select jsonb_agg(jsonb_build_object('baris', urut + 1, 'soal', soal, 'opsi', '{"A":"satu","B":"dua","C":"tiga","D":"empat","E":"lima"}'::jsonb) order by urut) as s from excel;

\echo '601. Sesi lama (dimulai sebelum pemulihan) memakai urutan nomor saat itu'
do $$ declare a uuid; v json;
begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000e7');
  a := public.mulai_tryout('10000000-0000-0000-0000-0000000002a1');
  v := public.ambil_soal(a);
  assert v->>'tipe' = 'FULL' and v->>'program' = 'SKB', 'tipe dikirim';
  assert (select string_agg(x->>'subtes', ',' order by i) from json_array_elements(v->'soal') with ordinality s(x, i))
       = 'HUKUM ACARA PERDATA,HUKUM ACARA PERDATA,HUKUM ACARA PERDATA,HUKUM ACARA PERDATA,HUKUM PIDANA,HUKUM PIDANA,HUKUM PIDANA,HUKUM TATA NEGARA,HUKUM TATA NEGARA,HUKUM TATA NEGARA',
         'acak soal diabaikan, ikut nomor: ' || (v->'soal')::text;
  perform public.simpan_jawaban(a, jsonb_build_object(v->'soal'->0->>'id', 'B', v->'soal'->5->>'id', 'C'), '[]'::jsonb);
end $$;

\echo '602. Periksa (tanpa menerapkan): cocok semua, data tidak berubah'
do $$ declare v json; sblm text;
begin
  select md5(string_agg(q::text, '' order by q.id)) into sblm from public.questions q;
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  v := public.admin_pulihkan_urutan('10000000-0000-0000-0000-0000000002a1', (select s from p_excel));
  assert (v->>'ok')::boolean and not (v->>'diterapkan')::boolean, v::text;
  assert (v->>'persis')::int = 10 and (v->>'berubah')::int > 0, v::text;
  assert (v->'peta'->0->>'nomor')::int = 1 and (v->'peta'->1->>'nomor')::int = 5 and (v->'peta'->2->>'nomor')::int = 8, 'peta: ' || (v->'peta')::text;
  assert (v->'peta'->9->>'nomor')::int = 4, 'soal kembar dipasangkan berurutan: ' || (v->'peta')::text;
  assert (select md5(string_agg(q::text, '' order by q.id)) from public.questions q) = sblm, 'tidak ada yang berubah';
end $$;

\echo '603. File tidak cocok: ditolak dengan rincian, tidak bisa diterapkan'
do $$ declare v json; s jsonb := (select s from p_excel);
begin
  -- baris 4 diganti soal lain, baris terakhir dibuang
  s := jsonb_set(s, '{3,soal}', '"Soal yang tidak pernah ada di paket ini sama sekali"') - 9;
  v := public.admin_pulihkan_urutan('10000000-0000-0000-0000-0000000002a1', s);
  assert not (v->>'ok')::boolean, v::text;
  assert exists (select 1 from json_array_elements(v->'masalah') m where m->>'jenis' = 'tidak_ditemukan' and (m->>'baris')::int = 5), (v->'masalah')::text;
  assert exists (select 1 from json_array_elements(v->'masalah') m where m->>'jenis' = 'tidak_di_file'), (v->'masalah')::text;
  begin perform public.admin_pulihkan_urutan('10000000-0000-0000-0000-0000000002a1', s, true); assert false, 'harus ditolak';
  exception when others then assert sqlerrm like '%URUTAN_TIDAK_COCOK%', sqlerrm; end;
end $$;

\echo '604. Terapkan: hanya nomor berubah (ID, isi, kunci, versi, riwayat tetap); aman dijalankan ulang'
do $$ declare v json; isi text; rw int; s jsonb := (select s from p_excel);
begin
  select md5(string_agg(concat_ws('|', id, subtes, topik, soal, gambar, opsi, kunci, bobot, pembahasan, versi), '' order by id)) into isi
    from public.questions where tryout_id = '10000000-0000-0000-0000-0000000002a1';
  select count(*) into rw from public.soal_riwayat;
  -- tautan bernomor sebelum dipulihkan: soal "Percobaan..." (nomor lama 6, Excel baris 5) disimpan, dilaporkan, dan pernah dikoreksi
  insert into public.soal_tersimpan (user_id, tryout_id, nomor) values ('00000000-0000-0000-0000-0000000000e7', '10000000-0000-0000-0000-0000000002a1', 6);
  insert into public.laporan_soal (user_id, tryout_id, question_id, nomor, jenis)
    select '00000000-0000-0000-0000-0000000000e7', tryout_id, id, nomor, 'kunci' from public.questions where tryout_id = '10000000-0000-0000-0000-0000000002a1' and nomor = 6;
  insert into public.soal_riwayat (question_id, tryout_id, nomor, versi, kolom, sebelum, sesudah, pengaruh_skor)
    select id, tryout_id, nomor, 2, '{kunci}', '{}', '{}', true from public.questions where tryout_id = '10000000-0000-0000-0000-0000000002a1' and nomor = 6;
  rw := rw + 1;
  -- baris 7 ditulis sedikit berbeda: tetap cocok sebagai "mirip"
  s := jsonb_set(s, '{6,soal}', '"Gugatan balik yang diajukan oleh tergugat kepada penggugat disebut"');
  v := public.admin_pulihkan_urutan('10000000-0000-0000-0000-0000000002a1', s, true);
  assert (v->>'diterapkan')::boolean and (v->>'mirip')::int = 1, v::text;
  assert (select string_agg(subtes, ',' order by nomor) from public.questions where tryout_id = '10000000-0000-0000-0000-0000000002a1')
       = 'HUKUM ACARA PERDATA,HUKUM PIDANA,HUKUM TATA NEGARA,HUKUM ACARA PERDATA,HUKUM PIDANA,HUKUM TATA NEGARA,HUKUM ACARA PERDATA,HUKUM PIDANA,HUKUM TATA NEGARA,HUKUM ACARA PERDATA', 'urutan Excel';
  assert (select topik from public.questions where tryout_id = '10000000-0000-0000-0000-0000000002a1' and nomor = 7) = 'Topik 7', 'baris 7 -> nomor 7';
  assert (select md5(string_agg(concat_ws('|', id, subtes, topik, soal, gambar, opsi, kunci, bobot, pembahasan, versi), '' order by id))
            from public.questions where tryout_id = '10000000-0000-0000-0000-0000000002a1') = isi, 'isi soal tidak berubah';
  assert (select count(*) from public.soal_riwayat) = rw, 'tidak menambah riwayat koreksi';
  assert (select nomor from public.soal_tersimpan where user_id = '00000000-0000-0000-0000-0000000000e7' and tryout_id = '10000000-0000-0000-0000-0000000002a1') = 5
         and exists (select 1 from public.questions q where q.tryout_id = '10000000-0000-0000-0000-0000000002a1' and q.nomor = 5 and q.soal like 'Percobaan%')
         and (select q.nomor from public.laporan_soal l join public.questions q on q.id = l.question_id where l.tryout_id = '10000000-0000-0000-0000-0000000002a1') = 5
         and (select r.nomor = q.nomor from public.soal_riwayat r join public.questions q on q.id = r.question_id where r.tryout_id = '10000000-0000-0000-0000-0000000002a1'),
         'soal tersimpan, laporan, riwayat tetap menunjuk soal yang sama';
  assert exists (select 1 from public.audit_log where aksi = 'pulihkan_urutan' and entitas = 'tryout:10000000-0000-0000-0000-0000000002a1'), 'audit';
  v := public.admin_pulihkan_urutan('10000000-0000-0000-0000-0000000002a1', s, true);
  assert (v->>'ok')::boolean and (v->>'berubah')::int = 0, 'jalan ulang tidak mengubah apa pun: ' || v::text;
end $$;

\echo '605. Sesi lama tetap urutan lamanya & jawabannya; sesi baru ikut urutan Excel'
do $$ declare a uuid; v json;
begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000e7');
  a := public.mulai_tryout('10000000-0000-0000-0000-0000000002a1');      -- melanjutkan sesi yang sama
  v := public.ambil_soal(a);
  assert v->'soal'->0->>'subtes' = 'HUKUM ACARA PERDATA' and v->'soal'->4->>'subtes' = 'HUKUM PIDANA', 'urutan sesi lama tetap';
  assert v->'attempt'->'jawaban'->>(v->'soal'->0->>'id') = 'B' and v->'attempt'->'jawaban'->>(v->'soal'->5->>'id') = 'C', 'jawaban tetap di soal yang sama';
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000e8');
  a := public.mulai_tryout('10000000-0000-0000-0000-0000000002a1');
  v := public.ambil_soal(a);
  assert (select string_agg(x->>'id', ',' order by i) from json_array_elements(v->'soal') with ordinality s(x, i))
       = (select string_agg(id::text, ',' order by nomor) from public.questions where tryout_id = '10000000-0000-0000-0000-0000000002a1'), 'sesi baru = urutan nomor (Excel)';
  assert v->'soal'->1->>'subtes' = 'HUKUM PIDANA' and v->'soal'->2->>'subtes' = 'HUKUM TATA NEGARA', 'soal 1-3 beda kategori';
end $$;

\echo '606. Mini TO SKB tetap dikelompokkan; pulihkan urutan hanya untuk Try Out SKB; khusus admin'
do $$ declare a uuid; v json;
begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000e8');
  a := public.mulai_tryout('10000000-0000-0000-0000-0000000002a2');
  v := public.ambil_soal(a);
  assert (select string_agg(x->>'subtes', ',' order by i) from json_array_elements(v->'soal') with ordinality s(x, i))
       = 'HUKUM ACARA PERDATA,HUKUM ACARA PERDATA,HUKUM PIDANA,HUKUM PIDANA,HUKUM TATA NEGARA,HUKUM TATA NEGARA', 'mini berkelompok: ' || (v->'soal')::text;
  begin perform public.admin_pulihkan_urutan('10000000-0000-0000-0000-0000000002a1', (select s from p_excel)); assert false, 'khusus admin';
  exception when others then assert sqlerrm like '%KHUSUS_ADMIN%', sqlerrm; end;
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  begin perform public.admin_pulihkan_urutan('10000000-0000-0000-0000-0000000002a2', (select s from p_excel)); assert false, 'bukan TO SKB';
  exception when others then assert sqlerrm like '%BUKAN_TO_SKB%', sqlerrm; end;
end $$;

\echo 'SEMUA UJI v3.22 LULUS'
