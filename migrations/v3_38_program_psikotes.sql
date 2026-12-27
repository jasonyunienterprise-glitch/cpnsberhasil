-- v3.38 Psikotes sebagai program dan paket sendiri.
-- Hanya menambah: satu program (PSI), dua paket (tertutup dulu), satu pengaturan "buka penjualan".
-- Data peserta, hasil, laporan, Try Out, dan akses yang sudah ada TIDAK diubah. Aman dijalankan ulang.
--
-- Selama penjualan belum dibuka (Admin > Psikotes > Penjualan), semuanya berjalan seperti sekarang: psikotes ikut Full Akses SKB Hukum.
-- Setelah dibuka:
--   * akses SKB Hukum yang diberikan SEBELUM tanggal buka tetap termasuk psikotes sampai masa aktifnya habis;
--   * tautan aktivasi dan pesanan yang dibuat sebelum tanggal buka, tetapi baru dipakai sesudahnya, juga tetap termasuk psikotes;
--   * akses SKB Hukum baru tidak lagi termasuk psikotes (kecuali tes yang gratis).
begin;

alter table public.programs drop constraint if exists programs_kode_check;
alter table public.programs add constraint programs_kode_check check (kode in ('SKD', 'SKB', 'PSI'));
alter table public.harga_paket drop constraint if exists harga_paket_kode_check;
alter table public.harga_paket add constraint harga_paket_kode_check check (kode in ('FULL_SKD', 'FULL_SKB', 'FULL_KOMBO', 'FULL_PSI', 'FULL_SKBPSI', 'PER_TO'));
alter table public.harga_paket drop constraint if exists harga_paket_cakupan_check;
alter table public.harga_paket add constraint harga_paket_cakupan_check check (cakupan in ('SKD', 'SKB', 'KOMBO', 'PSI', 'SKBPSI', 'SATUAN'));
alter table public.aktivasi drop constraint if exists aktivasi_produk_check;
alter table public.aktivasi add constraint aktivasi_produk_check check (produk in ('FULL_SKD', 'FULL_SKB', 'FULL_KOMBO', 'FULL_PSI', 'FULL_SKBPSI', 'PER_TO', 'BUNDLING'));
alter table public.pesanan_potongan drop constraint if exists pesanan_potongan_produk_check;
alter table public.pesanan_potongan add constraint pesanan_potongan_produk_check check (produk in ('FULL_SKD', 'FULL_SKB', 'FULL_KOMBO', 'FULL_PSI', 'FULL_SKBPSI'));

insert into public.programs (kode, nama, urutan) values ('PSI', 'Psikotes', 3) on conflict (kode) do nothing;
insert into public.harga_paket (kode, nama, cakupan, harga_dasar, aktif, urutan) values
  ('FULL_PSI', 'Psikotes', 'PSI', 99000, false, 5),
  ('FULL_SKBPSI', 'SKB Hukum + Psikotes', 'SKBPSI', 349000, false, 6)
on conflict (kode) do nothing;

-- satu baris: kapan penjualan Psikotes dibuka (kosong = belum)
create table if not exists public.psikotes_jual (satu boolean primary key default true check (satu), sejak timestamptz);
insert into public.psikotes_jual (satu) values (true) on conflict do nothing;
alter table public.psikotes_jual enable row level security;
revoke all on public.psikotes_jual from anon, authenticated;

-- akses SKB Hukum yang dibuat pada waktu ini masih termasuk psikotes?
create or replace function public._psi_ikut_skb(p_dibuat timestamptz)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(p_dibuat < (select sejak from public.psikotes_jual), true)
$$;

-- program yang dibuka oleh satu paket; tanggal pembuatan tautan/pesanan ikut menentukan
create or replace function public._program_paket(p_produk text, p_dibuat timestamptz)
returns text[] language sql stable security definer set search_path = public as $$
  select case p_produk
    when 'FULL_SKD' then array['SKD']
    when 'FULL_PSI' then array['PSI']
    when 'FULL_SKBPSI' then array['SKB', 'PSI']
    when 'FULL_SKB' then array['SKB'] || case when j.sejak is not null and p_dibuat < j.sejak then array['PSI'] else array[]::text[] end
    when 'FULL_KOMBO' then array['SKD', 'SKB'] || case when j.sejak is not null then array['PSI'] else array[]::text[] end
    else array[]::text[] end
  from (select (select sejak from public.psikotes_jual) as sejak) j
$$;

-- sudah punya program ini sampai tanggal tersebut? (untuk PSI, akses SKB Hukum lama ikut dihitung)
create or replace function public._punya_program(p_user uuid, p_program text, p_sampai timestamptz)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.entitlements e where e.user_id = p_user and e.status = 'aktif' and e.mulai <= now()
    and (e.berakhir is null or e.berakhir >= p_sampai)
    and (e.program = p_program or (p_program = 'PSI' and e.program = 'SKB' and public._psi_ikut_skb(e.created_at))))
$$;

-- Admin: tanpa isian = lihat keadaan; true = buka penjualan; false = tutup (psikotes kembali ikut SKB Hukum)
create or replace function public.admin_psikotes_jual(p_buka boolean default null)
returns json language plpgsql security definer set search_path = public as $$
declare v timestamptz;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  select sejak into v from public.psikotes_jual where satu for update;
  if p_buka is not null and p_buka <> (v is not null) then
    v := case when p_buka then now() end;
    update public.psikotes_jual set sejak = v where satu;
    update public.harga_paket set aktif = p_buka, diubah_at = now(), diubah_oleh = auth.uid() where kode in ('FULL_PSI', 'FULL_SKBPSI');
    perform public._catat(case when p_buka then 'buka_jual_psikotes' else 'tutup_jual_psikotes' end, 'psikotes', jsonb_build_object('sejak', v), null);
  end if;
  return json_build_object('sejak', v,
    'pemilik_lama', (select count(distinct e.user_id) from public.entitlements e where e.program = 'SKB' and e.status = 'aktif'
      and (e.berakhir is null or e.berakhir > now()) and public._psi_ikut_skb(e.created_at)),
    'pemilik_psi', (select count(distinct e.user_id) from public.entitlements e where e.program = 'PSI' and e.status = 'aktif' and (e.berakhir is null or e.berakhir > now())),
    'paket', (select json_object_agg(h.kode, public._harga_berlaku(h)) from public.harga_paket h where h.kode in ('FULL_SKB', 'FULL_PSI', 'FULL_SKBPSI', 'FULL_KOMBO')));
end $$;

revoke all on function public._psi_ikut_skb(timestamptz), public._program_paket(text, timestamptz), public._punya_program(uuid, text, timestamptz), public.admin_psikotes_jual(boolean) from public, anon, authenticated;
grant execute on function public.admin_psikotes_jual(boolean) to authenticated;

-- ===== fungsi lama yang disesuaikan =====
CREATE OR REPLACE FUNCTION public._aktivasi_nama(a aktivasi)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case a.produk when 'FULL_SKD' then 'Full Akses SKD' when 'FULL_SKB' then 'Full Akses SKB Hukum'
    when 'FULL_KOMBO' then case when 'PSI' = any(public._program_paket(a.produk, a.created_at)) then 'Paket Komplit (SKD, SKB Hukum, Psikotes)' else 'Full Akses SKD + SKB Hukum' end
    when 'FULL_PSI' then 'Psikotes' when 'FULL_SKBPSI' then 'SKB Hukum + Psikotes' when 'BUNDLING' then coalesce(a.paket_nama, 'Bundling Try Out')
    else coalesce((select judul from public.tryouts where id = a.tryout_id), 'Try Out') end
$function$;

create or replace function public._aktivasi_program(a public.aktivasi)
returns text[] language sql stable security definer set search_path to 'public' as $$ select public._program_paket(a.produk, a.created_at) $$;

CREATE OR REPLACE FUNCTION public._aktivitas_terakhir(p_user uuid)
 RETURNS TABLE(waktu timestamp with time zone, jenis text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select w, j from (
    select max(greatest(a.mulai, coalesce(a.selesai, a.mulai))) as w, 'tryout'::text as j from public.attempts a where a.user_id = p_user and a.status <> 'diarsipkan'
    union all select max(m.selesai_at), 'materi' from public.material_progress m where m.user_id = p_user
    union all select max(greatest(h.mulai, coalesce(h.selesai, h.mulai))), 'psikotes' from public.psikotes_hasil h where h.user_id = p_user
    union all select max(l.waktu), l.jenis from public.live_jejak l where l.user_id = p_user group by l.jenis
  ) s where w is not null order by w desc limit 1
$function$;

CREATE OR REPLACE FUNCTION public._psikotes_akses(p_user uuid, p_gratis boolean)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_gratis or public.is_admin() or exists (select 1 from public.entitlements e
    where e.user_id = p_user and (e.program = 'PSI' or (e.program = 'SKB' and public._psi_ikut_skb(e.created_at))) and e.status = 'aktif'
      and e.mulai <= now() and (e.berakhir is null or e.berakhir > now()))
$function$;

CREATE OR REPLACE FUNCTION public.akses_saya()
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  return coalesce((select json_agg(json_build_object(
      'tryout_id', e.tryout_id, 'category_id', e.category_id, 'program_akses', e.program,
      'judul', coalesce(t.judul, c.nama, 'Full Akses ' || pr.nama), 'program', coalesce(t.program, c.program, e.program),
      'psikotes', e.program = 'PSI' or (e.program = 'SKB' and public._psi_ikut_skb(e.created_at)),
      'sumber', e.sumber, 'mulai', e.mulai, 'berakhir', coalesce(e.berakhir, case when t.pakai_jadwal then t.selesai end),
      'status', case when e.status = 'dicabut' then 'dicabut'
                     when e.berakhir is not null and e.berakhir <= now() then 'kedaluwarsa' else 'aktif' end)
      order by e.created_at desc)
    from public.entitlements e
    left join public.tryouts t on t.id = e.tryout_id
    left join public.categories c on c.id = e.category_id
    left join public.programs pr on pr.kode = e.program
    where e.user_id = uid), '[]'::json);
end $function$;

CREATE OR REPLACE FUNCTION public.admin_beri_full_akses(p_users uuid[], p_program text, p_hari integer, p_alasan text)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u uuid; v_berakhir timestamptz; v_baru int := 0; v_lewat int := 0;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if coalesce(trim(p_alasan), '') = '' then raise exception 'ALASAN_WAJIB'; end if;
  if p_program is null or p_program not in ('SKD', 'SKB', 'PSI') then raise exception 'TIDAK_VALID'; end if;
  if p_hari is null or p_hari < 1 or p_hari > 3650 then raise exception 'TIDAK_VALID'; end if;
  if coalesce(array_length(p_users, 1), 0) = 0 or array_length(p_users, 1) > 500 then raise exception 'TIDAK_VALID'; end if;
  v_berakhir := now() + make_interval(days => p_hari);
  foreach u in array p_users loop
    if not exists (select 1 from public.profiles where id = u) then v_lewat := v_lewat + 1; continue; end if;
    if public._punya_program(u, p_program, v_berakhir) then
      v_lewat := v_lewat + 1; continue;
    end if;
    insert into public.entitlements (user_id, program, sumber, berakhir, dibuat_oleh, catatan)
    values (u, p_program, 'admin', v_berakhir, auth.uid(), trim(p_alasan));
    perform public._catat('beri_full_akses', 'user:' || u,
      jsonb_build_object('program', p_program, 'hari', p_hari, 'email', (select email from public.profiles where id = u)), trim(p_alasan));
    v_baru := v_baru + 1;
  end loop;
  return json_build_object('diberikan', v_baru, 'dilewati', v_lewat, 'berakhir', v_berakhir);
end $function$;

CREATE OR REPLACE FUNCTION public.admin_buat_aktivasi(p_produk text, p_tryout uuid, p_hari integer, p_berlaku_hari integer, p_nama text, p_wa text, p_catatan text)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a public.aktivasi;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if coalesce(trim(p_nama), '') = '' then raise exception 'AKTIVASI_NAMA'; end if;
  if p_produk is null or p_produk not in ('FULL_SKD', 'FULL_SKB', 'FULL_KOMBO', 'FULL_PSI', 'FULL_SKBPSI', 'PER_TO') then raise exception 'TIDAK_VALID'; end if;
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
end $function$;

CREATE OR REPLACE FUNCTION public.admin_proses_pesanan_potongan(p_id uuid, p_aksi text)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    foreach pr in array public._program_paket(o.produk, o.created_at) loop
      continue when public._punya_program(o.user_id, pr, v_akhir);
      insert into public.entitlements (user_id, program, sumber, berakhir, dibuat_oleh, catatan) values (o.user_id, pr, 'admin', v_akhir, auth.uid(), o.nama_paket || ' (' || o.kode || ')');
      n := n + 1;
    end loop;
    if n = 0 then raise exception 'POTONGAN_SUDAH_PUNYA'; end if;      -- semua perubahan di atas ikut batal
  end if;
  update public.pesanan_potongan set status = case p_aksi when 'aktifkan' then 'aktif' else 'batal' end, diproses_at = now(), diproses_oleh = auth.uid() where id = o.id;
  perform public._catat(case p_aksi when 'aktifkan' then 'aktifkan_potongan' else 'batal_potongan' end, 'pesanan:' || o.kode,
    jsonb_build_object('paket', o.nama_paket, 'total', o.total, 'potongan', o.potongan, 'email', (select email from public.profiles where id = o.user_id)), null);
  return json_build_object('dibuka', n, 'berakhir', v_akhir);
end $function$;

CREATE OR REPLACE FUNCTION public.pakai_aktivasi(p_kode text)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
      continue when public._punya_program(uid, pr, v_akhir);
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
end $function$;

CREATE OR REPLACE FUNCTION public.pesan_dengan_potongan(p_produk text)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare uid uuid := auth.uid(); h public.harga_paket; p public.potongan_ulasan; r public.pesanan_potongan; v_harga int; v_pot int;
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  perform 1 from public.profiles where id = uid for update;
  if not found then raise exception 'BELUM_LOGIN'; end if;
  if p_produk is null or p_produk not in ('FULL_SKD', 'FULL_SKB', 'FULL_KOMBO', 'FULL_PSI', 'FULL_SKBPSI') then raise exception 'POTONGAN_BUKAN_FULL'; end if;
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
end $function$;

CREATE OR REPLACE FUNCTION public._cek_kartu_v2(p_program text, p_slot text, c jsonb, p_ketat boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_paket text := nullif(upper(trim(coalesce(c->>'tujuan_paket', ''))), '');
  v_beranda boolean := coalesce((c->>'beranda')::boolean, false);
  v jsonb; v_selesai timestamptz;
begin
  if v_paket is null then
    v := public._cek_kartu(p_program, p_slot, c, p_ketat);
  else
    if p_slot <> 'latihan' then raise exception 'TUJUAN_TIDAK_TERSEDIA'; end if;
    if v_paket not in ('SEMUA', 'FULL_SKD', 'FULL_SKB', 'FULL_KOMBO', 'FULL_PSI', 'FULL_SKBPSI', 'PER_TO', 'BUNDLING') then raise exception 'TUJUAN_TIDAK_TERSEDIA'; end if;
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
end $function$;

CREATE OR REPLACE FUNCTION public.admin_atur_harga(p_kode text, p_nama text, p_harga_dasar integer, p_harga_promo integer DEFAULT NULL::integer, p_promo_label text DEFAULT NULL::text, p_promo_mulai timestamp with time zone DEFAULT NULL::timestamp with time zone, p_promo_berakhir timestamp with time zone DEFAULT NULL::timestamp with time zone, p_aktif boolean DEFAULT true)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare lama public.harga_paket; baru public.harga_paket;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  select * into lama from public.harga_paket where kode = p_kode for update;
  if not found then raise exception 'PAKET_TIDAK_ADA'; end if;
  if p_harga_dasar is null or p_harga_dasar < 0 or p_harga_dasar > 100000000 then raise exception 'HARGA_TIDAK_VALID'; end if;
  if p_harga_promo is not null and (p_harga_promo < 0 or p_harga_promo >= p_harga_dasar) then raise exception 'HARGA_PROMO_TIDAK_VALID'; end if;
  if p_promo_mulai is not null and p_promo_berakhir is not null and p_promo_berakhir <= p_promo_mulai then raise exception 'PERIODE_PROMO_TIDAK_VALID'; end if;
  if coalesce(length(trim(p_nama)), 0) < 3 then raise exception 'NAMA_PAKET_TIDAK_VALID'; end if;

  -- buka/tutup penjualan Psikotes mengubah aturan akses, jadi hanya lewat Admin > Psikotes
  if p_kode = 'FULL_PSI' and coalesce(p_aktif, true) <> lama.aktif then raise exception 'ATUR_DI_PSIKOTES'; end if;
  if p_kode = 'FULL_SKBPSI' and coalesce(p_aktif, true) and not lama.aktif and (select sejak from public.psikotes_jual) is null then raise exception 'ATUR_DI_PSIKOTES'; end if;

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
end $function$;

commit;
notify pgrst, 'reload schema';
select (select count(*) from public.programs) as program, (select count(*) from public.harga_paket where kode in ('FULL_PSI', 'FULL_SKBPSI') and not aktif) as paket_baru_tertutup, (select sejak is null from public.psikotes_jual) as jual_belum_dibuka;
