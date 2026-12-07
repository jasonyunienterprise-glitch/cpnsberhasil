-- ============================================================
--  CPNS BERHASIL — Migrasi v3.11: nilai ulang setelah koreksi kunci
--
--  admin_nilai_ulang(tryout, alasan, konfirmasi): menilai ulang
--  SEMUA hasil yang sudah selesai pada satu Try Out dengan kunci
--  dan bobot SAAT INI. Cara hitung sama persis dengan _nilai().
--  Hanya berjalan bila konfirmasi diketik 'NILAI ULANG' dan alasan
--  diisi. Skor sebelum dan sesudah disimpan per peserta, sehingga
--  bisa dibatalkan dengan admin_batal_nilai_ulang.
--  Ranking ikut berubah karena dihitung dari skor.
--
--  Migrasi ini sendiri TIDAK mengubah skor siapa pun.
--  Aman dijalankan ulang.
-- ============================================================
begin;

alter table public.attempts add column if not exists dinilai_ulang_at timestamptz;

create table if not exists public.nilai_ulang (
  id            bigint generated always as identity primary key,
  tryout_id     uuid not null references public.tryouts(id) on delete cascade,
  waktu         timestamptz not null default now(),
  oleh          uuid,
  oleh_email    text,
  alasan        text not null,
  diperiksa     int not null,
  berubah       int not null,
  lulus_berubah int not null,
  dibatalkan_at timestamptz,
  dibatalkan_oleh_email text,
  alasan_batal  text
);
create table if not exists public.nilai_ulang_detail (
  nilai_ulang_id bigint not null references public.nilai_ulang(id) on delete cascade,
  attempt_id     uuid not null references public.attempts(id) on delete cascade,
  lama           jsonb not null,
  baru           jsonb not null,
  primary key (nilai_ulang_id, attempt_id)
);
alter table public.nilai_ulang enable row level security;
alter table public.nilai_ulang_detail enable row level security;
drop policy if exists p_nilai_ulang_adm on public.nilai_ulang;
create policy p_nilai_ulang_adm on public.nilai_ulang for select using (public.is_admin());
drop policy if exists p_nilai_ulang_detail_adm on public.nilai_ulang_detail;
create policy p_nilai_ulang_detail_adm on public.nilai_ulang_detail for select using (public.is_admin());

-- Skor baru semua attempt selesai pada satu Try Out (sama dengan _nilai)
create or replace function public._skor_ulang(p_tryout uuid)
returns table (attempt_id uuid, rinci jsonb, total int, benar int, salah int, kosong int, lulus boolean)
language sql stable security definer set search_path = public as $$
  with t as (select * from public.tryouts where id = p_tryout),
  n as (
    select a.id, q.subtes, upper(a.jawaban->>q.id::text) as j, q.kunci, q.bobot,
           case when q.bobot is not null then coalesce((q.bobot->>upper(a.jawaban->>q.id::text))::int, 0)
                when a.jawaban->>q.id::text is null then 0
                when upper(a.jawaban->>q.id::text) = q.kunci then t.nilai_benar
                else t.nilai_salah end as poin
    from public.attempts a cross join t join public.questions q on q.tryout_id = a.tryout_id
    where a.tryout_id = p_tryout and a.status = 'selesai'),
  s as (select id, subtes, sum(poin)::int as poin from n group by id, subtes),
  r as (select id, jsonb_object_agg(subtes, poin) as rinci, sum(poin)::int as total from s group by id),
  c as (select id, count(*) filter (where bobot is null and j = kunci)::int as benar,
               count(*) filter (where bobot is null and j is not null and j <> coalesce(kunci, ''))::int as salah,
               count(*) filter (where j is null)::int as kosong from n group by id)
  select r.id, r.rinci, r.total, c.benar, c.salah, c.kosong,
         case when t.pg_rinci is null and t.pg_total is null then null
              else (t.pg_total is null or r.total >= t.pg_total)
               and not exists (select 1 from jsonb_each_text(coalesce(t.pg_rinci, '{}'::jsonb)) e(k, v)
                               where coalesce((r.rinci->>e.k)::int, 0) < e.v::int) end
  from r join c on c.id = r.id cross join t
$$;

create or replace function public.admin_nilai_ulang(p_tryout uuid, p_alasan text, p_konfirmasi text)
returns json language plpgsql security definer set search_path = public as $$
declare v_alasan text := trim(coalesce(p_alasan, '')); v_id bigint; v_periksa int; v_ubah int; v_lulus int;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if coalesce(p_konfirmasi, '') <> 'NILAI ULANG' then raise exception 'KONFIRMASI_SALAH'; end if;
  if char_length(v_alasan) < 5 then raise exception 'ALASAN_WAJIB'; end if;
  if char_length(v_alasan) > 500 then raise exception 'ALASAN_TERLALU_PANJANG'; end if;
  if not exists (select 1 from public.tryouts where id = p_tryout) then raise exception 'TIDAK_DITEMUKAN'; end if;
  perform 1 from public.attempts where tryout_id = p_tryout and status = 'selesai' for update;

  drop table if exists _nu;
  create temp table _nu on commit drop as
    select a.id as attempt_id,
           jsonb_build_object('rinci', a.skor_rinci, 'total', a.total, 'benar', a.benar, 'salah', a.salah, 'kosong', a.kosong, 'lulus', a.lulus) as lama,
           jsonb_build_object('rinci', s.rinci, 'total', s.total, 'benar', s.benar, 'salah', s.salah, 'kosong', s.kosong, 'lulus', s.lulus) as baru
    from public.attempts a join public._skor_ulang(p_tryout) s on s.attempt_id = a.id;
  select count(*), count(*) filter (where lama <> baru), count(*) filter (where lama->'lulus' is distinct from baru->'lulus')
    into v_periksa, v_ubah, v_lulus from _nu;
  if v_ubah = 0 then raise exception 'TIDAK_ADA_PERUBAHAN'; end if;

  insert into public.nilai_ulang (tryout_id, oleh, oleh_email, alasan, diperiksa, berubah, lulus_berubah)
  values (p_tryout, auth.uid(), (select email from public.profiles where id = auth.uid()), v_alasan, v_periksa, v_ubah, v_lulus)
  returning id into v_id;
  insert into public.nilai_ulang_detail (nilai_ulang_id, attempt_id, lama, baru)
    select v_id, attempt_id, lama, baru from _nu where lama <> baru;
  update public.attempts a set
    skor_rinci = n.baru->'rinci', skor_twk = (n.baru->'rinci'->>'TWK')::int, skor_tiu = (n.baru->'rinci'->>'TIU')::int,
    skor_tkp = (n.baru->'rinci'->>'TKP')::int, total = (n.baru->>'total')::int,
    benar = (n.baru->>'benar')::int, salah = (n.baru->>'salah')::int, kosong = (n.baru->>'kosong')::int,
    lulus = (n.baru->>'lulus')::boolean, dinilai_ulang_at = now()
  from _nu n where n.attempt_id = a.id and n.lama <> n.baru;

  perform public._catat('nilai_ulang', 'tryout:' || p_tryout,
    jsonb_build_object('id', v_id, 'diperiksa', v_periksa, 'berubah', v_ubah, 'lulus_berubah', v_lulus), v_alasan);
  return json_build_object('id', v_id, 'diperiksa', v_periksa, 'berubah', v_ubah, 'lulus_berubah', v_lulus);
end $$;

-- Batalkan penilaian ulang TERAKHIR pada Try Out itu: skor kembali ke nilai sebelum
create or replace function public.admin_batal_nilai_ulang(p_id bigint, p_alasan text)
returns json language plpgsql security definer set search_path = public as $$
declare n public.nilai_ulang; v_alasan text := trim(coalesce(p_alasan, '')); v_kembali int;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if char_length(v_alasan) < 5 then raise exception 'ALASAN_WAJIB'; end if;
  select * into n from public.nilai_ulang where id = p_id for update;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if n.dibatalkan_at is not null then raise exception 'SUDAH_DIBATALKAN'; end if;
  if exists (select 1 from public.nilai_ulang where tryout_id = n.tryout_id and id > n.id and dibatalkan_at is null) then
    raise exception 'BUKAN_YANG_TERAKHIR';
  end if;
  update public.attempts a set
    skor_rinci = d.lama->'rinci', skor_twk = (d.lama->'rinci'->>'TWK')::int, skor_tiu = (d.lama->'rinci'->>'TIU')::int,
    skor_tkp = (d.lama->'rinci'->>'TKP')::int, total = (d.lama->>'total')::int,
    benar = (d.lama->>'benar')::int, salah = (d.lama->>'salah')::int, kosong = (d.lama->>'kosong')::int,
    lulus = (d.lama->>'lulus')::boolean,
    dinilai_ulang_at = (select max(x.waktu) from public.nilai_ulang x join public.nilai_ulang_detail y on y.nilai_ulang_id = x.id
                         where y.attempt_id = a.id and x.id <> n.id and x.dibatalkan_at is null)
  from public.nilai_ulang_detail d where d.nilai_ulang_id = n.id and d.attempt_id = a.id;
  get diagnostics v_kembali = row_count;
  update public.nilai_ulang set dibatalkan_at = now(), alasan_batal = v_alasan,
         dibatalkan_oleh_email = (select email from public.profiles where id = auth.uid()) where id = n.id;
  perform public._catat('batal_nilai_ulang', 'tryout:' || n.tryout_id, jsonb_build_object('id', n.id, 'dikembalikan', v_kembali), v_alasan);
  return json_build_object('dikembalikan', v_kembali);
end $$;

create or replace function public.hasil(p_attempt uuid)
returns json language plpgsql security definer set search_path = public as $$
declare a public.attempts; t public.tryouts; v_buka boolean; v_rank json; v_jml int;
begin
  select * into a from public.attempts where id = p_attempt and (user_id = auth.uid() or public.is_admin());
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if a.status = 'berjalan' and a.batas < now() then perform public._nilai(a.id); select * into a from public.attempts where id = p_attempt; end if;
  if a.selesai is null then raise exception 'BELUM_SELESAI'; end if;
  select * into t from public.tryouts where id = a.tryout_id;
  v_buka := public._pembahasan_dibuka(t) or public.is_admin();
  select count(*) into v_jml from public.questions where tryout_id = t.id;
  if a.status = 'selesai' and public._ranking_dibuka(t) then
    select json_build_object('rnk', k.rnk, 'dari', k.n) into v_rank from (
      select x.id, rank() over (order by x.total desc, extract(epoch from x.selesai - x.mulai) asc) as rnk, count(*) over () as n
      from public.attempts x where x.tryout_id = t.id and x.status = 'selesai') k where k.id = a.id;
  end if;
  return json_build_object(
    'judul', t.judul, 'tryout_id', t.id, 'jenis', t.jenis, 'program', t.program, 'tipe', t.tipe,
    'selesai_tryout', t.selesai, 'pengumuman', t.pengumuman, 'mode_ranking', t.mode_ranking,
    'ranking_dibuka', public._ranking_dibuka(t), 'ranking', v_rank, 'status', a.status,
    'pg_rinci', t.pg_rinci, 'pg_total', t.pg_total, 'maks', public._maks(t.id),
    'nilai_benar', t.nilai_benar, 'nilai_salah', t.nilai_salah, 'jumlah_soal', v_jml,
    'skor', json_build_object('rinci', a.skor_rinci, 'total', a.total, 'lulus', a.lulus,
                              'benar', a.benar, 'salah', a.salah, 'kosong', a.kosong),
    'mulai', a.mulai, 'selesai', a.selesai,
    'pembahasan_dibuka', v_buka,
    -- waktu penilaian ulang terakhir pada Try Out ini (untuk catatan koreksi di pembahasan)
    'nilai_ulang_tryout', (select max(waktu) from public.nilai_ulang where tryout_id = t.id and dibatalkan_at is null),
    -- penilaian ulang terakhir yang mengubah skor attempt ini (bila ada dan tidak dibatalkan)
    'nilai_ulang', (select json_build_object('waktu', n.waktu, 'alasan', n.alasan,
                                             'total_lama', (d.lama->>'total')::int, 'total_baru', (d.baru->>'total')::int)
                      from public.nilai_ulang_detail d join public.nilai_ulang n on n.id = d.nilai_ulang_id
                     where d.attempt_id = a.id and n.dibatalkan_at is null order by n.waktu desc limit 1),
    'topik', (
      select coalesce(json_agg(json_build_object('subtes', z.subtes, 'topik', z.topik, 'jumlah', z.n,
                                                 'benar', z.benar, 'poin', z.poin, 'maks', z.maks)
                               order by z.subtes, z.topik), '[]'::json)
      from (
        select q.subtes, q.topik, count(*) as n,
               count(*) filter (where q.kunci is not null and upper(a.jawaban->>q.id::text) = q.kunci) as benar,
               sum(case when q.bobot is not null then coalesce((q.bobot->>upper(a.jawaban->>q.id::text))::int, 0)
                        when a.jawaban->>q.id::text is null then 0
                        when upper(a.jawaban->>q.id::text) = q.kunci then t.nilai_benar
                        else t.nilai_salah end)::int as poin,
               sum(case when q.bobot is not null then (select max(v::int) from jsonb_each_text(q.bobot) b(k, v))
                        else t.nilai_benar end)::int as maks
        from public.questions q
        where q.tryout_id = t.id and q.topik is not null
        group by q.subtes, q.topik) z),
    'soal', case when v_buka then (
      select json_agg(json_build_object('id', q.id, 'nomor', q.nomor, 'versi', q.versi,
               'subtes', q.subtes, 'topik', q.topik, 'soal', q.soal, 'gambar', q.gambar,
               'opsi', q.opsi, 'urutan_opsi', a.urutan_opsi->q.id::text,
               'kunci', q.kunci, 'bobot', q.bobot, 'pembahasan', q.pembahasan,
               'jawab', a.jawaban->>q.id::text,
               'tersimpan', exists (select 1 from public.soal_tersimpan s where s.user_id = a.user_id and s.tryout_id = t.id and s.nomor = q.nomor),
               'laporan', (select json_build_object('status', l.status, 'jenis', l.jenis, 'tanggapan', l.tanggapan)
                             from public.laporan_soal l where l.user_id = a.user_id and l.tryout_id = t.id and l.nomor = q.nomor
                             order by l.dibuat desc limit 1),
               -- koreksi setelah peserta mulai mengerjakan
               'koreksi', (select json_build_object('waktu', r.waktu, 'alasan', r.alasan, 'pengaruh_skor', r.pengaruh_skor)
                             from public.soal_riwayat r where r.tryout_id = t.id and r.nomor = q.nomor and r.waktu > a.mulai
                             order by r.waktu desc limit 1))
             order by coalesce(u.ord, 100000 + q.nomor))
      from public.questions q
      left join lateral (select ord from jsonb_array_elements_text(coalesce(a.urutan, '[]'::jsonb)) with ordinality e(qid, ord)
                         where e.qid = q.id::text) u on true
      where q.tryout_id = t.id) else null end);
end $$;

revoke execute on function public._skor_ulang(uuid) from public, anon, authenticated;
revoke execute on function public.admin_nilai_ulang(uuid, text, text) from public, anon;
revoke execute on function public.admin_batal_nilai_ulang(bigint, text) from public, anon;
grant execute on function public.admin_nilai_ulang(uuid, text, text) to authenticated;
grant execute on function public.admin_batal_nilai_ulang(bigint, text) to authenticated;
revoke insert, update, delete on public.nilai_ulang, public.nilai_ulang_detail from anon, authenticated;
grant select on public.nilai_ulang, public.nilai_ulang_detail to authenticated;

commit;
notify pgrst, 'reload schema';
