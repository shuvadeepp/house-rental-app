-- =====================================================================
-- page.sql  -  Editable pages (house rules...) with versions and tenant acknowledgement
-- Target: MariaDB 10.4, schema rental_property_db.  Safe to re-run.
-- Needs the notification templates (RULES_UPDATED).
--
-- Rules
--   * A page is identified by its slug (a-z, 0-9, dash; e.g. "rules"). Every save that changes something creates
--     a NEW VERSION (1, 2, 3...); exactly one version of a slug is current. Old versions are kept for ever.
--   * The owner chooses whether the new version is PUBLISHED. An unpublished page is invisible to tenants and the
--     public; the owner still sees it.
--   * ACKNOWLEDGEMENT: a tenant acknowledges the CURRENT published version (t_page_acknowledgement points at that
--     version). A new version therefore needs a new acknowledgement. Acknowledging twice is harmless.
--   * Saving the "rules" page with notify = 1 queues RULES_UPDATED for every tenant who lives in a unit
--     (ACTIVE or NOTICE_GIVEN tenancy, messages switched on). Other pages cannot notify.
--   * USP_PAGE_ACK_STATUS tells the owner which resident tenants have / have not acknowledged the current version.
--
-- Status codes: 0 success | 1 validation/duplicate | 2 not found
--               3 business rule violation | 9 unexpected error
-- =====================================================================
USE rental_property_db;

DELIMITER $$

-- =====================================================================
-- READ
-- p_only_published = 1 for tenants and the public (an unpublished page does not exist for them)
-- p_user_id        = the tenant's own id to learn "have I acknowledged it?", else NULL
-- =====================================================================
DROP PROCEDURE IF EXISTS USP_PAGE_GET_ALL$$
CREATE PROCEDURE USP_PAGE_GET_ALL(IN p_only_published TINYINT, IN p_user_id INT)
BEGIN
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

-- one page with its text. p_version NULL = the current version.
DROP PROCEDURE IF EXISTS USP_PAGE_GET_BY_SLUG$$
CREATE PROCEDURE USP_PAGE_GET_BY_SLUG(IN p_slug VARCHAR(50), IN p_version INT, IN p_only_published TINYINT, IN p_user_id INT)
BEGIN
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

DROP PROCEDURE IF EXISTS USP_PAGE_VERSIONS_GET$$
CREATE PROCEDURE USP_PAGE_VERSIONS_GET(IN p_slug VARCHAR(50))
BEGIN
    SELECT p.int_page_id, LOWER(p.vch_slug) AS vch_slug, p.vch_title, p.int_version, p.tny_is_current, p.tny_is_published,
           CHAR_LENGTH(p.txt_body) AS int_body_length, p.int_updated_by, u.vch_name AS vch_updated_by_name,
           p.dtm_created_at, (SELECT COUNT(*) FROM t_page_acknowledgement a WHERE a.int_page_id = p.int_page_id) AS int_ack_count
      FROM t_page p
      LEFT JOIN t_user u ON u.int_user_id = p.int_updated_by
     WHERE p.vch_slug = LOWER(TRIM(p_slug))
     ORDER BY p.int_version DESC;
END$$

-- who has / has not acknowledged the CURRENT version (resident tenants only)
DROP PROCEDURE IF EXISTS USP_PAGE_ACK_STATUS$$
CREATE PROCEDURE USP_PAGE_ACK_STATUS(IN p_slug VARCHAR(50))
BEGIN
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

-- =====================================================================
-- USP_PAGE_SAVE : create a page, or save a new version of it (nothing changed = nothing saved)
-- =====================================================================
DROP PROCEDURE IF EXISTS USP_PAGE_SAVE$$
CREATE PROCEDURE USP_PAGE_SAVE(
    IN  p_slug        VARCHAR(50),
    IN  p_title       VARCHAR(200),
    IN  p_body        LONGTEXT,
    IN  p_published   TINYINT,
    IN  p_notify      TINYINT,
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255),
    OUT p_version     INT)
proc: BEGIN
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

    -- every save of the same page waits for the one before it. (Without this, two owners creating a NEW page at the
    -- same moment would both read "no page yet" and collide.)
    SET v_lock = CONCAT('page-save-', p_slug);
    IF GET_LOCK(v_lock, 10) <> 1 THEN
        SET v_lock = NULL;
        SET p_status_code = 3; SET p_message = 'This page is being saved right now. Try again in a moment'; LEAVE proc;
    END IF;

    main: BEGIN
        START TRANSACTION;
        -- two owners saving together: the loser sees the winner's version as the current one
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

-- =====================================================================
-- USP_PAGE_ACKNOWLEDGE : a tenant acknowledges the current PUBLISHED version
-- Harmless to repeat: the message says so and the first time is kept.
-- =====================================================================
DROP PROCEDURE IF EXISTS USP_PAGE_ACKNOWLEDGE$$
CREATE PROCEDURE USP_PAGE_ACKNOWLEDGE(
    IN  p_slug        VARCHAR(50),
    IN  p_user_id     INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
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

DELIMITER ;
