-- ============================================================
--  CPNS BERHASIL — Migrasi v3.7: kolom "gambar" saat import soal
--  cukup diisi NAMA FILE (mis. "SKD1 57.png").
--  Fungsi ini mencari file tersebut di Supabase Storage (semua bucket)
--  dan mengembalikan lokasinya, supaya halaman Admin bisa membuat
--  link gambar otomatis dan memberi peringatan bila file tidak ada.
--  Khusus admin. Hanya membaca. Aman dijalankan ulang.
-- ============================================================

create or replace function public.admin_cari_gambar(p_nama text[])
returns jsonb language plpgsql stable security definer set search_path = public, storage as $$
declare hasil jsonb := '{}'::jsonb; n text; r record; jumlah int;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  foreach n in array coalesce(p_nama, '{}') loop
    continue when coalesce(trim(n), '') = '' or hasil ? n;
    select count(*) into jumlah from storage.objects o
     where lower(o.name) = lower(trim(n)) or lower(o.name) like '%/' || lower(trim(n));
    -- nama persis di akar bucket didahulukan, lalu jalur terpendek
    select o.bucket_id, o.name, b.public into r
      from storage.objects o join storage.buckets b on b.id = o.bucket_id
     where lower(o.name) = lower(trim(n)) or lower(o.name) like '%/' || lower(trim(n))
     order by (lower(o.name) = lower(trim(n))) desc, length(o.name), o.bucket_id
     limit 1;
    if found then
      hasil := hasil || jsonb_build_object(n, jsonb_build_object('bucket', r.bucket_id, 'path', r.name,
                                                                'publik', r.public, 'jumlah', jumlah));
    end if;
  end loop;
  return hasil;
end $$;

revoke execute on function public.admin_cari_gambar(text[]) from public, anon;
grant execute on function public.admin_cari_gambar(text[]) to authenticated;
