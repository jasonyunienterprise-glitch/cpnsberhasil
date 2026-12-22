-- Uji migrasi v3.26 (pendaftar baru di Telegram, template follow up, deskripsi & instruksi). pg_net ditiru oleh 20_uji_v3_19.sql.
\set ON_ERROR_STOP on
set client_min_messages = warning;
create or replace function pg_temp.jumlah() returns int language sql as $$ select count(*)::int from net.uji_kirim where metode = 'post' $$;
create or replace function pg_temp.terakhir() returns text language sql as $$ select body->>'text' from net.uji_kirim where metode = 'post' order by id desc limit 1 $$;
create or replace function pg_temp.kosongkan() returns void language sql as $$
  update public.notif_telegram set dikirim_at = now() - interval '2 minutes' where dikirim_at > now() - interval '1 minute';
  update public.notif_telegram set status = 'terkirim' where status = 'antre';
$$;
update public.live_atur set tg_aktif = true, tg_chat_id = '-100777', tg_aktivitas_per_menit = 5, tg_maks_per_menit = 5 where id = 1;
select pg_temp.kosongkan();

\echo '921. Akun baru: profil tetap dibuat, satu pesan berisi nama + tautan, tanpa email'
do $$ declare n int := pg_temp.jumlah(); v text;
begin
  insert into auth.users (id, email, raw_user_meta_data) values ('00000000-0000-0000-0000-0000000092a1', 'rahasia@uji.id', '{"full_name":"Dewi <b>Anjani</b>"}');
  assert exists (select 1 from public.profiles where id = '00000000-0000-0000-0000-0000000092a1'), 'profil dibuat';
  assert pg_temp.jumlah() = n + 1, 'satu pesan';
  v := pg_temp.terakhir();
  assert v like '%Pendaftar baru%' and v like '%Dewi &lt;b&gt;Anjani%' and v like '%hari ini%', v;
  assert v like '%admin.html?tab=tFu&amp;u=00000000-0000-0000-0000-0000000092a1%', v;
  assert v not like '%rahasia@uji.id%', 'tanpa email';
  update public.profiles set nama = 'Dewi' where id = '00000000-0000-0000-0000-0000000092a1';
  assert pg_temp.jumlah() = n + 1, 'ubah profil tidak mengirim';
end $$;

\echo '922. Banyak pendaftar sekaligus: maksimal 5 per menit, sisanya satu ringkasan'
do $$ declare n int; v text;
begin
  perform pg_temp.kosongkan(); n := pg_temp.jumlah();
  for i in 1..9 loop insert into auth.users (email, raw_user_meta_data) values ('m' || i || '@uji.id', jsonb_build_object('full_name', 'Massal ' || i)); end loop;
  assert pg_temp.jumlah() = n + 5, 'lima langsung';
  perform public.tg_proses();
  assert pg_temp.jumlah() = n + 6, 'satu ringkasan';
  v := pg_temp.terakhir();
  assert v like '%4 pendaftar baru%' and v like '%Massal 9: baru mendaftar%', v;
end $$;

\echo '923. Bisa dimatikan; gangguan Telegram tidak menghambat pendaftaran'
do $$ declare n int;
begin
  perform pg_temp.kosongkan(); n := pg_temp.jumlah();
  assert public.tg_atur_pendaftar(false) like '%OFF%', 'off';
  insert into auth.users (email) values ('off@uji.id');
  assert pg_temp.jumlah() = n, 'tidak mengirim saat OFF';
  perform public.tg_atur_pendaftar(true);
  alter table public.notif_telegram rename to notif_telegram_x;
  insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000092a2', 'rusak@uji.id');
  assert exists (select 1 from public.profiles where id = '00000000-0000-0000-0000-0000000092a2'), 'akun tetap jadi';
  alter table public.notif_telegram_x rename to notif_telegram;
  assert not has_function_privilege('authenticated', 'public.tg_atur_pendaftar(boolean)', 'execute'), 'bukan untuk peserta';
end $$;

\echo '924. Template: bawaan diganti, promo ditambah sekali, template buatan admin aman'
do $$ begin
  assert (select count(*) from public.followup_template where nama like 'Promo Full Akses %') = 3, 'tiga promo, tidak dobel';
  assert (select isi from public.followup_template where nama = 'Promo Full Akses SKD') like '%{harga_skd}%', 'harga dari kata kunci';
  assert not exists (select 1 from public.followup_template where nama like 'Promo %' and isi ~ 'Rp ?[0-9]'), 'tidak ada harga mati';
  assert (select isi from public.followup_template where nama = 'Uji diubah admin') = 'milik admin', 'template admin utuh';
  assert (select isi from public.followup_template where nama = 'Ajak ikut tryout') = 'diubah admin', 'template bawaan yang diubah admin tidak ditimpa';
  assert exists (select 1 from public.followup_template where nama = 'Ajak ikut tryout (ringkas)'), 'versi ringkas ditambahkan';
  assert (select isi from public.followup_template where nama = 'Sambutan pendaftar baru') like '%selamat datang%', 'bawaan diganti';
end $$;

\echo '925. Instruksi: hanya yang kosong; mengikuti nilai dan sub-tes paket'
do $$ declare v text;
begin
  assert (select instruksi from public.tryouts where judul = 'Uji 26 terisi') = 'instruksi lama', 'tidak ditimpa';
  select instruksi into v from public.tryouts where judul = 'Uji 26 SKD';
  assert v like E'%TWK dan TIU: benar 5, salah atau kosong 0.\nTKP: tiap pilihan bernilai 1 sampai 5%Nilai minimal: TWK 65, TIU 80, TKP 166.%', v;
  select instruksi into v from public.tryouts where judul = 'Uji 26 SKB';
  assert v like '%Benar 4, salah -1, kosong 0.%' and v not like '%TKP%' and v not like '%Tidak ada pengurangan%' and v not like '%Nilai minimal%', v;
end $$;
\echo 'SEMUA UJI v3.26 LULUS'
