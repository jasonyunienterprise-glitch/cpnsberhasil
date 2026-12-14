-- v3.18 LIVE ACTIVITY (Admin → Live Activity)
-- Aman dijalankan ulang. Tidak mengubah hasil ujian, skor, ranking, atau jawaban peserta.
--
-- Isi:
--   * live_atur       : ambang peringatan (90 dtk, 3 mnt, sisa 5 mnt), interval sinyal, retensi 30 hari.
--   * live_sesi       : satu baris per sesi ujian: sinyal terakhir, aktivitas terakhir, nomor soal terakhir dibuka, kondisi.
--   * live_jejak      : materi / pembahasan yang terakhir dibuka tiap peserta (aktivitas yang teramati saja).
--   * live_riwayat    : riwayat penting (mulai, koneksi belum terkonfirmasi, pulih, submit, gagal submit, ditangani).
--   * live_peringatan : satu peringatan per kejadian & jenis gangguan per sesi; status penanganan & status kirim terpisah.
--   * Fungsi peserta  : live_sinyal, live_lapor_submit_gagal, live_jejak (hanya untuk sesi/konten miliknya).
--   * Fungsi admin    : admin_live, admin_live_detail, admin_live_tangani (khusus admin).
--   * live_evaluasi   : deteksi gangguan di server. Dijadwalkan tiap menit lewat pg_cron (bila tersedia),
--                       dan juga dijalankan setiap kali admin membuka Live Activity.
--
-- WhatsApp: BELUM diaktifkan (keputusan pemilik: dashboard saja dulu). Status kirim tiap peringatan
-- tercatat "tidak_aktif"; kolom & ambang 3 menit / sisa 5 menit sudah disiapkan untuk diaktifkan nanti.
-- Tidak ada perekaman layar, clipboard, atau ketikan. Hanya aktivitas di dalam website.

begin;

-- ---------- 1. Pengaturan ----------
create table if not exists public.live_atur (
  id                 int primary key default 1 check (id = 1),
  tunda_detik        int not null default 90,    -- tanpa sinyal -> "Koneksi belum terkonfirmasi"
  mendesak_detik     int not null default 180,   -- tanpa sinyal -> mendesak (calon WhatsApp)
  sisa_kritis_detik  int not null default 300,   -- sisa waktu <= 5 menit -> mendesak lebih awal
  sinyal_detik       int not null default 30,    -- interval sinyal dari perangkat peserta
  aktif_menit        int not null default 10,    -- jendela "sedang buka materi/pembahasan"
  pulih_menit        int not null default 5,     -- label "Koneksi pulih" tampil selama ini
  retensi_hari       int not null default 30,
  wa_aktif           boolean not null default false,
  bersih_at          timestamptz not null default now()
);
insert into public.live_atur (id) values (1) on conflict (id) do nothing;

-- ---------- 2. Tabel ----------
create table if not exists public.live_sesi (
  attempt_id      uuid primary key references public.attempts(id) on delete cascade,
  user_id         uuid not null references public.profiles(id) on delete cascade,
  tryout_id       uuid not null references public.tryouts(id) on delete cascade,
  sinyal_at       timestamptz,                  -- sinyal koneksi terakhir yang DITERIMA server (waktu server)
  aktif_at        timestamptz,                  -- aktivitas bermakna terakhir (pindah soal, menjawab, menggulir)
  nomor           int,                          -- nomor soal terakhir dibuka (informasi navigasi)
  kondisi         text not null default 'jalan' check (kondisi in ('jalan', 'tunda', 'pulih', 'gagal', 'selesai')),
  kondisi_at      timestamptz not null default now(),
  submit_gagal_at timestamptz
);
create index if not exists live_sesi_kondisi_idx on public.live_sesi (kondisi);
create index if not exists live_sesi_user_idx on public.live_sesi (user_id);

create table if not exists public.live_jejak (
  user_id    uuid not null references public.profiles(id) on delete cascade,
  jenis      text not null check (jenis in ('materi', 'pembahasan')),
  ref_id     uuid not null,                     -- id materi / id sesi (attempt) yang pembahasannya dibuka
  judul      text,
  bagian     text,                              -- materi: halaman PDF bila ada
  nomor      int,                               -- pembahasan: nomor soal yang sedang tampil
  topik      text,
  tryout_id  uuid references public.tryouts(id) on delete cascade,
  mulai_at   timestamptz not null default now(),
  waktu      timestamptz not null default now(),
  primary key (user_id, jenis)
);
create index if not exists live_jejak_waktu_idx on public.live_jejak (waktu);

create table if not exists public.live_riwayat (
  id         bigserial primary key,
  attempt_id uuid references public.attempts(id) on delete cascade,
  user_id    uuid references public.profiles(id) on delete cascade,
  jenis      text not null,
  data       jsonb,
  waktu      timestamptz not null default now()
);
create index if not exists live_riwayat_attempt_idx on public.live_riwayat (attempt_id, waktu);
create index if not exists live_riwayat_waktu_idx on public.live_riwayat (waktu);

create table if not exists public.live_peringatan (
  id              uuid primary key default gen_random_uuid(),
  attempt_id      uuid not null references public.attempts(id) on delete cascade,
  jenis           text not null check (jenis in ('koneksi', 'submit')),
  dibuat          timestamptz not null default now(),
  sisa_detik      int,                          -- sisa waktu saat peringatan dibuat
  progres         int,                          -- jawaban tersimpan saat peringatan dibuat
  total_soal      int,
  mendesak_at     timestamptz,                  -- melewati ambang 3 menit / sisa <= 5 menit
  selesai_at      timestamptz,                  -- kejadian berakhir (pulih, submit berhasil, waktu habis)
  selesai_alasan  text check (selesai_alasan in ('pulih', 'submit_berhasil', 'sesi_berakhir')),
  ditangani_at    timestamptz,
  ditangani_oleh  uuid references public.profiles(id) on delete set null,
  ditangani_email text,
  status_kirim    text not null default 'tidak_aktif'
                  check (status_kirim in ('tidak_aktif', 'menunggu', 'terkirim', 'gagal', 'dibatalkan'))
);
-- satu kejadian terbuka per sesi & jenis; kejadian baru hanya setelah yang lama berakhir
create unique index if not exists live_peringatan_terbuka_uq on public.live_peringatan (attempt_id, jenis) where selesai_at is null;
create index if not exists live_peringatan_antre_idx on public.live_peringatan (dibuat) where ditangani_at is null;

-- hanya lewat fungsi; peserta & admin tidak membaca tabel langsung
alter table public.live_atur enable row level security;
alter table public.live_sesi enable row level security;
alter table public.live_jejak enable row level security;
alter table public.live_riwayat enable row level security;
alter table public.live_peringatan enable row level security;
revoke all on public.live_atur, public.live_sesi, public.live_jejak, public.live_riwayat, public.live_peringatan from anon, authenticated;

-- sesi yang sedang berjalan saat migrasi: dibuatkan baris (tanpa sinyal -> tidak dievaluasi sampai perangkat mengirim sinyal)
insert into public.live_sesi (attempt_id, user_id, tryout_id)
select id, user_id, tryout_id from public.attempts where status = 'berjalan'
on conflict (attempt_id) do nothing;

-- ---------- 3. Skor sementara (aturan sama persis dengan _nilai, tanpa mengubah apa pun) ----------
create or replace function public._skor_sementara(p_attempt uuid)
returns json language sql stable security definer set search_path = public as $$
  with a as (select * from public.attempts where id = p_attempt),
  t as (select t.* from public.tryouts t join a on a.tryout_id = t.id),
  n as (
    select q.subtes, upper(a.jawaban->>q.id::text) as j, q.kunci, q.bobot,
           case
             when q.bobot is not null then coalesce((q.bobot->>upper(a.jawaban->>q.id::text))::int, 0)
             when a.jawaban->>q.id::text is null then 0
             when upper(a.jawaban->>q.id::text) = q.kunci then t.nilai_benar
             else t.nilai_salah end as poin
    from a cross join t join public.questions q on q.tryout_id = a.tryout_id)
  select json_build_object(
    'rinci', (select coalesce(jsonb_object_agg(subtes, s), '{}'::jsonb) from (select subtes, sum(poin)::int s from n group by subtes) x),
    'total', coalesce(sum(poin), 0)::int,
    'benar', count(*) filter (where bobot is null and j = kunci),
    'salah', count(*) filter (where bobot is null and j is not null and j <> coalesce(kunci, '')),
    'kosong', count(*) filter (where j is null),
    'terisi', count(*) filter (where j is not null),
    'jumlah_soal', count(*))
  from n
$$;

-- ---------- 4. Pencatatan otomatis dari tabel attempts (mulai, submit, reset) ----------
-- Dibungkus penanganan galat: pencatatan Live Activity TIDAK BOLEH menggagalkan ujian.
create or replace function public._live_attempt()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  begin
    if tg_op = 'INSERT' then
      insert into public.live_sesi (attempt_id, user_id, tryout_id) values (new.id, new.user_id, new.tryout_id)
      on conflict (attempt_id) do nothing;
      insert into public.live_riwayat (attempt_id, user_id, jenis, data)
      values (new.id, new.user_id, 'mulai', jsonb_build_object('batas', new.batas));
    elsif old.status = 'berjalan' and new.status = 'selesai' then
      update public.live_sesi set kondisi = 'selesai', kondisi_at = now() where attempt_id = new.id;
      update public.live_peringatan set selesai_at = now(),
             selesai_alasan = case when jenis = 'submit' then 'submit_berhasil' else 'sesi_berakhir' end,
             status_kirim = case when status_kirim = 'menunggu' then 'dibatalkan' else status_kirim end
      where attempt_id = new.id and selesai_at is null;
      insert into public.live_riwayat (attempt_id, user_id, jenis, data)
      values (new.id, new.user_id, 'submit', jsonb_build_object('total', new.total, 'waktu_habis', new.selesai >= new.batas));
    elsif old.status <> 'diarsipkan' and new.status = 'diarsipkan' then
      update public.live_peringatan set selesai_at = now(), selesai_alasan = 'sesi_berakhir',
             status_kirim = case when status_kirim = 'menunggu' then 'dibatalkan' else status_kirim end
      where attempt_id = new.id and selesai_at is null;
      delete from public.live_sesi where attempt_id = new.id;
    end if;
  exception when others then
    raise warning 'live_activity: %', sqlerrm;
  end;
  return null;
end $$;
drop trigger if exists attempts_live on public.attempts;
create trigger attempts_live after insert or update of status on public.attempts
  for each row execute function public._live_attempt();

-- ---------- 5. Fungsi peserta ----------
-- Sinyal berkala dari halaman ujian. p_aktif = ada aktivitas bermakna sejak sinyal sebelumnya.
-- Event terlambat (sesudah submit / waktu habis) diabaikan dan tidak menimpa kondisi yang lebih baru.
create or replace function public.live_sinyal(p_attempt uuid, p_nomor int default null, p_aktif boolean default false)
returns json language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); a public.attempts; s public.live_sesi; c public.live_atur; v_n int; v_lama int; v_tutup int;
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  select * into a from public.attempts where id = p_attempt and user_id = uid;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  select * into c from public.live_atur where id = 1;
  if a.status <> 'berjalan' or now() > a.batas + interval '15 seconds' then
    return json_build_object('dicatat', false, 'status', a.status, 'server_now', now(), 'interval', c.sinyal_detik);
  end if;
  insert into public.live_sesi (attempt_id, user_id, tryout_id) values (a.id, a.user_id, a.tryout_id) on conflict (attempt_id) do nothing;
  select * into s from public.live_sesi where attempt_id = p_attempt for update;
  select count(*) into v_n from public.questions where tryout_id = a.tryout_id;
  update public.live_sesi set
    sinyal_at = now(),
    aktif_at  = case when p_aktif then now() else coalesce(aktif_at, now()) end,
    nomor     = case when p_nomor between 1 and v_n then p_nomor else nomor end,
    kondisi   = case when kondisi = 'tunda' then 'pulih' else kondisi end,
    kondisi_at = case when kondisi = 'tunda' then now() else kondisi_at end
  where attempt_id = p_attempt;
  update public.live_peringatan set selesai_at = now(), selesai_alasan = 'pulih',
         status_kirim = case when status_kirim = 'menunggu' then 'dibatalkan' else status_kirim end
  where attempt_id = p_attempt and jenis = 'koneksi' and selesai_at is null;
  get diagnostics v_tutup = row_count;
  if s.kondisi = 'tunda' or v_tutup > 0 then
    v_lama := extract(epoch from now() - s.sinyal_at)::int;
    insert into public.live_riwayat (attempt_id, user_id, jenis, data)
    values (p_attempt, uid, 'pulih', jsonb_build_object('tanpa_sinyal_detik', v_lama));
  end if;
  return json_build_object('dicatat', true, 'status', a.status, 'server_now', now(), 'interval', c.sinyal_detik);
end $$;

-- Dipanggil perangkat setelah percobaan ulang submit habis (dan lagi saat tersambung kembali).
-- Server memeriksa status resmi dulu: sesi yang sudah selesai tidak menghasilkan peringatan.
create or replace function public.live_lapor_submit_gagal(p_attempt uuid)
returns json language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); a public.attempts; v_baru boolean := false; v_id uuid;
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  select * into a from public.attempts where id = p_attempt and user_id = uid;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if a.status <> 'berjalan' then return json_build_object('peringatan', false, 'status', a.status); end if;
  insert into public.live_sesi (attempt_id, user_id, tryout_id) values (a.id, a.user_id, a.tryout_id) on conflict (attempt_id) do nothing;
  update public.live_sesi set kondisi = 'gagal', kondisi_at = case when kondisi = 'gagal' then kondisi_at else now() end,
         submit_gagal_at = coalesce(submit_gagal_at, now()), sinyal_at = now()
  where attempt_id = p_attempt;
  insert into public.live_peringatan (attempt_id, jenis, sisa_detik, progres, total_soal, mendesak_at)
  values (p_attempt, 'submit', greatest(0, extract(epoch from a.batas - now()))::int,
          (select count(*) from jsonb_object_keys(coalesce(a.jawaban, '{}'::jsonb))),
          (select count(*) from public.questions where tryout_id = a.tryout_id), now())
  on conflict (attempt_id, jenis) where selesai_at is null do nothing
  returning id into v_id;
  if v_id is not null then
    v_baru := true;
    insert into public.live_riwayat (attempt_id, user_id, jenis, data) values (p_attempt, uid, 'submit_gagal', null);
  end if;
  return json_build_object('peringatan', true, 'baru', v_baru, 'status', a.status);
end $$;

-- Materi / pembahasan yang sedang dibuka. Hanya konten yang sah bagi peserta. Ditulis paling sering tiap 15 detik.
create or replace function public.live_jejak(p_jenis text, p_ref uuid, p_bagian text default null, p_nomor int default null, p_soal uuid default null)
returns json language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); j public.live_jejak; m public.learning_materials; a public.attempts; t public.tryouts;
        v_judul text; v_bagian text := left(nullif(trim(coalesce(p_bagian, '')), ''), 60); v_topik text; v_nomor int; v_try uuid;
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  if p_jenis = 'materi' then
    select * into m from public.learning_materials where id = p_ref and status = 'published';
    if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
    if not (m.gratis or public.is_admin() or public._akses_kategori(uid, m.category_id)) then raise exception 'MATERI_TERKUNCI'; end if;
    v_judul := m.judul;
  elsif p_jenis = 'pembahasan' then
    select * into a from public.attempts where id = p_ref and user_id = uid and status = 'selesai';
    if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
    select * into t from public.tryouts where id = a.tryout_id;
    if not (public._pembahasan_dibuka(t) or public.is_admin()) then raise exception 'PEMBAHASAN_BELUM_DIBUKA'; end if;
    v_judul := t.judul; v_try := t.id;
    if p_nomor between 1 and (select count(*) from public.questions where tryout_id = t.id) then v_nomor := p_nomor; end if;
    if p_soal is not null then select topik into v_topik from public.questions where id = p_soal and tryout_id = t.id; end if;
    v_bagian := null;
  else
    raise exception 'TIDAK_VALID';
  end if;
  select * into j from public.live_jejak where user_id = uid and jenis = p_jenis;
  if found and j.ref_id = p_ref and j.bagian is not distinct from v_bagian and j.nomor is not distinct from v_nomor
     and j.waktu > now() - interval '15 seconds' then
    return json_build_object('dicatat', false);
  end if;
  insert into public.live_jejak (user_id, jenis, ref_id, judul, bagian, nomor, topik, tryout_id, mulai_at, waktu)
  values (uid, p_jenis, p_ref, v_judul, v_bagian, v_nomor, v_topik, v_try, now(), now())
  on conflict (user_id, jenis) do update set
    judul = excluded.judul, bagian = excluded.bagian, nomor = excluded.nomor, topik = excluded.topik, tryout_id = excluded.tryout_id,
    mulai_at = case when live_jejak.ref_id = excluded.ref_id then live_jejak.mulai_at else now() end,
    ref_id = excluded.ref_id, waktu = now();
  if not found or j.ref_id is distinct from p_ref then
    insert into public.live_riwayat (attempt_id, user_id, jenis, data)
    values (case when p_jenis = 'pembahasan' then p_ref end, uid, p_jenis, jsonb_build_object('ref', p_ref, 'judul', v_judul));
  end if;
  return json_build_object('dicatat', true);
end $$;

-- ---------- 6. Deteksi gangguan di server ----------
create or replace function public.live_bersihkan()
returns void language plpgsql security definer set search_path = public as $$
declare c public.live_atur;
begin
  select * into c from public.live_atur where id = 1;
  delete from public.live_riwayat where waktu < now() - make_interval(days => c.retensi_hari);
  delete from public.live_jejak where waktu < now() - make_interval(days => c.retensi_hari);
  delete from public.live_peringatan where dibuat < now() - make_interval(days => c.retensi_hari) and selesai_at is not null;
  delete from public.live_sesi s using public.attempts a
   where a.id = s.attempt_id and a.status <> 'berjalan' and s.kondisi_at < now() - make_interval(days => c.retensi_hari);
  update public.live_atur set bersih_at = now() where id = 1;
end $$;

create or replace function public.live_evaluasi()
returns int language plpgsql security definer set search_path = public as $$
declare c public.live_atur; r record; v_id uuid; n int := 0;
begin
  -- job ganda (cron + admin bersamaan): hanya satu yang jalan, yang lain langsung selesai
  if not pg_try_advisory_xact_lock(hashtext('public.live_evaluasi')) then return 0; end if;
  select * into c from public.live_atur where id = 1;

  -- a) kejadian koneksi pada sesi yang sudah berakhir menurut status resmi: hentikan
  update public.live_peringatan p set selesai_at = now(), selesai_alasan = 'sesi_berakhir',
         status_kirim = case when p.status_kirim = 'menunggu' then 'dibatalkan' else p.status_kirim end
  from public.attempts a
  where a.id = p.attempt_id and p.jenis = 'koneksi' and p.selesai_at is null and (a.status <> 'berjalan' or a.batas < now());
  update public.live_sesi s set kondisi = 'jalan', kondisi_at = now()
  from public.attempts a where a.id = s.attempt_id and s.kondisi = 'tunda' and a.status = 'berjalan' and a.batas < now();

  -- b) sesi berlangsung tanpa sinyal >= ambang: satu peringatan per kejadian
  for r in
    select s.attempt_id, s.user_id, s.sinyal_at, s.kondisi, a.batas, a.jawaban, a.tryout_id
    from public.live_sesi s join public.attempts a on a.id = s.attempt_id
    where a.status = 'berjalan' and a.batas > now() and s.sinyal_at is not null
      and s.sinyal_at < now() - make_interval(secs => c.tunda_detik)
  loop
    insert into public.live_peringatan (attempt_id, jenis, sisa_detik, progres, total_soal)
    values (r.attempt_id, 'koneksi', greatest(0, extract(epoch from r.batas - now()))::int,
            (select count(*) from jsonb_object_keys(coalesce(r.jawaban, '{}'::jsonb))),
            (select count(*) from public.questions where tryout_id = r.tryout_id))
    on conflict (attempt_id, jenis) where selesai_at is null do nothing
    returning id into v_id;
    if v_id is not null then
      n := n + 1;
      insert into public.live_riwayat (attempt_id, user_id, jenis, data)
      values (r.attempt_id, r.user_id, 'tunda', jsonb_build_object('sinyal_terakhir', r.sinyal_at));
    end if;
    if r.kondisi in ('jalan', 'pulih') then
      update public.live_sesi set kondisi = 'tunda', kondisi_at = now() where attempt_id = r.attempt_id;
    end if;
  end loop;

  -- c) mendesak: tanpa sinyal >= 3 menit, atau >= 90 dtk dengan sisa waktu <= 5 menit (calon WhatsApp)
  update public.live_peringatan p set mendesak_at = now(),
         status_kirim = case when c.wa_aktif and p.ditangani_at is null then 'menunggu' else p.status_kirim end
  from public.live_sesi s join public.attempts a on a.id = s.attempt_id
  where p.attempt_id = s.attempt_id and p.jenis = 'koneksi' and p.selesai_at is null and p.mendesak_at is null
    and (s.sinyal_at < now() - make_interval(secs => c.mendesak_detik)
         or a.batas - now() <= make_interval(secs => c.sisa_kritis_detik));

  if c.bersih_at < now() - interval '1 day' then perform public.live_bersihkan(); end if;
  return n;
end $$;

-- ---------- 7. Fungsi admin ----------
-- Daftar + ringkasan + antrean peringatan. Filter (semua opsional):
--   cari, aktivitas (ujian|materi|pembahasan|perhatian|selesai), program (SKD|SKB), tipe (FULL|MINI), tryout, kondisi,
--   halaman (mulai 1), per_halaman (maks 100).
create or replace function public.admin_live(p_filter jsonb default '{}'::jsonb)
returns json language plpgsql security definer set search_path = public as $$
declare c public.live_atur; f jsonb := coalesce(p_filter, '{}'::jsonb);
        v_cari text := lower(nullif(trim(coalesce(f->>'cari', '')), '')); v_akt text := nullif(f->>'aktivitas', '');
        v_prog text := nullif(f->>'program', ''); v_tipe text := nullif(f->>'tipe', ''); v_to uuid := nullif(f->>'tryout', '')::uuid;
        v_kond text := nullif(f->>'kondisi', ''); v_hal int := greatest(1, coalesce((f->>'halaman')::int, 1));
        v_per int := least(100, greatest(5, coalesce((f->>'per_halaman')::int, 20))); v_hasil json;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  perform public.live_evaluasi();
  select * into c from public.live_atur where id = 1;

  drop table if exists _lv;
  create temp table _lv on commit drop as
  with ujian as (
    select 'ujian'::text as aktivitas, a.id as ref_id, a.id as attempt_id, a.user_id, a.tryout_id,
           a.mulai, a.batas, null::timestamptz as selesai, s.sinyal_at, s.aktif_at, s.nomor,
           (select count(*) from jsonb_object_keys(coalesce(a.jawaban, '{}'::jsonb)))::int as terisi,
           a.disimpan_at,
           case when s.kondisi = 'gagal' then 'gagal'
                when a.batas < now() then 'berakhir'
                when s.kondisi = 'tunda' then 'tunda'
                when s.kondisi = 'pulih' and s.kondisi_at > now() - make_interval(mins => c.pulih_menit) then 'pulih'
                when s.sinyal_at is null then 'belum_sinyal'
                else 'jalan' end as kondisi,
           greatest(coalesce(s.aktif_at, a.mulai), coalesce(a.disimpan_at, a.mulai)) as waktu,
           null::text as konten, null::text as bagian, null::text as topik, null::int as total
    from public.attempts a join public.live_sesi s on s.attempt_id = a.id
    where a.status = 'berjalan'),
  selesai as (
    select 'selesai'::text, a.id, a.id, a.user_id, a.tryout_id, a.mulai, a.batas, a.selesai, s.sinyal_at, s.aktif_at, s.nomor,
           (select count(*) from jsonb_object_keys(coalesce(a.jawaban, '{}'::jsonb)))::int, a.disimpan_at,
           'selesai'::text, a.selesai, null::text, null::text, null::text, a.total
    from public.attempts a left join public.live_sesi s on s.attempt_id = a.id
    where a.status = 'selesai' and a.selesai > now() - interval '7 days'),
  jejak as (
    select j.jenis, j.ref_id, case when j.jenis = 'pembahasan' then j.ref_id end, j.user_id, j.tryout_id,
           j.mulai_at, null::timestamptz, null::timestamptz, null::timestamptz, null::timestamptz, j.nomor, null::int, null::timestamptz,
           'teramati'::text, j.waktu, j.judul, j.bagian, j.topik, null::int
    from public.live_jejak j where j.waktu > now() - make_interval(mins => c.aktif_menit))
  select x.*, p.nama, p.email, t.judul, t.program, t.tipe,
         (select count(*) from public.questions q where q.tryout_id = x.tryout_id)::int as jumlah_soal,
         (select count(*) from public.live_peringatan w where w.attempt_id = x.attempt_id and w.ditangani_at is null
            and (w.selesai_at is null or w.jenis = 'submit' and w.selesai_alasan <> 'submit_berhasil'))::int as terbuka
  from (select * from ujian union all select * from selesai union all select * from jejak) x
  join public.profiles p on p.id = x.user_id
  left join public.tryouts t on t.id = x.tryout_id
  where (v_cari is null or lower(coalesce(p.nama, '')) like '%' || v_cari || '%' or lower(coalesce(p.email, '')) like '%' || v_cari || '%')
    and (v_prog is null or t.program = v_prog) and (v_tipe is null or t.tipe = v_tipe) and (v_to is null or x.tryout_id = v_to);

  with daftar as (
    select * from _lv l
    where case v_akt when 'ujian' then l.aktivitas = 'ujian' when 'materi' then l.aktivitas = 'materi'
                     when 'pembahasan' then l.aktivitas = 'pembahasan' when 'selesai' then l.aktivitas = 'selesai'
                     when 'perhatian' then l.terbuka > 0 else l.aktivitas <> 'selesai' end
      and (v_kond is null or l.kondisi = v_kond)),
  urut as (
    select d.*, row_number() over (order by
             case d.kondisi when 'gagal' then 0 when 'tunda' then 1 when 'berakhir' then 2 else 3 end,
             case when d.aktivitas = 'ujian' then d.batas end asc nulls last,
             d.waktu desc nulls last, d.ref_id) as urutan
    from daftar d)
  select json_build_object(
    'server_now', now(),
    'atur', json_build_object('tunda_detik', c.tunda_detik, 'mendesak_detik', c.mendesak_detik, 'sisa_kritis_detik', c.sisa_kritis_detik,
                              'sinyal_detik', c.sinyal_detik, 'aktif_menit', c.aktif_menit, 'retensi_hari', c.retensi_hari, 'wa_aktif', c.wa_aktif),
    'ringkasan', json_build_object(
       'ujian', (select count(*) from _lv where aktivitas = 'ujian' and kondisi <> 'berakhir'),
       'materi', (select count(*) from _lv where aktivitas = 'materi'),
       'pembahasan', (select count(*) from _lv where aktivitas = 'pembahasan'),
       'perhatian', (select count(*) from public.live_peringatan w join _lv l on l.attempt_id = w.attempt_id and l.aktivitas in ('ujian', 'selesai')
                     where w.ditangani_at is null and (w.selesai_at is null or w.jenis = 'submit' and w.selesai_alasan <> 'submit_berhasil')),
       'selesai', (select count(*) from _lv where aktivitas = 'selesai')),
    'peringatan', coalesce((
       select json_agg(row_to_json(z) order by z.jenis = 'submit' desc, z.sisa_kini asc nulls last, z.dibuat) from (
         select w.id, w.attempt_id, w.jenis, w.dibuat, w.mendesak_at, w.sisa_detik, w.progres, w.total_soal, w.status_kirim, w.selesai_at,
                greatest(0, extract(epoch from l.batas - now()))::int as sisa_kini, l.nama, l.email, l.judul, l.sinyal_at, l.terisi, l.jumlah_soal
         from public.live_peringatan w join _lv l on l.attempt_id = w.attempt_id and l.aktivitas in ('ujian', 'selesai')
         where w.ditangani_at is null and (w.selesai_at is null or w.jenis = 'submit' and w.selesai_alasan <> 'submit_berhasil')) z), '[]'::json),
    'total', (select count(*) from urut),
    'halaman', v_hal, 'per_halaman', v_per,
    'baris', coalesce((select json_agg(row_to_json(u) order by u.urutan) from (
       select aktivitas, ref_id, attempt_id, user_id, tryout_id, nama, email, judul, program, tipe, mulai, batas, selesai, sinyal_at, aktif_at,
              nomor, terisi, jumlah_soal, disimpan_at, kondisi, waktu, konten, bagian, topik, total, terbuka, urutan,
              case when batas is not null then greatest(0, extract(epoch from batas - now()))::int end as sisa_detik
       from urut where urutan > (v_hal - 1) * v_per and urutan <= v_hal * v_per) u), '[]'::json),
    'paket', coalesce((select json_agg(json_build_object('id', id, 'judul', judul, 'program', program, 'tipe', tipe) order by program, tipe, judul)
                       from public.tryouts where aktif or id in (select tryout_id from _lv)), '[]'::json)
  ) into v_hasil from (select 1) _;
  return v_hasil;
end $$;

-- Detail satu sesi: waktu, sinyal, progres, skor sementara / final, kondisi, riwayat, peringatan.
create or replace function public.admin_live_detail(p_attempt uuid)
returns json language plpgsql security definer set search_path = public as $$
declare a public.attempts; t public.tryouts; p public.profiles; s public.live_sesi; c public.live_atur; v_kond text;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  perform public.live_evaluasi();
  select * into a from public.attempts where id = p_attempt;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  select * into t from public.tryouts where id = a.tryout_id;
  select * into p from public.profiles where id = a.user_id;
  select * into s from public.live_sesi where attempt_id = p_attempt;
  select * into c from public.live_atur where id = 1;
  v_kond := case when a.status = 'selesai' then 'selesai' when a.status = 'diarsipkan' then 'diarsipkan'
                 when s.kondisi = 'gagal' then 'gagal' when a.batas < now() then 'berakhir'
                 when s.kondisi = 'tunda' then 'tunda'
                 when s.kondisi = 'pulih' and s.kondisi_at > now() - make_interval(mins => c.pulih_menit) then 'pulih'
                 when s.sinyal_at is null then 'belum_sinyal' else 'jalan' end;
  return json_build_object(
    'server_now', now(),
    'attempt_id', a.id, 'status', a.status, 'kondisi', v_kond,
    'peserta', json_build_object('id', p.id, 'nama', p.nama, 'email', p.email, 'no_wa', p.no_wa, 'provinsi', p.provinsi),
    'paket', json_build_object('id', t.id, 'judul', t.judul, 'program', t.program, 'tipe', t.tipe, 'durasi_menit', t.durasi_menit,
                               'pg_rinci', t.pg_rinci, 'pg_total', t.pg_total),
    'mulai', a.mulai, 'batas', a.batas, 'selesai', a.selesai,
    'sisa_detik', case when a.status = 'berjalan' then greatest(0, extract(epoch from a.batas - now()))::int end,
    'sinyal_at', s.sinyal_at, 'aktif_at', s.aktif_at, 'nomor', s.nomor,
    'terisi', (select count(*) from jsonb_object_keys(coalesce(a.jawaban, '{}'::jsonb))),
    'jumlah_soal', (select count(*) from public.questions where tryout_id = a.tryout_id),
    'disimpan_at', a.disimpan_at, 'pindah_tab', a.jumlah_pindah_tab,
    'skor', case when a.status = 'selesai'
                 then json_build_object('jenis', 'final', 'rinci', a.skor_rinci, 'total', a.total, 'benar', a.benar, 'salah', a.salah,
                                        'kosong', a.kosong, 'lulus', a.lulus, 'waktu', a.selesai)
                 when a.status = 'berjalan'
                 then (public._skor_sementara(a.id)::jsonb || jsonb_build_object('jenis', 'sementara', 'waktu', a.disimpan_at))::json end,
    'riwayat', coalesce((select json_agg(json_build_object('jenis', jenis, 'waktu', waktu, 'data', data) order by waktu desc, id desc)
                         from (select * from public.live_riwayat where attempt_id = p_attempt order by waktu desc, id desc limit 100) r), '[]'::json),
    'peringatan', coalesce((select json_agg(json_build_object('id', id, 'jenis', jenis, 'dibuat', dibuat, 'mendesak_at', mendesak_at,
                             'sisa_detik', sisa_detik, 'progres', progres, 'total_soal', total_soal, 'selesai_at', selesai_at,
                             'selesai_alasan', selesai_alasan, 'ditangani_at', ditangani_at, 'ditangani_email', ditangani_email,
                             'status_kirim', status_kirim) order by dibuat desc)
                           from public.live_peringatan where attempt_id = p_attempt), '[]'::json));
end $$;

-- Tandai satu peringatan sudah ditangani. Aman diklik berulang / bersamaan: yang pertama tercatat, sisanya membaca hasilnya.
create or replace function public.admin_live_tangani(p_peringatan uuid)
returns json language plpgsql security definer set search_path = public as $$
declare w public.live_peringatan; v_email text; v_baru boolean := false;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  select email into v_email from public.profiles where id = auth.uid();
  update public.live_peringatan set ditangani_at = now(), ditangani_oleh = auth.uid(), ditangani_email = v_email,
         status_kirim = case when status_kirim = 'menunggu' then 'dibatalkan' else status_kirim end
  where id = p_peringatan and ditangani_at is null
  returning * into w;
  if found then
    v_baru := true;
    insert into public.live_riwayat (attempt_id, user_id, jenis, data)
    select w.attempt_id, a.user_id, 'ditangani', jsonb_build_object('peringatan', w.jenis, 'oleh', v_email)
    from public.attempts a where a.id = w.attempt_id;
    perform public._catat('tangani_peringatan', 'attempt:' || w.attempt_id, jsonb_build_object('jenis', w.jenis), null);
  else
    select * into w from public.live_peringatan where id = p_peringatan;
    if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  end if;
  return json_build_object('id', w.id, 'baru', v_baru, 'ditangani_at', w.ditangani_at, 'ditangani_email', w.ditangani_email);
end $$;

-- ---------- 8. Hak akses ----------
revoke all on function public._skor_sementara(uuid) from public, anon, authenticated;
revoke all on function public._live_attempt() from public, anon, authenticated;
revoke all on function public.live_evaluasi() from public, anon, authenticated;
revoke all on function public.live_bersihkan() from public, anon, authenticated;
revoke all on function public.live_sinyal(uuid, int, boolean) from public, anon;
revoke all on function public.live_lapor_submit_gagal(uuid) from public, anon;
revoke all on function public.live_jejak(text, uuid, text, int, uuid) from public, anon;
revoke all on function public.admin_live(jsonb) from public, anon;
revoke all on function public.admin_live_detail(uuid) from public, anon;
revoke all on function public.admin_live_tangani(uuid) from public, anon;
grant execute on function public.live_sinyal(uuid, int, boolean) to authenticated;
grant execute on function public.live_lapor_submit_gagal(uuid) to authenticated;
grant execute on function public.live_jejak(text, uuid, text, int, uuid) to authenticated;
grant execute on function public.admin_live(jsonb) to authenticated;
grant execute on function public.admin_live_detail(uuid) to authenticated;
grant execute on function public.admin_live_tangani(uuid) to authenticated;

commit;

-- ---------- 9. Jadwal tiap menit (pg_cron) ----------
-- Di Supabase: Database → Extensions → aktifkan "pg_cron" bila langkah ini memberi NOTICE.
-- Tanpa pg_cron, deteksi tetap berjalan setiap kali admin membuka Live Activity.
do $$
begin
  begin
    create extension if not exists pg_cron;
  exception when others then
    raise notice 'pg_cron belum bisa diaktifkan dari sini (%). Aktifkan lewat Database → Extensions, lalu jalankan file ini lagi.', sqlerrm;
    return;
  end;
  begin
    execute $j$select cron.unschedule(jobid) from cron.job where jobname in ('live_evaluasi', 'live_bersihkan')$j$;
    execute $j$select cron.schedule('live_evaluasi', '* * * * *', 'select public.live_evaluasi()')$j$;
    execute $j$select cron.schedule('live_bersihkan', '17 3 * * *', 'select public.live_bersihkan()')$j$;
  exception when others then
    raise notice 'Jadwal pg_cron gagal dipasang: %', sqlerrm;
  end;
end $$;

notify pgrst, 'reload schema';
