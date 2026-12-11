-- =====================================================================
--  CPNS BERHASIL — Database Try Out SKD & SKB            (versi 2)
--  Jalankan di Supabase: SQL Editor > New query > tempel semua > Run
--  AMAN dijalankan ulang: data peserta, soal, dan hasil TIDAK terhapus.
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
  pengumuman    timestamptz,
  durasi_menit  int not null default 100,
  perlu_voucher boolean not null default false,
  aktif         boolean not null default true,
  pg_twk        int not null default 65,
  pg_tiu        int not null default 80,
  pg_tkp        int not null default 166,
  created_at    timestamptz not null default now()
);

create table if not exists public.questions (
  id          uuid primary key default gen_random_uuid(),
  tryout_id   uuid not null references public.tryouts(id) on delete cascade,
  nomor       int  not null,
  subtes      text not null,
  soal        text not null,
  gambar      text,
  opsi        jsonb not null,
  kunci       text,
  bobot       jsonb,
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
  kuota           int,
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

create table if not exists public.audit_log (
  id       bigint generated always as identity primary key,
  pelaku   uuid,
  pelaku_email text,
  aksi     text not null,
  entitas  text,
  data     jsonb,
  alasan   text,
  waktu    timestamptz not null default now()
);

-- ---------- KOLOM BARU (versi 2) -------------------------------------

alter table public.profiles add column if not exists nama_samaran  text;
alter table public.profiles add column if not exists tampil_publik boolean not null default true;

alter table public.tryouts add column if not exists jenis       text not null default 'SKD';  -- 'SKD' / 'SKB'
alter table public.tryouts add column if not exists instruksi   text;
alter table public.tryouts add column if not exists nilai_benar int  not null default 5;      -- soal biasa: nilai jika benar
alter table public.tryouts add column if not exists nilai_salah int  not null default 0;      -- nilai jika salah (boleh minus)
alter table public.tryouts add column if not exists pg_rinci    jsonb;                         -- {"TWK":65,"TIU":80,"TKP":166}
alter table public.tryouts add column if not exists pg_total    int;                           -- nilai minimal total
alter table public.tryouts add column if not exists acak_soal   boolean not null default false;
alter table public.tryouts add column if not exists acak_opsi   boolean not null default false;
alter table public.tryouts add column if not exists pembahasan  text not null default 'setelah_tutup'; -- / 'langsung'

alter table public.attempts add column if not exists skor_rinci  jsonb;
alter table public.attempts add column if not exists benar       int;
alter table public.attempts add column if not exists salah       int;
alter table public.attempts add column if not exists kosong      int;
alter table public.attempts add column if not exists urutan      jsonb;   -- ["<id soal>", ...]
alter table public.attempts add column if not exists urutan_opsi jsonb;   -- {"<id soal>":["C","A",...]}

alter table public.questions drop constraint if exists questions_subtes_check;
alter table public.questions drop constraint if exists questions_subtes_len;
alter table public.questions add constraint questions_subtes_len check (char_length(subtes) between 1 and 40);

-- passing grade SKD lama dipindah ke format baru
update public.tryouts set pg_rinci = jsonb_build_object('TWK', pg_twk, 'TIU', pg_tiu, 'TKP', pg_tkp)
 where pg_rinci is null and jenis = 'SKD';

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
alter table public.audit_log enable row level security;

drop policy if exists p_profiles_sel on public.profiles;
create policy p_profiles_sel on public.profiles for select using (id = auth.uid() or public.is_admin());
drop policy if exists p_profiles_upd on public.profiles;
create policy p_profiles_upd on public.profiles for update using (id = auth.uid()) with check (id = auth.uid());
revoke update on public.profiles from anon, authenticated;
grant update (nama, no_wa, provinsi, instansi, nama_samaran, tampil_publik) on public.profiles to authenticated;

drop policy if exists p_tryouts_sel on public.tryouts;
create policy p_tryouts_sel on public.tryouts for select using (aktif or public.is_admin());
drop policy if exists p_tryouts_adm on public.tryouts;
create policy p_tryouts_adm on public.tryouts for all using (public.is_admin()) with check (public.is_admin());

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

drop policy if exists p_audit_sel on public.audit_log;
create policy p_audit_sel on public.audit_log for select using (public.is_admin());

create or replace function public._catat(p_aksi text, p_entitas text, p_data jsonb, p_alasan text)
returns void language sql security definer set search_path = public as $$
  insert into public.audit_log (pelaku, pelaku_email, aksi, entitas, data, alasan)
  values (auth.uid(), (select email from public.profiles where id = auth.uid()), p_aksi, p_entitas, p_data, p_alasan);
$$;

-- ---------- PENILAIAN ------------------------------------------------
-- Soal berbobot (bobot per opsi, mis. TKP): nilai = bobot opsi yang dipilih.
-- Soal biasa: benar = nilai_benar, salah = nilai_salah, kosong = 0.
-- Lulus: semua subtes di pg_rinci terpenuhi DAN total >= pg_total (yang diisi saja).

create or replace function public._nilai(p_attempt uuid)
returns void language plpgsql security definer set search_path = public as $$
declare a public.attempts; t public.tryouts; v_rinci jsonb; v_total int; v_b int; v_s int; v_k int; v_lulus boolean;
begin
  select * into a from public.attempts where id = p_attempt for update;
  if a.selesai is not null then return; end if;
  select * into t from public.tryouts where id = a.tryout_id;

  with n as (
    select q.subtes,
           upper(a.jawaban->>q.id::text) as j, q.kunci, q.bobot,
           case
             when q.bobot is not null then coalesce((q.bobot->>upper(a.jawaban->>q.id::text))::int, 0)
             when a.jawaban->>q.id::text is null then 0
             when upper(a.jawaban->>q.id::text) = q.kunci then t.nilai_benar
             else t.nilai_salah end as poin
    from public.questions q where q.tryout_id = a.tryout_id
  )
  select (select coalesce(jsonb_object_agg(subtes, s), '{}'::jsonb) from (select subtes, sum(poin)::int s from n group by subtes) x),
         coalesce(sum(poin), 0)::int,
         count(*) filter (where bobot is null and j = kunci),
         count(*) filter (where bobot is null and j is not null and j <> coalesce(kunci, '')),
         count(*) filter (where j is null)
    into v_rinci, v_total, v_b, v_s, v_k
  from n;

  if t.pg_rinci is null and t.pg_total is null then
    v_lulus := null;
  else
    v_lulus := (t.pg_total is null or v_total >= t.pg_total)
      and not exists (select 1 from jsonb_each_text(coalesce(t.pg_rinci, '{}'::jsonb)) e(k, v)
                      where coalesce((v_rinci->>e.k)::int, 0) < e.v::int);
  end if;

  update public.attempts set
    selesai    = least(now(), batas),
    skor_rinci = v_rinci,
    skor_twk   = (v_rinci->>'TWK')::int,
    skor_tiu   = (v_rinci->>'TIU')::int,
    skor_tkp   = (v_rinci->>'TKP')::int,
    total      = v_total,
    benar = v_b, salah = v_s, kosong = v_k,
    lulus      = v_lulus
  where id = p_attempt;
end $$;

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

-- nilai maksimal per subtes
create or replace function public._maks(p_tryout uuid)
returns json language sql stable security definer set search_path = public as $$
  select coalesce(json_object_agg(subtes, m), '{}'::json) from (
    select q.subtes, sum(case when q.bobot is not null
             then (select max(v::int) from jsonb_each_text(q.bobot) e(k, v))
             else (select nilai_benar from public.tryouts where id = p_tryout) end)::int as m
    from public.questions q where q.tryout_id = p_tryout group by q.subtes) x
$$;

-- ---------- FUNGSI PUBLIK & PESERTA ----------------------------------

-- daftar try out untuk beranda (tanpa login)
create or replace function public.tryout_publik()
returns json language sql stable security definer set search_path = public as $$
  select coalesce(json_agg(x order by x.mulai), '[]'::json) from (
    select t.id, t.judul, t.deskripsi, t.jenis, t.mulai, t.selesai, t.pengumuman, t.durasi_menit, t.perlu_voucher,
           (select count(*) from public.questions q where q.tryout_id = t.id) as jumlah_soal
    from public.tryouts t where t.aktif and t.selesai > now() - interval '30 days') x
$$;

create or replace function public.daftar_tryout()
returns json language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  perform public._nilai(a.id) from public.attempts a
    where a.user_id = uid and a.selesai is null and a.batas < now();
  return coalesce((
    select json_agg(x order by x.mulai desc) from (
      select t.id, t.judul, t.deskripsi, t.jenis, t.mulai, t.selesai, t.pengumuman, t.durasi_menit,
             t.perlu_voucher, t.pembahasan, t.instruksi,
             (select count(*) from public.questions q where q.tryout_id = t.id) as jumlah_soal,
             (not t.perlu_voucher or exists (select 1 from public.akses k where k.user_id = uid and k.tryout_id = t.id)) as punya_akses,
             a.id as attempt_id, a.batas as attempt_batas, a.selesai as attempt_selesai, a.total, a.skor_rinci, a.lulus
      from public.tryouts t
      left join public.attempts a on a.tryout_id = t.id and a.user_id = uid
      where t.aktif or a.id is not null
    ) x), '[]'::json);
end $$;

create or replace function public.mulai_tryout(p_tryout uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); t public.tryouts; p public.profiles; v_id uuid; v_urut jsonb; v_opsi jsonb;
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

  -- urutan soal: acak di dalam tiap subtes (urutan subtes tetap), atau sesuai nomor
  select jsonb_agg(id order by sub_urut, case when t.acak_soal then random() else nomor end) into v_urut
  from (select q.id, q.nomor, min(q.nomor) over (partition by q.subtes) as sub_urut
        from public.questions q where q.tryout_id = p_tryout) s;

  if t.acak_opsi then
    select jsonb_object_agg(q.id, (select jsonb_agg(k order by random()) from jsonb_object_keys(q.opsi) k))
      into v_opsi from public.questions q where q.tryout_id = p_tryout;
  end if;

  insert into public.attempts (tryout_id, user_id, batas, urutan, urutan_opsi)
  values (p_tryout, uid, least(now() + make_interval(mins => t.durasi_menit), t.selesai), v_urut, v_opsi)
  on conflict (tryout_id, user_id) do nothing
  returning id into v_id;
  if v_id is null then select id into v_id from public.attempts where tryout_id = p_tryout and user_id = uid; end if;
  return v_id;
end $$;

create or replace function public.ambil_soal(p_attempt uuid)
returns json language plpgsql security definer set search_path = public as $$
declare a public.attempts; t public.tryouts;
begin
  select * into a from public.attempts where id = p_attempt and user_id = auth.uid();
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if a.selesai is null and a.batas < now() then perform public._nilai(a.id); select * into a from public.attempts where id = p_attempt; end if;
  select * into t from public.tryouts where id = a.tryout_id;
  return json_build_object(
    'attempt', json_build_object('id', a.id, 'batas', a.batas, 'selesai', a.selesai, 'jawaban', a.jawaban, 'ragu', a.ragu),
    'server_now', now(),
    'judul', t.judul, 'jenis', t.jenis, 'instruksi', t.instruksi,
    'soal', case when a.selesai is not null then '[]'::json else coalesce((
      select json_agg(json_build_object('id', q.id, 'subtes', q.subtes, 'soal', q.soal, 'gambar', q.gambar,
               'opsi', q.opsi, 'urutan_opsi', a.urutan_opsi->q.id::text)
             order by coalesce(u.ord, 100000 + q.nomor))
      from public.questions q
      left join lateral (select ord from jsonb_array_elements_text(coalesce(a.urutan, '[]'::jsonb)) with ordinality e(qid, ord)
                         where e.qid = q.id::text) u on true
      where q.tryout_id = a.tryout_id), '[]'::json) end);
end $$;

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
  perform public._nilai(p_attempt);   -- idempoten: dinilai sekali saja
  select * into a from public.attempts where id = p_attempt;
  return json_build_object('total', a.total, 'rinci', a.skor_rinci, 'lulus', a.lulus);
end $$;

create or replace function public.hasil(p_attempt uuid)
returns json language plpgsql security definer set search_path = public as $$
declare a public.attempts; t public.tryouts; v_buka boolean;
begin
  select * into a from public.attempts where id = p_attempt and (user_id = auth.uid() or public.is_admin());
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if a.selesai is null and a.batas < now() then perform public._nilai(a.id); select * into a from public.attempts where id = p_attempt; end if;
  if a.selesai is null then raise exception 'BELUM_SELESAI'; end if;
  select * into t from public.tryouts where id = a.tryout_id;
  v_buka := t.pembahasan = 'langsung' or now() >= t.selesai or public.is_admin();
  return json_build_object(
    'judul', t.judul, 'tryout_id', t.id, 'jenis', t.jenis, 'selesai_tryout', t.selesai, 'pengumuman', t.pengumuman,
    'pg_rinci', t.pg_rinci, 'pg_total', t.pg_total, 'maks', public._maks(t.id),
    'nilai_benar', t.nilai_benar, 'nilai_salah', t.nilai_salah,
    'skor', json_build_object('rinci', a.skor_rinci, 'total', a.total, 'lulus', a.lulus,
                              'benar', a.benar, 'salah', a.salah, 'kosong', a.kosong),
    'mulai', a.mulai, 'selesai', a.selesai,
    'pembahasan_dibuka', v_buka,
    'soal', case when v_buka then (
      select json_agg(json_build_object('subtes', q.subtes, 'soal', q.soal, 'gambar', q.gambar,
               'opsi', q.opsi, 'urutan_opsi', a.urutan_opsi->q.id::text,
               'kunci', q.kunci, 'bobot', q.bobot, 'pembahasan', q.pembahasan,
               'jawab', a.jawaban->>q.id::text) order by coalesce(u.ord, 100000 + q.nomor))
      from public.questions q
      left join lateral (select ord from jsonb_array_elements_text(coalesce(a.urutan, '[]'::jsonb)) with ordinality e(qid, ord)
                         where e.qid = q.id::text) u on true
      where q.tryout_id = t.id) else null end);
end $$;

-- Ranking per paket. Urutan: skor tertinggi, lalu waktu tercepat. Peringkat sama bila skor & waktu sama (1,2,2,4).
-- Persentil = persentase peserta dengan skor di bawah peserta tersebut.
drop function if exists public.ranking(uuid, text, int);
create or replace function public.ranking(p_tryout uuid, p_provinsi text default null, p_cari text default null,
                                          p_offset int default 0, p_limit int default 50)
returns json language plpgsql security definer set search_path = public as $$
declare t public.tryouts; uid uuid := auth.uid();
begin
  select * into t from public.tryouts where id = p_tryout;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if not public.is_admin() and (t.pengumuman is null or now() < t.pengumuman) then
    return json_build_object('dibuka', false, 'judul', t.judul, 'jenis', t.jenis, 'pengumuman', t.pengumuman);
  end if;
  perform public._nilai_kedaluwarsa(p_tryout);
  return (
    with r as (
      select a.user_id,
             case when p.tampil_publik then coalesce(nullif(trim(p.nama_samaran), ''), p.nama, 'Peserta') else 'Peserta anonim' end as nama,
             case when p.tampil_publik then p.provinsi end as provinsi_tampil, p.provinsi,
             a.skor_rinci, a.total, a.lulus,
             greatest(0, extract(epoch from a.selesai - a.mulai))::int as durasi
      from public.attempts a join public.profiles p on p.id = a.user_id
      where a.tryout_id = p_tryout and a.total is not null
        and (p_provinsi is null or p.provinsi = p_provinsi)
    ), k as (
      select r.*,
             rank() over (order by total desc, durasi asc) as rnk,
             round(100.0 * (rank() over (order by total asc) - 1) / greatest(count(*) over (), 1))::int as persentil
      from r
    ), c as (
      select * from k where p_cari is null or trim(p_cari) = '' or nama ilike '%' || trim(p_cari) || '%'
    )
    select json_build_object(
      'dibuka', true, 'judul', t.judul, 'jenis', t.jenis,
      'jumlah', (select count(*) from k),
      'jumlah_lulus', (select count(*) from k where lulus),
      'jumlah_hasil', (select count(*) from c),
      'saya', (select json_build_object('rnk', rnk, 'persentil', persentil, 'nama', nama, 'total', total,
                                        'rinci', skor_rinci, 'lulus', lulus, 'durasi', durasi) from k where user_id = uid),
      'daftar', coalesce((select json_agg(json_build_object('rnk', rnk, 'nama', nama, 'provinsi', provinsi_tampil,
                     'rinci', skor_rinci, 'total', total, 'lulus', lulus, 'durasi', durasi, 'persentil', persentil,
                     'saya', user_id = uid) order by rnk, nama)
                  from (select * from c order by rnk, nama offset greatest(p_offset, 0) limit greatest(1, least(p_limit, 200))) d), '[]'::json)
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

create or replace function public.admin_import_soal(p_tryout uuid, p_soal jsonb)
returns int language plpgsql security definer set search_path = public as $$
declare r jsonb; i int := 0;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if exists (select 1 from public.attempts where tryout_id = p_tryout) then
    raise exception 'SUDAH_ADA_PESERTA';
  end if;
  delete from public.questions where tryout_id = p_tryout;
  for r in select * from jsonb_array_elements(p_soal) loop
    i := i + 1;
    insert into public.questions (tryout_id, nomor, subtes, soal, gambar, opsi, kunci, bobot, pembahasan)
    values (p_tryout, i, upper(trim(r->>'subtes')), r->>'soal', nullif(r->>'gambar',''), r->'opsi',
            nullif(upper(r->>'kunci'),''), case when jsonb_typeof(r->'bobot') = 'object' then r->'bobot' end,
            nullif(r->>'pembahasan',''));
  end loop;
  perform public._catat('import_soal', 'tryout:' || p_tryout, jsonb_build_object('jumlah', i), null);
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
      select a.id as attempt_id, p.nama, p.nama_samaran, p.email, p.no_wa, p.provinsi, p.instansi, a.mulai, a.selesai,
             a.skor_rinci, a.total, a.lulus, a.benar, a.salah, a.kosong
      from public.attempts a join public.profiles p on p.id = a.user_id
      where a.tryout_id = p_tryout) x), '[]'::json));
end $$;

-- hapus hasil (mis. hasil uji coba admin); peserta bisa mengerjakan ulang
create or replace function public.admin_hapus_hasil(p_attempt uuid, p_alasan text)
returns void language plpgsql security definer set search_path = public as $$
declare v jsonb;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if coalesce(trim(p_alasan), '') = '' then raise exception 'ALASAN_WAJIB'; end if;
  select to_jsonb(x) into v from (
    select a.id, a.tryout_id, t.judul, a.user_id, p.email, p.nama, a.mulai, a.selesai, a.total, a.skor_rinci
    from public.attempts a join public.profiles p on p.id = a.user_id join public.tryouts t on t.id = a.tryout_id
    where a.id = p_attempt) x;
  if v is null then raise exception 'TIDAK_DITEMUKAN'; end if;
  delete from public.attempts where id = p_attempt;
  perform public._catat('hapus_hasil', 'attempt:' || p_attempt, v, p_alasan);
end $$;

create or replace function public.admin_pengguna(p_cari text default null)
returns json language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return coalesce((select json_agg(row_to_json(x) order by x.created_at desc) from (
    select id, email, nama, nama_samaran, provinsi, no_wa, is_admin, created_at,
           (select count(*) from public.attempts a where a.user_id = p.id) as jumlah_to
    from public.profiles p
    where p_cari is null or trim(p_cari) = '' or email ilike '%' || p_cari || '%' or nama ilike '%' || p_cari || '%'
    order by created_at desc limit 200) x), '[]'::json);
end $$;

create or replace function public.admin_set_admin(p_user uuid, p_admin boolean, p_alasan text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if p_user = auth.uid() and not p_admin then raise exception 'TIDAK_BISA_DIRI_SENDIRI'; end if;
  update public.profiles set is_admin = p_admin where id = p_user;
  perform public._catat(case when p_admin then 'jadikan_admin' else 'cabut_admin' end, 'user:' || p_user,
                        jsonb_build_object('email', (select email from public.profiles where id = p_user)), p_alasan);
end $$;

-- ---------- HAK AKSES FUNGSI -----------------------------------------

revoke execute on function public._nilai(uuid) from public, anon, authenticated;
revoke execute on function public._nilai_kedaluwarsa(uuid) from public, anon, authenticated;
revoke execute on function public._catat(text, text, jsonb, text) from public, anon, authenticated;
revoke execute on function public.buat_profil() from public, anon, authenticated;
grant execute on function public.tryout_publik() to anon, authenticated;

-- ---------- FOLLOW UP WHATSAPP (versi 3) -----------------------------
-- Admin mencatat siapa yang sudah dihubungi lewat WA, statusnya, catatan,
-- riwayat pesan, dan template pesan bersama untuk semua admin.

create table if not exists public.followup_wa (
  user_id   uuid primary key references public.profiles(id) on delete cascade,
  status    text not null default 'baru',      -- baru / dihubungi / dibalas / tidak_aktif
  catatan   text,
  jumlah    int  not null default 0,           -- berapa kali pesan dikirim
  terakhir  timestamptz,                        -- waktu pesan terakhir dikirim
  oleh      text,                               -- email admin terakhir
  diubah    timestamptz not null default now()
);

create table if not exists public.followup_riwayat (
  id        bigint generated always as identity primary key,
  user_id   uuid not null references public.profiles(id) on delete cascade,
  jenis     text not null,                      -- kirim / status / catatan
  template  text,                               -- nama template (untuk kirim)
  isi       text,                               -- isi pesan / status baru / catatan baru
  oleh      text,
  waktu     timestamptz not null default now()
);
create index if not exists followup_riwayat_user_idx on public.followup_riwayat (user_id, waktu desc);

create table if not exists public.followup_template (
  id        uuid primary key default gen_random_uuid(),
  nama      text not null,
  isi       text not null,
  link_tipe text not null default 'dashboard',  -- dashboard / tryout / peserta / ranking / beranda / lain
  link_url  text,                               -- dipakai bila link_tipe = 'lain'
  urutan    int  not null default 0,
  oleh      text,
  diubah    timestamptz not null default now()
);

alter table public.followup_wa       enable row level security;
alter table public.followup_riwayat  enable row level security;
alter table public.followup_template enable row level security;
drop policy if exists p_followup_adm on public.followup_wa;
create policy p_followup_adm on public.followup_wa for all using (public.is_admin()) with check (public.is_admin());
drop policy if exists p_fu_riwayat_sel on public.followup_riwayat;
create policy p_fu_riwayat_sel on public.followup_riwayat for select using (public.is_admin());
drop policy if exists p_fu_template_adm on public.followup_template;
create policy p_fu_template_adm on public.followup_template for all using (public.is_admin()) with check (public.is_admin());

-- template bawaan (hanya diisi bila tabel template masih kosong)
insert into public.followup_template (nama, isi, link_tipe, urutan)
select * from (values
  ('Sambutan pendaftar baru', E'Halo kak {panggilan} 👋\n\nTerima kasih sudah daftar di *CPNS Berhasil*! Akunmu sudah aktif dan bisa langsung latihan tryout SKD & SKB.\n\nMulai di sini: {link}\nGabung grup info & diskusi: {grup}\n\nSemangat persiapannya ya! 💪', 'dashboard', 1),
  ('Ajak ikut tryout', E'Halo kak {panggilan} 👋\n\nTryout *{tryout}* sudah dibuka di CPNS Berhasil. Yuk kerjakan untuk mengukur kesiapanmu dan lihat posisimu di ranking.\n\nLangsung kerjakan: {link}\n\nSemangat! 🔥', 'tryout', 2),
  ('Pengingat tryout belum selesai', E'Halo kak {panggilan}, tryout *{tryout}* kamu belum selesai nih. Jangan lupa diselesaikan sebelum periodenya ditutup ya.\n\nLanjutkan di: {link}', 'peserta', 3),
  ('Setelah selesai tryout', E'Halo kak {panggilan} 🎉\n\nTerima kasih sudah mengerjakan *{tryout}*. Skormu: *{skor}*.\n\nCek pembahasan di: {link}\nInfo tryout berikutnya ada di grup: {grup}', 'peserta', 4)
) v(nama, isi, link_tipe, urutan)
where not exists (select 1 from public.followup_template);

-- daftar pendaftar + status tryout (opsional per paket) + status follow up
create or replace function public.admin_followup(p_tryout uuid default null)
returns json language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if p_tryout is not null then perform public._nilai_kedaluwarsa(p_tryout); end if;
  return coalesce((select json_agg(row_to_json(x) order by x.created_at desc) from (
    select p.id, p.nama, p.email, p.no_wa, p.provinsi, p.instansi, p.created_at,
           (select count(*) from public.attempts a where a.user_id = p.id) as jumlah_to,
           (select count(*) from public.attempts a where a.user_id = p.id and a.selesai is not null) as selesai_to,
           a.id as attempt_id, a.mulai as to_mulai, a.selesai as to_selesai, a.total as to_total, a.lulus as to_lulus,
           coalesce(f.status, 'baru') as fu_status, f.catatan as fu_catatan, coalesce(f.jumlah, 0) as fu_jumlah,
           f.terakhir as fu_terakhir, f.oleh as fu_oleh,
           (select r.template from public.followup_riwayat r
             where r.user_id = p.id and r.jenis = 'kirim' order by r.waktu desc limit 1) as fu_template
    from public.profiles p
    left join public.attempts a on a.user_id = p.id and a.tryout_id = p_tryout
    left join public.followup_wa f on f.user_id = p.id
    where not p.is_admin) x), '[]'::json);
end $$;

-- ubah status / catatan; p_kirim = true menambah hitungan pesan terkirim. Semua tercatat di riwayat.
drop function if exists public.admin_followup_tandai(uuid, text, text, boolean);
create or replace function public.admin_followup_tandai(p_user uuid, p_status text default null,
                                                        p_catatan text default null, p_kirim boolean default false,
                                                        p_template text default null, p_pesan text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_oleh text := (select email from public.profiles where id = auth.uid()); v_lama public.followup_wa;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if p_status is not null and p_status not in ('baru', 'dihubungi', 'dibalas', 'tidak_aktif') then
    raise exception 'Status tidak dikenal';
  end if;
  select * into v_lama from public.followup_wa where user_id = p_user;
  insert into public.followup_wa as f (user_id, status, catatan, jumlah, terakhir, oleh, diubah)
  values (p_user, coalesce(p_status, case when p_kirim then 'dihubungi' else 'baru' end), p_catatan,
          case when p_kirim then 1 else 0 end, case when p_kirim then now() end, v_oleh, now())
  on conflict (user_id) do update set
    status   = coalesce(p_status, case when p_kirim and f.status = 'baru' then 'dihubungi' else f.status end),
    catatan  = coalesce(p_catatan, f.catatan),
    jumlah   = f.jumlah + case when p_kirim then 1 else 0 end,
    terakhir = case when p_kirim then now() else f.terakhir end,
    oleh     = v_oleh,
    diubah   = now();
  if p_kirim then
    insert into public.followup_riwayat (user_id, jenis, template, isi, oleh) values (p_user, 'kirim', p_template, p_pesan, v_oleh);
  end if;
  if p_status is not null and p_status is distinct from coalesce(v_lama.status, 'baru') then
    insert into public.followup_riwayat (user_id, jenis, isi, oleh) values (p_user, 'status', p_status, v_oleh);
  end if;
  if p_catatan is not null and p_catatan is distinct from coalesce(v_lama.catatan, '') then
    insert into public.followup_riwayat (user_id, jenis, isi, oleh) values (p_user, 'catatan', p_catatan, v_oleh);
  end if;
end $$;
