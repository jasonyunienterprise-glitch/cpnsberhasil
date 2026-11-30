-- =====================================================================
--  BERHASIL CPNS — Database Try Out SKD
--  Jalankan SEKALI di Supabase: menu "SQL Editor" > New query > tempel > Run
-- =====================================================================

-- ---------- TABEL ----------------------------------------------------

create table if not exists public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  email       text,
  nama        text,
  no_wa       text,
  provinsi    text,
  instansi    text,
  is_admin    boolean not null default false,
  created_at  timestamptz not null default now()
);

create table if not exists public.tryouts (
  id            uuid primary key default gen_random_uuid(),
  judul         text not null,
  deskripsi     text,
  mulai         timestamptz not null,
  selesai       timestamptz not null,
  pengumuman    timestamptz,                 -- kapan ranking dibuka
  durasi_menit  int not null default 100,
  perlu_voucher boolean not null default false,
  aktif         boolean not null default true,
  pg_twk        int not null default 65,     -- passing grade
  pg_tiu        int not null default 80,
  pg_tkp        int not null default 166,
  created_at    timestamptz not null default now(),
  check (selesai > mulai),
  check (durasi_menit between 1 and 600)
);

create table if not exists public.questions (
  id          uuid primary key default gen_random_uuid(),
  tryout_id   uuid not null references public.tryouts(id) on delete cascade,
  nomor       int  not null,
  subtes      text not null check (subtes in ('TWK','TIU','TKP')),
  soal        text not null,
  gambar      text,
  opsi        jsonb not null,     -- {"A":"...","B":"...",...}
  kunci       text,               -- TWK/TIU: huruf jawaban benar
  bobot       jsonb,              -- TKP: {"A":4,"B":5,...}
  pembahasan  text,
  unique (tryout_id, nomor)
);

create table if not exists public.attempts (
  id         uuid primary key default gen_random_uuid(),
  tryout_id  uuid not null references public.tryouts(id) on delete cascade,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  mulai      timestamptz not null default now(),
  batas      timestamptz not null,
  selesai    timestamptz,
  jawaban    jsonb not null default '{}'::jsonb,
  ragu       jsonb not null default '[]'::jsonb,
  skor_twk   int, skor_tiu int, skor_tkp int, total int,
  lulus      boolean,
  unique (tryout_id, user_id)
);
create index if not exists attempts_rank_idx on public.attempts (tryout_id, total desc);

create table if not exists public.vouchers (
  kode            text primary key,
  tryout_id       uuid not null references public.tryouts(id) on delete cascade,
  kuota           int,              -- kosong = tanpa batas
  terpakai        int not null default 0,
  berlaku_sampai  timestamptz,
  catatan         text,
  created_at      timestamptz not null default now()
);

create table if not exists public.akses (
  user_id    uuid not null references public.profiles(id) on delete cascade,
  tryout_id  uuid not null references public.tryouts(id) on delete cascade,
  kode       text,
  created_at timestamptz not null default now(),
  primary key (user_id, tryout_id)
);

-- ---------- PROFIL OTOMATIS SAAT DAFTAR ------------------------------

create or replace function public.buat_profil()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, email, nama)
  values (new.id, new.email,
          coalesce(new.raw_user_meta_data->>'full_name', new.raw_user_meta_data->>'name'))
  on conflict (id) do nothing;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.buat_profil();

-- ---------- KEAMANAN (RLS) -------------------------------------------

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select is_admin from public.profiles where id = auth.uid()), false)
$$;

alter table public.profiles  enable row level security;
alter table public.tryouts   enable row level security;
alter table public.questions enable row level security;
alter table public.attempts  enable row level security;
alter table public.vouchers  enable row level security;
alter table public.akses     enable row level security;

drop policy if exists p_profiles_sel on public.profiles;
create policy p_profiles_sel on public.profiles for select using (id = auth.uid() or public.is_admin());
drop policy if exists p_profiles_upd on public.profiles;
create policy p_profiles_upd on public.profiles for update using (id = auth.uid()) with check (id = auth.uid());
-- peserta hanya boleh mengubah kolom biodata (bukan is_admin)
revoke update on public.profiles from anon, authenticated;
grant update (nama, no_wa, provinsi, instansi) on public.profiles to authenticated;

drop policy if exists p_tryouts_sel on public.tryouts;
create policy p_tryouts_sel on public.tryouts for select using (aktif or public.is_admin());
drop policy if exists p_tryouts_adm on public.tryouts;
create policy p_tryouts_adm on public.tryouts for all using (public.is_admin()) with check (public.is_admin());

-- soal & kunci TIDAK bisa dibaca langsung oleh peserta (hanya lewat fungsi)
drop policy if exists p_questions_adm on public.questions;
create policy p_questions_adm on public.questions for all using (public.is_admin()) with check (public.is_admin());

drop policy if exists p_attempts_sel on public.attempts;
create policy p_attempts_sel on public.attempts for select using (user_id = auth.uid() or public.is_admin());

drop policy if exists p_vouchers_adm on public.vouchers;
create policy p_vouchers_adm on public.vouchers for all using (public.is_admin()) with check (public.is_admin());

drop policy if exists p_akses_sel on public.akses;
create policy p_akses_sel on public.akses for select using (user_id = auth.uid() or public.is_admin());
drop policy if exists p_akses_adm on public.akses;
create policy p_akses_adm on public.akses for all using (public.is_admin()) with check (public.is_admin());

-- ---------- PENILAIAN ------------------------------------------------

create or replace function public._nilai(p_attempt uuid)
returns void language plpgsql security definer set search_path = public as $$
declare a public.attempts; t public.tryouts; v_twk int; v_tiu int; v_tkp int;
begin
  select * into a from public.attempts where id = p_attempt for update;
  if a.selesai is not null then return; end if;
  select * into t from public.tryouts where id = a.tryout_id;

  select
    coalesce(sum(case when q.subtes='TWK' and upper(a.jawaban->>q.id::text) = q.kunci then 5 else 0 end),0),
    coalesce(sum(case when q.subtes='TIU' and upper(a.jawaban->>q.id::text) = q.kunci then 5 else 0 end),0),
    coalesce(sum(case when q.subtes='TKP' then coalesce((q.bobot->>upper(a.jawaban->>q.id::text))::int,0) else 0 end),0)
  into v_twk, v_tiu, v_tkp
  from public.questions q where q.tryout_id = a.tryout_id;

  update public.attempts set
    selesai  = least(now(), batas),
    skor_twk = v_twk, skor_tiu = v_tiu, skor_tkp = v_tkp,
    total    = v_twk + v_tiu + v_tkp,
    lulus    = (v_twk >= t.pg_twk and v_tiu >= t.pg_tiu and v_tkp >= t.pg_tkp)
  where id = p_attempt;
end $$;

-- menilai semua ujian yang waktunya habis tapi tidak ditekan "Selesai"
create or replace function public._nilai_kedaluwarsa(p_tryout uuid)
returns int language plpgsql security definer set search_path = public as $$
declare r record; n int := 0;
begin
  for r in select id from public.attempts
           where tryout_id = p_tryout and selesai is null and batas < now() loop
    perform public._nilai(r.id); n := n + 1;
  end loop;
  return n;
end $$;

-- ---------- FUNGSI PESERTA -------------------------------------------

create or replace function public.daftar_tryout()
returns json language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  perform public._nilai(a.id) from public.attempts a
    where a.user_id = uid and a.selesai is null and a.batas < now();
  return coalesce((
    select json_agg(x order by x.mulai desc) from (
      select t.id, t.judul, t.deskripsi, t.mulai, t.selesai, t.pengumuman, t.durasi_menit,
             t.perlu_voucher,
             (select count(*) from public.questions q where q.tryout_id = t.id) as jumlah_soal,
             (not t.perlu_voucher or exists (select 1 from public.akses k where k.user_id = uid and k.tryout_id = t.id)) as punya_akses,
             a.id as attempt_id, a.selesai as attempt_selesai, a.total, a.skor_twk, a.skor_tiu, a.skor_tkp, a.lulus
      from public.tryouts t
      left join public.attempts a on a.tryout_id = t.id and a.user_id = uid
      where t.aktif
    ) x), '[]'::json);
end $$;

create or replace function public.mulai_tryout(p_tryout uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); t public.tryouts; p public.profiles; v_id uuid;
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  select id into v_id from public.attempts where tryout_id = p_tryout and user_id = uid;
  if v_id is not null then return v_id; end if;

  select * into t from public.tryouts where id = p_tryout and aktif;
  if not found then raise exception 'TRYOUT_TIDAK_ADA'; end if;
  if now() < t.mulai then raise exception 'BELUM_DIMULAI'; end if;
  if now() > t.selesai then raise exception 'SUDAH_DITUTUP'; end if;
  if t.perlu_voucher and not exists (select 1 from public.akses where user_id = uid and tryout_id = p_tryout)
    then raise exception 'PERLU_VOUCHER'; end if;
  select * into p from public.profiles where id = uid;
  if coalesce(trim(p.nama),'') = '' or coalesce(trim(p.provinsi),'') = '' then raise exception 'LENGKAPI_PROFIL'; end if;
  if not exists (select 1 from public.questions where tryout_id = p_tryout) then raise exception 'SOAL_BELUM_ADA'; end if;

  insert into public.attempts (tryout_id, user_id, batas)
  values (p_tryout, uid, least(now() + make_interval(mins => t.durasi_menit), t.selesai))
  on conflict (tryout_id, user_id) do nothing
  returning id into v_id;
  if v_id is null then select id into v_id from public.attempts where tryout_id = p_tryout and user_id = uid; end if;
  return v_id;
end $$;

create or replace function public.ambil_soal(p_attempt uuid)
returns json language plpgsql security definer set search_path = public as $$
declare a public.attempts;
begin
  select * into a from public.attempts where id = p_attempt and user_id = auth.uid();
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if a.selesai is null and a.batas < now() then perform public._nilai(a.id); select * into a from public.attempts where id = p_attempt; end if;
  return json_build_object(
    'attempt', json_build_object('id', a.id, 'batas', a.batas, 'selesai', a.selesai, 'jawaban', a.jawaban, 'ragu', a.ragu),
    'server_now', now(),
    'judul', (select judul from public.tryouts where id = a.tryout_id),
    'soal', case when a.selesai is not null then '[]'::json else coalesce((
      select json_agg(json_build_object('id', q.id, 'nomor', q.nomor, 'subtes', q.subtes,
                                        'soal', q.soal, 'gambar', q.gambar, 'opsi', q.opsi) order by q.nomor)
      from public.questions q where q.tryout_id = a.tryout_id), '[]'::json) end);
end $$;

-- p_ubah: {"<id soal>":"A", "<id soal lain>":null}   p_ragu: ["<id soal>", ...]
create or replace function public.simpan_jawaban(p_attempt uuid, p_ubah jsonb, p_ragu jsonb default null)
returns json language plpgsql security definer set search_path = public as $$
declare a public.attempts; v_set jsonb; v_hapus text[];
begin
  select * into a from public.attempts where id = p_attempt and user_id = auth.uid() for update;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if a.selesai is not null then raise exception 'SUDAH_SELESAI'; end if;
  if now() > a.batas + interval '15 seconds' then perform public._nilai(a.id); raise exception 'WAKTU_HABIS'; end if;

  select coalesce(jsonb_object_agg(key, upper(value #>> '{}')) filter (where jsonb_typeof(value) = 'string' and upper(value #>> '{}') in ('A','B','C','D','E')), '{}'::jsonb),
         coalesce(array_agg(key) filter (where jsonb_typeof(value) = 'null'), '{}')
    into v_set, v_hapus
  from jsonb_each(coalesce(p_ubah,'{}'::jsonb));

  update public.attempts
     set jawaban = (jawaban || v_set) - v_hapus,
         ragu = case when p_ragu is not null and jsonb_typeof(p_ragu) = 'array' then p_ragu else ragu end
   where id = p_attempt;
  return json_build_object('ok', true, 'server_now', now());
end $$;

create or replace function public.selesaikan(p_attempt uuid)
returns json language plpgsql security definer set search_path = public as $$
declare a public.attempts;
begin
  select * into a from public.attempts where id = p_attempt and user_id = auth.uid();
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  perform public._nilai(p_attempt);
  select * into a from public.attempts where id = p_attempt;
  return json_build_object('total', a.total, 'skor_twk', a.skor_twk, 'skor_tiu', a.skor_tiu, 'skor_tkp', a.skor_tkp, 'lulus', a.lulus);
end $$;

-- hasil + pembahasan (pembahasan dibuka setelah periode try out ditutup)
create or replace function public.hasil(p_attempt uuid)
returns json language plpgsql security definer set search_path = public as $$
declare a public.attempts; t public.tryouts; v_buka boolean;
begin
  select * into a from public.attempts where id = p_attempt and (user_id = auth.uid() or public.is_admin());
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if a.selesai is null and a.batas < now() then perform public._nilai(a.id); select * into a from public.attempts where id = p_attempt; end if;
  if a.selesai is null then raise exception 'BELUM_SELESAI'; end if;
  select * into t from public.tryouts where id = a.tryout_id;
  v_buka := now() >= t.selesai or public.is_admin();
  return json_build_object(
    'judul', t.judul, 'tryout_id', t.id, 'selesai_tryout', t.selesai, 'pengumuman', t.pengumuman,
    'pg', json_build_object('TWK', t.pg_twk, 'TIU', t.pg_tiu, 'TKP', t.pg_tkp),
    'skor', json_build_object('TWK', a.skor_twk, 'TIU', a.skor_tiu, 'TKP', a.skor_tkp, 'total', a.total, 'lulus', a.lulus),
    'mulai', a.mulai, 'selesai', a.selesai,
    'pembahasan_dibuka', v_buka,
    'soal', case when v_buka then (
      select json_agg(json_build_object('nomor', q.nomor, 'subtes', q.subtes, 'soal', q.soal, 'gambar', q.gambar,
               'opsi', q.opsi, 'kunci', q.kunci, 'bobot', q.bobot, 'pembahasan', q.pembahasan,
               'jawab', a.jawaban->>q.id::text) order by q.nomor)
      from public.questions q where q.tryout_id = t.id) else null end);
end $$;

create or replace function public.ranking(p_tryout uuid, p_provinsi text default null, p_limit int default 100)
returns json language plpgsql security definer set search_path = public as $$
declare t public.tryouts; uid uuid := auth.uid();
begin
  select * into t from public.tryouts where id = p_tryout;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if not public.is_admin() and (t.pengumuman is null or now() < t.pengumuman) then
    return json_build_object('dibuka', false, 'judul', t.judul, 'pengumuman', t.pengumuman);
  end if;
  perform public._nilai_kedaluwarsa(p_tryout);
  return (
    with r as (
      select a.user_id, p.nama, p.provinsi, p.instansi, a.skor_twk, a.skor_tiu, a.skor_tkp, a.total, a.lulus,
             extract(epoch from a.selesai - a.mulai)::int as durasi,
             rank() over (order by a.total desc, a.skor_tkp desc, a.skor_tiu desc, a.skor_twk desc,
                                   (a.selesai - a.mulai) asc) as rnk_nasional
      from public.attempts a join public.profiles p on p.id = a.user_id
      where a.tryout_id = p_tryout and a.total is not null
    ), f as (
      select r.*, rank() over (order by rnk_nasional) as rnk from r
      where p_provinsi is null or r.provinsi = p_provinsi
    )
    select json_build_object(
      'dibuka', true, 'judul', t.judul,
      'jumlah', (select count(*) from f),
      'jumlah_lulus', (select count(*) from f where lulus),
      'saya', (select row_to_json(s) from (select rnk, rnk_nasional, nama, provinsi, skor_twk, skor_tiu, skor_tkp, total, lulus from f where user_id = uid) s),
      'daftar', coalesce((select json_agg(row_to_json(d) order by d.rnk) from
                  (select rnk, rnk_nasional, nama, provinsi, instansi, skor_twk, skor_tiu, skor_tkp, total, lulus, durasi,
                          (user_id = uid) as saya
                   from f order by rnk limit greatest(1, least(p_limit, 1000))) d), '[]'::json)
    ));
end $$;

create or replace function public.tukar_voucher(p_kode text)
returns json language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); v public.vouchers; t public.tryouts;
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  select * into v from public.vouchers where kode = upper(trim(p_kode)) for update;
  if not found then raise exception 'VOUCHER_TIDAK_VALID'; end if;
  select * into t from public.tryouts where id = v.tryout_id;
  if exists (select 1 from public.akses where user_id = uid and tryout_id = v.tryout_id) then
    return json_build_object('tryout_id', t.id, 'judul', t.judul, 'sudah', true);
  end if;
  if v.berlaku_sampai is not null and now() > v.berlaku_sampai then raise exception 'VOUCHER_KEDALUWARSA'; end if;
  if v.kuota is not null and v.terpakai >= v.kuota then raise exception 'VOUCHER_HABIS'; end if;
  insert into public.akses (user_id, tryout_id, kode) values (uid, v.tryout_id, v.kode);
  update public.vouchers set terpakai = terpakai + 1 where kode = v.kode;
  return json_build_object('tryout_id', t.id, 'judul', t.judul, 'sudah', false);
end $$;

-- ---------- FUNGSI ADMIN ---------------------------------------------

-- p_soal: [{subtes, soal, opsi:{A..E}, kunci, bobot, pembahasan, gambar}, ...]  (urutan = nomor)
create or replace function public.admin_import_soal(p_tryout uuid, p_soal jsonb)
returns int language plpgsql security definer set search_path = public as $$
declare r jsonb; i int := 0;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if exists (select 1 from public.attempts where tryout_id = p_tryout) then
    raise exception 'SUDAH_ADA_PESERTA: soal tidak bisa diganti karena sudah ada yang mengerjakan';
  end if;
  delete from public.questions where tryout_id = p_tryout;
  for r in select * from jsonb_array_elements(p_soal) loop
    i := i + 1;
    insert into public.questions (tryout_id, nomor, subtes, soal, gambar, opsi, kunci, bobot, pembahasan)
    values (p_tryout, i, upper(r->>'subtes'), r->>'soal', nullif(r->>'gambar',''), r->'opsi',
            nullif(upper(r->>'kunci'),''), case when jsonb_typeof(r->'bobot') = 'object' then r->'bobot' end,
            nullif(r->>'pembahasan',''));
  end loop;
  return i;
end $$;

create or replace function public.admin_peserta(p_tryout uuid)
returns json language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  perform public._nilai_kedaluwarsa(p_tryout);
  return json_build_object(
    'pengguna', (select count(*) from public.profiles),
    'mulai', (select count(*) from public.attempts where tryout_id = p_tryout),
    'selesai', (select count(*) from public.attempts where tryout_id = p_tryout and selesai is not null),
    'lulus', (select count(*) from public.attempts where tryout_id = p_tryout and lulus),
    'daftar', coalesce((select json_agg(row_to_json(x) order by x.total desc nulls last) from (
      select p.nama, p.email, p.no_wa, p.provinsi, p.instansi, a.mulai, a.selesai,
             a.skor_twk, a.skor_tiu, a.skor_tkp, a.total, a.lulus
      from public.attempts a join public.profiles p on p.id = a.user_id
      where a.tryout_id = p_tryout) x), '[]'::json));
end $$;

-- ---------- HAK AKSES FUNGSI -----------------------------------------

revoke execute on function public._nilai(uuid) from public, anon, authenticated;
revoke execute on function public._nilai_kedaluwarsa(uuid) from public, anon, authenticated;
revoke execute on function public.buat_profil() from public, anon, authenticated;
