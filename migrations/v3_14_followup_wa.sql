-- v3.14 FOLLOW UP WHATSAPP (tab "Follow Up WA" di admin)
-- Aman dijalankan ulang. Tidak mengubah data peserta, skor, akses, maupun ranking.
-- Hanya: membuat 3 tabel follow up bila belum ada (bila sudah ada dari database.sql,
-- isinya tetap), mengisi 4 template bawaan bila tabel template masih kosong,
-- dan memasang 2 fungsi khusus admin.
-- Jalankan SETELAH v3_13_perbaiki_database_lama.sql.

begin;

-- Admin mencatat siapa yang sudah dihubungi lewat WA, statusnya, catatan,
-- riwayat pesan, dan template pesan bersama untuk semua admin.

create table if not exists public.followup_wa (
  user_id   uuid primary key references public.profiles(id) on delete cascade,
  status    text not null default 'baru',      -- baru / dihubungi / dibalas / tidak_aktif
  catatan   text,
  jumlah    int  not null default 0,           -- berapa kali pesan dikirim
  terakhir  timestamptz,                        -- waktu pesan terakhir dikirim
  oleh      text,                               -- email admin terakhir
  diubah    timestamptz not null default now()
);

create table if not exists public.followup_riwayat (
  id        bigint generated always as identity primary key,
  user_id   uuid not null references public.profiles(id) on delete cascade,
  jenis     text not null,                      -- kirim / status / catatan
  template  text,                               -- nama template (untuk kirim)
  isi       text,                               -- isi pesan / status baru / catatan baru
  oleh      text,
  waktu     timestamptz not null default now()
);
create index if not exists followup_riwayat_user_idx on public.followup_riwayat (user_id, waktu desc);

create table if not exists public.followup_template (
  id        uuid primary key default gen_random_uuid(),
  nama      text not null,
  isi       text not null,
  link_tipe text not null default 'dashboard',  -- dashboard / tryout / peserta / ranking / beranda / lain
  link_url  text,                               -- dipakai bila link_tipe = 'lain'
  urutan    int  not null default 0,
  oleh      text,
  diubah    timestamptz not null default now()
);

alter table public.followup_wa       enable row level security;
alter table public.followup_riwayat  enable row level security;
alter table public.followup_template enable row level security;
drop policy if exists p_followup_adm on public.followup_wa;
create policy p_followup_adm on public.followup_wa for all using (public.is_admin()) with check (public.is_admin());
drop policy if exists p_fu_riwayat_sel on public.followup_riwayat;
create policy p_fu_riwayat_sel on public.followup_riwayat for select using (public.is_admin());
drop policy if exists p_fu_template_adm on public.followup_template;
create policy p_fu_template_adm on public.followup_template for all using (public.is_admin()) with check (public.is_admin());

-- template bawaan (hanya diisi bila tabel template masih kosong)
insert into public.followup_template (nama, isi, link_tipe, urutan)
select * from (values
  ('Sambutan pendaftar baru', E'Halo kak {panggilan} 👋\n\nTerima kasih sudah daftar di *CPNS Berhasil*! Akunmu sudah aktif dan bisa langsung latihan tryout SKD & SKB.\n\nMulai di sini: {link}\nGabung grup info & diskusi: {grup}\n\nSemangat persiapannya ya! 💪', 'dashboard', 1),
  ('Ajak ikut tryout', E'Halo kak {panggilan} 👋\n\nTryout *{tryout}* sudah dibuka di CPNS Berhasil. Yuk kerjakan untuk mengukur kesiapanmu dan lihat posisimu di ranking.\n\nLangsung kerjakan: {link}\n\nSemangat! 🔥', 'tryout', 2),
  ('Pengingat tryout belum selesai', E'Halo kak {panggilan}, tryout *{tryout}* kamu belum selesai nih. Jangan lupa diselesaikan sebelum periodenya ditutup ya.\n\nLanjutkan di: {link}', 'peserta', 3),
  ('Setelah selesai tryout', E'Halo kak {panggilan} 🎉\n\nTerima kasih sudah mengerjakan *{tryout}*. Skormu: *{skor}*.\n\nCek pembahasan di: {link}\nInfo tryout berikutnya ada di grup: {grup}', 'peserta', 4)
) v(nama, isi, link_tipe, urutan)
where not exists (select 1 from public.followup_template);

-- daftar pendaftar + status tryout (opsional per paket) + status follow up.
-- Disesuaikan dengan skema v3: hasil yang diarsipkan (reset) tidak dihitung,
-- dan "selesai" mengikuti attempts.status = 'selesai'.
create or replace function public.admin_followup(p_tryout uuid default null)
returns json language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if p_tryout is not null then perform public._nilai_kedaluwarsa(p_tryout); end if;
  return coalesce((select json_agg(row_to_json(x) order by x.created_at desc) from (
    select p.id, p.nama, p.email, p.no_wa, p.provinsi, p.instansi, p.created_at,
           (select count(*) from public.attempts a2 where a2.user_id = p.id and a2.status <> 'diarsipkan') as jumlah_to,
           (select count(*) from public.attempts a2 where a2.user_id = p.id and a2.status = 'selesai') as selesai_to,
           a.id as attempt_id, a.mulai as to_mulai,
           case when a.status = 'selesai' then coalesce(a.selesai, a.mulai) end as to_selesai,
           case when a.status = 'selesai' then a.total end as to_total,
           case when a.status = 'selesai' then a.lulus end as to_lulus,
           coalesce(f.status, 'baru') as fu_status, f.catatan as fu_catatan, coalesce(f.jumlah, 0) as fu_jumlah,
           f.terakhir as fu_terakhir, f.oleh as fu_oleh,
           (select r.template from public.followup_riwayat r
             where r.user_id = p.id and r.jenis = 'kirim' order by r.waktu desc limit 1) as fu_template
    from public.profiles p
    left join public.attempts a on a.user_id = p.id and a.tryout_id = p_tryout and a.status <> 'diarsipkan'
    left join public.followup_wa f on f.user_id = p.id
    where not p.is_admin
      and not exists (select 1 from public.user_roles ur where ur.user_id = p.id and ur.role = 'admin')) x), '[]'::json);
end $$;

-- ubah status / catatan; p_kirim = true menambah hitungan pesan terkirim. Semua tercatat di riwayat.
drop function if exists public.admin_followup_tandai(uuid, text, text, boolean);
create or replace function public.admin_followup_tandai(p_user uuid, p_status text default null,
                                                        p_catatan text default null, p_kirim boolean default false,
                                                        p_template text default null, p_pesan text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_oleh text := (select email from public.profiles where id = auth.uid()); v_lama public.followup_wa;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if p_status is not null and p_status not in ('baru', 'dihubungi', 'dibalas', 'tidak_aktif') then
    raise exception 'Status tidak dikenal';
  end if;
  select * into v_lama from public.followup_wa where user_id = p_user;
  insert into public.followup_wa as f (user_id, status, catatan, jumlah, terakhir, oleh, diubah)
  values (p_user, coalesce(p_status, case when p_kirim then 'dihubungi' else 'baru' end), p_catatan,
          case when p_kirim then 1 else 0 end, case when p_kirim then now() end, v_oleh, now())
  on conflict (user_id) do update set
    status   = coalesce(p_status, case when p_kirim and f.status = 'baru' then 'dihubungi' else f.status end),
    catatan  = coalesce(p_catatan, f.catatan),
    jumlah   = f.jumlah + case when p_kirim then 1 else 0 end,
    terakhir = case when p_kirim then now() else f.terakhir end,
    oleh     = v_oleh,
    diubah   = now();
  if p_kirim then
    insert into public.followup_riwayat (user_id, jenis, template, isi, oleh) values (p_user, 'kirim', p_template, p_pesan, v_oleh);
  end if;
  if p_status is not null and p_status is distinct from coalesce(v_lama.status, 'baru') then
    insert into public.followup_riwayat (user_id, jenis, isi, oleh) values (p_user, 'status', p_status, v_oleh);
  end if;
  if p_catatan is not null and p_catatan is distinct from coalesce(v_lama.catatan, '') then
    insert into public.followup_riwayat (user_id, jenis, isi, oleh) values (p_user, 'catatan', p_catatan, v_oleh);
  end if;
end $$;

revoke all on function public.admin_followup(uuid) from public, anon;
grant execute on function public.admin_followup(uuid) to authenticated;
revoke all on function public.admin_followup_tandai(uuid, text, text, boolean, text, text) from public, anon;
grant execute on function public.admin_followup_tandai(uuid, text, text, boolean, text, text) to authenticated;

commit;
notify pgrst, 'reload schema';
