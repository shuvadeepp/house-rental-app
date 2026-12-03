-- =====================================================================
-- 003_t_application_locked_terms.sql  -  one-time table change (run BEFORE application.sql)
-- When an application is submitted, the terms the applicant saw are LOCKED on the
-- application: advance months, monthly rent and maintenance. Approval copies them to
-- the tenancy, so later edits to the unit never change what the applicant agreed to.
-- (t_application only had the advance AMOUNT, which is not enough to know the months.)
--   * Three NOT NULL columns with default 0, so the table (currently empty) is unaffected.
--   * Re-runnable (IF NOT EXISTS).
-- Target: MariaDB 10.4, schema rental_property_db.
-- =====================================================================
USE rental_property_db;

ALTER TABLE t_application
    ADD COLUMN IF NOT EXISTS int_advance_months     INT           NOT NULL DEFAULT 0    AFTER dec_advance_amount,
    ADD COLUMN IF NOT EXISTS dec_monthly_rent       DECIMAL(10,2) NOT NULL DEFAULT 0.00 AFTER int_advance_months,
    ADD COLUMN IF NOT EXISTS dec_maintenance_charge DECIMAL(10,2) NOT NULL DEFAULT 0.00 AFTER dec_monthly_rent;
