-- Uji migrasi v3.17 (ringkasan admin, salin paket, tambah soal)
\set ON_ERROR_STOP on
set client_min_messages = warning;
create or replace function pg_temp.sebagai(p uuid) returns void language sql as $$ select set_config('uji.uid', coalesce(p::text, ''), false) $$;
create or replace function pg_temp.harap_error(p_sql text, p_kode text) returns void language plpgsql as $$
begin
  execute p_sql;
  raise exception 'GAGAL UJI: diharapkan error % dari: %', p_kode, p_sql;
exception when others then
  if sqlerrm like 'GAGAL UJI%' then raise; end if;
  if position(p_kode in sqlerrm) = 0 then raise exception 'GAGAL UJI: error salah. Diharapkan %, didapat: %', p_kode, sqlerrm; end if;
end $$;

insert into public.tryouts (id, judul, jenis, program, tipe, mode_akses, pakai_jadwal, durasi_menit, pembahasan, aktif, nilai_benar)
  values ('10000000-0000-0000-0000-0000000000a1', 'Asal salin', 'MINI', 'SKD', 'MINI', 'berbayar', false, 30, 'langsung', true, 4);
insert into public.questions (tryout_id, nomor, subtes, topik, soal, opsi, kunci, pembahasan)
select '10000000-0000-0000-0000-0000000000a1', n, 'TIU', 'Deret', 'Soal ' || n, '{"A":"a","B":"b"}', 'A', case when n = 2 then null else 'bahas ' || n end
from generate_series(1, 3) n;
insert into public.vouchers (kode, tryout_id, kuota) values ('ASAL-1', '10000000-0000-0000-0000-0000000000a1', 5);
insert into public.soal_tersimpan (user_id, tryout_id, nomor)
  values ('00000000-0000-0000-0000-00000000000b', '10000000-0000-0000-0000-0000000000a1', 2);

\echo '101. Ringkasan: hanya admin; paket aktif dengan jumlah soal & tanpa pembahasan'
do $$ declare v json; p json;
begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-00000000000b');
  perform pg_temp.harap_error('select public.admin_ringkasan()', 'KHUSUS_ADMIN');
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  v := public.admin_ringkasan();
  assert (v->>'pengguna')::int >= 1 and (v->>'laporan_baru') is not null and (v->>'bayar_ditinjau') is not null, v::text;
  select e into p from json_array_elements(v->'paket') e where e->>'id' = '10000000-0000-0000-0000-0000000000a1';
  assert (p->>'soal')::int = 3 and (p->>'tanpa_pembahasan')::int = 1 and (p->>'tanpa_kunci')::int = 0, p::text;
end $$;

\echo '102. Salin paket: judul wajib; soal ikut, salinan tersembunyi, voucher tidak ikut; tercatat'
do $$ declare b uuid; t public.tryouts;
begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-00000000000b');
  perform pg_temp.harap_error($q$select public.admin_salin_paket('10000000-0000-0000-0000-0000000000a1', 'Salinan')$q$, 'KHUSUS_ADMIN');
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  perform pg_temp.harap_error($q$select public.admin_salin_paket('10000000-0000-0000-0000-0000000000a1', ' ')$q$, 'JUDUL_WAJIB');
  b := public.admin_salin_paket('10000000-0000-0000-0000-0000000000a1', '  Salinan Batch 2 ');
  select * into t from public.tryouts where id = b;
  assert t.judul = 'Salinan Batch 2' and not t.aktif and t.tipe = 'MINI' and t.mode_akses = 'berbayar' and t.durasi_menit = 30 and t.nilai_benar = 4 and not t.pakai_jadwal, row_to_json(t)::text;
  assert (select count(*) from public.questions where tryout_id = b) = 3, 'jumlah soal';
  assert (select string_agg(soal || coalesce(pembahasan, '-') || topik, ',' order by nomor) from public.questions where tryout_id = b)
       = (select string_agg(soal || coalesce(pembahasan, '-') || topik, ',' order by nomor) from public.questions where tryout_id = '10000000-0000-0000-0000-0000000000a1'), 'isi sama';
  assert (select count(*) from public.questions where tryout_id = '10000000-0000-0000-0000-0000000000a1') = 3, 'asal utuh';
  assert not exists (select 1 from public.vouchers where tryout_id = b), 'voucher tidak ikut';
  assert exists (select 1 from public.audit_log where aksi = 'salin_paket' and entitas = 'tryout:' || b and (data->>'soal')::int = 3), 'audit';
end $$;

\echo '103. Tambah soal: di akhir dan di tengah (nomor & soal tersimpan bergeser); soal tak lengkap ditolak'
do $$ declare t uuid := '10000000-0000-0000-0000-0000000000a1'; n int;
begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  perform pg_temp.harap_error($q$select public.admin_tambah_soal('10000000-0000-0000-0000-0000000000a1', '{"subtes":"TIU","soal":"x","opsi":{"A":"a"},"kunci":"A"}')$q$, 'SOAL_TIDAK_LENGKAP');
  perform pg_temp.harap_error($q$select public.admin_tambah_soal('10000000-0000-0000-0000-0000000000a1', '{"subtes":"TIU","soal":"x","opsi":{"A":"a","B":"b"}}')$q$, 'SOAL_TIDAK_LENGKAP');
  n := public.admin_tambah_soal(t, '{"subtes":"tiu","soal":"Akhir","opsi":{"A":"a","B":"b"},"kunci":"b","pembahasan":"p"}');
  assert n = 4 and (select kunci from public.questions where tryout_id = t and nomor = 4) = 'B', 'akhir';
  n := public.admin_tambah_soal(t, '{"subtes":"TKP","soal":"Tengah","opsi":{"A":"a","B":"b"},"bobot":{"A":5,"B":1}}', 2);
  assert n = 2, 'nomor tengah';
  assert (select string_agg(soal, ',' order by nomor) from public.questions where tryout_id = t) = 'Soal 1,Tengah,Soal 2,Soal 3,Akhir', 'urutan';
  assert (select nomor from public.soal_tersimpan where tryout_id = t) = 3, 'soal tersimpan ikut bergeser';
  assert (select bobot->>'A' from public.questions where tryout_id = t and nomor = 2) = '5', 'bobot';
  n := public.admin_tambah_soal(t, '{"subtes":"TIU","soal":"Jauh","opsi":{"A":"a","B":"b"},"kunci":"A"}', 99);
  assert n = 6, 'nomor terlalu besar -> akhir';
  assert exists (select 1 from public.audit_log where aksi = 'tambah_soal' and (data->>'nomor')::int = 2), 'audit';
end $$;

\echo '104. Tambah soal ditolak bila paket sudah dikerjakan peserta / bukan admin'
do $$
begin
  perform pg_temp.sebagai('00000000-0000-0000-0000-00000000000b');
  perform pg_temp.harap_error($q$select public.admin_tambah_soal('10000000-0000-0000-0000-0000000000a1', '{"subtes":"TIU","soal":"x","opsi":{"A":"a","B":"b"},"kunci":"A"}')$q$, 'KHUSUS_ADMIN');
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  perform pg_temp.harap_error($q$select public.admin_tambah_soal('10000000-0000-0000-0000-000000000001', '{"subtes":"TIU","soal":"x","opsi":{"A":"a","B":"b"},"kunci":"A"}')$q$, 'SUDAH_ADA_PESERTA');
end $$;

\echo 'SEMUA UJI v3.17 LULUS'
