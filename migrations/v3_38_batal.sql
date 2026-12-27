-- Pembatalan v3.38: psikotes kembali ikut Full Akses SKB Hukum dan dua paket baru ditutup.
-- Tidak ada akses, hasil, atau laporan yang dihapus. Pembeli paket Psikotes tetap bisa membuka psikotes.
begin;
update public.harga_paket set aktif = false where kode in ('FULL_PSI', 'FULL_SKBPSI');
update public.psikotes_jual set sejak = null;

CREATE OR REPLACE FUNCTION public._aktivasi_nama(a aktivasi)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case a.produk when 'FULL_SKD' then 'Full Akses SKD' when 'FULL_SKB' then 'Full Akses SKB Hukum'
    when 'FULL_KOMBO' then 'Full Akses SKD + SKB Hukum' when 'BUNDLING' then coalesce(a.paket_nama, 'Bundling Try Out')
    else coalesce((select judul from public.tryouts where id = a.tryout_id), 'Try Out') end
$function$;

CREATE OR REPLACE FUNCTION public._aktivasi_program(a aktivasi)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case a.produk when 'FULL_SKD' then array['SKD'] when 'FULL_SKB' then array['SKB'] when 'FULL_KOMBO' then array['SKD', 'SKB'] else array[]::text[] end
$function$;

CREATE OR REPLACE FUNCTION public._aktivitas_terakhir(p_user uuid)
 RETURNS TABLE(waktu timestamp with time zone, jenis text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select w, j from (
    select max(greatest(a.mulai, coalesce(a.selesai, a.mulai))) as w, 'tryout'::text as j from public.attempts a where a.user_id = p_user and a.status <> 'diarsipkan'
    union all select max(m.selesai_at), 'materi' from public.material_progress m where m.user_id = p_user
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
    where e.user_id = p_user and e.program in ('SKB', 'PSI') and e.status = 'aktif'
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
  if p_program not in ('SKD', 'SKB') then raise exception 'TIDAK_VALID'; end if;
  if p_hari is null or p_hari < 1 or p_hari > 3650 then raise exception 'TIDAK_VALID'; end if;
  if coalesce(array_length(p_users, 1), 0) = 0 or array_length(p_users, 1) > 500 then raise exception 'TIDAK_VALID'; end if;
  v_berakhir := now() + make_interval(days => p_hari);
  foreach u in array p_users loop
    if not exists (select 1 from public.profiles where id = u) then v_lewat := v_lewat + 1; continue; end if;
    if exists (select 1 from public.entitlements where user_id = u and program = p_program and status = 'aktif'
                and mulai <= now() and (berakhir is null or berakhir >= v_berakhir)) then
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

drop function if exists public.admin_psikotes_jual(boolean);
drop function if exists public._punya_program(uuid, text, timestamptz);
drop function if exists public._program_paket(text, timestamptz);
drop function if exists public._psi_ikut_skb(timestamptz);
commit;
notify pgrst, 'reload schema';
