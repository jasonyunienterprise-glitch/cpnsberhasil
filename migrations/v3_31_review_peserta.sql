-- v3.31 REVIEW PESERTA + POTONGAN Rp20.000
-- Aman dijalankan ulang. Tidak mengubah akses, skor, ranking, atau harga yang sudah ada.
-- Butuh v3_2, v3_4, dan v3_9.
--   1. Peserta menilai Try Out / Mini TO yang sudah selesai, satu review per pengerjaan.
--   2. Review tampil di beranda hanya setelah disetujui admin DAN peserta mengizinkan.
--   3. Potongan Rp20.000 untuk Full Akses: sekali seumur akun, 7 hari, apa pun penilaiannya. Boleh digabung harga promo.
--   4. Pesanan dengan potongan dihitung server. Akses terbuka dan potongan terpakai setelah admin menekan Buka akses.
-- Rollback: sembunyikan review lewat Admin > Review & Feedback. Halaman tetap berjalan bila fungsi di bawah dihapus.
begin;

create table if not exists public.ulasan (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null references public.profiles(id) on delete cascade,
  attempt_id    uuid unique references public.attempts(id) on delete set null,
  nama_publik   text not null,                       -- nama yang dilihat peserta saat memberi izin
  program       text not null,
  tipe          text not null,
  judul         text not null,
  bintang       smallint not null check (bintang between 1 and 5),
  nilai_soal    smallint not null check (nilai_soal between 1 and 3),    -- 1 Kurang, 2 Cukup, 3 Baik
  nilai_bahas   smallint not null check (nilai_bahas between 1 and 3),
  nilai_web     smallint not null check (nilai_web between 1 and 3),
  komentar      text check (length(komentar) between 1 and 500),
  izin          boolean not null,
  sentimen      text not null check (sentimen in ('positif', 'netral', 'negatif')),
  status        text not null check (status in ('pending', 'approved', 'rejected', 'internal_only', 'hidden')),
  ditindak_at   timestamptz,
  catatan_admin text check (length(catatan_admin) <= 500),
  moderator     uuid,
  dimoderasi_at timestamptz,
  created_at    timestamptz not null default now(),
  constraint ulasan_tayang_perlu_izin check (status <> 'approved' or (izin and komentar is not null))
);
create index if not exists ulasan_status_idx on public.ulasan (status, created_at desc);
create index if not exists ulasan_user_idx on public.ulasan (user_id, created_at desc);

create table if not exists public.potongan_ulasan (
  user_id    uuid primary key references public.profiles(id) on delete cascade,   -- satu baris = sekali seumur akun
  ulasan_id  uuid references public.ulasan(id) on delete set null,
  nominal    int not null default 20000 check (nominal > 0),
  created_at timestamptz not null default now(),
  berakhir   timestamptz not null default now() + interval '7 days',
  dipakai_at timestamptz
);

create table if not exists public.pesanan_potongan (
  id            uuid primary key default gen_random_uuid(),
  kode          text not null unique,
  user_id       uuid not null references public.profiles(id) on delete cascade,
  produk        text not null check (produk in ('FULL_SKD', 'FULL_SKB', 'FULL_KOMBO')),
  nama_paket    text not null,
  harga         int not null,
  potongan      int not null,
  total         int not null check (total >= 0),
  status        text not null default 'menunggu' check (status in ('menunggu', 'aktif', 'batal')),
  created_at    timestamptz not null default now(),
  diproses_at   timestamptz,
  diproses_oleh uuid
);
create unique index if not exists pesanan_potongan_satu_menunggu on public.pesanan_potongan (user_id) where status = 'menunggu';
create index if not exists pesanan_potongan_waktu_idx on public.pesanan_potongan (status, created_at desc);

-- Tanpa kebijakan RLS: tabel hanya bisa disentuh lewat fungsi di bawah.
alter table public.ulasan enable row level security;
alter table public.potongan_ulasan enable row level security;
alter table public.pesanan_potongan enable row level security;
revoke all on public.ulasan, public.potongan_ulasan, public.pesanan_potongan from public, anon, authenticated;

-- ---------- pembantu ----------
-- "andi budi pratama" -> "Andi P."
create or replace function public._nama_publik(p_nama text) returns text language sql immutable as $$
  select case when n is null or n like '%@%' or n !~ '[[:alpha:]]' then 'Peserta'
    else initcap(left(split_part(n, ' ', 1), 20)) || case when position(' ' in n) > 0 then ' ' || upper(left(regexp_replace(n, '^.* ', ''), 1)) || '.' else '' end end
  from (select nullif(trim(regexp_replace(regexp_replace(coalesce(p_nama, ''), '[<>&"]', '', 'g'), '\s+', ' ', 'g')), '')) x(n)
$$;
create or replace function public._potongan_json(p_user uuid) returns json language sql stable security definer set search_path = public as $$
  select json_build_object('nominal', nominal, 'berakhir', berakhir, 'dipakai_at', dipakai_at,
    'status', case when dipakai_at is not null then 'dipakai' when berakhir <= now() then 'lewat' else 'aktif' end)
  from public.potongan_ulasan where user_id = p_user
$$;
create or replace function public._attempt_bisa_diulas(p_attempt uuid, p_user uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.attempts where id = p_attempt and user_id = p_user and status = 'selesai' and selesai is not null and coalesce(jawaban, '{}') <> '{}'::jsonb)
$$;

-- ---------- peserta ----------
create or replace function public.status_ulasan(p_attempt uuid)
returns json language sql stable security definer set search_path = public as $$
  select json_build_object('boleh', public._attempt_bisa_diulas(p_attempt, auth.uid()),
    'sudah', exists (select 1 from public.ulasan where attempt_id = p_attempt and user_id = auth.uid()),
    'nama_publik', public._nama_publik((select nama from public.profiles where id = auth.uid())),
    'potongan', public._potongan_json(auth.uid()))
$$;

create or replace function public.potongan_saya()
returns json language sql stable security definer set search_path = public as $$ select public._potongan_json(auth.uid()) $$;

create or replace function public.kirim_ulasan(p_attempt uuid, p_bintang int, p_soal int, p_bahas int, p_web int, p_komentar text, p_izin boolean)
returns json language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); v_nama text; v_id uuid; v_kom text := nullif(trim(coalesce(p_komentar, '')), ''); v_sen text; v_baru int := 0;
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  select nama into v_nama from public.profiles where id = uid for update;      -- dua kiriman bersamaan diproses berurutan
  if not found then raise exception 'BELUM_LOGIN'; end if;
  -- kiriman ulang (sinyal putus, dua ketukan) dijawab sama tanpa membuat data baru
  if exists (select 1 from public.ulasan where attempt_id = p_attempt and user_id = uid) then
    return json_build_object('sudah', true, 'potongan_baru', false, 'potongan', public._potongan_json(uid));
  end if;
  if not public._attempt_bisa_diulas(p_attempt, uid) then raise exception 'ULASAN_BELUM_SELESAI'; end if;
  if p_bintang is null or p_bintang not between 1 and 5 or p_soal is null or p_soal not between 1 and 3 or p_bahas is null or p_bahas not between 1 and 3
     or p_web is null or p_web not between 1 and 3 or p_izin is null then raise exception 'ULASAN_BELUM_LENGKAP'; end if;
  if length(v_kom) > 500 then raise exception 'ULASAN_PANJANG'; end if;
  if (select count(*) from public.ulasan where user_id = uid and created_at > now() - interval '1 day') >= 20 then raise exception 'ULASAN_TERLALU_SERING'; end if;
  v_sen := case when p_bintang <= 2 then 'negatif' when p_bintang = 3 or least(p_soal, p_bahas, p_web) = 1 then 'netral' else 'positif' end;
  insert into public.ulasan (user_id, attempt_id, nama_publik, program, tipe, judul, bintang, nilai_soal, nilai_bahas, nilai_web, komentar, izin, sentimen, status)
  select uid, a.id, public._nama_publik(v_nama), t.program, t.tipe, t.judul, p_bintang, p_soal, p_bahas, p_web, v_kom, p_izin, v_sen,
    case when p_izin and v_kom is not null and v_sen <> 'negatif' then 'pending' else 'internal_only' end
  from public.attempts a join public.tryouts t on t.id = a.tryout_id where a.id = p_attempt returning id into v_id;
  -- potongan tidak bergantung pada bintang, isi, atau izin
  insert into public.potongan_ulasan (user_id, ulasan_id) values (uid, v_id) on conflict (user_id) do nothing;
  get diagnostics v_baru = row_count;
  return json_build_object('sudah', false, 'potongan_baru', v_baru = 1, 'potongan', public._potongan_json(uid));
end $$;

-- Harga, promo, dan potongan dihitung di sini, bukan dari browser. Memesan tidak membuka akses.
create or replace function public.pesan_dengan_potongan(p_produk text)
returns json language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); h public.harga_paket; p public.potongan_ulasan; r public.pesanan_potongan; v_harga int; v_pot int;
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  perform 1 from public.profiles where id = uid for update;
  if not found then raise exception 'BELUM_LOGIN'; end if;
  if p_produk is null or p_produk not in ('FULL_SKD', 'FULL_SKB', 'FULL_KOMBO') then raise exception 'POTONGAN_BUKAN_FULL'; end if;
  select * into h from public.harga_paket where kode = p_produk and aktif;
  if not found then raise exception 'PAKET_TIDAK_ADA'; end if;
  select * into p from public.potongan_ulasan where user_id = uid;
  if not found then raise exception 'POTONGAN_TIDAK_ADA'; end if;
  if p.dipakai_at is not null then raise exception 'POTONGAN_TERPAKAI'; end if;
  if p.berakhir <= now() then raise exception 'POTONGAN_LEWAT'; end if;
  v_harga := public._harga_berlaku(h); v_pot := least(p.nominal, v_harga);
  select * into r from public.pesanan_potongan where user_id = uid and status = 'menunggu';
  if not found or r.produk <> p_produk or r.harga <> v_harga then
    update public.pesanan_potongan set status = 'batal', diproses_at = now() where user_id = uid and status = 'menunggu';
    insert into public.pesanan_potongan (kode, user_id, produk, nama_paket, harga, potongan, total)
    values ('RV-' || upper(substr(md5(gen_random_uuid()::text), 1, 7)), uid, p_produk, h.nama, v_harga, v_pot, v_harga - v_pot) returning * into r;
  end if;
  return json_build_object('kode', r.kode, 'harga', r.harga, 'potongan', r.potongan, 'total', r.total, 'berakhir', p.berakhir);
end $$;

-- ---------- publik ----------
create or replace function public.ulasan_publik(p_program text default null, p_lewati int default 0)
returns json language sql stable security definer set search_path = public as $$
  with u as (select * from public.ulasan where status = 'approved' and izin and komentar is not null and (p_program is null or program = p_program))
  select json_build_object('total', (select count(*) from u), 'daftar', coalesce((select json_agg(json_build_object('nama', x.nama_publik, 'program', x.program, 'tipe', x.tipe,
      'bintang', x.bintang, 'komentar', x.komentar, 'terverifikasi', x.attempt_id is not null) order by x.dimoderasi_at desc, x.id)
    from (select * from u order by dimoderasi_at desc, id limit 6 offset greatest(coalesce(p_lewati, 0), 0)) x), '[]'::json))
$$;

-- ---------- admin ----------
create or replace function public.admin_ulasan(p jsonb default '{}', p_lewati int default 0)
returns json language plpgsql stable security definer set search_path = public as $$
declare v_hari int := nullif(p->>'hari', '')::int;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return (with f as (select u.* from public.ulasan u
      where (coalesce(p->>'program', '') = '' or u.program = p->>'program') and (coalesce(p->>'tipe', '') = '' or u.tipe = p->>'tipe')
        and (v_hari is null or u.created_at > now() - make_interval(days => v_hari))),
    s as (select * from f where (coalesce(p->>'status', '') = '' or status = p->>'status') and (coalesce(p->>'bintang', '') = '' or bintang = (p->>'bintang')::int))
    select json_build_object(
      'jumlah', (select count(*) from f), 'rata', (select round(avg(bintang), 1) from f),
      'bintang', (select json_object_agg(b, (select count(*) from f where bintang = b)) from generate_series(1, 5) b),
      'status', (select json_object_agg(x, (select count(*) from f where status = x)) from unnest(array['pending', 'approved', 'rejected', 'internal_only', 'hidden']) x),
      'aspek', (select json_build_object('soal', json_build_array(count(*) filter (where nilai_soal = 1), count(*) filter (where nilai_soal = 2), count(*) filter (where nilai_soal = 3)),
        'bahas', json_build_array(count(*) filter (where nilai_bahas = 1), count(*) filter (where nilai_bahas = 2), count(*) filter (where nilai_bahas = 3)),
        'web', json_build_array(count(*) filter (where nilai_web = 1), count(*) filter (where nilai_web = 2), count(*) filter (where nilai_web = 3))) from f),
      'total', (select count(*) from s),
      'daftar', coalesce((select json_agg(to_jsonb(x) - 'user_id' - 'attempt_id' - 'moderator' || jsonb_build_object('terverifikasi', x.attempt_id is not null,
          'nama', pr.nama, 'email', pr.email, 'moderator_nama', (select nama from public.profiles where id = x.moderator)) order by (x.status = 'pending') desc, x.created_at desc, x.id)
        from (select * from s order by (status = 'pending') desc, created_at desc, id limit 20 offset greatest(coalesce(p_lewati, 0), 0)) x
        join public.profiles pr on pr.id = x.user_id), '[]'::json)));
end $$;

create or replace function public.admin_ubah_ulasan(p_id uuid, p_aksi text, p_catatan text default null)
returns void language plpgsql security definer set search_path = public as $$
declare u public.ulasan; v_cat text := nullif(trim(coalesce(p_catatan, '')), '');
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  select * into u from public.ulasan where id = p_id for update;
  if not found then raise exception 'ULASAN_TIDAK_ADA'; end if;
  if p_aksi in ('approved', 'rejected', 'internal_only', 'hidden') then
    if p_aksi = 'approved' and not u.izin then raise exception 'ULASAN_TANPA_IZIN'; end if;
    if p_aksi = 'approved' and u.komentar is null then raise exception 'ULASAN_TANPA_KOMENTAR'; end if;
    if p_aksi = 'hidden' and u.status <> 'approved' then raise exception 'TIDAK_VALID'; end if;
    update public.ulasan set status = p_aksi, moderator = auth.uid(), dimoderasi_at = now() where id = p_id;
  elsif p_aksi = 'tindak' then update public.ulasan set ditindak_at = coalesce(ditindak_at, now()) where id = p_id;
  elsif p_aksi = 'catatan' then
    if length(v_cat) > 500 then raise exception 'ULASAN_PANJANG'; end if;
    update public.ulasan set catatan_admin = v_cat where id = p_id;
  else raise exception 'TIDAK_VALID'; end if;
  perform public._catat('ubah_ulasan', 'ulasan:' || p_id, jsonb_build_object('aksi', p_aksi, 'dari', u.status, 'nama', u.nama_publik, 'judul', u.judul), null);
end $$;

create or replace function public.admin_pesanan_potongan(p_cari text default null)
returns json language plpgsql stable security definer set search_path = public as $$
declare q text := lower(trim(coalesce(p_cari, '')));
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return coalesce((select json_agg(x order by x.urut, x.created_at desc) from (
    select o.id, o.kode, o.nama_paket, o.harga, o.potongan, o.total, o.status, o.created_at, o.diproses_at, p.nama, p.email, p.no_wa, case when o.status = 'menunggu' then 0 else 1 end as urut
    from public.pesanan_potongan o join public.profiles p on p.id = o.user_id
    where case when q = '' then o.status <> 'batal' else position(q in lower(concat_ws(' ', o.kode, p.nama, p.email, p.no_wa))) > 0 end
    order by urut, o.created_at desc limit 100) x), '[]'::json);
end $$;

-- Pesanan yang dibuat sebelum potongan berakhir tetap dihormati walau dibayar setelahnya.
create or replace function public.admin_proses_pesanan_potongan(p_id uuid, p_aksi text)
returns json language plpgsql security definer set search_path = public as $$
declare o public.pesanan_potongan; v_user uuid; pr text; n int := 0; v_akhir timestamptz := now() + interval '365 days';
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if p_aksi is null or p_aksi not in ('aktifkan', 'batal') then raise exception 'TIDAK_VALID'; end if;
  select user_id into v_user from public.pesanan_potongan where id = p_id;
  perform 1 from public.profiles where id = v_user for update;      -- urutan kunci sama dengan saat memesan
  select * into o from public.pesanan_potongan where id = p_id for update;
  if not found or o.status <> 'menunggu' then raise exception 'PESANAN_SUDAH_DIPROSES'; end if;
  if p_aksi = 'aktifkan' then
    update public.potongan_ulasan set dipakai_at = now() where user_id = o.user_id and dipakai_at is null;
    if not found then raise exception 'POTONGAN_TERPAKAI'; end if;
    foreach pr in array case o.produk when 'FULL_SKD' then array['SKD'] when 'FULL_SKB' then array['SKB'] else array['SKD', 'SKB'] end loop
      continue when exists (select 1 from public.entitlements e where e.user_id = o.user_id and e.program = pr and e.status = 'aktif' and e.mulai <= now() and (e.berakhir is null or e.berakhir >= v_akhir));
      insert into public.entitlements (user_id, program, sumber, berakhir, dibuat_oleh, catatan) values (o.user_id, pr, 'admin', v_akhir, auth.uid(), o.nama_paket || ' (' || o.kode || ')');
      n := n + 1;
    end loop;
    if n = 0 then raise exception 'POTONGAN_SUDAH_PUNYA'; end if;      -- semua perubahan di atas ikut batal
  end if;
  update public.pesanan_potongan set status = case p_aksi when 'aktifkan' then 'aktif' else 'batal' end, diproses_at = now(), diproses_oleh = auth.uid() where id = o.id;
  perform public._catat(case p_aksi when 'aktifkan' then 'aktifkan_potongan' else 'batal_potongan' end, 'pesanan:' || o.kode,
    jsonb_build_object('paket', o.nama_paket, 'total', o.total, 'potongan', o.potongan, 'email', (select email from public.profiles where id = o.user_id)), null);
  return json_build_object('dibuka', n, 'berakhir', v_akhir);
end $$;

revoke all on function public._nama_publik(text), public._potongan_json(uuid), public._attempt_bisa_diulas(uuid, uuid) from public, anon, authenticated;
revoke all on function public.ulasan_publik(text, int) from public;
revoke all on function public.status_ulasan(uuid), public.potongan_saya(), public.kirim_ulasan(uuid, int, int, int, int, text, boolean), public.pesan_dengan_potongan(text),
  public.admin_ulasan(jsonb, int), public.admin_ubah_ulasan(uuid, text, text), public.admin_pesanan_potongan(text), public.admin_proses_pesanan_potongan(uuid, text) from public, anon;
grant execute on function public.ulasan_publik(text, int) to anon, authenticated;
grant execute on function public.status_ulasan(uuid), public.potongan_saya(), public.kirim_ulasan(uuid, int, int, int, int, text, boolean), public.pesan_dengan_potongan(text),
  public.admin_ulasan(jsonb, int), public.admin_ubah_ulasan(uuid, text, text), public.admin_pesanan_potongan(text), public.admin_proses_pesanan_potongan(uuid, text) to authenticated;

commit;
notify pgrst, 'reload schema';
select 'Review peserta siap dipakai' as hasil;
