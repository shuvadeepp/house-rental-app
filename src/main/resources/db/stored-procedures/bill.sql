-- =====================================================================
-- bill.sql  -  Monthly bills, bill items and bill payments (DEMO payment gateway)
-- Target: MariaDB 10.4, schema rental_property_db.  Safe to re-run.
-- Needs payment.sql (advance payments) and the application/tenancy tables.
--
-- Payment gateway: for now every online payment is a DEMO ("MOCK"): create an order, then
-- confirm it (success or failure). A real gateway (Razorpay) will later fill the same
-- procedures with its own ids and signature, so nothing in here changes.
--
-- Rules
--   * One bill per tenancy per month (uq_t_bill_period). dt_period_month = 1st of the month.
--     USP_BILL_GENERATE is safe to run any number of times: a month already billed is skipped.
--   * A tenancy is billed for a month when the tenant has moved in by that month's billing date
--     (start date <= billing date) and has not moved out. Partial first months are NOT pro-rated;
--     the owner adds a one-off bill (USP_BILL_CREATE_MANUAL) if wanted.
--   * Bill = rent + maintenance (+ extras the owner adds). NO late fee is ever added (owner decision).
--   * NOTICE PERIOD: a bill whose billing date falls AFTER the notice date and ON/BEFORE the move-out
--     date has its RENT paid from the tenant's advance (method ADVANCE_ADJUST), never more than the
--     advance that is left. Maintenance (not covered by the advance) stays payable.
--     Fully covered => PAID_FROM_ADVANCE.
--   * Part payments are allowed. Status: PAID when nothing is left; OVERDUE when something is left
--     after the due date; PARTIALLY_PAID when part is paid; otherwise ISSUED.
--   * Money rules: a payment can never exceed what is outstanding; paid/cancelled bills cannot be paid.
--
-- Ids: bill status ISSUED 2 / PARTIALLY_PAID 3 / PAID 4 / OVERDUE 5 / PAID_FROM_ADVANCE 6 / CANCELLED 7;
-- payment status PENDING 1 / SUCCESS 2 / FAILED 3; purpose RENT 1; methods UPI 1, CARD 2, NETBANKING 3,
-- CASH 4, BANK_TRANSFER 5, ADVANCE_ADJUST 6, OTHER 7; bill item types RENT 1, MAINTENANCE 2, ELECTRICITY 3,
-- WATER 4, DAMAGE_CHARGE 5, LATE_FEE 6, ADVANCE_ADJUSTMENT 7, ADJUSTMENT 8, OTHER 9.
--
-- Status codes: 0 success | 1 validation/duplicate | 2 not found
--               3 business rule violation | 9 unexpected error
-- =====================================================================
USE rental_property_db;

DELIMITER $$

-- =====================================================================
-- READ
-- Owner/admin pass p_user_id = NULL; a tenant ALWAYS passes their own user id,
-- which restricts every result to their own tenancies.
-- The list and the detail return the SAME columns.
-- =====================================================================
DROP PROCEDURE IF EXISTS USP_BILL_GET_ALL$$
CREATE PROCEDURE USP_BILL_GET_ALL(
    IN  p_page        INT,
    IN  p_size        INT,
    IN  p_search      VARCHAR(100),
    IN  p_status      VARCHAR(30),
    IN  p_tenancy_id  INT,
    IN  p_unit_id     INT,
    IN  p_user_id     INT,
    IN  p_period_from DATE,
    IN  p_period_to   DATE,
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

DROP PROCEDURE IF EXISTS USP_BILL_GET_BY_ID$$
CREATE PROCEDURE USP_BILL_GET_BY_ID(IN p_bill_id INT, IN p_user_id INT)
BEGIN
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

DROP PROCEDURE IF EXISTS USP_BILL_ITEMS_GET$$
CREATE PROCEDURE USP_BILL_ITEMS_GET(IN p_bill_id INT)
BEGIN
    SELECT i.int_bill_item_id, i.int_bill_id, i.int_bill_item_type_id,
           it.vch_code AS vch_type_code, it.vch_name AS vch_type_name,
           i.vch_description, i.dec_amount, i.vch_ref_type, i.int_ref_id
      FROM t_bill_item i
      JOIN m_bill_item_type it ON it.int_bill_item_type_id = i.int_bill_item_type_id
     WHERE i.int_bill_id = p_bill_id
     ORDER BY i.int_bill_item_id;
END$$

-- Dashboard numbers for one month (p_month is any date inside it; NULL = this month)
DROP PROCEDURE IF EXISTS USP_BILL_SUMMARY$$
CREATE PROCEDURE USP_BILL_SUMMARY(IN p_month DATE)
BEGIN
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

-- =====================================================================
-- GENERATE MONTHLY BILLS  (safe to run twice)
--   p_period_month = NULL : the scheduler. Bills the month of p_as_of for every tenancy whose
--                           billing date has arrived (a missed night is caught up).
--   p_period_month = date : the owner asks for a specific month (must be the 1st). The billing
--                           date does not have to have arrived. Not later than next month.
-- =====================================================================
DROP PROCEDURE IF EXISTS USP_BILL_GENERATE$$
CREATE PROCEDURE USP_BILL_GENERATE(
    IN  p_as_of           DATE,
    IN  p_period_month    DATE,
    IN  p_actor_id        INT,
    OUT p_status_code     INT,
    OUT p_message         VARCHAR(255),
    OUT p_created         INT,
    OUT p_skipped_existing INT,
    OUT p_from_advance    INT)
proc: BEGIN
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

        -- notice period: the RENT comes out of the advance, never more than what is left of it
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

-- =====================================================================
-- ONE-OFF BILL (pro-rated rent, damage charge, electricity...)
--   p_kind 'BILL' : any other charge, tenancy must be live.   number BILL-yymm-nnnn
--   p_kind 'DMG'  : damage bill, tenancy may already have ended. number DMG-yymm-nnnn
--   p_items: JSON list [{"typeId":5,"description":"Wash basin","amount":1500.00}, ...]
-- The bill's "period" is the bill date (not the 1st of a month), so it never clashes with the
-- monthly bill of that month.
-- =====================================================================
DROP PROCEDURE IF EXISTS USP_BILL_CREATE_MANUAL$$
CREATE PROCEDURE USP_BILL_CREATE_MANUAL(
    IN  p_tenancy_id  INT,
    IN  p_kind        VARCHAR(10),
    IN  p_period_date DATE,
    IN  p_due_date    DATE,
    IN  p_items       LONGTEXT,
    IN  p_notes       TEXT,
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255),
    OUT p_new_id      INT)
proc: BEGIN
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

    -- validate every item before anything is written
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

-- ---------------------------------------------------------------------
-- USP_BILL_ITEM_ADD : add a charge (electricity, water...) or a discount (Adjustment) to an unpaid bill
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_BILL_ITEM_ADD$$
CREATE PROCEDURE USP_BILL_ITEM_ADD(
    IN  p_bill_id       INT,
    IN  p_item_type_id  INT,
    IN  p_description   VARCHAR(255),
    IN  p_amount        DECIMAL(10,2),
    IN  p_actor_id      INT,
    OUT p_status_code   INT,
    OUT p_message       VARCHAR(255),
    OUT p_new_id        INT)
proc: BEGIN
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

-- ---------------------------------------------------------------------
-- USP_BILL_CANCEL : only a bill with nothing paid yet
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_BILL_CANCEL$$
CREATE PROCEDURE USP_BILL_CANCEL(
    IN  p_bill_id     INT,
    IN  p_reason      VARCHAR(500),
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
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

-- =====================================================================
-- PAYMENTS OF BILLS
-- =====================================================================

-- payments shown to the owner (all) or to a tenant (their own, p_user_id)
DROP PROCEDURE IF EXISTS USP_PAYMENT_GET_ALL$$
CREATE PROCEDURE USP_PAYMENT_GET_ALL(
    IN  p_page       INT,
    IN  p_size       INT,
    IN  p_search     VARCHAR(100),
    IN  p_status_id  INT,
    IN  p_purpose_id INT,
    IN  p_bill_id    INT,
    IN  p_user_id    INT,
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

-- ---------------------------------------------------------------------
-- USP_PAYMENT_CREATE_ORDER : a tenant starts an online payment (DEMO gateway for now).
-- Creates a PENDING payment. p_amount NULL = the whole outstanding amount; part payment allowed.
-- p_user_id (the logged-in tenant) must own the bill.
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_PAYMENT_CREATE_ORDER$$
CREATE PROCEDURE USP_PAYMENT_CREATE_ORDER(
    IN  p_bill_id       INT,
    IN  p_amount        DECIMAL(10,2),
    IN  p_gateway       VARCHAR(30),
    IN  p_order_id      VARCHAR(100),
    IN  p_user_id       INT,
    OUT p_status_code   INT,
    OUT p_message       VARCHAR(255),
    OUT p_payment_id    INT,
    OUT p_order_amount  DECIMAL(10,2))
proc: BEGIN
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

-- ---------------------------------------------------------------------
-- USP_PAYMENT_CONFIRM : the gateway (demo now, Razorpay later) reports the result of an order.
-- p_success 1 = paid, 0 = failed. Safe to call twice with the same result (idempotent).
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_PAYMENT_CONFIRM$$
CREATE PROCEDURE USP_PAYMENT_CONFIRM(
    IN  p_payment_id         INT,
    IN  p_success            TINYINT,
    IN  p_method_id          INT,
    IN  p_gateway_payment_id VARCHAR(100),
    IN  p_signature          VARCHAR(255),
    IN  p_raw_payload        LONGTEXT,
    IN  p_user_id            INT,
    OUT p_status_code        INT,
    OUT p_message            VARCHAR(255),
    OUT p_bill_id            INT)
proc: BEGIN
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

    -- the same result delivered again changes nothing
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

    -- success: the bill must still be payable and the amount must still fit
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

-- ---------------------------------------------------------------------
-- USP_BILL_RECORD_PAYMENT : the owner records cash / UPI / bank transfer received
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_BILL_RECORD_PAYMENT$$
CREATE PROCEDURE USP_BILL_RECORD_PAYMENT(
    IN  p_bill_id      INT,
    IN  p_amount       DECIMAL(10,2),
    IN  p_method_id    INT,
    IN  p_reference_no VARCHAR(100),
    IN  p_paid_on      DATE,
    IN  p_actor_id     INT,
    OUT p_status_code  INT,
    OUT p_message      VARCHAR(255),
    OUT p_new_id       INT)
proc: BEGIN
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

-- =====================================================================
-- DAILY JOBS (called by the scheduler, also safe to call by hand)
-- =====================================================================

-- Unpaid bills whose due date has passed become OVERDUE (a label only: there is no late fee).
DROP PROCEDURE IF EXISTS USP_BILL_MARK_OVERDUE$$
CREATE PROCEDURE USP_BILL_MARK_OVERDUE(
    IN  p_as_of       DATE,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255),
    OUT p_updated     INT)
BEGIN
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
    -- unfinished online payment orders older than a day are closed
    UPDATE t_payment SET int_status_id = 3
     WHERE int_status_id = 1 AND dtm_created_at < DATE_SUB(NOW(), INTERVAL 24 HOUR);
    COMMIT;
    SET p_message = CONCAT(p_updated, ' bill(s) marked overdue');
END$$

-- One reminder per bill, REMINDER_DAYS_BEFORE days before the due date.
DROP PROCEDURE IF EXISTS USP_BILL_QUEUE_REMINDERS$$
CREATE PROCEDURE USP_BILL_QUEUE_REMINDERS(
    IN  p_as_of       DATE,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255),
    OUT p_queued      INT)
BEGIN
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

DELIMITER ;
