-- v3.41 POTONGAN REVIEW Rp49.000 UNTUK REVIEW SAMPAI 1 JANUARI 2027 (23.59 WIB)
-- Aman dijalankan ulang. Butuh v3_31 dan v3_38. Tidak mengubah akses, skor, harga paket, atau review.
--   1. Review pertama sampai 1 Januari 2027 mendapat potongan Rp49.000. Setelah itu otomatis kembali Rp20.000.
--   2. Potongan yang sudah dimiliki peserta, belum dipakai, dan masih berlaku ikut naik menjadi Rp49.000. Batas 7 harinya tidak berubah.
--   3. Pesanan yang sudah dibuat tetap memakai nominal lama. Bila peserta memesan ulang, pesanannya diganti dengan nominal baru.
-- Rollback: v3_41_batal.sql
begin;

create or replace function public._periode_potongan_review() returns timestamptz language sql immutable as $$ select timestamptz '2027-01-02 00:00:00+07' $$;
create or replace function public._nominal_potongan_review() returns int language sql stable as $$
  select case when now() < public._periode_potongan_review() then 49000 else 20000 end
$$;
revoke all on function public._periode_potongan_review(), public._nominal_potongan_review() from public, anon, authenticated;
alter table public.potongan_ulasan alter column nominal set default public._nominal_potongan_review();

create or replace function public.status_ulasan(p_attempt uuid)
returns json language sql stable security definer set search_path = public as $$
  select json_build_object('boleh', public._attempt_bisa_diulas(p_attempt, auth.uid()),
    'sudah', exists (select 1 from public.ulasan where attempt_id = p_attempt and user_id = auth.uid()),
    'nama_publik', public._nama_publik((select nama from public.profiles where id = auth.uid())),
    'potongan', public._potongan_json(auth.uid()),
    'hadiah', public._nominal_potongan_review(),
    'hadiah_sampai', case when now() < public._periode_potongan_review() then public._periode_potongan_review() end)
$$;

CREATE OR REPLACE FUNCTION public.pesan_dengan_potongan(p_produk text)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare uid uuid := auth.uid(); h public.harga_paket; p public.potongan_ulasan; r public.pesanan_potongan; v_harga int; v_pot int;
begin
  if uid is null then raise exception 'BELUM_LOGIN'; end if;
  perform 1 from public.profiles where id = uid for update;
  if not found then raise exception 'BELUM_LOGIN'; end if;
  if p_produk is null or p_produk not in ('FULL_SKD', 'FULL_SKB', 'FULL_KOMBO', 'FULL_PSI', 'FULL_SKBPSI') then raise exception 'POTONGAN_BUKAN_FULL'; end if;
  select * into h from public.harga_paket where kode = p_produk and aktif;
  if not found then raise exception 'PAKET_TIDAK_ADA'; end if;
  select * into p from public.potongan_ulasan where user_id = uid;
  if not found then raise exception 'POTONGAN_TIDAK_ADA'; end if;
  if p.dipakai_at is not null then raise exception 'POTONGAN_TERPAKAI'; end if;
  if p.berakhir <= now() then raise exception 'POTONGAN_LEWAT'; end if;
  v_harga := public._harga_berlaku(h); v_pot := least(p.nominal, v_harga);
  select * into r from public.pesanan_potongan where user_id = uid and status = 'menunggu';
  if not found or r.produk <> p_produk or r.harga <> v_harga or r.potongan < v_pot then
    update public.pesanan_potongan set status = 'batal', diproses_at = now() where user_id = uid and status = 'menunggu';
    insert into public.pesanan_potongan (kode, user_id, produk, nama_paket, harga, potongan, total)
    values ('RV-' || upper(substr(md5(gen_random_uuid()::text), 1, 7)), uid, p_produk, h.nama, v_harga, v_pot, v_harga - v_pot) returning * into r;
  end if;
  return json_build_object('kode', r.kode, 'harga', r.harga, 'potongan', r.potongan, 'total', r.total, 'berakhir', p.berakhir);
end $function$;

do $$
declare n int;
begin
  update public.potongan_ulasan set nominal = 49000
  where dipakai_at is null and berakhir > now() and nominal < 49000 and now() < public._periode_potongan_review();
  get diagnostics n = row_count;
  if n > 0 then
    insert into public.audit_log (aksi, entitas, data) values ('potongan_review_49rb', 'potongan_ulasan', jsonb_build_object('dinaikkan', n));
  end if;
end $$;
commit;

select public._nominal_potongan_review() as nominal_review_baru,
  count(*) filter (where dipakai_at is null and berakhir > now()) as potongan_masih_berlaku,
  count(*) filter (where dipakai_at is null and berakhir > now() and nominal = 49000) as sudah_49rb,
  count(*) filter (where dipakai_at is null and berakhir <= now()) as sudah_lewat_belum_dipakai,
  count(*) filter (where dipakai_at is not null) as sudah_dipakai,
  (select count(*) from public.pesanan_potongan where status = 'menunggu') as pesanan_menunggu
from public.potongan_ulasan;
