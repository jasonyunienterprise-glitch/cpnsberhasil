-- Uji migrasi v3.24 (iklan ke Paket & Pembelian, pengerjaan hari ini, pengingat belajar)
\set ON_ERROR_STOP on
set client_min_messages = warning;
create or replace function pg_temp.sebagai(p uuid) returns void language sql as $$ select set_config('uji.uid', coalesce(p::text, ''), false) $$;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000e1', 'ingat1@uji.id', '{"full_name":"Pemilik Lama Diam"}'),
  ('00000000-0000-0000-0000-0000000000e2', 'ingat2@uji.id', '{"full_name":"Pemilik Rajin"}'),
  ('00000000-0000-0000-0000-0000000000e3', 'ingat3@uji.id', '{"full_name":"Bukan Pemilik"}') on conflict do nothing;
update public.profiles set provinsi = 'DKI Jakarta', no_wa = '6281234567811', instansi = 'Uji', program_minat = 'SKD',
  nama = case id when '00000000-0000-0000-0000-0000000000e1' then 'Pemilik Lama Diam' when '00000000-0000-0000-0000-0000000000e2' then 'Pemilik Rajin' else 'Bukan Pemilik' end
 where id in ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000e2', '00000000-0000-0000-0000-0000000000e3');
insert into public.tryouts (id, judul, mulai, selesai, durasi_menit, program, tipe, aktif, pakai_jadwal)
values ('00000000-0000-0000-0000-00000000e7e1', 'TO Uji Hari Ini', now() - interval '1 day', now() + interval '5 day', 100, 'SKD', 'FULL', true, true)
on conflict do nothing;
insert into public.entitlements (user_id, program, sumber, mulai, berakhir) values
  ('00000000-0000-0000-0000-0000000000e1', 'SKD', 'admin', now() - interval '20 day', now() + interval '300 day'),
  ('00000000-0000-0000-0000-0000000000e2', 'SKD', 'admin', now() - interval '20 day', null);
insert into public.attempts (tryout_id, user_id, mulai, batas, status, jawaban) values
  ('00000000-0000-0000-0000-00000000e7e1', '00000000-0000-0000-0000-0000000000e2', now() - interval '10 minute', now() + interval '90 minute', 'berjalan', '{"a":"A","b":"C"}');
insert into public.attempts (tryout_id, user_id, mulai, batas, selesai, status, total, lulus) values
  ('00000000-0000-0000-0000-00000000e7e1', '00000000-0000-0000-0000-0000000000e1', now() - interval '12 day', now() - interval '12 day' + interval '100 minute', now() - interval '12 day' + interval '90 minute', 'selesai', 300, false);

\echo '801. Kartu latihan boleh diarahkan ke Paket & Pembelian; judul wajib saat terbit'
do $$ declare v json; begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  v := public.admin_simpan_kartu('SKD', 'latihan', '{"mode":"manual","tujuan_paket":"full_skd","beranda":true,"tombol":"Lihat promo"}');
  assert v->'draf'->>'tujuan_paket' = 'FULL_SKD', 'produk dirapikan: ' || (v->'draf')::text;
  assert (v->'draf'->>'beranda')::boolean, 'beranda';
  begin perform public.admin_terbitkan_kartu('SKD', 'latihan'); assert false; exception when others then assert sqlerrm like '%JUDUL_IKLAN_WAJIB%', sqlerrm; end;
  perform public.admin_simpan_kartu('SKD', 'latihan', '{"mode":"manual","tujuan_paket":"FULL_SKD","beranda":true,"judul":"Flash sale Full Akses SKD"}');
  v := public.admin_terbitkan_kartu('SKD', 'latihan');
  assert (v->>'aktif')::boolean, 'terbit';
end $$;

\echo '802. Produk tak dikenal & tujuan paket di slot belajar ditolak'
do $$ begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  begin perform public.admin_simpan_kartu('SKD', 'latihan', '{"mode":"manual","tujuan_paket":"GRATIS_SEMUA"}'); assert false; exception when others then assert sqlerrm like '%TUJUAN_TIDAK_TERSEDIA%', sqlerrm; end;
  begin perform public.admin_simpan_kartu('SKD', 'belajar', '{"mode":"manual","tujuan_paket":"SEMUA"}'); assert false; exception when others then assert sqlerrm like '%TUJUAN_TIDAK_TERSEDIA%', sqlerrm; end;
end $$;

\echo '803. Peserta melihat iklan di dashboard; pengunjung melihat di beranda'
do $$ declare v json; begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000e3');
  v := public.kartu_dashboard('SKD');
  assert exists (select 1 from json_array_elements(v) e where e->>'slot' = 'latihan' and e->>'tujuan_paket' = 'FULL_SKD'), 'dashboard: ' || v::text;
  perform pg_temp.sebagai(null);
  v := public.iklan_beranda();
  assert json_array_length(v) = 1 and v->0->>'judul' = 'Flash sale Full Akses SKD', 'beranda: ' || v::text;
  assert public.kartu_dashboard('SKD')::text = '[]', 'dashboard tetap butuh login';
end $$;

\echo '804. Tanpa centang beranda, iklan tidak tampil di beranda; kartu ke paket TO lama tetap jalan'
do $$ declare v json; begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  perform public.admin_simpan_kartu('SKD', 'latihan', '{"mode":"manual","tujuan":"00000000-0000-0000-0000-00000000e7e1"}');
  v := public.admin_terbitkan_kartu('SKD', 'latihan');
  assert v->'terbit'->>'tujuan' = '00000000-0000-0000-0000-00000000e7e1' and v->'terbit'->>'tujuan_paket' is null, 'tujuan paket TO';
  assert not (v->'terbit'->>'beranda')::boolean, 'beranda mati';
  perform pg_temp.sebagai(null);
  assert public.iklan_beranda()::text = '[]', 'beranda kosong';
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000e3');
  assert exists (select 1 from json_array_elements(public.kartu_dashboard('SKD')) e where e->>'slot' = 'latihan' and e->>'tujuan' is not null), 'dashboard tetap tampil';
end $$;

\echo '805. Pengerjaan hari ini: khusus admin, sesi berjalan tampil dengan jumlah jawaban'
do $$ declare v json; begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000e1');
  begin perform public.admin_pengerjaan_hari_ini(); assert false; exception when others then assert sqlerrm like '%KHUSUS_ADMIN%', sqlerrm; end;
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  v := public.admin_pengerjaan_hari_ini();
  assert exists (select 1 from json_array_elements(v) e where e->>'nama' = 'Pemilik Rajin' and e->>'sesi' = 'berjalan' and (e->>'dijawab')::int = 2 and e->>'program' = 'SKD'), 'berjalan: ' || v::text;
  assert not exists (select 1 from json_array_elements(v) e where e->>'user_id' = '00000000-0000-0000-0000-0000000000e1'), 'sesi 12 hari lalu tidak ikut';
end $$;

\echo '806. Pengingat: hanya pemilik Full Akses yang diam >= N hari'
do $$ declare v json; begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000e1');
  begin perform public.admin_pengingat(5); assert false; exception when others then assert sqlerrm like '%KHUSUS_ADMIN%', sqlerrm; end;
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  v := public.admin_pengingat(5);
  assert exists (select 1 from json_array_elements(v) e where e->>'id' = '00000000-0000-0000-0000-0000000000e1' and (e->>'hari_tidak_aktif')::int = 11 and e->>'aktivitas_terakhir' = 'tryout'), 'diam 12 hari: ' || v::text;
  assert not exists (select 1 from json_array_elements(v) e where e->>'id' in ('00000000-0000-0000-0000-0000000000e2', '00000000-0000-0000-0000-0000000000e3')), 'yang aktif / bukan pemilik tidak ikut';
  assert json_array_length(public.admin_pengingat(15)) = (select count(*) from json_array_elements(public.admin_pengingat(15)) e where (e->>'hari_tidak_aktif')::int >= 15), 'ambang 15';
  assert not exists (select 1 from json_array_elements(public.admin_pengingat(15)) e where e->>'id' = '00000000-0000-0000-0000-0000000000e1'), '12 < 15';
end $$;

\echo '807. Membaca materi dihitung sebagai aktif; aktivitas_saya untuk peserta sendiri'
do $$ declare v json; begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000e1');
  v := public.aktivitas_saya();
  assert (v->>'full_akses')::boolean and (v->>'hari')::int = 11, 'sebelum baca: ' || v::text;
  insert into public.material_progress (user_id, material_id, selesai_at) select '00000000-0000-0000-0000-0000000000e1', id, now() - interval '1 day' from public.learning_materials limit 1;
  v := public.aktivitas_saya();
  assert (v->>'hari')::int = 1 and v->>'jenis' = 'materi', 'sesudah baca: ' || v::text;
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  assert not exists (select 1 from json_array_elements(public.admin_pengingat(5)) e where e->>'id' = '00000000-0000-0000-0000-0000000000e1'), 'tidak diingatkan lagi';
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000e3');
  assert not (public.aktivitas_saya()->>'full_akses')::boolean, 'bukan pemilik';
end $$;

\echo '808. Template pengingat ada sekali'
do $$ begin
  assert (select count(*) from public.followup_template where nama = 'Pengingat belajar (Full Akses)') = 1, 'template';
end $$;

\echo 'SEMUA UJI v3.24 LULUS'
