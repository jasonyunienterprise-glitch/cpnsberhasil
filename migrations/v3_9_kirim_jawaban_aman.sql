-- ============================================================
--  CPNS BERHASIL — Migrasi v3.9: kirim jawaban dengan aman
--
--  Masalah yang ditutup: bila peserta menekan "Selesai" saat
--  jawaban terakhir masih dalam perjalanan (atau gagal terkirim),
--  attempt sudah dinilai lebih dulu dan jawaban itu ditolak
--  (SUDAH_SELESAI). Akibatnya jawaban terakhir tercatat kosong.
--
--  Perubahan:
--  1. selesaikan(p_attempt, p_ubah, p_ragu): sisa jawaban ikut
--     dikirim di dalam panggilan yang sama, disimpan lalu dinilai
--     dalam SATU transaksi. Panggilan lama selesaikan(p_attempt)
--     tetap berjalan (argumen lain punya nilai bawaan).
--  2. Kolom attempts.disimpan_at: waktu jawaban terakhir tersimpan.
--  3. admin_peserta menambah jumlah_jawaban dan disimpan_at.
--
--  TIDAK mengubah _nilai (cara menghitung skor), skor lama,
--  ranking, atau aturan akses. Aman dijalankan ulang.
-- ============================================================
begin;

alter table public.attempts add column if not exists disimpan_at timestamptz;

-- Pecah p_ubah menjadi jawaban yang diisi (A–E) dan yang dihapus (null)
create or replace function public._terapkan_jawaban(p_attempt uuid, p_ubah jsonb, p_ragu jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare v_set jsonb; v_hapus text[];
begin
  select coalesce(jsonb_object_agg(key, upper(value #>> '{}')) filter (where jsonb_typeof(value) = 'string' and upper(value #>> '{}') in ('A','B','C','D','E')), '{}'::jsonb),
         coalesce(array_agg(key) filter (where jsonb_typeof(value) = 'null'), '{}')
    into v_set, v_hapus
  from jsonb_each(case when jsonb_typeof(p_ubah) = 'object' then p_ubah else '{}'::jsonb end);

  update public.attempts
     set jawaban = (jawaban || v_set) - v_hapus,
         ragu = case when p_ragu is not null and jsonb_typeof(p_ragu) = 'array' then p_ragu else ragu end,
         disimpan_at = now()
   where id = p_attempt;
end $$;

create or replace function public.simpan_jawaban(p_attempt uuid, p_ubah jsonb, p_ragu jsonb default null)
returns json language plpgsql security definer set search_path = public as $$
declare a public.attempts;
begin
  select * into a from public.attempts where id = p_attempt and user_id = auth.uid() for update;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if a.status <> 'berjalan' then raise exception 'SUDAH_SELESAI'; end if;
  if now() > a.batas + interval '15 seconds' then perform public._nilai(a.id); raise exception 'WAKTU_HABIS'; end if;
  perform public._terapkan_jawaban(p_attempt, p_ubah, p_ragu);
  return json_build_object('ok', true, 'server_now', now());
end $$;

drop function if exists public.selesaikan(uuid);
create or replace function public.selesaikan(p_attempt uuid, p_ubah jsonb default null, p_ragu jsonb default null)
returns json language plpgsql security definer set search_path = public as $$
declare a public.attempts; v_diterima boolean := false;
begin
  -- kunci baris: simpan_jawaban yang datang bersamaan menunggu sampai penilaian selesai
  select * into a from public.attempts where id = p_attempt and user_id = auth.uid() for update;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if a.status = 'berjalan' and now() <= a.batas + interval '15 seconds'
     and (p_ubah is not null or p_ragu is not null) then
    perform public._terapkan_jawaban(p_attempt, p_ubah, p_ragu);
    v_diterima := true;
  end if;
  perform public._nilai(p_attempt);   -- idempoten: attempt yang sudah selesai tidak dinilai ulang
  select * into a from public.attempts where id = p_attempt;
  return json_build_object('total', a.total, 'rinci', a.skor_rinci, 'lulus', a.lulus,
                           'selesai', a.selesai, 'jumlah_jawaban', (select count(*) from jsonb_object_keys(coalesce(a.jawaban, '{}'::jsonb))),
                           'sisa_diterima', v_diterima);
end $$;

create or replace function public.admin_peserta(p_tryout uuid)
returns json language plpgsql security definer set search_path = public as $$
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
end $$;

revoke execute on function public._terapkan_jawaban(uuid, jsonb, jsonb) from public, anon, authenticated;
revoke execute on function public.selesaikan(uuid, jsonb, jsonb) from public, anon;
grant execute on function public.selesaikan(uuid, jsonb, jsonb) to authenticated;

commit;

-- minta API Supabase memuat ulang daftar fungsi
notify pgrst, 'reload schema';
