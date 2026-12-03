-- =====================================================================
-- common.sql  -  Shared procedures (activity log)
-- Target: MariaDB 10.4 / MySQL 5.7+, schema rental_property_db
-- Safe to re-run (every object starts with DROP ... IF EXISTS).
-- Status codes: 0 success | 1 validation/duplicate | 2 not found
--               3 business rule violation | 9 unexpected error
-- =====================================================================
USE rental_property_db;

DELIMITER $$

-- ---------------------------------------------------------------------
-- USP_ACTIVITY_LOG_INSERT : write one audit row
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_ACTIVITY_LOG_INSERT$$
CREATE PROCEDURE USP_ACTIVITY_LOG_INSERT(
    IN  p_user_id     INT,
    IN  p_action      VARCHAR(60),
    IN  p_ref_type    VARCHAR(30),
    IN  p_ref_id      INT,
    IN  p_before      LONGTEXT,
    IN  p_after       LONGTEXT,
    IN  p_ip          VARCHAR(45),
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255),
    OUT p_new_id      BIGINT)
proc: BEGIN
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

-- ---------------------------------------------------------------------
-- USP_ACTIVITY_LOG_GET_ALL : owner/admin audit list (paged, filtered)
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_ACTIVITY_LOG_GET_ALL$$
CREATE PROCEDURE USP_ACTIVITY_LOG_GET_ALL(
    IN  p_page       INT,
    IN  p_size       INT,
    IN  p_search     VARCHAR(100),
    IN  p_user_id    INT,
    IN  p_ref_type   VARCHAR(30),
    IN  p_from_date  DATE,
    IN  p_to_date    DATE,
    OUT p_total_rows INT)
BEGIN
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

DELIMITER ;
