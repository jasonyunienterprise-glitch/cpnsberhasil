-- v3.17 ADMIN LEBIH MUDAH (khusus admin)
-- Aman dijalankan ulang. Tidak mengubah data apa pun saat dijalankan:
-- hanya memasang 3 fungsi untuk admin.
--
-- admin_ringkasan()                      -> angka untuk tab "Ringkasan" admin
--   (pendaftar baru, sesi berjalan, laporan soal baru, pembayaran perlu ditinjau,
--    dan kondisi tiap paket yang tampil ke peserta).
-- admin_salin_paket(paket, judul_baru)   -> menggandakan paket beserta seluruh soalnya.
--   Salinan disembunyikan dulu (tidak tampil ke peserta) sampai admin menampilkannya.
--   Voucher, peserta, hasil, dan harga TIDAK ikut tersalin.
-- admin_tambah_soal(paket, soal, nomor)  -> menambah satu soal (di akhir atau di nomor tertentu).
--   Ditolak bila paket sudah dikerjakan peserta (sama seperti import & hapus soal).
-- Salin paket dan tambah soal tercatat di Log Audit.

begin;

create or replace function public.admin_ringkasan()
returns json language plpgsql stable security definer set search_path = public as $$
declare hari timestamptz := date_trunc('day', now() at time zone 'Asia/Jakarta') at time zone 'Asia/Jakarta';
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return json_build_object(
    'pengguna',          (select count(*) from public.profiles where not is_admin),
    'daftar_hari_ini',   (select count(*) from public.profiles where not is_admin and created_at >= hari),
    'daftar_7_hari',     (select count(*) from public.profiles where not is_admin and created_at >= hari - interval '6 days'),
    'sesi_berjalan',     (select count(*) from public.attempts where status = 'berjalan' and batas > now()),
    'selesai_hari_ini',  (select count(*) from public.attempts where status = 'selesai' and selesai >= hari),
    'laporan_baru',      (select count(*) from public.laporan_soal where status = 'baru'),
    'bayar_ditinjau',    (select count(*) from public.orders where status = 'ditinjau'),
    'paket', coalesce((
      select json_agg(x order by x.program, x.tipe, x.judul) from (
        select t.id, t.judul, t.program, t.tipe, t.mode_akses, t.pakai_jadwal, t.mulai, t.selesai, t.created_at,
          (select count(*) from public.questions q where q.tryout_id = t.id) as soal,
          (select count(*) from public.questions q where q.tryout_id = t.id and coalesce(trim(q.pembahasan), '') = '') as tanpa_pembahasan,
          (select count(*) from public.questions q where q.tryout_id = t.id and q.kunci is null and q.bobot is null) as tanpa_kunci,
          (select count(*) from public.attempts a where a.tryout_id = t.id and a.status = 'selesai') as selesai_dikerjakan,
          (select count(*) from public.attempts a where a.tryout_id = t.id and a.status = 'berjalan' and a.batas > now()) as berjalan,
          (select count(*) from public.laporan_soal l where l.tryout_id = t.id and l.status = 'baru') as laporan_baru
        from public.tryouts t where t.aktif
      ) x), '[]'::json)
  );
end $$;

create or replace function public.admin_salin_paket(p_tryout uuid, p_judul text)
returns uuid language plpgsql security definer set search_path = public as $$
declare t public.tryouts; v_baru uuid := gen_random_uuid(); n int;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if length(trim(coalesce(p_judul, ''))) < 3 then raise exception 'JUDUL_WAJIB'; end if;
  select * into t from public.tryouts where id = p_tryout;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  insert into public.tryouts (id, judul, deskripsi, instruksi, program, tipe, jenis, mode_akses, perlu_voucher, pakai_jadwal,
    mulai, selesai, pengumuman, mode_ranking, durasi_menit, aktif, nilai_benar, nilai_salah, pg_twk, pg_tiu, pg_tkp,
    pg_total, pg_rinci, acak_soal, acak_opsi, pembahasan)
  values (v_baru, trim(p_judul), t.deskripsi, t.instruksi, t.program, t.tipe, t.jenis, t.mode_akses, t.perlu_voucher, t.pakai_jadwal,
    t.mulai, t.selesai, t.pengumuman, t.mode_ranking, t.durasi_menit, false, t.nilai_benar, t.nilai_salah, t.pg_twk, t.pg_tiu, t.pg_tkp,
    t.pg_total, t.pg_rinci, t.acak_soal, t.acak_opsi, t.pembahasan);
  insert into public.questions (tryout_id, nomor, subtes, topik, soal, gambar, opsi, kunci, bobot, pembahasan)
  select v_baru, nomor, subtes, topik, soal, gambar, opsi, kunci, bobot, pembahasan
  from public.questions where tryout_id = p_tryout order by nomor;
  get diagnostics n = row_count;
  perform public._catat('salin_paket', 'tryout:' || v_baru,
    jsonb_build_object('dari', p_tryout, 'judul_asal', t.judul, 'judul', trim(p_judul), 'soal', n), null);
  return v_baru;
end $$;

create or replace function public.admin_tambah_soal(p_tryout uuid, p_soal jsonb, p_nomor int default null)
returns int language plpgsql security definer set search_path = public as $$
declare n int; v_nomor int; v_subtes text := upper(trim(coalesce(p_soal->>'subtes', '')));
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  perform 1 from public.tryouts where id = p_tryout for update;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if exists (select 1 from public.attempts where tryout_id = p_tryout and status <> 'diarsipkan') then
    raise exception 'SUDAH_ADA_PESERTA';
  end if;
  if v_subtes = '' or length(trim(coalesce(p_soal->>'soal', ''))) = 0
     or jsonb_typeof(p_soal->'opsi') is distinct from 'object'
     or (select count(*) from jsonb_object_keys(p_soal->'opsi')) < 2
     or (nullif(trim(coalesce(p_soal->>'kunci', '')), '') is null and jsonb_typeof(p_soal->'bobot') is distinct from 'object') then
    raise exception 'SOAL_TIDAK_LENGKAP';
  end if;
  select count(*) into n from public.questions where tryout_id = p_tryout;
  v_nomor := case when p_nomor is null or p_nomor > n then n + 1 when p_nomor < 1 then 1 else p_nomor end;
  -- geser nomor di belakangnya: 2 langkah supaya tidak bentrok dengan kunci unik (paket, nomor)
  update public.questions set nomor = -nomor where tryout_id = p_tryout and nomor >= v_nomor;
  update public.questions set nomor = -nomor + 1 where tryout_id = p_tryout and nomor < 0;
  update public.soal_tersimpan set nomor = -nomor where tryout_id = p_tryout and nomor >= v_nomor;
  update public.soal_tersimpan set nomor = -nomor + 1 where tryout_id = p_tryout and nomor < 0;
  insert into public.questions (tryout_id, nomor, subtes, topik, soal, gambar, opsi, kunci, bobot, pembahasan)
  values (p_tryout, v_nomor, v_subtes, nullif(trim(coalesce(p_soal->>'topik', '')), ''), p_soal->>'soal',
          nullif(trim(coalesce(p_soal->>'gambar', '')), ''), p_soal->'opsi',
          nullif(upper(trim(coalesce(p_soal->>'kunci', ''))), ''), case when jsonb_typeof(p_soal->'bobot') = 'object' then p_soal->'bobot' end,
          nullif(trim(coalesce(p_soal->>'pembahasan', '')), ''));
  perform public._catat('tambah_soal', 'tryout:' || p_tryout,
    jsonb_build_object('nomor', v_nomor, 'subtes', v_subtes, 'soal', left(p_soal->>'soal', 200), 'jumlah', n + 1), null);
  return v_nomor;
end $$;

revoke all on function public.admin_ringkasan() from public, anon;
revoke all on function public.admin_salin_paket(uuid, text) from public, anon;
revoke all on function public.admin_tambah_soal(uuid, jsonb, int) from public, anon;
grant execute on function public.admin_ringkasan() to authenticated;
grant execute on function public.admin_salin_paket(uuid, text) to authenticated;
grant execute on function public.admin_tambah_soal(uuid, jsonb, int) to authenticated;

commit;
notify pgrst, 'reload schema';
