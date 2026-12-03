-- =====================================================================
-- auth.sql  -  Users, login credentials, tenant OTP, refresh tokens
-- Target: MariaDB 10.4 / MySQL 5.7+, schema rental_property_db
-- Safe to re-run. Passwords/OTPs/tokens arrive ALREADY HASHED from Java
-- (BCrypt for passwords and OTPs, SHA-256 hex for refresh tokens).
-- Status codes: 0 success | 1 validation/duplicate | 2 not found
--               3 business rule violation | 9 unexpected error
-- =====================================================================
USE rental_property_db;

DELIMITER $$

-- =====================================================================
-- USERS
-- =====================================================================

-- Login lookup. The ONLY procedure that returns vch_password_hash.
DROP PROCEDURE IF EXISTS USP_AUTH_GET_CREDENTIALS$$
CREATE PROCEDURE USP_AUTH_GET_CREDENTIALS(IN p_login VARCHAR(50))
BEGIN
    SELECT u.int_user_id, u.vch_name, u.vch_username, u.vch_phone, u.vch_email, u.vch_password_hash,
           u.int_role_id, r.vch_code AS vch_role_code,
           u.tny_whatsapp_opt_in, u.tny_is_active, u.dtm_last_login_at
      FROM t_user u
      JOIN m_role r ON r.int_role_id = u.int_role_id
     WHERE u.vch_phone = TRIM(p_login) OR u.vch_username = TRIM(p_login);
END$$

DROP PROCEDURE IF EXISTS USP_USER_GET_BY_ID$$
CREATE PROCEDURE USP_USER_GET_BY_ID(IN p_user_id INT)
BEGIN
    SELECT u.int_user_id, u.vch_name, u.vch_username, u.vch_phone, u.vch_email,
           u.int_role_id, r.vch_code AS vch_role_code, r.vch_name AS vch_role_name,
           u.tny_whatsapp_opt_in, u.tny_is_active, u.dtm_last_login_at,
           u.dtm_created_at, u.dtm_updated_at
      FROM t_user u
      JOIN m_role r ON r.int_role_id = u.int_role_id
     WHERE u.int_user_id = p_user_id;
END$$

DROP PROCEDURE IF EXISTS USP_USER_GET_ALL$$
CREATE PROCEDURE USP_USER_GET_ALL(
    IN  p_page       INT,
    IN  p_size       INT,
    IN  p_search     VARCHAR(100),
    IN  p_role_id    INT,
    IN  p_is_active  TINYINT,
    OUT p_total_rows INT)
BEGIN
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

DROP PROCEDURE IF EXISTS USP_USER_DROPDOWN$$
CREATE PROCEDURE USP_USER_DROPDOWN(IN p_role_id INT)
BEGIN
    SELECT int_user_id AS id, vch_name AS name, vch_phone AS phone
      FROM t_user
     WHERE tny_is_active = 1
       AND (p_role_id IS NULL OR int_role_id = p_role_id)
     ORDER BY vch_name;
END$$

-- Create ADMIN or TENANT users. OWNER can only be created by USP_AUTH_CREATE_OWNER.
DROP PROCEDURE IF EXISTS USP_USER_INSERT$$
CREATE PROCEDURE USP_USER_INSERT(
    IN  p_name            VARCHAR(150),
    IN  p_username        VARCHAR(50),
    IN  p_phone           VARCHAR(20),
    IN  p_email           VARCHAR(150),
    IN  p_password_hash   VARCHAR(255),
    IN  p_role_id         INT,
    IN  p_whatsapp_opt_in TINYINT,
    IN  p_actor_id        INT,
    OUT p_status_code     INT,
    OUT p_message         VARCHAR(255),
    OUT p_new_id          INT)
proc: BEGIN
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
        SET v_hash = NULL;   -- tenants log in with phone OTP only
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

DROP PROCEDURE IF EXISTS USP_USER_UPDATE$$
CREATE PROCEDURE USP_USER_UPDATE(
    IN  p_user_id         INT,
    IN  p_name            VARCHAR(150),
    IN  p_username        VARCHAR(50),
    IN  p_phone           VARCHAR(20),
    IN  p_email           VARCHAR(150),
    IN  p_whatsapp_opt_in TINYINT,
    IN  p_actor_id        INT,
    OUT p_status_code     INT,
    OUT p_message         VARCHAR(255))
proc: BEGIN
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

-- Soft delete (deactivate). Never removes the row.
DROP PROCEDURE IF EXISTS USP_USER_DELETE$$
CREATE PROCEDURE USP_USER_DELETE(
    IN  p_user_id     INT,
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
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

DROP PROCEDURE IF EXISTS USP_USER_RESTORE$$
CREATE PROCEDURE USP_USER_RESTORE(
    IN  p_user_id     INT,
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

-- Owner/Admin password change. Revokes every refresh token of that user.
DROP PROCEDURE IF EXISTS USP_USER_CHANGE_PASSWORD$$
CREATE PROCEDURE USP_USER_CHANGE_PASSWORD(
    IN  p_user_id       INT,
    IN  p_password_hash VARCHAR(255),
    IN  p_actor_id      INT,
    OUT p_status_code   INT,
    OUT p_message       VARCHAR(255))
proc: BEGIN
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

DROP PROCEDURE IF EXISTS USP_USER_RECORD_LOGIN$$
CREATE PROCEDURE USP_USER_RECORD_LOGIN(
    IN  p_user_id     INT,
    IN  p_ip          VARCHAR(45),
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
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

-- One-time bootstrap of the first OWNER. Refuses to run unless t_user is empty.
DROP PROCEDURE IF EXISTS USP_AUTH_CREATE_OWNER$$
CREATE PROCEDURE USP_AUTH_CREATE_OWNER(
    IN  p_name          VARCHAR(150),
    IN  p_username      VARCHAR(50),
    IN  p_phone         VARCHAR(20),
    IN  p_email         VARCHAR(150),
    IN  p_password_hash VARCHAR(255),
    OUT p_status_code   INT,
    OUT p_message       VARCHAR(255),
    OUT p_new_id        INT)
proc: BEGIN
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
    -- lock the scan so two parallel starts cannot both bootstrap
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

-- =====================================================================
-- TENANT OTP LOGIN
-- =====================================================================

-- Store a new OTP hash. Supersedes older unused OTPs. Max 3 per 10 minutes.
DROP PROCEDURE IF EXISTS USP_OTP_CREATE$$
CREATE PROCEDURE USP_OTP_CREATE(
    IN  p_phone         VARCHAR(20),
    IN  p_code_hash     VARCHAR(255),
    IN  p_purpose       VARCHAR(20),
    IN  p_valid_minutes INT,
    OUT p_status_code   INT,
    OUT p_message       VARCHAR(255),
    OUT p_new_id        INT)
proc: BEGIN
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

-- Latest OTP that is unused, unexpired and under 5 failed attempts.
DROP PROCEDURE IF EXISTS USP_OTP_GET_ACTIVE$$
CREATE PROCEDURE USP_OTP_GET_ACTIVE(IN p_phone VARCHAR(20), IN p_purpose VARCHAR(20))
BEGIN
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

DROP PROCEDURE IF EXISTS USP_OTP_REGISTER_FAILURE$$
CREATE PROCEDURE USP_OTP_REGISTER_FAILURE(
    IN  p_otp_id      INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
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

-- Mark an OTP used. Fails if it was already used (protects against replay races).
DROP PROCEDURE IF EXISTS USP_OTP_CONSUME$$
CREATE PROCEDURE USP_OTP_CONSUME(
    IN  p_otp_id      INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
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

-- =====================================================================
-- REFRESH TOKENS
-- =====================================================================

DROP PROCEDURE IF EXISTS USP_REFRESH_TOKEN_CREATE$$
CREATE PROCEDURE USP_REFRESH_TOKEN_CREATE(
    IN  p_user_id     INT,
    IN  p_token_hash  VARCHAR(255),
    IN  p_device      VARCHAR(150),
    IN  p_valid_days  INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255),
    OUT p_new_id      INT)
proc: BEGIN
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

-- Atomically revoke the old refresh token and store the new one.
-- Returns the owning user id so Java can issue a fresh access token.
DROP PROCEDURE IF EXISTS USP_REFRESH_TOKEN_ROTATE$$
CREATE PROCEDURE USP_REFRESH_TOKEN_ROTATE(
    IN  p_old_hash    VARCHAR(255),
    IN  p_new_hash    VARCHAR(255),
    IN  p_device      VARCHAR(150),
    IN  p_valid_days  INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255),
    OUT p_new_id      INT,
    OUT p_user_id     INT)
proc: BEGIN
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

DROP PROCEDURE IF EXISTS USP_REFRESH_TOKEN_REVOKE$$
CREATE PROCEDURE USP_REFRESH_TOKEN_REVOKE(
    IN  p_token_hash  VARCHAR(255),
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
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

DROP PROCEDURE IF EXISTS USP_REFRESH_TOKEN_REVOKE_ALL$$
CREATE PROCEDURE USP_REFRESH_TOKEN_REVOKE_ALL(
    IN  p_user_id     INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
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

DELIMITER ;
