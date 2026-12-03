-- =====================================================================
-- 002_t_unit_photo_active.sql  -  one-time table change (run BEFORE unit.sql)
-- t_unit_photo had no flag for soft delete. This adds tny_is_active so a removed
-- photo is hidden instead of the row (and file) being destroyed.
--   * NOT NULL DEFAULT 1, so every existing photo stays visible.
--   * Re-runnable (IF NOT EXISTS).
-- Target: MariaDB 10.4, schema rental_property_db.
-- =====================================================================
USE rental_property_db;

ALTER TABLE t_unit_photo
    ADD COLUMN IF NOT EXISTS tny_is_active TINYINT NOT NULL DEFAULT 1 AFTER tny_is_cover;
