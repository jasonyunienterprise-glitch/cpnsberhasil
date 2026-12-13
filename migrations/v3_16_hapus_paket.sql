-- v3.16 HAPUS PAKET TRY OUT (khusus admin)
-- Aman dijalankan ulang. Tidak mengubah data apa pun saat dijalankan:
-- hanya memasang 1 fungsi untuk tombol "Hapus paket" di admin.
--
-- admin_hapus_paket(paket, alasan, hapus)
--   hapus = false -> hanya menampilkan ringkasan apa saja yang ikut terhapus.
--   hapus = true  -> paket dihapus permanen bersama soal, voucher khusus paket ini,
--                    hasil yang sudah diarsipkan, laporan & riwayat soalnya.
--   DITOLAK bila:
--     - masih ada peserta yang mengerjakan / sudah selesai (hasil belum diarsipkan),
--       supaya hasil & ranking peserta tidak hilang diam-diam -> reset hasilnya dulu;
--     - paket menjadi isi produk berbayar (Full Akses dsb.);
--     - ada peserta yang membeli akses paket ini.
--   Tercatat di Log Audit.

begin;

create or replace function public.admin_hapus_paket(p_tryout uuid, p_alasan text, p_hapus boolean default false)
returns json language plpgsql security definer set search_path = public as $$
declare t public.tryouts; v jsonb; n_aktif int; n_produk int; n_beli int;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  select * into t from public.tryouts where id = p_tryout for update;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  select count(*) into n_aktif from public.attempts where tryout_id = p_tryout and status <> 'diarsipkan';
  select count(*) into n_produk from public.product_items where tryout_id = p_tryout;
  select count(*) into n_beli from public.entitlements where tryout_id = p_tryout and sumber = 'pembelian';
  v := jsonb_build_object(
    'judul', t.judul, 'program', t.program, 'tipe', t.tipe,
    'soal', (select count(*) from public.questions where tryout_id = p_tryout),
    'peserta', n_aktif,
    'diarsipkan', (select count(*) from public.attempts where tryout_id = p_tryout and status = 'diarsipkan'),
    'voucher', (select count(*) from public.vouchers where tryout_id = p_tryout),
    'voucher_dipakai', (select count(*) from public.voucher_redemptions where tryout_id = p_tryout),
    'akses', (select count(*) from public.entitlements where tryout_id = p_tryout),
    'produk', n_produk, 'pembelian', n_beli);
  if not p_hapus then return v; end if;
  if n_aktif > 0 then raise exception 'SUDAH_ADA_PESERTA'; end if;
  if n_produk > 0 then raise exception 'DIPAKAI_PRODUK'; end if;
  if n_beli > 0 then raise exception 'PUNYA_PEMBAYARAN'; end if;
  if length(trim(coalesce(p_alasan, ''))) < 3 then raise exception 'ALASAN_WAJIB'; end if;
  perform public._catat('hapus_paket', 'tryout:' || p_tryout, v, trim(p_alasan));
  -- urutan aman: data yang merujuk voucher dulu, baru paketnya (sisanya ikut terhapus otomatis)
  delete from public.entitlements where tryout_id = p_tryout;
  delete from public.voucher_redemptions where tryout_id = p_tryout;
  delete from public.akses where tryout_id = p_tryout;
  delete from public.tryouts where id = p_tryout;
  return v;
end $$;

revoke all on function public.admin_hapus_paket(uuid, text, boolean) from public, anon;
grant execute on function public.admin_hapus_paket(uuid, text, boolean) to authenticated;

commit;
notify pgrst, 'reload schema';
