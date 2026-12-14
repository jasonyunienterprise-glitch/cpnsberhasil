-- Uji migrasi v3.19 (notifikasi Telegram). pg_net & Vault ditiru: permintaan dicatat, tidak ada yang dikirim keluar.
\set ON_ERROR_STOP on
set client_min_messages = warning;
create or replace function pg_temp.sebagai(p uuid) returns void language sql as $$ select set_config('uji.uid', coalesce(p::text, ''), false) $$;

create schema if not exists net;
create table if not exists net._http_response (id bigint primary key, status_code int, content text, timed_out boolean default false, error_msg text, created timestamptz default now());
create table if not exists net.uji_kirim (id bigserial primary key, url text, body jsonb, metode text, waktu timestamptz default now());
create or replace function net.http_post(url text, body jsonb default '{}', params jsonb default '{}', headers jsonb default '{}', timeout_milliseconds int default 5000)
returns bigint language sql as $$ insert into net.uji_kirim (url, body, metode) values (url, body, 'post') returning id $$;
create or replace function net.http_get(url text, params jsonb default '{}', headers jsonb default '{}', timeout_milliseconds int default 5000)
returns bigint language sql as $$ insert into net.uji_kirim (url, metode) values (url, 'get') returning id $$;
create schema if not exists vault;
create table if not exists vault.decrypted_secrets (name text, decrypted_secret text, created_at timestamptz default now());
create or replace function pg_temp.pesan() returns setof jsonb language sql as $$ select body from net.uji_kirim where metode = 'post' order by id $$;
create or replace function pg_temp.terakhir() returns text language sql as $$ select body->>'text' from net.uji_kirim where metode = 'post' order by id desc limit 1 $$;
create or replace function pg_temp.jumlah() returns int language sql as $$ select count(*)::int from net.uji_kirim where metode = 'post' $$;

\echo '301. Belum dipasang: tidak ada pesan; pemasangan memberi petunjuk; hanya dari SQL Editor'
do $$ declare n int := pg_temp.jumlah();
begin
  assert public.tg_pasang() like 'Token belum ada%', 'petunjuk token';
  insert into public.laporan_soal (user_id, tryout_id, nomor, jenis, catatan)
    values ('00000000-0000-0000-0000-00000000000c', '10000000-0000-0000-0000-0000000000b1', 1, 'kunci', 'sebelum aktif');
  assert pg_temp.jumlah() = n, 'tidak terkirim saat belum aktif';
  assert not has_function_privilege('authenticated', 'public.tg_pasang()', 'execute'), 'tg_pasang tertutup';
  assert not has_function_privilege('authenticated', 'public.tg_status()', 'execute'), 'tg_status tertutup';
  assert not has_function_privilege('authenticated', 'public._tg_post(text, text)', 'execute'), '_tg_post tertutup';
  assert not has_table_privilege('authenticated', 'public.notif_telegram', 'select'), 'tabel tertutup';
  perform pg_temp.sebagai('00000000-0000-0000-0000-00000000000b');
  begin perform public.admin_tg_status(); assert false, 'admin_tg_status harus khusus admin';
  exception when others then assert sqlerrm like '%KHUSUS_ADMIN%', sqlerrm; end;
end $$;

\echo '302. Pasang: token dari Vault, grup ditemukan dari /start, pesan uji ke grup'
insert into vault.decrypted_secrets (name, decrypted_secret) values ('telegram_bot_token', '123:TOKENUJI');
do $$ declare v text; g bigint;
begin
  v := public.tg_pasang();
  assert v like 'Mencari grup%', v;
  select id into g from net.uji_kirim where metode = 'get' order by id desc limit 1;
  assert (select url from net.uji_kirim where id = g) like 'https://api.telegram.org/bot123:TOKENUJI/getUpdates%', 'getUpdates';
  assert public.tg_status() like 'Belum ada jawaban%', 'menunggu jawaban';
  insert into net._http_response (id, status_code, content) values (g, 200, '{"ok":true,"result":[
    {"update_id":1,"message":{"chat":{"id":555,"type":"private","first_name":"Admin"},"text":"/start"}},
    {"update_id":2,"message":{"chat":{"id":-100777,"type":"supergroup","title":"Admin CPNS"},"text":"/start@cpns_bot"}}]}');
  v := public.tg_status();
  assert v like 'AKTIF. Grup: "Admin CPNS"%', v;
  assert (select tg_aktif and tg_chat_id = '-100777' from public.live_atur), 'tersimpan';
  assert (select body->>'chat_id' from net.uji_kirim where metode = 'post' order by id desc limit 1) = '-100777', 'pesan uji ke grup';
  assert pg_temp.terakhir() like '%Notifikasi CPNS Berhasil aktif%', 'pesan uji';
  assert public.tg_status() like 'AKTIF ke grup "Admin CPNS"%', 'status';
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  assert (public.admin_tg_status()->>'aktif')::boolean and public.admin_tg_status()->>'grup' = 'Admin CPNS', 'status admin';
end $$;

\echo '303. Gagal submit: satu pesan (nama, paket, sisa waktu, tautan), tanpa email/WA; laporan ulang tidak menggandakan'
alter table public.attempts disable trigger attempts_wajib_profil;
insert into public.attempts (id, tryout_id, user_id, batas) values
  ('60000000-0000-0000-0000-00000000000b', '10000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-00000000000b', now() + interval '1 hour');
alter table public.attempts enable trigger attempts_wajib_profil;
update public.profiles set nama = 'Budi <Uji> & Co', no_wa = '6281234567890' where id = '00000000-0000-0000-0000-00000000000b';
do $$ declare n int := pg_temp.jumlah(); t text;
begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-00000000000b');
  perform public.live_lapor_submit_gagal('60000000-0000-0000-0000-00000000000b');
  assert pg_temp.jumlah() = n + 1, 'satu pesan';
  t := pg_temp.terakhir();
  assert t like '%Submit perlu diperiksa%' and t like '%Budi &lt;Uji&gt; &amp; Co%' and t like '%Live uji%'
     and t like '%admin.html?live=60000000-0000-0000-0000-00000000000b%' and t like '%Sisa waktu: %', t;
  assert t not like '%b@uji.id%' and t not like '%6281234567890%', 'tanpa email / WA';
  assert (select status_kirim from public.live_peringatan where attempt_id = '60000000-0000-0000-0000-00000000000b' and jenis = 'submit') = 'menunggu', 'menunggu';
  perform public.live_lapor_submit_gagal('60000000-0000-0000-0000-00000000000b');
  assert pg_temp.jumlah() = n + 1, 'tidak digandakan';
end $$;

\echo '304. Koneksi: 90 detik (sisa banyak) TIDAK dikirim; 3 menit (mendesak) dikirim sekali'
alter table public.attempts disable trigger attempts_wajib_profil;
insert into public.attempts (id, tryout_id, user_id, batas) values
  ('60000000-0000-0000-0000-0000000000c1', '10000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a2', now() + interval '1 hour');
alter table public.attempts enable trigger attempts_wajib_profil;
update public.live_sesi set sinyal_at = now() - interval '100 seconds' where attempt_id = '60000000-0000-0000-0000-0000000000c1';
do $$ declare n int := pg_temp.jumlah();
begin
  perform public.live_evaluasi();
  assert exists (select 1 from public.live_peringatan where attempt_id = '60000000-0000-0000-0000-0000000000c1' and mendesak_at is null), 'peringatan biasa';
  assert pg_temp.jumlah() = n, 'belum mendesak -> tidak dikirim';
end $$;
update public.live_sesi set sinyal_at = now() - interval '200 seconds' where attempt_id = '60000000-0000-0000-0000-0000000000c1';
do $$ declare n int := pg_temp.jumlah();
begin
  perform public.live_evaluasi();
  perform public.live_evaluasi();
  assert pg_temp.jumlah() = n + 1, 'mendesak -> sekali';
  assert pg_temp.terakhir() like '%Koneksi belum terkonfirmasi%' and pg_temp.terakhir() like '%(3 mnt)%', pg_temp.terakhir();
end $$;

\echo '305. Status kirim dari jawaban Telegram: terkirim / gagal tercatat di peringatan'
do $$ declare r1 bigint; r2 bigint;
begin
  select request_id into r1 from public.notif_telegram n join public.live_peringatan w on w.id = n.ref_id where w.attempt_id = '60000000-0000-0000-0000-00000000000b';
  select request_id into r2 from public.notif_telegram n join public.live_peringatan w on w.id = n.ref_id where w.attempt_id = '60000000-0000-0000-0000-0000000000c1';
  insert into net._http_response (id, status_code, content) values (r1, 200, '{"ok":true}'), (r2, 400, '{"ok":false,"description":"Bad Request: chat not found"}');
  perform public.tg_proses();
  assert (select status_kirim from public.live_peringatan where attempt_id = '60000000-0000-0000-0000-00000000000b') = 'terkirim', 'terkirim';
  assert (select status_kirim from public.live_peringatan where attempt_id = '60000000-0000-0000-0000-0000000000c1') = 'gagal', 'gagal';
  assert (select galat from public.notif_telegram where request_id = r2) like '%chat not found%', 'galat disimpan';
  assert public.tg_status() like '%Galat terakhir:%chat not found%', public.tg_status();
end $$;

\echo '306. Laporan soal baru: dikirim dengan paket, nomor, jenis, catatan (aman HTML), tautan'
do $$ declare n int := pg_temp.jumlah(); t text;
begin
  insert into public.laporan_soal (user_id, tryout_id, nomor, jenis, catatan)
    values ('00000000-0000-0000-0000-00000000000c', '10000000-0000-0000-0000-0000000000b1', 2, 'kunci', 'Kunci <b>salah</b>, seharusnya C');
  assert pg_temp.jumlah() = n + 1, 'satu pesan';
  t := pg_temp.terakhir();
  assert t like '%Laporan soal baru%' and t like '%No. 2%' and t like '%Kunci jawaban%' and t like '%Kunci &lt;b&gt;salah&lt;/b&gt;%' and t like '%tab=tLaporan%', t;
end $$;

\echo '307. Banyak kejadian dalam 1 menit: lewat batas digabung jadi satu ringkasan'
update public.notif_telegram set dikirim_at = dikirim_at - interval '2 minutes';
update public.live_atur set tg_maks_per_menit = 2;
insert into public.laporan_soal (user_id, tryout_id, nomor, jenis, catatan)
select '00000000-0000-0000-0000-00000000000c', '10000000-0000-0000-0000-0000000000b1', 3, 'soal', 'massal ' || g from generate_series(1, 5) g;
do $$ declare n int := pg_temp.jumlah();
begin
  assert (select count(*) from public.notif_telegram where status = 'antre') = 3, 'tiga tertahan';
  perform public.tg_proses();
  assert pg_temp.jumlah() = n + 1, 'satu ringkasan';
  assert pg_temp.terakhir() like '%3 kejadian dalam waktu berdekatan%' and pg_temp.terakhir() like '%Laporan soal baru%', pg_temp.terakhir();
  assert (select count(*) from public.notif_telegram where status = 'digabung') = 3 and not exists (select 1 from public.notif_telegram where status = 'antre'), 'digabung';
  perform public.tg_proses();
  assert pg_temp.jumlah() = n + 1, 'tidak dikirim ulang';
end $$;
update public.live_atur set tg_maks_per_menit = 5;

\echo '308. pg_net bermasalah: laporan & ujian tetap tersimpan; dimatikan: tidak ada pesan'
alter function net.http_post(text, jsonb, jsonb, jsonb, int) rename to http_post_rusak;
do $$
begin
  insert into public.laporan_soal (user_id, tryout_id, nomor, jenis) values ('00000000-0000-0000-0000-00000000000c', '10000000-0000-0000-0000-0000000000b1', 1, 'gambar');
  assert exists (select 1 from public.laporan_soal where jenis = 'gambar'), 'laporan tetap tersimpan';
end $$;
alter function net.http_post_rusak(text, jsonb, jsonb, jsonb, int) rename to http_post;
do $$ declare n int := pg_temp.jumlah();
begin
  assert public.tg_matikan() like 'Notifikasi Telegram dimatikan%', 'matikan';
  insert into public.laporan_soal (user_id, tryout_id, nomor, jenis) values ('00000000-0000-0000-0000-00000000000c', '10000000-0000-0000-0000-0000000000b1', 1, 'lain');
  assert pg_temp.jumlah() = n, 'dimatikan -> tidak dikirim';
end $$;

\echo 'SEMUA UJI v3.19 LULUS'
