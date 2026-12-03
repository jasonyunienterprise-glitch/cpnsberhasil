-- =====================================================================
--  CPNS BERHASIL — Migrasi v3: program, akses berbatas waktu, produk,
--  pembayaran, materi, reset attempt (arsip), deteksi pindah tab.
--
--  Jalankan SETELAH database.sql (v2). Supabase: SQL Editor > New query >
--  tempel semua > Run. Aman dijalankan ulang. Tidak menghapus data lama.
--
--  WAJIB sebelum menjalankan: backup database (Database > Backups) dan
--  pastikan tidak ada peserta yang sedang mengerjakan ujian.
-- =====================================================================
begin;

-- ---------------------------------------------------------------------
-- 1. PROGRAM
-- ---------------------------------------------------------------------
create table if not exists public.programs (
  kode   text primary key check (kode in ('SKD', 'SKB')),
  nama   text not null,
  urutan int  not null default 0
);
insert into public.programs (kode, nama, urutan) values ('SKD', 'SKD CPNS', 1), ('SKB', 'SKB Hukum', 2)
  on conflict (kode) do nothing;

-- ---------------------------------------------------------------------
-- 2. PERAN (struktur RBAC; profiles.is_admin tetap berlaku)
-- ---------------------------------------------------------------------
create table if not exists public.roles (kode text primary key, nama text not null);
insert into public.roles (kode, nama) values ('admin', 'Admin') on conflict (kode) do nothing;

create table if not exists public.user_roles (
  user_id    uuid not null references public.profiles(id) on delete cascade,
  role       text not null references public.roles(kode),
  created_at timestamptz not null default now(),
  primary key (user_id, role)
);
insert into public.user_roles (user_id, role) select id, 'admin' from public.profiles where is_admin
  on conflict do nothing;

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.user_roles where user_id = auth.uid() and role = 'admin')
      or coalesce((select is_admin from public.profiles where id = auth.uid()), false)
$$;

-- ---------------------------------------------------------------------
-- 3. PENGATURAN TRYOUT
-- ---------------------------------------------------------------------
do $$ begin
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'tryouts' and column_name = 'program') then
    alter table public.tryouts add column program text references public.programs(kode);
    update public.tryouts set program = case when jenis = 'SKB' then 'SKB' else 'SKD' end;
    alter table public.tryouts alter column program set default 'SKD', alter column program set not null;
  end if;
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'tryouts' and column_name = 'tipe') then
    alter table public.tryouts add column tipe text check (tipe in ('MINI', 'FULL'));
    update public.tryouts set tipe = case when jenis = 'MINI' then 'MINI' else 'FULL' end;
    alter table public.tryouts alter column tipe set default 'FULL', alter column tipe set not null;
  end if;
  -- data lama: tanpa voucher = gratis terbuka (perilaku tetap sama); TO baru default voucher
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'tryouts' and column_name = 'mode_akses') then
    alter table public.tryouts add column mode_akses text check (mode_akses in ('voucher', 'gratis', 'berbayar'));
    update public.tryouts set mode_akses = case when perlu_voucher then 'voucher' else 'gratis' end;
    alter table public.tryouts alter column mode_akses set default 'voucher', alter column mode_akses set not null;
  end if;
  -- data lama: ranking tetap mengikuti tanggal pengumuman
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'tryouts' and column_name = 'mode_ranking') then
    alter table public.tryouts add column mode_ranking text check (mode_ranking in ('langsung', 'setelah_tutup', 'tanggal'));
    update public.tryouts set mode_ranking = 'tanggal';
    alter table public.tryouts alter column mode_ranking set default 'setelah_tutup', alter column mode_ranking set not null;
  end if;
end $$;

alter table public.tryouts add column if not exists pakai_jadwal boolean not null default true;
alter table public.tryouts add column if not exists status text
  generated always as (case when aktif then 'published' else 'draft' end) stored;
alter table public.tryouts alter column mulai drop not null;
alter table public.tryouts alter column selesai drop not null;
alter table public.tryouts alter column pembahasan set default 'langsung';
alter table public.tryouts drop constraint if exists tryouts_jadwal_check;
alter table public.tryouts add constraint tryouts_jadwal_check
  check (not pakai_jadwal or (mulai is not null and selesai is not null and selesai > mulai)) not valid;
alter table public.tryouts drop constraint if exists tryouts_pembahasan_check;
alter table public.tryouts add constraint tryouts_pembahasan_check check (pembahasan in ('langsung', 'setelah_tutup')) not valid;

-- Kolom lama (jenis, perlu_voucher) dijaga tetap sinkron supaya halaman versi lama tetap jalan.
create or replace function public._sinkron_tryout()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'UPDATE' then
    -- halaman admin lama hanya mengubah jenis / perlu_voucher
    if new.jenis is distinct from old.jenis and new.program = old.program and new.tipe = old.tipe then
      new.program := case when new.jenis = 'SKB' then 'SKB' else case when new.jenis = 'MINI' then old.program else 'SKD' end end;
      new.tipe := case when new.jenis = 'MINI' then 'MINI' else 'FULL' end;
    end if;
    if new.perlu_voucher is distinct from old.perlu_voucher and new.mode_akses = old.mode_akses then
      new.mode_akses := case when new.perlu_voucher then 'voucher' when old.mode_akses = 'berbayar' then 'berbayar' else 'gratis' end;
    end if;
  elsif tg_op = 'INSERT' and new.jenis is not null and new.jenis in ('SKB', 'MINI')
        and new.program = 'SKD' and new.tipe = 'FULL' then
    new.program := case when new.jenis = 'SKB' then 'SKB' else 'SKD' end;
    new.tipe := case when new.jenis = 'MINI' then 'MINI' else 'FULL' end;
  end if;
  -- halaman admin lama membuat TO gratis dengan perlu_voucher = false
  if tg_op = 'INSERT' and new.mode_akses = 'voucher' and not new.perlu_voucher then new.mode_akses := 'gratis'; end if;
  new.jenis := case when new.tipe = 'MINI' then 'MINI' else new.program end;
  new.perlu_voucher := new.mode_akses = 'voucher';
  if not new.pakai_jadwal then new.mulai := coalesce(new.mulai, now()); end if;
  return new;
end $$;
drop trigger if exists tryouts_sinkron on public.tryouts;
create trigger tryouts_sinkron before insert or update on public.tryouts
  for each row execute function public._sinkron_tryout();

-- ---------------------------------------------------------------------
-- 4. ATTEMPT: status, arsip (reset tanpa menghapus), deteksi pindah tab
-- ---------------------------------------------------------------------
do $$ begin
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'attempts' and column_name = 'status') then
    alter table public.attempts add column status text check (status in ('berjalan', 'selesai', 'diarsipkan'));
    update public.attempts set status = case when selesai is not null then 'selesai' else 'berjalan' end;
    alter table public.attempts alter column status set default 'berjalan', alter column status set not null;
  end if;
end $$;
alter table public.attempts add column if not exists diarsipkan_at      timestamptz;
alter table public.attempts add column if not exists diarsipkan_oleh    uuid;
alter table public.attempts add column if not exists alasan_arsip       text;
alter table public.attempts add column if not exists perpanjangan_menit int not null default 0;
alter table public.attempts add column if not exists jumlah_pindah_tab  int not null default 0;
alter table public.attempts add column if not exists detik_di_luar      int not null default 0;

-- satu attempt aktif per peserta per TO; attempt yang diarsipkan tetap tersimpan sebagai riwayat
alter table public.attempts drop constraint if exists attempts_tryout_id_user_id_key;
create unique index if not exists attempts_satu_aktif on public.attempts (tryout_id, user_id) where status <> 'diarsipkan';
create index if not exists attempts_ranking_idx on public.attempts (tryout_id, total desc) where status = 'selesai';
create index if not exists attempts_user_idx on public.attempts (user_id);

create table if not exists public.attempt_events (
  id          bigint generated always as identity primary key,
  attempt_id  uuid not null references public.attempts(id) on delete cascade,
  jenis       text not null check (jenis in ('keluar', 'kembali')),
  durasi_detik int,
  waktu       timestamptz not null default now()
);
create index if not exists attempt_events_attempt_idx on public.attempt_events (attempt_id, waktu);

-- ---------------------------------------------------------------------
-- 5. VOUCHER
-- ---------------------------------------------------------------------
alter table public.vouchers add column if not exists aktif         boolean not null default true;
alter table public.vouchers add column if not exists mulai_berlaku timestamptz;

create table if not exists public.voucher_redemptions (
  id         bigint generated always as identity primary key,
  kode       text not null references public.vouchers(kode) on update cascade on delete restrict,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  tryout_id  uuid not null references public.tryouts(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (kode, user_id)
);

create table if not exists public.voucher_percobaan (
  id       bigint generated always as identity primary key,
  user_id  uuid not null,
  berhasil boolean not null,
  waktu    timestamptz not null default now()
);
create index if not exists voucher_percobaan_idx on public.voucher_percobaan (user_id, waktu);

-- ---------------------------------------------------------------------
-- 6. MATERI (LMS)
-- ---------------------------------------------------------------------
create table if not exists public.categories (
  id         uuid primary key default gen_random_uuid(),
  program    text not null references public.programs(kode),
  nama       text not null,
  slug       text not null,
  deskripsi  text,
  urutan     int  not null default 0,
  created_at timestamptz not null default now(),
  unique (program, slug)
);
insert into public.categories (program, nama, slug, urutan) values
  ('SKD', 'Tes Wawasan Kebangsaan', 'twk', 1),
  ('SKD', 'Tes Intelegensia Umum', 'tiu', 2),
  ('SKD', 'Tes Karakteristik Pribadi', 'tkp', 3)
  on conflict (program, slug) do nothing;

create table if not exists public.learning_materials (
  id           uuid primary key default gen_random_uuid(),
  category_id  uuid not null references public.categories(id) on delete restrict,
  judul        text not null,
  ringkasan    text,
  tipe         text not null check (tipe in ('artikel', 'pdf', 'video')),
  isi          text,          -- artikel
  pdf_path     text,          -- path di Supabase Storage, bucket "materi"
  youtube_id   text,          -- video
  durasi_menit int,
  urutan       int  not null default 0,
  gratis       boolean not null default false,   -- opsi admin untuk contoh materi
  status       text not null default 'draft' check (status in ('draft', 'published')),
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  check (case tipe when 'artikel' then isi is not null
                   when 'pdf'     then pdf_path is not null
                   when 'video'   then youtube_id ~ '^[A-Za-z0-9_-]{11}$' end)
);
create index if not exists learning_materials_cat_idx on public.learning_materials (category_id, urutan);

create table if not exists public.material_progress (
  user_id     uuid not null references public.profiles(id) on delete cascade,
  material_id uuid not null references public.learning_materials(id) on delete cascade,
  selesai_at  timestamptz not null default now(),
  primary key (user_id, material_id)
);

-- ---------------------------------------------------------------------
-- 7. PRODUK, ORDER, PEMBAYARAN, REFUND
-- ---------------------------------------------------------------------
create table if not exists public.products (
  id          uuid primary key default gen_random_uuid(),
  nama        text not null,
  program     text not null references public.programs(kode),
  jenis       text not null check (jenis in ('satuan', 'paket')),
  harga       int  not null check (harga >= 0),
  durasi_hari int  not null check (durasi_hari between 1 and 3650),
  status      text not null default 'draft' check (status in ('draft', 'published')),
  deskripsi   text,
  info        text,
  urutan      int  not null default 0,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table if not exists public.product_items (
  id          bigint generated always as identity primary key,
  product_id  uuid not null references public.products(id) on delete cascade,
  tryout_id   uuid references public.tryouts(id) on delete restrict,
  category_id uuid references public.categories(id) on delete restrict,
  check (num_nonnulls(tryout_id, category_id) = 1)
);
create unique index if not exists product_items_to_uq  on public.product_items (product_id, tryout_id)   where tryout_id is not null;
create unique index if not exists product_items_cat_uq on public.product_items (product_id, category_id) where category_id is not null;

create table if not exists public.orders (
  id            uuid primary key default gen_random_uuid(),
  kode          text not null unique,                 -- order_id untuk Midtrans
  user_id       uuid references public.profiles(id) on delete set null,
  status        text not null default 'menunggu'
                check (status in ('menunggu', 'ditinjau', 'lunas', 'gagal', 'kedaluwarsa', 'dibatalkan', 'refund', 'refund_sebagian')),
  total         int  not null check (total >= 0),
  snap_token    text,
  snap_url      text,
  metode_bayar  text,
  dibayar_at    timestamptz,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);
create index if not exists orders_user_idx on public.orders (user_id, created_at desc);
create index if not exists orders_status_idx on public.orders (status, created_at);

-- salinan isi produk saat dibeli: perubahan produk berikutnya tidak berlaku mundur
create table if not exists public.order_items (
  id            uuid primary key default gen_random_uuid(),
  order_id      uuid not null references public.orders(id) on delete cascade,
  product_id    uuid references public.products(id) on delete set null,
  nama          text not null,
  program       text not null,
  jenis         text not null,
  harga         int  not null,
  durasi_hari   int  not null,
  isi           jsonb not null,      -- {"tryout": [uuid...], "kategori": [uuid...]}
  status        text not null default 'aktif' check (status in ('aktif', 'direfund')),
  direfund_at   timestamptz,
  alasan_refund text
);
create index if not exists order_items_order_idx on public.order_items (order_id);

create table if not exists public.payments (
  id                 bigint generated always as identity primary key,
  order_id           uuid not null references public.orders(id) on delete cascade,
  transaction_id     text not null unique,
  payment_type       text,
  transaction_status text,
  fraud_status       text,
  gross_amount       numeric(14, 2),
  transaction_time   timestamptz,
  settlement_time    timestamptz,
  raw                jsonb,
  updated_at         timestamptz not null default now()
);

create table if not exists public.payment_events (
  id                 bigint generated always as identity primary key,
  sumber             text not null check (sumber in ('notifikasi', 'rekonsiliasi', 'refund')),
  order_kode         text not null,
  transaction_id     text,
  transaction_status text,
  fraud_status       text,
  status_code        text,
  gross_amount       text,
  signature_valid    boolean,
  terverifikasi      boolean not null default false,   -- status dicek ulang ke API Midtrans
  hasil              text,
  payload            jsonb not null,
  diterima_at        timestamptz not null default now()
);
create index if not exists payment_events_order_idx on public.payment_events (order_kode, diterima_at);

create table if not exists public.refunds (
  id             bigint generated always as identity primary key,
  order_id       uuid not null references public.orders(id),
  order_item_id  uuid references public.order_items(id),
  jumlah         int  not null check (jumlah > 0),
  metode         text not null check (metode in ('midtrans', 'manual')),
  status         text not null default 'diminta' check (status in ('diminta', 'berhasil', 'gagal')),
  refund_key     text unique,
  alasan         text not null,
  diminta_oleh   uuid,
  created_at     timestamptz not null default now(),
  diverifikasi_at timestamptz
);

-- ---------------------------------------------------------------------
-- 8. ENTITLEMENT (hak akses ke TO atau kategori materi)
-- ---------------------------------------------------------------------
create table if not exists public.entitlements (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null references public.profiles(id) on delete cascade,
  tryout_id     uuid references public.tryouts(id) on delete cascade,
  category_id   uuid references public.categories(id) on delete cascade,
  sumber        text not null check (sumber in ('pembelian', 'voucher', 'admin', 'lama')),
  order_item_id uuid references public.order_items(id) on delete restrict,
  redemption_id bigint references public.voucher_redemptions(id) on delete restrict,
  mulai         timestamptz not null default now(),
  berakhir      timestamptz,                 -- null = ikut masa aktif TO
  status        text not null default 'aktif' check (status in ('aktif', 'dicabut')),
  dicabut_at    timestamptz,
  dicabut_oleh  uuid,
  alasan_cabut  text,
  dibuat_oleh   uuid,
  catatan       text,
  created_at    timestamptz not null default now(),
  check (num_nonnulls(tryout_id, category_id) = 1),
  check (sumber <> 'pembelian' or order_item_id is not null),
  check (berakhir is null or berakhir > mulai)
);
create unique index if not exists ent_item_to_uq  on public.entitlements (order_item_id, tryout_id)   where order_item_id is not null and tryout_id is not null;
create unique index if not exists ent_item_cat_uq on public.entitlements (order_item_id, category_id) where order_item_id is not null and category_id is not null;
create unique index if not exists ent_redeem_uq   on public.entitlements (redemption_id) where redemption_id is not null;
create index if not exists ent_user_to_idx  on public.entitlements (user_id, tryout_id);
create index if not exists ent_user_cat_idx on public.entitlements (user_id, category_id);

-- pindahkan data akses lama (tabel "akses" dibiarkan sebagai arsip)
insert into public.voucher_redemptions (kode, user_id, tryout_id, created_at)
select k.kode, k.user_id, k.tryout_id, k.created_at
from public.akses k join public.vouchers v on v.kode = k.kode
on conflict (kode, user_id) do nothing;

insert into public.entitlements (user_id, tryout_id, sumber, redemption_id, mulai, created_at)
select r.user_id, r.tryout_id, 'voucher', r.id, r.created_at, r.created_at
from public.voucher_redemptions r
where not exists (select 1 from public.entitlements e where e.redemption_id = r.id);

insert into public.entitlements (user_id, tryout_id, sumber, mulai, created_at, catatan)
select k.user_id, k.tryout_id, 'lama', k.created_at, k.created_at, 'dipindahkan dari tabel akses v2'
from public.akses k
where not exists (select 1 from public.entitlements e where e.user_id = k.user_id and e.tryout_id = k.tryout_id);

-- ---------------------------------------------------------------------
-- 9. RLS UNTUK TABEL BARU
-- ---------------------------------------------------------------------
alter table public.programs            enable row level security;
alter table public.roles               enable row level security;
alter table public.user_roles          enable row level security;
alter table public.attempt_events      enable row level security;
alter table public.voucher_redemptions enable row level security;
alter table public.voucher_percobaan   enable row level security;
alter table public.categories          enable row level security;
alter table public.learning_materials  enable row level security;
alter table public.material_progress   enable row level security;
alter table public.products            enable row level security;
alter table public.product_items       enable row level security;
alter table public.orders              enable row level security;
alter table public.order_items         enable row level security;
alter table public.payments            enable row level security;
alter table public.payment_events      enable row level security;
alter table public.refunds             enable row level security;
alter table public.entitlements        enable row level security;

drop policy if exists p_programs_sel on public.programs;
create policy p_programs_sel on public.programs for select using (true);
drop policy if exists p_roles_sel on public.roles;
create policy p_roles_sel on public.roles for select using (public.is_admin());
drop policy if exists p_user_roles_sel on public.user_roles;
create policy p_user_roles_sel on public.user_roles for select using (user_id = auth.uid() or public.is_admin());
drop policy if exists p_attempt_events_sel on public.attempt_events;
create policy p_attempt_events_sel on public.attempt_events for select using (public.is_admin());
drop policy if exists p_redemptions_sel on public.voucher_redemptions;
create policy p_redemptions_sel on public.voucher_redemptions for select using (user_id = auth.uid() or public.is_admin());
drop policy if exists p_categories_sel on public.categories;
create policy p_categories_sel on public.categories for select using (true);
drop policy if exists p_categories_adm on public.categories;
create policy p_categories_adm on public.categories for all using (public.is_admin()) with check (public.is_admin());
drop policy if exists p_materials_adm on public.learning_materials;
create policy p_materials_adm on public.learning_materials for all using (public.is_admin()) with check (public.is_admin());
drop policy if exists p_progress_sel on public.material_progress;
create policy p_progress_sel on public.material_progress for select using (user_id = auth.uid() or public.is_admin());
drop policy if exists p_products_sel on public.products;
create policy p_products_sel on public.products for select using (status = 'published' or public.is_admin());
drop policy if exists p_products_adm on public.products;
create policy p_products_adm on public.products for all using (public.is_admin()) with check (public.is_admin());
drop policy if exists p_product_items_sel on public.product_items;
create policy p_product_items_sel on public.product_items for select
  using (public.is_admin() or exists (select 1 from public.products p where p.id = product_id and p.status = 'published'));
drop policy if exists p_product_items_adm on public.product_items;
create policy p_product_items_adm on public.product_items for all using (public.is_admin()) with check (public.is_admin());
drop policy if exists p_orders_sel on public.orders;
create policy p_orders_sel on public.orders for select using (user_id = auth.uid() or public.is_admin());
drop policy if exists p_order_items_sel on public.order_items;
create policy p_order_items_sel on public.order_items for select
  using (public.is_admin() or exists (select 1 from public.orders o where o.id = order_id and o.user_id = auth.uid()));
drop policy if exists p_payments_sel on public.payments;
create policy p_payments_sel on public.payments for select using (public.is_admin());
drop policy if exists p_payment_events_sel on public.payment_events;
create policy p_payment_events_sel on public.payment_events for select using (public.is_admin());
drop policy if exists p_refunds_sel on public.refunds;
create policy p_refunds_sel on public.refunds for select using (public.is_admin());
drop policy if exists p_entitlements_sel on public.entitlements;
create policy p_entitlements_sel on public.entitlements for select using (user_id = auth.uid() or public.is_admin());
-- voucher: admin boleh ubah (aktif/nonaktif) — sudah tercakup p_vouchers_adm (for all)

-- ---------------------------------------------------------------------
-- 10. ATURAN AKSES (satu sumber kebenaran)
-- ---------------------------------------------------------------------
-- Status: tidak_ada | draft | terbuka | gratis | dicabut | kedaluwarsa | terkunci
create or replace function public._status_akses(p_user uuid, p_tryout uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare t public.tryouts; e public.entitlements;
begin
  select * into t from public.tryouts where id = p_tryout;
  if not found then return jsonb_build_object('status', 'tidak_ada'); end if;
  if not t.aktif then return jsonb_build_object('status', 'draft'); end if;
  select * into e from public.entitlements
   where user_id = p_user and tryout_id = p_tryout and status = 'aktif'
     and mulai <= now() and (berakhir is null or berakhir > now())
   order by berakhir desc nulls first limit 1;
  if found then return jsonb_build_object('status', 'terbuka', 'sumber', e.sumber, 'berakhir', e.berakhir); end if;
  if t.mode_akses = 'gratis' then return jsonb_build_object('status', 'gratis'); end if;
  if exists (select 1 from public.entitlements where user_id = p_user and tryout_id = p_tryout and status = 'dicabut') then
    return jsonb_build_object('status', 'dicabut');
  end if;
  if exists (select 1 from public.entitlements where user_id = p_user and tryout_id = p_tryout and berakhir <= now()) then
    return jsonb_build_object('status', 'kedaluwarsa',
      'berakhir', (select max(berakhir) from public.entitlements where user_id = p_user and tryout_id = p_tryout));
  end if;
  return jsonb_build_object('status', 'terkunci');
end $$;

create or replace function public._akses_kategori(p_user uuid, p_category uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.entitlements
                  where user_id = p_user and category_id = p_category and status = 'aktif'
                    and mulai <= now() and (berakhir is null or berakhir > now()))
$$;

create or replace function public._ranking_dibuka(t public.tryouts)
returns boolean language sql stable as $$
  select case t.mode_ranking
           when 'langsung'      then true
           when 'setelah_tutup' then not t.pakai_jadwal or (t.selesai is not null and now() >= t.selesai)
           else t.pengumuman is not null and now() >= t.pengumuman end
$$;

create or replace function public._pembahasan_dibuka(t public.tryouts)
returns boolean language sql stable as $$
  select t.pembahasan = 'langsung' or not t.pakai_jadwal or (t.selesai is not null and now() >= t.selesai)
$$;

-- ---------------------------------------------------------------------
-- 11. PENILAIAN (status attempt ikut diperbarui)
-- ---------------------------------------------------------------------
create or replace function public._nilai(p_attempt uuid)
returns void language plpgsql security definer set search_path = public as $$
declare a public.attempts; t public.tryouts; v_rinci jsonb; v_total int; v_b int; v_s int; v_k int; v_lulus boolean;
begin
  select * into a from public.attempts where id = p_attempt for update;
  if not found or a.selesai is not null or a.status <> 'berjalan' then return; end if;
  select * into t from public.tryouts where id = a.tryout_id;

  with n as (
    select q.subtes, upper(a.jawaban->>q.id::text) as j, q.kunci, q.bobot,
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
    status     = 'selesai',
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
           where tryout_id = p_tryout and status = 'berjalan' and batas < now() loop
    perform public._nilai(r.id); n := n + 1;
  end loop;
  return n;
end $$;

-- ---------------------------------------------------------------------
-- 12. FUNGSI PESERTA
-- ---------------------------------------------------------------------
drop function if exists public.tryout_publik();
create or replace function public.tryout_publik(p_program text default null)
returns json language sql stable security definer set search_path = public as $$
  select coalesce(json_agg(x order by x.pakai_jadwal desc, x.mulai), '[]'::json) from (
    select t.id, t.judul, t.deskripsi, t.jenis, t.program, t.tipe, t.mode_akses, t.pakai_jadwal,
           t.mulai, t.selesai, t.pengumuman, t.durasi_menit, t.perlu_voucher, t.mode_ranking,
           public._ranking_dibuka(t) as ranking_dibuka,
           (select count(*) from public.questions q where q.tryout_id = t.id) as jumlah_soal
    from public.tryouts t
    where t.aktif and (not t.pakai_jadwal or t.selesai > now() - interval '30 days')
      and (p_program is null or t.program = p_program)) x
$$;

drop function if exists public.daftar_tryout();
create or replace function public.daftar_tryout(p_program text default null)
returns json language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  perform public._nilai(a.id) from public.attempts a
    where a.user_id = uid and a.status = 'berjalan' and a.batas < now();
  return coalesce((
    select json_agg(x order by x.pakai_jadwal, x.mulai desc) from (
      select t.id, t.judul, t.deskripsi, t.jenis, t.program, t.tipe, t.mode_akses, t.mode_ranking, t.pakai_jadwal,
             t.mulai, t.selesai, t.pengumuman, t.durasi_menit, t.perlu_voucher, t.pembahasan, t.instruksi,
             (select count(*) from public.questions q where q.tryout_id = t.id) as jumlah_soal,
             s.v->>'status' as status_akses,
             s.v->>'berakhir' as akses_berakhir,
             (s.v->>'status' in ('terbuka', 'gratis')) as punya_akses,
             public._ranking_dibuka(t) as ranking_dibuka,
             a.id as attempt_id, a.batas as attempt_batas, a.selesai as attempt_selesai, a.total, a.skor_rinci, a.lulus
      from public.tryouts t
      cross join lateral (select public._status_akses(uid, t.id) as v) s
      left join public.attempts a on a.tryout_id = t.id and a.user_id = uid and a.status <> 'diarsipkan'
      where (t.aktif or a.id is not null) and (p_program is null or t.program = p_program)
    ) x), '[]'::json);
end $$;

create or replace function public.mulai_tryout(p_tryout uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); t public.tryouts; p public.profiles; v_id uuid; v_urut jsonb; v_opsi jsonb; v_akses text;
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  select id into v_id from public.attempts where tryout_id = p_tryout and user_id = uid and status <> 'diarsipkan';
  if v_id is not null then return v_id; end if;   -- refresh / klik ganda: kembali ke attempt yang sama

  select * into t from public.tryouts where id = p_tryout and aktif;
  if not found then raise exception 'TRYOUT_TIDAK_ADA'; end if;
  if t.pakai_jadwal and now() < t.mulai then raise exception 'BELUM_DIMULAI'; end if;
  if t.pakai_jadwal and now() > t.selesai then raise exception 'SUDAH_DITUTUP'; end if;
  v_akses := public._status_akses(uid, p_tryout)->>'status';
  if v_akses not in ('terbuka', 'gratis') then
    raise exception '%', case v_akses when 'kedaluwarsa' then 'AKSES_KEDALUWARSA' when 'dicabut' then 'AKSES_DICABUT'
                              else case t.mode_akses when 'voucher' then 'PERLU_VOUCHER' else 'PERLU_BELI' end end;
  end if;
  select * into p from public.profiles where id = uid;
  if coalesce(trim(p.nama),'') = '' or coalesce(trim(p.provinsi),'') = '' then raise exception 'LENGKAPI_PROFIL'; end if;
  if not exists (select 1 from public.questions where tryout_id = p_tryout) then raise exception 'SOAL_BELUM_ADA'; end if;

  select jsonb_agg(id order by sub_urut, case when t.acak_soal then random() else nomor end) into v_urut
  from (select q.id, q.nomor, min(q.nomor) over (partition by q.subtes) as sub_urut
        from public.questions q where q.tryout_id = p_tryout) s;
  if t.acak_opsi then
    select jsonb_object_agg(q.id, (select jsonb_agg(k order by random()) from jsonb_object_keys(q.opsi) k))
      into v_opsi from public.questions q where q.tryout_id = p_tryout;
  end if;

  -- masa aktif akses yang habis saat ujian TIDAK memotong waktu ujian (keputusan pemilik)
  insert into public.attempts (tryout_id, user_id, batas, urutan, urutan_opsi)
  values (p_tryout, uid,
          case when t.pakai_jadwal then least(now() + make_interval(mins => t.durasi_menit), t.selesai)
               else now() + make_interval(mins => t.durasi_menit) end,
          v_urut, v_opsi)
  on conflict (tryout_id, user_id) where status <> 'diarsipkan' do nothing
  returning id into v_id;
  if v_id is null then
    select id into v_id from public.attempts where tryout_id = p_tryout and user_id = uid and status <> 'diarsipkan';
  end if;
  return v_id;
end $$;

create or replace function public.ambil_soal(p_attempt uuid)
returns json language plpgsql security definer set search_path = public as $$
declare a public.attempts; t public.tryouts;
begin
  select * into a from public.attempts where id = p_attempt and user_id = auth.uid();
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if a.status = 'berjalan' and a.batas < now() then perform public._nilai(a.id); select * into a from public.attempts where id = p_attempt; end if;
  select * into t from public.tryouts where id = a.tryout_id;
  return json_build_object(
    'attempt', json_build_object('id', a.id, 'batas', a.batas, 'selesai', a.selesai, 'status', a.status,
                                 'jawaban', a.jawaban, 'ragu', a.ragu, 'jumlah_pindah_tab', a.jumlah_pindah_tab),
    'server_now', now(),
    'judul', t.judul, 'jenis', t.jenis, 'program', t.program, 'instruksi', t.instruksi,
    'soal', case when a.status <> 'berjalan' then '[]'::json else coalesce((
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
  if a.status <> 'berjalan' then raise exception 'SUDAH_SELESAI'; end if;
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
  perform public._nilai(p_attempt);   -- idempoten
  select * into a from public.attempts where id = p_attempt;
  return json_build_object('total', a.total, 'rinci', a.skor_rinci, 'lulus', a.lulus);
end $$;

-- Deteksi pindah tab: dicatat server, bisa dilihat admin. Tidak mengubah skor.
create or replace function public.catat_pindah_tab(p_attempt uuid, p_jenis text, p_durasi int default null)
returns json language plpgsql security definer set search_path = public as $$
declare a public.attempts; v_durasi int; v_jumlah int;
begin
  if p_jenis not in ('keluar', 'kembali') then raise exception 'TIDAK_VALID'; end if;
  select * into a from public.attempts where id = p_attempt and user_id = auth.uid() for update;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if a.status <> 'berjalan' or now() > a.batas + interval '15 seconds' then
    return json_build_object('jumlah', a.jumlah_pindah_tab, 'dicatat', false);
  end if;
  -- batas: maks. 1 kejadian "keluar" per 2 detik dan 1000 kejadian per attempt
  if p_jenis = 'keluar' and exists (select 1 from public.attempt_events where attempt_id = p_attempt and jenis = 'keluar'
                                     and waktu > now() - interval '2 seconds') then
    return json_build_object('jumlah', a.jumlah_pindah_tab, 'dicatat', false);
  end if;
  if (select count(*) from public.attempt_events where attempt_id = p_attempt) >= 1000 then
    return json_build_object('jumlah', a.jumlah_pindah_tab, 'dicatat', false);
  end if;
  v_durasi := case when p_jenis = 'kembali' then least(greatest(coalesce(p_durasi, 0), 0),
                    greatest(0, extract(epoch from now() - a.mulai))::int) end;
  insert into public.attempt_events (attempt_id, jenis, durasi_detik) values (p_attempt, p_jenis, v_durasi);
  update public.attempts set
    jumlah_pindah_tab = jumlah_pindah_tab + case when p_jenis = 'keluar' then 1 else 0 end,
    detik_di_luar = detik_di_luar + coalesce(v_durasi, 0)
  where id = p_attempt
  returning jumlah_pindah_tab into v_jumlah;
  return json_build_object('jumlah', v_jumlah, 'dicatat', true);
end $$;

create or replace function public.hasil(p_attempt uuid)
returns json language plpgsql security definer set search_path = public as $$
declare a public.attempts; t public.tryouts; v_buka boolean; v_rank json; v_jml int;
begin
  select * into a from public.attempts where id = p_attempt and (user_id = auth.uid() or public.is_admin());
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if a.status = 'berjalan' and a.batas < now() then perform public._nilai(a.id); select * into a from public.attempts where id = p_attempt; end if;
  if a.selesai is null then raise exception 'BELUM_SELESAI'; end if;
  select * into t from public.tryouts where id = a.tryout_id;
  v_buka := public._pembahasan_dibuka(t) or public.is_admin();
  select count(*) into v_jml from public.questions where tryout_id = t.id;
  if a.status = 'selesai' and public._ranking_dibuka(t) then
    select json_build_object('rnk', k.rnk, 'dari', k.n) into v_rank from (
      select x.id, rank() over (order by x.total desc, extract(epoch from x.selesai - x.mulai) asc) as rnk, count(*) over () as n
      from public.attempts x where x.tryout_id = t.id and x.status = 'selesai') k where k.id = a.id;
  end if;
  return json_build_object(
    'judul', t.judul, 'tryout_id', t.id, 'jenis', t.jenis, 'program', t.program, 'tipe', t.tipe,
    'selesai_tryout', t.selesai, 'pengumuman', t.pengumuman, 'mode_ranking', t.mode_ranking,
    'ranking_dibuka', public._ranking_dibuka(t), 'ranking', v_rank, 'status', a.status,
    'pg_rinci', t.pg_rinci, 'pg_total', t.pg_total, 'maks', public._maks(t.id),
    'nilai_benar', t.nilai_benar, 'nilai_salah', t.nilai_salah, 'jumlah_soal', v_jml,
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

create or replace function public.ranking(p_tryout uuid, p_provinsi text default null, p_cari text default null,
                                          p_offset int default 0, p_limit int default 50)
returns json language plpgsql security definer set search_path = public as $$
declare t public.tryouts; uid uuid := auth.uid();
begin
  select * into t from public.tryouts where id = p_tryout;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if not public.is_admin() and not public._ranking_dibuka(t) then
    return json_build_object('dibuka', false, 'judul', t.judul, 'jenis', t.jenis, 'program', t.program,
                             'mode_ranking', t.mode_ranking, 'pengumuman', t.pengumuman, 'selesai_tryout', t.selesai);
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
      where a.tryout_id = p_tryout and a.status = 'selesai' and a.total is not null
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
      'dibuka', true, 'judul', t.judul, 'jenis', t.jenis, 'program', t.program,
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

-- Voucher: hasil berupa JSON (bukan exception) supaya percobaan gagal tetap tercatat untuk pembatasan.
create or replace function public.tukar_voucher(p_kode text)
returns json language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); v public.vouchers; t public.tryouts; v_red bigint; v_gagal text;
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  if (select count(*) from public.voucher_percobaan where user_id = uid and not berhasil
       and waktu > now() - interval '15 minutes') >= 10 then
    return json_build_object('gagal', 'TERLALU_BANYAK_PERCOBAAN');
  end if;
  select * into v from public.vouchers where kode = upper(trim(coalesce(p_kode, ''))) for update;
  if not found or not v.aktif then v_gagal := 'VOUCHER_TIDAK_VALID';
  elsif v.mulai_berlaku is not null and now() < v.mulai_berlaku then v_gagal := 'VOUCHER_BELUM_BERLAKU';
  elsif v.berlaku_sampai is not null and now() > v.berlaku_sampai then v_gagal := 'VOUCHER_KEDALUWARSA';
  end if;
  if v_gagal is null then
    select * into t from public.tryouts where id = v.tryout_id;
    if exists (select 1 from public.voucher_redemptions where kode = v.kode and user_id = uid) then
      return json_build_object('tryout_id', t.id, 'judul', t.judul, 'sudah', true);
    end if;
    if v.kuota is not null and v.terpakai >= v.kuota then v_gagal := 'VOUCHER_HABIS'; end if;
  end if;
  if v_gagal is not null then
    insert into public.voucher_percobaan (user_id, berhasil) values (uid, false);
    return json_build_object('gagal', v_gagal);
  end if;

  insert into public.voucher_redemptions (kode, user_id, tryout_id) values (v.kode, uid, v.tryout_id)
    returning id into v_red;
  -- masa aktif voucher mengikuti masa aktif TO (berakhir = null)
  insert into public.entitlements (user_id, tryout_id, sumber, redemption_id) values (uid, v.tryout_id, 'voucher', v_red);
  update public.vouchers set terpakai = terpakai + 1 where kode = v.kode;
  insert into public.voucher_percobaan (user_id, berhasil) values (uid, true);
  return json_build_object('tryout_id', t.id, 'judul', t.judul, 'sudah', false);
end $$;

-- ---------------------------------------------------------------------
-- 13. MATERI
-- ---------------------------------------------------------------------
create or replace function public.daftar_materi(p_program text)
returns json language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  return coalesce((select json_agg(json_build_object(
      'id', c.id, 'nama', c.nama, 'slug', c.slug, 'deskripsi', c.deskripsi,
      'terbuka', public.is_admin() or public._akses_kategori(uid, c.id),
      'materi', coalesce((select json_agg(json_build_object(
          'id', m.id, 'judul', m.judul, 'ringkasan', m.ringkasan, 'tipe', m.tipe, 'durasi_menit', m.durasi_menit,
          'gratis', m.gratis, 'selesai', exists (select 1 from public.material_progress g where g.user_id = uid and g.material_id = m.id))
          order by m.urutan, m.judul)
        from public.learning_materials m where m.category_id = c.id and m.status = 'published'), '[]'::json))
      order by c.urutan, c.nama)
    from public.categories c where c.program = p_program), '[]'::json);
end $$;

create or replace function public.ambil_materi(p_material uuid)
returns json language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); m public.learning_materials;
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  select * into m from public.learning_materials where id = p_material and (status = 'published' or public.is_admin());
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if not (m.gratis or public.is_admin() or public._akses_kategori(uid, m.category_id)) then raise exception 'MATERI_TERKUNCI'; end if;
  return json_build_object('id', m.id, 'judul', m.judul, 'tipe', m.tipe, 'isi', m.isi, 'pdf_path', m.pdf_path,
                           'youtube_id', m.youtube_id, 'durasi_menit', m.durasi_menit, 'category_id', m.category_id,
                           'selesai', exists (select 1 from public.material_progress where user_id = uid and material_id = m.id));
end $$;

create or replace function public.tandai_materi(p_material uuid, p_selesai boolean default true)
returns void language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); m public.learning_materials;
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  select * into m from public.learning_materials where id = p_material and status = 'published';
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if not (m.gratis or public._akses_kategori(uid, m.category_id)) then raise exception 'MATERI_TERKUNCI'; end if;
  if p_selesai then insert into public.material_progress (user_id, material_id) values (uid, p_material) on conflict do nothing;
  else delete from public.material_progress where user_id = uid and material_id = p_material; end if;
end $$;

-- file PDF materi: bucket privat, hanya bisa dibaca peserta yang punya akses
create or replace function public._akses_file_materi(p_path text)
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_admin() or exists (
    select 1 from public.learning_materials m
    where m.pdf_path = p_path and m.status = 'published'
      and (m.gratis or public._akses_kategori(auth.uid(), m.category_id)))
$$;

do $$ begin
  if exists (select 1 from information_schema.schemata where schema_name = 'storage') then
    insert into storage.buckets (id, name, public) values ('materi', 'materi', false) on conflict (id) do nothing;
    drop policy if exists p_materi_baca on storage.objects;
    create policy p_materi_baca on storage.objects for select to authenticated
      using (bucket_id = 'materi' and public._akses_file_materi(name));
    drop policy if exists p_materi_admin on storage.objects;
    create policy p_materi_admin on storage.objects for all to authenticated
      using (bucket_id = 'materi' and public.is_admin()) with check (bucket_id = 'materi' and public.is_admin());
  end if;
end $$;

-- ---------------------------------------------------------------------
-- 14. KATALOG & TRANSAKSI (peserta)
-- ---------------------------------------------------------------------
-- status pembelian per produk: bisa_beli | sudah_punya | sudah_dikerjakan | menunggu_bayar
create or replace function public._status_beli(p_user uuid, p_product uuid)
returns text language plpgsql stable security definer set search_path = public as $$
declare pr public.products; v_total int; v_punya int; v_selesai int;
begin
  select * into pr from public.products where id = p_product;
  if p_user is null then return 'bisa_beli'; end if;
  if exists (select 1 from public.orders o join public.order_items i on i.order_id = o.id
              where o.user_id = p_user and i.product_id = p_product and o.status in ('menunggu', 'ditinjau')
                and o.created_at > now() - interval '24 hours') then
    return 'menunggu_bayar';
  end if;
  select count(*),
         count(*) filter (where (case when pi.tryout_id is not null
                                       then public._status_akses(p_user, pi.tryout_id)->>'status' = 'terbuka'
                                       else public._akses_kategori(p_user, pi.category_id) end)),
         count(*) filter (where pi.tryout_id is not null and exists (
                            select 1 from public.attempts a where a.user_id = p_user and a.tryout_id = pi.tryout_id and a.status = 'selesai'))
    into v_total, v_punya, v_selesai
  from public.product_items pi where pi.product_id = p_product;
  if v_total > 0 and v_selesai = v_total then return 'sudah_dikerjakan'; end if;
  if v_total > 0 and v_punya + v_selesai >= v_total and v_punya > 0 then return 'sudah_punya'; end if;
  return 'bisa_beli';
end $$;

create or replace function public.katalog(p_program text default null)
returns json language sql stable security definer set search_path = public as $$
  select coalesce(json_agg(json_build_object(
      'id', p.id, 'nama', p.nama, 'program', p.program, 'jenis', p.jenis, 'harga', p.harga,
      'durasi_hari', p.durasi_hari, 'deskripsi', p.deskripsi, 'info', p.info,
      'status_beli', public._status_beli(auth.uid(), p.id),
      'tryout', coalesce((select json_agg(json_build_object('id', t.id, 'judul', t.judul, 'tipe', t.tipe,
                     'durasi_menit', t.durasi_menit, 'jumlah_soal', (select count(*) from public.questions q where q.tryout_id = t.id))
                     order by t.tipe, t.judul)
                   from public.product_items pi join public.tryouts t on t.id = pi.tryout_id where pi.product_id = p.id), '[]'::json),
      'kategori', coalesce((select json_agg(json_build_object('id', c.id, 'nama', c.nama) order by c.urutan)
                   from public.product_items pi join public.categories c on c.id = pi.category_id where pi.product_id = p.id), '[]'::json))
      order by p.program, p.urutan, p.harga), '[]'::json)
  from public.products p
  where p.status = 'published' and (p_program is null or p.program = p_program)
$$;

create or replace function public.riwayat_transaksi()
returns json language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  return coalesce((select json_agg(json_build_object(
      'kode', o.kode, 'status', o.status, 'total', o.total, 'metode_bayar', o.metode_bayar,
      'dibayar_at', o.dibayar_at, 'created_at', o.created_at, 'snap_url', case when o.status = 'menunggu' then o.snap_url end,
      'item', (select json_agg(json_build_object('nama', i.nama, 'harga', i.harga, 'durasi_hari', i.durasi_hari, 'status', i.status,
                 'berakhir', (select max(e.berakhir) from public.entitlements e where e.order_item_id = i.id)))
               from public.order_items i where i.order_id = o.id))
      order by o.created_at desc)
    from public.orders o where o.user_id = uid), '[]'::json);
end $$;

create or replace function public.akses_saya()
returns json language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  return coalesce((select json_agg(json_build_object(
      'tryout_id', e.tryout_id, 'category_id', e.category_id,
      'judul', coalesce(t.judul, c.nama), 'program', coalesce(t.program, c.program),
      'sumber', e.sumber, 'mulai', e.mulai, 'berakhir', coalesce(e.berakhir, case when t.pakai_jadwal then t.selesai end),
      'status', case when e.status = 'dicabut' then 'dicabut'
                     when e.berakhir is not null and e.berakhir <= now() then 'kedaluwarsa' else 'aktif' end)
      order by e.created_at desc)
    from public.entitlements e
    left join public.tryouts t on t.id = e.tryout_id
    left join public.categories c on c.id = e.category_id
    where e.user_id = uid), '[]'::json);
end $$;

-- ---------------------------------------------------------------------
-- 15. ORDER & PEMBAYARAN (hanya dipanggil Edge Function dengan service role)
-- ---------------------------------------------------------------------
create or replace function public._buat_order(p_user uuid, p_product uuid)
returns json language plpgsql security definer set search_path = public as $$
declare pr public.products; v_order public.orders; v_status text; v_isi jsonb;
begin
  if p_user is null then raise exception 'BELUM_LOGIN'; end if;
  select * into pr from public.products where id = p_product and status = 'published' for share;
  if not found then raise exception 'PRODUK_TIDAK_ADA'; end if;
  if not exists (select 1 from public.product_items where product_id = p_product) then raise exception 'PRODUK_KOSONG'; end if;
  -- cegah dua order bersamaan untuk produk yang sama
  perform pg_advisory_xact_lock(hashtext(p_user::text || p_product::text));

  v_status := public._status_beli(p_user, p_product);
  if v_status = 'sudah_dikerjakan' then raise exception 'SUDAH_DIKERJAKAN'; end if;
  if v_status = 'sudah_punya' then raise exception 'SUDAH_PUNYA_AKSES'; end if;
  if v_status = 'menunggu_bayar' then
    select o.* into v_order from public.orders o join public.order_items i on i.order_id = o.id
     where o.user_id = p_user and i.product_id = p_product and o.status in ('menunggu', 'ditinjau')
     order by o.created_at desc limit 1;
    return json_build_object('order_id', v_order.id, 'kode', v_order.kode, 'total', v_order.total,
                             'snap_token', v_order.snap_token, 'snap_url', v_order.snap_url, 'baru', false);
  end if;

  select jsonb_build_object(
           'tryout',   coalesce(jsonb_agg(tryout_id)   filter (where tryout_id is not null), '[]'::jsonb),
           'kategori', coalesce(jsonb_agg(category_id) filter (where category_id is not null), '[]'::jsonb))
    into v_isi from public.product_items where product_id = p_product;

  insert into public.orders (kode, user_id, total)
  values ('CB-' || to_char(now() at time zone 'UTC', 'YYMMDD') || '-' || upper(substr(md5(gen_random_uuid()::text), 1, 10)),
          p_user, pr.harga)
  returning * into v_order;
  insert into public.order_items (order_id, product_id, nama, program, jenis, harga, durasi_hari, isi)
  values (v_order.id, pr.id, pr.nama, pr.program, pr.jenis, pr.harga, pr.durasi_hari, v_isi);
  return json_build_object('order_id', v_order.id, 'kode', v_order.kode, 'total', v_order.total,
                           'nama_produk', pr.nama, 'baru', true);
end $$;

create or replace function public._simpan_snap(p_kode text, p_token text, p_url text)
returns void language sql security definer set search_path = public as $$
  update public.orders set snap_token = p_token, snap_url = p_url, updated_at = now() where kode = p_kode and status = 'menunggu'
$$;

-- Lunas: buka akses semua item. Idempoten: dipanggil berkali-kali hasilnya sama.
create or replace function public._lunasi_order(p_kode text, p_metode text default null)
returns json language plpgsql security definer set search_path = public as $$
declare o public.orders; i public.order_items; v_mulai timestamptz := now(); v_baru int := 0; v_n int;
begin
  select * into o from public.orders where kode = p_kode for update;
  if not found then raise exception 'ORDER_TIDAK_ADA'; end if;
  if o.status in ('lunas', 'refund', 'refund_sebagian') then
    return json_build_object('status', o.status, 'akses_baru', 0);
  end if;
  update public.orders set status = 'lunas', dibayar_at = v_mulai, metode_bayar = coalesce(p_metode, metode_bayar), updated_at = now()
   where id = o.id;
  for i in select * from public.order_items where order_id = o.id and status = 'aktif' loop
    -- semua isi paket memakai tanggal mulai & berakhir yang sama
    insert into public.entitlements (user_id, tryout_id, sumber, order_item_id, mulai, berakhir)
    select o.user_id, x::uuid, 'pembelian', i.id, v_mulai, v_mulai + make_interval(days => i.durasi_hari)
    from jsonb_array_elements_text(i.isi->'tryout') x
    on conflict (order_item_id, tryout_id) where order_item_id is not null and tryout_id is not null do nothing;
    get diagnostics v_n = row_count; v_baru := v_baru + v_n;
    insert into public.entitlements (user_id, category_id, sumber, order_item_id, mulai, berakhir)
    select o.user_id, x::uuid, 'pembelian', i.id, v_mulai, v_mulai + make_interval(days => i.durasi_hari)
    from jsonb_array_elements_text(i.isi->'kategori') x
    on conflict (order_item_id, category_id) where order_item_id is not null and category_id is not null do nothing;
    get diagnostics v_n = row_count; v_baru := v_baru + v_n;
  end loop;
  insert into public.audit_log (aksi, entitas, data) values ('order_lunas', 'order:' || o.kode,
    jsonb_build_object('total', o.total, 'akses_baru', v_baru, 'metode', p_metode));
  return json_build_object('status', 'lunas', 'akses_baru', v_baru);
end $$;

-- Status gagal/kedaluwarsa/dibatalkan/ditinjau. Order yang sudah lunas tidak pernah diturunkan.
create or replace function public._tandai_order(p_kode text, p_status text)
returns json language plpgsql security definer set search_path = public as $$
declare o public.orders;
begin
  if p_status not in ('menunggu', 'ditinjau', 'gagal', 'kedaluwarsa', 'dibatalkan') then raise exception 'STATUS_TIDAK_VALID'; end if;
  select * into o from public.orders where kode = p_kode for update;
  if not found then raise exception 'ORDER_TIDAK_ADA'; end if;
  if o.status in ('menunggu', 'ditinjau') then
    update public.orders set status = p_status, updated_at = now() where id = o.id;
    return json_build_object('status', p_status);
  end if;
  return json_build_object('status', o.status);
end $$;

-- Refund terverifikasi: cabut akses item, simpan riwayat. p_item null = seluruh order.
create or replace function public._refund_terverifikasi(p_kode text, p_item uuid, p_alasan text, p_pelaku uuid default null)
returns json language plpgsql security definer set search_path = public as $$
declare o public.orders; v_cabut int; v_sisa int;
begin
  select * into o from public.orders where kode = p_kode for update;
  if not found then raise exception 'ORDER_TIDAK_ADA'; end if;
  if o.status not in ('lunas', 'refund_sebagian', 'refund') then raise exception 'ORDER_BELUM_LUNAS'; end if;
  update public.order_items set status = 'direfund', direfund_at = now(), alasan_refund = p_alasan
   where order_id = o.id and status = 'aktif' and (p_item is null or id = p_item);
  update public.entitlements set status = 'dicabut', dicabut_at = now(), dicabut_oleh = p_pelaku, alasan_cabut = 'refund: ' || p_alasan
   where status = 'aktif' and order_item_id in (select id from public.order_items where order_id = o.id and status = 'direfund');
  get diagnostics v_cabut = row_count;
  select count(*) into v_sisa from public.order_items where order_id = o.id and status = 'aktif';
  update public.orders set status = case when v_sisa = 0 then 'refund' else 'refund_sebagian' end, updated_at = now() where id = o.id;
  insert into public.audit_log (pelaku, aksi, entitas, data, alasan) values (p_pelaku, 'refund', 'order:' || o.kode,
    jsonb_build_object('item', p_item, 'akses_dicabut', v_cabut), p_alasan);
  return json_build_object('akses_dicabut', v_cabut, 'status', case when v_sisa = 0 then 'refund' else 'refund_sebagian' end);
end $$;

-- ---------------------------------------------------------------------
-- 16. FUNGSI ADMIN
-- ---------------------------------------------------------------------
create or replace function public.admin_peserta(p_tryout uuid)
returns json language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  perform public._nilai_kedaluwarsa(p_tryout);
  return json_build_object(
    'pengguna', (select count(*) from public.profiles),
    'mulai', (select count(*) from public.attempts where tryout_id = p_tryout and status <> 'diarsipkan'),
    'selesai', (select count(*) from public.attempts where tryout_id = p_tryout and status = 'selesai'),
    'lulus', (select count(*) from public.attempts where tryout_id = p_tryout and status = 'selesai' and lulus),
    'daftar', coalesce((select json_agg(row_to_json(x) order by x.status = 'diarsipkan', x.total desc nulls last) from (
      select a.id as attempt_id, a.user_id, p.nama, p.nama_samaran, p.email, p.no_wa, p.provinsi, p.instansi, a.mulai, a.selesai,
             a.batas, a.status, a.alasan_arsip, a.skor_rinci, a.total, a.lulus, a.benar, a.salah, a.kosong,
             a.jumlah_pindah_tab, a.detik_di_luar, a.perpanjangan_menit
      from public.attempts a join public.profiles p on p.id = a.user_id
      where a.tryout_id = p_tryout) x), '[]'::json));
end $$;

-- Reset attempt: DIARSIPKAN (tidak dihapus), alasan wajib, tercatat di audit. Peserta bisa mulai sekali lagi.
create or replace function public.admin_reset_attempt(p_attempt uuid, p_alasan text)
returns void language plpgsql security definer set search_path = public as $$
declare v jsonb; a public.attempts;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if coalesce(trim(p_alasan), '') = '' then raise exception 'ALASAN_WAJIB'; end if;
  select * into a from public.attempts where id = p_attempt for update;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if a.status = 'diarsipkan' then return; end if;
  if a.status = 'berjalan' then perform public._nilai(p_attempt); end if;   -- simpan skor saat itu sebagai riwayat
  select to_jsonb(x) into v from (
    select a2.id, a2.tryout_id, t.judul, a2.user_id, p.email, p.nama, a2.mulai, a2.selesai, a2.total, a2.skor_rinci, a2.jumlah_pindah_tab
    from public.attempts a2 join public.profiles p on p.id = a2.user_id join public.tryouts t on t.id = a2.tryout_id
    where a2.id = p_attempt) x;
  update public.attempts set status = 'diarsipkan', diarsipkan_at = now(), diarsipkan_oleh = auth.uid(), alasan_arsip = trim(p_alasan)
   where id = p_attempt;
  perform public._catat('reset_attempt', 'attempt:' || p_attempt, v, trim(p_alasan));
end $$;

-- nama lama dipertahankan agar halaman admin versi sebelumnya tetap jalan (sekarang mengarsipkan, bukan menghapus)
create or replace function public.admin_hapus_hasil(p_attempt uuid, p_alasan text)
returns void language sql security definer set search_path = public as $$
  select public.admin_reset_attempt(p_attempt, p_alasan)
$$;

-- Gangguan teknis: perpanjang waktu attempt yang masih berjalan. Tidak membuat kesempatan baru.
create or replace function public.admin_perpanjang_waktu(p_attempt uuid, p_menit int, p_alasan text)
returns json language plpgsql security definer set search_path = public as $$
declare a public.attempts;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if coalesce(trim(p_alasan), '') = '' then raise exception 'ALASAN_WAJIB'; end if;
  if p_menit is null or p_menit < 1 or p_menit > 180 then raise exception 'MENIT_TIDAK_VALID'; end if;
  select * into a from public.attempts where id = p_attempt for update;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if a.status <> 'berjalan' then raise exception 'ATTEMPT_SUDAH_SELESAI'; end if;
  update public.attempts set batas = greatest(batas, now()) + make_interval(mins => p_menit),
                             perpanjangan_menit = perpanjangan_menit + p_menit
   where id = p_attempt returning * into a;
  perform public._catat('perpanjang_waktu', 'attempt:' || p_attempt, jsonb_build_object('menit', p_menit, 'batas_baru', a.batas), trim(p_alasan));
  return json_build_object('batas', a.batas);
end $$;

create or replace function public.admin_kejadian(p_attempt uuid)
returns json language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return coalesce((select json_agg(json_build_object('jenis', jenis, 'durasi_detik', durasi_detik, 'waktu', waktu) order by waktu)
                   from public.attempt_events where attempt_id = p_attempt), '[]'::json);
end $$;

create or replace function public.admin_beri_akses(p_user uuid, p_tryout uuid, p_category uuid, p_hari int, p_alasan text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if coalesce(trim(p_alasan), '') = '' then raise exception 'ALASAN_WAJIB'; end if;
  if num_nonnulls(p_tryout, p_category) <> 1 then raise exception 'TIDAK_VALID'; end if;
  if p_hari is not null and (p_hari < 1 or p_hari > 3650) then raise exception 'TIDAK_VALID'; end if;
  insert into public.entitlements (user_id, tryout_id, category_id, sumber, berakhir, dibuat_oleh, catatan)
  values (p_user, p_tryout, p_category, 'admin', case when p_hari is not null then now() + make_interval(days => p_hari) end, auth.uid(), trim(p_alasan))
  returning id into v_id;
  perform public._catat('beri_akses', 'user:' || p_user,
    jsonb_build_object('tryout', p_tryout, 'kategori', p_category, 'hari', p_hari,
                       'email', (select email from public.profiles where id = p_user)), trim(p_alasan));
  return v_id;
end $$;

create or replace function public.admin_cabut_akses(p_entitlement uuid, p_alasan text)
returns void language plpgsql security definer set search_path = public as $$
declare e public.entitlements;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if coalesce(trim(p_alasan), '') = '' then raise exception 'ALASAN_WAJIB'; end if;
  update public.entitlements set status = 'dicabut', dicabut_at = now(), dicabut_oleh = auth.uid(), alasan_cabut = trim(p_alasan)
   where id = p_entitlement and status = 'aktif' returning * into e;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  perform public._catat('cabut_akses', 'user:' || e.user_id,
    jsonb_build_object('tryout', e.tryout_id, 'kategori', e.category_id, 'sumber', e.sumber,
                       'email', (select email from public.profiles where id = e.user_id)), trim(p_alasan));
end $$;

create or replace function public.admin_akses_peserta(p_user uuid)
returns json language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return coalesce((select json_agg(json_build_object(
      'id', e.id, 'judul', coalesce(t.judul, c.nama), 'program', coalesce(t.program, c.program), 'sumber', e.sumber,
      'mulai', e.mulai, 'berakhir', e.berakhir, 'status', e.status, 'alasan_cabut', e.alasan_cabut, 'catatan', e.catatan)
      order by e.created_at desc)
    from public.entitlements e left join public.tryouts t on t.id = e.tryout_id left join public.categories c on c.id = e.category_id
    where e.user_id = p_user), '[]'::json);
end $$;

create or replace function public.admin_set_admin(p_user uuid, p_admin boolean, p_alasan text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if p_user = auth.uid() and not p_admin then raise exception 'TIDAK_BISA_DIRI_SENDIRI'; end if;
  update public.profiles set is_admin = p_admin where id = p_user;
  if p_admin then insert into public.user_roles (user_id, role) values (p_user, 'admin') on conflict do nothing;
  else delete from public.user_roles where user_id = p_user and role = 'admin'; end if;
  perform public._catat(case when p_admin then 'jadikan_admin' else 'cabut_admin' end, 'user:' || p_user,
                        jsonb_build_object('email', (select email from public.profiles where id = p_user)), p_alasan);
end $$;

-- ---------------------------------------------------------------------
-- 17. HAK EKSEKUSI FUNGSI
-- ---------------------------------------------------------------------
do $$
declare f text;
begin
  -- fungsi internal: tidak boleh dipanggil dari browser
  foreach f in array array[
    'public._nilai(uuid)', 'public._nilai_kedaluwarsa(uuid)', 'public._catat(text, text, jsonb, text)', 'public.buat_profil()',
    'public._sinkron_tryout()', 'public._status_akses(uuid, uuid)', 'public._akses_kategori(uuid, uuid)',
    'public._status_beli(uuid, uuid)', 'public._buat_order(uuid, uuid)', 'public._simpan_snap(text, text, text)',
    'public._lunasi_order(text, text)', 'public._tandai_order(text, text)', 'public._refund_terverifikasi(text, uuid, text, uuid)']
  loop
    execute format('revoke execute on function %s from public, anon, authenticated', f);
  end loop;
  -- fungsi pembayaran: hanya Edge Function (service role)
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    foreach f in array array['public._buat_order(uuid, uuid)', 'public._simpan_snap(text, text, text)',
      'public._lunasi_order(text, text)', 'public._tandai_order(text, text)', 'public._refund_terverifikasi(text, uuid, text, uuid)',
      'public._status_akses(uuid, uuid)']
    loop
      execute format('grant execute on function %s to service_role', f);
    end loop;
  end if;
end $$;
grant execute on function public.tryout_publik(text) to anon, authenticated;
grant execute on function public.katalog(text) to anon, authenticated;

commit;
