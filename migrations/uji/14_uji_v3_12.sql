-- Uji migrasi v3.12 (pengaturan kartu dashboard)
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

-- data uji: satu materi SKB draft, satu Try Out SKD nonaktif, file gambar di bucket
insert into public.categories (id, program, nama, slug) values ('41000000-0000-0000-0000-000000000001', 'SKB', 'Hukum Perdata', 'perdata-uji') on conflict do nothing;
insert into public.learning_materials (id, category_id, judul, tipe, isi, status)
  values ('40000000-0000-0000-0000-0000000000b1', '41000000-0000-0000-0000-000000000001', 'Asas hukum perdata', 'artikel', 'isi', 'draft') on conflict do nothing;
update public.tryouts set aktif = false where id = '10000000-0000-0000-0000-000000000005';
insert into storage.objects (bucket_id, name, metadata, created_at) values
  ('dashboard', 'skd/belajar/a1.webp', '{"size": 180000, "mimetype": "image/webp"}', now()),
  ('dashboard', 'skd/belajar/a1-kecil.webp', '{"size": 60000, "mimetype": "image/webp"}', now()),
  ('dashboard', 'skd/latihan/b1.png', '{"size": 3000000, "mimetype": "image/png"}', now()),
  ('dashboard', 'skd/latihan/b2.gif', '{"size": 1000, "mimetype": "image/gif"}', now()),
  ('dashboard', 'skd/latihan/b3.webp', '{"size": 90000, "mimetype": "image/webp"}', now()),
  ('dashboard', 'skd/latihan/lama.webp', '{"size": 90000, "mimetype": "image/webp"}', now() - interval '3 hours');

\echo '61. Bucket gambar: publik, maks 2 MB, hanya WebP/PNG/JPEG; tulis hanya admin'
do $$ begin
  assert (select public from storage.buckets where id = 'dashboard'), 'bucket publik';
  assert (select file_size_limit from storage.buckets where id = 'dashboard') = 2097152, 'batas 2 MB';
  assert (select allowed_mime_types from storage.buckets where id = 'dashboard') = array['image/webp', 'image/png', 'image/jpeg'], 'format';
end $$;

\echo '62. Peserta tidak bisa mengatur kartu; tanpa pengaturan tidak ada kartu manual (dashboard otomatis)'
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000a');
select pg_temp.harap_error($$select admin_simpan_kartu('SKD', 'belajar', '{"mode":"manual"}')$$, 'KHUSUS_ADMIN');
select pg_temp.harap_error($$select admin_terbitkan_kartu('SKD', 'belajar')$$, 'KHUSUS_ADMIN');
select pg_temp.harap_error($$select admin_nonaktifkan_kartu('SKD', 'belajar')$$, 'KHUSUS_ADMIN');
select pg_temp.harap_error($$select admin_kartu_dashboard()$$, 'KHUSUS_ADMIN');
do $$ begin assert json_array_length(kartu_dashboard('SKD')) = 0, 'belum ada kartu manual'; end $$;
set role authenticated;
do $$ begin assert (select count(*) from dashboard_kartu) = 0, 'peserta tidak membaca tabel'; end $$;
reset role;

\echo '63. Validasi isian, tujuan, jadwal, dan gambar'
select pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
select pg_temp.harap_error($$select admin_simpan_kartu('SKD', 'belajar', '{"mode":"promo"}')$$, 'MODE_TIDAK_VALID');
select pg_temp.harap_error($$select admin_simpan_kartu('SKD', 'iklan', '{}')$$, 'SLOT_TIDAK_VALID');
select pg_temp.harap_error($$select admin_simpan_kartu('SKD', 'belajar', jsonb_build_object('mode','manual','judul', repeat('x', 91)))$$, 'JUDUL_TERLALU_PANJANG');
select pg_temp.harap_error($$select admin_simpan_kartu('SKD', 'belajar', jsonb_build_object('mode','manual','tombol', repeat('x', 29)))$$, 'TOMBOL_TERLALU_PANJANG');
-- materi program lain / Try Out program lain / materi di slot latihan
select pg_temp.harap_error($$select admin_simpan_kartu('SKD', 'belajar', '{"mode":"manual","tujuan":"40000000-0000-0000-0000-0000000000b1"}')$$, 'TUJUAN_TIDAK_TERSEDIA');
select pg_temp.harap_error($$select admin_simpan_kartu('SKD', 'latihan', '{"mode":"manual","tujuan":"10000000-0000-0000-0000-000000000002"}')$$, 'TUJUAN_TIDAK_TERSEDIA');
select pg_temp.harap_error($$select admin_simpan_kartu('SKD', 'latihan', '{"mode":"manual","tujuan":"40000000-0000-0000-0000-000000000001"}')$$, 'TUJUAN_TIDAK_TERSEDIA');
select pg_temp.harap_error($$select admin_simpan_kartu('SKD', 'belajar', '{"mode":"manual","mulai":"2027-01-02","selesai":"2027-01-01"}')$$, 'JADWAL_TAYANG_TIDAK_VALID');
select pg_temp.harap_error($$select admin_simpan_kartu('SKD', 'belajar', '{"mode":"manual","tujuan":"bukan-uuid"}')$$, 'DATA_KARTU_TIDAK_VALID');
-- gambar: ukuran minimum, rasio, lokasi, keberadaan file, ukuran file, format
select pg_temp.harap_error($$select admin_simpan_kartu('SKD', 'belajar', '{"gambar":{"path":"skd/belajar/a1.webp","w":640,"h":480}}')$$, 'GAMBAR_TERLALU_KECIL');
select pg_temp.harap_error($$select admin_simpan_kartu('SKD', 'belajar', '{"gambar":{"path":"skd/belajar/a1.webp","w":1200,"h":800}}')$$, 'RASIO_GAMBAR_TIDAK_SESUAI');
select pg_temp.harap_error($$select admin_simpan_kartu('SKD', 'latihan', '{"gambar":{"path":"skd/latihan/b3.webp","w":800,"h":600}}')$$, 'RASIO_GAMBAR_TIDAK_SESUAI');
select pg_temp.harap_error($$select admin_simpan_kartu('SKD', 'belajar', '{"gambar":{"path":"skb/belajar/a1.webp","w":1200,"h":900}}')$$, 'LOKASI_GAMBAR_TIDAK_VALID');
select pg_temp.harap_error($$select admin_simpan_kartu('SKD', 'belajar', '{"gambar":{"path":"skd/belajar/tidak-ada.webp","w":1200,"h":900}}')$$, 'GAMBAR_TIDAK_DITEMUKAN');
select pg_temp.harap_error($$select admin_simpan_kartu('SKD', 'latihan', '{"gambar":{"path":"skd/latihan/b1.png","w":800,"h":800}}')$$, 'GAMBAR_TERLALU_BESAR');
select pg_temp.harap_error($$select admin_simpan_kartu('SKD', 'latihan', '{"gambar":{"path":"skd/latihan/b2.gif","w":800,"h":800}}')$$, 'LOKASI_GAMBAR_TIDAK_VALID');
select pg_temp.harap_error($$select admin_simpan_kartu('SKD', 'latihan', '{"gambar":{"w":800,"h":800}}')$$, 'LOKASI_GAMBAR_TIDAK_VALID');

\echo '64. Simpan draf tidak mengubah dashboard peserta; terbit baru menayangkan'
do $$ declare r json; begin
  r := admin_simpan_kartu('SKD', 'belajar', '{"mode":"manual","label":" Promo ","judul":"Belajar TWK","tombol":"Buka","tujuan":"40000000-0000-0000-0000-000000000001",
     "gambar":{"path":"skd/belajar/a1.webp","kecil":"skd/belajar/a1-kecil.webp","w":1200,"h":900}}');
  assert r->'draf'->>'label' = 'Promo', 'teks dirapikan';
  assert r->'terbit' is null or json_typeof(r->'terbit') = 'null', 'belum terbit';
end $$;
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000a');
do $$ begin assert json_array_length(kartu_dashboard('SKD')) = 0, 'draf tidak tampil ke peserta'; end $$;
select pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
do $$ declare r json; begin
  r := admin_terbitkan_kartu('SKD', 'belajar');
  assert (r->>'aktif')::boolean and r->'terbit'->>'judul' = 'Belajar TWK', 'terbit';
  assert exists (select 1 from audit_log where aksi = 'terbitkan_kartu' and entitas = 'kartu_dashboard:SKD/belajar'), 'log audit';
end $$;
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000a');
do $$ declare k json; begin
  k := kartu_dashboard('skd');
  assert json_array_length(k) = 1 and k->0->>'slot' = 'belajar' and k->0->'gambar'->>'kecil' = 'skd/belajar/a1-kecil.webp', 'kartu tayang';
  assert json_array_length(kartu_dashboard('SKB')) = 0, 'program lain tidak terpengaruh';
end $$;

\echo '65. Draf baru tidak mengganti versi terbit sampai diterbitkan'
select pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
select admin_simpan_kartu('SKD', 'belajar', '{"mode":"manual","judul":"Versi baru","tujuan":"40000000-0000-0000-0000-000000000001"}') is not null;
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000a');
do $$ begin assert kartu_dashboard('SKD')->0->>'judul' = 'Belajar TWK', 'peserta masih melihat versi terbit'; end $$;

\echo '66. Nonaktifkan → kembali otomatis; terbitkan lagi → tayang'
select pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
select admin_nonaktifkan_kartu('SKD', 'belajar') is not null;
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000a');
do $$ begin assert json_array_length(kartu_dashboard('SKD')) = 0, 'nonaktif = otomatis'; end $$;
select pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
do $$ begin assert admin_terbitkan_kartu('SKD', 'belajar')->'terbit'->>'judul' = 'Versi baru'; end $$;

\echo '67. Jadwal tayang: belum mulai / sudah lewat tidak tampil; terbit dengan jadwal lewat ditolak'
select admin_simpan_kartu('SKD', 'latihan', '{"mode":"manual","tujuan":"10000000-0000-0000-0000-000000000001","mulai":"2099-01-01","gambar":{"path":"skd/latihan/b3.webp","w":800,"h":800}}') is not null;
select admin_terbitkan_kartu('SKD', 'latihan') is not null;
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000a');
do $$ begin assert json_array_length(kartu_dashboard('SKD')) = 1, 'kartu latihan belum mulai tayang'; end $$;
select pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
select admin_simpan_kartu('SKD', 'latihan', '{"mode":"manual","tujuan":"10000000-0000-0000-0000-000000000001","selesai":"2020-01-01"}') is not null;
select pg_temp.harap_error($$select admin_terbitkan_kartu('SKD', 'latihan')$$, 'JADWAL_SUDAH_LEWAT');
-- promo berakhir setelah terbit: disimulasikan dengan mengubah jadwal versi terbit
update dashboard_kartu set terbit = jsonb_set(terbit, '{mulai}', 'null') where program = 'SKD' and slot = 'latihan';
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000a');
do $$ begin assert json_array_length(kartu_dashboard('SKD')) = 2, 'kartu latihan tayang'; end $$;
update dashboard_kartu set terbit = jsonb_set(terbit, '{selesai}', to_jsonb(now() - interval '1 minute')) where program = 'SKD' and slot = 'latihan';
do $$ begin assert json_array_length(kartu_dashboard('SKD')) = 1, 'promo berakhir → otomatis'; end $$;

\echo '68. Tujuan tidak tersedia lagi (paket dinonaktifkan / materi ditarik) → otomatis'
update dashboard_kartu set terbit = jsonb_set(terbit, '{selesai}', 'null') where program = 'SKD' and slot = 'latihan';
do $$ begin assert json_array_length(kartu_dashboard('SKD')) = 2; end $$;
update tryouts set aktif = false where id = '10000000-0000-0000-0000-000000000001';
do $$ begin assert json_array_length(kartu_dashboard('SKD')) = 1, 'paket nonaktif → kartu latihan otomatis'; end $$;
update tryouts set aktif = true where id = '10000000-0000-0000-0000-000000000001';
update learning_materials set status = 'draft' where id = '40000000-0000-0000-0000-000000000001';
do $$ begin assert json_array_length(kartu_dashboard('SKD')) = 1 and kartu_dashboard('SKD')->0->>'slot' = 'latihan', 'materi ditarik → kartu belajar otomatis'; end $$;
update learning_materials set status = 'published' where id = '40000000-0000-0000-0000-000000000001';
select pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
select pg_temp.harap_error($$select admin_simpan_kartu('SKD', 'latihan', '{"mode":"manual","tujuan":"10000000-0000-0000-0000-000000000005"}') is not null; select admin_terbitkan_kartu('SKD', 'latihan')$$, 'TUJUAN_TIDAK_TERSEDIA');
select pg_temp.harap_error($$select admin_simpan_kartu('SKD', 'latihan', '{"mode":"manual"}') is not null; select admin_terbitkan_kartu('SKD', 'latihan')$$, 'TUJUAN_WAJIB');

\echo '69. Mode otomatis yang diterbitkan = rekomendasi otomatis'
select admin_simpan_kartu('SKB', 'belajar', '{"mode":"otomatis","judul":"diabaikan"}') is not null;
select admin_terbitkan_kartu('SKB', 'belajar') is not null;
do $$ begin assert json_array_length(kartu_dashboard('SKB')) = 0; end $$;

\echo '70. Gambar tak terpakai: hanya file lama yang tidak dirujuk'
do $$ declare g json; begin
  g := admin_gambar_kartu_tak_terpakai();
  assert g::jsonb = '["skd/latihan/lama.webp"]'::jsonb, 'hanya lama.webp: ' || g::text;
end $$;

\echo '71. Tanpa login tidak ada kartu; fungsi bantu tertutup'
select pg_temp.sebagai(null);
do $$ begin assert json_array_length(kartu_dashboard('SKD')) = 0; end $$;
do $$ begin
  assert not has_function_privilege('authenticated', 'public._cek_kartu(text, text, jsonb, boolean)', 'execute'), '_cek_kartu tertutup';
  assert not has_function_privilege('anon', 'public.kartu_dashboard(text)', 'execute'), 'anon tidak bisa';
  assert has_function_privilege('authenticated', 'public.kartu_dashboard(text)', 'execute'), 'peserta bisa';
end $$;

\echo 'SEMUA UJI v3.12 LULUS'
