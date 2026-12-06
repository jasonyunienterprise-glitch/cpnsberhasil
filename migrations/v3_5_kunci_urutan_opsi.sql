-- ============================================================
--  CPNS BERHASIL — Migrasi v3.5: pilihan jawaban tidak diacak
--  pada soal yang urutannya penting.
--
--  Saat "Acak urutan opsi jawaban" aktif, soal berikut TETAP A–E:
--   • soal yang punya gambar (huruf pilihan sering ada di gambar);
--   • soal yang pilihannya menyebut huruf/pilihan lain, misalnya
--     "Pilihan A", "A dan B benar", "B, C, D", "Semua benar",
--     "Semua jawaban salah", "Tidak ada yang benar".
--  Soal lain tetap diacak seperti biasa. Penilaian tidak berubah.
--  Aman dijalankan ulang.
-- ============================================================

create or replace function public._opsi_tetap(p_gambar text, p_opsi jsonb)
returns boolean language sql immutable set search_path = public as $$
  select coalesce(nullif(trim(p_gambar), ''), '') <> ''
      or exists (
        select 1 from jsonb_each_text(coalesce(p_opsi, '{}'::jsonb)) o(k, v)
        where v ~* '^\s*(pilihan|opsi|jawaban)\s+[a-e]\s*[.)]?\s*$'               -- "Pilihan A"
           or v ~  '\m[A-E]\M\s*(,|dan|atau|&|serta)\s*\m[A-E]\M'             -- "A dan B", "B, C"
           or v ~* '\msemua(nya)?\s+(jawaban\s+|pilihan\s+|opsi\s+|pernyataan\s+)?(di\s+atas\s+)?(benar|salah)\M'
           or v ~* '\mtidak\s+ada\s+(jawaban\s+|pilihan\s+)?yang\s+(benar|tepat|salah)\M'
      )
$$;

-- Saat ujian dimulai, buang urutan acak untuk soal yang harus tetap A–E.
create or replace function public._kunci_urutan_opsi()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.urutan_opsi is not null and jsonb_typeof(new.urutan_opsi) = 'object' then
    select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb) into new.urutan_opsi
    from jsonb_each(new.urutan_opsi) e
    join public.questions q on q.id::text = e.key
    where not public._opsi_tetap(q.gambar, q.opsi);
  end if;
  return new;
end $$;

drop trigger if exists attempts_kunci_urutan_opsi on public.attempts;
create trigger attempts_kunci_urutan_opsi before insert on public.attempts
  for each row execute function public._kunci_urutan_opsi();

-- Rapikan ujian yang SUDAH SELESAI supaya halaman pembahasan memakai huruf asli.
-- Ujian yang sedang berjalan tidak diubah agar huruf tidak berubah di tengah ujian.
update public.attempts a
set urutan_opsi = (
  select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb)
  from jsonb_each(a.urutan_opsi) e
  join public.questions q on q.id::text = e.key
  where not public._opsi_tetap(q.gambar, q.opsi))
where a.selesai is not null
  and a.urutan_opsi is not null and jsonb_typeof(a.urutan_opsi) = 'object'
  and exists (select 1 from jsonb_object_keys(a.urutan_opsi) k
              join public.questions q on q.id::text = k
              where public._opsi_tetap(q.gambar, q.opsi));
