-- ============================================================
--  CPNS BERHASIL — BATALKAN migrasi v3.11 (kembali ke keadaan v3.10)
--  Fungsi nilai ulang dihapus dan hasil() dikembalikan.
--  PERHATIAN: skor yang SUDAH dinilai ulang TIDAK dikembalikan oleh
--  skrip ini. Batalkan dulu lewat Admin (Batalkan penilaian ulang)
--  bila perlu. Tabel riwayat dibiarkan. Aman dijalankan ulang.
-- ============================================================
begin;
drop function if exists public.admin_nilai_ulang(uuid, text, text);
drop function if exists public.admin_batal_nilai_ulang(bigint, text);
drop function if exists public._skor_ulang(uuid);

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
end $$;

commit;
notify pgrst, 'reload schema';
