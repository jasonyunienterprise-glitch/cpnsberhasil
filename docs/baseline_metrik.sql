-- BASELINE METRIK (hanya membaca, tidak mengubah data). Jalankan di Supabase → SQL Editor.
-- Admin tidak dihitung. Hasil berupa angka gabungan, tanpa nama atau email peserta.
-- "Kembali 7 hari" = memulai Try Out pada hari lain dalam 7 hari setelah daftar (kunjungan tanpa mengerjakan tidak terhitung).
-- "Berbayar" = akses dari pembelian atau dibuka admin. Bila admin juga memberi akses gratis, angkanya lebih tinggi dari penjualan.
with p as (
  select id, created_at from public.profiles
  where not coalesce(is_admin, false) and id not in (select user_id from public.user_roles where role = 'admin')
), a as (
  select x.* from public.attempts x join p on p.id = x.user_id
), hitung as (
  select
    (select count(*) from p) as pendaftar,
    (select count(distinct user_id) from a) as mulai_to,
    (select count(*) from a where status in ('selesai', 'diarsipkan') or batas < now()) as sesi_berakhir,
    (select count(*) from a where selesai is not null and selesai < batas) as sesi_dikirim,
    (select count(*) from p where created_at < now() - interval '7 days') as daftar_lebih_7_hari,
    (select count(*) from p where created_at < now() - interval '7 days' and exists (
       select 1 from a where a.user_id = p.id and a.mulai < p.created_at + interval '7 days'
         and (a.mulai at time zone 'Asia/Jakarta')::date > (p.created_at at time zone 'Asia/Jakarta')::date)) as kembali_7_hari,
    (select count(distinct e.user_id) from public.entitlements e join p on p.id = e.user_id
       where e.sumber in ('pembelian', 'admin')) as berbayar
)
select 1 as no, 'Pendaftar yang memulai Try Out pertama' as metrik, mulai_to as jumlah, pendaftar as dari,
       round(100.0 * mulai_to / nullif(pendaftar, 0), 1) as persen from hitung
union all select 2, 'Sesi yang dikirim sebelum waktu habis', sesi_dikirim, sesi_berakhir,
       round(100.0 * sesi_dikirim / nullif(sesi_berakhir, 0), 1) from hitung
union all select 3, 'Kembali dalam 7 hari', kembali_7_hari, daftar_lebih_7_hari,
       round(100.0 * kembali_7_hari / nullif(daftar_lebih_7_hari, 0), 1) from hitung
union all select 4, 'Pendaftar yang menjadi berbayar', berbayar, pendaftar,
       round(100.0 * berbayar / nullif(pendaftar, 0), 1) from hitung
order by no;
