-- v3.39 AUDIT BANK SOAL PSIKOTES: versi soal, status pemeriksaan, dan riwayat revisi
-- Aman dijalankan ulang. Butuh v3_33 dan v3_36. Hanya MENAMBAH tabel, kolom, dan fungsi, lalu mengganti isi lima fungsi psikotes.
-- Tidak mengubah soal, kunci, hasil peserta, akses, pembayaran, Try Out, skor, atau ranking. Isi hasil audit ada di berkas v3_39_isi_*.sql.
--   1. cadangan_psikotes_soal_v3_39 : salinan seluruh soal sebelum audit. Dibuat sekali, tidak ditimpa.
--   2. psikotes_soal_versi          : isi lama setiap kali soal berubah, beserta waktunya. Diisi otomatis oleh trigger.
--   3. Pengerjaan memakai isi soal pada waktu dimulai. Hasil yang sudah selesai dan pengerjaan yang sedang berjalan tidak berubah.
-- Rollback: v3_39_batal.sql (fungsi) dan v3_39_batal_isi.sql (isi soal).
begin;
set local lock_timeout = '15s';

do $$ begin
  if to_regclass('public.cadangan_psikotes_soal_v3_39') is null then
    create table public.cadangan_psikotes_soal_v3_39 as select id, tes_id, nomor, soal, gambar, opsi, kunci, pembahasan, cek, catatan, now() as disalin from public.psikotes_soal;
    alter table public.cadangan_psikotes_soal_v3_39 add primary key (id);
  end if;
end $$;
alter table public.cadangan_psikotes_soal_v3_39 enable row level security;      -- tanpa kebijakan: tidak bisa dibaca lewat situs
revoke all on public.cadangan_psikotes_soal_v3_39 from public, anon, authenticated;

alter table public.psikotes_soal
  add column if not exists aktif boolean not null default true,                 -- false = dinonaktifkan sementara, tidak dipakai pengerjaan baru
  add column if not exists versi int not null default 1,
  add column if not exists status text check (status in ('VERIFIED', 'REVISED_VERIFIED', 'NEEDS_MANUAL_REVIEW', 'MISSING_ASSET', 'INVALID', 'NOT_APPLICABLE')),   -- kosong = belum diaudit
  add column if not exists prioritas int not null default 3 check (prioritas between 1 and 3),
  add column if not exists masalah text not null default '',
  add column if not exists alasan text not null default '',
  add column if not exists saran jsonb,                                          -- {soal, opsi, kunci, pembahasan}
  add column if not exists diperiksa timestamptz;
create index if not exists psikotes_soal_status on public.psikotes_soal (status);

create table if not exists public.psikotes_soal_versi (
  id         bigint generated always as identity primary key,
  soal_id    bigint not null references public.psikotes_soal(id) on delete cascade,
  versi      int not null,
  soal       text not null,
  gambar     text,                              -- diisi hanya bila gambarnya ikut berubah
  gambar_ubah boolean not null default false,
  opsi       jsonb,
  kunci      text,
  pembahasan text not null default '',
  bahas_hasil text not null default '',         -- pembahasan yang tampil di hasil lama
  aktif      boolean not null,
  cek        boolean not null,
  catatan    text not null default '',
  status     text,
  masalah    text not null default '',
  diganti    timestamptz not null default now(),
  sebab      text not null default '',
  oleh       uuid
);
create index if not exists psikotes_soal_versi_soal on public.psikotes_soal_versi (soal_id, diganti, id);
alter table public.psikotes_soal_versi enable row level security;
revoke all on public.psikotes_soal_versi from public, anon, authenticated;
grant select on public.psikotes_soal_versi to authenticated;
drop policy if exists psikotes_soal_versi_admin on public.psikotes_soal_versi;
create policy psikotes_soal_versi_admin on public.psikotes_soal_versi for select to authenticated using (public.is_admin());

-- isi lama disimpan sebelum ditimpa, dari jalur mana pun perubahannya
create or replace function public._psikotes_arsip() returns trigger language plpgsql security definer set search_path = public as $$
declare sama boolean := (new.soal, new.gambar, new.opsi, new.kunci) is not distinct from (old.soal, old.gambar, old.opsi, old.kunci);
begin
  if sama and new.pembahasan = old.pembahasan and new.aktif = old.aktif then return new; end if;
  insert into public.psikotes_soal_versi (soal_id, versi, soal, gambar, gambar_ubah, opsi, kunci, pembahasan, bahas_hasil, aktif, cek, catatan, status, masalah, sebab, oleh)
  values (old.id, old.versi, old.soal, case when new.gambar is distinct from old.gambar then old.gambar end, new.gambar is distinct from old.gambar, old.opsi, old.kunci, old.pembahasan,
    -- perbaikan ejaan tidak mengubah maksud soal, jadi pembahasan baru juga berlaku untuk hasil lama
    case when sama or current_setting('psikotes.setara', true) = '1' then new.pembahasan else old.pembahasan end,
    old.aktif, old.cek, old.catatan, old.status, old.masalah, coalesce(current_setting('psikotes.sebab', true), ''), auth.uid());
  new.versi := old.versi + 1;
  return new;
end $$;
drop trigger if exists psikotes_soal_arsip on public.psikotes_soal;
create trigger psikotes_soal_arsip before update on public.psikotes_soal for each row execute function public._psikotes_arsip();

-- isi satu tes pada waktu tertentu: arsip pertama yang diganti sesudah waktu itu, atau isi sekarang bila belum pernah diganti
create or replace function public._psikotes_soal_pada(p_tes text, p_waktu timestamptz)
returns table (nomor int, soal text, gambar text, opsi jsonb, kunci text, pembahasan text, cek boolean, catatan text, diperbarui boolean)
language sql stable security definer set search_path = public as $$
  select s.nomor, case when v.id is null then s.soal else v.soal end, case when v.gambar_ubah then v.gambar else s.gambar end,
    case when v.id is null then s.opsi else v.opsi end, case when v.id is null then s.kunci else v.kunci end,
    case when v.id is null then s.pembahasan else v.bahas_hasil end, s.cek, s.catatan,
    v.id is not null and (v.soal, v.opsi, v.kunci) is distinct from (s.soal, s.opsi, s.kunci)
  from public.psikotes_soal s
  left join lateral (select * from public.psikotes_soal_versi x where x.soal_id = s.id and x.diganti > p_waktu order by x.diganti, x.id limit 1) v on true
  where s.tes_id = p_tes and case when v.id is null then s.kunci is not null and s.aktif else v.kunci is not null and v.aktif end
$$;

-- ---------------------------------------------------------------- lima fungsi lama, kini memakai isi soal saat pengerjaan dimulai
create or replace function public.psikotes_daftar()
returns json language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  return json_build_object(
    'akses', public._psikotes_akses(uid, false),
    'tes', coalesce((select json_agg(json_build_object('id', t.id, 'grup', t.grup, 'nama', t.nama, 'deskripsi', t.deskripsi, 'petunjuk', t.petunjuk,
        'jenis', t.jenis, 'menit', t.menit, 'gratis', t.gratis, 'aktif', t.aktif, 'pengaturan', t.pengaturan - 'panduan' - 'hafal',
        'jumlah', (select count(*) from public.psikotes_soal s where s.tes_id = t.id and s.kunci is not null and s.aktif),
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

  if not exists (select 1 from public.psikotes_soal where tes_id = t.id and kunci is not null and aktif) then raise exception 'SOAL_BELUM_ADA'; end if;
  -- pengerjaan yang belum dikirim dan waktunya masih ada dilanjutkan
  select * into h from public.psikotes_hasil where user_id = uid and tes_id = t.id and selesai is null
     and coalesce(batas, mulai + interval '1 day') > now() order by mulai desc limit 1;
  if not found then
    delete from public.psikotes_hasil where user_id = uid and tes_id = t.id and selesai is null;
    insert into public.psikotes_hasil (user_id, tes_id, batas) values (uid, t.id,
      now() + make_interval(mins => t.menit, secs => coalesce((t.pengaturan->>'hafal_detik')::int, 0))) returning * into h;
  end if;
  -- pengerjaan yang dilanjutkan tetap memakai isi soal saat dimulai
  select json_agg(json_build_object('n', s.nomor, 'soal', s.soal, 'gambar', s.gambar, 'opsi', s.opsi) order by s.nomor) into v_soal from public._psikotes_soal_pada(t.id, h.mulai) s;
  return json_build_object('id', h.id, 'tes', t.id, 'sisa', ceil(extract(epoch from h.batas - now())), 'soal', v_soal, 'hafal', t.pengaturan->'hafal');
end $$;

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
        'diperbarui', s.diperbarui, 'kunci_berubah', h.butir ? s.nomor::text and (h.butir->>s.nomor::text)::boolean <> public._psikotes_benar(h.jawaban->>s.nomor::text, s.kunci)) order by s.nomor)
      from public._psikotes_soal_pada(t.id, h.mulai) s) end);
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
    for s in select * from public._psikotes_soal_pada(t.id, h.mulai) order by nomor loop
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

create or replace function public.admin_psikotes_soal(p_id bigint, p_soal text, p_opsi jsonb, p_kunci text, p_pembahasan text, p_cek boolean)
returns void language plpgsql security definer set search_path = public as $$
declare s public.psikotes_soal; t public.psikotes_tes; k text := nullif(upper(btrim(coalesce(p_kunci, ''))), ''); x text;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  lock table public.psikotes_soal in access exclusive mode;   -- pengerjaan yang dimulai bersamaan tidak menerima isi setengah berubah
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
      pembahasan = btrim(coalesce(p_pembahasan, '')), cek = coalesce(p_cek, false),
      status = case when p_cek then 'NEEDS_MANUAL_REVIEW' when s.versi > 1 or (btrim(p_soal), case when t.jenis = 'pilihan' then p_opsi end, k) is distinct from (s.soal, s.opsi, s.kunci) then 'REVISED_VERIFIED' else 'VERIFIED' end, diperiksa = now() where id = p_id;
  perform public._catat('ubah_soal_psikotes', 'psikotes:' || s.tes_id || '#' || s.nomor, jsonb_build_object('lama', to_jsonb(s) - 'gambar', 'kunci_baru', k), null);
end $$;

-- satu pintu untuk semua tindakan pemeriksaan di Admin
create or replace function public.admin_psikotes_audit(p_id bigint, p_aksi text, p_isi jsonb default '{}'::jsonb)
returns json language plpgsql security definer set search_path = public as $$
declare s public.psikotes_soal; v public.psikotes_soal_versi; g boolean := coalesce((p_isi->>'verifikasi')::boolean, true);
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  lock table public.psikotes_soal in access exclusive mode;
  select * into s from public.psikotes_soal where id = p_id;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if p_aksi <> 'benar' and not exists (select 1 from public.psikotes_tes where id = s.tes_id and jenis in ('pilihan', 'isian')) then raise exception 'TIDAK_BERLAKU'; end if;   -- gaya kerja dan gaya perilaku: aspeknya harus utuh
  if p_isi ? 'versi' and (p_isi->>'versi')::int <> s.versi then raise exception 'SOAL_BERUBAH'; end if;   -- sudah diubah dari tab lain
  perform set_config('psikotes.sebab', case p_aksi when 'saran' then 'Memakai rekomendasi audit' when 'pulihkan' then 'Memulihkan versi sebelumnya'
    when 'nonaktif' then 'Dinonaktifkan sementara' when 'aktif' then 'Diaktifkan kembali' else 'Diubah admin' end, true);
  if p_aksi = 'benar' then
    if s.kunci is null then raise exception 'KUNCI_TIDAK_VALID'; end if;
    update public.psikotes_soal set status = case when status = 'NOT_APPLICABLE' then status when versi > 1 then 'REVISED_VERIFIED' else 'VERIFIED' end, cek = false, saran = null, diperiksa = now() where id = p_id;
    perform public._catat('verifikasi_soal_psikotes', 'psikotes:' || s.tes_id || '#' || s.nomor, jsonb_build_object('kunci', s.kunci, 'status_lama', s.status), null);
  elsif p_aksi in ('simpan', 'saran') then
    if p_aksi = 'saran' then
      if s.saran is null then raise exception 'SARAN_TIDAK_ADA'; end if;
      p_isi := jsonb_build_object('soal', s.soal, 'opsi', s.opsi, 'kunci', s.kunci, 'pembahasan', s.pembahasan) || s.saran; g := true;
    end if;
    perform public.admin_psikotes_soal(p_id, p_isi->>'soal', case when jsonb_typeof(p_isi->'opsi') = 'array' then p_isi->'opsi' end, p_isi->>'kunci', p_isi->>'pembahasan', not g);
    update public.psikotes_soal set saran = case when g then null else saran end, masalah = left(coalesce(p_isi->>'masalah', masalah), 60), alasan = left(coalesce(p_isi->>'alasan', alasan), 600) where id = p_id;
  elsif p_aksi in ('aktif', 'nonaktif') then
    if p_aksi = 'nonaktif' and not exists (select 1 from public.psikotes_soal x where x.tes_id = s.tes_id and x.id <> p_id and x.aktif and x.kunci is not null) then raise exception 'SOAL_TERAKHIR'; end if;
    update public.psikotes_soal set aktif = p_aksi = 'aktif' where id = p_id;
    perform public._catat(p_aksi || '_soal_psikotes', 'psikotes:' || s.tes_id || '#' || s.nomor, '{}'::jsonb, null);
  elsif p_aksi = 'pulihkan' then
    select * into v from public.psikotes_soal_versi where id = (p_isi->>'arsip')::bigint and soal_id = p_id;
    if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
    update public.psikotes_soal set soal = v.soal, gambar = case when v.gambar_ubah then v.gambar else gambar end, opsi = v.opsi, kunci = v.kunci, pembahasan = v.pembahasan,
      cek = true, status = 'NEEDS_MANUAL_REVIEW', masalah = v.masalah, alasan = 'Dipulihkan ke versi ' || v.versi || '. Periksa lagi sebelum diverifikasi.', diperiksa = now() where id = p_id;
    perform public._catat('pulihkan_soal_psikotes', 'psikotes:' || s.tes_id || '#' || s.nomor, jsonb_build_object('ke_versi', v.versi, 'kunci_lama', s.kunci, 'kunci_baru', v.kunci), null);
  else raise exception 'AKSI_TIDAK_DIKENAL';
  end if;
  return (select to_json(x) from public.psikotes_soal x where x.id = p_id);
end $$;

revoke all on function public._psikotes_arsip(), public._psikotes_soal_pada(text, timestamptz) from public, anon, authenticated;
revoke all on function public.admin_psikotes_audit(bigint, text, jsonb) from public, anon;
grant execute on function public.admin_psikotes_audit(bigint, text, jsonb) to authenticated;
commit;
notify pgrst, 'reload schema';
