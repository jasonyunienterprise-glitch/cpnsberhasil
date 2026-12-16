-- Uji migrasi v3.23 (editor pemasaran paket: draf/terbit/revisi, cegah bentrok, khusus admin)
\set ON_ERROR_STOP on
set client_min_messages = warning;
create or replace function pg_temp.sebagai(p uuid) returns void language sql as $$ select set_config('uji.uid', coalesce(p::text, ''), false) $$;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000f1', 'konten1@uji.id', '{"full_name":"Peserta Konten"}') on conflict do nothing;

\echo '701. Pengunjung belum menerima apa pun sebelum terbit (halaman memakai teks bawaan)'
do $$ begin
  perform pg_temp.sebagai(null);
  assert public.konten_paket_publik()::text = '{}', 'kosong: ' || public.konten_paket_publik()::text;
end $$;

\echo '702. Khusus admin: peserta tidak bisa membaca/menulis draf'
do $$ begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000f1');
  begin perform public.admin_konten_paket(); assert false; exception when others then assert sqlerrm like '%KHUSUS_ADMIN%', sqlerrm; end;
  begin perform public.admin_simpan_draf_konten('FULL_SKD', '{"nama":"x"}', 0); assert false; exception when others then assert sqlerrm like '%KHUSUS_ADMIN%', sqlerrm; end;
  begin perform public.admin_terbitkan_konten('FULL_SKD', 0); assert false; exception when others then assert sqlerrm like '%KHUSUS_ADMIN%', sqlerrm; end;
end $$;

\echo '703. Draf boleh belum lengkap; tersimpan terpisah, peserta tetap tidak melihat'
do $$ declare v json; begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  v := public.admin_simpan_draf_konten('FULL_SKD', '{"nama":"  Full Akses SKD  ","deskripsi":"","fasilitas":[{"teks":"Semua Try Out SKD","tampil":true},{"teks":"","tampil":true}]}', 0);
  assert (v->>'versi')::int = 1, 'versi 1';
  assert v->'draf'->>'nama' = 'Full Akses SKD', 'nama dirapikan';
  assert json_array_length(v->'draf'->'fasilitas') = 2, 'fasilitas kosong tetap di draf';
  assert (select json_array_length(public.admin_konten_paket())) = 4, 'empat produk';
  perform pg_temp.sebagai(null);
  assert public.konten_paket_publik()::text = '{}', 'draf tidak bocor ke pengunjung';
end $$;

\echo '704. Terbit ditolak bila deskripsi kosong; draf tetap utuh'
do $$ begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  begin perform public.admin_terbitkan_konten('FULL_SKD', 1); assert false; exception when others then assert sqlerrm like '%KONTEN_DESKRIPSI_KOSONG%', sqlerrm; end;
  assert (select draf->>'nama' from public.konten_paket where kode = 'FULL_SKD') = 'Full Akses SKD', 'draf utuh';
  assert (select terbit from public.konten_paket where kode = 'FULL_SKD') is null, 'belum terbit';
end $$;

\echo '705. Bentrok: simpan dengan versi lama ditolak (dua admin)'
do $$ begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  begin perform public.admin_simpan_draf_konten('FULL_SKD', '{"nama":"Lain"}', 0); assert false; exception when others then assert sqlerrm like '%KONTEN_BENTROK%', sqlerrm; end;
end $$;

\echo '706. Batas panjang & HTML ditolak'
do $$ begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  begin perform public.admin_simpan_draf_konten('FULL_SKD', jsonb_build_object('nama', repeat('a', 55)), 1); assert false; exception when others then assert sqlerrm like '%KONTEN_NAMA_PANJANG%', sqlerrm; end;
  begin perform public.admin_simpan_draf_konten('FULL_SKD', jsonb_build_object('nama', 'A', 'deskripsi', repeat('a', 181)), 1); assert false; exception when others then assert sqlerrm like '%KONTEN_DESKRIPSI_PANJANG%', sqlerrm; end;
  begin perform public.admin_simpan_draf_konten('FULL_SKD', jsonb_build_object('nama', 'A', 'label', repeat('a', 25)), 1); assert false; exception when others then assert sqlerrm like '%KONTEN_LABEL_PANJANG%', sqlerrm; end;
  begin perform public.admin_simpan_draf_konten('FULL_SKD', jsonb_build_object('nama', 'A', 'fasilitas', jsonb_build_array(repeat('a', 86))), 1); assert false; exception when others then assert sqlerrm like '%KONTEN_FASILITAS_PANJANG%', sqlerrm; end;
  begin perform public.admin_simpan_draf_konten('FULL_SKD', jsonb_build_object('nama', 'A', 'fasilitas', (select jsonb_agg('x' || g) from generate_series(1, 13) g)), 1); assert false; exception when others then assert sqlerrm like '%KONTEN_FASILITAS_BANYAK%', sqlerrm; end;
  begin perform public.admin_simpan_draf_konten('FULL_SKD', '{"nama":"<script>alert(1)</script>"}', 1); assert false; exception when others then assert sqlerrm like '%KONTEN_HTML%', sqlerrm; end;
  begin perform public.admin_simpan_draf_konten('FULL_SKD', '{"nama":"Ok","fasilitas":[{"teks":"<img src=x onerror=1>"}]}', 1); assert false; exception when others then assert sqlerrm like '%KONTEN_HTML%', sqlerrm; end;
  assert (select versi from public.konten_paket where kode = 'FULL_SKD') = 1, 'penolakan tidak mengubah versi';
end $$;

\echo '707. Terbit: fasilitas kosong dibuang, pengunjung menerima versi terbit, revisi + audit tercatat; harga tidak berubah'
do $$ declare v json; h0 int; begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  select harga_dasar into h0 from public.harga_paket where kode = 'FULL_SKD';
  v := public.admin_simpan_draf_konten('FULL_SKD', '{"nama":"Full Akses SKD","label":"Fokus SKD","deskripsi":"Ukur kemampuan TWK, TIU, dan TKP.","fasilitas":[{"teks":"Semua Try Out SKD","tampil":true},{"teks":"Disembunyikan","tampil":false},{"teks":"","tampil":true}]}', 1);
  v := public.admin_terbitkan_konten('FULL_SKD', (v->>'versi')::int);
  assert json_array_length(v->'terbit'->'fasilitas') = 2, 'fasilitas kosong dibuang';
  assert (select draf from public.konten_paket where kode = 'FULL_SKD') is null, 'draf dikosongkan';
  assert (select count(*) from public.konten_paket_revisi where kode = 'FULL_SKD') = 1, 'revisi';
  assert (select count(*) from public.audit_log where entitas = 'konten_paket:FULL_SKD' and aksi = 'terbitkan_konten') = 1, 'audit';
  assert (select harga_dasar from public.harga_paket where kode = 'FULL_SKD') = h0, 'harga tetap';
  perform pg_temp.sebagai(null);
  assert public.konten_paket_publik()->'FULL_SKD'->>'label' = 'Fokus SKD', 'publik terbit';
  assert public.konten_paket_publik()->'FULL_SKB' is null, 'produk lain belum terbit';
end $$;

\echo '708. Terbit ulang, batalkan draf, pulihkan versi sebelumnya menjadi draf (bukan langsung terbit)'
do $$ declare v json; vs int; rid bigint; begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  vs := (select versi from public.konten_paket where kode = 'FULL_SKD');
  v := public.admin_simpan_draf_konten('FULL_SKD', '{"nama":"Full Akses SKD Baru","deskripsi":"Versi dua.","fasilitas":["Fasilitas A"]}', vs);
  v := public.admin_terbitkan_konten('FULL_SKD', (v->>'versi')::int);
  assert public.konten_paket_publik()->'FULL_SKD'->>'nama' = 'Full Akses SKD Baru', 'versi dua tampil';
  -- draf lalu dibatalkan: terbit tidak berubah
  v := public.admin_simpan_draf_konten('FULL_SKD', '{"nama":"Coba"}', (v->>'versi')::int);
  v := public.admin_batalkan_draf_konten('FULL_SKD', (v->>'versi')::int);
  assert (select draf from public.konten_paket where kode = 'FULL_SKD') is null and public.konten_paket_publik()->'FULL_SKD'->>'nama' = 'Full Akses SKD Baru', 'batal';
  assert json_array_length(public.admin_revisi_konten('FULL_SKD')) = 2, 'dua revisi';
  rid := (public.admin_revisi_konten('FULL_SKD')->1->>'id')::bigint;   -- yang lebih lama
  v := public.admin_pulihkan_konten('FULL_SKD', rid, (v->>'versi')::int);
  assert v->'draf'->>'nama' = 'Full Akses SKD', 'pulih ke draf';
  assert public.konten_paket_publik()->'FULL_SKD'->>'nama' = 'Full Akses SKD Baru', 'belum terbit sampai diterbitkan ulang';
  begin perform public.admin_pulihkan_konten('FULL_SKD', 999999, (v->>'versi')::int); assert false; exception when others then assert sqlerrm like '%REVISI_TIDAK_ADA%', sqlerrm; end;
  begin perform public.admin_terbitkan_konten('FULL_SKB', 0); assert false; exception when others then assert sqlerrm like '%KONTEN_TANPA_DRAF%', sqlerrm; end;
  begin perform public.admin_simpan_draf_konten('TIDAK_ADA', '{"nama":"x"}', 0); assert false; exception when others then assert sqlerrm like '%PAKET_TIDAK_ADA%', sqlerrm; end;
end $$;

\echo '709. admin_pengguna_hal: halaman, total, cari, khusus admin'
do $$ declare v json; n int; begin
  n := (select count(*) from public.profiles);
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  v := public.admin_pengguna_hal(null, 0, 1);
  assert (v->>'total')::int = n and json_array_length(v->'baris') = least(n, 1), 'halaman 1';
  v := public.admin_pengguna_hal(null, n, 200);
  assert json_array_length(v->'baris') = 0, 'lewat akhir kosong';
  v := public.admin_pengguna_hal(null, -5, 99999);
  assert (v->>'offset')::int = 0 and (v->>'batas')::int = 500, 'batas dijaga';
  assert json_array_length(public.admin_pengguna_hal(null, 0, 200)->'baris') = least(n, 200), 'sama dengan admin_pengguna';
  v := public.admin_pengguna_hal('tidak-ada-yang-cocok-xyz', 0, 200);
  assert (v->>'total')::int = 0, 'cari';
  perform pg_temp.sebagai(null);
  begin perform public.admin_pengguna_hal(null, 0, 10); assert false; exception when others then assert sqlerrm like '%KHUSUS_ADMIN%', sqlerrm; end;
end $$;

\echo 'SEMUA UJI v3.23 LULUS'
