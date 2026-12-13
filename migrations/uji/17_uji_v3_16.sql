-- Uji migrasi v3.16 (hapus paket)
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

-- paket salah buat: soal, voucher khusus paket yang sudah ditukar (dengan akses), hasil diarsipkan
insert into public.tryouts (id, judul, jenis, mulai, selesai, durasi_menit, pembahasan)
  values ('10000000-0000-0000-0000-0000000000f2', 'Paket salah buat', 'MINI', now(), now() + interval '5 days', 10, 'langsung');
insert into public.questions (tryout_id, nomor, subtes, soal, opsi, kunci)
select '10000000-0000-0000-0000-0000000000f2', n, 'TIU', 'Soal ' || n, '{"A":"a","B":"b"}', 'A' from generate_series(1, 3) n;
insert into public.vouchers (kode, tryout_id, kuota) values ('SALAH-1', '10000000-0000-0000-0000-0000000000f2', 10);
with r as (insert into public.voucher_redemptions (kode, user_id, tryout_id)
           values ('SALAH-1', '00000000-0000-0000-0000-00000000000b', '10000000-0000-0000-0000-0000000000f2') returning id)
insert into public.entitlements (user_id, tryout_id, sumber, redemption_id)
select '00000000-0000-0000-0000-00000000000b', '10000000-0000-0000-0000-0000000000f2', 'voucher', id from r;
insert into public.attempts (tryout_id, user_id, mulai, batas, selesai, jawaban, total, status)
  values ('10000000-0000-0000-0000-0000000000f2', '00000000-0000-0000-0000-00000000000c', now() - interval '1 day', now() - interval '1 day', now() - interval '1 day', '{}', 0, 'diarsipkan');

\echo '91. Hapus paket: hanya admin; ringkasan tanpa menghapus'
do $$ declare v json;
begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-00000000000b');
  perform pg_temp.harap_error($q$select public.admin_hapus_paket('10000000-0000-0000-0000-0000000000f2', 'x', true)$q$, 'KHUSUS_ADMIN');
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  v := public.admin_hapus_paket('10000000-0000-0000-0000-0000000000f2', null);
  assert (v->>'soal')::int = 3 and (v->>'voucher')::int = 1 and (v->>'voucher_dipakai')::int = 1 and (v->>'peserta')::int = 0 and (v->>'diarsipkan')::int = 1, v::text;
  assert exists (select 1 from public.tryouts where id = '10000000-0000-0000-0000-0000000000f2'), 'belum terhapus';
  perform pg_temp.harap_error($q$select public.admin_hapus_paket('10000000-0000-0000-0000-0000000000f2', '', true)$q$, 'ALASAN_WAJIB');
end $$;

\echo '92. Paket yang dikerjakan peserta / isi produk / dibeli: ditolak, paket utuh'
do $$ declare n0 int := (select count(*) from public.tryouts);
begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  perform pg_temp.harap_error($q$select public.admin_hapus_paket('10000000-0000-0000-0000-000000000001', 'coba', true)$q$, 'SUDAH_ADA_PESERTA');
  insert into public.tryouts (id, judul, jenis, mulai, selesai, durasi_menit) values ('10000000-0000-0000-0000-0000000000f3', 'Isi produk', 'SKD', now(), now() + interval '1 day', 10);
  insert into public.products (id, nama, program, jenis, harga, durasi_hari) values ('30000000-0000-0000-0000-0000000000f3', 'Produk uji', 'SKD', 'paket', 1000, 30);
  insert into public.product_items (product_id, tryout_id) values ('30000000-0000-0000-0000-0000000000f3', '10000000-0000-0000-0000-0000000000f3');
  n0 := n0 + 1;
  perform pg_temp.harap_error($q$select public.admin_hapus_paket('10000000-0000-0000-0000-0000000000f3', 'coba', true)$q$, 'DIPAKAI_PRODUK');
  assert (select count(*) from public.tryouts) = n0, 'utuh';
end $$;

\echo '93. Hapus paket salah buat: paket, soal, voucher, akses, hasil arsip ikut terhapus; paket lain utuh; tercatat'
do $$ declare t uuid := '10000000-0000-0000-0000-0000000000f2'; lain int := (select count(*) from public.questions where tryout_id <> '10000000-0000-0000-0000-0000000000f2');
begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  perform public.admin_hapus_paket(t, 'salah buat paket', true);
  assert not exists (select 1 from public.tryouts where id = t), 'paket';
  assert not exists (select 1 from public.questions where tryout_id = t), 'soal';
  assert not exists (select 1 from public.vouchers where kode = 'SALAH-1'), 'voucher';
  assert not exists (select 1 from public.entitlements where tryout_id = t), 'akses';
  assert not exists (select 1 from public.attempts where tryout_id = t), 'arsip';
  assert (select count(*) from public.questions) = lain, 'soal paket lain utuh';
  assert exists (select 1 from public.audit_log where aksi = 'hapus_paket' and data->>'judul' = 'Paket salah buat'), 'audit';
end $$;

\echo 'SEMUA UJI v3.16 LULUS'
