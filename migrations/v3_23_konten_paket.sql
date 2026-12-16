-- v3.23 EDITOR PEMASARAN PAKET (Admin → Penjualan → Harga Paket → Deskripsi & fasilitas)
-- Aman dijalankan ulang. Hanya MENAMBAH tabel dan fungsi; tidak mengubah harga, akses, transaksi, atau data peserta.
--
-- Isi kartu per produk komersial (FULL_SKD, FULL_SKB, FULL_KOMBO, PER_TO):
--   { "nama": ≤54, "label": ≤24 (opsional), "deskripsi": ≤180, "fasilitas": [{ "teks": ≤85, "tampil": bool }] (≤12) }
-- * Draf dan versi terbit disimpan terpisah. Pengunjung hanya menerima versi TERBIT (konten_paket_publik).
-- * Selama belum pernah terbit, halaman peserta memakai teks lama sebagai tampilan bawaan.
-- * Kolom versi naik setiap perubahan: simpan/terbit dengan versi lama ditolak (KONTEN_BENTROK) supaya dua admin
--   tidak saling menimpa diam-diam.
-- * Setiap terbit dicatat di konten_paket_revisi; "Ambil versi sebelumnya" menyalin revisi ke draf (bukan langsung terbit).
-- * Fasilitas hanya keterangan pemasaran: tidak memberi atau mencabut izin apa pun.
-- * Teks disimpan polos; tag HTML ditolak (KONTEN_HTML). Semua perubahan tercatat di Log Audit.
-- * Tambahan: admin_pengguna_hal(cari, offset, batas) untuk menu Pengguna lebih dari 200 akun (hanya membaca).
--   admin_pengguna lama tidak diubah.
--
-- Rollback (bila diperlukan):
--   drop function if exists public.konten_paket_publik(), public.admin_konten_paket(), public.admin_simpan_draf_konten(text, jsonb, int),
--     public.admin_terbitkan_konten(text, int), public.admin_batalkan_draf_konten(text, int), public.admin_revisi_konten(text),
--     public.admin_pulihkan_konten(text, bigint, int), public._cek_konten(jsonb, boolean),
--     public._catat_konten(text, text, jsonb), public._kunci_konten(text, int), public.admin_pengguna_hal(text, int, int);
--   drop table if exists public.konten_paket_revisi, public.konten_paket;
--   Halaman peserta otomatis kembali memakai teks bawaan.

begin;

create table if not exists public.konten_paket (
  kode        text primary key references public.harga_paket(kode) on delete cascade,
  draf        jsonb,
  terbit      jsonb,
  versi       int not null default 0,
  draf_oleh   uuid,
  draf_at     timestamptz,
  terbit_oleh uuid,
  terbit_at   timestamptz
);
create table if not exists public.konten_paket_revisi (
  id        bigserial primary key,
  kode      text not null references public.harga_paket(kode) on delete cascade,
  isi       jsonb not null,
  oleh      uuid,
  oleh_email text,
  dibuat_at timestamptz not null default now()
);
create index if not exists konten_paket_revisi_kode_idx on public.konten_paket_revisi (kode, dibuat_at desc);

alter table public.konten_paket enable row level security;
alter table public.konten_paket_revisi enable row level security;
drop policy if exists p_konten_adm on public.konten_paket;
create policy p_konten_adm on public.konten_paket for select using (public.is_admin());
drop policy if exists p_konten_rev_adm on public.konten_paket_revisi;
create policy p_konten_rev_adm on public.konten_paket_revisi for select using (public.is_admin());
revoke insert, update, delete on public.konten_paket, public.konten_paket_revisi from anon, authenticated;

-- Rapikan + periksa isi. p_terbit = true: wajib lengkap (nama, deskripsi, minimal satu fasilitas tampil).
create or replace function public._cek_konten(p jsonb, p_terbit boolean)
returns jsonb language plpgsql immutable set search_path = public as $$
declare nama text; label text; desk text; f jsonb; fas jsonb := '[]'::jsonb; teks text; n_tampil int := 0;
begin
  if p is null or jsonb_typeof(p) <> 'object' then raise exception 'KONTEN_TIDAK_VALID'; end if;
  nama  := btrim(coalesce(p->>'nama', ''));
  label := btrim(coalesce(p->>'label', ''));
  desk  := btrim(regexp_replace(coalesce(p->>'deskripsi', ''), '\s+', ' ', 'g'));
  if char_length(nama) > 54 then raise exception 'KONTEN_NAMA_PANJANG'; end if;
  if char_length(label) > 24 then raise exception 'KONTEN_LABEL_PANJANG'; end if;
  if char_length(desk) > 180 then raise exception 'KONTEN_DESKRIPSI_PANJANG'; end if;
  if coalesce(jsonb_typeof(p->'fasilitas'), 'array') <> 'array' then raise exception 'KONTEN_TIDAK_VALID'; end if;
  if jsonb_array_length(coalesce(p->'fasilitas', '[]'::jsonb)) > 12 then raise exception 'KONTEN_FASILITAS_BANYAK'; end if;
  for f in select * from jsonb_array_elements(coalesce(p->'fasilitas', '[]'::jsonb)) loop
    teks := btrim(regexp_replace(coalesce(case when jsonb_typeof(f) = 'string' then f #>> '{}' else f->>'teks' end, ''), '\s+', ' ', 'g'));
    if char_length(teks) > 85 then raise exception 'KONTEN_FASILITAS_PANJANG'; end if;
    if teks ~ '<\s*[a-zA-Z/!]' then raise exception 'KONTEN_HTML'; end if;
    fas := fas || jsonb_build_object('teks', teks, 'tampil', case when jsonb_typeof(f) = 'object' and f ? 'tampil' then coalesce((f->>'tampil')::boolean, true) else true end);
    if teks <> '' and coalesce((case when jsonb_typeof(f) = 'object' then f->>'tampil' end)::boolean, true) then n_tampil := n_tampil + 1; end if;
  end loop;
  if nama ~ '<\s*[a-zA-Z/!]' or label ~ '<\s*[a-zA-Z/!]' or desk ~ '<\s*[a-zA-Z/!]' then raise exception 'KONTEN_HTML'; end if;
  if p_terbit then
    if char_length(nama) < 3 then raise exception 'KONTEN_NAMA_KOSONG'; end if;
    if desk = '' then raise exception 'KONTEN_DESKRIPSI_KOSONG'; end if;
    if n_tampil = 0 then raise exception 'KONTEN_FASILITAS_KOSONG'; end if;
    -- fasilitas kosong tidak ikut terbit
    fas := coalesce((select jsonb_agg(x) from jsonb_array_elements(fas) x where x->>'teks' <> ''), '[]'::jsonb);
  end if;
  return jsonb_build_object('nama', nama, 'label', label, 'deskripsi', desk, 'fasilitas', fas);
end $$;

create or replace function public._catat_konten(p_aksi text, p_kode text, p_data jsonb)
returns void language sql security definer set search_path = public as $$
  insert into public.audit_log (pelaku, pelaku_email, aksi, entitas, data)
  values (auth.uid(), (select email from public.profiles where id = auth.uid()), p_aksi, 'konten_paket:' || p_kode, p_data)
$$;

-- Pengunjung: hanya versi terbit, per kode produk. Produk yang belum terbit tidak ada di sini (halaman memakai bawaan).
create or replace function public.konten_paket_publik()
returns json language sql stable security definer set search_path = public as $$
  select coalesce(json_object_agg(k.kode, k.terbit), '{}'::json)
  from public.konten_paket k join public.harga_paket h on h.kode = k.kode
  where k.terbit is not null
$$;

-- Admin: draf, terbit, versi, siapa dan kapan
create or replace function public.admin_konten_paket()
returns json language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return coalesce((select json_agg(json_build_object(
      'kode', h.kode, 'nama_internal', h.nama, 'cakupan', h.cakupan,
      'draf', k.draf, 'terbit', k.terbit, 'versi', coalesce(k.versi, 0),
      'draf_at', k.draf_at, 'draf_oleh', (select email from public.profiles where id = k.draf_oleh),
      'terbit_at', k.terbit_at, 'terbit_oleh', (select email from public.profiles where id = k.terbit_oleh),
      'revisi', (select count(*) from public.konten_paket_revisi r where r.kode = h.kode)) order by h.urutan)
    from public.harga_paket h left join public.konten_paket k on k.kode = h.kode), '[]'::json);
end $$;

-- kunci baris konten (dibuat bila belum ada) dan cocokkan versi
create or replace function public._kunci_konten(p_kode text, p_versi int)
returns public.konten_paket language plpgsql security definer set search_path = public as $$
declare r public.konten_paket;
begin
  if not exists (select 1 from public.harga_paket where kode = p_kode) then raise exception 'PAKET_TIDAK_ADA'; end if;
  insert into public.konten_paket (kode) values (p_kode) on conflict (kode) do nothing;
  select * into r from public.konten_paket where kode = p_kode for update;
  if p_versi is null or p_versi <> r.versi then raise exception 'KONTEN_BENTROK'; end if;
  return r;
end $$;

create or replace function public.admin_simpan_draf_konten(p_kode text, p_isi jsonb, p_versi int)
returns json language plpgsql security definer set search_path = public as $$
declare r public.konten_paket; v jsonb;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  v := public._cek_konten(p_isi, false);
  r := public._kunci_konten(p_kode, p_versi);
  update public.konten_paket set draf = v, versi = versi + 1, draf_oleh = auth.uid(), draf_at = now()
   where kode = p_kode returning * into r;
  perform public._catat_konten('simpan_draf_konten', p_kode, jsonb_build_object('nama', v->>'nama', 'fasilitas', jsonb_array_length(v->'fasilitas')));
  return json_build_object('kode', r.kode, 'versi', r.versi, 'draf', r.draf, 'draf_at', r.draf_at);
end $$;

-- Terbitkan draf yang tersimpan di server (bukan isi dari browser), lalu catat sebagai revisi
create or replace function public.admin_terbitkan_konten(p_kode text, p_versi int)
returns json language plpgsql security definer set search_path = public as $$
declare r public.konten_paket; v jsonb; em text;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  r := public._kunci_konten(p_kode, p_versi);
  if r.draf is null then raise exception 'KONTEN_TANPA_DRAF'; end if;
  v := public._cek_konten(r.draf, true);
  update public.konten_paket set terbit = v, draf = null, versi = versi + 1, terbit_oleh = auth.uid(), terbit_at = now()
   where kode = p_kode returning * into r;
  select email into em from public.profiles where id = auth.uid();
  insert into public.konten_paket_revisi (kode, isi, oleh, oleh_email) values (p_kode, v, auth.uid(), em);
  perform public._catat_konten('terbitkan_konten', p_kode, jsonb_build_object('nama', v->>'nama', 'label', v->>'label',
    'fasilitas_tampil', (select count(*) from jsonb_array_elements(v->'fasilitas') x where (x->>'tampil')::boolean)));
  return json_build_object('kode', r.kode, 'versi', r.versi, 'terbit', r.terbit, 'terbit_at', r.terbit_at);
end $$;

create or replace function public.admin_batalkan_draf_konten(p_kode text, p_versi int)
returns json language plpgsql security definer set search_path = public as $$
declare r public.konten_paket;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  r := public._kunci_konten(p_kode, p_versi);
  update public.konten_paket set draf = null, versi = versi + 1, draf_oleh = auth.uid(), draf_at = now() where kode = p_kode returning * into r;
  perform public._catat_konten('batalkan_draf_konten', p_kode, '{}'::jsonb);
  return json_build_object('kode', r.kode, 'versi', r.versi);
end $$;

create or replace function public.admin_revisi_konten(p_kode text)
returns json language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return coalesce((select json_agg(json_build_object('id', r.id, 'isi', r.isi, 'oleh', r.oleh_email, 'dibuat_at', r.dibuat_at) order by r.dibuat_at desc, r.id desc)
    from (select * from public.konten_paket_revisi where kode = p_kode order by dibuat_at desc, id desc limit 20) r), '[]'::json);
end $$;

-- Versi yang dipulihkan menjadi DRAF sampai diterbitkan ulang
create or replace function public.admin_pulihkan_konten(p_kode text, p_revisi bigint, p_versi int)
returns json language plpgsql security definer set search_path = public as $$
declare r public.konten_paket; v jsonb;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  select isi into v from public.konten_paket_revisi where id = p_revisi and kode = p_kode;
  if v is null then raise exception 'REVISI_TIDAK_ADA'; end if;
  r := public._kunci_konten(p_kode, p_versi);
  update public.konten_paket set draf = v, versi = versi + 1, draf_oleh = auth.uid(), draf_at = now() where kode = p_kode returning * into r;
  perform public._catat_konten('pulihkan_konten', p_kode, jsonb_build_object('revisi', p_revisi));
  return json_build_object('kode', r.kode, 'versi', r.versi, 'draf', r.draf, 'draf_at', r.draf_at);
end $$;

-- Menu Pengguna: halaman per 200 akun + jumlah total (hanya membaca; kolom sama dengan admin_pengguna)
create or replace function public.admin_pengguna_hal(p_cari text default null, p_offset int default 0, p_batas int default 200)
returns json language plpgsql stable security definer set search_path = public as $$
declare q text := nullif(btrim(coalesce(p_cari, '')), ''); b int := least(greatest(coalesce(p_batas, 200), 1), 500); o int := greatest(coalesce(p_offset, 0), 0);
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return json_build_object(
    'total', (select count(*) from public.profiles p where q is null or p.email ilike '%' || q || '%' or p.nama ilike '%' || q || '%'),
    'offset', o, 'batas', b,
    'baris', coalesce((select json_agg(row_to_json(x) order by x.created_at desc, x.id) from (
      select id, email, nama, nama_samaran, provinsi, no_wa, is_admin, created_at,
             (select count(*) from public.attempts a where a.user_id = p.id) as jumlah_to
      from public.profiles p
      where q is null or p.email ilike '%' || q || '%' or p.nama ilike '%' || q || '%'
      order by p.created_at desc, p.id offset o limit b) x), '[]'::json));
end $$;
grant execute on function public.admin_pengguna_hal(text, int, int) to authenticated;

revoke execute on function public._cek_konten(jsonb, boolean), public._catat_konten(text, text, jsonb), public._kunci_konten(text, int) from public, anon, authenticated;
grant execute on function public.konten_paket_publik() to anon, authenticated;
grant execute on function public.admin_konten_paket(), public.admin_simpan_draf_konten(text, jsonb, int), public.admin_terbitkan_konten(text, int),
  public.admin_batalkan_draf_konten(text, int), public.admin_revisi_konten(text), public.admin_pulihkan_konten(text, bigint, int) to authenticated;

commit;
