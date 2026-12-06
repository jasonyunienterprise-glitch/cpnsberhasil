-- Uji migrasi v3.6 (simpan nomor WA oleh peserta)
\set ON_ERROR_STOP on
set client_min_messages = warning;
create or replace function pg_temp.sebagai(p uuid) returns void language sql as $$ select set_config('uji.uid', coalesce(p::text, ''), false) $$;

\echo '30. Perapian nomor WA menerima berbagai format'
do $$ begin
  assert public._rapikan_wa('081234567890') = '6281234567890', '08';
  assert public._rapikan_wa('+62 812-3456-7890') = '6281234567890', '+62';
  assert public._rapikan_wa('62 0812 3456 7890') = '6281234567890', '62 0';
  assert public._rapikan_wa('0062 812 3456 7890') = '6281234567890', '0062';
  assert public._rapikan_wa('(0812) 3456.7890') = '6281234567890', 'kurung titik';
  assert public._rapikan_wa('812 3456 7890') = '6281234567890', '8';
  assert public._rapikan_wa('  ') is null, 'kosong';
end $$;

\echo '31. Peserta (bukan admin) bisa menyimpan nomor WA sendiri; nomor salah ditolak'
select pg_temp.sebagai('00000000-0000-0000-0000-00000000000c');
set role authenticated;
update public.profiles set no_wa = '+62 812-1111-2222' where id = auth.uid();
do $$ begin
  assert (select no_wa from public.profiles where id = auth.uid()) = '6281211112222', 'tersimpan rapi';
end $$;
do $$ begin
  begin
    update public.profiles set no_wa = '12345' where id = auth.uid();
    raise exception 'GAGAL UJI: nomor salah diterima';
  exception when others then
    if sqlerrm not like '%WA_TIDAK_VALID%' then raise; end if;
  end;
end $$;
reset role;
\echo 'SEMUA UJI v3.6 LULUS'
