-- ============================================================
--  CPNS BERHASIL — BATALKAN migrasi v3.9 (kembali ke keadaan v3.8)
--  Fungsi simpan_jawaban, selesaikan, admin_peserta dikembalikan
--  persis seperti sebelum v3.9. Jawaban dan skor yang sudah ada
--  TIDAK berubah. Kolom disimpan_at dibiarkan (tidak dipakai lagi,
--  tidak mengganggu). Aman dijalankan ulang.
-- ============================================================
begin;

drop function if exists public.selesaikan(uuid, jsonb, jsonb);
drop function if exists public._terapkan_jawaban(uuid, jsonb, jsonb);

create or replace function public.simpan_jawaban(p_attempt uuid, p_ubah jsonb, p_ragu jsonb default null)
returns json language plpgsql security definer set search_path = public as $$
declare a public.attempts; v_set jsonb; v_hapus text[];
begin
  select * into a from public.attempts where id = p_attempt and user_id = auth.uid() for update;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if a.status <> 'berjalan' then raise exception 'SUDAH_SELESAI'; end if;
  if now() > a.batas + interval '15 seconds' then perform public._nilai(a.id); raise exception 'WAKTU_HABIS'; end if;

  select coalesce(jsonb_object_agg(key, upper(value #>> '{}')) filter (where jsonb_typeof(value) = 'string' and upper(value #>> '{}') in ('A','B','C','D','E')), '{}'::jsonb),
         coalesce(array_agg(key) filter (where jsonb_typeof(value) = 'null'), '{}')
    into v_set, v_hapus
  from jsonb_each(coalesce(p_ubah,'{}'::jsonb));

  update public.attempts
     set jawaban = (jawaban || v_set) - v_hapus,
         ragu = case when p_ragu is not null and jsonb_typeof(p_ragu) = 'array' then p_ragu else ragu end
   where id = p_attempt;
  return json_build_object('ok', true, 'server_now', now());
end $$;

create or replace function public.selesaikan(p_attempt uuid)
returns json language plpgsql security definer set search_path = public as $$
declare a public.attempts;
begin
  select * into a from public.attempts where id = p_attempt and user_id = auth.uid();
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  perform public._nilai(p_attempt);   -- idempoten
  select * into a from public.attempts where id = p_attempt;
  return json_build_object('total', a.total, 'rinci', a.skor_rinci, 'lulus', a.lulus);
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
    'daftar', coalesce((select json_agg(row_to_json(x) order by x.status = 'diarsipkan', x.total desc nulls last) from (
      select a.id as attempt_id, a.user_id, p.nama, p.nama_samaran, p.email, p.no_wa, p.provinsi, p.instansi, a.mulai, a.selesai,
             a.batas, a.status, a.alasan_arsip, a.skor_rinci, a.total, a.lulus, a.benar, a.salah, a.kosong,
             a.jumlah_pindah_tab, a.detik_di_luar, a.perpanjangan_menit
      from public.attempts a join public.profiles p on p.id = a.user_id
      where a.tryout_id = p_tryout) x), '[]'::json));
end $$;

grant execute on function public.selesaikan(uuid) to authenticated;

commit;
notify pgrst, 'reload schema';
