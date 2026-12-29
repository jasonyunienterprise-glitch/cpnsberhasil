#!/usr/bin/env bash
# Menguji migrasi di Postgres lokal (BUKAN di Supabase).
# Pakai: PGHOST=... PGPORT=... PGUSER=postgres ./jalankan.sh
set -euo pipefail
cd "$(dirname "$0")"
P="psql -v ON_ERROR_STOP=1 -q"
$P -d postgres -c "drop database if exists uji_cpns" -c "create database uji_cpns"
$P -d uji_cpns -f 00_stub_supabase.sql
$P -d uji_cpns -f ../../database.sql
$P -d uji_cpns -f 01_data_v2.sql
$P -d uji_cpns -f ../v3_fondasi.sql
$P -d uji_cpns -f ../v3_fondasi.sql        # harus aman dijalankan ulang
$P -d uji_cpns -f 02_uji_v3.sql | grep -E '^[0-9]+\.|SEMUA'
$P -d uji_cpns -f ../v3_1_profil.sql
$P -d uji_cpns -f ../v3_1_profil.sql      # harus aman dijalankan ulang
$P -d uji_cpns -f 03_uji_v3_1.sql | grep -E '^[0-9]+\.|SEMUA'
$P -d uji_cpns -f ../v3_2_harga_profil.sql
$P -d uji_cpns -f 04_uji_v3_2.sql | grep -E '^[0-9]+\.|SEMUA'
$P -d uji_cpns -f ../v3_3_import_soal.sql
$P -d uji_cpns -f ../v3_3_import_soal.sql   # harus aman dijalankan ulang
$P -d uji_cpns -f 05_uji_v3_3.sql | grep -E '^[0-9]+\.|SEMUA'
$P -d uji_cpns -f ../v3_4_topik_full_akses.sql
$P -d uji_cpns -f ../v3_4_topik_full_akses.sql   # harus aman dijalankan ulang
$P -d uji_cpns -f 06_uji_v3_4.sql | grep -E '^[0-9]+\.|SEMUA'
$P -d uji_cpns -f ../v3_5_kunci_urutan_opsi.sql
$P -d uji_cpns -f ../v3_5_kunci_urutan_opsi.sql   # harus aman dijalankan ulang
$P -d uji_cpns -f 07_uji_v3_5.sql | grep -E '^[0-9]+\.|SEMUA'
$P -d uji_cpns -f ../v3_6_perbaiki_wa.sql
$P -d uji_cpns -f ../v3_6_perbaiki_wa.sql   # harus aman dijalankan ulang
$P -d uji_cpns -f 08_uji_v3_6.sql | grep -E '^[0-9]+\.|SEMUA'
$P -d uji_cpns -c "create schema if not exists storage; create table if not exists storage.buckets (id text primary key, name text, public boolean not null default false); create table if not exists storage.objects (id uuid primary key default gen_random_uuid(), bucket_id text references storage.buckets(id), name text)"
$P -d uji_cpns -f ../v3_7_cari_gambar.sql
$P -d uji_cpns -f ../v3_7_cari_gambar.sql   # harus aman dijalankan ulang
$P -d uji_cpns -f 09_uji_v3_7.sql | grep -E '^[0-9]+\.|SEMUA'
$P -d uji_cpns -f 10_uji_v3_8.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
$P -d uji_cpns -f ../v3_9_kirim_jawaban_aman.sql
$P -d uji_cpns -f ../v3_9_kirim_jawaban_aman.sql   # harus aman dijalankan ulang
$P -d uji_cpns -f 11_uji_v3_9.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
$P -d uji_cpns -f ../v3_10_laporan_koreksi_soal.sql
$P -d uji_cpns -f ../v3_10_laporan_koreksi_soal.sql   # harus aman dijalankan ulang
$P -d uji_cpns -f 12_uji_v3_10.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
$P -d uji_cpns -f ../v3_11_nilai_ulang.sql
$P -d uji_cpns -f ../v3_11_nilai_ulang.sql   # harus aman dijalankan ulang
$P -d uji_cpns -f 13_uji_v3_11.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
$P -d uji_cpns -c "alter table storage.buckets add column if not exists file_size_limit bigint, add column if not exists allowed_mime_types text[]; alter table storage.objects add column if not exists metadata jsonb, add column if not exists created_at timestamptz default now()"
$P -d uji_cpns -f ../v3_12_kartu_dashboard.sql
$P -d uji_cpns -f ../v3_12_kartu_dashboard.sql   # harus aman dijalankan ulang
$P -d uji_cpns -f 14_uji_v3_12.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
$P -d uji_cpns -f ../v3_14_followup_wa.sql
$P -d uji_cpns -f ../v3_14_followup_wa.sql   # harus aman dijalankan ulang
$P -d uji_cpns -f 15_uji_v3_14.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
$P -d uji_cpns -f ../v3_15_hapus_soal_pengguna.sql
$P -d uji_cpns -f ../v3_15_hapus_soal_pengguna.sql   # harus aman dijalankan ulang
$P -d uji_cpns -f 16_uji_v3_15.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
$P -d uji_cpns -f ../v3_16_hapus_paket.sql
$P -d uji_cpns -f ../v3_16_hapus_paket.sql   # harus aman dijalankan ulang
$P -d uji_cpns -f 17_uji_v3_16.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
$P -d uji_cpns -f ../v3_17_admin_mudah.sql
$P -d uji_cpns -f ../v3_17_admin_mudah.sql   # harus aman dijalankan ulang
$P -d uji_cpns -f 18_uji_v3_17.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
$P -d uji_cpns -f ../v3_18_live_activity.sql
$P -d uji_cpns -f ../v3_18_live_activity.sql   # harus aman dijalankan ulang
$P -d uji_cpns -f 19_uji_v3_18.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
$P -d uji_cpns -f ../v3_19_telegram.sql
$P -d uji_cpns -f ../v3_19_telegram.sql   # harus aman dijalankan ulang
$P -d uji_cpns -f 20_uji_v3_19.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
$P -d uji_cpns -f ../v3_20_cek_gambar.sql
$P -d uji_cpns -f ../v3_20_cek_gambar.sql   # harus aman dijalankan ulang
$P -d uji_cpns -f 21_uji_v3_20.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
$P -d uji_cpns -f ../v3_21_cek_duplikat.sql
$P -d uji_cpns -f ../v3_21_cek_duplikat.sql   # harus aman dijalankan ulang
$P -d uji_cpns -f 22_uji_v3_21.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
$P -d uji_cpns -f ../v3_22_urutan_excel_skb.sql
$P -d uji_cpns -f ../v3_22_urutan_excel_skb.sql   # harus aman dijalankan ulang
$P -d uji_cpns -f 23_uji_v3_22.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
$P -d uji_cpns -f ../v3_23_konten_paket.sql
$P -d uji_cpns -f ../v3_23_konten_paket.sql   # harus aman dijalankan ulang
$P -d uji_cpns -f 24_uji_v3_23.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
$P -d uji_cpns -f ../v3_24_iklan_pengingat.sql
$P -d uji_cpns -f ../v3_24_iklan_pengingat.sql   # harus aman dijalankan ulang
$P -d uji_cpns -f 25_uji_v3_24.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
$P -d uji_cpns -f ../v3_25_telegram_aktivitas.sql
$P -d uji_cpns -f ../v3_25_telegram_aktivitas.sql   # harus aman dijalankan ulang
$P -d uji_cpns -f 26_uji_v3_25.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
$P -d uji_cpns -f 27_siap_v3_26.sql
$P -d uji_cpns -f ../v3_26_pendaftar_template_instruksi.sql
$P -d uji_cpns -f ../v3_26_pendaftar_template_instruksi.sql   # harus aman dijalankan ulang
$P -d uji_cpns -f 27_uji_v3_26.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
$P -d uji_cpns -f ../v3_27_tautan_aktivasi.sql
$P -d uji_cpns -f ../v3_27_tautan_aktivasi.sql   # harus aman dijalankan ulang
$P -d uji_cpns -f 28_uji_v3_27.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
$P -d uji_cpns -f ../v3_28_followup_sesuai_program.sql
$P -d uji_cpns -f ../v3_28_followup_sesuai_program.sql   # harus aman dijalankan ulang
$P -d uji_cpns -f 29_uji_v3_28.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
$P -d uji_cpns -f ../v3_29_bundling_try_out.sql
$P -d uji_cpns -f ../v3_29_bundling_try_out.sql   # harus aman dijalankan ulang
$P -d uji_cpns -f 30_uji_v3_29.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
$P -d uji_cpns -f ../v3_30_keterangan_to.sql > /dev/null
$P -d uji_cpns -f ../v3_30_keterangan_to.sql > /dev/null   # harus aman dijalankan ulang
$P -d uji_cpns -f 31_uji_v3_30.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
$P -d uji_cpns -f ../v3_31_review_peserta.sql > /dev/null
$P -d uji_cpns -f ../v3_31_review_peserta.sql > /dev/null   # harus aman dijalankan ulang
$P -d uji_cpns -f 32_uji_v3_31.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
# 976. Dua kiriman dan dua pembukaan akses pada saat bersamaan: satu review, satu potongan, satu akses
B="set uji.uid = '31000000-0000-0000-0000-000000000004'; begin; select public.kirim_ulasan('31000000-0000-0000-0000-00000000004X', 5,3,3,3, 'Serentak', true); select pg_sleep(0.6); commit;"
for a in 1 1 2 3; do $P -d uji_cpns -c "${B/4X/4$a}" > /dev/null & done; wait
R=$($P -d uji_cpns -tA -c "select (select count(*) from public.ulasan where user_id = '31000000-0000-0000-0000-000000000004') || '/' || (select count(*) from public.potongan_ulasan where user_id = '31000000-0000-0000-0000-000000000004')")
$P -d uji_cpns -c "set uji.uid = '31000000-0000-0000-0000-000000000004'; select public.pesan_dengan_potongan('FULL_SKD')" > /dev/null
for i in 1 2; do $P -d uji_cpns -c "set uji.uid = '00000000-0000-0000-0000-0000000000ad'; begin; select public.admin_proses_pesanan_potongan((select id from public.pesanan_potongan where user_id = '31000000-0000-0000-0000-000000000004'), 'aktifkan'); select pg_sleep(0.6); commit;" > /dev/null 2>&1 & done; wait
R="$R/$($P -d uji_cpns -tA -c "select count(*) from public.entitlements where user_id = '31000000-0000-0000-0000-000000000004'")"
[ "$R" = "3/1/1" ] && echo '976. SEMUA kiriman bersamaan aman' || { echo "GAGAL 976: $R"; exit 1; }
# v3.32 tidak boleh mengubah satu pun baris tabel lama
SIDIK="select md5(string_agg(x, '|' order by x)) from (select t::text x from public.tryouts t union all select q::text from public.questions q union all select m::text from public.learning_materials m union all select c::text from public.categories c union all select e::text from public.entitlements e union all select a::text from public.attempts a) z"
S0=$($P -d uji_cpns -tA -c "$SIDIK")
$P -d uji_cpns -f ../v3_32_rumpun_skb.sql > /dev/null
$P -d uji_cpns -f ../v3_32_batal.sql > /dev/null
$P -d uji_cpns -f ../v3_32_rumpun_skb.sql > /dev/null
$P -d uji_cpns -f ../v3_32_rumpun_skb.sql > /dev/null   # harus aman dijalankan ulang
[ "$S0" = "$($P -d uji_cpns -tA -c "$SIDIK")" ] && echo '980. SEMUA tabel lama tidak berubah oleh v3.32' || { echo 'GAGAL 980'; exit 1; }
$P -d uji_cpns -f 33_uji_v3_32.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
# v3.33 tidak boleh mengubah tabel lama
S1=$($P -d uji_cpns -tA -c "$SIDIK")
$P -d uji_cpns -f ../v3_33_psikotes.sql > /dev/null
$P -d uji_cpns -f ../v3_33_batal.sql > /dev/null
$P -d uji_cpns -f ../v3_33_psikotes.sql > /dev/null
$P -d uji_cpns -f ../v3_33_psikotes.sql > /dev/null   # harus aman dijalankan ulang
[ "$S1" = "$($P -d uji_cpns -tA -c "$SIDIK")" ] && echo '990. SEMUA tabel lama tidak berubah oleh v3.33' || { echo 'GAGAL 990'; exit 1; }
$P -d uji_cpns -f 34_uji_v3_33.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
# v3.36 tidak boleh mengubah tabel lama maupun isi hasil psikotes yang sudah ada
HASIL="select md5(coalesce(string_agg(to_jsonb(h)::text, '|' order by h.id), '')) from (select id, user_id, tes_id, mode, angka, mulai, batas, selesai, jawaban, hasil from public.psikotes_hasil) h"
S2=$($P -d uji_cpns -tA -c "$SIDIK")/$($P -d uji_cpns -tA -c "$HASIL")
$P -d uji_cpns -f ../v3_36_psikotes_laporan.sql > /dev/null
$P -d uji_cpns -f ../v3_36_batal.sql > /dev/null
$P -d uji_cpns -f ../v3_36_psikotes_laporan.sql > /dev/null
$P -d uji_cpns -f ../v3_36_psikotes_laporan.sql > /dev/null   # harus aman dijalankan ulang
$P -d uji_cpns -f ../v3_36_isi_tujuan.sql > /dev/null
$P -d uji_cpns -f ../v3_36_isi_tujuan.sql > /dev/null
[ "$S2" = "$($P -d uji_cpns -tA -c "$SIDIK")/$($P -d uji_cpns -tA -c "$HASIL")" ] && echo '1000. SEMUA tabel dan hasil lama tidak berubah oleh v3.36' || { echo 'GAGAL 1000'; exit 1; }
$P -d uji_cpns -f 35_uji_v3_36.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
# v3.38 tidak boleh mengubah tabel lama, hasil psikotes, maupun harga paket lama
HARGA="select md5(string_agg(h::text, '|' order by kode)) from public.harga_paket h where kode not in ('FULL_PSI', 'FULL_SKBPSI')"
S3=$($P -d uji_cpns -tA -c "$SIDIK")/$($P -d uji_cpns -tA -c "$HASIL")/$($P -d uji_cpns -tA -c "$HARGA")
$P -d uji_cpns -f ../v3_38_program_psikotes.sql > /dev/null
$P -d uji_cpns -f ../v3_38_batal.sql > /dev/null
$P -d uji_cpns -f ../v3_38_program_psikotes.sql > /dev/null
$P -d uji_cpns -f ../v3_38_program_psikotes.sql > /dev/null   # harus aman dijalankan ulang
[ "$S3" = "$($P -d uji_cpns -tA -c "$SIDIK")/$($P -d uji_cpns -tA -c "$HASIL")/$($P -d uji_cpns -tA -c "$HARGA")" ] && echo '1020. SEMUA tabel, hasil, dan harga lama tidak berubah oleh v3.38' || { echo 'GAGAL 1020'; exit 1; }
$P -d uji_cpns -f 36_uji_v3_38.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
# v3.39 tidak boleh mengubah tabel lama, soal psikotes, maupun hasil peserta
SOAL="select md5(string_agg(jsonb_build_array(id, tes_id, nomor, soal, gambar, opsi, kunci, pembahasan, cek, catatan)::text, '|' order by id)) from public.psikotes_soal"
S4=$($P -d uji_cpns -tA -c "$SIDIK")/$($P -d uji_cpns -tA -c "$HASIL")/$($P -d uji_cpns -tA -c "$SOAL")
$P -d uji_cpns -f ../v3_39_audit_soal.sql > /dev/null
$P -d uji_cpns -f ../v3_39_batal.sql > /dev/null
$P -d uji_cpns -f ../v3_39_audit_soal.sql > /dev/null
$P -d uji_cpns -f ../v3_39_audit_soal.sql > /dev/null   # harus aman dijalankan ulang
[ "$S4" = "$($P -d uji_cpns -tA -c "$SIDIK")/$($P -d uji_cpns -tA -c "$HASIL")/$($P -d uji_cpns -tA -c "$SOAL")" ] && echo '1030. SEMUA tabel, soal, dan hasil lama tidak berubah oleh v3.39' || { echo 'GAGAL 1030'; exit 1; }
$P -d uji_cpns -f 37_uji_v3_39.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
# v3.43 tidak boleh mengubah tabel lama (soal, paket, akses, sesi, ulasan)
LAMA="select md5(string_agg(x, '|')) from (select md5(coalesce(string_agg(t::text, '|' order by t.id), '')) x from public.tryouts t union all select md5(coalesce(string_agg(q::text, '|' order by q.id), '')) from public.questions q union all select md5(coalesce(string_agg(e::text, '|' order by e.id), '')) from public.entitlements e union all select md5(coalesce(string_agg(a::text, '|' order by a.id), '')) from public.attempts a union all select md5(coalesce(string_agg(u::text, '|' order by u.id), '')) from public.ulasan u) z"
S5=$($P -d uji_cpns -tA -c "$SIDIK")/$($P -d uji_cpns -tA -c "$LAMA")
$P -d uji_cpns -f ../v3_43_akses_mutu.sql > /dev/null
$P -d uji_cpns -f ../v3_43_batal.sql > /dev/null
$P -d uji_cpns -f ../v3_43_akses_mutu.sql > /dev/null
$P -d uji_cpns -f ../v3_43_akses_mutu.sql > /dev/null   # harus aman dijalankan ulang
[ "$S5" = "$($P -d uji_cpns -tA -c "$SIDIK")/$($P -d uji_cpns -tA -c "$LAMA")" ] && echo '1040. SEMUA paket, soal, akses, sesi, dan ulasan lama tidak berubah oleh v3.43' || { echo 'GAGAL 1040'; exit 1; }
$P -d uji_cpns -f 38_uji_v3_43.sql | grep -E '^[0-9]+\.|SEMUA|ERROR|GAGAL'
