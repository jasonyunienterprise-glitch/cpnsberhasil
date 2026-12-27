-- Uji migrasi v3.38 (Psikotes sebagai program dan paket sendiri)
\set ON_ERROR_STOP on
set client_min_messages = warning;
create or replace function pg_temp.sebagai(n int) returns void language sql as $$ select set_config('uji.uid', case n when 0 then '' when 99 then '00000000-0000-0000-0000-0000000000ad' else '38000000-0000-0000-0000-00000000000' || n end, false) $$;
create or replace function pg_temp.id(n int) returns uuid language sql as $$ select ('38000000-0000-0000-0000-00000000000' || n)::uuid $$;
create or replace function pg_temp.galat(q text) returns text language plpgsql as $$ begin execute q; return 'TIDAK ADA GALAT'; exception when others then return sqlerrm; end $$;
-- akses psikotes dilihat sebagai peserta itu sendiri
create or replace function pg_temp.psi(n int) returns boolean language plpgsql as $$ begin perform pg_temp.sebagai(n); return (public.psikotes_daftar()->>'akses')::boolean; end $$;
create or replace function pg_temp.prog(n int) returns text language sql as $$ select coalesce(string_agg(program, '+' order by program), '') from public.entitlements where user_id = pg_temp.id(n) and status = 'aktif' $$;
create or replace function pg_temp.tautan(p text) returns text language plpgsql as $$ declare k text; begin perform pg_temp.sebagai(99); k := public.admin_buat_aktivasi(p, null, 365, 30, 'Uji', null, null)->>'kode'; return k; end $$;
insert into auth.users (id, email, raw_user_meta_data) select pg_temp.id(n), 'pj' || n || '@uji.id', jsonb_build_object('full_name', 'Pj ' || n) from generate_series(1, 9) n;
insert into public.psikotes_tes (id, grup, nama, jenis, gratis, aktif, urutan, pengaturan) values ('w-gratis', 'G', 'Gratis', 'kreplin', true, true, 1, '{"mode":[{"nama":"S","n":3,"d":15}]}'), ('w-bayar', 'G', 'Bayar', 'pauli', false, true, 2, '{"mode":[{"nama":"S","n":2,"d":15}]}');
create temp table tk (k text primary key, v text);

\echo '1021. Sebelum penjualan dibuka: aturan lama persis sama, paket baru tidak terlihat'
do $$ begin
  assert (select sejak is null from public.psikotes_jual);
  assert public.daftar_harga()::text not like '%PSI%', 'paket baru tersembunyi';
  perform pg_temp.sebagai(99);
  perform public.admin_beri_full_akses(array[pg_temp.id(1)], 'SKB', 100, 'uji'); perform public.admin_beri_full_akses(array[pg_temp.id(2)], 'SKD', 100, 'uji');
  assert pg_temp.psi(1) and not pg_temp.psi(2) and not pg_temp.psi(3);
  insert into tk values ('skb', pg_temp.tautan('FULL_SKB')), ('kombo', pg_temp.tautan('FULL_KOMBO')), ('skb2', pg_temp.tautan('FULL_SKB'));
  perform pg_temp.sebagai(99); assert pg_temp.galat($q$select public.admin_atur_harga('FULL_PSI', 'Psikotes', 99000)$q$) = 'ATUR_DI_PSIKOTES' and pg_temp.galat($q$select public.admin_atur_harga('FULL_SKBPSI', 'Gabungan', 349000)$q$) = 'ATUR_DI_PSIKOTES';
  perform public.admin_atur_harga('FULL_PSI', 'Psikotes', 99000, null, null, null, null, false);
end $$;

\echo '1022. Hanya admin yang bisa membuka; fungsi pembantu dan tabel tertutup'
do $$ begin
  perform pg_temp.sebagai(1); assert pg_temp.galat('select public.admin_psikotes_jual(true)') = 'KHUSUS_ADMIN';
  assert not has_function_privilege('anon', 'public.admin_psikotes_jual(boolean)', 'execute') and not has_function_privilege('authenticated', 'public._program_paket(text,timestamptz)', 'execute')
    and not has_function_privilege('authenticated', 'public._punya_program(uuid,text,timestamptz)', 'execute') and not has_function_privilege('authenticated', 'public._psi_ikut_skb(timestamptz)', 'execute')
    and not has_function_privilege('authenticated', 'public._psikotes_akses(uuid,boolean)', 'execute') and not has_function_privilege('authenticated', 'public._aktivasi_program(public.aktivasi)', 'execute');
  assert not has_table_privilege('authenticated', 'public.psikotes_jual', 'select') and not has_table_privilege('anon', 'public.psikotes_jual', 'update');
end $$;

-- pesanan potongan dibuat sebelum pembukaan
insert into public.potongan_ulasan (user_id, nominal, berakhir) select pg_temp.id(n), 10000, now() + interval '9 days' from unnest(array[4, 5]) n;
do $$ begin perform pg_temp.sebagai(4); perform public.pesan_dengan_potongan('FULL_SKB'); end $$;
select pg_sleep(0.05);
do $$ begin perform pg_temp.sebagai(99); perform public.admin_psikotes_jual(true); end $$;
select pg_sleep(0.05);

\echo '1023. Setelah dibuka: pemilik lama tetap punya psikotes, pembeli baru SKB tidak'
do $$ declare j json; begin
  assert pg_temp.psi(1), 'pemilik lama'; assert not pg_temp.psi(2);
  perform pg_temp.sebagai(99); perform public.admin_beri_full_akses(array[pg_temp.id(3)], 'SKB', 100, 'uji'); assert not pg_temp.psi(3), 'SKB baru';
  assert (select (x->>'terbuka')::boolean from json_array_elements(public.psikotes_daftar()->'tes') x where x->>'id' = 'w-gratis'), 'tes gratis tetap terbuka';
  assert pg_temp.galat($q$select public.psikotes_mulai('w-bayar')$q$) = 'PSIKOTES_TERKUNCI' and pg_temp.galat($q$select public.psikotes_mulai('w-gratis')$q$) = 'TIDAK ADA GALAT';
  assert (select count(*) from json_array_elements(public.daftar_harga()) h where h->>'kode' in ('FULL_PSI', 'FULL_SKBPSI')) = 2;
  assert (select h->>'harga' from json_array_elements(public.daftar_harga()) h where h->>'kode' = 'FULL_PSI') = '99000' and (select h->>'harga' from json_array_elements(public.daftar_harga()) h where h->>'kode' = 'FULL_SKBPSI') = '349000';
  perform pg_temp.sebagai(1); assert (public.akses_saya()->0->>'psikotes')::boolean; perform pg_temp.sebagai(3); assert not (public.akses_saya()->0->>'psikotes')::boolean;
  -- dibuka dua kali tidak menggeser tanggal
  perform pg_temp.sebagai(99); j := public.admin_psikotes_jual(); assert (public.admin_psikotes_jual(true)->>'sejak') = (j->>'sejak');
end $$;

\echo '1024. Tautan lama yang baru dipakai tetap termasuk psikotes; tautan baru sesuai isi paketnya'
do $$ begin
  perform pg_temp.sebagai(5); perform public.pakai_aktivasi((select v from tk where k = 'skb')); assert pg_temp.prog(5) = 'PSI+SKB' and pg_temp.psi(5), pg_temp.prog(5);
  perform pg_temp.sebagai(6); perform public.pakai_aktivasi((select v from tk where k = 'kombo')); assert pg_temp.prog(6) = 'PSI+SKB+SKD', pg_temp.prog(6);
  insert into tk values ('b1', pg_temp.tautan('FULL_SKB')), ('b2', pg_temp.tautan('FULL_PSI')), ('b3', pg_temp.tautan('FULL_SKBPSI')), ('b4', pg_temp.tautan('FULL_KOMBO')), ('b5', pg_temp.tautan('FULL_PSI'));
  assert public.cek_aktivasi((select v from tk where k = 'b2'))->>'program' = 'PSI' and public.cek_aktivasi((select v from tk where k = 'b4'))->>'paket' like 'Paket Komplit%';
  perform pg_temp.sebagai(7); perform public.pakai_aktivasi((select v from tk where k = 'b1')); assert pg_temp.prog(7) = 'SKB' and not pg_temp.psi(7);
  perform pg_temp.sebagai(7); perform public.pakai_aktivasi((select v from tk where k = 'b2')); assert pg_temp.prog(7) = 'PSI+SKB' and pg_temp.psi(7);
  perform pg_temp.sebagai(8); perform public.pakai_aktivasi((select v from tk where k = 'b3')); assert pg_temp.prog(8) = 'PSI+SKB';
  perform pg_temp.sebagai(9); perform public.pakai_aktivasi((select v from tk where k = 'b4')); assert pg_temp.prog(9) = 'PSI+SKB+SKD';
  assert (select bool_and(berakhir between now() + interval '364 days' and now() + interval '366 days') from public.entitlements where user_id = pg_temp.id(9));
  perform pg_temp.sebagai(9); assert pg_temp.galat(format('select public.pakai_aktivasi(%L)', (select v from tk where k = 'b5'))) = 'AKTIVASI_SUDAH_PUNYA', 'tautan tidak hangus';
  -- pemilik SKB lama yang masa aktifnya lebih panjang tidak diberi Psikotes dobel
  perform pg_temp.sebagai(99); assert (public.admin_beri_full_akses(array[pg_temp.id(1)], 'PSI', 30, 'uji')->>'dilewati')::int = 1;
  assert pg_temp.galat($q$select public.admin_beri_full_akses(array[pg_temp.id(1)], null, 30, 'uji')$q$) = 'TIDAK_VALID';
end $$;

\echo '1025. Pesanan potongan lama tetap termasuk psikotes; paket baru bisa dipesan dengan potongan'
do $$ declare o uuid; begin
  perform pg_temp.sebagai(99); select id into o from public.pesanan_potongan where user_id = pg_temp.id(4); perform public.admin_proses_pesanan_potongan(o, 'aktifkan'); assert pg_temp.prog(4) = 'PSI+SKB' and pg_temp.psi(4);
  perform pg_temp.sebagai(5); assert public.pesan_dengan_potongan('FULL_SKBPSI')->>'total' = '339000' and pg_temp.galat($q$select public.pesan_dengan_potongan('PER_TO')$q$) = 'POTONGAN_BUKAN_FULL';
end $$;

\echo '1026. Hasil dan laporan lama tetap bisa dibaca setelah akses habis; aktivitas psikotes ikut dihitung'
do $$ declare h uuid := gen_random_uuid(); begin
  insert into public.psikotes_hasil (id, user_id, tes_id, mulai, selesai, hasil) values (h, pg_temp.id(1), 'w-bayar', now(), now(), '{}');
  assert (select jenis from public._aktivitas_terakhir(pg_temp.id(1))) = 'psikotes';
  update public.entitlements set mulai = now() - interval '9 days', berakhir = now() - interval '1 day' where user_id = pg_temp.id(1);
  assert not pg_temp.psi(1) and public.psikotes_lihat(h)->>'tes_id' = 'w-bayar' and json_array_length(public.psikotes_daftar()->'riwayat') = 1;
end $$;

\echo '1027. Ditutup lagi: psikotes kembali ikut SKB Hukum, pembeli Psikotes tidak kehilangan akses'
do $$ begin
  perform pg_temp.sebagai(99); perform public.admin_psikotes_jual(false); assert public.daftar_harga()::text not like '%PSI%';
  delete from public.entitlements where user_id = pg_temp.id(7) and program = 'SKB';
  assert pg_temp.psi(3) and pg_temp.psi(7) and pg_temp.psi(9) and not pg_temp.psi(2);
  assert (select count(*) from public.audit_log where aksi in ('buka_jual_psikotes', 'tutup_jual_psikotes')) = 2;
end $$;
delete from auth.users where id::text like '38000000%';
delete from public.psikotes_tes where id like 'w-%'; delete from public.aktivasi where nama = 'Uji' and produk like '%PSI'; delete from public.audit_log where aksi like '%jual_psikotes';
\echo '1028. SEMUA uji v3.38 lulus'
