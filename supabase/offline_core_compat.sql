-- Convert the web operational tables to match the offline SQLite core model.
-- Role/login/audit tables remain web-only additions.

BEGIN;

DROP VIEW IF EXISTS v_data_harian;

ALTER TABLE supir_tonase
  DROP CONSTRAINT IF EXISTS supir_tonase_data_harian_id_fkey;

ALTER TABLE pemanen_tandan
  DROP CONSTRAINT IF EXISTS pemanen_tandan_data_harian_id_fkey;

ALTER TABLE pengeluaran
  DROP CONSTRAINT IF EXISTS pengeluaran_data_harian_id_fkey;

ALTER TABLE data_harian
  DROP CONSTRAINT IF EXISTS data_harian_tanggal_key;

DROP INDEX IF EXISTS data_harian_tanggal_key;

ALTER TABLE kategori_pengeluaran
  DROP CONSTRAINT IF EXISTS kategori_pengeluaran_nama_key;

ALTER TABLE users
  DROP CONSTRAINT IF EXISTS users_role_check;

ALTER TABLE users
  ADD CONSTRAINT users_role_check
  CHECK (role IN ('admin', 'petugas', 'melihat'));

ALTER TABLE data_harian
  ALTER COLUMN id DROP DEFAULT,
  ALTER COLUMN id TYPE TEXT USING id::text,
  ALTER COLUMN id SET DEFAULT uuid_generate_v4()::text;

ALTER TABLE supir_tonase
  ALTER COLUMN id DROP DEFAULT,
  ALTER COLUMN id TYPE TEXT USING id::text,
  ALTER COLUMN id SET DEFAULT uuid_generate_v4()::text,
  ALTER COLUMN data_harian_id TYPE TEXT USING data_harian_id::text;

ALTER TABLE pemanen_tandan
  ALTER COLUMN id DROP DEFAULT,
  ALTER COLUMN id TYPE TEXT USING id::text,
  ALTER COLUMN id SET DEFAULT uuid_generate_v4()::text,
  ALTER COLUMN data_harian_id TYPE TEXT USING data_harian_id::text;

ALTER TABLE pengeluaran
  ALTER COLUMN id DROP DEFAULT,
  ALTER COLUMN id TYPE TEXT USING id::text,
  ALTER COLUMN id SET DEFAULT uuid_generate_v4()::text,
  ALTER COLUMN data_harian_id TYPE TEXT USING data_harian_id::text;

ALTER TABLE kategori_pengeluaran
  ALTER COLUMN id DROP DEFAULT,
  ALTER COLUMN id TYPE TEXT USING id::text,
  ALTER COLUMN id SET DEFAULT uuid_generate_v4()::text;

ALTER TABLE data_harian
  DROP COLUMN IF EXISTS created_by,
  DROP COLUMN IF EXISTS created_by_nama,
  DROP COLUMN IF EXISTS updated_by,
  DROP COLUMN IF EXISTS updated_by_nama,
  DROP COLUMN IF EXISTS updated_at;

ALTER TABLE supir_tonase
  DROP COLUMN IF EXISTS created_at;

ALTER TABLE pemanen_tandan
  DROP COLUMN IF EXISTS created_at;

ALTER TABLE pengeluaran
  DROP COLUMN IF EXISTS created_by,
  DROP COLUMN IF EXISTS created_by_nama;

ALTER TABLE kategori_pengeluaran
  DROP COLUMN IF EXISTS created_at;

ALTER TABLE activity_log
  ALTER COLUMN entity_id TYPE TEXT USING entity_id::text;

ALTER TABLE supir_tonase
  ADD CONSTRAINT supir_tonase_data_harian_id_fkey
  FOREIGN KEY (data_harian_id) REFERENCES data_harian(id) ON DELETE CASCADE;

ALTER TABLE pemanen_tandan
  ADD CONSTRAINT pemanen_tandan_data_harian_id_fkey
  FOREIGN KEY (data_harian_id) REFERENCES data_harian(id) ON DELETE CASCADE;

ALTER TABLE pengeluaran
  ADD CONSTRAINT pengeluaran_data_harian_id_fkey
  FOREIGN KEY (data_harian_id) REFERENCES data_harian(id) ON DELETE CASCADE;

CREATE INDEX IF NOT EXISTS idx_data_harian_tanggal
  ON data_harian (tanggal);

INSERT INTO kategori_pengeluaran (id, nama, icon, aktif) VALUES
  ('k1', 'Upah Panen', 'harvest', true),
  ('k2', 'Upah Tarik Bargas', 'transport', true),
  ('k3', 'Upah Muat', 'load', true),
  ('k4', 'Biaya Transportasi', 'truck', true),
  ('k5', 'Biaya Lainnya', 'other', true)
ON CONFLICT (id) DO UPDATE SET
  nama = EXCLUDED.nama,
  icon = EXCLUDED.icon,
  aktif = EXCLUDED.aktif;

CREATE OR REPLACE VIEW v_data_harian AS
SELECT
  dh.id,
  dh.tanggal,
  dh.harga_per_kg,
  dh.catatan,
  NULL::TEXT AS created_by_nama,
  NULL::TEXT AS updated_by_nama,
  dh.created_at,
  dh.created_at AS updated_at,
  COALESCE(SUM(st.tonase), 0) AS total_tonase,
  COALESCE(SUM(st.tonase), 0) * dh.harga_per_kg AS total_pemasukan,
  COALESCE((
    SELECT SUM(p.jumlah) FROM pengeluaran p
    WHERE p.data_harian_id = dh.id
  ), 0) AS total_pengeluaran,
  COALESCE(SUM(st.tonase), 0) * dh.harga_per_kg - COALESCE((
    SELECT SUM(p.jumlah) FROM pengeluaran p
    WHERE p.data_harian_id = dh.id
  ), 0) AS keuntungan,
  COALESCE((
    SELECT SUM(pt.jumlah_tandan) FROM pemanen_tandan pt
    WHERE pt.data_harian_id = dh.id
  ), 0) AS total_tandan,
  COUNT(DISTINCT st.id) AS jumlah_supir,
  COALESCE((
    SELECT COUNT(DISTINCT pt.id) FROM pemanen_tandan pt
    WHERE pt.data_harian_id = dh.id
  ), 0) AS jumlah_pemanen
FROM data_harian dh
LEFT JOIN supir_tonase st ON st.data_harian_id = dh.id
GROUP BY dh.id, dh.tanggal, dh.harga_per_kg, dh.catatan, dh.created_at;

COMMIT;
