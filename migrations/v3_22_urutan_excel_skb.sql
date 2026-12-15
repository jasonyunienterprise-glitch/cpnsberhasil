-- v3.22 URUTAN SOAL TRY OUT SKB HUKUM MENGIKUTI EXCEL
-- Aman dijalankan ulang. Butuh v3.21 (fungsi _sidik_soal, _nama_gambar, pg_trgm).
--
-- Berlaku untuk paket program SKB tipe FULL (Try Out SKB Hukum):
--  * Sesi BARU memakai urutan nomor soal apa adanya (urutan baris Excel), tanpa pengelompokan
--    kategori dan tanpa acak soal (Excel sudah diacak admin). Acak OPSI tetap mengikuti setelan paket.
--  * Mini TO SKB dan semua paket SKD tetap seperti sebelumnya (dikelompokkan per kategori).
--  * Sesi yang sudah dimulai tetap memakai urutan yang tersimpan di sesinya (attempts.urutan),
--    sehingga jawaban, hasil, dan pembahasan lama tidak bergeser.
--
-- admin_pulihkan_urutan(paket, soal_excel, terapkan)
--  Untuk paket lama yang dulu diimport dengan urutan dikelompokkan: isi file Excel dicocokkan dengan
--  soal yang sudah tersimpan. Bila SEMUA baris cocok satu-satu, hanya kolom nomor yang disusun ulang.
--  Soal, ID, kunci, pembahasan, gambar, jawaban, skor, dan ranking tidak berubah. Nomor pada soal tersimpan
--  peserta, laporan soal, dan riwayat koreksi ikut dipindah agar tetap menunjuk soal yang sama.

begin;

-- ---------- Mulai sesi: Try Out SKB memakai urutan nomor (Excel) ----------
CREATE OR REPLACE FUNCTION public.mulai_tryout(p_tryout uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare uid uuid := auth.uid(); t public.tryouts; p public.profiles; v_id uuid; v_urut jsonb; v_opsi jsonb; v_akses text;
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  select id into v_id from public.attempts where tryout_id = p_tryout and user_id = uid and status <> 'diarsipkan';
  if v_id is not null then return v_id; end if;   -- refresh / klik ganda: kembali ke attempt yang sama

  select * into t from public.tryouts where id = p_tryout and aktif;
  if not found then raise exception 'TRYOUT_TIDAK_ADA'; end if;
  if t.pakai_jadwal and now() < t.mulai then raise exception 'BELUM_DIMULAI'; end if;
  if t.pakai_jadwal and now() > t.selesai then raise exception 'SUDAH_DITUTUP'; end if;
  v_akses := public._status_akses(uid, p_tryout)->>'status';
  if v_akses not in ('terbuka', 'gratis') then
    raise exception '%', case v_akses when 'kedaluwarsa' then 'AKSES_KEDALUWARSA' when 'dicabut' then 'AKSES_DICABUT'
                              else case t.mode_akses when 'voucher' then 'PERLU_VOUCHER' else 'PERLU_BELI' end end;
  end if;
  select * into p from public.profiles where id = uid;
  if coalesce(trim(p.nama),'') = '' or coalesce(trim(p.provinsi),'') = '' then raise exception 'LENGKAPI_PROFIL'; end if;
  if not exists (select 1 from public.questions where tryout_id = p_tryout) then raise exception 'SOAL_BELUM_ADA'; end if;

  if t.program = 'SKB' and t.tipe = 'FULL' then
    -- Try Out SKB Hukum: urutan baris Excel apa adanya (tanpa kelompok kategori, tanpa acak soal)
    select jsonb_agg(q.id order by q.nomor) into v_urut from public.questions q where q.tryout_id = p_tryout;
  else
    select jsonb_agg(id order by sub_urut, case when t.acak_soal then random() else nomor end) into v_urut
    from (select q.id, q.nomor, min(q.nomor) over (partition by q.subtes) as sub_urut
          from public.questions q where q.tryout_id = p_tryout) s;
  end if;
  if t.acak_opsi then
    select jsonb_object_agg(q.id, (select jsonb_agg(k order by random()) from jsonb_object_keys(q.opsi) k))
      into v_opsi from public.questions q where q.tryout_id = p_tryout;
  end if;

  -- masa aktif akses yang habis saat ujian TIDAK memotong waktu ujian (keputusan pemilik)
  insert into public.attempts (tryout_id, user_id, batas, urutan, urutan_opsi)
  values (p_tryout, uid,
          case when t.pakai_jadwal then least(now() + make_interval(mins => t.durasi_menit), t.selesai)
               else now() + make_interval(mins => t.durasi_menit) end,
          v_urut, v_opsi)
  on conflict (tryout_id, user_id) where status <> 'diarsipkan' do nothing
  returning id into v_id;
  if v_id is null then
    select id into v_id from public.attempts where tryout_id = p_tryout and user_id = uid and status <> 'diarsipkan';
  end if;
  return v_id;
end $function$
;

-- ---------- Ambil soal: tambah 'tipe' agar ruang ujian tahu tampilan nomor yang dipakai ----------
CREATE OR REPLACE FUNCTION public.ambil_soal(p_attempt uuid)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    'judul', t.judul, 'jenis', t.jenis, 'program', t.program, 'tipe', t.tipe, 'instruksi', t.instruksi,
    'soal', case when a.status <> 'berjalan' then '[]'::json else coalesce((
      select json_agg(json_build_object('id', q.id, 'subtes', q.subtes, 'topik', q.topik, 'soal', q.soal, 'gambar', q.gambar,
               'opsi', q.opsi, 'urutan_opsi', a.urutan_opsi->q.id::text)
             order by coalesce(u.ord, 100000 + q.nomor))
      from public.questions q
      left join lateral (select ord from jsonb_array_elements_text(coalesce(a.urutan, '[]'::jsonb)) with ordinality e(qid, ord)
                         where e.qid = q.id::text) u on true
      where q.tryout_id = a.tryout_id), '[]'::json) end);
end $function$
;

-- ---------- Pulihkan urutan dari Excel (paket lama) ----------
-- p_soal: baris Excel berurutan, tiap baris {baris, soal, opsi, gambar}. p_terapkan=false: hanya memeriksa.
create or replace function public.admin_pulihkan_urutan(p_tryout uuid, p_soal jsonb, p_terapkan boolean default false)
returns json language plpgsql security definer set search_path = public, extensions as $$
declare
  t public.tryouts; n int; jml int; r record; c record; c2 record;
  v_pakai uuid[] := '{}'; v_map jsonb := '[]'; v_masalah jsonb := '[]';
  v_persis int := 0; v_mirip int := 0; v_berubah int := 0; v_ok boolean;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  select * into t from public.tryouts where id = p_tryout;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if not (t.program = 'SKB' and t.tipe = 'FULL') then raise exception 'BUKAN_TO_SKB'; end if;
  n := coalesce(jsonb_array_length(case when jsonb_typeof(p_soal) = 'array' then p_soal else '[]'::jsonb end), 0);
  if n = 0 then raise exception 'FILE_KOSONG'; end if;
  if n > 300 then raise exception 'TERLALU_BANYAK'; end if;
  select count(*) into jml from public.questions where tryout_id = p_tryout;

  create temp table if not exists _pu_soal (id uuid, nomor int, subtes text, soal text, sidik text, gbr text, angka text) on commit drop;
  create temp table if not exists _pu_baris (urut int, baris int, sidik text, gbr text, angka text, qid uuid, mirip numeric) on commit drop;
  truncate _pu_soal; truncate _pu_baris;
  insert into _pu_soal
  select q.id, q.nomor, q.subtes, q.soal, x.s, public._nama_gambar(q.gambar), btrim(regexp_replace(x.s, '[^0-9]+', ' ', 'g'))
  from public.questions q, lateral (select public._sidik_soal(q.soal, q.opsi) s) x where q.tryout_id = p_tryout;
  insert into _pu_baris (urut, baris, sidik, gbr, angka)
  select e.i::int, coalesce((e.x->>'baris')::int, e.i::int), x.s, public._nama_gambar(e.x->>'gambar'), btrim(regexp_replace(x.s, '[^0-9]+', ' ', 'g'))
  from jsonb_array_elements(p_soal) with ordinality e(x, i), lateral (select public._sidik_soal(e.x->>'soal', e.x->'opsi') s) x;

  -- 1) persis sama (soal identik di paket dipasangkan berurutan menurut nomor)
  for r in select * from _pu_baris order by urut loop
    select s.id into c from _pu_soal s where s.sidik = r.sidik and s.gbr = r.gbr and s.id <> all(v_pakai) order by s.nomor limit 1;
    if c.id is not null then
      update _pu_baris set qid = c.id, mirip = 1 where urut = r.urut; v_pakai := v_pakai || c.id; v_persis := v_persis + 1;
    end if;
  end loop;
  -- 2) mirip >= 90% dengan angka & gambar sama, hanya ke soal yang belum terpakai; dua kandidat sama kuat = ditolak
  for r in select * from _pu_baris where qid is null order by urut loop
    select s.id, s.nomor, similarity(s.sidik, r.sidik) as sim into c from _pu_soal s
     where s.id <> all(v_pakai) and s.gbr = r.gbr and s.angka = r.angka
       and length(s.sidik) between length(r.sidik) * 0.8 and length(r.sidik) * 1.25
       and similarity(s.sidik, r.sidik) >= 0.9
     order by similarity(s.sidik, r.sidik) desc, s.nomor limit 1;
    if c.id is null then
      v_masalah := v_masalah || jsonb_build_object('baris', r.baris, 'jenis', 'tidak_ditemukan');
      continue;
    end if;
    select s.nomor into c2 from _pu_soal s
     where s.id <> all(v_pakai) and s.id <> c.id and s.gbr = r.gbr and s.angka = r.angka
       and length(s.sidik) between length(r.sidik) * 0.8 and length(r.sidik) * 1.25
       and similarity(s.sidik, r.sidik) >= c.sim - 0.0001 limit 1;
    if c2.nomor is not null then
      v_masalah := v_masalah || jsonb_build_object('baris', r.baris, 'jenis', 'ragu', 'nomor', c.nomor, 'nomor2', c2.nomor);
      continue;
    end if;
    update _pu_baris set qid = c.id, mirip = round(c.sim::numeric, 2) where urut = r.urut; v_pakai := v_pakai || c.id; v_mirip := v_mirip + 1;
  end loop;

  -- soal di paket yang tidak ada di file
  v_masalah := v_masalah || coalesce((select jsonb_agg(jsonb_build_object('jenis', 'tidak_di_file', 'nomor', s.nomor) order by s.nomor)
                                      from _pu_soal s where s.id <> all(v_pakai)), '[]');
  v_ok := jsonb_array_length(v_masalah) = 0 and n = jml;
  select count(*) into v_berubah from _pu_baris b join _pu_soal s on s.id = b.qid where s.nomor <> b.urut;
  select coalesce(jsonb_agg(jsonb_build_object('urut', b.urut, 'baris', b.baris, 'nomor', s.nomor, 'subtes', s.subtes,
           'soal', left(s.soal, 140), 'mirip', b.mirip) order by b.urut), '[]')
    into v_map from _pu_baris b join _pu_soal s on s.id = b.qid;

  if p_terapkan then
    if not v_ok then raise exception 'URUTAN_TIDAK_COCOK'; end if;
    if v_berubah > 0 then
      -- hanya kolom nomor (posisi). Dua langkah agar tidak bentrok dengan unik (tryout_id, nomor).
      -- Tautan yang memakai nomor (soal tersimpan peserta, laporan, riwayat koreksi) ikut dipindah ke nomor barunya.
      create temp table if not exists _pu_peta (lama int, baru int) on commit drop; truncate _pu_peta;
      insert into _pu_peta select s.nomor, b.urut from _pu_baris b join _pu_soal s on s.id = b.qid;
      update public.questions set nomor = nomor + 100000 where tryout_id = p_tryout;
      update public.questions q set nomor = b.urut from _pu_baris b where b.qid = q.id and q.tryout_id = p_tryout;
      update public.soal_tersimpan set nomor = nomor + 100000 where tryout_id = p_tryout;
      update public.soal_tersimpan st set nomor = m.baru from _pu_peta m where st.tryout_id = p_tryout and st.nomor = m.lama + 100000;
      update public.laporan_soal ls set nomor = q.nomor from public.questions q where ls.question_id = q.id and q.tryout_id = p_tryout;
      update public.soal_riwayat sr set nomor = q.nomor from public.questions q where sr.question_id = q.id and q.tryout_id = p_tryout;
      perform public._catat('pulihkan_urutan', 'tryout:' || p_tryout,
        jsonb_build_object('judul', t.judul, 'jumlah', n, 'berubah', v_berubah, 'persis', v_persis, 'mirip', v_mirip), null);
    end if;
  end if;

  return json_build_object('ok', v_ok, 'diterapkan', p_terapkan and v_ok, 'jumlah_file', n, 'jumlah_soal', jml,
    'persis', v_persis, 'mirip', v_mirip, 'berubah', v_berubah, 'peta', v_map, 'masalah', v_masalah);
end $$;

revoke all on function public.admin_pulihkan_urutan(uuid, jsonb, boolean) from public, anon;
grant execute on function public.admin_pulihkan_urutan(uuid, jsonb, boolean) to authenticated;

commit;
notify pgrst, 'reload schema';
