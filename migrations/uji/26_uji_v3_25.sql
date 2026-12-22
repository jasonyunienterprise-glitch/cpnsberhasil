-- Uji migrasi v3.25 (Telegram: laporan aktivitas peserta). pg_net ditiru oleh 20_uji_v3_19.sql (net.uji_kirim).
\set ON_ERROR_STOP on
set client_min_messages = warning;
create or replace function pg_temp.jumlah() returns int language sql as $$ select count(*)::int from net.uji_kirim where metode = 'post' $$;
create or replace function pg_temp.terakhir() returns text language sql as $$ select body->>'text' from net.uji_kirim where metode = 'post' order by id desc limit 1 $$;
create or replace function pg_temp.kosongkan() returns void language sql as $$
  update public.notif_telegram set dikirim_at = now() - interval '2 minutes' where dikirim_at > now() - interval '1 minute';
  update public.notif_telegram set status = 'terkirim' where status = 'antre';
$$;
update public.live_atur set tg_aktif = true, tg_aktif_at = now() - interval '1 hour', tg_chat_id = '-100777', tg_aktivitas_per_menit = 5, tg_maks_per_menit = 5 where id = 1;
select pg_temp.kosongkan();
alter table public.attempts disable trigger attempts_wajib_profil;

\echo '901. Mulai Try Out: satu pesan (nama, paket, jumlah soal, batas), tanpa email/WA'
do $$ declare n int := pg_temp.jumlah(); v text;
begin
  insert into public.attempts (id, tryout_id, user_id, batas) values
    ('70000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-00000000e7e1', '00000000-0000-0000-0000-0000000000e3', now() + interval '100 minute');
  assert pg_temp.jumlah() = n + 1, 'satu pesan mulai';
  v := pg_temp.terakhir();
  assert v like '%Mulai mengerjakan%' and v like '%Bukan Pemilik%' and v like '%TO Uji Hari Ini (SKD · Try Out)%' and v like '%batas %WIB%', v;
  assert v not like '%@uji.id%' and v not like '%62812%', 'tanpa email / WA';
  assert v like '%admin.html?live=70000000-0000-0000-0000-0000000000a1%', 'tautan live';
end $$;

\echo '902. Selesai: pesan skor, rincian, status nilai minimal, durasi; perubahan lain tidak mengirim'
do $$ declare n int := pg_temp.jumlah(); v text;
begin
  update public.attempts set jawaban = '{"x":"A"}' where id = '70000000-0000-0000-0000-0000000000a1';
  assert pg_temp.jumlah() = n, 'simpan jawaban tidak mengirim';
  update public.attempts set status = 'selesai', selesai = now(), total = 412, lulus = true, skor_rinci = '{"TKP":200,"TWK":90,"TIU":122}'
   where id = '70000000-0000-0000-0000-0000000000a1';
  assert pg_temp.jumlah() = n + 1, 'satu pesan selesai';
  v := pg_temp.terakhir();
  assert v like '%Selesai mengerjakan%' and v like '%Skor: <b>412</b> (TWK 90 · TIU 122 · TKP 200)%' and v like '%Memenuhi nilai minimal%' and v like '%Durasi%menit%', v;
end $$;

\echo '903. Akun admin tidak dilaporkan'
do $$ declare n int := pg_temp.jumlah();
begin
  insert into public.attempts (id, tryout_id, user_id, batas) values
    ('70000000-0000-0000-0000-0000000000a2', '00000000-0000-0000-0000-00000000e7e1', '00000000-0000-0000-0000-0000000000ad', now() + interval '100 minute');
  assert pg_temp.jumlah() = n, 'admin tidak dilaporkan';
end $$;

\echo '904. Membuka materi: satu pesan; dibuka lagi dalam 60 menit tidak menggandakan; pembahasan tidak dilaporkan'
do $$ declare n int := pg_temp.jumlah(); m uuid; v text;
begin
  select id into m from public.learning_materials order by judul limit 1;
  insert into public.live_riwayat (user_id, jenis, data) values ('00000000-0000-0000-0000-0000000000e3', 'materi', jsonb_build_object('ref', m, 'judul', 'x'));
  assert pg_temp.jumlah() = n + 1, 'satu pesan materi';
  v := pg_temp.terakhir();
  assert v like '%Membuka materi%' and v like '%Bukan Pemilik%' and v like '%Materi: ' || (select judul from public.learning_materials where id = m) || '%', v;
  insert into public.live_riwayat (user_id, jenis, data) values ('00000000-0000-0000-0000-0000000000e3', 'materi', jsonb_build_object('ref', m));
  assert pg_temp.jumlah() = n + 1, 'tidak dobel dalam 60 menit';
  insert into public.live_riwayat (user_id, jenis, data) values ('00000000-0000-0000-0000-0000000000e2', 'materi', jsonb_build_object('ref', m));
  assert pg_temp.jumlah() = n + 2, 'peserta lain tetap dilaporkan';
  insert into public.live_riwayat (user_id, jenis, data) values ('00000000-0000-0000-0000-0000000000e3', 'pembahasan', jsonb_build_object('ref', m));
  assert pg_temp.jumlah() = n + 2, 'pembahasan tidak dilaporkan';
end $$;

\echo '905. Banjir aktivitas: lewat jatah per menit digabung jadi satu ringkasan; peringatan mendesak tetap langsung terkirim'
select pg_temp.kosongkan();
do $$ declare n int := pg_temp.jumlah(); i int; v text;
begin
  insert into public.live_riwayat (user_id, jenis, data)
  select '00000000-0000-0000-0000-0000000000e1', 'materi', jsonb_build_object('ref', gen_random_uuid(), 'judul', 'Materi banjir ' || g)
    from generate_series(1, 8) g;
  assert pg_temp.jumlah() = n + 5, 'hanya 5 langsung (jatah): ' || (pg_temp.jumlah() - n);
  assert (select count(*) from public.notif_telegram where status = 'antre' and public._tg_aktivitas(jenis)) >= 1, 'sisanya antre';
  -- peringatan mendesak tidak ikut tertahan jatah aktivitas
  perform public._tg_antre('laporan', gen_random_uuid(), 'Laporan soal uji 905');
  assert pg_temp.terakhir() = 'Laporan soal uji 905', 'peringatan tetap langsung';
  perform public.tg_proses();
  v := pg_temp.terakhir();
  assert v like '%Aktivitas peserta%' and v like '%Buka Live Activity%', 'ringkasan aktivitas: ' || v;
  assert v not like '%gangguan massal%', 'bukan teks gangguan';
  assert not exists (select 1 from public.notif_telegram where status = 'antre'), 'antrean habis';
end $$;

\echo '906. Bisa dimatikan per jenis; peringatan v3_19 tetap jalan'
select pg_temp.kosongkan();
do $$ declare n int := pg_temp.jumlah();
begin
  assert public.tg_atur_aktivitas(false, false, false) like '%mulai TO OFF%', 'teks';
  insert into public.tryouts (id, judul, mulai, selesai, durasi_menit, program, tipe, aktif, pakai_jadwal)
  values ('00000000-0000-0000-0000-00000000e7e2', 'TO Uji Mati', now() - interval '1 day', now() + interval '5 day', 30, 'SKD', 'MINI', true, true) on conflict do nothing;
  insert into public.attempts (tryout_id, user_id, batas) values ('00000000-0000-0000-0000-00000000e7e2', '00000000-0000-0000-0000-0000000000e1', now() + interval '1 hour');
  insert into public.live_riwayat (user_id, jenis, data) values ('00000000-0000-0000-0000-0000000000e2', 'materi', jsonb_build_object('ref', gen_random_uuid()));
  assert pg_temp.jumlah() = n, 'aktivitas mati';
  perform public._tg_antre('laporan', gen_random_uuid(), 'Laporan soal uji 906');
  assert pg_temp.jumlah() = n + 1, 'laporan soal tetap';
  perform public.tg_atur_aktivitas(true, true, true);
  assert not has_function_privilege('authenticated', 'public.tg_atur_aktivitas(boolean, boolean, boolean)', 'execute'), 'hanya SQL Editor';
end $$;

alter table public.attempts enable trigger attempts_wajib_profil;
\echo 'SEMUA UJI v3.25 LULUS'
