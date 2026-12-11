-- =====================================================================
-- PERBAIKAN DARURAT 11 Des 2026: database.sql lama (branch main) sempat dijalankan ulang.
-- Akibatnya 13 fungsi kembali ke versi awal dan muncul 3 fungsi ganda
-- (daftar_tryout(), tryout_publik(), selesaikan(uuid)) -> dashboard error.
-- Skrip ini:
--   1. menghapus 3 fungsi ganda versi lama;
--   2. memasang ulang 13 fungsi versi terbaru (sama persis dengan migrasi v3 s.d. v3_12).
-- TIDAK mengubah data apa pun (soal, peserta, jawaban, skor, akses, voucher).
-- Tabel & fungsi Follow Up WA tetap ada.
-- Jalankan sekali di Supabase: SQL Editor -> tempel seluruh isi -> Run.
-- =====================================================================
begin;
drop function if exists public.daftar_tryout();
drop function if exists public.tryout_publik();
drop function if exists public.selesaikan(uuid);

CREATE OR REPLACE FUNCTION public._nilai(p_attempt uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a public.attempts; t public.tryouts; v_rinci jsonb; v_total int; v_b int; v_s int; v_k int; v_lulus boolean;
begin
  select * into a from public.attempts where id = p_attempt for update;
  if not found or a.selesai is not null or a.status <> 'berjalan' then return; end if;
  select * into t from public.tryouts where id = a.tryout_id;

  with n as (
    select q.subtes, upper(a.jawaban->>q.id::text) as j, q.kunci, q.bobot,
           case
             when q.bobot is not null then coalesce((q.bobot->>upper(a.jawaban->>q.id::text))::int, 0)
             when a.jawaban->>q.id::text is null then 0
             when upper(a.jawaban->>q.id::text) = q.kunci then t.nilai_benar
             else t.nilai_salah end as poin
    from public.questions q where q.tryout_id = a.tryout_id
  )
  select (select coalesce(jsonb_object_agg(subtes, s), '{}'::jsonb) from (select subtes, sum(poin)::int s from n group by subtes) x),
         coalesce(sum(poin), 0)::int,
         count(*) filter (where bobot is null and j = kunci),
         count(*) filter (where bobot is null and j is not null and j <> coalesce(kunci, '')),
         count(*) filter (where j is null)
    into v_rinci, v_total, v_b, v_s, v_k
  from n;

  if t.pg_rinci is null and t.pg_total is null then
    v_lulus := null;
  else
    v_lulus := (t.pg_total is null or v_total >= t.pg_total)
      and not exists (select 1 from jsonb_each_text(coalesce(t.pg_rinci, '{}'::jsonb)) e(k, v)
                      where coalesce((v_rinci->>e.k)::int, 0) < e.v::int);
  end if;

  update public.attempts set
    status     = 'selesai',
    selesai    = least(now(), batas),
    skor_rinci = v_rinci,
    skor_twk   = (v_rinci->>'TWK')::int,
    skor_tiu   = (v_rinci->>'TIU')::int,
    skor_tkp   = (v_rinci->>'TKP')::int,
    total      = v_total,
    benar = v_b, salah = v_s, kosong = v_k,
    lulus      = v_lulus
  where id = p_attempt;
end $function$
;

CREATE OR REPLACE FUNCTION public._nilai_kedaluwarsa(p_tryout uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r record; n int := 0;
begin
  for r in select id from public.attempts
           where tryout_id = p_tryout and status = 'berjalan' and batas < now() loop
    perform public._nilai(r.id); n := n + 1;
  end loop;
  return n;
end $function$
;

CREATE OR REPLACE FUNCTION public.admin_hapus_hasil(p_attempt uuid, p_alasan text)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.admin_reset_attempt(p_attempt, p_alasan)
$function$
;

CREATE OR REPLACE FUNCTION public.admin_import_soal(p_tryout uuid, p_soal jsonb)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
end $function$
;

CREATE OR REPLACE FUNCTION public.admin_peserta(p_tryout uuid)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  perform public._nilai_kedaluwarsa(p_tryout);
  return json_build_object(
    'pengguna', (select count(*) from public.profiles),
    'mulai', (select count(*) from public.attempts where tryout_id = p_tryout and status <> 'diarsipkan'),
    'selesai', (select count(*) from public.attempts where tryout_id = p_tryout and status = 'selesai'),
    'lulus', (select count(*) from public.attempts where tryout_id = p_tryout and status = 'selesai' and lulus),
    'jumlah_soal', (select count(*) from public.questions where tryout_id = p_tryout),
    'daftar', coalesce((select json_agg(row_to_json(x) order by x.status = 'diarsipkan', x.total desc nulls last) from (
      select a.id as attempt_id, a.user_id, p.nama, p.nama_samaran, p.email, p.no_wa, p.provinsi, p.instansi, a.mulai, a.selesai,
             a.batas, a.status, a.alasan_arsip, a.skor_rinci, a.total, a.lulus, a.benar, a.salah, a.kosong,
             a.jumlah_pindah_tab, a.detik_di_luar, a.perpanjangan_menit,
             (select count(*) from jsonb_object_keys(coalesce(a.jawaban, '{}'::jsonb))) as jumlah_jawaban,
             a.disimpan_at
      from public.attempts a join public.profiles p on p.id = a.user_id
      where a.tryout_id = p_tryout) x), '[]'::json));
end $function$
;

CREATE OR REPLACE FUNCTION public.admin_set_admin(p_user uuid, p_admin boolean, p_alasan text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if p_user = auth.uid() and not p_admin then raise exception 'TIDAK_BISA_DIRI_SENDIRI'; end if;
  update public.profiles set is_admin = p_admin where id = p_user;
  if p_admin then insert into public.user_roles (user_id, role) values (p_user, 'admin') on conflict do nothing;
  else delete from public.user_roles where user_id = p_user and role = 'admin'; end if;
  perform public._catat(case when p_admin then 'jadikan_admin' else 'cabut_admin' end, 'user:' || p_user,
                        jsonb_build_object('email', (select email from public.profiles where id = p_user)), p_alasan);
end $function$
;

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
    'judul', t.judul, 'jenis', t.jenis, 'program', t.program, 'instruksi', t.instruksi,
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

CREATE OR REPLACE FUNCTION public.hasil(p_attempt uuid)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
end $function$
;

CREATE OR REPLACE FUNCTION public.is_admin()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.user_roles where user_id = auth.uid() and role = 'admin')
      or coalesce((select is_admin from public.profiles where id = auth.uid()), false)
$function$
;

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

  select jsonb_agg(id order by sub_urut, case when t.acak_soal then random() else nomor end) into v_urut
  from (select q.id, q.nomor, min(q.nomor) over (partition by q.subtes) as sub_urut
        from public.questions q where q.tryout_id = p_tryout) s;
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

CREATE OR REPLACE FUNCTION public.ranking(p_tryout uuid, p_provinsi text DEFAULT NULL::text, p_cari text DEFAULT NULL::text, p_offset integer DEFAULT 0, p_limit integer DEFAULT 50)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare t public.tryouts; uid uuid := auth.uid();
begin
  select * into t from public.tryouts where id = p_tryout;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if not public.is_admin() and not public._ranking_dibuka(t) then
    return json_build_object('dibuka', false, 'judul', t.judul, 'jenis', t.jenis, 'program', t.program,
                             'mode_ranking', t.mode_ranking, 'pengumuman', t.pengumuman, 'selesai_tryout', t.selesai);
  end if;
  perform public._nilai_kedaluwarsa(p_tryout);
  return (
    with r as (
      select a.user_id,
             case when p.tampil_publik then coalesce(nullif(trim(p.nama_samaran), ''), p.nama, 'Peserta') else 'Peserta anonim' end as nama,
             case when p.tampil_publik then p.provinsi end as provinsi_tampil, p.provinsi,
             a.skor_rinci, a.total, a.lulus,
             greatest(0, extract(epoch from a.selesai - a.mulai))::int as durasi
      from public.attempts a join public.profiles p on p.id = a.user_id
      where a.tryout_id = p_tryout and a.status = 'selesai' and a.total is not null
        and (p_provinsi is null or p.provinsi = p_provinsi)
    ), k as (
      select r.*,
             rank() over (order by total desc, durasi asc) as rnk,
             round(100.0 * (rank() over (order by total asc) - 1) / greatest(count(*) over (), 1))::int as persentil
      from r
    ), c as (
      select * from k where p_cari is null or trim(p_cari) = '' or nama ilike '%' || trim(p_cari) || '%'
    )
    select json_build_object(
      'dibuka', true, 'judul', t.judul, 'jenis', t.jenis, 'program', t.program,
      'jumlah', (select count(*) from k),
      'jumlah_lulus', (select count(*) from k where lulus),
      'jumlah_hasil', (select count(*) from c),
      'saya', (select json_build_object('rnk', rnk, 'persentil', persentil, 'nama', nama, 'total', total,
                                        'rinci', skor_rinci, 'lulus', lulus, 'durasi', durasi) from k where user_id = uid),
      'daftar', coalesce((select json_agg(json_build_object('rnk', rnk, 'nama', nama, 'provinsi', provinsi_tampil,
                     'rinci', skor_rinci, 'total', total, 'lulus', lulus, 'durasi', durasi, 'persentil', persentil,
                     'saya', user_id = uid) order by rnk, nama)
                  from (select * from c order by rnk, nama offset greatest(p_offset, 0) limit greatest(1, least(p_limit, 200))) d), '[]'::json)
    ));
end $function$
;

CREATE OR REPLACE FUNCTION public.simpan_jawaban(p_attempt uuid, p_ubah jsonb, p_ragu jsonb DEFAULT NULL::jsonb)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a public.attempts;
begin
  select * into a from public.attempts where id = p_attempt and user_id = auth.uid() for update;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if a.status <> 'berjalan' then raise exception 'SUDAH_SELESAI'; end if;
  if now() > a.batas + interval '15 seconds' then perform public._nilai(a.id); raise exception 'WAKTU_HABIS'; end if;
  perform public._terapkan_jawaban(p_attempt, p_ubah, p_ragu);
  return json_build_object('ok', true, 'server_now', now());
end $function$
;

CREATE OR REPLACE FUNCTION public.tukar_voucher(p_kode text)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare uid uuid := auth.uid(); v public.vouchers; t public.tryouts; v_red bigint; v_gagal text;
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  if (select count(*) from public.voucher_percobaan where user_id = uid and not berhasil
       and waktu > now() - interval '15 minutes') >= 10 then
    return json_build_object('gagal', 'TERLALU_BANYAK_PERCOBAAN');
  end if;
  select * into v from public.vouchers where kode = upper(trim(coalesce(p_kode, ''))) for update;
  if not found or not v.aktif then v_gagal := 'VOUCHER_TIDAK_VALID';
  elsif v.mulai_berlaku is not null and now() < v.mulai_berlaku then v_gagal := 'VOUCHER_BELUM_BERLAKU';
  elsif v.berlaku_sampai is not null and now() > v.berlaku_sampai then v_gagal := 'VOUCHER_KEDALUWARSA';
  end if;
  if v_gagal is null then
    select * into t from public.tryouts where id = v.tryout_id;
    if exists (select 1 from public.voucher_redemptions where kode = v.kode and user_id = uid) then
      return json_build_object('tryout_id', t.id, 'judul', t.judul, 'sudah', true);
    end if;
    if v.kuota is not null and v.terpakai >= v.kuota then v_gagal := 'VOUCHER_HABIS'; end if;
  end if;
  if v_gagal is not null then
    insert into public.voucher_percobaan (user_id, berhasil) values (uid, false);
    return json_build_object('gagal', v_gagal);
  end if;

  insert into public.voucher_redemptions (kode, user_id, tryout_id) values (v.kode, uid, v.tryout_id)
    returning id into v_red;
  -- masa aktif voucher mengikuti masa aktif TO (berakhir = null)
  insert into public.entitlements (user_id, tryout_id, sumber, redemption_id) values (uid, v.tryout_id, 'voucher', v_red);
  update public.vouchers set terpakai = terpakai + 1 where kode = v.kode;
  insert into public.voucher_percobaan (user_id, berhasil) values (uid, true);
  return json_build_object('tryout_id', t.id, 'judul', t.judul, 'sudah', false);
end $function$
;

commit;
notify pgrst, 'reload schema';
