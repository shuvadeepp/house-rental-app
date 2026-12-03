-- =====================================================================
-- damage.sql  -  Damage requests: report, photos, owner decision, repair progress, separate damage bill
-- Target: MariaDB 10.4, schema rental_property_db.  Safe to re-run.
-- Needs bill.sql (USP_BILL_CREATE_MANUAL), tenancy.sql and the notification templates.
--
-- Rules (owner decisions)
--   * A request belongs to one tenancy (and its unit). The TENANT reports an issue for a live tenancy;
--     the OWNER can raise one for any tenancy, also an ended one (after the room inspection).
--     Tenant-raised requests start SUBMITTED (1) and the owner is notified (DAMAGE_SUBMITTED);
--     owner-raised ones start UNDER_REVIEW (2).
--   * DECISION (USP_DAMAGE_DECIDE), only from SUBMITTED / UNDER_REVIEW, only once:
--       - severity MINOR (2): the tenant pays everything (tenant share defaults to 100%),
--       - severity MAJOR (1): a case-by-case decision, the owner MUST give the tenant's share
--         (50-50, 80-20, 100... any 0 to 100%).
--     The owner gives the estimated total cost; the tenant's amount = cost x share% (rounded to paise).
--     Cost bearer is derived: 0% OWNER, 100% TENANT, anything between SPLIT (the exact amount is kept).
--     The request becomes APPROVED (3) and the tenant is told (DAMAGE_DECISION).
--   * The tenant's amount is billed on a SEPARATE damage bill (number DMG-yymm-nnnn, item type Damage charge),
--     never added to rent. If the bill cannot be created the decision still stands and
--     USP_DAMAGE_CREATE_BILL can be run again (the request shows tny_bill_pending = 1).
--     A 0% decision creates no bill.
--   * REJECT (USP_DAMAGE_REJECT): the request is not accepted, nothing is billed (status 4).
--   * Progress by the owner (USP_DAMAGE_CHANGE_STATUS): SUBMITTED -> UNDER_REVIEW, APPROVED -> IN_PROGRESS,
--     APPROVED/IN_PROGRESS -> RESOLVED, RESOLVED/REJECTED -> CLOSED. Every change is kept in t_damage_status_log.
--   * Photos are evidence and are never deleted: stage REPORT (tenant or owner, before the decision),
--     INSPECTION or RESOLUTION (owner only), at most 10 per request, none once CLOSED.
--   * A tenant sees and touches only the requests of their own tenancies.
--
-- Ids: status SUBMITTED 1 / UNDER_REVIEW 2 / APPROVED 3 / REJECTED 4 / IN_PROGRESS 5 / RESOLVED 6 / CLOSED 7;
-- severity MAJOR 1 / MINOR 2; cost bearer OWNER 1 / TENANT 2 / SPLIT 3; bill item type DAMAGE_CHARGE 5.
--
-- Status codes: 0 success | 1 validation/duplicate | 2 not found
--               3 business rule violation | 9 unexpected error
-- =====================================================================
USE rental_property_db;

DELIMITER $$

-- =====================================================================
-- READ (owner/admin pass p_user_id = NULL; a tenant ALWAYS passes their own id)
-- The list and the detail return the SAME columns.
-- =====================================================================
DROP PROCEDURE IF EXISTS USP_DAMAGE_GET_ALL$$
CREATE PROCEDURE USP_DAMAGE_GET_ALL(
    IN  p_page        INT,
    IN  p_size        INT,
    IN  p_search      VARCHAR(100),
    IN  p_status      VARCHAR(30),
    IN  p_severity    VARCHAR(30),
    IN  p_category_id INT,
    IN  p_tenancy_id  INT,
    IN  p_unit_id     INT,
    IN  p_user_id     INT,
    OUT p_total_rows  INT)
BEGIN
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

DROP PROCEDURE IF EXISTS USP_DAMAGE_GET_BY_ID$$
CREATE PROCEDURE USP_DAMAGE_GET_BY_ID(IN p_request_id INT, IN p_user_id INT)
BEGIN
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

-- the history of a request, oldest first
DROP PROCEDURE IF EXISTS USP_DAMAGE_LOG_GET$$
CREATE PROCEDURE USP_DAMAGE_LOG_GET(IN p_request_id INT)
BEGIN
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

-- the photos of a request (no file paths: the client asks for a photo by its id)
DROP PROCEDURE IF EXISTS USP_DAMAGE_PHOTO_GET$$
CREATE PROCEDURE USP_DAMAGE_PHOTO_GET(IN p_request_id INT)
BEGIN
    SELECT p.int_damage_photo_id, p.int_damage_request_id, p.vch_stage, p.int_uploaded_by,
           u.vch_name AS vch_uploaded_by_name, p.dtm_created_at
      FROM t_damage_photo p
      JOIN t_user u ON u.int_user_id = p.int_uploaded_by
     WHERE p.int_damage_request_id = p_request_id
     ORDER BY p.int_damage_photo_id;
END$$

-- one photo with its stored path, only if the caller may see it
DROP PROCEDURE IF EXISTS USP_DAMAGE_PHOTO_GET_BY_ID$$
CREATE PROCEDURE USP_DAMAGE_PHOTO_GET_BY_ID(IN p_photo_id INT, IN p_user_id INT)
BEGIN
    SELECT p.int_damage_photo_id, p.int_damage_request_id, p.vch_file_path, p.vch_stage
      FROM t_damage_photo p
      JOIN t_damage_request d ON d.int_damage_request_id = p.int_damage_request_id
      JOIN t_tenancy t ON t.int_tenancy_id = d.int_tenancy_id
     WHERE p.int_damage_photo_id = p_photo_id
       AND (p_user_id IS NULL OR t.int_user_id = p_user_id);
END$$

-- =====================================================================
-- USP_DAMAGE_CREATE : report an issue
-- p_user_id = the tenant's own id when the TENANT reports (live tenancy only), NULL for the OWNER.
-- =====================================================================
DROP PROCEDURE IF EXISTS USP_DAMAGE_CREATE$$
CREATE PROCEDURE USP_DAMAGE_CREATE(
    IN  p_tenancy_id  INT,
    IN  p_user_id     INT,
    IN  p_category_id INT,
    IN  p_title       VARCHAR(200),
    IN  p_description TEXT,
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255),
    OUT p_new_id      INT)
proc: BEGIN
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

-- =====================================================================
-- USP_DAMAGE_PHOTO_INSERT : attach one stored image to a request
-- p_user_id = the tenant's own id (may add REPORT photos while the owner has not decided), NULL for the owner.
-- =====================================================================
DROP PROCEDURE IF EXISTS USP_DAMAGE_PHOTO_INSERT$$
CREATE PROCEDURE USP_DAMAGE_PHOTO_INSERT(
    IN  p_request_id  INT,
    IN  p_user_id     INT,
    IN  p_file_path   VARCHAR(500),
    IN  p_stage       VARCHAR(20),
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255),
    OUT p_new_id      INT)
proc: BEGIN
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

-- =====================================================================
-- USP_DAMAGE_DECIDE : the owner's decision (once). Creates the separate damage bill when the tenant pays.
-- p_tenant_percent: 0..100, NULL = 100 for a MINOR damage; required for a MAJOR damage.
-- OUT p_bill_id is NULL when nothing was billed (or the bill could not be created: see the message and
-- tny_bill_pending, then run USP_DAMAGE_CREATE_BILL again).
-- =====================================================================
DROP PROCEDURE IF EXISTS USP_DAMAGE_DECIDE$$
CREATE PROCEDURE USP_DAMAGE_DECIDE(
    IN  p_request_id  INT,
    IN  p_severity_id INT,
    IN  p_estimated   DECIMAL(10,2),
    IN  p_tenant_percent DECIMAL(5,2),
    IN  p_note        TEXT,
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255),
    OUT p_bill_id     INT)
proc: BEGIN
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
        -- the separate damage bill (it commits on its own, so it runs after the decision is safe)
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

-- =====================================================================
-- USP_DAMAGE_CREATE_BILL : the damage bill for the tenant's share (once per request)
-- Safe to call again: a request that already has its bill answers "already billed".
-- =====================================================================
DROP PROCEDURE IF EXISTS USP_DAMAGE_CREATE_BILL$$
CREATE PROCEDURE USP_DAMAGE_CREATE_BILL(
    IN  p_request_id  INT,
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255),
    OUT p_bill_id     INT)
proc: BEGIN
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

    -- two callers for the same request wait for each other, so a request is never billed twice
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

        -- a one-off bill cannot be dated the 1st and a tenancy has one bill per date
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

-- =====================================================================
-- USP_DAMAGE_REJECT : the request is not accepted; nothing is billed
-- =====================================================================
DROP PROCEDURE IF EXISTS USP_DAMAGE_REJECT$$
CREATE PROCEDURE USP_DAMAGE_REJECT(
    IN  p_request_id  INT,
    IN  p_reason      TEXT,
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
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

-- =====================================================================
-- USP_DAMAGE_CHANGE_STATUS : repair progress (the decision itself goes through DECIDE / REJECT)
--   1 -> 2   start the review
--   3 -> 5   repair started        3 or 5 -> 6   repair done        6 or 4 -> 7   closed
-- =====================================================================
DROP PROCEDURE IF EXISTS USP_DAMAGE_CHANGE_STATUS$$
CREATE PROCEDURE USP_DAMAGE_CHANGE_STATUS(
    IN  p_request_id  INT,
    IN  p_to_status   INT,
    IN  p_comment     TEXT,
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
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

DELIMITER ;
