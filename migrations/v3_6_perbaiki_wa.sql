-- ============================================================
--  CPNS BERHASIL — Migrasi v3.6: perbaikan simpan nomor WhatsApp
--
--  1. Peserta gagal menyimpan profil dengan error
--     "permission denied for function _rapikan_wa": fungsi perapian
--     nomor dipanggil oleh pemicu yang berjalan sebagai peserta,
--     padahal hak menjalankannya dicabut. Sekarang diizinkan
--     (fungsi ini hanya merapikan teks, tidak membaca data apa pun).
--  2. Format nomor lebih longgar: +62 812..., 62 0812..., 0062 812...,
--     (0812) 3456-7890, spasi, titik, dan strip diterima.
--  Aman dijalankan ulang.
-- ============================================================

create or replace function public._rapikan_wa(p text)
returns text language sql immutable set search_path = public as $$
  select case
    when d = '' then null
    when d like '620%' then '62' || substr(d, 4)
    when d like '62%'  then d
    when d like '0%'   then '62' || substr(d, 2)
    when d like '8%'   then '62' || d
    else d end
  from (select regexp_replace(regexp_replace(coalesce(p, ''), '[^0-9]', '', 'g'), '^00', '') as d) x
$$;

grant execute on function public._rapikan_wa(text) to authenticated, service_role;

-- Nomor yang sebelumnya tersimpan dalam format lain ikut dirapikan
update public.profiles
   set no_wa = public._rapikan_wa(no_wa)
 where no_wa is not null
   and no_wa is distinct from public._rapikan_wa(no_wa)
   and public._rapikan_wa(no_wa) ~ '^628[0-9]{7,12}$';
