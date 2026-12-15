-- Uji migrasi v3.21 (cek soal ganda saat import). Hanya membaca.
\set ON_ERROR_STOP on
set client_min_messages = warning;
create or replace function pg_temp.sebagai(p uuid) returns void language sql as $$ select set_config('uji.uid', coalesce(p::text, ''), false) $$;

insert into public.tryouts (id, judul, jenis, program, tipe, mode_akses, pakai_jadwal, durasi_menit, pembahasan, aktif) values
  ('10000000-0000-0000-0000-0000000001d1', 'Dup asal', 'SKD', 'SKD', 'FULL', 'gratis', false, 100, 'langsung', true),
  ('10000000-0000-0000-0000-0000000001d2', 'Dup salinan', 'SKD', 'SKD', 'FULL', 'gratis', false, 100, 'langsung', false),
  ('10000000-0000-0000-0000-0000000001d3', 'Dup salinan diimport ulang', 'SKD', 'SKD', 'FULL', 'gratis', false, 100, 'langsung', false),
  ('10000000-0000-0000-0000-0000000001d4', 'Dup tujuan', 'SKD', 'SKD', 'FULL', 'gratis', false, 100, 'langsung', false)
on conflict (id) do nothing;
insert into public.questions (tryout_id, nomor, subtes, soal, opsi, kunci, gambar)
select t, n, 'TWK', 'Menurut undang-undang yang berlaku, lembaga negara nomor ' || n || ' yang berwenang menguji undang-undang terhadap UUD adalah',
       jsonb_build_object('A', 'Mahkamah Agung ' || n, 'B', 'Mahkamah Konstitusi', 'C', 'DPR', 'D', 'MPR', 'E', 'Presiden'), 'B',
       case when n = 9 then 'https://abc.supabase.co/storage/v1/object/public/Soal/Gambar%20SKD%201/SKD1%2057.png' end
from unnest(array['10000000-0000-0000-0000-0000000001d1','10000000-0000-0000-0000-0000000001d2',
                  '10000000-0000-0000-0000-0000000001d3','10000000-0000-0000-0000-0000000001d4']::uuid[]) t, generate_series(1, 10) n
on conflict do nothing;
delete from public.audit_log where entitas in ('tryout:10000000-0000-0000-0000-0000000001d2', 'tryout:10000000-0000-0000-0000-0000000001d3');
insert into public.audit_log (aksi, entitas, data, waktu) values
  ('salin_paket', 'tryout:10000000-0000-0000-0000-0000000001d2', '{}', now() - interval '2 day'),
  ('salin_paket', 'tryout:10000000-0000-0000-0000-0000000001d3', '{}', now() - interval '2 day'),
  ('import_soal', 'tryout:10000000-0000-0000-0000-0000000001d3', '{}', now() - interval '1 day');

create temp table unggah as
select jsonb_agg(x order by i) as s from (
  -- 1–6: sama, beda huruf besar/kecil, spasi & tanda baca
  select i, jsonb_build_object('soal', upper('Menurut undang-undang yang berlaku , lembaga negara nomor ' || i || '  yang berwenang menguji undang-undang terhadap UUD adalah...'),
    'opsi', jsonb_build_object('A', 'Mahkamah Agung ' || i, 'B', 'Mahkamah Konstitusi.', 'C', 'DPR', 'D', 'MPR', 'E', 'Presiden')) x from generate_series(1, 6) i
  union all -- 7: satu kata diubah (mirip >= 90%)
  select 7, jsonb_build_object('soal', 'Menurut undang-undang yang berlaku, lembaga negara nomor 7 yang berhak menguji undang-undang terhadap UUD adalah',
    'opsi', jsonb_build_object('A', 'Mahkamah Agung 7', 'B', 'Mahkamah Konstitusi', 'C', 'DPR', 'D', 'MPR', 'E', 'Presiden'))
  union all -- 8: teks sama tapi gambar berbeda -> tidak dihitung
  select 8, jsonb_build_object('soal', 'Menurut undang-undang yang berlaku, lembaga negara nomor 8 yang berwenang menguji undang-undang terhadap UUD adalah',
    'opsi', jsonb_build_object('A', 'Mahkamah Agung 8', 'B', 'Mahkamah Konstitusi', 'C', 'DPR', 'D', 'MPR', 'E', 'Presiden'), 'gambar', 'lain.png')
  union all -- 9: gambar ditulis nama file saja + catatan (Lihat gambar: …) -> tetap sama
  select 9, jsonb_build_object('soal', 'Menurut undang-undang yang berlaku, lembaga negara nomor 9 yang berwenang menguji undang-undang terhadap UUD adalah (Lihat gambar: SKD1 57.png)',
    'opsi', jsonb_build_object('A', 'Mahkamah Agung 9', 'B', 'Mahkamah Konstitusi', 'C', 'DPR', 'D', 'MPR', 'E', 'Presiden'), 'gambar', 'SKD1 57.png')
  union all -- 10: soal baru
  select 10, jsonb_build_object('soal', 'Deret 2, 4, 8, 16, ... suku berikutnya adalah', 'opsi', jsonb_build_object('A', '18', 'B', '32'))
) z;

\echo '501. Soal sama terdeteksi dari isi (huruf, spasi, tanda baca, mirip 90%, nama file gambar)'
do $$ declare v json; p json;
begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  v := public.admin_cek_duplikat('10000000-0000-0000-0000-0000000001d4', (select s from unggah));
  assert (v->>'jumlah')::int = 10, v::text;
  select x into p from json_array_elements(v->'paket') x where x->>'judul' = 'Dup asal';
  assert p is not null and (p->>'sama')::int = 8 and (p->>'persen')::int = 80, coalesce(p::text, v::text);
  assert (select string_agg(c->>'baris', ',') from json_array_elements(p->'cocok') c) = '0,1,2,3,4,5,6,8', p::text;
  assert (select (c->>'mirip')::numeric from json_array_elements(p->'cocok') c where c->>'baris' = '0') = 1, 'persis';
  assert (select (c->>'mirip')::numeric from json_array_elements(p->'cocok') c where c->>'baris' = '6') between 0.9 and 0.99, 'mirip';
  assert (select (c->>'nomor')::int from json_array_elements(p->'cocok') c where c->>'baris' = '8') = 9, 'gambar';
  -- beda angka (deret 2,4,8,16 vs 2,4,8,17) tidak dianggap sama walau teksnya mirip
  v := public.admin_cek_duplikat(null, '[{"soal":"Menurut undang-undang yang berlaku, lembaga negara nomor 11 yang berwenang menguji undang-undang terhadap UUD adalah","opsi":{"A":"Mahkamah Agung 11","B":"Mahkamah Konstitusi","C":"DPR","D":"MPR","E":"Presiden"}}]');
  assert json_array_length(v->'paket') = 0, 'beda angka: ' || v::text;
end $$;

\echo '502. Paket tujuan & paket salinan tidak dihitung; salinan yang sudah diimport ulang tetap dihitung'
do $$ declare v json;
begin
  v := public.admin_cek_duplikat('10000000-0000-0000-0000-0000000001d4', (select s from unggah));
  assert not exists (select 1 from json_array_elements(v->'paket') x where x->>'judul' in ('Dup tujuan', 'Dup salinan')), v::text;
  assert exists (select 1 from json_array_elements(v->'paket') x where x->>'judul' = 'Dup salinan diimport ulang' and (x->>'sama')::int = 8), v::text;
  v := public.admin_cek_duplikat('10000000-0000-0000-0000-0000000001d1', (select s from unggah));
  assert exists (select 1 from json_array_elements(v->'paket') x where x->>'judul' = 'Dup tujuan'), 'paket lain tetap dihitung bila tujuan berbeda';
end $$;

\echo '503. Di bawah 50% tidak dilaporkan; non-admin ditolak; data tidak berubah'
do $$ declare v json; sx jsonb; sblm text;
begin
  select md5(string_agg(q::text, '' order by q.id)) into sblm from public.questions q;
  sx := (select u.s from unggah u) || (select jsonb_agg(jsonb_build_object('soal', 'Soal baru berbeda ' || i || ' tentang hal lain', 'opsi', '{"A":"x","B":"y"}'::jsonb)) from generate_series(1, 10) i);
  v := public.admin_cek_duplikat('10000000-0000-0000-0000-0000000001d4', sx);           -- 8 dari 20 = 40%
  assert json_array_length(v->'paket') = 0, v::text;
  v := public.admin_cek_duplikat(null, '[]'::jsonb);
  assert (v->>'jumlah')::int = 0, v::text;
  perform pg_temp.sebagai('00000000-0000-0000-0000-00000000000b');
  begin perform public.admin_cek_duplikat(null, sx); assert false, 'harus khusus admin';
  exception when others then assert sqlerrm like '%KHUSUS_ADMIN%', sqlerrm; end;
  assert (select md5(string_agg(q::text, '' order by q.id)) from public.questions q) = sblm, 'soal tidak berubah';
  assert not has_function_privilege('anon', 'public.admin_cek_duplikat(uuid, jsonb, numeric)', 'execute'), 'anon';
end $$;

\echo 'SEMUA UJI v3.21 LULUS'
