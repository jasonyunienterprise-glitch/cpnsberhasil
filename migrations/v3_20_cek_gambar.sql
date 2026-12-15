-- v3.20 PEMERIKSA GAMBAR SOAL
-- Aman dijalankan ulang. HANYA MEMBACA: tidak mengubah soal, jawaban, skor, atau ranking.
--
-- Untuk SQL Editor (melihat soal yang gambarnya tidak bisa tampil):
--   select * from public.periksa_gambar('SKD Batch 1');      -- per paket (judul, sebagian juga boleh)
--   select * from public.periksa_gambar();                    -- semua paket yang tampil ke peserta
--
-- Arti kolom "masalah":
--   file_hilang        : file tidak ada di Storage (terhapus / diganti nama / belum diupload)
--   beda_huruf         : file ada, tapi huruf besar-kecil nama file berbeda dengan link (Storage membedakannya)
--   bucket_privat      : bucket belum Public, peserta tidak bisa membuka gambarnya
--   bucket_tidak_ada   : bucket tidak ada (mis. link dari project Supabase lain)
--   bukan_link_gambar  : link halaman (Google Drive / Docs / dsb.), bukan file gambar
--   link_luar          : gambar di situs lain; tidak bisa diperiksa dari server (rawan hilang)
--   bukan_link         : isi kolom gambar bukan link (mis. hanya nama file)
-- Kolom "saran": link pengganti bila file dengan nama yang sama ditemukan di Storage.

begin;

create or replace function public._url_dekode(t text) returns text language plpgsql immutable as $$
declare b bytea := ''::bytea; i int := 1; n int := length(t); ch text;
begin
  if t is null then return null; end if;
  while i <= n loop
    ch := substr(t, i, 1);
    if ch = '%' and i + 2 <= n and substr(t, i + 1, 2) ~ '^[0-9A-Fa-f]{2}$' then
      b := b || decode(substr(t, i + 1, 2), 'hex'); i := i + 3;
    else
      b := b || convert_to(ch, 'UTF8'); i := i + 1;
    end if;
  end loop;
  return convert_from(b, 'UTF8');
exception when others then
  return t;
end $$;

create or replace function public._url_kode(t text) returns text language sql immutable as $$
  select string_agg(case when c ~ '^[A-Za-z0-9._~-]$' then c
                         else upper(regexp_replace(encode(convert_to(c, 'UTF8'), 'hex'), '(..)', '%\1', 'g')) end, '' order by i)
  from unnest(string_to_array(t, null)) with ordinality x(c, i)
$$;

-- Satu link gambar -> json { masalah (null = aman), bucket, jalur, saran }
create or replace function public._cek_gambar(p_url text)
returns jsonb language plpgsql stable security definer set search_path = public, storage as $$
declare u text := trim(coalesce(p_url, '')); m text[]; v_bucket text; v_jalur text; v_pub boolean; v_nama text; r record; v_saran text; v_dasar text;
begin
  if u = '' then return jsonb_build_object('masalah', null); end if;
  if u !~* '^https?://' then return jsonb_build_object('masalah', 'bukan_link'); end if;
  m := regexp_match(u, '^(https?://[^/]+)/storage/v1/object/public/([^/?#]+)/([^?#]+)', 'i');
  if m is null then
    if u ~* '^https?://(drive|docs)\.google\.com/|^https?://(www\.)?(dropbox\.com|onedrive\.live\.com|1drv\.ms|ibb\.co|imgur\.com/a/)' then
      return jsonb_build_object('masalah', 'bukan_link_gambar');
    end if;
    return jsonb_build_object('masalah', 'link_luar');
  end if;
  v_dasar := m[1];
  v_bucket := public._url_dekode(m[2]); v_jalur := public._url_dekode(m[3]);
  select public into v_pub from storage.buckets where id = v_bucket;
  if not found then return jsonb_build_object('masalah', 'bucket_tidak_ada', 'bucket', v_bucket, 'jalur', v_jalur); end if;
  if exists (select 1 from storage.objects where bucket_id = v_bucket and name = v_jalur) then
    if not v_pub then return jsonb_build_object('masalah', 'bucket_privat', 'bucket', v_bucket, 'jalur', v_jalur); end if;
    return jsonb_build_object('masalah', null, 'bucket', v_bucket, 'jalur', v_jalur);
  end if;
  -- file tidak ada di jalur itu: cari nama file yang sama (huruf besar-kecil diabaikan) di semua bucket
  v_nama := lower(regexp_replace(v_jalur, '^.*/', ''));
  select o.bucket_id, o.name, b.public into r
    from storage.objects o join storage.buckets b on b.id = o.bucket_id
   where lower(o.name) = v_nama or lower(o.name) like '%/' || v_nama
   order by (o.bucket_id = v_bucket and lower(o.name) = lower(v_jalur)) desc, (o.bucket_id = v_bucket) desc, b.public desc, length(o.name)
   limit 1;
  if found then
    v_saran := v_dasar || '/storage/v1/object/public/' || public._url_kode(r.bucket_id) || '/'
            || (select string_agg(public._url_kode(s), '/' order by i) from unnest(string_to_array(r.name, '/')) with ordinality x(s, i));
  end if;
  return jsonb_build_object('masalah', case when r.bucket_id = v_bucket and lower(r.name) = lower(v_jalur) then 'beda_huruf' else 'file_hilang' end,
                            'bucket', v_bucket, 'jalur', v_jalur, 'saran', v_saran, 'saran_publik', r.public);
end $$;

-- Untuk SQL Editor: daftar soal bermasalah (hanya membaca)
create or replace function public.periksa_gambar(p_judul text default null)
returns table (paket text, nomor int, kategori text, masalah text, gambar text, saran text)
language sql stable security definer set search_path = public as $$
  select t.judul, q.nomor, q.subtes, c->>'masalah', q.gambar, c->>'saran'
  from public.questions q join public.tryouts t on t.id = q.tryout_id
  cross join lateral (select public._cek_gambar(q.gambar) as c) x
  where coalesce(trim(q.gambar), '') <> ''
    and (case when p_judul is null then t.aktif else t.judul ilike '%' || p_judul || '%' end)
    and c->>'masalah' is not null
  order by t.judul, q.nomor
$$;

-- Untuk halaman admin: per paket (p_tryout) / paket aktif (null), dan/atau daftar link (p_url) sebelum disimpan.
create or replace function public.admin_cek_gambar(p_tryout uuid default null, p_url text[] default null)
returns json language plpgsql stable security definer set search_path = public as $$
declare v_url jsonb := '{}'::jsonb; u text;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if p_url is not null then
    foreach u in array p_url loop
      continue when coalesce(trim(u), '') = '' or v_url ? u;
      v_url := v_url || jsonb_build_object(u, public._cek_gambar(u));
    end loop;
    return json_build_object('url', v_url);
  end if;
  return json_build_object('soal', coalesce((
    select json_agg(json_build_object('tryout_id', t.id, 'judul', t.judul, 'program', t.program, 'tipe', t.tipe, 'aktif', t.aktif,
                                      'id', q.id, 'nomor', q.nomor, 'gambar', q.gambar, 'masalah', c->>'masalah', 'saran', c->>'saran')
                    order by t.judul, q.nomor)
    from public.questions q join public.tryouts t on t.id = q.tryout_id
    cross join lateral (select public._cek_gambar(q.gambar) as c) x
    where coalesce(trim(q.gambar), '') <> '' and (case when p_tryout is null then t.aktif else t.id = p_tryout end)
      and c->>'masalah' is not null), '[]'::json));
end $$;

revoke all on function public._url_dekode(text) from public, anon, authenticated;
revoke all on function public._url_kode(text) from public, anon, authenticated;
revoke all on function public._cek_gambar(text) from public, anon, authenticated;
revoke all on function public.periksa_gambar(text) from public, anon, authenticated;
revoke all on function public.admin_cek_gambar(uuid, text[]) from public, anon;
grant execute on function public.admin_cek_gambar(uuid, text[]) to authenticated;

commit;
notify pgrst, 'reload schema';
