-- =====================================================================
-- CPNS Berhasil — Migrasi v3.2: perbaikan cek profil + harga paket diatur admin
-- Jalankan SETELAH v3_1_profil.sql. Aman dijalankan ulang.
-- Semua dalam satu transaksi: bila ada error, tidak ada yang berubah.
-- =====================================================================
begin;

-- ---------------------------------------------------------------------
-- 1. PERBAIKAN: "Profil belum lengkap" padahal sudah diisi
--    Penyebab: nomor WA yang tersimpan sebelum v3.1 masih berformat 08... / +62 ...
--    sehingga tidak lolos cek '^628...'. Sekarang nomor dirapikan dulu sebelum dicek,
--    dan nomor lama yang valid dirapikan sekali.
-- ---------------------------------------------------------------------
create or replace function public._profil_lengkap(p public.profiles)
returns boolean language sql immutable as $$
  select coalesce(trim(p.nama), '') <> '' and coalesce(public._rapikan_wa(p.no_wa), '') ~ '^628[0-9]{7,12}$'
     and coalesce(trim(p.provinsi), '') <> '' and coalesce(trim(p.instansi), '') <> '' and p.program_minat is not null
$$;

update public.profiles
   set no_wa = public._rapikan_wa(no_wa)
 where no_wa is not null
   and no_wa is distinct from public._rapikan_wa(no_wa)
   and public._rapikan_wa(no_wa) ~ '^628[0-9]{7,12}$';

-- ---------------------------------------------------------------------
-- 2. HARGA PAKET (diatur admin, mendukung harga coret dan flash sale)
--    harga_dasar  = harga normal (tampil dicoret saat ada promo)
--    harga_promo  = harga diskon; berlaku selama promo_mulai..promo_berakhir (boleh kosong = tanpa batas)
-- ---------------------------------------------------------------------
create table if not exists public.harga_paket (
  kode           text primary key check (kode in ('FULL_SKD', 'FULL_SKB', 'FULL_KOMBO', 'PER_TO')),
  nama           text not null check (length(trim(nama)) between 3 and 60),
  cakupan        text not null check (cakupan in ('SKD', 'SKB', 'KOMBO', 'SATUAN')),
  harga_dasar    int  not null check (harga_dasar between 0 and 100000000),
  harga_promo    int  check (harga_promo >= 0),
  promo_label    text check (promo_label is null or length(promo_label) <= 30),
  promo_mulai    timestamptz,
  promo_berakhir timestamptz,
  aktif          boolean not null default true,
  urutan         int  not null default 0,
  diubah_at      timestamptz not null default now(),
  diubah_oleh    uuid,
  constraint harga_promo_tidak_lebih_mahal check (harga_promo is null or harga_promo < harga_dasar),
  constraint harga_promo_periode check (promo_mulai is null or promo_berakhir is null or promo_berakhir > promo_mulai)
);

insert into public.harga_paket (kode, nama, cakupan, harga_dasar, harga_promo, urutan) values
  ('FULL_SKD',   'Full Akses SKD',             'SKD',    150000, null,   1),
  ('FULL_SKB',   'Full Akses SKB Hukum',       'SKB',    150000, null,   2),
  ('FULL_KOMBO', 'Full Akses SKD + SKB Hukum', 'KOMBO',  300000, 250000, 3),
  ('PER_TO',     'Beli per Try Out',           'SATUAN',  25000, null,   4)
on conflict (kode) do nothing;

alter table public.harga_paket enable row level security;
drop policy if exists p_harga_adm on public.harga_paket;
create policy p_harga_adm on public.harga_paket for select using (public.is_admin());
revoke insert, update, delete on public.harga_paket from anon, authenticated;

-- harga yang berlaku sekarang (dipakai juga oleh pembayaran nanti, bukan harga dari browser)
create or replace function public._harga_berlaku(h public.harga_paket)
returns int language sql stable as $$
  select case when h.harga_promo is not null
               and (h.promo_mulai is null or now() >= h.promo_mulai)
               and (h.promo_berakhir is null or now() < h.promo_berakhir)
              then h.harga_promo else h.harga_dasar end
$$;

-- untuk halaman Paket & tombol beli (boleh dibaca semua orang)
create or replace function public.daftar_harga()
returns json language sql stable security definer set search_path = public as $$
  select coalesce(json_agg(json_build_object(
      'kode', h.kode, 'nama', h.nama, 'cakupan', h.cakupan,
      'harga_dasar', h.harga_dasar, 'harga', public._harga_berlaku(h),
      'promo_aktif', public._harga_berlaku(h) < h.harga_dasar,
      'promo_label', case when public._harga_berlaku(h) < h.harga_dasar then h.promo_label end,
      'promo_berakhir', case when public._harga_berlaku(h) < h.harga_dasar then h.promo_berakhir end)
      order by h.urutan), '[]'::json)
  from public.harga_paket h where h.aktif
$$;

-- untuk admin: semua kolom, termasuk promo yang dijadwalkan
create or replace function public.admin_daftar_harga()
returns json language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return coalesce((select json_agg(row_to_json(x) order by x.urutan) from (
    select h.*, public._harga_berlaku(h) as harga_berlaku from public.harga_paket h) x), '[]'::json);
end $$;

create or replace function public.admin_atur_harga(
  p_kode text, p_nama text, p_harga_dasar int, p_harga_promo int default null,
  p_promo_label text default null, p_promo_mulai timestamptz default null, p_promo_berakhir timestamptz default null,
  p_aktif boolean default true)
returns json language plpgsql security definer set search_path = public as $$
declare lama public.harga_paket; baru public.harga_paket;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  select * into lama from public.harga_paket where kode = p_kode for update;
  if not found then raise exception 'PAKET_TIDAK_ADA'; end if;
  if p_harga_dasar is null or p_harga_dasar < 0 or p_harga_dasar > 100000000 then raise exception 'HARGA_TIDAK_VALID'; end if;
  if p_harga_promo is not null and (p_harga_promo < 0 or p_harga_promo >= p_harga_dasar) then raise exception 'HARGA_PROMO_TIDAK_VALID'; end if;
  if p_promo_mulai is not null and p_promo_berakhir is not null and p_promo_berakhir <= p_promo_mulai then raise exception 'PERIODE_PROMO_TIDAK_VALID'; end if;
  if coalesce(length(trim(p_nama)), 0) < 3 then raise exception 'NAMA_PAKET_TIDAK_VALID'; end if;

  update public.harga_paket set
    nama = trim(p_nama), harga_dasar = p_harga_dasar, harga_promo = p_harga_promo,
    promo_label = nullif(trim(coalesce(p_promo_label, '')), ''),
    promo_mulai = case when p_harga_promo is null then null else p_promo_mulai end,
    promo_berakhir = case when p_harga_promo is null then null else p_promo_berakhir end,
    aktif = coalesce(p_aktif, true), diubah_at = now(), diubah_oleh = auth.uid()
  where kode = p_kode returning * into baru;

  insert into public.audit_log (pelaku, pelaku_email, aksi, entitas, data)
  values (auth.uid(), (select email from public.profiles where id = auth.uid()), 'ubah_harga', 'harga:' || p_kode,
          jsonb_build_object('nama', baru.nama,
            'sebelum', jsonb_build_object('dasar', lama.harga_dasar, 'promo', lama.harga_promo, 'berakhir', lama.promo_berakhir, 'aktif', lama.aktif),
            'sesudah', jsonb_build_object('dasar', baru.harga_dasar, 'promo', baru.harga_promo, 'berakhir', baru.promo_berakhir, 'aktif', baru.aktif)));
  return row_to_json(baru);
end $$;

revoke execute on function public._harga_berlaku(public.harga_paket) from public, anon, authenticated;
grant execute on function public.daftar_harga() to anon, authenticated;
grant execute on function public.admin_daftar_harga(), public.admin_atur_harga(text, text, int, int, text, timestamptz, timestamptz, boolean) to authenticated;

commit;
