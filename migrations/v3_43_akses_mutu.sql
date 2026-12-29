-- v3.43 Akses, ulasan ke Telegram, kesamaan soal, dan alat Admin
-- Hanya MENAMBAH tabel, kolom, dan fungsi. Tidak ada soal, paket, akses, sesi, nilai, atau ulasan yang diubah.
-- Aman dijalankan ulang. Untuk membatalkan: v3_43_batal.sql
begin;
create schema if not exists extensions;
create extension if not exists pg_trgm with schema extensions;
set local search_path = public, extensions;

-- =====================================================================
-- 1. KATALOG: paket voucher yang masih menerima penukaran (tanpa kode, tanpa kuota)
-- =====================================================================
-- (dibuat di bagian 3, setelah tabel keputusan tersedia)

-- =====================================================================
-- 2. TELEGRAM: setiap ulasan baru. Antrean sendiri, jadi bot lama tidak berubah.
-- =====================================================================
alter table public.live_atur add column if not exists tg_lapor_ulasan boolean not null default true;
create table if not exists public.notif_ulasan (
  ulasan_id  uuid primary key references public.ulasan(id) on delete cascade,
  status     text not null default 'antre' check (status in ('antre', 'dikirim', 'terkirim', 'gagal', 'verifikasi', 'lewati')),
  coba       int not null default 0,
  berikut_at timestamptz not null default now(),
  request_id bigint, pesan_id bigint, galat text,
  dibuat     timestamptz not null default now(),
  dikirim_at timestamptz, selesai_at timestamptz
);
create index if not exists notif_ulasan_antre on public.notif_ulasan (berikut_at) where status in ('antre', 'dikirim');
alter table public.notif_ulasan enable row level security;
revoke all on public.notif_ulasan from anon, authenticated;

-- data pribadi, tautan, dan kode voucher dihapus dari komentar sebelum keluar ke Telegram
create or replace function public._bersihkan_komentar(p text) returns text
language plpgsql stable security definer set search_path = public as $$
declare t text := coalesce(p, ''); k text;
begin
  t := regexp_replace(t, '[[:alnum:]._%+-]+@[[:alnum:].-]+\.[[:alpha:]]{2,}', '[email]', 'g');
  t := regexp_replace(t, '(https?://|www\.)\S+', '[tautan]', 'gi');
  t := regexp_replace(t, '\m[[:alnum:]-]+(\.[[:alnum:]-]+)*\.(com|id|net|org|me|ly|link|site|xyz|io|app)(/\S*)?\M', '[tautan]', 'gi');
  t := regexp_replace(t, '\+?\d([ ().-]*\d){7,}', '[nomor]', 'g');
  t := regexp_replace(t, '\m[A-Za-z0-9_-]{24,}\M', '[kode]', 'g');
  for k in select kode from public.vouchers where length(kode) >= 4 and position(kode in upper(t)) > 0 order by length(kode) desc limit 20 loop
    t := regexp_replace(t, '(^|[^[:alnum:]])' || regexp_replace(k, '([^[:alnum:]])', '\\\1', 'g') || '(?![[:alnum:]])', '\1[kode]', 'gi');
  end loop;
  t := btrim(regexp_replace(t, '[[:cntrl:][:space:]]+', ' ', 'g'));
  return case when length(t) > 350 then left(t, 349) || '…' else t end;
end $$;

create or replace function public._teks_ulasan(p_id uuid) returns text
language sql stable security definer set search_path = public as $$
  select E'⭐ <b>Ulasan baru · CPNS Berhasil</b>\n' || repeat('★', u.bintang) || repeat('☆', 5 - u.bintang) || '  ' || u.bintang || E'/5\n'
    || case when coalesce(btrim(u.komentar), '') = '' then 'Tanpa komentar' else '“' || public._tg_esc(public._bersihkan_komentar(u.komentar)) || '”' end
    || E'\n' || public._tg_esc(case when u.izin then coalesce(nullif(btrim(u.nama_publik), ''), 'Anonim') else 'Anonim' end) || E'\n' || public._tg_esc(case u.program when 'SKB' then 'SKB Hukum' else u.program end || ', ' || u.judul)
    || ' · ' || to_char(u.created_at at time zone 'Asia/Jakarta', 'DD-MM-YYYY HH24.MI') || ' WIB'
    || E'\n' || case u.status when 'pending' then 'Menunggu ditinjau' when 'approved' then 'Tayang' when 'rejected' then 'Ditolak' when 'hidden' then 'Disembunyikan' else 'Masukan internal' end
    || E'\n<a href="' || c.situs || '/admin.html?tab=tUlasan&amp;ulasan=' || u.id || '">Tinjau ulasan</a>'
  from public.ulasan u, public.live_atur c where u.id = p_id and c.id = 1
$$;

-- mencatat antrean dalam transaksi yang sama: ulasan batal = antrean batal. Galat apa pun di sini tidak menggagalkan ulasan.
create or replace function public._ulasan_antre() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  begin
    insert into public.notif_ulasan (ulasan_id, status)
    select new.id, case when c.tg_aktif and c.tg_lapor_ulasan then 'antre' else 'lewati' end from public.live_atur c where c.id = 1
    on conflict (ulasan_id) do nothing;
  exception when others then raise warning 'notif_ulasan: %', sqlerrm;
  end;
  return null;
end $$;
drop trigger if exists ulasan_tg on public.ulasan;
create trigger ulasan_tg after insert on public.ulasan for each row execute function public._ulasan_antre();

-- dipanggil tiap menit oleh pg_cron
create or replace function public.ulasan_tg_proses() returns int
language plpgsql security definer set search_path = public as $$
declare c public.live_atur; r record; v_kode int; v_isi text; v_galat text; v_habis boolean; v_ada boolean; v_n int := 0; v_req bigint; v_tunggu int;
begin
  if not pg_try_advisory_xact_lock(hashtext('public.ulasan_tg_proses')) then return 0; end if;
  select * into c from public.live_atur where id = 1;
  for r in select * from public.notif_ulasan where status = 'dikirim' for update skip locked loop
    v_kode := null; v_isi := null; v_galat := null; v_habis := false; v_ada := false;
    begin
      execute 'select true, status_code, content, error_msg, coalesce(timed_out, false) from net._http_response where id = $1'
        into v_ada, v_kode, v_isi, v_galat, v_habis using r.request_id;
    exception when others then v_galat := sqlerrm;
    end;
    if v_kode = 200 then
      update public.notif_ulasan set status = 'terkirim', galat = null, selesai_at = now(),
        pesan_id = nullif(substring(coalesce(v_isi, '') from '"message_id"\s*:\s*(\d+)'), '')::bigint where ulasan_id = r.ulasan_id;
    elsif v_kode = 429 or v_kode >= 500 then
      -- Telegram menolak dengan jelas: aman dicoba lagi, makin lama makin jarang
      v_tunggu := greatest(coalesce(nullif(substring(coalesce(v_isi, '') from '"retry_after"\s*:\s*(\d{1,5})'), '')::int, 0), (array[60, 180, 600, 1800, 3600])[least(r.coba, 5)]);
      update public.notif_ulasan set status = case when r.coba >= 5 then 'gagal' else 'antre' end, berikut_at = now() + make_interval(secs => v_tunggu),
        galat = 'Telegram menjawab ' || v_kode where ulasan_id = r.ulasan_id;
    elsif v_kode is not null then
      update public.notif_ulasan set status = 'gagal', galat = 'Telegram menjawab ' || v_kode, selesai_at = now() where ulasan_id = r.ulasan_id;
    elsif coalesce(v_ada, false) or r.dikirim_at < now() - interval '5 minutes' then
      -- jawaban hilang: pesan mungkin sudah sampai, jadi tidak dikirim ulang otomatis
      update public.notif_ulasan set status = 'verifikasi', galat = case when v_habis then 'Waktu tunggu habis' else 'Tidak ada jawaban dari Telegram' end where ulasan_id = r.ulasan_id;
    end if;
  end loop;
  if not c.tg_aktif or not c.tg_lapor_ulasan then return 0; end if;
  for r in select * from public.notif_ulasan where status = 'antre' and berikut_at <= now() order by dibuat limit greatest(c.tg_maks_per_menit, 1) for update skip locked loop
    begin v_req := public._tg_post(public._teks_ulasan(r.ulasan_id)); v_galat := 'Token atau grup belum tersedia';
    exception when others then v_req := null; v_galat := left(sqlerrm, 200); end;
    if v_req is null then
      update public.notif_ulasan set coba = coba + 1, status = case when r.coba >= 4 then 'gagal' else 'antre' end, berikut_at = now() + interval '5 minutes', galat = v_galat where ulasan_id = r.ulasan_id;
    else
      update public.notif_ulasan set status = 'dikirim', request_id = v_req, dikirim_at = now(), coba = coba + 1 where ulasan_id = r.ulasan_id;
      v_n := v_n + 1;
    end if;
  end loop;
  return v_n;
end $$;

create or replace function public.admin_ulasan_kirim() returns json
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return json_build_object('aktif', (select tg_aktif and tg_lapor_ulasan from public.live_atur where id = 1), 'bot', (select tg_aktif from public.live_atur where id = 1),
    'jumlah', (select coalesce(json_object_agg(status, n), '{}'::json) from (select status, count(*) n from public.notif_ulasan group by 1) x),
    'daftar', coalesce((select json_agg(x) from (select n.ulasan_id, n.status, n.coba, n.galat, n.dibuat, n.dikirim_at, n.berikut_at, u.bintang, u.judul
       from public.notif_ulasan n join public.ulasan u on u.id = n.ulasan_id
       order by (n.status in ('gagal', 'verifikasi')) desc, n.dibuat desc limit 50) x), '[]'::json));
end $$;
create or replace function public.admin_ulasan_kirim_ulang(p_ulasan uuid) returns void
language plpgsql security definer set search_path = public as $$
declare v text;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  select status into v from public.notif_ulasan where ulasan_id = p_ulasan for update;
  if v is null then raise exception 'TIDAK_DITEMUKAN'; end if;
  if v not in ('gagal', 'verifikasi', 'lewati') then raise exception 'TIDAK_VALID'; end if;
  update public.notif_ulasan set status = 'antre', coba = 0, berikut_at = now(), galat = null, selesai_at = null where ulasan_id = p_ulasan;
  perform public._catat('kirim_ulang_ulasan', 'ulasan:' || p_ulasan, jsonb_build_object('dari', v), null);
end $$;
create or replace function public.admin_ulasan_kirim_atur(p_aktif boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  update public.live_atur set tg_lapor_ulasan = coalesce(p_aktif, false) where id = 1;
  perform public._catat('atur_lapor_ulasan', 'live_atur:1', jsonb_build_object('aktif', p_aktif), null);
end $$;
do $c$ begin
  begin execute $j$select cron.unschedule(jobid) from cron.job where jobname = 'cpns-ulasan-telegram'$j$; exception when others then null; end;
  execute $j$select cron.schedule('cpns-ulasan-telegram', '* * * * *', 'select public.ulasan_tg_proses()')$j$;
exception when others then raise notice 'Jadwal pg_cron belum terpasang (%).', sqlerrm;
end $c$;

-- =====================================================================
-- 3. KESAMAAN SOAL DAN PAKET
-- =====================================================================
-- Salinan pembanding. Huruf, spasi, dan format diratakan; angka, tanda hitung, dan kata negasi tetap dibedakan.
create or replace function public._norma_soal(p text) returns text language sql immutable as $$
  select btrim(regexp_replace(regexp_replace(regexp_replace(regexp_replace(regexp_replace(regexp_replace(translate(lower(
    regexp_replace(regexp_replace(normalize(coalesce(p, ''), NFC), '\(\s*lihat\s+gambar\s*:[^)\n]*\)|lihat\s+gambar\s*:\s*\S+\.(png|jpe?g|webp|gif|svg)', ' ', 'gi'),
      '</?(b|i|u|br|p|em|strong|div|span)\s*/?>', ' ', 'gi')), '–—−×÷“”‘’`', '---*/""'''''''),
    '([[:alpha:]])-(?=[[:alpha:]])', '\1 ', 'g'),               -- undang-undang = undang undang
    '(\d)[.,](?=\d)', '\1§', 'g'),                               -- 1,5 tetap berbeda dari 15
    '[^[:alnum:]+*/=<>^%§√≤≥≠{}¹²³½¼¾⅓\\-]+', ' ', 'g'),
    '(^|\s)-+(?=\s|$)', ' ', 'g'),
    '\s+', ' ', 'g'), '\s*([+*/=<>^≤≥≠])\s*', '\1', 'g'))   -- "x > 3" = "x>3"
$$;
-- gambar yang isinya sama dikenali dari sidik file di Storage walau nama filenya berbeda; tanpa sidik, dipakai nama file
create or replace function public._kunci_gambar(p text) returns text
language plpgsql stable security definer set search_path = public as $$
declare b text; f text; e text;
begin
  if coalesce(btrim(p), '') = '' then return ''; end if;
  begin
    b := substring(p from '/object/(?:public|sign)/([^/?#]+)/'); f := substring(p from '/object/(?:public|sign)/[^/?#]+/([^?#]+)');
    if f is not null then
      f := convert_from(decode(regexp_replace(string_agg(case when m[1] like '\%__' escape '\' then substr(m[1], 2) else encode(convert_to(m[1], 'UTF8'), 'hex') end, ''), '\s', '', 'g'), 'hex'), 'UTF8')
        from regexp_matches(f, '%[0-9A-Fa-f]{2}|.', 'g') m;
      execute 'select btrim(metadata->>''eTag'', ''"'') from storage.objects where bucket_id = $1 and name = $2' into e using b, f;
    end if;
  exception when others then e := null;
  end;
  return coalesce('sidik:' || nullif(e, ''), 'nama:' || public._nama_gambar(p));
end $$;
create or replace function public._negasi(p text) returns text language sql immutable as $$
  select coalesce(string_agg(m[1], ' ' order by m[1]), '') from regexp_matches(p, '\m(tidak|bukan|kecuali|tanpa|belum|jangan|dilarang|selain|salah|benar|tepat|keliru|sah|wajib|dapat|paling|minimal|maksimal|kurang|lebih)\M', 'g') m
$$;
create or replace function public._angka(p text) returns text language sql immutable as $$
  select coalesce(string_agg(m[1], ' '), '') from regexp_matches(p, '(-?\d[\d§]*|[+*/=<>^%√≤≥≠-])', 'g') m
$$;

create table if not exists public.sidik_soal (
  question_id uuid primary key references public.questions(id) on delete cascade,
  tryout_id uuid not null, asli text not null,
  sidik text not null, urutan text not null, jawab text not null, bahas text not null, teks text not null, sketsa int[] not null, bergambar boolean not null default false
);
create index if not exists sidik_soal_paket on public.sidik_soal (tryout_id);
create index if not exists sidik_soal_sidik on public.sidik_soal (sidik);
create table if not exists public.pindai_paket (
  tryout_id uuid primary key references public.tryouts(id) on delete cascade,
  versi text, status text not null default 'belum' check (status in ('belum', 'selesai', 'gagal')), galat text, dicakup int, diperiksa_at timestamptz
);
create table if not exists public.soal_mirip (
  a uuid not null references public.questions(id) on delete cascade, b uuid not null references public.questions(id) on delete cascade,
  mirip numeric not null, beda text not null, primary key (a, b)
);
create index if not exists soal_mirip_b on public.soal_mirip (b);
create table if not exists public.keputusan_kemiripan (
  id bigint generated always as identity primary key,
  a uuid not null references public.tryouts(id) on delete cascade, b uuid not null references public.tryouts(id) on delete cascade,
  versi_a text not null, versi_b text not null, keputusan text not null check (keputusan in ('sah', 'draf')), alasan text not null check (length(alasan) between 5 and 500),
  ulang uuid references public.tryouts(id) on delete cascade,  -- paket yang diberi label "Latihan ulang" di katalog peserta, bila dipilih
  oleh uuid, dibuat timestamptz not null default now(), check (a < b)
);
create index if not exists keputusan_kemiripan_ab on public.keputusan_kemiripan (a, b, dibuat desc);
do $$ declare t text; begin foreach t in array array['sidik_soal', 'pindai_paket', 'soal_mirip', 'keputusan_kemiripan'] loop
  execute format('alter table public.%I enable row level security', t); execute format('revoke all on public.%I from anon, authenticated', t); end loop; end $$;

-- 16 sidik terkecil dari pasangan kata berurutan: penyaring cepat sebelum kemiripan dihitung penuh
create or replace function public._sketsa(p text) returns int[] language sql immutable as $$
  select coalesce(array_agg(h order by h), '{}') from (select distinct hashtext(a[i] || ' ' || coalesce(a[i + 1], '')) h from (select string_to_array(btrim(regexp_replace(p, '[ |#]+', ' ', 'g')), ' ') a) z, generate_series(1, greatest(cardinality(a) - 1, 1)) i order by 1 limit 16) y
$$;
-- satu soal → sidiknya. Opsi disusun menurut ISI, kunci dan bobot juga menurut isi opsi.
create or replace function public._sidik(p_soal text, p_opsi jsonb, p_gambar text, p_kunci text, p_bobot jsonb, p_bahas text,
  out sidik text, out urutan text, out jawab text, out bahas text, out teks text, out sketsa int[]) language sql stable security definer set search_path = public as $$
  with o as (select k, public._norma_soal(v) v from jsonb_each_text(case when jsonb_typeof(p_opsi) = 'object' then p_opsi else '{}'::jsonb end) e(k, v) where btrim(coalesce(v, '')) <> ''),
  s as (select public._norma_soal(p_soal) t, public._kunci_gambar(p_gambar) g, (select coalesce(string_agg(v, ' | ' order by v collate "C"), '') from o) isi, (select coalesce(string_agg(v, ' | ' order by k), '') from o) urut)
  select md5(t || '#' || g || '#' || isi), md5(urut),
    md5(case when p_bobot is not null and jsonb_typeof(p_bobot) = 'object' and p_bobot <> '{}'::jsonb then (select coalesce(string_agg(o.v || '=' || coalesce(p_bobot->>o.k, '-'), '|' order by o.v collate "C", p_bobot->>o.k), '') from o)
      else 'k:' || coalesce((select o.v from o where o.k = p_kunci), '-') end),
    md5(public._norma_soal(p_bahas)), left(t || ' # ' || isi, 4000), public._sketsa(left(t || ' # ' || isi, 4000)) from s
$$;

-- perbarui sidik yang belum ada atau soalnya sudah berubah. Mengembalikan jumlah yang diperbarui.
create or replace function public._segarkan_sidik(p_tryout uuid default null, p_batas int default 100000) returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  with q as (select q.*, md5(concat_ws('§', q.soal, q.opsi::text, q.gambar, q.kunci, q.bobot::text, q.pembahasan)) h from public.questions q where p_tryout is null or q.tryout_id = p_tryout),
  perlu as (select q.* from q left join public.sidik_soal s on s.question_id = q.id where s.asli is distinct from q.h or s.tryout_id is distinct from q.tryout_id limit p_batas),
  buang as (delete from public.soal_mirip m using perlu p where m.a = p.id or m.b = p.id)
  insert into public.sidik_soal (question_id, tryout_id, asli, sidik, urutan, jawab, bahas, teks, sketsa, bergambar)
  select p.id, p.tryout_id, p.h, x.sidik, x.urutan, x.jawab, x.bahas, x.teks, x.sketsa, coalesce(btrim(p.gambar), '') <> ''
  from perlu p cross join lateral public._sidik(p.soal, p.opsi, p.gambar, p.kunci, p.bobot, p.pembahasan) x
  on conflict (question_id) do update set tryout_id = excluded.tryout_id, asli = excluded.asli, sidik = excluded.sidik, urutan = excluded.urutan,
    jawab = excluded.jawab, bahas = excluded.bahas, teks = excluded.teks, sketsa = excluded.sketsa, bergambar = excluded.bergambar;
  get diagnostics n = row_count;
  return n;
end $$;
-- versi isi paket: berubah bila soal ditambah, dihapus, atau diubah
create or replace function public._versi_paket(p_tryout uuid) returns text language sql stable security definer set search_path = public as $$
  select coalesce(md5(string_agg(md5(concat_ws('§', soal, opsi::text, gambar, kunci, bobot::text, pembahasan)), '' order by nomor)), '') from public.questions where tryout_id = p_tryout
$$;

-- jenis perbedaan dua soal yang hampir sama; perubahan negasi atau angka ditandai terpisah
create or replace function public._beda_soal(a text, b text) returns text language sql immutable as $$
  select case when public._negasi(a) <> public._negasi(b) then 'negasi' when public._angka(a) <> public._angka(b) then 'angka' else 'teks' end
$$;

-- pindai satu paket terhadap seluruh bank soal. Dipanggil bertahap dari halaman Admin.
create or replace function public.admin_pindai_paket(p_tryout uuid) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare v_versi text; v_n int; v_cakup int;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if not exists (select 1 from public.tryouts where id = p_tryout) then raise exception 'TIDAK_DITEMUKAN'; end if;
  -- sidik disiapkan bertahap supaya satu panggilan tetap singkat
  if public._segarkan_sidik(null, 400) >= 400 then return json_build_object('status', 'lanjut'); end if;
  delete from public.soal_mirip m using public.sidik_soal s where s.tryout_id = p_tryout and (m.a = s.question_id or m.b = s.question_id);
  insert into public.soal_mirip (a, b, mirip, beda)
  with x as materialized (select * from public.sidik_soal where tryout_id = p_tryout and length(teks) > 20),
  s as materialized (select question_id, sidik, unnest(sketsa) h from public.sidik_soal),
  umum as materialized (select h from s group by h having count(distinct sidik) > 60),  -- pasangan kata yang terlalu umum tidak dipakai menyaring
  k as materialized (select xh.question_id x, zh.question_id z from (select question_id, sidik, unnest(sketsa) h from x) xh join s zh on zh.h = xh.h and zh.sidik <> xh.sidik
    where xh.h not in (select h from umum) group by 1, 2 having count(*) >= 2),
  m as materialized (select x.question_id x, z.question_id z, similarity(x.teks, z.teks) v, x.teks xt, z.teks zt from k join x on x.question_id = k.x join public.sidik_soal z on z.question_id = k.z
    where z.sidik <> x.sidik and length(z.teks) between length(x.teks) * 0.75 and length(x.teks) * 1.35)
  select distinct on (1, 2) least(x, z), greatest(x, z), round(v::numeric, 2), public._beda_soal(xt, zt) from m where v >= 0.85
  on conflict (a, b) do update set mirip = excluded.mirip, beda = excluded.beda;
  v_versi := public._versi_paket(p_tryout);
  select count(*), count(distinct tryout_id) into v_n, v_cakup from public.sidik_soal;
  insert into public.pindai_paket (tryout_id, versi, status, galat, dicakup, diperiksa_at) values (p_tryout, v_versi, 'selesai', null, v_n, now())
  on conflict (tryout_id) do update set versi = excluded.versi, status = 'selesai', galat = null, dicakup = excluded.dicakup, diperiksa_at = now();
  return json_build_object('status', 'selesai', 'soal_dibandingkan', v_n, 'paket_dibandingkan', v_cakup);
end $$;
create or replace function public.admin_pindai_gagal(p_tryout uuid, p_galat text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  insert into public.pindai_paket (tryout_id, status, galat, diperiksa_at) values (p_tryout, 'gagal', left(coalesce(p_galat, ''), 200), now())
  on conflict (tryout_id) do update set status = 'gagal', galat = excluded.galat, diperiksa_at = now();
end $$;

-- pasangan paket: identik dihitung satu lawan satu termasuk soal berulang; "mirip" dihitung terpisah dan tidak dicampur
create or replace function public._pasangan_paket(p_tryout uuid default null)
returns table (a uuid, b uuid, na int, nb int, sama int, urutan_beda int, konflik_kunci int, beda_bahas int, mirip int)
language sql stable security definer set search_path = public as $$
  with n as (select tryout_id, count(*)::int n from public.sidik_soal group by 1),
  g as (select tryout_id, sidik, count(*)::int n, array_agg(distinct urutan order by urutan) u, array_agg(distinct jawab order by jawab) j, array_agg(distinct bahas order by bahas) p from public.sidik_soal group by 1, 2),
  e as (select x.tryout_id a, y.tryout_id b, sum(least(x.n, y.n))::int sama, (sum(least(x.n, y.n)) filter (where not x.u && y.u))::int ub,
      (sum(least(x.n, y.n)) filter (where x.j <> y.j))::int kk, (sum(least(x.n, y.n)) filter (where x.p <> y.p))::int bb
    from g x join g y on y.sidik = x.sidik and x.tryout_id < y.tryout_id where p_tryout is null or p_tryout in (x.tryout_id, y.tryout_id) group by 1, 2),
  -- soal yang sudah punya pasangan identik di paket lawannya tidak dihitung lagi sebagai mirip
  m as (select least(x.tryout_id, y.tryout_id) a, greatest(x.tryout_id, y.tryout_id) b,
      least(count(distinct case when x.tryout_id < y.tryout_id then x.question_id else y.question_id end), count(distinct case when x.tryout_id < y.tryout_id then y.question_id else x.question_id end))::int mirip
    from public.soal_mirip s join public.sidik_soal x on x.question_id = s.a join public.sidik_soal y on y.question_id = s.b
    where x.tryout_id <> y.tryout_id and (p_tryout is null or p_tryout in (x.tryout_id, y.tryout_id))
      and not exists (select 1 from g where g.tryout_id = y.tryout_id and g.sidik = x.sidik) and not exists (select 1 from g where g.tryout_id = x.tryout_id and g.sidik = y.sidik) group by 1, 2)
  select coalesce(e.a, m.a), coalesce(e.b, m.b), na.n, nb.n, coalesce(e.sama, 0), coalesce(e.ub, 0), coalesce(e.kk, 0), coalesce(e.bb, 0), coalesce(m.mirip, 0)
  from e full join m on m.a = e.a and m.b = e.b join n na on na.tryout_id = coalesce(e.a, m.a) join n nb on nb.tryout_id = coalesce(e.b, m.b)
$$;

create or replace function public.admin_kesamaan(p_tryout uuid default null) returns json
language plpgsql security definer set search_path = public as $$
declare v json;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if p_tryout is not null then perform public._segarkan_sidik(p_tryout); end if;
  with t as materialized (select t.id, t.judul, t.program, t.tipe, t.aktif, t.mode_akses, public._versi_paket(t.id) versi, (select count(*)::int from public.questions q where q.tryout_id = t.id) n,
      (select count(*)::int from public.attempts a where a.tryout_id = t.id) dikerjakan from public.tryouts t),
  st as materialized (select t.*, p.galat, p.diperiksa_at, p.dicakup,
      case when t.n = 0 then 'kosong' when p.tryout_id is null or p.status = 'belum' then 'belum' when p.status = 'gagal' then 'gagal' when p.versi is distinct from t.versi then 'belum' else 'selesai' end status
    from t left join public.pindai_paket p on p.tryout_id = t.id),
  sg as materialized (select s.tryout_id, md5(string_agg(s.sidik, '' order by s.sidik)) sp, count(*) - count(distinct s.sidik) berulang from public.sidik_soal s group by 1),
  psg as materialized (select x.*, (select k.keputusan from public.keputusan_kemiripan k join st sa on sa.id = x.a join st sb on sb.id = x.b
        where k.a = x.a and k.b = x.b and k.versi_a = sa.versi and k.versi_b = sb.versi order by k.id desc limit 1) keputusan
    from public._pasangan_paket(p_tryout) x),
  kl as (select sg.sp, array_agg(st.id order by length(st.judul), st.judul) ids from sg join st on st.id = sg.tryout_id where p_tryout is null or sg.sp = (select sp from sg where tryout_id = p_tryout) group by 1 having count(*) > 1)
  select json_build_object(
    'paket', (select coalesce(json_agg(json_build_object('id', st.id, 'judul', st.judul, 'program', st.program, 'tipe', st.tipe, 'aktif', st.aktif, 'berbayar', st.mode_akses = 'berbayar', 'n', st.n, 'dikerjakan', st.dikerjakan,
        'status', st.status, 'galat', st.galat, 'diperiksa_at', st.diperiksa_at, 'berulang', coalesce(sg.berulang, 0)) order by st.program, st.tipe, length(st.judul), st.judul), '[]'::json)
      from st left join sg on sg.tryout_id = st.id where p_tryout is null or st.id = p_tryout or st.id in (select a from psg union select b from psg)),
    'kelompok', (select coalesce(json_agg(json_build_object('anggota', kl.ids, 'n', (select n from st where id = kl.ids[1]),
        'konflik_kunci', (select count(*) from psg where a = any(kl.ids) and b = any(kl.ids) and konflik_kunci > 0),
        'sah', not exists (select 1 from psg where a = any(kl.ids) and b = any(kl.ids) and keputusan is distinct from 'sah')) order by array_length(kl.ids, 1) desc), '[]'::json) from kl),
    'pasangan', (select coalesce(json_agg(json_build_object('a', a, 'b', b, 'na', na, 'nb', nb, 'sama', sama, 'urutan_beda', urutan_beda, 'konflik_kunci', konflik_kunci, 'beda_bahas', beda_bahas, 'mirip', mirip, 'keputusan', keputusan)
        order by konflik_kunci > 0 desc, sama desc, mirip desc), '[]'::json) from (select * from psg order by konflik_kunci > 0 desc, sama desc, mirip desc limit 1000) z),
    'pasangan_total', (select count(*) from psg)) into v;
  return v;
end $$;

-- isi dua paket berdampingan. Pasangan identik satu lawan satu, lalu yang mirip.
create or replace function public.admin_banding_paket(p_a uuid, p_b uuid) returns json
language plpgsql security definer set search_path = public as $$
declare v json;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  perform public._segarkan_sidik(p_a); perform public._segarkan_sidik(p_b);
  with x as (select s.*, q.nomor, row_number() over (partition by s.sidik order by q.nomor) r from public.sidik_soal s join public.questions q on q.id = s.question_id where s.tryout_id = p_a),
  y as (select s.*, q.nomor, row_number() over (partition by s.sidik order by q.nomor) r from public.sidik_soal s join public.questions q on q.id = s.question_id where s.tryout_id = p_b),
  i as (select x.question_id a, y.question_id b, 1.0 mirip, case when x.jawab <> y.jawab then 'kunci' when x.bahas <> y.bahas then 'pembahasan' when x.urutan <> y.urutan then 'urutan' else 'sama' end jenis
    from x join y on y.sidik = x.sidik and y.r = x.r),
  m0 as (select x.question_id a, y.question_id b, m.mirip, m.beda jenis, row_number() over (partition by x.question_id order by m.mirip desc, y.nomor) ra, row_number() over (partition by y.question_id order by m.mirip desc, x.nomor) rb
    from public.soal_mirip m join x on x.question_id in (m.a, m.b) join y on y.question_id in (m.a, m.b)
    where x.question_id not in (select a from i) and y.question_id not in (select b from i)),
  semua as (select a, b, mirip, jenis from i union all select a, b, mirip, jenis from m0 where ra = 1 and rb = 1)
  select json_build_object('a', p_a, 'b', p_b, 'cocok', coalesce(json_agg(json_build_object('mirip', s.mirip, 'jenis', s.jenis,
      'a', json_build_object('id', qa.id, 'nomor', qa.nomor, 'soal', qa.soal, 'opsi', qa.opsi, 'gambar', qa.gambar, 'kunci', qa.kunci, 'bobot', qa.bobot, 'pembahasan', qa.pembahasan),
      'b', json_build_object('id', qb.id, 'nomor', qb.nomor, 'soal', qb.soal, 'opsi', qb.opsi, 'gambar', qb.gambar, 'kunci', qb.kunci, 'bobot', qb.bobot, 'pembahasan', qb.pembahasan))
      order by array_position(array['kunci', 'negasi', 'angka', 'pembahasan', 'teks', 'urutan', 'sama'], s.jenis), qa.nomor), '[]'::json)) into v
  from semua s join public.questions qa on qa.id = s.a join public.questions qb on qb.id = s.b;
  return v;
end $$;

-- cek file sebelum import: di dalam file dan terhadap seluruh paket lain (paket hasil Salin ikut dibandingkan)
create or replace function public.admin_cek_kesamaan(p_tryout uuid, p_soal jsonb, p_rinci uuid default null) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare v_n int; v json;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  v_n := coalesce(jsonb_array_length(case when jsonb_typeof(p_soal) = 'array' then p_soal end), 0);
  if v_n = 0 then raise exception 'TIDAK_VALID'; end if;
  if v_n > 500 then raise exception 'TERLALU_BANYAK'; end if;
  if public._segarkan_sidik(null, 400) >= 400 then return json_build_object('status', 'lanjut'); end if;
  with f as materialized (select (e.i - 1)::int baris, x.* from jsonb_array_elements(p_soal) with ordinality e(q, i)
      cross join lateral public._sidik(e.q->>'soal', e.q->'opsi', e.q->>'gambar', e.q->>'kunci', case when jsonb_typeof(e.q->'bobot') = 'object' then e.q->'bobot' end, e.q->>'pembahasan') x),
  fr as (select f.*, row_number() over (partition by sidik order by baris) r from f),
  l as (select s.*, row_number() over (partition by s.tryout_id, s.sidik order by s.question_id) r from public.sidik_soal s where s.tryout_id is distinct from p_tryout and s.sidik in (select sidik from f)),
  i as (select fr.baris, l.tryout_id, l.question_id, 1.0 mirip, case when fr.jawab <> l.jawab then 'kunci' when fr.bahas <> l.bahas then 'pembahasan' when fr.urutan <> l.urutan then 'urutan' else 'sama' end jenis from fr join l on l.sidik = fr.sidik and l.r = fr.r),
  s as materialized (select question_id, sidik, unnest(sketsa) h from public.sidik_soal where tryout_id is distinct from p_tryout),
  umum as materialized (select h from s group by h having count(distinct sidik) > 60),
  kd as materialized (select fh.baris, zh.question_id from (select baris, sidik, unnest(sketsa) h from f) fh join s zh on zh.h = fh.h and zh.sidik <> fh.sidik where fh.h not in (select h from umum) group by 1, 2 having count(*) >= 2),
  m0 as materialized (select f.baris, z.tryout_id, z.question_id, round(similarity(z.teks, f.teks)::numeric, 2) mirip, public._beda_soal(z.teks, f.teks) jenis from kd join f on f.baris = kd.baris join public.sidik_soal z on z.question_id = kd.question_id
      where z.sidik <> f.sidik and length(f.teks) > 20 and length(z.teks) between length(f.teks) * 0.75 and length(f.teks) * 1.35 and similarity(z.teks, f.teks) >= 0.85),
  m1 as (select m0.*, row_number() over (partition by tryout_id, baris order by mirip desc, question_id) ra, row_number() over (partition by question_id order by mirip desc, baris) rb from m0
      where not exists (select 1 from i where i.tryout_id = m0.tryout_id and (i.baris = m0.baris or i.question_id = m0.question_id))),
  c as materialized (select * from i union all select baris, tryout_id, question_id, mirip, jenis from m1 where ra = 1 and rb = 1),
  p as (select tryout_id, count(*) filter (where mirip = 1 and jenis in ('sama', 'urutan', 'kunci', 'pembahasan'))::int sama, count(*) filter (where jenis = 'urutan')::int urutan_beda, count(*) filter (where jenis = 'kunci')::int konflik_kunci,
      count(*) filter (where jenis = 'pembahasan')::int beda_bahas, count(*) filter (where jenis in ('negasi', 'angka', 'teks'))::int mirip from c group by 1)
  select json_build_object('status', 'selesai', 'jumlah', v_n, 'soal_dibandingkan', (select count(*) from public.sidik_soal where tryout_id is distinct from p_tryout),
    'paket_dibandingkan', (select count(distinct tryout_id) from public.sidik_soal where tryout_id is distinct from p_tryout),
    'dalam_berkas', (select coalesce(json_agg(json_build_object('baris', b, 'beda_kunci', bk) order by b[1]), '[]'::json) from (select array_agg(baris order by baris) b, count(distinct jawab) > 1 bk from f group by sidik having count(*) > 1) z),
    'paket', (select coalesce(json_agg(json_build_object('tryout_id', t.id, 'judul', t.judul, 'program', t.program, 'tipe', t.tipe, 'aktif', t.aktif, 'jumlah_soal', j.n, 'sama', p.sama, 'mirip', p.mirip,
        'urutan_beda', p.urutan_beda, 'konflik_kunci', p.konflik_kunci, 'beda_bahas', p.beda_bahas, 'persen_file', floor(100.0 * p.sama / v_n), 'persen_paket', floor(100.0 * p.sama / greatest(j.n, 1)), 'identik', p.sama = v_n and p.sama = j.n)
        order by p.konflik_kunci > 0 desc, p.sama desc, p.mirip desc, length(t.judul), t.judul), '[]'::json)
      from p join public.tryouts t on t.id = p.tryout_id cross join lateral (select count(*)::int n from public.questions q where q.tryout_id = t.id) j),
    'rinci', case when p_rinci is null then null else (select coalesce(json_agg(json_build_object('baris', c.baris, 'mirip', c.mirip, 'jenis', c.jenis, 'id', q.id, 'nomor', q.nomor, 'soal', q.soal, 'opsi', q.opsi, 'gambar', q.gambar, 'kunci', q.kunci, 'bobot', q.bobot, 'pembahasan', q.pembahasan)
        order by array_position(array['kunci', 'negasi', 'angka', 'pembahasan', 'teks', 'urutan', 'sama'], c.jenis), c.baris), '[]'::json) from c join public.questions q on q.id = c.question_id where c.tryout_id = p_rinci) end) into v;
  return v;
end $$;

-- keputusan berlaku untuk versi isi yang ditinjau; isi berubah = perlu ditinjau lagi
create or replace function public.admin_putuskan_kesamaan(p_a uuid, p_b uuid, p_keputusan text, p_alasan text, p_ulang uuid default null) returns void
language plpgsql security definer set search_path = public as $$
declare a uuid := least(p_a, p_b); b uuid := greatest(p_a, p_b);
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if p_keputusan not in ('sah', 'draf') or a = b or (p_ulang is not null and (p_keputusan <> 'sah' or p_ulang not in (a, b))) then raise exception 'TIDAK_VALID'; end if;
  if length(btrim(coalesce(p_alasan, ''))) < 5 then raise exception 'ALASAN_WAJIB'; end if;
  insert into public.keputusan_kemiripan (a, b, versi_a, versi_b, keputusan, alasan, ulang, oleh) values (a, b, public._versi_paket(a), public._versi_paket(b), p_keputusan, btrim(p_alasan), p_ulang, auth.uid());
  perform public._catat('putusan_kesamaan', 'tryout:' || a, jsonb_build_object('dengan', b, 'keputusan', p_keputusan), btrim(p_alasan));
end $$;

-- data tambahan katalog peserta: paket yang punya voucher dan masih bisa ditukar (jenis paketnya dibaca dari mode_akses), dan label latihan ulang. Tidak memuat kode, kuota, atau isi soal.
create or replace function public.katalog_tambahan() returns json
language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'BELUM_LOGIN'; end if;
  return json_build_object(
    'voucher', coalesce((select json_agg(json_build_object('tryout_id', x.tryout_id, 'sampai', x.sampai)) from (
      select v.tryout_id, case when bool_or(v.berlaku_sampai is null) then null else max(v.berlaku_sampai) end as sampai
      from public.vouchers v join public.tryouts t on t.id = v.tryout_id
      where t.aktif and v.aktif
        and (v.mulai_berlaku is null or v.mulai_berlaku <= now()) and (v.berlaku_sampai is null or v.berlaku_sampai > now())
        and (v.kuota is null or v.terpakai < v.kuota) and (not t.pakai_jadwal or t.selesai is null or t.selesai > now())
      group by v.tryout_id) x), '[]'::json),
    'ulang', coalesce((select json_agg(json_build_object('tryout_id', y.ulang, 'asal', y.asal)) from (
      select distinct on (k.ulang) k.ulang, case when o.aktif then o.judul end asal
      from public.keputusan_kemiripan k join public.tryouts t on t.id = k.ulang and t.aktif join public.tryouts o on o.id = case when k.a = k.ulang then k.b else k.a end
      where k.keputusan = 'sah' and k.versi_a = public._versi_paket(k.a) and k.versi_b = public._versi_paket(k.b)
        and not exists (select 1 from public.keputusan_kemiripan n where n.a = k.a and n.b = k.b and n.id > k.id)
      order by k.ulang, k.id desc) y), '[]'::json));
end $$;

-- =====================================================================
-- 4. KLASIFIKASI: jejak keputusan (satu baris per simpan, tanpa isi soal)
-- =====================================================================
create or replace function public.admin_catat_klasifikasi(p_tryout uuid, p_versi text, p_ringkas jsonb) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if length(coalesce(p_ringkas, '{}'::jsonb)::text) > 60000 then raise exception 'TERLALU_BANYAK'; end if;
  perform public._catat('klasifikasi_soal', 'tryout:' || p_tryout, jsonb_build_object('versi_aturan', left(p_versi, 40)) || coalesce(p_ringkas, '{}'::jsonb), null);
end $$;

-- =====================================================================
-- 5. KOTAK MASUK PRIORITAS
-- =====================================================================
create table if not exists public.kasus_admin (
  kunci text primary key check (length(kunci) <= 160), status text not null default 'baru' check (status in ('baru', 'diproses', 'selesai')),
  pemilik uuid references public.profiles(id) on delete set null, sidik text, diubah_oleh uuid, diubah_at timestamptz not null default now()
);
alter table public.kasus_admin enable row level security;
revoke all on public.kasus_admin from anon, authenticated;

create or replace function public._kasus_sumber() returns table (kunci text, jenis text, tingkat int, judul text, rincian text, jumlah int, terdampak int, tenggat timestamptz, waktu timestamptz, tab text, ref text, sidik text)
language sql stable security definer set search_path = public as $$
  with acara as (select t.id, t.judul, t.aktif, case when t.pakai_jadwal and t.mulai > now() then t.mulai end tenggat, (select count(*)::int from public.attempts a where a.tryout_id = t.id and a.status <> 'diarsipkan') peserta from public.tryouts t)
  -- laporan soal digabung per nomor soal
  select 'laporan:' || l.tryout_id || ':' || l.nomor, 'laporan', case when bool_or(l.jenis = 'kunci') or count(distinct l.user_id) >= 3 then 1 else 2 end,
    'Laporan soal no. ' || l.nomor, a.judul, count(*)::int, a.peserta, a.tenggat, max(l.dibuat), 'tLaporan', l.tryout_id::text, count(*)::text
  from public.laporan_soal l join acara a on a.id = l.tryout_id where l.status <> 'selesai' group by l.tryout_id, l.nomor, a.judul, a.peserta, a.tenggat
  union all
  -- kelompok paket identik yang ada paket tayangnya: satu kasus per kelompok
  select 'identik:' || k.sp, 'kesamaan', 1, k.n || ' paket berisi soal yang sama', k.nama, k.n::int, k.peserta::int, k.tenggat, k.waktu, 'tMutu', '', k.sp
  from (select s.sp, count(*) n, string_agg(a.judul, ', ' order by length(a.judul), a.judul) nama, sum(a.peserta) peserta, min(a.tenggat) tenggat, max(p.diperiksa_at) waktu, array_agg(a.id) ids, bool_or(a.aktif) tayang
    from (select tryout_id, md5(string_agg(sidik, '' order by sidik)) sp from public.sidik_soal group by 1) s join acara a on a.id = s.tryout_id left join public.pindai_paket p on p.tryout_id = a.id group by 1 having count(*) > 1) k
  where k.tayang and exists (select 1 from unnest(k.ids) x, unnest(k.ids) y where x < y and not exists (select 1 from public.keputusan_kemiripan d where d.a = x and d.b = y and d.keputusan = 'sah' and d.versi_a = public._versi_paket(x) and d.versi_b = public._versi_paket(y)))
  union all
  select 'konflik:' || x.sidik, 'kesamaan', 1, 'Soal sama, kunci berbeda', x.nama, x.n::int, x.peserta::int, x.tenggat, null, 'tMutu', '', x.j
  from (select s.sidik, count(distinct s.tryout_id) n, string_agg(distinct a.judul || ' no. ' || q.nomor, ', ') nama, max(a.peserta) peserta, min(a.tenggat) tenggat, md5(string_agg(distinct s.jawab, '')) j
    from public.sidik_soal s join public.questions q on q.id = s.question_id join acara a on a.id = s.tryout_id group by 1 having count(distinct s.jawab) > 1 and bool_or(a.aktif)) x
  union all
  select 'pindai:' || p.tryout_id, 'kesamaan', 2, 'Pemeriksaan kesamaan gagal', a.judul, 1, a.peserta, a.tenggat, p.diperiksa_at, 'tMutu', p.tryout_id::text, p.diperiksa_at::text from public.pindai_paket p join acara a on a.id = p.tryout_id where p.status = 'gagal'
  union all
  -- rumpun yang perlu dicek digabung per paket
  select 'rumpun:' || q.tryout_id, 'klasifikasi', 3, count(*) || ' soal perlu dicek rumpunnya', a.judul, count(*)::int, a.peserta, a.tenggat, max(k.diubah_at), 'tSoal', q.tryout_id::text, count(*)::text
  from public.klasifikasi k join public.questions q on q.id = k.question_id join acara a on a.id = q.tryout_id where k.status = 'perlu_dicek' group by q.tryout_id, a.judul, a.peserta, a.tenggat
  union all
  select 'materi:' || m.id, 'klasifikasi', 3, 'Rumpun materi perlu dicek', m.judul, 1, 0, null, k.diubah_at, 'tMateri', m.id::text, k.taksonomi_id from public.klasifikasi k join public.learning_materials m on m.id = k.material_id where k.status = 'perlu_dicek' and m.status = 'published'
  union all
  select 'tgulasan:' || n.status, 'telegram', 2, count(*) || case n.status when 'gagal' then ' notifikasi ulasan gagal' else ' notifikasi ulasan perlu verifikasi' end, coalesce(max(n.galat), ''), count(*)::int, 0, null, max(n.dibuat), 'tUlasan', '', max(n.dibuat)::text
  from public.notif_ulasan n where n.status in ('gagal', 'verifikasi') group by n.status
  union all
  select 'tg:' || n.jenis, 'telegram', 2, count(*) || ' pesan Telegram gagal (7 hari)', coalesce(max(n.galat), ''), count(*)::int, 0, null, max(n.dibuat), 'tLive', '', max(n.id)::text
  from public.notif_telegram n where n.status = 'gagal' and n.dibuat > now() - interval '7 days' and n.jenis not in ('uji', 'cari_grup') group by n.jenis
  union all
  select 'sesi:' || w.id, 'sesi', 1, case w.jenis when 'submit' then 'Pengiriman jawaban perlu diperiksa' else 'Koneksi peserta terputus' end, a.judul, 1, 1, at.batas, w.dibuat, 'tLive', w.attempt_id::text, coalesce(w.mendesak_at, w.dibuat)::text
  from public.live_peringatan w join public.attempts at on at.id = w.attempt_id join acara a on a.id = at.tryout_id where w.selesai_at is null and w.ditangani_at is null
$$;
create or replace function public.admin_kotak_masuk() returns json
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  return json_build_object(
    'kasus', (select coalesce(json_agg(z order by z.tingkat, z.tenggat nulls last, z.terdampak desc, z.jumlah desc, z.waktu desc nulls last), '[]'::json) from (
      select s.kunci, s.jenis, s.tingkat, s.judul, s.rincian, s.jumlah, s.terdampak, s.tenggat, s.waktu, s.tab, s.ref, s.sidik, k.pemilik, k.diubah_at,
        -- sumber berubah setelah ditandai selesai: kasus terbuka lagi
        case when k.status = 'selesai' and k.sidik is distinct from s.sidik then 'baru' else coalesce(k.status, 'baru') end status
      from public._kasus_sumber() s left join public.kasus_admin k on k.kunci = s.kunci) z),
    'admin', (select coalesce(json_agg(json_build_object('id', p.id, 'nama', coalesce(nullif(btrim(p.nama), ''), 'Admin')) order by p.nama), '[]'::json) from public.profiles p
      where coalesce(p.is_admin, false) or exists (select 1 from public.user_roles r where r.user_id = p.id and r.role = 'admin')));
end $$;
create or replace function public.admin_kasus_atur(p_kunci text, p_status text, p_pemilik uuid default null) returns void
language plpgsql security definer set search_path = public as $$
declare v text;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if p_status not in ('baru', 'diproses', 'selesai') then raise exception 'TIDAK_VALID'; end if;
  select s.sidik into v from public._kasus_sumber() s where s.kunci = p_kunci;
  if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  if p_pemilik is not null and not exists (select 1 from public.profiles p where p.id = p_pemilik and (coalesce(p.is_admin, false) or exists (select 1 from public.user_roles r where r.user_id = p.id and r.role = 'admin'))) then raise exception 'TIDAK_VALID'; end if;
  insert into public.kasus_admin (kunci, status, pemilik, sidik, diubah_oleh) values (p_kunci, p_status, p_pemilik, v, auth.uid())
  on conflict (kunci) do update set status = excluded.status, pemilik = excluded.pemilik, sidik = excluded.sidik, diubah_oleh = excluded.diubah_oleh, diubah_at = now();
  perform public._catat('atur_kasus', 'kasus:' || p_kunci, jsonb_build_object('status', p_status), null);
end $$;

-- =====================================================================
-- 6. KESIAPAN ACARA DAN SALIN PENGATURAN
-- =====================================================================
create or replace function public.admin_kesiapan(p_tryout uuid) returns json
language plpgsql stable security definer set search_path = public as $$
declare t public.tryouts; r jsonb := '[]'::jsonb; n int; x int; y int; v record; h text;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  select * into t from public.tryouts where id = p_tryout; if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  select count(*) into n from public.questions where tryout_id = t.id;
  -- jadwal
  if not t.pakai_jadwal then r := r || jsonb_build_object('k', 'Jadwal', 's', 'siap', 'a', 'Tanpa jadwal, bisa dikerjakan kapan saja.', 'ke', 'paket');
  elsif t.mulai is null or t.selesai is null or t.selesai <= t.mulai then r := r || jsonb_build_object('k', 'Jadwal', 's', 'hambat', 'a', 'Waktu dibuka atau ditutup belum benar.', 'ke', 'paket');
  else
    h := to_char(t.mulai at time zone 'Asia/Jakarta', 'DD-MM-YYYY HH24.MI') || ' sampai ' || to_char(t.selesai at time zone 'Asia/Jakarta', 'DD-MM-YYYY HH24.MI') || ' WIB';
    r := r || jsonb_build_object('k', 'Jadwal', 's', case when t.selesai < now() then 'hambat' when t.selesai - t.mulai < make_interval(mins => t.durasi_menit) then 'peringatan' else 'siap' end,
      'a', h || case when t.selesai < now() then '. Waktunya sudah lewat.' when t.selesai - t.mulai < make_interval(mins => t.durasi_menit) then '. Lebih pendek dari durasi ujian.' else '.' end, 'ke', 'paket');
  end if;
  r := r || jsonb_build_object('k', 'Status tayang', 's', case when t.aktif then 'siap' else 'peringatan' end, 'a', case when t.aktif then 'Tampil ke peserta.' else 'Masih disembunyikan dari peserta.' end, 'ke', 'paket');
  -- soal
  r := r || jsonb_build_object('k', 'Jumlah soal', 's', case when n = 0 then 'hambat' when t.program = 'SKD' and t.tipe = 'FULL' and n <> 110 then 'peringatan' else 'siap' end,
    'a', case when n = 0 then 'Paket belum punya soal.' when t.program = 'SKD' and t.tipe = 'FULL' and n <> 110 then n || ' soal, sedangkan simulasi SKD lengkap 110 soal.' else n || ' soal, ' || t.durasi_menit || ' menit.' end, 'ke', 'soal');
  if n > 0 then
    select count(*) into x from public.questions q where q.tryout_id = t.id and (case when q.bobot is not null and q.bobot <> '{}'::jsonb
        then exists (select 1 from jsonb_each_text(q.opsi) o where btrim(coalesce(o.value, '')) <> '' and not q.bobot ? o.key) else coalesce(btrim(q.opsi->>q.kunci), '') = '' or q.subtes = 'TKP' end);
    r := r || jsonb_build_object('k', 'Kunci dan bobot', 's', case when x > 0 then 'hambat' else 'siap' end, 'a', case when x > 0 then x || ' soal belum punya kunci atau bobot yang lengkap.' else 'Semua soal punya kunci atau bobot.' end, 'ke', 'soal');
    select count(*) into x from public.questions q where q.tryout_id = t.id and coalesce(btrim(q.pembahasan), '') = '';
    r := r || jsonb_build_object('k', 'Pembahasan', 's', case when x > 0 then 'peringatan' else 'siap' end, 'a', case when x > 0 then x || ' soal belum punya pembahasan.' else 'Semua soal punya pembahasan.' end, 'ke', 'soal');
    begin
      select count(*) filter (where c->>'masalah' <> 'link_luar'), count(*) into x, y from public.questions q cross join lateral (select public._cek_gambar(q.gambar)::jsonb c) z where q.tryout_id = t.id and coalesce(btrim(q.gambar), '') <> '' and c->>'masalah' is not null;
      r := r || jsonb_build_object('k', 'File gambar', 's', case when x > 0 then 'hambat' when y > 0 then 'peringatan' else 'siap' end, 'a', case when x > 0 then x || ' gambar tidak ditemukan atau tidak bisa dibuka.' when y > 0 then y || ' gambar memakai link di luar Storage.' else 'Tidak ada file gambar yang hilang.' end, 'ke', 'soal');
    exception when others then r := r || jsonb_build_object('k', 'File gambar', 's', 'belum', 'a', 'Belum bisa diperiksa.', 'ke', 'soal');
    end;
    if t.program = 'SKB' then
      select count(*) filter (where k.id is null), count(*) filter (where k.status = 'perlu_dicek') into x, y from public.questions q left join public.klasifikasi k on k.question_id = q.id where q.tryout_id = t.id;
      r := r || jsonb_build_object('k', 'Kaitan ke materi', 's', case when x = n then 'belum' when x + y > 0 then 'peringatan' else 'siap' end,
        'a', case when x = n then 'Rumpun soal belum disimpan.' when x + y > 0 then x || ' soal belum punya rumpun, ' || y || ' perlu dicek.' else 'Semua soal sudah punya rumpun.' end, 'ke', 'soal');
    else r := r || jsonb_build_object('k', 'Kaitan ke materi', 's', case when exists (select 1 from public.questions where tryout_id = t.id and coalesce(btrim(topik), '') = '') then 'peringatan' else 'siap' end,
        'a', case when exists (select 1 from public.questions where tryout_id = t.id and coalesce(btrim(topik), '') = '') then 'Ada soal tanpa topik.' else 'Semua soal punya topik.' end, 'ke', 'soal');
    end if;
    -- kesamaan: memakai hasil pindai yang sudah ada
    select case when p.status = 'selesai' and p.versi = public._versi_paket(t.id) then 'ok' when p.status = 'gagal' then 'gagal' else 'belum' end st into h from (select 1) z left join public.pindai_paket p on p.tryout_id = t.id;
    if h <> 'ok' then r := r || jsonb_build_object('k', 'Kesamaan soal', 's', case when h = 'gagal' then 'hambat' else 'belum' end, 'a', case when h = 'gagal' then 'Pemeriksaan terakhir gagal. Coba lagi.' else 'Belum diperiksa, atau soal berubah setelah diperiksa.' end, 'ke', 'mutu');
    else
      select count(*) - count(distinct sidik) into x from public.sidik_soal where tryout_id = t.id;
      select p.*, o.judul into v from public._pasangan_paket(t.id) p join public.tryouts o on o.id = case when p.a = t.id then p.b else p.a end
        where not exists (select 1 from public.keputusan_kemiripan d where d.a = p.a and d.b = p.b and d.keputusan = 'sah' and d.versi_a = public._versi_paket(p.a) and d.versi_b = public._versi_paket(p.b))
        order by p.konflik_kunci > 0 desc, p.sama desc limit 1;
      r := r || jsonb_build_object('k', 'Kesamaan soal', 's', case when v.sama is not null and (v.konflik_kunci > 0 or v.sama * 2 >= n) then 'hambat' when coalesce(v.sama, 0) + coalesce(v.mirip, 0) + x > 0 then 'peringatan' else 'siap' end,
        'a', case when v.konflik_kunci > 0 then v.konflik_kunci || ' soal sama dengan ' || v.judul || ' tetapi kuncinya berbeda.' when coalesce(v.sama, 0) + coalesce(v.mirip, 0) > 0 then v.sama || ' dari ' || n || ' soal sama, ' || v.mirip || ' mirip dengan ' || v.judul || '.'
          when x > 0 then x || ' soal berulang di paket ini.' else 'Tidak ditemukan kesamaan.' end || case when x > 0 and coalesce(v.sama, 0) + coalesce(v.mirip, 0) > 0 then ' ' || x || ' soal berulang di paket ini.' else '' end, 'ke', 'mutu');
    end if;
  end if;
  -- akses
  if t.mode_akses = 'voucher' then
    select count(*) jml, coalesce(bool_or(kuota is null), false) bebas, coalesce(sum(greatest(kuota - terpakai, 0)), 0) sisa, bool_or(berlaku_sampai is null) selalu, max(berlaku_sampai) akhir into v
      from public.vouchers where tryout_id = t.id and aktif and (berlaku_sampai is null or berlaku_sampai > now()) and (kuota is null or terpakai < kuota);
    r := r || jsonb_build_object('k', 'Voucher', 's', case when v.jml = 0 then 'hambat' when t.pakai_jadwal and not v.selalu and v.akhir < t.mulai then 'peringatan' else 'siap' end,
      'a', case when v.jml = 0 then 'Belum ada kode aktif untuk paket ini.' else v.jml || ' kode aktif, ' || case when v.bebas then 'kuota tidak dibatasi' else 'sisa kuota ' || v.sisa end || case when t.pakai_jadwal and not v.selalu and v.akhir < t.mulai then '. Kode habis masa berlakunya sebelum acara dibuka.' else '.' end end, 'ke', 'voucher');
  elsif t.mode_akses = 'berbayar' then r := r || jsonb_build_object('k', 'Akses', 's', 'siap', 'a', 'Berbayar. Peserta melihat tombol Buka akses.', 'ke', 'paket');
  else r := r || jsonb_build_object('k', 'Akses', 's', 'siap', 'a', 'Gratis untuk semua peserta yang login.', 'ke', 'paket');
  end if;
  return json_build_object('id', t.id, 'judul', t.judul, 'program', t.program, 'tipe', t.tipe, 'aktif', t.aktif, 'periksa', r);
end $$;

create or replace function public.admin_salin_acara(p_tryout uuid, p_judul text) returns uuid
language plpgsql security definer set search_path = public as $$
declare t public.tryouts; v uuid := gen_random_uuid();
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  if length(btrim(coalesce(p_judul, ''))) < 3 then raise exception 'JUDUL_WAJIB'; end if;
  select * into t from public.tryouts where id = p_tryout; if not found then raise exception 'TIDAK_DITEMUKAN'; end if;
  insert into public.tryouts (id, judul, deskripsi, instruksi, program, tipe, jenis, mode_akses, perlu_voucher, pakai_jadwal, mulai, selesai, pengumuman, mode_ranking, durasi_menit, aktif,
    nilai_benar, nilai_salah, pg_twk, pg_tiu, pg_tkp, pg_total, pg_rinci, acak_soal, acak_opsi, pembahasan)
  values (v, btrim(p_judul), t.deskripsi, t.instruksi, t.program, t.tipe, t.jenis, t.mode_akses, t.perlu_voucher, t.pakai_jadwal, t.mulai, t.selesai, t.pengumuman, t.mode_ranking, t.durasi_menit, false,
    t.nilai_benar, t.nilai_salah, t.pg_twk, t.pg_tiu, t.pg_tkp, t.pg_total, t.pg_rinci, t.acak_soal, t.acak_opsi, t.pembahasan);
  perform public._catat('salin_acara', 'tryout:' || v, jsonb_build_object('dari', p_tryout, 'judul_asal', t.judul, 'judul', btrim(p_judul)), null);
  return v;
end $$;

-- =====================================================================
-- 7. IZIN: fungsi admin memeriksa peran di dalamnya; fungsi bantu tidak bisa dipanggil dari browser
-- =====================================================================
do $$ declare f text; begin
  for f in select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname in
    ('_bersihkan_komentar', '_teks_ulasan', '_ulasan_antre', 'ulasan_tg_proses', '_norma_soal', '_kunci_gambar', '_negasi', '_angka', '_sketsa', '_sidik', '_segarkan_sidik', '_versi_paket', '_beda_soal', '_pasangan_paket', '_kasus_sumber') loop
    execute 'revoke all on function ' || f || ' from public, anon, authenticated'; end loop;
  for f in select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname in
    ('katalog_tambahan', 'admin_ulasan_kirim', 'admin_ulasan_kirim_ulang', 'admin_ulasan_kirim_atur', 'admin_pindai_paket', 'admin_pindai_gagal', 'admin_kesamaan', 'admin_banding_paket', 'admin_cek_kesamaan', 'admin_putuskan_kesamaan',
     'admin_catat_klasifikasi', 'admin_kotak_masuk', 'admin_kasus_atur', 'admin_kesiapan', 'admin_salin_acara') loop
    execute 'revoke all on function ' || f || ' from public, anon'; execute 'grant execute on function ' || f || ' to authenticated'; end loop;
end $$;
notify pgrst, 'reload schema';
commit;
