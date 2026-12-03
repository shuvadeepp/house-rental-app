-- =====================================================================
-- master.sql  -  Lookup masters (m_ tables) and floors
-- Target: MariaDB 10.4 / MySQL 5.7+, schema rental_property_db
-- Safe to re-run.
--
-- One generic set of procedures serves the 16 lookup masters. The master
-- key is checked against a fixed whitelist (UFN_MASTER_IS_VALID) BEFORE it is
-- used to build any table/column name, so no caller text ever becomes SQL.
--
--  Whitelisted keys (table = m_<key lower-case>, pk = int_<key>_id):
--   ROLE TENANCY_STATUS UNIT_STATUS APPLICATION_STATUS BILL_STATUS
--   PAYMENT_STATUS PAYMENT_METHOD PAYMENT_PURPOSE BILL_ITEM_TYPE
--   DAMAGE_STATUS DAMAGE_SEVERITY DAMAGE_CATEGORY COST_BEARER
--   DOCUMENT_TYPE NOTIFICATION_CHANNEL NOTIFICATION_STATUS
--
--  Rules: status/role/etc. masters are referenced by fixed id in logic, so
--  they can be renamed/re-ordered but NOT inserted, deactivated or deleted.
--  DAMAGE_CATEGORY and DOCUMENT_TYPE are extensible (insert/update/soft delete).
--
-- Status codes: 0 success | 1 validation/duplicate | 2 not found
--               3 business rule violation | 9 unexpected error
-- Read procedures reject a bad master key with SIGNAL SQLSTATE '45000'.
-- =====================================================================
USE rental_property_db;

DELIMITER $$

DROP FUNCTION IF EXISTS UFN_MASTER_IS_VALID$$
CREATE FUNCTION UFN_MASTER_IS_VALID(p_master VARCHAR(40)) RETURNS TINYINT(1)
DETERMINISTIC
BEGIN
    RETURN IF(p_master IN ('ROLE', 'TENANCY_STATUS', 'UNIT_STATUS', 'APPLICATION_STATUS',
                           'BILL_STATUS', 'PAYMENT_STATUS', 'PAYMENT_METHOD', 'PAYMENT_PURPOSE',
                           'BILL_ITEM_TYPE', 'DAMAGE_STATUS', 'DAMAGE_SEVERITY', 'DAMAGE_CATEGORY',
                           'COST_BEARER', 'DOCUMENT_TYPE', 'NOTIFICATION_CHANNEL',
                           'NOTIFICATION_STATUS'), 1, 0);
END$$

DROP FUNCTION IF EXISTS UFN_MASTER_IS_EXTENSIBLE$$
CREATE FUNCTION UFN_MASTER_IS_EXTENSIBLE(p_master VARCHAR(40)) RETURNS TINYINT(1)
DETERMINISTIC
BEGIN
    RETURN IF(p_master IN ('DAMAGE_CATEGORY', 'DOCUMENT_TYPE'), 1, 0);
END$$

-- ---------------------------------------------------------------------
-- USP_MASTER_DROPDOWN : active rows for a <select>
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_MASTER_DROPDOWN$$
CREATE PROCEDURE USP_MASTER_DROPDOWN(IN p_master VARCHAR(40))
BEGIN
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

-- ---------------------------------------------------------------------
-- USP_MASTER_GET_ALL : paged list with search on code/name
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_MASTER_GET_ALL$$
CREATE PROCEDURE USP_MASTER_GET_ALL(
    IN  p_master           VARCHAR(40),
    IN  p_page             INT,
    IN  p_size             INT,
    IN  p_search           VARCHAR(100),
    IN  p_include_inactive TINYINT,
    OUT p_total_rows       INT)
BEGIN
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

DROP PROCEDURE IF EXISTS USP_MASTER_GET_BY_ID$$
CREATE PROCEDURE USP_MASTER_GET_BY_ID(IN p_master VARCHAR(40), IN p_id INT)
BEGIN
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

-- ---------------------------------------------------------------------
-- USP_MASTER_INSERT : extensible masters only
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_MASTER_INSERT$$
CREATE PROCEDURE USP_MASTER_INSERT(
    IN  p_master      VARCHAR(40),
    IN  p_code        VARCHAR(30),
    IN  p_name        VARCHAR(100),
    IN  p_sort_order  INT,
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255),
    OUT p_new_id      INT)
proc: BEGIN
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

-- ---------------------------------------------------------------------
-- USP_MASTER_UPDATE : rename / re-order / (extensible only) deactivate
-- The code is never changed because logic may depend on it.
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_MASTER_UPDATE$$
CREATE PROCEDURE USP_MASTER_UPDATE(
    IN  p_master      VARCHAR(40),
    IN  p_id          INT,
    IN  p_name        VARCHAR(100),
    IN  p_sort_order  INT,
    IN  p_is_active   TINYINT,
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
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

-- ---------------------------------------------------------------------
-- USP_MASTER_DELETE : SOFT delete, extensible masters only
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_MASTER_DELETE$$
CREATE PROCEDURE USP_MASTER_DELETE(
    IN  p_master      VARCHAR(40),
    IN  p_id          INT,
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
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

-- =====================================================================
-- FLOORS (m_floor has no vch_code, so it has its own procedures)
-- =====================================================================

DROP PROCEDURE IF EXISTS USP_FLOOR_DROPDOWN$$
CREATE PROCEDURE USP_FLOOR_DROPDOWN()
BEGIN
    SELECT int_floor_id, vch_name, tny_is_owner_occupied
      FROM m_floor
     WHERE tny_is_active = 1
     ORDER BY int_sort_order, int_floor_id;
END$$

DROP PROCEDURE IF EXISTS USP_FLOOR_GET_ALL$$
CREATE PROCEDURE USP_FLOOR_GET_ALL(
    IN  p_page             INT,
    IN  p_size             INT,
    IN  p_search           VARCHAR(100),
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

DROP PROCEDURE IF EXISTS USP_FLOOR_GET_BY_ID$$
CREATE PROCEDURE USP_FLOOR_GET_BY_ID(IN p_floor_id INT)
BEGIN
    SELECT f.int_floor_id, f.vch_name, f.int_sort_order, f.tny_is_owner_occupied, f.tny_is_active,
           (SELECT COUNT(*) FROM m_unit u WHERE u.int_floor_id = f.int_floor_id AND u.tny_is_active = 1) AS int_unit_count,
           f.dtm_created_at, f.dtm_updated_at
      FROM m_floor f
     WHERE f.int_floor_id = p_floor_id;
END$$

DROP PROCEDURE IF EXISTS USP_FLOOR_INSERT$$
CREATE PROCEDURE USP_FLOOR_INSERT(
    IN  p_name           VARCHAR(50),
    IN  p_sort_order     INT,
    IN  p_owner_occupied TINYINT,
    IN  p_actor_id       INT,
    OUT p_status_code    INT,
    OUT p_message        VARCHAR(255),
    OUT p_new_id         INT)
proc: BEGIN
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

DROP PROCEDURE IF EXISTS USP_FLOOR_UPDATE$$
CREATE PROCEDURE USP_FLOOR_UPDATE(
    IN  p_floor_id       INT,
    IN  p_name           VARCHAR(50),
    IN  p_sort_order     INT,
    IN  p_owner_occupied TINYINT,
    IN  p_is_active      TINYINT,
    IN  p_actor_id       INT,
    OUT p_status_code    INT,
    OUT p_message        VARCHAR(255))
proc: BEGIN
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

DROP PROCEDURE IF EXISTS USP_FLOOR_DELETE$$
CREATE PROCEDURE USP_FLOOR_DELETE(
    IN  p_floor_id    INT,
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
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

DELIMITER ;
