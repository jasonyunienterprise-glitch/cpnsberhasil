-- v3.40: teks baru kartu Full Akses SKD dan Full Akses SKB Hukum.
-- Hanya deskripsi dan fasilitas. Nama, label, harga, akses, dan draf admin tidak berubah.
-- Aman dijalankan ulang. Versi lama tetap ada di Admin > Harga Paket > riwayat dan bisa dipulihkan.
begin;
do $$
declare r record; v jsonb;
begin
  for r in select * from (values
    ('FULL_SKD', 'Simulasi 110 soal dalam 100 menit, lengkap dengan skor TWK, TIU, dan TKP. Untuk kamu yang baru mulai maupun yang ingin mencoba lagi.',
      array['Simulasi penuh: 15+ Try Out Lengkap, termasuk batch baru', 'Latihan singkat: 20+ Mini Try Out untuk memperbaiki satu bagian', 'Skor per kategori: tahu materi mana yang perlu diulang lebih dulu', 'Pembahasan soal dan bank materi untuk memahami yang masih keliru', 'Peringkat: lihat posisimu di antara peserta paket']),
    ('FULL_SKB', 'Dari pidana dan perdata sampai peradilan agama. Pilih rumpun yang kamu butuhkan, kerjakan latihannya, lalu pelajari pembahasannya.',
      array['Simulasi penuh: 10 Try Out Lengkap, 100 soal dalam 90 menit, termasuk batch baru', 'Latihan per rumpun: 60+ Mini Try Out, dari KUHP Nasional sampai hukum acara', 'Pembahasan soal, banyak yang disertai dasar hukumnya', 'Bank materi per rumpun, mudah dicari saat kamu mengulang', 'Peringkat: lihat posisimu di antara peserta paket'])
  ) x(kode, deskripsi, fas) loop
    select public._cek_konten(k.terbit || jsonb_build_object('deskripsi', r.deskripsi, 'fasilitas', to_jsonb(r.fas)), true) into v
      from public.konten_paket k where k.kode = r.kode and k.terbit is not null for update;
    if v is null then continue; end if;   -- belum pernah diterbitkan: situs memakai teks bawaan yang sudah baru
    -- simpan versi sekarang dulu bila belum ada di riwayat
    insert into public.konten_paket_revisi (kode, isi, oleh_email)
      select k.kode, k.terbit, 'sebelum v3_40' from public.konten_paket k
      where k.kode = r.kode and k.terbit is distinct from v
        and not exists (select 1 from public.konten_paket_revisi q where q.kode = k.kode and q.isi = k.terbit);
    update public.konten_paket set terbit = v, versi = versi + 1, terbit_at = now() where kode = r.kode and terbit is distinct from v;
    if found then
      insert into public.konten_paket_revisi (kode, isi, oleh_email) values (r.kode, v, 'v3_40');
      perform public._catat_konten('terbitkan_konten', r.kode, jsonb_build_object('sumber', 'v3_40'));
    end if;
  end loop;
end $$;
commit;
select kode, terbit->>'nama' as nama, terbit->>'deskripsi' as deskripsi, jsonb_array_length(terbit->'fasilitas') as fasilitas from public.konten_paket where kode in ('FULL_SKD', 'FULL_SKB') order by kode desc;
