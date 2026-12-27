-- Pembatalan v3.36: mengembalikan dua fungsi ke v3_33 dan melepas fungsi baru.
-- Hasil, persetujuan, dan laporan peserta TIDAK dihapus. Tabel dan kolom baru dibiarkan, karena tidak dipakai versi lama.
begin;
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

drop function if exists public.psikotes_tujuan_daftar();
drop function if exists public.psikotes_izin(text, boolean);
drop function if exists public.psikotes_buat_laporan(text, text);
drop function if exists public.psikotes_laporan_lihat(uuid);
drop function if exists public.psikotes_laporan_daftar();
drop function if exists public.psikotes_hapus(uuid);
drop function if exists public.admin_psikotes_tujuan(text, jsonb, boolean);
drop function if exists public.admin_psikotes_tujuan_terbit(text, int, boolean);
drop function if exists public.admin_psikotes_laporan(text, int);
drop function if exists public.admin_psikotes_peta(text, text, text, text);
drop function if exists public._psikotes_kedaluwarsa();
drop function if exists public._psikotes_mutu(public.psikotes_hasil, text);
drop function if exists public._psikotes_tingkat(jsonb, jsonb, text);
drop function if exists public._psikotes_naik(numeric, jsonb, numeric, numeric);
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
commit;
notify pgrst, 'reload schema';
