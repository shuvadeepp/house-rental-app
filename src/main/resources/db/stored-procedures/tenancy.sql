-- =====================================================================
-- tenancy.sql  -  Tenancies: move-out notice, room inspection, ending the tenancy, advance refund
-- Target: MariaDB 10.4, schema rental_property_db.  Safe to re-run.
-- Needs migration 004_t_tenancy_inspection.sql and the application/bill/payment scripts.
--
-- Rules (owner decisions)
--   * A tenancy is created by approving an application (USP_APPLICATION_APPROVE). It is ACTIVE (1).
--   * MOVE-OUT BUTTON (USP_TENANCY_GIVE_NOTICE): the tenant gives notice TODAY. The move-out date is
--     today + the tenancy's advance months (1 month advance = 1 month notice; at least 1). The tenancy
--     becomes NOTICE_GIVEN (2) and the owner gets a NOTICE_GIVEN notification. The tenant does not pay
--     rent in that period: bill.sql pays it from the advance. The owner may give notice for a tenant
--     (and pick the date); the tenant is then told with MOVE_OUT_CHANGED.
--   * The owner can change the move-out date with a reason (USP_TENANCY_CHANGE_MOVE_OUT); who and why are
--     kept on the tenancy, and the tenant is told. Bills already created are NOT recalculated.
--   * ROOM INSPECTION (USP_TENANCY_RECORD_INSPECTION): the owner checks the room by hand and records the
--     result (clear, or damage found + notes). Damage is billed SEPARATELY (damage module), never with rent.
--   * ENDING (USP_TENANCY_END_DUE): a NOTICE_GIVEN tenancy whose move-out date has passed becomes ENDED (3),
--     dt_end_date = the move-out date, and its unit goes back to AVAILABLE (1). The unit is NOT listed again
--     automatically. The nightly job ends the tenancies whose move-out date was yesterday or earlier; the owner
--     can end one on/after its move-out date by hand.
--   * ADVANCE REFUND (USP_TENANCY_RECORD_REFUND): whatever is left of the advance after the notice-period rent
--     (advance - used from advance - already refunded) can be refunded by the owner once the tenancy is ENDED.
--     Unpaid bills are NOT deducted automatically; the owner sees them next to the refundable amount.
--
-- Ids: tenancy status ACTIVE 1 / NOTICE_GIVEN 2 / ENDED 3; unit status AVAILABLE 1 / OCCUPIED 2;
-- payment purpose RENT 1 / ADVANCE 2 / DEPOSIT_REFUND 3; methods UPI 1, CASH 4, BANK_TRANSFER 5, ADVANCE_ADJUST 6, OTHER 7;
-- payment status SUCCESS 2; bill status ISSUED 2 / PARTIALLY_PAID 3 / OVERDUE 5.
--
-- Status codes: 0 success | 1 validation/duplicate | 2 not found
--               3 business rule violation | 9 unexpected error
-- =====================================================================
USE rental_property_db;

DELIMITER $$

-- =====================================================================
-- READ  (owner/admin pass p_user_id = NULL; a tenant ALWAYS passes their own id)
-- The list and the detail return the SAME columns.
-- =====================================================================
DROP PROCEDURE IF EXISTS USP_TENANCY_GET_ALL$$
CREATE PROCEDURE USP_TENANCY_GET_ALL(
    IN  p_page        INT,
    IN  p_size        INT,
    IN  p_search      VARCHAR(100),
    IN  p_status      VARCHAR(30),
    IN  p_unit_id     INT,
    IN  p_user_id     INT,
    IN  p_inspection  VARCHAR(10),
    OUT p_total_rows  INT)
BEGIN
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

DROP PROCEDURE IF EXISTS USP_TENANCY_GET_BY_ID$$
CREATE PROCEDURE USP_TENANCY_GET_BY_ID(IN p_tenancy_id INT, IN p_user_id INT)
BEGIN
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

-- =====================================================================
-- USP_TENANCY_GIVE_NOTICE : the MOVE-OUT button
-- p_user_id    = the tenant's own id when the TENANT presses the button (restricts to their tenancy),
--                NULL when the OWNER does it for them.
-- p_move_out_date = owner only; NULL means today + advance months.
-- =====================================================================
DROP PROCEDURE IF EXISTS USP_TENANCY_GIVE_NOTICE$$
CREATE PROCEDURE USP_TENANCY_GIVE_NOTICE(
    IN  p_tenancy_id    INT,
    IN  p_user_id       INT,
    IN  p_move_out_date DATE,
    IN  p_note          VARCHAR(500),
    IN  p_actor_id      INT,
    OUT p_status_code   INT,
    OUT p_message       VARCHAR(255),
    OUT p_move_out      DATE)
proc: BEGIN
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
        -- the tenant pressed the button: tell the owner
        INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id, int_notification_channel_id,
                                    jsn_payload, vch_ref_type, int_ref_id, int_status_id)
        SELECT o.int_user_id, o.vch_phone, tp.int_notification_template_id, tp.int_notification_channel_id,
               JSON_OBJECT('tenant', v_tenant, 'move_out', DATE_FORMAT(v_out, '%d %b %Y')), 'TENANCY', p_tenancy_id, 1
          FROM t_user o
          JOIN m_role r ON r.int_role_id = o.int_role_id
          JOIN m_notification_template tp ON tp.vch_code = 'NOTICE_GIVEN' AND tp.tny_is_active = 1
         WHERE r.vch_code = 'OWNER' AND o.tny_is_active = 1 AND o.tny_whatsapp_opt_in = 1;
    ELSE
        -- the owner did it for the tenant: tell the tenant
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

-- =====================================================================
-- USP_TENANCY_CHANGE_MOVE_OUT : the owner moves the move-out date (reason is mandatory)
-- =====================================================================
DROP PROCEDURE IF EXISTS USP_TENANCY_CHANGE_MOVE_OUT$$
CREATE PROCEDURE USP_TENANCY_CHANGE_MOVE_OUT(
    IN  p_tenancy_id    INT,
    IN  p_move_out_date DATE,
    IN  p_reason        VARCHAR(500),
    IN  p_actor_id      INT,
    OUT p_status_code   INT,
    OUT p_message       VARCHAR(255))
proc: BEGIN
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

-- =====================================================================
-- USP_TENANCY_RECORD_INSPECTION : the owner checked the room by hand
-- p_damage_found 0 = room is clear, 1 = damage found (notes are then required).
-- It can be recorded again to correct it (every change is kept in the activity log).
-- =====================================================================
DROP PROCEDURE IF EXISTS USP_TENANCY_RECORD_INSPECTION$$
CREATE PROCEDURE USP_TENANCY_RECORD_INSPECTION(
    IN  p_tenancy_id    INT,
    IN  p_inspected_on  DATE,
    IN  p_damage_found  TINYINT,
    IN  p_notes         TEXT,
    IN  p_actor_id      INT,
    OUT p_status_code   INT,
    OUT p_message       VARCHAR(255))
proc: BEGIN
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

-- =====================================================================
-- USP_TENANCY_END_DUE : end the tenancies whose move-out date has come
--   p_cutoff     = tenancies with move-out date <= cutoff are ended
--                  (the nightly job passes YESTERDAY, so the tenant's last day is complete;
--                   the owner's manual end passes TODAY)
--   p_tenancy_id = NULL for the nightly job (all due tenancies), or one tenancy for the manual end
-- The tenancy becomes ENDED with dt_end_date = move-out date and its unit goes back to AVAILABLE
-- (a unit the owner set to NOT_FOR_RENT is left alone). Lock order: unit, then tenancy.
-- =====================================================================
DROP PROCEDURE IF EXISTS USP_TENANCY_END_DUE$$
CREATE PROCEDURE USP_TENANCY_END_DUE(
    IN  p_cutoff      DATE,
    IN  p_tenancy_id  INT,
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255),
    OUT p_ended       INT)
proc: BEGIN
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

-- =====================================================================
-- USP_TENANCY_RECORD_REFUND : the owner refunded part/all of the unused advance by hand
-- Only after the tenancy ENDED; never more than advance - used from advance - already refunded.
-- =====================================================================
DROP PROCEDURE IF EXISTS USP_TENANCY_RECORD_REFUND$$
CREATE PROCEDURE USP_TENANCY_RECORD_REFUND(
    IN  p_tenancy_id   INT,
    IN  p_amount       DECIMAL(10,2),
    IN  p_method_id    INT,
    IN  p_reference_no VARCHAR(100),
    IN  p_actor_id     INT,
    OUT p_status_code  INT,
    OUT p_message      VARCHAR(255),
    OUT p_new_id       INT)
proc: BEGIN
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

DELIMITER ;
