-- ============================================================
--  CPNS BERHASIL — Migrasi v3.24: iklan ke Paket & Pembelian,
--  daftar pengerjaan hari ini, dan pengingat belajar.
--
--  1. Kartu "Rekomendasi Latihan" (Admin → Tampilan Dashboard)
--     boleh diarahkan ke halaman Paket & Pembelian (semua paket
--     atau satu produk), dan boleh ditampilkan juga di beranda.
--  2. admin_pengerjaan_hari_ini(): daftar sesi Try Out yang dimulai
--     atau selesai hari ini (WIB) dan yang masih berjalan.
--  3. admin_pengingat(hari): pemilik Full Akses aktif yang tidak
--     mengerjakan Try Out / membaca materi selama >= N hari.
--     aktivitas_saya(): hari tidak aktif untuk peserta itu sendiri
--     (pengingat di dashboard).
--
--  HANYA MEMBACA data peserta. Tidak mengubah skor, ranking, akses,
--  atau data peserta. Kolom kartu lama tetap berlaku.
--  Jalankan SETELAH v3_12 dan v3_14. Aman dijalankan ulang.
--
--  Rollback: drop function public._cek_kartu_v2(text,text,jsonb,boolean),
--  public.iklan_beranda(), public.admin_pengerjaan_hari_ini(),
--  public.admin_pengingat(int), public.aktivitas_saya();
--  lalu jalankan ulang v3_12_kartu_dashboard.sql.
-- ============================================================
begin;

-- ---------- 1. kartu: tujuan Paket & Pembelian + tampil di beranda ----------
create or replace function public._cek_kartu_v2(p_program text, p_slot text, c jsonb, p_ketat boolean)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_paket text := nullif(upper(trim(coalesce(c->>'tujuan_paket', ''))), '');
  v_beranda boolean := coalesce((c->>'beranda')::boolean, false);
  v jsonb; v_selesai timestamptz;
begin
  if v_paket is null then
    v := public._cek_kartu(p_program, p_slot, c, p_ketat);
  else
    if p_slot <> 'latihan' then raise exception 'TUJUAN_TIDAK_TERSEDIA'; end if;
    if v_paket not in ('SEMUA', 'FULL_SKD', 'FULL_SKB', 'FULL_KOMBO', 'PER_TO') then raise exception 'TUJUAN_TIDAK_TERSEDIA'; end if;
    -- pemeriksaan isi & gambar memakai fungsi lama tanpa paket tujuan
    v := public._cek_kartu(p_program, p_slot, c - 'tujuan', false);
    if p_ketat and v->>'mode' = 'manual' then
      v_selesai := nullif(v->>'selesai', '')::timestamptz;
      if v_selesai is not null and v_selesai <= now() then raise exception 'JADWAL_SUDAH_LEWAT'; end if;
      if v->>'judul' is null then raise exception 'JUDUL_IKLAN_WAJIB'; end if;
    end if;
    v := v || jsonb_build_object('tujuan', null, 'tujuan_paket', v_paket);
  end if;
  return v || jsonb_build_object('beranda', v_beranda and p_slot = 'latihan');
end $$;

create or replace function public.admin_simpan_kartu(p_program text, p_slot text, p_draf jsonb)
returns json language plpgsql security definer set search_path = public as $$
declare v jsonb; r public.dashboard_kartu; em text;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  v := public._cek_kartu_v2(upper(p_program), p_slot, coalesce(p_draf, '{}'::jsonb), false);
  select email into em from public.profiles where id = auth.uid();
  insert into public.dashboard_kartu (program, slot, draf, draf_at, draf_oleh)
  values (upper(p_program), p_slot, v, now(), em)
  on conflict (program, slot) do update set draf = excluded.draf, draf_at = excluded.draf_at, draf_oleh = excluded.draf_oleh
  returning * into r;
  perform public._catat_kartu('simpan_draf_kartu', r.program, r.slot, v);
  return row_to_json(r);
end $$;

create or replace function public.admin_terbitkan_kartu(p_program text, p_slot text)
returns json language plpgsql security definer set search_path = public as $$
declare r public.dashboard_kartu; v jsonb; em text;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  select * into r from public.dashboard_kartu where program = upper(p_program) and slot = p_slot for update;
  if not found or r.draf is null then raise exception 'DRAF_BELUM_ADA'; end if;
  v := public._cek_kartu_v2(r.program, r.slot, r.draf, true);
  select email into em from public.profiles where id = auth.uid();
  update public.dashboard_kartu set terbit = v, aktif = true, terbit_at = now(), terbit_oleh = em
   where program = r.program and slot = r.slot returning * into r;
  perform public._catat_kartu('terbitkan_kartu', r.program, r.slot, v);
  return row_to_json(r);
end $$;

-- kartu yang sedang tayang & tujuannya masih ada
create or replace function public._kartu_tayang(k public.dashboard_kartu)
returns boolean language sql stable security definer set search_path = public as $$
  select k.aktif and k.terbit->>'mode' = 'manual'
    and (k.terbit->>'mulai' is null or (k.terbit->>'mulai')::timestamptz <= now())
    and (k.terbit->>'selesai' is null or (k.terbit->>'selesai')::timestamptz > now())
    and case
      when k.slot = 'belajar' then exists (select 1 from public.learning_materials m join public.categories c on c.id = m.category_id
                                   where m.id = (k.terbit->>'tujuan')::uuid and m.status = 'published' and c.program = k.program)
      when k.terbit->>'tujuan_paket' is not null then true
      else exists (select 1 from public.tryouts t where t.id = (k.terbit->>'tujuan')::uuid and t.aktif and t.program = k.program)
    end
$$;

create or replace function public.kartu_dashboard(p_program text)
returns json language sql stable security definer set search_path = public as $$
  select coalesce(json_agg(json_build_object('slot', k.slot) :: jsonb || k.terbit), '[]'::json)
  from public.dashboard_kartu k
  where auth.uid() is not null and k.program = upper(p_program) and public._kartu_tayang(k)
$$;

-- beranda (boleh tanpa login): hanya isi kartu yang ditandai "tampil di beranda"
create or replace function public.iklan_beranda()
returns json language sql stable security definer set search_path = public as $$
  select coalesce(json_agg(json_build_object(
      'program', k.program, 'label', k.terbit->>'label', 'judul', coalesce(k.terbit->>'judul', t.judul),
      'deskripsi', k.terbit->>'deskripsi', 'tombol', k.terbit->>'tombol', 'gambar', k.terbit->'gambar',
      'tujuan_paket', k.terbit->>'tujuan_paket', 'tujuan', k.terbit->>'tujuan', 'tipe', t.tipe) order by k.program), '[]'::json)
  from public.dashboard_kartu k
  left join public.tryouts t on t.id = nullif(k.terbit->>'tujuan', '')::uuid
  where k.slot = 'latihan' and coalesce((k.terbit->>'beranda')::boolean, false) and public._kartu_tayang(k)
$$;

-- ---------- 2. admin: pengerjaan hari ini ----------
create or replace function public.admin_pengerjaan_hari_ini()
returns json language plpgsql stable security definer set search_path = public as $$
declare hari timestamptz := date_trunc('day', now() at time zone 'Asia/Jakarta') at time zone 'Asia/Jakarta';
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return coalesce((select json_agg(row_to_json(x) order by x.urut, x.waktu desc) from (
    select a.id as attempt_id, a.user_id, coalesce(nullif(trim(p.nama), ''), p.email) as nama, p.email,
           a.tryout_id, t.judul, t.program, t.tipe, a.mulai, a.selesai, a.batas,
           case when a.status = 'selesai' then 'selesai'
                when a.batas > now() then 'berjalan' else 'waktu_habis' end as sesi,
           case when a.status = 'selesai' then a.total end as total,
           case when a.status = 'selesai' then a.lulus end as lulus,
           case when a.status = 'selesai' then a.skor_rinci end as skor_rinci,
           (select count(*) from jsonb_object_keys(coalesce(a.jawaban, '{}'::jsonb))) as dijawab,
           (select count(*) from public.questions q where q.tryout_id = a.tryout_id) as jumlah_soal,
           a.jumlah_pindah_tab,
           case when a.status = 'berjalan' and a.batas > now() then 0 when a.status = 'selesai' then 2 else 1 end as urut,
           coalesce(a.selesai, a.mulai) as waktu
    from public.attempts a
    join public.profiles p on p.id = a.user_id
    join public.tryouts t on t.id = a.tryout_id
    where a.status <> 'diarsipkan'
      and (a.mulai >= hari or a.selesai >= hari or (a.status = 'berjalan' and a.batas > now()))) x), '[]'::json);
end $$;

-- ---------- 3. pengingat belajar ----------
-- aktivitas terakhir: mulai/selesai Try Out, materi ditandai selesai, materi/pembahasan dibuka (Live Activity)
create or replace function public._aktivitas_terakhir(p_user uuid)
returns table (waktu timestamptz, jenis text) language sql stable security definer set search_path = public as $$
  select w, j from (
    select max(greatest(a.mulai, coalesce(a.selesai, a.mulai))) as w, 'tryout'::text as j from public.attempts a where a.user_id = p_user and a.status <> 'diarsipkan'
    union all select max(m.selesai_at), 'materi' from public.material_progress m where m.user_id = p_user
    union all select max(l.waktu), l.jenis from public.live_jejak l where l.user_id = p_user group by l.jenis
  ) s where w is not null order by w desc limit 1
$$;

create or replace function public.admin_pengingat(p_hari int default 5)
returns json language plpgsql stable security definer set search_path = public as $$
declare n int := greatest(1, least(coalesce(p_hari, 5), 90));
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return coalesce((select json_agg(row_to_json(x) order by x.hari_tidak_aktif desc nulls first) from (
    select p.id, coalesce(nullif(trim(p.nama), ''), p.email) as nama, p.email, p.no_wa, p.wa_info,
           fa.program, fa.berakhir, fa.mulai as akses_mulai,
           act.waktu as terakhir_aktif, act.jenis as aktivitas_terakhir,
           floor(extract(epoch from now() - coalesce(act.waktu, fa.mulai)) / 86400)::int as hari_tidak_aktif,
           (select count(*) from public.attempts a where a.user_id = p.id and a.status = 'selesai') as to_selesai,
           (select count(*) from public.material_progress m where m.user_id = p.id) as materi_selesai,
           f.terakhir as diingatkan_terakhir, coalesce(f.status, 'baru') as fu_status
    from public.profiles p
    join lateral (
      select string_agg(distinct e.program, ' + ' order by e.program) as program, min(e.mulai) as mulai,
             case when bool_or(e.berakhir is null) then null else max(e.berakhir) end as berakhir
      from public.entitlements e
      where e.user_id = p.id and e.program is not null and e.status = 'aktif' and (e.berakhir is null or e.berakhir > now())
    ) fa on fa.program is not null
    left join lateral (select * from public._aktivitas_terakhir(p.id)) act on true
    left join public.followup_wa f on f.user_id = p.id
    where not p.is_admin
      and coalesce(act.waktu, fa.mulai) <= now() - make_interval(days => n)) x), '[]'::json);
end $$;

create or replace function public.aktivitas_saya()
returns json language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid(); v_full boolean; act record; v_mulai timestamptz;
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  select count(*) > 0, min(e.mulai) into v_full, v_mulai from public.entitlements e
   where e.user_id = uid and e.program is not null and e.status = 'aktif' and (e.berakhir is null or e.berakhir > now());
  select * into act from public._aktivitas_terakhir(uid);
  return json_build_object('full_akses', coalesce(v_full, false), 'terakhir', act.waktu, 'jenis', act.jenis,
    'hari', floor(extract(epoch from now() - coalesce(act.waktu, v_mulai, now())) / 86400)::int);
end $$;

revoke execute on function public._cek_kartu_v2(text, text, jsonb, boolean), public._kartu_tayang(public.dashboard_kartu),
  public._aktivitas_terakhir(uuid) from public, anon, authenticated;
revoke execute on function public.admin_pengerjaan_hari_ini(), public.admin_pengingat(int), public.aktivitas_saya() from public, anon;
grant execute on function public.admin_pengerjaan_hari_ini(), public.admin_pengingat(int), public.aktivitas_saya() to authenticated;
grant execute on function public.iklan_beranda() to anon, authenticated;

-- template pesan pengingat untuk Follow Up WA (sekali saja)
insert into public.followup_template (nama, isi, link_tipe, urutan)
select 'Pengingat belajar (Full Akses)',
       E'Halo kak {panggilan} 👋\n\nSudah beberapa hari kamu belum latihan di *CPNS Berhasil*. Paket Full Akses-mu masih aktif, sayang kalau tidak dipakai.\n\nCoba 1 Mini Try Out (±25 menit) atau baca 1 materi hari ini: {link}\n\nSemangat, konsisten sedikit tiap hari lebih baik! 💪',
       'dashboard', 10
where not exists (select 1 from public.followup_template where nama = 'Pengingat belajar (Full Akses)');

commit;
notify pgrst, 'reload schema';
