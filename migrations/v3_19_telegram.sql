-- v3.19 NOTIFIKASI TELEGRAM (grup admin)
-- Aman dijalankan ulang. Tidak mengubah ujian, jawaban, skor, atau ranking.
--
-- Yang dikirim ke grup Telegram admin:
--   * Live Activity yang MENDESAK saja: submit perlu diperiksa, 3 menit tanpa sinyal,
--     atau 90 detik tanpa sinyal dengan sisa waktu <= 5 menit. Satu pesan per kejadian.
--   * Laporan soal baru dari peserta.
--   * Bila lebih dari 5 pesan dalam 1 menit (mis. gangguan massal): sisanya digabung jadi satu pesan ringkasan.
-- Isi pesan: nama peserta, paket, kondisi, sisa waktu, tautan ke admin. Tanpa email / nomor WA peserta.
--
-- Token bot disimpan di Supabase Vault dengan nama "telegram_bot_token" (bukan di website / repo).
-- Pengiriman memakai ekstensi pg_net (bawaan Supabase, gratis) dan tidak pernah menghambat ujian atau laporan.
--
-- Cara memasang (sekali):
--   1. Telegram: buat bot di @BotFather, salin tokennya. Masukkan bot ke grup admin, lalu kirim /start di grup.
--   2. Supabase → Vault (Integrations → Vault): Add new secret, Name: telegram_bot_token, Secret: <token>.
--   3. SQL Editor: select public.tg_pasang();     -- mencari grup dari pesan /start
--   4. Tunggu ±5 detik, lalu: select public.tg_status();   -- memilih grup & mengirim pesan uji
-- Mematikan: select public.tg_matikan();

do $$ begin
  create extension if not exists pg_net;
exception when others then
  raise notice 'pg_net belum bisa diaktifkan dari sini (%). Aktifkan "pg_net" di Database → Extensions, lalu jalankan file ini lagi.', sqlerrm;
end $$;

begin;

-- ---------- 1. Pengaturan ----------
alter table public.live_atur add column if not exists tg_aktif boolean not null default false;
alter table public.live_atur add column if not exists tg_aktif_at timestamptz;
alter table public.live_atur add column if not exists tg_chat_id text;
alter table public.live_atur add column if not exists tg_grup text;
alter table public.live_atur add column if not exists tg_maks_per_menit int not null default 5;
alter table public.live_atur add column if not exists situs text not null default 'https://cpnsberhasil.com';

-- ---------- 2. Catatan pengiriman ----------
create table if not exists public.notif_telegram (
  id          bigserial primary key,
  jenis       text not null check (jenis in ('live', 'laporan', 'ringkasan', 'uji', 'cari_grup')),
  ref_id      uuid,                                  -- id peringatan / id laporan
  teks        text,
  status      text not null default 'antre' check (status in ('antre', 'dikirim', 'terkirim', 'gagal', 'digabung')),
  request_id  bigint,                                -- id permintaan pg_net
  galat       text,
  dibuat      timestamptz not null default now(),
  dikirim_at  timestamptz
);
create unique index if not exists notif_telegram_ref_uq on public.notif_telegram (jenis, ref_id) where ref_id is not null;
create index if not exists notif_telegram_status_idx on public.notif_telegram (status, dibuat);
alter table public.notif_telegram enable row level security;
revoke all on public.notif_telegram from anon, authenticated;

-- ---------- 3. Bantuan ----------
create or replace function public._tg_esc(t text) returns text language sql immutable as $$
  select replace(replace(replace(coalesce(t, ''), '&', '&amp;'), '<', '&lt;'), '>', '&gt;')
$$;

create or replace function public._tg_token() returns text language plpgsql security definer set search_path = public as $$
declare v text;
begin
  execute $q$select decrypted_secret from vault.decrypted_secrets where name = 'telegram_bot_token' order by created_at desc limit 1$q$ into v;
  return nullif(trim(v), '');
exception when others then
  return null;
end $$;

-- Kirim satu pesan (asinkron lewat pg_net). Mengembalikan id permintaan, atau null bila belum terpasang.
create or replace function public._tg_post(p_teks text, p_chat text default null)
returns bigint language plpgsql security definer set search_path = public as $$
declare v_tok text := public._tg_token(); v_chat text; v_id bigint;
begin
  select coalesce(p_chat, tg_chat_id) into v_chat from public.live_atur where id = 1;
  if v_tok is null or v_chat is null then return null; end if;
  execute 'select net.http_post(url := $1, body := $2, headers := $3, timeout_milliseconds := 10000)'
    into v_id
    using 'https://api.telegram.org/bot' || v_tok || '/sendMessage',
          jsonb_build_object('chat_id', v_chat, 'text', left(p_teks, 4000), 'parse_mode', 'HTML', 'disable_web_page_preview', true),
          '{"Content-Type":"application/json"}'::jsonb;
  return v_id;
end $$;

-- Antrekan + kirim. Lewat batas per menit: tetap di antrean, digabung jadi ringkasan oleh tg_proses().
create or replace function public._tg_antre(p_jenis text, p_ref uuid, p_teks text)
returns void language plpgsql security definer set search_path = public as $$
declare c public.live_atur; v_nid bigint; v_req bigint; v_menit int;
begin
  select * into c from public.live_atur where id = 1;
  if not c.tg_aktif then return; end if;
  insert into public.notif_telegram (jenis, ref_id, teks) values (p_jenis, p_ref, p_teks)
  on conflict (jenis, ref_id) where ref_id is not null do nothing
  returning id into v_nid;
  if v_nid is null then return; end if;                 -- sudah pernah dikirim untuk kejadian ini
  if p_jenis = 'live' then
    update public.live_peringatan set status_kirim = 'menunggu' where id = p_ref and status_kirim = 'tidak_aktif';
  end if;
  select count(*) into v_menit from public.notif_telegram where dikirim_at > now() - interval '1 minute';
  if v_menit >= c.tg_maks_per_menit then return; end if;   -- tunggu tg_proses (ringkasan)
  v_req := public._tg_post(p_teks);
  if v_req is not null then
    update public.notif_telegram set status = 'dikirim', request_id = v_req, dikirim_at = now() where id = v_nid;
  end if;
end $$;

-- ---------- 4. Pemicu: peringatan mendesak & laporan soal baru ----------
create or replace function public._tg_peringatan()
returns trigger language plpgsql security definer set search_path = public as $$
declare c public.live_atur; a public.attempts; p public.profiles; t public.tryouts; s public.live_sesi; v_teks text; v_sisa int;
begin
  begin
    select * into c from public.live_atur where id = 1;
    if not c.tg_aktif or new.mendesak_at is null or new.selesai_at is not null or new.ditangani_at is not null
       or new.status_kirim <> 'tidak_aktif' or new.mendesak_at < c.tg_aktif_at then
      return null;
    end if;
    if tg_op = 'UPDATE' and old.mendesak_at is not null then return null; end if;
    select * into a from public.attempts where id = new.attempt_id;
    select * into p from public.profiles where id = a.user_id;
    select * into t from public.tryouts where id = a.tryout_id;
    select * into s from public.live_sesi where attempt_id = new.attempt_id;
    v_sisa := greatest(0, extract(epoch from a.batas - now()))::int;
    v_teks := case when new.jenis = 'submit' then E'🔴 <b>Submit perlu diperiksa</b>\nPengiriman jawaban gagal di perangkat peserta.'
                   else E'🟠 <b>Koneksi belum terkonfirmasi</b>\nServer tidak menerima sinyal dari perangkat peserta'
                        || coalesce(' sejak ' || to_char(s.sinyal_at at time zone 'Asia/Jakarta', 'HH24:MI') || ' WIB ('
                        || greatest(1, round(extract(epoch from now() - s.sinyal_at) / 60))::int || ' mnt)', '') || '.' end
      || E'\n\nPeserta: ' || public._tg_esc(coalesce(nullif(p.nama, ''), 'Peserta'))
      || E'\nPaket: ' || public._tg_esc(coalesce(t.judul, '-')) || coalesce(' (' || t.program || ' · ' || case when t.tipe = 'MINI' then 'Mini TO' else 'Try Out' end || ')', '')
      || E'\nSisa waktu: ' || (v_sisa / 60) || ' mnt ' || lpad((v_sisa % 60)::text, 2, '0') || ' dtk'
      || ' · Tersimpan ' || coalesce(new.progres, 0) || '/' || coalesce(new.total_soal, 0)
      || E'\n\n<a href="' || c.situs || '/admin.html?live=' || new.attempt_id || '">Buka detail sesi</a>';
    perform public._tg_antre('live', new.id, v_teks);
  exception when others then
    raise warning 'telegram: %', sqlerrm;
  end;
  return null;
end $$;
drop trigger if exists live_peringatan_tg on public.live_peringatan;
create trigger live_peringatan_tg after insert or update of mendesak_at on public.live_peringatan
  for each row execute function public._tg_peringatan();

create or replace function public._tg_laporan()
returns trigger language plpgsql security definer set search_path = public as $$
declare c public.live_atur; t public.tryouts; p public.profiles; v_teks text;
begin
  begin
    select * into c from public.live_atur where id = 1;
    if not c.tg_aktif then return null; end if;
    select * into t from public.tryouts where id = new.tryout_id;
    select * into p from public.profiles where id = new.user_id;
    v_teks := E'📝 <b>Laporan soal baru</b>'
      || E'\nPaket: ' || public._tg_esc(coalesce(t.judul, '-')) || ' · No. ' || new.nomor
      || E'\nJenis: ' || case new.jenis when 'kunci' then 'Kunci jawaban' when 'soal' then 'Teks soal' when 'gambar' then 'Gambar'
                                         when 'pembahasan' then 'Pembahasan' else 'Lainnya' end
      || case when nullif(trim(coalesce(new.catatan, '')), '') is not null then E'\nCatatan: ' || public._tg_esc(left(new.catatan, 300)) else '' end
      || E'\nPelapor: ' || public._tg_esc(coalesce(nullif(p.nama, ''), 'Peserta'))
      || E'\n\n<a href="' || c.situs || '/admin.html?tab=tLaporan">Buka laporan soal</a>';
    perform public._tg_antre('laporan', new.id, v_teks);
  exception when others then
    raise warning 'telegram: %', sqlerrm;
  end;
  return null;
end $$;
drop trigger if exists laporan_soal_tg on public.laporan_soal;
create trigger laporan_soal_tg after insert on public.laporan_soal
  for each row execute function public._tg_laporan();

-- ---------- 5. Tiap menit: ringkasan antrean + status terkirim/gagal ----------
create or replace function public.tg_proses()
returns int language plpgsql security definer set search_path = public as $$
declare c public.live_atur; v_n int; v_teks text; v_req bigint; v_ids bigint[]; r record; v_kode int; v_galat text;
begin
  if not pg_try_advisory_xact_lock(hashtext('public.tg_proses')) then return 0; end if;
  select * into c from public.live_atur where id = 1;

  -- a) status dari pg_net: terkirim / gagal (permintaan tanpa jawaban > 5 menit = gagal)
  for r in select id, jenis, ref_id, request_id, dikirim_at from public.notif_telegram where status = 'dikirim' loop
    v_kode := null; v_galat := null;
    begin
      execute 'select status_code, coalesce(error_msg, case when timed_out then ''timeout'' end, left(content, 200)) from net._http_response where id = $1'
        into v_kode, v_galat using r.request_id;
    exception when others then v_galat := sqlerrm;
    end;
    if v_kode = 200 then
      update public.notif_telegram set status = 'terkirim', galat = null where id = r.id;
    elsif v_kode is not null or r.dikirim_at < now() - interval '5 minutes' then
      update public.notif_telegram set status = 'gagal', galat = coalesce(v_galat, 'tidak ada jawaban') where id = r.id;
    else continue;
    end if;
    if r.jenis in ('live', 'ringkasan') then
      update public.live_peringatan set status_kirim = case when v_kode = 200 then 'terkirim' else 'gagal' end
      where status_kirim in ('menunggu', 'dibatalkan')
        and id in (select ref_id from public.notif_telegram where id = r.id and jenis = 'live'
                   union select ref_id from public.notif_telegram where status = 'digabung' and request_id = r.request_id and jenis = 'live');
    end if;
  end loop;

  if not c.tg_aktif then return 0; end if;

  -- b) antrean yang tertahan batas per menit: satu pesan ringkasan
  select count(*), array_agg(id order by dibuat) into v_n, v_ids from public.notif_telegram where status = 'antre';
  if v_n = 1 then
    select teks into v_teks from public.notif_telegram where id = v_ids[1];
    v_req := public._tg_post(v_teks);
    if v_req is not null then update public.notif_telegram set status = 'dikirim', request_id = v_req, dikirim_at = now() where id = v_ids[1]; end if;
  elsif v_n > 1 then
    v_teks := E'⚠️ <b>' || v_n || E' kejadian dalam waktu berdekatan</b>\n'
      || (select string_agg('• ' || case n.jenis when 'laporan' then 'Laporan soal baru'
                                    else case w.jenis when 'submit' then 'Submit perlu diperiksa' else 'Koneksi belum terkonfirmasi' end
                                         || ': ' || public._tg_esc(coalesce(nullif(p.nama, ''), 'Peserta')) end, E'\n' order by n.dibuat)
          from (select * from public.notif_telegram where id = any(v_ids) order by dibuat limit 15) n
          left join public.live_peringatan w on n.jenis = 'live' and w.id = n.ref_id
          left join public.attempts a on a.id = w.attempt_id
          left join public.profiles p on p.id = a.user_id)
      || case when v_n > 15 then E'\n… dan ' || (v_n - 15) || ' lainnya' else '' end
      || E'\n\nBisa jadi gangguan massal (internet / server). <a href="' || c.situs || '/admin.html?tab=tLive">Buka Live Activity</a>';
    v_req := public._tg_post(v_teks);
    if v_req is not null then
      update public.notif_telegram set status = 'digabung', request_id = v_req, dikirim_at = now() where id = any(v_ids);
      insert into public.notif_telegram (jenis, teks, status, request_id, dikirim_at) values ('ringkasan', v_teks, 'dikirim', v_req, now());
    end if;
  end if;

  delete from public.notif_telegram where dibuat < now() - make_interval(days => c.retensi_hari);
  return coalesce(v_n, 0);
end $$;

-- ---------- 6. Pemasangan dari SQL Editor ----------
-- Langkah 1: cari grup. Bot harus sudah dimasukkan ke grup dan menerima /start di grup.
create or replace function public.tg_pasang()
returns text language plpgsql security definer set search_path = public as $$
declare v_tok text := public._tg_token(); v_id bigint;
begin
  if v_tok is null then
    return 'Token belum ada. Supabase → Vault → Add new secret, Name: telegram_bot_token, Secret: token dari @BotFather. Lalu jalankan lagi.';
  end if;
  execute 'select net.http_get(url := $1, timeout_milliseconds := 10000)' into v_id
    using 'https://api.telegram.org/bot' || v_tok || '/getUpdates?allowed_updates=%5B%22message%22,%22my_chat_member%22%5D';
  delete from public.notif_telegram where jenis = 'cari_grup';
  insert into public.notif_telegram (jenis, status, request_id, dikirim_at) values ('cari_grup', 'dikirim', v_id, now());
  return 'Mencari grup… Tunggu 5 detik, lalu jalankan: select public.tg_status();';
end $$;

-- Langkah 2: baca hasil pencarian, simpan grup, aktifkan, kirim pesan uji. Juga dipakai untuk melihat status.
create or replace function public.tg_status()
returns text language plpgsql security definer set search_path = public as $$
declare c public.live_atur; n public.notif_telegram; v_kode int; v_isi text; v_chat text; v_judul text; v_req bigint; v_ringkas text;
begin
  select * into c from public.live_atur where id = 1;
  if c.tg_aktif then
    -- ganti grup: select public.tg_matikan(); lalu tg_pasang() dan tg_status() lagi
    select format('Terkirim %s, gagal %s, antre %s (30 hari terakhir).',
                  count(*) filter (where status in ('terkirim', 'digabung')), count(*) filter (where status = 'gagal'), count(*) filter (where status = 'antre'))
      into v_ringkas from public.notif_telegram where jenis <> 'cari_grup';
    return 'AKTIF ke grup "' || coalesce(c.tg_grup, c.tg_chat_id) || '" sejak ' || to_char(c.tg_aktif_at at time zone 'Asia/Jakarta', 'DD Mon YYYY HH24:MI') || ' WIB. ' || v_ringkas
      || coalesce(' Galat terakhir: ' || (select galat from public.notif_telegram where status = 'gagal' order by id desc limit 1), '');
  end if;
  select * into n from public.notif_telegram where jenis = 'cari_grup' order by id desc limit 1;
  if not found then return 'Belum dipasang. Jalankan dulu: select public.tg_pasang();'; end if;
  begin
    execute 'select status_code, content from net._http_response where id = $1' into v_kode, v_isi using n.request_id;
  exception when others then return 'pg_net belum aktif: ' || sqlerrm;
  end;
  if v_kode is null then return 'Belum ada jawaban dari Telegram. Tunggu beberapa detik lalu jalankan lagi: select public.tg_status();'; end if;
  if v_kode = 401 or v_kode = 404 then return 'Token ditolak Telegram. Periksa secret telegram_bot_token di Vault, lalu jalankan select public.tg_pasang();'; end if;
  if v_kode <> 200 then return 'Telegram menjawab ' || v_kode || ': ' || left(coalesce(v_isi, ''), 200); end if;
  select x.chat->>'id', x.chat->>'title' into v_chat, v_judul
  from (select coalesce(u->'message'->'chat', u->'my_chat_member'->'chat') as chat, (u->>'update_id')::bigint as uid
        from jsonb_array_elements(v_isi::jsonb->'result') u) x
  where x.chat->>'type' in ('group', 'supergroup')
  order by x.uid desc limit 1;
  if v_chat is null then
    return 'Grup belum ditemukan. Pastikan bot sudah dimasukkan ke grup admin, kirim /start di grup, lalu jalankan lagi select public.tg_pasang();';
  end if;
  update public.live_atur set tg_chat_id = v_chat, tg_grup = v_judul, tg_aktif = true, tg_aktif_at = now() where id = 1;
  v_req := public._tg_post(E'✅ <b>Notifikasi CPNS Berhasil aktif</b>\nGrup ini akan menerima: sesi ujian yang mendesak (submit gagal, koneksi terputus) dan laporan soal baru.');
  insert into public.notif_telegram (jenis, teks, status, request_id, dikirim_at) values ('uji', 'Pesan uji', 'dikirim', v_req, now());
  return 'AKTIF. Grup: "' || coalesce(v_judul, v_chat) || '". Pesan uji dikirim, cek grup Telegram Anda.';
end $$;

create or replace function public.tg_matikan()
returns text language sql security definer set search_path = public as $$
  update public.live_atur set tg_aktif = false where id = 1;
  select 'Notifikasi Telegram dimatikan. Aktifkan lagi dengan select public.tg_pasang(); lalu select public.tg_status();';
$$;

-- Status singkat untuk halaman admin (tanpa token).
create or replace function public.admin_tg_status()
returns json language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return (select json_build_object('aktif', tg_aktif, 'grup', tg_grup, 'sejak', tg_aktif_at) from public.live_atur where id = 1);
end $$;
revoke all on function public.admin_tg_status() from public, anon;
grant execute on function public.admin_tg_status() to authenticated;

-- ---------- 7. Hak akses: hanya server / SQL Editor ----------
revoke all on function public._tg_esc(text) from public, anon, authenticated;
revoke all on function public._tg_token() from public, anon, authenticated;
revoke all on function public._tg_post(text, text) from public, anon, authenticated;
revoke all on function public._tg_antre(text, uuid, text) from public, anon, authenticated;
revoke all on function public._tg_peringatan() from public, anon, authenticated;
revoke all on function public._tg_laporan() from public, anon, authenticated;
revoke all on function public.tg_proses() from public, anon, authenticated;
revoke all on function public.tg_pasang() from public, anon, authenticated;
revoke all on function public.tg_status() from public, anon, authenticated;
revoke all on function public.tg_matikan() from public, anon, authenticated;

commit;

-- ---------- 8. Jadwal tiap menit (pg_cron, dipasang di v3_18) ----------
do $$
begin
  begin
    execute $j$select cron.unschedule(jobid) from cron.job where jobname = 'tg_proses'$j$;
    execute $j$select cron.schedule('tg_proses', '* * * * *', 'select public.tg_proses()')$j$;
  exception when others then
    raise notice 'Jadwal pg_cron belum terpasang (%). Aktifkan pg_cron di Database → Extensions, lalu jalankan file ini lagi.', sqlerrm;
  end;
end $$;

notify pgrst, 'reload schema';
