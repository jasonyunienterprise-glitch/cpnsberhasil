-- Uji migrasi v3.15 (hapus soal & hapus pengguna)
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

-- paket uji tanpa peserta, 4 soal; satu "soal tersimpan" dari hasil lama yang diarsipkan
insert into public.tryouts (id, judul, jenis, mulai, selesai, durasi_menit, pembahasan)
  values ('10000000-0000-0000-0000-0000000000f1', 'Paket salah upload', 'MINI', now(), now() + interval '5 days', 10, 'langsung');
insert into public.questions (tryout_id, nomor, subtes, soal, opsi, kunci)
select '10000000-0000-0000-0000-0000000000f1', n, 'TIU', 'Soal ' || n, '{"A":"a","B":"b"}', 'A' from generate_series(1, 4) n;
insert into public.attempts (id, tryout_id, user_id, mulai, batas, selesai, jawaban, total, status)
  values ('20000000-0000-0000-0000-0000000000f1', '10000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-00000000000b',
          now() - interval '3 days', now() - interval '3 days', now() - interval '3 days', '{}', 0, 'diarsipkan');
insert into public.soal_tersimpan (user_id, tryout_id, nomor, attempt_id) values
  ('00000000-0000-0000-0000-00000000000b', '10000000-0000-0000-0000-0000000000f1', 2, '20000000-0000-0000-0000-0000000000f1'),
  ('00000000-0000-0000-0000-00000000000b', '10000000-0000-0000-0000-0000000000f1', 4, '20000000-0000-0000-0000-0000000000f1');

\echo '81. Hapus soal: hanya admin, alasan wajib'
do $$ declare q uuid := (select id from public.questions where tryout_id = '10000000-0000-0000-0000-0000000000f1' and nomor = 2);
begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-00000000000a');
  perform pg_temp.harap_error(format('select public.admin_hapus_soal(%L, %L)', q, 'salah upload'), 'KHUSUS_ADMIN');
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  perform pg_temp.harap_error(format('select public.admin_hapus_soal(%L, %L)', q, ''), 'ALASAN_WAJIB');
end $$;

\echo '82. Hapus soal no. 2: nomor sesudahnya maju, soal tersimpan ikut, tercatat di audit'
do $$ declare q uuid := (select id from public.questions where tryout_id = '10000000-0000-0000-0000-0000000000f1' and nomor = 2); n int;
begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  n := public.admin_hapus_soal(q, 'salah upload');
  assert n = 3, 'sisa 3';
  assert (select array_agg(soal order by nomor) from public.questions where tryout_id = '10000000-0000-0000-0000-0000000000f1') = array['Soal 1','Soal 3','Soal 4'], 'urutan';
  assert (select array_agg(nomor order by nomor) from public.questions where tryout_id = '10000000-0000-0000-0000-0000000000f1') = array[1,2,3], 'nomor rapat';
  assert (select array_agg(nomor) from public.soal_tersimpan where tryout_id = '10000000-0000-0000-0000-0000000000f1') = array[3], 'soal tersimpan no.4 jadi no.3';
  assert exists (select 1 from public.audit_log where aksi = 'hapus_soal' and data->>'nomor' = '2'), 'audit';
end $$;

\echo '83. Paket yang sudah dikerjakan peserta: hapus soal & kosongkan ditolak, soal utuh'
do $$ declare t uuid := '10000000-0000-0000-0000-000000000001'; n0 int := (select count(*) from public.questions where tryout_id = '10000000-0000-0000-0000-000000000001');
begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  perform pg_temp.harap_error(format('select public.admin_hapus_soal(%L, %L)', (select id from public.questions where tryout_id = t limit 1), 'coba'), 'SUDAH_ADA_PESERTA');
  perform pg_temp.harap_error(format('select public.admin_kosongkan_paket(%L, %L)', t, 'coba'), 'SUDAH_ADA_PESERTA');
  assert (select count(*) from public.questions where tryout_id = t) = n0, 'soal utuh';
end $$;

\echo '84. Kosongkan paket: semua soal terhapus, lalu bisa import ulang'
do $$ declare n int;
begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  n := public.admin_kosongkan_paket('10000000-0000-0000-0000-0000000000f1', 'salah upload');
  assert n = 3 and not exists (select 1 from public.questions where tryout_id = '10000000-0000-0000-0000-0000000000f1'), 'kosong';
  assert not exists (select 1 from public.soal_tersimpan where tryout_id = '10000000-0000-0000-0000-0000000000f1'), 'soal tersimpan ikut';
  assert public.admin_import_soal('10000000-0000-0000-0000-0000000000f1', '[{"subtes":"TIU","soal":"Baru","opsi":{"A":"a","B":"b"},"kunci":"A"}]') = 1, 'import ulang';
  assert exists (select 1 from public.audit_log where aksi = 'kosongkan_paket'), 'audit';
end $$;

\echo '85. Hapus pengguna: ringkasan tanpa menghapus; penolakan diri sendiri, admin, punya pembayaran'
do $$ declare v json;
begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-00000000000a');
  perform pg_temp.harap_error($q$select public.admin_hapus_pengguna('00000000-0000-0000-0000-00000000000c', 'x', true)$q$, 'KHUSUS_ADMIN');
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  v := public.admin_hapus_pengguna('00000000-0000-0000-0000-00000000000a', null);
  assert (v->>'email') = 'a@uji.id' and (v->>'tryout_selesai')::int >= 1, 'ringkasan';
  assert exists (select 1 from public.profiles where id = '00000000-0000-0000-0000-00000000000a'), 'belum terhapus';
  perform pg_temp.harap_error($q$select public.admin_hapus_pengguna('00000000-0000-0000-0000-0000000000ad', 'uji', true)$q$, 'TIDAK_BISA_HAPUS_DIRI');
  insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000a2', 'admin2@uji.id');
  update public.profiles set is_admin = true where id = '00000000-0000-0000-0000-0000000000a2';
  perform pg_temp.harap_error($q$select public.admin_hapus_pengguna('00000000-0000-0000-0000-0000000000a2', 'uji', true)$q$, 'CABUT_ADMIN_DULU');
  insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000e1', 'bayar@uji.id');
  insert into public.orders (kode, status, total, user_id) values ('ORD-UJI-1', 'lunas', 1000, '00000000-0000-0000-0000-0000000000e1');
  perform pg_temp.harap_error($q$select public.admin_hapus_pengguna('00000000-0000-0000-0000-0000000000e1', 'uji', true)$q$, 'PUNYA_PEMBAYARAN');
  perform pg_temp.harap_error($q$select public.admin_hapus_pengguna('00000000-0000-0000-0000-00000000000a', '', true)$q$, 'ALASAN_WAJIB');
end $$;

\echo '86. Hapus akun uji: akun, profil, hasil, akses ikut terhapus; kuota voucher kembali; ranking peserta lain utuh'
do $$ declare u uuid := '00000000-0000-0000-0000-00000000000a'; tp int; lain int;
begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  insert into public.voucher_redemptions (kode, user_id, tryout_id) values ('BC-BANYAK', u, '10000000-0000-0000-0000-000000000002') on conflict do nothing;
  update public.vouchers set terpakai = terpakai + 1 where kode = 'BC-BANYAK';
  tp := (select terpakai from public.vouchers where kode = 'BC-BANYAK');
  lain := (select count(*) from public.attempts where user_id <> u);
  perform public.admin_hapus_pengguna(u, 'akun uji coba', true);
  assert not exists (select 1 from auth.users where id = u), 'auth.users';
  assert not exists (select 1 from public.profiles where id = u), 'profil';
  assert not exists (select 1 from public.attempts where user_id = u), 'hasil';
  assert not exists (select 1 from public.voucher_redemptions where user_id = u), 'voucher';
  assert (select terpakai from public.vouchers where kode = 'BC-BANYAK') = tp - 1, 'kuota kembali';
  assert (select count(*) from public.attempts) = lain, 'hasil peserta lain utuh';
  assert exists (select 1 from public.audit_log where aksi = 'hapus_pengguna' and data->>'email' = 'a@uji.id' and alasan = 'akun uji coba'), 'audit';
end $$;

\echo 'SEMUA UJI v3.15 LULUS'
