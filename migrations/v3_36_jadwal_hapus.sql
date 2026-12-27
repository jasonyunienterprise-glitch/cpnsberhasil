-- v3.36 MASA SIMPAN PSIKOTES 24 BULAN. Jalankan SETELAH situs versi laporan terbit, karena pemberitahuannya ada di situs itu.
-- Setiap malam, hasil dan laporan psikotes yang lebih tua dari 24 bulan dihapus. Aman dijalankan ulang.
-- Berhenti: select cron.unschedule('psikotes_kedaluwarsa');
create extension if not exists pg_cron;
select cron.unschedule(jobid) from cron.job where jobname = 'psikotes_kedaluwarsa';
select cron.schedule('psikotes_kedaluwarsa', '41 19 * * *', 'select public._psikotes_kedaluwarsa()');
