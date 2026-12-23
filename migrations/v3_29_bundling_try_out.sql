-- v3.29 BUNDLING TRY OUT
-- Aman dijalankan ulang. Tidak mengubah akses yang sudah ada, skor, ranking, atau harga paket lain.
-- Butuh v3_24 dan v3_27.
--   1. Paket bundling: 'racik' (peserta memilih sendiri) dan 'tetap' (isi ditentukan admin); program SKD, SKB, atau CAMPUR.
--   2. Pesanan bundling: pilihan peserta tercatat dengan kode. Akses baru terbuka setelah admin menekan Buka akses.
--   3. Tautan aktivasi dan kartu iklan bisa memakai bundling.
-- Rollback: sembunyikan paketnya di Admin > Harga Paket > Bundling. Akses yang sudah dibuka tetap berlaku.
begin;

create table if not exists public.bundling (
  id          uuid primary key default gen_random_uuid(),
  nama        text not null,
  label       text,
  deskripsi   text not null,
  poin        text[] not null default '{}',
  jenis       text not null check (jenis in ('racik', 'tetap')),
  program     text not null check (program in ('SKD', 'SKB', 'CAMPUR')),
  jumlah      int  not null check (jumlah between 2 and 10),
  tryout_ids  uuid[] not null default '{}',            -- hanya untuk 'tetap'
  harga       int  not null check (harga > 0),
  hari        int  not null default 365 check (hari between 1 and 3650),
  urutan      int  not null default 1,
  aktif       boolean not null default false,
  created_at  timestamptz not null default now(),
  diubah_at   timestamptz not null default now()
);
create table if not exists public.pesanan_bundling (
  id          uuid primary key default gen_random_uuid(),
  kode        text not null unique,
  bundling_id uuid references public.bundling(id) on delete set null,
  user_id     uuid not null references public.profiles(id) on delete cascade,
  nama_paket  text not null,                            -- nama, harga, dan masa aktif saat dipesan
  harga       int  not null,
  hari        int  not null,
  tryout_ids  uuid[] not null,
  status      text not null default 'menunggu' check (status in ('menunggu', 'aktif', 'batal')),
  created_at  timestamptz not null default now(),
  diproses_at timestamptz,
  diproses_oleh uuid
);
create index if not exists pesanan_bundling_waktu_idx on public.pesanan_bundling (status, created_at desc);
create unique index if not exists pesanan_bundling_satu_menunggu on public.pesanan_bundling (user_id) where status = 'menunggu';
-- Tanpa kebijakan RLS: kedua tabel hanya bisa disentuh lewat fungsi di bawah.
alter table public.bundling enable row level security;
alter table public.pesanan_bundling enable row level security;
revoke all on public.bundling, public.pesanan_bundling from public, anon, authenticated;

-- ---------- pembantu ----------
create or replace function public._judul_to(p_ids uuid[]) returns json language sql stable security definer set search_path = public as $$
  select coalesce(json_agg(t.judul order by x.n), '[]'::json) from unnest(p_ids) with ordinality x(id, n) join public.tryouts t on t.id = x.id
$$;
create or replace function public._punya_to(p_user uuid, p_to uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.entitlements e where e.user_id = p_user and e.status = 'aktif' and e.mulai <= now()
    and (e.berakhir is null or e.berakhir > now())
    and (e.tryout_id = p_to or e.program = (select program from public.tryouts where id = p_to)))
$$;
-- Hanya Try Out lengkap berbayar yang aktif, sudah berisi soal, dan jadwalnya belum lewat
create or replace function public._to_bisa_bundling(p_to uuid, p_program text) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.tryouts t where t.id = p_to and t.aktif and t.tipe = 'FULL' and t.mode_akses = 'berbayar'
    and (p_program = 'CAMPUR' or t.program = p_program) and (not t.pakai_jadwal or t.selesai > now())
    and exists (select 1 from public.questions q where q.tryout_id = t.id))
$$;
create or replace function public._cek_isi_bundling(b public.bundling, p_ids uuid[]) returns uuid[]
language plpgsql stable security definer set search_path = public as $$
declare v uuid[] := case when b.jenis = 'tetap' then b.tryout_ids else p_ids end; x uuid;
begin
  if coalesce(cardinality(v), 0) <> b.jumlah or (select count(distinct y) from unnest(v) y) <> b.jumlah then raise exception 'BUNDLING_JUMLAH'; end if;
  foreach x in array v loop
    if x is null or not public._to_bisa_bundling(x, b.program) then raise exception 'BUNDLING_ISI'; end if;
  end loop;
  return v;
end $$;
-- Membuka tiap Try Out; yang sudah dimiliki dengan masa sama atau lebih lama dilewati
create or replace function public._buka_bundling(p_user uuid, p_ids uuid[], p_akhir timestamptz, p_oleh uuid, p_catatan text) returns int
language plpgsql security definer set search_path = public as $$
declare x uuid; n int := 0;
begin
  foreach x in array p_ids loop
    if not exists (select 1 from public.tryouts where id = x) then raise exception 'TRYOUT_TIDAK_ADA'; end if;
    continue when exists (select 1 from public.entitlements e where e.user_id = p_user and e.status = 'aktif' and e.mulai <= now()
      and (e.tryout_id = x or e.program = (select program from public.tryouts where id = x)) and (e.berakhir is null or e.berakhir >= p_akhir));
    insert into public.entitlements (user_id, tryout_id, sumber, berakhir, dibuat_oleh, catatan) values (p_user, x, 'admin', p_akhir, p_oleh, p_catatan);
    n := n + 1;
  end loop;
  return n;
end $$;

-- ---------- peserta ----------
create or replace function public.bundling_publik()
returns json language sql stable security definer set search_path = public as $$
  select coalesce(json_agg(json_build_object('id', b.id, 'nama', b.nama, 'label', b.label, 'deskripsi', b.deskripsi, 'poin', b.poin,
    'jenis', b.jenis, 'program', b.program, 'jumlah', b.jumlah, 'harga', b.harga, 'hari', b.hari,
    'tryout_ids', case when b.jenis = 'tetap' then b.tryout_ids
      else (select array_agg(t.id) from public.tryouts t where public._to_bisa_bundling(t.id, b.program)) end) order by b.urutan, b.created_at), '[]'::json)
  from public.bundling b
  where b.aktif and (b.jenis = 'racik' or (cardinality(b.tryout_ids) = b.jumlah
    and not exists (select 1 from unnest(b.tryout_ids) x where not public._to_bisa_bundling(x, b.program))))
$$;

-- Mencatat pesanan saja. Tidak membuka akses. Satu akun satu pesanan yang menunggu: pesanan baru menggantikan yang lama.
create or replace function public.pesan_bundling(p_bundling uuid, p_tryouts uuid[] default null)
returns json language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); b public.bundling; v uuid[]; r public.pesanan_bundling;
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  perform 1 from public.profiles where id = uid for update;      -- dua ketukan bersamaan diproses berurutan
  if not found then raise exception 'BELUM_LOGIN'; end if;
  select * into b from public.bundling where id = p_bundling and aktif;
  if not found then raise exception 'BUNDLING_TIDAK_ADA'; end if;
  v := public._cek_isi_bundling(b, p_tryouts);
  if exists (select 1 from unnest(v) x where public._punya_to(uid, x)) then raise exception 'BUNDLING_SUDAH_PUNYA'; end if;
  select * into r from public.pesanan_bundling where user_id = uid and status = 'menunggu';
  if found and r.bundling_id = b.id and r.harga = b.harga and r.hari = b.hari and r.tryout_ids @> v and v @> r.tryout_ids then null;   -- pesanan sama: kode tetap
  else
    update public.pesanan_bundling set status = 'batal', diproses_at = now() where user_id = uid and status = 'menunggu';
    insert into public.pesanan_bundling (kode, bundling_id, user_id, nama_paket, harga, hari, tryout_ids)
    values ('BD-' || upper(substr(md5(gen_random_uuid()::text), 1, 7)), b.id, uid, b.nama, b.harga, b.hari, v) returning * into r;
  end if;
  return json_build_object('kode', r.kode, 'nama', r.nama_paket, 'harga', r.harga, 'hari', r.hari, 'isi', public._judul_to(r.tryout_ids));
end $$;

-- ---------- admin ----------
create or replace function public.admin_daftar_bundling()
returns json language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return coalesce((select json_agg(to_jsonb(b) || jsonb_build_object('isi', public._judul_to(b.tryout_ids),
      'tayang', b.aktif and exists (select 1 from json_array_elements(public.bundling_publik()) p where p->>'id' = b.id::text),
      'terjual', (select count(*) from public.pesanan_bundling p where p.bundling_id = b.id and p.status = 'aktif'))
    order by b.urutan, b.created_at) from public.bundling b), '[]'::json);
end $$;

create or replace function public.admin_simpan_bundling(p jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
declare b public.bundling; lama public.bundling; v_id uuid := nullif(p->>'id', '')::uuid;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if v_id is not null then
    select * into lama from public.bundling where id = v_id for update;
    if not found then raise exception 'BUNDLING_TIDAK_ADA'; end if;
  end if;
  b.id := coalesce(v_id, gen_random_uuid());
  b.nama := trim(coalesce(p->>'nama', '')); b.label := nullif(trim(coalesce(p->>'label', '')), ''); b.deskripsi := trim(coalesce(p->>'deskripsi', ''));
  b.poin := array(select trim(x) from jsonb_array_elements_text(coalesce(p->'poin', '[]')) x where trim(x) <> '');
  b.jenis := p->>'jenis'; b.program := p->>'program'; b.jumlah := (p->>'jumlah')::int; b.harga := (p->>'harga')::int;
  b.hari := (p->>'hari')::int; b.urutan := coalesce((p->>'urutan')::int, 1); b.aktif := coalesce((p->>'aktif')::boolean, false);
  b.tryout_ids := case when b.jenis = 'tetap' then array(select x::uuid from jsonb_array_elements_text(coalesce(p->'tryout_ids', '[]')) x) else '{}' end;
  if length(b.nama) not between 3 and 60 or length(b.deskripsi) not between 10 and 240 or length(coalesce(b.label, '')) > 24
     or cardinality(b.poin) > 6 or exists (select 1 from unnest(b.poin) x where length(x) > 85) then raise exception 'BUNDLING_TEKS'; end if;
  if concat_ws(' ', b.nama, b.label, b.deskripsi, array_to_string(b.poin, ' ')) ~ '<[a-zA-Z/!]' then raise exception 'KONTEN_HTML'; end if;
  if b.jenis not in ('racik', 'tetap') or b.program not in ('SKD', 'SKB', 'CAMPUR') or b.jumlah not between 2 and 10 or b.harga not between 1000 and 10000000
     or b.hari not between 1 and 3650 or b.jenis is null or b.program is null or b.jumlah is null or b.harga is null or b.hari is null then raise exception 'BUNDLING_ANGKA'; end if;
  if b.jenis = 'tetap' then perform public._cek_isi_bundling(b, null); end if;
  insert into public.bundling (id, nama, label, deskripsi, poin, jenis, program, jumlah, tryout_ids, harga, hari, urutan, aktif)
  values (b.id, b.nama, b.label, b.deskripsi, b.poin, b.jenis, b.program, b.jumlah, b.tryout_ids, b.harga, b.hari, b.urutan, b.aktif)
  on conflict (id) do update set nama = excluded.nama, label = excluded.label, deskripsi = excluded.deskripsi, poin = excluded.poin, jenis = excluded.jenis,
    program = excluded.program, jumlah = excluded.jumlah, tryout_ids = excluded.tryout_ids, harga = excluded.harga, hari = excluded.hari,
    urutan = excluded.urutan, aktif = excluded.aktif, diubah_at = now();
  perform public._catat(case when v_id is null then 'buat_bundling' else 'ubah_bundling' end, 'bundling:' || b.id,
    jsonb_build_object('paket', b.nama, 'harga', b.harga, 'harga_lama', lama.harga, 'jumlah', b.jumlah, 'hari', b.hari, 'tampil', b.aktif), null);
  return b.id;
end $$;

create or replace function public.admin_pesanan_bundling(p_cari text default null)
returns json language plpgsql stable security definer set search_path = public as $$
declare q text := lower(trim(coalesce(p_cari, '')));
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return coalesce((select json_agg(x order by x.urut, x.created_at desc) from (
    select o.id, o.kode, o.nama_paket, o.harga, o.hari, o.status, o.created_at, o.diproses_at, public._judul_to(o.tryout_ids) as isi,
           p.nama, p.email, p.no_wa, case when o.status = 'menunggu' then 0 else 1 end as urut
    from public.pesanan_bundling o join public.profiles p on p.id = o.user_id
    where case when q = '' then o.status <> 'batal' else position(q in lower(concat_ws(' ', o.kode, p.nama, p.email, p.no_wa))) > 0 end
    order by urut, o.created_at desc limit 100) x), '[]'::json);
end $$;

create or replace function public.admin_proses_pesanan_bundling(p_id uuid, p_aksi text)
returns json language plpgsql security definer set search_path = public as $$
declare o public.pesanan_bundling; n int := 0; v_akhir timestamptz;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if p_aksi is null or p_aksi not in ('aktifkan', 'batal') then raise exception 'TIDAK_VALID'; end if;
  -- baris dikunci: dua admin yang menekan bersamaan tidak membuka akses dua kali
  select * into o from public.pesanan_bundling where id = p_id for update;
  if not found or o.status <> 'menunggu' then raise exception 'PESANAN_SUDAH_DIPROSES'; end if;
  if p_aksi = 'aktifkan' then
    v_akhir := now() + make_interval(days => o.hari);
    n := public._buka_bundling(o.user_id, o.tryout_ids, v_akhir, auth.uid(), o.nama_paket || ' (' || o.kode || ')');
  end if;
  update public.pesanan_bundling set status = case p_aksi when 'aktifkan' then 'aktif' else 'batal' end, diproses_at = now(), diproses_oleh = auth.uid() where id = o.id;
  perform public._catat(case p_aksi when 'aktifkan' then 'aktifkan_bundling' else 'batal_bundling' end, 'pesanan:' || o.kode,
    jsonb_build_object('paket', o.nama_paket, 'harga', o.harga, 'isi', public._judul_to(o.tryout_ids), 'email', (select email from public.profiles where id = o.user_id), 'berakhir', v_akhir), null);
  return json_build_object('dibuka', n, 'berakhir', v_akhir);
end $$;

-- ---------- tautan aktivasi (v3_27) untuk pembeli yang belum punya akun ----------
alter table public.aktivasi add column if not exists tryout_ids uuid[], add column if not exists paket_nama text;
alter table public.aktivasi drop constraint if exists aktivasi_produk_check;
alter table public.aktivasi add constraint aktivasi_produk_check check (produk in ('FULL_SKD', 'FULL_SKB', 'FULL_KOMBO', 'PER_TO', 'BUNDLING'));
create or replace function public._aktivasi_nama(a public.aktivasi) returns text language sql stable security definer set search_path = public as $$
  select case a.produk when 'FULL_SKD' then 'Full Akses SKD' when 'FULL_SKB' then 'Full Akses SKB Hukum'
    when 'FULL_KOMBO' then 'Full Akses SKD + SKB Hukum' when 'BUNDLING' then coalesce(a.paket_nama, 'Bundling Try Out')
    else coalesce((select judul from public.tryouts where id = a.tryout_id), 'Try Out') end
$$;
create or replace function public.admin_buat_aktivasi_bundling(p_bundling uuid, p_tryouts uuid[], p_hari int, p_berlaku_hari int, p_nama text, p_wa text, p_catatan text)
returns json language plpgsql security definer set search_path = public as $$
declare a public.aktivasi; b public.bundling; v uuid[];
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if coalesce(trim(p_nama), '') = '' then raise exception 'AKTIVASI_NAMA'; end if;
  if p_berlaku_hari is null or p_berlaku_hari not between 1 and 365 or (p_hari is not null and p_hari not between 1 and 3650) then raise exception 'TIDAK_VALID'; end if;
  select * into b from public.bundling where id = p_bundling;
  if not found then raise exception 'BUNDLING_TIDAK_ADA'; end if;
  v := public._cek_isi_bundling(b, p_tryouts);
  insert into public.aktivasi (kode, produk, tryout_ids, paket_nama, hari, nama, no_wa, catatan, berlaku_sampai, dibuat_oleh)
  values (substr(md5(gen_random_uuid()::text || gen_random_uuid()::text), 1, 24), 'BUNDLING', v, b.nama, coalesce(p_hari, b.hari), left(trim(p_nama), 80),
          nullif(left(trim(coalesce(p_wa, '')), 25), ''), nullif(left(trim(coalesce(p_catatan, '')), 200), ''), now() + make_interval(days => p_berlaku_hari), auth.uid())
  returning * into a;
  perform public._catat('buat_aktivasi', 'aktivasi:' || a.id, jsonb_build_object('paket', b.nama, 'isi', public._judul_to(v), 'hari', a.hari, 'pembeli', a.nama, 'berlaku_sampai', a.berlaku_sampai), a.catatan);
  return json_build_object('id', a.id, 'kode', a.kode, 'paket', b.nama, 'hari', a.hari, 'nama', a.nama, 'no_wa', a.no_wa, 'berlaku_sampai', a.berlaku_sampai, 'status', 'siap');
end $$;
create or replace function public.cek_aktivasi(p_kode text)
returns json language plpgsql stable security definer set search_path = public as $$
declare a public.aktivasi; v text;
begin
  select * into a from public.aktivasi where kode = lower(trim(coalesce(p_kode, '')));
  if not found then return json_build_object('status', 'tidak_ada'); end if;
  v := public._aktivasi_status(a);
  if v = 'dipakai' and a.dipakai_oleh is not null and a.dipakai_oleh = auth.uid() then v := 'milik_saya'; end if;
  return json_build_object('status', v, 'paket', public._aktivasi_nama(a), 'produk', a.produk, 'hari', a.hari,
    'program', case when a.produk = 'PER_TO' then (select program from public.tryouts where id = a.tryout_id)
      when a.produk = 'BUNDLING' then (select program from public.tryouts where id = a.tryout_ids[1]) else (public._aktivasi_program(a))[1] end,
    'isi', public._judul_to(a.tryout_ids), 'tryout_id', a.tryout_id, 'berlaku_sampai', a.berlaku_sampai);
end $$;

create or replace function public.pakai_aktivasi(p_kode text)
returns json language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); a public.aktivasi; v text; pr text; v_akhir timestamptz; v_n int := 0;
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  -- baris dikunci: dua akun yang membuka tautan bersamaan tidak bisa sama-sama berhasil
  select * into a from public.aktivasi where kode = lower(trim(coalesce(p_kode, ''))) for update;
  if not found then raise exception 'AKTIVASI_TIDAK_ADA'; end if;
  v := public._aktivasi_status(a);
  if v = 'dipakai' and a.dipakai_oleh = uid then return json_build_object('status', 'milik_saya', 'paket', public._aktivasi_nama(a)); end if;
  if v = 'dipakai' then raise exception 'AKTIVASI_TERPAKAI'; end if;
  if v = 'batal' then raise exception 'AKTIVASI_BATAL'; end if;
  if v = 'kedaluwarsa' then raise exception 'AKTIVASI_KEDALUWARSA'; end if;
  if public.is_admin() then raise exception 'AKTIVASI_ADMIN'; end if;      -- admin yang mengecek tautan tidak menghabiskannya
  if not exists (select 1 from public.profiles where id = uid) then raise exception 'BELUM_LOGIN'; end if;
  v_akhir := case when a.hari is not null then now() + make_interval(days => a.hari) end;

  if a.produk = 'PER_TO' then
    if a.tryout_id is null then raise exception 'TRYOUT_TIDAK_ADA'; end if;
    if not exists (select 1 from public.entitlements e where e.user_id = uid and e.status = 'aktif' and e.mulai <= now()
                    and (e.tryout_id = a.tryout_id or e.program = (select program from public.tryouts where id = a.tryout_id))
                    and (e.berakhir is null or e.berakhir >= coalesce(v_akhir, 'infinity'::timestamptz))) then
      insert into public.entitlements (user_id, tryout_id, sumber, berakhir, dibuat_oleh, catatan)
      values (uid, a.tryout_id, 'admin', v_akhir, a.dibuat_oleh, 'Tautan aktivasi: ' || a.nama);
      v_n := 1;
    end if;
  elsif a.produk = 'BUNDLING' then
    v_n := public._buka_bundling(uid, a.tryout_ids, v_akhir, a.dibuat_oleh, 'Tautan aktivasi: ' || a.nama);
  else
    foreach pr in array public._aktivasi_program(a) loop
      continue when exists (select 1 from public.entitlements e where e.user_id = uid and e.program = pr and e.status = 'aktif'
                             and e.mulai <= now() and (e.berakhir is null or e.berakhir >= v_akhir));
      insert into public.entitlements (user_id, program, sumber, berakhir, dibuat_oleh, catatan)
      values (uid, pr, 'admin', v_akhir, a.dibuat_oleh, 'Tautan aktivasi: ' || a.nama);
      v_n := v_n + 1;
    end loop;
  end if;
  if v_n = 0 then raise exception 'AKTIVASI_SUDAH_PUNYA'; end if;          -- tautan tidak hangus

  update public.aktivasi set dipakai_at = now(), dipakai_oleh = uid where id = a.id;
  perform public._catat('pakai_aktivasi', 'aktivasi:' || a.id,
    jsonb_build_object('paket', public._aktivasi_nama(a), 'pembeli', a.nama, 'email', (select email from public.profiles where id = uid), 'berakhir', v_akhir), null);
  return json_build_object('status', 'aktif', 'paket', public._aktivasi_nama(a), 'berakhir', v_akhir);
end $$;

-- ---------- kartu iklan boleh mengarah ke bundling ----------
create or replace function public._cek_kartu_v2(p_program text, p_slot text, c jsonb, p_ketat boolean)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_paket text := nullif(upper(trim(coalesce(c->>'tujuan_paket', ''))), '');
  v_beranda boolean := coalesce((c->>'beranda')::boolean, false);
  v jsonb; v_selesai timestamptz;
begin
  if v_paket is null then
    v := public._cek_kartu(p_program, p_slot, c, p_ketat);
  else
    if p_slot <> 'latihan' then raise exception 'TUJUAN_TIDAK_TERSEDIA'; end if;
    if v_paket not in ('SEMUA', 'FULL_SKD', 'FULL_SKB', 'FULL_KOMBO', 'PER_TO', 'BUNDLING') then raise exception 'TUJUAN_TIDAK_TERSEDIA'; end if;
    -- pemeriksaan isi & gambar memakai fungsi lama tanpa paket tujuan
    v := public._cek_kartu(p_program, p_slot, c - 'tujuan', false);
    if p_ketat and v->>'mode' = 'manual' then
      v_selesai := nullif(v->>'selesai', '')::timestamptz;
      if v_selesai is not null and v_selesai <= now() then raise exception 'JADWAL_SUDAH_LEWAT'; end if;
      if v->>'judul' is null then raise exception 'JUDUL_IKLAN_WAJIB'; end if;
    end if;
    v := v || jsonb_build_object('tujuan', null, 'tujuan_paket', v_paket);
  end if;
  return v || jsonb_build_object('beranda', v_beranda and p_slot = 'latihan');
end $$;

-- ---------- izin ----------
revoke all on function public._judul_to(uuid[]), public._punya_to(uuid, uuid), public._to_bisa_bundling(uuid, text), public._cek_isi_bundling(public.bundling, uuid[]),
  public._buka_bundling(uuid, uuid[], timestamptz, uuid, text), public._aktivasi_nama(public.aktivasi), public._cek_kartu_v2(text, text, jsonb, boolean) from public, anon, authenticated;
revoke all on function public.bundling_publik(), public.cek_aktivasi(text) from public;
revoke all on function public.pesan_bundling(uuid, uuid[]), public.pakai_aktivasi(text), public.admin_daftar_bundling(), public.admin_simpan_bundling(jsonb), public.admin_pesanan_bundling(text),
  public.admin_proses_pesanan_bundling(uuid, text), public.admin_buat_aktivasi_bundling(uuid, uuid[], int, int, text, text, text) from public, anon;
grant execute on function public.bundling_publik(), public.cek_aktivasi(text) to anon, authenticated;
grant execute on function public.pesan_bundling(uuid, uuid[]), public.pakai_aktivasi(text), public.admin_daftar_bundling(), public.admin_simpan_bundling(jsonb), public.admin_pesanan_bundling(text),
  public.admin_proses_pesanan_bundling(uuid, text), public.admin_buat_aktivasi_bundling(uuid, uuid[], int, int, text, text, text) to authenticated;

-- ---------- paket pertama (hanya bila belum ada paket sama sekali) ----------
insert into public.bundling (nama, label, deskripsi, poin, jenis, program, jumlah, harga, hari, urutan, aktif)
select 'Bundling 3 Try Out SKD', 'Pilih sendiri',
  'Satu Try Out menunjukkan nilaimu hari ini. Tiga Try Out menunjukkan apakah nilaimu naik. Pilih 3 batch yang belum kamu kerjakan, lalu bandingkan hasilnya.',
  array['330 soal TWK, TIU, dan TKP dengan komposisi seperti ujian SKD', 'Pembahasan tiap soal dan ranking peserta', 'Kerjakan kapan saja selama 12 bulan'],
  'racik', 'SKD', 3, 39000, 365, 1, true
where not exists (select 1 from public.bundling);

commit;
notify pgrst, 'reload schema';
