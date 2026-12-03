-- =====================================================================
-- 001_t_user_username.sql  -  one-time table change (run BEFORE auth.sql)
-- Adds an optional login username to t_user so the owner/admin can sign in
-- with e.g. "owner" as well as with their phone number.
--
--   * Column is NULLABLE and UNIQUE, so existing rows and tenants are unaffected.
--   * Re-runnable: both statements are guarded with IF NOT EXISTS.
--   * Username format (checked by the procedures): starts with a letter, then
--     letters, digits, dot, underscore or hyphen, 3 to 50 characters. Because it
--     must start with a letter it can never be confused with a phone number.
--   * Comparison is case-insensitive (column collation utf8mb4_general_ci).
-- Target: MariaDB 10.4, schema rental_property_db.
-- =====================================================================
USE rental_property_db;

ALTER TABLE t_user
    ADD COLUMN IF NOT EXISTS vch_username VARCHAR(50) NULL AFTER vch_name;

CREATE UNIQUE INDEX IF NOT EXISTS uq_t_user_username ON t_user (vch_username);
