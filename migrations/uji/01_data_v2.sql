-- Data contoh dalam bentuk v2 (sebelum migrasi), untuk memastikan migrasi tidak merusak data lama.
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000000a', 'a@uji.id', '{"full_name":"Peserta A"}'),
  ('00000000-0000-0000-0000-00000000000b', 'b@uji.id', '{"full_name":"Peserta B"}'),
  ('00000000-0000-0000-0000-00000000000c', 'c@uji.id', '{"full_name":"Peserta C"}'),
  ('00000000-0000-0000-0000-0000000000ad', 'admin@uji.id', '{"full_name":"Admin"}');
update public.profiles set provinsi = 'Bali';
update public.profiles set is_admin = true where email = 'admin@uji.id';

insert into public.tryouts (id, judul, jenis, mulai, selesai, pengumuman, durasi_menit, perlu_voucher, pembahasan) values
  ('10000000-0000-0000-0000-000000000001', 'SKD Gratis Batch 1', 'SKD', now() - interval '1 day', now() + interval '5 days', now() + interval '6 days', 100, false, 'setelah_tutup'),
  ('10000000-0000-0000-0000-000000000002', 'SKB Hukum Voucher',  'SKB', now() - interval '1 day', now() + interval '5 days', null, 90, true, 'setelah_tutup'),
  ('10000000-0000-0000-0000-000000000003', 'Mini TIU',           'MINI', now() - interval '1 day', now() + interval '5 days', null, 10, false, 'langsung');

insert into public.questions (tryout_id, nomor, subtes, soal, opsi, kunci, bobot)
select t.id, n, case when n <= 2 then 'TWK' else 'TKP' end, 'Soal ' || n,
       '{"A":"a","B":"b","C":"c","D":"d","E":"e"}'::jsonb,
       case when n <= 2 then 'A' end,
       case when n > 2 then '{"A":1,"B":2,"C":3,"D":4,"E":5}'::jsonb end
from public.tryouts t cross join generate_series(1, 3) n;

insert into public.vouchers (kode, tryout_id, kuota, terpakai) values ('BC-SATU', '10000000-0000-0000-0000-000000000002', 1, 1);
insert into public.vouchers (kode, tryout_id, kuota) values ('BC-BANYAK', '10000000-0000-0000-0000-000000000002', 100);
insert into public.akses (user_id, tryout_id, kode) values ('00000000-0000-0000-0000-00000000000a', '10000000-0000-0000-0000-000000000002', 'BC-SATU');

-- attempt A pada SKD Gratis, sudah selesai (v2)
insert into public.attempts (id, tryout_id, user_id, mulai, batas, selesai, jawaban, total)
values ('20000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000a',
        now() - interval '2 hours', now() - interval '20 minutes', now() - interval '1 hour', '{}'::jsonb, 10);
