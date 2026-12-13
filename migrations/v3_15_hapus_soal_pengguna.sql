-- v3.15 HAPUS SOAL & HAPUS PENGGUNA (khusus admin)
-- Aman dijalankan ulang. Tidak mengubah data apa pun saat dijalankan:
-- hanya memasang 3 fungsi yang dipakai tombol baru di halaman admin.
--
-- 1) admin_hapus_soal(soal, alasan)       : hapus satu soal, nomor sesudahnya maju satu.
-- 2) admin_kosongkan_paket(paket, alasan) : hapus semua soal satu paket (salah upload).
--    Keduanya DITOLAK bila paket sudah dikerjakan peserta (hasil belum diarsipkan),
--    sama seperti import soal, supaya skor peserta tidak berubah diam-diam.
-- 3) admin_hapus_pengguna(pengguna, alasan, hapus)
--    hapus = false -> hanya menampilkan ringkasan apa saja yang ikut terhapus.
--    hapus = true  -> akun dan semua datanya dihapus permanen (hasil TO, akses,
--    voucher yang dipakai, laporan soal, follow up). Kuota voucher yang dipakai
--    akun itu dikembalikan. DITOLAK untuk: akun sendiri, akun admin, dan akun
--    yang punya pembayaran (lunas / ditinjau / refund), supaya catatan keuangan utuh.
-- Semua tindakan tercatat di Log Audit.

begin;

create or replace function public.admin_hapus_soal(p_question uuid, p_alasan text)
returns int language plpgsql security definer set search_path = public as $$
declare q public.questions; n int;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if length(trim(coalesce(p_alasan, ''))) < 3 then raise exception 'ALASAN_WAJIB'; end if;
  select * into q from public.questions where id = p_question for update;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  perform 1 from public.tryouts where id = q.tryout_id for update;
  if exists (select 1 from public.attempts where tryout_id = q.tryout_id and status <> 'diarsipkan') then
    raise exception 'SUDAH_ADA_PESERTA';
  end if;
  delete from public.questions where id = q.id;
  -- rapikan nomor: 2 langkah supaya tidak bentrok dengan kunci unik (paket, nomor)
  update public.questions set nomor = -nomor where tryout_id = q.tryout_id and nomor > q.nomor;
  update public.questions set nomor = -nomor - 1 where tryout_id = q.tryout_id and nomor < 0;
  -- "soal tersimpan" peserta (dari hasil yang sudah diarsipkan) mengikuti nomor baru
  delete from public.soal_tersimpan where tryout_id = q.tryout_id and nomor = q.nomor;
  update public.soal_tersimpan set nomor = -nomor where tryout_id = q.tryout_id and nomor > q.nomor;
  update public.soal_tersimpan set nomor = -nomor - 1 where tryout_id = q.tryout_id and nomor < 0;
  select count(*) into n from public.questions where tryout_id = q.tryout_id;
  perform public._catat('hapus_soal', 'tryout:' || q.tryout_id,
    jsonb_build_object('nomor', q.nomor, 'subtes', q.subtes, 'soal', left(q.soal, 200), 'sisa', n), trim(p_alasan));
  return n;
end $$;

create or replace function public.admin_kosongkan_paket(p_tryout uuid, p_alasan text)
returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if length(trim(coalesce(p_alasan, ''))) < 3 then raise exception 'ALASAN_WAJIB'; end if;
  perform 1 from public.tryouts where id = p_tryout for update;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if exists (select 1 from public.attempts where tryout_id = p_tryout and status <> 'diarsipkan') then
    raise exception 'SUDAH_ADA_PESERTA';
  end if;
  delete from public.questions where tryout_id = p_tryout;
  get diagnostics n = row_count;
  delete from public.soal_tersimpan where tryout_id = p_tryout;
  perform public._catat('kosongkan_paket', 'tryout:' || p_tryout, jsonb_build_object('jumlah', n), trim(p_alasan));
  return n;
end $$;

create or replace function public.admin_hapus_pengguna(p_user uuid, p_alasan text, p_hapus boolean default false)
returns json language plpgsql security definer set search_path = public, auth as $$
declare p public.profiles; v jsonb; n_bayar int;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  select * into p from public.profiles where id = p_user;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if p_user = auth.uid() then raise exception 'TIDAK_BISA_HAPUS_DIRI'; end if;
  if p.is_admin or exists (select 1 from public.user_roles where user_id = p_user and role = 'admin') then
    raise exception 'CABUT_ADMIN_DULU';
  end if;
  select count(*) into n_bayar from public.orders where user_id = p_user and status in ('lunas', 'ditinjau', 'refund', 'refund_sebagian');
  v := jsonb_build_object(
    'email', p.email, 'nama', p.nama, 'daftar', p.created_at,
    'tryout_selesai', (select count(*) from public.attempts where user_id = p_user and status = 'selesai'),
    'tryout_lain', (select count(*) from public.attempts where user_id = p_user and status <> 'selesai'),
    'voucher', (select count(*) from public.voucher_redemptions where user_id = p_user),
    'akses', (select count(*) from public.entitlements where user_id = p_user),
    'laporan_soal', (select count(*) from public.laporan_soal where user_id = p_user),
    'pembayaran', n_bayar);
  if not p_hapus then return v; end if;
  if n_bayar > 0 then raise exception 'PUNYA_PEMBAYARAN'; end if;
  if length(trim(coalesce(p_alasan, ''))) < 3 then raise exception 'ALASAN_WAJIB'; end if;
  -- kembalikan kuota voucher yang dipakai akun ini
  update public.vouchers v2 set terpakai = greatest(0, v2.terpakai - 1)
   where v2.kode in (select kode from public.voucher_redemptions where user_id = p_user);
  perform public._catat('hapus_pengguna', 'user:' || p_user, v, trim(p_alasan));
  delete from auth.users where id = p_user;            -- profil & semua data terkait ikut terhapus (cascade)
  delete from public.profiles where id = p_user;       -- jaga-jaga bila profil tanpa akun login
  return v;
end $$;

revoke all on function public.admin_hapus_soal(uuid, text) from public, anon;
revoke all on function public.admin_kosongkan_paket(uuid, text) from public, anon;
revoke all on function public.admin_hapus_pengguna(uuid, text, boolean) from public, anon;
grant execute on function public.admin_hapus_soal(uuid, text) to authenticated;
grant execute on function public.admin_kosongkan_paket(uuid, text) to authenticated;
grant execute on function public.admin_hapus_pengguna(uuid, text, boolean) to authenticated;

commit;
notify pgrst, 'reload schema';
