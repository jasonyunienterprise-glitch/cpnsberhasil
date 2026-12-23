-- v3.30 KETERANGAN MEMILIH TRY OUT
-- Jalankan SETELAH v3_29. Aman dijalankan ulang.
-- Satu kalimat pendek per Try Out lengkap, dihitung dari kolom topik pada soal yang sudah diupload:
-- topik mana yang porsinya lebih banyak daripada rata-rata Try Out lain di program yang sama.
-- Admin bisa menggantinya dengan teks sendiri. Isi soal tidak pernah dikirim ke peserta lewat fungsi ini.
-- Tidak mengubah soal, akses, skor, atau ranking.
-- Rollback: drop function public.keterangan_to_publik(), public.admin_keterangan_to(), public.admin_simpan_keterangan_to(uuid, text), public._keterangan_to(); drop table public.keterangan_to;
begin;

create table if not exists public.keterangan_to (
  tryout_id  uuid primary key references public.tryouts(id) on delete cascade,
  teks       text not null check (length(teks) between 3 and 110),
  diubah_at  timestamptz not null default now()
);
alter table public.keterangan_to enable row level security;
revoke all on public.keterangan_to from public, anon, authenticated;

create or replace function public._keterangan_to()
returns table (id uuid, judul text, program text, soal int, bertopik int, otomatis text, teks text)
language sql stable security definer set search_path = public as $$
  with t as (
    select t.id, t.judul, t.program, nullif(trim(t.deskripsi), '') as deskripsi, count(q.id)::int as soal, count(nullif(trim(q.topik), ''))::int as bertopik
    from public.tryouts t join public.questions q on q.tryout_id = t.id
    where t.aktif and t.tipe = 'FULL' and t.mode_akses = 'berbayar' group by t.id
  ), siap as (            -- hanya yang topiknya terisi hampir penuh yang adil dibandingkan
    select *, count(*) over (partition by program) as teman from t where bertopik >= soal * 0.8
  ), n as (
    select s.id, s.program, s.teman, lower(trim(q.topik)) as kunci, min(trim(q.topik)) as topik, count(*)::int as n
    from siap s join public.questions q on q.tryout_id = s.id and nullif(trim(q.topik), '') is not null group by 1, 2, 3, 4
  ), beda as (            -- selisih terhadap rata-rata; Try Out tanpa topik itu dihitung 0
    select n.*, n.n - (sum(n.n) over (partition by n.program, n.kunci))::numeric / n.teman as lebih from n
  ), pilih as (
    select *, row_number() over (partition by id order by lebih desc, n desc, topik) as urut from beda where teman >= 3 and n >= 3 and lebih >= 1
  ), auto as (
    select id, string_agg(topik || ' ' || n || ' soal', ', ' order by urut) as teks from pilih where urut <= 2 group by id
  )
  select t.id, t.judul, t.program, t.soal, t.bertopik,
    coalesce(a.teks,
      -- deskripsi paket dipakai hanya bila memang membedakan (tidak sama dengan Try Out lain)
      case when t.deskripsi is not null and length(t.deskripsi) <= 110 and (select count(*) from t x where x.deskripsi = t.deskripsi) = 1 then t.deskripsi end,
      case when s.teman >= 3 then 'Porsi topiknya merata' end),
    k.teks
  from t left join siap s on s.id = t.id left join auto a on a.id = t.id left join public.keterangan_to k on k.tryout_id = t.id
$$;

create or replace function public.keterangan_to_publik()
returns json language sql stable security definer set search_path = public as $$
  select coalesce(json_object_agg(id, coalesce(teks, otomatis)), '{}'::json) from public._keterangan_to() where coalesce(teks, otomatis) is not null
$$;

create or replace function public.admin_keterangan_to()
returns json language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return coalesce((select json_agg(k) from public._keterangan_to() k), '[]'::json);
end $$;

-- Teks kosong = kembali ke keterangan otomatis
create or replace function public.admin_simpan_keterangan_to(p_tryout uuid, p_teks text)
returns void language plpgsql security definer set search_path = public as $$
declare v text := nullif(trim(regexp_replace(coalesce(p_teks, ''), '\s+', ' ', 'g')), '');
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if not exists (select 1 from public.tryouts where id = p_tryout) then raise exception 'TRYOUT_TIDAK_ADA'; end if;
  if v is null then delete from public.keterangan_to where tryout_id = p_tryout;
  else
    if length(v) not between 3 and 110 then raise exception 'KETERANGAN_PANJANG'; end if;
    if v ~ '<[a-zA-Z/!]' then raise exception 'KONTEN_HTML'; end if;
    insert into public.keterangan_to (tryout_id, teks) values (p_tryout, v) on conflict (tryout_id) do update set teks = excluded.teks, diubah_at = now();
  end if;
  perform public._catat('ubah_keterangan_to', 'tryout:' || p_tryout, jsonb_build_object('teks', v), null);
end $$;

revoke all on function public._keterangan_to() from public, anon, authenticated;
revoke all on function public.keterangan_to_publik() from public;
revoke all on function public.admin_keterangan_to(), public.admin_simpan_keterangan_to(uuid, text) from public, anon;
grant execute on function public.keterangan_to_publik() to anon, authenticated;
grant execute on function public.admin_keterangan_to(), public.admin_simpan_keterangan_to(uuid, text) to authenticated;

commit;
notify pgrst, 'reload schema';

-- Hasil yang akan tampil ke peserta. Hanya membaca.
select program, judul, soal, bertopik as soal_bertopik, coalesce(teks, otomatis, '(belum ada: topik soal belum diisi)') as keterangan
from public._keterangan_to()
order by program desc, coalesce(substring(judul from '\d+')::int, 999), judul;
