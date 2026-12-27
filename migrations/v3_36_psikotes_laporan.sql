-- v3.36 LAPORAN PSIKOTES: tujuan, persetujuan, laporan yang tidak berubah
-- Aman dijalankan ulang. Butuh v3_33. Hanya MENAMBAH tabel, kolom, dan fungsi, lalu mengganti isi psikotes_lihat dan psikotes_selesai.
-- Tidak menghitung ulang hasil lama, tidak mengubah soal, kunci, akses, Try Out, skor, atau ranking.
--   1. psikotes_hasil   : menyimpan batas nilai, benar per soal, tanda terlambat, dan versi hitung saat tes selesai. Hasil lama tetap kosong.
--   2. psikotes_peta    : tes mana mengukur apa, beserta status validasinya.
--   3. psikotes_tujuan  : tujuan per kelompok jabatan. Versi yang sudah terbit tidak bisa diubah, hanya ditambah versi baru.
--   4. psikotes_izin    : persetujuan peserta, bisa dicabut.
--   5. psikotes_laporan : salinan tetap hasil hitungan. Bisa dihapus peserta, tidak bisa diubah siapa pun.
-- Isi tujuan ada di v3_36_isi_tujuan.sql. Rollback: v3_36_batal.sql.
begin;

alter table public.psikotes_hasil add column if not exists batas_nilai jsonb, add column if not exists butir jsonb,
  add column if not exists terlambat boolean, add column if not exists versi_hitung int;

create table if not exists public.psikotes_peta (
  tes_id     text not null references public.psikotes_tes(id) on delete cascade,
  kompetensi text not null check (kompetensi ~ '^[a-z]{3,20}$'),
  ukuran     text not null check (ukuran in ('skor', 'teliti', 'tempo')),
  alasan     text not null default '',
  validasi   text not null default 'belum tervalidasi' check (validasi in ('belum tervalidasi', 'ditinjau ahli', 'tervalidasi')),
  peninjau   text,
  primary key (tes_id, kompetensi)
);
create table if not exists public.psikotes_tujuan (
  kode       text not null check (kode ~ '^[a-z0-9-]{3,40}$'),
  versi      int not null check (versi > 0),
  nama       text not null check (length(nama) between 3 and 80),
  keterangan text not null default '',
  kriteria   text not null default 'internal' check (kriteria in ('internal', 'ahli', 'resmi')),
  sumber     jsonb not null default '[]'::jsonb,
  kompetensi jsonb not null,                    -- [{id, nama, peran, guna, prinsip, target: {selaras, dekat}}]
  naskah     jsonb not null default '{}'::jsonb,
  urutan     int not null default 0,
  terbit     boolean not null default false,
  dibuat     timestamptz not null default now(),
  primary key (kode, versi)
);
create table if not exists public.psikotes_izin (
  id        bigint generated always as identity primary key,
  user_id   uuid not null references public.profiles(id) on delete cascade,
  versi     text not null,
  disetujui timestamptz not null default now(),
  dicabut   timestamptz
);
create unique index if not exists psikotes_izin_aktif on public.psikotes_izin (user_id) where dicabut is null;
create table if not exists public.psikotes_laporan (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null references public.profiles(id) on delete cascade,
  tujuan       text not null,
  versi_tujuan int not null,
  versi_hitung int not null,
  formasi      text not null default '',
  dibuat       timestamptz not null default now(),
  isi          jsonb not null,
  foreign key (tujuan, versi_tujuan) references public.psikotes_tujuan (kode, versi)
);
create index if not exists psikotes_laporan_user on public.psikotes_laporan (user_id, dibuat desc);

alter table public.psikotes_peta enable row level security;
alter table public.psikotes_tujuan enable row level security;
alter table public.psikotes_izin enable row level security;
alter table public.psikotes_laporan enable row level security;
revoke all on public.psikotes_peta, public.psikotes_tujuan, public.psikotes_izin, public.psikotes_laporan from public, anon, authenticated;
grant select on public.psikotes_peta, public.psikotes_tujuan to authenticated;
drop policy if exists psikotes_peta_admin on public.psikotes_peta;
create policy psikotes_peta_admin on public.psikotes_peta for select to authenticated using (public.is_admin());
drop policy if exists psikotes_tujuan_admin on public.psikotes_tujuan;
create policy psikotes_tujuan_admin on public.psikotes_tujuan for select to authenticated using (public.is_admin());

create or replace function public._psikotes_tetap() returns trigger language plpgsql as $$
begin
  if tg_table_name = 'psikotes_laporan' then raise exception 'LAPORAN_TETAP'; end if;
  if old.terbit and (to_jsonb(new) - 'terbit' - 'urutan') is distinct from (to_jsonb(old) - 'terbit' - 'urutan') then raise exception 'TUJUAN_SUDAH_TERBIT'; end if;
  return new;
end $$;
drop trigger if exists psikotes_laporan_tetap on public.psikotes_laporan;
create trigger psikotes_laporan_tetap before update on public.psikotes_laporan for each row execute function public._psikotes_tetap();
drop trigger if exists psikotes_tujuan_tetap on public.psikotes_tujuan;
create trigger psikotes_tujuan_tetap before update on public.psikotes_tujuan for each row execute function public._psikotes_tetap();

-- ---------------------------------------------------------------- hasil: disimpan bersama batas dan kuncinya
create or replace function public.psikotes_lihat(p_id uuid)
returns json language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); h public.psikotes_hasil; t public.psikotes_tes;
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  select * into h from public.psikotes_hasil where id = p_id and selesai is not null and (user_id = uid or public.is_admin());
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if h.user_id <> uid then perform public._catat('buka_hasil_psikotes', 'psikotes_hasil:' || p_id, jsonb_build_object('user', h.user_id, 'tes', h.tes_id), null); end if;
  select * into t from public.psikotes_tes where id = h.tes_id;
  return json_build_object('id', h.id, 'tes_id', t.id, 'nama', t.nama, 'jenis', t.jenis, 'pengaturan', case when h.batas_nilai is null then t.pengaturan - 'panduan' else jsonb_set(t.pengaturan - 'panduan', '{batas}', h.batas_nilai) end,
    'versi_hitung', h.versi_hitung, 'terlambat', h.terlambat, 'mode', h.mode,
    'mulai', h.mulai, 'selesai', h.selesai, 'hasil', h.hasil, 'jawaban', h.jawaban,
    'soal', case when t.jenis in ('pilihan', 'isian') then (select json_agg(json_build_object('n', s.nomor, 'soal', s.soal, 'gambar', s.gambar, 'opsi', s.opsi,
        'kunci', s.kunci, 'pembahasan', s.pembahasan, 'cek', s.cek and public.is_admin(), 'catatan', case when public.is_admin() then s.catatan else '' end, 'benar', coalesce((h.butir->>s.nomor::text)::boolean, public._psikotes_benar(h.jawaban->>s.nomor::text, s.kunci)),
        'kunci_berubah', h.butir ? s.nomor::text and (h.butir->>s.nomor::text)::boolean <> public._psikotes_benar(h.jawaban->>s.nomor::text, s.kunci)) order by s.nomor)
      from public.psikotes_soal s where s.tes_id = t.id and s.kunci is not null) end);
end $$;

create or replace function public.psikotes_selesai(p_id uuid, p_jawaban jsonb)
returns json language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); h public.psikotes_hasil; t public.psikotes_tes; r jsonb; j jsonb := '{}'::jsonb; v_lajur jsonb := '[]'::jsonb;
  s record; a text; d text; i int; k int; pos int := 1; b int := 0; x int := 0; n int := 0; huruf text[]; v_butir jsonb := '{}'::jsonb;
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
      else v_butir := v_butir || jsonb_build_object(s.nomor::text, public._psikotes_benar(a, s.kunci));
        if public._psikotes_benar(a, s.kunci) then b := b + 1; end if;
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
      jawaban = case when t.jenis in ('kreplin', 'pauli') then null else j end, angka = null,
      batas_nilai = coalesce(t.pengaturan->'batas', '{}'::jsonb), butir = case when t.jenis in ('pilihan', 'isian') then v_butir end,
      terlambat = coalesce(now() > batas + interval '60 seconds', false), versi_hitung = 1 where id = p_id;
  return public.psikotes_lihat(p_id);
end $$;

-- ---------------------------------------------------------------- hitungan (versi 1), sama dengan psikotes-mesin.js
create or replace function public._psikotes_naik(x numeric, b jsonb, a0 numeric, a1 numeric)
returns int language sql immutable as $$ select case when x >= coalesce((b->>1)::numeric, a1) then 2 when x >= coalesce((b->>0)::numeric, a0) then 1 else 0 end $$;

-- tingkat 0 sampai 2 dan kalimat buktinya
create or replace function public._psikotes_tingkat(h jsonb, b jsonb, p_ukuran text)
returns jsonb language plpgsql immutable set search_path = public as $$
declare n numeric[]; k int; t int; m numeric; cepat numeric; teliti numeric; goyang numeric; awal numeric; akhir numeric; tahan numeric; benar numeric;
begin
  if p_ukuran = 'skor' then
    if h->>'skor' is null then return null; end if;
    return jsonb_build_object('tingkat', _psikotes_naik((h->>'skor')::numeric, b->'skor', 60, 80), 'nilai', h->'skor', 'benar', h->'benar', 'jumlah', h->'jumlah');
  end if;
  if jsonb_typeof(h->'lajur') is distinct from 'array' then return null; end if;
  select array_agg((x->>0)::numeric + (x->>1)::numeric order by i), sum((x->>0)::numeric) into n, benar from jsonb_array_elements(h->'lajur') with ordinality l(x, i);
  k := cardinality(n); select avg(v) into m from unnest(n) v;
  if coalesce(m, 0) = 0 then return null; end if;
  if p_ukuran = 'teliti' then teliti := benar / (m * k) * 100; return jsonb_build_object('tingkat', _psikotes_naik(round(teliti, 6), b->'teliti', 85, 95), 'nilai', round(teliti)); end if;
  t := k / 2; if t < 1 then return null; end if;
  cepat := round(m * 60 / (h->>'detik')::numeric, 6);
  select round(sqrt(avg((v - m) ^ 2)) / m * 100, 6) into goyang from unnest(n) v;
  select avg(v) into awal from unnest(n[1:t]) v; select avg(v) into akhir from unnest(n[k - t + 1:k]) v;
  tahan := case when awal > 0 then round(akhir / awal * 100, 6) else 0 end;
  return jsonb_build_object('cepat', round(cepat), 'goyang', round(goyang), 'tahan', round(tahan), 'tingkat', round((_psikotes_naik(cepat, b->'cepat', 20, 35)
    + case when goyang <= coalesce((b->'goyang'->>0)::numeric, 10) then 2 when goyang <= coalesce((b->'goyang'->>1)::numeric, 20) then 1 else 0 end
    + _psikotes_naik(tahan, b->'tahan', 85, 95)) / 3.0, 4));
end $$;

-- alasan sebuah hasil tidak dipakai untuk kesimpulan; kosong = sah
create or replace function public._psikotes_mutu(h public.psikotes_hasil, p_jenis text)
returns text[] language sql immutable as $$
  select array_remove(array[
    case when h.terlambat then 'terlambat' end,
    case when p_jenis in ('kreplin', 'pauli') and jsonb_array_length(h.hasil->'lajur') < 4 then 'lajur_kurang' end,
    case when p_jenis in ('pilihan', 'isian') and (h.hasil->>'kosong')::numeric > (h.hasil->>'jumlah')::numeric / 2 then 'banyak_kosong' end,
    case when p_jenis in ('pilihan', 'isian') and (h.hasil->>'benar')::int + (h.hasil->>'salah')::int > 0
      and (h.hasil->>'lama')::numeric / ((h.hasil->>'benar')::int + (h.hasil->>'salah')::int) < 2 then 'terlalu_cepat' end,
    case when p_jenis in ('pasangan', 'disc') and (h.hasil->>'lama')::numeric < 120 then 'terlalu_cepat' end], null)
$$;

-- ---------------------------------------------------------------- peserta
create or replace function public.psikotes_tujuan_daftar()
returns json language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  return json_build_object('izin', (select json_build_object('versi', versi, 'disetujui', disetujui) from public.psikotes_izin where user_id = uid and dicabut is null),
    'tujuan', coalesce((select json_agg(json_build_object('kode', x.kode, 'versi', x.versi, 'terbit', x.terbit, 'nama', x.nama, 'keterangan', x.keterangan, 'kriteria', x.kriteria,
        'sumber', x.sumber, 'kompetensi', x.kompetensi, 'tes', x.naskah->'tes') order by x.urutan, x.nama)
      from (select distinct on (kode) * from public.psikotes_tujuan where terbit or public.is_admin() order by kode, versi desc) x), '[]'::json));
end $$;

-- true = setuju, false = cabut. Mencabut tidak menghapus hasil; untuk itu ada psikotes_hapus
create or replace function public.psikotes_izin(p_versi text, p_setuju boolean)
returns void language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  if p_setuju is null or coalesce(p_versi, '') !~ '^[a-z0-9.-]{1,20}$' then raise exception 'IZIN_TIDAK_VALID'; end if;
  if p_setuju and exists (select 1 from public.psikotes_izin where user_id = uid and dicabut is null and versi = p_versi) then return; end if;
  update public.psikotes_izin set dicabut = now() where user_id = uid and dicabut is null;
  if p_setuju then insert into public.psikotes_izin (user_id, versi) values (uid, p_versi) on conflict do nothing; end if;
end $$;

create or replace function public.psikotes_buat_laporan(p_tujuan text, p_formasi text default '')
returns json language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); t public.psikotes_tujuan; v_tes jsonb; v_komp jsonb; v_lanjut jsonb; v_isi jsonb; v_id uuid; v_formasi text := left(btrim(coalesce(p_formasi, '')), 80);
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  if not public._psikotes_akses(uid, false) then raise exception 'PSIKOTES_TERKUNCI'; end if;
  if not exists (select 1 from public.psikotes_izin where user_id = uid and dicabut is null) then raise exception 'BELUM_SETUJU'; end if;
  select * into t from public.psikotes_tujuan where kode = p_tujuan and (terbit or public.is_admin()) order by versi desc limit 1;   -- draf hanya untuk uji coba admin
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  perform pg_advisory_xact_lock(hashtextextended('psikotes_laporan:' || uid, 0));

  -- satu hasil per tes: yang terbaru dan sah; bila tidak ada yang sah, yang terbaru dengan alasannya
  select jsonb_agg(jsonb_build_object('tes', x.tes_id, 'nama', x.nama, 'jenis', x.jenis, 'hasil_id', x.id, 'selesai', x.selesai, 'mode', x.mode, 'mutu', to_jsonb(x.mutu),
      'versi_hitung', x.versi_hitung, 'batas', x.b, 'hasil', x.hasil) order by x.urutan) into v_tes
    from (select distinct on (h.tes_id) h.id, h.tes_id, h.selesai, h.mode, h.hasil, h.versi_hitung, s.nama, s.jenis, s.urutan, coalesce(h.batas_nilai, s.pengaturan->'batas', '{}'::jsonb) b, public._psikotes_mutu(h, s.jenis) mutu
      from public.psikotes_hasil h join public.psikotes_tes s on s.id = h.tes_id where h.user_id = uid and h.selesai is not null
      order by h.tes_id, (cardinality(public._psikotes_mutu(h, s.jenis)) = 0) desc, h.selesai desc) x;
  if v_tes is null then raise exception 'BELUM_ADA_HASIL'; end if;

  with k as (select v, i from jsonb_array_elements(t.kompetensi) with ordinality x(v, i)),
  b as (select p.kompetensi, x->>'tes' tes, public._psikotes_tingkat(x->'hasil', x->'batas', p.ukuran) n, p.ukuran, p.validasi, s.urutan
      from jsonb_array_elements(v_tes) x join public.psikotes_peta p on p.tes_id = x->>'tes' join public.psikotes_tes s on s.id = p.tes_id where x->'mutu' = '[]'::jsonb),
  r as (select k.i, k.v, (select count(*) from public.psikotes_peta p join public.psikotes_tes s on s.id = p.tes_id and s.aktif where p.kompetensi = k.v->>'id') semua,
      count(b.n) ada, round(avg((b.n->>'tingkat')::numeric), 4) l,
      coalesce(jsonb_agg(b.n || jsonb_build_object('tes', b.tes, 'ukuran', b.ukuran, 'validasi', b.validasi) order by b.urutan) filter (where b.n is not null), '[]'::jsonb) bukti
    from k left join b on b.kompetensi = k.v->>'id' group by k.i, k.v)
  select jsonb_agg(jsonb_build_object('id', v->>'id', 'peran', v->>'peran', 'rata', l, 'ada', ada, 'semua', semua, 'bukti', bukti,
      'status', case when ada = 0 or ada < least(2, semua) then 'data' when l >= (v->'target'->>'selaras')::numeric then 'selaras' when l >= (v->'target'->>'dekat')::numeric then 'dekat' else 'kurang' end) order by i) into v_komp from r;

  -- tes berikutnya: data kurang dulu, lalu yang utama, lalu yang tersingkat; satu tes per kompetensi, tanpa tes ganda
  select coalesce(jsonb_agg(jsonb_build_object('tes', tes_id, 'nama', nama, 'menit', m, 'kompetensi', id) order by a, u, m, urutan), '[]'::jsonb) into v_lanjut from (
    select * from (select distinct on (tes_id) * from (select distinct on (k->>'id') p.tes_id, k->>'id' id, case k->>'status' when 'data' then 0 when 'kurang' then 1 else 2 end a, case k->>'peran' when 'utama' then 0 else 1 end u, coalesce(s.menit, 3) m, s.urutan, s.nama
      from jsonb_array_elements(v_komp) k join public.psikotes_peta p on p.kompetensi = k->>'id' join public.psikotes_tes s on s.id = p.tes_id and s.aktif
      where not exists (select 1 from jsonb_array_elements(v_tes) x where x->>'tes' = p.tes_id and x->'mutu' = '[]'::jsonb)
      order by k->>'id', coalesce(s.menit, 3), s.urutan) y order by tes_id, a, u, m, urutan) w order by a, u, m, urutan limit 3) z;

  v_isi := jsonb_build_object('tes', v_tes, 'kompetensi', v_komp, 'berikutnya', v_lanjut, 'jumlah_tes', (select count(*) from public.psikotes_tes where aktif));
  -- data tidak berubah: laporan terakhir dipakai lagi
  select id into v_id from public.psikotes_laporan where user_id = uid and tujuan = t.kode and versi_tujuan = t.versi and versi_hitung = 1 and formasi = v_formasi and isi = v_isi order by dibuat desc limit 1;
  if v_id is null then
    if (select count(*) from public.psikotes_laporan where user_id = uid and dibuat > now() - interval '1 day') >= 30 then raise exception 'LAPORAN_TERLALU_BANYAK'; end if;
    insert into public.psikotes_laporan (user_id, tujuan, versi_tujuan, versi_hitung, formasi, isi) values (uid, t.kode, t.versi, 1, v_formasi, v_isi) returning id into v_id;
  end if;
  return public.psikotes_laporan_lihat(v_id);
end $$;

create or replace function public.psikotes_laporan_lihat(p_id uuid)
returns json language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); l public.psikotes_laporan; t public.psikotes_tujuan;
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  select * into l from public.psikotes_laporan where id = p_id and (user_id = uid or public.is_admin());
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if l.user_id <> uid then perform public._catat('buka_laporan_psikotes', 'psikotes_laporan:' || p_id, jsonb_build_object('user', l.user_id), null); end if;
  select * into t from public.psikotes_tujuan where kode = l.tujuan and versi = l.versi_tujuan;
  return json_build_object('id', l.id, 'dibuat', l.dibuat, 'formasi', l.formasi, 'nama', (select nama from public.profiles where id = l.user_id), 'versi_hitung', l.versi_hitung, 'isi', l.isi, 'review', 'belum',
    'tujuan', json_build_object('kode', t.kode, 'versi', t.versi, 'nama', t.nama, 'keterangan', t.keterangan, 'kriteria', t.kriteria, 'sumber', t.sumber, 'kompetensi', t.kompetensi, 'naskah', t.naskah));
end $$;

create or replace function public.psikotes_laporan_daftar()
returns json language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'BELUM_LOGIN'; end if;
  return coalesce((select json_agg(json_build_object('id', l.id, 'dibuat', l.dibuat, 'tujuan', l.tujuan, 'versi_tujuan', l.versi_tujuan, 'nama', t.nama, 'formasi', l.formasi, 'versi_hitung', l.versi_hitung,
      'kompetensi', (select jsonb_agg(jsonb_build_object('id', k->'id', 'rata', k->'rata', 'status', k->'status')) from jsonb_array_elements(l.isi->'kompetensi') k)) order by l.dibuat desc)
    from public.psikotes_laporan l join public.psikotes_tujuan t on t.kode = l.tujuan and t.versi = l.versi_tujuan where l.user_id = auth.uid()), '[]'::json);
end $$;

-- hapus satu hasil atau satu laporan milik sendiri; null = semua hasil dan laporan psikotes milik sendiri
create or replace function public.psikotes_hapus(p_id uuid default null)
returns int language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); a int; b int;
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  -- laporan menyalin hasil, jadi laporan yang memuat hasil itu ikut dihapus
  delete from public.psikotes_laporan where user_id = uid and (p_id is null or id = p_id or isi->'tes' @> jsonb_build_array(jsonb_build_object('hasil_id', p_id))); get diagnostics a = row_count;
  delete from public.psikotes_hasil where user_id = uid and (p_id is null or id = p_id); get diagnostics b = row_count;
  if a + b = 0 and p_id is not null then raise exception 'TIDAK_DITEMUKAN'; end if;
  return a + b;
end $$;

-- masa simpan 24 bulan. BELUM dijadwalkan: baru dipasang setelah pemberitahuan masa simpan tampil di situs
create or replace function public._psikotes_kedaluwarsa()
returns int language plpgsql security definer set search_path = public as $$
declare a int; b int;
begin
  delete from public.psikotes_laporan where dibuat < now() - interval '24 months'; get diagnostics a = row_count;
  delete from public.psikotes_hasil where coalesce(selesai, mulai) < now() - interval '24 months'; get diagnostics b = row_count;
  return a + b;
end $$;

-- ---------------------------------------------------------------- admin: selalu membuat versi baru
create or replace function public.admin_psikotes_tujuan(p_kode text, p_isi jsonb, p_terbit boolean default false)
returns int language plpgsql security definer set search_path = public as $$
declare v int; k jsonb;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if jsonb_typeof(p_isi->'kompetensi') is distinct from 'array' or jsonb_array_length(p_isi->'kompetensi') = 0 then raise exception 'TUJUAN_TIDAK_VALID'; end if;
  for k in select * from jsonb_array_elements(p_isi->'kompetensi') loop
    if not exists (select 1 from public.psikotes_peta where kompetensi = k->>'id') or coalesce(k->>'peran', '') not in ('utama', 'pendukung') or btrim(coalesce(k->>'nama', '')) = ''
       or jsonb_typeof(k->'target'->'selaras') is distinct from 'number' or jsonb_typeof(k->'target'->'dekat') is distinct from 'number'
       or (k->'target'->>'dekat')::numeric < 0 or (k->'target'->>'selaras')::numeric > 2 or (k->'target'->>'dekat')::numeric >= (k->'target'->>'selaras')::numeric then raise exception 'TUJUAN_TIDAK_VALID'; end if;
  end loop;
  if (select count(distinct x->>'id') from jsonb_array_elements(p_isi->'kompetensi') x) <> jsonb_array_length(p_isi->'kompetensi') then raise exception 'TUJUAN_TIDAK_VALID'; end if;
  if p_isi->>'kriteria' in ('ahli', 'resmi') and not exists (select 1 from jsonb_array_elements(p_isi->'sumber') x where btrim(coalesce(x->>'nama', '')) <> ''
     and (x->>'untuk' = 'Peninjauan' or (p_isi->>'kriteria' = 'resmi' and x->>'url' like 'https://%'))) then raise exception 'PENINJAU_WAJIB'; end if;
  perform pg_advisory_xact_lock(hashtextextended('psikotes_tujuan:' || p_kode, 0));
  select coalesce(max(versi), 0) + 1 into v from public.psikotes_tujuan where kode = p_kode;
  insert into public.psikotes_tujuan (kode, versi, nama, keterangan, kriteria, sumber, kompetensi, naskah, urutan, terbit)
  values (p_kode, v, p_isi->>'nama', coalesce(p_isi->>'keterangan', ''), coalesce(p_isi->>'kriteria', 'internal'), coalesce(p_isi->'sumber', '[]'::jsonb), p_isi->'kompetensi', coalesce(p_isi->'naskah', '{}'::jsonb), coalesce((p_isi->>'urutan')::int, 0), coalesce(p_terbit, false));
  perform public._catat('tujuan_psikotes', 'psikotes_tujuan:' || p_kode || ':' || v, jsonb_build_object('nama', p_isi->>'nama', 'terbit', p_terbit), null);
  return v;
end $$;

-- terbitkan satu versi, atau tarik semua versi sebuah tujuan. Laporan yang sudah jadi tidak berubah
create or replace function public.admin_psikotes_tujuan_terbit(p_kode text, p_versi int, p_terbit boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  update public.psikotes_tujuan set terbit = p_terbit where kode = p_kode and (versi = p_versi or not p_terbit);
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  perform public._catat('terbit_tujuan_psikotes', 'psikotes_tujuan:' || p_kode || ':' || p_versi, jsonb_build_object('terbit', p_terbit), null);
end $$;

create or replace function public.admin_psikotes_laporan(p_cari text default null, p_mulai int default 0)
returns json language plpgsql stable security definer set search_path = public as $$
declare c text := '%' || replace(replace(btrim(coalesce(p_cari, '')), '%', '\%'), '_', '\_') || '%';
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return (with x as (select l.id, l.dibuat, l.formasi, l.tujuan, l.versi_tujuan, t.nama tujuan_nama, p.nama, p.email, jsonb_array_length(l.isi->'tes') jumlah
      from public.psikotes_laporan l join public.profiles p on p.id = l.user_id join public.psikotes_tujuan t on t.kode = l.tujuan and t.versi = l.versi_tujuan where p.nama ilike c or p.email ilike c)
    select json_build_object('total', (select count(*) from x), 'laporan', coalesce((select json_agg(y order by y.dibuat desc) from (select * from x order by dibuat desc offset greatest(p_mulai, 0) limit 50) y), '[]'::json)));
end $$;

-- daftar hasil untuk admin: gaya kerja dan gaya perilaku tidak ikut dikirim. Membukanya lewat psikotes_lihat, yang tercatat di Log Audit
create or replace function public.admin_psikotes_hasil(p_tes text default null, p_cari text default null, p_mulai int default 0)
returns json language plpgsql stable security definer set search_path = public as $$
declare q text := '%' || lower(btrim(coalesce(p_cari, ''))) || '%';
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return (with pilih as (select h.id, h.tes_id, h.mode, h.selesai, h.hasil, p.nama nama_akun, u.email
      from public.psikotes_hasil h join public.profiles p on p.id = h.user_id left join auth.users u on u.id = h.user_id
      where h.selesai is not null and (p_tes is null or h.tes_id = p_tes) and (lower(coalesce(p.nama, '')) like q or lower(coalesce(u.email, '')) like q))
    select json_build_object('total', (select count(*) from pilih), 'hasil', coalesce((select json_agg(x) from
      (select id, tes_id, mode, selesai, case when hasil ? 'profil' then '{"profil": {}, "tertutup": true}'::jsonb else hasil end hasil, nama_akun nama, email from pilih order by selesai desc limit 50 offset greatest(p_mulai, 0)) x), '[]'::json)));
end $$;

-- status peninjauan kaitan tes dengan kompetensi
create or replace function public.admin_psikotes_peta(p_tes text, p_kompetensi text, p_validasi text, p_peninjau text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v text := nullif(btrim(coalesce(p_peninjau, '')), '');
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if p_validasi is null or p_validasi not in ('belum tervalidasi', 'ditinjau ahli', 'tervalidasi') then raise exception 'TIDAK_VALID'; end if;
  if p_validasi <> 'belum tervalidasi' and v is null then raise exception 'PENINJAU_WAJIB'; end if;
  update public.psikotes_peta set validasi = p_validasi, peninjau = left(v, 120) where tes_id = p_tes and kompetensi = p_kompetensi;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  perform public._catat('tinjau_peta_psikotes', 'psikotes_peta:' || p_tes || ':' || p_kompetensi, jsonb_build_object('validasi', p_validasi, 'peninjau', v), null);
end $$;

revoke all on function public._psikotes_tetap(), public._psikotes_kedaluwarsa(), public._psikotes_naik(numeric, jsonb, numeric, numeric), public._psikotes_tingkat(jsonb, jsonb, text), public._psikotes_mutu(public.psikotes_hasil, text) from public, anon, authenticated;
revoke all on function public.psikotes_lihat(uuid), public.psikotes_selesai(uuid, jsonb), public.psikotes_tujuan_daftar(), public.psikotes_izin(text, boolean), public.psikotes_buat_laporan(text, text), public.psikotes_laporan_lihat(uuid),
  public.psikotes_laporan_daftar(), public.psikotes_hapus(uuid), public.admin_psikotes_tujuan(text, jsonb, boolean),
  public.admin_psikotes_tujuan_terbit(text, int, boolean), public.admin_psikotes_laporan(text, int), public.admin_psikotes_peta(text, text, text, text) from public, anon;
grant execute on function public.psikotes_lihat(uuid), public.psikotes_selesai(uuid, jsonb), public.psikotes_tujuan_daftar(), public.psikotes_izin(text, boolean), public.psikotes_buat_laporan(text, text), public.psikotes_laporan_lihat(uuid),
  public.psikotes_laporan_daftar(), public.psikotes_hapus(uuid), public.admin_psikotes_tujuan(text, jsonb, boolean),
  public.admin_psikotes_tujuan_terbit(text, int, boolean), public.admin_psikotes_laporan(text, int), public.admin_psikotes_peta(text, text, text, text) to authenticated;
commit;
notify pgrst, 'reload schema';
