-- =====================================================================
-- PERBAIKAN DATA setelah insiden 11 Des 2026 (jalankan SETELAH v3_13_perbaiki_database_lama.sql).
-- Selama fungsi lama aktif:
--   a) peserta yang MENGIRIM ujian: skor dihitung benar (rumus sama), tetapi status sesi
--      tertinggal "berjalan" -> tidak masuk ranking. Perbaikan: status diset "selesai".
--      Skor, jawaban, dan waktu selesai TIDAK diubah.
--   b) peserta yang MEMAKAI VOUCHER: kuota voucher terpakai, tetapi akses tidak dibuat.
--      Perbaikan: catat pemakaian voucher & buka aksesnya (kuota tidak dihitung dua kali).
--
-- LANGKAH 1 (hanya membaca, aman): jalankan bagian CEK dulu dan lihat jumlahnya.
-- LANGKAH 2: jalankan bagian PERBAIKAN.
-- =====================================================================

-- ---------- CEK (hanya membaca) ----------
select 'a) sesi selesai tapi status tertinggal' as masalah, count(*) as jumlah
from public.attempts where status = 'berjalan' and selesai is not null
union all
select 'b) voucher terpakai tanpa akses', count(*)
from public.akses k join public.vouchers v on v.kode = k.kode
where not exists (select 1 from public.voucher_redemptions r where r.kode = k.kode and r.user_id = k.user_id);

-- ---------- PERBAIKAN ----------
begin;
update public.attempts set status = 'selesai'
where status = 'berjalan' and selesai is not null;

with baru as (
  insert into public.voucher_redemptions (kode, user_id, tryout_id, created_at)
  select k.kode, k.user_id, k.tryout_id, k.created_at
  from public.akses k join public.vouchers v on v.kode = k.kode
  where not exists (select 1 from public.voucher_redemptions r where r.kode = k.kode and r.user_id = k.user_id)
  on conflict (kode, user_id) do nothing
  returning id, user_id, tryout_id, created_at)
insert into public.entitlements (user_id, tryout_id, sumber, redemption_id, mulai, created_at)
select user_id, tryout_id, 'voucher', id, created_at, created_at from baru;
commit;
