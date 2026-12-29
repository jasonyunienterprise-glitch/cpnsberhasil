-- Membatalkan v3_41: review baru kembali mendapat Rp20.000. Potongan yang sudah diberikan ke peserta tidak diturunkan.
begin;
alter table public.potongan_ulasan alter column nominal set default 20000;
create or replace function public.status_ulasan(p_attempt uuid)
returns json language sql stable security definer set search_path = public as $$
  select json_build_object('boleh', public._attempt_bisa_diulas(p_attempt, auth.uid()),
    'sudah', exists (select 1 from public.ulasan where attempt_id = p_attempt and user_id = auth.uid()),
    'nama_publik', public._nama_publik((select nama from public.profiles where id = auth.uid())),
    'potongan', public._potongan_json(auth.uid()))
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
  if not found or r.produk <> p_produk or r.harga <> v_harga then
    update public.pesanan_potongan set status = 'batal', diproses_at = now() where user_id = uid and status = 'menunggu';
    insert into public.pesanan_potongan (kode, user_id, produk, nama_paket, harga, potongan, total)
    values ('RV-' || upper(substr(md5(gen_random_uuid()::text), 1, 7)), uid, p_produk, h.nama, v_harga, v_pot, v_harga - v_pot) returning * into r;
  end if;
  return json_build_object('kode', r.kode, 'harga', r.harga, 'potongan', r.potongan, 'total', r.total, 'berakhir', p.berakhir);
end $function$;
drop function if exists public._nominal_potongan_review();
drop function if exists public._periode_potongan_review();
commit;
