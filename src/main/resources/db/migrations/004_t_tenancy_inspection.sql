-- =====================================================================
-- 004_t_tenancy_inspection.sql  -  one-time table change (run BEFORE tenancy.sql)
-- After the tenant moves out the owner goes to the room and checks it by hand. The result is
-- kept on the tenancy: when it was checked, by whom, whether there is damage, and the notes.
-- (If there is damage the owner raises a damage request, which is billed separately.)
--   * Four NULLABLE columns, so existing rows are unaffected.
--   * Re-runnable (IF NOT EXISTS).
-- Target: MariaDB 10.4, schema rental_property_db.
-- =====================================================================
USE rental_property_db;

ALTER TABLE t_tenancy
    ADD COLUMN IF NOT EXISTS dt_inspected_on       DATE       NULL DEFAULT NULL AFTER vch_ended_reason,
    ADD COLUMN IF NOT EXISTS int_inspected_by      INT        NULL DEFAULT NULL AFTER dt_inspected_on,
    ADD COLUMN IF NOT EXISTS tny_damage_found      TINYINT(1) NULL DEFAULT NULL AFTER int_inspected_by,
    ADD COLUMN IF NOT EXISTS txt_inspection_notes  TEXT       NULL AFTER tny_damage_found;
