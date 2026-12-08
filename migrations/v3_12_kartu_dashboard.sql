-- ============================================================
--  CPNS BERHASIL — Migrasi v3.12: pengaturan kartu dashboard
--
--  Admin → Tampilan Dashboard mengatur dua kartu per program
--  (SKD, SKB): "belajar" (Rekomendasi Belajar) dan "latihan"
--  (Rekomendasi Latihan). Lapisan konfigurasi saja:
--    * mode otomatis tetap default; kartu yang belum diatur,
--      dinonaktifkan, di luar jadwal tayang, atau tujuannya sudah
--      tidak tersedia TIDAK dikirim ke peserta, sehingga dashboard
--      memakai rekomendasi otomatis seperti sebelumnya;
--    * draf dan versi terbit disimpan terpisah;
--    * gambar disimpan di bucket publik "dashboard": maks. 2 MB,
--      hanya WebP/PNG/JPEG (dibatasi oleh Storage), hanya admin
--      yang boleh mengunggah/menghapus. Ukuran & tipe file dicek
--      lagi dari metadata Storage saat kartu disimpan.
--  Tidak mengubah data peserta, skor, ranking, atau aturan akses.
--  Aman dijalankan ulang.
-- ============================================================
begin;

create table if not exists public.dashboard_kartu (
  program        text not null references public.programs(kode),
  slot           text not null check (slot in ('belajar', 'latihan')),
  draf           jsonb,
  terbit         jsonb,
  aktif          boolean not null default false,
  draf_at        timestamptz,
  draf_oleh      text,
  terbit_at      timestamptz,
  terbit_oleh    text,
  primary key (program, slot)
);
alter table public.dashboard_kartu enable row level security;
drop policy if exists p_dashboard_kartu_adm on public.dashboard_kartu;
create policy p_dashboard_kartu_adm on public.dashboard_kartu for select using (public.is_admin());
revoke insert, update, delete on public.dashboard_kartu from anon, authenticated;

-- ---------- bucket gambar ----------
do $$ begin
  if exists (select 1 from information_schema.schemata where schema_name = 'storage') then
    insert into storage.buckets (id, name, public) values ('dashboard', 'dashboard', true) on conflict (id) do nothing;
    -- batas ukuran & format ditegakkan oleh Storage (kolom ini ada di Supabase)
    if exists (select 1 from information_schema.columns where table_schema = 'storage' and table_name = 'buckets' and column_name = 'file_size_limit') then
      execute $q$update storage.buckets set public = true, file_size_limit = 2097152,
        allowed_mime_types = array['image/webp', 'image/png', 'image/jpeg'] where id = 'dashboard'$q$;
    end if;
    drop policy if exists p_dashboard_admin on storage.objects;
    create policy p_dashboard_admin on storage.objects for all to authenticated
      using (bucket_id = 'dashboard' and public.is_admin())
      with check (bucket_id = 'dashboard' and public.is_admin() and split_part(name, '/', 1) in ('skd', 'skb'));
  end if;
end $$;

-- ---------- validasi satu konfigurasi kartu ----------
-- p_ketat = true saat terbit: tujuan wajib ada & tayang, jadwal belum lewat.
create or replace function public._cek_kartu(p_program text, p_slot text, c jsonb, p_ketat boolean)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_mode text := coalesce(c->>'mode', 'otomatis');
  v_tujuan uuid; v_mulai timestamptz; v_selesai timestamptz;
  g jsonb := c->'gambar'; v_w int; v_h int; v_min_w int; v_min_h int; v_rasio numeric;
  v_ada boolean; v_size bigint; v_mime text; p text;
begin
  if p_program not in ('SKD', 'SKB') then raise exception 'PROGRAM_TIDAK_VALID'; end if;
  if p_slot not in ('belajar', 'latihan') then raise exception 'SLOT_TIDAK_VALID'; end if;
  if v_mode not in ('otomatis', 'manual') then raise exception 'MODE_TIDAK_VALID'; end if;
  if length(coalesce(c->>'label', '')) > 40 then raise exception 'LABEL_TERLALU_PANJANG'; end if;
  if length(coalesce(c->>'judul', '')) > 90 then raise exception 'JUDUL_TERLALU_PANJANG'; end if;
  if length(coalesce(c->>'deskripsi', '')) > 200 then raise exception 'DESKRIPSI_TERLALU_PANJANG'; end if;
  if length(coalesce(c->>'tombol', '')) > 28 then raise exception 'TOMBOL_TERLALU_PANJANG'; end if;

  begin
    v_tujuan := nullif(c->>'tujuan', '')::uuid;
    v_mulai := nullif(c->>'mulai', '')::timestamptz;
    v_selesai := nullif(c->>'selesai', '')::timestamptz;
  exception when others then raise exception 'DATA_KARTU_TIDAK_VALID';
  end;
  if v_mulai is not null and v_selesai is not null and v_selesai <= v_mulai then raise exception 'JADWAL_TAYANG_TIDAK_VALID'; end if;

  if v_tujuan is not null then
    if p_slot = 'belajar' then
      select true into v_ada from public.learning_materials m join public.categories k on k.id = m.category_id
       where m.id = v_tujuan and k.program = p_program and (not p_ketat or m.status = 'published');
    else
      select true into v_ada from public.tryouts t
       where t.id = v_tujuan and t.program = p_program and (not p_ketat or t.aktif);
    end if;
    if v_ada is null then raise exception 'TUJUAN_TIDAK_TERSEDIA'; end if;
  end if;

  if p_ketat and v_mode = 'manual' then
    if v_tujuan is null then raise exception 'TUJUAN_WAJIB'; end if;
    if v_selesai is not null and v_selesai <= now() then raise exception 'JADWAL_SUDAH_LEWAT'; end if;
  end if;

  if g is not null and jsonb_typeof(g) = 'object' then
    v_w := (g->>'w')::int; v_h := (g->>'h')::int;
    v_min_w := case p_slot when 'belajar' then 800 else 480 end;
    v_min_h := case p_slot when 'belajar' then 600 else 480 end;
    v_rasio := case p_slot when 'belajar' then 4.0 / 3 else 1 end;
    if v_w is null or v_h is null or v_w < v_min_w or v_h < v_min_h then raise exception 'GAMBAR_TERLALU_KECIL'; end if;
    if v_w > 4000 or v_h > 4000 or abs(v_w::numeric / v_h - v_rasio) > 0.02 then raise exception 'RASIO_GAMBAR_TIDAK_SESUAI'; end if;
    if g->>'path' is null then raise exception 'LOKASI_GAMBAR_TIDAK_VALID'; end if;
    foreach p in array array[g->>'path', g->>'kecil'] loop
      continue when p is null;   -- versi kecil (untuk HP) boleh tidak ada
      if p !~ ('^' || lower(p_program) || '/' || p_slot || '/[A-Za-z0-9._-]+\.(webp|png|jpe?g)$') then
        raise exception 'LOKASI_GAMBAR_TIDAK_VALID';
      end if;
      if exists (select 1 from information_schema.schemata where schema_name = 'storage') then
        if not exists (select 1 from storage.objects o where o.bucket_id = 'dashboard' and o.name = p) then
          raise exception 'GAMBAR_TIDAK_DITEMUKAN';
        end if;
        if exists (select 1 from information_schema.columns where table_schema = 'storage' and table_name = 'objects' and column_name = 'metadata') then
          execute 'select (metadata->>''size'')::bigint, metadata->>''mimetype'' from storage.objects where bucket_id = ''dashboard'' and name = $1'
            into v_size, v_mime using p;
          if v_size is not null and v_size > 2097152 then raise exception 'GAMBAR_TERLALU_BESAR'; end if;
          if v_mime is not null and v_mime not in ('image/webp', 'image/png', 'image/jpeg') then raise exception 'FORMAT_GAMBAR_TIDAK_VALID'; end if;
        end if;
      end if;
    end loop;
    g := jsonb_build_object('path', g->>'path', 'kecil', g->>'kecil', 'w', v_w, 'h', v_h);
  else
    g := null;
  end if;

  return jsonb_build_object(
    'mode', v_mode,
    'label', nullif(trim(coalesce(c->>'label', '')), ''),
    'judul', nullif(trim(coalesce(c->>'judul', '')), ''),
    'deskripsi', nullif(trim(coalesce(c->>'deskripsi', '')), ''),
    'tombol', nullif(trim(coalesce(c->>'tombol', '')), ''),
    'tujuan', v_tujuan, 'gambar', g, 'mulai', v_mulai, 'selesai', v_selesai);
end $$;

-- ---------- peserta: kartu manual yang sedang tayang ----------
create or replace function public.kartu_dashboard(p_program text)
returns json language sql stable security definer set search_path = public as $$
  select coalesce(json_agg(json_build_object('slot', k.slot) :: jsonb || k.terbit), '[]'::json)
  from public.dashboard_kartu k
  where auth.uid() is not null and k.program = upper(p_program) and k.aktif
    and k.terbit->>'mode' = 'manual'
    and (k.terbit->>'mulai' is null or (k.terbit->>'mulai')::timestamptz <= now())
    and (k.terbit->>'selesai' is null or (k.terbit->>'selesai')::timestamptz > now())
    and case k.slot
      when 'belajar' then exists (select 1 from public.learning_materials m join public.categories c on c.id = m.category_id
                                   where m.id = (k.terbit->>'tujuan')::uuid and m.status = 'published' and c.program = k.program)
      else exists (select 1 from public.tryouts t where t.id = (k.terbit->>'tujuan')::uuid and t.aktif and t.program = k.program)
    end
$$;

-- ---------- admin ----------
create or replace function public.admin_kartu_dashboard()
returns json language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return coalesce((select json_agg(row_to_json(k) order by k.program, k.slot) from public.dashboard_kartu k), '[]'::json);
end $$;

create or replace function public._catat_kartu(p_aksi text, p_program text, p_slot text, p_data jsonb)
returns void language sql security definer set search_path = public as $$
  insert into public.audit_log (pelaku, pelaku_email, aksi, entitas, data)
  values (auth.uid(), (select email from public.profiles where id = auth.uid()), p_aksi,
          'kartu_dashboard:' || p_program || '/' || p_slot, p_data)
$$;

create or replace function public.admin_simpan_kartu(p_program text, p_slot text, p_draf jsonb)
returns json language plpgsql security definer set search_path = public as $$
declare v jsonb; r public.dashboard_kartu; em text;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  v := public._cek_kartu(upper(p_program), p_slot, coalesce(p_draf, '{}'::jsonb), false);
  select email into em from public.profiles where id = auth.uid();
  insert into public.dashboard_kartu (program, slot, draf, draf_at, draf_oleh)
  values (upper(p_program), p_slot, v, now(), em)
  on conflict (program, slot) do update set draf = excluded.draf, draf_at = excluded.draf_at, draf_oleh = excluded.draf_oleh
  returning * into r;
  perform public._catat_kartu('simpan_draf_kartu', r.program, r.slot, v);
  return row_to_json(r);
end $$;

create or replace function public.admin_terbitkan_kartu(p_program text, p_slot text)
returns json language plpgsql security definer set search_path = public as $$
declare r public.dashboard_kartu; v jsonb; em text;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  select * into r from public.dashboard_kartu where program = upper(p_program) and slot = p_slot for update;
  if not found or r.draf is null then raise exception 'DRAF_BELUM_ADA'; end if;
  v := public._cek_kartu(r.program, r.slot, r.draf, true);
  select email into em from public.profiles where id = auth.uid();
  update public.dashboard_kartu set terbit = v, aktif = true, terbit_at = now(), terbit_oleh = em
   where program = r.program and slot = r.slot returning * into r;
  perform public._catat_kartu('terbitkan_kartu', r.program, r.slot, v);
  return row_to_json(r);
end $$;

create or replace function public.admin_nonaktifkan_kartu(p_program text, p_slot text)
returns json language plpgsql security definer set search_path = public as $$
declare r public.dashboard_kartu;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  update public.dashboard_kartu set aktif = false where program = upper(p_program) and slot = p_slot returning * into r;
  if not found then raise exception 'KARTU_TIDAK_ADA'; end if;
  perform public._catat_kartu('nonaktifkan_kartu', r.program, r.slot, null);
  return row_to_json(r);
end $$;

-- file di bucket "dashboard" yang tidak dipakai draf/terbit mana pun dan sudah > 1 jam (dihapus oleh halaman admin)
create or replace function public.admin_gambar_kartu_tak_terpakai()
returns json language plpgsql stable security definer set search_path = public as $$
declare hasil json;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if not exists (select 1 from information_schema.schemata where schema_name = 'storage') then return '[]'::json; end if;
  execute $q$
    select coalesce(json_agg(o.name), '[]'::json) from storage.objects o
    where o.bucket_id = 'dashboard'
      and coalesce(o.created_at, now() - interval '2 hours') < now() - interval '1 hour'
      and not exists (select 1 from public.dashboard_kartu k
        where o.name in (k.draf->'gambar'->>'path', k.draf->'gambar'->>'kecil', k.terbit->'gambar'->>'path', k.terbit->'gambar'->>'kecil'))$q$
    into hasil;
  return hasil;
end $$;

revoke execute on function public._cek_kartu(text, text, jsonb, boolean), public._catat_kartu(text, text, text, jsonb) from public, anon, authenticated;
revoke execute on function public.kartu_dashboard(text), public.admin_kartu_dashboard(), public.admin_simpan_kartu(text, text, jsonb),
  public.admin_terbitkan_kartu(text, text), public.admin_nonaktifkan_kartu(text, text), public.admin_gambar_kartu_tak_terpakai() from public, anon;
grant execute on function public.kartu_dashboard(text), public.admin_kartu_dashboard(), public.admin_simpan_kartu(text, text, jsonb),
  public.admin_terbitkan_kartu(text, text), public.admin_nonaktifkan_kartu(text, text), public.admin_gambar_kartu_tak_terpakai() to authenticated;

commit;
