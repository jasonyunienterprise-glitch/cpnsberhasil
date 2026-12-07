-- ============================================================
--  CPNS BERHASIL — BATALKAN migrasi v3.10 (kembali ke keadaan v3.9)
--  Fungsi baru dihapus, hasil() dan daftar_tryout() dikembalikan
--  seperti sebelumnya, pencatatan riwayat soal dihentikan.
--  Tabel laporan_soal, soal_tersimpan, soal_riwayat dan kolom
--  questions.versi DIBIARKAN (data tidak hilang, tidak mengganggu).
--  Skor, ranking, dan jawaban tidak berubah. Aman dijalankan ulang.
-- ============================================================
begin;

drop trigger if exists questions_riwayat on public.questions;
drop function if exists public._riwayat_soal();
drop function if exists public.lapor_soal(uuid, text, text);
drop function if exists public.admin_laporan(text);
drop function if exists public.admin_ubah_laporan(uuid[], text, text);
drop function if exists public.admin_koreksi_soal(uuid, jsonb, text, uuid[]);
drop function if exists public.admin_dampak_koreksi(uuid);
drop function if exists public.simpan_soal(uuid, uuid, boolean);
drop function if exists public.soal_tersimpan_saya();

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
    -- ringkasan per sub-materi (selalu ada, tanpa membuka kunci jawaban)
    'topik', (
      select coalesce(json_agg(json_build_object('subtes', z.subtes, 'topik', z.topik, 'jumlah', z.n,
                                                 'benar', z.benar, 'poin', z.poin, 'maks', z.maks)
                               order by z.subtes, z.topik), '[]'::json)
      from (
        select q.subtes, q.topik, count(*) as n,
               count(*) filter (where q.kunci is not null and upper(a.jawaban->>q.id::text) = q.kunci) as benar,
               -- sama dengan cara hitung _nilai()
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
      select json_agg(json_build_object('subtes', q.subtes, 'topik', q.topik, 'soal', q.soal, 'gambar', q.gambar,
               'opsi', q.opsi, 'urutan_opsi', a.urutan_opsi->q.id::text,
               'kunci', q.kunci, 'bobot', q.bobot, 'pembahasan', q.pembahasan,
               'jawab', a.jawaban->>q.id::text) order by coalesce(u.ord, 100000 + q.nomor))
      from public.questions q
      left join lateral (select ord from jsonb_array_elements_text(coalesce(a.urutan, '[]'::jsonb)) with ordinality e(qid, ord)
                         where e.qid = q.id::text) u on true
      where q.tryout_id = t.id) else null end);
end $$;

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
             a.id as attempt_id, a.batas as attempt_batas, a.selesai as attempt_selesai, a.total, a.skor_rinci, a.lulus
      from public.tryouts t
      cross join lateral (select public._status_akses(uid, t.id) as v) s
      left join public.attempts a on a.tryout_id = t.id and a.user_id = uid and a.status <> 'diarsipkan'
      where (t.aktif or a.id is not null) and (p_program is null or t.program = p_program)
    ) x), '[]'::json);
end $$;

commit;
notify pgrst, 'reload schema';
