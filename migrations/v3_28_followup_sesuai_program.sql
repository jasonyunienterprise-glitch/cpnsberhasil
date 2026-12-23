-- v3.28 FOLLOW UP WA: PENAWARAN SESUAI PROGRAM PESERTA
-- Aman dijalankan ulang. Tidak mengubah akses, skor, ranking, data peserta, atau pesan yang sudah ada.
-- Butuh v3_14 dan v3_26.
--   1. admin_followup ikut memberi tahu program yang pernah diikuti (SKD / SKB), minat di profil, dan Try Out terakhir tiap peserta.
--   2. Satu pesan baru "Penawaran sesuai program": paket, harga, dan tautannya mengikuti program peserta.
-- Rollback: jalankan ulang fungsi admin_followup dari v3_14; hapus pesan barunya lewat menu Follow Up WA.
begin;

create or replace function public.admin_followup(p_tryout uuid default null)
returns json language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if p_tryout is not null then perform public._nilai_kedaluwarsa(p_tryout); end if;
  return coalesce((select json_agg(row_to_json(x) order by x.created_at desc) from (
    with ikut as (
      select a2.user_id, count(*) as jumlah, count(*) filter (where a2.status = 'selesai') as selesai,
             bool_or(t.program = 'SKD') as skd, bool_or(t.program = 'SKB') as skb
      from public.attempts a2 join public.tryouts t on t.id = a2.tryout_id
      where a2.status <> 'diarsipkan' group by a2.user_id
    ), akhir as (
      select distinct on (a3.user_id) a3.user_id, t.judul, a3.status = 'selesai' as selesai, case when a3.status = 'selesai' then a3.total end as skor
      from public.attempts a3 join public.tryouts t on t.id = a3.tryout_id
      where a3.status <> 'diarsipkan' order by a3.user_id, a3.mulai desc
    )
    select p.id, p.nama, p.email, p.no_wa, p.provinsi, p.instansi, p.program_minat, p.created_at,
           coalesce(i.jumlah, 0) as jumlah_to, coalesce(i.selesai, 0) as selesai_to,
           coalesce(i.skd, false) as ikut_skd, coalesce(i.skb, false) as ikut_skb,
           k.judul as akhir_judul, k.selesai as akhir_selesai, k.skor as akhir_skor,
           a.id as attempt_id, a.mulai as to_mulai,
           case when a.status = 'selesai' then coalesce(a.selesai, a.mulai) end as to_selesai,
           case when a.status = 'selesai' then a.total end as to_total,
           case when a.status = 'selesai' then a.lulus end as to_lulus,
           coalesce(f.status, 'baru') as fu_status, f.catatan as fu_catatan, coalesce(f.jumlah, 0) as fu_jumlah,
           f.terakhir as fu_terakhir, f.oleh as fu_oleh,
           (select r.template from public.followup_riwayat r
             where r.user_id = p.id and r.jenis = 'kirim' order by r.waktu desc limit 1) as fu_template
    from public.profiles p
    left join ikut i on i.user_id = p.id
    left join akhir k on k.user_id = p.id
    left join public.attempts a on a.user_id = p.id and a.tryout_id = p_tryout and a.status <> 'diarsipkan'
    left join public.followup_wa f on f.user_id = p.id
    where not p.is_admin
      and not exists (select 1 from public.user_roles ur where ur.user_id = p.id and ur.role = 'admin')) x), '[]'::json);
end $$;
revoke all on function public.admin_followup(uuid) from public, anon;
grant execute on function public.admin_followup(uuid) to authenticated;

insert into public.followup_template (nama, isi, link_tipe, urutan)
select 'Penawaran sesuai program', E'Halo kak {panggilan},\n\n{kabar}\n\nIngin latihan lebih lengkap? *{penawaran}* membuka semua Try Out, Mini Try Out, materi, dan pembahasan {program} selama {masa} bulan.\n\n{harga}\n{hemat}\n{batas}\n\nLihat isi paketnya:\n{link}\n\nBerminat? Balas pesan ini, nanti kami bantu.\n\n_Tidak ingin info promo? Balas STOP._', 'paket_sesuai', 19
where not exists (select 1 from public.followup_template where nama = 'Penawaran sesuai program');

commit;
notify pgrst, 'reload schema';
