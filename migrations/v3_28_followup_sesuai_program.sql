-- v3.28 FOLLOW UP WA: PENAWARAN SESUAI PROGRAM PESERTA
-- Aman dijalankan ulang. Tidak mengubah akses, skor, ranking, data peserta, atau pesan yang pernah diubah admin.
-- Butuh v3_14 dan v3_26.
--   1. admin_followup ikut memberi tahu program yang pernah diikuti (SKD / SKB), minat di profil, dan Try Out terakhir tiap peserta.
--   2. Satu pesan baru "Penawaran sesuai program": paket, harga, dan tautannya mengikuti program peserta.
--   3. Teks semua pesan bawaan ditulis ulang.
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

-- Teks semua pesan bawaan ditulis ulang. Pesan yang pernah diubah admin (kolom oleh terisi) tidak disentuh.
do $tpl$
declare r record;
begin
  for r in select * from (values
    ('Sambutan pendaftar baru', E'Halo kak {panggilan}, saya admin CPNS Berhasil 👋\n\nTerima kasih sudah mendaftar. Supaya tahu persiapan kakak sudah sampai mana, mulai dari Try Out gratis dulu. Nilainya langsung keluar setelah selesai.\n\nMulai di sini:\n{link}\n\nInfo jadwal dan diskusi ada di grup:\n{grup}\n\nKakak sedang menyiapkan SKD, SKB Hukum, atau keduanya? Balas saja, nanti saya bantu pilihkan latihan pertamanya 😊', 'dashboard', 1),
    ('Ajak ikut tryout', E'Halo kak {panggilan} 👋\n\n*{tryout}* sudah bisa dikerjakan. Dari hasilnya, kakak bisa melihat bagian mana yang sudah kuat dan mana yang masih perlu dilatih.\n\nKerjakan di sini:\n{link}\n\nKalau ada kendala saat masuk, balas pesan ini ya kak 🙏', 'tryout', 2),
    ('Pengingat tryout belum selesai', E'Halo kak {panggilan} 👋\n\n*{tryout}* kakak belum selesai. Jawaban yang sudah diisi tetap tersimpan, jadi selama waktunya masih ada, kakak tinggal melanjutkan:\n{link}\n\nBerhenti karena ada kendala? Ceritakan saja, nanti saya bantu cek 😊', 'peserta', 3),
    ('Setelah selesai tryout', E'Halo kak {panggilan}, terima kasih sudah menyelesaikan *{tryout}* 🎉\n\nSkor kakak: *{skor}*\n\nSebelum lanjut ke Try Out berikutnya, baca dulu pembahasan soal yang salah. Dari situ biasanya kelihatan materi mana yang perlu diulang:\n{link}\n\nInfo Try Out berikutnya ada di grup:\n{grup}\n\nMenurut kakak, bagian mana yang paling sulit? 😊', 'peserta', 4),
    ('Pengingat belajar (Full Akses)', E'Halo kak {panggilan}, bagaimana persiapannya? 😊\n\nSudah {hari} hari kakak belum latihan di CPNS Berhasil. Kalau kemarin sedang sibuk, tidak apa-apa. Mulai lagi dari yang ringan: satu Mini Try Out atau satu materi hari ini.\n\n{link}\n\nFull Akses kakak masih aktif. Kalau ada materi yang terasa sulit, balas pesan ini ya. Semangat, kak 💪', 'dashboard', 10),
    ('Penawaran sesuai program', E'Halo kak {panggilan} 👋\n\n{kabar}\n\nUntuk latihan {program} yang lebih lengkap, ada *{penawaran}*. Semua Try Out, Mini Try Out, materi, dan pembahasannya bisa kakak pakai selama {masa} bulan.\n\nHarganya {harga}\n{hemat}\n{batas}\n\nIsi paketnya bisa dilihat dulu di sini:\n{link}\n\nMau saya bantu aktifkan, kak? Kalau masih ragu, tanya dulu juga boleh 😊\n\n_Kalau tidak ingin menerima info promo, balas STOP._', 'paket_sesuai', 19),
    ('Promo Full Akses SKD', E'Halo kak {panggilan} 👋\n\nDi SKD, nilai TWK, TIU, dan TKP masing-masing punya ambang batas. Jadi ketiganya perlu dilatih, bukan hanya yang kakak kuasai.\n\nDengan *Full Akses SKD*, semua Try Out, Mini Try Out, materi, dan pembahasan SKD bisa kakak pakai selama {masa} bulan.\n\nHarganya {harga_skd}\n{batas_skd}\n\nIsi paketnya bisa dilihat dulu di sini:\n{link}\n\nMau saya bantu aktifkan, kak? Kalau masih ragu, tanya dulu juga boleh 😊\n\n_Kalau tidak ingin menerima info promo, balas STOP._', 'paket_skd', 20),
    ('Promo Full Akses SKB', E'Halo kak {panggilan} 👋\n\nMateri SKB Hukum luas, jadi lebih mudah kalau dicicil per topik. Dari situ kakak tahu topik mana yang perlu dibaca ulang.\n\nDengan *Full Akses SKB Hukum*, semua Try Out, Mini Try Out, materi, dan pembahasan SKB Hukum bisa kakak pakai selama {masa} bulan.\n\nHarganya {harga_skb}\n{batas_skb}\n\nIsi paketnya bisa dilihat dulu di sini:\n{link}\n\nMau saya bantu aktifkan, kak? Kalau masih ragu, tanya dulu juga boleh 😊\n\n_Kalau tidak ingin menerima info promo, balas STOP._', 'paket_skb', 21),
    ('Promo Full Akses SKD + SKB', E'Halo kak {panggilan} 👋\n\nKalau kakak menyiapkan SKD dan SKB Hukum sekaligus, tidak perlu beli dua paket terpisah.\n\nDengan *Full Akses SKD + SKB Hukum*, semua Try Out, Mini Try Out, materi, dan pembahasan keduanya bisa kakak pakai selama {masa} bulan.\n\nHarganya {harga_kombo}\n{hemat_kombo}\n{batas_kombo}\n\nIsi paketnya bisa dilihat dulu di sini:\n{link}\n\nMau saya bantu aktifkan, kak? Kalau masih ragu, tanya dulu juga boleh 😊\n\n_Kalau tidak ingin menerima info promo, balas STOP._', 'paket_kombo', 22)
  ) v(nama, isi, link_tipe, urutan) loop
    update public.followup_template set isi = r.isi, diubah = now()
     where nama in (r.nama, r.nama || ' (ringkas)') and oleh is null and isi is distinct from r.isi;
    if r.nama = 'Penawaran sesuai program' and not exists (select 1 from public.followup_template where nama = r.nama) then
      insert into public.followup_template (nama, isi, link_tipe, urutan) values (r.nama, r.isi, r.link_tipe, r.urutan);
    end if;
  end loop;
end $tpl$;

commit;
notify pgrst, 'reload schema';

-- Hasil: pesan mana yang memakai teks baru
select nama as pesan, case when oleh is null then 'teks baru' else 'pernah diubah admin, dibiarkan' end as keterangan
from public.followup_template order by urutan, nama;
