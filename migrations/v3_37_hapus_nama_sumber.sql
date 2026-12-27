-- v3.37 Melepas keterangan penyusun dan sumber buku dari tes psikotes, supaya tidak lagi dikirim ke peserta.
-- Hanya menghapus teks keterangan. Soal, kunci, waktu, batas nilai, hasil, dan akses tidak berubah. Aman dijalankan ulang.
update public.psikotes_tes set pengaturan = pengaturan - 'sumber' where pengaturan ? 'sumber';
select count(*) as tersisa from public.psikotes_tes where pengaturan ? 'sumber';
