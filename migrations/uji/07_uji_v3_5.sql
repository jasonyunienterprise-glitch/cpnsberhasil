-- Uji migrasi v3.5 (pilihan tidak diacak pada soal tertentu)
\set ON_ERROR_STOP on
set client_min_messages = warning;
create or replace function pg_temp.sebagai(p uuid) returns void language sql as $$ select set_config('uji.uid', coalesce(p::text, ''), false) $$;

\echo '28. Deteksi soal yang pilihannya harus tetap A-E'
do $$ begin
  assert public._opsi_tetap('https://x/g.png', '{"A":"1","B":"2"}'), 'ada gambar';
  assert public._opsi_tetap(null, '{"A":"Pilihan A","B":"Pilihan B"}'), 'Pilihan A';
  assert public._opsi_tetap('', '{"A":"Orang","E":"A dan B benar"}'), 'A dan B benar';
  assert public._opsi_tetap(null, '{"A":"x","E":"B, C, dan D"}'), 'B, C, dan D';
  assert public._opsi_tetap(null, '{"A":"x","E":"Semua jawaban benar"}'), 'semua benar';
  assert public._opsi_tetap(null, '{"A":"x","E":"Tidak ada yang benar"}'), 'tidak ada yang benar';
  assert not public._opsi_tetap(null, '{"A":"Orang","B":"Badan hukum","C":"Benda"}'), 'biasa';
  assert not public._opsi_tetap('  ', '{"A":"1 dan 2","B":"3 dan 5"}'), 'angka bukan huruf';
  assert not public._opsi_tetap(null, '{"A":"Menerima masukan dan B-tim","B":"Badan Usaha"}'), 'kata biasa';
  assert not public._opsi_tetap(null, '{"A":"Semua pegawai di bagian administrasi tidak lulus","B":"x"}'), 'kata semua biasa';
end $$;

\echo '29. Ujian baru: soal bergambar / berhuruf tidak diacak, soal lain tetap diacak'
select pg_temp.sebagai(null);
insert into tryouts (id, judul, program, tipe, mode_akses, pakai_jadwal, mode_ranking, durasi_menit, pembahasan, acak_opsi) values
  ('10000000-0000-0000-0000-0000000000d1', 'SKD Acak Opsi', 'SKD', 'FULL', 'gratis', false, 'langsung', 100, 'langsung', true);
insert into questions (tryout_id, nomor, subtes, soal, gambar, opsi, kunci) values
  ('10000000-0000-0000-0000-0000000000d1', 1, 'TIU', 'gambar', 'https://x/g.png', '{"A":"Pilihan A","B":"Pilihan B","C":"Pilihan C","D":"Pilihan D","E":"Pilihan E"}', 'C'),
  ('10000000-0000-0000-0000-0000000000d1', 2, 'TWK', 'huruf', null, '{"A":"Orang","B":"Badan","C":"Benda","D":"Pihak","E":"A dan B benar"}', 'E'),
  ('10000000-0000-0000-0000-0000000000d1', 3, 'TWK', 'biasa', null, '{"A":"a1","B":"b1","C":"c1","D":"d1","E":"e1"}', 'A');
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000c');
set role authenticated;
do $$
declare a uuid; s json; x json;
begin
  a := public.mulai_tryout('10000000-0000-0000-0000-0000000000d1');
  s := public.ambil_soal(a);
  for x in select * from json_array_elements(s->'soal') loop
    if x->>'soal' in ('gambar', 'huruf') then
      assert x->'urutan_opsi' is null or json_typeof(x->'urutan_opsi') = 'null', 'tidak diacak: ' || (x->>'soal');
    else
      assert json_array_length(x->'urutan_opsi') = 5, 'soal biasa tetap diacak';
    end if;
  end loop;
end $$;
reset role;
\echo 'SEMUA UJI v3.5 LULUS'
