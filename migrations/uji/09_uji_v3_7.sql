-- Uji migrasi v3.7 (cari gambar di Storage)
\set ON_ERROR_STOP on
set client_min_messages = warning;
create or replace function pg_temp.sebagai(p uuid) returns void language sql as $$ select set_config('uji.uid', coalesce(p::text, ''), false) $$;

-- Storage tiruan (di Supabase sudah ada); dibuat di sini supaya migrasi lain tidak berubah perilaku
create schema if not exists storage;
create table if not exists storage.buckets (id text primary key, name text, public boolean not null default false);
create table if not exists storage.objects (id uuid primary key default gen_random_uuid(), bucket_id text references storage.buckets(id), name text);

\echo '32. Admin mencari gambar berdasarkan nama file; peserta ditolak'
insert into storage.buckets (id, public) values ('soal', true), ('privat', false) on conflict do nothing;
insert into storage.objects (bucket_id, name) values ('soal', 'SKD1 57.png'), ('soal', 'TO1/SKD1 58.PNG'), ('privat', 'rahasia.png');
select pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
set role authenticated;
do $$ declare h jsonb; begin
  h := public.admin_cari_gambar(array['SKD1 57.png', 'skd1 58.png', 'rahasia.png', 'tidak ada.png', '']);
  assert h->'SKD1 57.png'->>'path' = 'SKD1 57.png' and h->'SKD1 57.png'->>'bucket' = 'soal', 'akar bucket';
  assert h->'skd1 58.png'->>'path' = 'TO1/SKD1 58.PNG', 'di dalam folder, huruf besar/kecil bebas';
  assert (h->'rahasia.png'->>'publik')::boolean = false, 'bucket privat terdeteksi';
  assert not h ? 'tidak ada.png', 'file tidak ada';
end $$;
reset role;
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000c');
set role authenticated;
do $$ begin
  perform public.admin_cari_gambar(array['SKD1 57.png']);
  raise exception 'GAGAL UJI: peserta bisa mencari gambar';
exception when others then
  if sqlerrm not like '%KHUSUS_ADMIN%' then raise; end if;
end $$;
reset role;
\echo 'SEMUA UJI v3.7 LULUS'
