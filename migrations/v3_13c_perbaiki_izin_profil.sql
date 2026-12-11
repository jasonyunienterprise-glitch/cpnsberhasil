-- PERBAIKAN IZIN PROFIL setelah database.sql lama dijalankan ulang (11 Des 2026).
-- database.sql lama mencabut izin peserta mengubah kolom program_minat dan wa_info,
-- sehingga tombol Simpan profil gagal: "permission denied for table profiles".
-- Ini mengembalikan izin persis seperti v3_1_profil.sql. Tidak mengubah data.
grant update (nama, no_wa, provinsi, instansi, nama_samaran, tampil_publik, program_minat, wa_info)
  on public.profiles to authenticated;
notify pgrst, 'reload schema';
