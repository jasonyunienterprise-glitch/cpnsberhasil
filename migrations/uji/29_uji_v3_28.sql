-- Uji migrasi v3.28 (follow up sesuai program)
\set ON_ERROR_STOP on
set client_min_messages = warning;
create or replace function pg_temp.sebagai(p uuid) returns void language sql as $$ select set_config('uji.uid', coalesce(p::text, ''), false) $$;
insert into auth.users (id, email, raw_user_meta_data) select ('28000000-0000-0000-0000-00000000000' || n)::uuid, 'fu28' || n || '@uji.id', jsonb_build_object('full_name', 'Fu ' || n) from generate_series(1, 3) n;
update public.profiles set nama = 'Fu Uji', no_wa = '08120000280' || right(id::text, 1), provinsi = 'Bali', instansi = 'Uji', program_minat = 'SKD' where id::text like '28000000-%';
insert into public.tryouts (id, judul, program, tipe, jenis, mode_akses, pakai_jadwal, durasi_menit, aktif) values
  ('28000000-0000-0000-0000-0000000000f1', 'Simulasi SKD Uji', 'SKD', 'MINI', 'MINI', 'gratis', false, 20, true),
  ('28000000-0000-0000-0000-0000000000f2', 'SKB Uji', 'SKB', 'FULL', 'SKB', 'gratis', false, 90, true);
insert into public.attempts (user_id, tryout_id, mulai, batas, selesai, status, total) values
  ('28000000-0000-0000-0000-000000000001', '28000000-0000-0000-0000-0000000000f1', now() - interval '3 days', now() - interval '2 days', now() - interval '2 days', 'selesai', 320),
  ('28000000-0000-0000-0000-000000000002', '28000000-0000-0000-0000-0000000000f1', now() - interval '3 days', now() - interval '2 days', now() - interval '2 days', 'selesai', 100),
  ('28000000-0000-0000-0000-000000000002', '28000000-0000-0000-0000-0000000000f2', now() - interval '5 minutes', now() + interval '1 hour', null, 'berjalan', null),
  ('28000000-0000-0000-0000-000000000003', '28000000-0000-0000-0000-0000000000f2', now() - interval '5 days', now() - interval '4 days', now() - interval '4 days', 'diarsipkan', 50);

\echo '941. Program yang diikuti + Try Out terakhir; hasil diarsipkan tidak dihitung; hanya admin'
do $$ declare j jsonb; a jsonb; b jsonb; c jsonb; ok boolean := false;
begin
  perform pg_temp.sebagai('28000000-0000-0000-0000-000000000001');
  begin perform public.admin_followup(null); exception when others then ok := sqlerrm like '%KHUSUS_ADMIN%'; end; assert ok, 'peserta ditolak';
  perform pg_temp.sebagai('00000000-0000-0000-0000-0000000000ad');
  j := public.admin_followup(null)::jsonb;
  select x into a from jsonb_array_elements(j) x where x->>'email' = 'fu281@uji.id'; select x into b from jsonb_array_elements(j) x where x->>'email' = 'fu282@uji.id'; select x into c from jsonb_array_elements(j) x where x->>'email' = 'fu283@uji.id';
  assert (a->>'ikut_skd')::bool and not (a->>'ikut_skb')::bool and a->>'akhir_judul' = 'Simulasi SKD Uji' and (a->>'akhir_skor')::int = 320 and (a->>'jumlah_to')::int = 1, a::text;
  assert (b->>'ikut_skd')::bool and (b->>'ikut_skb')::bool and b->>'akhir_judul' = 'SKB Uji' and not (b->>'akhir_selesai')::bool and b->>'akhir_skor' is null and (b->>'selesai_to')::int = 1, b::text;
  assert not (c->>'ikut_skb')::bool and (c->>'jumlah_to')::int = 0 and c->>'akhir_judul' is null and c->>'program_minat' = 'SKD', c::text;
  assert (select count(*) from jsonb_array_elements(j) x) = (select count(distinct x->>'id') from jsonb_array_elements(j) x), 'satu baris per peserta';
  j := public.admin_followup('28000000-0000-0000-0000-0000000000f1')::jsonb;
  select x into a from jsonb_array_elements(j) x where x->>'email' = 'fu281@uji.id'; assert (a->>'to_total')::int = 320, a::text;
end $$;
\echo '942. Satu pesan baru, tidak dobel, pesan lama utuh'
do $$ begin
  assert (select count(*) from public.followup_template where nama = 'Penawaran sesuai program' and link_tipe = 'paket_sesuai') = 1;
  assert (select isi from public.followup_template where nama = 'Uji diubah admin') = 'milik admin';
  assert (select isi from public.followup_template where nama = 'Ajak ikut tryout') = 'diubah admin', 'ubahan admin utuh';
  assert (select isi from public.followup_template where nama = 'Ajak ikut tryout (ringkas)') like '%sudah kuat%', 'versi bawaan diperbarui';
  assert (select count(*) from public.followup_template where nama like 'Promo Full Akses %' and isi like '%Mau saya bantu aktifkan%') = 3, 'promo baru';
  assert not exists (select 1 from public.followup_template where oleh is null and isi ~ 'Rp ?[0-9]'), 'tidak ada harga mati';
end $$;
\echo 'SEMUA UJI v3.28 LULUS'
