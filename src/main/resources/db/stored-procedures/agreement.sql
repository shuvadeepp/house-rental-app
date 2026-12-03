-- =====================================================================
-- agreement.sql  -  Rent agreement templates and the agreement of each tenancy (versions, acceptance, PDF path)
-- Target: MariaDB 10.4, schema rental_property_db.  Safe to re-run.
-- Needs tenancy.sql and the notification templates.
--
-- Rules
--   * TEMPLATES (m_agreement_template): the owner edits the wording. The version number goes up whenever the
--     text changes. Exactly one active template is the default. A template is soft-deleted (never the default one).
--     Editing a template NEVER changes an agreement that was already made from it.
--   * A TENANCY'S AGREEMENT (t_agreement_version): version 1, 2, 3... of one tenancy, exactly one is current.
--     The owner makes a version either from a template (USP_AGREEMENT_GENERATE: the [placeholders] are filled with
--     the tenancy's own numbers) or with his own text (USP_AGREEMENT_SAVE_VERSION). Every new version retires the
--     old one and tells the tenant (AGREEMENT_UPDATED). Only a live tenancy gets a new version.
--   * The TENANT accepts a version (USP_AGREEMENT_ACCEPT): only the current one, only once; the time and the IP
--     address are kept. Any later change is a new version that needs a new acceptance.
--   * The PDF is made from the stored text on the first download; its path is kept (USP_AGREEMENT_SET_PDF).
--     Accepting a version clears that path, so the next download is made again and carries the acceptance.
--   * A tenant sees only the agreements of their own tenancies.
--
-- Placeholders filled by USP_AGREEMENT_GENERATE (square brackets, any case is NOT changed):
--   [owner_name] [tenant_name] [tenant_phone] [unit] [unit_code] [start_date] [end_date]
--   [rent] [maintenance] [advance] [advance_months] [deposit] [due_day] [billing_day]
-- Unknown [words] stay as written. Amounts are plain rupees (10000, or 10500.50).
--
-- Status codes: 0 success | 1 validation/duplicate | 2 not found
--               3 business rule violation | 9 unexpected error
-- =====================================================================
USE rental_property_db;

DELIMITER $$

-- =====================================================================
-- TEMPLATES
-- =====================================================================
DROP PROCEDURE IF EXISTS USP_AGREEMENT_TEMPLATE_GET_ALL$$
CREATE PROCEDURE USP_AGREEMENT_TEMPLATE_GET_ALL(IN p_include_inactive TINYINT)
BEGIN
    SELECT t.int_agreement_template_id, t.vch_name, t.int_version, t.tny_is_default, t.tny_is_active,
           CHAR_LENGTH(t.txt_body) AS int_body_length, t.dtm_created_at, t.dtm_updated_at
      FROM m_agreement_template t
     WHERE (IFNULL(p_include_inactive, 0) = 1 OR t.tny_is_active = 1)
     ORDER BY t.tny_is_default DESC, t.vch_name, t.int_agreement_template_id;
END$$

DROP PROCEDURE IF EXISTS USP_AGREEMENT_TEMPLATE_GET_BY_ID$$
CREATE PROCEDURE USP_AGREEMENT_TEMPLATE_GET_BY_ID(IN p_template_id INT)
BEGIN
    SELECT t.int_agreement_template_id, t.vch_name, t.int_version, t.tny_is_default, t.tny_is_active,
           t.txt_body, t.dtm_created_at, t.dtm_updated_at
      FROM m_agreement_template t
     WHERE t.int_agreement_template_id = p_template_id;
END$$

DROP PROCEDURE IF EXISTS USP_AGREEMENT_TEMPLATE_CREATE$$
CREATE PROCEDURE USP_AGREEMENT_TEMPLATE_CREATE(
    IN  p_name         VARCHAR(150),
    IN  p_body         LONGTEXT,
    IN  p_make_default TINYINT,
    IN  p_actor_id     INT,
    OUT p_status_code  INT,
    OUT p_message      VARCHAR(255),
    OUT p_new_id       INT)
proc: BEGIN
    DECLARE v_errno INT DEFAULT 0;
    DECLARE v_has_default INT DEFAULT 0;
    DECLARE v_default TINYINT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_new_id = NULL;
    SET p_name = NULLIF(TRIM(p_name), '');
    SET p_body = NULLIF(TRIM(p_body), '');

    IF p_name IS NULL OR CHAR_LENGTH(p_name) < 3 OR CHAR_LENGTH(p_name) > 150 THEN
        SET p_status_code = 1; SET p_message = 'The name is required (3 to 150 characters)'; LEAVE proc;
    END IF;
    IF p_body IS NULL OR CHAR_LENGTH(p_body) < 20 OR CHAR_LENGTH(p_body) > 50000 THEN
        SET p_status_code = 1; SET p_message = 'The agreement text is required (20 to 50000 characters)'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM m_agreement_template WHERE tny_is_active = 1 AND LOWER(vch_name) = LOWER(p_name)) THEN
        SET p_status_code = 1; SET p_message = 'A template with this name already exists'; LEAVE proc;
    END IF;

    START TRANSACTION;
    SELECT COUNT(*) INTO v_has_default FROM m_agreement_template WHERE tny_is_active = 1 AND tny_is_default = 1 FOR UPDATE;
    SET v_default = IF(IFNULL(p_make_default, 0) = 1 OR v_has_default = 0, 1, 0);
    IF v_default = 1 THEN
        UPDATE m_agreement_template SET tny_is_default = 0 WHERE tny_is_default = 1;
    END IF;
    INSERT INTO m_agreement_template (vch_name, txt_body, int_version, tny_is_default, tny_is_active)
    VALUES (p_name, p_body, 1, v_default, 1);
    SET p_new_id = LAST_INSERT_ID();
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'AGREEMENT_TEMPLATE_CREATE', 'AGREEMENT_TEMPLATE', p_new_id,
            JSON_OBJECT('name', p_name, 'default', v_default = 1));
    COMMIT;
    SET p_message = 'Template created';
END$$

DROP PROCEDURE IF EXISTS USP_AGREEMENT_TEMPLATE_UPDATE$$
CREATE PROCEDURE USP_AGREEMENT_TEMPLATE_UPDATE(
    IN  p_template_id INT,
    IN  p_name        VARCHAR(150),
    IN  p_body        LONGTEXT,
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
    DECLARE v_errno   INT DEFAULT 0;
    DECLARE v_active  TINYINT DEFAULT NULL;
    DECLARE v_name    VARCHAR(150) DEFAULT NULL;
    DECLARE v_body    LONGTEXT DEFAULT NULL;
    DECLARE v_version INT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    SET p_name = NULLIF(TRIM(p_name), '');
    SET p_body = NULLIF(TRIM(p_body), '');

    IF p_template_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Template id is required'; LEAVE proc;
    END IF;
    IF p_name IS NULL OR CHAR_LENGTH(p_name) < 3 OR CHAR_LENGTH(p_name) > 150 THEN
        SET p_status_code = 1; SET p_message = 'The name is required (3 to 150 characters)'; LEAVE proc;
    END IF;
    IF p_body IS NULL OR CHAR_LENGTH(p_body) < 20 OR CHAR_LENGTH(p_body) > 50000 THEN
        SET p_status_code = 1; SET p_message = 'The agreement text is required (20 to 50000 characters)'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;

    START TRANSACTION;
    SELECT tny_is_active, vch_name, txt_body, int_version INTO v_active, v_name, v_body, v_version
      FROM m_agreement_template WHERE int_agreement_template_id = p_template_id FOR UPDATE;
    IF v_active IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Template not found'; LEAVE proc;
    END IF;
    IF v_active = 0 THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'This template has been deleted'; LEAVE proc;
    END IF;
    IF LOWER(p_name) <> LOWER(v_name) AND EXISTS (SELECT 1 FROM m_agreement_template
                                                   WHERE tny_is_active = 1 AND LOWER(vch_name) = LOWER(p_name)
                                                     AND int_agreement_template_id <> p_template_id) THEN
        ROLLBACK; SET p_status_code = 1; SET p_message = 'A template with this name already exists'; LEAVE proc;
    END IF;
    IF p_name = v_name AND p_body = v_body THEN
        ROLLBACK; SET p_message = 'Nothing was changed'; LEAVE proc;
    END IF;

    UPDATE m_agreement_template
       SET vch_name = p_name, txt_body = p_body, int_version = IF(p_body = v_body, int_version, int_version + 1)
     WHERE int_agreement_template_id = p_template_id;
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'AGREEMENT_TEMPLATE_UPDATE', 'AGREEMENT_TEMPLATE', p_template_id,
            JSON_OBJECT('name', p_name, 'textChanged', p_body <> v_body, 'version', IF(p_body = v_body, v_version, v_version + 1)));
    COMMIT;
    SET p_message = IF(p_body = v_body, 'Template updated', CONCAT('Template updated to version ', v_version + 1));
END$$

DROP PROCEDURE IF EXISTS USP_AGREEMENT_TEMPLATE_SET_DEFAULT$$
CREATE PROCEDURE USP_AGREEMENT_TEMPLATE_SET_DEFAULT(
    IN  p_template_id INT,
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
    IF p_template_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Template id is required'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;

    START TRANSACTION;
    SELECT tny_is_active INTO v_active FROM m_agreement_template WHERE int_agreement_template_id = p_template_id FOR UPDATE;
    IF v_active IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Template not found'; LEAVE proc;
    END IF;
    IF v_active = 0 THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'A deleted template cannot be the default'; LEAVE proc;
    END IF;
    UPDATE m_agreement_template SET tny_is_default = 0 WHERE tny_is_default = 1 AND int_agreement_template_id <> p_template_id;
    UPDATE m_agreement_template SET tny_is_default = 1 WHERE int_agreement_template_id = p_template_id;
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id)
    VALUES (p_actor_id, 'AGREEMENT_TEMPLATE_DEFAULT', 'AGREEMENT_TEMPLATE', p_template_id);
    COMMIT;
    SET p_message = 'This is now the default template';
END$$

DROP PROCEDURE IF EXISTS USP_AGREEMENT_TEMPLATE_DELETE$$
CREATE PROCEDURE USP_AGREEMENT_TEMPLATE_DELETE(
    IN  p_template_id INT,
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
    DECLARE v_errno   INT DEFAULT 0;
    DECLARE v_active  TINYINT DEFAULT NULL;
    DECLARE v_default TINYINT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    IF p_template_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Template id is required'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;

    START TRANSACTION;
    SELECT tny_is_active, tny_is_default INTO v_active, v_default
      FROM m_agreement_template WHERE int_agreement_template_id = p_template_id FOR UPDATE;
    IF v_active IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Template not found'; LEAVE proc;
    END IF;
    IF v_active = 0 THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'This template is already deleted'; LEAVE proc;
    END IF;
    IF v_default = 1 THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'The default template cannot be deleted. Make another template the default first'; LEAVE proc;
    END IF;
    UPDATE m_agreement_template SET tny_is_active = 0 WHERE int_agreement_template_id = p_template_id;
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id)
    VALUES (p_actor_id, 'AGREEMENT_TEMPLATE_DELETE', 'AGREEMENT_TEMPLATE', p_template_id);
    COMMIT;
    SET p_message = 'Template deleted';
END$$

-- =====================================================================
-- THE AGREEMENT OF A TENANCY
-- =====================================================================

-- all versions of one tenancy, newest first, without the text (a tenant passes their own id)
DROP PROCEDURE IF EXISTS USP_AGREEMENT_GET_BY_TENANCY$$
CREATE PROCEDURE USP_AGREEMENT_GET_BY_TENANCY(IN p_tenancy_id INT, IN p_user_id INT)
BEGIN
    SELECT v.int_agreement_version_id, v.int_tenancy_id, v.int_version_no, v.vch_change_note, v.tny_is_current,
           v.dtm_accepted_at, v.vch_accepted_ip, v.int_changed_by, cu.vch_name AS vch_changed_by_name,
           IF(v.vch_pdf_path IS NULL, 0, 1) AS tny_has_pdf, CHAR_LENGTH(v.txt_body) AS int_body_length,
           v.dtm_created_at
      FROM t_agreement_version v
      JOIN t_tenancy t ON t.int_tenancy_id = v.int_tenancy_id
      LEFT JOIN t_user cu ON cu.int_user_id = v.int_changed_by
     WHERE v.int_tenancy_id = p_tenancy_id AND (p_user_id IS NULL OR t.int_user_id = p_user_id)
     ORDER BY v.int_version_no DESC;
END$$

-- one version WITH its text
DROP PROCEDURE IF EXISTS USP_AGREEMENT_GET_BY_ID$$
CREATE PROCEDURE USP_AGREEMENT_GET_BY_ID(IN p_version_id INT, IN p_user_id INT)
BEGIN
    SELECT v.int_agreement_version_id, v.int_tenancy_id, v.int_version_no, v.vch_change_note, v.tny_is_current,
           v.dtm_accepted_at, v.vch_accepted_ip, v.int_changed_by, cu.vch_name AS vch_changed_by_name,
           IF(v.vch_pdf_path IS NULL, 0, 1) AS tny_has_pdf, v.vch_pdf_path, v.txt_body, v.dtm_created_at,
           t.int_unit_id, u.vch_code AS vch_unit_code, u.vch_name AS vch_unit_name,
           t.int_user_id, tu.vch_name AS vch_tenant_name
      FROM t_agreement_version v
      JOIN t_tenancy t ON t.int_tenancy_id = v.int_tenancy_id
      JOIN m_unit u ON u.int_unit_id = t.int_unit_id
      JOIN t_user tu ON tu.int_user_id = t.int_user_id
      LEFT JOIN t_user cu ON cu.int_user_id = v.int_changed_by
     WHERE v.int_agreement_version_id = p_version_id AND (p_user_id IS NULL OR t.int_user_id = p_user_id);
END$$

-- the CURRENT agreement of a tenant's own tenancy (the live one, else the latest ended one)
DROP PROCEDURE IF EXISTS USP_AGREEMENT_GET_CURRENT_FOR_USER$$
CREATE PROCEDURE USP_AGREEMENT_GET_CURRENT_FOR_USER(IN p_user_id INT)
BEGIN
    DECLARE v_tenancy INT DEFAULT NULL;
    SELECT int_tenancy_id INTO v_tenancy FROM t_tenancy
     WHERE int_user_id = p_user_id
     ORDER BY IF(int_status_id IN (1, 2), 0, 1), dt_start_date DESC, int_tenancy_id DESC LIMIT 1;
    SELECT v.int_agreement_version_id, v.int_tenancy_id, v.int_version_no, v.vch_change_note, v.tny_is_current,
           v.dtm_accepted_at, v.vch_accepted_ip, v.int_changed_by, cu.vch_name AS vch_changed_by_name,
           IF(v.vch_pdf_path IS NULL, 0, 1) AS tny_has_pdf, v.vch_pdf_path, v.txt_body, v.dtm_created_at,
           t.int_unit_id, u.vch_code AS vch_unit_code, u.vch_name AS vch_unit_name,
           t.int_user_id, tu.vch_name AS vch_tenant_name
      FROM t_agreement_version v
      JOIN t_tenancy t ON t.int_tenancy_id = v.int_tenancy_id
      JOIN m_unit u ON u.int_unit_id = t.int_unit_id
      JOIN t_user tu ON tu.int_user_id = t.int_user_id
      LEFT JOIN t_user cu ON cu.int_user_id = v.int_changed_by
     WHERE v.int_tenancy_id = v_tenancy AND v.tny_is_current = 1;
END$$

-- =====================================================================
-- USP_AGREEMENT_SAVE_VERSION : a new current version with the owner's own text
-- =====================================================================
DROP PROCEDURE IF EXISTS USP_AGREEMENT_SAVE_VERSION$$
CREATE PROCEDURE USP_AGREEMENT_SAVE_VERSION(
    IN  p_tenancy_id  INT,
    IN  p_body        LONGTEXT,
    IN  p_note        VARCHAR(255),
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255),
    OUT p_new_id      INT)
proc: BEGIN
    DECLARE v_errno   INT DEFAULT 0;
    DECLARE v_status  INT DEFAULT NULL;
    DECLARE v_user_id INT DEFAULT NULL;
    DECLARE v_phone   VARCHAR(20) DEFAULT NULL;
    DECLARE v_next    INT DEFAULT 1;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_new_id = NULL;
    SET p_body = NULLIF(TRIM(p_body), '');
    SET p_note = NULLIF(TRIM(p_note), '');

    IF p_tenancy_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Tenancy id is required'; LEAVE proc;
    END IF;
    IF p_body IS NULL OR CHAR_LENGTH(p_body) < 20 OR CHAR_LENGTH(p_body) > 50000 THEN
        SET p_status_code = 1; SET p_message = 'The agreement text is required (20 to 50000 characters)'; LEAVE proc;
    END IF;
    IF p_note IS NOT NULL AND CHAR_LENGTH(p_note) > 255 THEN
        SET p_status_code = 1; SET p_message = 'The change note is too long (max 255 characters)'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;

    START TRANSACTION;
    -- the tenancy row serialises version numbers: two owners saving together get 2 and 3, never 2 and 2
    SELECT t.int_status_id, t.int_user_id, u.vch_phone INTO v_status, v_user_id, v_phone
      FROM t_tenancy t JOIN t_user u ON u.int_user_id = t.int_user_id
     WHERE t.int_tenancy_id = p_tenancy_id FOR UPDATE;
    IF v_status IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Tenancy not found'; LEAVE proc;
    END IF;
    IF v_status = 3 THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'This tenancy has ended. Its agreement can no longer be changed'; LEAVE proc;
    END IF;

    SELECT IFNULL(MAX(int_version_no), 0) + 1 INTO v_next FROM t_agreement_version WHERE int_tenancy_id = p_tenancy_id;
    UPDATE t_agreement_version SET tny_is_current = 0 WHERE int_tenancy_id = p_tenancy_id AND tny_is_current = 1;
    INSERT INTO t_agreement_version (int_tenancy_id, int_version_no, txt_body, int_changed_by, vch_change_note, tny_is_current)
    VALUES (p_tenancy_id, v_next, p_body, p_actor_id, IFNULL(p_note, 'New version'), 1);
    SET p_new_id = LAST_INSERT_ID();

    INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id, int_notification_channel_id,
                                jsn_payload, vch_ref_type, int_ref_id, int_status_id)
    SELECT v_user_id, v_phone, tp.int_notification_template_id, tp.int_notification_channel_id,
           JSON_OBJECT('version', v_next), 'AGREEMENT', p_new_id, 1
      FROM m_notification_template tp WHERE tp.vch_code = 'AGREEMENT_UPDATED' AND tp.tny_is_active = 1;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'AGREEMENT_VERSION', 'AGREEMENT', p_new_id,
            JSON_OBJECT('tenancyId', p_tenancy_id, 'version', v_next));
    COMMIT;
    SET p_message = CONCAT('Agreement version ', v_next, ' saved');
END$$

-- =====================================================================
-- USP_AGREEMENT_GENERATE : a new current version made from a template, placeholders filled from the tenancy
-- p_template_id NULL = the default template.
-- =====================================================================
DROP PROCEDURE IF EXISTS USP_AGREEMENT_GENERATE$$
CREATE PROCEDURE USP_AGREEMENT_GENERATE(
    IN  p_tenancy_id  INT,
    IN  p_template_id INT,
    IN  p_note        VARCHAR(255),
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255),
    OUT p_new_id      INT)
proc: BEGIN
    DECLARE v_errno    INT DEFAULT 0;
    DECLARE v_tpl_id   INT DEFAULT NULL;
    DECLARE v_tpl_name VARCHAR(150) DEFAULT NULL;
    DECLARE v_tpl_ver  INT DEFAULT NULL;
    DECLARE v_body     LONGTEXT DEFAULT NULL;
    DECLARE v_owner    VARCHAR(100) DEFAULT NULL;
    DECLARE v_tenant   VARCHAR(100) DEFAULT NULL;
    DECLARE v_phone    VARCHAR(20) DEFAULT NULL;
    DECLARE v_unit     VARCHAR(100) DEFAULT NULL;
    DECLARE v_code     VARCHAR(30) DEFAULT NULL;
    DECLARE v_start    DATE DEFAULT NULL;
    DECLARE v_end      DATE DEFAULT NULL;
    DECLARE v_rent     DECIMAL(10,2) DEFAULT NULL;
    DECLARE v_maint    DECIMAL(10,2) DEFAULT NULL;
    DECLARE v_adv      DECIMAL(10,2) DEFAULT NULL;
    DECLARE v_months   INT DEFAULT NULL;
    DECLARE v_dep      DECIMAL(10,2) DEFAULT NULL;
    DECLARE v_due      INT DEFAULT NULL;
    DECLARE v_bill     INT DEFAULT NULL;
    DECLARE v_status   INT DEFAULT NULL;
    DECLARE v_s        INT DEFAULT 0;
    DECLARE v_m        VARCHAR(255) DEFAULT NULL;
    DECLARE v_id       INT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_new_id = NULL;
    SET p_note = NULLIF(TRIM(p_note), '');

    IF p_tenancy_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Tenancy id is required'; LEAVE proc;
    END IF;
    IF p_note IS NOT NULL AND CHAR_LENGTH(p_note) > 255 THEN
        SET p_status_code = 1; SET p_message = 'The change note is too long (max 255 characters)'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;

    SELECT t.int_status_id, tu.vch_name, tu.vch_phone, u.vch_name, u.vch_code, t.dt_start_date, t.dt_end_date,
           t.dec_monthly_rent, t.dec_maintenance_charge, t.dec_advance_amount, t.int_advance_months,
           t.dec_security_deposit, t.int_due_day, t.int_billing_day
      INTO v_status, v_tenant, v_phone, v_unit, v_code, v_start, v_end, v_rent, v_maint, v_adv, v_months, v_dep, v_due, v_bill
      FROM t_tenancy t JOIN t_user tu ON tu.int_user_id = t.int_user_id JOIN m_unit u ON u.int_unit_id = t.int_unit_id
     WHERE t.int_tenancy_id = p_tenancy_id;
    IF v_status IS NULL THEN
        SET p_status_code = 2; SET p_message = 'Tenancy not found'; LEAVE proc;
    END IF;
    IF v_status = 3 THEN
        SET p_status_code = 3; SET p_message = 'This tenancy has ended. Its agreement can no longer be changed'; LEAVE proc;
    END IF;

    IF p_template_id IS NULL THEN
        SELECT int_agreement_template_id, vch_name, int_version, txt_body INTO v_tpl_id, v_tpl_name, v_tpl_ver, v_body
          FROM m_agreement_template WHERE tny_is_active = 1 AND tny_is_default = 1 LIMIT 1;
        IF v_tpl_id IS NULL THEN
            SET p_status_code = 3; SET p_message = 'There is no default template. Create one first'; LEAVE proc;
        END IF;
    ELSE
        SELECT int_agreement_template_id, vch_name, int_version, txt_body INTO v_tpl_id, v_tpl_name, v_tpl_ver, v_body
          FROM m_agreement_template WHERE int_agreement_template_id = p_template_id AND tny_is_active = 1;
        IF v_tpl_id IS NULL THEN
            SET p_status_code = 2; SET p_message = 'Template not found'; LEAVE proc;
        END IF;
    END IF;

    SELECT u.vch_name INTO v_owner FROM t_user u JOIN m_role r ON r.int_role_id = u.int_role_id
     WHERE r.vch_code = 'OWNER' AND u.tny_is_active = 1 ORDER BY u.int_user_id LIMIT 1;

    SET v_body = REPLACE(v_body, '[owner_name]', IFNULL(v_owner, ''));
    SET v_body = REPLACE(v_body, '[tenant_name]', v_tenant);
    SET v_body = REPLACE(v_body, '[tenant_phone]', IFNULL(v_phone, ''));
    SET v_body = REPLACE(v_body, '[unit_code]', v_code);
    SET v_body = REPLACE(v_body, '[unit]', v_unit);
    SET v_body = REPLACE(v_body, '[start_date]', DATE_FORMAT(v_start, '%d %b %Y'));
    SET v_body = REPLACE(v_body, '[end_date]', IF(v_end IS NULL, '', DATE_FORMAT(v_end, '%d %b %Y')));
    SET v_body = REPLACE(v_body, '[rent]', IF(v_rent = FLOOR(v_rent), CAST(FLOOR(v_rent) AS CHAR), CAST(v_rent AS CHAR)));
    SET v_body = REPLACE(v_body, '[maintenance]', IF(v_maint = FLOOR(v_maint), CAST(FLOOR(v_maint) AS CHAR), CAST(v_maint AS CHAR)));
    SET v_body = REPLACE(v_body, '[advance_months]', CAST(v_months AS CHAR));
    SET v_body = REPLACE(v_body, '[advance]', IF(v_adv = FLOOR(v_adv), CAST(FLOOR(v_adv) AS CHAR), CAST(v_adv AS CHAR)));
    SET v_body = REPLACE(v_body, '[deposit]', IF(v_dep = FLOOR(v_dep), CAST(FLOOR(v_dep) AS CHAR), CAST(v_dep AS CHAR)));
    SET v_body = REPLACE(v_body, '[due_day]', CONCAT(v_due, CASE WHEN v_due IN (11, 12, 13) THEN 'th' WHEN v_due MOD 10 = 1 THEN 'st'
                                                              WHEN v_due MOD 10 = 2 THEN 'nd' WHEN v_due MOD 10 = 3 THEN 'rd' ELSE 'th' END));
    SET v_body = REPLACE(v_body, '[billing_day]', CONCAT(v_bill, CASE WHEN v_bill IN (11, 12, 13) THEN 'th' WHEN v_bill MOD 10 = 1 THEN 'st'
                                                                    WHEN v_bill MOD 10 = 2 THEN 'nd' WHEN v_bill MOD 10 = 3 THEN 'rd' ELSE 'th' END));

    CALL USP_AGREEMENT_SAVE_VERSION(p_tenancy_id, v_body,
                                    IFNULL(p_note, CONCAT('Made from the template "', v_tpl_name, '" v', v_tpl_ver)),
                                    p_actor_id, v_s, v_m, v_id);
    SET p_status_code = v_s;
    SET p_message = v_m;
    SET p_new_id = v_id;
END$$

-- =====================================================================
-- USP_AGREEMENT_ACCEPT : the tenant accepts the CURRENT version of their own tenancy (once)
-- =====================================================================
DROP PROCEDURE IF EXISTS USP_AGREEMENT_ACCEPT$$
CREATE PROCEDURE USP_AGREEMENT_ACCEPT(
    IN  p_version_id  INT,
    IN  p_user_id     INT,
    IN  p_ip          VARCHAR(45),
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
    DECLARE v_errno    INT DEFAULT 0;
    DECLARE v_current  TINYINT DEFAULT NULL;
    DECLARE v_accepted DATETIME DEFAULT NULL;
    DECLARE v_no       INT DEFAULT NULL;
    DECLARE v_tenancy  INT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    SET p_ip = NULLIF(TRIM(p_ip), '');

    IF p_version_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Agreement version is required'; LEAVE proc;
    END IF;
    IF p_user_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_user_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;
    IF p_ip IS NOT NULL AND CHAR_LENGTH(p_ip) > 45 THEN
        SET p_ip = LEFT(p_ip, 45);
    END IF;

    START TRANSACTION;
    SELECT v.tny_is_current, v.dtm_accepted_at, v.int_version_no, v.int_tenancy_id
      INTO v_current, v_accepted, v_no, v_tenancy
      FROM t_agreement_version v JOIN t_tenancy t ON t.int_tenancy_id = v.int_tenancy_id
     WHERE v.int_agreement_version_id = p_version_id AND t.int_user_id = p_user_id
       FOR UPDATE;
    IF v_current IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Agreement not found'; LEAVE proc;
    END IF;
    IF v_current = 0 THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'A newer version of the agreement exists. Please read and accept that one'; LEAVE proc;
    END IF;
    IF v_accepted IS NOT NULL THEN
        ROLLBACK; SET p_status_code = 3;
        SET p_message = CONCAT('You already accepted this version on ', DATE_FORMAT(v_accepted, '%d %b %Y'));
        LEAVE proc;
    END IF;

    -- the stored PDF is cleared so the next download is made again and shows the acceptance
    UPDATE t_agreement_version SET dtm_accepted_at = NOW(), vch_accepted_ip = p_ip, vch_pdf_path = NULL
     WHERE int_agreement_version_id = p_version_id;
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after, vch_ip)
    VALUES (p_user_id, 'AGREEMENT_ACCEPT', 'AGREEMENT', p_version_id, JSON_OBJECT('tenancyId', v_tenancy, 'version', v_no), p_ip);
    COMMIT;
    SET p_message = CONCAT('You accepted version ', v_no, ' of the agreement');
END$$

-- remember where the PDF of a version was stored (the text of a version never changes, so the PDF never goes stale)
DROP PROCEDURE IF EXISTS USP_AGREEMENT_SET_PDF$$
CREATE PROCEDURE USP_AGREEMENT_SET_PDF(
    IN  p_version_id  INT,
    IN  p_pdf_path    VARCHAR(500),
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
    SET p_status_code = 0; SET p_message = 'OK';
    SET p_pdf_path = NULLIF(TRIM(p_pdf_path), '');
    IF p_version_id IS NULL OR p_pdf_path IS NULL OR CHAR_LENGTH(p_pdf_path) > 500 THEN
        SET p_status_code = 1; SET p_message = 'Version and a valid path are required'; LEAVE proc;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM t_agreement_version WHERE int_agreement_version_id = p_version_id) THEN
        SET p_status_code = 2; SET p_message = 'Agreement not found'; LEAVE proc;
    END IF;
    UPDATE t_agreement_version SET vch_pdf_path = p_pdf_path WHERE int_agreement_version_id = p_version_id;
    SET p_message = 'PDF path saved';
END$$

DELIMITER ;
