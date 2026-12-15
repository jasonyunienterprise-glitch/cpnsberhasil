-- v3.21 CEK SOAL GANDA SAAT IMPORT
-- Aman dijalankan ulang. HANYA MEMBACA: tidak mengubah soal, jawaban, skor, atau ranking.
--
-- admin_cek_duplikat(paket_tujuan, soal[], ambang)
--   Membandingkan ISI soal yang akan diimport (bukan nama file Excel) dengan soal di paket lain.
--   Satu soal dianggap sama bila:
--     teks soal + pilihan jawaban (setelah dirapikan: huruf kecil, tanda baca & spasi diabaikan,
--     catatan "(Lihat gambar: …)" dibuang) sama persis ATAU mirip >= 90%,
--     DAN nama file gambarnya sama (atau keduanya tanpa gambar).
--   Untuk "mirip", semua angka di soal & pilihan wajib sama persis: soal deret "2, 4, 8, 16" dan
--   "2, 4, 8, 17" hanya beda satu angka tetapi soal yang berbeda.
--   Paket dilaporkan bila soal yang sama >= ambang (bawaan 50%) dari soal yang diimport.
--   Tidak dihitung: paket tujuan sendiri, dan paket hasil "Salin paket" yang belum pernah diimport ulang.

begin;

-- pg_trgm dipakai untuk "mirip >= 90%". Di Supabase biasanya sudah tersedia di schema extensions.
do $$ begin
  if not exists (select 1 from pg_extension where extname = 'pg_trgm') then
    create schema if not exists extensions;
    create extension pg_trgm with schema extensions;
  end if;
end $$;

-- Teks dirapikan: catatan gambar dibuang, huruf kecil, selain huruf/angka jadi satu spasi.
create or replace function public._rapikan_teks(t text) returns text language sql immutable as $$
  select btrim(regexp_replace(lower(regexp_replace(coalesce(t, ''),
    '\(\s*lihat\s+gambar\s*:[^)\n]*\)|lihat\s+gambar\s*:\s*\S+\.(png|jpe?g|webp|gif|svg)', ' ', 'gi')),
    '[^[:alnum:]]+', ' ', 'g'))
$$;

-- Sidik soal: teks soal + pilihan A..E berurutan.
create or replace function public._sidik_soal(p_soal text, p_opsi jsonb) returns text language sql immutable as $$
  select public._rapikan_teks(p_soal) || ' # ' || coalesce((
    select string_agg(public._rapikan_teks(v), ' | ' order by k)
    from jsonb_each_text(case when jsonb_typeof(p_opsi) = 'object' then p_opsi else '{}'::jsonb end) as e(k, v)
    where btrim(coalesce(v, '')) <> ''), '')
$$;

-- Nama file gambar tanpa folder & ekstensi, huruf kecil ('' bila tanpa gambar).
-- Link dan nama file saja ("SKD1 57.png") menghasilkan nilai yang sama.
create or replace function public._nama_gambar(g text) returns text language sql immutable as $$
  select lower(regexp_replace(regexp_replace(regexp_replace(regexp_replace(coalesce(btrim(g), ''),
    '[?#].*$', ''), '^.*/', ''), '%20', ' ', 'gi'), '\.[A-Za-z0-9]{2,5}$', ''))
$$;

create or replace function public.admin_cek_duplikat(p_tryout uuid, p_soal jsonb, p_ambang numeric default 0.5)
returns json language plpgsql stable security definer set search_path = public, extensions as $$
declare n int; hasil json;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  n := coalesce(jsonb_array_length(case when jsonb_typeof(p_soal) = 'array' then p_soal else '[]'::jsonb end), 0);
  if n = 0 then return json_build_object('jumlah', 0, 'paket', '[]'::json); end if;
  if n > 300 then raise exception 'TERLALU_BANYAK'; end if;

  with baru as materialized (
    select (e.i - 1)::int as baris, public._sidik_soal(e.x->>'soal', e.x->'opsi') as sidik,
           btrim(regexp_replace(public._sidik_soal(e.x->>'soal', e.x->'opsi'), '[^0-9]+', ' ', 'g')) as angka,
           public._nama_gambar(e.x->>'gambar') as gbr
    from jsonb_array_elements(p_soal) with ordinality as e(x, i)
  ),
  -- paket hasil Salin paket yang belum pernah diimport ulang setelah disalin
  salinan as materialized (
    select substr(s.entitas, 8)::uuid as id
    from public.audit_log s
    where s.aksi = 'salin_paket' and s.entitas ~ '^tryout:[0-9a-f-]{36}$'
      and not exists (select 1 from public.audit_log i where i.aksi = 'import_soal'
                        and i.entitas = s.entitas and i.waktu > s.waktu)
  ),
  lama as materialized (
    select q.id, q.tryout_id, q.nomor, q.soal, q.opsi, q.gambar,
           public._sidik_soal(q.soal, q.opsi) as sidik, public._nama_gambar(q.gambar) as gbr
    from public.questions q
    where q.tryout_id is distinct from p_tryout
      and q.tryout_id not in (select id from salinan)
  ),
  lama2 as materialized (select l.*, btrim(regexp_replace(l.sidik, '[^0-9]+', ' ', 'g')) as angka from lama l),
  cocok as (
    -- untuk tiap soal baru, satu soal paling mirip per paket
    select distinct on (l.tryout_id, b.baris) l.tryout_id, b.baris, l.id, l.nomor, l.soal, l.opsi, l.gambar,
           case when l.sidik = b.sidik then 1.0 else round(similarity(l.sidik, b.sidik)::numeric, 2) end as mirip
    from baru b join lama2 l on l.gbr = b.gbr
     and length(b.sidik) > 3
     and (l.sidik = b.sidik
          or (l.angka = b.angka and length(l.sidik) between length(b.sidik) * 0.8 and length(b.sidik) * 1.25
              and similarity(l.sidik, b.sidik) >= 0.9))
    order by l.tryout_id, b.baris, (l.sidik = b.sidik) desc, similarity(l.sidik, b.sidik) desc, l.nomor
  ),
  per_paket as (
    select c.tryout_id, count(*) as sama,
           json_agg(json_build_object('baris', c.baris, 'id', c.id, 'nomor', c.nomor, 'mirip', c.mirip,
             'soal', c.soal, 'opsi', c.opsi, 'gambar', c.gambar) order by c.baris) as daftar
    from cocok c group by c.tryout_id
    having count(*) >= ceil(n * greatest(least(coalesce(p_ambang, 0.5), 1), 0.01))
  )
  select json_build_object('jumlah', n, 'paket', coalesce(json_agg(json_build_object(
      'tryout_id', t.id, 'judul', t.judul, 'program', t.program, 'tipe', t.tipe, 'aktif', t.aktif,
      'jumlah_soal', (select count(*) from public.questions x where x.tryout_id = t.id),
      'sama', p.sama, 'persen', round(100.0 * p.sama / n), 'cocok', p.daftar)
      order by p.sama desc, t.judul), '[]'::json))
  into hasil
  from per_paket p join public.tryouts t on t.id = p.tryout_id;
  return hasil;
end $$;

revoke all on function public._rapikan_teks(text) from public, anon, authenticated;
revoke all on function public._sidik_soal(text, jsonb) from public, anon, authenticated;
revoke all on function public._nama_gambar(text) from public, anon, authenticated;
revoke all on function public.admin_cek_duplikat(uuid, jsonb, numeric) from public, anon;
grant execute on function public.admin_cek_duplikat(uuid, jsonb, numeric) to authenticated;

commit;
notify pgrst, 'reload schema';
