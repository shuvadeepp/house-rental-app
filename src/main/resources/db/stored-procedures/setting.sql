-- =====================================================================
-- setting.sql  -  Business settings (m_setting key/value)
-- Target: MariaDB 10.4 / MySQL 5.7+, schema rental_property_db
-- Safe to re-run.
--
-- Settings are edited by the owner from the "manage master" screen, e.g.
-- ADVANCE_MONTHS (advance = months x monthly rent) and NOTICE_MONTHS.
-- Keys cannot be created or deleted here; only existing keys can be updated,
-- and every value is validated by key.
--
-- NOTE: no late-fee calculation is done by the system (owner decision), so
-- LATE_FEE_* keys are stored but not used by billing.
--
-- Status codes: 0 success | 1 validation/duplicate | 2 not found
--               3 business rule violation | 9 unexpected error
-- =====================================================================
USE rental_property_db;

DELIMITER $$

DROP PROCEDURE IF EXISTS USP_SETTING_GET_ALL$$
CREATE PROCEDURE USP_SETTING_GET_ALL()
BEGIN
    SELECT int_setting_id, vch_key, txt_value, vch_description, dtm_updated_at
      FROM m_setting
     ORDER BY int_setting_id;
END$$

DROP PROCEDURE IF EXISTS USP_SETTING_GET_BY_KEY$$
CREATE PROCEDURE USP_SETTING_GET_BY_KEY(IN p_key VARCHAR(100))
BEGIN
    SELECT int_setting_id, vch_key, txt_value, vch_description, dtm_updated_at
      FROM m_setting
     WHERE vch_key = UPPER(TRIM(p_key));
END$$

-- Safe subset for the public site and apply form (no login needed).
DROP PROCEDURE IF EXISTS USP_SETTING_GET_PUBLIC$$
CREATE PROCEDURE USP_SETTING_GET_PUBLIC()
BEGIN
    SELECT vch_key, txt_value
      FROM m_setting
     WHERE vch_key IN ('PROPERTY_NAME', 'OWNER_NAME', 'OWNER_WHATSAPP',
                       'ADVANCE_MONTHS', 'NOTICE_MONTHS', 'DUE_DAY', 'PAYMENT_GATEWAY')
     ORDER BY int_setting_id;
END$$

DROP PROCEDURE IF EXISTS USP_SETTING_UPDATE$$
CREATE PROCEDURE USP_SETTING_UPDATE(
    IN  p_key         VARCHAR(100),
    IN  p_value       TEXT,
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
    DECLARE v_errno INT DEFAULT 0;
    DECLARE v_old   TEXT;
    DECLARE v_found INT DEFAULT 0;
    DECLARE v_num   INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    SET p_key   = UPPER(TRIM(IFNULL(p_key, '')));
    SET p_value = TRIM(IFNULL(p_value, ''));

    IF p_key = '' THEN
        SET p_status_code = 1; SET p_message = 'Setting key is required'; LEAVE proc;
    END IF;

    SELECT COUNT(*), MAX(txt_value) INTO v_found, v_old FROM m_setting WHERE vch_key = p_key;
    IF v_found = 0 THEN
        SET p_status_code = 2; SET p_message = 'Setting not found'; LEAVE proc;
    END IF;

    -- ---- per-key validation -------------------------------------------
    IF p_key IN ('BILLING_DAY', 'DUE_DAY', 'LATE_FEE_AFTER_DAY') THEN
        IF p_value NOT REGEXP '^[0-9]{1,2}$' THEN
            SET p_status_code = 1; SET p_message = CONCAT(p_key, ' must be a whole number'); LEAVE proc;
        END IF;
        SET v_num = CAST(p_value AS UNSIGNED);
        IF v_num < 1 OR v_num > 28 THEN
            SET p_status_code = 1; SET p_message = CONCAT(p_key, ' must be between 1 and 28'); LEAVE proc;
        END IF;
    ELSEIF p_key IN ('ADVANCE_MONTHS', 'NOTICE_MONTHS') THEN
        IF p_value NOT REGEXP '^[0-9]{1,2}$' THEN
            SET p_status_code = 1; SET p_message = CONCAT(p_key, ' must be a whole number'); LEAVE proc;
        END IF;
        SET v_num = CAST(p_value AS UNSIGNED);
        IF v_num > 12 THEN
            SET p_status_code = 1; SET p_message = CONCAT(p_key, ' must be between 0 and 12'); LEAVE proc;
        END IF;
    ELSEIF p_key = 'REMINDER_DAYS_BEFORE' THEN
        IF p_value NOT REGEXP '^[0-9]{1,2}$' THEN
            SET p_status_code = 1; SET p_message = 'REMINDER_DAYS_BEFORE must be a whole number'; LEAVE proc;
        END IF;
        SET v_num = CAST(p_value AS UNSIGNED);
        IF v_num > 15 THEN
            SET p_status_code = 1; SET p_message = 'REMINDER_DAYS_BEFORE must be between 0 and 15'; LEAVE proc;
        END IF;
    ELSEIF p_key = 'LATE_FEE_TYPE' THEN
        SET p_value = UPPER(p_value);
        IF p_value NOT IN ('NONE', 'FLAT', 'PERCENT') THEN
            SET p_status_code = 1; SET p_message = 'LATE_FEE_TYPE must be NONE, FLAT or PERCENT'; LEAVE proc;
        END IF;
    ELSEIF p_key = 'LATE_FEE_VALUE' THEN
        IF p_value NOT REGEXP '^[0-9]{1,8}([.][0-9]{1,2})?$' THEN
            SET p_status_code = 1; SET p_message = 'LATE_FEE_VALUE must be a non-negative amount'; LEAVE proc;
        END IF;
    ELSEIF p_key = 'PAYMENT_GATEWAY' THEN
        SET p_value = UPPER(p_value);
        IF p_value NOT IN ('RAZORPAY', 'MOCK') THEN
            SET p_status_code = 1; SET p_message = 'PAYMENT_GATEWAY must be RAZORPAY or MOCK'; LEAVE proc;
        END IF;
    ELSEIF p_key = 'OWNER_WHATSAPP' THEN
        IF p_value <> '' AND p_value NOT REGEXP '^[0-9]{10,15}$' THEN
            SET p_status_code = 1; SET p_message = 'OWNER_WHATSAPP must be 10 to 15 digits or empty'; LEAVE proc;
        END IF;
    ELSEIF p_key IN ('OWNER_NAME', 'PROPERTY_NAME') THEN
        IF p_value = '' OR CHAR_LENGTH(p_value) > 100 THEN
            SET p_status_code = 1; SET p_message = CONCAT(p_key, ' is required (max 100 characters)'); LEAVE proc;
        END IF;
    ELSE
        IF CHAR_LENGTH(p_value) > 1000 THEN
            SET p_status_code = 1; SET p_message = 'Value is too long (max 1000 characters)'; LEAVE proc;
        END IF;
    END IF;

    START TRANSACTION;
    UPDATE m_setting SET txt_value = p_value WHERE vch_key = p_key;
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, jsn_before, jsn_after)
    VALUES (p_actor_id, 'SETTING_UPDATE', 'SETTING',
            JSON_OBJECT('key', p_key, 'value', v_old),
            JSON_OBJECT('key', p_key, 'value', p_value));
    COMMIT;
    SET p_message = 'Setting updated';
END$$

DELIMITER ;
