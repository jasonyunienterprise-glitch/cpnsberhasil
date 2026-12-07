-- ============================================================
--  CPNS BERHASIL — Migrasi v3.10: laporan soal, riwayat koreksi,
--  soal tersimpan, data grafik perkembangan
--
--  1. laporan_soal: peserta melaporkan soal (kunci, teks, gambar,
--     pembahasan). Admin memproses: Baru → Ditinjau → Selesai.
--  2. Versi soal: setiap perubahan isi soal menaikkan questions.versi
--     dan dicatat di soal_riwayat (sebelum/sesudah, alasan, admin,
--     waktu). Tercatat juga bila diubah langsung lewat SQL editor.
--  3. admin_koreksi_soal: koreksi satu soal tanpa import ulang
--     (id soal tetap, jawaban peserta tetap terhubung).
--  4. admin_dampak_koreksi: HANYA MEMBACA. Menghitung berapa skor,
--     status lulus, dan peringkat yang akan berubah bila dinilai ulang
--     dengan kunci saat ini. Tidak mengubah skor apa pun.
--  5. soal_tersimpan: peserta menyimpan soal untuk dilatih ulang.
--  6. hasil() menambah id, nomor, versi, tersimpan, laporan, koreksi.
--     daftar_tryout() menambah pg_rinci dan pg_total (untuk grafik).
--
--  TIDAK mengubah _nilai, skor lama, ranking, atau aturan akses.
--  Aman dijalankan ulang.
-- ============================================================
begin;

-- ---------- 1. Versi soal + riwayat koreksi ----------
alter table public.questions add column if not exists versi int not null default 1;
alter table public.questions add column if not exists diubah_at timestamptz;

create table if not exists public.soal_riwayat (
  id            bigint generated always as identity primary key,
  question_id   uuid,                 -- tanpa FK: riwayat tetap ada walau soal diimport ulang
  tryout_id     uuid not null references public.tryouts(id) on delete cascade,
  nomor         int  not null,
  versi         int  not null,        -- versi SESUDAH perubahan
  kolom         text[] not null,
  sebelum       jsonb not null,
  sesudah       jsonb not null,
  pengaruh_skor boolean not null default false,
  alasan        text,
  oleh          uuid,
  oleh_email    text,
  waktu         timestamptz not null default now()
);
create index if not exists soal_riwayat_tryout_nomor on public.soal_riwayat (tryout_id, nomor, waktu desc);
alter table public.soal_riwayat enable row level security;
drop policy if exists p_soal_riwayat_adm on public.soal_riwayat;
create policy p_soal_riwayat_adm on public.soal_riwayat for select using (public.is_admin());

create or replace function public._riwayat_soal()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_kolom text[] := '{}'; v_seb jsonb := '{}'; v_ses jsonb := '{}'; k text;
begin
  foreach k in array array['subtes','topik','soal','gambar','opsi','kunci','bobot','pembahasan'] loop
    if (to_jsonb(old)->k) is distinct from (to_jsonb(new)->k) then
      v_kolom := v_kolom || k;
      v_seb := v_seb || jsonb_build_object(k, to_jsonb(old)->k);
      v_ses := v_ses || jsonb_build_object(k, to_jsonb(new)->k);
    end if;
  end loop;
  if cardinality(v_kolom) = 0 then return new; end if;
  new.versi := old.versi + 1;
  new.diubah_at := now();
  insert into public.soal_riwayat (question_id, tryout_id, nomor, versi, kolom, sebelum, sesudah, pengaruh_skor, alasan, oleh, oleh_email)
  values (old.id, old.tryout_id, old.nomor, new.versi, v_kolom, v_seb, v_ses,
          ('kunci' = any(v_kolom) or 'bobot' = any(v_kolom)),
          nullif(current_setting('cpns.alasan_koreksi', true), ''),
          auth.uid(), (select email from public.profiles where id = auth.uid()));
  return new;
end $$;
drop trigger if exists questions_riwayat on public.questions;
create trigger questions_riwayat before update on public.questions
  for each row execute function public._riwayat_soal();

-- ---------- 2. Laporan soal ----------
create table if not exists public.laporan_soal (
  id             uuid primary key default gen_random_uuid(),
  user_id        uuid not null references public.profiles(id) on delete cascade,
  tryout_id      uuid not null references public.tryouts(id) on delete cascade,
  question_id    uuid references public.questions(id) on delete set null,
  nomor          int  not null,
  versi          int  not null default 1,      -- versi soal saat dilaporkan
  jenis          text not null check (jenis in ('kunci','soal','gambar','pembahasan','lain')),
  catatan        text check (char_length(catatan) <= 500),
  status         text not null default 'baru' check (status in ('baru','ditinjau','selesai')),
  tanggapan      text check (char_length(tanggapan) <= 500),
  ditangani_oleh uuid,
  dibuat         timestamptz not null default now(),
  diubah         timestamptz not null default now()
);
create index if not exists laporan_soal_status on public.laporan_soal (status, dibuat desc);
create index if not exists laporan_soal_user on public.laporan_soal (user_id, tryout_id, nomor);
alter table public.laporan_soal enable row level security;
drop policy if exists p_laporan_soal_baca on public.laporan_soal;
create policy p_laporan_soal_baca on public.laporan_soal for select using (user_id = auth.uid() or public.is_admin());

create or replace function public.lapor_soal(p_question uuid, p_jenis text, p_catatan text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); q public.questions; v_cat text := nullif(trim(coalesce(p_catatan, '')), ''); v_id uuid;
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  select * into q from public.questions where id = p_question;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if not public.is_admin() and not exists (select 1 from public.attempts
      where tryout_id = q.tryout_id and user_id = uid and status <> 'diarsipkan') then
    raise exception 'TIDAK_BERHAK';
  end if;
  if p_jenis is null or p_jenis not in ('kunci','soal','gambar','pembahasan','lain') then raise exception 'JENIS_TIDAK_VALID'; end if;
  if char_length(v_cat) > 500 then raise exception 'CATATAN_TERLALU_PANJANG'; end if;
  if p_jenis = 'lain' and v_cat is null then raise exception 'CATATAN_WAJIB'; end if;

  -- laporan yang sama dan masih terbuka: perbarui catatannya, jangan dobel
  select id into v_id from public.laporan_soal
   where user_id = uid and tryout_id = q.tryout_id and nomor = q.nomor and jenis = p_jenis and status <> 'selesai'
   order by dibuat desc limit 1;
  if v_id is not null then
    update public.laporan_soal set catatan = coalesce(v_cat, catatan), diubah = now() where id = v_id;
    return v_id;
  end if;
  if (select count(*) from public.laporan_soal where user_id = uid and dibuat > now() - interval '1 day') >= 30 then
    raise exception 'TERLALU_BANYAK';
  end if;
  insert into public.laporan_soal (user_id, tryout_id, question_id, nomor, versi, jenis, catatan)
  values (uid, q.tryout_id, q.id, q.nomor, q.versi, p_jenis, v_cat) returning id into v_id;
  return v_id;
end $$;

create or replace function public.admin_laporan(p_status text default null)
returns json language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return json_build_object(
    'jumlah', (select coalesce(json_object_agg(status, n), '{}'::json) from (select status, count(*) n from public.laporan_soal group by status) x),
    'daftar', coalesce((select json_agg(row_to_json(x) order by x.dibuat desc) from (
      select l.id, l.status, l.jenis, l.catatan, l.tanggapan, l.dibuat, l.diubah, l.nomor, l.versi,
             l.tryout_id, t.judul, t.program, coalesce(q.id, q2.id) as question_id,
             coalesce(q.versi, q2.versi) as versi_kini, coalesce(q.subtes, q2.subtes) as subtes,
             left(coalesce(q.soal, q2.soal), 240) as soal,
             coalesce(nullif(p.nama, ''), p.email) as pelapor
      from public.laporan_soal l
      join public.tryouts t on t.id = l.tryout_id
      left join public.profiles p on p.id = l.user_id
      left join public.questions q on q.id = l.question_id
      left join public.questions q2 on l.question_id is null and q2.tryout_id = l.tryout_id and q2.nomor = l.nomor
      where p_status is null or l.status = p_status
      order by l.dibuat desc limit 500) x), '[]'::json));
end $$;

create or replace function public.admin_ubah_laporan(p_ids uuid[], p_status text, p_tanggapan text default null)
returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if p_status not in ('baru','ditinjau','selesai') then raise exception 'STATUS_TIDAK_VALID'; end if;
  if char_length(p_tanggapan) > 500 then raise exception 'TANGGAPAN_TERLALU_PANJANG'; end if;
  update public.laporan_soal
     set status = p_status, diubah = now(), ditangani_oleh = auth.uid(),
         tanggapan = coalesce(nullif(trim(coalesce(p_tanggapan, '')), ''), tanggapan)
   where id = any(p_ids);
  get diagnostics n = row_count;
  perform public._catat('ubah_laporan', 'laporan_soal', jsonb_build_object('jumlah', n, 'status', p_status), nullif(trim(coalesce(p_tanggapan, '')), ''));
  return n;
end $$;

-- ---------- 3. Koreksi satu soal ----------
create or replace function public.admin_koreksi_soal(p_question uuid, p_ubah jsonb, p_alasan text, p_laporan uuid[] default null)
returns json language plpgsql security definer set search_path = public as $$
declare q public.questions; n public.questions; v_alasan text := trim(coalesce(p_alasan, '')); r public.soal_riwayat; k text;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if char_length(v_alasan) < 5 then raise exception 'ALASAN_WAJIB'; end if;
  if char_length(v_alasan) > 500 then raise exception 'ALASAN_TERLALU_PANJANG'; end if;
  select * into q from public.questions where id = p_question for update;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if jsonb_typeof(p_ubah) <> 'object' then raise exception 'DATA_TIDAK_VALID'; end if;

  n := q;
  if p_ubah ? 'soal' then n.soal := trim(coalesce(p_ubah->>'soal', '')); if n.soal = '' then raise exception 'SOAL_KOSONG'; end if; end if;
  if p_ubah ? 'topik' then n.topik := nullif(trim(coalesce(p_ubah->>'topik', '')), ''); end if;
  if p_ubah ? 'gambar' then n.gambar := nullif(trim(coalesce(p_ubah->>'gambar', '')), ''); end if;
  if p_ubah ? 'pembahasan' then n.pembahasan := nullif(trim(coalesce(p_ubah->>'pembahasan', '')), ''); end if;
  if p_ubah ? 'opsi' then
    if jsonb_typeof(p_ubah->'opsi') <> 'object' then raise exception 'OPSI_TIDAK_VALID'; end if;
    select coalesce(jsonb_object_agg(key, trim(value #>> '{}')), '{}'::jsonb) into n.opsi
      from jsonb_each(p_ubah->'opsi') where key in ('A','B','C','D','E') and trim(coalesce(value #>> '{}', '')) <> '';
  end if;
  if p_ubah ? 'kunci' then n.kunci := nullif(upper(trim(coalesce(p_ubah->>'kunci', ''))), ''); end if;
  if p_ubah ? 'bobot' then n.bobot := case when jsonb_typeof(p_ubah->'bobot') = 'object' then p_ubah->'bobot' end; end if;

  -- validasi akhir
  if (select count(*) from jsonb_object_keys(n.opsi)) < 2 then raise exception 'OPSI_KURANG'; end if;
  if (select array_agg(x order by x) from jsonb_object_keys(n.opsi) x) is distinct from
     (select array_agg(x order by x) from jsonb_object_keys(q.opsi) x)
     and exists (select 1 from public.attempts where tryout_id = q.tryout_id and status <> 'diarsipkan') then
    raise exception 'HURUF_OPSI_TETAP';   -- sudah ada peserta: urutan acak opsi tersimpan per huruf
  end if;
  if n.bobot is not null then
    n.kunci := null;
    for k in select jsonb_object_keys(n.opsi) loop
      if (n.bobot->>k) is null or (n.bobot->>k) !~ '^[1-5]$' then raise exception 'BOBOT_TIDAK_VALID'; end if;
    end loop;
    select jsonb_object_agg(key, (value #>> '{}')::int) into n.bobot from jsonb_each(n.bobot) where n.opsi ? key;
  elsif n.kunci is null or not (n.opsi ? n.kunci) then
    raise exception 'KUNCI_TIDAK_VALID';
  end if;

  perform set_config('cpns.alasan_koreksi', v_alasan, true);
  update public.questions set soal = n.soal, topik = n.topik, gambar = n.gambar, pembahasan = n.pembahasan,
         opsi = n.opsi, kunci = n.kunci, bobot = n.bobot
   where id = p_question;
  perform set_config('cpns.alasan_koreksi', '', true);

  select * into r from public.soal_riwayat where question_id = p_question order by id desc limit 1;
  if r.id is null or r.versi <> q.versi + 1 then raise exception 'TIDAK_ADA_PERUBAHAN'; end if;

  if p_laporan is not null and cardinality(p_laporan) > 0 then
    update public.laporan_soal set status = 'selesai', tanggapan = left(v_alasan, 500), ditangani_oleh = auth.uid(), diubah = now()
     where id = any(p_laporan) and tryout_id = q.tryout_id and nomor = q.nomor;
  end if;
  perform public._catat('koreksi_soal', 'tryout:' || q.tryout_id,
    jsonb_build_object('nomor', q.nomor, 'versi', r.versi, 'kolom', r.kolom, 'pengaruh_skor', r.pengaruh_skor), v_alasan);
  return json_build_object('versi', r.versi, 'kolom', r.kolom, 'pengaruh_skor', r.pengaruh_skor);
end $$;

-- ---------- 4. Dampak koreksi ke skor (HANYA MEMBACA) ----------
create or replace function public.admin_dampak_koreksi(p_tryout uuid)
returns json language plpgsql stable security definer set search_path = public as $$
declare t public.tryouts; v json;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  select * into t from public.tryouts where id = p_tryout;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  with n as (   -- sama dengan cara hitung _nilai()
    select a.id, q.subtes,
           case when q.bobot is not null then coalesce((q.bobot->>upper(a.jawaban->>q.id::text))::int, 0)
                when a.jawaban->>q.id::text is null then 0
                when upper(a.jawaban->>q.id::text) = q.kunci then t.nilai_benar
                else t.nilai_salah end as poin
    from public.attempts a join public.questions q on q.tryout_id = a.tryout_id
    where a.tryout_id = p_tryout and a.status = 'selesai'),
  s as (select id, subtes, sum(poin)::int as poin from n group by id, subtes),
  r as (select id, jsonb_object_agg(subtes, poin) as rinci, sum(poin)::int as total from s group by id),
  b as (
    select a.id, coalesce(nullif(p.nama, ''), p.email) as nama, coalesce(a.total, 0) as lama, r.total as baru,
           a.skor_rinci as rinci_lama, r.rinci as rinci_baru, a.lulus as lulus_lama,
           case when t.pg_rinci is null and t.pg_total is null then null
                else (t.pg_total is null or r.total >= t.pg_total)
                 and not exists (select 1 from jsonb_each_text(coalesce(t.pg_rinci, '{}'::jsonb)) e(k, v)
                                 where coalesce((r.rinci->>e.k)::int, 0) < e.v::int) end as lulus_baru,
           extract(epoch from a.selesai - a.mulai) as durasi
    from public.attempts a join r on r.id = a.id left join public.profiles p on p.id = a.user_id),
  k as (select b.*, rank() over (order by lama desc, durasi) as rank_lama, rank() over (order by baru desc, durasi) as rank_baru from b)
  select json_build_object(
    'diperiksa', count(*),
    'skor_berubah', count(*) filter (where lama <> baru),
    'lulus_berubah', count(*) filter (where lulus_lama is distinct from lulus_baru),
    'peringkat_berubah', count(*) filter (where rank_lama <> rank_baru),
    'contoh', coalesce((select json_agg(row_to_json(z)) from (
        select nama, lama, baru, rinci_lama, rinci_baru, lulus_lama, lulus_baru, rank_lama, rank_baru from k
        where lama <> baru or lulus_lama is distinct from lulus_baru or rank_lama <> rank_baru
        order by abs(baru - lama) desc, rank_baru limit 50) z), '[]'::json))
  into v from k;
  return v;
end $$;

-- ---------- 5. Soal tersimpan ----------
create table if not exists public.soal_tersimpan (
  user_id    uuid not null references public.profiles(id) on delete cascade,
  tryout_id  uuid not null references public.tryouts(id) on delete cascade,
  nomor      int  not null,
  attempt_id uuid references public.attempts(id) on delete set null,
  dibuat     timestamptz not null default now(),
  primary key (user_id, tryout_id, nomor)
);
alter table public.soal_tersimpan enable row level security;
drop policy if exists p_soal_tersimpan_baca on public.soal_tersimpan;
create policy p_soal_tersimpan_baca on public.soal_tersimpan for select using (user_id = auth.uid());

create or replace function public.simpan_soal(p_attempt uuid, p_question uuid, p_simpan boolean default true)
returns boolean language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); a public.attempts; q public.questions;
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  select * into a from public.attempts where id = p_attempt and user_id = uid;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if a.selesai is null then raise exception 'BELUM_SELESAI'; end if;
  select * into q from public.questions where id = p_question and tryout_id = a.tryout_id;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if not coalesce(p_simpan, true) then
    delete from public.soal_tersimpan where user_id = uid and tryout_id = q.tryout_id and nomor = q.nomor;
    return false;
  end if;
  if (select count(*) from public.soal_tersimpan where user_id = uid) >= 500 then raise exception 'BATAS_TERSIMPAN'; end if;
  insert into public.soal_tersimpan (user_id, tryout_id, nomor, attempt_id) values (uid, q.tryout_id, q.nomor, a.id)
  on conflict (user_id, tryout_id, nomor) do update set attempt_id = excluded.attempt_id;
  return true;
end $$;

create or replace function public.soal_tersimpan_saya()
returns json language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  return coalesce((select json_agg(row_to_json(x) order by x.disimpan desc) from (
    select s.dibuat as disimpan, s.tryout_id, s.attempt_id, t.judul, t.program, q.id, q.nomor, q.versi, q.subtes, q.topik,
           q.soal, q.gambar, q.opsi, (public._pembahasan_dibuka(t) or public.is_admin()) as pembahasan_dibuka,
           case when public._pembahasan_dibuka(t) or public.is_admin() then q.kunci end as kunci,
           case when public._pembahasan_dibuka(t) or public.is_admin() then q.bobot end as bobot,
           case when public._pembahasan_dibuka(t) or public.is_admin() then q.pembahasan end as pembahasan,
           a.jawaban->>q.id::text as jawab, a.urutan_opsi->q.id::text as urutan_opsi
    from public.soal_tersimpan s
    join public.tryouts t on t.id = s.tryout_id
    join public.questions q on q.tryout_id = s.tryout_id and q.nomor = s.nomor
    left join public.attempts a on a.id = s.attempt_id
    where s.user_id = uid) x), '[]'::json);
end $$;

-- ---------- 6. hasil(): tambah id, nomor, versi, tersimpan, laporan, koreksi ----------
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

-- ---------- 7. daftar_tryout(): tambah nilai minimal untuk grafik ----------
create or replace function public.daftar_tryout(p_program text default null)
returns json language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  perform public._nilai(a.id) from public.attempts a
    where a.user_id = uid and a.status = 'berjalan' and a.batas < now();
  return coalesce((
    select json_agg(x order by x.pakai_jadwal, x.mulai desc) from (
      select t.id, t.judul, t.deskripsi, t.jenis, t.program, t.tipe, t.mode_akses, t.mode_ranking, t.pakai_jadwal,
             t.mulai, t.selesai, t.pengumuman, t.durasi_menit, t.perlu_voucher, t.pembahasan, t.instruksi,
             (select count(*) from public.questions q where q.tryout_id = t.id) as jumlah_soal,
             s.v->>'status' as status_akses,
             s.v->>'berakhir' as akses_berakhir,
             (s.v->>'status' in ('terbuka', 'gratis')) as punya_akses,
             public._ranking_dibuka(t) as ranking_dibuka,
             a.id as attempt_id, a.batas as attempt_batas, a.selesai as attempt_selesai, a.total, a.skor_rinci, a.lulus,
             t.pg_rinci, t.pg_total
      from public.tryouts t
      cross join lateral (select public._status_akses(uid, t.id) as v) s
      left join public.attempts a on a.tryout_id = t.id and a.user_id = uid and a.status <> 'diarsipkan'
      where (t.aktif or a.id is not null) and (p_program is null or t.program = p_program)
    ) x), '[]'::json);
end $$;

-- ---------- Hak akses ----------
revoke execute on function public._riwayat_soal() from public, anon, authenticated;
revoke execute on function public.lapor_soal(uuid, text, text) from public, anon;
revoke execute on function public.admin_laporan(text) from public, anon;
revoke execute on function public.admin_ubah_laporan(uuid[], text, text) from public, anon;
revoke execute on function public.admin_koreksi_soal(uuid, jsonb, text, uuid[]) from public, anon;
revoke execute on function public.admin_dampak_koreksi(uuid) from public, anon;
revoke execute on function public.simpan_soal(uuid, uuid, boolean) from public, anon;
revoke execute on function public.soal_tersimpan_saya() from public, anon;
grant execute on function public.lapor_soal(uuid, text, text) to authenticated;
grant execute on function public.admin_laporan(text) to authenticated;
grant execute on function public.admin_ubah_laporan(uuid[], text, text) to authenticated;
grant execute on function public.admin_koreksi_soal(uuid, jsonb, text, uuid[]) to authenticated;
grant execute on function public.admin_dampak_koreksi(uuid) to authenticated;
grant execute on function public.simpan_soal(uuid, uuid, boolean) to authenticated;
grant execute on function public.soal_tersimpan_saya() to authenticated;
revoke insert, update, delete on public.laporan_soal, public.soal_tersimpan, public.soal_riwayat from anon, authenticated;
grant select on public.laporan_soal, public.soal_tersimpan, public.soal_riwayat to authenticated;

commit;
notify pgrst, 'reload schema';
