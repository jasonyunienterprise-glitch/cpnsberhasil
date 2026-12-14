-- Uji migrasi v3.18 (Live Activity)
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

insert into auth.users (id, email, raw_user_meta_data) values ('00000000-0000-0000-0000-0000000000f1', 'live@uji.id', '{"full_name":"Peserta Live"}');

-- paket uji: 2 soal TWK (kunci A) + 1 TKP (bobot), pembahasan langsung
insert into public.tryouts (id, judul, jenis, program, tipe, mode_akses, pakai_jadwal, durasi_menit, pembahasan, aktif)
  values ('10000000-0000-0000-0000-0000000000b1', 'Live uji', 'SKD', 'SKD', 'FULL', 'gratis', false, 100, 'langsung', true);
insert into public.questions (tryout_id, nomor, subtes, topik, soal, opsi, kunci, bobot)
select '10000000-0000-0000-0000-0000000000b1', n, case when n <= 2 then 'TWK' else 'TKP' end, 'Topik ' || n, 'Soal ' || n,
       '{"A":"a","B":"b","C":"c","D":"d","E":"e"}'::jsonb,
       case when n <= 2 then 'A' end, case when n > 2 then '{"A":1,"B":2,"C":3,"D":4,"E":5}'::jsonb end
from generate_series(1, 3) n;
create or replace function pg_temp.q(n int) returns text language sql as $$
  select id::text from public.questions where tryout_id = '10000000-0000-0000-0000-0000000000b1' and nomor = n $$;

alter table public.attempts disable trigger attempts_wajib_profil;   -- data uji saja (profil uji tidak lengkap)
insert into public.attempts (id, tryout_id, user_id, batas) values
  ('50000000-0000-0000-0000-00000000000a', '10000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000f1', now() + interval '1 hour'),
  ('50000000-0000-0000-0000-00000000000b', '10000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-00000000000b', now() + interval '4 minutes'),
  ('50000000-0000-0000-0000-00000000000c', '10000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-00000000000c', now() + interval '1 hour');
alter table public.attempts enable trigger attempts_wajib_profil;

\echo '201. Mulai ujian otomatis tercatat (baris sesi + riwayat "mulai"); tabel tertutup untuk peserta'
do $$
begin
  assert (select count(*) from public.live_sesi where tryout_id = '10000000-0000-0000-0000-0000000000b1') = 3, 'baris sesi';
  assert (select count(*) from public.live_riwayat where attempt_id = '50000000-0000-0000-0000-00000000000a' and jenis = 'mulai') = 1, 'riwayat mulai';
  assert (select sinyal_at from public.live_sesi where attempt_id = '50000000-0000-0000-0000-00000000000a') is null, 'belum ada sinyal';
  assert not has_table_privilege('authenticated', 'public.live_sesi', 'select'), 'tabel tertutup';
  assert not has_table_privilege('anon', 'public.live_peringatan', 'select'), 'tabel tertutup';
  assert not has_function_privilege('authenticated', 'public.live_evaluasi()', 'execute'), 'evaluasi internal';
  assert not has_function_privilege('authenticated', 'public._skor_sementara(uuid)', 'execute'), 'skor internal';
  assert not has_function_privilege('anon', 'public.live_sinyal(uuid, int, boolean)', 'execute'), 'anon';
  assert has_function_privilege('authenticated', 'public.live_sinyal(uuid, int, boolean)', 'execute'), 'peserta';
end $$;

\echo '202. Sinyal: hanya pemilik sesi; nomor di luar jangkauan diabaikan; menjawab = aktivitas'
do $$ declare v json;
begin
  perform pg_temp.sebagai(null);
  perform pg_temp.harap_error($q$select public.live_sinyal('50000000-0000-0000-0000-00000000000a', 1, true)$q$, 'BELUM_LOGIN');
  perform pg_temp.sebagai('00000000-0000-0000-0000-00000000000b');
  perform pg_temp.harap_error($q$select public.live_sinyal('50000000-0000-0000-0000-00000000000a', 1, true)$q$, 'TIDAK_DITEMUKAN');
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000f1');
  v := public.live_sinyal('50000000-0000-0000-0000-00000000000a', 2, true);
  assert (v->>'dicatat')::boolean and (v->>'interval')::int = 30, v::text;
  perform public.live_sinyal('50000000-0000-0000-0000-00000000000a', 99, false);
  assert (select nomor from public.live_sesi where attempt_id = '50000000-0000-0000-0000-00000000000a') = 2, 'nomor 99 diabaikan';
  assert (select sinyal_at is not null and aktif_at is not null and kondisi = 'jalan' from public.live_sesi where attempt_id = '50000000-0000-0000-0000-00000000000a'), 'sinyal';
end $$;

\echo '203. 90 detik tanpa sinyal: satu peringatan per kejadian, belum mendesak; 3 menit: mendesak; WA tidak aktif'
update public.live_sesi set sinyal_at = now() - interval '100 seconds' where attempt_id = '50000000-0000-0000-0000-00000000000a';
do $$ declare n int;
begin
  n := public.live_evaluasi();
  assert n = 1, 'satu peringatan baru: ' || n;
  n := public.live_evaluasi();
  assert n = 0, 'evaluasi ulang tidak menggandakan';
  assert (select count(*) from public.live_peringatan where attempt_id = '50000000-0000-0000-0000-00000000000a') = 1, 'satu kejadian';
  assert (select kondisi from public.live_sesi where attempt_id = '50000000-0000-0000-0000-00000000000a') = 'tunda', 'tunda';
  assert (select mendesak_at is null and status_kirim = 'tidak_aktif' and total_soal = 3 and sisa_detik > 3000
          from public.live_peringatan where attempt_id = '50000000-0000-0000-0000-00000000000a'), 'belum mendesak';
  assert (select count(*) from public.live_riwayat where attempt_id = '50000000-0000-0000-0000-00000000000a' and jenis = 'tunda') = 1, 'riwayat tunda';
end $$;
update public.live_sesi set sinyal_at = now() - interval '200 seconds' where attempt_id = '50000000-0000-0000-0000-00000000000a';
do $$
begin
  perform public.live_evaluasi();
  assert (select mendesak_at is not null and status_kirim = 'tidak_aktif' from public.live_peringatan where attempt_id = '50000000-0000-0000-0000-00000000000a'), 'mendesak';
end $$;

\echo '204. Sinyal kembali: kejadian ditutup "pulih" (riwayat mencatat lamanya); gangguan berikutnya = kejadian baru'
do $$ declare r jsonb;
begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000f1');
  perform public.live_sinyal('50000000-0000-0000-0000-00000000000a', 3, false);
  assert (select selesai_alasan = 'pulih' and selesai_at is not null from public.live_peringatan where attempt_id = '50000000-0000-0000-0000-00000000000a'), 'ditutup pulih';
  assert (select kondisi from public.live_sesi where attempt_id = '50000000-0000-0000-0000-00000000000a') = 'pulih', 'kondisi pulih';
  select data into r from public.live_riwayat where attempt_id = '50000000-0000-0000-0000-00000000000a' and jenis = 'pulih';
  assert (r->>'tanpa_sinyal_detik')::int >= 199, 'lama tanpa sinyal: ' || r::text;
end $$;
update public.live_sesi set sinyal_at = now() - interval '95 seconds' where attempt_id = '50000000-0000-0000-0000-00000000000a';
do $$
begin
  perform public.live_evaluasi();
  assert (select count(*) from public.live_peringatan where attempt_id = '50000000-0000-0000-0000-00000000000a') = 2, 'kejadian kedua';
  assert (select count(*) from public.live_peringatan where attempt_id = '50000000-0000-0000-0000-00000000000a' and selesai_at is null) = 1, 'satu terbuka';
end $$;

\echo '205. Sisa waktu <= 5 menit: 90 detik tanpa sinyal langsung mendesak; sesi tanpa sinyal sama sekali tidak dievaluasi'
update public.live_sesi set sinyal_at = now() - interval '95 seconds' where attempt_id = '50000000-0000-0000-0000-00000000000b';
do $$
begin
  perform public.live_evaluasi();
  assert (select mendesak_at is not null from public.live_peringatan where attempt_id = '50000000-0000-0000-0000-00000000000b'), 'mendesak (sisa 4 mnt)';
  assert not exists (select 1 from public.live_peringatan where attempt_id = '50000000-0000-0000-0000-00000000000c'), 'belum pernah sinyal';
end $$;

\echo '206. Skor sementara = aturan skor final; submit menutup peringatan & mencatat riwayat; event terlambat diabaikan'
do $$ declare s json; a public.attempts; v json;
begin
  update public.attempts set jawaban = jsonb_build_object(pg_temp.q(1), 'A', pg_temp.q(2), 'c', pg_temp.q(3), 'D')
  where id = '50000000-0000-0000-0000-00000000000a';
  s := public._skor_sementara('50000000-0000-0000-0000-00000000000a');
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000f1');
  perform public.selesaikan('50000000-0000-0000-0000-00000000000a');
  select * into a from public.attempts where id = '50000000-0000-0000-0000-00000000000a';
  assert a.status = 'selesai', 'selesai';
  assert (s->>'total')::int = a.total and (s->'rinci')::jsonb = a.skor_rinci and (s->>'benar')::int = a.benar
     and (s->>'salah')::int = a.salah and (s->>'kosong')::int = a.kosong and (s->>'terisi')::int = 3, s::text || ' vs ' || row_to_json(a)::text;
  assert not exists (select 1 from public.live_peringatan where attempt_id = a.id and selesai_at is null), 'peringatan ditutup';
  assert (select selesai_alasan from public.live_peringatan where attempt_id = a.id order by dibuat desc, id limit 1) = 'sesi_berakhir', 'alasan';
  assert (select kondisi from public.live_sesi where attempt_id = a.id) = 'selesai', 'kondisi selesai';
  assert exists (select 1 from public.live_riwayat where attempt_id = a.id and jenis = 'submit'), 'riwayat submit';
  v := public.live_sinyal(a.id, 1, true);
  assert not (v->>'dicatat')::boolean and v->>'status' = 'selesai', 'sinyal terlambat';
  assert (select kondisi from public.live_sesi where attempt_id = a.id) = 'selesai', 'tidak ditimpa';
end $$;

\echo '207. Gagal submit: satu peringatan per kejadian; status resmi diperiksa; submit berhasil menutupnya'
do $$ declare v json;
begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000f1');
  v := public.live_lapor_submit_gagal('50000000-0000-0000-0000-00000000000a');
  assert not (v->>'peringatan')::boolean, 'sesi sudah selesai -> tidak ada peringatan';
  perform pg_temp.sebagai('00000000-0000-0000-0000-00000000000c');
  perform pg_temp.harap_error($q$select public.live_lapor_submit_gagal('50000000-0000-0000-0000-00000000000b')$q$, 'TIDAK_DITEMUKAN');
  v := public.live_lapor_submit_gagal('50000000-0000-0000-0000-00000000000c');
  assert (v->>'baru')::boolean, v::text;
  v := public.live_lapor_submit_gagal('50000000-0000-0000-0000-00000000000c');
  assert not (v->>'baru')::boolean, 'tidak digandakan';
  assert (select count(*) from public.live_peringatan where attempt_id = '50000000-0000-0000-0000-00000000000c' and jenis = 'submit') = 1, 'satu';
  assert (select kondisi from public.live_sesi where attempt_id = '50000000-0000-0000-0000-00000000000c') = 'gagal', 'gagal';
end $$;

\echo '208. Admin: hanya admin; ringkasan, antrean (gagal submit di atas), filter, cari, halaman'
do $$ declare v json; e json;
begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-00000000000b');
  perform pg_temp.harap_error($q$select public.admin_live('{}')$q$, 'KHUSUS_ADMIN');
  perform pg_temp.harap_error($q$select public.admin_live_detail('50000000-0000-0000-0000-00000000000b')$q$, 'KHUSUS_ADMIN');
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  v := public.admin_live('{"tryout":"10000000-0000-0000-0000-0000000000b1"}');
  assert (v->'ringkasan'->>'ujian')::int = 2 and (v->'ringkasan'->>'selesai')::int = 1, v->'ringkasan';
  assert (v->'ringkasan'->>'perhatian')::int = 2, 'perhatian: ' || (v->'ringkasan')::text;
  assert json_array_length(v->'peringatan') = 2 and v->'peringatan'->0->>'jenis' = 'submit', v->'peringatan';
  assert (v->>'total')::int = 2, 'default: tanpa yang sudah selesai';
  assert v->'baris'->0->>'kondisi' = 'gagal', 'urutan: gagal dulu';
  v := public.admin_live('{"tryout":"10000000-0000-0000-0000-0000000000b1","aktivitas":"selesai"}');
  assert (v->>'total')::int = 1 and v->'baris'->0->>'kondisi' = 'selesai' and (v->'baris'->0->>'total') is not null, v->'baris';
  v := public.admin_live('{"tryout":"10000000-0000-0000-0000-0000000000b1","aktivitas":"perhatian"}');
  assert (v->>'total')::int = 2, 'perhatian';
  v := public.admin_live('{"tryout":"10000000-0000-0000-0000-0000000000b1","cari":"C@UJI"}');
  assert (v->>'total')::int = 1 and v->'baris'->0->>'email' = 'c@uji.id', 'cari email';
  v := public.admin_live('{"tryout":"10000000-0000-0000-0000-0000000000b1","kondisi":"tunda"}');
  assert (v->>'total')::int = 1 and v->'baris'->0->>'attempt_id' = '50000000-0000-0000-0000-00000000000b', 'filter kondisi';
  v := public.admin_live('{"tryout":"10000000-0000-0000-0000-0000000000b1","per_halaman":5,"halaman":2}');
  assert json_array_length(v->'baris') = 0 and (v->>'total')::int = 2, 'halaman 2 kosong';
  v := public.admin_live('{"program":"SKB"}');
  assert not exists (select 1 from json_array_elements(v->'baris') b where b->>'tryout_id' = '10000000-0000-0000-0000-0000000000b1'), 'filter program';
end $$;

\echo '209. Detail sesi: skor sementara saat berjalan, final setelah submit; riwayat & peringatan'
do $$ declare v json;
begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  update public.attempts set jawaban = jsonb_build_object(pg_temp.q(1), 'B'), disimpan_at = now() where id = '50000000-0000-0000-0000-00000000000b';
  v := public.admin_live_detail('50000000-0000-0000-0000-00000000000b');
  assert v->'skor'->>'jenis' = 'sementara' and (v->'skor'->>'terisi')::int = 1 and (v->>'terisi')::int = 1 and (v->>'jumlah_soal')::int = 3, v->'skor';
  assert v->>'kondisi' = 'tunda' and (v->>'sisa_detik')::int between 200 and 240, v::text;
  assert json_array_length(v->'peringatan') = 1 and json_array_length(v->'riwayat') >= 2, 'riwayat & peringatan';
  v := public.admin_live_detail('50000000-0000-0000-0000-00000000000a');
  assert v->'skor'->>'jenis' = 'final' and v->>'kondisi' = 'selesai' and v->>'sisa_detik' is null, v->'skor';
  perform pg_temp.harap_error($q$select public.admin_live_detail('50000000-0000-0000-0000-0000000000ff')$q$, 'TIDAK_DITEMUKAN');
end $$;

\echo '210. Tandai sudah ditangani: admin & waktu tercatat, aman diklik ulang, keluar dari antrean, kondisi tetap'
do $$ declare w uuid; v json; v2 json;
begin
  select id into w from public.live_peringatan where attempt_id = '50000000-0000-0000-0000-00000000000c' and jenis = 'submit';
  perform pg_temp.sebagai('00000000-0000-0000-0000-00000000000b');
  perform pg_temp.harap_error(format('select public.admin_live_tangani(%L)', w), 'KHUSUS_ADMIN');
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  v := public.admin_live_tangani(w);
  v2 := public.admin_live_tangani(w);
  assert (v->>'baru')::boolean and not (v2->>'baru')::boolean and v->>'ditangani_email' = 'admin@uji.id' and v->>'ditangani_at' = v2->>'ditangani_at', v::text || v2::text;
  assert (select count(*) from public.audit_log where aksi = 'tangani_peringatan' and entitas = 'attempt:50000000-0000-0000-0000-00000000000c') = 1, 'audit sekali';
  assert (select count(*) from public.live_riwayat where attempt_id = '50000000-0000-0000-0000-00000000000c' and jenis = 'ditangani') = 1, 'riwayat sekali';
  v := public.admin_live('{"tryout":"10000000-0000-0000-0000-0000000000b1"}');
  assert (v->'ringkasan'->>'perhatian')::int = 1, 'perhatian berkurang';
  assert (select kondisi from public.live_sesi where attempt_id = '50000000-0000-0000-0000-00000000000c') = 'gagal', 'kondisi tidak berubah karena ditangani';
  perform pg_temp.harap_error($q$select public.admin_live_tangani('50000000-0000-0000-0000-0000000000ff')$q$, 'TIDAK_DITEMUKAN');
end $$;

\echo '211. Submit berhasil setelah gagal: peringatan submit ditutup "submit_berhasil"'
do $$
begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-00000000000c');
  perform public.selesaikan('50000000-0000-0000-0000-00000000000c');
  assert (select selesai_alasan from public.live_peringatan where attempt_id = '50000000-0000-0000-0000-00000000000c' and jenis = 'submit') = 'submit_berhasil', 'submit berhasil';
  assert (select kondisi from public.live_sesi where attempt_id = '50000000-0000-0000-0000-00000000000c') = 'selesai', 'selesai';
end $$;

\echo '212. Jejak materi & pembahasan: hanya konten yang sah, dibatasi 15 detik, tampil di Live Activity'
insert into public.learning_materials (id, category_id, judul, tipe, isi, status, gratis)
select '40000000-0000-0000-0000-0000000000f2', id, 'Materi gratis live', 'artikel', 'isi', 'published', true from public.categories where slug = 'twk' limit 1;
do $$ declare v json;
begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-00000000000b');
  perform pg_temp.harap_error($q$select public.live_jejak('materi', '40000000-0000-0000-0000-000000000001')$q$, 'MATERI_TERKUNCI');
  perform pg_temp.sebagai('00000000-0000-0000-0000-00000000000c');
  perform pg_temp.harap_error($q$select public.live_jejak('pembahasan', '50000000-0000-0000-0000-00000000000a', null, 1)$q$, 'TIDAK_DITEMUKAN');
  perform pg_temp.harap_error($q$select public.live_jejak('lain', '50000000-0000-0000-0000-00000000000a')$q$, 'TIDAK_VALID');
  v := public.live_jejak('materi', '40000000-0000-0000-0000-0000000000f2', 'Hal. 2/9');
  assert (v->>'dicatat')::boolean, 'materi';
  v := public.live_jejak('materi', '40000000-0000-0000-0000-0000000000f2', 'Hal. 2/9');
  assert not (v->>'dicatat')::boolean, 'dibatasi 15 detik';
  v := public.live_jejak('materi', '40000000-0000-0000-0000-0000000000f2', 'Hal. 3/9');
  assert (v->>'dicatat')::boolean, 'halaman berubah -> dicatat';
  assert (select count(*) from public.live_riwayat where user_id = '00000000-0000-0000-0000-00000000000c' and jenis = 'materi') = 1, 'riwayat hanya saat konten berganti';
  v := public.live_jejak('pembahasan', '50000000-0000-0000-0000-00000000000c', null, 2, pg_temp.q(2)::uuid);
  assert (v->>'dicatat')::boolean, 'pembahasan';
  assert (select topik = 'Topik 2' and nomor = 2 from public.live_jejak where user_id = '00000000-0000-0000-0000-00000000000c' and jenis = 'pembahasan'), 'topik';
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  v := public.admin_live('{"cari":"c@uji.id"}');
  assert (v->'ringkasan'->>'materi')::int = 1 and (v->'ringkasan'->>'pembahasan')::int = 1, v->'ringkasan';
  v := public.admin_live('{"cari":"c@uji.id","aktivitas":"materi"}');
  assert v->'baris'->0->>'konten' = 'Materi gratis live' and v->'baris'->0->>'bagian' = 'Hal. 3/9' and v->'baris'->0->>'kondisi' = 'teramati', v->'baris';
end $$;

\echo '213. Reset sesi (diarsipkan): kejadian ditutup, baris sesi dihapus'
do $$
begin
  update public.attempts set status = 'diarsipkan' where id = '50000000-0000-0000-0000-00000000000b';
  assert not exists (select 1 from public.live_sesi where attempt_id = '50000000-0000-0000-0000-00000000000b'), 'sesi dihapus';
  assert not exists (select 1 from public.live_peringatan where attempt_id = '50000000-0000-0000-0000-00000000000b' and selesai_at is null), 'ditutup';
end $$;

\echo '214. Retensi 30 hari: data lama dihapus, data baru tetap; jejak tidak memblokir ujian bila gagal'
do $$
begin
  insert into public.live_riwayat (attempt_id, user_id, jenis, waktu) values ('50000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000f1', 'uji_lama', now() - interval '31 days');
  update public.live_jejak set waktu = now() - interval '31 days' where user_id = '00000000-0000-0000-0000-00000000000c' and jenis = 'materi';
  perform public.live_bersihkan();
  assert not exists (select 1 from public.live_riwayat where jenis = 'uji_lama'), 'riwayat lama terhapus';
  assert not exists (select 1 from public.live_jejak where user_id = '00000000-0000-0000-0000-00000000000c' and jenis = 'materi'), 'jejak lama terhapus';
  assert exists (select 1 from public.live_riwayat where attempt_id = '50000000-0000-0000-0000-00000000000a' and jenis = 'submit'), 'riwayat baru tetap';
  assert (select bersih_at > now() - interval '1 minute' from public.live_atur), 'bersih_at';
end $$;

\echo 'SEMUA UJI v3.18 LULUS'
