-- =====================================================================
-- unit.sql  -  Units (m_unit), owner screens and the public listing
-- Target: MariaDB 10.4, schema rental_property_db.  Safe to re-run.
-- Needs migrations/002_t_unit_photo_active.sql to have been run first.
--
-- Rules
--   * The owner sets a unit's status by hand: AVAILABLE(1) / OCCUPIED(2) / NOT_FOR_RENT(3).
--   * A unit with a live tenancy (status 1 or 2) can only be OCCUPIED.
--   * A unit can be publicly LISTED only while it is AVAILABLE, active and has no
--     live tenancy. Leaving AVAILABLE automatically un-lists it.
--   * Soft delete only (tny_is_active = 0). Blocked while a tenancy or an open
--     application exists.
--   * Advance is PER UNIT: m_unit.int_advance_months (1-12) x monthly rent. An application
--     copies the months and the amount when it is submitted and they are then locked;
--     changing a unit's advance later only affects NEW applications. The notice period of a
--     tenancy equals the advance months of its application. m_setting ADVANCE_MONTHS is only
--     the default for a new unit created without an explicit value.
--   * m_unit.dec_security_deposit is kept for the owner screens only; it is never
--     shown publicly (there is no separate deposit in the business model).
--
-- Status codes: 0 success | 1 validation/duplicate | 2 not found
--               3 business rule violation | 9 unexpected error
-- =====================================================================
USE rental_property_db;

DELIMITER $$

-- ---------------------------------------------------------------------
-- USP_UNIT_DROPDOWN : active units for a <select> (owner/admin)
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_UNIT_DROPDOWN$$
CREATE PROCEDURE USP_UNIT_DROPDOWN()
BEGIN
    SELECT u.int_unit_id, u.vch_code, u.vch_name, u.int_status_id, s.vch_code AS vch_status_code
      FROM m_unit u
      JOIN m_unit_status s ON s.int_unit_status_id = u.int_status_id
     WHERE u.tny_is_active = 1
     ORDER BY u.int_floor_id DESC, u.vch_code;
END$$

-- ---------------------------------------------------------------------
-- USP_UNIT_GET_ALL : owner/admin list, paged and filtered.
-- Same columns as USP_UNIT_GET_BY_ID.
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_UNIT_GET_ALL$$
CREATE PROCEDURE USP_UNIT_GET_ALL(
    IN  p_page             INT,
    IN  p_size             INT,
    IN  p_search           VARCHAR(100),
    IN  p_floor_id         INT,
    IN  p_status_id        INT,
    IN  p_listed           TINYINT,
    IN  p_include_inactive TINYINT,
    OUT p_total_rows       INT)
BEGIN
    DECLARE v_offset INT;
    DECLARE v_like   VARCHAR(110);

    IF p_page IS NULL OR p_page < 1 THEN SET p_page = 1; END IF;
    IF p_size IS NULL OR p_size < 1 THEN SET p_size = 20; END IF;
    IF p_size > 100 THEN SET p_size = 100; END IF;
    SET v_offset = (p_page - 1) * p_size;
    SET v_like = IF(p_search IS NULL OR TRIM(p_search) = '', NULL, CONCAT('%', TRIM(p_search), '%'));

    SELECT COUNT(*) INTO p_total_rows
      FROM m_unit u
      JOIN m_floor f ON f.int_floor_id = u.int_floor_id
      LEFT JOIN t_tenancy ten ON ten.int_live_unit_id = u.int_unit_id
      LEFT JOIN t_user tu ON tu.int_user_id = ten.int_user_id
     WHERE (IFNULL(p_include_inactive, 0) = 1 OR u.tny_is_active = 1)
       AND (p_floor_id  IS NULL OR u.int_floor_id  = p_floor_id)
       AND (p_status_id IS NULL OR u.int_status_id = p_status_id)
       AND (p_listed    IS NULL OR u.tny_is_listed = p_listed)
       AND (v_like IS NULL OR u.vch_code LIKE v_like OR u.vch_name LIKE v_like
            OR f.vch_name LIKE v_like OR tu.vch_name LIKE v_like);

    SELECT u.int_unit_id, u.vch_code, u.vch_name, u.txt_description,
           u.int_floor_id, f.vch_name AS vch_floor_name,
           u.int_bedrooms, u.int_bathrooms, u.int_area_sqft,
           u.dec_monthly_rent, u.dec_maintenance_charge, u.dec_security_deposit,
           u.int_advance_months, u.jsn_amenities,
           u.int_status_id, s.vch_code AS vch_status_code, s.vch_name AS vch_status_name,
           u.tny_is_listed, u.dt_listed_from, u.tny_is_active,
           (SELECT COUNT(*) FROM t_unit_photo p
             WHERE p.int_unit_id = u.int_unit_id AND p.tny_is_active = 1) AS int_photo_count,
           (SELECT p.int_unit_photo_id FROM t_unit_photo p
             WHERE p.int_unit_id = u.int_unit_id AND p.tny_is_active = 1
             ORDER BY p.tny_is_cover DESC, p.int_sort_order, p.int_unit_photo_id LIMIT 1) AS int_cover_photo_id,
           ten.int_tenancy_id, tu.vch_name AS vch_tenant_name, ten.dt_end_date AS dt_agreement_end,
           u.dtm_created_at, u.dtm_updated_at
      FROM m_unit u
      JOIN m_floor f ON f.int_floor_id = u.int_floor_id
      JOIN m_unit_status s ON s.int_unit_status_id = u.int_status_id
      LEFT JOIN t_tenancy ten ON ten.int_live_unit_id = u.int_unit_id
      LEFT JOIN t_user tu ON tu.int_user_id = ten.int_user_id
     WHERE (IFNULL(p_include_inactive, 0) = 1 OR u.tny_is_active = 1)
       AND (p_floor_id  IS NULL OR u.int_floor_id  = p_floor_id)
       AND (p_status_id IS NULL OR u.int_status_id = p_status_id)
       AND (p_listed    IS NULL OR u.tny_is_listed = p_listed)
       AND (v_like IS NULL OR u.vch_code LIKE v_like OR u.vch_name LIKE v_like
            OR f.vch_name LIKE v_like OR tu.vch_name LIKE v_like)
     ORDER BY f.int_sort_order DESC, u.vch_code
     LIMIT v_offset, p_size;
END$$

DROP PROCEDURE IF EXISTS USP_UNIT_GET_BY_ID$$
CREATE PROCEDURE USP_UNIT_GET_BY_ID(IN p_unit_id INT)
BEGIN
    SELECT u.int_unit_id, u.vch_code, u.vch_name, u.txt_description,
           u.int_floor_id, f.vch_name AS vch_floor_name,
           u.int_bedrooms, u.int_bathrooms, u.int_area_sqft,
           u.dec_monthly_rent, u.dec_maintenance_charge, u.dec_security_deposit,
           u.int_advance_months, u.jsn_amenities,
           u.int_status_id, s.vch_code AS vch_status_code, s.vch_name AS vch_status_name,
           u.tny_is_listed, u.dt_listed_from, u.tny_is_active,
           (SELECT COUNT(*) FROM t_unit_photo p
             WHERE p.int_unit_id = u.int_unit_id AND p.tny_is_active = 1) AS int_photo_count,
           (SELECT p.int_unit_photo_id FROM t_unit_photo p
             WHERE p.int_unit_id = u.int_unit_id AND p.tny_is_active = 1
             ORDER BY p.tny_is_cover DESC, p.int_sort_order, p.int_unit_photo_id LIMIT 1) AS int_cover_photo_id,
           ten.int_tenancy_id, tu.vch_name AS vch_tenant_name, ten.dt_end_date AS dt_agreement_end,
           u.dtm_created_at, u.dtm_updated_at
      FROM m_unit u
      JOIN m_floor f ON f.int_floor_id = u.int_floor_id
      JOIN m_unit_status s ON s.int_unit_status_id = u.int_status_id
      LEFT JOIN t_tenancy ten ON ten.int_live_unit_id = u.int_unit_id
      LEFT JOIN t_user tu ON tu.int_user_id = ten.int_user_id
     WHERE u.int_unit_id = p_unit_id;
END$$

-- ---------------------------------------------------------------------
-- USP_UNIT_INSERT : new unit, starts AVAILABLE but not publicly listed
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_UNIT_INSERT$$
CREATE PROCEDURE USP_UNIT_INSERT(
    IN  p_code            VARCHAR(20),
    IN  p_name            VARCHAR(100),
    IN  p_description     TEXT,
    IN  p_floor_id        INT,
    IN  p_bedrooms        INT,
    IN  p_bathrooms       INT,
    IN  p_area_sqft       INT,
    IN  p_monthly_rent    DECIMAL(10,2),
    IN  p_maintenance     DECIMAL(10,2),
    IN  p_security_deposit DECIMAL(10,2),
    IN  p_advance_months  INT,
    IN  p_amenities       TEXT,
    IN  p_actor_id        INT,
    OUT p_status_code     INT,
    OUT p_message         VARCHAR(255),
    OUT p_new_id          INT)
proc: BEGIN
    DECLARE v_errno  INT DEFAULT 0;
    DECLARE v_months INT DEFAULT 2;

    DECLARE EXIT HANDLER FOR 1062
    BEGIN
        ROLLBACK;
        SET p_status_code = 1; SET p_message = 'A unit with this code already exists';
    END;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_new_id = NULL;

    SET p_code        = UPPER(TRIM(IFNULL(p_code, '')));
    SET p_name        = TRIM(IFNULL(p_name, ''));
    SET p_description = NULLIF(TRIM(p_description), '');
    SET p_amenities   = NULLIF(TRIM(p_amenities), '');

    IF p_code NOT REGEXP '^[A-Z0-9][A-Z0-9_-]{1,19}$' THEN
        SET p_status_code = 1; SET p_message = 'Code must be 2-20 characters: A-Z, 0-9, underscore, hyphen'; LEAVE proc;
    END IF;
    IF p_name = '' OR CHAR_LENGTH(p_name) > 100 THEN
        SET p_status_code = 1; SET p_message = 'Name is required (max 100 characters)'; LEAVE proc;
    END IF;
    IF p_floor_id IS NULL OR NOT EXISTS (SELECT 1 FROM m_floor WHERE int_floor_id = p_floor_id AND tny_is_active = 1) THEN
        SET p_status_code = 1; SET p_message = 'Floor is required and must be an active floor'; LEAVE proc;
    END IF;
    IF p_bedrooms IS NULL OR p_bedrooms < 0 OR p_bedrooms > 20 THEN
        SET p_status_code = 1; SET p_message = 'Bedrooms must be between 0 and 20'; LEAVE proc;
    END IF;
    IF p_bathrooms IS NULL OR p_bathrooms < 0 OR p_bathrooms > 20 THEN
        SET p_status_code = 1; SET p_message = 'Bathrooms must be between 0 and 20'; LEAVE proc;
    END IF;
    IF p_area_sqft IS NOT NULL AND (p_area_sqft < 1 OR p_area_sqft > 100000) THEN
        SET p_status_code = 1; SET p_message = 'Area must be between 1 and 100000 sq ft'; LEAVE proc;
    END IF;
    IF p_monthly_rent IS NULL OR p_monthly_rent <= 0 THEN
        SET p_status_code = 1; SET p_message = 'Monthly rent must be greater than 0'; LEAVE proc;
    END IF;
    IF p_maintenance IS NOT NULL AND p_maintenance < 0 THEN
        SET p_status_code = 1; SET p_message = 'Maintenance charge cannot be negative'; LEAVE proc;
    END IF;
    IF p_security_deposit IS NOT NULL AND p_security_deposit < 0 THEN
        SET p_status_code = 1; SET p_message = 'Security deposit cannot be negative'; LEAVE proc;
    END IF;
    IF p_advance_months IS NOT NULL AND (p_advance_months < 1 OR p_advance_months > 12) THEN
        SET p_status_code = 1; SET p_message = 'Advance must be between 1 and 12 months'; LEAVE proc;
    END IF;
    IF p_amenities IS NOT NULL AND (CHAR_LENGTH(p_amenities) > 2000
            OR JSON_VALID(p_amenities) = 0 OR LEFT(p_amenities, 1) <> '[') THEN
        SET p_status_code = 1; SET p_message = 'Amenities must be a JSON list (max 2000 characters)'; LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM m_unit WHERE vch_code = p_code) THEN
        SET p_status_code = 1; SET p_message = 'A unit with this code already exists'; LEAVE proc;
    END IF;

    -- no value given: use the default months from the settings (falls back to 2)
    IF p_advance_months IS NULL THEN
        SELECT CAST(txt_value AS UNSIGNED) INTO v_months FROM m_setting
         WHERE vch_key = 'ADVANCE_MONTHS' AND txt_value REGEXP '^[0-9]{1,2}$';
        IF v_months < 1 OR v_months > 12 THEN SET v_months = 2; END IF;
        SET p_advance_months = v_months;
    END IF;

    START TRANSACTION;
    INSERT INTO m_unit (int_floor_id, vch_code, vch_name, txt_description, int_bedrooms, int_bathrooms,
                        int_area_sqft, dec_monthly_rent, dec_security_deposit, dec_maintenance_charge,
                        int_advance_months, jsn_amenities, int_status_id, tny_is_listed)
    VALUES (p_floor_id, p_code, p_name, p_description, p_bedrooms, p_bathrooms,
            p_area_sqft, p_monthly_rent, IFNULL(p_security_deposit, 0), IFNULL(p_maintenance, 0),
            p_advance_months, p_amenities, 1, 0);
    SET p_new_id = LAST_INSERT_ID();

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'UNIT_CREATE', 'UNIT', p_new_id,
            JSON_OBJECT('code', p_code, 'name', p_name, 'floorId', p_floor_id, 'rent', p_monthly_rent,
                        'advanceMonths', p_advance_months));
    COMMIT;
    SET p_message = 'Unit created';
END$$

-- ---------------------------------------------------------------------
-- USP_UNIT_UPDATE : details only. Code, status and listing have their own procedures.
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_UNIT_UPDATE$$
CREATE PROCEDURE USP_UNIT_UPDATE(
    IN  p_unit_id         INT,
    IN  p_name            VARCHAR(100),
    IN  p_description     TEXT,
    IN  p_floor_id        INT,
    IN  p_bedrooms        INT,
    IN  p_bathrooms       INT,
    IN  p_area_sqft       INT,
    IN  p_monthly_rent    DECIMAL(10,2),
    IN  p_maintenance     DECIMAL(10,2),
    IN  p_security_deposit DECIMAL(10,2),
    IN  p_advance_months  INT,
    IN  p_amenities       TEXT,
    IN  p_actor_id        INT,
    OUT p_status_code     INT,
    OUT p_message         VARCHAR(255))
proc: BEGIN
    DECLARE v_errno    INT DEFAULT 0;
    DECLARE v_old_rent DECIMAL(10,2);
    DECLARE v_old_name VARCHAR(100);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';

    SET p_name        = TRIM(IFNULL(p_name, ''));
    SET p_description = NULLIF(TRIM(p_description), '');
    SET p_amenities   = NULLIF(TRIM(p_amenities), '');

    IF p_unit_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Unit id is required'; LEAVE proc;
    END IF;
    IF p_name = '' OR CHAR_LENGTH(p_name) > 100 THEN
        SET p_status_code = 1; SET p_message = 'Name is required (max 100 characters)'; LEAVE proc;
    END IF;
    IF p_floor_id IS NULL OR NOT EXISTS (SELECT 1 FROM m_floor WHERE int_floor_id = p_floor_id AND tny_is_active = 1) THEN
        SET p_status_code = 1; SET p_message = 'Floor is required and must be an active floor'; LEAVE proc;
    END IF;
    IF p_bedrooms IS NULL OR p_bedrooms < 0 OR p_bedrooms > 20 THEN
        SET p_status_code = 1; SET p_message = 'Bedrooms must be between 0 and 20'; LEAVE proc;
    END IF;
    IF p_bathrooms IS NULL OR p_bathrooms < 0 OR p_bathrooms > 20 THEN
        SET p_status_code = 1; SET p_message = 'Bathrooms must be between 0 and 20'; LEAVE proc;
    END IF;
    IF p_area_sqft IS NOT NULL AND (p_area_sqft < 1 OR p_area_sqft > 100000) THEN
        SET p_status_code = 1; SET p_message = 'Area must be between 1 and 100000 sq ft'; LEAVE proc;
    END IF;
    IF p_monthly_rent IS NULL OR p_monthly_rent <= 0 THEN
        SET p_status_code = 1; SET p_message = 'Monthly rent must be greater than 0'; LEAVE proc;
    END IF;
    IF p_maintenance IS NOT NULL AND p_maintenance < 0 THEN
        SET p_status_code = 1; SET p_message = 'Maintenance charge cannot be negative'; LEAVE proc;
    END IF;
    IF p_security_deposit IS NOT NULL AND p_security_deposit < 0 THEN
        SET p_status_code = 1; SET p_message = 'Security deposit cannot be negative'; LEAVE proc;
    END IF;
    IF p_advance_months IS NOT NULL AND (p_advance_months < 1 OR p_advance_months > 12) THEN
        SET p_status_code = 1; SET p_message = 'Advance must be between 1 and 12 months'; LEAVE proc;
    END IF;
    IF p_amenities IS NOT NULL AND (CHAR_LENGTH(p_amenities) > 2000
            OR JSON_VALID(p_amenities) = 0 OR LEFT(p_amenities, 1) <> '[') THEN
        SET p_status_code = 1; SET p_message = 'Amenities must be a JSON list (max 2000 characters)'; LEAVE proc;
    END IF;

    SELECT dec_monthly_rent, vch_name INTO v_old_rent, v_old_name FROM m_unit WHERE int_unit_id = p_unit_id;
    IF v_old_rent IS NULL THEN
        SET p_status_code = 2; SET p_message = 'Unit not found'; LEAVE proc;
    END IF;

    START TRANSACTION;
    UPDATE m_unit
       SET vch_name = p_name,
           txt_description = p_description,
           int_floor_id = p_floor_id,
           int_bedrooms = p_bedrooms,
           int_bathrooms = p_bathrooms,
           int_area_sqft = p_area_sqft,
           dec_monthly_rent = p_monthly_rent,
           dec_maintenance_charge = IFNULL(p_maintenance, 0),
           dec_security_deposit = IFNULL(p_security_deposit, dec_security_deposit),
           int_advance_months = IFNULL(p_advance_months, int_advance_months),
           jsn_amenities = p_amenities
     WHERE int_unit_id = p_unit_id;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_before, jsn_after)
    VALUES (p_actor_id, 'UNIT_UPDATE', 'UNIT', p_unit_id,
            JSON_OBJECT('name', v_old_name, 'rent', v_old_rent),
            JSON_OBJECT('name', p_name, 'rent', p_monthly_rent));
    COMMIT;
    SET p_message = 'Unit updated';
END$$

-- ---------------------------------------------------------------------
-- USP_UNIT_SET_STATUS : the owner's "enable / disable for rent" switch
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_UNIT_SET_STATUS$$
CREATE PROCEDURE USP_UNIT_SET_STATUS(
    IN  p_unit_id     INT,
    IN  p_status_id   INT,
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
    DECLARE v_errno      INT DEFAULT 0;
    DECLARE v_old_status INT DEFAULT NULL;
    DECLARE v_active     TINYINT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';

    IF p_unit_id IS NULL OR p_status_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Unit id and status are required'; LEAVE proc;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM m_unit_status WHERE int_unit_status_id = p_status_id AND tny_is_active = 1) THEN
        SET p_status_code = 1; SET p_message = 'Invalid unit status'; LEAVE proc;
    END IF;

    SELECT int_status_id, tny_is_active INTO v_old_status, v_active FROM m_unit WHERE int_unit_id = p_unit_id;
    IF v_old_status IS NULL THEN
        SET p_status_code = 2; SET p_message = 'Unit not found'; LEAVE proc;
    END IF;
    IF v_active = 0 THEN
        SET p_status_code = 3; SET p_message = 'Unit is deleted. Restore it first'; LEAVE proc;
    END IF;
    IF v_old_status = p_status_id THEN
        SET p_message = 'Status unchanged'; LEAVE proc;
    END IF;
    IF p_status_id <> 2
       AND EXISTS (SELECT 1 FROM t_tenancy WHERE int_unit_id = p_unit_id AND int_status_id IN (1, 2)) THEN
        SET p_status_code = 3; SET p_message = 'The unit has a live tenancy, so it can only be Occupied'; LEAVE proc;
    END IF;

    START TRANSACTION;
    UPDATE m_unit
       SET int_status_id = p_status_id,
           tny_is_listed = IF(p_status_id = 1, tny_is_listed, 0),
           dt_listed_from = IF(p_status_id = 1, dt_listed_from, NULL)
     WHERE int_unit_id = p_unit_id;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_before, jsn_after)
    VALUES (p_actor_id, 'UNIT_STATUS', 'UNIT', p_unit_id,
            JSON_OBJECT('statusId', v_old_status), JSON_OBJECT('statusId', p_status_id));
    COMMIT;
    SET p_message = IF(p_status_id = 1, 'Unit is now available',
                    IF(p_status_id = 2, 'Unit marked occupied', 'Unit marked not for rent (listing removed)'));
END$$

-- ---------------------------------------------------------------------
-- USP_UNIT_SET_LISTED : the owner's "show on the public site" switch
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_UNIT_SET_LISTED$$
CREATE PROCEDURE USP_UNIT_SET_LISTED(
    IN  p_unit_id     INT,
    IN  p_listed      TINYINT,
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
    DECLARE v_errno  INT DEFAULT 0;
    DECLARE v_status INT DEFAULT NULL;
    DECLARE v_active TINYINT DEFAULT NULL;
    DECLARE v_listed TINYINT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';

    IF p_unit_id IS NULL OR p_listed IS NULL OR p_listed NOT IN (0, 1) THEN
        SET p_status_code = 1; SET p_message = 'Unit id and a listed flag (0 or 1) are required'; LEAVE proc;
    END IF;

    SELECT int_status_id, tny_is_active, tny_is_listed INTO v_status, v_active, v_listed
      FROM m_unit WHERE int_unit_id = p_unit_id;
    IF v_status IS NULL THEN
        SET p_status_code = 2; SET p_message = 'Unit not found'; LEAVE proc;
    END IF;
    IF v_listed = p_listed THEN
        SET p_message = 'Listing unchanged'; LEAVE proc;
    END IF;
    IF p_listed = 1 THEN
        IF v_active = 0 THEN
            SET p_status_code = 3; SET p_message = 'A deleted unit cannot be listed'; LEAVE proc;
        END IF;
        IF v_status <> 1 THEN
            SET p_status_code = 3; SET p_message = 'Only an Available unit can be listed. Set it to Available first'; LEAVE proc;
        END IF;
        IF EXISTS (SELECT 1 FROM t_tenancy WHERE int_unit_id = p_unit_id AND int_status_id IN (1, 2)) THEN
            SET p_status_code = 3; SET p_message = 'The unit has a live tenancy and cannot be listed'; LEAVE proc;
        END IF;
    END IF;

    START TRANSACTION;
    UPDATE m_unit
       SET tny_is_listed = p_listed,
           dt_listed_from = IF(p_listed = 1, CURDATE(), NULL)
     WHERE int_unit_id = p_unit_id;
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, IF(p_listed = 1, 'UNIT_LISTED', 'UNIT_UNLISTED'), 'UNIT', p_unit_id,
            JSON_OBJECT('listed', p_listed));
    COMMIT;
    SET p_message = IF(p_listed = 1, 'Unit is now listed publicly', 'Unit removed from the public listing');
END$$

-- ---------------------------------------------------------------------
-- USP_UNIT_DELETE / USP_UNIT_RESTORE : soft delete
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_UNIT_DELETE$$
CREATE PROCEDURE USP_UNIT_DELETE(
    IN  p_unit_id     INT,
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
    DECLARE v_errno  INT DEFAULT 0;
    DECLARE v_active TINYINT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';

    IF p_unit_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Unit id is required'; LEAVE proc;
    END IF;
    SELECT tny_is_active INTO v_active FROM m_unit WHERE int_unit_id = p_unit_id;
    IF v_active IS NULL THEN
        SET p_status_code = 2; SET p_message = 'Unit not found'; LEAVE proc;
    END IF;
    IF v_active = 0 THEN
        SET p_status_code = 1; SET p_message = 'Unit is already deleted'; LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM t_tenancy WHERE int_unit_id = p_unit_id AND int_status_id IN (1, 2)) THEN
        SET p_status_code = 3; SET p_message = 'The unit has a live tenancy and cannot be deleted'; LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM t_application WHERE int_unit_id = p_unit_id AND int_status_id IN (1, 2)) THEN
        SET p_status_code = 3; SET p_message = 'The unit has open applications and cannot be deleted'; LEAVE proc;
    END IF;

    START TRANSACTION;
    UPDATE m_unit SET tny_is_active = 0, tny_is_listed = 0, dt_listed_from = NULL WHERE int_unit_id = p_unit_id;
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id)
    VALUES (p_actor_id, 'UNIT_DELETE', 'UNIT', p_unit_id);
    COMMIT;
    SET p_message = 'Unit deleted';
END$$

DROP PROCEDURE IF EXISTS USP_UNIT_RESTORE$$
CREATE PROCEDURE USP_UNIT_RESTORE(
    IN  p_unit_id     INT,
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
    DECLARE v_errno    INT DEFAULT 0;
    DECLARE v_active   TINYINT DEFAULT NULL;
    DECLARE v_floor_ok INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';

    IF p_unit_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Unit id is required'; LEAVE proc;
    END IF;
    SELECT u.tny_is_active, f.tny_is_active INTO v_active, v_floor_ok
      FROM m_unit u JOIN m_floor f ON f.int_floor_id = u.int_floor_id WHERE u.int_unit_id = p_unit_id;
    IF v_active IS NULL THEN
        SET p_status_code = 2; SET p_message = 'Unit not found'; LEAVE proc;
    END IF;
    IF v_active = 1 THEN
        SET p_status_code = 1; SET p_message = 'Unit is not deleted'; LEAVE proc;
    END IF;
    IF v_floor_ok = 0 THEN
        SET p_status_code = 3; SET p_message = 'The unit''s floor is inactive. Restore the floor first'; LEAVE proc;
    END IF;

    START TRANSACTION;
    UPDATE m_unit SET tny_is_active = 1 WHERE int_unit_id = p_unit_id;
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id)
    VALUES (p_actor_id, 'UNIT_RESTORE', 'UNIT', p_unit_id);
    COMMIT;
    SET p_message = 'Unit restored (not listed; list it again if needed)';
END$$

-- =====================================================================
-- PUBLIC LISTING (no login). Only AVAILABLE + listed + active units with
-- no live tenancy are ever returned. No deposit, no tenant data.
-- =====================================================================

DROP PROCEDURE IF EXISTS USP_UNIT_PUBLIC_GET_ALL$$
CREATE PROCEDURE USP_UNIT_PUBLIC_GET_ALL(
    IN  p_page       INT,
    IN  p_size       INT,
    IN  p_search     VARCHAR(100),
    IN  p_bedrooms   INT,
    IN  p_max_rent   DECIMAL(10,2),
    OUT p_total_rows INT)
BEGIN
    DECLARE v_offset INT;
    DECLARE v_like   VARCHAR(110);

    IF p_page IS NULL OR p_page < 1 THEN SET p_page = 1; END IF;
    IF p_size IS NULL OR p_size < 1 THEN SET p_size = 12; END IF;
    IF p_size > 50 THEN SET p_size = 50; END IF;
    SET v_offset = (p_page - 1) * p_size;
    SET v_like = IF(p_search IS NULL OR TRIM(p_search) = '', NULL, CONCAT('%', TRIM(p_search), '%'));
    SELECT COUNT(*) INTO p_total_rows
      FROM m_unit u
      JOIN m_floor f ON f.int_floor_id = u.int_floor_id
     WHERE u.tny_is_active = 1 AND u.tny_is_listed = 1 AND u.int_status_id = 1
       AND NOT EXISTS (SELECT 1 FROM t_tenancy t WHERE t.int_live_unit_id = u.int_unit_id)
       AND (p_bedrooms IS NULL OR u.int_bedrooms = p_bedrooms)
       AND (p_max_rent IS NULL OR u.dec_monthly_rent <= p_max_rent)
       AND (v_like IS NULL OR u.vch_code LIKE v_like OR u.vch_name LIKE v_like
            OR u.txt_description LIKE v_like OR f.vch_name LIKE v_like);

    SELECT u.int_unit_id, u.vch_code, u.vch_name, u.txt_description,
           u.int_floor_id, f.vch_name AS vch_floor_name,
           u.int_bedrooms, u.int_bathrooms, u.int_area_sqft,
           u.dec_monthly_rent, u.dec_maintenance_charge, u.jsn_amenities,
           u.int_advance_months,
           ROUND(u.dec_monthly_rent * u.int_advance_months, 2) AS dec_advance_amount,
           (SELECT COUNT(*) FROM t_unit_photo p
             WHERE p.int_unit_id = u.int_unit_id AND p.tny_is_active = 1) AS int_photo_count,
           (SELECT p.int_unit_photo_id FROM t_unit_photo p
             WHERE p.int_unit_id = u.int_unit_id AND p.tny_is_active = 1
             ORDER BY p.tny_is_cover DESC, p.int_sort_order, p.int_unit_photo_id LIMIT 1) AS int_cover_photo_id,
           u.dt_listed_from
      FROM m_unit u
      JOIN m_floor f ON f.int_floor_id = u.int_floor_id
     WHERE u.tny_is_active = 1 AND u.tny_is_listed = 1 AND u.int_status_id = 1
       AND NOT EXISTS (SELECT 1 FROM t_tenancy t WHERE t.int_live_unit_id = u.int_unit_id)
       AND (p_bedrooms IS NULL OR u.int_bedrooms = p_bedrooms)
       AND (p_max_rent IS NULL OR u.dec_monthly_rent <= p_max_rent)
       AND (v_like IS NULL OR u.vch_code LIKE v_like OR u.vch_name LIKE v_like
            OR u.txt_description LIKE v_like OR f.vch_name LIKE v_like)
     ORDER BY u.dec_monthly_rent, u.int_unit_id
     LIMIT v_offset, p_size;
END$$

DROP PROCEDURE IF EXISTS USP_UNIT_PUBLIC_GET_BY_ID$$
CREATE PROCEDURE USP_UNIT_PUBLIC_GET_BY_ID(IN p_unit_id INT)
BEGIN
    SELECT u.int_unit_id, u.vch_code, u.vch_name, u.txt_description,
           u.int_floor_id, f.vch_name AS vch_floor_name,
           u.int_bedrooms, u.int_bathrooms, u.int_area_sqft,
           u.dec_monthly_rent, u.dec_maintenance_charge, u.jsn_amenities,
           u.int_advance_months,
           ROUND(u.dec_monthly_rent * u.int_advance_months, 2) AS dec_advance_amount,
           (SELECT COUNT(*) FROM t_unit_photo p
             WHERE p.int_unit_id = u.int_unit_id AND p.tny_is_active = 1) AS int_photo_count,
           (SELECT p.int_unit_photo_id FROM t_unit_photo p
             WHERE p.int_unit_id = u.int_unit_id AND p.tny_is_active = 1
             ORDER BY p.tny_is_cover DESC, p.int_sort_order, p.int_unit_photo_id LIMIT 1) AS int_cover_photo_id,
           u.dt_listed_from
      FROM m_unit u
      JOIN m_floor f ON f.int_floor_id = u.int_floor_id
     WHERE u.int_unit_id = p_unit_id
       AND u.tny_is_active = 1 AND u.tny_is_listed = 1 AND u.int_status_id = 1
       AND NOT EXISTS (SELECT 1 FROM t_tenancy t WHERE t.int_live_unit_id = u.int_unit_id);
END$$

DELIMITER ;
