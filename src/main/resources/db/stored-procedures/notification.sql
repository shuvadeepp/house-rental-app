-- =====================================================================
-- notification.sql  -  The notification queue (t_notification): list, dispatch, retry, inbox
-- Target: MariaDB 10.4, schema rental_property_db.  Safe to re-run.
--
-- Other procedures QUEUE a message (status QUEUED = 1) with a JSON payload of named values, for example
-- {"application_no":"APP-2611-0001","unit":"Unit 4"}. Java then renders the template text, sends it
-- through the channel's sender (a logging stub for now; WhatsApp/SMS later) and reports back here.
--
-- Rules
--   * CLAIM is atomic: a message is tagged with a unique token by one UPDATE, so two servers running
--     the dispatcher at once never send the same message twice. A claim older than 10 minutes (a server
--     died mid-send) is released and picked up again.
--   * A message goes QUEUED -> SENT (or FAILED). READ is set when the recipient opens it in the app.
--   * FAILED messages can be retried by the owner; they go back to QUEUED.
--   * The inbox ("mine") shows only messages that were really sent (SENT, DELIVERED, READ) to that user.
--
-- Ids: notification status QUEUED 1 / SENT 2 / DELIVERED 3 / READ 4 / FAILED 5.
-- Status codes: 0 success | 1 validation/duplicate | 2 not found
--               3 business rule violation | 9 unexpected error
-- =====================================================================
USE rental_property_db;

DELIMITER $$

-- ---------------------------------------------------------------------
-- USP_NOTIFICATION_GET_ALL : owner/admin list. p_user_id filters on the recipient.
-- Same columns as USP_NOTIFICATION_GET_BY_ID / _CLAIM / _GET_MINE.
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_NOTIFICATION_GET_ALL$$
CREATE PROCEDURE USP_NOTIFICATION_GET_ALL(
    IN  p_page          INT,
    IN  p_size          INT,
    IN  p_search        VARCHAR(100),
    IN  p_status_id     INT,
    IN  p_channel_id    INT,
    IN  p_template_code VARCHAR(50),
    IN  p_user_id       INT,
    IN  p_ref_type      VARCHAR(30),
    IN  p_from_date     DATE,
    IN  p_to_date       DATE,
    OUT p_total_rows    INT)
BEGIN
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

DROP PROCEDURE IF EXISTS USP_NOTIFICATION_GET_BY_ID$$
CREATE PROCEDURE USP_NOTIFICATION_GET_BY_ID(IN p_id BIGINT)
BEGIN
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

-- ---------------------------------------------------------------------
-- USP_NOTIFICATION_GET_MINE : a user's own inbox (only messages that were really sent to them)
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_NOTIFICATION_GET_MINE$$
CREATE PROCEDURE USP_NOTIFICATION_GET_MINE(
    IN  p_user_id     INT,
    IN  p_page        INT,
    IN  p_size        INT,
    IN  p_unread_only TINYINT,
    OUT p_total_rows  INT,
    OUT p_unread      INT)
BEGIN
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

DROP PROCEDURE IF EXISTS USP_NOTIFICATION_SUMMARY$$
CREATE PROCEDURE USP_NOTIFICATION_SUMMARY()
BEGIN
    SELECT COUNT(*) AS int_total,
           IFNULL(SUM(int_status_id = 1), 0) AS int_queued,
           IFNULL(SUM(int_status_id = 2), 0) AS int_sent,
           IFNULL(SUM(int_status_id = 3), 0) AS int_delivered,
           IFNULL(SUM(int_status_id = 4), 0) AS int_read,
           IFNULL(SUM(int_status_id = 5), 0) AS int_failed
      FROM t_notification;
END$$

-- ---------------------------------------------------------------------
-- USP_NOTIFICATION_CLAIM : take up to p_limit queued messages for sending.
-- Returns them (same columns as the list) and the claim token.
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_NOTIFICATION_CLAIM$$
CREATE PROCEDURE USP_NOTIFICATION_CLAIM(
    IN  p_limit       INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255),
    OUT p_token       VARCHAR(40))
BEGIN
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
    -- a claim older than 10 minutes means the sender died: put those messages back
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

-- the sender reports success
DROP PROCEDURE IF EXISTS USP_NOTIFICATION_MARK_SENT$$
CREATE PROCEDURE USP_NOTIFICATION_MARK_SENT(
    IN  p_id                  BIGINT,
    IN  p_provider_message_id VARCHAR(100),
    OUT p_status_code         INT,
    OUT p_message             VARCHAR(255))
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

-- the sender reports failure
DROP PROCEDURE IF EXISTS USP_NOTIFICATION_MARK_FAILED$$
CREATE PROCEDURE USP_NOTIFICATION_MARK_FAILED(
    IN  p_id          BIGINT,
    IN  p_error       TEXT,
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

-- ---------------------------------------------------------------------
-- USP_NOTIFICATION_RETRY : one FAILED message goes back to the queue
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_NOTIFICATION_RETRY$$
CREATE PROCEDURE USP_NOTIFICATION_RETRY(
    IN  p_id          BIGINT,
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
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

-- every FAILED message of the last 7 days goes back to the queue
DROP PROCEDURE IF EXISTS USP_NOTIFICATION_RETRY_FAILED$$
CREATE PROCEDURE USP_NOTIFICATION_RETRY_FAILED(
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255),
    OUT p_count       INT)
proc: BEGIN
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

-- ---------------------------------------------------------------------
-- INBOX: mark read (a user can only touch their own messages)
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_NOTIFICATION_MARK_READ$$
CREATE PROCEDURE USP_NOTIFICATION_MARK_READ(
    IN  p_id          BIGINT,
    IN  p_user_id     INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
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

DROP PROCEDURE IF EXISTS USP_NOTIFICATION_MARK_ALL_READ$$
CREATE PROCEDURE USP_NOTIFICATION_MARK_ALL_READ(
    IN  p_user_id     INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255),
    OUT p_count       INT)
proc: BEGIN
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

DELIMITER ;
