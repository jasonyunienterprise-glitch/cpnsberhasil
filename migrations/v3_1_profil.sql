-- =====================================================================
-- CPNS Berhasil — Migrasi v3.1: profil wajib lengkap + database peserta
-- Jalankan SETELAH v3_fondasi.sql. Aman dijalankan ulang.
-- Semua dalam satu transaksi: bila ada error, tidak ada yang berubah.
-- =====================================================================
begin;

-- 1. Kolom baru
alter table public.profiles add column if not exists program_minat text;
alter table public.profiles add column if not exists wa_info boolean not null default false;   -- setuju menerima info TO via WA
alter table public.profiles add column if not exists profil_diperbarui timestamptz;
alter table public.profiles drop constraint if exists profiles_program_minat_check;
alter table public.profiles add constraint profiles_program_minat_check
  check (program_minat in ('SKD', 'SKB', 'KEDUANYA')) not valid;

grant update (nama, no_wa, provinsi, instansi, nama_samaran, tampil_publik, program_minat, wa_info) on public.profiles to authenticated;

-- 2. Nomor WA dirapikan ke format 628xxxxxxxxx dan diperiksa (hanya saat diubah)
create or replace function public._rapikan_wa(p text)
returns text language sql immutable as $$
  select case
    when d is null or d = '' then null
    when d like '62%' then d
    when d like '0%'  then '62' || substr(d, 2)
    when d like '8%'  then '62' || d
    else d end
  from (select regexp_replace(coalesce(p, ''), '[^0-9]', '', 'g') as d) x
$$;

create or replace function public._cek_profil()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'INSERT' or new.no_wa is distinct from old.no_wa then
    new.no_wa := public._rapikan_wa(new.no_wa);
    if new.no_wa is not null and new.no_wa !~ '^628[0-9]{7,12}$' then raise exception 'WA_TIDAK_VALID'; end if;
  end if;
  if tg_op = 'UPDATE' and (new.nama, new.no_wa, new.provinsi, new.instansi, new.program_minat, new.wa_info, new.nama_samaran)
       is distinct from (old.nama, old.no_wa, old.provinsi, old.instansi, old.program_minat, old.wa_info, old.nama_samaran) then
    new.profil_diperbarui := now();
  end if;
  return new;
end $$;
drop trigger if exists profiles_cek on public.profiles;
create trigger profiles_cek before insert or update on public.profiles
  for each row execute function public._cek_profil();

create or replace function public._profil_lengkap(p public.profiles)
returns boolean language sql immutable as $$
  select coalesce(trim(p.nama), '') <> '' and coalesce(p.no_wa, '') ~ '^628[0-9]{7,12}$'
     and coalesce(p.provinsi, '') <> '' and coalesce(trim(p.instansi), '') <> '' and p.program_minat is not null
$$;

-- 3. Tidak bisa memulai TO sebelum profil lengkap (dicek di database, bukan hanya di tampilan).
--    Attempt yang sudah berjalan tetap bisa dilanjutkan.
create or replace function public._wajib_profil_lengkap()
returns trigger language plpgsql security definer set search_path = public as $$
declare pr public.profiles;
begin
  if exists (select 1 from public.attempts where tryout_id = new.tryout_id and user_id = new.user_id and status <> 'diarsipkan') then
    return new;
  end if;
  select * into pr from public.profiles where id = new.user_id;
  if not found or not public._profil_lengkap(pr) then raise exception 'PROFIL_BELUM_LENGKAP'; end if;
  return new;
end $$;
drop trigger if exists attempts_wajib_profil on public.attempts;
create trigger attempts_wajib_profil before insert on public.attempts
  for each row execute function public._wajib_profil_lengkap();

-- 4. Database peserta untuk admin (semua akun, tanpa batas 200)
create or replace function public.admin_database_peserta(p_minat text default null)
returns json language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return coalesce((select json_agg(row_to_json(x) order by x.created_at desc) from (
    select p.id, p.nama, p.email, p.no_wa, p.provinsi, p.instansi, p.program_minat, p.wa_info,
           public._profil_lengkap(p) as lengkap, p.created_at, p.profil_diperbarui,
           (select count(*) from public.attempts a where a.user_id = p.id and a.status = 'selesai') as jumlah_to,
           (select max(a.selesai) from public.attempts a where a.user_id = p.id and a.status = 'selesai') as to_terakhir
    from public.profiles p
    where p_minat is null or p_minat = '' or p.program_minat = p_minat or p.program_minat = 'KEDUANYA'
  ) x), '[]'::json);
end $$;

revoke execute on function public._rapikan_wa(text), public._profil_lengkap(public.profiles) from public, anon, authenticated;
grant execute on function public.admin_database_peserta(text) to authenticated;

commit;
