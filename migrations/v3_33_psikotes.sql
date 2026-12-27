-- v3.33 LATIHAN PSIKOTES
-- Aman dijalankan ulang. Butuh v3_4 (Full Akses) dan v3_fondasi.
-- Hanya MENAMBAH tiga tabel dan sembilan fungsi. Tidak menyentuh try out, soal, skor, ranking, atau akses yang ada.
--   1. psikotes_tes    : daftar tes, durasi, status aktif/gratis, dan batas penilaian (diatur admin).
--   2. psikotes_soal   : soal dan kunci. Hanya admin yang bisa membaca langsung; peserta menerima soal tanpa kunci.
--   3. psikotes_hasil  : pengerjaan dan hasil tiap peserta. Penilaian dihitung di server.
-- Akses: tes bertanda gratis untuk semua akun, sisanya untuk pemilik Full Akses SKB. Admin selalu bisa membuka.
-- Isi soal ada di berkas terpisah (v3_33_isi_*.sql) dan tidak disimpan di repositori.
-- Rollback: v3_33_batal.sql (menghapus soal dan hasil psikotes).
begin;

create table if not exists public.psikotes_tes (
  id         text primary key check (id ~ '^[a-z0-9-]{3,40}$'),
  grup       text not null,
  nama       text not null check (length(nama) between 3 and 80),
  deskripsi  text not null default '',
  petunjuk   text not null default '',
  jenis      text not null check (jenis in ('kreplin', 'pauli', 'pilihan', 'isian', 'pasangan', 'disc', 'panduan')),
  menit      int check (menit between 1 and 180),
  gratis     boolean not null default false,
  aktif      boolean not null default true,
  urutan     int not null default 0,
  pengaturan jsonb not null default '{}'::jsonb
);
create table if not exists public.psikotes_soal (
  id         bigint generated always as identity primary key,
  tes_id     text not null references public.psikotes_tes(id) on delete cascade,
  nomor      int not null check (nomor > 0),
  soal       text not null,
  gambar     text,
  opsi       jsonb,
  kunci      text,                              -- kosong = belum ada kunci, tidak ditampilkan ke peserta. A|B = keduanya benar
  pembahasan text not null default '',
  cek        boolean not null default false,    -- kunci perlu dicek admin
  catatan    text not null default '',          -- alasan kunci diragukan, hanya untuk admin
  unique (tes_id, nomor)
);
create table if not exists public.psikotes_hasil (
  id       uuid primary key default gen_random_uuid(),
  user_id  uuid not null references public.profiles(id) on delete cascade,
  tes_id   text not null references public.psikotes_tes(id) on delete cascade,
  mode     jsonb,                               -- kreplin/pauli: {nama, n, d}
  angka    jsonb,                               -- kreplin/pauli: deret angka dari server, dikosongkan setelah dinilai
  mulai    timestamptz not null default now(),
  batas    timestamptz,
  selesai  timestamptz,
  jawaban  jsonb,
  hasil    jsonb
);
create index if not exists psikotes_hasil_user on public.psikotes_hasil (user_id, tes_id, selesai desc);
create index if not exists psikotes_hasil_waktu on public.psikotes_hasil (selesai desc) where selesai is not null;

alter table public.psikotes_tes enable row level security;
alter table public.psikotes_soal enable row level security;
alter table public.psikotes_hasil enable row level security;
revoke all on public.psikotes_tes, public.psikotes_soal, public.psikotes_hasil from public, anon, authenticated;
grant select on public.psikotes_tes, public.psikotes_soal to authenticated;
drop policy if exists psikotes_tes_admin on public.psikotes_tes;
create policy psikotes_tes_admin on public.psikotes_tes for select to authenticated using (public.is_admin());
drop policy if exists psikotes_soal_admin on public.psikotes_soal;
create policy psikotes_soal_admin on public.psikotes_soal for select to authenticated using (public.is_admin());

-- ---------------------------------------------------------------- pembantu
create or replace function public._psikotes_akses(p_user uuid, p_gratis boolean)
returns boolean language sql stable security definer set search_path = public as $$
  select p_gratis or public.is_admin() or exists (select 1 from public.entitlements e
    where e.user_id = p_user and e.program = 'SKB' and e.status = 'aktif'
      and e.mulai <= now() and (e.berakhir is null or e.berakhir > now()))
$$;

create or replace function public._psikotes_benar(p_jawab text, p_kunci text)
returns boolean language plpgsql immutable as $$
declare j text := upper(btrim(coalesce(p_jawab, ''))); k text;
begin
  if j = '' or p_kunci is null then return false; end if;
  foreach k in array string_to_array(upper(p_kunci), '|') loop
    if k ~ '^-?\d+(\.\d+)?$' then
      if replace(j, ',', '.') ~ '^[+-]?\d{1,12}(\.\d{1,6})?$' and replace(j, ',', '.')::numeric = k::numeric then return true; end if;
    elsif regexp_replace(j, '\s+', '', 'g') = regexp_replace(k, '\s+', '', 'g') then return true;
    end if;
  end loop;
  return false;
end $$;

-- ---------------------------------------------------------------- peserta
create or replace function public.psikotes_daftar()
returns json language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  return json_build_object(
    'akses', public._psikotes_akses(uid, false),
    'tes', coalesce((select json_agg(json_build_object('id', t.id, 'grup', t.grup, 'nama', t.nama, 'deskripsi', t.deskripsi, 'petunjuk', t.petunjuk,
        'jenis', t.jenis, 'menit', t.menit, 'gratis', t.gratis, 'aktif', t.aktif, 'pengaturan', t.pengaturan - 'panduan' - 'hafal',
        'jumlah', (select count(*) from public.psikotes_soal s where s.tes_id = t.id and s.kunci is not null),
        'terbuka', public._psikotes_akses(uid, t.gratis)) order by t.urutan, t.nama)
      from public.psikotes_tes t where t.aktif or public.is_admin()), '[]'::json),
    'riwayat', coalesce((select json_agg(json_build_object('id', h.id, 'tes_id', h.tes_id, 'selesai', h.selesai, 'mode', h.mode, 'hasil', h.hasil) order by h.selesai desc)
      from (select * from public.psikotes_hasil where user_id = uid and selesai is not null order by selesai desc limit 60) h), '[]'::json));
end $$;

create or replace function public.psikotes_mulai(p_tes text, p_mode int default 0)
returns json language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); t public.psikotes_tes; h public.psikotes_hasil; m jsonb; v_soal json; v_lajur int; v_isi int;
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  select * into t from public.psikotes_tes where id = p_tes;
  if not found or not (t.aktif or public.is_admin()) then raise exception 'TIDAK_DITEMUKAN'; end if;
  if not public._psikotes_akses(uid, t.gratis) then raise exception 'PSIKOTES_TERKUNCI'; end if;
  if t.jenis = 'panduan' then return json_build_object('tes', t.id, 'panduan', t.pengaturan->'panduan'); end if;
  perform pg_advisory_xact_lock(hashtextextended('psikotes:' || uid || t.id, 0));   -- klik ganda tidak membuat dua pengerjaan

  if t.jenis in ('kreplin', 'pauli') then
    m := t.pengaturan->'mode'->p_mode;
    if m is null then raise exception 'TIDAK_DITEMUKAN'; end if;
    delete from public.psikotes_hasil where user_id = uid and tes_id = t.id and selesai is null;
    -- empat angka per detik, cukup untuk peserta tercepat. Pauli satu deret panjang, Kraepelin satu deret tiap lajur.
    v_lajur := case when t.jenis = 'pauli' then 1 else (m->>'n')::int end;
    v_isi := (m->>'d')::int * 4 * case when t.jenis = 'pauli' then (m->>'n')::int else 1 end + 10;
    insert into public.psikotes_hasil (user_id, tes_id, mode, angka, batas)
    values (uid, t.id, m, (select jsonb_agg(d) from (select string_agg((1 + floor(random() * 9))::int::text, '') d
        from generate_series(1, v_lajur) l, generate_series(1, v_isi) i group by l) x),
      now() + make_interval(secs => (m->>'n')::int * (m->>'d')::int)) returning * into h;
    return json_build_object('id', h.id, 'tes', t.id, 'mode', m, 'angka', h.angka);
  end if;

  select json_agg(json_build_object('n', nomor, 'soal', soal, 'gambar', gambar, 'opsi', opsi) order by nomor) into v_soal
    from public.psikotes_soal where tes_id = t.id and kunci is not null;
  if v_soal is null then raise exception 'SOAL_BELUM_ADA'; end if;
  -- pengerjaan yang belum dikirim dan waktunya masih ada dilanjutkan
  select * into h from public.psikotes_hasil where user_id = uid and tes_id = t.id and selesai is null
     and coalesce(batas, mulai + interval '1 day') > now() order by mulai desc limit 1;
  if not found then
    delete from public.psikotes_hasil where user_id = uid and tes_id = t.id and selesai is null;
    insert into public.psikotes_hasil (user_id, tes_id, batas) values (uid, t.id,
      now() + make_interval(mins => t.menit, secs => coalesce((t.pengaturan->>'hafal_detik')::int, 0))) returning * into h;
  end if;
  return json_build_object('id', h.id, 'tes', t.id, 'sisa', ceil(extract(epoch from h.batas - now())), 'soal', v_soal, 'hafal', t.pengaturan->'hafal');
end $$;

create or replace function public.psikotes_lihat(p_id uuid)
returns json language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid(); h public.psikotes_hasil; t public.psikotes_tes;
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  select * into h from public.psikotes_hasil where id = p_id and selesai is not null and (user_id = uid or public.is_admin());
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  select * into t from public.psikotes_tes where id = h.tes_id;
  return json_build_object('id', h.id, 'tes_id', t.id, 'nama', t.nama, 'jenis', t.jenis, 'pengaturan', t.pengaturan - 'panduan', 'mode', h.mode,
    'mulai', h.mulai, 'selesai', h.selesai, 'hasil', h.hasil, 'jawaban', h.jawaban,
    'soal', case when t.jenis in ('pilihan', 'isian') then (select json_agg(json_build_object('n', s.nomor, 'soal', s.soal, 'gambar', s.gambar, 'opsi', s.opsi,
        'kunci', s.kunci, 'pembahasan', s.pembahasan, 'cek', s.cek and public.is_admin(), 'catatan', case when public.is_admin() then s.catatan else '' end, 'benar', public._psikotes_benar(h.jawaban->>s.nomor::text, s.kunci)) order by s.nomor)
      from public.psikotes_soal s where s.tes_id = t.id and s.kunci is not null) end);
end $$;

-- jawaban: pilihan/isian {"1":"A"} · pasangan {"1":"A"} · disc {"1":"AC"} (paling sesuai, paling tidak) · kreplin/pauli ["580…", …] per lajur
create or replace function public.psikotes_selesai(p_id uuid, p_jawaban jsonb)
returns json language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); h public.psikotes_hasil; t public.psikotes_tes; r jsonb; j jsonb := '{}'::jsonb; v_lajur jsonb := '[]'::jsonb;
  s record; a text; d text; i int; k int; pos int := 1; b int := 0; x int := 0; n int := 0; huruf text[];
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  select * into h from public.psikotes_hasil where id = p_id and user_id = uid for update;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if h.selesai is not null then return public.psikotes_lihat(p_id); end if;             -- kirim ulang tidak menilai ulang
  select * into t from public.psikotes_tes where id = h.tes_id;
  if pg_column_size(p_jawaban) > 100000 then raise exception 'JAWABAN_TIDAK_VALID'; end if;

  if t.jenis in ('kreplin', 'pauli') then
    if jsonb_typeof(p_jawaban) is distinct from 'array' or jsonb_array_length(p_jawaban) not between 1 and (h.mode->>'n')::int then raise exception 'JAWABAN_TIDAK_VALID'; end if;
    for i in 0 .. jsonb_array_length(p_jawaban) - 1 loop
      a := coalesce(p_jawaban->>i, '');
      if a !~ '^\d*$' then raise exception 'JAWABAN_TIDAK_VALID'; end if;
      if t.jenis = 'kreplin' then pos := 1; d := h.angka->>i; else d := h.angka->>0; end if;
      b := 0; x := 0;
      for k in 1 .. length(a) loop
        exit when pos + 1 > length(d);
        if (substr(d, pos, 1)::int + substr(d, pos + 1, 1)::int) % 10 = substr(a, k, 1)::int then b := b + 1; else x := x + 1; end if;
        pos := pos + 1;
      end loop;
      v_lajur := v_lajur || jsonb_build_array(jsonb_build_array(b, x)); n := n + b + x;
    end loop;
    if n = 0 then raise exception 'JAWABAN_KOSONG'; end if;
    r := jsonb_build_object('lajur', v_lajur, 'detik', (h.mode->>'d')::int);
  else
    if jsonb_typeof(p_jawaban) is distinct from 'object' then raise exception 'JAWABAN_TIDAK_VALID'; end if;
    r := '{}'::jsonb;
    for s in select * from public.psikotes_soal where tes_id = t.id and kunci is not null order by nomor loop
      n := n + 1; a := left(btrim(coalesce(p_jawaban->>s.nomor::text, '')), 60);
      if a = '' then continue; end if;
      if t.jenis in ('pasangan', 'disc') then
        huruf := string_to_array(s.kunci, '|');
        if a !~ (case when t.jenis = 'disc' then '^[A-D][A-D]$' else '^[AB]$' end) or (t.jenis = 'disc' and left(a, 1) = right(a, 1)) then raise exception 'JAWABAN_TIDAK_VALID'; end if;
        d := huruf[ascii(a) - 64]; r := jsonb_set(r, array[d], to_jsonb(coalesce((r->>d)::int, 0) + 1));
        if t.jenis = 'disc' then d := huruf[ascii(right(a, 1)) - 64]; r := jsonb_set(r, array[d], to_jsonb(coalesce((r->>d)::int, 0) - 1)); end if;
      elsif public._psikotes_benar(a, s.kunci) then b := b + 1;
      end if;
      x := x + 1; j := j || jsonb_build_object(s.nomor::text, a);
    end loop;
    if t.jenis in ('pasangan', 'disc') then
      if x < n then raise exception 'JAWABAN_BELUM_LENGKAP'; end if;
      r := jsonb_build_object('profil', r);
    else r := jsonb_build_object('jumlah', n, 'benar', b, 'salah', x - b, 'kosong', n - x, 'skor', round(b * 100.0 / n));
    end if;
  end if;
  update public.psikotes_hasil set selesai = now(), hasil = r || jsonb_build_object('lama', round(extract(epoch from least(now(), coalesce(batas, now())) - mulai))),
      jawaban = case when t.jenis in ('kreplin', 'pauli') then null else j end, angka = null where id = p_id;
  return public.psikotes_lihat(p_id);
end $$;

-- ---------------------------------------------------------------- admin
create or replace function public.admin_psikotes_tes(p_id text, p_ubah jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare t public.psikotes_tes; b jsonb := p_ubah->'batas'; k text; v jsonb;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  select * into t from public.psikotes_tes where id = p_id for update;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if b is not null then
    for k, v in select * from jsonb_each(b) loop
      -- hanya batas yang memang dipakai tes ini, dua angka 0 sampai 200, urut dari kecil ke besar
      if not coalesce(t.pengaturan->'batas' ? k, false) or jsonb_typeof(v) <> 'array' or jsonb_array_length(v) <> 2
         or jsonb_typeof(v->0) <> 'number' or jsonb_typeof(v->1) <> 'number'
         or (v->>0)::numeric < 0 or (v->>1)::numeric > 200 or (v->>0)::numeric >= (v->>1)::numeric then raise exception 'BATAS_TIDAK_VALID'; end if;
    end loop;
  end if;
  if p_ubah ? 'menit' and (t.menit is null or coalesce((p_ubah->>'menit')::int, 0) not between 1 and 180) then raise exception 'MENIT_TIDAK_VALID'; end if;
  update public.psikotes_tes set aktif = coalesce((p_ubah->>'aktif')::boolean, aktif), gratis = coalesce((p_ubah->>'gratis')::boolean, gratis),
      menit = coalesce((p_ubah->>'menit')::int, menit),
      pengaturan = case when b is null then pengaturan else jsonb_set(pengaturan, '{batas}', (pengaturan->'batas') || b) end
    where id = p_id;
  perform public._catat('ubah_psikotes', 'psikotes:' || p_id, jsonb_build_object('lama',
    jsonb_build_object('aktif', t.aktif, 'gratis', t.gratis, 'menit', t.menit, 'batas', t.pengaturan->'batas'), 'baru', p_ubah), null);
end $$;

create or replace function public.admin_psikotes_soal(p_id bigint, p_soal text, p_opsi jsonb, p_kunci text, p_pembahasan text, p_cek boolean)
returns void language plpgsql security definer set search_path = public as $$
declare s public.psikotes_soal; t public.psikotes_tes; k text := nullif(upper(btrim(coalesce(p_kunci, ''))), ''); x text;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  select * into s from public.psikotes_soal where id = p_id for update;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  select * into t from public.psikotes_tes where id = s.tes_id;
  if t.jenis not in ('pilihan', 'isian') then raise exception 'SOAL_TIDAK_VALID'; end if;
  if btrim(coalesce(p_soal, '')) = '' then raise exception 'SOAL_TIDAK_VALID'; end if;
  if t.jenis = 'pilihan' then
    if jsonb_typeof(p_opsi) is distinct from 'array' or jsonb_array_length(p_opsi) <> jsonb_array_length(s.opsi)
       or exists (select 1 from jsonb_array_elements_text(p_opsi) o where btrim(coalesce(o, '')) = '') then raise exception 'SOAL_TIDAK_VALID'; end if;
    foreach x in array string_to_array(coalesce(k, ''), '|') loop
      if x !~ '^[A-E]$' or ascii(x) - 64 > jsonb_array_length(p_opsi) then raise exception 'KUNCI_TIDAK_VALID'; end if;
    end loop;
  end if;
  update public.psikotes_soal set soal = btrim(p_soal), opsi = case when t.jenis = 'pilihan' then p_opsi end, kunci = k,
      pembahasan = btrim(coalesce(p_pembahasan, '')), cek = coalesce(p_cek, false) where id = p_id;
  perform public._catat('ubah_soal_psikotes', 'psikotes:' || s.tes_id || '#' || s.nomor, jsonb_build_object('lama', to_jsonb(s) - 'gambar', 'kunci_baru', k), null);
end $$;

create or replace function public.admin_psikotes_hasil(p_tes text default null, p_cari text default null, p_mulai int default 0)
returns json language plpgsql stable security definer set search_path = public as $$
declare q text := '%' || lower(btrim(coalesce(p_cari, ''))) || '%';
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return (with pilih as (select h.id, h.tes_id, h.mode, h.selesai, h.hasil, p.nama nama_akun, u.email
      from public.psikotes_hasil h join public.profiles p on p.id = h.user_id left join auth.users u on u.id = h.user_id
      where h.selesai is not null and (p_tes is null or h.tes_id = p_tes) and (lower(coalesce(p.nama, '')) like q or lower(coalesce(u.email, '')) like q))
    select json_build_object('total', (select count(*) from pilih), 'hasil', coalesce((select json_agg(x) from
      (select id, tes_id, mode, selesai, hasil, nama_akun nama, email from pilih order by selesai desc limit 50 offset greatest(p_mulai, 0)) x), '[]'::json)));
end $$;

revoke all on function public._psikotes_akses(uuid, boolean), public._psikotes_benar(text, text) from public, anon, authenticated;
revoke all on function public.psikotes_daftar(), public.psikotes_mulai(text, int), public.psikotes_lihat(uuid), public.psikotes_selesai(uuid, jsonb),
  public.admin_psikotes_tes(text, jsonb), public.admin_psikotes_soal(bigint, text, jsonb, text, text, boolean), public.admin_psikotes_hasil(text, text, int) from public, anon;
grant execute on function public.psikotes_daftar(), public.psikotes_mulai(text, int), public.psikotes_lihat(uuid), public.psikotes_selesai(uuid, jsonb),
  public.admin_psikotes_tes(text, jsonb), public.admin_psikotes_soal(bigint, text, jsonb, text, text, boolean), public.admin_psikotes_hasil(text, text, int) to authenticated;
commit;
notify pgrst, 'reload schema';
