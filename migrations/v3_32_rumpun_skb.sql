-- v3.32 RUMPUN DAN TOPIK SKB HUKUM
-- Aman dijalankan ulang. Butuh v3_fondasi.
-- Hanya MENAMBAH dua tabel dan tiga fungsi. Tidak mengubah soal, kunci, kategori lama, skor, ranking, atau akses.
--   1. taksonomi   : daftar rumpun dan topik, dipakai bersama oleh materi, paket, dan soal.
--   2. klasifikasi : penghubung ke materi, paket, atau soal. Kategori materi lama tetap menentukan akses.
--   3. Pemetaan awal semua paket dan materi SKB menurut isinya (dibaca dari data audit).
-- Rollback: jalankan v3_32_batal.sql. Halaman kembali ke pengelompokan lama.
begin;

create table if not exists public.taksonomi (
  id      text primary key check (id ~ '^[a-z-]+(/[a-z-]+)?$'),
  program text not null check (program in ('SKD', 'SKB')),
  induk   text references public.taksonomi(id) on delete restrict,   -- kosong = rumpun
  nama    text not null check (length(nama) between 3 and 80),
  urutan  int  not null default 0
);
create table if not exists public.klasifikasi (
  id           bigint generated always as identity primary key,
  taksonomi_id text not null references public.taksonomi(id) on delete restrict,
  tryout_id    uuid unique references public.tryouts(id) on delete cascade,
  material_id  uuid unique references public.learning_materials(id) on delete cascade,
  question_id  uuid unique references public.questions(id) on delete cascade,
  status       text not null default 'otomatis' check (status in ('otomatis', 'perlu_dicek', 'dicek')),
  diubah_at    timestamptz not null default now(),
  check (num_nonnulls(tryout_id, material_id, question_id) = 1)
);
create index if not exists klasifikasi_taksonomi on public.klasifikasi (taksonomi_id);

alter table public.taksonomi enable row level security;
alter table public.klasifikasi enable row level security;
revoke all on public.taksonomi, public.klasifikasi from public, anon, authenticated;
grant select on public.taksonomi, public.klasifikasi to authenticated;
drop policy if exists taksonomi_admin on public.taksonomi;
create policy taksonomi_admin on public.taksonomi for select to authenticated using (public.is_admin());
drop policy if exists klasifikasi_admin on public.klasifikasi;
create policy klasifikasi_admin on public.klasifikasi for select to authenticated using (public.is_admin());

insert into public.taksonomi (id, program, induk, nama, urutan) values
  ('pengantar', 'SKB', null, 'Pengantar dan Teori Hukum', 10),
  ('pengantar/pih', 'SKB', 'pengantar', 'Pengantar Ilmu Hukum', 1),
  ('pengantar/norma', 'SKB', 'pengantar', 'Norma dan Asas Hukum', 2),
  ('pengantar/phi', 'SKB', 'pengantar', 'Sistem Hukum Indonesia', 3),
  ('pengantar/sumber', 'SKB', 'pengantar', 'Sumber Hukum dan Peraturan Perundang-undangan', 4),
  ('htn', 'SKB', null, 'Hukum Tata Negara', 20),
  ('htn/konstitusi', 'SKB', 'htn', 'Konstitusi dan Lembaga Negara', 1),
  ('htn/ham', 'SKB', 'htn', 'Hak Asasi Manusia dan Kewarganegaraan', 2),
  ('peradilan', 'SKB', null, 'Kekuasaan Kehakiman dan Peradilan', 30),
  ('peradilan/asas', 'SKB', 'peradilan', 'Asas Kekuasaan Kehakiman', 1),
  ('peradilan/ma', 'SKB', 'peradilan', 'Mahkamah Agung', 2),
  ('peradilan/mk-ky', 'SKB', 'peradilan', 'Mahkamah Konstitusi dan Komisi Yudisial', 3),
  ('peradilan/umum', 'SKB', 'peradilan', 'Peradilan Umum', 4),
  ('peradilan/agama', 'SKB', 'peradilan', 'Peradilan Agama', 5),
  ('peradilan/tun', 'SKB', 'peradilan', 'Peradilan Tata Usaha Negara', 6),
  ('peradilan/militer', 'SKB', 'peradilan', 'Peradilan Militer', 7),
  ('peradilan/khusus', 'SKB', 'peradilan', 'Pengadilan Khusus', 8),
  ('peradilan/administrasi', 'SKB', 'peradilan', 'Administrasi Perkara dan Persidangan Elektronik', 9),
  ('peradilan/profesi', 'SKB', 'peradilan', 'Kejaksaan dan Profesi Hakim', 10),
  ('han', 'SKB', null, 'Hukum Administrasi Negara', 40),
  ('han/pemerintahan', 'SKB', 'han', 'Hukum Tata Pemerintahan', 1),
  ('han/aupb', 'SKB', 'han', 'Asas-Asas Umum Pemerintahan yang Baik', 2),
  ('pidana', 'SKB', null, 'Hukum Pidana', 50),
  ('pidana/asas', 'SKB', 'pidana', 'Asas dan Ruang Lingkup', 1),
  ('pidana/pertanggungjawaban', 'SKB', 'pidana', 'Pertanggungjawaban, Percobaan, dan Penyertaan', 2),
  ('pidana/pemidanaan', 'SKB', 'pidana', 'Pidana dan Pemidanaan', 3),
  ('pidana/kuhp', 'SKB', 'pidana', 'KUHP Nasional', 4),
  ('pidana/khusus', 'SKB', 'pidana', 'Tindak Pidana Khusus', 5),
  ('pidana/kriminologi', 'SKB', 'pidana', 'Kriminologi', 6),
  ('acara-pidana', 'SKB', null, 'Hukum Acara Pidana', 60),
  ('acara-pidana/asas', 'SKB', 'acara-pidana', 'Asas Hukum Acara Pidana', 1),
  ('acara-pidana/penyidikan', 'SKB', 'acara-pidana', 'Penyelidikan dan Penyidikan', 2),
  ('acara-pidana/penahanan', 'SKB', 'acara-pidana', 'Penahanan', 3),
  ('acara-pidana/praperadilan', 'SKB', 'acara-pidana', 'Praperadilan', 4),
  ('acara-pidana/pemeriksaan', 'SKB', 'acara-pidana', 'Dakwaan, Pembuktian, dan Putusan', 5),
  ('acara-pidana/upaya-hukum', 'SKB', 'acara-pidana', 'Upaya Hukum dan Pelaksanaan Putusan', 6),
  ('acara-pidana/anak', 'SKB', 'acara-pidana', 'Peradilan Pidana Anak', 7),
  ('perdata', 'SKB', null, 'Hukum Perdata', 70),
  ('perdata/perikatan', 'SKB', 'perdata', 'Perikatan dan Perbuatan Melawan Hukum', 1),
  ('perdata/jaminan', 'SKB', 'perdata', 'Hukum Jaminan', 2),
  ('perdata/orang', 'SKB', 'perdata', 'Orang, Keluarga, dan Waris Perdata', 3),
  ('perdata/benda', 'SKB', 'perdata', 'Hukum Kebendaan', 4),
  ('acara-perdata', 'SKB', null, 'Hukum Acara Perdata', 80),
  ('acara-perdata/gugatan', 'SKB', 'acara-perdata', 'Gugatan dan Jawaban', 1),
  ('acara-perdata/mediasi', 'SKB', 'acara-perdata', 'Mediasi dan Perdamaian', 2),
  ('acara-perdata/pembuktian', 'SKB', 'acara-perdata', 'Pembuktian Perdata', 3),
  ('acara-perdata/putusan', 'SKB', 'acara-perdata', 'Putusan, Sita, Eksekusi, dan Upaya Hukum', 4),
  ('islam', 'SKB', null, 'Hukum Islam', 90),
  ('islam/perkawinan', 'SKB', 'islam', 'Perkawinan dan Talak', 1),
  ('islam/waris', 'SKB', 'islam', 'Waris, Wasiat, dan Hibah', 2),
  ('islam/ekonomi', 'SKB', 'islam', 'Ekonomi Syariah dan Wakaf', 3),
  ('islam/jinayat', 'SKB', 'islam', 'Hukum Jinayat', 4),
  ('islam/fikih', 'SKB', 'islam', 'Fikih dan Ushul Fikih', 5),
  ('islam/falak', 'SKB', 'islam', 'Hisab dan Rukyat', 6),
  ('islam/bahasa-arab', 'SKB', 'islam', 'Bahasa Arab Hukum', 7),
  ('sektoral', 'SKB', null, 'Hukum Khusus dan Sektoral', 100),
  ('sektoral/agraria', 'SKB', 'sektoral', 'Agraria', 1),
  ('sektoral/anak', 'SKB', 'sektoral', 'Perlindungan Anak', 2),
  ('sektoral/ki', 'SKB', 'sektoral', 'Kekayaan Intelektual', 3),
  ('sektoral/bisnis', 'SKB', 'sektoral', 'Badan Usaha, Perbankan, dan Konsumen', 4),
  ('sektoral/ketenagakerjaan', 'SKB', 'sektoral', 'Ketenagakerjaan', 5),
  ('sektoral/internasional', 'SKB', 'sektoral', 'Hukum Internasional', 6),
  ('sektoral/pajak', 'SKB', 'sektoral', 'Hukum Pajak', 7),
  ('sektoral/lingkungan', 'SKB', 'sektoral', 'Hukum Lingkungan', 8),
  ('campuran', 'SKB', null, 'Campuran SKB Hukum', 110)
on conflict (id) do nothing;

-- Pohon rumpun + kelompok tiap paket yang tampil. Kelompok materi hanya untuk peserta yang sudah masuk. Kelompok soal tidak pernah dikirim.
create or replace function public.taksonomi_publik(p_program text)
returns json language sql stable security definer set search_path = public as $$
  select json_build_object(
    'pohon', coalesce((select json_agg(json_build_object('id', t.id, 'induk', t.induk, 'nama', t.nama) order by coalesce(i.urutan, t.urutan), t.induk nulls first, t.urutan)
                       from public.taksonomi t left join public.taksonomi i on i.id = t.induk where t.program = p_program), '[]'::json),
    'paket', coalesce((select json_object_agg(k.tryout_id, k.taksonomi_id) from public.klasifikasi k join public.tryouts t on t.id = k.tryout_id
                       where t.program = p_program and t.aktif and t.status = 'published'), '{}'::json),
    'materi', case when auth.uid() is null then '{}'::json else
              coalesce((select json_object_agg(k.material_id, k.taksonomi_id) from public.klasifikasi k join public.learning_materials m on m.id = k.material_id
                       join public.categories c on c.id = m.category_id where c.program = p_program and m.status = 'published'), '{}'::json) end)
$$;

-- p_baris: [{ "id": uuid, "t": id taksonomi atau null (hapus kelompok), "s": status }]
create or replace function public.admin_simpan_klasifikasi(p_jenis text, p_baris jsonb)
returns int language plpgsql security definer set search_path = public as $$
declare v_kolom text; v_lama jsonb; n int;
begin
  if not public.is_admin() then raise exception 'KHUSUS_ADMIN'; end if;
  v_kolom := case p_jenis when 'paket' then 'tryout_id' when 'materi' then 'material_id' when 'soal' then 'question_id' end;
  if v_kolom is null or jsonb_typeof(p_baris) is distinct from 'array' or jsonb_array_length(p_baris) > 1000 then raise exception 'KLASIFIKASI_SALAH'; end if;
  if exists (select 1 from jsonb_array_elements(p_baris) b left join public.taksonomi t on t.id = b->>'t'
             where b->>'id' is null or (b->>'t' is not null and t.id is null)
                or coalesce(b->>'s', 'dicek') not in ('otomatis', 'perlu_dicek', 'dicek')
                or (b->>'t' = 'campuran' and p_jenis <> 'paket')) then raise exception 'KLASIFIKASI_SALAH'; end if;
  execute format('select jsonb_agg(jsonb_build_object(''id'', %1$I, ''t'', taksonomi_id, ''s'', status)) from public.klasifikasi
                  where %1$I in (select (b->>''id'')::uuid from jsonb_array_elements($1) b)', v_kolom) into v_lama using p_baris;
  execute format('delete from public.klasifikasi where %I in (select (b->>''id'')::uuid from jsonb_array_elements($1) b where b->>''t'' is null)', v_kolom) using p_baris;
  execute format('insert into public.klasifikasi (%1$I, taksonomi_id, status)
                  select distinct on (b->>''id'') (b->>''id'')::uuid, b->>''t'', coalesce(b->>''s'', ''dicek'') from jsonb_array_elements($1) b where b->>''t'' is not null
                  on conflict (%1$I) do update set taksonomi_id = excluded.taksonomi_id, status = excluded.status, diubah_at = now()', v_kolom) using p_baris;
  get diagnostics n = row_count;
  -- nilai lama disimpan di log audit supaya perubahan massal bisa dikembalikan
  perform public._catat('klasifikasi', p_jenis, jsonb_build_object('jumlah', n, 'sebelum', coalesce(v_lama, '[]'::jsonb)), null);
  return n;
end $$;

revoke all on function public.taksonomi_publik(text) from public;
revoke all on function public.admin_simpan_klasifikasi(text, jsonb) from public, anon;
grant execute on function public.taksonomi_publik(text) to anon, authenticated;
grant execute on function public.admin_simpan_klasifikasi(text, jsonb) to authenticated;

-- ---------- Pemetaan awal paket (yang sudah punya kelompok tidak ditimpa) ----------
insert into public.klasifikasi (tryout_id, taksonomi_id, status)
select t.id, v.t, v.s from (values
  ('6692a98a-a143-4a97-9912-3303909f6184', 'acara-perdata', 'otomatis'),  -- Hukum Acara Perdata
  ('2ecc7101-9e1f-4f7a-a236-63d229d6e094', 'acara-pidana', 'otomatis'),  -- Hukum Acara Pidana
  ('1482ffa3-65ec-48cd-b20b-ac3d1a5df7bf', 'perdata', 'otomatis'),  -- Hukum Perdata
  ('97b3495b-bb4f-4a09-8705-481f7167ff81', 'pidana', 'otomatis'),  -- Hukum Pidana
  ('e1c2cae8-b11b-494e-b32f-8c652c514a96', 'islam', 'perlu_dicek'),  -- Simulasi Tes Substansi Peradilan Agama
  ('855ff2ee-6a12-4ada-b651-133b470d6ca0', 'campuran', 'otomatis'),  -- SKB BATCH 1
  ('2a5a691b-96a0-473f-8736-c58d9117bd02', 'campuran', 'otomatis'),  -- SKB BATCH 2
  ('3708035d-9c3a-4f8c-bd3d-32ba3b5c6e0d', 'campuran', 'otomatis'),  -- SKB BATCH 3
  ('1834f946-0f6b-45e8-87a0-794e7365df35', 'campuran', 'otomatis'),  -- SKB BATCH 4
  ('8bd14337-e224-41db-93b4-7e252e54813d', 'campuran', 'otomatis'),  -- SKB BATCH 5
  ('eb915657-4db1-497c-ba3b-8a3033cd37e9', 'campuran', 'otomatis'),  -- Asas Keberlakuan Undang-Undang, Kekuasaan Kehakiman, dan Hukum Acara
  ('77d478d9-378b-4841-be7e-5eafd9f20b61', 'acara-pidana/anak', 'otomatis'),  -- Hukum Acara Pidana | Sistem Peradilan Pidana Anak
  ('9c2228ad-6425-4d9c-ae1a-14d9de66b23e', 'han/pemerintahan', 'otomatis'),  -- Hukum Administrasi Negara | Hukum Tata Pemerintahan 1
  ('3132b56a-0644-40d0-87ae-0589b86a6cb3', 'han/pemerintahan', 'otomatis'),  -- Hukum Administrasi Negara | Hukum Tata Pemerintahan 2
  ('39b2d83f-8f21-4412-9438-b3633fd1ed7f', 'islam/jinayat', 'otomatis'),  -- Hukum Jinayat
  ('8b8c203b-79e6-4915-aee4-7c1da692d2de', 'perdata/perikatan', 'otomatis'),  -- Hukum Perdata | Wanprestasi dan Perbuatan Melawan Hukum
  ('74b84e99-7049-47db-830c-24db935789f3', 'pidana/kriminologi', 'otomatis'),  -- Hukum Pidana | Kriminologi 1
  ('32b32567-43cf-424f-bcbc-21fdde84fa46', 'pidana/kriminologi', 'otomatis'),  -- Hukum Pidana | Kriminologi 2
  ('9e150d0f-e8ad-4be2-a5e2-9b067fc9b3b0', 'pidana/kuhp', 'otomatis'),  -- Hukum Pidana | KUHP Nasional
  ('a1062d0e-fd98-4ed2-a38b-406f036769d7', 'pidana/kuhp', 'otomatis'),  -- Hukum Pidana | KUHP Nasional
  ('080b0c6c-980b-4877-b560-63b1c42906d8', 'acara-pidana/anak', 'otomatis'),  -- Hukum Pidana | Simulasi SKB Sistem Peradilan Pidana Anak
  ('4fa988e9-533a-4844-a8b8-129b1991c9a9', 'pidana/khusus', 'otomatis'),  -- Hukum Pidana | Tindak Pidana Korupsi (Tipikor)
  ('2689c0f4-9e0e-46c6-bbca-c5b51bca98b6', 'htn/konstitusi', 'otomatis'),  -- Hukum Tata Negara
  ('d85fd5e4-0479-476f-b77f-1dc835f53980', 'peradilan/umum', 'otomatis'),  -- Kekuasaan Kehakiman | Peradilan Umum
  ('295a90ae-dd79-440e-beec-f4328b46d928', 'peradilan', 'perlu_dicek'),  -- Kekuasaan Kehakiman dan Peradilan (1)
  ('9bfd0524-722d-4e1b-8a1d-b20443572289', 'campuran', 'perlu_dicek'),  -- Kekuasaan Kehakiman dan Peradilan (2)
  ('83bf4e6a-1dc6-4f62-836a-d35e898d1504', 'campuran', 'perlu_dicek'),  -- Kekuasaan Kehakiman dan Peradilan (3)
  ('95c999fd-2b95-42d8-8e21-9008d9e5c851', 'campuran', 'otomatis'),  -- Mini Try Out SKB 1
  ('255a68f2-38c2-45b1-91db-53522b158cd0', 'peradilan/profesi', 'otomatis'),  -- Mini Try Out SKB 2
  ('3844073c-9875-4b4c-8fda-cf8f68d216cb', 'pengantar/phi', 'otomatis'),  -- Pengantar Hukum Indonesia | Sistem Hukum di Indonesia 1
  ('a2d0a25a-0dd1-48f6-a13d-9a027bbf30f9', 'pengantar/phi', 'otomatis'),  -- Pengantar Hukum Indonesia | Sistem Hukum di Indonesia 2
  ('a35fc4af-d9bb-4403-8836-7c2902d9d6da', 'pengantar/phi', 'otomatis'),  -- Pengantar Hukum Indonesia | Sistem Hukum di Indonesia 3
  ('61e4eb35-3c57-44aa-8572-89177e841417', 'pengantar/norma', 'otomatis'),  -- Pengantar Ilmu Hukum | Norma dan Hukum
  ('a7a7b9e8-186d-4e7e-99aa-b4f9f4ea343d', 'pengantar/pih', 'otomatis'),  -- Pengantar Ilmu Hukum | PIH 1
  ('6a5776c2-cdd3-49a2-b9d5-1495dc0c8dd4', 'pengantar/pih', 'otomatis'),  -- Pengantar Ilmu Hukum | PIH 2
  ('95d49ab0-cdb1-4176-8bd3-a538efd4cd41', 'pengantar/pih', 'otomatis'),  -- Pengantar Ilmu Hukum | PIH 3
  ('f7e486bf-5881-4e4d-a4ff-c8ef951f26dc', 'han/aupb', 'otomatis'),  -- PTUN | Asas-Asas Umum Pemerintahan yang Baik (Good Governance)
  ('cfbdfd5e-ec73-4f5c-9b29-462088eca95c', 'peradilan/khusus', 'otomatis'),  -- PTUN | UU Pengadilan Pajak (UU No. 14 Tahun 2002)
  ('8c0b7950-4e52-415c-a09a-5836cc471185', 'peradilan/tun', 'otomatis'),  -- PTUN | UU Peradilan Tata Usaha Negara
  ('f1781831-1d1b-46d4-8ff2-0fbd7449797e', 'pidana/khusus', 'otomatis'),  -- Tindak Pidana Pencucian Uang (UU No. 8 Tahun 2010)
  ('a3f805ea-adc7-416f-9bea-9396219a8bf3', 'peradilan/ma', 'otomatis'),  -- UU Mahkamah Agung (UU No. 14/1985 jo. UU No. 5/2004 jo. UU No. 3/2009)
  ('40f5c5d6-d95a-4f92-a534-58c7e9f6b9c6', 'sektoral/anak', 'otomatis'),  -- UU Perlindungan Anak
  ('8563622e-d3d2-45f3-9cd4-76c91e9fdbfc', 'sektoral/agraria', 'otomatis')  -- UU Pokok Agraria (UU No. 5 Tahun 1960)
) v(id, t, s) join public.tryouts t on t.id = v.id::uuid
on conflict (tryout_id) do nothing;

-- ---------- Pemetaan awal materi menurut judul. Kategori lama tidak diubah ----------
insert into public.klasifikasi (material_id, taksonomi_id, status)
select m.id, v.t, v.s from (values
  ('1d4388ee-c197-4981-aa6c-53f3b9beb954', 'pengantar/pih', 'otomatis'),  -- Dasar-dasar Ilmu Hukum
  ('bfcd5b00-d2b0-45c4-861d-6e0de8bd9e8b', 'htn/ham', 'perlu_dicek'),  -- Hukum Hak Asasi Manusia
  ('52e291c5-4eb2-4ff2-93cb-4a211832cee7', 'peradilan/asas', 'otomatis'),  -- Kompetensi Absolut | Titik Singgung Kompetensi Peradilan
  ('a443632c-2971-4ace-a18c-fa54f1693cb4', 'peradilan/ma', 'otomatis'),  -- Mahkamah Agung dan Ikatan Hakim Indonesia (IKAHI)
  ('318fc451-dfee-4e58-be4b-3cb5bca447f2', 'acara-perdata/pembuktian', 'otomatis'),  -- Alat Bukti Pengakuan Hukum Perdata
  ('b4b44aa8-3683-446b-9da0-cd8141b0b03d', 'acara-perdata/mediasi', 'otomatis'),  -- Alur Mediasi
  ('5b9059ab-7243-4a47-b0ba-281d2cc0af48', 'peradilan/umum', 'perlu_dicek'),  -- Buku Saku Peradilan Umum
  ('d035761a-a942-4be1-9ece-d79e98788831', 'acara-perdata/gugatan', 'otomatis'),  -- Gugatan Contentiosa (Putusan) dan Permohonan Voluntair (Penetapan)
  ('f5344e64-4012-4ce6-bdfd-0c3e2f749834', 'acara-perdata', 'otomatis'),  -- Hukum Acara Perdata
  ('9cf7effe-9f34-4db2-9830-90e7807f508a', 'peradilan/agama', 'perlu_dicek'),  -- Hukum Acara Perdata Agama
  ('7941f38d-3041-4d21-9767-8f93f8dc8d26', 'acara-pidana', 'otomatis'),  -- Hukum Acara Pidana
  ('53af5975-2afb-48d5-a68f-f85820b726ff', 'peradilan/agama', 'otomatis'),  -- Kewenangan Pengadilan Agama dan Mahkamah Syariah
  ('77f6bc77-1335-4310-82d9-c5d208056236', 'peradilan/agama', 'otomatis'),  -- Pengadilan Agama | Kompilasi SEMA Kamar Agama
  ('d108bbb2-9eb0-41c2-ae0c-8afd0a425f44', 'acara-perdata', 'otomatis'),  -- Tahapan Persidangan Perdata
  ('219f79df-2e98-4082-9e79-c36847ecfa9e', 'acara-perdata/putusan', 'otomatis'),  -- Upaya Hukum Perdata (Elektronik)
  ('82858c52-48b9-4710-ad41-556a39e1f4f8', 'acara-perdata/putusan', 'otomatis'),  -- Upaya Hukum Perdata (Manual)
  ('4099e520-6975-4edc-96e9-d828410239e4', 'islam/ekonomi', 'otomatis'),  -- Pengadilan Agama | Hukum Ekonomi Syariah
  ('092668a7-71c8-472b-b9ab-7e99eaca9667', 'islam/perkawinan', 'otomatis'),  -- Pengadilan Agama | Hukum Perkawinan
  ('846d3f14-f626-46fa-9ae6-29450c8be90d', 'peradilan/agama', 'otomatis'),  -- Pengadilan Agama | Pengatahuan Dasar Hukum Pengadilan Agama
  ('cd4f058a-ca86-4b80-ba03-759ea0e5f1fd', 'peradilan/agama', 'otomatis'),  -- Pengadilan Agama | Sejarah Pengadilan Agama
  ('bbeb46f4-d5ea-4474-aae2-ea915f812c79', 'islam/perkawinan', 'otomatis'),  -- Peradilan Agama | Macam Jenis Talak dan Akibat Hukumnya
  ('2797df18-492f-43b8-a06e-524b0bbdc6b9', 'islam/bahasa-arab', 'otomatis'),  -- Memamahami dan Membaca Kitab Kuning
  ('201854da-18ae-49b7-baeb-07b93bb1cd03', 'peradilan/agama', 'perlu_dicek'),  -- Modul Sakti | Peradilan Agama
  ('7f0b6418-edb7-4e09-a8c3-c0e66eab28db', 'islam/bahasa-arab', 'otomatis')  -- Tips n Tricks Memahami dan Membaca Kitab Kuning
) v(id, t, s) join public.learning_materials m on m.id = v.id::uuid
on conflict (material_id) do nothing;

commit;
notify pgrst, 'reload schema';

-- Hasil pemetaan. Hanya membaca.
select coalesce(i.nama, t.nama, '(belum dikelompokkan)') as rumpun, count(*) filter (where p.jenis = 'paket') as paket, count(*) filter (where p.jenis = 'materi') as materi
from (select 'paket' as jenis, x.id, k.taksonomi_id from public.tryouts x left join public.klasifikasi k on k.tryout_id = x.id where x.program = 'SKB'
      union all select 'materi', m.id, k.taksonomi_id from public.learning_materials m join public.categories c on c.id = m.category_id and c.program = 'SKB' left join public.klasifikasi k on k.material_id = m.id) p
left join public.taksonomi t on t.id = p.taksonomi_id left join public.taksonomi i on i.id = t.induk
group by 1, coalesce(i.urutan, t.urutan) order by coalesce(i.urutan, t.urutan) nulls last;
