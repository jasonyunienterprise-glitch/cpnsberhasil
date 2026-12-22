-- Data awal untuk 27_uji_v3_26.sql, dimasukkan sebelum migrasi dijalankan.
\set ON_ERROR_STOP on
update public.live_atur set tg_aktif = false where id = 1;
insert into public.followup_template (nama, isi, oleh) values ('Uji diubah admin', 'milik admin', 'a@uji.id');
update public.followup_template set isi = 'diubah admin', oleh = 'a@uji.id' where nama = 'Ajak ikut tryout';
insert into public.tryouts (id, judul, program, tipe, jenis, mode_akses, pakai_jadwal, mode_ranking, durasi_menit, nilai_benar, nilai_salah, pg_rinci, instruksi) values
  ('26000000-0000-0000-0000-000000000001', 'Uji 26 SKD', 'SKD', 'FULL', 'SKD', 'gratis', false, 'langsung', 100, 5, 0, '{"TKP":166,"TWK":65,"TIU":80}', null),
  ('26000000-0000-0000-0000-000000000002', 'Uji 26 SKB', 'SKB', 'MINI', 'MINI', 'gratis', false, 'langsung', 25, 4, -1, null, '  '),
  ('26000000-0000-0000-0000-000000000003', 'Uji 26 terisi', 'SKB', 'MINI', 'MINI', 'gratis', false, 'langsung', 25, 4, 0, null, 'instruksi lama');
insert into public.questions (tryout_id, nomor, subtes, soal, opsi, kunci) values
  ('26000000-0000-0000-0000-000000000001', 1, 'TWK', 'a', '{"A":"1","B":"2"}', 'A'), ('26000000-0000-0000-0000-000000000001', 2, 'TIU', 'b', '{"A":"1","B":"2"}', 'A'),
  ('26000000-0000-0000-0000-000000000002', 1, 'Hukum', 'c', '{"A":"1","B":"2"}', 'A'), ('26000000-0000-0000-0000-000000000003', 1, 'Hukum', 'd', '{"A":"1","B":"2"}', 'A');
insert into public.questions (tryout_id, nomor, subtes, soal, opsi, bobot) values
  ('26000000-0000-0000-0000-000000000001', 3, 'TKP', 'e', '{"A":"1","B":"2"}', '{"A":1,"B":5}');
