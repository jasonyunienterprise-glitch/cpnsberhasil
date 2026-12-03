-- Uji migrasi v3. Setiap blok gagal dengan pesan jelas bila aturan bisnis dilanggar.
\set ON_ERROR_STOP on
set client_min_messages = warning;

create or replace function pg_temp.sebagai(p uuid) returns void language sql as $$ select set_config('uji.uid', coalesce(p::text, ''), false) $$;
create or replace function pg_temp.harap_error(p_sql text, p_kode text) returns void language plpgsql as $$
begin
  execute p_sql;
  raise exception 'GAGAL UJI: diharapkan error % dari: %', p_kode, p_sql;
exception when others then
  if sqlerrm like 'GAGAL UJI%' then raise; end if;
  if position(p_kode in sqlerrm) = 0 then raise exception 'GAGAL UJI: error salah. Diharapkan %, didapat: %', p_kode, sqlerrm; end if;
end $$;

\echo '1. Data lama terbawa dengan benar'
do $$ begin
  assert (select mode_akses from tryouts where id = '10000000-0000-0000-0000-000000000001') = 'gratis', 'TO tanpa voucher harus jadi gratis';
  assert (select mode_akses from tryouts where id = '10000000-0000-0000-0000-000000000002') = 'voucher', 'TO voucher tetap voucher';
  assert (select program from tryouts where id = '10000000-0000-0000-0000-000000000002') = 'SKB', 'SKB terbawa';
  assert (select tipe from tryouts where id = '10000000-0000-0000-0000-000000000003') = 'MINI', 'MINI terbawa';
  assert (select mode_ranking from tryouts where id = '10000000-0000-0000-0000-000000000001') = 'tanggal', 'ranking lama ikut tanggal';
  assert (select count(*) from entitlements where user_id = '00000000-0000-0000-0000-00000000000a' and sumber = 'voucher') = 1, 'akses voucher A dipindahkan';
  assert (select count(*) from voucher_redemptions) = 1, 'redemption dipindahkan';
  assert (select status from attempts where id = '20000000-0000-0000-0000-000000000001') = 'selesai', 'attempt lama berstatus selesai';
  assert (select count(*) from user_roles where role = 'admin') = 1, 'admin disalin ke user_roles';
end $$;

\echo '2. Satu attempt per TO, refresh tidak membuat attempt baru'
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000b');
do $$ declare a1 uuid; a2 uuid; begin
  a1 := mulai_tryout('10000000-0000-0000-0000-000000000001');
  a2 := mulai_tryout('10000000-0000-0000-0000-000000000001');
  assert a1 = a2, 'mulai dua kali harus mengembalikan attempt yang sama';
  assert (select count(*) from attempts where user_id = '00000000-0000-0000-0000-00000000000b') = 1, 'hanya satu attempt';
end $$;
select pg_temp.harap_error($$insert into attempts (tryout_id, user_id, batas) values ('10000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000b', now())$$, 'attempts_satu_aktif');

\echo '3. Kunci jawaban tidak terkirim saat ujian'
do $$ declare j json; begin
  j := ambil_soal((select id from attempts where user_id = '00000000-0000-0000-0000-00000000000b'));
  assert j::text not like '%"kunci"%' and j::text not like '%"bobot"%', 'kunci/bobot bocor ke peserta';
end $$;

\echo '4. Submit idempoten, jawaban tidak bisa diubah setelah selesai'
do $$ declare a uuid := (select id from attempts where user_id = '00000000-0000-0000-0000-00000000000b'); r1 json; r2 json; begin
  perform simpan_jawaban(a, '{}'::jsonb || jsonb_build_object((select id::text from questions where tryout_id = '10000000-0000-0000-0000-000000000001' and nomor = 1), 'A'));
  r1 := selesaikan(a); r2 := selesaikan(a);
  assert r1::text = r2::text, 'selesaikan dua kali harus sama';
  assert (select total from attempts where id = a) = 5, 'skor 1 benar = 5';
end $$;
select pg_temp.harap_error($$select simpan_jawaban((select id from attempts where user_id = '00000000-0000-0000-0000-00000000000b'), '{}'::jsonb)$$, 'SUDAH_SELESAI');

\echo '5. Pindah tab tercatat dan dibatasi'
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000c');
do $$ declare a uuid; r json; begin
  a := mulai_tryout('10000000-0000-0000-0000-000000000003');
  perform catat_pindah_tab(a, 'keluar');
  r := catat_pindah_tab(a, 'keluar');            -- < 2 detik: tidak dihitung
  perform catat_pindah_tab(a, 'kembali', 42);
  assert (select jumlah_pindah_tab from attempts where id = a) = 1, 'pindah tab ganda dalam 2 detik dihitung sekali';
  assert (select detik_di_luar from attempts where id = a) = 0 or (select detik_di_luar from attempts where id = a) <= 42, 'durasi tidak melebihi lama ujian';
end $$;

\echo '6. TO berbayar terkunci sebelum bayar'
select pg_temp.sebagai(null);
insert into tryouts (id, judul, program, tipe, mode_akses, pakai_jadwal, mode_ranking, durasi_menit, pembahasan) values
  ('10000000-0000-0000-0000-000000000004', 'SKD Premium 1', 'SKD', 'FULL', 'berbayar', false, 'langsung', 100, 'langsung'),
  ('10000000-0000-0000-0000-000000000005', 'SKD Premium 2', 'SKD', 'FULL', 'berbayar', false, 'langsung', 100, 'langsung');
insert into questions (tryout_id, nomor, subtes, soal, opsi, kunci)
select t, 1, 'TIU', 'Soal', '{"A":"a","B":"b"}'::jsonb, 'A' from unnest(array['10000000-0000-0000-0000-000000000004'::uuid, '10000000-0000-0000-0000-000000000005']) t;
do $$ begin
  assert (select jenis from tryouts where id = '10000000-0000-0000-0000-000000000004') = 'SKD', 'jenis tersinkron';
  assert (select perlu_voucher from tryouts where id = '10000000-0000-0000-0000-000000000004') = false, 'perlu_voucher tersinkron';
end $$;
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000b');
select pg_temp.harap_error($$select mulai_tryout('10000000-0000-0000-0000-000000000004')$$, 'PERLU_BELI');

\echo '7. Paket: satu pembayaran membuka semua isi, tanggal sama, tanpa akses ganda'
insert into products (id, nama, program, jenis, harga, durasi_hari, status) values
  ('30000000-0000-0000-0000-000000000001', 'Paket Premium SKD', 'SKD', 'paket', 99000, 30, 'published'),
  ('30000000-0000-0000-0000-000000000002', 'Premium 1 satuan',  'SKD', 'satuan', 39000, 14, 'published');
insert into product_items (product_id, tryout_id) values
  ('30000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000004'),
  ('30000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000005'),
  ('30000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000004');
insert into product_items (product_id, category_id) select '30000000-0000-0000-0000-000000000001', id from categories where slug = 'twk';
insert into learning_materials (id, category_id, judul, tipe, isi, status)
select '40000000-0000-0000-0000-000000000001', id, 'Pancasila', 'artikel', 'Isi materi', 'published' from categories where slug = 'twk';

select pg_temp.sebagai(null);
do $$ declare o json; r1 json; r2 json; begin
  o := _buat_order('00000000-0000-0000-0000-00000000000b', '30000000-0000-0000-0000-000000000001');
  assert (o->>'total')::int = 99000, 'harga dari database';
  r1 := _lunasi_order(o->>'kode', 'qris');
  r2 := _lunasi_order(o->>'kode', 'qris');      -- webhook dikirim ulang
  assert (r1->>'akses_baru')::int = 3, 'paket membuka 2 TO + 1 kategori materi';
  assert (r2->>'akses_baru')::int = 0, 'notifikasi ulang tidak membuat akses ganda';
  assert (select count(distinct (mulai, berakhir)) from entitlements where order_item_id is not null) = 1, 'semua isi paket bertanggal sama';
  assert (select bool_and(berakhir = mulai + interval '30 days') from entitlements where order_item_id is not null), 'masa aktif 30 hari';
end $$;

\echo '8. Perubahan isi paket tidak berlaku mundur'
delete from product_items where product_id = '30000000-0000-0000-0000-000000000001' and tryout_id = '10000000-0000-0000-0000-000000000005';
do $$ begin
  assert (select jsonb_array_length(isi->'tryout') from order_items limit 1) = 2, 'salinan isi order tetap 2 TO';
  assert (select count(*) from entitlements where order_item_id is not null and tryout_id is not null) = 2, 'akses tetap 2 TO';
end $$;
insert into product_items (product_id, tryout_id) values ('30000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000005');

\echo '9. Akses terbuka setelah lunas; beli ulang ditolak'
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000b');
do $$ declare a uuid; begin
  a := mulai_tryout('10000000-0000-0000-0000-000000000004');
  assert a is not null, 'TO berbayar bisa dimulai setelah lunas';
  assert (ambil_materi('40000000-0000-0000-0000-000000000001')->>'isi') = 'Isi materi', 'materi terbuka untuk pembeli';
end $$;
select pg_temp.sebagai(null);
select pg_temp.harap_error($$select _buat_order('00000000-0000-0000-0000-00000000000b', '30000000-0000-0000-0000-000000000002')$$, 'SUDAH_PUNYA_AKSES');
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000c');
select pg_temp.harap_error($$select ambil_materi('40000000-0000-0000-0000-000000000001')$$, 'MATERI_TERKUNCI');

\echo '10. Kedaluwarsa: akses terkunci, ujian yang sedang berjalan tetap bisa diselesaikan'
select pg_temp.sebagai(null);
update entitlements set mulai = now() - interval '31 days', berakhir = now() - interval '1 day' where order_item_id is not null;
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000b');
do $$ declare a uuid := (select id from attempts where tryout_id = '10000000-0000-0000-0000-000000000004' and user_id = '00000000-0000-0000-0000-00000000000b'); begin
  assert (_status_akses('00000000-0000-0000-0000-00000000000b', '10000000-0000-0000-0000-000000000005')->>'status') = 'kedaluwarsa', 'status kedaluwarsa';
  perform simpan_jawaban(a, '{}'::jsonb);        -- tidak error: attempt berjalan tetap boleh selesai
  perform selesaikan(a);
end $$;
select pg_temp.harap_error($$select mulai_tryout('10000000-0000-0000-0000-000000000005')$$, 'AKSES_KEDALUWARSA');
select pg_temp.harap_error($$select ambil_materi('40000000-0000-0000-0000-000000000001')$$, 'MATERI_TERKUNCI');
do $$ begin
  assert _status_beli('00000000-0000-0000-0000-00000000000b', '30000000-0000-0000-0000-000000000001') = 'bisa_beli', 'kedaluwarsa & belum dikerjakan: boleh beli lagi';
  assert _status_beli('00000000-0000-0000-0000-00000000000b', '30000000-0000-0000-0000-000000000002') = 'sudah_dikerjakan', 'sudah dikerjakan: tidak bisa beli';
end $$;

\echo '11. Refund mencabut akses, riwayat tetap ada'
select pg_temp.sebagai(null);
update entitlements set berakhir = now() + interval '10 days' where order_item_id is not null;
do $$ declare k text := (select kode from orders limit 1); r json; begin
  r := _refund_terverifikasi(k, null, 'uji refund', null);
  assert (r->>'status') = 'refund', 'order berstatus refund';
  assert (select bool_and(status = 'dicabut') from entitlements where order_item_id is not null), 'semua akses paket dicabut';
  assert (_status_akses('00000000-0000-0000-0000-00000000000b', '10000000-0000-0000-0000-000000000005')->>'status') = 'dicabut', 'status Revoked';
  assert (select count(*) from attempts where user_id = '00000000-0000-0000-0000-00000000000b' and tryout_id = '10000000-0000-0000-0000-000000000004') = 1, 'hasil tetap tersimpan';
  assert exists (select 1 from audit_log where aksi = 'refund'), 'refund tercatat di audit';
end $$;

\echo '12. Voucher: satu orang sekali, kuota, nonaktif, pembatasan percobaan'
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000b');
do $$ declare r json; begin
  r := tukar_voucher('bc-banyak');
  assert (r->>'sudah')::boolean = false, 'voucher pertama berhasil';
  r := tukar_voucher('BC-BANYAK');
  assert (r->>'sudah')::boolean = true, 'voucher kedua: sudah dipakai';
  assert (select terpakai from vouchers where kode = 'BC-BANYAK') = 1, 'kuota hanya terpakai sekali';
  r := tukar_voucher('BC-SATU');
  assert (r->>'gagal') = 'VOUCHER_HABIS', 'kuota habis';
end $$;
select pg_temp.sebagai(null);
update vouchers set aktif = false where kode = 'BC-BANYAK';
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000c');
do $$ declare r json; i int; begin
  r := tukar_voucher('BC-BANYAK');
  assert (r->>'gagal') = 'VOUCHER_TIDAK_VALID', 'voucher nonaktif ditolak';
  for i in 1..10 loop perform tukar_voucher('SALAH-' || i); end loop;
  r := tukar_voucher('BC-BANYAK');
  assert (r->>'gagal') = 'TERLALU_BANYAK_PERCOBAAN', 'tebak kode dibatasi';
end $$;

\echo '13. Reset admin mengarsipkan (tidak menghapus) dan memberi satu kesempatan'
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000b');
select pg_temp.harap_error($$select admin_reset_attempt((select id from attempts limit 1), 'x')$$, 'KHUSUS_ADMIN');
select pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
select pg_temp.harap_error($$select admin_reset_attempt('20000000-0000-0000-0000-000000000001', '  ')$$, 'ALASAN_WAJIB');
select admin_reset_attempt('20000000-0000-0000-0000-000000000001', 'gangguan server');
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000a');
do $$ declare a uuid; begin
  assert (select status from attempts where id = '20000000-0000-0000-0000-000000000001') = 'diarsipkan', 'attempt lama diarsipkan';
  a := mulai_tryout('10000000-0000-0000-0000-000000000001');
  assert a <> '20000000-0000-0000-0000-000000000001', 'attempt baru dibuat setelah reset';
  assert (select count(*) from attempts where user_id = '00000000-0000-0000-0000-00000000000a' and tryout_id = '10000000-0000-0000-0000-000000000001') = 2, 'riwayat tetap ada';
  assert exists (select 1 from audit_log where aksi = 'reset_attempt' and alasan = 'gangguan server'), 'reset tercatat';
end $$;

\echo '14. Ranking: hanya attempt selesai yang sah, sesuai mode'
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000b');
do $$ declare r json; begin
  r := ranking('10000000-0000-0000-0000-000000000004');
  assert (r->>'dibuka')::boolean, 'TO berbayar mode langsung: ranking terbuka';
  assert (r->>'jumlah')::int = 1, 'satu peserta selesai';
  r := ranking('10000000-0000-0000-0000-000000000001');
  assert not (r->>'dibuka')::boolean, 'TO gratis: ranking ikut tanggal pengumuman';
end $$;

\echo '15. Fungsi pembayaran tidak bisa dipanggil dari browser'
set role authenticated;
select pg_temp.harap_error($$select public._lunasi_order('x', null)$$, 'permission denied');
select pg_temp.harap_error($$select public._buat_order(auth.uid(), '30000000-0000-0000-0000-000000000001')$$, 'permission denied');
select pg_temp.harap_error($$insert into public.entitlements (user_id, tryout_id, sumber) values (auth.uid(), '10000000-0000-0000-0000-000000000005', 'admin')$$, 'row-level security');
update public.attempts set total = 999;   -- RLS: tidak ada baris yang boleh diubah
reset role;
-- RLS: update tanpa policy tidak error tapi tidak mengubah baris; pastikan skor tidak berubah
do $$ begin assert not exists (select 1 from attempts where total = 999), 'skor tidak bisa diubah dari browser'; end $$;

\echo '16. Halaman admin lama tetap kompatibel'
insert into tryouts (id, judul, jenis, mulai, selesai, perlu_voucher) values
  ('10000000-0000-0000-0000-000000000009', 'Dibuat admin lama', 'SKB', now(), now() + interval '1 day', false);
do $$ begin
  assert (select program || '/' || tipe || '/' || mode_akses from tryouts where id = '10000000-0000-0000-0000-000000000009') = 'SKB/FULL/gratis', 'insert gaya lama terbaca benar';
end $$;
update tryouts set perlu_voucher = true where id = '10000000-0000-0000-0000-000000000009';
do $$ begin
  assert (select mode_akses from tryouts where id = '10000000-0000-0000-0000-000000000009') = 'voucher', 'update gaya lama terbaca benar';
end $$;

\echo 'SEMUA UJI LULUS'
