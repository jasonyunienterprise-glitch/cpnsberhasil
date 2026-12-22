-- v3.25 TELEGRAM: LAPORAN AKTIVITAS PESERTA
-- Aman dijalankan ulang. Tidak mengubah ujian, jawaban, skor, ranking, atau data peserta.
-- Butuh v3_18 (Live Activity) dan v3_19 (Telegram) sudah terpasang dan aktif.
--
-- Tambahan pesan ke grup Telegram admin yang sama:
--   ▶️ Mulai mengerjakan Try Out / Mini TO  (sekali per sesi)
--   ✅ Selesai mengerjakan, dengan skor      (sekali per sesi)
--   📖 Membuka materi                         (sekali per peserta per materi tiap 60 menit)
-- Akun admin tidak dilaporkan. Isi pesan hanya nama peserta (tanpa email / nomor WA).
--
-- Agar grup tidak banjir saat banyak peserta mulai bersamaan:
--   aktivitas punya jatah sendiri (bawaan 5 pesan per menit), terpisah dari peringatan mendesak,
--   sehingga peringatan mendesak tidak pernah tertahan oleh laporan aktivitas.
--   Lewat jatah, aktivitas digabung jadi satu ringkasan per menit ("12 mulai TO, 4 buka materi …").
--
-- Mengatur dari SQL Editor:
--   select public.tg_atur_aktivitas(true, true, true);    -- (mulai TO, selesai TO, buka materi)
--   select public.tg_atur_aktivitas(false, false, false); -- matikan laporan aktivitas saja
-- Peringatan mendesak & laporan soal (v3_19) tidak terpengaruh.
--
-- Rollback: select public.tg_atur_aktivitas(false, false, false);
--   atau hapus pemicu: drop trigger attempts_tg_aktivitas on public.attempts;
--                      drop trigger live_riwayat_tg_materi on public.live_riwayat;

begin;

-- ---------- 1. Pengaturan ----------
alter table public.live_atur add column if not exists tg_lapor_mulai boolean not null default true;
alter table public.live_atur add column if not exists tg_lapor_selesai boolean not null default true;
alter table public.live_atur add column if not exists tg_lapor_materi boolean not null default true;
alter table public.live_atur add column if not exists tg_materi_jeda_menit int not null default 60;
alter table public.live_atur add column if not exists tg_aktivitas_per_menit int not null default 5;

-- ---------- 2. Catatan pengiriman: jenis baru ----------
alter table public.notif_telegram add column if not exists user_id uuid;
alter table public.notif_telegram add column if not exists materi_id uuid;
alter table public.notif_telegram drop constraint if exists notif_telegram_jenis_check;
alter table public.notif_telegram add constraint notif_telegram_jenis_check
  check (jenis in ('live', 'laporan', 'ringkasan', 'uji', 'cari_grup', 'mulai', 'selesai', 'materi', 'ringkasan_aktivitas'));
create index if not exists notif_telegram_materi_idx on public.notif_telegram (user_id, materi_id, dibuat) where jenis = 'materi';

create or replace function public._tg_aktivitas(j text) returns boolean language sql immutable as $$
  select j in ('mulai', 'selesai', 'materi', 'ringkasan_aktivitas')
$$;

create or replace function public._tg_peserta_admin(p_user uuid) returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select is_admin from public.profiles where id = p_user), false)
      or exists (select 1 from public.user_roles where user_id = p_user and role = 'admin')
$$;

-- Antrekan + kirim. Aktivitas dan peringatan punya jatah per menit masing-masing.
create or replace function public._tg_antre(p_jenis text, p_ref uuid, p_teks text)
returns void language plpgsql security definer set search_path = public as $$
declare c public.live_atur; v_nid bigint; v_req bigint; v_menit int; v_akt boolean := public._tg_aktivitas(p_jenis);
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
  select count(*) into v_menit from public.notif_telegram
   where dikirim_at > now() - interval '1 minute' and public._tg_aktivitas(jenis) = v_akt;
  if v_akt and v_menit >= c.tg_aktivitas_per_menit then return; end if;
  if not v_akt and v_menit >= c.tg_maks_per_menit then return; end if;
  v_req := public._tg_post(p_teks);
  if v_req is not null then
    update public.notif_telegram set status = 'dikirim', request_id = v_req, dikirim_at = now() where id = v_nid;
  end if;
end $$;

create or replace function public._tg_jam(t timestamptz) returns text language sql immutable as $$
  select to_char(t at time zone 'Asia/Jakarta', 'HH24:MI') || ' WIB'
$$;
create or replace function public._tg_paket(t public.tryouts) returns text language sql immutable as $$
  select public._tg_esc(coalesce(t.judul, '-')) || ' (' || coalesce(case when t.program = 'SKB' then 'SKB Hukum' else t.program end, '-')
         || ' · ' || case when t.tipe = 'MINI' then 'Mini TO' else 'Try Out' end || ')'
$$;

-- ---------- 3. Pemicu: mulai & selesai Try Out ----------
create or replace function public._tg_attempt()
returns trigger language plpgsql security definer set search_path = public as $$
declare c public.live_atur; p public.profiles; t public.tryouts; v_teks text; v_n int; v_menit int;
begin
  begin
    select * into c from public.live_atur where id = 1;
    if not c.tg_aktif or public._tg_peserta_admin(new.user_id) then return null; end if;
    if tg_op = 'INSERT' and new.status = 'berjalan' and c.tg_lapor_mulai then
      select * into p from public.profiles where id = new.user_id;
      select * into t from public.tryouts where id = new.tryout_id;
      select count(*) into v_n from public.questions where tryout_id = new.tryout_id;
      v_teks := E'▶️ <b>Mulai mengerjakan</b>'
        || E'\nPeserta: ' || public._tg_esc(coalesce(nullif(trim(p.nama), ''), 'Peserta'))
        || E'\nPaket: ' || public._tg_paket(t)
        || E'\n' || v_n || ' soal · batas ' || public._tg_jam(new.batas)
        || E'\n\n<a href="' || c.situs || '/admin.html?live=' || new.id || '">Pantau di Live Activity</a>';
      perform public._tg_antre('mulai', new.id, v_teks);
    elsif tg_op = 'UPDATE' and old.status = 'berjalan' and new.status = 'selesai' and c.tg_lapor_selesai then
      select * into p from public.profiles where id = new.user_id;
      select * into t from public.tryouts where id = new.tryout_id;
      v_menit := greatest(1, round(extract(epoch from coalesce(new.selesai, now()) - new.mulai) / 60))::int;
      v_teks := E'✅ <b>Selesai mengerjakan</b>'
        || E'\nPeserta: ' || public._tg_esc(coalesce(nullif(trim(p.nama), ''), 'Peserta'))
        || E'\nPaket: ' || public._tg_paket(t)
        || E'\nSkor: <b>' || coalesce(new.total::text, '-') || '</b>'
        || coalesce(' (' || (select string_agg(k || ' ' || v, ' · ' order by case k when 'TWK' then 1 when 'TIU' then 2 when 'TKP' then 3 else 4 end, k)
                             from jsonb_each_text(new.skor_rinci) as e(k, v)) || ')', '')
        || case when new.lulus is true then E'\nMemenuhi nilai minimal' when new.lulus is false then E'\nBelum memenuhi nilai minimal' else '' end
        || E'\nDurasi ' || v_menit || ' menit'
        || coalesce(case when new.jumlah_pindah_tab > 0 then ' · pindah tab ' || new.jumlah_pindah_tab || '×' end, '');
      perform public._tg_antre('selesai', new.id, v_teks);
    end if;
  exception when others then
    raise warning 'telegram aktivitas: %', sqlerrm;   -- tidak pernah menghambat ujian
  end;
  return null;
end $$;
drop trigger if exists attempts_tg_aktivitas on public.attempts;
create trigger attempts_tg_aktivitas after insert or update of status on public.attempts
  for each row execute function public._tg_attempt();

-- ---------- 4. Pemicu: membuka materi (dari live_jejak → live_riwayat) ----------
create or replace function public._tg_materi()
returns trigger language plpgsql security definer set search_path = public as $$
declare c public.live_atur; p public.profiles; m public.learning_materials; k public.categories; v_teks text; v_mid uuid; v_nid bigint; v_req bigint; v_menit int;
begin
  begin
    if new.jenis <> 'materi' or new.user_id is null then return null; end if;
    select * into c from public.live_atur where id = 1;
    if not c.tg_aktif or not c.tg_lapor_materi or public._tg_peserta_admin(new.user_id) then return null; end if;
    v_mid := nullif(new.data->>'ref', '')::uuid;
    if exists (select 1 from public.notif_telegram where jenis = 'materi' and user_id = new.user_id and materi_id = v_mid
               and dibuat > now() - make_interval(mins => c.tg_materi_jeda_menit)) then return null; end if;
    select * into p from public.profiles where id = new.user_id;
    select * into m from public.learning_materials where id = v_mid;
    select * into k from public.categories where id = m.category_id;
    v_teks := E'📖 <b>Membuka materi</b>'
      || E'\nPeserta: ' || public._tg_esc(coalesce(nullif(trim(p.nama), ''), 'Peserta'))
      || E'\nMateri: ' || public._tg_esc(coalesce(m.judul, new.data->>'judul', '-'))
      || coalesce(E'\nKategori: ' || public._tg_esc(k.nama) || coalesce(' (' || case when k.program = 'SKB' then 'SKB Hukum' else k.program end || ')', ''), '');
    -- ref_id dikosongkan (satu materi dibuka banyak peserta); pencegah dobel memakai user_id + materi_id
    insert into public.notif_telegram (jenis, teks, user_id, materi_id) values ('materi', v_teks, new.user_id, v_mid) returning id into v_nid;
    select count(*) into v_menit from public.notif_telegram where dikirim_at > now() - interval '1 minute' and public._tg_aktivitas(jenis);
    if v_menit < c.tg_aktivitas_per_menit then
      v_req := public._tg_post(v_teks);
      if v_req is not null then update public.notif_telegram set status = 'dikirim', request_id = v_req, dikirim_at = now() where id = v_nid; end if;
    end if;
  exception when others then
    raise warning 'telegram materi: %', sqlerrm;
  end;
  return null;
end $$;
drop trigger if exists live_riwayat_tg_materi on public.live_riwayat;
create trigger live_riwayat_tg_materi after insert on public.live_riwayat
  for each row execute function public._tg_materi();

-- ---------- 5. Tiap menit: status terkirim + ringkasan (peringatan & aktivitas terpisah) ----------
create or replace function public.tg_proses()
returns int language plpgsql security definer set search_path = public as $$
declare c public.live_atur; v_n int; v_teks text; v_req bigint; v_ids bigint[]; r record; v_kode int; v_galat text; v_total int := 0; v_akt boolean;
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

  -- b) antrean yang tertahan batas per menit: satu pesan per kelompok (peringatan / aktivitas)
  foreach v_akt in array array[false, true] loop
    select count(*), array_agg(id order by dibuat) into v_n, v_ids from public.notif_telegram
     where status = 'antre' and public._tg_aktivitas(jenis) = v_akt;
    v_total := v_total + coalesce(v_n, 0);
    if v_n = 1 then
      select teks into v_teks from public.notif_telegram where id = v_ids[1];
      v_req := public._tg_post(v_teks);
      if v_req is not null then update public.notif_telegram set status = 'dikirim', request_id = v_req, dikirim_at = now() where id = v_ids[1]; end if;
    elsif v_n > 1 and not v_akt then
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
    elsif v_n > 1 and v_akt then
      v_teks := E'📊 <b>Aktivitas peserta</b> (' || v_n || E' kejadian)\n'
        || (select string_agg(x, ' · ') from (
              select count(*) || ' ' || case jenis when 'mulai' then 'mulai mengerjakan' when 'selesai' then 'selesai' else 'buka materi' end as x
              from public.notif_telegram where id = any(v_ids) group by jenis order by min(case jenis when 'mulai' then 1 when 'selesai' then 2 else 3 end)) s)
        || E'\n'
        || (select string_agg('• ' || case n.jenis when 'mulai' then '▶️ ' when 'selesai' then '✅ ' else '📖 ' end
                              || public._tg_esc(coalesce(nullif(trim(p.nama), ''), 'Peserta')) || ': '
                              || public._tg_esc(coalesce(case when n.jenis = 'materi' then m.judul else t.judul end, '-'))
                              || case when n.jenis = 'selesai' and a.total is not null then ' · skor ' || a.total else '' end, E'\n' order by n.dibuat)
            from (select * from public.notif_telegram where id = any(v_ids) order by dibuat limit 15) n
            left join public.attempts a on n.jenis in ('mulai', 'selesai') and a.id = n.ref_id
            left join public.tryouts t on t.id = a.tryout_id
            left join public.learning_materials m on n.jenis = 'materi' and m.id = n.materi_id
            left join public.profiles p on p.id = coalesce(a.user_id, n.user_id))
        || case when v_n > 15 then E'\n… dan ' || (v_n - 15) || ' lainnya' else '' end
        || E'\n\n<a href="' || c.situs || '/admin.html?tab=tLive">Buka Live Activity</a>';
      v_req := public._tg_post(v_teks);
      if v_req is not null then
        update public.notif_telegram set status = 'digabung', request_id = v_req, dikirim_at = now() where id = any(v_ids);
        insert into public.notif_telegram (jenis, teks, status, request_id, dikirim_at) values ('ringkasan_aktivitas', v_teks, 'dikirim', v_req, now());
      end if;
    end if;
  end loop;

  delete from public.notif_telegram where dibuat < now() - make_interval(days => c.retensi_hari);
  return v_total;
end $$;

-- ---------- 6. Pengaturan dari SQL Editor ----------
create or replace function public.tg_atur_aktivitas(p_mulai boolean, p_selesai boolean, p_materi boolean)
returns text language plpgsql security definer set search_path = public as $$
begin
  update public.live_atur set tg_lapor_mulai = p_mulai, tg_lapor_selesai = p_selesai, tg_lapor_materi = p_materi where id = 1;
  return 'Laporan aktivitas: mulai TO ' || case when p_mulai then 'ON' else 'OFF' end
      || ', selesai TO ' || case when p_selesai then 'ON' else 'OFF' end
      || ', buka materi ' || case when p_materi then 'ON' else 'OFF' end || '.';
end $$;

revoke all on function public._tg_aktivitas(text) from public, anon, authenticated;
revoke all on function public._tg_peserta_admin(uuid) from public, anon, authenticated;
revoke all on function public._tg_antre(text, uuid, text) from public, anon, authenticated;
revoke all on function public._tg_jam(timestamptz) from public, anon, authenticated;
revoke all on function public._tg_paket(public.tryouts) from public, anon, authenticated;
revoke all on function public._tg_attempt() from public, anon, authenticated;
revoke all on function public._tg_materi() from public, anon, authenticated;
revoke all on function public.tg_proses() from public, anon, authenticated;
revoke all on function public.tg_atur_aktivitas(boolean, boolean, boolean) from public, anon, authenticated;

commit;

notify pgrst, 'reload schema';
