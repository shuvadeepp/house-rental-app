-- =====================================================================
-- payment.sql  -  Payments (t_payment). Module 3 only needs the ADVANCE payment of an
-- application; the bill payments, Razorpay order/webhook procedures are added in Module 5.
-- Target: MariaDB 10.4, schema rental_property_db.  Safe to re-run.
--
-- Rules
--   * The amount of an advance payment is NEVER passed in: it is always the amount locked on
--     the application, so a wrong amount cannot be recorded.
--   * Only one SUCCESS advance per application.
--   * Idempotent for gateways: the same vch_gateway_payment_id for the same application
--     returns success with the existing payment id (a repeated webhook does nothing).
--   * Ids: purpose ADVANCE = 2, payment status SUCCESS = 2.
--
-- Status codes: 0 success | 1 validation/duplicate | 2 not found
--               3 business rule violation | 9 unexpected error
-- =====================================================================
USE rental_property_db;

DELIMITER $$

DROP PROCEDURE IF EXISTS USP_PAYMENT_GET_BY_APPLICATION$$
CREATE PROCEDURE USP_PAYMENT_GET_BY_APPLICATION(IN p_application_id INT)
BEGIN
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

-- ---------------------------------------------------------------------
-- USP_PAYMENT_RECORD_ADVANCE
-- Used by (a) the owner recording cash/UPI/bank transfer, (b) the mock gateway,
-- (c) the Razorpay webhook in Module 5.
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_PAYMENT_RECORD_ADVANCE$$
CREATE PROCEDURE USP_PAYMENT_RECORD_ADVANCE(
    IN  p_application_id     INT,
    IN  p_method_id          INT,
    IN  p_gateway            VARCHAR(30),
    IN  p_gateway_payment_id VARCHAR(100),
    IN  p_reference_no       VARCHAR(100),
    IN  p_gateway_signature  VARCHAR(255),
    IN  p_raw_payload        LONGTEXT,
    IN  p_actor_id           INT,
    OUT p_status_code        INT,
    OUT p_message            VARCHAR(255),
    OUT p_new_id             INT)
proc: BEGIN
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

    -- repeated delivery of the same gateway payment: succeed without doing anything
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

DELIMITER ;
