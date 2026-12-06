-- =====================================================================
-- CPNS Berhasil — Migrasi v3.4: sub-materi soal + Full Akses per program
-- Jalankan SETELAH v3_3_import_soal.sql. Aman dijalankan ulang.
--
-- 1. Soal punya kolom "topik" (sub-materi), mis. TWK - Nasionalisme.
--    Tampil saat ujian, di pembahasan, dan di analisis hasil.
-- 2. Hak akses bisa diberikan per PROGRAM (Full Akses SKD / SKB Hukum):
--    membuka semua Try Out, Mini Try Out, dan materi program itu,
--    termasuk Try Out yang baru dibuat nanti, selama masa aktif.
-- 3. Admin bisa memberi Full Akses ke satu atau banyak peserta sekaligus
--    (mis. hadiah peringkat 1 sampai N Try Out gratis).
-- 4. Nama paket mengikuti teks terbaru.
-- =====================================================================
begin;

-- ---------- 1. topik soal ----------
alter table public.questions add column if not exists topik text;

-- ---------- 2. entitlement per program ----------
alter table public.entitlements add column if not exists program text references public.programs(kode);
do $$
declare c record;
begin
  -- ganti aturan "tepat satu: tryout atau kategori" menjadi "tepat satu: tryout, kategori, atau program"
  for c in select conname from pg_constraint
            where conrelid = 'public.entitlements'::regclass and contype = 'c'
              and pg_get_constraintdef(oid) ilike '%num_nonnulls%' loop
    execute format('alter table public.entitlements drop constraint %I', c.conname);
  end loop;
  alter table public.entitlements add constraint entitlements_satu_sasaran
    check (num_nonnulls(tryout_id, category_id, program) = 1);
end $$;
create index if not exists entitlements_program_idx on public.entitlements (user_id, program) where program is not null;

-- akses Try Out: per Try Out ATAU Full Akses program-nya
create or replace function public._status_akses(p_user uuid, p_tryout uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare t public.tryouts; e public.entitlements;
begin
  select * into t from public.tryouts where id = p_tryout;
  if not found then return jsonb_build_object('status', 'tidak_ada'); end if;
  if not t.aktif then return jsonb_build_object('status', 'draft'); end if;
  select * into e from public.entitlements
   where user_id = p_user and (tryout_id = p_tryout or program = t.program) and status = 'aktif'
     and mulai <= now() and (berakhir is null or berakhir > now())
   order by berakhir desc nulls first limit 1;
  if found then return jsonb_build_object('status', 'terbuka', 'sumber', e.sumber, 'berakhir', e.berakhir); end if;
  if t.mode_akses = 'gratis' then return jsonb_build_object('status', 'gratis'); end if;
  if exists (select 1 from public.entitlements where user_id = p_user and tryout_id = p_tryout and status = 'dicabut') then
    return jsonb_build_object('status', 'dicabut');
  end if;
  if exists (select 1 from public.entitlements where user_id = p_user and (tryout_id = p_tryout or program = t.program)
              and status = 'aktif' and berakhir <= now()) then
    return jsonb_build_object('status', 'kedaluwarsa',
      'berakhir', (select max(berakhir) from public.entitlements
                    where user_id = p_user and (tryout_id = p_tryout or program = t.program) and status = 'aktif'));
  end if;
  return jsonb_build_object('status', 'terkunci');
end $$;

-- akses materi: per kategori ATAU Full Akses program kategori itu
create or replace function public._akses_kategori(p_user uuid, p_category uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.entitlements e
                  where e.user_id = p_user and e.status = 'aktif'
                    and e.mulai <= now() and (e.berakhir is null or e.berakhir > now())
                    and (e.category_id = p_category
                         or e.program = (select c.program from public.categories c where c.id = p_category)))
$$;

create or replace function public.akses_saya()
returns json language plpgsql stable security definer set search_path = public as $$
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
end $$;

create or replace function public.admin_akses_peserta(p_user uuid)
returns json language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return coalesce((select json_agg(json_build_object(
      'id', e.id, 'judul', coalesce(t.judul, c.nama, 'Full Akses ' || pr.nama), 'program', coalesce(t.program, c.program, e.program), 'sumber', e.sumber,
      'mulai', e.mulai, 'berakhir', e.berakhir, 'status', e.status, 'alasan_cabut', e.alasan_cabut, 'catatan', e.catatan)
      order by e.created_at desc)
    from public.entitlements e left join public.tryouts t on t.id = e.tryout_id left join public.categories c on c.id = e.category_id
    left join public.programs pr on pr.kode = e.program
    where e.user_id = p_user), '[]'::json);
end $$;

-- ---------- 3. admin: beri Full Akses ke satu/banyak peserta ----------
-- p_users: daftar id peserta. Peserta yang sudah punya Full Akses aktif program itu
-- dengan masa berlaku sama atau lebih lama dilewati (tidak dobel).
create or replace function public.admin_beri_full_akses(p_users uuid[], p_program text, p_hari int, p_alasan text)
returns json language plpgsql security definer set search_path = public as $$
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
end $$;
revoke execute on function public.admin_beri_full_akses(uuid[], text, int, text) from public, anon;
grant execute on function public.admin_beri_full_akses(uuid[], text, int, text) to authenticated;

-- ---------- 1b. import, ambil soal, dan hasil membawa topik ----------
create or replace function public.admin_import_soal(p_tryout uuid, p_soal jsonb)
returns int language plpgsql security definer set search_path = public as $$
declare r jsonb; i int := 0;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if exists (select 1 from public.attempts where tryout_id = p_tryout and status <> 'diarsipkan') then
    raise exception 'SUDAH_ADA_PESERTA';
  end if;
  delete from public.questions where tryout_id = p_tryout;
  for r in select * from jsonb_array_elements(p_soal) loop
    i := i + 1;
    insert into public.questions (tryout_id, nomor, subtes, topik, soal, gambar, opsi, kunci, bobot, pembahasan)
    values (p_tryout, i, upper(trim(r->>'subtes')), nullif(trim(coalesce(r->>'topik', '')), ''), r->>'soal', nullif(r->>'gambar',''), r->'opsi',
            nullif(upper(r->>'kunci'),''), case when jsonb_typeof(r->'bobot') = 'object' then r->'bobot' end,
            nullif(r->>'pembahasan',''));
  end loop;
  perform public._catat('import_soal', 'tryout:' || p_tryout, jsonb_build_object('jumlah', i), null);
  return i;
end $$;

create or replace function public.ambil_soal(p_attempt uuid)
returns json language plpgsql security definer set search_path = public as $$
declare a public.attempts; t public.tryouts;
begin
  select * into a from public.attempts where id = p_attempt and user_id = auth.uid();
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if a.status = 'berjalan' and a.batas < now() then perform public._nilai(a.id); select * into a from public.attempts where id = p_attempt; end if;
  select * into t from public.tryouts where id = a.tryout_id;
  return json_build_object(
    'attempt', json_build_object('id', a.id, 'batas', a.batas, 'selesai', a.selesai, 'status', a.status,
                                 'jawaban', a.jawaban, 'ragu', a.ragu, 'jumlah_pindah_tab', a.jumlah_pindah_tab),
    'server_now', now(),
    'judul', t.judul, 'jenis', t.jenis, 'program', t.program, 'instruksi', t.instruksi,
    'soal', case when a.status <> 'berjalan' then '[]'::json else coalesce((
      select json_agg(json_build_object('id', q.id, 'subtes', q.subtes, 'topik', q.topik, 'soal', q.soal, 'gambar', q.gambar,
               'opsi', q.opsi, 'urutan_opsi', a.urutan_opsi->q.id::text)
             order by coalesce(u.ord, 100000 + q.nomor))
      from public.questions q
      left join lateral (select ord from jsonb_array_elements_text(coalesce(a.urutan, '[]'::jsonb)) with ordinality e(qid, ord)
                         where e.qid = q.id::text) u on true
      where q.tryout_id = a.tryout_id), '[]'::json) end);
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
    -- ringkasan per sub-materi (selalu ada, tanpa membuka kunci jawaban)
    'topik', (
      select coalesce(json_agg(json_build_object('subtes', z.subtes, 'topik', z.topik, 'jumlah', z.n,
                                                 'benar', z.benar, 'poin', z.poin, 'maks', z.maks)
                               order by z.subtes, z.topik), '[]'::json)
      from (
        select q.subtes, q.topik, count(*) as n,
               count(*) filter (where q.kunci is not null and upper(a.jawaban->>q.id::text) = q.kunci) as benar,
               -- sama dengan cara hitung _nilai()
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
      select json_agg(json_build_object('subtes', q.subtes, 'topik', q.topik, 'soal', q.soal, 'gambar', q.gambar,
               'opsi', q.opsi, 'urutan_opsi', a.urutan_opsi->q.id::text,
               'kunci', q.kunci, 'bobot', q.bobot, 'pembahasan', q.pembahasan,
               'jawab', a.jawaban->>q.id::text) order by coalesce(u.ord, 100000 + q.nomor))
      from public.questions q
      left join lateral (select ord from jsonb_array_elements_text(coalesce(a.urutan, '[]'::jsonb)) with ordinality e(qid, ord)
                         where e.qid = q.id::text) u on true
      where q.tryout_id = t.id) else null end);
end $$;

-- ---------- 4. nama paket ----------
update public.harga_paket set nama = 'Full Akses SKD CPNS' where kode = 'FULL_SKD' and nama = 'Full Akses SKD';
update public.harga_paket set nama = 'Paket Komplit SKD + SKB Hukum' where kode = 'FULL_KOMBO' and nama = 'Full Akses SKD + SKB Hukum';

commit;
