-- v3.42 FOLLOW UP WA: AJAK REVIEW, VOUCHER REVIEW, DAN KONFIRMASI PEMBAYARAN
-- Aman dijalankan ulang. Butuh v3_28, v3_38, dan v3_41.
-- Tidak mengubah akses, skor, harga, voucher, pesanan, data peserta, atau pesan yang sudah ada.
--   1. admin_followup ikut memberi tahu: Try Out yang bisa direview, voucher review, dan pesanan yang menunggu pembayaran.
--   2. admin_pesanan_potongan ikut memberi tahu total bila dipesan ulang dengan voucher terbaru.
--   3. Tiga pesan baru di menu Follow Up WA. Bila nama pesannya sudah ada, isinya dibiarkan.
-- Rollback: jalankan ulang admin_followup dari v3_28 dan admin_pesanan_potongan dari v3_31; hapus tiga pesannya lewat menu Follow Up WA.
begin;

-- Total bila pesanan ini dipesan ulang sekarang. Kosong bila tidak menjadi lebih murah.
create or replace function public._total_pesan_ulang(p_id uuid) returns int language sql stable security definer set search_path = public as $$
  select t from (select public._harga_berlaku(h) - least(po.nominal, public._harga_berlaku(h)) as t, o.total
    from public.pesanan_potongan o join public.harga_paket h on h.kode = o.produk and h.aktif join public.potongan_ulasan po on po.user_id = o.user_id
    where o.id = p_id and o.status = 'menunggu' and po.dipakai_at is null and po.berakhir > now() and po.nominal > o.potongan) x where t < total
$$;
revoke all on function public._total_pesan_ulang(uuid) from public, anon, authenticated;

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
      select distinct on (a3.user_id) a3.user_id, a3.id, t.judul, a3.status = 'selesai' as selesai, case when a3.status = 'selesai' then a3.total end as skor
      from public.attempts a3 join public.tryouts t on t.id = a3.tryout_id
      where a3.status <> 'diarsipkan' order by a3.user_id, a3.mulai desc
    ), ulas as (   -- Try Out terakhir yang selesai dan belum direview
      select distinct on (a4.user_id) a4.user_id, a4.id, t.judul
      from public.attempts a4 join public.tryouts t on t.id = a4.tryout_id
      where a4.status = 'selesai' and a4.selesai is not null and coalesce(a4.jawaban, '{}') <> '{}'::jsonb
        and not exists (select 1 from public.ulasan u where u.attempt_id = a4.id)
      order by a4.user_id, a4.selesai desc
    )
    select p.id, p.nama, p.email, p.no_wa, p.provinsi, p.instansi, p.program_minat, p.created_at,
           coalesce(i.jumlah, 0) as jumlah_to, coalesce(i.selesai, 0) as selesai_to,
           coalesce(i.skd, false) as ikut_skd, coalesce(i.skb, false) as ikut_skb,
           k.id as akhir_attempt, k.judul as akhir_judul, k.selesai as akhir_selesai, k.skor as akhir_skor,
           ul.id as ulas_attempt, ul.judul as ulas_judul, exists (select 1 from public.ulasan u where u.user_id = p.id) as sudah_ulas,
           public._nominal_potongan_review() as hadiah,
           case when now() < public._periode_potongan_review() then public._periode_potongan_review() end as hadiah_sampai,
           po.nominal as pot_nominal, po.berakhir as pot_berakhir, po.dipakai_at as pot_dipakai,
           pp.kode as pesan_kode, pp.produk as pesan_produk, pp.nama_paket as pesan_paket, pp.harga as pesan_harga, pp.potongan as pesan_potongan, pp.total as pesan_total,
           pp.created_at as pesan_pada, public._total_pesan_ulang(pp.id) as pesan_total_kini,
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
    left join ulas ul on ul.user_id = p.id
    left join public.potongan_ulasan po on po.user_id = p.id
    left join public.pesanan_potongan pp on pp.user_id = p.id and pp.status = 'menunggu'
    left join public.attempts a on a.user_id = p.id and a.tryout_id = p_tryout and a.status <> 'diarsipkan'
    left join public.followup_wa f on f.user_id = p.id
    where not p.is_admin
      and not exists (select 1 from public.user_roles ur where ur.user_id = p.id and ur.role = 'admin')) x), '[]'::json);
end $$;
revoke all on function public.admin_followup(uuid) from public, anon;
grant execute on function public.admin_followup(uuid) to authenticated;

create or replace function public.admin_pesanan_potongan(p_cari text default null)
returns json language plpgsql stable security definer set search_path = public as $$
declare q text := lower(trim(coalesce(p_cari, '')));
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return coalesce((select json_agg(x order by x.urut, x.created_at desc) from (
    select o.id, o.user_id, o.produk, po.nominal as voucher_kini, public._total_pesan_ulang(o.id) as total_kini, o.kode, o.nama_paket, o.harga, o.potongan, o.total, o.status, o.created_at, o.diproses_at, p.nama, p.email, p.no_wa, case when o.status = 'menunggu' then 0 else 1 end as urut
    from public.pesanan_potongan o join public.profiles p on p.id = o.user_id left join public.potongan_ulasan po on po.user_id = o.user_id
    where case when q = '' then o.status <> 'batal' else position(q in lower(concat_ws(' ', o.kode, p.nama, p.email, p.no_wa))) > 0 end
    order by urut, o.created_at desc limit 100) x), '[]'::json);
end $$;
revoke all on function public.admin_pesanan_potongan(text) from public, anon;
grant execute on function public.admin_pesanan_potongan(text) to authenticated;

insert into public.followup_template (nama, isi, link_tipe, urutan)
select v.nama, v.isi, v.link_tipe, v.urutan from (values
  ('Ajak review (dapat voucher)', E'Halo kak {panggilan} 👋\n\nTerima kasih sudah menyelesaikan *{tryout_review}*.\n\nBoleh minta waktu kurang dari 1 menit untuk menilainya? Tulis saja apa adanya, supaya kami tahu bagian mana yang perlu diperbaiki.\n\nSetelah review terkirim, kakak langsung mendapat voucher potongan *{hadiah_review}* untuk Full Akses, apa pun penilaiannya.\n{batas_review}\n\nIsi review di sini:\n{link}\n\nVouchernya berlaku 7 hari dan masuk otomatis ke akun kakak 😊\n\n_Kalau tidak ingin menerima info promo, balas STOP._', 'review', 5),
  ('Voucher review siap dipakai', E'Halo kak {panggilan} 👋\n\nTerima kasih sudah memberi review. Voucher potongan *{voucher}* sudah ada di akun kakak dan bisa dipakai untuk *{penawaran}*.\n\nHarga paket: {harga}\nVoucher review: -{voucher}\nTotal: *{harga_voucher}*\n\nVoucher berlaku sampai {voucher_sampai}.\n\nPotongannya terpasang sendiri saat kakak memesan dengan akun yang sama:\n{link}\n\nMau saya bantu, kak? Kalau masih ragu, tanya dulu juga boleh 😊\n\n_Kalau tidak ingin menerima info promo, balas STOP._', 'paket_sesuai', 6),
  ('Konfirmasi pembayaran', E'Halo kak {panggilan} 👋\n\nPesanan kakak sudah kami catat:\n\nKode: *{kode_pesanan}*\nPaket: *{paket_pesanan}*\nHarga: {harga_pesanan}\nVoucher review: -{potongan_pesanan}\nTotal: *{total_pesanan}*\n\n{info_voucher}\n\nApakah kakak sudah transfer?\nKalau sudah, kirim bukti transfernya di sini ya, nanti aksesnya kami buka.\nKalau belum, balas saja. Saya kirimkan cara pembayarannya 😊', 'paket_sesuai', 7)
) v(nama, isi, link_tipe, urutan)
where not exists (select 1 from public.followup_template t where t.nama = v.nama);

commit;
notify pgrst, 'reload schema';

-- Hasil: tiga pesan baru, dan semua kata {} yang dipakai tiap pesan
select nama as pesan, link_tipe as tujuan_link, case when oleh is null then 'bawaan' else 'pernah diubah admin' end as keterangan,
  (select string_agg(distinct m[1], ', ') from regexp_matches(isi, '\{([^{}]+)\}', 'g') m) as kata_otomatis
from public.followup_template order by urutan, nama;
