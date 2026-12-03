-- =====================================================================
-- unit_photo.sql  -  Photos of units (t_unit_photo)
-- Target: MariaDB 10.4, schema rental_property_db.  Safe to re-run.
-- Needs migrations/002_t_unit_photo_active.sql to have been run first.
--
-- The database stores only the RELATIVE file path chosen by the server; the file
-- itself lives under app.upload.dir. Removing a photo is a soft delete: the row is
-- hidden (tny_is_active = 0) and the file stays on disk.
-- Rules: max 15 active photos per unit; exactly one cover per unit (the first photo
-- is the cover; deleting the cover promotes the next photo).
--
-- Status codes: 0 success | 1 validation/duplicate | 2 not found
--               3 business rule violation | 9 unexpected error
-- =====================================================================
USE rental_property_db;

DELIMITER $$

DROP PROCEDURE IF EXISTS USP_UNIT_PHOTO_GET_BY_UNIT$$
CREATE PROCEDURE USP_UNIT_PHOTO_GET_BY_UNIT(IN p_unit_id INT)
BEGIN
    SELECT int_unit_photo_id, int_unit_id, vch_file_path, vch_caption, int_sort_order,
           tny_is_cover, dtm_created_at
      FROM t_unit_photo
     WHERE int_unit_id = p_unit_id AND tny_is_active = 1
     ORDER BY tny_is_cover DESC, int_sort_order, int_unit_photo_id;
END$$

-- One active photo plus whether its unit is publicly visible (decides who may download it).
DROP PROCEDURE IF EXISTS USP_UNIT_PHOTO_GET_BY_ID$$
CREATE PROCEDURE USP_UNIT_PHOTO_GET_BY_ID(IN p_photo_id INT)
BEGIN
    SELECT p.int_unit_photo_id, p.int_unit_id, p.vch_file_path, p.vch_caption, p.int_sort_order,
           p.tny_is_cover, p.dtm_created_at,
           IF(u.tny_is_active = 1 AND u.tny_is_listed = 1 AND u.int_status_id = 1, 1, 0) AS tny_is_public
      FROM t_unit_photo p
      JOIN m_unit u ON u.int_unit_id = p.int_unit_id
     WHERE p.int_unit_photo_id = p_photo_id AND p.tny_is_active = 1;
END$$

DROP PROCEDURE IF EXISTS USP_UNIT_PHOTO_INSERT$$
CREATE PROCEDURE USP_UNIT_PHOTO_INSERT(
    IN  p_unit_id     INT,
    IN  p_file_path   VARCHAR(500),
    IN  p_caption     VARCHAR(150),
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255),
    OUT p_new_id      INT)
proc: BEGIN
    DECLARE v_errno  INT DEFAULT 0;
    DECLARE v_active TINYINT DEFAULT NULL;
    DECLARE v_count  INT DEFAULT 0;
    DECLARE v_sort   INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK'; SET p_new_id = NULL;

    SET p_file_path = TRIM(IFNULL(p_file_path, ''));
    SET p_caption   = NULLIF(TRIM(p_caption), '');

    IF p_unit_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Unit id is required'; LEAVE proc;
    END IF;
    IF p_file_path = '' OR CHAR_LENGTH(p_file_path) > 500 THEN
        SET p_status_code = 1; SET p_message = 'File path is required (max 500 characters)'; LEAVE proc;
    END IF;
    IF p_caption IS NOT NULL AND CHAR_LENGTH(p_caption) > 150 THEN
        SET p_status_code = 1; SET p_message = 'Caption is too long (max 150)'; LEAVE proc;
    END IF;

    SELECT tny_is_active INTO v_active FROM m_unit WHERE int_unit_id = p_unit_id;
    IF v_active IS NULL THEN
        SET p_status_code = 2; SET p_message = 'Unit not found'; LEAVE proc;
    END IF;
    IF v_active = 0 THEN
        SET p_status_code = 3; SET p_message = 'Photos cannot be added to a deleted unit'; LEAVE proc;
    END IF;

    SELECT COUNT(*), IFNULL(MAX(int_sort_order), 0) INTO v_count, v_sort
      FROM t_unit_photo WHERE int_unit_id = p_unit_id AND tny_is_active = 1;
    IF v_count >= 15 THEN
        SET p_status_code = 3; SET p_message = 'A unit can have at most 15 photos'; LEAVE proc;
    END IF;

    START TRANSACTION;
    INSERT INTO t_unit_photo (int_unit_id, vch_file_path, vch_caption, int_sort_order, tny_is_cover)
    VALUES (p_unit_id, p_file_path, p_caption, v_sort + 1, IF(v_count = 0, 1, 0));
    SET p_new_id = LAST_INSERT_ID();

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'UNIT_PHOTO_ADD', 'UNIT', p_unit_id, JSON_OBJECT('photoId', p_new_id));
    COMMIT;
    SET p_message = 'Photo added';
END$$

DROP PROCEDURE IF EXISTS USP_UNIT_PHOTO_UPDATE$$
CREATE PROCEDURE USP_UNIT_PHOTO_UPDATE(
    IN  p_photo_id    INT,
    IN  p_caption     VARCHAR(150),
    IN  p_sort_order  INT,
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
    DECLARE v_errno INT DEFAULT 0;
    DECLARE v_unit  INT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';
    SET p_caption = NULLIF(TRIM(p_caption), '');

    IF p_photo_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Photo id is required'; LEAVE proc;
    END IF;
    IF p_caption IS NOT NULL AND CHAR_LENGTH(p_caption) > 150 THEN
        SET p_status_code = 1; SET p_message = 'Caption is too long (max 150)'; LEAVE proc;
    END IF;
    IF p_sort_order IS NOT NULL AND (p_sort_order < 0 OR p_sort_order > 1000) THEN
        SET p_status_code = 1; SET p_message = 'Sort order must be between 0 and 1000'; LEAVE proc;
    END IF;

    SELECT int_unit_id INTO v_unit FROM t_unit_photo WHERE int_unit_photo_id = p_photo_id AND tny_is_active = 1;
    IF v_unit IS NULL THEN
        SET p_status_code = 2; SET p_message = 'Photo not found'; LEAVE proc;
    END IF;

    START TRANSACTION;
    UPDATE t_unit_photo
       SET vch_caption = p_caption,
           int_sort_order = IFNULL(p_sort_order, int_sort_order)
     WHERE int_unit_photo_id = p_photo_id;
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'UNIT_PHOTO_UPDATE', 'UNIT', v_unit, JSON_OBJECT('photoId', p_photo_id));
    COMMIT;
    SET p_message = 'Photo updated';
END$$

DROP PROCEDURE IF EXISTS USP_UNIT_PHOTO_SET_COVER$$
CREATE PROCEDURE USP_UNIT_PHOTO_SET_COVER(
    IN  p_photo_id    INT,
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
    DECLARE v_errno INT DEFAULT 0;
    DECLARE v_unit  INT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';

    IF p_photo_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Photo id is required'; LEAVE proc;
    END IF;
    SELECT int_unit_id INTO v_unit FROM t_unit_photo WHERE int_unit_photo_id = p_photo_id AND tny_is_active = 1;
    IF v_unit IS NULL THEN
        SET p_status_code = 2; SET p_message = 'Photo not found'; LEAVE proc;
    END IF;

    START TRANSACTION;
    UPDATE t_unit_photo SET tny_is_cover = 0 WHERE int_unit_id = v_unit;
    UPDATE t_unit_photo SET tny_is_cover = 1 WHERE int_unit_photo_id = p_photo_id;
    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'UNIT_PHOTO_COVER', 'UNIT', v_unit, JSON_OBJECT('photoId', p_photo_id));
    COMMIT;
    SET p_message = 'Cover photo set';
END$$

-- Soft delete. If the cover is removed, the next photo becomes the cover.
DROP PROCEDURE IF EXISTS USP_UNIT_PHOTO_DELETE$$
CREATE PROCEDURE USP_UNIT_PHOTO_DELETE(
    IN  p_photo_id    INT,
    IN  p_actor_id    INT,
    OUT p_status_code INT,
    OUT p_message     VARCHAR(255))
proc: BEGIN
    DECLARE v_errno    INT DEFAULT 0;
    DECLARE v_unit     INT DEFAULT NULL;
    DECLARE v_was_cover TINYINT DEFAULT 0;
    DECLARE v_next     INT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
        ROLLBACK;
        SET p_status_code = 9;
        SET p_message = CONCAT('Unexpected database error (', v_errno, ')');
    END;

    SET p_status_code = 0; SET p_message = 'OK';

    IF p_photo_id IS NULL THEN
        SET p_status_code = 1; SET p_message = 'Photo id is required'; LEAVE proc;
    END IF;
    SELECT int_unit_id, tny_is_cover INTO v_unit, v_was_cover
      FROM t_unit_photo WHERE int_unit_photo_id = p_photo_id AND tny_is_active = 1;
    IF v_unit IS NULL THEN
        SET p_status_code = 2; SET p_message = 'Photo not found'; LEAVE proc;
    END IF;

    START TRANSACTION;
    UPDATE t_unit_photo SET tny_is_active = 0, tny_is_cover = 0 WHERE int_unit_photo_id = p_photo_id;

    IF v_was_cover = 1 THEN
        SELECT int_unit_photo_id INTO v_next
          FROM t_unit_photo
         WHERE int_unit_id = v_unit AND tny_is_active = 1
         ORDER BY int_sort_order, int_unit_photo_id LIMIT 1;
        IF v_next IS NOT NULL THEN
            UPDATE t_unit_photo SET tny_is_cover = 1 WHERE int_unit_photo_id = v_next;
        END IF;
    END IF;

    INSERT INTO t_activity_log (int_user_id, vch_action, vch_ref_type, int_ref_id, jsn_after)
    VALUES (p_actor_id, 'UNIT_PHOTO_DELETE', 'UNIT', v_unit, JSON_OBJECT('photoId', p_photo_id));
    COMMIT;
    SET p_message = 'Photo removed';
END$$

DELIMITER ;
