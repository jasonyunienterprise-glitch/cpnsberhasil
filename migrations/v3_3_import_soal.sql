-- =====================================================================
-- CPNS Berhasil — Migrasi v3.3: import soal tidak terhalang hasil yang sudah di-reset
-- Jalankan SETELAH v3_2_harga_profil.sql. Aman dijalankan ulang.
-- Sejak v3, "reset" mengarsipkan hasil (status 'diarsipkan'), tidak menghapusnya.
-- Import soal sekarang hanya ditolak bila masih ada hasil peserta yang AKTIF
-- (sedang mengerjakan atau sudah selesai). Hasil yang diarsipkan tetap tersimpan
-- sebagai riwayat beserta skornya.
-- =====================================================================
begin;

create or replace function public.admin_import_soal(p_tryout uuid, p_soal jsonb)
returns int language plpgsql security definer set search_path = public as $$
declare r jsonb; i int := 0;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if exists (select 1 from public.attempts where tryout_id = p_tryout and status <> 'diarsipkan') then
    raise exception 'SUDAH_ADA_PESERTA';
  end if;
  delete from public.questions where tryout_id = p_tryout;
  for r in select * from jsonb_array_elements(p_soal) loop
    i := i + 1;
    insert into public.questions (tryout_id, nomor, subtes, soal, gambar, opsi, kunci, bobot, pembahasan)
    values (p_tryout, i, upper(trim(r->>'subtes')), r->>'soal', nullif(r->>'gambar',''), r->'opsi',
            nullif(upper(r->>'kunci'),''), case when jsonb_typeof(r->'bobot') = 'object' then r->'bobot' end,
            nullif(r->>'pembahasan',''));
  end loop;
  perform public._catat('import_soal', 'tryout:' || p_tryout, jsonb_build_object('jumlah', i), null);
  return i;
end $$;

commit;
