-- ============================================================
--  CPNS BERHASIL — BATALKAN migrasi v3.12 (kartu dashboard)
--  Fungsi dihapus; dashboard otomatis kembali memakai
--  rekomendasi otomatis. Tabel dashboard_kartu dan file di bucket
--  "dashboard" dibiarkan (hapus manual bila benar-benar tidak dipakai).
--  Aman dijalankan ulang.
-- ============================================================
begin;
drop function if exists public.kartu_dashboard(text);
drop function if exists public.admin_kartu_dashboard();
drop function if exists public.admin_simpan_kartu(text, text, jsonb);
drop function if exists public.admin_terbitkan_kartu(text, text);
drop function if exists public.admin_nonaktifkan_kartu(text, text);
drop function if exists public.admin_gambar_kartu_tak_terpakai();
drop function if exists public._catat_kartu(text, text, text, jsonb);
drop function if exists public._cek_kartu(text, text, jsonb, boolean);
commit;
