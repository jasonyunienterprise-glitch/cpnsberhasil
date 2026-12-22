-- v3.26 PENDAFTAR BARU DI TELEGRAM + TEMPLATE FOLLOW UP + DESKRIPSI & INSTRUKSI PAKET
-- Aman dijalankan ulang. Tidak mengubah soal, jawaban, skor, ranking, akses, harga, atau data peserta.
-- Butuh v3_14 (Follow Up), v3_24, dan v3_25 (laporan aktivitas Telegram) sudah terpasang.
--
-- 1. Telegram: "Pendaftar baru" ke grup admin yang sama, sekali per akun. Isi: nama, cara daftar, jam,
--    urutan pendaftar hari itu. Email dan nomor WA tidak dikirim; tautannya membuka kontak itu di Follow Up WA.
--    Mematikan: select public.tg_atur_pendaftar(false);    Menyalakan: select public.tg_atur_pendaftar(true);
-- 2. Template Follow Up yang belum pernah diubah admin diganti versi ringkas. Template yang sudah pernah
--    diubah TIDAK ditimpa; versi ringkasnya ditambahkan sebagai template "… (ringkas)". Plus 3 template promo.
-- 3. Deskripsi & instruksi paket: HANYA yang masih kosong yang diisi.
--
-- Rollback bagian 1: drop trigger profiles_tg_daftar on public.profiles;

begin;

-- ---------- 1. Telegram: pendaftar baru ----------
alter table public.live_atur add column if not exists tg_lapor_daftar boolean not null default true;
alter table public.notif_telegram drop constraint if exists notif_telegram_jenis_check;
alter table public.notif_telegram add constraint notif_telegram_jenis_check
  check (jenis in ('live', 'laporan', 'ringkasan', 'uji', 'cari_grup', 'mulai', 'selesai', 'materi', 'daftar', 'ringkasan_aktivitas'));

create or replace function public._tg_aktivitas(j text) returns boolean language sql immutable as $$
  select j in ('mulai', 'selesai', 'materi', 'daftar', 'ringkasan_aktivitas')
$$;

create or replace function public._tg_daftar()
returns trigger language plpgsql security definer set search_path = public as $$
declare c public.live_atur; v_cara text; v_n int; v_hari timestamptz;
begin
  begin
    select * into c from public.live_atur where id = 1;
    if not c.tg_aktif or not c.tg_lapor_daftar then return null; end if;
    begin
      select to_jsonb(u)->'raw_app_meta_data'->>'provider' into v_cara from auth.users u where u.id = new.id;
    exception when others then v_cara := null;
    end;
    v_hari := date_trunc('day', now() at time zone 'Asia/Jakarta') at time zone 'Asia/Jakarta';
    select count(*) into v_n from public.profiles where created_at >= v_hari;
    perform public._tg_antre('daftar', new.id,
      E'🆕 <b>Pendaftar baru</b>'
      || E'\nNama: ' || public._tg_esc(coalesce(nullif(trim(new.nama), ''), 'belum diisi'))
      || case v_cara when 'google' then E'\nMasuk lewat: Google' when 'email' then E'\nMasuk lewat: email' else '' end
      || E'\nPukul ' || public._tg_jam(now()) || ', pendaftar ke-' || v_n || ' hari ini'
      || E'\n\n<a href="' || c.situs || '/admin.html?tab=tFu&amp;u=' || new.id || '">Buka di Follow Up WA</a>');
  exception when others then
    raise warning 'telegram pendaftar: %', sqlerrm;   -- tidak pernah menghambat pendaftaran
  end;
  return null;
end $$;
drop trigger if exists profiles_tg_daftar on public.profiles;
create trigger profiles_tg_daftar after insert on public.profiles
  for each row execute function public._tg_daftar();

-- Ringkasan per menit ikut menyebut pendaftar baru (selebihnya sama dengan v3_25)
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
              select count(*) || ' ' || case jenis when 'daftar' then 'pendaftar baru' when 'mulai' then 'mulai mengerjakan' when 'selesai' then 'selesai' else 'buka materi' end as x
              from public.notif_telegram where id = any(v_ids) group by jenis order by min(case jenis when 'daftar' then 0 when 'mulai' then 1 when 'selesai' then 2 else 3 end)) s)
        || E'\n'
        || (select string_agg('• ' || case n.jenis when 'daftar' then '🆕 ' when 'mulai' then '▶️ ' when 'selesai' then '✅ ' else '📖 ' end
                              || public._tg_esc(coalesce(nullif(trim(p.nama), ''), 'Peserta')) || ': '
                              || public._tg_esc(coalesce(case n.jenis when 'daftar' then 'baru mendaftar' when 'materi' then m.judul else t.judul end, '-'))
                              || case when n.jenis = 'selesai' and a.total is not null then ' · skor ' || a.total else '' end, E'\n' order by n.dibuat)
            from (select * from public.notif_telegram where id = any(v_ids) order by dibuat limit 15) n
            left join public.attempts a on n.jenis in ('mulai', 'selesai') and a.id = n.ref_id
            left join public.tryouts t on t.id = a.tryout_id
            left join public.learning_materials m on n.jenis = 'materi' and m.id = n.materi_id
            left join public.profiles p on p.id = coalesce(a.user_id, n.user_id, case when n.jenis = 'daftar' then n.ref_id end))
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

create or replace function public.tg_atur_pendaftar(p_aktif boolean)
returns text language plpgsql security definer set search_path = public as $$
begin
  update public.live_atur set tg_lapor_daftar = p_aktif where id = 1;
  return 'Laporan pendaftar baru: ' || case when p_aktif then 'ON' else 'OFF' end || '.';
end $$;

revoke all on function public._tg_aktivitas(text) from public, anon, authenticated;
revoke all on function public._tg_daftar() from public, anon, authenticated;
revoke all on function public.tg_proses() from public, anon, authenticated;
revoke all on function public.tg_atur_pendaftar(boolean) from public, anon, authenticated;

-- ---------- 2. Template Follow Up ----------
-- Hanya sekali: dilewati bila template promo sudah pernah dipasang.
do $tpl$
declare r record;
begin
  if exists (select 1 from public.followup_template where nama like 'Promo Full Akses %') then return; end if;
  for r in select * from (values
    ('Sambutan pendaftar baru', E'Halo kak {panggilan}, selamat datang di *CPNS Berhasil* 👋\n\nAkunmu sudah aktif. Mulai dari Try Out gratis untuk tahu titik awalmu:\n{link}\n\nJadwal dan diskusi: {grup}', 'dashboard', 1),
    ('Ajak ikut tryout', E'Halo kak {panggilan},\n\n*{tryout}* sudah bisa dikerjakan. Nilai keluar otomatis, lengkap dengan pembahasan dan ranking.\n\nKerjakan di sini:\n{link}', 'tryout', 2),
    ('Pengingat tryout belum selesai', E'Halo kak {panggilan},\n\n*{tryout}* kamu belum selesai. Jawabanmu tersimpan, tinggal dilanjutkan sebelum waktunya habis:\n{link}', 'peserta', 3),
    ('Setelah selesai tryout', E'Halo kak {panggilan}, terima kasih sudah mengerjakan *{tryout}* 🎉\n\nSkormu: *{skor}*\nBaca pembahasannya: {link}\n\nInfo Try Out berikutnya: {grup}', 'peserta', 4),
    ('Pengingat belajar (Full Akses)', E'Halo kak {panggilan},\n\nSudah {hari} hari belum latihan, padahal Full Akses-mu masih aktif. Cukup 1 Mini Try Out atau 1 materi hari ini:\n{link}\n\nSedikit tiap hari, hasilnya terasa 💪', 'dashboard', 10)
  ) v(nama, isi, link_tipe, urutan) loop
    update public.followup_template set isi = r.isi, diubah = now() where nama = r.nama and oleh is null;
    if not found then
      insert into public.followup_template (nama, isi, link_tipe, urutan)
      values (case when exists (select 1 from public.followup_template where nama = r.nama) then r.nama || ' (ringkas)' else r.nama end, r.isi, r.link_tipe, r.urutan);
    end if;
  end loop;
  insert into public.followup_template (nama, isi, link_tipe, urutan) values
    ('Promo Full Akses SKD', E'Halo kak {panggilan},\n\n*Full Akses SKD*\n{harga_skd}\n{batas_skd}\n\n✅ Semua Try Out dan Mini Try Out SKD\n✅ Materi dan pembahasan\n✅ Aktif {masa} bulan\n\nLihat paket: {link}\nBalas pesan ini untuk aktivasi.\n\n_Tidak ingin info promo? Balas STOP._', 'paket_skd', 20),
    ('Promo Full Akses SKB', E'Halo kak {panggilan},\n\n*Full Akses SKB Hukum*\n{harga_skb}\n{batas_skb}\n\n✅ Semua Try Out dan Mini Try Out SKB Hukum\n✅ Materi dan pembahasan\n✅ Aktif {masa} bulan\n\nLihat paket: {link}\nBalas pesan ini untuk aktivasi.\n\n_Tidak ingin info promo? Balas STOP._', 'paket_skb', 21),
    ('Promo Full Akses SKD + SKB', E'Halo kak {panggilan},\n\n*Full Akses SKD + SKB Hukum*\n{harga_kombo}\n{hemat_kombo}\n{batas_kombo}\n\n✅ Semua Try Out dan Mini Try Out\n✅ Materi dan pembahasan\n✅ Aktif {masa} bulan\n\nLihat paket: {link}\nBalas pesan ini untuk aktivasi.\n\n_Tidak ingin info promo? Balas STOP._', 'paket_kombo', 22);
end $tpl$;

-- ---------- 3. Deskripsi & instruksi paket (hanya yang masih kosong) ----------
update public.tryouts t set deskripsi = v.isi
from (values
  ('2a5a691b-96a0-473f-8736-c58d9117bd02', 'Try Out lengkap SKB Hukum, batch kedua. Ukur kesiapanmu di materi bidang hukum.'),  -- SKB BATCH 2
  ('775b2826-9438-43ab-8d98-f7f5c732fdb5', 'Simulasi SKD lengkap: TWK, TIU, dan TKP dengan jumlah soal dan waktu seperti ujian CAT.'),  -- SKD Batch 1
  ('114c3a71-c04a-4b10-ba66-d60fee023b4c', 'Simulasi SKD lengkap: TWK, TIU, dan TKP dengan jumlah soal dan waktu seperti ujian CAT.'),  -- SKD Batch 2
  ('8ed144fb-6672-406d-9cb7-68c94afa0a7e', 'Try Out SKD lengkap yang dikerjakan serentak sesuai jadwal. Masuk dengan voucher, lalu lihat posisimu di ranking.'),  -- Try Out Akbar Nasional · Batch 1
  ('82d4709d-e91d-4024-933c-2d610db1ea0c', 'Simulasi SKD lengkap: TWK, TIU, dan TKP dengan jumlah soal dan waktu seperti ujian CAT.'),  -- Try Out SKD Batch 12
  ('a1062d0e-fd98-4ed2-a38b-406f036769d7', 'Latihan singkat tentang KUHP Nasional (UU No. 1 Tahun 2023).'),  -- Hukum Pidana | KUHP Nasional
  ('b00f5e18-77bc-4e25-be6c-94fa6773743b', 'Simulasi SKD lengkap: TWK, TIU, dan TKP dengan jumlah soal dan waktu seperti ujian CAT.'),  -- Try Out SKD Batch 3
  ('9837040c-670b-40f3-970f-8dde30271576', 'Simulasi SKD lengkap: TWK, TIU, dan TKP dengan jumlah soal dan waktu seperti ujian CAT.'),  -- Try Out SKD Batch 4
  ('3d34214b-5868-4367-a789-5b69f48813b8', 'Simulasi SKD lengkap: TWK, TIU, dan TKP dengan jumlah soal dan waktu seperti ujian CAT.'),  -- Try Out SKD Batch 5
  ('9e40af9c-857a-4037-9ddc-bcdf74c7a1f6', 'Simulasi SKD lengkap: TWK, TIU, dan TKP dengan jumlah soal dan waktu seperti ujian CAT.'),  -- Try Out SKD Batch 6
  ('3c66b413-b4b5-433e-b8c1-58cc4fdf1ead', 'Simulasi SKD lengkap: TWK, TIU, dan TKP dengan jumlah soal dan waktu seperti ujian CAT.'),  -- Try Out SKD Batch 7
  ('5ac08091-6d45-4b60-b1d9-622fd5362799', 'Simulasi SKD lengkap: TWK, TIU, dan TKP dengan jumlah soal dan waktu seperti ujian CAT.'),  -- Try Out SKD Batch 8
  ('c2ad9d41-2896-4fb9-87b0-8f706ca3618f', 'Simulasi SKD lengkap: TWK, TIU, dan TKP dengan jumlah soal dan waktu seperti ujian CAT.'),  -- Try Out SKD Batch 9
  ('dc0d0cb4-a796-4472-b33f-ebb4efaafa8b', 'Simulasi SKD lengkap: TWK, TIU, dan TKP dengan jumlah soal dan waktu seperti ujian CAT.'),  -- Try Out SKD Batch 10
  ('772f9a96-d2c4-4822-8cdf-6e12f7a07794', 'Simulasi SKD lengkap: TWK, TIU, dan TKP dengan jumlah soal dan waktu seperti ujian CAT.'),  -- Try Out SKD Batch 11
  ('e1978325-0803-4b09-846c-60cbf03d0ecc', 'Simulasi SKD lengkap: TWK, TIU, dan TKP dengan jumlah soal dan waktu seperti ujian CAT.'),  -- Try Out SKD Batch 15
  ('dd84c951-f45b-42aa-9989-0faf7f9bed3a', 'Simulasi SKD lengkap: TWK, TIU, dan TKP dengan jumlah soal dan waktu seperti ujian CAT.'),  -- Try Out SKD Batch 14
  ('86f683fa-7bf0-49fa-a41e-9b23e0cfcf38', 'Simulasi SKD lengkap: TWK, TIU, dan TKP dengan jumlah soal dan waktu seperti ujian CAT.'),  -- Try Out SKD Batch 13
  ('4fa988e9-533a-4844-a8b8-129b1991c9a9', 'Latihan singkat tentang tindak pidana korupsi dan aturan pemberantasannya.'),  -- Hukum Pidana | Tindak Pidana Korupsi (Tipikor)
  ('3708035d-9c3a-4f8c-bd3d-32ba3b5c6e0d', 'Try Out lengkap SKB Hukum, batch ketiga. Ukur kesiapanmu di materi bidang hukum.'),  -- SKB BATCH 3
  ('97b3495b-bb4f-4a09-8705-481f7167ff81', 'Try Out lengkap untuk mengukur penguasaanmu atas hukum pidana materiil.'),  -- Hukum Pidana
  ('1482ffa3-65ec-48cd-b20b-ac3d1a5df7bf', 'Try Out lengkap untuk mengukur penguasaanmu atas hukum perdata materiil.'),  -- Hukum Perdata
  ('2ecc7101-9e1f-4f7a-a236-63d229d6e094', 'Try Out lengkap untuk mengukur penguasaanmu atas tata cara beracara dalam perkara pidana.'),  -- Hukum Acara Pidana
  ('6692a98a-a143-4a97-9912-3303909f6184', 'Try Out lengkap untuk mengukur penguasaanmu atas tata cara beracara dalam perkara perdata.'),  -- Hukum Acara Perdata
  ('32b32567-43cf-424f-bcbc-21fdde84fa46', 'Latihan singkat Kriminologi, bagian 2. Lanjutan dari bagian 1.'),  -- Hukum Pidana | Kriminologi 2
  ('a2d0a25a-0dd1-48f6-a13d-9a027bbf30f9', 'Latihan singkat tentang sistem hukum di Indonesia, bagian 2.'),  -- Pengantar Hukum Indonesia | Sistem Hukum di Indonesia 2
  ('a35fc4af-d9bb-4403-8836-7c2902d9d6da', 'Latihan singkat tentang sistem hukum di Indonesia, bagian 3.'),  -- Pengantar Hukum Indonesia | Sistem Hukum di Indonesia 3
  ('9e150d0f-e8ad-4be2-a5e2-9b067fc9b3b0', 'Latihan singkat tentang KUHP Nasional (UU No. 1 Tahun 2023).'),  -- Hukum Pidana | KUHP Nasional
  ('a7a7b9e8-186d-4e7e-99aa-b4f9f4ea343d', 'Latihan singkat konsep dasar Pengantar Ilmu Hukum, bagian 1.'),  -- Pengantar Ilmu Hukum | PIH 1
  ('6a5776c2-cdd3-49a2-b9d5-1495dc0c8dd4', 'Latihan singkat konsep dasar Pengantar Ilmu Hukum, bagian 2.'),  -- Pengantar Ilmu Hukum | PIH 2
  ('95d49ab0-cdb1-4176-8bd3-a538efd4cd41', 'Latihan singkat konsep dasar Pengantar Ilmu Hukum, bagian 3.'),  -- Pengantar Ilmu Hukum | PIH 3
  ('3132b56a-0644-40d0-87ae-0589b86a6cb3', 'Latihan singkat Hukum Tata Pemerintahan, bagian 2. Lanjutan dari bagian 1.'),  -- Hukum Administrasi Negara | Hukum Tata Pemerintahan 2
  ('9c2228ad-6425-4d9c-ae1a-14d9de66b23e', 'Latihan singkat Hukum Tata Pemerintahan, bagian 1.'),  -- Hukum Administrasi Negara | Hukum Tata Pemerintahan 1
  ('61e4eb35-3c57-44aa-8572-89177e841417', 'Latihan singkat tentang norma dan kedudukan hukum di antara norma lain.'),  -- Pengantar Ilmu Hukum | Norma dan Hukum
  ('74b84e99-7049-47db-830c-24db935789f3', 'Latihan singkat Kriminologi, bagian 1.'),  -- Hukum Pidana | Kriminologi 1
  ('f7e486bf-5881-4e4d-a4ff-c8ef951f26dc', 'Latihan singkat tentang Asas-Asas Umum Pemerintahan yang Baik (AUPB).'),  -- PTUN | Asas-Asas Umum Pemerintahan yang Baik (Good Governance)
  ('3844073c-9875-4b4c-8fda-cf8f68d216cb', 'Latihan singkat tentang sistem hukum di Indonesia, bagian 1.'),  -- Pengantar Hukum Indonesia | Sistem Hukum di Indonesia 1
  ('e1c2cae8-b11b-494e-b32f-8c652c514a96', 'Simulasi tes substansi bidang Peradilan Agama dengan format Try Out lengkap.'),  -- Simulasi Tes Substansi Peradilan Agama
  ('77d478d9-378b-4841-be7e-5eafd9f20b61', 'Latihan singkat tentang Sistem Peradilan Pidana Anak dan penanganan anak yang berhadapan dengan hukum.'),  -- Hukum Acara Pidana | Sistem Peradilan Pidana Anak
  ('d85fd5e4-0479-476f-b77f-1dc835f53980', 'Latihan singkat tentang Peradilan Umum sebagai bagian dari kekuasaan kehakiman.'),  -- Kekuasaan Kehakiman | Peradilan Umum
  ('8d01c6b5-2e29-4cfe-a1fc-d0161e3ecd13', 'Simulasi SKD lengkap: TWK, TIU, dan TKP dengan jumlah soal dan waktu seperti ujian CAT.')  -- Try Out SKD Batch 16
) v(id, isi)
where t.id = v.id::uuid and coalesce(trim(t.deskripsi), '') = '';

-- Instruksi mengikuti pengaturan nilai dan sub-tes tiap paket. Jumlah soal, waktu, dan aturan
-- "sekali pengerjaan" tidak diulang karena sudah tampil otomatis di jendela sebelum mulai.
with s as (
  select t.id, t.program, t.tipe, t.nilai_benar::float8::text as b, t.nilai_salah::float8 as sl, t.pg_rinci,
         coalesce(array_agg(distinct q.subtes) filter (where q.subtes is not null), '{}') as sub
  from public.tryouts t join public.questions q on q.tryout_id = t.id
  where coalesce(trim(t.instruksi), '') = ''
  group by t.id
), n as (
  select s.*, case when sl = 0 then 'salah atau kosong 0' else 'salah ' || sl::text || ', kosong 0' end as salah,
         array_to_string(array(select x from unnest(array['TWK', 'TIU']) x where x = any(s.sub)), ' dan ') as pg,
         'TKP' = any(s.sub) as tkp
  from s
)
update public.tryouts t set instruksi = concat_ws(E'\n',
  case when n.tipe = 'FULL' then 'Kerjakan seperti ujian sebenarnya: sendiri dan tanpa membuka catatan.'
       else 'Kerjakan sendiri dan tanpa membuka catatan.' end,
  case when n.program = 'SKD' and n.pg <> '' then n.pg || ': benar ' || n.b || ', ' || n.salah || '.' end,
  case when n.program = 'SKD' and n.tkp then 'TKP: tiap pilihan bernilai 1 sampai 5, kosong 0.' end,
  case when n.program <> 'SKD' or (n.pg = '' and not n.tkp) then 'Pilih satu jawaban yang paling tepat. Benar ' || n.b || ', ' || n.salah || '.' end,
  case when n.sl = 0 then 'Tidak ada pengurangan nilai, jadi jawab semua soal.' end,
  case when n.program = 'SKD' and n.pg_rinci is not null and n.pg_rinci <> '{}'::jsonb then
    case when n.tipe = 'FULL' then 'Nilai minimal: ' else 'Patokan latihan (bukan nilai resmi SKD): ' end
    || (select string_agg(k || ' ' || v, ', ' order by case k when 'TWK' then 1 when 'TIU' then 2 when 'TKP' then 3 else 4 end, k) from jsonb_each_text(n.pg_rinci) e(k, v)) || '.' end,
  case when n.tipe = 'FULL' then 'Setelah selesai, mulai dari pembahasan soal yang salah.' else 'Setelah selesai, baca pembahasan soal yang belum tepat.' end)
from n where t.id = n.id;

commit;
notify pgrst, 'reload schema';
