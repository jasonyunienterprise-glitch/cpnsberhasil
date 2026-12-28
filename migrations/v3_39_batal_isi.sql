-- Mengembalikan isi soal psikotes seperti sebelum audit v3.39, dari cadangan_psikotes_soal_v3_39. Aman dijalankan ulang.
-- Isi hasil audit dan perubahan admin sesudahnya tetap tersimpan di riwayat. Hasil peserta tidak berubah.
begin;
set local lock_timeout = '15s';
lock table public.psikotes_soal in access exclusive mode;
select set_config('psikotes.sebab', 'Kembali ke isi sebelum audit', true);
update public.psikotes_soal s set soal = c.soal, gambar = c.gambar, opsi = c.opsi, kunci = c.kunci, pembahasan = c.pembahasan, cek = c.cek, catatan = c.catatan,
  aktif = true, status = null, masalah = '', alasan = '', saran = null, prioritas = 3, diperiksa = null
from public.cadangan_psikotes_soal_v3_39 c where c.id = s.id;
commit;
select count(*) as soal_sama_dengan_cadangan from public.psikotes_soal s join public.cadangan_psikotes_soal_v3_39 c using (id)
where (s.soal, s.opsi, s.kunci, s.pembahasan) is not distinct from (c.soal, c.opsi, c.kunci, c.pembahasan);
