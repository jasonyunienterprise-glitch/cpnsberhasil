-- v3.27 TAUTAN AKTIVASI SEKALI PAKAI
-- Aman dijalankan ulang. Tidak mengubah akses, ujian, skor, ranking, atau data peserta yang sudah ada.
-- Butuh v3_4 (Full Akses per program).
--
-- Untuk pembeli yang sudah membayar tetapi belum punya akun:
--   1. Admin membuat tautan setelah pembayaran masuk (Admin -> Voucher -> Tautan aktivasi).
--   2. Pembeli membuka tautan, mendaftar atau masuk, dan akses langsung terbuka.
-- Aturan: satu tautan untuk satu akun, ada batas waktu, bisa dibatalkan sebelum dipakai,
--   masa aktif dihitung sejak diaktifkan, dan semua langkah tercatat di Log Audit.
--   Akses yang sama atau lebih lama tidak diberi dobel (sama seperti Beri akses); tautannya tidak hangus.
--
-- Rollback: drop function public.pakai_aktivasi(text), public.cek_aktivasi(text), public.admin_batal_aktivasi(uuid),
--   public.admin_daftar_aktivasi(text), public.admin_buat_aktivasi(text, uuid, int, int, text, text, text);
--   (tabel public.aktivasi boleh dibiarkan; akses yang sudah terbuka tetap berlaku)

begin;

create table if not exists public.aktivasi (
  id          uuid primary key default gen_random_uuid(),
  kode        text not null unique,
  produk      text not null check (produk in ('FULL_SKD', 'FULL_SKB', 'FULL_KOMBO', 'PER_TO')),
  tryout_id   uuid references public.tryouts(id) on delete set null,
  hari        int check (hari between 1 and 3650),      -- null = ikut masa aktif Try Out (hanya PER_TO)
  nama        text not null,
  no_wa       text,
  catatan     text,
  berlaku_sampai timestamptz not null,
  dibuat_oleh uuid,
  created_at  timestamptz not null default now(),
  dibatalkan_at timestamptz,
  dipakai_at  timestamptz,
  dipakai_oleh uuid references public.profiles(id) on delete set null
);
create index if not exists aktivasi_waktu_idx on public.aktivasi (created_at desc);
-- Tanpa kebijakan RLS: tabel hanya bisa disentuh lewat fungsi di bawah.
alter table public.aktivasi enable row level security;
revoke all on public.aktivasi from public, anon, authenticated;

create or replace function public._aktivasi_nama(a public.aktivasi) returns text language sql stable security definer set search_path = public as $$
  select case a.produk when 'FULL_SKD' then 'Full Akses SKD' when 'FULL_SKB' then 'Full Akses SKB Hukum'
    when 'FULL_KOMBO' then 'Full Akses SKD + SKB Hukum'
    else coalesce((select judul from public.tryouts where id = a.tryout_id), 'Try Out') end
$$;
create or replace function public._aktivasi_program(a public.aktivasi) returns text[] language sql immutable as $$
  select case a.produk when 'FULL_SKD' then array['SKD'] when 'FULL_SKB' then array['SKB'] when 'FULL_KOMBO' then array['SKD', 'SKB'] else array[]::text[] end
$$;
create or replace function public._aktivasi_status(a public.aktivasi) returns text language sql stable as $$
  select case when a.dipakai_at is not null then 'dipakai' when a.dibatalkan_at is not null then 'batal'
    when a.berlaku_sampai <= now() then 'kedaluwarsa' else 'siap' end
$$;

-- ---------- admin ----------
create or replace function public.admin_buat_aktivasi(p_produk text, p_tryout uuid, p_hari int, p_berlaku_hari int, p_nama text, p_wa text, p_catatan text)
returns json language plpgsql security definer set search_path = public as $$
declare a public.aktivasi;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if coalesce(trim(p_nama), '') = '' then raise exception 'AKTIVASI_NAMA'; end if;
  if p_produk is null or p_produk not in ('FULL_SKD', 'FULL_SKB', 'FULL_KOMBO', 'PER_TO') then raise exception 'TIDAK_VALID'; end if;
  if p_berlaku_hari is null or p_berlaku_hari not between 1 and 365 then raise exception 'TIDAK_VALID'; end if;
  if p_hari is not null and p_hari not between 1 and 3650 then raise exception 'TIDAK_VALID'; end if;
  if p_produk = 'PER_TO' then
    if not exists (select 1 from public.tryouts where id = p_tryout) then raise exception 'TRYOUT_TIDAK_ADA'; end if;
  elsif p_hari is null then raise exception 'TIDAK_VALID';
  end if;
  insert into public.aktivasi (kode, produk, tryout_id, hari, nama, no_wa, catatan, berlaku_sampai, dibuat_oleh)
  values (substr(md5(gen_random_uuid()::text || gen_random_uuid()::text), 1, 24), p_produk,
          case when p_produk = 'PER_TO' then p_tryout end, p_hari, left(trim(p_nama), 80),
          nullif(left(trim(coalesce(p_wa, '')), 25), ''), nullif(left(trim(coalesce(p_catatan, '')), 200), ''),
          now() + make_interval(days => p_berlaku_hari), auth.uid())
  returning * into a;
  perform public._catat('buat_aktivasi', 'aktivasi:' || a.id,
    jsonb_build_object('paket', public._aktivasi_nama(a), 'hari', a.hari, 'pembeli', a.nama, 'berlaku_sampai', a.berlaku_sampai), a.catatan);
  return json_build_object('id', a.id, 'kode', a.kode, 'paket', public._aktivasi_nama(a), 'hari', a.hari, 'nama', a.nama,
    'no_wa', a.no_wa, 'berlaku_sampai', a.berlaku_sampai, 'status', 'siap');
end $$;

create or replace function public.admin_daftar_aktivasi(p_cari text default null)
returns json language plpgsql stable security definer set search_path = public as $$
declare q text := lower(trim(coalesce(p_cari, '')));
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return coalesce((select json_agg(json_build_object('id', a.id,
      'kode', case when public._aktivasi_status(a) = 'siap' then a.kode end,
      'paket', public._aktivasi_nama(a), 'hari', a.hari, 'nama', a.nama, 'no_wa', a.no_wa, 'catatan', a.catatan,
      'berlaku_sampai', a.berlaku_sampai, 'created_at', a.created_at, 'status', public._aktivasi_status(a),
      'dipakai_at', a.dipakai_at, 'akun_nama', p.nama, 'akun_email', p.email) order by a.created_at desc)
    from (select x.* from public.aktivasi x left join public.profiles y on y.id = x.dipakai_oleh
           where q = '' or position(q in lower(concat_ws(' ', x.nama, x.no_wa, x.catatan, y.nama, y.email))) > 0
           order by x.created_at desc limit 100) z
    join public.aktivasi a on a.id = z.id left join public.profiles p on p.id = a.dipakai_oleh), '[]'::json);
end $$;

create or replace function public.admin_batal_aktivasi(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare a public.aktivasi;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  update public.aktivasi set dibatalkan_at = now() where id = p_id and dipakai_at is null and dibatalkan_at is null returning * into a;
  if not found then raise exception 'AKTIVASI_TIDAK_BISA_BATAL'; end if;
  perform public._catat('batal_aktivasi', 'aktivasi:' || a.id, jsonb_build_object('paket', public._aktivasi_nama(a), 'pembeli', a.nama), null);
end $$;

-- ---------- pembeli ----------
-- Boleh dipanggil sebelum masuk. Hanya nama paket dan status, tanpa nama / nomor pembeli.
create or replace function public.cek_aktivasi(p_kode text)
returns json language plpgsql stable security definer set search_path = public as $$
declare a public.aktivasi; v text;
begin
  select * into a from public.aktivasi where kode = lower(trim(coalesce(p_kode, '')));
  if not found then return json_build_object('status', 'tidak_ada'); end if;
  v := public._aktivasi_status(a);
  if v = 'dipakai' and a.dipakai_oleh is not null and a.dipakai_oleh = auth.uid() then v := 'milik_saya'; end if;
  return json_build_object('status', v, 'paket', public._aktivasi_nama(a), 'produk', a.produk, 'hari', a.hari,
    'program', case when a.produk = 'PER_TO' then (select program from public.tryouts where id = a.tryout_id) else (public._aktivasi_program(a))[1] end,
    'tryout_id', a.tryout_id, 'berlaku_sampai', a.berlaku_sampai);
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

revoke all on function public._aktivasi_nama(public.aktivasi) from public, anon, authenticated;
revoke all on function public._aktivasi_program(public.aktivasi) from public, anon, authenticated;
revoke all on function public._aktivasi_status(public.aktivasi) from public, anon, authenticated;
revoke all on function public.admin_buat_aktivasi(text, uuid, int, int, text, text, text) from public, anon;
revoke all on function public.admin_daftar_aktivasi(text) from public, anon;
revoke all on function public.admin_batal_aktivasi(uuid) from public, anon;
revoke all on function public.pakai_aktivasi(text) from public, anon;
revoke all on function public.cek_aktivasi(text) from public;
grant execute on function public.admin_buat_aktivasi(text, uuid, int, int, text, text, text), public.admin_daftar_aktivasi(text),
  public.admin_batal_aktivasi(uuid), public.pakai_aktivasi(text) to authenticated;
grant execute on function public.cek_aktivasi(text) to anon, authenticated;

commit;
notify pgrst, 'reload schema';
