-- =====================================================================
-- dashboard.sql  -  Numbers for the owner dashboard and the tenant overview (read only)
-- Target: MariaDB 10.4, schema rental_property_db.  Safe to re-run.
--
-- Money rules (same as the bill procedures):
--   * "collected" = money really received in the month (cash, UPI, bank, online). Rent that was
--     taken from the advance is shown separately as "from advance".
--   * "overdue" = unpaid amount of bills whose due date has passed (any month). There is no late fee.
--   * Damage requests that are still open = statuses SUBMITTED 1, UNDER_REVIEW 2, APPROVED 3, IN_PROGRESS 5.
--   * A tenancy "gave notice" when its status is NOTICE_GIVEN (2).
-- =====================================================================
USE rental_property_db;

DELIMITER $$

-- ---------------------------------------------------------------------
-- USP_DASHBOARD_SUMMARY : one row with every card of the owner dashboard
-- p_month = any date inside the month to report on (NULL = this month)
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_DASHBOARD_SUMMARY$$
CREATE PROCEDURE USP_DASHBOARD_SUMMARY(IN p_month DATE)
BEGIN
    DECLARE v_start DATE;
    DECLARE v_end   DATE;

    SET v_start = DATE_SUB(IFNULL(p_month, CURDATE()), INTERVAL DAY(IFNULL(p_month, CURDATE())) - 1 DAY);
    SET v_end   = LAST_DAY(v_start);

    SELECT v_start AS dt_month,
           -- units
           (SELECT COUNT(*) FROM m_unit WHERE tny_is_active = 1)                                AS int_units_total,
           (SELECT COUNT(*) FROM m_unit WHERE tny_is_active = 1 AND int_status_id = 2)          AS int_units_occupied,
           (SELECT COUNT(*) FROM m_unit WHERE tny_is_active = 1 AND int_status_id = 1)          AS int_units_available,
           (SELECT COUNT(*) FROM m_unit WHERE tny_is_active = 1 AND int_status_id = 3)          AS int_units_not_for_rent,
           (SELECT COUNT(*) FROM m_unit WHERE tny_is_active = 1 AND tny_is_listed = 1)          AS int_units_listed,
           -- tenancies
           (SELECT COUNT(*) FROM t_tenancy WHERE int_status_id IN (1, 2))                       AS int_tenancies_live,
           (SELECT COUNT(*) FROM t_tenancy WHERE int_status_id = 2)                             AS int_notices_given,
           (SELECT COUNT(*) FROM t_tenancy WHERE int_status_id IN (1, 2) AND dt_move_out_date IS NOT NULL
               AND dt_move_out_date BETWEEN CURDATE() AND DATE_ADD(CURDATE(), INTERVAL 30 DAY)) AS int_move_outs_next_30_days,
           (SELECT COUNT(*) FROM t_user u JOIN m_role r ON r.int_role_id = u.int_role_id
             WHERE r.vch_code = 'TENANT' AND u.tny_is_active = 1)                               AS int_active_tenants,
           (SELECT IFNULL(SUM(dec_monthly_rent + dec_maintenance_charge), 0) FROM t_tenancy
             WHERE int_status_id IN (1, 2))                                                     AS dec_monthly_rent_roll,
           -- rent for the month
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
           -- applications
           (SELECT COUNT(*) FROM t_application WHERE int_status_id = 1)                         AS int_applications_pending,
           (SELECT COUNT(*) FROM t_application WHERE int_status_id = 2)                         AS int_applications_visit_scheduled,
           (SELECT COUNT(*) FROM t_application a WHERE a.int_status_id IN (1, 2) AND EXISTS
               (SELECT 1 FROM t_payment p WHERE p.int_application_id = a.int_application_id
                  AND p.int_payment_purpose_id = 2 AND p.int_status_id = 2))                    AS int_applications_ready_to_decide,
           (SELECT COUNT(*) FROM t_application a WHERE a.int_status_id IN (4, 5) AND EXISTS
               (SELECT 1 FROM t_payment p WHERE p.int_application_id = a.int_application_id
                  AND p.int_payment_purpose_id = 2 AND p.int_status_id = 2))                    AS int_refunds_due,
           -- damage requests
           (SELECT COUNT(*) FROM t_damage_request WHERE int_status_id IN (1, 2, 3, 5))          AS int_damage_open,
           (SELECT COUNT(*) FROM t_damage_request WHERE int_status_id IN (1, 2))                AS int_damage_awaiting_decision,
           -- messages
           (SELECT COUNT(*) FROM t_notification WHERE int_status_id = 1)                        AS int_notifications_queued,
           (SELECT COUNT(*) FROM t_notification WHERE int_status_id = 5)                        AS int_notifications_failed;
END$$

-- the most overdue bills first
DROP PROCEDURE IF EXISTS USP_DASHBOARD_OVERDUE_BILLS$$
CREATE PROCEDURE USP_DASHBOARD_OVERDUE_BILLS(IN p_limit INT)
BEGIN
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

-- open applications, newest first
DROP PROCEDURE IF EXISTS USP_DASHBOARD_RECENT_APPLICATIONS$$
CREATE PROCEDURE USP_DASHBOARD_RECENT_APPLICATIONS(IN p_limit INT)
BEGIN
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

-- tenants who gave notice or are about to leave
DROP PROCEDURE IF EXISTS USP_DASHBOARD_UPCOMING_MOVE_OUTS$$
CREATE PROCEDURE USP_DASHBOARD_UPCOMING_MOVE_OUTS(IN p_days INT, IN p_limit INT)
BEGIN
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

-- billed vs collected for the last N months (oldest first), for a chart
DROP PROCEDURE IF EXISTS USP_DASHBOARD_MONTHLY_TREND$$
CREATE PROCEDURE USP_DASHBOARD_MONTHLY_TREND(IN p_months INT)
BEGIN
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

-- ---------------------------------------------------------------------
-- USP_DASHBOARD_TENANT : the tenant's own overview. Returns exactly one row for the user
-- (tenancy columns are NULL when the tenant has no live tenancy).
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_DASHBOARD_TENANT$$
CREATE PROCEDURE USP_DASHBOARD_TENANT(IN p_user_id INT)
BEGIN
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

DELIMITER ;
