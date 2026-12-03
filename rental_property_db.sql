-- phpMyAdmin SQL Dump
-- version 5.2.0
-- https://www.phpmyadmin.net/
--
-- Host: 127.0.0.1
-- Generation Time: Dec 03, 2026 at 02:06 PM
-- Server version: 10.4.24-MariaDB
-- PHP Version: 7.4.29

SET SQL_MODE = "NO_AUTO_VALUE_ON_ZERO";
START TRANSACTION;
SET time_zone = "+00:00";


/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!40101 SET NAMES utf8mb4 */;

--
-- Database: `rental_property_db`
--

DELIMITER $$
--
-- Procedures
--
CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_ACTIVITY_LOG_GET_ALL` (IN `p_page` INT, IN `p_size` INT, IN `p_search` VARCHAR(100), IN `p_user_id` INT, IN `p_ref_type` VARCHAR(30), IN `p_from_date` DATE, IN `p_to_date` DATE, OUT `p_total_rows` INT)   BEGIN
    DECLARE v_offset INT;
    DECLARE v_like   VARCHAR(110);

    IF p_page IS NULL OR p_page < 1 THEN SET p_page = 1; END IF;
    IF p_size IS NULL OR p_size < 1 THEN SET p_size = 20; END IF;
    IF p_size > 100 THEN SET p_size = 100; END IF;
    SET v_offset = (p_page - 1) * p_size;
    SET v_like = IF(p_search IS NULL OR TRIM(p_search) = '', NULL, CONCAT('%', TRIM(p_search), '%'));

    SELECT COUNT(*) INTO p_total_rows
      FROM t_activity_log a
     WHERE (p_user_id  IS NULL OR a.int_user_id = p_user_id)
       AND (p_ref_type IS NULL OR p_ref_type = '' OR a.vch_ref_type = p_ref_type)
       AND (p_from_date IS NULL OR a.dtm_created_at >= p_from_date)
       AND (p_to_date   IS NULL OR a.dtm_created_at <  DATE_ADD(p_to_date, INTERVAL 1 DAY))
       AND (v_like IS NULL OR a.vch_action LIKE v_like OR a.vch_ref_type LIKE v_like);

    SELECT a.bint_activity_log_id, a.int_user_id, u.vch_name AS vch_user_name,
           a.vch_action, a.vch_ref_type, a.int_ref_id,
           a.jsn_before, a.jsn_after, a.vch_ip, a.dtm_created_at
      FROM t_activity_log a
      LEFT JOIN t_user u ON u.int_user_id = a.int_user_id
     WHERE (p_user_id  IS NULL OR a.int_user_id = p_user_id)
       AND (p_ref_type IS NULL OR p_ref_type = '' OR a.vch_ref_type = p_ref_type)
       AND (p_from_date IS NULL OR a.dtm_created_at >= p_from_date)
       AND (p_to_date   IS NULL OR a.dtm_created_at <  DATE_ADD(p_to_date, INTERVAL 1 DAY))
       AND (v_like IS NULL OR a.vch_action LIKE v_like OR a.vch_ref_type LIKE v_like)
     ORDER BY a.bint_activity_log_id DESC
     LIMIT v_offset, p_size;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_ACTIVITY_LOG_INSERT` (IN `p_user_id` INT, IN `p_action` VARCHAR(60), IN `p_ref_type` VARCHAR(30), IN `p_ref_id` INT, IN `p_before` LONGTEXT, IN `p_after` LONGTEXT, IN `p_ip` VARCHAR(45), OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_new_id` BIGINT)   proc: BEGIN
    DECLARE v_errno INT DEFAULT 0;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0;
    SET p_message     = 'OK';
    SET p_new_id      = NULL;

    IF p_action IS NULL OR TRIM(p_action) = '' THEN
        SET p_status_code = 1; SET p_message = 'Action is required'; LEAVE proc;
    END IF;
    IF p_user_id IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_user_id) THEN
        SET p_status_code = 2; SET p_message = 'User not found'; LEAVE proc;
    END IF;

    START TRANSACTION;
    INSERT INTO t_activity_log
        (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_before, jsn_after, vch_ip)
    VALUES
        (p_user_id, TRIM(p_action), p_ref_type, p_ref_id, p_before, p_after, p_ip);
    SET p_new_id = LAST_INSERT_ID();
    COMMIT;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_AGREEMENT_ACCEPT` (IN `p_version_id` INT, IN `p_user_id` INT, IN `p_ip` VARCHAR(45), OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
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

    
    UPDATE t_agreement_version SET dtm_accepted_at = NOW(), vch_accepted_ip = p_ip, vch_pdf_path = NULL
     WHERE int_agreement_version_id = p_version_id;
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after, vch_ip)
    VALUES (p_user_id, 'AGREEMENT_ACCEPT', 'AGREEMENT', p_version_id, JSON_OBJECT('tenancyId', v_tenancy, 'version', v_no), p_ip);
    COMMIT;
    SET p_message = CONCAT('You accepted version ', v_no, ' of the agreement');
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_AGREEMENT_GENERATE` (IN `p_tenancy_id` INT, IN `p_template_id` INT, IN `p_note` VARCHAR(255), IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_new_id` INT)   proc: BEGIN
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

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_AGREEMENT_GET_BY_ID` (IN `p_version_id` INT, IN `p_user_id` INT)   BEGIN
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

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_AGREEMENT_GET_BY_TENANCY` (IN `p_tenancy_id` INT, IN `p_user_id` INT)   BEGIN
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

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_AGREEMENT_GET_CURRENT_FOR_USER` (IN `p_user_id` INT)   BEGIN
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

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_AGREEMENT_SAVE_VERSION` (IN `p_tenancy_id` INT, IN `p_body` LONGTEXT, IN `p_note` VARCHAR(255), IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_new_id` INT)   proc: BEGIN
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

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_AGREEMENT_SET_PDF` (IN `p_version_id` INT, IN `p_pdf_path` VARCHAR(500), OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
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

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_AGREEMENT_TEMPLATE_CREATE` (IN `p_name` VARCHAR(150), IN `p_body` LONGTEXT, IN `p_make_default` TINYINT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_new_id` INT)   proc: BEGIN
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

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_AGREEMENT_TEMPLATE_DELETE` (IN `p_template_id` INT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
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

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_AGREEMENT_TEMPLATE_GET_ALL` (IN `p_include_inactive` TINYINT)   BEGIN
    SELECT t.int_agreement_template_id, t.vch_name, t.int_version, t.tny_is_default, t.tny_is_active,
           CHAR_LENGTH(t.txt_body) AS int_body_length, t.dtm_created_at, t.dtm_updated_at
      FROM m_agreement_template t
     WHERE (IFNULL(p_include_inactive, 0) = 1 OR t.tny_is_active = 1)
     ORDER BY t.tny_is_default DESC, t.vch_name, t.int_agreement_template_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_AGREEMENT_TEMPLATE_GET_BY_ID` (IN `p_template_id` INT)   BEGIN
    SELECT t.int_agreement_template_id, t.vch_name, t.int_version, t.tny_is_default, t.tny_is_active,
           t.txt_body, t.dtm_created_at, t.dtm_updated_at
      FROM m_agreement_template t
     WHERE t.int_agreement_template_id = p_template_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_AGREEMENT_TEMPLATE_SET_DEFAULT` (IN `p_template_id` INT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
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

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_AGREEMENT_TEMPLATE_UPDATE` (IN `p_template_id` INT, IN `p_name` VARCHAR(150), IN `p_body` LONGTEXT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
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

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_APPLICATION_APPROVE` (IN `p_application_id` INT, IN `p_start_date` DATE, IN `p_owner_note` TEXT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_tenancy_id` INT, OUT `p_user_id` INT, OUT `p_rejected_others` INT)   proc: BEGIN
    DECLARE v_errno       INT DEFAULT 0;
    DECLARE v_status      INT DEFAULT NULL;
    DECLARE v_unit_id     INT DEFAULT NULL;
    DECLARE v_no          VARCHAR(30) DEFAULT NULL;
    DECLARE v_name        VARCHAR(150) DEFAULT NULL;
    DECLARE v_phone       VARCHAR(20) DEFAULT NULL;
    DECLARE v_email       VARCHAR(150) DEFAULT NULL;
    DECLARE v_adv_amount  DECIMAL(10,2) DEFAULT NULL;
    DECLARE v_adv_months  INT DEFAULT NULL;
    DECLARE v_rent        DECIMAL(10,2) DEFAULT NULL;
    DECLARE v_maint       DECIMAL(10,2) DEFAULT NULL;
    DECLARE v_pref        DATE DEFAULT NULL;
    DECLARE v_pay_id      INT DEFAULT NULL;
    DECLARE v_paid_at     DATETIME DEFAULT NULL;
    DECLARE v_unit_status INT DEFAULT NULL;
    DECLARE v_unit_active TINYINT DEFAULT NULL;
    DECLARE v_user_id     INT DEFAULT NULL;
    DECLARE v_user_role   VARCHAR(30) DEFAULT NULL;
    DECLARE v_user_active TINYINT DEFAULT NULL;
    DECLARE v_start       DATE DEFAULT NULL;
    DECLARE v_billing     INT DEFAULT 1;
    DECLARE v_due         INT DEFAULT 5;
    DECLARE v_tenancy     INT DEFAULT NULL;
    DECLARE v_rejected    INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR 1062
    BEGIN
        ROLLBACK;
        SET p_status_code = 3; SET p_message = 'The unit already has a live tenancy, or this phone number is already in use';
    END;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    SET p_tenancy_id = NULL; SET p_user_id = NULL; SET p_rejected_others = 0;
    SET p_owner_note = NULLIF(TRIM(p_owner_note), '');

    IF p_application_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Application id is required'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The approving user is required'; LEAVE proc;
    END IF;
    IF p_owner_note IS NOT NULL AND CHAR_LENGTH(p_owner_note) > 2000 THEN
        SET p_status_code = 1; SET p_message = 'Note is too long (max 2000 characters)'; LEAVE proc;
    END IF;
    IF p_start_date IS NOT NULL AND (p_start_date < DATE_SUB(CURDATE(), INTERVAL 31 DAY)
                                     OR p_start_date > DATE_ADD(CURDATE(), INTERVAL 365 DAY)) THEN
        SET p_status_code = 1; SET p_message = 'Start date must be within 31 days back and 1 year ahead'; LEAVE proc;
    END IF;

    START TRANSACTION;
    
    
    
    SELECT int_unit_id INTO v_unit_id FROM t_application WHERE int_application_id = p_application_id;
    IF v_unit_id IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Application not found'; LEAVE proc;
    END IF;
    SELECT int_status_id, tny_is_active INTO v_unit_status, v_unit_active
      FROM m_unit WHERE int_unit_id = v_unit_id FOR UPDATE;

    SELECT int_status_id, vch_application_no, vch_applicant_name, vch_phone, vch_email,
           dec_advance_amount, int_advance_months, dec_monthly_rent, dec_maintenance_charge, dt_preferred_move_in
      INTO v_status, v_no, v_name, v_phone, v_email,
           v_adv_amount, v_adv_months, v_rent, v_maint, v_pref
      FROM t_application WHERE int_application_id = p_application_id FOR UPDATE;
    IF v_status IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Application not found'; LEAVE proc;
    END IF;
    IF v_status NOT IN (1, 2) THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'Only an open application can be approved'; LEAVE proc;
    END IF;

    SELECT int_payment_id, dtm_paid_at INTO v_pay_id, v_paid_at
      FROM t_payment
     WHERE int_application_id = p_application_id AND int_payment_purpose_id = 2 AND int_status_id = 2
     ORDER BY int_payment_id LIMIT 1;
    IF v_pay_id IS NULL THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'The advance has not been received yet'; LEAVE proc;
    END IF;

    IF v_unit_active = 0 OR v_unit_status <> 1
       OR EXISTS (SELECT 1 FROM t_tenancy WHERE int_unit_id = v_unit_id AND int_status_id IN (1, 2)) THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'The unit is no longer available (it must be Available with no live tenancy)'; LEAVE proc;
    END IF;

    
    SELECT u.int_user_id, r.vch_code, u.tny_is_active INTO v_user_id, v_user_role, v_user_active
      FROM t_user u JOIN m_role r ON r.int_role_id = u.int_role_id WHERE u.vch_phone = v_phone;
    IF v_user_id IS NOT NULL THEN
        IF v_user_role <> 'TENANT' THEN
            ROLLBACK; SET p_status_code = 3; SET p_message = 'This phone number belongs to an owner/admin account'; LEAVE proc;
        END IF;
        IF v_user_active = 0 THEN
            ROLLBACK; SET p_status_code = 3; SET p_message = 'This tenant account is deactivated. Restore it first'; LEAVE proc;
        END IF;
    ELSE
        INSERT INTO t_user (vch_name, vch_phone, vch_email, int_role_id) VALUES (v_name, v_phone, v_email, 3);
        SET v_user_id = LAST_INSERT_ID();
    END IF;

    SELECT CAST(txt_value AS UNSIGNED) INTO v_billing FROM m_setting
     WHERE vch_key = 'BILLING_DAY' AND txt_value REGEXP '^[0-9]{1,2}$';
    SELECT CAST(txt_value AS UNSIGNED) INTO v_due FROM m_setting
     WHERE vch_key = 'DUE_DAY' AND txt_value REGEXP '^[0-9]{1,2}$';
    SET v_start = COALESCE(p_start_date, v_pref, CURDATE());

    
    INSERT INTO t_tenancy (int_unit_id, int_user_id, int_application_id, dt_start_date, dt_end_date,
                           dec_monthly_rent, dec_maintenance_charge, dec_security_deposit,
                           dec_advance_amount, int_advance_months, dt_advance_paid_on,
                           int_billing_day, int_due_day, vch_late_fee_type, dec_late_fee_value, int_status_id)
    VALUES (v_unit_id, v_user_id, p_application_id, v_start,
            DATE_SUB(DATE_ADD(v_start, INTERVAL 11 MONTH), INTERVAL 1 DAY),
            v_rent, v_maint, 0,
            v_adv_amount, v_adv_months, DATE(v_paid_at),
            v_billing, v_due, 'NONE', 0, 1);
    SET v_tenancy = LAST_INSERT_ID();

    UPDATE t_payment SET int_tenancy_id = v_tenancy WHERE int_payment_id = v_pay_id;
    UPDATE m_unit SET int_status_id = 2, tny_is_listed = 0, dt_listed_from = NULL WHERE int_unit_id = v_unit_id;
    UPDATE t_application
       SET int_status_id = 3, int_user_id = v_user_id, int_reviewed_by = p_actor_id, dtm_reviewed_at = NOW(),
           txt_owner_note = IFNULL(p_owner_note, txt_owner_note), txt_rejection_reason = NULL
     WHERE int_application_id = p_application_id;

    
    INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id, int_notification_channel_id,
                                jsn_payload, vch_ref_type, int_ref_id, int_status_id)
    SELECT NULL, a2.vch_phone, t.int_notification_template_id, t.int_notification_channel_id,
           JSON_OBJECT('application_no', a2.vch_application_no), 'APPLICATION', a2.int_application_id, 1
      FROM t_application a2
      JOIN m_notification_template t ON t.vch_code = 'APPLICATION_REJECTED' AND t.tny_is_active = 1
     WHERE a2.int_unit_id = v_unit_id AND a2.int_application_id <> p_application_id AND a2.int_status_id IN (1, 2);
    UPDATE t_application
       SET int_status_id = 4, txt_rejection_reason = 'This unit was let to another applicant',
           int_reviewed_by = p_actor_id, dtm_reviewed_at = NOW()
     WHERE int_unit_id = v_unit_id AND int_application_id <> p_application_id AND int_status_id IN (1, 2);
    SET v_rejected = ROW_COUNT();

    INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id, int_notification_channel_id,
                                jsn_payload, vch_ref_type, int_ref_id, int_status_id)
    SELECT v_user_id, v_phone, t.int_notification_template_id, t.int_notification_channel_id,
           JSON_OBJECT('application_no', v_no, 'link', NULL), 'APPLICATION', p_application_id, 1
      FROM m_notification_template t WHERE t.vch_code = 'APPLICATION_APPROVED' AND t.tny_is_active = 1;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'APPLICATION_APPROVE', 'APPLICATION', p_application_id,
            JSON_OBJECT('applicationNo', v_no, 'tenancyId', v_tenancy, 'tenantUserId', v_user_id,
                        'unitId', v_unit_id, 'rejectedOthers', v_rejected));
    COMMIT;

    SET p_tenancy_id = v_tenancy; SET p_user_id = v_user_id; SET p_rejected_others = v_rejected;
    SET p_message = IF(v_rejected = 0, 'Application approved and tenancy created',
                       CONCAT('Application approved and tenancy created. ', v_rejected, ' other application(s) for this unit were rejected'));
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_APPLICATION_DOCUMENTS_GET` (IN `p_application_id` INT)   BEGIN
    SELECT d.int_application_document_id, d.int_application_id, d.int_document_type_id,
           dt.vch_code AS vch_document_type_code, dt.vch_name AS vch_document_type_name,
           d.vch_file_path, d.vch_original_name, d.tny_is_verified, d.dtm_created_at
      FROM t_application_document d
      JOIN m_document_type dt ON dt.int_document_type_id = d.int_document_type_id
     WHERE d.int_application_id = p_application_id
     ORDER BY d.int_application_document_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_APPLICATION_DOCUMENT_GET_BY_ID` (IN `p_document_id` INT)   BEGIN
    SELECT d.int_application_document_id, d.int_application_id, d.int_document_type_id,
           dt.vch_code AS vch_document_type_code, dt.vch_name AS vch_document_type_name,
           d.vch_file_path, d.vch_original_name, d.tny_is_verified, d.dtm_created_at
      FROM t_application_document d
      JOIN m_document_type dt ON dt.int_document_type_id = d.int_document_type_id
     WHERE d.int_application_document_id = p_document_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_APPLICATION_GET_ALL` (IN `p_page` INT, IN `p_size` INT, IN `p_search` VARCHAR(100), IN `p_status_id` INT, IN `p_unit_id` INT, IN `p_advance_status` VARCHAR(20), IN `p_from_date` DATE, IN `p_to_date` DATE, OUT `p_total_rows` INT)   BEGIN
    DECLARE v_offset INT;
    DECLARE v_like   VARCHAR(110);

    IF p_page IS NULL OR p_page < 1 THEN SET p_page = 1; END IF;
    IF p_size IS NULL OR p_size < 1 THEN SET p_size = 20; END IF;
    IF p_size > 100 THEN SET p_size = 100; END IF;
    SET v_offset = (p_page - 1) * p_size;
    SET v_like = IF(p_search IS NULL OR TRIM(p_search) = '', NULL, CONCAT('%', TRIM(p_search), '%'));
    SET p_advance_status = NULLIF(UPPER(TRIM(p_advance_status)), '');

    SELECT SQL_CALC_FOUND_ROWS x.*
      FROM (
        SELECT a.int_application_id, a.vch_application_no, a.int_unit_id,
               u.vch_code AS vch_unit_code, u.vch_name AS vch_unit_name,
               a.vch_applicant_name, a.vch_phone, a.vch_email, a.vch_occupation, a.vch_employer,
               a.int_family_members, a.tny_has_pets, a.dt_preferred_move_in, a.int_expected_stay_months,
               a.txt_message, a.int_advance_months, a.dec_advance_amount, a.dec_monthly_rent, a.dec_maintenance_charge,
               a.int_status_id, s.vch_code AS vch_status_code, s.vch_name AS vch_status_name,
               a.dtm_visit_at, a.txt_owner_note, a.txt_rejection_reason,
               a.int_user_id, a.int_reviewed_by, rv.vch_name AS vch_reviewed_by_name, a.dtm_reviewed_at,
               CASE WHEN IFNULL(pay.refunded_cnt, 0) > 0 THEN 'REFUNDED'
                    WHEN IFNULL(pay.paid_cnt, 0) > 0 AND a.int_status_id IN (4, 5) THEN 'REFUND_DUE'
                    WHEN IFNULL(pay.paid_cnt, 0) > 0 THEN 'PAID'
                    ELSE 'NOT_PAID' END AS vch_advance_status,
               (SELECT COUNT(*) FROM t_application_occupant o WHERE o.int_application_id = a.int_application_id) AS int_occupant_count,
               (SELECT d.int_application_document_id FROM t_application_document d
                 WHERE d.int_application_id = a.int_application_id AND d.int_document_type_id = 1
                 ORDER BY d.int_application_document_id LIMIT 1) AS int_photo_document_id,
               (SELECT t.int_tenancy_id FROM t_tenancy t WHERE t.int_application_id = a.int_application_id LIMIT 1) AS int_tenancy_id,
               a.dtm_created_at, a.dtm_updated_at
          FROM t_application a
          JOIN m_unit u ON u.int_unit_id = a.int_unit_id
          JOIN m_application_status s ON s.int_application_status_id = a.int_status_id
          LEFT JOIN t_user rv ON rv.int_user_id = a.int_reviewed_by
          LEFT JOIN (SELECT int_application_id,
                            SUM(int_status_id = 2) AS paid_cnt, SUM(int_status_id = 4) AS refunded_cnt
                       FROM t_payment
                      WHERE int_payment_purpose_id = 2 AND int_application_id IS NOT NULL
                      GROUP BY int_application_id) pay ON pay.int_application_id = a.int_application_id
      ) x
     WHERE (p_status_id IS NULL OR x.int_status_id = p_status_id)
       AND (p_unit_id   IS NULL OR x.int_unit_id   = p_unit_id)
       AND (p_advance_status IS NULL OR x.vch_advance_status = p_advance_status)
       AND (p_from_date IS NULL OR x.dtm_created_at >= p_from_date)
       AND (p_to_date   IS NULL OR x.dtm_created_at <  DATE_ADD(p_to_date, INTERVAL 1 DAY))
       AND (v_like IS NULL OR x.vch_applicant_name LIKE v_like OR x.vch_phone LIKE v_like
            OR x.vch_application_no LIKE v_like OR x.vch_unit_code LIKE v_like OR x.vch_unit_name LIKE v_like)
     ORDER BY x.int_application_id DESC
     LIMIT v_offset, p_size;

    SELECT FOUND_ROWS() INTO p_total_rows;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_APPLICATION_GET_BY_ID` (IN `p_application_id` INT)   BEGIN
    SELECT a.int_application_id, a.vch_application_no, a.int_unit_id,
           u.vch_code AS vch_unit_code, u.vch_name AS vch_unit_name,
           a.vch_applicant_name, a.vch_phone, a.vch_email, a.vch_occupation, a.vch_employer,
           a.int_family_members, a.tny_has_pets, a.dt_preferred_move_in, a.int_expected_stay_months,
           a.txt_message, a.int_advance_months, a.dec_advance_amount, a.dec_monthly_rent, a.dec_maintenance_charge,
           a.int_status_id, s.vch_code AS vch_status_code, s.vch_name AS vch_status_name,
           a.dtm_visit_at, a.txt_owner_note, a.txt_rejection_reason,
           a.int_user_id, a.int_reviewed_by, rv.vch_name AS vch_reviewed_by_name, a.dtm_reviewed_at,
           CASE WHEN IFNULL(pay.refunded_cnt, 0) > 0 THEN 'REFUNDED'
                WHEN IFNULL(pay.paid_cnt, 0) > 0 AND a.int_status_id IN (4, 5) THEN 'REFUND_DUE'
                WHEN IFNULL(pay.paid_cnt, 0) > 0 THEN 'PAID'
                ELSE 'NOT_PAID' END AS vch_advance_status,
           (SELECT COUNT(*) FROM t_application_occupant o WHERE o.int_application_id = a.int_application_id) AS int_occupant_count,
           (SELECT d.int_application_document_id FROM t_application_document d
             WHERE d.int_application_id = a.int_application_id AND d.int_document_type_id = 1
             ORDER BY d.int_application_document_id LIMIT 1) AS int_photo_document_id,
           (SELECT t.int_tenancy_id FROM t_tenancy t WHERE t.int_application_id = a.int_application_id LIMIT 1) AS int_tenancy_id,
           a.dtm_created_at, a.dtm_updated_at
      FROM t_application a
      JOIN m_unit u ON u.int_unit_id = a.int_unit_id
      JOIN m_application_status s ON s.int_application_status_id = a.int_status_id
      LEFT JOIN t_user rv ON rv.int_user_id = a.int_reviewed_by
      LEFT JOIN (SELECT int_application_id,
                        SUM(int_status_id = 2) AS paid_cnt, SUM(int_status_id = 4) AS refunded_cnt
                   FROM t_payment
                  WHERE int_payment_purpose_id = 2 AND int_application_id IS NOT NULL
                  GROUP BY int_application_id) pay ON pay.int_application_id = a.int_application_id
     WHERE a.int_application_id = p_application_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_APPLICATION_OCCUPANTS_GET` (IN `p_application_id` INT)   BEGIN
    SELECT int_application_occupant_id, int_application_id, vch_name, vch_relation, int_age
      FROM t_application_occupant
     WHERE int_application_id = p_application_id
     ORDER BY int_application_occupant_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_APPLICATION_PUBLIC_STATUS` (IN `p_application_no` VARCHAR(30), IN `p_phone` VARCHAR(20))   BEGIN
    SELECT a.int_application_id, a.vch_application_no, a.vch_applicant_name,
           a.int_unit_id, u.vch_code AS vch_unit_code, u.vch_name AS vch_unit_name,
           a.int_status_id, s.vch_code AS vch_status_code, s.vch_name AS vch_status_name,
           a.int_advance_months, a.dec_advance_amount,
           CASE WHEN IFNULL(pay.refunded_cnt, 0) > 0 THEN 'REFUNDED'
                WHEN IFNULL(pay.paid_cnt, 0) > 0 AND a.int_status_id IN (4, 5) THEN 'REFUND_DUE'
                WHEN IFNULL(pay.paid_cnt, 0) > 0 THEN 'PAID'
                ELSE 'NOT_PAID' END AS vch_advance_status,
           a.dtm_visit_at, a.txt_rejection_reason, a.dtm_created_at
      FROM t_application a
      JOIN m_unit u ON u.int_unit_id = a.int_unit_id
      JOIN m_application_status s ON s.int_application_status_id = a.int_status_id
      LEFT JOIN (SELECT int_application_id,
                        SUM(int_status_id = 2) AS paid_cnt, SUM(int_status_id = 4) AS refunded_cnt
                   FROM t_payment
                  WHERE int_payment_purpose_id = 2 AND int_application_id IS NOT NULL
                  GROUP BY int_application_id) pay ON pay.int_application_id = a.int_application_id
     WHERE a.vch_application_no = TRIM(p_application_no) AND a.vch_phone = TRIM(p_phone);
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_APPLICATION_RECORD_REFUND` (IN `p_application_id` INT, IN `p_method_id` INT, IN `p_reference_no` VARCHAR(100), IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_new_id` INT)   proc: BEGIN
    DECLARE v_errno   INT DEFAULT 0;
    DECLARE v_status  INT DEFAULT NULL;
    DECLARE v_no      VARCHAR(30) DEFAULT NULL;
    DECLARE v_pay_id  INT DEFAULT NULL;
    DECLARE v_amount  DECIMAL(10,2) DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_new_id = NULL;
    SET p_reference_no = NULLIF(TRIM(p_reference_no), '');

    IF p_application_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Application id is required'; LEAVE proc;
    END IF;
    IF p_method_id IS NULL OR p_method_id NOT IN (1, 4, 5, 7) THEN
        SET p_status_code = 1; SET p_message = 'Refund method must be UPI, Cash, Bank transfer or Other'; LEAVE proc;
    END IF;
    IF p_reference_no IS NOT NULL AND CHAR_LENGTH(p_reference_no) > 100 THEN
        SET p_status_code = 1; SET p_message = 'Reference number is too long (max 100)'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;

    START TRANSACTION;
    SELECT int_status_id, vch_application_no INTO v_status, v_no
      FROM t_application WHERE int_application_id = p_application_id FOR UPDATE;
    IF v_status IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Application not found'; LEAVE proc;
    END IF;
    IF v_status NOT IN (4, 5) THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'Only a rejected or withdrawn application can be refunded'; LEAVE proc;
    END IF;

    SELECT int_payment_id, dec_amount INTO v_pay_id, v_amount
      FROM t_payment
     WHERE int_application_id = p_application_id AND int_payment_purpose_id = 2 AND int_status_id = 2
     ORDER BY int_payment_id LIMIT 1 FOR UPDATE;
    IF v_pay_id IS NULL THEN
        ROLLBACK;
        SET p_status_code = 3;
        SET p_message = IF(EXISTS (SELECT 1 FROM t_payment WHERE int_application_id = p_application_id
                                    AND int_payment_purpose_id = 2 AND int_status_id = 4),
                           'The advance has already been refunded', 'No advance was received for this application');
        LEAVE proc;
    END IF;

    UPDATE t_payment SET int_status_id = 4 WHERE int_payment_id = v_pay_id;
    INSERT INTO t_payment (int_application_id, int_payment_purpose_id, int_payment_method_id, dec_amount, dtm_paid_at,
                           vch_reference_no, int_status_id, int_recorded_by)
    VALUES (p_application_id, 3, p_method_id, v_amount, NOW(), p_reference_no, 2, p_actor_id);
    SET p_new_id = LAST_INSERT_ID();

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'ADVANCE_REFUNDED', 'APPLICATION', p_application_id,
            JSON_OBJECT('applicationNo', v_no, 'amount', v_amount, 'methodId', p_method_id, 'refundPaymentId', p_new_id));
    COMMIT;
    SET p_message = 'Refund recorded';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_APPLICATION_REJECT` (IN `p_application_id` INT, IN `p_reason` TEXT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno  INT DEFAULT 0;
    DECLARE v_status INT DEFAULT NULL;
    DECLARE v_no     VARCHAR(30) DEFAULT NULL;
    DECLARE v_phone  VARCHAR(20) DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    SET p_reason = TRIM(IFNULL(p_reason, ''));

    IF p_application_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Application id is required'; LEAVE proc;
    END IF;
    IF p_reason = '' OR CHAR_LENGTH(p_reason) > 1000 THEN
        SET p_status_code = 1; SET p_message = 'A reason is required (max 1000 characters)'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The rejecting user is required'; LEAVE proc;
    END IF;

    START TRANSACTION;
    SELECT int_status_id, vch_application_no, vch_phone INTO v_status, v_no, v_phone
      FROM t_application WHERE int_application_id = p_application_id FOR UPDATE;
    IF v_status IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Application not found'; LEAVE proc;
    END IF;
    IF v_status NOT IN (1, 2) THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'Only an open application can be rejected'; LEAVE proc;
    END IF;

    UPDATE t_application
       SET int_status_id = 4, txt_rejection_reason = p_reason,
           int_reviewed_by = p_actor_id, dtm_reviewed_at = NOW()
     WHERE int_application_id = p_application_id;

    INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id, int_notification_channel_id,
                                jsn_payload, vch_ref_type, int_ref_id, int_status_id)
    SELECT NULL, v_phone, t.int_notification_template_id, t.int_notification_channel_id,
           JSON_OBJECT('application_no', v_no), 'APPLICATION', p_application_id, 1
      FROM m_notification_template t WHERE t.vch_code = 'APPLICATION_REJECTED' AND t.tny_is_active = 1;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'APPLICATION_REJECT', 'APPLICATION', p_application_id,
            JSON_OBJECT('applicationNo', v_no, 'reason', p_reason));
    COMMIT;
    SET p_message = 'Application rejected. Refund the advance by hand and record it';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_APPLICATION_SCHEDULE_VISIT` (IN `p_application_id` INT, IN `p_visit_at` DATETIME, IN `p_owner_note` TEXT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno  INT DEFAULT 0;
    DECLARE v_status INT DEFAULT NULL;
    DECLARE v_no     VARCHAR(30) DEFAULT NULL;
    DECLARE v_phone  VARCHAR(20) DEFAULT NULL;
    DECLARE v_unit_name VARCHAR(100) DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    SET p_owner_note = NULLIF(TRIM(p_owner_note), '');

    IF p_application_id IS NULL OR p_visit_at IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Application and visit date-time are required'; LEAVE proc;
    END IF;
    IF p_visit_at < NOW() OR p_visit_at > DATE_ADD(NOW(), INTERVAL 60 DAY) THEN
        SET p_status_code = 1; SET p_message = 'The visit must be in the future, within the next 60 days'; LEAVE proc;
    END IF;
    IF p_owner_note IS NOT NULL AND CHAR_LENGTH(p_owner_note) > 2000 THEN
        SET p_status_code = 1; SET p_message = 'Note is too long (max 2000 characters)'; LEAVE proc;
    END IF;

    START TRANSACTION;
    SELECT a.int_status_id, a.vch_application_no, a.vch_phone, u.vch_name
      INTO v_status, v_no, v_phone, v_unit_name
      FROM t_application a JOIN m_unit u ON u.int_unit_id = a.int_unit_id
     WHERE a.int_application_id = p_application_id FOR UPDATE;
    IF v_status IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Application not found'; LEAVE proc;
    END IF;
    IF v_status NOT IN (1, 2) THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'Only an open application can get a visit'; LEAVE proc;
    END IF;

    UPDATE t_application
       SET int_status_id = 2, dtm_visit_at = p_visit_at,
           txt_owner_note = IFNULL(p_owner_note, txt_owner_note),
           int_reviewed_by = p_actor_id
     WHERE int_application_id = p_application_id;

    INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id, int_notification_channel_id,
                                jsn_payload, vch_ref_type, int_ref_id, int_status_id)
    SELECT NULL, v_phone, t.int_notification_template_id, t.int_notification_channel_id,
           JSON_OBJECT('unit', v_unit_name, 'when', DATE_FORMAT(p_visit_at, '%d %b %Y, %l:%i %p')),
           'APPLICATION', p_application_id, 1
      FROM m_notification_template t WHERE t.vch_code = 'VISIT_SCHEDULED' AND t.tny_is_active = 1;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'APPLICATION_VISIT', 'APPLICATION', p_application_id,
            JSON_OBJECT('applicationNo', v_no, 'visitAt', DATE_FORMAT(p_visit_at, '%Y-%m-%d %H:%i')));
    COMMIT;
    SET p_message = 'Visit scheduled';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_APPLICATION_SUBMIT` (IN `p_unit_id` INT, IN `p_applicant_name` VARCHAR(150), IN `p_phone` VARCHAR(20), IN `p_email` VARCHAR(150), IN `p_occupation` VARCHAR(150), IN `p_employer` VARCHAR(150), IN `p_family_members` INT, IN `p_has_pets` TINYINT, IN `p_preferred_move_in` DATE, IN `p_expected_stay_months` INT, IN `p_applicant_message` TEXT, IN `p_occupants` LONGTEXT, IN `p_photo_path` VARCHAR(500), IN `p_photo_original_name` VARCHAR(255), OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_new_id` INT, OUT `p_application_no` VARCHAR(30), OUT `p_advance_months` INT, OUT `p_advance_amount` DECIMAL(10,2))   proc: BEGIN
    DECLARE v_errno      INT DEFAULT 0;
    DECLARE v_unit_name  VARCHAR(100) DEFAULT NULL;
    DECLARE v_unit_status INT DEFAULT NULL;
    DECLARE v_unit_active TINYINT DEFAULT NULL;
    DECLARE v_listed     TINYINT DEFAULT NULL;
    DECLARE v_rent       DECIMAL(10,2) DEFAULT NULL;
    DECLARE v_maint      DECIMAL(10,2) DEFAULT NULL;
    DECLARE v_months     INT DEFAULT NULL;
    DECLARE v_owner_id   INT DEFAULT NULL;
    DECLARE v_owner_phone VARCHAR(20) DEFAULT NULL;
    DECLARE v_n          INT DEFAULT 0;
    DECLARE v_i          INT DEFAULT 0;
    DECLARE v_occ_name   VARCHAR(500);
    DECLARE v_occ_rel    VARCHAR(500);
    DECLARE v_occ_age    VARCHAR(50);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    SET p_new_id = NULL; SET p_application_no = NULL; SET p_advance_months = NULL; SET p_advance_amount = NULL;

    SET p_applicant_name  = TRIM(IFNULL(p_applicant_name, ''));
    SET p_phone           = TRIM(IFNULL(p_phone, ''));
    SET p_email           = NULLIF(TRIM(p_email), '');
    SET p_occupation      = NULLIF(TRIM(p_occupation), '');
    SET p_employer        = NULLIF(TRIM(p_employer), '');
    SET p_applicant_message = NULLIF(TRIM(p_applicant_message), '');
    SET p_occupants       = NULLIF(TRIM(p_occupants), '');
    SET p_photo_path      = TRIM(IFNULL(p_photo_path, ''));
    SET p_family_members  = IFNULL(p_family_members, 1);
    SET p_has_pets        = IFNULL(p_has_pets, 0);

    
    IF p_unit_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Unit is required'; LEAVE proc;
    END IF;
    IF p_applicant_name = '' OR CHAR_LENGTH(p_applicant_name) > 150 THEN
        SET p_status_code = 1; SET p_message = 'Name is required (max 150 characters)'; LEAVE proc;
    END IF;
    IF p_phone NOT REGEXP '^[0-9]{10,15}$' THEN
        SET p_status_code = 1; SET p_message = 'Phone must be 10 to 15 digits'; LEAVE proc;
    END IF;
    IF p_email IS NOT NULL AND (CHAR_LENGTH(p_email) > 150 OR p_email NOT REGEXP '^[^@ ]+@[^@ ]+[.][^@ ]+$') THEN
        SET p_status_code = 1; SET p_message = 'Email is not valid'; LEAVE proc;
    END IF;
    IF (p_occupation IS NOT NULL AND CHAR_LENGTH(p_occupation) > 150)
       OR (p_employer IS NOT NULL AND CHAR_LENGTH(p_employer) > 150) THEN
        SET p_status_code = 1; SET p_message = 'Occupation and employer can be at most 150 characters'; LEAVE proc;
    END IF;
    IF p_family_members < 1 OR p_family_members > 20 THEN
        SET p_status_code = 1; SET p_message = 'Family members must be between 1 and 20'; LEAVE proc;
    END IF;
    IF p_has_pets NOT IN (0, 1) THEN
        SET p_status_code = 1; SET p_message = 'Pets flag must be 0 or 1'; LEAVE proc;
    END IF;
    IF p_preferred_move_in IS NULL OR p_preferred_move_in < CURDATE()
       OR p_preferred_move_in > DATE_ADD(CURDATE(), INTERVAL 180 DAY) THEN
        SET p_status_code = 1; SET p_message = 'Preferred move-in date must be within the next 180 days'; LEAVE proc;
    END IF;
    IF p_expected_stay_months IS NOT NULL AND (p_expected_stay_months < 1 OR p_expected_stay_months > 120) THEN
        SET p_status_code = 1; SET p_message = 'Expected stay must be between 1 and 120 months'; LEAVE proc;
    END IF;
    IF p_applicant_message IS NOT NULL AND CHAR_LENGTH(p_applicant_message) > 2000 THEN
        SET p_status_code = 1; SET p_message = 'Message is too long (max 2000 characters)'; LEAVE proc;
    END IF;
    IF p_photo_path = '' OR CHAR_LENGTH(p_photo_path) > 500 THEN
        SET p_status_code = 1; SET p_message = 'A passport-size photo is required'; LEAVE proc;
    END IF;

    
    IF p_occupants IS NOT NULL THEN
        IF JSON_VALID(p_occupants) = 0 OR LEFT(p_occupants, 1) <> '[' THEN
            SET p_status_code = 1; SET p_message = 'Occupants must be a JSON list'; LEAVE proc;
        END IF;
        SET v_n = JSON_LENGTH(p_occupants);
        IF v_n > 10 THEN
            SET p_status_code = 1; SET p_message = 'At most 10 occupants can be listed'; LEAVE proc;
        END IF;
        SET v_i = 0;
        WHILE v_i < v_n DO
            SET v_occ_name = JSON_UNQUOTE(JSON_EXTRACT(p_occupants, CONCAT('$[', v_i, '].name')));
            SET v_occ_rel  = JSON_UNQUOTE(JSON_EXTRACT(p_occupants, CONCAT('$[', v_i, '].relation')));
            SET v_occ_age  = JSON_UNQUOTE(JSON_EXTRACT(p_occupants, CONCAT('$[', v_i, '].age')));
            IF v_occ_name IS NULL OR v_occ_name = 'null' OR TRIM(v_occ_name) = '' OR CHAR_LENGTH(TRIM(v_occ_name)) > 150 THEN
                SET p_status_code = 1; SET p_message = CONCAT('Occupant ', v_i + 1, ': name is required (max 150 characters)'); LEAVE proc;
            END IF;
            IF v_occ_rel IS NOT NULL AND v_occ_rel <> 'null' AND CHAR_LENGTH(TRIM(v_occ_rel)) > 50 THEN
                SET p_status_code = 1; SET p_message = CONCAT('Occupant ', v_i + 1, ': relation is too long (max 50)'); LEAVE proc;
            END IF;
            IF v_occ_age IS NOT NULL AND v_occ_age <> 'null'
               AND (v_occ_age NOT REGEXP '^[0-9]{1,3}$' OR CAST(v_occ_age AS UNSIGNED) > 120) THEN
                SET p_status_code = 1; SET p_message = CONCAT('Occupant ', v_i + 1, ': age must be between 0 and 120'); LEAVE proc;
            END IF;
            SET v_i = v_i + 1;
        END WHILE;
    END IF;

    
    SELECT vch_name, int_status_id, tny_is_active, tny_is_listed, dec_monthly_rent, dec_maintenance_charge, int_advance_months
      INTO v_unit_name, v_unit_status, v_unit_active, v_listed, v_rent, v_maint, v_months
      FROM m_unit WHERE int_unit_id = p_unit_id;
    IF v_unit_name IS NULL THEN
        SET p_status_code = 2; SET p_message = 'Unit not found'; LEAVE proc;
    END IF;
    IF v_unit_active = 0 OR v_listed = 0 OR v_unit_status <> 1
       OR EXISTS (SELECT 1 FROM t_tenancy WHERE int_live_unit_id = p_unit_id) THEN
        SET p_status_code = 3; SET p_message = 'This unit is not available for applications'; LEAVE proc;
    END IF;
    IF v_months IS NULL OR v_months < 1 OR v_rent IS NULL OR v_rent <= 0 THEN
        SET p_status_code = 3; SET p_message = 'This unit is not set up for rent yet'; LEAVE proc;
    END IF;

    
    IF EXISTS (SELECT 1 FROM t_user u JOIN m_role r ON r.int_role_id = u.int_role_id
                WHERE u.vch_phone = p_phone AND r.vch_code IN ('OWNER', 'ADMIN')) THEN
        SET p_status_code = 1; SET p_message = 'This phone number cannot be used for an application'; LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM t_application WHERE int_unit_id = p_unit_id AND vch_phone = p_phone
                  AND int_status_id IN (1, 2)) THEN
        SET p_status_code = 1; SET p_message = 'You already have an open application for this unit'; LEAVE proc;
    END IF;
    IF (SELECT COUNT(*) FROM t_application WHERE vch_phone = p_phone AND int_status_id IN (1, 2)) >= 3 THEN
        SET p_status_code = 3; SET p_message = 'You already have 3 open applications. Wait for a decision first'; LEAVE proc;
    END IF;
    IF (SELECT COUNT(*) FROM t_application WHERE vch_phone = p_phone
           AND dtm_created_at > DATE_SUB(NOW(), INTERVAL 24 HOUR)) >= 5 THEN
        SET p_status_code = 3; SET p_message = 'Too many applications from this phone number today. Try again tomorrow'; LEAVE proc;
    END IF;

    
    SELECT u.int_user_id, u.vch_phone INTO v_owner_id, v_owner_phone
      FROM t_user u JOIN m_role r ON r.int_role_id = u.int_role_id
     WHERE r.vch_code = 'OWNER' AND u.tny_is_active = 1 AND u.tny_whatsapp_opt_in = 1
     ORDER BY u.int_user_id LIMIT 1;

    START TRANSACTION;
    INSERT INTO t_application (vch_application_no, int_unit_id, vch_applicant_name, vch_phone, vch_email,
                              vch_occupation, vch_employer, int_family_members, tny_has_pets,
                              dt_preferred_move_in, int_expected_stay_months, txt_message,
                              dec_advance_amount, int_advance_months, dec_monthly_rent, dec_maintenance_charge,
                              int_status_id)
    VALUES (CONCAT('TMP-', UUID_SHORT()), p_unit_id, p_applicant_name, p_phone, p_email,
            p_occupation, p_employer, p_family_members, p_has_pets,
            p_preferred_move_in, p_expected_stay_months, p_applicant_message,
            ROUND(v_rent * v_months, 2), v_months, v_rent, IFNULL(v_maint, 0),
            1);
    SET p_new_id = LAST_INSERT_ID();
    SET p_application_no = CONCAT('APP-', DATE_FORMAT(NOW(), '%y%m'), '-', LPAD(p_new_id, 4, '0'));
    UPDATE t_application SET vch_application_no = p_application_no WHERE int_application_id = p_new_id;
    SET p_advance_months = v_months;
    SET p_advance_amount = ROUND(v_rent * v_months, 2);

    IF p_occupants IS NOT NULL THEN
        SET v_i = 0;
        WHILE v_i < v_n DO
            SET v_occ_name = JSON_UNQUOTE(JSON_EXTRACT(p_occupants, CONCAT('$[', v_i, '].name')));
            SET v_occ_rel  = JSON_UNQUOTE(JSON_EXTRACT(p_occupants, CONCAT('$[', v_i, '].relation')));
            SET v_occ_age  = JSON_UNQUOTE(JSON_EXTRACT(p_occupants, CONCAT('$[', v_i, '].age')));
            INSERT INTO t_application_occupant (int_application_id, vch_name, vch_relation, int_age)
            VALUES (p_new_id, TRIM(v_occ_name),
                    IF(v_occ_rel IS NULL OR v_occ_rel = 'null' OR TRIM(v_occ_rel) = '', NULL, TRIM(v_occ_rel)),
                    IF(v_occ_age IS NULL OR v_occ_age = 'null', NULL, CAST(v_occ_age AS UNSIGNED)));
            SET v_i = v_i + 1;
        END WHILE;
    END IF;

    INSERT INTO t_application_document (int_application_id, int_document_type_id, vch_file_path, vch_original_name)
    VALUES (p_new_id, 1, p_photo_path, LEFT(p_photo_original_name, 255));

    INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id, int_notification_channel_id,
                                jsn_payload, vch_ref_type, int_ref_id, int_status_id)
    SELECT NULL, p_phone, t.int_notification_template_id, t.int_notification_channel_id,
           JSON_OBJECT('application_no', p_application_no, 'unit', v_unit_name), 'APPLICATION', p_new_id, 1
      FROM m_notification_template t WHERE t.vch_code = 'APPLICATION_RECEIVED' AND t.tny_is_active = 1;

    IF v_owner_id IS NOT NULL THEN
        INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id, int_notification_channel_id,
                                    jsn_payload, vch_ref_type, int_ref_id, int_status_id)
        SELECT v_owner_id, v_owner_phone, t.int_notification_template_id, t.int_notification_channel_id,
               JSON_OBJECT('application_no', p_application_no, 'name', p_applicant_name, 'unit', v_unit_name),
               'APPLICATION', p_new_id, 1
          FROM m_notification_template t WHERE t.vch_code = 'APPLICATION_NEW_OWNER' AND t.tny_is_active = 1;
    END IF;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (NULL, 'APPLICATION_SUBMIT', 'APPLICATION', p_new_id,
            JSON_OBJECT('applicationNo', p_application_no, 'unitId', p_unit_id, 'advanceMonths', v_months,
                        'advanceAmount', p_advance_amount));
    COMMIT;
    SET p_message = 'Application submitted';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_APPLICATION_SUMMARY` ()   BEGIN
    SELECT COUNT(*) AS int_total,
           IFNULL(SUM(a.int_status_id = 1), 0) AS int_pending,
           IFNULL(SUM(a.int_status_id = 2), 0) AS int_visit_scheduled,
           IFNULL(SUM(a.int_status_id = 3), 0) AS int_approved,
           IFNULL(SUM(a.int_status_id = 4), 0) AS int_rejected,
           IFNULL(SUM(a.int_status_id = 5), 0) AS int_withdrawn,
           IFNULL(SUM(a.int_status_id IN (1, 2) AND IFNULL(p.paid_cnt, 0) > 0), 0) AS int_open_advance_paid,
           IFNULL(SUM(a.int_status_id IN (1, 2) AND IFNULL(p.paid_cnt, 0) = 0), 0) AS int_open_advance_unpaid,
           IFNULL(SUM(a.int_status_id IN (4, 5) AND IFNULL(p.paid_cnt, 0) > 0 AND IFNULL(p.refunded_cnt, 0) = 0), 0) AS int_refunds_due
      FROM t_application a
      LEFT JOIN (SELECT int_application_id, SUM(int_status_id = 2) AS paid_cnt, SUM(int_status_id = 4) AS refunded_cnt
                   FROM t_payment
                  WHERE int_payment_purpose_id = 2 AND int_application_id IS NOT NULL
                  GROUP BY int_application_id) p ON p.int_application_id = a.int_application_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_APPLICATION_WITHDRAW` (IN `p_application_id` INT, IN `p_note` TEXT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno  INT DEFAULT 0;
    DECLARE v_status INT DEFAULT NULL;
    DECLARE v_no     VARCHAR(30) DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    SET p_note = NULLIF(TRIM(p_note), '');

    IF p_application_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Application id is required'; LEAVE proc;
    END IF;
    IF p_note IS NOT NULL AND CHAR_LENGTH(p_note) > 1000 THEN
        SET p_status_code = 1; SET p_message = 'Note is too long (max 1000 characters)'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;

    START TRANSACTION;
    SELECT int_status_id, vch_application_no INTO v_status, v_no
      FROM t_application WHERE int_application_id = p_application_id FOR UPDATE;
    IF v_status IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Application not found'; LEAVE proc;
    END IF;
    IF v_status NOT IN (1, 2) THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'Only an open application can be withdrawn'; LEAVE proc;
    END IF;

    UPDATE t_application
       SET int_status_id = 5, txt_rejection_reason = p_note,
           int_reviewed_by = p_actor_id, dtm_reviewed_at = NOW()
     WHERE int_application_id = p_application_id;
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'APPLICATION_WITHDRAW', 'APPLICATION', p_application_id,
            JSON_OBJECT('applicationNo', v_no, 'note', p_note));
    COMMIT;
    SET p_message = 'Application marked as withdrawn. Refund the advance by hand and record it';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_AUTH_CREATE_OWNER` (IN `p_name` VARCHAR(150), IN `p_username` VARCHAR(50), IN `p_phone` VARCHAR(20), IN `p_email` VARCHAR(150), IN `p_password_hash` VARCHAR(255), OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_new_id` INT)   proc: BEGIN
    DECLARE v_errno      INT DEFAULT 0;
    DECLARE v_role_id    INT;
    DECLARE v_user_count INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_new_id = NULL;

    SET p_name     = TRIM(p_name);
    SET p_username = NULLIF(TRIM(p_username), '');
    SET p_phone    = TRIM(p_phone);
    SET p_email    = NULLIF(TRIM(p_email), '');

    IF p_name IS NULL OR p_name = '' THEN
        SET p_status_code = 1; SET p_message = 'Name is required'; LEAVE proc;
    END IF;
    IF p_username IS NOT NULL AND p_username NOT REGEXP '^[A-Za-z][A-Za-z0-9._-]{2,49}$' THEN
        SET p_status_code = 1; SET p_message = 'Username must start with a letter and be 3 to 50 characters (letters, digits, . _ -)'; LEAVE proc;
    END IF;
    IF p_phone IS NULL OR p_phone NOT REGEXP '^[0-9]{10,15}$' THEN
        SET p_status_code = 1; SET p_message = 'Phone must be 10 to 15 digits'; LEAVE proc;
    END IF;
    IF p_email IS NOT NULL AND p_email NOT REGEXP '^[^@ ]+@[^@ ]+[.][^@ ]+$' THEN
        SET p_status_code = 1; SET p_message = 'Email is not valid'; LEAVE proc;
    END IF;
    IF p_password_hash IS NULL OR TRIM(p_password_hash) = '' THEN
        SET p_status_code = 1; SET p_message = 'Password hash is required'; LEAVE proc;
    END IF;

    SELECT int_role_id INTO v_role_id FROM m_role WHERE vch_code = 'OWNER' AND tny_is_active = 1;
    IF v_role_id IS NULL THEN
        SET p_status_code = 3; SET p_message = 'OWNER role is missing in m_role'; LEAVE proc;
    END IF;

    START TRANSACTION;
    
    SELECT COUNT(*) INTO v_user_count FROM t_user FOR UPDATE;
    IF v_user_count > 0 THEN
        ROLLBACK;
        SET p_status_code = 3; SET p_message = 'Users already exist; owner bootstrap is disabled';
        LEAVE proc;
    END IF;

    INSERT INTO t_user (vch_name, vch_username, vch_phone, vch_email, vch_password_hash, int_role_id)
    VALUES (p_name, p_username, p_phone, p_email, p_password_hash, v_role_id);
    SET p_new_id = LAST_INSERT_ID();

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id)
    VALUES (p_new_id, 'OWNER_BOOTSTRAP', 'USER', p_new_id);
    COMMIT;
    SET p_message = 'Owner created';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_AUTH_GET_CREDENTIALS` (IN `p_login` VARCHAR(50))   BEGIN
    SELECT u.int_user_id, u.vch_name, u.vch_username, u.vch_phone, u.vch_email, u.vch_password_hash,
           u.int_role_id, r.vch_code AS vch_role_code,
           u.tny_whatsapp_opt_in, u.tny_is_active, u.dtm_last_login_at
      FROM t_user u
      JOIN m_role r ON r.int_role_id = u.int_role_id
     WHERE u.vch_phone = TRIM(p_login) OR u.vch_username = TRIM(p_login);
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_BILL_CANCEL` (IN `p_bill_id` INT, IN `p_reason` VARCHAR(500), IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno  INT DEFAULT 0;
    DECLARE v_status INT DEFAULT NULL;
    DECLARE v_paid   DECIMAL(10,2);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    SET p_reason = TRIM(IFNULL(p_reason, ''));

    IF p_bill_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Bill id is required'; LEAVE proc;
    END IF;
    IF p_reason = '' OR CHAR_LENGTH(p_reason) > 500 THEN
        SET p_status_code = 1; SET p_message = 'A reason is required (max 500 characters)'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;

    START TRANSACTION;
    SELECT int_status_id, dec_paid_amount INTO v_status, v_paid
      FROM t_bill WHERE int_bill_id = p_bill_id FOR UPDATE;
    IF v_status IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Bill not found'; LEAVE proc;
    END IF;
    IF v_status = 7 THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'The bill is already cancelled'; LEAVE proc;
    END IF;
    IF v_status IN (4, 6) OR v_paid > 0 THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'A bill that has been paid (fully or partly) cannot be cancelled'; LEAVE proc;
    END IF;

    UPDATE t_payment SET int_status_id = 3 WHERE int_bill_id = p_bill_id AND int_status_id = 1;
    UPDATE t_bill SET int_status_id = 7, txt_notes = CONCAT(IFNULL(CONCAT(txt_notes, '\n'), ''), 'Cancelled: ', p_reason)
     WHERE int_bill_id = p_bill_id;
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'BILL_CANCEL', 'BILL', p_bill_id, JSON_OBJECT('reason', p_reason));
    COMMIT;
    SET p_message = 'Bill cancelled';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_BILL_CREATE_MANUAL` (IN `p_tenancy_id` INT, IN `p_kind` VARCHAR(10), IN `p_period_date` DATE, IN `p_due_date` DATE, IN `p_items` LONGTEXT, IN `p_notes` TEXT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_new_id` INT)   proc: BEGIN
    DECLARE v_errno   INT DEFAULT 0;
    DECLARE v_status  INT DEFAULT NULL;
    DECLARE v_start   DATE DEFAULT NULL;
    DECLARE v_user    INT DEFAULT NULL;
    DECLARE v_phone   VARCHAR(20) DEFAULT NULL;
    DECLARE v_optin   TINYINT DEFAULT 0;
    DECLARE v_n       INT DEFAULT 0;
    DECLARE v_i       INT DEFAULT 0;
    DECLARE v_type    VARCHAR(20);
    DECLARE v_desc    VARCHAR(1000);
    DECLARE v_amt     VARCHAR(30);
    DECLARE v_total   DECIMAL(12,2) DEFAULT 0;
    DECLARE v_prefix  VARCHAR(5);
    DECLARE v_no      VARCHAR(30);

    DECLARE EXIT HANDLER FOR 1062
    BEGIN
        ROLLBACK;
        SET p_status_code = 1; SET p_message = 'A bill already exists for this tenancy on that date. Choose another date';
    END;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_new_id = NULL;

    SET p_kind        = UPPER(TRIM(IFNULL(p_kind, 'BILL')));
    SET p_period_date = IFNULL(p_period_date, CURDATE());
    SET p_due_date    = IFNULL(p_due_date, DATE_ADD(p_period_date, INTERVAL 7 DAY));
    SET p_notes       = NULLIF(TRIM(p_notes), '');
    SET p_items       = NULLIF(TRIM(p_items), '');

    IF p_tenancy_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Tenancy is required'; LEAVE proc;
    END IF;
    IF p_kind NOT IN ('BILL', 'DMG') THEN
        SET p_status_code = 1; SET p_message = 'Unknown bill kind'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;
    IF DAY(p_period_date) = 1 THEN
        SET p_status_code = 1; SET p_message = 'A one-off bill cannot be dated the 1st of a month (that is the monthly bill). Use another date'; LEAVE proc;
    END IF;
    IF p_period_date < DATE_SUB(CURDATE(), INTERVAL 62 DAY) OR p_period_date > DATE_ADD(CURDATE(), INTERVAL 31 DAY) THEN
        SET p_status_code = 1; SET p_message = 'The bill date must be within the last 2 months or the next month'; LEAVE proc;
    END IF;
    IF p_due_date < p_period_date OR p_due_date > DATE_ADD(p_period_date, INTERVAL 90 DAY) THEN
        SET p_status_code = 1; SET p_message = 'The due date must be on/after the bill date and within 90 days'; LEAVE proc;
    END IF;
    IF p_notes IS NOT NULL AND CHAR_LENGTH(p_notes) > 2000 THEN
        SET p_status_code = 1; SET p_message = 'Notes are too long (max 2000 characters)'; LEAVE proc;
    END IF;
    IF p_items IS NULL OR JSON_VALID(p_items) = 0 OR LEFT(p_items, 1) <> '[' THEN
        SET p_status_code = 1; SET p_message = 'Items must be a JSON list'; LEAVE proc;
    END IF;
    SET v_n = JSON_LENGTH(p_items);
    IF v_n < 1 OR v_n > 20 THEN
        SET p_status_code = 1; SET p_message = 'A bill needs between 1 and 20 items'; LEAVE proc;
    END IF;

    SELECT t.int_status_id, t.dt_start_date, t.int_user_id, usr.vch_phone, usr.tny_whatsapp_opt_in
      INTO v_status, v_start, v_user, v_phone, v_optin
      FROM t_tenancy t JOIN t_user usr ON usr.int_user_id = t.int_user_id
     WHERE t.int_tenancy_id = p_tenancy_id;
    IF v_status IS NULL THEN
        SET p_status_code = 2; SET p_message = 'Tenancy not found'; LEAVE proc;
    END IF;
    IF p_kind = 'BILL' AND v_status NOT IN (1, 2) THEN
        SET p_status_code = 3; SET p_message = 'The tenancy has ended. Only a damage bill can be raised now'; LEAVE proc;
    END IF;

    
    SET v_i = 0;
    WHILE v_i < v_n DO
        SET v_type = JSON_UNQUOTE(JSON_EXTRACT(p_items, CONCAT('$[', v_i, '].typeId')));
        SET v_desc = JSON_UNQUOTE(JSON_EXTRACT(p_items, CONCAT('$[', v_i, '].description')));
        SET v_amt  = JSON_UNQUOTE(JSON_EXTRACT(p_items, CONCAT('$[', v_i, '].amount')));
        IF v_type IS NULL OR v_type NOT REGEXP '^[0-9]{1,2}$'
           OR NOT EXISTS (SELECT 1 FROM m_bill_item_type WHERE int_bill_item_type_id = CAST(v_type AS UNSIGNED) AND tny_is_active = 1) THEN
            SET p_status_code = 1; SET p_message = CONCAT('Item ', v_i + 1, ': unknown item type'); LEAVE proc;
        END IF;
        IF CAST(v_type AS UNSIGNED) IN (6, 7) THEN
            SET p_status_code = 1; SET p_message = CONCAT('Item ', v_i + 1, ': this item type cannot be added by hand'); LEAVE proc;
        END IF;
        IF v_desc IS NULL OR v_desc = 'null' OR TRIM(v_desc) = '' OR CHAR_LENGTH(TRIM(v_desc)) > 255 THEN
            SET p_status_code = 1; SET p_message = CONCAT('Item ', v_i + 1, ': description is required (max 255 characters)'); LEAVE proc;
        END IF;
        IF v_amt IS NULL OR v_amt NOT REGEXP '^-?[0-9]{1,8}([.][0-9]{1,2})?$' OR CAST(v_amt AS DECIMAL(12,2)) = 0 THEN
            SET p_status_code = 1; SET p_message = CONCAT('Item ', v_i + 1, ': amount must be a non-zero number with at most 2 decimals'); LEAVE proc;
        END IF;
        IF CAST(v_amt AS DECIMAL(12,2)) < 0 AND CAST(v_type AS UNSIGNED) <> 8 THEN
            SET p_status_code = 1; SET p_message = CONCAT('Item ', v_i + 1, ': only an Adjustment item can be negative'); LEAVE proc;
        END IF;
        SET v_total = v_total + CAST(v_amt AS DECIMAL(12,2));
        SET v_i = v_i + 1;
    END WHILE;
    IF v_total <= 0 OR v_total > 99999999.99 THEN
        SET p_status_code = 1; SET p_message = 'The bill total must be greater than 0'; LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM t_bill WHERE int_tenancy_id = p_tenancy_id AND dt_period_month = p_period_date) THEN
        SET p_status_code = 1; SET p_message = 'A bill already exists for this tenancy on that date. Choose another date'; LEAVE proc;
    END IF;

    SET v_prefix = IF(p_kind = 'DMG', 'DMG', 'BILL');
    START TRANSACTION;
    INSERT INTO t_bill (vch_bill_no, int_tenancy_id, dt_period_month, dt_issue_date, dt_due_date,
                        dec_subtotal, dec_late_fee, dec_total_amount, dec_paid_amount, int_status_id, txt_notes)
    VALUES (CONCAT('TMP-', UUID_SHORT()), p_tenancy_id, p_period_date, p_period_date, p_due_date,
            v_total, 0, v_total, 0, IF(p_due_date < CURDATE(), 5, 2), p_notes);
    SET p_new_id = LAST_INSERT_ID();
    SET v_no = CONCAT(v_prefix, '-', DATE_FORMAT(p_period_date, '%y%m'), '-', LPAD(p_new_id, 4, '0'));
    UPDATE t_bill SET vch_bill_no = v_no WHERE int_bill_id = p_new_id;

    SET v_i = 0;
    WHILE v_i < v_n DO
        SET v_type = JSON_UNQUOTE(JSON_EXTRACT(p_items, CONCAT('$[', v_i, '].typeId')));
        SET v_desc = JSON_UNQUOTE(JSON_EXTRACT(p_items, CONCAT('$[', v_i, '].description')));
        SET v_amt  = JSON_UNQUOTE(JSON_EXTRACT(p_items, CONCAT('$[', v_i, '].amount')));
        INSERT INTO t_bill_item (int_bill_id, int_bill_item_type_id, vch_description, dec_amount, vch_ref_type)
        VALUES (p_new_id, CAST(v_type AS UNSIGNED), TRIM(v_desc), CAST(v_amt AS DECIMAL(10,2)), 'MANUAL');
        SET v_i = v_i + 1;
    END WHILE;

    IF v_optin = 1 THEN
        INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id, int_notification_channel_id,
                                    jsn_payload, vch_ref_type, int_ref_id, int_status_id)
        SELECT v_user, v_phone, t.int_notification_template_id, t.int_notification_channel_id,
               JSON_OBJECT('bill_no', v_no, 'month', IF(p_kind = 'DMG', 'damage charges', 'charges'),
                           'amount', v_total, 'due', DATE_FORMAT(p_due_date, '%d %b %Y'), 'link', NULL),
               'BILL', p_new_id, 1
          FROM m_notification_template t WHERE t.vch_code = 'BILL_ISSUED' AND t.tny_is_active = 1;
    END IF;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'BILL_CREATE_MANUAL', 'BILL', p_new_id,
            JSON_OBJECT('billNo', v_no, 'tenancyId', p_tenancy_id, 'kind', p_kind, 'total', v_total));
    COMMIT;
    SET p_message = CONCAT('Bill ', v_no, ' created');
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_BILL_GENERATE` (IN `p_as_of` DATE, IN `p_period_month` DATE, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_created` INT, OUT `p_skipped_existing` INT, OUT `p_from_advance` INT)   proc: BEGIN
    DECLARE v_errno   INT DEFAULT 0;
    DECLARE v_asof    DATE;
    DECLARE v_period  DATE;
    DECLARE v_manual  TINYINT DEFAULT 0;
    DECLARE done      INT DEFAULT 0;

    DECLARE c_ten      INT;
    DECLARE c_user     INT;
    DECLARE c_phone    VARCHAR(20);
    DECLARE c_optin    TINYINT;
    DECLARE c_unitname VARCHAR(100);
    DECLARE c_rent     DECIMAL(10,2);
    DECLARE c_maint    DECIMAL(10,2);
    DECLARE c_bday     INT;
    DECLARE c_dday     INT;
    DECLARE c_adv      DECIMAL(10,2);
    DECLARE c_notice   DATE;
    DECLARE c_moveout  DATE;

    DECLARE v_issue    DATE;
    DECLARE v_due      DATE;
    DECLARE v_total    DECIMAL(10,2);
    DECLARE v_left_adv DECIMAL(10,2);
    DECLARE v_adj      DECIMAL(10,2);
    DECLARE v_status   INT;
    DECLARE v_bill     INT;
    DECLARE v_label    VARCHAR(30);

    DECLARE cur CURSOR FOR
        SELECT t.int_tenancy_id, t.int_user_id, usr.vch_phone, usr.tny_whatsapp_opt_in, u.vch_name,
               t.dec_monthly_rent, t.dec_maintenance_charge, t.int_billing_day, t.int_due_day,
               t.dec_advance_amount, t.dt_notice_date, t.dt_move_out_date
          FROM t_tenancy t
          JOIN m_unit u ON u.int_unit_id = t.int_unit_id
          JOIN t_user usr ON usr.int_user_id = t.int_user_id
         WHERE t.int_status_id IN (1, 2)
           AND t.dt_start_date <= DATE_ADD(v_period, INTERVAL (t.int_billing_day - 1) DAY)
           AND (t.dt_move_out_date IS NULL
                OR DATE_ADD(v_period, INTERVAL (t.int_billing_day - 1) DAY) <= t.dt_move_out_date)
           AND (v_manual = 1 OR DATE_ADD(v_period, INTERVAL (t.int_billing_day - 1) DAY) <= v_asof)
           AND NOT EXISTS (SELECT 1 FROM t_bill b
                            WHERE b.int_tenancy_id = t.int_tenancy_id AND b.dt_period_month = v_period)
         ORDER BY t.int_tenancy_id;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = 1;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    SET p_created = 0; SET p_skipped_existing = 0; SET p_from_advance = 0;

    SET v_asof = IFNULL(p_as_of, CURDATE());
    IF p_actor_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'Acting user not found'; LEAVE proc;
    END IF;

    IF p_period_month IS NULL THEN
        SET v_period = DATE_SUB(v_asof, INTERVAL DAY(v_asof) - 1 DAY);
        SET v_manual = 0;
    ELSE
        IF DAY(p_period_month) <> 1 THEN
            SET p_status_code = 1; SET p_message = 'The month must be given as its first day, for example 2026-12-01'; LEAVE proc;
        END IF;
        IF p_period_month > DATE_ADD(DATE_SUB(v_asof, INTERVAL DAY(v_asof) - 1 DAY), INTERVAL 1 MONTH) THEN
            SET p_status_code = 1; SET p_message = 'Bills can be generated at most one month ahead'; LEAVE proc;
        END IF;
        IF p_period_month < DATE_SUB(v_asof, INTERVAL 24 MONTH) THEN
            SET p_status_code = 1; SET p_message = 'That month is too far in the past'; LEAVE proc;
        END IF;
        SET v_period = p_period_month;
        SET v_manual = 1;
    END IF;
    SET v_label = DATE_FORMAT(v_period, '%M %Y');

    SELECT COUNT(*) INTO p_skipped_existing
      FROM t_tenancy t
     WHERE t.int_status_id IN (1, 2)
       AND EXISTS (SELECT 1 FROM t_bill b WHERE b.int_tenancy_id = t.int_tenancy_id AND b.dt_period_month = v_period);

    START TRANSACTION;
    OPEN cur;
    gen_loop: LOOP
        FETCH cur INTO c_ten, c_user, c_phone, c_optin, c_unitname, c_rent, c_maint, c_bday, c_dday,
                       c_adv, c_notice, c_moveout;
        IF done = 1 THEN LEAVE gen_loop; END IF;

        SET v_issue = DATE_ADD(v_period, INTERVAL (c_bday - 1) DAY);
        SET v_due   = IF(c_dday >= c_bday,
                         DATE_ADD(v_period, INTERVAL (c_dday - 1) DAY),
                         DATE_ADD(DATE_ADD(v_period, INTERVAL 1 MONTH), INTERVAL (c_dday - 1) DAY));
        SET v_total = c_rent + IFNULL(c_maint, 0);

        
        SET v_adj = 0;
        IF c_notice IS NOT NULL AND v_issue > c_notice AND (c_moveout IS NULL OR v_issue <= c_moveout) THEN
            SET v_left_adv = c_adv - IFNULL((SELECT SUM(dec_amount) FROM t_payment
                                              WHERE int_tenancy_id = c_ten AND int_payment_method_id = 6
                                                AND int_status_id = 2), 0);
            SET v_adj = GREATEST(0, LEAST(c_rent, v_left_adv));
        END IF;

        SET v_status = CASE WHEN v_adj >= v_total THEN 6
                            WHEN v_due < v_asof THEN 5
                            WHEN v_adj > 0 THEN 3
                            ELSE 2 END;

        INSERT INTO t_bill (vch_bill_no, int_tenancy_id, dt_period_month, dt_issue_date, dt_due_date,
                            dec_subtotal, dec_late_fee, dec_total_amount, dec_paid_amount, int_status_id)
        VALUES (CONCAT('TMP-', UUID_SHORT()), c_ten, v_period, v_issue, v_due,
                v_total, 0, v_total, v_adj, v_status);
        SET v_bill = LAST_INSERT_ID();
        UPDATE t_bill SET vch_bill_no = CONCAT('BILL-', DATE_FORMAT(v_period, '%y%m'), '-', LPAD(v_bill, 4, '0'))
         WHERE int_bill_id = v_bill;

        INSERT INTO t_bill_item (int_bill_id, int_bill_item_type_id, vch_description, dec_amount, vch_ref_type)
        VALUES (v_bill, 1, CONCAT('Rent for ', v_label), c_rent, 'TENANCY');
        IF IFNULL(c_maint, 0) > 0 THEN
            INSERT INTO t_bill_item (int_bill_id, int_bill_item_type_id, vch_description, dec_amount, vch_ref_type)
            VALUES (v_bill, 2, CONCAT('Maintenance for ', v_label), c_maint, 'TENANCY');
        END IF;

        IF v_adj > 0 THEN
            INSERT INTO t_payment (int_bill_id, int_tenancy_id, int_payment_purpose_id, int_payment_method_id,
                                   dec_amount, dtm_paid_at, vch_reference_no, int_status_id)
            VALUES (v_bill, c_ten, 1, 6, v_adj, NOW(), 'NOTICE-PERIOD ADVANCE', 2);
            SET p_from_advance = p_from_advance + 1;
        END IF;

        IF v_total - v_adj > 0 AND c_optin = 1 THEN
            INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id,
                                        int_notification_channel_id, jsn_payload, vch_ref_type, int_ref_id, int_status_id)
            SELECT c_user, c_phone, t.int_notification_template_id, t.int_notification_channel_id,
                   JSON_OBJECT('bill_no', CONCAT('BILL-', DATE_FORMAT(v_period, '%y%m'), '-', LPAD(v_bill, 4, '0')),
                               'month', v_label, 'amount', v_total - v_adj,
                               'due', DATE_FORMAT(v_due, '%d %b %Y'), 'link', NULL),
                   'BILL', v_bill, 1
              FROM m_notification_template t WHERE t.vch_code = 'BILL_ISSUED' AND t.tny_is_active = 1;
        END IF;

        SET p_created = p_created + 1;
    END LOOP;
    CLOSE cur;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, jsn_after)
    VALUES (p_actor_id, 'BILLS_GENERATE', 'BILL',
            JSON_OBJECT('period', DATE_FORMAT(v_period, '%Y-%m-%d'), 'created', p_created,
                        'alreadyBilled', p_skipped_existing, 'fromAdvance', p_from_advance, 'manual', v_manual));
    COMMIT;
    SET p_message = CONCAT(p_created, ' bill(s) created for ', v_label, ', ', p_skipped_existing, ' already billed');
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_BILL_GET_ALL` (IN `p_page` INT, IN `p_size` INT, IN `p_search` VARCHAR(100), IN `p_status` VARCHAR(30), IN `p_tenancy_id` INT, IN `p_unit_id` INT, IN `p_user_id` INT, IN `p_period_from` DATE, IN `p_period_to` DATE, OUT `p_total_rows` INT)   BEGIN
    DECLARE v_offset INT;
    DECLARE v_like   VARCHAR(110);

    IF p_page IS NULL OR p_page < 1 THEN SET p_page = 1; END IF;
    IF p_size IS NULL OR p_size < 1 THEN SET p_size = 20; END IF;
    IF p_size > 100 THEN SET p_size = 100; END IF;
    SET v_offset = (p_page - 1) * p_size;
    SET v_like = IF(p_search IS NULL OR TRIM(p_search) = '', NULL, CONCAT('%', TRIM(p_search), '%'));
    SET p_status = NULLIF(UPPER(TRIM(p_status)), '');

    SELECT SQL_CALC_FOUND_ROWS
           x.*, (x.dec_subtotal - x.dec_rent_amount - x.dec_maintenance_amount) AS dec_extras_amount
      FROM (
        SELECT b.int_bill_id, b.vch_bill_no, b.int_tenancy_id, t.int_unit_id,
               u.vch_code AS vch_unit_code, u.vch_name AS vch_unit_name,
               t.int_user_id, tu.vch_name AS vch_tenant_name, tu.vch_phone AS vch_tenant_phone,
               b.dt_period_month, b.dt_issue_date, b.dt_due_date,
               b.dec_subtotal, b.dec_late_fee, b.dec_total_amount, b.dec_paid_amount,
               (b.dec_total_amount - b.dec_paid_amount) AS dec_outstanding,
               IFNULL((SELECT SUM(i.dec_amount) FROM t_bill_item i
                        WHERE i.int_bill_id = b.int_bill_id AND i.int_bill_item_type_id = 1), 0) AS dec_rent_amount,
               IFNULL((SELECT SUM(i.dec_amount) FROM t_bill_item i
                        WHERE i.int_bill_id = b.int_bill_id AND i.int_bill_item_type_id = 2), 0) AS dec_maintenance_amount,
               b.int_status_id,
               es.vch_code AS vch_status_code, es.vch_name AS vch_status_name,
               IF(b.int_status_id IN (2, 3, 5) AND b.dt_due_date < CURDATE(), DATEDIFF(CURDATE(), b.dt_due_date), 0) AS int_days_overdue,
               (SELECT MAX(p.dtm_paid_at) FROM t_payment p
                 WHERE p.int_bill_id = b.int_bill_id AND p.int_status_id = 2 AND p.int_payment_method_id <> 6) AS dtm_last_paid_at,
               (SELECT m.vch_code FROM t_payment p JOIN m_payment_method m ON m.int_payment_method_id = p.int_payment_method_id
                 WHERE p.int_bill_id = b.int_bill_id AND p.int_status_id = 2
                 ORDER BY p.dtm_paid_at DESC, p.int_payment_id DESC LIMIT 1) AS vch_last_method,
               b.txt_notes, b.dtm_created_at
          FROM t_bill b
          JOIN t_tenancy t ON t.int_tenancy_id = b.int_tenancy_id
          JOIN m_unit u ON u.int_unit_id = t.int_unit_id
          JOIN t_user tu ON tu.int_user_id = t.int_user_id
          JOIN m_bill_status es ON es.int_bill_status_id =
               CASE WHEN b.int_status_id IN (2, 3) AND b.dt_due_date < CURDATE() THEN 5 ELSE b.int_status_id END
      ) x
     WHERE (p_user_id     IS NULL OR x.int_user_id    = p_user_id)
       AND (p_tenancy_id  IS NULL OR x.int_tenancy_id = p_tenancy_id)
       AND (p_unit_id     IS NULL OR x.int_unit_id    = p_unit_id)
       AND (p_status      IS NULL OR x.vch_status_code = p_status)
       AND (p_period_from IS NULL OR x.dt_period_month >= p_period_from)
       AND (p_period_to   IS NULL OR x.dt_period_month <= p_period_to)
       AND (v_like IS NULL OR x.vch_bill_no LIKE v_like OR x.vch_unit_code LIKE v_like OR x.vch_unit_name LIKE v_like
            OR x.vch_tenant_name LIKE v_like OR x.vch_tenant_phone LIKE v_like)
     ORDER BY x.dt_period_month DESC, x.int_bill_id DESC
     LIMIT v_offset, p_size;

    SELECT FOUND_ROWS() INTO p_total_rows;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_BILL_GET_BY_ID` (IN `p_bill_id` INT, IN `p_user_id` INT)   BEGIN
    SELECT x.*, (x.dec_subtotal - x.dec_rent_amount - x.dec_maintenance_amount) AS dec_extras_amount
      FROM (
        SELECT b.int_bill_id, b.vch_bill_no, b.int_tenancy_id, t.int_unit_id,
               u.vch_code AS vch_unit_code, u.vch_name AS vch_unit_name,
               t.int_user_id, tu.vch_name AS vch_tenant_name, tu.vch_phone AS vch_tenant_phone,
               b.dt_period_month, b.dt_issue_date, b.dt_due_date,
               b.dec_subtotal, b.dec_late_fee, b.dec_total_amount, b.dec_paid_amount,
               (b.dec_total_amount - b.dec_paid_amount) AS dec_outstanding,
               IFNULL((SELECT SUM(i.dec_amount) FROM t_bill_item i
                        WHERE i.int_bill_id = b.int_bill_id AND i.int_bill_item_type_id = 1), 0) AS dec_rent_amount,
               IFNULL((SELECT SUM(i.dec_amount) FROM t_bill_item i
                        WHERE i.int_bill_id = b.int_bill_id AND i.int_bill_item_type_id = 2), 0) AS dec_maintenance_amount,
               b.int_status_id,
               es.vch_code AS vch_status_code, es.vch_name AS vch_status_name,
               IF(b.int_status_id IN (2, 3, 5) AND b.dt_due_date < CURDATE(), DATEDIFF(CURDATE(), b.dt_due_date), 0) AS int_days_overdue,
               (SELECT MAX(p.dtm_paid_at) FROM t_payment p
                 WHERE p.int_bill_id = b.int_bill_id AND p.int_status_id = 2 AND p.int_payment_method_id <> 6) AS dtm_last_paid_at,
               (SELECT m.vch_code FROM t_payment p JOIN m_payment_method m ON m.int_payment_method_id = p.int_payment_method_id
                 WHERE p.int_bill_id = b.int_bill_id AND p.int_status_id = 2
                 ORDER BY p.dtm_paid_at DESC, p.int_payment_id DESC LIMIT 1) AS vch_last_method,
               b.txt_notes, b.dtm_created_at
          FROM t_bill b
          JOIN t_tenancy t ON t.int_tenancy_id = b.int_tenancy_id
          JOIN m_unit u ON u.int_unit_id = t.int_unit_id
          JOIN t_user tu ON tu.int_user_id = t.int_user_id
          JOIN m_bill_status es ON es.int_bill_status_id =
               CASE WHEN b.int_status_id IN (2, 3) AND b.dt_due_date < CURDATE() THEN 5 ELSE b.int_status_id END
         WHERE b.int_bill_id = p_bill_id
      ) x
     WHERE p_user_id IS NULL OR x.int_user_id = p_user_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_BILL_ITEMS_GET` (IN `p_bill_id` INT)   BEGIN
    SELECT i.int_bill_item_id, i.int_bill_id, i.int_bill_item_type_id,
           it.vch_code AS vch_type_code, it.vch_name AS vch_type_name,
           i.vch_description, i.dec_amount, i.vch_ref_type, i.int_ref_id
      FROM t_bill_item i
      JOIN m_bill_item_type it ON it.int_bill_item_type_id = i.int_bill_item_type_id
     WHERE i.int_bill_id = p_bill_id
     ORDER BY i.int_bill_item_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_BILL_ITEM_ADD` (IN `p_bill_id` INT, IN `p_item_type_id` INT, IN `p_description` VARCHAR(255), IN `p_amount` DECIMAL(10,2), IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_new_id` INT)   proc: BEGIN
    DECLARE v_errno  INT DEFAULT 0;
    DECLARE v_status INT DEFAULT NULL;
    DECLARE v_sub    DECIMAL(10,2);
    DECLARE v_late   DECIMAL(10,2);
    DECLARE v_paid   DECIMAL(10,2);
    DECLARE v_due    DATE;
    DECLARE v_total  DECIMAL(12,2);
    DECLARE v_new    INT;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_new_id = NULL;
    SET p_description = TRIM(IFNULL(p_description, ''));

    IF p_bill_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Bill id is required'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;
    IF p_item_type_id IS NULL OR NOT EXISTS (SELECT 1 FROM m_bill_item_type WHERE int_bill_item_type_id = p_item_type_id AND tny_is_active = 1)
       OR p_item_type_id IN (6, 7) THEN
        SET p_status_code = 1; SET p_message = 'Unknown or not allowed item type'; LEAVE proc;
    END IF;
    IF p_description = '' OR CHAR_LENGTH(p_description) > 255 THEN
        SET p_status_code = 1; SET p_message = 'Description is required (max 255 characters)'; LEAVE proc;
    END IF;
    IF p_amount IS NULL OR p_amount = 0 THEN
        SET p_status_code = 1; SET p_message = 'Amount must not be zero'; LEAVE proc;
    END IF;
    IF p_amount < 0 AND p_item_type_id <> 8 THEN
        SET p_status_code = 1; SET p_message = 'Only an Adjustment item can be negative'; LEAVE proc;
    END IF;

    START TRANSACTION;
    SELECT int_status_id, dec_subtotal, dec_late_fee, dec_paid_amount, dt_due_date
      INTO v_status, v_sub, v_late, v_paid, v_due
      FROM t_bill WHERE int_bill_id = p_bill_id FOR UPDATE;
    IF v_status IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Bill not found'; LEAVE proc;
    END IF;
    IF v_status NOT IN (2, 3, 5) THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'Only an unpaid bill can be changed'; LEAVE proc;
    END IF;
    SET v_total = v_sub + v_late + p_amount;
    IF v_total < v_paid OR v_total <= 0 THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'The bill total cannot go below what has already been paid'; LEAVE proc;
    END IF;

    INSERT INTO t_bill_item (int_bill_id, int_bill_item_type_id, vch_description, dec_amount, vch_ref_type)
    VALUES (p_bill_id, p_item_type_id, p_description, p_amount, 'MANUAL');
    SET p_new_id = LAST_INSERT_ID();

    SET v_new = CASE WHEN v_paid >= v_total THEN 4 WHEN v_due < CURDATE() THEN 5 WHEN v_paid > 0 THEN 3 ELSE 2 END;
    UPDATE t_bill SET dec_subtotal = dec_subtotal + p_amount, dec_total_amount = v_total, int_status_id = v_new
     WHERE int_bill_id = p_bill_id;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'BILL_ITEM_ADD', 'BILL', p_bill_id,
            JSON_OBJECT('itemTypeId', p_item_type_id, 'description', p_description, 'amount', p_amount));
    COMMIT;
    SET p_message = 'Item added';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_BILL_MARK_OVERDUE` (IN `p_as_of` DATE, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_updated` INT)   BEGIN
    DECLARE v_errno INT DEFAULT 0;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_updated = 0;
    START TRANSACTION;
    UPDATE t_bill SET int_status_id = 5
     WHERE int_status_id IN (2, 3) AND dt_due_date < IFNULL(p_as_of, CURDATE());
    SET p_updated = ROW_COUNT();
    
    UPDATE t_payment SET int_status_id = 3
     WHERE int_status_id = 1 AND dtm_created_at < DATE_SUB(NOW(), INTERVAL 24 HOUR);
    COMMIT;
    SET p_message = CONCAT(p_updated, ' bill(s) marked overdue');
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_BILL_QUEUE_REMINDERS` (IN `p_as_of` DATE, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_queued` INT)   BEGIN
    DECLARE v_errno INT DEFAULT 0;
    DECLARE v_days  INT DEFAULT 3;
    DECLARE v_asof  DATE;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_queued = 0;
    SET v_asof = IFNULL(p_as_of, CURDATE());
    SELECT CAST(txt_value AS UNSIGNED) INTO v_days FROM m_setting
     WHERE vch_key = 'REMINDER_DAYS_BEFORE' AND txt_value REGEXP '^[0-9]{1,2}$';

    START TRANSACTION;
    INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id, int_notification_channel_id,
                                jsn_payload, vch_ref_type, int_ref_id, int_status_id)
    SELECT usr.int_user_id, usr.vch_phone, tp.int_notification_template_id, tp.int_notification_channel_id,
           JSON_OBJECT('amount', b.dec_total_amount - b.dec_paid_amount,
                       'month', DATE_FORMAT(b.dt_period_month, '%M %Y'),
                       'due', DATE_FORMAT(b.dt_due_date, '%d %b %Y'), 'link', NULL),
           'BILL_REMINDER', b.int_bill_id, 1
      FROM t_bill b
      JOIN t_tenancy t ON t.int_tenancy_id = b.int_tenancy_id
      JOIN t_user usr ON usr.int_user_id = t.int_user_id
      JOIN m_notification_template tp ON tp.vch_code = 'RENT_REMINDER' AND tp.tny_is_active = 1
     WHERE b.int_status_id IN (2, 3)
       AND b.dec_total_amount - b.dec_paid_amount > 0
       AND b.dt_due_date = DATE_ADD(v_asof, INTERVAL v_days DAY)
       AND usr.tny_whatsapp_opt_in = 1
       AND NOT EXISTS (SELECT 1 FROM t_notification n
                        WHERE n.vch_ref_type = 'BILL_REMINDER' AND n.int_ref_id = b.int_bill_id);
    SET p_queued = ROW_COUNT();
    COMMIT;
    SET p_message = CONCAT(p_queued, ' reminder(s) queued');
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_BILL_RECORD_PAYMENT` (IN `p_bill_id` INT, IN `p_amount` DECIMAL(10,2), IN `p_method_id` INT, IN `p_reference_no` VARCHAR(100), IN `p_paid_on` DATE, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_new_id` INT)   proc: BEGIN
    DECLARE v_errno   INT DEFAULT 0;
    DECLARE v_status  INT DEFAULT NULL;
    DECLARE v_total   DECIMAL(10,2);
    DECLARE v_paid    DECIMAL(10,2);
    DECLARE v_due     DATE;
    DECLARE v_tenancy INT;
    DECLARE v_no      VARCHAR(30);
    DECLARE v_period  DATE;
    DECLARE v_owner   INT;
    DECLARE v_phone   VARCHAR(20);
    DECLARE v_optin   TINYINT;
    DECLARE v_new     INT;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_new_id = NULL;
    SET p_reference_no = NULLIF(TRIM(p_reference_no), '');

    IF p_bill_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Bill id is required'; LEAVE proc;
    END IF;
    IF p_amount IS NULL OR p_amount < 1 THEN
        SET p_status_code = 1; SET p_message = 'The amount must be at least 1.00'; LEAVE proc;
    END IF;
    IF p_method_id IS NULL OR p_method_id NOT IN (1, 4, 5, 7) THEN
        SET p_status_code = 1; SET p_message = 'Method must be UPI, Cash, Bank transfer or Other'; LEAVE proc;
    END IF;
    IF p_reference_no IS NOT NULL AND CHAR_LENGTH(p_reference_no) > 100 THEN
        SET p_status_code = 1; SET p_message = 'Reference is too long (max 100)'; LEAVE proc;
    END IF;
    IF p_paid_on IS NOT NULL AND (p_paid_on > CURDATE() OR p_paid_on < DATE_SUB(CURDATE(), INTERVAL 62 DAY)) THEN
        SET p_status_code = 1; SET p_message = 'The payment date cannot be in the future or older than 2 months'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;

    START TRANSACTION;
    SELECT b.int_status_id, b.dec_total_amount, b.dec_paid_amount, b.dt_due_date, b.int_tenancy_id, b.vch_bill_no,
           b.dt_period_month, t.int_user_id, usr.vch_phone, usr.tny_whatsapp_opt_in
      INTO v_status, v_total, v_paid, v_due, v_tenancy, v_no, v_period, v_owner, v_phone, v_optin
      FROM t_bill b JOIN t_tenancy t ON t.int_tenancy_id = b.int_tenancy_id
                    JOIN t_user usr ON usr.int_user_id = t.int_user_id
     WHERE b.int_bill_id = p_bill_id FOR UPDATE;
    IF v_status IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Bill not found'; LEAVE proc;
    END IF;
    IF v_status NOT IN (2, 3, 5) THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'This bill cannot take a payment (already paid, covered by the advance, or cancelled)'; LEAVE proc;
    END IF;
    IF p_amount > (v_total - v_paid) THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = CONCAT('The amount is more than what is due (', v_total - v_paid, ')'); LEAVE proc;
    END IF;

    INSERT INTO t_payment (int_bill_id, int_tenancy_id, int_payment_purpose_id, int_payment_method_id, dec_amount,
                           dtm_paid_at, vch_reference_no, int_status_id, int_recorded_by)
    VALUES (p_bill_id, v_tenancy, 1, p_method_id, p_amount,
            IF(p_paid_on IS NULL, NOW(), TIMESTAMP(p_paid_on, TIME(NOW()))), p_reference_no, 2, p_actor_id);
    SET p_new_id = LAST_INSERT_ID();

    SET v_paid = v_paid + p_amount;
    SET v_new = CASE WHEN v_paid >= v_total THEN 4 WHEN v_due < CURDATE() THEN 5 WHEN v_paid > 0 THEN 3 ELSE 2 END;
    UPDATE t_bill SET dec_paid_amount = v_paid, int_status_id = v_new WHERE int_bill_id = p_bill_id;

    IF v_optin = 1 THEN
        INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id, int_notification_channel_id,
                                    jsn_payload, vch_ref_type, int_ref_id, int_status_id)
        SELECT v_owner, v_phone, t.int_notification_template_id, t.int_notification_channel_id,
               JSON_OBJECT('amount', p_amount, 'month', DATE_FORMAT(v_period, '%M %Y'), 'link', NULL),
               'PAYMENT', p_new_id, 1
          FROM m_notification_template t WHERE t.vch_code = 'PAYMENT_RECEIVED' AND t.tny_is_active = 1;
    END IF;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'PAYMENT_RECORDED', 'BILL', p_bill_id,
            JSON_OBJECT('paymentId', p_new_id, 'billNo', v_no, 'amount', p_amount, 'methodId', p_method_id,
                        'billStatusId', v_new));
    COMMIT;
    SET p_message = IF(v_new = 4, 'Payment recorded. The bill is fully paid', 'Payment recorded. Part of the bill is still due');
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_BILL_SUMMARY` (IN `p_month` DATE)   BEGIN
    DECLARE v_start DATE;
    DECLARE v_end   DATE;

    SET v_start = DATE_SUB(IFNULL(p_month, CURDATE()), INTERVAL DAY(IFNULL(p_month, CURDATE())) - 1 DAY);
    SET v_end   = LAST_DAY(v_start);

    SELECT v_start AS dt_month,
           (SELECT COUNT(*) FROM t_bill WHERE dt_period_month BETWEEN v_start AND v_end AND int_status_id <> 7) AS int_bills,
           (SELECT IFNULL(SUM(dec_total_amount), 0) FROM t_bill
             WHERE dt_period_month BETWEEN v_start AND v_end AND int_status_id <> 7) AS dec_billed,
           (SELECT IFNULL(SUM(dec_total_amount - dec_paid_amount), 0) FROM t_bill
             WHERE dt_period_month BETWEEN v_start AND v_end AND int_status_id IN (2, 3, 5)) AS dec_due_this_month,
           (SELECT IFNULL(SUM(p.dec_amount), 0) FROM t_payment p
             WHERE p.int_payment_purpose_id = 1 AND p.int_status_id = 2 AND p.int_payment_method_id <> 6
               AND p.dtm_paid_at >= v_start AND p.dtm_paid_at < DATE_ADD(v_end, INTERVAL 1 DAY)) AS dec_collected,
           (SELECT IFNULL(SUM(p.dec_amount), 0) FROM t_payment p JOIN t_bill b ON b.int_bill_id = p.int_bill_id
             WHERE p.int_payment_method_id = 6 AND p.int_status_id = 2
               AND b.dt_period_month BETWEEN v_start AND v_end) AS dec_from_advance,
           (SELECT IFNULL(SUM(dec_total_amount - dec_paid_amount), 0) FROM t_bill
             WHERE int_status_id IN (2, 3, 5) AND dt_due_date < CURDATE()) AS dec_overdue_amount,
           (SELECT COUNT(*) FROM t_bill WHERE int_status_id IN (2, 3, 5) AND dt_due_date < CURDATE()) AS int_overdue_bills,
           (SELECT COUNT(*) FROM t_bill WHERE dt_period_month BETWEEN v_start AND v_end AND int_status_id IN (4, 6)) AS int_paid_bills,
           (SELECT COUNT(*) FROM t_bill WHERE dt_period_month BETWEEN v_start AND v_end AND int_status_id IN (2, 3, 5)) AS int_unpaid_bills;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_DAMAGE_CHANGE_STATUS` (IN `p_request_id` INT, IN `p_to_status` INT, IN `p_comment` TEXT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno  INT DEFAULT 0;
    DECLARE v_status INT DEFAULT NULL;
    DECLARE v_ok     TINYINT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    SET p_comment = NULLIF(TRIM(p_comment), '');

    IF p_request_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Request id is required'; LEAVE proc;
    END IF;
    IF p_to_status IS NULL OR p_to_status NOT IN (2, 5, 6, 7) THEN
        SET p_status_code = 1; SET p_message = 'Status must be UNDER_REVIEW, IN_PROGRESS, RESOLVED or CLOSED. Use the decision or reject to approve or reject'; LEAVE proc;
    END IF;
    IF p_comment IS NOT NULL AND CHAR_LENGTH(p_comment) > 1000 THEN
        SET p_status_code = 1; SET p_message = 'Comment is too long (max 1000 characters)'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;

    START TRANSACTION;
    SELECT int_status_id INTO v_status FROM t_damage_request WHERE int_damage_request_id = p_request_id FOR UPDATE;
    IF v_status IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Damage request not found'; LEAVE proc;
    END IF;

    SET v_ok = CASE WHEN p_to_status = 2 AND v_status = 1 THEN 1
                    WHEN p_to_status = 5 AND v_status = 3 THEN 1
                    WHEN p_to_status = 6 AND v_status IN (3, 5) THEN 1
                    WHEN p_to_status = 7 AND v_status IN (4, 6) THEN 1
                    ELSE 0 END;
    IF v_ok = 0 THEN
        ROLLBACK; SET p_status_code = 3;
        SET p_message = CONCAT('A request that is ', (SELECT vch_name FROM m_damage_status WHERE int_damage_status_id = v_status),
                               ' cannot move to ', (SELECT vch_name FROM m_damage_status WHERE int_damage_status_id = p_to_status));
        LEAVE proc;
    END IF;

    UPDATE t_damage_request
       SET int_status_id = p_to_status, dtm_resolved_at = IF(p_to_status = 6, NOW(), dtm_resolved_at)
     WHERE int_damage_request_id = p_request_id;
    INSERT INTO t_damage_status_log (int_damage_request_id, int_from_status_id, int_to_status_id, txt_comment, int_changed_by)
    VALUES (p_request_id, v_status, p_to_status, p_comment, p_actor_id);
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'DAMAGE_STATUS', 'DAMAGE', p_request_id, JSON_OBJECT('from', v_status, 'to', p_to_status));
    COMMIT;
    SET p_message = 'Status updated';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_DAMAGE_CREATE` (IN `p_tenancy_id` INT, IN `p_user_id` INT, IN `p_category_id` INT, IN `p_title` VARCHAR(200), IN `p_description` TEXT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_new_id` INT)   proc: BEGIN
    DECLARE v_errno   INT DEFAULT 0;
    DECLARE v_tstatus INT DEFAULT NULL;
    DECLARE v_unit_id INT DEFAULT NULL;
    DECLARE v_unit    VARCHAR(100) DEFAULT NULL;
    DECLARE v_tenant  VARCHAR(100) DEFAULT NULL;
    DECLARE v_open    INT DEFAULT 0;
    DECLARE v_status  INT DEFAULT 1;
    DECLARE v_no      VARCHAR(30) DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_new_id = NULL;
    SET p_title = NULLIF(TRIM(p_title), '');
    SET p_description = NULLIF(TRIM(p_description), '');

    IF p_tenancy_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Tenancy is required'; LEAVE proc;
    END IF;
    IF p_category_id IS NULL OR NOT EXISTS (SELECT 1 FROM m_damage_category WHERE int_damage_category_id = p_category_id AND tny_is_active = 1) THEN
        SET p_status_code = 1; SET p_message = 'Choose a valid category'; LEAVE proc;
    END IF;
    IF p_title IS NULL OR CHAR_LENGTH(p_title) < 3 OR CHAR_LENGTH(p_title) > 200 THEN
        SET p_status_code = 1; SET p_message = 'The title is required (3 to 200 characters)'; LEAVE proc;
    END IF;
    IF p_description IS NOT NULL AND CHAR_LENGTH(p_description) > 2000 THEN
        SET p_status_code = 1; SET p_message = 'The description is too long (max 2000 characters)'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;

    START TRANSACTION;
    SELECT t.int_status_id, t.int_unit_id, u.vch_name, tu.vch_name
      INTO v_tstatus, v_unit_id, v_unit, v_tenant
      FROM t_tenancy t JOIN m_unit u ON u.int_unit_id = t.int_unit_id JOIN t_user tu ON tu.int_user_id = t.int_user_id
     WHERE t.int_tenancy_id = p_tenancy_id AND (p_user_id IS NULL OR t.int_user_id = p_user_id)
       FOR UPDATE;
    IF v_tstatus IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Tenancy not found'; LEAVE proc;
    END IF;
    IF p_user_id IS NOT NULL AND v_tstatus = 3 THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'Your tenancy has ended. Please contact the owner'; LEAVE proc;
    END IF;

    SELECT COUNT(*) INTO v_open FROM t_damage_request
     WHERE int_tenancy_id = p_tenancy_id AND int_status_id IN (1, 2, 3, 5);
    IF v_open >= 10 THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'There are already 10 open damage requests for this tenancy'; LEAVE proc;
    END IF;

    SET v_status = IF(p_user_id IS NULL, 2, 1);
    INSERT INTO t_damage_request (vch_request_no, int_tenancy_id, int_unit_id, int_damage_category_id, vch_title,
                                  txt_description, int_status_id)
    VALUES (CONCAT('TMP-', UUID_SHORT()), p_tenancy_id, v_unit_id, p_category_id, p_title, p_description, v_status);
    SET p_new_id = LAST_INSERT_ID();
    SET v_no = CONCAT('DR-', DATE_FORMAT(CURDATE(), '%y%m'), '-', LPAD(p_new_id, 4, '0'));
    UPDATE t_damage_request SET vch_request_no = v_no WHERE int_damage_request_id = p_new_id;

    INSERT INTO t_damage_status_log (int_damage_request_id, int_from_status_id, int_to_status_id, txt_comment, int_changed_by)
    VALUES (p_new_id, NULL, v_status, IF(p_user_id IS NULL, 'Raised by the owner', 'Reported by the tenant'), p_actor_id);

    IF p_user_id IS NOT NULL THEN
        INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id, int_notification_channel_id,
                                    jsn_payload, vch_ref_type, int_ref_id, int_status_id)
        SELECT o.int_user_id, o.vch_phone, tp.int_notification_template_id, tp.int_notification_channel_id,
               JSON_OBJECT('request_no', v_no, 'tenant', v_tenant, 'unit', v_unit), 'DAMAGE', p_new_id, 1
          FROM t_user o
          JOIN m_role r ON r.int_role_id = o.int_role_id
          JOIN m_notification_template tp ON tp.vch_code = 'DAMAGE_SUBMITTED' AND tp.tny_is_active = 1
         WHERE r.vch_code = 'OWNER' AND o.tny_is_active = 1 AND o.tny_whatsapp_opt_in = 1;
    END IF;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'DAMAGE_CREATE', 'DAMAGE', p_new_id,
            JSON_OBJECT('requestNo', v_no, 'tenancyId', p_tenancy_id, 'categoryId', p_category_id,
                        'byTenant', IF(p_user_id IS NULL, FALSE, TRUE)));
    COMMIT;

    SET p_message = CONCAT('Request ', v_no, ' created');
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_DAMAGE_CREATE_BILL` (IN `p_request_id` INT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_bill_id` INT)   proc: BEGIN
    DECLARE v_errno   INT DEFAULT 0;
    DECLARE v_lock    VARCHAR(64) DEFAULT NULL;
    DECLARE v_got     INT DEFAULT 0;
    DECLARE v_status  INT DEFAULT NULL;
    DECLARE v_no      VARCHAR(30) DEFAULT NULL;
    DECLARE v_title   VARCHAR(200) DEFAULT NULL;
    DECLARE v_tenancy INT DEFAULT NULL;
    DECLARE v_share   DECIMAL(10,2) DEFAULT NULL;
    DECLARE v_item    INT DEFAULT NULL;
    DECLARE v_date    DATE DEFAULT NULL;
    DECLARE v_try     INT DEFAULT 0;
    DECLARE v_bs      INT DEFAULT 0;
    DECLARE v_bm      VARCHAR(255) DEFAULT NULL;
    DECLARE v_bill    INT DEFAULT NULL;
    DECLARE v_bill_no VARCHAR(30) DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        DO RELEASE_LOCK(v_lock);
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_bill_id = NULL;

    IF p_request_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Request id is required'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;

    
    SET v_lock = CONCAT('damage-bill-', p_request_id);
    SET v_got = GET_LOCK(v_lock, 10);
    IF v_got <> 1 THEN
        SET v_lock = NULL;
        SET p_status_code = 3; SET p_message = 'This request is being billed right now. Try again in a moment'; LEAVE proc;
    END IF;

    main: BEGIN
        SELECT int_status_id, vch_request_no, vch_title, int_tenancy_id, dec_tenant_share_amount, int_bill_item_id
          INTO v_status, v_no, v_title, v_tenancy, v_share, v_item
          FROM t_damage_request WHERE int_damage_request_id = p_request_id;
        IF v_status IS NULL THEN
            SET p_status_code = 2; SET p_message = 'Damage request not found'; LEAVE main;
        END IF;
        IF v_status NOT IN (3, 5, 6, 7) THEN
            SET p_status_code = 3; SET p_message = 'The owner has not approved this request yet'; LEAVE main;
        END IF;
        IF IFNULL(v_share, 0) <= 0 THEN
            SET p_status_code = 3; SET p_message = 'Nothing to bill: the owner bears the whole cost'; LEAVE main;
        END IF;
        IF v_item IS NOT NULL THEN
            SET p_status_code = 3; SET p_message = 'This request has already been billed'; LEAVE main;
        END IF;

        
        SET v_date = CURDATE();
        WHILE v_try < 25 AND (DAY(v_date) = 1 OR EXISTS (SELECT 1 FROM t_bill WHERE int_tenancy_id = v_tenancy AND dt_period_month = v_date)) DO
            SET v_date = DATE_ADD(v_date, INTERVAL 1 DAY);
            SET v_try = v_try + 1;
        END WHILE;

        CALL USP_BILL_CREATE_MANUAL(v_tenancy, 'DMG', v_date, NULL,
                                    JSON_ARRAY(JSON_OBJECT('typeId', 5,
                                                           'description', CONCAT('Damage ', v_no, ': ', LEFT(v_title, 200)),
                                                           'amount', v_share)),
                                    CONCAT('Damage request ', v_no), p_actor_id, v_bs, v_bm, v_bill);
        IF v_bs <> 0 THEN
            SET p_status_code = 3; SET p_message = v_bm; LEAVE main;
        END IF;

        START TRANSACTION;
        SELECT MIN(int_bill_item_id) INTO v_item FROM t_bill_item WHERE int_bill_id = v_bill;
        UPDATE t_bill_item SET vch_ref_type = 'DAMAGE', int_ref_id = p_request_id WHERE int_bill_item_id = v_item;
        UPDATE t_damage_request SET int_bill_item_id = v_item WHERE int_damage_request_id = p_request_id;
        SELECT vch_bill_no INTO v_bill_no FROM t_bill WHERE int_bill_id = v_bill;
        INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
        VALUES (p_actor_id, 'DAMAGE_BILL', 'DAMAGE', p_request_id,
                JSON_OBJECT('requestNo', v_no, 'billId', v_bill, 'billNo', v_bill_no, 'amount', v_share));
        COMMIT;

        SET p_bill_id = v_bill;
        SET p_message = CONCAT('Damage bill ', v_bill_no, ' created for Rs ', v_share);
    END main;

    DO RELEASE_LOCK(v_lock);
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_DAMAGE_DECIDE` (IN `p_request_id` INT, IN `p_severity_id` INT, IN `p_estimated` DECIMAL(10,2), IN `p_tenant_percent` DECIMAL(5,2), IN `p_note` TEXT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_bill_id` INT)   proc: BEGIN
    DECLARE v_errno   INT DEFAULT 0;
    DECLARE v_status  INT DEFAULT NULL;
    DECLARE v_no      VARCHAR(30) DEFAULT NULL;
    DECLARE v_tenant_id INT DEFAULT NULL;
    DECLARE v_phone   VARCHAR(20) DEFAULT NULL;
    DECLARE v_pct     DECIMAL(5,2) DEFAULT NULL;
    DECLARE v_share   DECIMAL(10,2) DEFAULT 0;
    DECLARE v_bearer  INT DEFAULT NULL;
    DECLARE v_text    VARCHAR(100) DEFAULT NULL;
    DECLARE v_bs      INT DEFAULT 0;
    DECLARE v_bm      VARCHAR(255) DEFAULT NULL;
    DECLARE v_bill    INT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_bill_id = NULL;
    SET p_note = NULLIF(TRIM(p_note), '');

    IF p_request_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Request id is required'; LEAVE proc;
    END IF;
    IF p_severity_id IS NULL OR p_severity_id NOT IN (1, 2) THEN
        SET p_status_code = 1; SET p_message = 'Severity must be MAJOR (1) or MINOR (2)'; LEAVE proc;
    END IF;
    IF p_estimated IS NULL OR p_estimated <= 0 THEN
        SET p_status_code = 1; SET p_message = 'The estimated repair cost must be more than zero'; LEAVE proc;
    END IF;
    IF p_tenant_percent IS NOT NULL AND (p_tenant_percent < 0 OR p_tenant_percent > 100) THEN
        SET p_status_code = 1; SET p_message = 'The tenant share must be between 0 and 100 percent'; LEAVE proc;
    END IF;
    IF p_severity_id = 1 AND p_tenant_percent IS NULL THEN
        SET p_status_code = 1; SET p_message = 'For a major damage decide the tenant''s share (0 to 100 percent)'; LEAVE proc;
    END IF;
    IF p_note IS NOT NULL AND CHAR_LENGTH(p_note) > 2000 THEN
        SET p_status_code = 1; SET p_message = 'Note is too long (max 2000 characters)'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;

    SET v_pct = IFNULL(p_tenant_percent, 100);
    SET v_share = ROUND(p_estimated * v_pct / 100, 2);
    SET v_bearer = CASE WHEN v_pct = 0 THEN 1 WHEN v_pct = 100 THEN 2 ELSE 3 END;

    START TRANSACTION;
    SELECT d.int_status_id, d.vch_request_no, t.int_user_id, tu.vch_phone
      INTO v_status, v_no, v_tenant_id, v_phone
      FROM t_damage_request d
      JOIN t_tenancy t ON t.int_tenancy_id = d.int_tenancy_id
      JOIN t_user tu ON tu.int_user_id = t.int_user_id
     WHERE d.int_damage_request_id = p_request_id
       FOR UPDATE;
    IF v_status IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Damage request not found'; LEAVE proc;
    END IF;
    IF v_status NOT IN (1, 2) THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'A decision has already been made on this request'; LEAVE proc;
    END IF;

    UPDATE t_damage_request
       SET int_damage_severity_id = p_severity_id, int_cost_bearer_id = v_bearer, dec_estimated_amount = p_estimated,
           dec_tenant_share_amount = v_share, txt_owner_note = p_note, int_status_id = 3,
           int_decided_by = p_actor_id, dtm_decided_at = NOW()
     WHERE int_damage_request_id = p_request_id;

    INSERT INTO t_damage_status_log (int_damage_request_id, int_from_status_id, int_to_status_id, txt_comment, int_changed_by)
    VALUES (p_request_id, v_status, 3,
            CONCAT(IF(p_severity_id = 1, 'Major', 'Minor'), ' damage. Estimated Rs ', p_estimated, ', tenant pays ',
                   IF(v_pct = FLOOR(v_pct), CAST(FLOOR(v_pct) AS CHAR), CAST(v_pct AS CHAR)), '% (Rs ', v_share, ')',
                   IF(p_note IS NULL, '', CONCAT('. ', p_note))),
            p_actor_id);

    SET v_text = CASE WHEN v_pct = 0 THEN 'approved: the owner bears the whole cost'
                      WHEN v_pct = 100 THEN 'approved: you pay the full repair cost'
                      ELSE CONCAT('approved: you pay ', IF(v_pct = FLOOR(v_pct), CAST(FLOOR(v_pct) AS CHAR), CAST(v_pct AS CHAR)),
                                  '% of the repair cost') END;
    INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id, int_notification_channel_id,
                                jsn_payload, vch_ref_type, int_ref_id, int_status_id)
    SELECT v_tenant_id, v_phone, tp.int_notification_template_id, tp.int_notification_channel_id,
           JSON_OBJECT('request_no', v_no, 'decision', v_text, 'amount', v_share), 'DAMAGE', p_request_id, 1
      FROM m_notification_template tp WHERE tp.vch_code = 'DAMAGE_DECISION' AND tp.tny_is_active = 1;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'DAMAGE_DECIDE', 'DAMAGE', p_request_id,
            JSON_OBJECT('requestNo', v_no, 'severityId', p_severity_id, 'estimated', p_estimated,
                        'tenantPercent', v_pct, 'tenantShare', v_share, 'costBearerId', v_bearer));
    COMMIT;

    SET p_message = 'Decision saved';
    IF v_share > 0 THEN
        
        CALL USP_DAMAGE_CREATE_BILL(p_request_id, p_actor_id, v_bs, v_bm, v_bill);
        IF v_bs = 0 THEN
            SET p_bill_id = v_bill;
            SET p_message = CONCAT('Decision saved. ', v_bm);
        ELSE
            SET p_message = CONCAT('Decision saved, but the damage bill could not be created (', v_bm,
                                   '). Create it again from the request');
        END IF;
    ELSE
        SET p_message = 'Decision saved. The owner bears the whole cost, so there is no bill';
    END IF;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_DAMAGE_GET_ALL` (IN `p_page` INT, IN `p_size` INT, IN `p_search` VARCHAR(100), IN `p_status` VARCHAR(30), IN `p_severity` VARCHAR(30), IN `p_category_id` INT, IN `p_tenancy_id` INT, IN `p_unit_id` INT, IN `p_user_id` INT, OUT `p_total_rows` INT)   BEGIN
    DECLARE v_offset INT;
    DECLARE v_like   VARCHAR(110);

    IF p_page IS NULL OR p_page < 1 THEN SET p_page = 1; END IF;
    IF p_size IS NULL OR p_size < 1 THEN SET p_size = 20; END IF;
    IF p_size > 100 THEN SET p_size = 100; END IF;
    SET v_offset = (p_page - 1) * p_size;
    SET v_like = IF(p_search IS NULL OR TRIM(p_search) = '', NULL, CONCAT('%', TRIM(p_search), '%'));
    SET p_status   = NULLIF(UPPER(TRIM(p_status)), '');
    SET p_severity = NULLIF(UPPER(TRIM(p_severity)), '');

    SELECT SQL_CALC_FOUND_ROWS x.*
      FROM (
        SELECT d.int_damage_request_id, d.vch_request_no, d.int_tenancy_id, d.int_unit_id,
               u.vch_code AS vch_unit_code, u.vch_name AS vch_unit_name,
               t.int_user_id, tu.vch_name AS vch_tenant_name, tu.vch_phone AS vch_tenant_phone,
               d.int_damage_category_id, c.vch_code AS vch_category_code, c.vch_name AS vch_category_name,
               d.vch_title, d.txt_description,
               d.int_damage_severity_id, sv.vch_code AS vch_severity_code, sv.vch_name AS vch_severity_name,
               d.int_cost_bearer_id, cb.vch_code AS vch_bearer_code, cb.vch_name AS vch_bearer_name,
               d.dec_estimated_amount, d.dec_tenant_share_amount,
               IF(d.dec_estimated_amount IS NULL OR d.dec_estimated_amount = 0, NULL,
                  ROUND(d.dec_tenant_share_amount * 100 / d.dec_estimated_amount, 2)) AS dec_tenant_share_percent,
               IF(d.dec_estimated_amount IS NULL, NULL, d.dec_estimated_amount - IFNULL(d.dec_tenant_share_amount, 0)) AS dec_owner_share_amount,
               d.txt_owner_note,
               d.int_status_id, st.vch_code AS vch_status_code, st.vch_name AS vch_status_name,
               d.int_decided_by, dby.vch_name AS vch_decided_by_name, d.dtm_decided_at, d.dtm_resolved_at,
               b.int_bill_id, b.vch_bill_no, bs.vch_code AS vch_bill_status_code,
               IF(b.int_bill_id IS NULL, NULL, b.dec_total_amount - b.dec_paid_amount) AS dec_bill_outstanding,
               (SELECT COUNT(*) FROM t_damage_photo p WHERE p.int_damage_request_id = d.int_damage_request_id) AS int_photo_count,
               IF(d.int_status_id IN (3, 5, 6, 7) AND IFNULL(d.dec_tenant_share_amount, 0) > 0 AND d.int_bill_item_id IS NULL, 1, 0) AS tny_bill_pending,
               d.dtm_created_at, d.dtm_updated_at
          FROM t_damage_request d
          JOIN t_tenancy t ON t.int_tenancy_id = d.int_tenancy_id
          JOIN m_unit u ON u.int_unit_id = d.int_unit_id
          JOIN t_user tu ON tu.int_user_id = t.int_user_id
          JOIN m_damage_category c ON c.int_damage_category_id = d.int_damage_category_id
          JOIN m_damage_status st ON st.int_damage_status_id = d.int_status_id
          LEFT JOIN m_damage_severity sv ON sv.int_damage_severity_id = d.int_damage_severity_id
          LEFT JOIN m_cost_bearer cb ON cb.int_cost_bearer_id = d.int_cost_bearer_id
          LEFT JOIN t_user dby ON dby.int_user_id = d.int_decided_by
          LEFT JOIN t_bill_item bi ON bi.int_bill_item_id = d.int_bill_item_id
          LEFT JOIN t_bill b ON b.int_bill_id = bi.int_bill_id
          LEFT JOIN m_bill_status bs ON bs.int_bill_status_id =
               CASE WHEN b.int_status_id IN (2, 3) AND b.dt_due_date < CURDATE() THEN 5 ELSE b.int_status_id END
      ) x
     WHERE (p_user_id     IS NULL OR x.int_user_id = p_user_id)
       AND (p_tenancy_id  IS NULL OR x.int_tenancy_id = p_tenancy_id)
       AND (p_unit_id     IS NULL OR x.int_unit_id = p_unit_id)
       AND (p_category_id IS NULL OR x.int_damage_category_id = p_category_id)
       AND (p_status      IS NULL OR x.vch_status_code = p_status)
       AND (p_severity    IS NULL OR x.vch_severity_code = p_severity)
       AND (v_like IS NULL OR x.vch_request_no LIKE v_like OR x.vch_title LIKE v_like OR x.vch_unit_code LIKE v_like
            OR x.vch_unit_name LIKE v_like OR x.vch_tenant_name LIKE v_like OR x.vch_tenant_phone LIKE v_like)
     ORDER BY x.dtm_created_at DESC, x.int_damage_request_id DESC
     LIMIT v_offset, p_size;

    SELECT FOUND_ROWS() INTO p_total_rows;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_DAMAGE_GET_BY_ID` (IN `p_request_id` INT, IN `p_user_id` INT)   BEGIN
    SELECT d.int_damage_request_id, d.vch_request_no, d.int_tenancy_id, d.int_unit_id,
           u.vch_code AS vch_unit_code, u.vch_name AS vch_unit_name,
           t.int_user_id, tu.vch_name AS vch_tenant_name, tu.vch_phone AS vch_tenant_phone,
           d.int_damage_category_id, c.vch_code AS vch_category_code, c.vch_name AS vch_category_name,
           d.vch_title, d.txt_description,
           d.int_damage_severity_id, sv.vch_code AS vch_severity_code, sv.vch_name AS vch_severity_name,
           d.int_cost_bearer_id, cb.vch_code AS vch_bearer_code, cb.vch_name AS vch_bearer_name,
           d.dec_estimated_amount, d.dec_tenant_share_amount,
           IF(d.dec_estimated_amount IS NULL OR d.dec_estimated_amount = 0, NULL,
              ROUND(d.dec_tenant_share_amount * 100 / d.dec_estimated_amount, 2)) AS dec_tenant_share_percent,
           IF(d.dec_estimated_amount IS NULL, NULL, d.dec_estimated_amount - IFNULL(d.dec_tenant_share_amount, 0)) AS dec_owner_share_amount,
           d.txt_owner_note,
           d.int_status_id, st.vch_code AS vch_status_code, st.vch_name AS vch_status_name,
           d.int_decided_by, dby.vch_name AS vch_decided_by_name, d.dtm_decided_at, d.dtm_resolved_at,
           b.int_bill_id, b.vch_bill_no, bs.vch_code AS vch_bill_status_code,
           IF(b.int_bill_id IS NULL, NULL, b.dec_total_amount - b.dec_paid_amount) AS dec_bill_outstanding,
           (SELECT COUNT(*) FROM t_damage_photo p WHERE p.int_damage_request_id = d.int_damage_request_id) AS int_photo_count,
           IF(d.int_status_id IN (3, 5, 6, 7) AND IFNULL(d.dec_tenant_share_amount, 0) > 0 AND d.int_bill_item_id IS NULL, 1, 0) AS tny_bill_pending,
           d.dtm_created_at, d.dtm_updated_at
      FROM t_damage_request d
      JOIN t_tenancy t ON t.int_tenancy_id = d.int_tenancy_id
      JOIN m_unit u ON u.int_unit_id = d.int_unit_id
      JOIN t_user tu ON tu.int_user_id = t.int_user_id
      JOIN m_damage_category c ON c.int_damage_category_id = d.int_damage_category_id
      JOIN m_damage_status st ON st.int_damage_status_id = d.int_status_id
      LEFT JOIN m_damage_severity sv ON sv.int_damage_severity_id = d.int_damage_severity_id
      LEFT JOIN m_cost_bearer cb ON cb.int_cost_bearer_id = d.int_cost_bearer_id
      LEFT JOIN t_user dby ON dby.int_user_id = d.int_decided_by
      LEFT JOIN t_bill_item bi ON bi.int_bill_item_id = d.int_bill_item_id
      LEFT JOIN t_bill b ON b.int_bill_id = bi.int_bill_id
      LEFT JOIN m_bill_status bs ON bs.int_bill_status_id =
           CASE WHEN b.int_status_id IN (2, 3) AND b.dt_due_date < CURDATE() THEN 5 ELSE b.int_status_id END
     WHERE d.int_damage_request_id = p_request_id
       AND (p_user_id IS NULL OR t.int_user_id = p_user_id);
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_DAMAGE_LOG_GET` (IN `p_request_id` INT)   BEGIN
    SELECT l.int_damage_status_log_id, fs.vch_code AS vch_from_code, fs.vch_name AS vch_from_name,
           ts.vch_code AS vch_to_code, ts.vch_name AS vch_to_name,
           l.txt_comment, l.int_changed_by, u.vch_name AS vch_changed_by_name, l.dtm_created_at
      FROM t_damage_status_log l
      JOIN m_damage_status ts ON ts.int_damage_status_id = l.int_to_status_id
      LEFT JOIN m_damage_status fs ON fs.int_damage_status_id = l.int_from_status_id
      JOIN t_user u ON u.int_user_id = l.int_changed_by
     WHERE l.int_damage_request_id = p_request_id
     ORDER BY l.int_damage_status_log_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_DAMAGE_PHOTO_GET` (IN `p_request_id` INT)   BEGIN
    SELECT p.int_damage_photo_id, p.int_damage_request_id, p.vch_stage, p.int_uploaded_by,
           u.vch_name AS vch_uploaded_by_name, p.dtm_created_at
      FROM t_damage_photo p
      JOIN t_user u ON u.int_user_id = p.int_uploaded_by
     WHERE p.int_damage_request_id = p_request_id
     ORDER BY p.int_damage_photo_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_DAMAGE_PHOTO_GET_BY_ID` (IN `p_photo_id` INT, IN `p_user_id` INT)   BEGIN
    SELECT p.int_damage_photo_id, p.int_damage_request_id, p.vch_file_path, p.vch_stage
      FROM t_damage_photo p
      JOIN t_damage_request d ON d.int_damage_request_id = p.int_damage_request_id
      JOIN t_tenancy t ON t.int_tenancy_id = d.int_tenancy_id
     WHERE p.int_damage_photo_id = p_photo_id
       AND (p_user_id IS NULL OR t.int_user_id = p_user_id);
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_DAMAGE_PHOTO_INSERT` (IN `p_request_id` INT, IN `p_user_id` INT, IN `p_file_path` VARCHAR(500), IN `p_stage` VARCHAR(20), IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_new_id` INT)   proc: BEGIN
    DECLARE v_errno  INT DEFAULT 0;
    DECLARE v_status INT DEFAULT NULL;
    DECLARE v_count  INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_new_id = NULL;
    SET p_stage = UPPER(TRIM(IFNULL(p_stage, 'REPORT')));
    SET p_file_path = NULLIF(TRIM(p_file_path), '');

    IF p_request_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Request id is required'; LEAVE proc;
    END IF;
    IF p_file_path IS NULL OR CHAR_LENGTH(p_file_path) > 500 THEN
        SET p_status_code = 1; SET p_message = 'A valid file path is required'; LEAVE proc;
    END IF;
    IF p_stage NOT IN ('REPORT', 'INSPECTION', 'RESOLUTION') THEN
        SET p_status_code = 1; SET p_message = 'Stage must be REPORT, INSPECTION or RESOLUTION'; LEAVE proc;
    END IF;
    IF p_user_id IS NOT NULL AND p_stage <> 'REPORT' THEN
        SET p_status_code = 1; SET p_message = 'A tenant can only add REPORT photos'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;

    START TRANSACTION;
    SELECT d.int_status_id INTO v_status
      FROM t_damage_request d JOIN t_tenancy t ON t.int_tenancy_id = d.int_tenancy_id
     WHERE d.int_damage_request_id = p_request_id AND (p_user_id IS NULL OR t.int_user_id = p_user_id)
       FOR UPDATE;
    IF v_status IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Damage request not found'; LEAVE proc;
    END IF;
    IF v_status = 7 THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'This request is closed. Photos can no longer be added'; LEAVE proc;
    END IF;
    IF p_user_id IS NOT NULL AND v_status NOT IN (1, 2) THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'The owner has already decided. You can no longer add photos'; LEAVE proc;
    END IF;
    SELECT COUNT(*) INTO v_count FROM t_damage_photo WHERE int_damage_request_id = p_request_id;
    IF v_count >= 10 THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'A request can have at most 10 photos'; LEAVE proc;
    END IF;

    INSERT INTO t_damage_photo (int_damage_request_id, vch_file_path, int_uploaded_by, vch_stage)
    VALUES (p_request_id, p_file_path, p_actor_id, p_stage);
    SET p_new_id = LAST_INSERT_ID();

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'DAMAGE_PHOTO_ADD', 'DAMAGE', p_request_id, JSON_OBJECT('photoId', p_new_id, 'stage', p_stage));
    COMMIT;
    SET p_message = 'Photo added';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_DAMAGE_REJECT` (IN `p_request_id` INT, IN `p_reason` TEXT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno     INT DEFAULT 0;
    DECLARE v_status    INT DEFAULT NULL;
    DECLARE v_no        VARCHAR(30) DEFAULT NULL;
    DECLARE v_tenant_id INT DEFAULT NULL;
    DECLARE v_phone     VARCHAR(20) DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    SET p_reason = NULLIF(TRIM(p_reason), '');

    IF p_request_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Request id is required'; LEAVE proc;
    END IF;
    IF p_reason IS NULL OR CHAR_LENGTH(p_reason) > 1000 THEN
        SET p_status_code = 1; SET p_message = 'A reason is required (max 1000 characters)'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;

    START TRANSACTION;
    SELECT d.int_status_id, d.vch_request_no, t.int_user_id, tu.vch_phone
      INTO v_status, v_no, v_tenant_id, v_phone
      FROM t_damage_request d
      JOIN t_tenancy t ON t.int_tenancy_id = d.int_tenancy_id
      JOIN t_user tu ON tu.int_user_id = t.int_user_id
     WHERE d.int_damage_request_id = p_request_id
       FOR UPDATE;
    IF v_status IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Damage request not found'; LEAVE proc;
    END IF;
    IF v_status NOT IN (1, 2) THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'A decision has already been made on this request'; LEAVE proc;
    END IF;

    UPDATE t_damage_request
       SET int_status_id = 4, txt_owner_note = p_reason, int_decided_by = p_actor_id, dtm_decided_at = NOW()
     WHERE int_damage_request_id = p_request_id;
    INSERT INTO t_damage_status_log (int_damage_request_id, int_from_status_id, int_to_status_id, txt_comment, int_changed_by)
    VALUES (p_request_id, v_status, 4, p_reason, p_actor_id);

    INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id, int_notification_channel_id,
                                jsn_payload, vch_ref_type, int_ref_id, int_status_id)
    SELECT v_tenant_id, v_phone, tp.int_notification_template_id, tp.int_notification_channel_id,
           JSON_OBJECT('request_no', v_no, 'decision', 'was not accepted', 'amount', 0), 'DAMAGE', p_request_id, 1
      FROM m_notification_template tp WHERE tp.vch_code = 'DAMAGE_DECISION' AND tp.tny_is_active = 1;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'DAMAGE_REJECT', 'DAMAGE', p_request_id, JSON_OBJECT('requestNo', v_no));
    COMMIT;
    SET p_message = 'Request rejected';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_DASHBOARD_MONTHLY_TREND` (IN `p_months` INT)   BEGIN
    DECLARE v_first DATE;

    IF p_months IS NULL OR p_months < 1 THEN SET p_months = 6; END IF;
    IF p_months > 12 THEN SET p_months = 12; END IF;
    SET v_first = DATE_SUB(CURDATE(), INTERVAL DAY(CURDATE()) - 1 DAY);

    SELECT m.dt_month,
           (SELECT IFNULL(SUM(b.dec_total_amount), 0) FROM t_bill b
             WHERE b.dt_period_month BETWEEN m.dt_month AND LAST_DAY(m.dt_month) AND b.int_status_id <> 7) AS dec_billed,
           (SELECT IFNULL(SUM(p.dec_amount), 0) FROM t_payment p
             WHERE p.int_payment_purpose_id = 1 AND p.int_status_id = 2 AND p.int_payment_method_id <> 6
               AND p.dtm_paid_at >= m.dt_month AND p.dtm_paid_at < DATE_ADD(LAST_DAY(m.dt_month), INTERVAL 1 DAY)) AS dec_collected,
           (SELECT IFNULL(SUM(p.dec_amount), 0) FROM t_payment p JOIN t_bill b ON b.int_bill_id = p.int_bill_id
             WHERE p.int_payment_method_id = 6 AND p.int_status_id = 2
               AND b.dt_period_month BETWEEN m.dt_month AND LAST_DAY(m.dt_month)) AS dec_from_advance
      FROM (SELECT DATE_SUB(v_first, INTERVAL k.n MONTH) AS dt_month
              FROM (SELECT 0 AS n UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
                    UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9
                    UNION ALL SELECT 10 UNION ALL SELECT 11) k
             WHERE k.n < p_months) m
     ORDER BY m.dt_month;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_DASHBOARD_OVERDUE_BILLS` (IN `p_limit` INT)   BEGIN
    IF p_limit IS NULL OR p_limit < 1 THEN SET p_limit = 5; END IF;
    IF p_limit > 50 THEN SET p_limit = 50; END IF;

    SELECT b.int_bill_id, b.vch_bill_no, t.int_tenancy_id, u.vch_code AS vch_unit_code, tu.vch_name AS vch_tenant_name,
           tu.vch_phone AS vch_tenant_phone, b.dt_period_month, b.dt_due_date,
           (b.dec_total_amount - b.dec_paid_amount) AS dec_outstanding,
           DATEDIFF(CURDATE(), b.dt_due_date) AS int_days_overdue
      FROM t_bill b
      JOIN t_tenancy t ON t.int_tenancy_id = b.int_tenancy_id
      JOIN m_unit u ON u.int_unit_id = t.int_unit_id
      JOIN t_user tu ON tu.int_user_id = t.int_user_id
     WHERE b.int_status_id IN (2, 3, 5) AND b.dt_due_date < CURDATE()
     ORDER BY b.dt_due_date, b.int_bill_id
     LIMIT p_limit;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_DASHBOARD_RECENT_APPLICATIONS` (IN `p_limit` INT)   BEGIN
    IF p_limit IS NULL OR p_limit < 1 THEN SET p_limit = 5; END IF;
    IF p_limit > 50 THEN SET p_limit = 50; END IF;

    SELECT a.int_application_id, a.vch_application_no, a.vch_applicant_name, a.vch_phone,
           un.vch_code AS vch_unit_code, un.vch_name AS vch_unit_name,
           s.vch_code AS vch_status_code, s.vch_name AS vch_status_name,
           a.dec_advance_amount,
           IF(EXISTS (SELECT 1 FROM t_payment p WHERE p.int_application_id = a.int_application_id
                        AND p.int_payment_purpose_id = 2 AND p.int_status_id = 2), 1, 0) AS tny_advance_paid,
           a.dtm_visit_at, a.dtm_created_at
      FROM t_application a
      JOIN m_unit un ON un.int_unit_id = a.int_unit_id
      JOIN m_application_status s ON s.int_application_status_id = a.int_status_id
     WHERE a.int_status_id IN (1, 2)
     ORDER BY a.int_application_id DESC
     LIMIT p_limit;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_DASHBOARD_SUMMARY` (IN `p_month` DATE)   BEGIN
    DECLARE v_start DATE;
    DECLARE v_end   DATE;

    SET v_start = DATE_SUB(IFNULL(p_month, CURDATE()), INTERVAL DAY(IFNULL(p_month, CURDATE())) - 1 DAY);
    SET v_end   = LAST_DAY(v_start);

    SELECT v_start AS dt_month,
           
           (SELECT COUNT(*) FROM m_unit WHERE tny_is_active = 1)                                AS int_units_total,
           (SELECT COUNT(*) FROM m_unit WHERE tny_is_active = 1 AND int_status_id = 2)          AS int_units_occupied,
           (SELECT COUNT(*) FROM m_unit WHERE tny_is_active = 1 AND int_status_id = 1)          AS int_units_available,
           (SELECT COUNT(*) FROM m_unit WHERE tny_is_active = 1 AND int_status_id = 3)          AS int_units_not_for_rent,
           (SELECT COUNT(*) FROM m_unit WHERE tny_is_active = 1 AND tny_is_listed = 1)          AS int_units_listed,
           
           (SELECT COUNT(*) FROM t_tenancy WHERE int_status_id IN (1, 2))                       AS int_tenancies_live,
           (SELECT COUNT(*) FROM t_tenancy WHERE int_status_id = 2)                             AS int_notices_given,
           (SELECT COUNT(*) FROM t_tenancy WHERE int_status_id IN (1, 2) AND dt_move_out_date IS NOT NULL
               AND dt_move_out_date BETWEEN CURDATE() AND DATE_ADD(CURDATE(), INTERVAL 30 DAY)) AS int_move_outs_next_30_days,
           (SELECT COUNT(*) FROM t_user u JOIN m_role r ON r.int_role_id = u.int_role_id
             WHERE r.vch_code = 'TENANT' AND u.tny_is_active = 1)                               AS int_active_tenants,
           (SELECT IFNULL(SUM(dec_monthly_rent + dec_maintenance_charge), 0) FROM t_tenancy
             WHERE int_status_id IN (1, 2))                                                     AS dec_monthly_rent_roll,
           
           (SELECT COUNT(*) FROM t_bill WHERE dt_period_month BETWEEN v_start AND v_end AND int_status_id <> 7) AS int_bills_this_month,
           (SELECT IFNULL(SUM(dec_total_amount), 0) FROM t_bill
             WHERE dt_period_month BETWEEN v_start AND v_end AND int_status_id <> 7)            AS dec_billed_this_month,
           (SELECT IFNULL(SUM(dec_total_amount - dec_paid_amount), 0) FROM t_bill
             WHERE dt_period_month BETWEEN v_start AND v_end AND int_status_id IN (2, 3, 5))    AS dec_rent_due_this_month,
           (SELECT IFNULL(SUM(p.dec_amount), 0) FROM t_payment p
             WHERE p.int_payment_purpose_id = 1 AND p.int_status_id = 2 AND p.int_payment_method_id <> 6
               AND p.dtm_paid_at >= v_start AND p.dtm_paid_at < DATE_ADD(v_end, INTERVAL 1 DAY)) AS dec_collected_this_month,
           (SELECT IFNULL(SUM(p.dec_amount), 0) FROM t_payment p JOIN t_bill b ON b.int_bill_id = p.int_bill_id
             WHERE p.int_payment_method_id = 6 AND p.int_status_id = 2
               AND b.dt_period_month BETWEEN v_start AND v_end)                                 AS dec_from_advance_this_month,
           (SELECT IFNULL(SUM(dec_total_amount - dec_paid_amount), 0) FROM t_bill
             WHERE int_status_id IN (2, 3, 5) AND dt_due_date < CURDATE())                      AS dec_overdue_amount,
           (SELECT COUNT(*) FROM t_bill WHERE int_status_id IN (2, 3, 5) AND dt_due_date < CURDATE()) AS int_overdue_bills,
           (SELECT COUNT(*) FROM t_bill WHERE dt_period_month BETWEEN v_start AND v_end
               AND int_status_id IN (4, 6))                                                     AS int_paid_bills_this_month,
           (SELECT COUNT(*) FROM t_bill WHERE dt_period_month BETWEEN v_start AND v_end
               AND int_status_id IN (2, 3, 5))                                                  AS int_unpaid_bills_this_month,
           
           (SELECT COUNT(*) FROM t_application WHERE int_status_id = 1)                         AS int_applications_pending,
           (SELECT COUNT(*) FROM t_application WHERE int_status_id = 2)                         AS int_applications_visit_scheduled,
           (SELECT COUNT(*) FROM t_application a WHERE a.int_status_id IN (1, 2) AND EXISTS
               (SELECT 1 FROM t_payment p WHERE p.int_application_id = a.int_application_id
                  AND p.int_payment_purpose_id = 2 AND p.int_status_id = 2))                    AS int_applications_ready_to_decide,
           (SELECT COUNT(*) FROM t_application a WHERE a.int_status_id IN (4, 5) AND EXISTS
               (SELECT 1 FROM t_payment p WHERE p.int_application_id = a.int_application_id
                  AND p.int_payment_purpose_id = 2 AND p.int_status_id = 2))                    AS int_refunds_due,
           
           (SELECT COUNT(*) FROM t_damage_request WHERE int_status_id IN (1, 2, 3, 5))          AS int_damage_open,
           (SELECT COUNT(*) FROM t_damage_request WHERE int_status_id IN (1, 2))                AS int_damage_awaiting_decision,
           
           (SELECT COUNT(*) FROM t_notification WHERE int_status_id = 1)                        AS int_notifications_queued,
           (SELECT COUNT(*) FROM t_notification WHERE int_status_id = 5)                        AS int_notifications_failed;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_DASHBOARD_TENANT` (IN `p_user_id` INT)   BEGIN
    SELECT usr.int_user_id, usr.vch_name AS vch_tenant_name,
           t.int_tenancy_id, t.int_unit_id, un.vch_code AS vch_unit_code, un.vch_name AS vch_unit_name,
           ts.vch_code AS vch_tenancy_status_code,
           t.dec_monthly_rent, t.dec_maintenance_charge, t.dec_advance_amount, t.int_advance_months,
           t.dt_start_date, t.dt_end_date, t.dt_notice_date, t.dt_move_out_date,
           (SELECT IFNULL(SUM(b.dec_total_amount - b.dec_paid_amount), 0) FROM t_bill b
              JOIN t_tenancy x ON x.int_tenancy_id = b.int_tenancy_id
             WHERE x.int_user_id = usr.int_user_id AND b.int_status_id IN (2, 3, 5)) AS dec_outstanding,
           (SELECT COUNT(*) FROM t_bill b JOIN t_tenancy x ON x.int_tenancy_id = b.int_tenancy_id
             WHERE x.int_user_id = usr.int_user_id AND b.int_status_id IN (2, 3, 5)
               AND b.dt_due_date < CURDATE()) AS int_overdue_bills,
           (SELECT b.int_bill_id FROM t_bill b JOIN t_tenancy x ON x.int_tenancy_id = b.int_tenancy_id
             WHERE x.int_user_id = usr.int_user_id AND b.int_status_id IN (2, 3, 5)
             ORDER BY b.dt_due_date, b.int_bill_id LIMIT 1) AS int_next_bill_id,
           (SELECT b.dt_due_date FROM t_bill b JOIN t_tenancy x ON x.int_tenancy_id = b.int_tenancy_id
             WHERE x.int_user_id = usr.int_user_id AND b.int_status_id IN (2, 3, 5)
             ORDER BY b.dt_due_date, b.int_bill_id LIMIT 1) AS dt_next_due_date,
           (SELECT b.dec_total_amount - b.dec_paid_amount FROM t_bill b JOIN t_tenancy x ON x.int_tenancy_id = b.int_tenancy_id
             WHERE x.int_user_id = usr.int_user_id AND b.int_status_id IN (2, 3, 5)
             ORDER BY b.dt_due_date, b.int_bill_id LIMIT 1) AS dec_next_due_amount,
           (SELECT COUNT(*) FROM t_notification n WHERE n.int_user_id = usr.int_user_id
               AND n.int_status_id IN (2, 3)) AS int_unread_notifications
      FROM t_user usr
      LEFT JOIN t_tenancy t ON t.int_tenancy_id =
           (SELECT MAX(t2.int_tenancy_id) FROM t_tenancy t2 WHERE t2.int_user_id = usr.int_user_id AND t2.int_status_id IN (1, 2))
      LEFT JOIN m_unit un ON un.int_unit_id = t.int_unit_id
      LEFT JOIN m_tenancy_status ts ON ts.int_tenancy_status_id = t.int_status_id
     WHERE usr.int_user_id = p_user_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_DASHBOARD_UPCOMING_MOVE_OUTS` (IN `p_days` INT, IN `p_limit` INT)   BEGIN
    IF p_days IS NULL OR p_days < 1 THEN SET p_days = 60; END IF;
    IF p_days > 365 THEN SET p_days = 365; END IF;
    IF p_limit IS NULL OR p_limit < 1 THEN SET p_limit = 5; END IF;
    IF p_limit > 50 THEN SET p_limit = 50; END IF;

    SELECT t.int_tenancy_id, u.vch_code AS vch_unit_code, u.vch_name AS vch_unit_name,
           tu.vch_name AS vch_tenant_name, tu.vch_phone AS vch_tenant_phone,
           t.dt_notice_date, t.dt_move_out_date, DATEDIFF(t.dt_move_out_date, CURDATE()) AS int_days_left
      FROM t_tenancy t
      JOIN m_unit u ON u.int_unit_id = t.int_unit_id
      JOIN t_user tu ON tu.int_user_id = t.int_user_id
     WHERE t.int_status_id IN (1, 2) AND t.dt_move_out_date IS NOT NULL
       AND t.dt_move_out_date <= DATE_ADD(CURDATE(), INTERVAL p_days DAY)
     ORDER BY t.dt_move_out_date, t.int_tenancy_id
     LIMIT p_limit;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_FLOOR_DELETE` (IN `p_floor_id` INT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno  INT DEFAULT 0;
    DECLARE v_active TINYINT;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';

    IF p_floor_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Floor id is required'; LEAVE proc;
    END IF;
    SELECT tny_is_active INTO v_active FROM m_floor WHERE int_floor_id = p_floor_id;
    IF v_active IS NULL THEN
        SET p_status_code = 2; SET p_message = 'Floor not found'; LEAVE proc;
    END IF;
    IF v_active = 0 THEN
        SET p_status_code = 1; SET p_message = 'Floor is already inactive'; LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM m_unit WHERE int_floor_id = p_floor_id AND tny_is_active = 1) THEN
        SET p_status_code = 3; SET p_message = 'Floor still has active units'; LEAVE proc;
    END IF;

    START TRANSACTION;
    UPDATE m_floor SET tny_is_active = 0 WHERE int_floor_id = p_floor_id;
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id)
    VALUES (p_actor_id, 'FLOOR_DELETE', 'FLOOR', p_floor_id);
    COMMIT;
    SET p_message = 'Floor deleted';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_FLOOR_DROPDOWN` ()   BEGIN
    SELECT int_floor_id, vch_name, tny_is_owner_occupied
      FROM m_floor
     WHERE tny_is_active = 1
     ORDER BY int_sort_order, int_floor_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_FLOOR_GET_ALL` (IN `p_page` INT, IN `p_size` INT, IN `p_search` VARCHAR(100), IN `p_include_inactive` TINYINT, OUT `p_total_rows` INT)   BEGIN
    DECLARE v_offset INT;
    DECLARE v_like   VARCHAR(110);

    IF p_page IS NULL OR p_page < 1 THEN SET p_page = 1; END IF;
    IF p_size IS NULL OR p_size < 1 THEN SET p_size = 20; END IF;
    IF p_size > 100 THEN SET p_size = 100; END IF;
    SET v_offset = (p_page - 1) * p_size;
    SET v_like = IF(p_search IS NULL OR TRIM(p_search) = '', NULL, CONCAT('%', TRIM(p_search), '%'));

    SELECT COUNT(*) INTO p_total_rows
      FROM m_floor f
     WHERE (IFNULL(p_include_inactive, 0) = 1 OR f.tny_is_active = 1)
       AND (v_like IS NULL OR f.vch_name LIKE v_like);

    SELECT f.int_floor_id, f.vch_name, f.int_sort_order, f.tny_is_owner_occupied, f.tny_is_active,
           (SELECT COUNT(*) FROM m_unit u WHERE u.int_floor_id = f.int_floor_id AND u.tny_is_active = 1) AS int_unit_count,
           f.dtm_created_at, f.dtm_updated_at
      FROM m_floor f
     WHERE (IFNULL(p_include_inactive, 0) = 1 OR f.tny_is_active = 1)
       AND (v_like IS NULL OR f.vch_name LIKE v_like)
     ORDER BY f.int_sort_order, f.int_floor_id
     LIMIT v_offset, p_size;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_FLOOR_GET_BY_ID` (IN `p_floor_id` INT)   BEGIN
    SELECT f.int_floor_id, f.vch_name, f.int_sort_order, f.tny_is_owner_occupied, f.tny_is_active,
           (SELECT COUNT(*) FROM m_unit u WHERE u.int_floor_id = f.int_floor_id AND u.tny_is_active = 1) AS int_unit_count,
           f.dtm_created_at, f.dtm_updated_at
      FROM m_floor f
     WHERE f.int_floor_id = p_floor_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_FLOOR_INSERT` (IN `p_name` VARCHAR(50), IN `p_sort_order` INT, IN `p_owner_occupied` TINYINT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_new_id` INT)   proc: BEGIN
    DECLARE v_errno INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR 1062
    BEGIN
        ROLLBACK;
        SET p_status_code = 1; SET p_message = 'Floor name already exists';
    END;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_new_id = NULL;
    SET p_name = TRIM(IFNULL(p_name, ''));

    IF p_name = '' OR CHAR_LENGTH(p_name) > 50 THEN
        SET p_status_code = 1; SET p_message = 'Floor name is required (max 50 characters)'; LEAVE proc;
    END IF;
    IF p_owner_occupied IS NOT NULL AND p_owner_occupied NOT IN (0, 1) THEN
        SET p_status_code = 1; SET p_message = 'Owner-occupied flag must be 0 or 1'; LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM m_floor WHERE vch_name = p_name) THEN
        SET p_status_code = 1; SET p_message = 'Floor name already exists'; LEAVE proc;
    END IF;

    START TRANSACTION;
    INSERT INTO m_floor (vch_name, int_sort_order, tny_is_owner_occupied)
    VALUES (p_name, IFNULL(p_sort_order, 0), IFNULL(p_owner_occupied, 0));
    SET p_new_id = LAST_INSERT_ID();
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'FLOOR_CREATE', 'FLOOR', p_new_id,
            JSON_OBJECT('name', p_name, 'sort', IFNULL(p_sort_order, 0), 'ownerOccupied', IFNULL(p_owner_occupied, 0)));
    COMMIT;
    SET p_message = 'Floor created';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_FLOOR_UPDATE` (IN `p_floor_id` INT, IN `p_name` VARCHAR(50), IN `p_sort_order` INT, IN `p_owner_occupied` TINYINT, IN `p_is_active` TINYINT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR 1062
    BEGIN
        ROLLBACK;
        SET p_status_code = 1; SET p_message = 'Floor name already exists';
    END;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    SET p_name = TRIM(IFNULL(p_name, ''));

    IF p_floor_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Floor id is required'; LEAVE proc;
    END IF;
    IF p_name = '' OR CHAR_LENGTH(p_name) > 50 THEN
        SET p_status_code = 1; SET p_message = 'Floor name is required (max 50 characters)'; LEAVE proc;
    END IF;
    IF (p_owner_occupied IS NOT NULL AND p_owner_occupied NOT IN (0, 1))
       OR (p_is_active IS NOT NULL AND p_is_active NOT IN (0, 1)) THEN
        SET p_status_code = 1; SET p_message = 'Flags must be 0 or 1'; LEAVE proc;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM m_floor WHERE int_floor_id = p_floor_id) THEN
        SET p_status_code = 2; SET p_message = 'Floor not found'; LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM m_floor WHERE vch_name = p_name AND int_floor_id <> p_floor_id) THEN
        SET p_status_code = 1; SET p_message = 'Floor name already exists'; LEAVE proc;
    END IF;
    IF p_is_active = 0
       AND EXISTS (SELECT 1 FROM m_unit WHERE int_floor_id = p_floor_id AND tny_is_active = 1) THEN
        SET p_status_code = 3; SET p_message = 'Floor still has active units'; LEAVE proc;
    END IF;

    START TRANSACTION;
    UPDATE m_floor
       SET vch_name = p_name,
           int_sort_order = IFNULL(p_sort_order, int_sort_order),
           tny_is_owner_occupied = IFNULL(p_owner_occupied, tny_is_owner_occupied),
           tny_is_active = IFNULL(p_is_active, tny_is_active)
     WHERE int_floor_id = p_floor_id;
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'FLOOR_UPDATE', 'FLOOR', p_floor_id,
            JSON_OBJECT('name', p_name, 'sort', p_sort_order, 'ownerOccupied', p_owner_occupied, 'active', p_is_active));
    COMMIT;
    SET p_message = 'Floor updated';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_MASTER_DELETE` (IN `p_master` VARCHAR(40), IN `p_id` INT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno INT DEFAULT 0;
    DECLARE v_table VARCHAR(64);
    DECLARE v_pk    VARCHAR(64);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    SET p_master = UPPER(TRIM(IFNULL(p_master, '')));

    IF UFN_MASTER_IS_VALID(p_master) = 0 THEN
        SET p_status_code = 1; SET p_message = 'Unknown master'; LEAVE proc;
    END IF;
    IF p_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Id is required'; LEAVE proc;
    END IF;
    IF UFN_MASTER_IS_EXTENSIBLE(p_master) = 0 THEN
        SET p_status_code = 3; SET p_message = 'This master is used by system logic and cannot be deleted'; LEAVE proc;
    END IF;

    SET v_table = CONCAT('m_', LOWER(p_master));
    SET v_pk    = CONCAT('int_', LOWER(p_master), '_id');
    SET @m_id = p_id;
    SET @m_sql = CONCAT('SELECT COUNT(*) INTO @m_cnt FROM ', v_table, ' WHERE ', v_pk, ' = ? AND tny_is_active = 1');
    PREPARE m_stmt FROM @m_sql;
    EXECUTE m_stmt USING @m_id;
    DEALLOCATE PREPARE m_stmt;
    IF @m_cnt = 0 THEN
        SET p_status_code = 2; SET p_message = 'Record not found or already inactive'; LEAVE proc;
    END IF;

    START TRANSACTION;
    SET @m_sql = CONCAT('UPDATE ', v_table, ' SET tny_is_active = 0 WHERE ', v_pk, ' = ?');
    PREPARE m_stmt FROM @m_sql;
    EXECUTE m_stmt USING @m_id;
    DEALLOCATE PREPARE m_stmt;
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id)
    VALUES (p_actor_id, 'MASTER_DELETE', p_master, p_id);
    COMMIT;
    SET p_message = 'Deleted';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_MASTER_DROPDOWN` (IN `p_master` VARCHAR(40))   BEGIN
    DECLARE v_table VARCHAR(64);
    DECLARE v_pk    VARCHAR(64);

    SET p_master = UPPER(TRIM(IFNULL(p_master, '')));
    IF UFN_MASTER_IS_VALID(p_master) = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Unknown master';
    END IF;
    SET v_table = CONCAT('m_', LOWER(p_master));
    SET v_pk    = CONCAT('int_', LOWER(p_master), '_id');

    SET @m_sql = CONCAT('SELECT ', v_pk, ' AS int_id, vch_code, vch_name, int_sort_order FROM ', v_table,
                        ' WHERE tny_is_active = 1 ORDER BY int_sort_order, ', v_pk);
    PREPARE m_stmt FROM @m_sql;
    EXECUTE m_stmt;
    DEALLOCATE PREPARE m_stmt;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_MASTER_GET_ALL` (IN `p_master` VARCHAR(40), IN `p_page` INT, IN `p_size` INT, IN `p_search` VARCHAR(100), IN `p_include_inactive` TINYINT, OUT `p_total_rows` INT)   BEGIN
    DECLARE v_table  VARCHAR(64);
    DECLARE v_pk     VARCHAR(64);
    DECLARE v_where  VARCHAR(300);
    DECLARE v_offset INT;

    SET p_master = UPPER(TRIM(IFNULL(p_master, '')));
    IF UFN_MASTER_IS_VALID(p_master) = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Unknown master';
    END IF;

    IF p_page IS NULL OR p_page < 1 THEN SET p_page = 1; END IF;
    IF p_size IS NULL OR p_size < 1 THEN SET p_size = 20; END IF;
    IF p_size > 100 THEN SET p_size = 100; END IF;
    SET v_offset = (p_page - 1) * p_size;

    SET v_table = CONCAT('m_', LOWER(p_master));
    SET v_pk    = CONCAT('int_', LOWER(p_master), '_id');
    SET v_where = ' WHERE (? = 1 OR tny_is_active = 1) AND (? IS NULL OR vch_code LIKE ? OR vch_name LIKE ?)';

    SET @m_inc  = IFNULL(p_include_inactive, 0);
    SET @m_like = IF(p_search IS NULL OR TRIM(p_search) = '', NULL, CONCAT('%', TRIM(p_search), '%'));
    SET @m_off  = v_offset;
    SET @m_size = p_size;

    SET @m_sql = CONCAT('SELECT COUNT(*) INTO @m_total FROM ', v_table, v_where);
    PREPARE m_stmt FROM @m_sql;
    EXECUTE m_stmt USING @m_inc, @m_like, @m_like, @m_like;
    DEALLOCATE PREPARE m_stmt;
    SET p_total_rows = @m_total;

    SET @m_sql = CONCAT('SELECT ', v_pk, ' AS int_id, vch_code, vch_name, int_sort_order, tny_is_active, dtm_created_at, dtm_updated_at FROM ',
                        v_table, v_where, ' ORDER BY int_sort_order, ', v_pk, ' LIMIT ?, ?');
    PREPARE m_stmt FROM @m_sql;
    EXECUTE m_stmt USING @m_inc, @m_like, @m_like, @m_like, @m_off, @m_size;
    DEALLOCATE PREPARE m_stmt;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_MASTER_GET_BY_ID` (IN `p_master` VARCHAR(40), IN `p_id` INT)   BEGIN
    DECLARE v_table VARCHAR(64);
    DECLARE v_pk    VARCHAR(64);

    SET p_master = UPPER(TRIM(IFNULL(p_master, '')));
    IF UFN_MASTER_IS_VALID(p_master) = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Unknown master';
    END IF;
    SET v_table = CONCAT('m_', LOWER(p_master));
    SET v_pk    = CONCAT('int_', LOWER(p_master), '_id');

    SET @m_id  = p_id;
    SET @m_sql = CONCAT('SELECT ', v_pk, ' AS int_id, vch_code, vch_name, int_sort_order, tny_is_active, dtm_created_at, dtm_updated_at FROM ',
                        v_table, ' WHERE ', v_pk, ' = ?');
    PREPARE m_stmt FROM @m_sql;
    EXECUTE m_stmt USING @m_id;
    DEALLOCATE PREPARE m_stmt;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_MASTER_INSERT` (IN `p_master` VARCHAR(40), IN `p_code` VARCHAR(30), IN `p_name` VARCHAR(100), IN `p_sort_order` INT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_new_id` INT)   proc: BEGIN
    DECLARE v_errno INT DEFAULT 0;
    DECLARE v_table VARCHAR(64);

    DECLARE EXIT HANDLER FOR 1062
    BEGIN
        ROLLBACK;
        SET p_status_code = 1; SET p_message = 'Code already exists';
    END;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_new_id = NULL;

    SET p_master = UPPER(TRIM(IFNULL(p_master, '')));
    SET p_code   = UPPER(TRIM(IFNULL(p_code, '')));
    SET p_name   = TRIM(IFNULL(p_name, ''));

    IF UFN_MASTER_IS_VALID(p_master) = 0 THEN
        SET p_status_code = 1; SET p_message = 'Unknown master'; LEAVE proc;
    END IF;
    IF UFN_MASTER_IS_EXTENSIBLE(p_master) = 0 THEN
        SET p_status_code = 3; SET p_message = 'New rows cannot be added to this master'; LEAVE proc;
    END IF;
    IF p_code NOT REGEXP '^[A-Z][A-Z0-9_]{1,29}$' THEN
        SET p_status_code = 1; SET p_message = 'Code must be 2-30 chars: A-Z, 0-9, underscore, starting with a letter'; LEAVE proc;
    END IF;
    IF p_name = '' OR CHAR_LENGTH(p_name) > 100 THEN
        SET p_status_code = 1; SET p_message = 'Name is required (max 100 characters)'; LEAVE proc;
    END IF;

    SET v_table = CONCAT('m_', LOWER(p_master));
    SET @m_code = p_code;
    SET @m_sql = CONCAT('SELECT COUNT(*) INTO @m_cnt FROM ', v_table, ' WHERE vch_code = ?');
    PREPARE m_stmt FROM @m_sql;
    EXECUTE m_stmt USING @m_code;
    DEALLOCATE PREPARE m_stmt;
    IF @m_cnt > 0 THEN
        SET p_status_code = 1; SET p_message = 'Code already exists'; LEAVE proc;
    END IF;

    SET @m_name = p_name;
    SET @m_sort = IFNULL(p_sort_order, 0);

    START TRANSACTION;
    SET @m_sql = CONCAT('INSERT INTO ', v_table, ' (vch_code, vch_name, int_sort_order) VALUES (?, ?, ?)');
    PREPARE m_stmt FROM @m_sql;
    EXECUTE m_stmt USING @m_code, @m_name, @m_sort;
    DEALLOCATE PREPARE m_stmt;
    SET p_new_id = LAST_INSERT_ID();

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'MASTER_CREATE', p_master, p_new_id,
            JSON_OBJECT('code', p_code, 'name', p_name, 'sort', @m_sort));
    COMMIT;
    SET p_message = 'Created';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_MASTER_UPDATE` (IN `p_master` VARCHAR(40), IN `p_id` INT, IN `p_name` VARCHAR(100), IN `p_sort_order` INT, IN `p_is_active` TINYINT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno INT DEFAULT 0;
    DECLARE v_table VARCHAR(64);
    DECLARE v_pk    VARCHAR(64);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';

    SET p_master = UPPER(TRIM(IFNULL(p_master, '')));
    SET p_name   = TRIM(IFNULL(p_name, ''));

    IF UFN_MASTER_IS_VALID(p_master) = 0 THEN
        SET p_status_code = 1; SET p_message = 'Unknown master'; LEAVE proc;
    END IF;
    IF p_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Id is required'; LEAVE proc;
    END IF;
    IF p_name = '' OR CHAR_LENGTH(p_name) > 100 THEN
        SET p_status_code = 1; SET p_message = 'Name is required (max 100 characters)'; LEAVE proc;
    END IF;
    IF p_is_active IS NOT NULL AND p_is_active NOT IN (0, 1) THEN
        SET p_status_code = 1; SET p_message = 'Active flag must be 0 or 1'; LEAVE proc;
    END IF;
    IF p_is_active = 0 AND UFN_MASTER_IS_EXTENSIBLE(p_master) = 0 THEN
        SET p_status_code = 3; SET p_message = 'This master is used by system logic and cannot be deactivated'; LEAVE proc;
    END IF;

    SET v_table = CONCAT('m_', LOWER(p_master));
    SET v_pk    = CONCAT('int_', LOWER(p_master), '_id');
    SET @m_id = p_id;
    SET @m_sql = CONCAT('SELECT COUNT(*) INTO @m_cnt FROM ', v_table, ' WHERE ', v_pk, ' = ?');
    PREPARE m_stmt FROM @m_sql;
    EXECUTE m_stmt USING @m_id;
    DEALLOCATE PREPARE m_stmt;
    IF @m_cnt = 0 THEN
        SET p_status_code = 2; SET p_message = 'Record not found'; LEAVE proc;
    END IF;

    SET @m_name   = p_name;
    SET @m_sort   = p_sort_order;
    SET @m_active = p_is_active;

    START TRANSACTION;
    SET @m_sql = CONCAT('UPDATE ', v_table,
                        ' SET vch_name = ?, int_sort_order = IFNULL(?, int_sort_order),',
                        ' tny_is_active = IFNULL(?, tny_is_active) WHERE ', v_pk, ' = ?');
    PREPARE m_stmt FROM @m_sql;
    EXECUTE m_stmt USING @m_name, @m_sort, @m_active, @m_id;
    DEALLOCATE PREPARE m_stmt;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'MASTER_UPDATE', p_master, p_id,
            JSON_OBJECT('name', p_name, 'sort', p_sort_order, 'active', p_is_active));
    COMMIT;
    SET p_message = 'Updated';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_NOTIFICATION_CLAIM` (IN `p_limit` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_token` VARCHAR(40))   BEGIN
    DECLARE v_errno INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    IF p_limit IS NULL OR p_limit < 1 THEN SET p_limit = 20; END IF;
    IF p_limit > 200 THEN SET p_limit = 200; END IF;
    SET p_token = CONCAT('CLAIM-', UUID_SHORT());

    START TRANSACTION;
    
    UPDATE t_notification SET vch_provider_message_id = NULL, dtm_sent_at = NULL
     WHERE int_status_id = 1 AND vch_provider_message_id LIKE 'CLAIM-%'
       AND dtm_sent_at < DATE_SUB(NOW(), INTERVAL 10 MINUTE);
    UPDATE t_notification SET vch_provider_message_id = p_token, dtm_sent_at = NOW()
     WHERE int_status_id = 1 AND vch_provider_message_id IS NULL
     ORDER BY bint_notification_id
     LIMIT p_limit;
    COMMIT;

    SELECT n.bint_notification_id, n.int_user_id, u.vch_name AS vch_user_name, n.vch_phone,
           t.vch_code AS vch_template_code, t.txt_body, t.jsn_variables, n.jsn_payload,
           n.int_notification_channel_id, c.vch_code AS vch_channel_code,
           n.vch_ref_type, n.int_ref_id, n.int_status_id, s.vch_code AS vch_status_code, s.vch_name AS vch_status_name,
           n.vch_provider_message_id, n.txt_error, n.dtm_sent_at, n.dtm_created_at,
           IF(n.int_user_id IS NULL, 1, IFNULL(u.tny_whatsapp_opt_in, 1)) AS tny_opt_in
      FROM t_notification n
      LEFT JOIN m_notification_template t ON t.int_notification_template_id = n.int_notification_template_id
      JOIN m_notification_channel c ON c.int_notification_channel_id = n.int_notification_channel_id
      JOIN m_notification_status s ON s.int_notification_status_id = n.int_status_id
      LEFT JOIN t_user u ON u.int_user_id = n.int_user_id
     WHERE n.vch_provider_message_id = p_token
     ORDER BY n.bint_notification_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_NOTIFICATION_GET_ALL` (IN `p_page` INT, IN `p_size` INT, IN `p_search` VARCHAR(100), IN `p_status_id` INT, IN `p_channel_id` INT, IN `p_template_code` VARCHAR(50), IN `p_user_id` INT, IN `p_ref_type` VARCHAR(30), IN `p_from_date` DATE, IN `p_to_date` DATE, OUT `p_total_rows` INT)   BEGIN
    DECLARE v_offset INT;
    DECLARE v_like   VARCHAR(110);

    IF p_page IS NULL OR p_page < 1 THEN SET p_page = 1; END IF;
    IF p_size IS NULL OR p_size < 1 THEN SET p_size = 20; END IF;
    IF p_size > 100 THEN SET p_size = 100; END IF;
    SET v_offset = (p_page - 1) * p_size;
    SET v_like = IF(p_search IS NULL OR TRIM(p_search) = '', NULL, CONCAT('%', TRIM(p_search), '%'));
    SET p_template_code = NULLIF(UPPER(TRIM(p_template_code)), '');
    SET p_ref_type      = NULLIF(UPPER(TRIM(p_ref_type)), '');

    SELECT SQL_CALC_FOUND_ROWS
           n.bint_notification_id, n.int_user_id, u.vch_name AS vch_user_name, n.vch_phone,
           t.vch_code AS vch_template_code, t.txt_body, t.jsn_variables, n.jsn_payload,
           n.int_notification_channel_id, c.vch_code AS vch_channel_code,
           n.vch_ref_type, n.int_ref_id, n.int_status_id, s.vch_code AS vch_status_code, s.vch_name AS vch_status_name,
           n.vch_provider_message_id, n.txt_error, n.dtm_sent_at, n.dtm_created_at,
           IF(n.int_user_id IS NULL, 1, IFNULL(u.tny_whatsapp_opt_in, 1)) AS tny_opt_in
      FROM t_notification n
      LEFT JOIN m_notification_template t ON t.int_notification_template_id = n.int_notification_template_id
      JOIN m_notification_channel c ON c.int_notification_channel_id = n.int_notification_channel_id
      JOIN m_notification_status s ON s.int_notification_status_id = n.int_status_id
      LEFT JOIN t_user u ON u.int_user_id = n.int_user_id
     WHERE (p_status_id     IS NULL OR n.int_status_id = p_status_id)
       AND (p_channel_id    IS NULL OR n.int_notification_channel_id = p_channel_id)
       AND (p_template_code IS NULL OR t.vch_code = p_template_code)
       AND (p_user_id       IS NULL OR n.int_user_id = p_user_id)
       AND (p_ref_type      IS NULL OR n.vch_ref_type = p_ref_type)
       AND (p_from_date     IS NULL OR n.dtm_created_at >= p_from_date)
       AND (p_to_date       IS NULL OR n.dtm_created_at <  DATE_ADD(p_to_date, INTERVAL 1 DAY))
       AND (v_like IS NULL OR n.vch_phone LIKE v_like OR u.vch_name LIKE v_like OR t.vch_code LIKE v_like
            OR n.vch_ref_type LIKE v_like OR n.jsn_payload LIKE v_like)
     ORDER BY n.bint_notification_id DESC
     LIMIT v_offset, p_size;

    SELECT FOUND_ROWS() INTO p_total_rows;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_NOTIFICATION_GET_BY_ID` (IN `p_id` BIGINT)   BEGIN
    SELECT n.bint_notification_id, n.int_user_id, u.vch_name AS vch_user_name, n.vch_phone,
           t.vch_code AS vch_template_code, t.txt_body, t.jsn_variables, n.jsn_payload,
           n.int_notification_channel_id, c.vch_code AS vch_channel_code,
           n.vch_ref_type, n.int_ref_id, n.int_status_id, s.vch_code AS vch_status_code, s.vch_name AS vch_status_name,
           n.vch_provider_message_id, n.txt_error, n.dtm_sent_at, n.dtm_created_at,
           IF(n.int_user_id IS NULL, 1, IFNULL(u.tny_whatsapp_opt_in, 1)) AS tny_opt_in
      FROM t_notification n
      LEFT JOIN m_notification_template t ON t.int_notification_template_id = n.int_notification_template_id
      JOIN m_notification_channel c ON c.int_notification_channel_id = n.int_notification_channel_id
      JOIN m_notification_status s ON s.int_notification_status_id = n.int_status_id
      LEFT JOIN t_user u ON u.int_user_id = n.int_user_id
     WHERE n.bint_notification_id = p_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_NOTIFICATION_GET_MINE` (IN `p_user_id` INT, IN `p_page` INT, IN `p_size` INT, IN `p_unread_only` TINYINT, OUT `p_total_rows` INT, OUT `p_unread` INT)   BEGIN
    DECLARE v_offset INT;

    IF p_page IS NULL OR p_page < 1 THEN SET p_page = 1; END IF;
    IF p_size IS NULL OR p_size < 1 THEN SET p_size = 20; END IF;
    IF p_size > 100 THEN SET p_size = 100; END IF;
    SET v_offset = (p_page - 1) * p_size;

    SELECT COUNT(*) INTO p_unread FROM t_notification
     WHERE int_user_id = p_user_id AND int_status_id IN (2, 3);

    SELECT SQL_CALC_FOUND_ROWS
           n.bint_notification_id, n.int_user_id, u.vch_name AS vch_user_name, n.vch_phone,
           t.vch_code AS vch_template_code, t.txt_body, t.jsn_variables, n.jsn_payload,
           n.int_notification_channel_id, c.vch_code AS vch_channel_code,
           n.vch_ref_type, n.int_ref_id, n.int_status_id, s.vch_code AS vch_status_code, s.vch_name AS vch_status_name,
           n.vch_provider_message_id, n.txt_error, n.dtm_sent_at, n.dtm_created_at,
           1 AS tny_opt_in
      FROM t_notification n
      LEFT JOIN m_notification_template t ON t.int_notification_template_id = n.int_notification_template_id
      JOIN m_notification_channel c ON c.int_notification_channel_id = n.int_notification_channel_id
      JOIN m_notification_status s ON s.int_notification_status_id = n.int_status_id
      LEFT JOIN t_user u ON u.int_user_id = n.int_user_id
     WHERE n.int_user_id = p_user_id
       AND n.int_status_id IN (2, 3, 4)
       AND (IFNULL(p_unread_only, 0) = 0 OR n.int_status_id IN (2, 3))
     ORDER BY n.bint_notification_id DESC
     LIMIT v_offset, p_size;

    SELECT FOUND_ROWS() INTO p_total_rows;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_NOTIFICATION_MARK_ALL_READ` (IN `p_user_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_count` INT)   proc: BEGIN
    DECLARE v_errno INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_count = 0;
    IF p_user_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'User is required'; LEAVE proc;
    END IF;

    START TRANSACTION;
    UPDATE t_notification SET int_status_id = 4 WHERE int_user_id = p_user_id AND int_status_id IN (2, 3);
    SET p_count = ROW_COUNT();
    COMMIT;
    SET p_message = CONCAT(p_count, ' notification(s) marked as read');
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_NOTIFICATION_MARK_FAILED` (IN `p_id` BIGINT, IN `p_error` TEXT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno INT DEFAULT 0;
    DECLARE v_rows  INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    IF p_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Notification id is required'; LEAVE proc;
    END IF;

    START TRANSACTION;
    UPDATE t_notification
       SET int_status_id = 5, txt_error = LEFT(IFNULL(NULLIF(TRIM(p_error), ''), 'Unknown error'), 2000)
     WHERE bint_notification_id = p_id AND int_status_id = 1;
    SET v_rows = ROW_COUNT();
    COMMIT;
    IF v_rows = 0 THEN
        SET p_status_code = 3; SET p_message = 'The notification is not waiting to be sent';
    END IF;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_NOTIFICATION_MARK_READ` (IN `p_id` BIGINT, IN `p_user_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno  INT DEFAULT 0;
    DECLARE v_status INT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    IF p_id IS NULL OR p_user_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Notification and user are required'; LEAVE proc;
    END IF;

    SELECT int_status_id INTO v_status FROM t_notification
     WHERE bint_notification_id = p_id AND int_user_id = p_user_id;
    IF v_status IS NULL OR v_status NOT IN (2, 3, 4) THEN
        SET p_status_code = 2; SET p_message = 'Notification not found'; LEAVE proc;
    END IF;
    IF v_status = 4 THEN
        SET p_message = 'Already read'; LEAVE proc;
    END IF;

    START TRANSACTION;
    UPDATE t_notification SET int_status_id = 4 WHERE bint_notification_id = p_id AND int_user_id = p_user_id;
    COMMIT;
    SET p_message = 'Marked as read';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_NOTIFICATION_MARK_SENT` (IN `p_id` BIGINT, IN `p_provider_message_id` VARCHAR(100), OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno INT DEFAULT 0;
    DECLARE v_rows  INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    SET p_provider_message_id = NULLIF(TRIM(p_provider_message_id), '');
    IF p_id IS NULL OR p_provider_message_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Notification id and provider message id are required'; LEAVE proc;
    END IF;

    START TRANSACTION;
    UPDATE t_notification
       SET int_status_id = 2, vch_provider_message_id = LEFT(p_provider_message_id, 100),
           dtm_sent_at = NOW(), txt_error = NULL
     WHERE bint_notification_id = p_id AND int_status_id = 1;
    SET v_rows = ROW_COUNT();
    COMMIT;
    IF v_rows = 0 THEN
        SET p_status_code = 3; SET p_message = 'The notification is not waiting to be sent';
    END IF;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_NOTIFICATION_RETRY` (IN `p_id` BIGINT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno  INT DEFAULT 0;
    DECLARE v_status INT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    IF p_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Notification id is required'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;

    START TRANSACTION;
    SELECT int_status_id INTO v_status FROM t_notification WHERE bint_notification_id = p_id FOR UPDATE;
    IF v_status IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Notification not found'; LEAVE proc;
    END IF;
    IF v_status <> 5 THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'Only a failed notification can be retried'; LEAVE proc;
    END IF;
    UPDATE t_notification SET int_status_id = 1, txt_error = NULL, vch_provider_message_id = NULL, dtm_sent_at = NULL
     WHERE bint_notification_id = p_id;
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id)
    VALUES (p_actor_id, 'NOTIFICATION_RETRY', 'NOTIFICATION', p_id);
    COMMIT;
    SET p_message = 'Notification queued again';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_NOTIFICATION_RETRY_FAILED` (IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_count` INT)   proc: BEGIN
    DECLARE v_errno INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_count = 0;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;

    START TRANSACTION;
    UPDATE t_notification SET int_status_id = 1, txt_error = NULL, vch_provider_message_id = NULL, dtm_sent_at = NULL
     WHERE int_status_id = 5 AND dtm_created_at > DATE_SUB(NOW(), INTERVAL 7 DAY);
    SET p_count = ROW_COUNT();
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, jsn_after)
    VALUES (p_actor_id, 'NOTIFICATION_RETRY_ALL', 'NOTIFICATION', JSON_OBJECT('count', p_count));
    COMMIT;
    SET p_message = CONCAT(p_count, ' failed notification(s) queued again');
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_NOTIFICATION_SUMMARY` ()   BEGIN
    SELECT COUNT(*) AS int_total,
           IFNULL(SUM(int_status_id = 1), 0) AS int_queued,
           IFNULL(SUM(int_status_id = 2), 0) AS int_sent,
           IFNULL(SUM(int_status_id = 3), 0) AS int_delivered,
           IFNULL(SUM(int_status_id = 4), 0) AS int_read,
           IFNULL(SUM(int_status_id = 5), 0) AS int_failed
      FROM t_notification;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_OTP_CONSUME` (IN `p_otp_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno INT DEFAULT 0;
    DECLARE v_rows  INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';

    START TRANSACTION;
    UPDATE t_otp SET dtm_used_at = NOW()
     WHERE int_otp_id = p_otp_id AND dtm_used_at IS NULL AND dtm_expires_at > NOW();
    SET v_rows = ROW_COUNT();
    COMMIT;

    IF v_rows = 0 THEN
        SET p_status_code = 3; SET p_message = 'OTP already used or expired';
    END IF;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_OTP_CREATE` (IN `p_phone` VARCHAR(20), IN `p_code_hash` VARCHAR(255), IN `p_purpose` VARCHAR(20), IN `p_valid_minutes` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_new_id` INT)   proc: BEGIN
    DECLARE v_errno  INT DEFAULT 0;
    DECLARE v_recent INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_new_id = NULL;

    SET p_phone   = TRIM(p_phone);
    SET p_purpose = UPPER(TRIM(IFNULL(p_purpose, 'LOGIN')));
    IF p_valid_minutes IS NULL OR p_valid_minutes < 1 THEN SET p_valid_minutes = 5; END IF;
    IF p_valid_minutes > 30 THEN SET p_valid_minutes = 30; END IF;

    IF p_phone IS NULL OR p_phone NOT REGEXP '^[0-9]{10,15}$' THEN
        SET p_status_code = 1; SET p_message = 'Phone must be 10 to 15 digits'; LEAVE proc;
    END IF;
    IF p_code_hash IS NULL OR TRIM(p_code_hash) = '' THEN
        SET p_status_code = 1; SET p_message = 'OTP hash is required'; LEAVE proc;
    END IF;
    IF p_purpose <> 'LOGIN' THEN
        SET p_status_code = 1; SET p_message = 'Unsupported OTP purpose'; LEAVE proc;
    END IF;

    IF NOT EXISTS (SELECT 1
                     FROM t_user u JOIN m_role r ON r.int_role_id = u.int_role_id
                    WHERE u.vch_phone = p_phone AND u.tny_is_active = 1 AND r.vch_code = 'TENANT') THEN
        SET p_status_code = 2; SET p_message = 'No active tenant account for this phone'; LEAVE proc;
    END IF;

    SELECT COUNT(*) INTO v_recent
      FROM t_otp
     WHERE vch_phone = p_phone AND vch_purpose = p_purpose
       AND dtm_created_at > DATE_SUB(NOW(), INTERVAL 10 MINUTE);
    IF v_recent >= 3 THEN
        SET p_status_code = 3; SET p_message = 'Too many OTP requests. Try again in a few minutes'; LEAVE proc;
    END IF;

    START TRANSACTION;
    UPDATE t_otp SET dtm_used_at = NOW()
     WHERE vch_phone = p_phone AND vch_purpose = p_purpose AND dtm_used_at IS NULL;
    INSERT INTO t_otp (vch_phone, vch_code_hash, vch_purpose, dtm_expires_at)
    VALUES (p_phone, p_code_hash, p_purpose, DATE_ADD(NOW(), INTERVAL p_valid_minutes MINUTE));
    SET p_new_id = LAST_INSERT_ID();
    COMMIT;
    SET p_message = 'OTP stored';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_OTP_GET_ACTIVE` (IN `p_phone` VARCHAR(20), IN `p_purpose` VARCHAR(20))   BEGIN
    SELECT int_otp_id, vch_code_hash, int_attempts, dtm_expires_at
      FROM t_otp
     WHERE vch_phone = TRIM(p_phone)
       AND vch_purpose = UPPER(TRIM(IFNULL(p_purpose, 'LOGIN')))
       AND dtm_used_at IS NULL
       AND dtm_expires_at > NOW()
       AND int_attempts < 5
     ORDER BY int_otp_id DESC
     LIMIT 1;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_OTP_REGISTER_FAILURE` (IN `p_otp_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno INT DEFAULT 0;
    DECLARE v_rows  INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';

    START TRANSACTION;
    UPDATE t_otp
       SET int_attempts = int_attempts + 1,
           dtm_used_at  = IF(int_attempts + 1 >= 5, NOW(), dtm_used_at)
     WHERE int_otp_id = p_otp_id AND dtm_used_at IS NULL;
    SET v_rows = ROW_COUNT();
    COMMIT;

    IF v_rows = 0 THEN
        SET p_status_code = 2; SET p_message = 'OTP not found or already closed';
    END IF;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_PAGE_ACKNOWLEDGE` (IN `p_slug` VARCHAR(50), IN `p_user_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno INT DEFAULT 0;
    DECLARE v_page  INT DEFAULT NULL;
    DECLARE v_ver   INT DEFAULT NULL;
    DECLARE v_rows  INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    SET p_slug = LOWER(TRIM(IFNULL(p_slug, '')));

    IF p_user_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_user_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;

    SELECT int_page_id, int_version INTO v_page, v_ver
      FROM t_page WHERE vch_slug = p_slug AND tny_is_current = 1 AND tny_is_published = 1;
    IF v_page IS NULL THEN
        SET p_status_code = 2; SET p_message = 'Page not found'; LEAVE proc;
    END IF;

    START TRANSACTION;
    INSERT IGNORE INTO t_page_acknowledgement (int_page_id, int_user_id) VALUES (v_page, p_user_id);
    SET v_rows = ROW_COUNT();
    IF v_rows = 1 THEN
        INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
        VALUES (p_user_id, 'PAGE_ACKNOWLEDGE', 'PAGE', v_page, JSON_OBJECT('slug', p_slug, 'version', v_ver));
    END IF;
    COMMIT;
    SET p_message = IF(v_rows = 1, CONCAT('Thank you. You acknowledged version ', v_ver),
                       CONCAT('You had already acknowledged version ', v_ver));
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_PAGE_ACK_STATUS` (IN `p_slug` VARCHAR(50))   BEGIN
    DECLARE v_page INT DEFAULT NULL;
    SELECT int_page_id INTO v_page FROM t_page WHERE vch_slug = LOWER(TRIM(p_slug)) AND tny_is_current = 1;
    SELECT u.int_user_id, u.vch_name, u.vch_phone,
           (SELECT GROUP_CONCAT(DISTINCT un.vch_name ORDER BY un.vch_name SEPARATOR ', ')
              FROM t_tenancy t JOIN m_unit un ON un.int_unit_id = t.int_unit_id
             WHERE t.int_user_id = u.int_user_id AND t.int_status_id IN (1, 2)) AS vch_units,
           a.dtm_acknowledged_at
      FROM t_user u
      JOIN m_role r ON r.int_role_id = u.int_role_id AND r.vch_code = 'TENANT'
      LEFT JOIN t_page_acknowledgement a ON a.int_user_id = u.int_user_id AND a.int_page_id = v_page
     WHERE u.tny_is_active = 1
       AND EXISTS (SELECT 1 FROM t_tenancy t WHERE t.int_user_id = u.int_user_id AND t.int_status_id IN (1, 2))
     ORDER BY IF(a.dtm_acknowledged_at IS NULL, 0, 1), u.vch_name;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_PAGE_GET_ALL` (IN `p_only_published` TINYINT, IN `p_user_id` INT)   BEGIN
    SELECT p.int_page_id, LOWER(p.vch_slug) AS vch_slug, p.vch_title, p.int_version, p.tny_is_published, p.int_updated_by,
           u.vch_name AS vch_updated_by_name, p.dtm_created_at, p.dtm_updated_at,
           IF(p_user_id IS NULL, NULL,
              (SELECT a.dtm_acknowledged_at FROM t_page_acknowledgement a
                WHERE a.int_page_id = p.int_page_id AND a.int_user_id = p_user_id)) AS dtm_acknowledged_at,
           (SELECT COUNT(*) FROM t_page_acknowledgement a WHERE a.int_page_id = p.int_page_id) AS int_ack_count
      FROM t_page p
      LEFT JOIN t_user u ON u.int_user_id = p.int_updated_by
     WHERE p.tny_is_current = 1 AND (IFNULL(p_only_published, 0) = 0 OR p.tny_is_published = 1)
     ORDER BY p.vch_slug;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_PAGE_GET_BY_SLUG` (IN `p_slug` VARCHAR(50), IN `p_version` INT, IN `p_only_published` TINYINT, IN `p_user_id` INT)   BEGIN
    SELECT p.int_page_id, LOWER(p.vch_slug) AS vch_slug, p.vch_title, p.txt_body, p.int_version, p.tny_is_current, p.tny_is_published,
           p.int_updated_by, u.vch_name AS vch_updated_by_name, p.dtm_created_at, p.dtm_updated_at,
           IF(p_user_id IS NULL, NULL,
              (SELECT a.dtm_acknowledged_at FROM t_page_acknowledgement a
                WHERE a.int_page_id = p.int_page_id AND a.int_user_id = p_user_id)) AS dtm_acknowledged_at,
           (SELECT COUNT(*) FROM t_page_acknowledgement a WHERE a.int_page_id = p.int_page_id) AS int_ack_count
      FROM t_page p
      LEFT JOIN t_user u ON u.int_user_id = p.int_updated_by
     WHERE p.vch_slug = LOWER(TRIM(p_slug))
       AND ((p_version IS NULL AND p.tny_is_current = 1) OR p.int_version = p_version)
       AND (IFNULL(p_only_published, 0) = 0 OR (p.tny_is_published = 1 AND p.tny_is_current = 1));
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_PAGE_SAVE` (IN `p_slug` VARCHAR(50), IN `p_title` VARCHAR(200), IN `p_body` LONGTEXT, IN `p_published` TINYINT, IN `p_notify` TINYINT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_version` INT)   proc: BEGIN
    DECLARE v_errno   INT DEFAULT 0;
    DECLARE v_cur_id  INT DEFAULT NULL;
    DECLARE v_cur_ver INT DEFAULT NULL;
    DECLARE v_title   VARCHAR(200) DEFAULT NULL;
    DECLARE v_body    LONGTEXT DEFAULT NULL;
    DECLARE v_pub     TINYINT DEFAULT NULL;
    DECLARE v_next    INT DEFAULT 1;
    DECLARE v_queued  INT DEFAULT 0;
    DECLARE v_lock    VARCHAR(80) DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        DO RELEASE_LOCK(v_lock);
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_version = NULL;
    SET p_slug  = LOWER(TRIM(IFNULL(p_slug, '')));
    SET p_title = NULLIF(TRIM(p_title), '');
    SET p_body  = NULLIF(TRIM(p_body), '');
    SET p_published = IFNULL(p_published, 1);
    SET p_notify = IFNULL(p_notify, 0);

    IF p_slug NOT REGEXP '^[a-z0-9][a-z0-9-]{1,49}$' THEN
        SET p_status_code = 1; SET p_message = 'The page name (slug) can have only a-z, 0-9 and dashes (2 to 50 characters)'; LEAVE proc;
    END IF;
    IF p_title IS NULL OR CHAR_LENGTH(p_title) < 3 OR CHAR_LENGTH(p_title) > 200 THEN
        SET p_status_code = 1; SET p_message = 'The title is required (3 to 200 characters)'; LEAVE proc;
    END IF;
    IF p_body IS NULL OR CHAR_LENGTH(p_body) < 5 OR CHAR_LENGTH(p_body) > 100000 THEN
        SET p_status_code = 1; SET p_message = 'The page text is required (5 to 100000 characters)'; LEAVE proc;
    END IF;
    IF p_published NOT IN (0, 1) OR p_notify NOT IN (0, 1) THEN
        SET p_status_code = 1; SET p_message = 'published and notify must be true or false'; LEAVE proc;
    END IF;
    IF p_notify = 1 AND p_slug <> 'rules' THEN
        SET p_status_code = 1; SET p_message = 'Only the rules page can notify the tenants'; LEAVE proc;
    END IF;
    IF p_notify = 1 AND p_published = 0 THEN
        SET p_status_code = 1; SET p_message = 'An unpublished page cannot notify the tenants'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;

    
    
    SET v_lock = CONCAT('page-save-', p_slug);
    IF GET_LOCK(v_lock, 10) <> 1 THEN
        SET v_lock = NULL;
        SET p_status_code = 3; SET p_message = 'This page is being saved right now. Try again in a moment'; LEAVE proc;
    END IF;

    main: BEGIN
        START TRANSACTION;
        
        SELECT int_page_id, int_version, vch_title, txt_body, tny_is_published
          INTO v_cur_id, v_cur_ver, v_title, v_body, v_pub
          FROM t_page WHERE vch_slug = p_slug AND tny_is_current = 1 FOR UPDATE;

        IF v_cur_id IS NOT NULL AND v_title = p_title AND v_body = p_body AND v_pub = p_published THEN
            ROLLBACK;
            SET p_version = v_cur_ver; SET p_message = 'Nothing was changed'; LEAVE main;
        END IF;

        SELECT IFNULL(MAX(int_version), 0) + 1 INTO v_next FROM t_page WHERE vch_slug = p_slug;
        IF v_cur_id IS NOT NULL THEN
            UPDATE t_page SET tny_is_current = 0 WHERE int_page_id = v_cur_id;
        END IF;
        INSERT INTO t_page (vch_slug, vch_title, txt_body, int_version, tny_is_current, tny_is_published, int_updated_by)
        VALUES (p_slug, p_title, p_body, v_next, 1, p_published, p_actor_id);

        IF p_notify = 1 THEN
            INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id, int_notification_channel_id,
                                        jsn_payload, vch_ref_type, int_ref_id, int_status_id)
            SELECT u.int_user_id, u.vch_phone, tp.int_notification_template_id, tp.int_notification_channel_id,
                   JSON_OBJECT(), 'PAGE', LAST_INSERT_ID(), 1
              FROM t_user u
              JOIN m_role r ON r.int_role_id = u.int_role_id AND r.vch_code = 'TENANT'
              JOIN m_notification_template tp ON tp.vch_code = 'RULES_UPDATED' AND tp.tny_is_active = 1
             WHERE u.tny_is_active = 1 AND u.tny_whatsapp_opt_in = 1
               AND EXISTS (SELECT 1 FROM t_tenancy t WHERE t.int_user_id = u.int_user_id AND t.int_status_id IN (1, 2));
            SET v_queued = ROW_COUNT();
        END IF;

        INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
        VALUES (p_actor_id, 'PAGE_SAVE', 'PAGE', NULL,
                JSON_OBJECT('slug', p_slug, 'version', v_next, 'published', p_published = 1, 'notified', v_queued));
        COMMIT;

        SET p_version = v_next;
        SET p_message = CONCAT(IF(v_cur_id IS NULL, 'Page created', CONCAT('Saved as version ', v_next)),
                               IF(p_published = 1, '' , ' (not published)'),
                               IF(p_notify = 1, CONCAT('. ', v_queued, ' tenant(s) will be told'), ''));
    END main;

    DO RELEASE_LOCK(v_lock);
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_PAGE_VERSIONS_GET` (IN `p_slug` VARCHAR(50))   BEGIN
    SELECT p.int_page_id, LOWER(p.vch_slug) AS vch_slug, p.vch_title, p.int_version, p.tny_is_current, p.tny_is_published,
           CHAR_LENGTH(p.txt_body) AS int_body_length, p.int_updated_by, u.vch_name AS vch_updated_by_name,
           p.dtm_created_at, (SELECT COUNT(*) FROM t_page_acknowledgement a WHERE a.int_page_id = p.int_page_id) AS int_ack_count
      FROM t_page p
      LEFT JOIN t_user u ON u.int_user_id = p.int_updated_by
     WHERE p.vch_slug = LOWER(TRIM(p_slug))
     ORDER BY p.int_version DESC;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_PAYMENT_CONFIRM` (IN `p_payment_id` INT, IN `p_success` TINYINT, IN `p_method_id` INT, IN `p_gateway_payment_id` VARCHAR(100), IN `p_signature` VARCHAR(255), IN `p_raw_payload` LONGTEXT, IN `p_user_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_bill_id` INT)   proc: BEGIN
    DECLARE v_errno    INT DEFAULT 0;
    DECLARE v_pstatus  INT DEFAULT NULL;
    DECLARE v_amount   DECIMAL(10,2);
    DECLARE v_gwid     VARCHAR(100);
    DECLARE v_purpose  INT;
    DECLARE v_bstatus  INT;
    DECLARE v_total    DECIMAL(10,2);
    DECLARE v_paid     DECIMAL(10,2);
    DECLARE v_due      DATE;
    DECLARE v_owner    INT;
    DECLARE v_phone    VARCHAR(20);
    DECLARE v_optin    TINYINT;
    DECLARE v_no       VARCHAR(30);
    DECLARE v_period   DATE;
    DECLARE v_new      INT;
    DECLARE v_method   INT;

    DECLARE EXIT HANDLER FOR 1062
    BEGIN
        ROLLBACK;
        SET p_status_code = 3; SET p_message = 'This gateway payment id has already been used';
    END;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_bill_id = NULL;
    SET p_gateway_payment_id = NULLIF(TRIM(p_gateway_payment_id), '');
    SET p_signature          = NULLIF(TRIM(p_signature), '');

    IF p_payment_id IS NULL OR p_success IS NULL OR p_success NOT IN (0, 1) THEN
        SET p_status_code = 1; SET p_message = 'Payment id and a success flag (0 or 1) are required'; LEAVE proc;
    END IF;
    IF p_gateway_payment_id IS NOT NULL AND CHAR_LENGTH(p_gateway_payment_id) > 100 THEN
        SET p_status_code = 1; SET p_message = 'Gateway payment id is too long'; LEAVE proc;
    END IF;
    SET v_method = IF(p_method_id IS NOT NULL AND p_method_id IN (1, 2, 3, 7), p_method_id, 7);

    START TRANSACTION;
    SELECT p.int_status_id, p.dec_amount, p.vch_gateway_payment_id, p.int_payment_purpose_id, p.int_bill_id
      INTO v_pstatus, v_amount, v_gwid, v_purpose, p_bill_id
      FROM t_payment p WHERE p.int_payment_id = p_payment_id FOR UPDATE;
    IF v_pstatus IS NULL OR v_purpose <> 1 OR p_bill_id IS NULL THEN
        ROLLBACK; SET p_bill_id = NULL; SET p_status_code = 2; SET p_message = 'Payment not found'; LEAVE proc;
    END IF;

    SELECT b.int_status_id, b.dec_total_amount, b.dec_paid_amount, b.dt_due_date, b.vch_bill_no, b.dt_period_month,
           t.int_user_id, usr.vch_phone, usr.tny_whatsapp_opt_in
      INTO v_bstatus, v_total, v_paid, v_due, v_no, v_period, v_owner, v_phone, v_optin
      FROM t_bill b JOIN t_tenancy t ON t.int_tenancy_id = b.int_tenancy_id
                    JOIN t_user usr ON usr.int_user_id = t.int_user_id
     WHERE b.int_bill_id = p_bill_id FOR UPDATE;
    IF p_user_id IS NOT NULL AND v_owner <> p_user_id THEN
        ROLLBACK; SET p_bill_id = NULL; SET p_status_code = 2; SET p_message = 'Payment not found'; LEAVE proc;
    END IF;

    
    IF v_pstatus = 2 THEN
        ROLLBACK;
        IF p_success = 1 AND (p_gateway_payment_id IS NULL OR v_gwid IS NULL OR p_gateway_payment_id = v_gwid) THEN
            SET p_message = 'Payment was already confirmed';
        ELSE
            SET p_status_code = 3; SET p_message = 'This payment is already completed';
        END IF;
        LEAVE proc;
    END IF;
    IF v_pstatus <> 1 THEN
        ROLLBACK;
        IF p_success = 0 THEN
            SET p_message = 'Payment was already closed';
        ELSE
            SET p_status_code = 3; SET p_message = 'This payment order is closed. Start a new payment';
        END IF;
        LEAVE proc;
    END IF;

    IF p_success = 0 THEN
        UPDATE t_payment SET int_status_id = 3, vch_gateway_payment_id = p_gateway_payment_id,
               vch_gateway_signature = p_signature, jsn_raw_payload = p_raw_payload
         WHERE int_payment_id = p_payment_id;
        INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
        VALUES (p_user_id, 'PAYMENT_FAILED', 'BILL', p_bill_id, JSON_OBJECT('paymentId', p_payment_id, 'amount', v_amount));
        COMMIT;
        SET p_message = 'Payment marked as failed';
        LEAVE proc;
    END IF;

    
    IF v_bstatus NOT IN (2, 3, 5) OR v_amount > (v_total - v_paid) THEN
        UPDATE t_payment SET int_status_id = 3, jsn_raw_payload = p_raw_payload WHERE int_payment_id = p_payment_id;
        COMMIT;
        SET p_status_code = 3;
        SET p_message = 'The bill has changed since this payment was started (already paid or amount too high). The payment was closed';
        LEAVE proc;
    END IF;

    UPDATE t_payment
       SET int_status_id = 2, dtm_paid_at = NOW(), int_payment_method_id = v_method,
           vch_gateway_payment_id = p_gateway_payment_id, vch_gateway_signature = p_signature,
           jsn_raw_payload = p_raw_payload
     WHERE int_payment_id = p_payment_id;

    SET v_paid = v_paid + v_amount;
    SET v_new = CASE WHEN v_paid >= v_total THEN 4 WHEN v_due < CURDATE() THEN 5 WHEN v_paid > 0 THEN 3 ELSE 2 END;
    UPDATE t_bill SET dec_paid_amount = v_paid, int_status_id = v_new WHERE int_bill_id = p_bill_id;

    IF v_optin = 1 THEN
        INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id, int_notification_channel_id,
                                    jsn_payload, vch_ref_type, int_ref_id, int_status_id)
        SELECT v_owner, v_phone, t.int_notification_template_id, t.int_notification_channel_id,
               JSON_OBJECT('amount', v_amount, 'month', DATE_FORMAT(v_period, '%M %Y'), 'link', NULL),
               'PAYMENT', p_payment_id, 1
          FROM m_notification_template t WHERE t.vch_code = 'PAYMENT_RECEIVED' AND t.tny_is_active = 1;
    END IF;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_user_id, 'PAYMENT_RECEIVED', 'BILL', p_bill_id,
            JSON_OBJECT('paymentId', p_payment_id, 'billNo', v_no, 'amount', v_amount, 'billStatusId', v_new));
    COMMIT;
    SET p_message = IF(v_new = 4, 'Payment received. The bill is fully paid', 'Payment received. Part of the bill is still due');
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_PAYMENT_CREATE_ORDER` (IN `p_bill_id` INT, IN `p_amount` DECIMAL(10,2), IN `p_gateway` VARCHAR(30), IN `p_order_id` VARCHAR(100), IN `p_user_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_payment_id` INT, OUT `p_order_amount` DECIMAL(10,2))   proc: BEGIN
    DECLARE v_errno   INT DEFAULT 0;
    DECLARE v_status  INT DEFAULT NULL;
    DECLARE v_total   DECIMAL(10,2);
    DECLARE v_paid    DECIMAL(10,2);
    DECLARE v_tenancy INT;
    DECLARE v_owner   INT;
    DECLARE v_open    DECIMAL(10,2);
    DECLARE v_pending INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_payment_id = NULL; SET p_order_amount = NULL;
    SET p_gateway  = NULLIF(UPPER(TRIM(p_gateway)), '');
    SET p_order_id = NULLIF(TRIM(p_order_id), '');

    IF p_bill_id IS NULL OR p_order_id IS NULL OR p_gateway IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Bill, gateway and order id are required'; LEAVE proc;
    END IF;
    IF p_amount IS NOT NULL AND p_amount < 1 THEN
        SET p_status_code = 1; SET p_message = 'The minimum payment is 1.00'; LEAVE proc;
    END IF;

    START TRANSACTION;
    SELECT b.int_status_id, b.dec_total_amount, b.dec_paid_amount, b.int_tenancy_id, t.int_user_id
      INTO v_status, v_total, v_paid, v_tenancy, v_owner
      FROM t_bill b JOIN t_tenancy t ON t.int_tenancy_id = b.int_tenancy_id
     WHERE b.int_bill_id = p_bill_id FOR UPDATE;
    IF v_status IS NULL OR (p_user_id IS NOT NULL AND v_owner <> p_user_id) THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Bill not found'; LEAVE proc;
    END IF;
    IF v_status NOT IN (2, 3, 5) THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'This bill cannot be paid (it is already paid, covered by the advance, or cancelled)'; LEAVE proc;
    END IF;
    SET v_open = v_total - v_paid;
    IF p_amount IS NOT NULL AND p_amount > v_open THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = CONCAT('The amount is more than what is due (', v_open, ')'); LEAVE proc;
    END IF;
    SELECT COUNT(*) INTO v_pending FROM t_payment
     WHERE int_bill_id = p_bill_id AND int_status_id = 1 AND dtm_created_at > DATE_SUB(NOW(), INTERVAL 24 HOUR);
    IF v_pending >= 5 THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'Too many unfinished payments for this bill. Finish or wait for them to expire'; LEAVE proc;
    END IF;

    SET p_order_amount = IFNULL(p_amount, v_open);
    INSERT INTO t_payment (int_bill_id, int_tenancy_id, int_payment_purpose_id, int_payment_method_id,
                           dec_amount, vch_gateway, vch_reference_no, int_status_id)
    VALUES (p_bill_id, v_tenancy, 1, 7, p_order_amount, p_gateway, p_order_id, 1);
    SET p_payment_id = LAST_INSERT_ID();
    COMMIT;
    SET p_message = 'Payment order created';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_PAYMENT_GET_ALL` (IN `p_page` INT, IN `p_size` INT, IN `p_search` VARCHAR(100), IN `p_status_id` INT, IN `p_purpose_id` INT, IN `p_bill_id` INT, IN `p_user_id` INT, IN `p_from_date` DATE, IN `p_to_date` DATE, OUT `p_total_rows` INT)   BEGIN
    DECLARE v_offset INT;
    DECLARE v_like   VARCHAR(110);

    IF p_page IS NULL OR p_page < 1 THEN SET p_page = 1; END IF;
    IF p_size IS NULL OR p_size < 1 THEN SET p_size = 20; END IF;
    IF p_size > 100 THEN SET p_size = 100; END IF;
    SET v_offset = (p_page - 1) * p_size;
    SET v_like = IF(p_search IS NULL OR TRIM(p_search) = '', NULL, CONCAT('%', TRIM(p_search), '%'));

    SELECT SQL_CALC_FOUND_ROWS
           p.int_payment_id, p.int_bill_id, b.vch_bill_no, p.int_application_id, a.vch_application_no, p.int_tenancy_id,
           un.vch_code AS vch_unit_code, COALESCE(tu.vch_name, a.vch_applicant_name) AS vch_tenant_name,
           p.int_payment_purpose_id, pu.vch_code AS vch_purpose_code, pu.vch_name AS vch_purpose_name,
           p.int_payment_method_id, m.vch_code AS vch_method_code, m.vch_name AS vch_method_name,
           p.dec_amount, p.dtm_paid_at, p.vch_gateway, p.vch_gateway_payment_id, p.vch_reference_no,
           p.int_status_id, s.vch_code AS vch_status_code, s.vch_name AS vch_status_name,
           p.int_recorded_by, ru.vch_name AS vch_recorded_by_name, p.dtm_created_at
      FROM t_payment p
      JOIN m_payment_purpose pu ON pu.int_payment_purpose_id = p.int_payment_purpose_id
      JOIN m_payment_method  m  ON m.int_payment_method_id   = p.int_payment_method_id
      JOIN m_payment_status  s  ON s.int_payment_status_id   = p.int_status_id
      LEFT JOIN t_bill b          ON b.int_bill_id        = p.int_bill_id
      LEFT JOIN t_application a   ON a.int_application_id = p.int_application_id
      LEFT JOIN t_tenancy ten     ON ten.int_tenancy_id   = p.int_tenancy_id
      LEFT JOIN t_user tu         ON tu.int_user_id       = ten.int_user_id
      LEFT JOIN m_unit un         ON un.int_unit_id       = COALESCE(ten.int_unit_id, a.int_unit_id)
      LEFT JOIN t_user ru         ON ru.int_user_id       = p.int_recorded_by
     WHERE (p_status_id  IS NULL OR p.int_status_id = p_status_id)
       AND (p_purpose_id IS NULL OR p.int_payment_purpose_id = p_purpose_id)
       AND (p_bill_id    IS NULL OR p.int_bill_id = p_bill_id)
       AND (p_user_id    IS NULL OR ten.int_user_id = p_user_id)
       AND (p_from_date  IS NULL OR p.dtm_created_at >= p_from_date)
       AND (p_to_date    IS NULL OR p.dtm_created_at <  DATE_ADD(p_to_date, INTERVAL 1 DAY))
       AND (v_like IS NULL OR b.vch_bill_no LIKE v_like OR a.vch_application_no LIKE v_like
            OR un.vch_code LIKE v_like OR tu.vch_name LIKE v_like OR a.vch_applicant_name LIKE v_like
            OR p.vch_reference_no LIKE v_like)
     ORDER BY p.int_payment_id DESC
     LIMIT v_offset, p_size;

    SELECT FOUND_ROWS() INTO p_total_rows;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_PAYMENT_GET_BY_APPLICATION` (IN `p_application_id` INT)   BEGIN
    SELECT p.int_payment_id, p.int_bill_id, b.vch_bill_no, p.int_application_id, a.vch_application_no, p.int_tenancy_id,
           un.vch_code AS vch_unit_code, COALESCE(tu.vch_name, a.vch_applicant_name) AS vch_tenant_name,
           p.int_payment_purpose_id, pu.vch_code AS vch_purpose_code, pu.vch_name AS vch_purpose_name,
           p.int_payment_method_id, m.vch_code AS vch_method_code, m.vch_name AS vch_method_name,
           p.dec_amount, p.dtm_paid_at, p.vch_gateway, p.vch_gateway_payment_id, p.vch_reference_no,
           p.int_status_id, s.vch_code AS vch_status_code, s.vch_name AS vch_status_name,
           p.int_recorded_by, ru.vch_name AS vch_recorded_by_name, p.dtm_created_at
      FROM t_payment p
      JOIN m_payment_purpose pu ON pu.int_payment_purpose_id = p.int_payment_purpose_id
      JOIN m_payment_method  m  ON m.int_payment_method_id   = p.int_payment_method_id
      JOIN m_payment_status  s  ON s.int_payment_status_id   = p.int_status_id
      LEFT JOIN t_bill b          ON b.int_bill_id        = p.int_bill_id
      LEFT JOIN t_application a   ON a.int_application_id = p.int_application_id
      LEFT JOIN t_tenancy ten     ON ten.int_tenancy_id   = p.int_tenancy_id
      LEFT JOIN t_user tu         ON tu.int_user_id       = ten.int_user_id
      LEFT JOIN m_unit un         ON un.int_unit_id       = COALESCE(ten.int_unit_id, a.int_unit_id)
      LEFT JOIN t_user ru         ON ru.int_user_id       = p.int_recorded_by
     WHERE p.int_application_id = p_application_id
     ORDER BY p.int_payment_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_PAYMENT_RECORD_ADVANCE` (IN `p_application_id` INT, IN `p_method_id` INT, IN `p_gateway` VARCHAR(30), IN `p_gateway_payment_id` VARCHAR(100), IN `p_reference_no` VARCHAR(100), IN `p_gateway_signature` VARCHAR(255), IN `p_raw_payload` LONGTEXT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_new_id` INT)   proc: BEGIN
    DECLARE v_errno    INT DEFAULT 0;
    DECLARE v_status   INT DEFAULT NULL;
    DECLARE v_amount   DECIMAL(10,2) DEFAULT NULL;
    DECLARE v_phone    VARCHAR(20) DEFAULT NULL;
    DECLARE v_existing INT DEFAULT NULL;
    DECLARE v_existing_app INT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR 1062
    BEGIN
        ROLLBACK;
        SET p_status_code = 3; SET p_message = 'This gateway payment id has already been recorded';
    END;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_new_id = NULL;

    SET p_gateway            = NULLIF(UPPER(TRIM(p_gateway)), '');
    SET p_gateway_payment_id = NULLIF(TRIM(p_gateway_payment_id), '');
    SET p_reference_no       = NULLIF(TRIM(p_reference_no), '');
    SET p_gateway_signature  = NULLIF(TRIM(p_gateway_signature), '');

    IF p_application_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Application id is required'; LEAVE proc;
    END IF;
    IF p_method_id IS NULL OR NOT EXISTS (SELECT 1 FROM m_payment_method
                                           WHERE int_payment_method_id = p_method_id AND tny_is_active = 1) THEN
        SET p_status_code = 1; SET p_message = 'Invalid payment method'; LEAVE proc;
    END IF;
    IF p_method_id = 6 THEN
        SET p_status_code = 1; SET p_message = 'An advance cannot be paid by adjusting the advance'; LEAVE proc;
    END IF;
    IF p_gateway_payment_id IS NOT NULL AND CHAR_LENGTH(p_gateway_payment_id) > 100 THEN
        SET p_status_code = 1; SET p_message = 'Gateway payment id is too long'; LEAVE proc;
    END IF;
    IF p_reference_no IS NOT NULL AND CHAR_LENGTH(p_reference_no) > 100 THEN
        SET p_status_code = 1; SET p_message = 'Reference number is too long (max 100)'; LEAVE proc;
    END IF;

    SELECT int_status_id, dec_advance_amount, vch_phone INTO v_status, v_amount, v_phone
      FROM t_application WHERE int_application_id = p_application_id;
    IF v_status IS NULL THEN
        SET p_status_code = 2; SET p_message = 'Application not found'; LEAVE proc;
    END IF;

    
    IF p_gateway_payment_id IS NOT NULL THEN
        SELECT int_payment_id, int_application_id INTO v_existing, v_existing_app
          FROM t_payment WHERE vch_gateway_payment_id = p_gateway_payment_id;
        IF v_existing IS NOT NULL THEN
            IF v_existing_app = p_application_id THEN
                SET p_new_id = v_existing; SET p_message = 'Payment was already recorded'; LEAVE proc;
            END IF;
            SET p_status_code = 3; SET p_message = 'This gateway payment id belongs to another payment'; LEAVE proc;
        END IF;
    END IF;

    IF v_status NOT IN (1, 2) THEN
        SET p_status_code = 3; SET p_message = 'This application is closed. No payment can be recorded'; LEAVE proc;
    END IF;
    IF v_amount IS NULL OR v_amount <= 0 THEN
        SET p_status_code = 3; SET p_message = 'This application has no advance amount'; LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM t_payment WHERE int_application_id = p_application_id
                  AND int_payment_purpose_id = 2 AND int_status_id = 2) THEN
        SET p_status_code = 3; SET p_message = 'The advance has already been received'; LEAVE proc;
    END IF;

    START TRANSACTION;
    INSERT INTO t_payment (int_application_id, int_payment_purpose_id, int_payment_method_id, dec_amount, dtm_paid_at,
                           vch_gateway, vch_gateway_payment_id, vch_gateway_signature, vch_reference_no,
                           int_status_id, int_recorded_by, jsn_raw_payload)
    VALUES (p_application_id, 2, p_method_id, v_amount, NOW(),
            p_gateway, p_gateway_payment_id, p_gateway_signature, p_reference_no,
            2, p_actor_id, p_raw_payload);
    SET p_new_id = LAST_INSERT_ID();

    INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id, int_notification_channel_id,
                                jsn_payload, vch_ref_type, int_ref_id, int_status_id)
    SELECT NULL, v_phone, t.int_notification_template_id, t.int_notification_channel_id,
           JSON_OBJECT('amount', v_amount, 'month', 'advance', 'link', NULL),
           'PAYMENT', p_new_id, 1
      FROM m_notification_template t WHERE t.vch_code = 'PAYMENT_RECEIVED' AND t.tny_is_active = 1;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'ADVANCE_RECEIVED', 'APPLICATION', p_application_id,
            JSON_OBJECT('paymentId', p_new_id, 'amount', v_amount, 'methodId', p_method_id, 'gateway', p_gateway));
    COMMIT;
    SET p_message = 'Advance recorded';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_REFRESH_TOKEN_CREATE` (IN `p_user_id` INT, IN `p_token_hash` VARCHAR(255), IN `p_device` VARCHAR(150), IN `p_valid_days` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_new_id` INT)   proc: BEGIN
    DECLARE v_errno INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_new_id = NULL;
    IF p_valid_days IS NULL OR p_valid_days < 1 THEN SET p_valid_days = 7; END IF;

    IF p_token_hash IS NULL OR TRIM(p_token_hash) = '' THEN
        SET p_status_code = 1; SET p_message = 'Token hash is required'; LEAVE proc;
    END IF;
    IF p_user_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_user_id AND tny_is_active = 1) THEN
        SET p_status_code = 2; SET p_message = 'Active user not found'; LEAVE proc;
    END IF;

    START TRANSACTION;
    INSERT INTO t_refresh_token (int_user_id, vch_token_hash, vch_device, dtm_expires_at)
    VALUES (p_user_id, p_token_hash, LEFT(p_device, 150), DATE_ADD(NOW(), INTERVAL p_valid_days DAY));
    SET p_new_id = LAST_INSERT_ID();
    COMMIT;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_REFRESH_TOKEN_REVOKE` (IN `p_token_hash` VARCHAR(255), OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno INT DEFAULT 0;
    DECLARE v_rows  INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';

    IF p_token_hash IS NULL OR TRIM(p_token_hash) = '' THEN
        SET p_status_code = 1; SET p_message = 'Token hash is required'; LEAVE proc;
    END IF;

    START TRANSACTION;
    UPDATE t_refresh_token SET dtm_revoked_at = NOW()
     WHERE vch_token_hash = p_token_hash AND dtm_revoked_at IS NULL;
    SET v_rows = ROW_COUNT();
    COMMIT;

    IF v_rows = 0 THEN
        SET p_status_code = 2; SET p_message = 'Refresh token not found or already revoked';
    ELSE
        SET p_message = 'Logged out';
    END IF;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_REFRESH_TOKEN_REVOKE_ALL` (IN `p_user_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';

    IF p_user_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_user_id) THEN
        SET p_status_code = 2; SET p_message = 'User not found'; LEAVE proc;
    END IF;

    START TRANSACTION;
    UPDATE t_refresh_token SET dtm_revoked_at = NOW()
     WHERE int_user_id = p_user_id AND dtm_revoked_at IS NULL;
    COMMIT;
    SET p_message = 'All sessions revoked';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_REFRESH_TOKEN_ROTATE` (IN `p_old_hash` VARCHAR(255), IN `p_new_hash` VARCHAR(255), IN `p_device` VARCHAR(150), IN `p_valid_days` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_new_id` INT, OUT `p_user_id` INT)   proc: BEGIN
    DECLARE v_errno    INT DEFAULT 0;
    DECLARE v_token_id INT DEFAULT NULL;
    DECLARE v_user_id  INT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_new_id = NULL; SET p_user_id = NULL;
    IF p_valid_days IS NULL OR p_valid_days < 1 THEN SET p_valid_days = 7; END IF;

    IF p_old_hash IS NULL OR TRIM(p_old_hash) = '' OR p_new_hash IS NULL OR TRIM(p_new_hash) = '' THEN
        SET p_status_code = 1; SET p_message = 'Token hashes are required'; LEAVE proc;
    END IF;

    START TRANSACTION;
    SELECT t.int_refresh_token_id, t.int_user_id INTO v_token_id, v_user_id
      FROM t_refresh_token t
      JOIN t_user u ON u.int_user_id = t.int_user_id
     WHERE t.vch_token_hash = p_old_hash
       AND t.dtm_revoked_at IS NULL
       AND t.dtm_expires_at > NOW()
       AND u.tny_is_active = 1
       FOR UPDATE;

    IF v_token_id IS NULL THEN
        ROLLBACK;
        SET p_status_code = 2; SET p_message = 'Refresh token is invalid, expired or revoked';
        LEAVE proc;
    END IF;

    UPDATE t_refresh_token SET dtm_revoked_at = NOW() WHERE int_refresh_token_id = v_token_id;
    INSERT INTO t_refresh_token (int_user_id, vch_token_hash, vch_device, dtm_expires_at)
    VALUES (v_user_id, p_new_hash, LEFT(p_device, 150), DATE_ADD(NOW(), INTERVAL p_valid_days DAY));
    SET p_new_id  = LAST_INSERT_ID();
    SET p_user_id = v_user_id;
    COMMIT;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_SETTING_GET_ALL` ()   BEGIN
    SELECT int_setting_id, vch_key, txt_value, vch_description, dtm_updated_at
      FROM m_setting
     ORDER BY int_setting_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_SETTING_GET_BY_KEY` (IN `p_key` VARCHAR(100))   BEGIN
    SELECT int_setting_id, vch_key, txt_value, vch_description, dtm_updated_at
      FROM m_setting
     WHERE vch_key = UPPER(TRIM(p_key));
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_SETTING_GET_PUBLIC` ()   BEGIN
    SELECT vch_key, txt_value
      FROM m_setting
     WHERE vch_key IN ('PROPERTY_NAME', 'OWNER_NAME', 'OWNER_WHATSAPP',
                       'ADVANCE_MONTHS', 'NOTICE_MONTHS', 'DUE_DAY', 'PAYMENT_GATEWAY')
     ORDER BY int_setting_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_SETTING_UPDATE` (IN `p_key` VARCHAR(100), IN `p_value` TEXT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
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

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_TENANCY_CHANGE_MOVE_OUT` (IN `p_tenancy_id` INT, IN `p_move_out_date` DATE, IN `p_reason` VARCHAR(500), IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno    INT DEFAULT 0;
    DECLARE v_status   INT DEFAULT NULL;
    DECLARE v_notice   DATE DEFAULT NULL;
    DECLARE v_old      DATE DEFAULT NULL;
    DECLARE v_user_id  INT DEFAULT NULL;
    DECLARE v_phone    VARCHAR(20) DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    SET p_reason = NULLIF(TRIM(p_reason), '');

    IF p_tenancy_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Tenancy id is required'; LEAVE proc;
    END IF;
    IF p_move_out_date IS NULL THEN
        SET p_status_code = 1; SET p_message = 'The new move-out date is required'; LEAVE proc;
    END IF;
    IF p_reason IS NULL THEN
        SET p_status_code = 1; SET p_message = 'A reason is required'; LEAVE proc;
    END IF;
    IF CHAR_LENGTH(p_reason) > 500 THEN
        SET p_status_code = 1; SET p_message = 'Reason is too long (max 500 characters)'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;
    IF p_move_out_date < CURDATE() THEN
        SET p_status_code = 1; SET p_message = 'The move-out date cannot be in the past'; LEAVE proc;
    END IF;

    START TRANSACTION;
    SELECT int_status_id, dt_notice_date, dt_move_out_date, int_user_id
      INTO v_status, v_notice, v_old, v_user_id
      FROM t_tenancy WHERE int_tenancy_id = p_tenancy_id FOR UPDATE;
    IF v_status IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Tenancy not found'; LEAVE proc;
    END IF;
    IF v_status <> 2 THEN
        ROLLBACK; SET p_status_code = 3;
        SET p_message = IF(v_status = 1, 'No notice has been given for this tenancy yet', 'This tenancy has already ended');
        LEAVE proc;
    END IF;
    IF p_move_out_date < v_notice THEN
        ROLLBACK; SET p_status_code = 1; SET p_message = 'The move-out date cannot be before the notice date'; LEAVE proc;
    END IF;
    IF p_move_out_date > DATE_ADD(v_notice, INTERVAL 12 MONTH) THEN
        ROLLBACK; SET p_status_code = 1; SET p_message = 'The move-out date can be at most 12 months after the notice date'; LEAVE proc;
    END IF;
    IF p_move_out_date = v_old THEN
        ROLLBACK; SET p_status_code = 1; SET p_message = 'This is already the move-out date'; LEAVE proc;
    END IF;

    UPDATE t_tenancy
       SET dt_move_out_date = p_move_out_date, int_move_out_changed_by = p_actor_id, txt_move_out_change_reason = p_reason
     WHERE int_tenancy_id = p_tenancy_id;

    SELECT vch_phone INTO v_phone FROM t_user WHERE int_user_id = v_user_id;
    INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id, int_notification_channel_id,
                                jsn_payload, vch_ref_type, int_ref_id, int_status_id)
    SELECT v_user_id, v_phone, tp.int_notification_template_id, tp.int_notification_channel_id,
           JSON_OBJECT('move_out', DATE_FORMAT(p_move_out_date, '%d %b %Y')), 'TENANCY', p_tenancy_id, 1
      FROM m_notification_template tp WHERE tp.vch_code = 'MOVE_OUT_CHANGED' AND tp.tny_is_active = 1;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_before, jsn_after)
    VALUES (p_actor_id, 'TENANCY_MOVE_OUT_CHANGED', 'TENANCY', p_tenancy_id,
            JSON_OBJECT('moveOutDate', v_old), JSON_OBJECT('moveOutDate', p_move_out_date, 'reason', p_reason));
    COMMIT;

    SET p_message = CONCAT('Move-out date changed to ', DATE_FORMAT(p_move_out_date, '%d %b %Y'));
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_TENANCY_END_DUE` (IN `p_cutoff` DATE, IN `p_tenancy_id` INT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_ended` INT)   proc: BEGIN
    DECLARE v_errno  INT DEFAULT 0;
    DECLARE v_id     INT DEFAULT NULL;
    DECLARE v_unit   INT DEFAULT NULL;
    DECLARE v_out    DATE DEFAULT NULL;
    DECLARE v_ustat  INT DEFAULT NULL;
    DECLARE v_status INT DEFAULT NULL;
    DECLARE v_move   DATE DEFAULT NULL;
    DECLARE v_count  INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
        SET p_ended = 0;
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_ended = 0;

    IF p_cutoff IS NULL THEN
        SET p_status_code = 1; SET p_message = 'The cut-off date is required'; LEAVE proc;
    END IF;
    IF p_actor_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user does not exist'; LEAVE proc;
    END IF;

    IF p_tenancy_id IS NOT NULL THEN
        SELECT int_status_id, dt_move_out_date INTO v_status, v_move FROM t_tenancy WHERE int_tenancy_id = p_tenancy_id;
        IF v_status IS NULL THEN
            SET p_status_code = 2; SET p_message = 'Tenancy not found'; LEAVE proc;
        END IF;
        IF v_status = 3 THEN
            SET p_status_code = 3; SET p_message = 'This tenancy has already ended'; LEAVE proc;
        END IF;
        IF v_status = 1 THEN
            SET p_status_code = 3; SET p_message = 'No notice has been given for this tenancy yet'; LEAVE proc;
        END IF;
        IF v_move > p_cutoff THEN
            SET p_status_code = 3;
            SET p_message = CONCAT('The move-out date (', DATE_FORMAT(v_move, '%d %b %Y'),
                                   ') has not come yet. If the tenant left early, change the move-out date first');
            LEAVE proc;
        END IF;
    END IF;

    START TRANSACTION;
    end_loop: LOOP
        SET v_id = NULL;
        SELECT int_tenancy_id, int_unit_id, dt_move_out_date INTO v_id, v_unit, v_out
          FROM t_tenancy
         WHERE int_status_id = 2 AND dt_move_out_date IS NOT NULL AND dt_move_out_date <= p_cutoff
           AND (p_tenancy_id IS NULL OR int_tenancy_id = p_tenancy_id)
         ORDER BY int_tenancy_id LIMIT 1;
        IF v_id IS NULL THEN
            LEAVE end_loop;
        END IF;

        SELECT int_status_id INTO v_ustat FROM m_unit WHERE int_unit_id = v_unit FOR UPDATE;
        UPDATE t_tenancy
           SET int_status_id = 3, dt_end_date = dt_move_out_date, vch_ended_reason = 'Tenant moved out'
         WHERE int_tenancy_id = v_id AND int_status_id = 2;
        IF ROW_COUNT() = 1 THEN
            UPDATE m_unit SET int_status_id = 1 WHERE int_unit_id = v_unit AND int_status_id = 2;
            INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
            VALUES (p_actor_id, 'TENANCY_ENDED', 'TENANCY', v_id,
                    JSON_OBJECT('endDate', v_out, 'unitId', v_unit, 'manual', p_tenancy_id IS NOT NULL));
            SET v_count = v_count + 1;
        END IF;
    END LOOP;
    COMMIT;

    SET p_ended = v_count;
    SET p_message = CONCAT(v_count, ' tenancy(ies) ended');
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_TENANCY_GET_ALL` (IN `p_page` INT, IN `p_size` INT, IN `p_search` VARCHAR(100), IN `p_status` VARCHAR(30), IN `p_unit_id` INT, IN `p_user_id` INT, IN `p_inspection` VARCHAR(10), OUT `p_total_rows` INT)   BEGIN
    DECLARE v_offset INT;
    DECLARE v_like   VARCHAR(110);

    IF p_page IS NULL OR p_page < 1 THEN SET p_page = 1; END IF;
    IF p_size IS NULL OR p_size < 1 THEN SET p_size = 20; END IF;
    IF p_size > 100 THEN SET p_size = 100; END IF;
    SET v_offset = (p_page - 1) * p_size;
    SET v_like = IF(p_search IS NULL OR TRIM(p_search) = '', NULL, CONCAT('%', TRIM(p_search), '%'));
    SET p_status = NULLIF(UPPER(TRIM(p_status)), '');
    SET p_inspection = NULLIF(UPPER(TRIM(p_inspection)), '');

    SELECT SQL_CALC_FOUND_ROWS x.*
      FROM (
        SELECT t.int_tenancy_id, t.int_unit_id, u.vch_code AS vch_unit_code, u.vch_name AS vch_unit_name,
               t.int_user_id, tu.vch_name AS vch_tenant_name, tu.vch_phone AS vch_tenant_phone,
               t.int_application_id, a.vch_application_no,
               t.dt_start_date, t.dt_end_date, t.dec_monthly_rent, t.dec_maintenance_charge,
               t.dec_advance_amount, t.int_advance_months, t.dt_advance_paid_on,
               t.int_billing_day, t.int_due_day,
               t.dt_notice_date, t.dt_move_out_date,
               IF(t.int_status_id = 2 AND t.dt_move_out_date IS NOT NULL, DATEDIFF(t.dt_move_out_date, CURDATE()), NULL) AS int_days_left,
               t.int_move_out_changed_by, cb.vch_name AS vch_move_out_changed_by_name, t.txt_move_out_change_reason,
               t.vch_ended_reason,
               t.dt_inspected_on, t.int_inspected_by, ib.vch_name AS vch_inspected_by_name,
               t.tny_damage_found, t.txt_inspection_notes,
               t.int_status_id, ts.vch_code AS vch_status_code, ts.vch_name AS vch_status_name,
               IFNULL((SELECT SUM(p.dec_amount) FROM t_payment p
                        WHERE p.int_tenancy_id = t.int_tenancy_id AND p.int_payment_method_id = 6
                          AND p.int_payment_purpose_id = 1 AND p.int_status_id = 2), 0) AS dec_advance_used,
               IFNULL(t.dec_deposit_refunded, 0) AS dec_deposit_refunded,
               GREATEST(0, t.dec_advance_amount
                           - IFNULL((SELECT SUM(p.dec_amount) FROM t_payment p
                                      WHERE p.int_tenancy_id = t.int_tenancy_id AND p.int_payment_method_id = 6
                                        AND p.int_payment_purpose_id = 1 AND p.int_status_id = 2), 0)
                           - IFNULL(t.dec_deposit_refunded, 0)) AS dec_advance_left,
               IFNULL((SELECT SUM(b.dec_total_amount - b.dec_paid_amount) FROM t_bill b
                        WHERE b.int_tenancy_id = t.int_tenancy_id AND b.int_status_id IN (2, 3, 5)), 0) AS dec_outstanding,
               (SELECT COUNT(*) FROM t_bill b
                 WHERE b.int_tenancy_id = t.int_tenancy_id AND b.int_status_id IN (2, 3, 5)) AS int_unpaid_bills,
               t.dtm_created_at
          FROM t_tenancy t
          JOIN m_unit u ON u.int_unit_id = t.int_unit_id
          JOIN t_user tu ON tu.int_user_id = t.int_user_id
          JOIN m_tenancy_status ts ON ts.int_tenancy_status_id = t.int_status_id
          LEFT JOIN t_application a ON a.int_application_id = t.int_application_id
          LEFT JOIN t_user cb ON cb.int_user_id = t.int_move_out_changed_by
          LEFT JOIN t_user ib ON ib.int_user_id = t.int_inspected_by
      ) x
     WHERE (p_user_id  IS NULL OR x.int_user_id = p_user_id)
       AND (p_unit_id  IS NULL OR x.int_unit_id = p_unit_id)
       AND (p_status   IS NULL OR x.vch_status_code = p_status)
       AND (p_inspection IS NULL
            OR (p_inspection = 'PENDING' AND x.int_status_id IN (2, 3) AND x.dt_inspected_on IS NULL)
            OR (p_inspection = 'DONE' AND x.dt_inspected_on IS NOT NULL))
       AND (v_like IS NULL OR x.vch_unit_code LIKE v_like OR x.vch_unit_name LIKE v_like
            OR x.vch_tenant_name LIKE v_like OR x.vch_tenant_phone LIKE v_like)
     ORDER BY IF(x.int_status_id IN (1, 2), 0, 1), x.dt_start_date DESC, x.int_tenancy_id DESC
     LIMIT v_offset, p_size;

    SELECT FOUND_ROWS() INTO p_total_rows;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_TENANCY_GET_BY_ID` (IN `p_tenancy_id` INT, IN `p_user_id` INT)   BEGIN
    SELECT t.int_tenancy_id, t.int_unit_id, u.vch_code AS vch_unit_code, u.vch_name AS vch_unit_name,
           t.int_user_id, tu.vch_name AS vch_tenant_name, tu.vch_phone AS vch_tenant_phone,
           t.int_application_id, a.vch_application_no,
           t.dt_start_date, t.dt_end_date, t.dec_monthly_rent, t.dec_maintenance_charge,
           t.dec_advance_amount, t.int_advance_months, t.dt_advance_paid_on,
           t.int_billing_day, t.int_due_day,
           t.dt_notice_date, t.dt_move_out_date,
           IF(t.int_status_id = 2 AND t.dt_move_out_date IS NOT NULL, DATEDIFF(t.dt_move_out_date, CURDATE()), NULL) AS int_days_left,
           t.int_move_out_changed_by, cb.vch_name AS vch_move_out_changed_by_name, t.txt_move_out_change_reason,
           t.vch_ended_reason,
           t.dt_inspected_on, t.int_inspected_by, ib.vch_name AS vch_inspected_by_name,
           t.tny_damage_found, t.txt_inspection_notes,
           t.int_status_id, ts.vch_code AS vch_status_code, ts.vch_name AS vch_status_name,
           IFNULL((SELECT SUM(p.dec_amount) FROM t_payment p
                    WHERE p.int_tenancy_id = t.int_tenancy_id AND p.int_payment_method_id = 6
                      AND p.int_payment_purpose_id = 1 AND p.int_status_id = 2), 0) AS dec_advance_used,
           IFNULL(t.dec_deposit_refunded, 0) AS dec_deposit_refunded,
           GREATEST(0, t.dec_advance_amount
                       - IFNULL((SELECT SUM(p.dec_amount) FROM t_payment p
                                  WHERE p.int_tenancy_id = t.int_tenancy_id AND p.int_payment_method_id = 6
                                    AND p.int_payment_purpose_id = 1 AND p.int_status_id = 2), 0)
                       - IFNULL(t.dec_deposit_refunded, 0)) AS dec_advance_left,
           IFNULL((SELECT SUM(b.dec_total_amount - b.dec_paid_amount) FROM t_bill b
                    WHERE b.int_tenancy_id = t.int_tenancy_id AND b.int_status_id IN (2, 3, 5)), 0) AS dec_outstanding,
           (SELECT COUNT(*) FROM t_bill b
             WHERE b.int_tenancy_id = t.int_tenancy_id AND b.int_status_id IN (2, 3, 5)) AS int_unpaid_bills,
           t.dtm_created_at
      FROM t_tenancy t
      JOIN m_unit u ON u.int_unit_id = t.int_unit_id
      JOIN t_user tu ON tu.int_user_id = t.int_user_id
      JOIN m_tenancy_status ts ON ts.int_tenancy_status_id = t.int_status_id
      LEFT JOIN t_application a ON a.int_application_id = t.int_application_id
      LEFT JOIN t_user cb ON cb.int_user_id = t.int_move_out_changed_by
      LEFT JOIN t_user ib ON ib.int_user_id = t.int_inspected_by
     WHERE t.int_tenancy_id = p_tenancy_id
       AND (p_user_id IS NULL OR t.int_user_id = p_user_id);
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_TENANCY_GIVE_NOTICE` (IN `p_tenancy_id` INT, IN `p_user_id` INT, IN `p_move_out_date` DATE, IN `p_note` VARCHAR(500), IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_move_out` DATE)   proc: BEGIN
    DECLARE v_errno   INT DEFAULT 0;
    DECLARE v_status  INT DEFAULT NULL;
    DECLARE v_start   DATE DEFAULT NULL;
    DECLARE v_months  INT DEFAULT NULL;
    DECLARE v_out     DATE DEFAULT NULL;
    DECLARE v_tenant_id INT DEFAULT NULL;
    DECLARE v_tenant  VARCHAR(100) DEFAULT NULL;
    DECLARE v_phone   VARCHAR(20) DEFAULT NULL;
    DECLARE v_unit    VARCHAR(100) DEFAULT NULL;
    DECLARE v_existing DATE DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_move_out = NULL;
    SET p_note = NULLIF(TRIM(p_note), '');

    IF p_tenancy_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Tenancy id is required'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;
    IF p_user_id IS NOT NULL AND p_move_out_date IS NOT NULL THEN
        SET p_status_code = 1; SET p_message = 'Only the owner can choose the move-out date'; LEAVE proc;
    END IF;
    IF p_note IS NOT NULL AND CHAR_LENGTH(p_note) > 500 THEN
        SET p_status_code = 1; SET p_message = 'Note is too long (max 500 characters)'; LEAVE proc;
    END IF;
    IF p_move_out_date IS NOT NULL AND (p_move_out_date < CURDATE()
                                        OR p_move_out_date > DATE_ADD(CURDATE(), INTERVAL 12 MONTH)) THEN
        SET p_status_code = 1; SET p_message = 'The move-out date must be between today and 12 months from today'; LEAVE proc;
    END IF;

    START TRANSACTION;
    SELECT t.int_status_id, t.dt_start_date, t.int_advance_months, t.int_user_id, t.dt_move_out_date
      INTO v_status, v_start, v_months, v_tenant_id, v_existing
      FROM t_tenancy t
     WHERE t.int_tenancy_id = p_tenancy_id AND (p_user_id IS NULL OR t.int_user_id = p_user_id)
       FOR UPDATE;
    IF v_status IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Tenancy not found'; LEAVE proc;
    END IF;
    IF v_status = 3 THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'This tenancy has already ended'; LEAVE proc;
    END IF;
    IF v_status = 2 THEN
        ROLLBACK; SET p_status_code = 3;
        SET p_message = CONCAT('Notice was already given. The move-out date is ', DATE_FORMAT(v_existing, '%d %b %Y'));
        LEAVE proc;
    END IF;
    IF v_start > CURDATE() THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'Notice can only be given after the tenant has moved in'; LEAVE proc;
    END IF;

    SET v_out = IFNULL(p_move_out_date, DATE_ADD(CURDATE(), INTERVAL GREATEST(1, IFNULL(v_months, 1)) MONTH));

    UPDATE t_tenancy
       SET int_status_id = 2, dt_notice_date = CURDATE(), dt_move_out_date = v_out,
           int_move_out_changed_by = IF(p_move_out_date IS NULL, NULL, p_actor_id),
           txt_move_out_change_reason = IF(p_move_out_date IS NULL, NULL,
                                           IFNULL(p_note, 'Date chosen by the owner when giving notice'))
     WHERE int_tenancy_id = p_tenancy_id;

    SELECT tu.vch_name, tu.vch_phone, u.vch_name INTO v_tenant, v_phone, v_unit
      FROM t_user tu JOIN t_tenancy t ON t.int_user_id = tu.int_user_id
      JOIN m_unit u ON u.int_unit_id = t.int_unit_id
     WHERE t.int_tenancy_id = p_tenancy_id;

    IF p_user_id IS NOT NULL THEN
        
        INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id, int_notification_channel_id,
                                    jsn_payload, vch_ref_type, int_ref_id, int_status_id)
        SELECT o.int_user_id, o.vch_phone, tp.int_notification_template_id, tp.int_notification_channel_id,
               JSON_OBJECT('tenant', v_tenant, 'move_out', DATE_FORMAT(v_out, '%d %b %Y')), 'TENANCY', p_tenancy_id, 1
          FROM t_user o
          JOIN m_role r ON r.int_role_id = o.int_role_id
          JOIN m_notification_template tp ON tp.vch_code = 'NOTICE_GIVEN' AND tp.tny_is_active = 1
         WHERE r.vch_code = 'OWNER' AND o.tny_is_active = 1 AND o.tny_whatsapp_opt_in = 1;
    ELSE
        
        INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id, int_notification_channel_id,
                                    jsn_payload, vch_ref_type, int_ref_id, int_status_id)
        SELECT v_tenant_id, v_phone, tp.int_notification_template_id, tp.int_notification_channel_id,
               JSON_OBJECT('move_out', DATE_FORMAT(v_out, '%d %b %Y')), 'TENANCY', p_tenancy_id, 1
          FROM m_notification_template tp WHERE tp.vch_code = 'MOVE_OUT_CHANGED' AND tp.tny_is_active = 1;
    END IF;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'TENANCY_NOTICE', 'TENANCY', p_tenancy_id,
            JSON_OBJECT('noticeDate', CURDATE(), 'moveOutDate', v_out, 'byTenant', IF(p_user_id IS NULL, FALSE, TRUE),
                        'unit', v_unit));
    COMMIT;

    SET p_move_out = v_out;
    SET p_message = CONCAT('Notice recorded. The move-out date is ', DATE_FORMAT(v_out, '%d %b %Y'));
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_TENANCY_RECORD_INSPECTION` (IN `p_tenancy_id` INT, IN `p_inspected_on` DATE, IN `p_damage_found` TINYINT, IN `p_notes` TEXT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno   INT DEFAULT 0;
    DECLARE v_status  INT DEFAULT NULL;
    DECLARE v_start   DATE DEFAULT NULL;
    DECLARE v_on      DATE DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    SET p_notes = NULLIF(TRIM(p_notes), '');
    SET v_on = IFNULL(p_inspected_on, CURDATE());

    IF p_tenancy_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Tenancy id is required'; LEAVE proc;
    END IF;
    IF p_damage_found IS NULL OR p_damage_found NOT IN (0, 1) THEN
        SET p_status_code = 1; SET p_message = 'Say whether damage was found (true or false)'; LEAVE proc;
    END IF;
    IF p_damage_found = 1 AND p_notes IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Describe the damage in the notes'; LEAVE proc;
    END IF;
    IF p_notes IS NOT NULL AND CHAR_LENGTH(p_notes) > 2000 THEN
        SET p_status_code = 1; SET p_message = 'Notes are too long (max 2000 characters)'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;
    IF v_on > CURDATE() THEN
        SET p_status_code = 1; SET p_message = 'The inspection date cannot be in the future'; LEAVE proc;
    END IF;

    START TRANSACTION;
    SELECT int_status_id, dt_start_date INTO v_status, v_start
      FROM t_tenancy WHERE int_tenancy_id = p_tenancy_id FOR UPDATE;
    IF v_status IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Tenancy not found'; LEAVE proc;
    END IF;
    IF v_status = 1 THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'The room can be inspected only after the tenant has given notice'; LEAVE proc;
    END IF;
    IF v_on < v_start THEN
        ROLLBACK; SET p_status_code = 1; SET p_message = 'The inspection date cannot be before the tenancy started'; LEAVE proc;
    END IF;

    UPDATE t_tenancy
       SET dt_inspected_on = v_on, int_inspected_by = p_actor_id, tny_damage_found = p_damage_found,
           txt_inspection_notes = p_notes
     WHERE int_tenancy_id = p_tenancy_id;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'TENANCY_INSPECTION', 'TENANCY', p_tenancy_id,
            JSON_OBJECT('inspectedOn', v_on, 'damageFound', p_damage_found = 1));
    COMMIT;

    SET p_message = IF(p_damage_found = 1, 'Inspection recorded: damage found. Raise a damage request to bill it',
                       'Inspection recorded: the room is clear');
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_TENANCY_RECORD_REFUND` (IN `p_tenancy_id` INT, IN `p_amount` DECIMAL(10,2), IN `p_method_id` INT, IN `p_reference_no` VARCHAR(100), IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_new_id` INT)   proc: BEGIN
    DECLARE v_errno    INT DEFAULT 0;
    DECLARE v_status   INT DEFAULT NULL;
    DECLARE v_advance  DECIMAL(10,2) DEFAULT 0;
    DECLARE v_refunded DECIMAL(10,2) DEFAULT 0;
    DECLARE v_used     DECIMAL(10,2) DEFAULT 0;
    DECLARE v_left     DECIMAL(10,2) DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_new_id = NULL;
    SET p_reference_no = NULLIF(TRIM(p_reference_no), '');

    IF p_tenancy_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Tenancy id is required'; LEAVE proc;
    END IF;
    IF p_amount IS NULL OR p_amount <= 0 THEN
        SET p_status_code = 1; SET p_message = 'The refund amount must be more than zero'; LEAVE proc;
    END IF;
    IF p_method_id IS NULL OR p_method_id NOT IN (1, 4, 5, 7) THEN
        SET p_status_code = 1; SET p_message = 'Refund method must be UPI, Cash, Bank transfer or Other'; LEAVE proc;
    END IF;
    IF p_reference_no IS NOT NULL AND CHAR_LENGTH(p_reference_no) > 100 THEN
        SET p_status_code = 1; SET p_message = 'Reference number is too long (max 100)'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;

    START TRANSACTION;
    SELECT int_status_id, dec_advance_amount, IFNULL(dec_deposit_refunded, 0)
      INTO v_status, v_advance, v_refunded
      FROM t_tenancy WHERE int_tenancy_id = p_tenancy_id FOR UPDATE;
    IF v_status IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Tenancy not found'; LEAVE proc;
    END IF;
    IF v_status <> 3 THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'The advance can be refunded only after the tenancy has ended'; LEAVE proc;
    END IF;

    SELECT IFNULL(SUM(dec_amount), 0) INTO v_used
      FROM t_payment
     WHERE int_tenancy_id = p_tenancy_id AND int_payment_method_id = 6 AND int_payment_purpose_id = 1 AND int_status_id = 2;
    SET v_left = GREATEST(0, v_advance - v_used - v_refunded);
    IF v_left <= 0 THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'No advance is left to refund'; LEAVE proc;
    END IF;
    IF p_amount > v_left THEN
        ROLLBACK; SET p_status_code = 3;
        SET p_message = CONCAT('Only Rs ', v_left, ' of the advance is left to refund');
        LEAVE proc;
    END IF;

    INSERT INTO t_payment (int_tenancy_id, int_payment_purpose_id, int_payment_method_id, dec_amount, dtm_paid_at,
                           vch_reference_no, int_status_id, int_recorded_by)
    VALUES (p_tenancy_id, 3, p_method_id, p_amount, NOW(), p_reference_no, 2, p_actor_id);
    SET p_new_id = LAST_INSERT_ID();

    UPDATE t_tenancy SET dec_deposit_refunded = v_refunded + p_amount WHERE int_tenancy_id = p_tenancy_id;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'TENANCY_ADVANCE_REFUND', 'TENANCY', p_tenancy_id,
            JSON_OBJECT('amount', p_amount, 'methodId', p_method_id, 'refundPaymentId', p_new_id,
                        'leftAfter', v_left - p_amount));
    COMMIT;

    SET p_message = 'Refund recorded';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_UNIT_DELETE` (IN `p_unit_id` INT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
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

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_UNIT_DROPDOWN` ()   BEGIN
    SELECT u.int_unit_id, u.vch_code, u.vch_name, u.int_status_id, s.vch_code AS vch_status_code
      FROM m_unit u
      JOIN m_unit_status s ON s.int_unit_status_id = u.int_status_id
     WHERE u.tny_is_active = 1
     ORDER BY u.int_floor_id DESC, u.vch_code;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_UNIT_GET_ALL` (IN `p_page` INT, IN `p_size` INT, IN `p_search` VARCHAR(100), IN `p_floor_id` INT, IN `p_status_id` INT, IN `p_listed` TINYINT, IN `p_include_inactive` TINYINT, OUT `p_total_rows` INT)   BEGIN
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

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_UNIT_GET_BY_ID` (IN `p_unit_id` INT)   BEGIN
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

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_UNIT_INSERT` (IN `p_code` VARCHAR(20), IN `p_name` VARCHAR(100), IN `p_description` TEXT, IN `p_floor_id` INT, IN `p_bedrooms` INT, IN `p_bathrooms` INT, IN `p_area_sqft` INT, IN `p_monthly_rent` DECIMAL(10,2), IN `p_maintenance` DECIMAL(10,2), IN `p_security_deposit` DECIMAL(10,2), IN `p_advance_months` INT, IN `p_amenities` TEXT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_new_id` INT)   proc: BEGIN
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

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_UNIT_PHOTO_DELETE` (IN `p_photo_id` INT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno    INT DEFAULT 0;
    DECLARE v_unit     INT DEFAULT NULL;
    DECLARE v_was_cover TINYINT DEFAULT 0;
    DECLARE v_next     INT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';

    IF p_photo_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Photo id is required'; LEAVE proc;
    END IF;
    SELECT int_unit_id, tny_is_cover INTO v_unit, v_was_cover
      FROM t_unit_photo WHERE int_unit_photo_id = p_photo_id AND tny_is_active = 1;
    IF v_unit IS NULL THEN
        SET p_status_code = 2; SET p_message = 'Photo not found'; LEAVE proc;
    END IF;

    START TRANSACTION;
    UPDATE t_unit_photo SET tny_is_active = 0, tny_is_cover = 0 WHERE int_unit_photo_id = p_photo_id;

    IF v_was_cover = 1 THEN
        SELECT int_unit_photo_id INTO v_next
          FROM t_unit_photo
         WHERE int_unit_id = v_unit AND tny_is_active = 1
         ORDER BY int_sort_order, int_unit_photo_id LIMIT 1;
        IF v_next IS NOT NULL THEN
            UPDATE t_unit_photo SET tny_is_cover = 1 WHERE int_unit_photo_id = v_next;
        END IF;
    END IF;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'UNIT_PHOTO_DELETE', 'UNIT', v_unit, JSON_OBJECT('photoId', p_photo_id));
    COMMIT;
    SET p_message = 'Photo removed';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_UNIT_PHOTO_GET_BY_ID` (IN `p_photo_id` INT)   BEGIN
    SELECT p.int_unit_photo_id, p.int_unit_id, p.vch_file_path, p.vch_caption, p.int_sort_order,
           p.tny_is_cover, p.dtm_created_at,
           IF(u.tny_is_active = 1 AND u.tny_is_listed = 1 AND u.int_status_id = 1, 1, 0) AS tny_is_public
      FROM t_unit_photo p
      JOIN m_unit u ON u.int_unit_id = p.int_unit_id
     WHERE p.int_unit_photo_id = p_photo_id AND p.tny_is_active = 1;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_UNIT_PHOTO_GET_BY_UNIT` (IN `p_unit_id` INT)   BEGIN
    SELECT int_unit_photo_id, int_unit_id, vch_file_path, vch_caption, int_sort_order,
           tny_is_cover, dtm_created_at
      FROM t_unit_photo
     WHERE int_unit_id = p_unit_id AND tny_is_active = 1
     ORDER BY tny_is_cover DESC, int_sort_order, int_unit_photo_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_UNIT_PHOTO_INSERT` (IN `p_unit_id` INT, IN `p_file_path` VARCHAR(500), IN `p_caption` VARCHAR(150), IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_new_id` INT)   proc: BEGIN
    DECLARE v_errno  INT DEFAULT 0;
    DECLARE v_active TINYINT DEFAULT NULL;
    DECLARE v_count  INT DEFAULT 0;
    DECLARE v_sort   INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_new_id = NULL;

    SET p_file_path = TRIM(IFNULL(p_file_path, ''));
    SET p_caption   = NULLIF(TRIM(p_caption), '');

    IF p_unit_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Unit id is required'; LEAVE proc;
    END IF;
    IF p_file_path = '' OR CHAR_LENGTH(p_file_path) > 500 THEN
        SET p_status_code = 1; SET p_message = 'File path is required (max 500 characters)'; LEAVE proc;
    END IF;
    IF p_caption IS NOT NULL AND CHAR_LENGTH(p_caption) > 150 THEN
        SET p_status_code = 1; SET p_message = 'Caption is too long (max 150)'; LEAVE proc;
    END IF;

    SELECT tny_is_active INTO v_active FROM m_unit WHERE int_unit_id = p_unit_id;
    IF v_active IS NULL THEN
        SET p_status_code = 2; SET p_message = 'Unit not found'; LEAVE proc;
    END IF;
    IF v_active = 0 THEN
        SET p_status_code = 3; SET p_message = 'Photos cannot be added to a deleted unit'; LEAVE proc;
    END IF;

    SELECT COUNT(*), IFNULL(MAX(int_sort_order), 0) INTO v_count, v_sort
      FROM t_unit_photo WHERE int_unit_id = p_unit_id AND tny_is_active = 1;
    IF v_count >= 15 THEN
        SET p_status_code = 3; SET p_message = 'A unit can have at most 15 photos'; LEAVE proc;
    END IF;

    START TRANSACTION;
    INSERT INTO t_unit_photo (int_unit_id, vch_file_path, vch_caption, int_sort_order, tny_is_cover)
    VALUES (p_unit_id, p_file_path, p_caption, v_sort + 1, IF(v_count = 0, 1, 0));
    SET p_new_id = LAST_INSERT_ID();

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'UNIT_PHOTO_ADD', 'UNIT', p_unit_id, JSON_OBJECT('photoId', p_new_id));
    COMMIT;
    SET p_message = 'Photo added';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_UNIT_PHOTO_SET_COVER` (IN `p_photo_id` INT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno INT DEFAULT 0;
    DECLARE v_unit  INT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';

    IF p_photo_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Photo id is required'; LEAVE proc;
    END IF;
    SELECT int_unit_id INTO v_unit FROM t_unit_photo WHERE int_unit_photo_id = p_photo_id AND tny_is_active = 1;
    IF v_unit IS NULL THEN
        SET p_status_code = 2; SET p_message = 'Photo not found'; LEAVE proc;
    END IF;

    START TRANSACTION;
    UPDATE t_unit_photo SET tny_is_cover = 0 WHERE int_unit_id = v_unit;
    UPDATE t_unit_photo SET tny_is_cover = 1 WHERE int_unit_photo_id = p_photo_id;
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'UNIT_PHOTO_COVER', 'UNIT', v_unit, JSON_OBJECT('photoId', p_photo_id));
    COMMIT;
    SET p_message = 'Cover photo set';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_UNIT_PHOTO_UPDATE` (IN `p_photo_id` INT, IN `p_caption` VARCHAR(150), IN `p_sort_order` INT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno INT DEFAULT 0;
    DECLARE v_unit  INT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    SET p_caption = NULLIF(TRIM(p_caption), '');

    IF p_photo_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Photo id is required'; LEAVE proc;
    END IF;
    IF p_caption IS NOT NULL AND CHAR_LENGTH(p_caption) > 150 THEN
        SET p_status_code = 1; SET p_message = 'Caption is too long (max 150)'; LEAVE proc;
    END IF;
    IF p_sort_order IS NOT NULL AND (p_sort_order < 0 OR p_sort_order > 1000) THEN
        SET p_status_code = 1; SET p_message = 'Sort order must be between 0 and 1000'; LEAVE proc;
    END IF;

    SELECT int_unit_id INTO v_unit FROM t_unit_photo WHERE int_unit_photo_id = p_photo_id AND tny_is_active = 1;
    IF v_unit IS NULL THEN
        SET p_status_code = 2; SET p_message = 'Photo not found'; LEAVE proc;
    END IF;

    START TRANSACTION;
    UPDATE t_unit_photo
       SET vch_caption = p_caption,
           int_sort_order = IFNULL(p_sort_order, int_sort_order)
     WHERE int_unit_photo_id = p_photo_id;
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'UNIT_PHOTO_UPDATE', 'UNIT', v_unit, JSON_OBJECT('photoId', p_photo_id));
    COMMIT;
    SET p_message = 'Photo updated';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_UNIT_PUBLIC_GET_ALL` (IN `p_page` INT, IN `p_size` INT, IN `p_search` VARCHAR(100), IN `p_bedrooms` INT, IN `p_max_rent` DECIMAL(10,2), OUT `p_total_rows` INT)   BEGIN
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

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_UNIT_PUBLIC_GET_BY_ID` (IN `p_unit_id` INT)   BEGIN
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

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_UNIT_RESTORE` (IN `p_unit_id` INT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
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

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_UNIT_SET_LISTED` (IN `p_unit_id` INT, IN `p_listed` TINYINT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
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

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_UNIT_SET_STATUS` (IN `p_unit_id` INT, IN `p_status_id` INT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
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

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_UNIT_UPDATE` (IN `p_unit_id` INT, IN `p_name` VARCHAR(100), IN `p_description` TEXT, IN `p_floor_id` INT, IN `p_bedrooms` INT, IN `p_bathrooms` INT, IN `p_area_sqft` INT, IN `p_monthly_rent` DECIMAL(10,2), IN `p_maintenance` DECIMAL(10,2), IN `p_security_deposit` DECIMAL(10,2), IN `p_advance_months` INT, IN `p_amenities` TEXT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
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

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_USER_CHANGE_PASSWORD` (IN `p_user_id` INT, IN `p_password_hash` VARCHAR(255), IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno     INT DEFAULT 0;
    DECLARE v_role_code VARCHAR(30);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';

    IF p_user_id IS NULL OR p_password_hash IS NULL OR TRIM(p_password_hash) = '' THEN
        SET p_status_code = 1; SET p_message = 'User id and password are required'; LEAVE proc;
    END IF;
    SELECT r.vch_code INTO v_role_code
      FROM t_user u JOIN m_role r ON r.int_role_id = u.int_role_id
     WHERE u.int_user_id = p_user_id;
    IF v_role_code IS NULL THEN
        SET p_status_code = 2; SET p_message = 'User not found'; LEAVE proc;
    END IF;
    IF v_role_code NOT IN ('OWNER', 'ADMIN') THEN
        SET p_status_code = 3; SET p_message = 'Tenants log in with OTP and have no password'; LEAVE proc;
    END IF;

    START TRANSACTION;
    UPDATE t_user SET vch_password_hash = p_password_hash WHERE int_user_id = p_user_id;
    UPDATE t_refresh_token SET dtm_revoked_at = NOW()
     WHERE int_user_id = p_user_id AND dtm_revoked_at IS NULL;
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id)
    VALUES (p_actor_id, 'PASSWORD_CHANGE', 'USER', p_user_id);
    COMMIT;
    SET p_message = 'Password changed';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_USER_DELETE` (IN `p_user_id` INT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno     INT DEFAULT 0;
    DECLARE v_role_code VARCHAR(30);
    DECLARE v_active    TINYINT;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';

    IF p_user_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'User id is required'; LEAVE proc;
    END IF;

    SELECT r.vch_code, u.tny_is_active INTO v_role_code, v_active
      FROM t_user u JOIN m_role r ON r.int_role_id = u.int_role_id
     WHERE u.int_user_id = p_user_id;
    IF v_role_code IS NULL THEN
        SET p_status_code = 2; SET p_message = 'User not found'; LEAVE proc;
    END IF;
    IF v_active = 0 THEN
        SET p_status_code = 1; SET p_message = 'User is already inactive'; LEAVE proc;
    END IF;
    IF v_role_code = 'OWNER' THEN
        SET p_status_code = 3; SET p_message = 'The owner account cannot be deactivated'; LEAVE proc;
    END IF;
    IF p_actor_id IS NOT NULL AND p_actor_id = p_user_id THEN
        SET p_status_code = 3; SET p_message = 'You cannot deactivate your own account'; LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM t_tenancy WHERE int_user_id = p_user_id AND int_status_id IN (1, 2)) THEN
        SET p_status_code = 3; SET p_message = 'User has a live tenancy and cannot be deactivated'; LEAVE proc;
    END IF;

    START TRANSACTION;
    UPDATE t_user SET tny_is_active = 0 WHERE int_user_id = p_user_id;
    UPDATE t_refresh_token SET dtm_revoked_at = NOW()
     WHERE int_user_id = p_user_id AND dtm_revoked_at IS NULL;
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id)
    VALUES (p_actor_id, 'USER_DEACTIVATE', 'USER', p_user_id);
    COMMIT;
    SET p_message = 'User deactivated';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_USER_DROPDOWN` (IN `p_role_id` INT)   BEGIN
    SELECT int_user_id AS id, vch_name AS name, vch_phone AS phone
      FROM t_user
     WHERE tny_is_active = 1
       AND (p_role_id IS NULL OR int_role_id = p_role_id)
     ORDER BY vch_name;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_USER_GET_ALL` (IN `p_page` INT, IN `p_size` INT, IN `p_search` VARCHAR(100), IN `p_role_id` INT, IN `p_is_active` TINYINT, OUT `p_total_rows` INT)   BEGIN
    DECLARE v_offset INT;
    DECLARE v_like   VARCHAR(110);

    IF p_page IS NULL OR p_page < 1 THEN SET p_page = 1; END IF;
    IF p_size IS NULL OR p_size < 1 THEN SET p_size = 10; END IF;
    IF p_size > 100 THEN SET p_size = 100; END IF;
    SET v_offset = (p_page - 1) * p_size;
    SET v_like = IF(p_search IS NULL OR TRIM(p_search) = '', NULL, CONCAT('%', TRIM(p_search), '%'));

    SELECT COUNT(*) INTO p_total_rows
      FROM t_user u
     WHERE (p_role_id   IS NULL OR u.int_role_id  = p_role_id)
       AND (p_is_active IS NULL OR u.tny_is_active = p_is_active)
       AND (v_like IS NULL OR u.vch_name LIKE v_like OR u.vch_phone LIKE v_like OR u.vch_email LIKE v_like OR u.vch_username LIKE v_like);

    SELECT u.int_user_id, u.vch_name, u.vch_username, u.vch_phone, u.vch_email,
           u.int_role_id, r.vch_code AS vch_role_code, r.vch_name AS vch_role_name,
           u.tny_whatsapp_opt_in, u.tny_is_active, u.dtm_last_login_at,
           u.dtm_created_at, u.dtm_updated_at
      FROM t_user u
      JOIN m_role r ON r.int_role_id = u.int_role_id
     WHERE (p_role_id   IS NULL OR u.int_role_id  = p_role_id)
       AND (p_is_active IS NULL OR u.tny_is_active = p_is_active)
       AND (v_like IS NULL OR u.vch_name LIKE v_like OR u.vch_phone LIKE v_like OR u.vch_email LIKE v_like OR u.vch_username LIKE v_like)
     ORDER BY u.int_role_id, u.vch_name
     LIMIT v_offset, p_size;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_USER_GET_BY_ID` (IN `p_user_id` INT)   BEGIN
    SELECT u.int_user_id, u.vch_name, u.vch_username, u.vch_phone, u.vch_email,
           u.int_role_id, r.vch_code AS vch_role_code, r.vch_name AS vch_role_name,
           u.tny_whatsapp_opt_in, u.tny_is_active, u.dtm_last_login_at,
           u.dtm_created_at, u.dtm_updated_at
      FROM t_user u
      JOIN m_role r ON r.int_role_id = u.int_role_id
     WHERE u.int_user_id = p_user_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_USER_INSERT` (IN `p_name` VARCHAR(150), IN `p_username` VARCHAR(50), IN `p_phone` VARCHAR(20), IN `p_email` VARCHAR(150), IN `p_password_hash` VARCHAR(255), IN `p_role_id` INT, IN `p_whatsapp_opt_in` TINYINT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255), OUT `p_new_id` INT)   proc: BEGIN
    DECLARE v_errno     INT DEFAULT 0;
    DECLARE v_role_code VARCHAR(30);
    DECLARE v_hash      VARCHAR(255);

    DECLARE EXIT HANDLER FOR 1062
    BEGIN
        ROLLBACK;
        SET p_status_code = 1; SET p_message = 'Phone number or username already registered';
    END;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_new_id = NULL;

    SET p_name     = TRIM(p_name);
    SET p_username = NULLIF(TRIM(p_username), '');
    SET p_phone    = TRIM(p_phone);
    SET p_email    = NULLIF(TRIM(p_email), '');

    IF p_name IS NULL OR p_name = '' THEN
        SET p_status_code = 1; SET p_message = 'Name is required'; LEAVE proc;
    END IF;
    IF p_username IS NOT NULL AND p_username NOT REGEXP '^[A-Za-z][A-Za-z0-9._-]{2,49}$' THEN
        SET p_status_code = 1; SET p_message = 'Username must start with a letter and be 3 to 50 characters (letters, digits, . _ -)'; LEAVE proc;
    END IF;
    IF CHAR_LENGTH(p_name) > 150 THEN
        SET p_status_code = 1; SET p_message = 'Name is too long (max 150)'; LEAVE proc;
    END IF;
    IF p_phone IS NULL OR p_phone NOT REGEXP '^[0-9]{10,15}$' THEN
        SET p_status_code = 1; SET p_message = 'Phone must be 10 to 15 digits'; LEAVE proc;
    END IF;
    IF p_email IS NOT NULL AND p_email NOT REGEXP '^[^@ ]+@[^@ ]+[.][^@ ]+$' THEN
        SET p_status_code = 1; SET p_message = 'Email is not valid'; LEAVE proc;
    END IF;

    SELECT vch_code INTO v_role_code
      FROM m_role WHERE int_role_id = p_role_id AND tny_is_active = 1;
    IF v_role_code IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Invalid role'; LEAVE proc;
    END IF;
    IF v_role_code = 'OWNER' THEN
        SET p_status_code = 3; SET p_message = 'An OWNER cannot be created here'; LEAVE proc;
    END IF;

    SET v_hash = NULLIF(TRIM(p_password_hash), '');
    IF v_role_code = 'ADMIN' AND v_hash IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Password is required for an admin'; LEAVE proc;
    END IF;
    IF v_role_code = 'TENANT' THEN
        SET v_hash = NULL;   
    END IF;

    IF p_actor_id IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 2; SET p_message = 'Acting user not found'; LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM t_user WHERE vch_phone = p_phone) THEN
        SET p_status_code = 1; SET p_message = 'Phone number already registered'; LEAVE proc;
    END IF;
    IF p_username IS NOT NULL AND EXISTS (SELECT 1 FROM t_user WHERE vch_username = p_username) THEN
        SET p_status_code = 1; SET p_message = 'Username already taken'; LEAVE proc;
    END IF;

    START TRANSACTION;
    INSERT INTO t_user (vch_name, vch_username, vch_phone, vch_email, vch_password_hash, int_role_id, tny_whatsapp_opt_in)
    VALUES (p_name, p_username, p_phone, p_email, v_hash, p_role_id, IFNULL(p_whatsapp_opt_in, 1));
    SET p_new_id = LAST_INSERT_ID();

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'USER_CREATE', 'USER', p_new_id,
            JSON_OBJECT('name', p_name, 'username', p_username, 'phone', p_phone, 'role', v_role_code));
    COMMIT;
    SET p_message = 'User created';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_USER_RECORD_LOGIN` (IN `p_user_id` INT, IN `p_ip` VARCHAR(45), OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';

    IF p_user_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_user_id) THEN
        SET p_status_code = 2; SET p_message = 'User not found'; LEAVE proc;
    END IF;

    START TRANSACTION;
    UPDATE t_user SET dtm_last_login_at = NOW() WHERE int_user_id = p_user_id;
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, vch_ip)
    VALUES (p_user_id, 'LOGIN', 'USER', p_user_id, p_ip);
    COMMIT;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_USER_RESTORE` (IN `p_user_id` INT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno  INT DEFAULT 0;
    DECLARE v_active TINYINT;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';

    IF p_user_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'User id is required'; LEAVE proc;
    END IF;
    SELECT tny_is_active INTO v_active FROM t_user WHERE int_user_id = p_user_id;
    IF v_active IS NULL THEN
        SET p_status_code = 2; SET p_message = 'User not found'; LEAVE proc;
    END IF;
    IF v_active = 1 THEN
        SET p_status_code = 1; SET p_message = 'User is already active'; LEAVE proc;
    END IF;

    START TRANSACTION;
    UPDATE t_user SET tny_is_active = 1 WHERE int_user_id = p_user_id;
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id)
    VALUES (p_actor_id, 'USER_RESTORE', 'USER', p_user_id);
    COMMIT;
    SET p_message = 'User restored';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `USP_USER_UPDATE` (IN `p_user_id` INT, IN `p_name` VARCHAR(150), IN `p_username` VARCHAR(50), IN `p_phone` VARCHAR(20), IN `p_email` VARCHAR(150), IN `p_whatsapp_opt_in` TINYINT, IN `p_actor_id` INT, OUT `p_status_code` INT, OUT `p_message` VARCHAR(255))   proc: BEGIN
    DECLARE v_errno INT DEFAULT 0;
    DECLARE v_old_name     VARCHAR(150);
    DECLARE v_old_username VARCHAR(50);
    DECLARE v_old_phone    VARCHAR(20);
    DECLARE v_old_email    VARCHAR(150);

    DECLARE EXIT HANDLER FOR 1062
    BEGIN
        ROLLBACK;
        SET p_status_code = 1; SET p_message = 'Phone number or username already registered';
    END;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';

    SET p_name     = TRIM(p_name);
    SET p_username = NULLIF(TRIM(p_username), '');
    SET p_phone    = TRIM(p_phone);
    SET p_email    = NULLIF(TRIM(p_email), '');

    IF p_user_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'User id is required'; LEAVE proc;
    END IF;
    IF p_name IS NULL OR p_name = '' THEN
        SET p_status_code = 1; SET p_message = 'Name is required'; LEAVE proc;
    END IF;
    IF p_username IS NOT NULL AND p_username NOT REGEXP '^[A-Za-z][A-Za-z0-9._-]{2,49}$' THEN
        SET p_status_code = 1; SET p_message = 'Username must start with a letter and be 3 to 50 characters (letters, digits, . _ -)'; LEAVE proc;
    END IF;
    IF CHAR_LENGTH(p_name) > 150 THEN
        SET p_status_code = 1; SET p_message = 'Name is too long (max 150)'; LEAVE proc;
    END IF;
    IF p_phone IS NULL OR p_phone NOT REGEXP '^[0-9]{10,15}$' THEN
        SET p_status_code = 1; SET p_message = 'Phone must be 10 to 15 digits'; LEAVE proc;
    END IF;
    IF p_email IS NOT NULL AND p_email NOT REGEXP '^[^@ ]+@[^@ ]+[.][^@ ]+$' THEN
        SET p_status_code = 1; SET p_message = 'Email is not valid'; LEAVE proc;
    END IF;

    SELECT vch_name, vch_username, vch_phone, vch_email
      INTO v_old_name, v_old_username, v_old_phone, v_old_email
      FROM t_user WHERE int_user_id = p_user_id;
    IF v_old_phone IS NULL THEN
        SET p_status_code = 2; SET p_message = 'User not found'; LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM t_user WHERE vch_phone = p_phone AND int_user_id <> p_user_id) THEN
        SET p_status_code = 1; SET p_message = 'Phone number already registered'; LEAVE proc;
    END IF;
    IF p_username IS NOT NULL
       AND EXISTS (SELECT 1 FROM t_user WHERE vch_username = p_username AND int_user_id <> p_user_id) THEN
        SET p_status_code = 1; SET p_message = 'Username already taken'; LEAVE proc;
    END IF;

    START TRANSACTION;
    UPDATE t_user
       SET vch_name = p_name,
           vch_username = p_username,
           vch_phone = p_phone,
           vch_email = p_email,
           tny_whatsapp_opt_in = IFNULL(p_whatsapp_opt_in, tny_whatsapp_opt_in)
     WHERE int_user_id = p_user_id;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_before, jsn_after)
    VALUES (p_actor_id, 'USER_UPDATE', 'USER', p_user_id,
            JSON_OBJECT('name', v_old_name, 'username', v_old_username, 'phone', v_old_phone, 'email', v_old_email),
            JSON_OBJECT('name', p_name, 'username', p_username, 'phone', p_phone, 'email', p_email));
    COMMIT;
    SET p_message = 'User updated';
END$$

--
-- Functions
--
CREATE DEFINER=`root`@`localhost` FUNCTION `UFN_MASTER_IS_EXTENSIBLE` (`p_master` VARCHAR(40)) RETURNS TINYINT(1) DETERMINISTIC BEGIN
    RETURN IF(p_master IN ('DAMAGE_CATEGORY', 'DOCUMENT_TYPE'), 1, 0);
END$$

CREATE DEFINER=`root`@`localhost` FUNCTION `UFN_MASTER_IS_VALID` (`p_master` VARCHAR(40)) RETURNS TINYINT(1) DETERMINISTIC BEGIN
    RETURN IF(p_master IN ('ROLE', 'TENANCY_STATUS', 'UNIT_STATUS', 'APPLICATION_STATUS',
                           'BILL_STATUS', 'PAYMENT_STATUS', 'PAYMENT_METHOD', 'PAYMENT_PURPOSE',
                           'BILL_ITEM_TYPE', 'DAMAGE_STATUS', 'DAMAGE_SEVERITY', 'DAMAGE_CATEGORY',
                           'COST_BEARER', 'DOCUMENT_TYPE', 'NOTIFICATION_CHANNEL',
                           'NOTIFICATION_STATUS'), 1, 0);
END$$

DELIMITER ;

-- --------------------------------------------------------

--
-- Table structure for table `m_agreement_template`
--

CREATE TABLE `m_agreement_template` (
  `int_agreement_template_id` int(11) NOT NULL,
  `vch_name` varchar(150) NOT NULL,
  `txt_body` longtext NOT NULL,
  `int_version` int(11) NOT NULL DEFAULT 1,
  `tny_is_default` tinyint(4) NOT NULL DEFAULT 0,
  `tny_is_active` tinyint(4) NOT NULL DEFAULT 1,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Dumping data for table `m_agreement_template`
--

INSERT INTO `m_agreement_template` (`int_agreement_template_id`, `vch_name`, `txt_body`, `int_version`, `tny_is_default`, `tny_is_active`, `dtm_created_at`, `dtm_updated_at`) VALUES
(1, 'Standard rent agreement', 'This agreement is made on [start_date] between Shuvadeep (Owner) and [tenant_name] (Tenant) for [unit].\n1. Monthly rent ₹[rent] payable on or before the [due_day] of each month.\n2. Security deposit ₹[deposit], refundable at vacating after deductions for damages beyond normal wear.\n3. Term: 11 months from [start_date], renewable by mutual consent.\n4. Either party must give 2 months\' written notice (through the portal) before vacating.', 1, 1, 1, '2026-11-26 11:28:56', '2026-11-27 16:46:18');

-- --------------------------------------------------------

--
-- Table structure for table `m_application_status`
--

CREATE TABLE `m_application_status` (
  `int_application_status_id` int(11) NOT NULL,
  `vch_code` varchar(30) NOT NULL,
  `vch_name` varchar(100) NOT NULL,
  `int_sort_order` int(11) NOT NULL DEFAULT 0,
  `tny_is_active` tinyint(4) NOT NULL DEFAULT 1,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Dumping data for table `m_application_status`
--

INSERT INTO `m_application_status` (`int_application_status_id`, `vch_code`, `vch_name`, `int_sort_order`, `tny_is_active`, `dtm_created_at`, `dtm_updated_at`) VALUES
(1, 'PENDING', 'Pending', 1, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(2, 'VISIT_SCHEDULED', 'Visit scheduled', 2, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(3, 'APPROVED', 'Approved', 3, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(4, 'REJECTED', 'Rejected', 4, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(5, 'WITHDRAWN', 'Withdrawn', 5, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55');

-- --------------------------------------------------------

--
-- Table structure for table `m_bill_item_type`
--

CREATE TABLE `m_bill_item_type` (
  `int_bill_item_type_id` int(11) NOT NULL,
  `vch_code` varchar(30) NOT NULL,
  `vch_name` varchar(100) NOT NULL,
  `int_sort_order` int(11) NOT NULL DEFAULT 0,
  `tny_is_active` tinyint(4) NOT NULL DEFAULT 1,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Dumping data for table `m_bill_item_type`
--

INSERT INTO `m_bill_item_type` (`int_bill_item_type_id`, `vch_code`, `vch_name`, `int_sort_order`, `tny_is_active`, `dtm_created_at`, `dtm_updated_at`) VALUES
(1, 'RENT', 'Rent', 1, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(2, 'MAINTENANCE', 'Maintenance', 2, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(3, 'ELECTRICITY', 'Electricity', 3, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(4, 'WATER', 'Water', 4, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(5, 'DAMAGE_CHARGE', 'Damage charge', 5, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(6, 'LATE_FEE', 'Late fee', 6, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(7, 'ADVANCE_ADJUSTMENT', 'Advance adjustment', 7, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(8, 'ADJUSTMENT', 'Adjustment', 8, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(9, 'OTHER', 'Other', 9, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55');

-- --------------------------------------------------------

--
-- Table structure for table `m_bill_status`
--

CREATE TABLE `m_bill_status` (
  `int_bill_status_id` int(11) NOT NULL,
  `vch_code` varchar(30) NOT NULL,
  `vch_name` varchar(100) NOT NULL,
  `int_sort_order` int(11) NOT NULL DEFAULT 0,
  `tny_is_active` tinyint(4) NOT NULL DEFAULT 1,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Dumping data for table `m_bill_status`
--

INSERT INTO `m_bill_status` (`int_bill_status_id`, `vch_code`, `vch_name`, `int_sort_order`, `tny_is_active`, `dtm_created_at`, `dtm_updated_at`) VALUES
(1, 'DRAFT', 'Draft', 1, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(2, 'ISSUED', 'Issued', 2, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(3, 'PARTIALLY_PAID', 'Partially paid', 3, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(4, 'PAID', 'Paid', 4, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(5, 'OVERDUE', 'Overdue', 5, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(6, 'PAID_FROM_ADVANCE', 'Paid from advance', 6, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(7, 'CANCELLED', 'Cancelled', 7, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55');

-- --------------------------------------------------------

--
-- Table structure for table `m_cost_bearer`
--

CREATE TABLE `m_cost_bearer` (
  `int_cost_bearer_id` int(11) NOT NULL,
  `vch_code` varchar(30) NOT NULL,
  `vch_name` varchar(100) NOT NULL,
  `int_sort_order` int(11) NOT NULL DEFAULT 0,
  `tny_is_active` tinyint(4) NOT NULL DEFAULT 1,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Dumping data for table `m_cost_bearer`
--

INSERT INTO `m_cost_bearer` (`int_cost_bearer_id`, `vch_code`, `vch_name`, `int_sort_order`, `tny_is_active`, `dtm_created_at`, `dtm_updated_at`) VALUES
(1, 'OWNER', 'Owner', 1, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(2, 'TENANT', 'Tenant', 2, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(3, 'SPLIT', 'Split 50 / 50', 3, 1, '2026-11-26 11:28:55', '2026-11-26 15:40:12');

-- --------------------------------------------------------

--
-- Table structure for table `m_damage_category`
--

CREATE TABLE `m_damage_category` (
  `int_damage_category_id` int(11) NOT NULL,
  `vch_code` varchar(30) NOT NULL,
  `vch_name` varchar(100) NOT NULL,
  `int_sort_order` int(11) NOT NULL DEFAULT 0,
  `tny_is_active` tinyint(4) NOT NULL DEFAULT 1,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Dumping data for table `m_damage_category`
--

INSERT INTO `m_damage_category` (`int_damage_category_id`, `vch_code`, `vch_name`, `int_sort_order`, `tny_is_active`, `dtm_created_at`, `dtm_updated_at`) VALUES
(1, 'PLUMBING', 'Plumbing', 1, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(2, 'WASH_BASIN_BROKEN', 'Wash basin broken', 2, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(3, 'ELECTRICAL', 'Electrical', 3, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(4, 'WALL_PAINT', 'Wall / paint', 4, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(5, 'DOOR_WINDOW', 'Door / window', 5, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(6, 'APPLIANCE', 'Appliance', 6, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(7, 'OTHER', 'Other', 7, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55');

-- --------------------------------------------------------

--
-- Table structure for table `m_damage_severity`
--

CREATE TABLE `m_damage_severity` (
  `int_damage_severity_id` int(11) NOT NULL,
  `vch_code` varchar(30) NOT NULL,
  `vch_name` varchar(100) NOT NULL,
  `int_sort_order` int(11) NOT NULL DEFAULT 0,
  `tny_is_active` tinyint(4) NOT NULL DEFAULT 1,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Dumping data for table `m_damage_severity`
--

INSERT INTO `m_damage_severity` (`int_damage_severity_id`, `vch_code`, `vch_name`, `int_sort_order`, `tny_is_active`, `dtm_created_at`, `dtm_updated_at`) VALUES
(1, 'MAJOR', 'Major', 1, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(2, 'MINOR', 'Minor', 2, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55');

-- --------------------------------------------------------

--
-- Table structure for table `m_damage_status`
--

CREATE TABLE `m_damage_status` (
  `int_damage_status_id` int(11) NOT NULL,
  `vch_code` varchar(30) NOT NULL,
  `vch_name` varchar(100) NOT NULL,
  `int_sort_order` int(11) NOT NULL DEFAULT 0,
  `tny_is_active` tinyint(4) NOT NULL DEFAULT 1,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Dumping data for table `m_damage_status`
--

INSERT INTO `m_damage_status` (`int_damage_status_id`, `vch_code`, `vch_name`, `int_sort_order`, `tny_is_active`, `dtm_created_at`, `dtm_updated_at`) VALUES
(1, 'SUBMITTED', 'Submitted', 1, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(2, 'UNDER_REVIEW', 'Under review', 2, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(3, 'APPROVED', 'Approved', 3, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(4, 'REJECTED', 'Rejected', 4, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(5, 'IN_PROGRESS', 'In progress', 5, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(6, 'RESOLVED', 'Resolved', 6, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(7, 'CLOSED', 'Closed', 7, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55');

-- --------------------------------------------------------

--
-- Table structure for table `m_document_type`
--

CREATE TABLE `m_document_type` (
  `int_document_type_id` int(11) NOT NULL,
  `vch_code` varchar(30) NOT NULL,
  `vch_name` varchar(100) NOT NULL,
  `int_sort_order` int(11) NOT NULL DEFAULT 0,
  `tny_is_active` tinyint(4) NOT NULL DEFAULT 1,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Dumping data for table `m_document_type`
--

INSERT INTO `m_document_type` (`int_document_type_id`, `vch_code`, `vch_name`, `int_sort_order`, `tny_is_active`, `dtm_created_at`, `dtm_updated_at`) VALUES
(1, 'PHOTO', 'Passport-size photo', 1, 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(2, 'AADHAAR', 'Aadhaar card', 2, 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(3, 'PAN', 'PAN card', 3, 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(4, 'PASSPORT', 'Passport', 4, 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(5, 'OTHER', 'Other', 5, 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56');

-- --------------------------------------------------------

--
-- Table structure for table `m_floor`
--

CREATE TABLE `m_floor` (
  `int_floor_id` int(11) NOT NULL,
  `vch_name` varchar(50) NOT NULL,
  `int_sort_order` int(11) NOT NULL DEFAULT 0,
  `tny_is_owner_occupied` tinyint(4) NOT NULL DEFAULT 0,
  `tny_is_active` tinyint(4) NOT NULL DEFAULT 1,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Dumping data for table `m_floor`
--

INSERT INTO `m_floor` (`int_floor_id`, `vch_name`, `int_sort_order`, `tny_is_owner_occupied`, `tny_is_active`, `dtm_created_at`, `dtm_updated_at`) VALUES
(1, 'Ground floor', 1, 1, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(2, '1st floor', 2, 1, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(3, '3rd floor', 3, 0, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(4, '4th floor', 4, 0, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55');

-- --------------------------------------------------------

--
-- Table structure for table `m_notification_channel`
--

CREATE TABLE `m_notification_channel` (
  `int_notification_channel_id` int(11) NOT NULL,
  `vch_code` varchar(30) NOT NULL,
  `vch_name` varchar(100) NOT NULL,
  `int_sort_order` int(11) NOT NULL DEFAULT 0,
  `tny_is_active` tinyint(4) NOT NULL DEFAULT 1,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Dumping data for table `m_notification_channel`
--

INSERT INTO `m_notification_channel` (`int_notification_channel_id`, `vch_code`, `vch_name`, `int_sort_order`, `tny_is_active`, `dtm_created_at`, `dtm_updated_at`) VALUES
(1, 'IN_APP', 'In-app', 1, 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(2, 'EMAIL', 'Email', 2, 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(3, 'WHATSAPP', 'WhatsApp', 3, 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(4, 'SMS', 'SMS', 4, 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56');

-- --------------------------------------------------------

--
-- Table structure for table `m_notification_status`
--

CREATE TABLE `m_notification_status` (
  `int_notification_status_id` int(11) NOT NULL,
  `vch_code` varchar(30) NOT NULL,
  `vch_name` varchar(100) NOT NULL,
  `int_sort_order` int(11) NOT NULL DEFAULT 0,
  `tny_is_active` tinyint(4) NOT NULL DEFAULT 1,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Dumping data for table `m_notification_status`
--

INSERT INTO `m_notification_status` (`int_notification_status_id`, `vch_code`, `vch_name`, `int_sort_order`, `tny_is_active`, `dtm_created_at`, `dtm_updated_at`) VALUES
(1, 'QUEUED', 'Queued', 1, 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(2, 'SENT', 'Sent', 2, 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(3, 'DELIVERED', 'Delivered', 3, 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(4, 'READ', 'Read', 4, 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(5, 'FAILED', 'Failed', 5, 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56');

-- --------------------------------------------------------

--
-- Table structure for table `m_notification_template`
--

CREATE TABLE `m_notification_template` (
  `int_notification_template_id` int(11) NOT NULL,
  `vch_code` varchar(50) NOT NULL,
  `int_notification_channel_id` int(11) NOT NULL,
  `vch_provider_template_name` varchar(100) DEFAULT NULL,
  `txt_body` text NOT NULL,
  `jsn_variables` longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_bin DEFAULT NULL CHECK (json_valid(`jsn_variables`)),
  `tny_is_active` tinyint(4) NOT NULL DEFAULT 1,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Dumping data for table `m_notification_template`
--

INSERT INTO `m_notification_template` (`int_notification_template_id`, `vch_code`, `int_notification_channel_id`, `vch_provider_template_name`, `txt_body`, `jsn_variables`, `tny_is_active`, `dtm_created_at`, `dtm_updated_at`) VALUES
(1, 'OTP', 3, 'otp_login', 'Your OTP is {{1}}. It expires in 5 minutes.', '[\"otp\"]', 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(2, 'APPLICATION_RECEIVED', 3, 'application_received', 'We received your application {{1}} for {{2}}. The owner will contact you within 2 days.', '[\"application_no\", \"unit\"]', 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(3, 'APPLICATION_NEW_OWNER', 3, 'application_new_owner', 'New application {{1}} from {{2}} for {{3}}.', '[\"application_no\", \"name\", \"unit\"]', 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(4, 'VISIT_SCHEDULED', 3, 'visit_scheduled', 'Your visit for {{1}} is scheduled on {{2}}.', '[\"unit\", \"when\"]', 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(5, 'APPLICATION_APPROVED', 3, 'application_approved', 'Your application {{1}} is approved. Login: {{2}}', '[\"application_no\", \"link\"]', 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(6, 'APPLICATION_REJECTED', 3, 'application_rejected', 'Your application {{1}} could not be approved.', '[\"application_no\"]', 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(7, 'BILL_ISSUED', 3, 'bill_issued', 'Rent bill {{1}} for {{2}}: ₹{{3}} due {{4}}. Pay: {{5}}', '[\"bill_no\", \"month\", \"amount\", \"due\", \"link\"]', 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(8, 'RENT_REMINDER', 3, 'rent_reminder', 'Reminder: rent ₹{{1}} for {{2}} is due {{3}}. Pay: {{4}}', '[\"amount\", \"month\", \"due\", \"link\"]', 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(9, 'PAYMENT_RECEIVED', 3, 'payment_received', 'We received ₹{{1}} for {{2}}. Receipt: {{3}}', '[\"amount\", \"month\", \"link\"]', 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(10, 'DAMAGE_SUBMITTED', 3, 'damage_submitted', 'Issue {{1}} reported by {{2}} ({{3}}).', '[\"request_no\", \"tenant\", \"unit\"]', 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(11, 'DAMAGE_DECISION', 3, 'damage_decision', 'Issue {{1}}: {{2}}. Your cost: ₹{{3}}.', '[\"request_no\", \"decision\", \"amount\"]', 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(12, 'NOTICE_GIVEN', 3, 'notice_given', '{{1}} gave notice. Move-out date: {{2}}.', '[\"tenant\", \"move_out\"]', 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(13, 'MOVE_OUT_CHANGED', 3, 'move_out_changed', 'Your move-out date is now {{1}}.', '[\"move_out\"]', 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(14, 'AGREEMENT_UPDATED', 3, 'agreement_updated', 'Your agreement v{{1}} is ready to view and accept.', '[\"version\"]', 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(15, 'RULES_UPDATED', 3, 'rules_updated', 'House rules were updated. Please read them in the portal.', NULL, 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56');

-- --------------------------------------------------------

--
-- Table structure for table `m_payment_method`
--

CREATE TABLE `m_payment_method` (
  `int_payment_method_id` int(11) NOT NULL,
  `vch_code` varchar(30) NOT NULL,
  `vch_name` varchar(100) NOT NULL,
  `int_sort_order` int(11) NOT NULL DEFAULT 0,
  `tny_is_active` tinyint(4) NOT NULL DEFAULT 1,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Dumping data for table `m_payment_method`
--

INSERT INTO `m_payment_method` (`int_payment_method_id`, `vch_code`, `vch_name`, `int_sort_order`, `tny_is_active`, `dtm_created_at`, `dtm_updated_at`) VALUES
(1, 'UPI', 'UPI', 1, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(2, 'CARD', 'Card', 2, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(3, 'NETBANKING', 'Net banking', 3, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(4, 'CASH', 'Cash', 4, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(5, 'BANK_TRANSFER', 'Bank transfer', 5, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(6, 'ADVANCE_ADJUST', 'Adjusted from advance', 6, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(7, 'OTHER', 'Other', 7, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55');

-- --------------------------------------------------------

--
-- Table structure for table `m_payment_purpose`
--

CREATE TABLE `m_payment_purpose` (
  `int_payment_purpose_id` int(11) NOT NULL,
  `vch_code` varchar(30) NOT NULL,
  `vch_name` varchar(100) NOT NULL,
  `int_sort_order` int(11) NOT NULL DEFAULT 0,
  `tny_is_active` tinyint(4) NOT NULL DEFAULT 1,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Dumping data for table `m_payment_purpose`
--

INSERT INTO `m_payment_purpose` (`int_payment_purpose_id`, `vch_code`, `vch_name`, `int_sort_order`, `tny_is_active`, `dtm_created_at`, `dtm_updated_at`) VALUES
(1, 'RENT', 'Monthly rent', 1, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(2, 'ADVANCE', 'Advance (2 months)', 2, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(3, 'DEPOSIT_REFUND', 'Deposit refund', 3, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55');

-- --------------------------------------------------------

--
-- Table structure for table `m_payment_status`
--

CREATE TABLE `m_payment_status` (
  `int_payment_status_id` int(11) NOT NULL,
  `vch_code` varchar(30) NOT NULL,
  `vch_name` varchar(100) NOT NULL,
  `int_sort_order` int(11) NOT NULL DEFAULT 0,
  `tny_is_active` tinyint(4) NOT NULL DEFAULT 1,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Dumping data for table `m_payment_status`
--

INSERT INTO `m_payment_status` (`int_payment_status_id`, `vch_code`, `vch_name`, `int_sort_order`, `tny_is_active`, `dtm_created_at`, `dtm_updated_at`) VALUES
(1, 'PENDING', 'Pending', 1, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(2, 'SUCCESS', 'Success', 2, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(3, 'FAILED', 'Failed', 3, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(4, 'REFUNDED', 'Refunded', 4, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55');

-- --------------------------------------------------------

--
-- Table structure for table `m_role`
--

CREATE TABLE `m_role` (
  `int_role_id` int(11) NOT NULL,
  `vch_code` varchar(30) NOT NULL,
  `vch_name` varchar(100) NOT NULL,
  `int_sort_order` int(11) NOT NULL DEFAULT 0,
  `tny_is_active` tinyint(4) NOT NULL DEFAULT 1,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Dumping data for table `m_role`
--

INSERT INTO `m_role` (`int_role_id`, `vch_code`, `vch_name`, `int_sort_order`, `tny_is_active`, `dtm_created_at`, `dtm_updated_at`) VALUES
(1, 'OWNER', 'Owner', 1, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(2, 'ADMIN', 'Admin', 2, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(3, 'TENANT', 'Tenant', 3, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55');

-- --------------------------------------------------------

--
-- Table structure for table `m_setting`
--

CREATE TABLE `m_setting` (
  `int_setting_id` int(11) NOT NULL,
  `vch_key` varchar(100) NOT NULL,
  `txt_value` text DEFAULT NULL,
  `vch_description` varchar(255) DEFAULT NULL,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Dumping data for table `m_setting`
--

INSERT INTO `m_setting` (`int_setting_id`, `vch_key`, `txt_value`, `vch_description`, `dtm_created_at`, `dtm_updated_at`) VALUES
(1, 'BILLING_DAY', '1', 'Day of month when bills are generated', '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(2, 'DUE_DAY', '5', 'Day of month rent is due', '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(3, 'LATE_FEE_TYPE', 'FLAT', 'NONE | FLAT | PERCENT', '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(4, 'LATE_FEE_VALUE', '100', 'Late fee per day (FLAT) or percent', '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(5, 'LATE_FEE_AFTER_DAY', '10', 'Late fee starts after this day of the month', '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(6, 'ADVANCE_MONTHS', '2', 'Advance paid with the application, in months of rent', '2026-11-26 11:28:56', '2026-11-26 15:40:18'),
(7, 'NOTICE_MONTHS', '2', 'Months between the leave notice and the move-out date', '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(8, 'REMINDER_DAYS_BEFORE', '3', 'Rent reminder this many days before the due date', '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(9, 'OWNER_NAME', 'Shuvadeep', 'Shown on agreements and receipts', '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(10, 'OWNER_WHATSAPP', '', 'Owner WhatsApp number', '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(11, 'PAYMENT_GATEWAY', 'MOCK', 'Gateway name', '2026-11-26 11:28:56', '2026-11-27 11:27:08'),
(12, 'PROPERTY_NAME', 'Shuvadeep Residency', 'Shown in the header and messages', '2026-11-26 11:28:56', '2026-11-26 11:28:56');

-- --------------------------------------------------------

--
-- Table structure for table `m_tenancy_status`
--

CREATE TABLE `m_tenancy_status` (
  `int_tenancy_status_id` int(11) NOT NULL,
  `vch_code` varchar(30) NOT NULL,
  `vch_name` varchar(100) NOT NULL,
  `int_sort_order` int(11) NOT NULL DEFAULT 0,
  `tny_is_active` tinyint(4) NOT NULL DEFAULT 1,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Dumping data for table `m_tenancy_status`
--

INSERT INTO `m_tenancy_status` (`int_tenancy_status_id`, `vch_code`, `vch_name`, `int_sort_order`, `tny_is_active`, `dtm_created_at`, `dtm_updated_at`) VALUES
(1, 'ACTIVE', 'Active', 1, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(2, 'NOTICE_GIVEN', 'Notice given', 2, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(3, 'ENDED', 'Ended', 3, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55');

-- --------------------------------------------------------

--
-- Table structure for table `m_unit`
--

CREATE TABLE `m_unit` (
  `int_unit_id` int(11) NOT NULL,
  `int_floor_id` int(11) NOT NULL,
  `vch_code` varchar(20) NOT NULL,
  `vch_name` varchar(100) NOT NULL,
  `txt_description` text DEFAULT NULL,
  `int_bedrooms` int(11) NOT NULL DEFAULT 0,
  `int_bathrooms` int(11) NOT NULL DEFAULT 0,
  `int_area_sqft` int(11) DEFAULT NULL,
  `dec_monthly_rent` decimal(10,2) NOT NULL DEFAULT 0.00,
  `dec_security_deposit` decimal(10,2) NOT NULL DEFAULT 0.00,
  `dec_maintenance_charge` decimal(10,2) NOT NULL DEFAULT 0.00,
  `int_advance_months` int(11) NOT NULL DEFAULT 2,
  `jsn_amenities` longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_bin DEFAULT NULL CHECK (json_valid(`jsn_amenities`)),
  `int_status_id` int(11) NOT NULL,
  `tny_is_listed` tinyint(4) NOT NULL DEFAULT 0,
  `dt_listed_from` date DEFAULT NULL,
  `tny_is_active` tinyint(4) NOT NULL DEFAULT 1,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Dumping data for table `m_unit`
--

INSERT INTO `m_unit` (`int_unit_id`, `int_floor_id`, `vch_code`, `vch_name`, `txt_description`, `int_bedrooms`, `int_bathrooms`, `int_area_sqft`, `dec_monthly_rent`, `dec_security_deposit`, `dec_maintenance_charge`, `int_advance_months`, `jsn_amenities`, `int_status_id`, `tny_is_listed`, `dt_listed_from`, `tny_is_active`, `dtm_created_at`, `dtm_updated_at`) VALUES
(1, 4, 'U4', '4th floor — Unit 4', '2 BHK, open terrace access, east-facing balcony, modular kitchen.', 2, 2, 1050, '14000.00', '28000.00', '500.00', 2, NULL, 1, 1, NULL, 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(2, 3, 'U3A', '3rd floor — Unit 3A', '2 BHK, front side, separate entrance from the main stairs.', 2, 1, 720, '11000.00', '22000.00', '500.00', 2, NULL, 2, 0, NULL, 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56'),
(3, 3, 'U3B', '3rd floor — Unit 3B', '2 BHK, back side, quieter, overlooks the garden.', 2, 1, 680, '10500.00', '21000.00', '500.00', 2, NULL, 2, 0, NULL, 1, '2026-11-26 11:28:56', '2026-11-26 11:28:56');

-- --------------------------------------------------------

--
-- Table structure for table `m_unit_status`
--

CREATE TABLE `m_unit_status` (
  `int_unit_status_id` int(11) NOT NULL,
  `vch_code` varchar(30) NOT NULL,
  `vch_name` varchar(100) NOT NULL,
  `int_sort_order` int(11) NOT NULL DEFAULT 0,
  `tny_is_active` tinyint(4) NOT NULL DEFAULT 1,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Dumping data for table `m_unit_status`
--

INSERT INTO `m_unit_status` (`int_unit_status_id`, `vch_code`, `vch_name`, `int_sort_order`, `tny_is_active`, `dtm_created_at`, `dtm_updated_at`) VALUES
(1, 'AVAILABLE', 'Available', 1, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(2, 'OCCUPIED', 'Occupied', 2, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55'),
(3, 'NOT_FOR_RENT', 'Not for rent', 3, 1, '2026-11-26 11:28:55', '2026-11-26 11:28:55');

-- --------------------------------------------------------

--
-- Table structure for table `t_activity_log`
--

CREATE TABLE `t_activity_log` (
  `bint_activity_log_id` bigint(20) NOT NULL,
  `int_user_id` int(11) DEFAULT NULL,
  `vch_action` varchar(60) NOT NULL,
  `vch_ref_type` varchar(30) DEFAULT NULL,
  `int_ref_id` int(11) DEFAULT NULL,
  `jsn_before` longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_bin DEFAULT NULL CHECK (json_valid(`jsn_before`)),
  `jsn_after` longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_bin DEFAULT NULL CHECK (json_valid(`jsn_after`)),
  `vch_ip` varchar(45) DEFAULT NULL,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Dumping data for table `t_activity_log`
--

INSERT INTO `t_activity_log` (`bint_activity_log_id`, `int_user_id`, `vch_action`, `vch_ref_type`, `int_ref_id`, `jsn_before`, `jsn_after`, `vch_ip`, `dtm_created_at`) VALUES
(1, 1, 'OWNER_BOOTSTRAP', 'USER', 1, NULL, NULL, NULL, '2026-11-26 15:39:21'),
(2, 1, 'LOGIN', 'USER', 1, NULL, NULL, '127.0.0.1', '2026-11-26 15:39:36'),
(3, 1, 'LOGIN', 'USER', 1, NULL, NULL, '127.0.0.1', '2026-11-26 15:39:38'),
(4, 1, 'LOGIN', 'USER', 1, NULL, NULL, '127.0.0.1', '2026-11-26 15:39:38'),
(5, 1, 'LOGIN', 'USER', 1, NULL, NULL, '127.0.0.1', '2026-11-26 15:39:39'),
(6, 1, 'USER_CREATE', 'USER', 2, NULL, '{\"name\": \"Admin User\", \"username\": \"admin\", \"phone\": \"9000000002\", \"role\": \"ADMIN\"}', NULL, '2026-11-26 15:39:40'),
(7, 2, 'LOGIN', 'USER', 2, NULL, NULL, '127.0.0.1', '2026-11-26 15:39:42'),
(8, 2, 'LOGIN', 'USER', 2, NULL, NULL, '127.0.0.1', '2026-11-26 15:39:42'),
(9, 2, 'USER_CREATE', 'USER', 3, NULL, '{\"name\": \"Admin Made Tenant\", \"username\": null, \"phone\": \"9000000010\", \"role\": \"TENANT\"}', NULL, '2026-11-26 15:39:43'),
(10, 1, 'USER_CREATE', 'USER', 4, NULL, '{\"name\": \"Tenant Test\", \"username\": \"tanent\", \"phone\": \"9000000003\", \"role\": \"TENANT\"}', NULL, '2026-11-26 15:39:44'),
(11, 4, 'LOGIN', 'USER', 4, NULL, NULL, '127.0.0.1', '2026-11-26 15:39:47'),
(12, 1, 'LOGIN', 'USER', 1, NULL, NULL, '127.0.0.1', '2026-11-26 15:39:55'),
(13, 2, 'PASSWORD_CHANGE', 'USER', 2, NULL, NULL, NULL, '2026-11-26 15:39:56'),
(14, 2, 'LOGIN', 'USER', 2, NULL, NULL, '127.0.0.1', '2026-11-26 15:39:56'),
(15, 2, 'PASSWORD_CHANGE', 'USER', 2, NULL, NULL, NULL, '2026-11-26 15:39:57'),
(16, 2, 'LOGIN', 'USER', 2, NULL, NULL, '127.0.0.1', '2026-11-26 15:39:57'),
(17, 1, 'USER_UPDATE', 'USER', 4, '{\"name\": \"Tenant Test\", \"username\": \"tanent\", \"phone\": \"9000000003\", \"email\": null}', '{\"name\": \"Tenant Test Renamed\", \"username\": \"tanent\", \"phone\": \"9000000003\", \"email\": \"tenant@example.com\"}', NULL, '2026-11-26 15:40:00'),
(18, 1, 'USER_DEACTIVATE', 'USER', 4, NULL, NULL, NULL, '2026-11-26 15:40:01'),
(19, 1, 'USER_RESTORE', 'USER', 4, NULL, NULL, NULL, '2026-11-26 15:40:02'),
(20, 1, 'MASTER_CREATE', 'DAMAGE_CATEGORY', 8, NULL, '{\"code\": \"ZZ_TEST_CAT\", \"name\": \"ZZ test category\", \"sort\": 99}', NULL, '2026-11-26 15:40:10'),
(21, 1, 'MASTER_UPDATE', 'DAMAGE_CATEGORY', 8, NULL, '{\"name\": \"ZZ renamed\", \"sort\": \"98\", \"active\": null}', NULL, '2026-11-26 15:40:11'),
(22, 1, 'MASTER_UPDATE', 'COST_BEARER', 3, NULL, '{\"name\": \"Split (custom share)\", \"sort\": null, \"active\": null}', NULL, '2026-11-26 15:40:11'),
(23, 1, 'MASTER_UPDATE', 'COST_BEARER', 3, NULL, '{\"name\": \"Split 50 / 50\", \"sort\": null, \"active\": null}', NULL, '2026-11-26 15:40:12'),
(24, 1, 'MASTER_DELETE', 'DAMAGE_CATEGORY', 8, NULL, NULL, NULL, '2026-11-26 15:40:12'),
(25, 1, 'FLOOR_CREATE', 'FLOOR', 5, NULL, '{\"name\": \"ZZ Test Floor\", \"sort\": 50, \"ownerOccupied\": 0}', NULL, '2026-11-26 15:40:13'),
(26, 1, 'FLOOR_UPDATE', 'FLOOR', 5, NULL, '{\"name\": \"ZZ Test Floor 2\", \"sort\": \"51\", \"ownerOccupied\": \"1\", \"active\": \"1\"}', NULL, '2026-11-26 15:40:14'),
(27, 1, 'FLOOR_DELETE', 'FLOOR', 5, NULL, NULL, NULL, '2026-11-26 15:40:15'),
(28, 1, 'SETTING_UPDATE', 'SETTING', NULL, '{\"key\": \"ADVANCE_MONTHS\", \"value\": \"2\"}', '{\"key\": \"ADVANCE_MONTHS\", \"value\": \"3\"}', NULL, '2026-11-26 15:40:16'),
(29, 1, 'SETTING_UPDATE', 'SETTING', NULL, '{\"key\": \"PAYMENT_GATEWAY\", \"value\": \"RAZORPAY\"}', '{\"key\": \"PAYMENT_GATEWAY\", \"value\": \"MOCK\"}', NULL, '2026-11-26 15:40:17'),
(30, 1, 'SETTING_UPDATE', 'SETTING', NULL, '{\"key\": \"PAYMENT_GATEWAY\", \"value\": \"MOCK\"}', '{\"key\": \"PAYMENT_GATEWAY\", \"value\": \"RAZORPAY\"}', NULL, '2026-11-26 15:40:18'),
(31, 1, 'SETTING_UPDATE', 'SETTING', NULL, '{\"key\": \"ADVANCE_MONTHS\", \"value\": \"3\"}', '{\"key\": \"ADVANCE_MONTHS\", \"value\": \"2\"}', NULL, '2026-11-26 15:40:18'),
(32, 1, 'LOGIN', 'USER', 1, NULL, NULL, '0:0:0:0:0:0:0:1', '2026-11-26 15:44:34'),
(33, 1, 'LOGIN', 'USER', 1, NULL, NULL, '127.0.0.1', '2026-11-26 15:55:35'),
(34, 2, 'LOGIN', 'USER', 2, NULL, NULL, '127.0.0.1', '2026-11-26 15:55:36'),
(35, 4, 'LOGIN', 'USER', 4, NULL, NULL, '127.0.0.1', '2026-11-26 15:55:38'),
(36, 1, 'UNIT_CREATE', 'UNIT', 4, NULL, '{\"code\": \"ZZ1\", \"name\": \"ZZ Test Unit 1\", \"floorId\": \"4\", \"rent\": \"9000.00\"}', NULL, '2026-11-26 15:55:46'),
(37, 1, 'UNIT_UPDATE', 'UNIT', 4, '{\"name\": \"ZZ Test Unit 1\", \"rent\": \"9000.00\"}', '{\"name\": \"ZZ Test Unit 1b\", \"rent\": \"9500.50\"}', NULL, '2026-11-26 15:55:48'),
(38, 1, 'UNIT_LISTED', 'UNIT', 4, NULL, '{\"listed\": \"1\"}', NULL, '2026-11-26 15:55:50'),
(39, 1, 'UNIT_STATUS', 'UNIT', 4, '{\"statusId\": \"1\"}', '{\"statusId\": \"3\"}', NULL, '2026-11-26 15:55:51'),
(40, 1, 'UNIT_STATUS', 'UNIT', 4, '{\"statusId\": \"3\"}', '{\"statusId\": \"2\"}', NULL, '2026-11-26 15:55:52'),
(41, 1, 'UNIT_STATUS', 'UNIT', 4, '{\"statusId\": \"2\"}', '{\"statusId\": \"1\"}', NULL, '2026-11-26 15:55:52'),
(42, 1, 'UNIT_LISTED', 'UNIT', 4, NULL, '{\"listed\": \"1\"}', NULL, '2026-11-26 15:55:52'),
(43, 1, 'UNIT_STATUS', 'UNIT', 4, '{\"statusId\": \"1\"}', '{\"statusId\": \"2\"}', NULL, '2026-11-26 15:55:54'),
(44, 1, 'UNIT_STATUS', 'UNIT', 4, '{\"statusId\": \"2\"}', '{\"statusId\": \"1\"}', NULL, '2026-11-26 15:55:55'),
(45, 1, 'UNIT_PHOTO_ADD', 'UNIT', 4, NULL, '{\"photoId\": \"1\"}', NULL, '2026-11-26 15:55:55'),
(46, 1, 'UNIT_PHOTO_ADD', 'UNIT', 4, NULL, '{\"photoId\": \"2\"}', NULL, '2026-11-26 15:55:55'),
(47, 1, 'UNIT_PHOTO_ADD', 'UNIT', 4, NULL, '{\"photoId\": \"3\"}', NULL, '2026-11-26 15:55:55'),
(48, 1, 'UNIT_PHOTO_ADD', 'UNIT', 4, NULL, '{\"photoId\": \"4\"}', NULL, '2026-11-26 15:56:01'),
(49, 1, 'UNIT_PHOTO_ADD', 'UNIT', 4, NULL, '{\"photoId\": \"5\"}', NULL, '2026-11-26 15:56:01'),
(50, 1, 'UNIT_PHOTO_ADD', 'UNIT', 4, NULL, '{\"photoId\": \"6\"}', NULL, '2026-11-26 15:56:01'),
(51, 1, 'UNIT_PHOTO_ADD', 'UNIT', 4, NULL, '{\"photoId\": \"7\"}', NULL, '2026-11-26 15:56:01'),
(52, 1, 'UNIT_PHOTO_ADD', 'UNIT', 4, NULL, '{\"photoId\": \"8\"}', NULL, '2026-11-26 15:56:01'),
(53, 1, 'UNIT_PHOTO_ADD', 'UNIT', 4, NULL, '{\"photoId\": \"9\"}', NULL, '2026-11-26 15:56:02'),
(54, 1, 'UNIT_PHOTO_ADD', 'UNIT', 4, NULL, '{\"photoId\": \"10\"}', NULL, '2026-11-26 15:56:02'),
(55, 1, 'UNIT_PHOTO_ADD', 'UNIT', 4, NULL, '{\"photoId\": \"11\"}', NULL, '2026-11-26 15:56:02'),
(56, 1, 'UNIT_PHOTO_ADD', 'UNIT', 4, NULL, '{\"photoId\": \"12\"}', NULL, '2026-11-26 15:56:02'),
(57, 1, 'UNIT_PHOTO_ADD', 'UNIT', 4, NULL, '{\"photoId\": \"13\"}', NULL, '2026-11-26 15:56:02'),
(58, 1, 'UNIT_PHOTO_ADD', 'UNIT', 4, NULL, '{\"photoId\": \"14\"}', NULL, '2026-11-26 15:56:03'),
(59, 1, 'UNIT_PHOTO_ADD', 'UNIT', 4, NULL, '{\"photoId\": \"15\"}', NULL, '2026-11-26 15:56:03'),
(60, 1, 'UNIT_LISTED', 'UNIT', 4, NULL, '{\"listed\": \"1\"}', NULL, '2026-11-26 15:56:07'),
(61, 1, 'UNIT_PHOTO_UPDATE', 'UNIT', 4, NULL, '{\"photoId\": \"2\"}', NULL, '2026-11-26 15:56:07'),
(62, 1, 'UNIT_PHOTO_COVER', 'UNIT', 4, NULL, '{\"photoId\": \"2\"}', NULL, '2026-11-26 15:56:08'),
(63, 1, 'UNIT_PHOTO_DELETE', 'UNIT', 4, NULL, '{\"photoId\": \"2\"}', NULL, '2026-11-26 15:56:10'),
(64, 1, 'UNIT_PHOTO_ADD', 'UNIT', 4, NULL, '{\"photoId\": \"16\"}', NULL, '2026-11-26 15:56:11'),
(65, 1, 'UNIT_DELETE', 'UNIT', 4, NULL, NULL, NULL, '2026-11-26 15:56:12'),
(66, 1, 'UNIT_RESTORE', 'UNIT', 4, NULL, NULL, NULL, '2026-11-26 15:56:13'),
(67, 1, 'LOGIN', 'USER', 1, NULL, NULL, '127.0.0.1', '2026-11-26 15:58:06'),
(68, 1, 'LOGIN', 'USER', 1, NULL, NULL, '127.0.0.1', '2026-11-26 15:59:41'),
(69, 2, 'LOGIN', 'USER', 2, NULL, NULL, '127.0.0.1', '2026-11-26 15:59:42'),
(70, 4, 'LOGIN', 'USER', 4, NULL, NULL, '127.0.0.1', '2026-11-26 15:59:44'),
(71, 1, 'UNIT_CREATE', 'UNIT', 5, NULL, '{\"code\": \"ZZ1\", \"name\": \"ZZ Test Unit 1\", \"floorId\": \"4\", \"rent\": \"9000.00\"}', NULL, '2026-11-26 15:59:53'),
(72, 1, 'UNIT_UPDATE', 'UNIT', 5, '{\"name\": \"ZZ Test Unit 1\", \"rent\": \"9000.00\"}', '{\"name\": \"ZZ Test Unit 1b\", \"rent\": \"9500.50\"}', NULL, '2026-11-26 15:59:55'),
(73, 1, 'UNIT_LISTED', 'UNIT', 5, NULL, '{\"listed\": \"1\"}', NULL, '2026-11-26 15:59:57'),
(74, 1, 'UNIT_STATUS', 'UNIT', 5, '{\"statusId\": \"1\"}', '{\"statusId\": \"3\"}', NULL, '2026-11-26 15:59:58'),
(75, 1, 'UNIT_STATUS', 'UNIT', 5, '{\"statusId\": \"3\"}', '{\"statusId\": \"2\"}', NULL, '2026-11-26 16:00:00'),
(76, 1, 'UNIT_STATUS', 'UNIT', 5, '{\"statusId\": \"2\"}', '{\"statusId\": \"1\"}', NULL, '2026-11-26 16:00:00'),
(77, 1, 'UNIT_LISTED', 'UNIT', 5, NULL, '{\"listed\": \"1\"}', NULL, '2026-11-26 16:00:00'),
(78, 1, 'UNIT_STATUS', 'UNIT', 5, '{\"statusId\": \"1\"}', '{\"statusId\": \"2\"}', NULL, '2026-11-26 16:00:01'),
(79, 1, 'UNIT_STATUS', 'UNIT', 5, '{\"statusId\": \"2\"}', '{\"statusId\": \"1\"}', NULL, '2026-11-26 16:00:03'),
(80, 1, 'UNIT_LISTED', 'UNIT', 5, NULL, '{\"listed\": \"1\"}', NULL, '2026-11-26 16:00:04'),
(81, 1, 'UNIT_PHOTO_ADD', 'UNIT', 5, NULL, '{\"photoId\": \"17\"}', NULL, '2026-11-26 16:00:05'),
(82, 1, 'UNIT_PHOTO_ADD', 'UNIT', 5, NULL, '{\"photoId\": \"18\"}', NULL, '2026-11-26 16:00:05'),
(83, 1, 'UNIT_PHOTO_ADD', 'UNIT', 5, NULL, '{\"photoId\": \"19\"}', NULL, '2026-11-26 16:00:05'),
(84, 1, 'UNIT_PHOTO_ADD', 'UNIT', 5, NULL, '{\"photoId\": \"20\"}', NULL, '2026-11-26 16:00:11'),
(85, 1, 'UNIT_PHOTO_ADD', 'UNIT', 5, NULL, '{\"photoId\": \"21\"}', NULL, '2026-11-26 16:00:11'),
(86, 1, 'UNIT_PHOTO_ADD', 'UNIT', 5, NULL, '{\"photoId\": \"22\"}', NULL, '2026-11-26 16:00:11'),
(87, 1, 'UNIT_PHOTO_ADD', 'UNIT', 5, NULL, '{\"photoId\": \"23\"}', NULL, '2026-11-26 16:00:11'),
(88, 1, 'UNIT_PHOTO_ADD', 'UNIT', 5, NULL, '{\"photoId\": \"24\"}', NULL, '2026-11-26 16:00:11'),
(89, 1, 'UNIT_PHOTO_ADD', 'UNIT', 5, NULL, '{\"photoId\": \"25\"}', NULL, '2026-11-26 16:00:11'),
(90, 1, 'UNIT_PHOTO_ADD', 'UNIT', 5, NULL, '{\"photoId\": \"26\"}', NULL, '2026-11-26 16:00:11'),
(91, 1, 'UNIT_PHOTO_ADD', 'UNIT', 5, NULL, '{\"photoId\": \"27\"}', NULL, '2026-11-26 16:00:11'),
(92, 1, 'UNIT_PHOTO_ADD', 'UNIT', 5, NULL, '{\"photoId\": \"28\"}', NULL, '2026-11-26 16:00:11'),
(93, 1, 'UNIT_PHOTO_ADD', 'UNIT', 5, NULL, '{\"photoId\": \"29\"}', NULL, '2026-11-26 16:00:12'),
(94, 1, 'UNIT_PHOTO_ADD', 'UNIT', 5, NULL, '{\"photoId\": \"30\"}', NULL, '2026-11-26 16:00:12'),
(95, 1, 'UNIT_PHOTO_ADD', 'UNIT', 5, NULL, '{\"photoId\": \"31\"}', NULL, '2026-11-26 16:00:12'),
(96, 1, 'UNIT_UNLISTED', 'UNIT', 5, NULL, '{\"listed\": \"0\"}', NULL, '2026-11-26 16:00:14'),
(97, 1, 'UNIT_LISTED', 'UNIT', 5, NULL, '{\"listed\": \"1\"}', NULL, '2026-11-26 16:00:16'),
(98, 1, 'UNIT_PHOTO_UPDATE', 'UNIT', 5, NULL, '{\"photoId\": \"18\"}', NULL, '2026-11-26 16:00:16'),
(99, 1, 'UNIT_PHOTO_COVER', 'UNIT', 5, NULL, '{\"photoId\": \"18\"}', NULL, '2026-11-26 16:00:17'),
(100, 1, 'UNIT_PHOTO_DELETE', 'UNIT', 5, NULL, '{\"photoId\": \"18\"}', NULL, '2026-11-26 16:00:18'),
(101, 1, 'UNIT_PHOTO_ADD', 'UNIT', 5, NULL, '{\"photoId\": \"32\"}', NULL, '2026-11-26 16:00:20'),
(102, 1, 'UNIT_DELETE', 'UNIT', 5, NULL, NULL, NULL, '2026-11-26 16:00:20'),
(103, 1, 'UNIT_RESTORE', 'UNIT', 5, NULL, NULL, NULL, '2026-11-26 16:00:22'),
(104, 1, 'LOGIN', 'USER', 1, NULL, NULL, '127.0.0.1', '2026-11-26 16:23:31'),
(105, 2, 'LOGIN', 'USER', 2, NULL, NULL, '127.0.0.1', '2026-11-26 16:23:32'),
(106, 4, 'LOGIN', 'USER', 4, NULL, NULL, '127.0.0.1', '2026-11-26 16:23:34'),
(107, 1, 'UNIT_CREATE', 'UNIT', 6, NULL, '{\"code\": \"ZZ1\", \"name\": \"ZZ Test Unit 1\", \"floorId\": \"4\", \"rent\": \"9000.00\", \"advanceMonths\": \"3\"}', NULL, '2026-11-26 16:23:43'),
(108, 1, 'UNIT_CREATE', 'UNIT', 7, NULL, '{\"code\": \"ZZ2\", \"name\": \"ZZ Test Unit 2\", \"floorId\": \"4\", \"rent\": \"5000.00\", \"advanceMonths\": \"2\"}', NULL, '2026-11-26 16:23:45'),
(109, 1, 'UNIT_UPDATE', 'UNIT', 6, '{\"name\": \"ZZ Test Unit 1\", \"rent\": \"9000.00\"}', '{\"name\": \"ZZ Test Unit 1b\", \"rent\": \"9500.50\"}', NULL, '2026-11-26 16:23:47'),
(110, 1, 'UNIT_UPDATE', 'UNIT', 6, '{\"name\": \"ZZ Test Unit 1b\", \"rent\": \"9500.50\"}', '{\"name\": \"ZZ Test Unit 1b\", \"rent\": \"9500.50\"}', NULL, '2026-11-26 16:23:48'),
(111, 1, 'UNIT_LISTED', 'UNIT', 6, NULL, '{\"listed\": \"1\"}', NULL, '2026-11-26 16:23:50'),
(112, 1, 'UNIT_STATUS', 'UNIT', 6, '{\"statusId\": \"1\"}', '{\"statusId\": \"3\"}', NULL, '2026-11-26 16:23:50'),
(113, 1, 'UNIT_STATUS', 'UNIT', 6, '{\"statusId\": \"3\"}', '{\"statusId\": \"2\"}', NULL, '2026-11-26 16:23:52'),
(114, 1, 'UNIT_STATUS', 'UNIT', 6, '{\"statusId\": \"2\"}', '{\"statusId\": \"1\"}', NULL, '2026-11-26 16:23:52'),
(115, 1, 'UNIT_LISTED', 'UNIT', 6, NULL, '{\"listed\": \"1\"}', NULL, '2026-11-26 16:23:53'),
(116, 1, 'UNIT_STATUS', 'UNIT', 6, '{\"statusId\": \"1\"}', '{\"statusId\": \"2\"}', NULL, '2026-11-26 16:23:53'),
(117, 1, 'UNIT_STATUS', 'UNIT', 6, '{\"statusId\": \"2\"}', '{\"statusId\": \"1\"}', NULL, '2026-11-26 16:23:55'),
(118, 1, 'UNIT_LISTED', 'UNIT', 6, NULL, '{\"listed\": \"1\"}', NULL, '2026-11-26 16:23:56'),
(119, 1, 'UNIT_PHOTO_ADD', 'UNIT', 6, NULL, '{\"photoId\": \"33\"}', NULL, '2026-11-26 16:23:56'),
(120, 1, 'UNIT_PHOTO_ADD', 'UNIT', 6, NULL, '{\"photoId\": \"34\"}', NULL, '2026-11-26 16:23:56'),
(121, 1, 'UNIT_PHOTO_ADD', 'UNIT', 6, NULL, '{\"photoId\": \"35\"}', NULL, '2026-11-26 16:23:57'),
(122, 1, 'UNIT_PHOTO_ADD', 'UNIT', 6, NULL, '{\"photoId\": \"36\"}', NULL, '2026-11-26 16:24:02'),
(123, 1, 'UNIT_PHOTO_ADD', 'UNIT', 6, NULL, '{\"photoId\": \"37\"}', NULL, '2026-11-26 16:24:03'),
(124, 1, 'UNIT_PHOTO_ADD', 'UNIT', 6, NULL, '{\"photoId\": \"38\"}', NULL, '2026-11-26 16:24:03'),
(125, 1, 'UNIT_PHOTO_ADD', 'UNIT', 6, NULL, '{\"photoId\": \"39\"}', NULL, '2026-11-26 16:24:03'),
(126, 1, 'UNIT_PHOTO_ADD', 'UNIT', 6, NULL, '{\"photoId\": \"40\"}', NULL, '2026-11-26 16:24:03'),
(127, 1, 'UNIT_PHOTO_ADD', 'UNIT', 6, NULL, '{\"photoId\": \"41\"}', NULL, '2026-11-26 16:24:03'),
(128, 1, 'UNIT_PHOTO_ADD', 'UNIT', 6, NULL, '{\"photoId\": \"42\"}', NULL, '2026-11-26 16:24:03'),
(129, 1, 'UNIT_PHOTO_ADD', 'UNIT', 6, NULL, '{\"photoId\": \"43\"}', NULL, '2026-11-26 16:24:03'),
(130, 1, 'UNIT_PHOTO_ADD', 'UNIT', 6, NULL, '{\"photoId\": \"44\"}', NULL, '2026-11-26 16:24:03'),
(131, 1, 'UNIT_PHOTO_ADD', 'UNIT', 6, NULL, '{\"photoId\": \"45\"}', NULL, '2026-11-26 16:24:03'),
(132, 1, 'UNIT_PHOTO_ADD', 'UNIT', 6, NULL, '{\"photoId\": \"46\"}', NULL, '2026-11-26 16:24:03'),
(133, 1, 'UNIT_PHOTO_ADD', 'UNIT', 6, NULL, '{\"photoId\": \"47\"}', NULL, '2026-11-26 16:24:04'),
(134, 1, 'UNIT_UNLISTED', 'UNIT', 6, NULL, '{\"listed\": \"0\"}', NULL, '2026-11-26 16:24:06'),
(135, 1, 'UNIT_LISTED', 'UNIT', 6, NULL, '{\"listed\": \"1\"}', NULL, '2026-11-26 16:24:08'),
(136, 1, 'UNIT_PHOTO_UPDATE', 'UNIT', 6, NULL, '{\"photoId\": \"34\"}', NULL, '2026-11-26 16:24:08'),
(137, 1, 'UNIT_PHOTO_COVER', 'UNIT', 6, NULL, '{\"photoId\": \"34\"}', NULL, '2026-11-26 16:24:09'),
(138, 1, 'UNIT_PHOTO_DELETE', 'UNIT', 6, NULL, '{\"photoId\": \"34\"}', NULL, '2026-11-26 16:24:10'),
(139, 1, 'UNIT_PHOTO_ADD', 'UNIT', 6, NULL, '{\"photoId\": \"48\"}', NULL, '2026-11-26 16:24:12'),
(140, 1, 'UNIT_DELETE', 'UNIT', 6, NULL, NULL, NULL, '2026-11-26 16:24:12'),
(141, 1, 'UNIT_RESTORE', 'UNIT', 6, NULL, NULL, NULL, '2026-11-26 16:24:14'),
(142, 1, 'LOGIN', 'USER', 1, NULL, NULL, '127.0.0.1', '2026-11-26 17:13:04'),
(143, 2, 'LOGIN', 'USER', 2, NULL, NULL, '127.0.0.1', '2026-11-26 17:13:05'),
(144, 4, 'LOGIN', 'USER', 4, NULL, NULL, '127.0.0.1', '2026-11-26 17:13:07'),
(145, 1, 'SETTING_UPDATE', 'SETTING', NULL, '{\"key\": \"PAYMENT_GATEWAY\", \"value\": \"RAZORPAY\"}', '{\"key\": \"PAYMENT_GATEWAY\", \"value\": \"MOCK\"}', NULL, '2026-11-26 17:13:07'),
(146, 1, 'UNIT_CREATE', 'UNIT', 8, NULL, '{\"code\": \"ZZA\", \"name\": \"Test Unit A\", \"floorId\": \"4\", \"rent\": \"8000.00\", \"advanceMonths\": \"1\"}', NULL, '2026-11-26 17:13:08'),
(147, 1, 'UNIT_LISTED', 'UNIT', 8, NULL, '{\"listed\": \"1\"}', NULL, '2026-11-26 17:13:08'),
(148, 1, 'UNIT_CREATE', 'UNIT', 9, NULL, '{\"code\": \"ZZB\", \"name\": \"Test Unit B\", \"floorId\": \"4\", \"rent\": \"6000.00\", \"advanceMonths\": \"3\"}', NULL, '2026-11-26 17:13:08'),
(149, 1, 'UNIT_LISTED', 'UNIT', 9, NULL, '{\"listed\": \"1\"}', NULL, '2026-11-26 17:13:09'),
(150, 1, 'UNIT_CREATE', 'UNIT', 10, NULL, '{\"code\": \"ZZC\", \"name\": \"Test Unit C\", \"floorId\": \"4\", \"rent\": \"7000.00\", \"advanceMonths\": \"2\"}', NULL, '2026-11-26 17:13:09'),
(151, 1, 'UNIT_LISTED', 'UNIT', 10, NULL, '{\"listed\": \"1\"}', NULL, '2026-11-26 17:13:09'),
(152, NULL, 'APPLICATION_SUBMIT', 'APPLICATION', 4, NULL, '{\"applicationNo\": \"APP-2611-0004\", \"unitId\": \"8\", \"advanceMonths\": \"1\", \"advanceAmount\": \"8000.00\"}', NULL, '2026-11-26 17:13:13'),
(153, 1, 'UNIT_UPDATE', 'UNIT', 8, '{\"name\": \"Test Unit A\", \"rent\": \"8000.00\"}', '{\"name\": \"Test Unit A\", \"rent\": \"9000.00\"}', NULL, '2026-11-26 17:13:16'),
(154, NULL, 'APPLICATION_SUBMIT', 'APPLICATION', 5, NULL, '{\"applicationNo\": \"APP-2611-0005\", \"unitId\": \"8\", \"advanceMonths\": \"2\", \"advanceAmount\": \"18000.00\"}', NULL, '2026-11-26 17:13:17'),
(155, NULL, 'APPLICATION_SUBMIT', 'APPLICATION', 6, NULL, '{\"applicationNo\": \"APP-2611-0006\", \"unitId\": \"8\", \"advanceMonths\": \"2\", \"advanceAmount\": \"18000.00\"}', NULL, '2026-11-26 17:13:18'),
(156, NULL, 'APPLICATION_SUBMIT', 'APPLICATION', 7, NULL, '{\"applicationNo\": \"APP-2611-0007\", \"unitId\": \"9\", \"advanceMonths\": \"3\", \"advanceAmount\": \"18000.00\"}', NULL, '2026-11-26 17:13:18'),
(157, NULL, 'APPLICATION_SUBMIT', 'APPLICATION', 8, NULL, '{\"applicationNo\": \"APP-2611-0008\", \"unitId\": \"10\", \"advanceMonths\": \"2\", \"advanceAmount\": \"14000.00\"}', NULL, '2026-11-26 17:13:19'),
(158, 1, 'SETTING_UPDATE', 'SETTING', NULL, '{\"key\": \"PAYMENT_GATEWAY\", \"value\": \"MOCK\"}', '{\"key\": \"PAYMENT_GATEWAY\", \"value\": \"RAZORPAY\"}', NULL, '2026-11-26 17:13:24'),
(159, 1, 'SETTING_UPDATE', 'SETTING', NULL, '{\"key\": \"PAYMENT_GATEWAY\", \"value\": \"RAZORPAY\"}', '{\"key\": \"PAYMENT_GATEWAY\", \"value\": \"MOCK\"}', NULL, '2026-11-26 17:13:25'),
(160, NULL, 'ADVANCE_RECEIVED', 'APPLICATION', 4, NULL, '{\"paymentId\": \"1\", \"amount\": \"8000.00\", \"methodId\": \"7\", \"gateway\": \"MOCK\"}', NULL, '2026-11-26 17:13:25'),
(161, 1, 'ADVANCE_RECEIVED', 'APPLICATION', 5, NULL, '{\"paymentId\": \"2\", \"amount\": \"18000.00\", \"methodId\": \"4\", \"gateway\": null}', NULL, '2026-11-26 17:13:27'),
(162, 1, 'APPLICATION_VISIT', 'APPLICATION', 6, NULL, '{\"applicationNo\": \"APP-2611-0006\", \"visitAt\": \"2026-11-28 10:00\"}', NULL, '2026-11-26 17:13:33'),
(163, 1, 'APPLICATION_VISIT', 'APPLICATION', 6, NULL, '{\"applicationNo\": \"APP-2611-0006\", \"visitAt\": \"2026-11-28 10:00\"}', NULL, '2026-11-26 17:13:34'),
(164, 1, 'APPLICATION_APPROVE', 'APPLICATION', 4, NULL, '{\"applicationNo\": \"APP-2611-0004\", \"tenancyId\": \"4\", \"tenantUserId\": \"5\", \"unitId\": \"8\", \"rejectedOthers\": \"2\"}', NULL, '2026-11-26 17:13:35'),
(165, NULL, 'APPLICATION_SUBMIT', 'APPLICATION', 9, NULL, '{\"applicationNo\": \"APP-2611-0009\", \"unitId\": \"9\", \"advanceMonths\": \"3\", \"advanceAmount\": \"18000.00\"}', NULL, '2026-11-26 17:19:14'),
(166, NULL, 'APPLICATION_SUBMIT', 'APPLICATION', 10, NULL, '{\"applicationNo\": \"APP-2611-0010\", \"unitId\": \"9\", \"advanceMonths\": \"3\", \"advanceAmount\": \"18000.00\"}', NULL, '2026-11-26 17:19:15'),
(167, NULL, 'ADVANCE_RECEIVED', 'APPLICATION', 10, NULL, '{\"paymentId\": \"3\", \"amount\": \"18000.00\", \"methodId\": \"7\", \"gateway\": \"MOCK\"}', NULL, '2026-11-26 17:19:16'),
(168, NULL, 'ADVANCE_RECEIVED', 'APPLICATION', 9, NULL, '{\"paymentId\": \"4\", \"amount\": \"18000.00\", \"methodId\": \"7\", \"gateway\": \"MOCK\"}', NULL, '2026-11-26 17:19:16'),
(169, 1, 'APPLICATION_APPROVE', 'APPLICATION', 9, NULL, '{\"applicationNo\": \"APP-2611-0009\", \"tenancyId\": \"5\", \"tenantUserId\": \"4\", \"unitId\": \"9\", \"rejectedOthers\": \"2\"}', NULL, '2026-11-26 17:19:17'),
(170, 1, 'USER_CREATE', 'USER', 6, NULL, '{\"name\": \"Gone Tenant\", \"username\": null, \"phone\": \"9111100005\", \"role\": \"TENANT\"}', NULL, '2026-11-26 17:19:19'),
(171, 1, 'USER_DEACTIVATE', 'USER', 6, NULL, NULL, NULL, '2026-11-26 17:19:19'),
(172, NULL, 'APPLICATION_SUBMIT', 'APPLICATION', 11, NULL, '{\"applicationNo\": \"APP-2611-0011\", \"unitId\": \"10\", \"advanceMonths\": \"2\", \"advanceAmount\": \"14000.00\"}', NULL, '2026-11-26 17:19:20'),
(173, NULL, 'ADVANCE_RECEIVED', 'APPLICATION', 11, NULL, '{\"paymentId\": \"5\", \"amount\": \"14000.00\", \"methodId\": \"7\", \"gateway\": \"MOCK\"}', NULL, '2026-11-26 17:19:20'),
(174, 1, 'USER_RESTORE', 'USER', 6, NULL, NULL, NULL, '2026-11-26 17:19:21'),
(175, 1, 'APPLICATION_REJECT', 'APPLICATION', 11, NULL, '{\"applicationNo\": \"APP-2611-0011\", \"reason\": \"Test cleanup\"}', NULL, '2026-11-26 17:19:21'),
(176, NULL, 'APPLICATION_SUBMIT', 'APPLICATION', 12, NULL, '{\"applicationNo\": \"APP-2611-0012\", \"unitId\": \"10\", \"advanceMonths\": \"2\", \"advanceAmount\": \"14000.00\"}', NULL, '2026-11-26 17:19:22'),
(177, NULL, 'APPLICATION_SUBMIT', 'APPLICATION', 13, NULL, '{\"applicationNo\": \"APP-2611-0013\", \"unitId\": \"10\", \"advanceMonths\": \"2\", \"advanceAmount\": \"14000.00\"}', NULL, '2026-11-26 17:19:23'),
(178, NULL, 'ADVANCE_RECEIVED', 'APPLICATION', 12, NULL, '{\"paymentId\": \"6\", \"amount\": \"14000.00\", \"methodId\": \"7\", \"gateway\": \"MOCK\"}', NULL, '2026-11-26 17:19:24'),
(179, NULL, 'ADVANCE_RECEIVED', 'APPLICATION', 13, NULL, '{\"paymentId\": \"7\", \"amount\": \"14000.00\", \"methodId\": \"7\", \"gateway\": \"MOCK\"}', NULL, '2026-11-26 17:19:24'),
(180, 1, 'APPLICATION_APPROVE', 'APPLICATION', 12, NULL, '{\"applicationNo\": \"APP-2611-0012\", \"tenancyId\": \"6\", \"tenantUserId\": \"7\", \"unitId\": \"10\", \"rejectedOthers\": \"2\"}', NULL, '2026-11-26 17:19:24'),
(181, 1, 'ADVANCE_REFUNDED', 'APPLICATION', 5, NULL, '{\"applicationNo\": \"APP-2611-0005\", \"amount\": \"18000.00\", \"methodId\": \"1\", \"refundPaymentId\": \"8\"}', NULL, '2026-11-26 17:19:26'),
(182, NULL, 'APPLICATION_SUBMIT', 'APPLICATION', 14, NULL, '{\"applicationNo\": \"APP-2611-0014\", \"unitId\": \"1\", \"advanceMonths\": \"2\", \"advanceAmount\": \"28000.00\"}', NULL, '2026-11-26 17:19:28'),
(183, 1, 'APPLICATION_REJECT', 'APPLICATION', 14, NULL, '{\"applicationNo\": \"APP-2611-0014\", \"reason\": \"Not suitable\"}', NULL, '2026-11-26 17:19:29'),
(184, NULL, 'APPLICATION_SUBMIT', 'APPLICATION', 15, NULL, '{\"applicationNo\": \"APP-2611-0015\", \"unitId\": \"1\", \"advanceMonths\": \"2\", \"advanceAmount\": \"28000.00\"}', NULL, '2026-11-26 17:19:31'),
(185, NULL, 'ADVANCE_RECEIVED', 'APPLICATION', 15, NULL, '{\"paymentId\": \"9\", \"amount\": \"28000.00\", \"methodId\": \"7\", \"gateway\": \"MOCK\"}', NULL, '2026-11-26 17:19:32'),
(186, 1, 'APPLICATION_WITHDRAW', 'APPLICATION', 15, NULL, '{\"applicationNo\": \"APP-2611-0015\", \"note\": \"Changed their mind\"}', NULL, '2026-11-26 17:19:32'),
(187, 1, 'ADVANCE_REFUNDED', 'APPLICATION', 15, NULL, '{\"applicationNo\": \"APP-2611-0015\", \"amount\": \"28000.00\", \"methodId\": \"4\", \"refundPaymentId\": \"10\"}', NULL, '2026-11-26 17:19:33'),
(188, 1, 'SETTING_UPDATE', 'SETTING', NULL, '{\"key\": \"PAYMENT_GATEWAY\", \"value\": \"MOCK\"}', '{\"key\": \"PAYMENT_GATEWAY\", \"value\": \"RAZORPAY\"}', NULL, '2026-11-26 17:19:35'),
(211, 1, 'LOGIN', 'USER', 1, NULL, NULL, '127.0.0.1', '2026-11-27 11:21:33'),
(212, 2, 'LOGIN', 'USER', 2, NULL, NULL, '127.0.0.1', '2026-11-27 11:21:34'),
(223, 1, 'SETTING_UPDATE', 'SETTING', NULL, '{\"key\": \"PAYMENT_GATEWAY\", \"value\": \"MOCK\"}', '{\"key\": \"PAYMENT_GATEWAY\", \"value\": \"RAZORPAY\"}', NULL, '2026-11-27 11:22:07'),
(224, 1, 'SETTING_UPDATE', 'SETTING', NULL, '{\"key\": \"PAYMENT_GATEWAY\", \"value\": \"RAZORPAY\"}', '{\"key\": \"PAYMENT_GATEWAY\", \"value\": \"MOCK\"}', NULL, '2026-11-27 11:22:08'),
(234, NULL, 'ADVANCE_RECEIVED', 'APPLICATION', 16, NULL, '{\"paymentId\": \"32\", \"amount\": \"20000.00\", \"methodId\": \"7\", \"gateway\": \"MOCK\"}', NULL, '2026-11-27 11:22:22'),
(235, 1, 'LOGIN', 'USER', 1, NULL, NULL, '127.0.0.1', '2026-11-27 11:26:32'),
(236, 2, 'LOGIN', 'USER', 2, NULL, NULL, '127.0.0.1', '2026-11-27 11:26:33'),
(247, 1, 'SETTING_UPDATE', 'SETTING', NULL, '{\"key\": \"PAYMENT_GATEWAY\", \"value\": \"MOCK\"}', '{\"key\": \"PAYMENT_GATEWAY\", \"value\": \"RAZORPAY\"}', NULL, '2026-11-27 11:27:07'),
(248, 1, 'SETTING_UPDATE', 'SETTING', NULL, '{\"key\": \"PAYMENT_GATEWAY\", \"value\": \"RAZORPAY\"}', '{\"key\": \"PAYMENT_GATEWAY\", \"value\": \"MOCK\"}', NULL, '2026-11-27 11:27:08'),
(258, NULL, 'ADVANCE_RECEIVED', 'APPLICATION', 17, NULL, '{\"paymentId\": \"40\", \"amount\": \"20000.00\", \"methodId\": \"7\", \"gateway\": \"MOCK\"}', NULL, '2026-11-27 11:27:23'),
(259, 1, 'LOGIN', 'USER', 1, NULL, NULL, '127.0.0.1', '2026-11-27 11:57:28'),
(260, 2, 'LOGIN', 'USER', 2, NULL, NULL, '127.0.0.1', '2026-11-27 11:57:29'),
(266, NULL, 'APPLICATION_SUBMIT', 'APPLICATION', 18, NULL, '{\"applicationNo\": \"APP-2611-0018\", \"unitId\": \"1\", \"advanceMonths\": \"2\", \"advanceAmount\": \"28000.00\"}', NULL, '2026-11-27 11:57:38'),
(267, NULL, 'ADVANCE_RECEIVED', 'APPLICATION', 18, NULL, '{\"paymentId\": \"42\", \"amount\": \"28000.00\", \"methodId\": \"7\", \"gateway\": \"MOCK\"}', NULL, '2026-11-27 11:57:38'),
(271, 1, 'LOGIN', 'USER', 1, NULL, NULL, '127.0.0.1', '2026-11-27 12:43:11'),
(272, 2, 'LOGIN', 'USER', 2, NULL, NULL, '127.0.0.1', '2026-11-27 12:43:12'),
(278, NULL, 'APPLICATION_SUBMIT', 'APPLICATION', 19, NULL, '{\"applicationNo\": \"APP-2611-0019\", \"unitId\": \"1\", \"advanceMonths\": \"2\", \"advanceAmount\": \"28000.00\"}', NULL, '2026-11-27 12:43:20'),
(279, NULL, 'ADVANCE_RECEIVED', 'APPLICATION', 19, NULL, '{\"paymentId\": \"44\", \"amount\": \"28000.00\", \"methodId\": \"7\", \"gateway\": \"MOCK\"}', NULL, '2026-11-27 12:43:21'),
(284, 1, 'LOGIN', 'USER', 1, NULL, NULL, '127.0.0.1', '2026-11-27 13:12:49'),
(285, 2, 'LOGIN', 'USER', 2, NULL, NULL, '127.0.0.1', '2026-11-27 13:12:50'),
(311, 1, 'LOGIN', 'USER', 1, NULL, NULL, '127.0.0.1', '2026-11-27 13:21:42'),
(312, 2, 'LOGIN', 'USER', 2, NULL, NULL, '127.0.0.1', '2026-11-27 13:21:43'),
(337, 1, 'LOGIN', 'USER', 1, NULL, NULL, '127.0.0.1', '2026-11-27 15:26:17'),
(338, 2, 'LOGIN', 'USER', 2, NULL, NULL, '127.0.0.1', '2026-11-27 15:26:18'),
(409, 1, 'LOGIN', 'USER', 1, NULL, NULL, '127.0.0.1', '2026-11-27 15:43:54'),
(410, 2, 'LOGIN', 'USER', 2, NULL, NULL, '127.0.0.1', '2026-11-27 15:43:55'),
(481, 1, 'LOGIN', 'USER', 1, NULL, NULL, '127.0.0.1', '2026-11-27 16:02:32'),
(482, 2, 'LOGIN', 'USER', 2, NULL, NULL, '127.0.0.1', '2026-11-27 16:02:32'),
(516, 1, 'LOGIN', 'USER', 1, NULL, NULL, '127.0.0.1', '2026-11-27 16:45:11'),
(517, 2, 'LOGIN', 'USER', 2, NULL, NULL, '127.0.0.1', '2026-11-27 16:45:12');

-- --------------------------------------------------------

--
-- Table structure for table `t_agreement_version`
--

CREATE TABLE `t_agreement_version` (
  `int_agreement_version_id` int(11) NOT NULL,
  `int_tenancy_id` int(11) NOT NULL,
  `int_version_no` int(11) NOT NULL,
  `txt_body` longtext NOT NULL,
  `vch_pdf_path` varchar(500) DEFAULT NULL,
  `int_changed_by` int(11) DEFAULT NULL,
  `vch_change_note` varchar(255) DEFAULT NULL,
  `tny_is_current` tinyint(4) NOT NULL DEFAULT 1,
  `dtm_accepted_at` datetime DEFAULT NULL,
  `vch_accepted_ip` varchar(45) DEFAULT NULL,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- --------------------------------------------------------

--
-- Table structure for table `t_application`
--

CREATE TABLE `t_application` (
  `int_application_id` int(11) NOT NULL,
  `vch_application_no` varchar(30) NOT NULL,
  `int_unit_id` int(11) NOT NULL,
  `vch_applicant_name` varchar(150) NOT NULL,
  `vch_phone` varchar(20) NOT NULL,
  `vch_email` varchar(150) DEFAULT NULL,
  `vch_occupation` varchar(150) DEFAULT NULL,
  `vch_employer` varchar(150) DEFAULT NULL,
  `int_family_members` int(11) NOT NULL DEFAULT 1,
  `tny_has_pets` tinyint(4) NOT NULL DEFAULT 0,
  `dt_preferred_move_in` date DEFAULT NULL,
  `int_expected_stay_months` int(11) DEFAULT NULL,
  `txt_message` text DEFAULT NULL,
  `dec_advance_amount` decimal(10,2) NOT NULL DEFAULT 0.00,
  `int_advance_months` int(11) NOT NULL DEFAULT 0,
  `dec_monthly_rent` decimal(10,2) NOT NULL DEFAULT 0.00,
  `dec_maintenance_charge` decimal(10,2) NOT NULL DEFAULT 0.00,
  `int_status_id` int(11) NOT NULL,
  `dtm_visit_at` datetime DEFAULT NULL,
  `txt_owner_note` text DEFAULT NULL,
  `txt_rejection_reason` text DEFAULT NULL,
  `int_user_id` int(11) DEFAULT NULL,
  `int_reviewed_by` int(11) DEFAULT NULL,
  `dtm_reviewed_at` datetime DEFAULT NULL,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- --------------------------------------------------------

--
-- Table structure for table `t_application_document`
--

CREATE TABLE `t_application_document` (
  `int_application_document_id` int(11) NOT NULL,
  `int_application_id` int(11) NOT NULL,
  `int_document_type_id` int(11) NOT NULL,
  `vch_file_path` varchar(500) NOT NULL,
  `vch_original_name` varchar(255) DEFAULT NULL,
  `tny_is_verified` tinyint(4) NOT NULL DEFAULT 0,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- --------------------------------------------------------

--
-- Table structure for table `t_application_occupant`
--

CREATE TABLE `t_application_occupant` (
  `int_application_occupant_id` int(11) NOT NULL,
  `int_application_id` int(11) NOT NULL,
  `vch_name` varchar(150) NOT NULL,
  `vch_relation` varchar(50) DEFAULT NULL,
  `int_age` int(11) DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- --------------------------------------------------------

--
-- Table structure for table `t_bill`
--

CREATE TABLE `t_bill` (
  `int_bill_id` int(11) NOT NULL,
  `vch_bill_no` varchar(30) NOT NULL,
  `int_tenancy_id` int(11) NOT NULL,
  `dt_period_month` date NOT NULL,
  `dt_issue_date` date NOT NULL,
  `dt_due_date` date NOT NULL,
  `dec_subtotal` decimal(10,2) NOT NULL DEFAULT 0.00,
  `dec_late_fee` decimal(10,2) NOT NULL DEFAULT 0.00,
  `dec_total_amount` decimal(10,2) NOT NULL DEFAULT 0.00,
  `dec_paid_amount` decimal(10,2) NOT NULL DEFAULT 0.00,
  `int_status_id` int(11) NOT NULL,
  `vch_payment_link` varchar(500) DEFAULT NULL,
  `vch_gateway_order_id` varchar(100) DEFAULT NULL,
  `vch_receipt_pdf_path` varchar(500) DEFAULT NULL,
  `txt_notes` text DEFAULT NULL,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- --------------------------------------------------------

--
-- Table structure for table `t_bill_item`
--

CREATE TABLE `t_bill_item` (
  `int_bill_item_id` int(11) NOT NULL,
  `int_bill_id` int(11) NOT NULL,
  `int_bill_item_type_id` int(11) NOT NULL,
  `vch_description` varchar(255) NOT NULL,
  `dec_amount` decimal(10,2) NOT NULL,
  `vch_ref_type` varchar(30) DEFAULT NULL,
  `int_ref_id` int(11) DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- --------------------------------------------------------

--
-- Table structure for table `t_damage_photo`
--

CREATE TABLE `t_damage_photo` (
  `int_damage_photo_id` int(11) NOT NULL,
  `int_damage_request_id` int(11) NOT NULL,
  `vch_file_path` varchar(500) NOT NULL,
  `int_uploaded_by` int(11) NOT NULL,
  `vch_stage` varchar(20) NOT NULL DEFAULT 'REPORT',
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- --------------------------------------------------------

--
-- Table structure for table `t_damage_request`
--

CREATE TABLE `t_damage_request` (
  `int_damage_request_id` int(11) NOT NULL,
  `vch_request_no` varchar(30) NOT NULL,
  `int_tenancy_id` int(11) NOT NULL,
  `int_unit_id` int(11) NOT NULL,
  `int_damage_category_id` int(11) NOT NULL,
  `vch_title` varchar(200) NOT NULL,
  `txt_description` text DEFAULT NULL,
  `int_damage_severity_id` int(11) DEFAULT NULL,
  `int_cost_bearer_id` int(11) DEFAULT NULL,
  `dec_estimated_amount` decimal(10,2) DEFAULT NULL,
  `dec_tenant_share_amount` decimal(10,2) DEFAULT NULL,
  `txt_owner_note` text DEFAULT NULL,
  `int_status_id` int(11) NOT NULL,
  `int_decided_by` int(11) DEFAULT NULL,
  `dtm_decided_at` datetime DEFAULT NULL,
  `dtm_resolved_at` datetime DEFAULT NULL,
  `int_bill_item_id` int(11) DEFAULT NULL,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- --------------------------------------------------------

--
-- Table structure for table `t_damage_status_log`
--

CREATE TABLE `t_damage_status_log` (
  `int_damage_status_log_id` int(11) NOT NULL,
  `int_damage_request_id` int(11) NOT NULL,
  `int_from_status_id` int(11) DEFAULT NULL,
  `int_to_status_id` int(11) NOT NULL,
  `txt_comment` text DEFAULT NULL,
  `int_changed_by` int(11) NOT NULL,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- --------------------------------------------------------

--
-- Table structure for table `t_notification`
--

CREATE TABLE `t_notification` (
  `bint_notification_id` bigint(20) NOT NULL,
  `int_user_id` int(11) DEFAULT NULL,
  `vch_phone` varchar(20) DEFAULT NULL,
  `int_notification_template_id` int(11) DEFAULT NULL,
  `int_notification_channel_id` int(11) NOT NULL,
  `jsn_payload` longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_bin DEFAULT NULL CHECK (json_valid(`jsn_payload`)),
  `vch_ref_type` varchar(30) DEFAULT NULL,
  `int_ref_id` int(11) DEFAULT NULL,
  `int_status_id` int(11) NOT NULL,
  `vch_provider_message_id` varchar(100) DEFAULT NULL,
  `txt_error` text DEFAULT NULL,
  `dtm_sent_at` datetime DEFAULT NULL,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- --------------------------------------------------------

--
-- Table structure for table `t_otp`
--

CREATE TABLE `t_otp` (
  `int_otp_id` int(11) NOT NULL,
  `vch_phone` varchar(20) NOT NULL,
  `vch_code_hash` varchar(255) NOT NULL,
  `vch_purpose` varchar(20) NOT NULL,
  `dtm_expires_at` datetime NOT NULL,
  `dtm_used_at` datetime DEFAULT NULL,
  `int_attempts` int(11) NOT NULL DEFAULT 0,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Dumping data for table `t_otp`
--

INSERT INTO `t_otp` (`int_otp_id`, `vch_phone`, `vch_code_hash`, `vch_purpose`, `dtm_expires_at`, `dtm_used_at`, `int_attempts`, `dtm_created_at`) VALUES
(1, '9000000003', '$2a$10$AJ/cSrscJQhs/c8ceeqg/ONfp9lwyP9wTg0Je1ypAG9n3qvPmR1O6', 'LOGIN', '2026-11-26 15:44:45', '2026-11-26 15:39:47', 1, '2026-11-26 15:39:45'),
(2, '9000000003', '$2a$10$o.Q0/X87.2PLawPyXIp2OuszAN6b5yOGSwH0yFL8e3fAyBAvCXRDC', 'LOGIN', '2026-11-26 15:44:49', '2026-11-26 15:39:51', 4, '2026-11-26 15:39:49'),
(3, '9000000003', '$2a$10$UCFKETcUdaStj/HyF86jHuL.5cUSLxQ/z2SLrMaF63rbeSFP5C5qe', 'LOGIN', '2026-11-26 15:44:52', '2026-11-26 15:55:36', 0, '2026-11-26 15:39:52'),
(4, '9000000003', '$2a$10$6ZiRaDYLn1DCXKj/p2b36OO.7414A4sYeE0.91tOdANnqN1mlS83.', 'LOGIN', '2026-11-26 16:00:36', '2026-11-26 15:55:38', 0, '2026-11-26 15:55:36'),
(5, '9000000003', '$2a$10$GzBNWrXifk8SvaYCowAYhuWbv1dvmwEVPKAL3cFFJNaQ7f2XlooYy', 'LOGIN', '2026-11-26 16:04:42', '2026-11-26 15:59:44', 0, '2026-11-26 15:59:42'),
(6, '9000000003', '$2a$10$f3b.jFFwT9rbG4jZ7vTcr.IIvXuMK7dxpp3aFTEVO6FVvfZf5gCBm', 'LOGIN', '2026-11-26 16:28:32', '2026-11-26 16:23:34', 0, '2026-11-26 16:23:32'),
(7, '9000000003', '$2a$10$oykUxCpoKILxvY3b3saKMuhaA9rMyFbKQ1ukAjQ6ZaJd4QADCUJIq', 'LOGIN', '2026-11-26 17:18:05', '2026-11-26 17:13:07', 0, '2026-11-26 17:13:05');

-- --------------------------------------------------------

--
-- Table structure for table `t_page`
--

CREATE TABLE `t_page` (
  `int_page_id` int(11) NOT NULL,
  `vch_slug` varchar(50) NOT NULL,
  `vch_title` varchar(200) NOT NULL,
  `txt_body` longtext NOT NULL,
  `int_version` int(11) NOT NULL DEFAULT 1,
  `tny_is_current` tinyint(4) NOT NULL DEFAULT 1,
  `tny_is_published` tinyint(4) NOT NULL DEFAULT 1,
  `int_updated_by` int(11) DEFAULT NULL,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Dumping data for table `t_page`
--

INSERT INTO `t_page` (`int_page_id`, `vch_slug`, `vch_title`, `txt_body`, `int_version`, `tny_is_current`, `tny_is_published`, `int_updated_by`, `dtm_created_at`, `dtm_updated_at`) VALUES
(1, 'RULES', 'House rules & regulations', '1. Rent is due by the 5th; a late fee of ₹100/day applies after the 10th.\n2. Quiet hours 10 pm – 7 am. Inform the owner about overnight guests.\n3. No subletting or commercial use of the unit.\n4. Report leaks, electrical faults or damage within 24 hours through the portal.\n5. Keep stairs and the terrace clear; waste in the bins provided by 8 am.', 1, 1, 1, NULL, '2026-11-26 11:28:56', '2026-11-27 16:47:24');

-- --------------------------------------------------------

--
-- Table structure for table `t_page_acknowledgement`
--

CREATE TABLE `t_page_acknowledgement` (
  `int_page_acknowledgement_id` int(11) NOT NULL,
  `int_page_id` int(11) NOT NULL,
  `int_user_id` int(11) NOT NULL,
  `dtm_acknowledged_at` datetime NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- --------------------------------------------------------

--
-- Table structure for table `t_payment`
--

CREATE TABLE `t_payment` (
  `int_payment_id` int(11) NOT NULL,
  `int_bill_id` int(11) DEFAULT NULL,
  `int_tenancy_id` int(11) DEFAULT NULL,
  `int_application_id` int(11) DEFAULT NULL,
  `int_payment_purpose_id` int(11) NOT NULL,
  `int_payment_method_id` int(11) NOT NULL,
  `dec_amount` decimal(10,2) NOT NULL,
  `dtm_paid_at` datetime DEFAULT NULL,
  `vch_gateway` varchar(30) DEFAULT NULL,
  `vch_gateway_payment_id` varchar(100) DEFAULT NULL,
  `vch_gateway_signature` varchar(255) DEFAULT NULL,
  `vch_reference_no` varchar(100) DEFAULT NULL,
  `int_status_id` int(11) NOT NULL,
  `int_recorded_by` int(11) DEFAULT NULL,
  `jsn_raw_payload` longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_bin DEFAULT NULL CHECK (json_valid(`jsn_raw_payload`)),
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- --------------------------------------------------------

--
-- Table structure for table `t_refresh_token`
--

CREATE TABLE `t_refresh_token` (
  `int_refresh_token_id` int(11) NOT NULL,
  `int_user_id` int(11) NOT NULL,
  `vch_token_hash` varchar(255) NOT NULL,
  `vch_device` varchar(150) DEFAULT NULL,
  `dtm_expires_at` datetime NOT NULL,
  `dtm_revoked_at` datetime DEFAULT NULL,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Dumping data for table `t_refresh_token`
--

INSERT INTO `t_refresh_token` (`int_refresh_token_id`, `int_user_id`, `vch_token_hash`, `vch_device`, `dtm_expires_at`, `dtm_revoked_at`, `dtm_created_at`) VALUES
(1, 1, 'dce1abe0a868ad2ed9bfdbd347b8681e03479d1efbe0ac43155f57f7a65882fd', 'curl/7.81.0', '2026-12-03 15:39:36', '2026-11-26 15:39:53', '2026-11-26 15:39:36'),
(2, 1, '1b9bce3c1cfdaa9433efdf1fa14ecae1c680a8c9dbd9daffddc669f6eb933c7a', 'curl/7.81.0', '2026-12-03 15:39:38', NULL, '2026-11-26 15:39:38'),
(3, 1, '86550342df37b08f84cd74af306a953394bd3ffdf03f7fa841d741602154552e', 'curl/7.81.0', '2026-12-03 15:39:38', NULL, '2026-11-26 15:39:38'),
(4, 1, '25ede27fe9c7f57231125576960d93c3bb1acfc55de1a79a7da39c6a6df1908e', 'curl/7.81.0', '2026-12-03 15:39:39', NULL, '2026-11-26 15:39:39'),
(5, 2, 'a4f439e01433e84ad3439d68f34ab41fb1d1df492ff53f22ece58b5cb32656e4', 'curl/7.81.0', '2026-12-03 15:39:42', '2026-11-26 15:39:56', '2026-11-26 15:39:42'),
(6, 2, '096e97c55df450c130f9cad797d3883cc0e1cd6f00659dfdbaa2e854b094c9a9', 'curl/7.81.0', '2026-12-03 15:39:42', '2026-11-26 15:39:56', '2026-11-26 15:39:42'),
(7, 4, '84c48b6ced7fb34170d55d7d1ad3be9875351274d05d669eafd1b0476dab3c13', 'curl/7.81.0', '2026-12-03 15:39:47', '2026-11-26 15:39:54', '2026-11-26 15:39:47'),
(8, 1, '5931ad5b7dcc42193a2f07232b6bf62f9d7cc661b5aa17a86f51a509f88d87a8', 'curl/7.81.0', '2026-12-03 15:39:53', '2026-11-26 15:39:54', '2026-11-26 15:39:53'),
(9, 4, '3e5d5cb07607c81f8ce7f314f554f1038feff0eca20044c11b4ebe4103d72e4c', 'curl/7.81.0', '2026-12-03 15:39:54', '2026-11-26 15:40:01', '2026-11-26 15:39:54'),
(10, 1, '88f4d19bdc8aa873395e98a03f069ae7b41e7dcdb3adc1c726bf6b1788ccca2d', 'curl/7.81.0', '2026-12-03 15:39:55', NULL, '2026-11-26 15:39:55'),
(11, 2, '2fcbd769d6fb22027e30d145a4b86e54eea88bb822b3afa07e59df4a4f67d00e', 'curl/7.81.0', '2026-12-03 15:39:56', '2026-11-26 15:39:57', '2026-11-26 15:39:56'),
(12, 2, '9d3c21a2f03d3245a05f0177165c55485fcce6363325b4fa390f1241793fb39f', 'curl/7.81.0', '2026-12-03 15:39:57', NULL, '2026-11-26 15:39:57'),
(13, 1, 'a94b2f8018d85f63e12264195873af2cc44e2abeede6787ac98d35d0c5d9f595', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/158.0.0.0 Safari/537.36', '2026-12-03 15:44:34', NULL, '2026-11-26 15:44:34'),
(14, 1, '71333a911d75b1da57cbfff9315046f248210f0205065876d0804a5f88ce3e00', 'curl/7.81.0', '2026-12-03 15:55:35', NULL, '2026-11-26 15:55:35'),
(15, 2, 'ade7c679d0176b7a731f520134156bd45de69848033b972e3645d65d826f44c3', 'curl/7.81.0', '2026-12-03 15:55:36', NULL, '2026-11-26 15:55:36'),
(16, 4, '8322dc342a15d1799c6110823ee5c2962576a279f9692d1fdac6b24d48209763', 'curl/7.81.0', '2026-12-03 15:55:38', NULL, '2026-11-26 15:55:38'),
(17, 1, 'e3b3dc331f15395c6cc1d26da18d00ff80bb18d3a3005eaed633f82773bc4b9b', 'curl/7.81.0', '2026-12-03 15:58:06', NULL, '2026-11-26 15:58:06'),
(18, 1, '49ab56e309fd6c6b28bfd635ec3dbcf6e0ad895fc5bb26931ff58e4d9beaf6d3', 'curl/7.81.0', '2026-12-03 15:59:41', NULL, '2026-11-26 15:59:41'),
(19, 2, '6618fc0848fcdfc459ae51d36fa1b76ab8943ed333164b9f977bd9f18a76c40d', 'curl/7.81.0', '2026-12-03 15:59:42', NULL, '2026-11-26 15:59:42'),
(20, 4, '179a0c637b26b14e5dcf0b46d7bf63407e27369fae5436c5413bc0c4d30adc03', 'curl/7.81.0', '2026-12-03 15:59:44', NULL, '2026-11-26 15:59:44'),
(21, 1, '9c3893471b499b7935dfe74ee8776aaae5d446b6fac4fe6f5d403b01b70d3b95', 'curl/7.81.0', '2026-12-03 16:23:31', NULL, '2026-11-26 16:23:31'),
(22, 2, '80e931476960539a4e25058f49d9635fdb479fa5ffbef64bcd0141ae5ed684d2', 'curl/7.81.0', '2026-12-03 16:23:32', NULL, '2026-11-26 16:23:32'),
(23, 4, 'b1b4593e816c1aa4e255dbefff56368b30994a9c285c25adbbaef6ed45784fdd', 'curl/7.81.0', '2026-12-03 16:23:34', NULL, '2026-11-26 16:23:34'),
(24, 1, '8f2a35480732a1ced3bd87ee61a802f72b1172cabfa9934d192fa26401a9dac5', 'curl/7.81.0', '2026-12-03 17:13:04', NULL, '2026-11-26 17:13:04'),
(25, 2, '9ab68a78a0a418b2ebb917442d2096438fd87594ac57a9ef0bc867bb9155c1d8', 'curl/7.81.0', '2026-12-03 17:13:05', NULL, '2026-11-26 17:13:05'),
(26, 4, 'ae1c320b9e0b7440bb8149f4c5c5647b92385e958c705459638b57ed33ab9e7e', 'curl/7.81.0', '2026-12-03 17:13:07', NULL, '2026-11-26 17:13:07'),
(29, 1, 'a964ba651fa361de0869401422997a30eeb00b2c2e8c4e8a9648ab3a6f1f4ddf', 'curl/7.81.0', '2026-12-04 11:21:33', NULL, '2026-11-27 11:21:33'),
(30, 2, '912653ea2a7575db6e06ed1987da47ab4db74a891062b2380411106bc29cfb7d', 'curl/7.81.0', '2026-12-04 11:21:34', NULL, '2026-11-27 11:21:34'),
(33, 1, '8867f0a227bfde275a6ceb71ae2ef4cb8e4898e16ab95731a5e3ecd65eca20b4', 'curl/7.81.0', '2026-12-04 11:26:32', NULL, '2026-11-27 11:26:32'),
(34, 2, '48c8b5d9b55c57870594d3371769f2968f403de5ee57e817ca7cb0078a61786e', 'curl/7.81.0', '2026-12-04 11:26:33', NULL, '2026-11-27 11:26:33'),
(37, 1, '333fe6706301cd66399e230a068380aa803a6f0793232d212348ca027d615e7a', 'curl/7.81.0', '2026-12-04 11:57:28', NULL, '2026-11-27 11:57:28'),
(38, 2, '4080e2dd57ffc595f833ef26b34e8ada876b9f824af7632d8e3f1a964a9a4872', 'curl/7.81.0', '2026-12-04 11:57:29', NULL, '2026-11-27 11:57:29'),
(42, 1, '40fb4ff51254b2dd7c3ed135ec4b1128e3dda7d89de96459dbc389c0286dd6e7', 'curl/7.81.0', '2026-12-04 12:43:11', NULL, '2026-11-27 12:43:11'),
(43, 2, '6f6fbc2c4cdffc248f03ccfefddabf4273d4264e375f002bb0f240fd49ace252', 'curl/7.81.0', '2026-12-04 12:43:12', NULL, '2026-11-27 12:43:12'),
(47, 1, '49fc1679731f63f85e54bf350319383878238e02fe6c4d6904991789b583eb12', 'curl/7.81.0', '2026-12-04 13:12:49', NULL, '2026-11-27 13:12:49'),
(48, 2, '79231da2ad45dc7de6eda5dddfc311ff2e65944a70a008c593b4210397bffcde', 'curl/7.81.0', '2026-12-04 13:12:50', NULL, '2026-11-27 13:12:50'),
(55, 1, '096a6899bbfb3850355b957232d16089bddb53fe133db5c23e1232f6f570686a', 'curl/7.81.0', '2026-12-04 13:21:42', NULL, '2026-11-27 13:21:42'),
(56, 2, 'aae47f33ab56272aa5fc32f8b2354cf86ee571bdd238805901d071ab4d40eee1', 'curl/7.81.0', '2026-12-04 13:21:43', NULL, '2026-11-27 13:21:43'),
(63, 1, '79983bced56a9a491487351b4cb4f2e6b854ee8d95883604dcf7ad9fca372b34', 'curl/7.81.0', '2026-12-04 15:26:17', NULL, '2026-11-27 15:26:17'),
(64, 2, '5680518a687c2e87942881de8d2aff3ce72d4216d2ff6faa4bff492ebdb16910', 'curl/7.81.0', '2026-12-04 15:26:18', NULL, '2026-11-27 15:26:18'),
(69, 1, '098c4c8e6a382404eb25b2bc871f41261cff4c95c731af98123ddd7ba89b4fc9', 'curl/7.81.0', '2026-12-04 15:43:54', NULL, '2026-11-27 15:43:54'),
(70, 2, 'fc944f21b05a25ad37f54fa3e2da3d44d6676329e90419c62c4efd0ff843e640', 'curl/7.81.0', '2026-12-04 15:43:55', NULL, '2026-11-27 15:43:55'),
(75, 1, '330abf198fcabab9793519606f785607f1962a9731af1ac9c2ce0b0ae1c4b0a1', 'curl/7.81.0', '2026-12-04 16:02:31', NULL, '2026-11-27 16:02:31'),
(76, 2, '2c46eeb7fe11f40551d4d721e03cb2e8af7e39b7b08a7b30887d36e0abfbe348', 'curl/7.81.0', '2026-12-04 16:02:32', NULL, '2026-11-27 16:02:32'),
(81, 1, '21048d9539cad29768e0e1b20d4bff56d223e47ef8fc3a6ac1b426bc2240b7fb', 'curl/7.81.0', '2026-12-04 16:45:11', NULL, '2026-11-27 16:45:11'),
(82, 2, '89d410ec7cf625fa6d224fe855112895009df1d7cdd968d502af2b7310e06ff4', 'curl/7.81.0', '2026-12-04 16:45:12', NULL, '2026-11-27 16:45:12');

-- --------------------------------------------------------

--
-- Table structure for table `t_tenancy`
--

CREATE TABLE `t_tenancy` (
  `int_tenancy_id` int(11) NOT NULL,
  `int_unit_id` int(11) NOT NULL,
  `int_user_id` int(11) NOT NULL,
  `int_application_id` int(11) DEFAULT NULL,
  `dt_start_date` date NOT NULL,
  `dt_end_date` date DEFAULT NULL,
  `dec_monthly_rent` decimal(10,2) NOT NULL,
  `dec_maintenance_charge` decimal(10,2) NOT NULL DEFAULT 0.00,
  `dec_security_deposit` decimal(10,2) NOT NULL DEFAULT 0.00,
  `dec_advance_amount` decimal(10,2) NOT NULL DEFAULT 0.00,
  `int_advance_months` int(11) NOT NULL DEFAULT 2,
  `dt_advance_paid_on` date DEFAULT NULL,
  `int_billing_day` int(11) NOT NULL DEFAULT 1,
  `int_due_day` int(11) NOT NULL DEFAULT 5,
  `vch_late_fee_type` varchar(10) NOT NULL DEFAULT 'NONE',
  `dec_late_fee_value` decimal(10,2) NOT NULL DEFAULT 0.00,
  `dt_notice_date` date DEFAULT NULL,
  `dt_move_out_date` date DEFAULT NULL,
  `int_move_out_changed_by` int(11) DEFAULT NULL,
  `txt_move_out_change_reason` text DEFAULT NULL,
  `dec_deposit_refunded` decimal(10,2) DEFAULT NULL,
  `vch_ended_reason` varchar(255) DEFAULT NULL,
  `dt_inspected_on` date DEFAULT NULL,
  `int_inspected_by` int(11) DEFAULT NULL,
  `tny_damage_found` tinyint(1) DEFAULT NULL,
  `txt_inspection_notes` text DEFAULT NULL,
  `int_status_id` int(11) NOT NULL,
  `int_live_unit_id` int(11) GENERATED ALWAYS AS (if(`int_status_id` in (1,2),`int_unit_id`,NULL)) STORED,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- --------------------------------------------------------

--
-- Table structure for table `t_unit_photo`
--

CREATE TABLE `t_unit_photo` (
  `int_unit_photo_id` int(11) NOT NULL,
  `int_unit_id` int(11) NOT NULL,
  `vch_file_path` varchar(500) NOT NULL,
  `vch_caption` varchar(150) DEFAULT NULL,
  `int_sort_order` int(11) NOT NULL DEFAULT 0,
  `tny_is_cover` tinyint(4) NOT NULL DEFAULT 0,
  `tny_is_active` tinyint(4) NOT NULL DEFAULT 1,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- --------------------------------------------------------

--
-- Table structure for table `t_user`
--

CREATE TABLE `t_user` (
  `int_user_id` int(11) NOT NULL,
  `vch_name` varchar(150) NOT NULL,
  `vch_username` varchar(50) DEFAULT NULL,
  `vch_phone` varchar(20) NOT NULL,
  `vch_email` varchar(150) DEFAULT NULL,
  `vch_password_hash` varchar(255) DEFAULT NULL,
  `int_role_id` int(11) NOT NULL,
  `tny_whatsapp_opt_in` tinyint(4) NOT NULL DEFAULT 1,
  `tny_is_active` tinyint(4) NOT NULL DEFAULT 1,
  `dtm_last_login_at` datetime DEFAULT NULL,
  `dtm_created_at` datetime NOT NULL DEFAULT current_timestamp(),
  `dtm_updated_at` datetime NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Dumping data for table `t_user`
--

INSERT INTO `t_user` (`int_user_id`, `vch_name`, `vch_username`, `vch_phone`, `vch_email`, `vch_password_hash`, `int_role_id`, `tny_whatsapp_opt_in`, `tny_is_active`, `dtm_last_login_at`, `dtm_created_at`, `dtm_updated_at`) VALUES
(1, 'Shuvadeep', 'owner', '9000000001', NULL, '$2a$10$uUAO0aus7X9HWkWO/TjxLusXWEM.rYYxpleUOXp15yqHBDEO0UKjG', 1, 1, 1, '2026-11-27 16:45:11', '2026-11-26 15:39:21', '2026-11-27 16:45:11'),
(2, 'Admin User', 'admin', '9000000002', NULL, '$2a$10$bfoubhTZrYjU7KU71CqbJ.Zo0b5VepMaO6nvQt2PsYUT9cEd5SkeW', 2, 1, 1, '2026-11-27 16:45:12', '2026-11-26 15:39:40', '2026-11-27 16:45:12'),
(4, 'Tenant Test', 'tanent', '9000000003', NULL, NULL, 3, 1, 1, '2026-11-26 17:13:07', '2026-11-26 15:39:44', '2026-11-26 17:13:07');

--
-- Indexes for dumped tables
--

--
-- Indexes for table `m_agreement_template`
--
ALTER TABLE `m_agreement_template`
  ADD PRIMARY KEY (`int_agreement_template_id`);

--
-- Indexes for table `m_application_status`
--
ALTER TABLE `m_application_status`
  ADD PRIMARY KEY (`int_application_status_id`),
  ADD UNIQUE KEY `uq_m_application_status_code` (`vch_code`);

--
-- Indexes for table `m_bill_item_type`
--
ALTER TABLE `m_bill_item_type`
  ADD PRIMARY KEY (`int_bill_item_type_id`),
  ADD UNIQUE KEY `uq_m_bill_item_type_code` (`vch_code`);

--
-- Indexes for table `m_bill_status`
--
ALTER TABLE `m_bill_status`
  ADD PRIMARY KEY (`int_bill_status_id`),
  ADD UNIQUE KEY `uq_m_bill_status_code` (`vch_code`);

--
-- Indexes for table `m_cost_bearer`
--
ALTER TABLE `m_cost_bearer`
  ADD PRIMARY KEY (`int_cost_bearer_id`),
  ADD UNIQUE KEY `uq_m_cost_bearer_code` (`vch_code`);

--
-- Indexes for table `m_damage_category`
--
ALTER TABLE `m_damage_category`
  ADD PRIMARY KEY (`int_damage_category_id`),
  ADD UNIQUE KEY `uq_m_damage_category_code` (`vch_code`);

--
-- Indexes for table `m_damage_severity`
--
ALTER TABLE `m_damage_severity`
  ADD PRIMARY KEY (`int_damage_severity_id`),
  ADD UNIQUE KEY `uq_m_damage_severity_code` (`vch_code`);

--
-- Indexes for table `m_damage_status`
--
ALTER TABLE `m_damage_status`
  ADD PRIMARY KEY (`int_damage_status_id`),
  ADD UNIQUE KEY `uq_m_damage_status_code` (`vch_code`);

--
-- Indexes for table `m_document_type`
--
ALTER TABLE `m_document_type`
  ADD PRIMARY KEY (`int_document_type_id`),
  ADD UNIQUE KEY `uq_m_document_type_code` (`vch_code`);

--
-- Indexes for table `m_floor`
--
ALTER TABLE `m_floor`
  ADD PRIMARY KEY (`int_floor_id`),
  ADD UNIQUE KEY `uq_m_floor_name` (`vch_name`);

--
-- Indexes for table `m_notification_channel`
--
ALTER TABLE `m_notification_channel`
  ADD PRIMARY KEY (`int_notification_channel_id`),
  ADD UNIQUE KEY `uq_m_notification_channel_code` (`vch_code`);

--
-- Indexes for table `m_notification_status`
--
ALTER TABLE `m_notification_status`
  ADD PRIMARY KEY (`int_notification_status_id`),
  ADD UNIQUE KEY `uq_m_notification_status_code` (`vch_code`);

--
-- Indexes for table `m_notification_template`
--
ALTER TABLE `m_notification_template`
  ADD PRIMARY KEY (`int_notification_template_id`),
  ADD UNIQUE KEY `uq_m_notification_template` (`vch_code`,`int_notification_channel_id`),
  ADD KEY `fk_m_notification_template_channel` (`int_notification_channel_id`);

--
-- Indexes for table `m_payment_method`
--
ALTER TABLE `m_payment_method`
  ADD PRIMARY KEY (`int_payment_method_id`),
  ADD UNIQUE KEY `uq_m_payment_method_code` (`vch_code`);

--
-- Indexes for table `m_payment_purpose`
--
ALTER TABLE `m_payment_purpose`
  ADD PRIMARY KEY (`int_payment_purpose_id`),
  ADD UNIQUE KEY `uq_m_payment_purpose_code` (`vch_code`);

--
-- Indexes for table `m_payment_status`
--
ALTER TABLE `m_payment_status`
  ADD PRIMARY KEY (`int_payment_status_id`),
  ADD UNIQUE KEY `uq_m_payment_status_code` (`vch_code`);

--
-- Indexes for table `m_role`
--
ALTER TABLE `m_role`
  ADD PRIMARY KEY (`int_role_id`),
  ADD UNIQUE KEY `uq_m_role_code` (`vch_code`);

--
-- Indexes for table `m_setting`
--
ALTER TABLE `m_setting`
  ADD PRIMARY KEY (`int_setting_id`),
  ADD UNIQUE KEY `uq_m_setting_key` (`vch_key`);

--
-- Indexes for table `m_tenancy_status`
--
ALTER TABLE `m_tenancy_status`
  ADD PRIMARY KEY (`int_tenancy_status_id`),
  ADD UNIQUE KEY `uq_m_tenancy_status_code` (`vch_code`);

--
-- Indexes for table `m_unit`
--
ALTER TABLE `m_unit`
  ADD PRIMARY KEY (`int_unit_id`),
  ADD UNIQUE KEY `uq_m_unit_code` (`vch_code`),
  ADD KEY `fk_m_unit_floor` (`int_floor_id`),
  ADD KEY `fk_m_unit_status` (`int_status_id`);

--
-- Indexes for table `m_unit_status`
--
ALTER TABLE `m_unit_status`
  ADD PRIMARY KEY (`int_unit_status_id`),
  ADD UNIQUE KEY `uq_m_unit_status_code` (`vch_code`);

--
-- Indexes for table `t_activity_log`
--
ALTER TABLE `t_activity_log`
  ADD PRIMARY KEY (`bint_activity_log_id`),
  ADD KEY `idx_t_activity_log_ref` (`vch_ref_type`,`int_ref_id`),
  ADD KEY `idx_t_activity_log_user` (`int_user_id`,`dtm_created_at`);

--
-- Indexes for table `t_agreement_version`
--
ALTER TABLE `t_agreement_version`
  ADD PRIMARY KEY (`int_agreement_version_id`),
  ADD UNIQUE KEY `uq_t_agreement_version` (`int_tenancy_id`,`int_version_no`),
  ADD KEY `fk_t_agreement_version_user` (`int_changed_by`);

--
-- Indexes for table `t_application`
--
ALTER TABLE `t_application`
  ADD PRIMARY KEY (`int_application_id`),
  ADD UNIQUE KEY `uq_t_application_no` (`vch_application_no`),
  ADD KEY `idx_t_application_status` (`int_status_id`,`dtm_created_at`),
  ADD KEY `idx_t_application_phone` (`vch_phone`),
  ADD KEY `fk_t_application_unit` (`int_unit_id`),
  ADD KEY `fk_t_application_user` (`int_user_id`),
  ADD KEY `fk_t_application_reviewer` (`int_reviewed_by`);

--
-- Indexes for table `t_application_document`
--
ALTER TABLE `t_application_document`
  ADD PRIMARY KEY (`int_application_document_id`),
  ADD KEY `idx_t_application_document_app` (`int_application_id`),
  ADD KEY `fk_t_application_document_type` (`int_document_type_id`);

--
-- Indexes for table `t_application_occupant`
--
ALTER TABLE `t_application_occupant`
  ADD PRIMARY KEY (`int_application_occupant_id`),
  ADD KEY `fk_t_application_occupant_app` (`int_application_id`);

--
-- Indexes for table `t_bill`
--
ALTER TABLE `t_bill`
  ADD PRIMARY KEY (`int_bill_id`),
  ADD UNIQUE KEY `uq_t_bill_no` (`vch_bill_no`),
  ADD UNIQUE KEY `uq_t_bill_period` (`int_tenancy_id`,`dt_period_month`),
  ADD KEY `idx_t_bill_status_due` (`int_status_id`,`dt_due_date`);

--
-- Indexes for table `t_bill_item`
--
ALTER TABLE `t_bill_item`
  ADD PRIMARY KEY (`int_bill_item_id`),
  ADD KEY `idx_t_bill_item_bill` (`int_bill_id`),
  ADD KEY `idx_t_bill_item_ref` (`vch_ref_type`,`int_ref_id`),
  ADD KEY `fk_t_bill_item_type` (`int_bill_item_type_id`);

--
-- Indexes for table `t_damage_photo`
--
ALTER TABLE `t_damage_photo`
  ADD PRIMARY KEY (`int_damage_photo_id`),
  ADD KEY `idx_t_damage_photo_request` (`int_damage_request_id`),
  ADD KEY `fk_t_damage_photo_user` (`int_uploaded_by`);

--
-- Indexes for table `t_damage_request`
--
ALTER TABLE `t_damage_request`
  ADD PRIMARY KEY (`int_damage_request_id`),
  ADD UNIQUE KEY `uq_t_damage_request_no` (`vch_request_no`),
  ADD KEY `idx_t_damage_request_tenancy` (`int_tenancy_id`),
  ADD KEY `idx_t_damage_request_status` (`int_status_id`,`dtm_created_at`),
  ADD KEY `fk_t_damage_request_unit` (`int_unit_id`),
  ADD KEY `fk_t_damage_request_category` (`int_damage_category_id`),
  ADD KEY `fk_t_damage_request_severity` (`int_damage_severity_id`),
  ADD KEY `fk_t_damage_request_bearer` (`int_cost_bearer_id`),
  ADD KEY `fk_t_damage_request_decided` (`int_decided_by`),
  ADD KEY `fk_t_damage_request_bill_item` (`int_bill_item_id`);

--
-- Indexes for table `t_damage_status_log`
--
ALTER TABLE `t_damage_status_log`
  ADD PRIMARY KEY (`int_damage_status_log_id`),
  ADD KEY `idx_t_damage_status_log_request` (`int_damage_request_id`),
  ADD KEY `fk_t_damage_status_log_from` (`int_from_status_id`),
  ADD KEY `fk_t_damage_status_log_to` (`int_to_status_id`),
  ADD KEY `fk_t_damage_status_log_user` (`int_changed_by`);

--
-- Indexes for table `t_notification`
--
ALTER TABLE `t_notification`
  ADD PRIMARY KEY (`bint_notification_id`),
  ADD KEY `idx_t_notification_status` (`int_status_id`,`dtm_created_at`),
  ADD KEY `idx_t_notification_ref` (`vch_ref_type`,`int_ref_id`),
  ADD KEY `idx_t_notification_user` (`int_user_id`),
  ADD KEY `fk_t_notification_template` (`int_notification_template_id`),
  ADD KEY `fk_t_notification_channel` (`int_notification_channel_id`);

--
-- Indexes for table `t_otp`
--
ALTER TABLE `t_otp`
  ADD PRIMARY KEY (`int_otp_id`),
  ADD KEY `idx_t_otp_phone` (`vch_phone`,`dtm_expires_at`);

--
-- Indexes for table `t_page`
--
ALTER TABLE `t_page`
  ADD PRIMARY KEY (`int_page_id`),
  ADD UNIQUE KEY `uq_t_page_version` (`vch_slug`,`int_version`),
  ADD KEY `fk_t_page_user` (`int_updated_by`);

--
-- Indexes for table `t_page_acknowledgement`
--
ALTER TABLE `t_page_acknowledgement`
  ADD PRIMARY KEY (`int_page_acknowledgement_id`),
  ADD UNIQUE KEY `uq_t_page_acknowledgement` (`int_page_id`,`int_user_id`),
  ADD KEY `fk_t_page_acknowledgement_user` (`int_user_id`);

--
-- Indexes for table `t_payment`
--
ALTER TABLE `t_payment`
  ADD PRIMARY KEY (`int_payment_id`),
  ADD UNIQUE KEY `uq_t_payment_gateway` (`vch_gateway_payment_id`),
  ADD KEY `idx_t_payment_bill` (`int_bill_id`),
  ADD KEY `idx_t_payment_tenancy` (`int_tenancy_id`),
  ADD KEY `fk_t_payment_application` (`int_application_id`),
  ADD KEY `fk_t_payment_purpose` (`int_payment_purpose_id`),
  ADD KEY `fk_t_payment_method` (`int_payment_method_id`),
  ADD KEY `fk_t_payment_status` (`int_status_id`),
  ADD KEY `fk_t_payment_recorded_by` (`int_recorded_by`);

--
-- Indexes for table `t_refresh_token`
--
ALTER TABLE `t_refresh_token`
  ADD PRIMARY KEY (`int_refresh_token_id`),
  ADD KEY `idx_t_refresh_token_user` (`int_user_id`);

--
-- Indexes for table `t_tenancy`
--
ALTER TABLE `t_tenancy`
  ADD PRIMARY KEY (`int_tenancy_id`),
  ADD UNIQUE KEY `uq_t_tenancy_live_unit` (`int_live_unit_id`),
  ADD KEY `idx_t_tenancy_user` (`int_user_id`),
  ADD KEY `idx_t_tenancy_move_out` (`dt_move_out_date`),
  ADD KEY `fk_t_tenancy_unit` (`int_unit_id`),
  ADD KEY `fk_t_tenancy_application` (`int_application_id`),
  ADD KEY `fk_t_tenancy_status` (`int_status_id`),
  ADD KEY `fk_t_tenancy_changed_by` (`int_move_out_changed_by`);

--
-- Indexes for table `t_unit_photo`
--
ALTER TABLE `t_unit_photo`
  ADD PRIMARY KEY (`int_unit_photo_id`),
  ADD KEY `idx_t_unit_photo_unit` (`int_unit_id`);

--
-- Indexes for table `t_user`
--
ALTER TABLE `t_user`
  ADD PRIMARY KEY (`int_user_id`),
  ADD UNIQUE KEY `uq_t_user_phone` (`vch_phone`),
  ADD UNIQUE KEY `uq_t_user_username` (`vch_username`),
  ADD KEY `fk_t_user_role` (`int_role_id`);

--
-- AUTO_INCREMENT for dumped tables
--

--
-- AUTO_INCREMENT for table `m_agreement_template`
--
ALTER TABLE `m_agreement_template`
  MODIFY `int_agreement_template_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=8;

--
-- AUTO_INCREMENT for table `m_application_status`
--
ALTER TABLE `m_application_status`
  MODIFY `int_application_status_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=6;

--
-- AUTO_INCREMENT for table `m_bill_item_type`
--
ALTER TABLE `m_bill_item_type`
  MODIFY `int_bill_item_type_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=10;

--
-- AUTO_INCREMENT for table `m_bill_status`
--
ALTER TABLE `m_bill_status`
  MODIFY `int_bill_status_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=8;

--
-- AUTO_INCREMENT for table `m_cost_bearer`
--
ALTER TABLE `m_cost_bearer`
  MODIFY `int_cost_bearer_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=4;

--
-- AUTO_INCREMENT for table `m_damage_category`
--
ALTER TABLE `m_damage_category`
  MODIFY `int_damage_category_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=9;

--
-- AUTO_INCREMENT for table `m_damage_severity`
--
ALTER TABLE `m_damage_severity`
  MODIFY `int_damage_severity_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=3;

--
-- AUTO_INCREMENT for table `m_damage_status`
--
ALTER TABLE `m_damage_status`
  MODIFY `int_damage_status_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=8;

--
-- AUTO_INCREMENT for table `m_document_type`
--
ALTER TABLE `m_document_type`
  MODIFY `int_document_type_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=6;

--
-- AUTO_INCREMENT for table `m_floor`
--
ALTER TABLE `m_floor`
  MODIFY `int_floor_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=6;

--
-- AUTO_INCREMENT for table `m_notification_channel`
--
ALTER TABLE `m_notification_channel`
  MODIFY `int_notification_channel_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=5;

--
-- AUTO_INCREMENT for table `m_notification_status`
--
ALTER TABLE `m_notification_status`
  MODIFY `int_notification_status_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=6;

--
-- AUTO_INCREMENT for table `m_notification_template`
--
ALTER TABLE `m_notification_template`
  MODIFY `int_notification_template_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=16;

--
-- AUTO_INCREMENT for table `m_payment_method`
--
ALTER TABLE `m_payment_method`
  MODIFY `int_payment_method_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=8;

--
-- AUTO_INCREMENT for table `m_payment_purpose`
--
ALTER TABLE `m_payment_purpose`
  MODIFY `int_payment_purpose_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=4;

--
-- AUTO_INCREMENT for table `m_payment_status`
--
ALTER TABLE `m_payment_status`
  MODIFY `int_payment_status_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=5;

--
-- AUTO_INCREMENT for table `m_role`
--
ALTER TABLE `m_role`
  MODIFY `int_role_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=4;

--
-- AUTO_INCREMENT for table `m_setting`
--
ALTER TABLE `m_setting`
  MODIFY `int_setting_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=13;

--
-- AUTO_INCREMENT for table `m_tenancy_status`
--
ALTER TABLE `m_tenancy_status`
  MODIFY `int_tenancy_status_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=4;

--
-- AUTO_INCREMENT for table `m_unit`
--
ALTER TABLE `m_unit`
  MODIFY `int_unit_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=53;

--
-- AUTO_INCREMENT for table `m_unit_status`
--
ALTER TABLE `m_unit_status`
  MODIFY `int_unit_status_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=4;

--
-- AUTO_INCREMENT for table `t_activity_log`
--
ALTER TABLE `t_activity_log`
  MODIFY `bint_activity_log_id` bigint(20) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=551;

--
-- AUTO_INCREMENT for table `t_agreement_version`
--
ALTER TABLE `t_agreement_version`
  MODIFY `int_agreement_version_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=19;

--
-- AUTO_INCREMENT for table `t_application`
--
ALTER TABLE `t_application`
  MODIFY `int_application_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=20;

--
-- AUTO_INCREMENT for table `t_application_document`
--
ALTER TABLE `t_application_document`
  MODIFY `int_application_document_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=15;

--
-- AUTO_INCREMENT for table `t_application_occupant`
--
ALTER TABLE `t_application_occupant`
  MODIFY `int_application_occupant_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=25;

--
-- AUTO_INCREMENT for table `t_bill`
--
ALTER TABLE `t_bill`
  MODIFY `int_bill_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=66;

--
-- AUTO_INCREMENT for table `t_bill_item`
--
ALTER TABLE `t_bill_item`
  MODIFY `int_bill_item_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=92;

--
-- AUTO_INCREMENT for table `t_damage_photo`
--
ALTER TABLE `t_damage_photo`
  MODIFY `int_damage_photo_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=25;

--
-- AUTO_INCREMENT for table `t_damage_request`
--
ALTER TABLE `t_damage_request`
  MODIFY `int_damage_request_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=41;

--
-- AUTO_INCREMENT for table `t_damage_status_log`
--
ALTER TABLE `t_damage_status_log`
  MODIFY `int_damage_status_log_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=67;

--
-- AUTO_INCREMENT for table `t_notification`
--
ALTER TABLE `t_notification`
  MODIFY `bint_notification_id` bigint(20) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=273;

--
-- AUTO_INCREMENT for table `t_otp`
--
ALTER TABLE `t_otp`
  MODIFY `int_otp_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=49;

--
-- AUTO_INCREMENT for table `t_page`
--
ALTER TABLE `t_page`
  MODIFY `int_page_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=14;

--
-- AUTO_INCREMENT for table `t_page_acknowledgement`
--
ALTER TABLE `t_page_acknowledgement`
  MODIFY `int_page_acknowledgement_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=9;

--
-- AUTO_INCREMENT for table `t_payment`
--
ALTER TABLE `t_payment`
  MODIFY `int_payment_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=60;

--
-- AUTO_INCREMENT for table `t_refresh_token`
--
ALTER TABLE `t_refresh_token`
  MODIFY `int_refresh_token_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=87;

--
-- AUTO_INCREMENT for table `t_tenancy`
--
ALTER TABLE `t_tenancy`
  MODIFY `int_tenancy_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=49;

--
-- AUTO_INCREMENT for table `t_unit_photo`
--
ALTER TABLE `t_unit_photo`
  MODIFY `int_unit_photo_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=49;

--
-- AUTO_INCREMENT for table `t_user`
--
ALTER TABLE `t_user`
  MODIFY `int_user_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=59;

--
-- Constraints for dumped tables
--

--
-- Constraints for table `m_notification_template`
--
ALTER TABLE `m_notification_template`
  ADD CONSTRAINT `fk_m_notification_template_channel` FOREIGN KEY (`int_notification_channel_id`) REFERENCES `m_notification_channel` (`int_notification_channel_id`);

--
-- Constraints for table `m_unit`
--
ALTER TABLE `m_unit`
  ADD CONSTRAINT `fk_m_unit_floor` FOREIGN KEY (`int_floor_id`) REFERENCES `m_floor` (`int_floor_id`),
  ADD CONSTRAINT `fk_m_unit_status` FOREIGN KEY (`int_status_id`) REFERENCES `m_unit_status` (`int_unit_status_id`);

--
-- Constraints for table `t_activity_log`
--
ALTER TABLE `t_activity_log`
  ADD CONSTRAINT `fk_t_activity_log_user` FOREIGN KEY (`int_user_id`) REFERENCES `t_user` (`int_user_id`);

--
-- Constraints for table `t_agreement_version`
--
ALTER TABLE `t_agreement_version`
  ADD CONSTRAINT `fk_t_agreement_version_tenancy` FOREIGN KEY (`int_tenancy_id`) REFERENCES `t_tenancy` (`int_tenancy_id`),
  ADD CONSTRAINT `fk_t_agreement_version_user` FOREIGN KEY (`int_changed_by`) REFERENCES `t_user` (`int_user_id`);

--
-- Constraints for table `t_application`
--
ALTER TABLE `t_application`
  ADD CONSTRAINT `fk_t_application_reviewer` FOREIGN KEY (`int_reviewed_by`) REFERENCES `t_user` (`int_user_id`),
  ADD CONSTRAINT `fk_t_application_status` FOREIGN KEY (`int_status_id`) REFERENCES `m_application_status` (`int_application_status_id`),
  ADD CONSTRAINT `fk_t_application_unit` FOREIGN KEY (`int_unit_id`) REFERENCES `m_unit` (`int_unit_id`),
  ADD CONSTRAINT `fk_t_application_user` FOREIGN KEY (`int_user_id`) REFERENCES `t_user` (`int_user_id`);

--
-- Constraints for table `t_application_document`
--
ALTER TABLE `t_application_document`
  ADD CONSTRAINT `fk_t_application_document_app` FOREIGN KEY (`int_application_id`) REFERENCES `t_application` (`int_application_id`),
  ADD CONSTRAINT `fk_t_application_document_type` FOREIGN KEY (`int_document_type_id`) REFERENCES `m_document_type` (`int_document_type_id`);

--
-- Constraints for table `t_application_occupant`
--
ALTER TABLE `t_application_occupant`
  ADD CONSTRAINT `fk_t_application_occupant_app` FOREIGN KEY (`int_application_id`) REFERENCES `t_application` (`int_application_id`);

--
-- Constraints for table `t_bill`
--
ALTER TABLE `t_bill`
  ADD CONSTRAINT `fk_t_bill_status` FOREIGN KEY (`int_status_id`) REFERENCES `m_bill_status` (`int_bill_status_id`),
  ADD CONSTRAINT `fk_t_bill_tenancy` FOREIGN KEY (`int_tenancy_id`) REFERENCES `t_tenancy` (`int_tenancy_id`);

--
-- Constraints for table `t_bill_item`
--
ALTER TABLE `t_bill_item`
  ADD CONSTRAINT `fk_t_bill_item_bill` FOREIGN KEY (`int_bill_id`) REFERENCES `t_bill` (`int_bill_id`),
  ADD CONSTRAINT `fk_t_bill_item_type` FOREIGN KEY (`int_bill_item_type_id`) REFERENCES `m_bill_item_type` (`int_bill_item_type_id`);

--
-- Constraints for table `t_damage_photo`
--
ALTER TABLE `t_damage_photo`
  ADD CONSTRAINT `fk_t_damage_photo_request` FOREIGN KEY (`int_damage_request_id`) REFERENCES `t_damage_request` (`int_damage_request_id`),
  ADD CONSTRAINT `fk_t_damage_photo_user` FOREIGN KEY (`int_uploaded_by`) REFERENCES `t_user` (`int_user_id`);

--
-- Constraints for table `t_damage_request`
--
ALTER TABLE `t_damage_request`
  ADD CONSTRAINT `fk_t_damage_request_bearer` FOREIGN KEY (`int_cost_bearer_id`) REFERENCES `m_cost_bearer` (`int_cost_bearer_id`),
  ADD CONSTRAINT `fk_t_damage_request_bill_item` FOREIGN KEY (`int_bill_item_id`) REFERENCES `t_bill_item` (`int_bill_item_id`),
  ADD CONSTRAINT `fk_t_damage_request_category` FOREIGN KEY (`int_damage_category_id`) REFERENCES `m_damage_category` (`int_damage_category_id`),
  ADD CONSTRAINT `fk_t_damage_request_decided` FOREIGN KEY (`int_decided_by`) REFERENCES `t_user` (`int_user_id`),
  ADD CONSTRAINT `fk_t_damage_request_severity` FOREIGN KEY (`int_damage_severity_id`) REFERENCES `m_damage_severity` (`int_damage_severity_id`),
  ADD CONSTRAINT `fk_t_damage_request_status` FOREIGN KEY (`int_status_id`) REFERENCES `m_damage_status` (`int_damage_status_id`),
  ADD CONSTRAINT `fk_t_damage_request_tenancy` FOREIGN KEY (`int_tenancy_id`) REFERENCES `t_tenancy` (`int_tenancy_id`),
  ADD CONSTRAINT `fk_t_damage_request_unit` FOREIGN KEY (`int_unit_id`) REFERENCES `m_unit` (`int_unit_id`);

--
-- Constraints for table `t_damage_status_log`
--
ALTER TABLE `t_damage_status_log`
  ADD CONSTRAINT `fk_t_damage_status_log_from` FOREIGN KEY (`int_from_status_id`) REFERENCES `m_damage_status` (`int_damage_status_id`),
  ADD CONSTRAINT `fk_t_damage_status_log_request` FOREIGN KEY (`int_damage_request_id`) REFERENCES `t_damage_request` (`int_damage_request_id`),
  ADD CONSTRAINT `fk_t_damage_status_log_to` FOREIGN KEY (`int_to_status_id`) REFERENCES `m_damage_status` (`int_damage_status_id`),
  ADD CONSTRAINT `fk_t_damage_status_log_user` FOREIGN KEY (`int_changed_by`) REFERENCES `t_user` (`int_user_id`);

--
-- Constraints for table `t_notification`
--
ALTER TABLE `t_notification`
  ADD CONSTRAINT `fk_t_notification_channel` FOREIGN KEY (`int_notification_channel_id`) REFERENCES `m_notification_channel` (`int_notification_channel_id`),
  ADD CONSTRAINT `fk_t_notification_status` FOREIGN KEY (`int_status_id`) REFERENCES `m_notification_status` (`int_notification_status_id`),
  ADD CONSTRAINT `fk_t_notification_template` FOREIGN KEY (`int_notification_template_id`) REFERENCES `m_notification_template` (`int_notification_template_id`),
  ADD CONSTRAINT `fk_t_notification_user` FOREIGN KEY (`int_user_id`) REFERENCES `t_user` (`int_user_id`);

--
-- Constraints for table `t_page`
--
ALTER TABLE `t_page`
  ADD CONSTRAINT `fk_t_page_user` FOREIGN KEY (`int_updated_by`) REFERENCES `t_user` (`int_user_id`);

--
-- Constraints for table `t_page_acknowledgement`
--
ALTER TABLE `t_page_acknowledgement`
  ADD CONSTRAINT `fk_t_page_acknowledgement_page` FOREIGN KEY (`int_page_id`) REFERENCES `t_page` (`int_page_id`),
  ADD CONSTRAINT `fk_t_page_acknowledgement_user` FOREIGN KEY (`int_user_id`) REFERENCES `t_user` (`int_user_id`);

--
-- Constraints for table `t_payment`
--
ALTER TABLE `t_payment`
  ADD CONSTRAINT `fk_t_payment_application` FOREIGN KEY (`int_application_id`) REFERENCES `t_application` (`int_application_id`),
  ADD CONSTRAINT `fk_t_payment_bill` FOREIGN KEY (`int_bill_id`) REFERENCES `t_bill` (`int_bill_id`),
  ADD CONSTRAINT `fk_t_payment_method` FOREIGN KEY (`int_payment_method_id`) REFERENCES `m_payment_method` (`int_payment_method_id`),
  ADD CONSTRAINT `fk_t_payment_purpose` FOREIGN KEY (`int_payment_purpose_id`) REFERENCES `m_payment_purpose` (`int_payment_purpose_id`),
  ADD CONSTRAINT `fk_t_payment_recorded_by` FOREIGN KEY (`int_recorded_by`) REFERENCES `t_user` (`int_user_id`),
  ADD CONSTRAINT `fk_t_payment_status` FOREIGN KEY (`int_status_id`) REFERENCES `m_payment_status` (`int_payment_status_id`),
  ADD CONSTRAINT `fk_t_payment_tenancy` FOREIGN KEY (`int_tenancy_id`) REFERENCES `t_tenancy` (`int_tenancy_id`);

--
-- Constraints for table `t_refresh_token`
--
ALTER TABLE `t_refresh_token`
  ADD CONSTRAINT `fk_t_refresh_token_user` FOREIGN KEY (`int_user_id`) REFERENCES `t_user` (`int_user_id`);

--
-- Constraints for table `t_tenancy`
--
ALTER TABLE `t_tenancy`
  ADD CONSTRAINT `fk_t_tenancy_application` FOREIGN KEY (`int_application_id`) REFERENCES `t_application` (`int_application_id`),
  ADD CONSTRAINT `fk_t_tenancy_changed_by` FOREIGN KEY (`int_move_out_changed_by`) REFERENCES `t_user` (`int_user_id`),
  ADD CONSTRAINT `fk_t_tenancy_status` FOREIGN KEY (`int_status_id`) REFERENCES `m_tenancy_status` (`int_tenancy_status_id`),
  ADD CONSTRAINT `fk_t_tenancy_unit` FOREIGN KEY (`int_unit_id`) REFERENCES `m_unit` (`int_unit_id`),
  ADD CONSTRAINT `fk_t_tenancy_user` FOREIGN KEY (`int_user_id`) REFERENCES `t_user` (`int_user_id`);

--
-- Constraints for table `t_unit_photo`
--
ALTER TABLE `t_unit_photo`
  ADD CONSTRAINT `fk_t_unit_photo_unit` FOREIGN KEY (`int_unit_id`) REFERENCES `m_unit` (`int_unit_id`);

--
-- Constraints for table `t_user`
--
ALTER TABLE `t_user`
  ADD CONSTRAINT `fk_t_user_role` FOREIGN KEY (`int_role_id`) REFERENCES `m_role` (`int_role_id`);
COMMIT;

/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;
