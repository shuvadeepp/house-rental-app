-- =====================================================================
-- application.sql  -  Rental applications (t_application and its occupants/documents)
-- Target: MariaDB 10.4, schema rental_property_db.  Safe to re-run.
-- Needs migrations/003_t_application_locked_terms.sql first (and payment.sql for advance payments).
--
-- Flow:  public SUBMIT (status PENDING)  ->  advance paid (USP_PAYMENT_RECORD_ADVANCE)
--        -> optional VISIT_SCHEDULED -> owner APPROVES or REJECTS (or marks WITHDRAWN).
--
-- Rules
--   * Terms are LOCKED at submit: advance months, advance amount, rent, maintenance are copied
--     from the unit and never change afterwards. Approval copies them to the tenancy.
--   * Approval needs the advance to be paid, an AVAILABLE unit with no live tenancy, and an
--     applicant phone that is not an owner/admin account or a deactivated user.
--     It creates the tenant user if the phone is new, creates the tenancy, marks the unit
--     OCCUPIED and unlisted, and auto-REJECTS the other open applications of that unit
--     (their advances stay with the owner to refund by hand).
--   * Rejected / withdrawn applications keep their advance until the owner records the refund
--     (USP_APPLICATION_RECORD_REFUND), which flips the advance payment to REFUNDED.
--   * Derived advance status: NOT_PAID | PAID | REFUND_DUE | REFUNDED.
--   * Anti-abuse at submit: one open application per phone per unit, max 3 open applications
--     per phone, max 5 submissions per phone in 24 hours.
--
-- Ids used: application status PENDING 1 / VISIT_SCHEDULED 2 / APPROVED 3 / REJECTED 4 / WITHDRAWN 5,
-- unit status AVAILABLE 1 / OCCUPIED 2, role TENANT 3, payment purpose ADVANCE 2 / DEPOSIT_REFUND 3,
-- payment status SUCCESS 2 / REFUNDED 4, document type PHOTO 1.
--
-- Status codes: 0 success | 1 validation/duplicate | 2 not found
--               3 business rule violation | 9 unexpected error
-- =====================================================================
USE rental_property_db;

DELIMITER $$

-- =====================================================================
-- SUBMIT (public)
-- =====================================================================
DROP PROCEDURE IF EXISTS USP_APPLICATION_SUBMIT$$
CREATE PROCEDURE USP_APPLICATION_SUBMIT(
    IN  p_unit_id             INT,
    IN  p_applicant_name      VARCHAR(150),
    IN  p_phone               VARCHAR(20),
    IN  p_email               VARCHAR(150),
    IN  p_occupation          VARCHAR(150),
    IN  p_employer            VARCHAR(150),
    IN  p_family_members      INT,
    IN  p_has_pets            TINYINT,
    IN  p_preferred_move_in   DATE,
    IN  p_expected_stay_months INT,
    IN  p_applicant_message   TEXT,
    IN  p_occupants           LONGTEXT,
    IN  p_photo_path          VARCHAR(500),
    IN  p_photo_original_name VARCHAR(255),
    OUT p_status_code         INT,
    OUT p_message             VARCHAR(255),
    OUT p_new_id              INT,
    OUT p_application_no      VARCHAR(30),
    OUT p_advance_months      INT,
    OUT p_advance_amount      DECIMAL(10,2))
proc: BEGIN
    DECLARE v_errno      INT DEFAULT 0;
    DECLARE v_unit_name  VARCHAR(100) DEFAULT NULL;
    DECLARE v_unit_status INT DEFAULT NULL;
    DECLARE v_unit_active TINYINT DEFAULT NULL;
    DECLARE v_listed     TINYINT DEFAULT NULL;
    DECLARE v_rent       DECIMAL(10,2) DEFAULT NULL;
    DECLARE v_maint      DECIMAL(10,2) DEFAULT NULL;
    DECLARE v_months     INT DEFAULT NULL;
    DECLARE v_owner_id   INT DEFAULT NULL;
    DECLARE v_owner_phone VARCHAR(20) DEFAULT NULL;
    DECLARE v_n          INT DEFAULT 0;
    DECLARE v_i          INT DEFAULT 0;
    DECLARE v_occ_name   VARCHAR(500);
    DECLARE v_occ_rel    VARCHAR(500);
    DECLARE v_occ_age    VARCHAR(50);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    SET p_new_id = NULL; SET p_application_no = NULL; SET p_advance_months = NULL; SET p_advance_amount = NULL;

    SET p_applicant_name  = TRIM(IFNULL(p_applicant_name, ''));
    SET p_phone           = TRIM(IFNULL(p_phone, ''));
    SET p_email           = NULLIF(TRIM(p_email), '');
    SET p_occupation      = NULLIF(TRIM(p_occupation), '');
    SET p_employer        = NULLIF(TRIM(p_employer), '');
    SET p_applicant_message = NULLIF(TRIM(p_applicant_message), '');
    SET p_occupants       = NULLIF(TRIM(p_occupants), '');
    SET p_photo_path      = TRIM(IFNULL(p_photo_path, ''));
    SET p_family_members  = IFNULL(p_family_members, 1);
    SET p_has_pets        = IFNULL(p_has_pets, 0);

    -- ---- applicant details
    IF p_unit_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Unit is required'; LEAVE proc;
    END IF;
    IF p_applicant_name = '' OR CHAR_LENGTH(p_applicant_name) > 150 THEN
        SET p_status_code = 1; SET p_message = 'Name is required (max 150 characters)'; LEAVE proc;
    END IF;
    IF p_phone NOT REGEXP '^[0-9]{10,15}$' THEN
        SET p_status_code = 1; SET p_message = 'Phone must be 10 to 15 digits'; LEAVE proc;
    END IF;
    IF p_email IS NOT NULL AND (CHAR_LENGTH(p_email) > 150 OR p_email NOT REGEXP '^[^@ ]+@[^@ ]+[.][^@ ]+$') THEN
        SET p_status_code = 1; SET p_message = 'Email is not valid'; LEAVE proc;
    END IF;
    IF (p_occupation IS NOT NULL AND CHAR_LENGTH(p_occupation) > 150)
       OR (p_employer IS NOT NULL AND CHAR_LENGTH(p_employer) > 150) THEN
        SET p_status_code = 1; SET p_message = 'Occupation and employer can be at most 150 characters'; LEAVE proc;
    END IF;
    IF p_family_members < 1 OR p_family_members > 20 THEN
        SET p_status_code = 1; SET p_message = 'Family members must be between 1 and 20'; LEAVE proc;
    END IF;
    IF p_has_pets NOT IN (0, 1) THEN
        SET p_status_code = 1; SET p_message = 'Pets flag must be 0 or 1'; LEAVE proc;
    END IF;
    IF p_preferred_move_in IS NULL OR p_preferred_move_in < CURDATE()
       OR p_preferred_move_in > DATE_ADD(CURDATE(), INTERVAL 180 DAY) THEN
        SET p_status_code = 1; SET p_message = 'Preferred move-in date must be within the next 180 days'; LEAVE proc;
    END IF;
    IF p_expected_stay_months IS NOT NULL AND (p_expected_stay_months < 1 OR p_expected_stay_months > 120) THEN
        SET p_status_code = 1; SET p_message = 'Expected stay must be between 1 and 120 months'; LEAVE proc;
    END IF;
    IF p_applicant_message IS NOT NULL AND CHAR_LENGTH(p_applicant_message) > 2000 THEN
        SET p_status_code = 1; SET p_message = 'Message is too long (max 2000 characters)'; LEAVE proc;
    END IF;
    IF p_photo_path = '' OR CHAR_LENGTH(p_photo_path) > 500 THEN
        SET p_status_code = 1; SET p_message = 'A passport-size photo is required'; LEAVE proc;
    END IF;

    -- ---- occupants: a JSON list [{"name":..,"relation":..,"age":..}], at most 10
    IF p_occupants IS NOT NULL THEN
        IF JSON_VALID(p_occupants) = 0 OR LEFT(p_occupants, 1) <> '[' THEN
            SET p_status_code = 1; SET p_message = 'Occupants must be a JSON list'; LEAVE proc;
        END IF;
        SET v_n = JSON_LENGTH(p_occupants);
        IF v_n > 10 THEN
            SET p_status_code = 1; SET p_message = 'At most 10 occupants can be listed'; LEAVE proc;
        END IF;
        SET v_i = 0;
        WHILE v_i < v_n DO
            SET v_occ_name = JSON_UNQUOTE(JSON_EXTRACT(p_occupants, CONCAT('$[', v_i, '].name')));
            SET v_occ_rel  = JSON_UNQUOTE(JSON_EXTRACT(p_occupants, CONCAT('$[', v_i, '].relation')));
            SET v_occ_age  = JSON_UNQUOTE(JSON_EXTRACT(p_occupants, CONCAT('$[', v_i, '].age')));
            IF v_occ_name IS NULL OR v_occ_name = 'null' OR TRIM(v_occ_name) = '' OR CHAR_LENGTH(TRIM(v_occ_name)) > 150 THEN
                SET p_status_code = 1; SET p_message = CONCAT('Occupant ', v_i + 1, ': name is required (max 150 characters)'); LEAVE proc;
            END IF;
            IF v_occ_rel IS NOT NULL AND v_occ_rel <> 'null' AND CHAR_LENGTH(TRIM(v_occ_rel)) > 50 THEN
                SET p_status_code = 1; SET p_message = CONCAT('Occupant ', v_i + 1, ': relation is too long (max 50)'); LEAVE proc;
            END IF;
            IF v_occ_age IS NOT NULL AND v_occ_age <> 'null'
               AND (v_occ_age NOT REGEXP '^[0-9]{1,3}$' OR CAST(v_occ_age AS UNSIGNED) > 120) THEN
                SET p_status_code = 1; SET p_message = CONCAT('Occupant ', v_i + 1, ': age must be between 0 and 120'); LEAVE proc;
            END IF;
            SET v_i = v_i + 1;
        END WHILE;
    END IF;

    -- ---- the unit must be on the public listing right now
    SELECT vch_name, int_status_id, tny_is_active, tny_is_listed, dec_monthly_rent, dec_maintenance_charge, int_advance_months
      INTO v_unit_name, v_unit_status, v_unit_active, v_listed, v_rent, v_maint, v_months
      FROM m_unit WHERE int_unit_id = p_unit_id;
    IF v_unit_name IS NULL THEN
        SET p_status_code = 2; SET p_message = 'Unit not found'; LEAVE proc;
    END IF;
    IF v_unit_active = 0 OR v_listed = 0 OR v_unit_status <> 1
       OR EXISTS (SELECT 1 FROM t_tenancy WHERE int_live_unit_id = p_unit_id) THEN
        SET p_status_code = 3; SET p_message = 'This unit is not available for applications'; LEAVE proc;
    END IF;
    IF v_months IS NULL OR v_months < 1 OR v_rent IS NULL OR v_rent <= 0 THEN
        SET p_status_code = 3; SET p_message = 'This unit is not set up for rent yet'; LEAVE proc;
    END IF;

    -- ---- anti-abuse and role checks
    IF EXISTS (SELECT 1 FROM t_user u JOIN m_role r ON r.int_role_id = u.int_role_id
                WHERE u.vch_phone = p_phone AND r.vch_code IN ('OWNER', 'ADMIN')) THEN
        SET p_status_code = 1; SET p_message = 'This phone number cannot be used for an application'; LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM t_application WHERE int_unit_id = p_unit_id AND vch_phone = p_phone
                  AND int_status_id IN (1, 2)) THEN
        SET p_status_code = 1; SET p_message = 'You already have an open application for this unit'; LEAVE proc;
    END IF;
    IF (SELECT COUNT(*) FROM t_application WHERE vch_phone = p_phone AND int_status_id IN (1, 2)) >= 3 THEN
        SET p_status_code = 3; SET p_message = 'You already have 3 open applications. Wait for a decision first'; LEAVE proc;
    END IF;
    IF (SELECT COUNT(*) FROM t_application WHERE vch_phone = p_phone
           AND dtm_created_at > DATE_SUB(NOW(), INTERVAL 24 HOUR)) >= 5 THEN
        SET p_status_code = 3; SET p_message = 'Too many applications from this phone number today. Try again tomorrow'; LEAVE proc;
    END IF;

    -- the owner receives a notification
    SELECT u.int_user_id, u.vch_phone INTO v_owner_id, v_owner_phone
      FROM t_user u JOIN m_role r ON r.int_role_id = u.int_role_id
     WHERE r.vch_code = 'OWNER' AND u.tny_is_active = 1 AND u.tny_whatsapp_opt_in = 1
     ORDER BY u.int_user_id LIMIT 1;

    START TRANSACTION;
    INSERT INTO t_application (vch_application_no, int_unit_id, vch_applicant_name, vch_phone, vch_email,
                              vch_occupation, vch_employer, int_family_members, tny_has_pets,
                              dt_preferred_move_in, int_expected_stay_months, txt_message,
                              dec_advance_amount, int_advance_months, dec_monthly_rent, dec_maintenance_charge,
                              int_status_id)
    VALUES (CONCAT('TMP-', UUID_SHORT()), p_unit_id, p_applicant_name, p_phone, p_email,
            p_occupation, p_employer, p_family_members, p_has_pets,
            p_preferred_move_in, p_expected_stay_months, p_applicant_message,
            ROUND(v_rent * v_months, 2), v_months, v_rent, IFNULL(v_maint, 0),
            1);
    SET p_new_id = LAST_INSERT_ID();
    SET p_application_no = CONCAT('APP-', DATE_FORMAT(NOW(), '%y%m'), '-', LPAD(p_new_id, 4, '0'));
    UPDATE t_application SET vch_application_no = p_application_no WHERE int_application_id = p_new_id;
    SET p_advance_months = v_months;
    SET p_advance_amount = ROUND(v_rent * v_months, 2);

    IF p_occupants IS NOT NULL THEN
        SET v_i = 0;
        WHILE v_i < v_n DO
            SET v_occ_name = JSON_UNQUOTE(JSON_EXTRACT(p_occupants, CONCAT('$[', v_i, '].name')));
            SET v_occ_rel  = JSON_UNQUOTE(JSON_EXTRACT(p_occupants, CONCAT('$[', v_i, '].relation')));
            SET v_occ_age  = JSON_UNQUOTE(JSON_EXTRACT(p_occupants, CONCAT('$[', v_i, '].age')));
            INSERT INTO t_application_occupant (int_application_id, vch_name, vch_relation, int_age)
            VALUES (p_new_id, TRIM(v_occ_name),
                    IF(v_occ_rel IS NULL OR v_occ_rel = 'null' OR TRIM(v_occ_rel) = '', NULL, TRIM(v_occ_rel)),
                    IF(v_occ_age IS NULL OR v_occ_age = 'null', NULL, CAST(v_occ_age AS UNSIGNED)));
            SET v_i = v_i + 1;
        END WHILE;
    END IF;

    INSERT INTO t_application_document (int_application_id, int_document_type_id, vch_file_path, vch_original_name)
    VALUES (p_new_id, 1, p_photo_path, LEFT(p_photo_original_name, 255));

    INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id, int_notification_channel_id,
                                jsn_payload, vch_ref_type, int_ref_id, int_status_id)
    SELECT NULL, p_phone, t.int_notification_template_id, t.int_notification_channel_id,
           JSON_OBJECT('application_no', p_application_no, 'unit', v_unit_name), 'APPLICATION', p_new_id, 1
      FROM m_notification_template t WHERE t.vch_code = 'APPLICATION_RECEIVED' AND t.tny_is_active = 1;

    IF v_owner_id IS NOT NULL THEN
        INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id, int_notification_channel_id,
                                    jsn_payload, vch_ref_type, int_ref_id, int_status_id)
        SELECT v_owner_id, v_owner_phone, t.int_notification_template_id, t.int_notification_channel_id,
               JSON_OBJECT('application_no', p_application_no, 'name', p_applicant_name, 'unit', v_unit_name),
               'APPLICATION', p_new_id, 1
          FROM m_notification_template t WHERE t.vch_code = 'APPLICATION_NEW_OWNER' AND t.tny_is_active = 1;
    END IF;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (NULL, 'APPLICATION_SUBMIT', 'APPLICATION', p_new_id,
            JSON_OBJECT('applicationNo', p_application_no, 'unitId', p_unit_id, 'advanceMonths', v_months,
                        'advanceAmount', p_advance_amount));
    COMMIT;
    SET p_message = 'Application submitted';
END$$

-- =====================================================================
-- READ (owner / admin)
-- The list and the detail return the SAME columns.
-- =====================================================================
DROP PROCEDURE IF EXISTS USP_APPLICATION_GET_ALL$$
CREATE PROCEDURE USP_APPLICATION_GET_ALL(
    IN  p_page           INT,
    IN  p_size           INT,
    IN  p_search         VARCHAR(100),
    IN  p_status_id      INT,
    IN  p_unit_id        INT,
    IN  p_advance_status VARCHAR(20),
    IN  p_from_date      DATE,
    IN  p_to_date        DATE,
    OUT p_total_rows     INT)
BEGIN
    DECLARE v_offset INT;
    DECLARE v_like   VARCHAR(110);

    IF p_page IS NULL OR p_page < 1 THEN SET p_page = 1; END IF;
    IF p_size IS NULL OR p_size < 1 THEN SET p_size = 20; END IF;
    IF p_size > 100 THEN SET p_size = 100; END IF;
    SET v_offset = (p_page - 1) * p_size;
    SET v_like = IF(p_search IS NULL OR TRIM(p_search) = '', NULL, CONCAT('%', TRIM(p_search), '%'));
    SET p_advance_status = NULLIF(UPPER(TRIM(p_advance_status)), '');

    SELECT SQL_CALC_FOUND_ROWS x.*
      FROM (
        SELECT a.int_application_id, a.vch_application_no, a.int_unit_id,
               u.vch_code AS vch_unit_code, u.vch_name AS vch_unit_name,
               a.vch_applicant_name, a.vch_phone, a.vch_email, a.vch_occupation, a.vch_employer,
               a.int_family_members, a.tny_has_pets, a.dt_preferred_move_in, a.int_expected_stay_months,
               a.txt_message, a.int_advance_months, a.dec_advance_amount, a.dec_monthly_rent, a.dec_maintenance_charge,
               a.int_status_id, s.vch_code AS vch_status_code, s.vch_name AS vch_status_name,
               a.dtm_visit_at, a.txt_owner_note, a.txt_rejection_reason,
               a.int_user_id, a.int_reviewed_by, rv.vch_name AS vch_reviewed_by_name, a.dtm_reviewed_at,
               CASE WHEN IFNULL(pay.refunded_cnt, 0) > 0 THEN 'REFUNDED'
                    WHEN IFNULL(pay.paid_cnt, 0) > 0 AND a.int_status_id IN (4, 5) THEN 'REFUND_DUE'
                    WHEN IFNULL(pay.paid_cnt, 0) > 0 THEN 'PAID'
                    ELSE 'NOT_PAID' END AS vch_advance_status,
               (SELECT COUNT(*) FROM t_application_occupant o WHERE o.int_application_id = a.int_application_id) AS int_occupant_count,
               (SELECT d.int_application_document_id FROM t_application_document d
                 WHERE d.int_application_id = a.int_application_id AND d.int_document_type_id = 1
                 ORDER BY d.int_application_document_id LIMIT 1) AS int_photo_document_id,
               (SELECT t.int_tenancy_id FROM t_tenancy t WHERE t.int_application_id = a.int_application_id LIMIT 1) AS int_tenancy_id,
               a.dtm_created_at, a.dtm_updated_at
          FROM t_application a
          JOIN m_unit u ON u.int_unit_id = a.int_unit_id
          JOIN m_application_status s ON s.int_application_status_id = a.int_status_id
          LEFT JOIN t_user rv ON rv.int_user_id = a.int_reviewed_by
          LEFT JOIN (SELECT int_application_id,
                            SUM(int_status_id = 2) AS paid_cnt, SUM(int_status_id = 4) AS refunded_cnt
                       FROM t_payment
                      WHERE int_payment_purpose_id = 2 AND int_application_id IS NOT NULL
                      GROUP BY int_application_id) pay ON pay.int_application_id = a.int_application_id
      ) x
     WHERE (p_status_id IS NULL OR x.int_status_id = p_status_id)
       AND (p_unit_id   IS NULL OR x.int_unit_id   = p_unit_id)
       AND (p_advance_status IS NULL OR x.vch_advance_status = p_advance_status)
       AND (p_from_date IS NULL OR x.dtm_created_at >= p_from_date)
       AND (p_to_date   IS NULL OR x.dtm_created_at <  DATE_ADD(p_to_date, INTERVAL 1 DAY))
       AND (v_like IS NULL OR x.vch_applicant_name LIKE v_like OR x.vch_phone LIKE v_like
            OR x.vch_application_no LIKE v_like OR x.vch_unit_code LIKE v_like OR x.vch_unit_name LIKE v_like)
     ORDER BY x.int_application_id DESC
     LIMIT v_offset, p_size;

    SELECT FOUND_ROWS() INTO p_total_rows;
END$$

DROP PROCEDURE IF EXISTS USP_APPLICATION_GET_BY_ID$$
CREATE PROCEDURE USP_APPLICATION_GET_BY_ID(IN p_application_id INT)
BEGIN
    SELECT a.int_application_id, a.vch_application_no, a.int_unit_id,
           u.vch_code AS vch_unit_code, u.vch_name AS vch_unit_name,
           a.vch_applicant_name, a.vch_phone, a.vch_email, a.vch_occupation, a.vch_employer,
           a.int_family_members, a.tny_has_pets, a.dt_preferred_move_in, a.int_expected_stay_months,
           a.txt_message, a.int_advance_months, a.dec_advance_amount, a.dec_monthly_rent, a.dec_maintenance_charge,
           a.int_status_id, s.vch_code AS vch_status_code, s.vch_name AS vch_status_name,
           a.dtm_visit_at, a.txt_owner_note, a.txt_rejection_reason,
           a.int_user_id, a.int_reviewed_by, rv.vch_name AS vch_reviewed_by_name, a.dtm_reviewed_at,
           CASE WHEN IFNULL(pay.refunded_cnt, 0) > 0 THEN 'REFUNDED'
                WHEN IFNULL(pay.paid_cnt, 0) > 0 AND a.int_status_id IN (4, 5) THEN 'REFUND_DUE'
                WHEN IFNULL(pay.paid_cnt, 0) > 0 THEN 'PAID'
                ELSE 'NOT_PAID' END AS vch_advance_status,
           (SELECT COUNT(*) FROM t_application_occupant o WHERE o.int_application_id = a.int_application_id) AS int_occupant_count,
           (SELECT d.int_application_document_id FROM t_application_document d
             WHERE d.int_application_id = a.int_application_id AND d.int_document_type_id = 1
             ORDER BY d.int_application_document_id LIMIT 1) AS int_photo_document_id,
           (SELECT t.int_tenancy_id FROM t_tenancy t WHERE t.int_application_id = a.int_application_id LIMIT 1) AS int_tenancy_id,
           a.dtm_created_at, a.dtm_updated_at
      FROM t_application a
      JOIN m_unit u ON u.int_unit_id = a.int_unit_id
      JOIN m_application_status s ON s.int_application_status_id = a.int_status_id
      LEFT JOIN t_user rv ON rv.int_user_id = a.int_reviewed_by
      LEFT JOIN (SELECT int_application_id,
                        SUM(int_status_id = 2) AS paid_cnt, SUM(int_status_id = 4) AS refunded_cnt
                   FROM t_payment
                  WHERE int_payment_purpose_id = 2 AND int_application_id IS NOT NULL
                  GROUP BY int_application_id) pay ON pay.int_application_id = a.int_application_id
     WHERE a.int_application_id = p_application_id;
END$$

DROP PROCEDURE IF EXISTS USP_APPLICATION_OCCUPANTS_GET$$
CREATE PROCEDURE USP_APPLICATION_OCCUPANTS_GET(IN p_application_id INT)
BEGIN
    SELECT int_application_occupant_id, int_application_id, vch_name, vch_relation, int_age
      FROM t_application_occupant
     WHERE int_application_id = p_application_id
     ORDER BY int_application_occupant_id;
END$$

DROP PROCEDURE IF EXISTS USP_APPLICATION_DOCUMENTS_GET$$
CREATE PROCEDURE USP_APPLICATION_DOCUMENTS_GET(IN p_application_id INT)
BEGIN
    SELECT d.int_application_document_id, d.int_application_id, d.int_document_type_id,
           dt.vch_code AS vch_document_type_code, dt.vch_name AS vch_document_type_name,
           d.vch_file_path, d.vch_original_name, d.tny_is_verified, d.dtm_created_at
      FROM t_application_document d
      JOIN m_document_type dt ON dt.int_document_type_id = d.int_document_type_id
     WHERE d.int_application_id = p_application_id
     ORDER BY d.int_application_document_id;
END$$

DROP PROCEDURE IF EXISTS USP_APPLICATION_DOCUMENT_GET_BY_ID$$
CREATE PROCEDURE USP_APPLICATION_DOCUMENT_GET_BY_ID(IN p_document_id INT)
BEGIN
    SELECT d.int_application_document_id, d.int_application_id, d.int_document_type_id,
           dt.vch_code AS vch_document_type_code, dt.vch_name AS vch_document_type_name,
           d.vch_file_path, d.vch_original_name, d.tny_is_verified, d.dtm_created_at
      FROM t_application_document d
      JOIN m_document_type dt ON dt.int_document_type_id = d.int_document_type_id
     WHERE d.int_application_document_id = p_document_id;
END$$

-- Counters for the owner dashboard cards
DROP PROCEDURE IF EXISTS USP_APPLICATION_SUMMARY$$
CREATE PROCEDURE USP_APPLICATION_SUMMARY()
BEGIN
    SELECT COUNT(*) AS int_total,
           IFNULL(SUM(a.int_status_id = 1), 0) AS int_pending,
           IFNULL(SUM(a.int_status_id = 2), 0) AS int_visit_scheduled,
           IFNULL(SUM(a.int_status_id = 3), 0) AS int_approved,
           IFNULL(SUM(a.int_status_id = 4), 0) AS int_rejected,
           IFNULL(SUM(a.int_status_id = 5), 0) AS int_withdrawn,
           IFNULL(SUM(a.int_status_id IN (1, 2) AND IFNULL(p.paid_cnt, 0) > 0), 0) AS int_open_advance_paid,
           IFNULL(SUM(a.int_status_id IN (1, 2) AND IFNULL(p.paid_cnt, 0) = 0), 0) AS int_open_advance_unpaid,
           IFNULL(SUM(a.int_status_id IN (4, 5) AND IFNULL(p.paid_cnt, 0) > 0 AND IFNULL(p.refunded_cnt, 0) = 0), 0) AS int_refunds_due
      FROM t_application a
      LEFT JOIN (SELECT int_application_id, SUM(int_status_id = 2) AS paid_cnt, SUM(int_status_id = 4) AS refunded_cnt
                   FROM t_payment
                  WHERE int_payment_purpose_id = 2 AND int_application_id IS NOT NULL
                  GROUP BY int_application_id) p ON p.int_application_id = a.int_application_id;
END$$

-- =====================================================================
-- PUBLIC STATUS CHECK: the applicant proves who they are with application no + phone.
-- Returns nothing when they do not match (so a wrong guess reveals nothing).
-- =====================================================================
DROP PROCEDURE IF EXISTS USP_APPLICATION_PUBLIC_STATUS$$
CREATE PROCEDURE USP_APPLICATION_PUBLIC_STATUS(IN p_application_no VARCHAR(30), IN p_phone VARCHAR(20))
BEGIN
    SELECT a.int_application_id, a.vch_application_no, a.vch_applicant_name,
           a.int_unit_id, u.vch_code AS vch_unit_code, u.vch_name AS vch_unit_name,
           a.int_status_id, s.vch_code AS vch_status_code, s.vch_name AS vch_status_name,
           a.int_advance_months, a.dec_advance_amount,
           CASE WHEN IFNULL(pay.refunded_cnt, 0) > 0 THEN 'REFUNDED'
                WHEN IFNULL(pay.paid_cnt, 0) > 0 AND a.int_status_id IN (4, 5) THEN 'REFUND_DUE'
                WHEN IFNULL(pay.paid_cnt, 0) > 0 THEN 'PAID'
                ELSE 'NOT_PAID' END AS vch_advance_status,
           a.dtm_visit_at, a.txt_rejection_reason, a.dtm_created_at
      FROM t_application a
      JOIN m_unit u ON u.int_unit_id = a.int_unit_id
      JOIN m_application_status s ON s.int_application_status_id = a.int_status_id
      LEFT JOIN (SELECT int_application_id,
                        SUM(int_status_id = 2) AS paid_cnt, SUM(int_status_id = 4) AS refunded_cnt
                   FROM t_payment
                  WHERE int_payment_purpose_id = 2 AND int_application_id IS NOT NULL
                  GROUP BY int_application_id) pay ON pay.int_application_id = a.int_application_id
     WHERE a.vch_application_no = TRIM(p_application_no) AND a.vch_phone = TRIM(p_phone);
END$$

-- =====================================================================
-- OWNER DECISIONS
-- =====================================================================

-- ---------------------------------------------------------------------
-- USP_APPLICATION_SCHEDULE_VISIT
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_APPLICATION_SCHEDULE_VISIT$$
CREATE PROCEDURE USP_APPLICATION_SCHEDULE_VISIT(
    IN  p_application_id INT,
    IN  p_visit_at       DATETIME,
    IN  p_owner_note     TEXT,
    IN  p_actor_id       INT,
    OUT p_status_code    INT,
    OUT p_message        VARCHAR(255))
proc: BEGIN
    DECLARE v_errno  INT DEFAULT 0;
    DECLARE v_status INT DEFAULT NULL;
    DECLARE v_no     VARCHAR(30) DEFAULT NULL;
    DECLARE v_phone  VARCHAR(20) DEFAULT NULL;
    DECLARE v_unit_name VARCHAR(100) DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    SET p_owner_note = NULLIF(TRIM(p_owner_note), '');

    IF p_application_id IS NULL OR p_visit_at IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Application and visit date-time are required'; LEAVE proc;
    END IF;
    IF p_visit_at < NOW() OR p_visit_at > DATE_ADD(NOW(), INTERVAL 60 DAY) THEN
        SET p_status_code = 1; SET p_message = 'The visit must be in the future, within the next 60 days'; LEAVE proc;
    END IF;
    IF p_owner_note IS NOT NULL AND CHAR_LENGTH(p_owner_note) > 2000 THEN
        SET p_status_code = 1; SET p_message = 'Note is too long (max 2000 characters)'; LEAVE proc;
    END IF;

    START TRANSACTION;
    SELECT a.int_status_id, a.vch_application_no, a.vch_phone, u.vch_name
      INTO v_status, v_no, v_phone, v_unit_name
      FROM t_application a JOIN m_unit u ON u.int_unit_id = a.int_unit_id
     WHERE a.int_application_id = p_application_id FOR UPDATE;
    IF v_status IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Application not found'; LEAVE proc;
    END IF;
    IF v_status NOT IN (1, 2) THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'Only an open application can get a visit'; LEAVE proc;
    END IF;

    UPDATE t_application
       SET int_status_id = 2, dtm_visit_at = p_visit_at,
           txt_owner_note = IFNULL(p_owner_note, txt_owner_note),
           int_reviewed_by = p_actor_id
     WHERE int_application_id = p_application_id;

    INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id, int_notification_channel_id,
                                jsn_payload, vch_ref_type, int_ref_id, int_status_id)
    SELECT NULL, v_phone, t.int_notification_template_id, t.int_notification_channel_id,
           JSON_OBJECT('unit', v_unit_name, 'when', DATE_FORMAT(p_visit_at, '%d %b %Y, %l:%i %p')),
           'APPLICATION', p_application_id, 1
      FROM m_notification_template t WHERE t.vch_code = 'VISIT_SCHEDULED' AND t.tny_is_active = 1;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'APPLICATION_VISIT', 'APPLICATION', p_application_id,
            JSON_OBJECT('applicationNo', v_no, 'visitAt', DATE_FORMAT(p_visit_at, '%Y-%m-%d %H:%i')));
    COMMIT;
    SET p_message = 'Visit scheduled';
END$$

-- ---------------------------------------------------------------------
-- USP_APPLICATION_APPROVE
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_APPLICATION_APPROVE$$
CREATE PROCEDURE USP_APPLICATION_APPROVE(
    IN  p_application_id INT,
    IN  p_start_date     DATE,
    IN  p_owner_note     TEXT,
    IN  p_actor_id       INT,
    OUT p_status_code    INT,
    OUT p_message        VARCHAR(255),
    OUT p_tenancy_id     INT,
    OUT p_user_id        INT,
    OUT p_rejected_others INT)
proc: BEGIN
    DECLARE v_errno       INT DEFAULT 0;
    DECLARE v_status      INT DEFAULT NULL;
    DECLARE v_unit_id     INT DEFAULT NULL;
    DECLARE v_no          VARCHAR(30) DEFAULT NULL;
    DECLARE v_name        VARCHAR(150) DEFAULT NULL;
    DECLARE v_phone       VARCHAR(20) DEFAULT NULL;
    DECLARE v_email       VARCHAR(150) DEFAULT NULL;
    DECLARE v_adv_amount  DECIMAL(10,2) DEFAULT NULL;
    DECLARE v_adv_months  INT DEFAULT NULL;
    DECLARE v_rent        DECIMAL(10,2) DEFAULT NULL;
    DECLARE v_maint       DECIMAL(10,2) DEFAULT NULL;
    DECLARE v_pref        DATE DEFAULT NULL;
    DECLARE v_pay_id      INT DEFAULT NULL;
    DECLARE v_paid_at     DATETIME DEFAULT NULL;
    DECLARE v_unit_status INT DEFAULT NULL;
    DECLARE v_unit_active TINYINT DEFAULT NULL;
    DECLARE v_user_id     INT DEFAULT NULL;
    DECLARE v_user_role   VARCHAR(30) DEFAULT NULL;
    DECLARE v_user_active TINYINT DEFAULT NULL;
    DECLARE v_start       DATE DEFAULT NULL;
    DECLARE v_billing     INT DEFAULT 1;
    DECLARE v_due         INT DEFAULT 5;
    DECLARE v_tenancy     INT DEFAULT NULL;
    DECLARE v_rejected    INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR 1062
    BEGIN
        ROLLBACK;
        SET p_status_code = 3; SET p_message = 'The unit already has a live tenancy, or this phone number is already in use';
    END;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    SET p_tenancy_id = NULL; SET p_user_id = NULL; SET p_rejected_others = 0;
    SET p_owner_note = NULLIF(TRIM(p_owner_note), '');

    IF p_application_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Application id is required'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The approving user is required'; LEAVE proc;
    END IF;
    IF p_owner_note IS NOT NULL AND CHAR_LENGTH(p_owner_note) > 2000 THEN
        SET p_status_code = 1; SET p_message = 'Note is too long (max 2000 characters)'; LEAVE proc;
    END IF;
    IF p_start_date IS NOT NULL AND (p_start_date < DATE_SUB(CURDATE(), INTERVAL 31 DAY)
                                     OR p_start_date > DATE_ADD(CURDATE(), INTERVAL 365 DAY)) THEN
        SET p_status_code = 1; SET p_message = 'Start date must be within 31 days back and 1 year ahead'; LEAVE proc;
    END IF;

    START TRANSACTION;
    -- Lock order: UNIT first, then the application. Every approval does the same, so two approvals for
    -- the same unit queue up one behind the other instead of deadlocking (the winner also rejects the
    -- other applications of the unit, which needs their row locks).
    SELECT int_unit_id INTO v_unit_id FROM t_application WHERE int_application_id = p_application_id;
    IF v_unit_id IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Application not found'; LEAVE proc;
    END IF;
    SELECT int_status_id, tny_is_active INTO v_unit_status, v_unit_active
      FROM m_unit WHERE int_unit_id = v_unit_id FOR UPDATE;

    SELECT int_status_id, vch_application_no, vch_applicant_name, vch_phone, vch_email,
           dec_advance_amount, int_advance_months, dec_monthly_rent, dec_maintenance_charge, dt_preferred_move_in
      INTO v_status, v_no, v_name, v_phone, v_email,
           v_adv_amount, v_adv_months, v_rent, v_maint, v_pref
      FROM t_application WHERE int_application_id = p_application_id FOR UPDATE;
    IF v_status IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Application not found'; LEAVE proc;
    END IF;
    IF v_status NOT IN (1, 2) THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'Only an open application can be approved'; LEAVE proc;
    END IF;

    SELECT int_payment_id, dtm_paid_at INTO v_pay_id, v_paid_at
      FROM t_payment
     WHERE int_application_id = p_application_id AND int_payment_purpose_id = 2 AND int_status_id = 2
     ORDER BY int_payment_id LIMIT 1;
    IF v_pay_id IS NULL THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'The advance has not been received yet'; LEAVE proc;
    END IF;

    IF v_unit_active = 0 OR v_unit_status <> 1
       OR EXISTS (SELECT 1 FROM t_tenancy WHERE int_unit_id = v_unit_id AND int_status_id IN (1, 2)) THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'The unit is no longer available (it must be Available with no live tenancy)'; LEAVE proc;
    END IF;

    -- the tenant login: reuse a tenant with this phone, refuse staff or deactivated users, else create
    SELECT u.int_user_id, r.vch_code, u.tny_is_active INTO v_user_id, v_user_role, v_user_active
      FROM t_user u JOIN m_role r ON r.int_role_id = u.int_role_id WHERE u.vch_phone = v_phone;
    IF v_user_id IS NOT NULL THEN
        IF v_user_role <> 'TENANT' THEN
            ROLLBACK; SET p_status_code = 3; SET p_message = 'This phone number belongs to an owner/admin account'; LEAVE proc;
        END IF;
        IF v_user_active = 0 THEN
            ROLLBACK; SET p_status_code = 3; SET p_message = 'This tenant account is deactivated. Restore it first'; LEAVE proc;
        END IF;
    ELSE
        INSERT INTO t_user (vch_name, vch_phone, vch_email, int_role_id) VALUES (v_name, v_phone, v_email, 3);
        SET v_user_id = LAST_INSERT_ID();
    END IF;

    SELECT CAST(txt_value AS UNSIGNED) INTO v_billing FROM m_setting
     WHERE vch_key = 'BILLING_DAY' AND txt_value REGEXP '^[0-9]{1,2}$';
    SELECT CAST(txt_value AS UNSIGNED) INTO v_due FROM m_setting
     WHERE vch_key = 'DUE_DAY' AND txt_value REGEXP '^[0-9]{1,2}$';
    SET v_start = COALESCE(p_start_date, v_pref, CURDATE());

    -- terms come from the APPLICATION (locked at submit), not from the unit's current values
    INSERT INTO t_tenancy (int_unit_id, int_user_id, int_application_id, dt_start_date, dt_end_date,
                           dec_monthly_rent, dec_maintenance_charge, dec_security_deposit,
                           dec_advance_amount, int_advance_months, dt_advance_paid_on,
                           int_billing_day, int_due_day, vch_late_fee_type, dec_late_fee_value, int_status_id)
    VALUES (v_unit_id, v_user_id, p_application_id, v_start,
            DATE_SUB(DATE_ADD(v_start, INTERVAL 11 MONTH), INTERVAL 1 DAY),
            v_rent, v_maint, 0,
            v_adv_amount, v_adv_months, DATE(v_paid_at),
            v_billing, v_due, 'NONE', 0, 1);
    SET v_tenancy = LAST_INSERT_ID();

    UPDATE t_payment SET int_tenancy_id = v_tenancy WHERE int_payment_id = v_pay_id;
    UPDATE m_unit SET int_status_id = 2, tny_is_listed = 0, dt_listed_from = NULL WHERE int_unit_id = v_unit_id;
    UPDATE t_application
       SET int_status_id = 3, int_user_id = v_user_id, int_reviewed_by = p_actor_id, dtm_reviewed_at = NOW(),
           txt_owner_note = IFNULL(p_owner_note, txt_owner_note), txt_rejection_reason = NULL
     WHERE int_application_id = p_application_id;

    -- every other open application for this unit is rejected (their advances wait for a manual refund)
    INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id, int_notification_channel_id,
                                jsn_payload, vch_ref_type, int_ref_id, int_status_id)
    SELECT NULL, a2.vch_phone, t.int_notification_template_id, t.int_notification_channel_id,
           JSON_OBJECT('application_no', a2.vch_application_no), 'APPLICATION', a2.int_application_id, 1
      FROM t_application a2
      JOIN m_notification_template t ON t.vch_code = 'APPLICATION_REJECTED' AND t.tny_is_active = 1
     WHERE a2.int_unit_id = v_unit_id AND a2.int_application_id <> p_application_id AND a2.int_status_id IN (1, 2);
    UPDATE t_application
       SET int_status_id = 4, txt_rejection_reason = 'This unit was let to another applicant',
           int_reviewed_by = p_actor_id, dtm_reviewed_at = NOW()
     WHERE int_unit_id = v_unit_id AND int_application_id <> p_application_id AND int_status_id IN (1, 2);
    SET v_rejected = ROW_COUNT();

    INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id, int_notification_channel_id,
                                jsn_payload, vch_ref_type, int_ref_id, int_status_id)
    SELECT v_user_id, v_phone, t.int_notification_template_id, t.int_notification_channel_id,
           JSON_OBJECT('application_no', v_no, 'link', NULL), 'APPLICATION', p_application_id, 1
      FROM m_notification_template t WHERE t.vch_code = 'APPLICATION_APPROVED' AND t.tny_is_active = 1;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'APPLICATION_APPROVE', 'APPLICATION', p_application_id,
            JSON_OBJECT('applicationNo', v_no, 'tenancyId', v_tenancy, 'tenantUserId', v_user_id,
                        'unitId', v_unit_id, 'rejectedOthers', v_rejected));
    COMMIT;

    SET p_tenancy_id = v_tenancy; SET p_user_id = v_user_id; SET p_rejected_others = v_rejected;
    SET p_message = IF(v_rejected = 0, 'Application approved and tenancy created',
                       CONCAT('Application approved and tenancy created. ', v_rejected, ' other application(s) for this unit were rejected'));
END$$

-- ---------------------------------------------------------------------
-- USP_APPLICATION_REJECT
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_APPLICATION_REJECT$$
CREATE PROCEDURE USP_APPLICATION_REJECT(
    IN  p_application_id INT,
    IN  p_reason         TEXT,
    IN  p_actor_id       INT,
    OUT p_status_code    INT,
    OUT p_message        VARCHAR(255))
proc: BEGIN
    DECLARE v_errno  INT DEFAULT 0;
    DECLARE v_status INT DEFAULT NULL;
    DECLARE v_no     VARCHAR(30) DEFAULT NULL;
    DECLARE v_phone  VARCHAR(20) DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    SET p_reason = TRIM(IFNULL(p_reason, ''));

    IF p_application_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Application id is required'; LEAVE proc;
    END IF;
    IF p_reason = '' OR CHAR_LENGTH(p_reason) > 1000 THEN
        SET p_status_code = 1; SET p_message = 'A reason is required (max 1000 characters)'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The rejecting user is required'; LEAVE proc;
    END IF;

    START TRANSACTION;
    SELECT int_status_id, vch_application_no, vch_phone INTO v_status, v_no, v_phone
      FROM t_application WHERE int_application_id = p_application_id FOR UPDATE;
    IF v_status IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Application not found'; LEAVE proc;
    END IF;
    IF v_status NOT IN (1, 2) THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'Only an open application can be rejected'; LEAVE proc;
    END IF;

    UPDATE t_application
       SET int_status_id = 4, txt_rejection_reason = p_reason,
           int_reviewed_by = p_actor_id, dtm_reviewed_at = NOW()
     WHERE int_application_id = p_application_id;

    INSERT INTO t_notification (int_user_id, vch_phone, int_notification_template_id, int_notification_channel_id,
                                jsn_payload, vch_ref_type, int_ref_id, int_status_id)
    SELECT NULL, v_phone, t.int_notification_template_id, t.int_notification_channel_id,
           JSON_OBJECT('application_no', v_no), 'APPLICATION', p_application_id, 1
      FROM m_notification_template t WHERE t.vch_code = 'APPLICATION_REJECTED' AND t.tny_is_active = 1;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'APPLICATION_REJECT', 'APPLICATION', p_application_id,
            JSON_OBJECT('applicationNo', v_no, 'reason', p_reason));
    COMMIT;
    SET p_message = 'Application rejected. Refund the advance by hand and record it';
END$$

-- ---------------------------------------------------------------------
-- USP_APPLICATION_WITHDRAW : the applicant changed their mind (owner records it)
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_APPLICATION_WITHDRAW$$
CREATE PROCEDURE USP_APPLICATION_WITHDRAW(
    IN  p_application_id INT,
    IN  p_note           TEXT,
    IN  p_actor_id       INT,
    OUT p_status_code    INT,
    OUT p_message        VARCHAR(255))
proc: BEGIN
    DECLARE v_errno  INT DEFAULT 0;
    DECLARE v_status INT DEFAULT NULL;
    DECLARE v_no     VARCHAR(30) DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    SET p_note = NULLIF(TRIM(p_note), '');

    IF p_application_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Application id is required'; LEAVE proc;
    END IF;
    IF p_note IS NOT NULL AND CHAR_LENGTH(p_note) > 1000 THEN
        SET p_status_code = 1; SET p_message = 'Note is too long (max 1000 characters)'; LEAVE proc;
    END IF;
    IF p_actor_id IS NULL OR NOT EXISTS (SELECT 1 FROM t_user WHERE int_user_id = p_actor_id) THEN
        SET p_status_code = 1; SET p_message = 'The acting user is required'; LEAVE proc;
    END IF;

    START TRANSACTION;
    SELECT int_status_id, vch_application_no INTO v_status, v_no
      FROM t_application WHERE int_application_id = p_application_id FOR UPDATE;
    IF v_status IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Application not found'; LEAVE proc;
    END IF;
    IF v_status NOT IN (1, 2) THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'Only an open application can be withdrawn'; LEAVE proc;
    END IF;

    UPDATE t_application
       SET int_status_id = 5, txt_rejection_reason = p_note,
           int_reviewed_by = p_actor_id, dtm_reviewed_at = NOW()
     WHERE int_application_id = p_application_id;
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'APPLICATION_WITHDRAW', 'APPLICATION', p_application_id,
            JSON_OBJECT('applicationNo', v_no, 'note', p_note));
    COMMIT;
    SET p_message = 'Application marked as withdrawn. Refund the advance by hand and record it';
END$$

-- ---------------------------------------------------------------------
-- USP_APPLICATION_RECORD_REFUND : the owner refunded the advance by hand
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS USP_APPLICATION_RECORD_REFUND$$
CREATE PROCEDURE USP_APPLICATION_RECORD_REFUND(
    IN  p_application_id INT,
    IN  p_method_id      INT,
    IN  p_reference_no   VARCHAR(100),
    IN  p_actor_id       INT,
    OUT p_status_code    INT,
    OUT p_message        VARCHAR(255),
    OUT p_new_id         INT)
proc: BEGIN
    DECLARE v_errno   INT DEFAULT 0;
    DECLARE v_status  INT DEFAULT NULL;
    DECLARE v_no      VARCHAR(30) DEFAULT NULL;
    DECLARE v_pay_id  INT DEFAULT NULL;
    DECLARE v_amount  DECIMAL(10,2) DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_new_id = NULL;
    SET p_reference_no = NULLIF(TRIM(p_reference_no), '');

    IF p_application_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Application id is required'; LEAVE proc;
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
    SELECT int_status_id, vch_application_no INTO v_status, v_no
      FROM t_application WHERE int_application_id = p_application_id FOR UPDATE;
    IF v_status IS NULL THEN
        ROLLBACK; SET p_status_code = 2; SET p_message = 'Application not found'; LEAVE proc;
    END IF;
    IF v_status NOT IN (4, 5) THEN
        ROLLBACK; SET p_status_code = 3; SET p_message = 'Only a rejected or withdrawn application can be refunded'; LEAVE proc;
    END IF;

    SELECT int_payment_id, dec_amount INTO v_pay_id, v_amount
      FROM t_payment
     WHERE int_application_id = p_application_id AND int_payment_purpose_id = 2 AND int_status_id = 2
     ORDER BY int_payment_id LIMIT 1 FOR UPDATE;
    IF v_pay_id IS NULL THEN
        ROLLBACK;
        SET p_status_code = 3;
        SET p_message = IF(EXISTS (SELECT 1 FROM t_payment WHERE int_application_id = p_application_id
                                    AND int_payment_purpose_id = 2 AND int_status_id = 4),
                           'The advance has already been refunded', 'No advance was received for this application');
        LEAVE proc;
    END IF;

    UPDATE t_payment SET int_status_id = 4 WHERE int_payment_id = v_pay_id;
    INSERT INTO t_payment (int_application_id, int_payment_purpose_id, int_payment_method_id, dec_amount, dtm_paid_at,
                           vch_reference_no, int_status_id, int_recorded_by)
    VALUES (p_application_id, 3, p_method_id, v_amount, NOW(), p_reference_no, 2, p_actor_id);
    SET p_new_id = LAST_INSERT_ID();

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'ADVANCE_REFUNDED', 'APPLICATION', p_application_id,
            JSON_OBJECT('applicationNo', v_no, 'amount', v_amount, 'methodId', p_method_id, 'refundPaymentId', p_new_id));
    COMMIT;
    SET p_message = 'Refund recorded';
END$$

DELIMITER ;
