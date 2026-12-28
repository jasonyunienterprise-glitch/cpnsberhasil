-- Membatalkan fungsi v3.39: psikotes kembali membaca isi soal terbaru seperti v3.36. Arsip, cadangan, dan hasil peserta TIDAK dihapus.
-- Untuk mengembalikan isi soal sebelum audit, jalankan v3_39_batal_isi.sql LEBIH DULU, baru berkas ini.
begin;
set local lock_timeout = '15s';
drop function if exists public.admin_psikotes_audit(bigint, text, jsonb);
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
drop trigger if exists psikotes_soal_arsip on public.psikotes_soal;
drop function if exists public._psikotes_arsip();
drop function if exists public._psikotes_soal_pada(text, timestamptz);
commit;
notify pgrst, 'reload schema';
