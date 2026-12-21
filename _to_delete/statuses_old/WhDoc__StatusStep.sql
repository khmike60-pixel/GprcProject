CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc__StatusStep`(
  IN p_id      INT,
  IN p_to_id   INT,
  IN p_date    DATETIME,
  IN p_user_id INT,
  IN p_user_by VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Служебная: один шаг смены статуса складского документа — перевод
-- в новый текущий статус S = p_to_id.
--   * S = текущий — изменение даты текущего статуса.
--   * Шаг разрешён, если есть переход из текущего статуса в S.
--   * Установлены ровно статусы пути по дереву (Parent_Status_Id) от корня
--     до S: пустые отметки пути заполняются датой шага (create_at = NOW(),
--     автор — p_user_*), отметки вне пути очищаются, заполненные раньше
--     отметки пути не меняются.
--   * Дата: не позже текущего момента и не раньше даты последней
--     заполненной отметки пути (для изменения даты — не раньше даты
--     родителя). Если S уже отмечен (снятие отметки), дата не используется.
--   * Аудит отметки: create_* — кто и когда перевёл в статус,
--     update_* — кто и когда последний раз менял дату статуса.
--   * Своей транзакции нет. Правила (documentstatus_actions) не выполняет.
-- Используется: WhDoc_SetStatuses, WhDoc__MoveToCode
-- ---------------------------------------------------------------------
  DECLARE v_type_id   INT;
  DECLARE v_cur_id    INT;
  DECLARE v_to_name   VARCHAR(100);
  DECLARE v_cur_name  VARCHAR(100);
  DECLARE v_prev_date DATETIME;
  DECLARE v_to_marked TINYINT;
  DECLARE v_path      TEXT;
  DECLARE v_msg       VARCHAR(255);

  SELECT d.DocumentType_Id, d.DocumentStatus_Id INTO v_type_id, v_cur_id
    FROM cwatis.wh_documents d
   WHERE d.WhDocument_Id = p_id
     FOR UPDATE;

  IF v_type_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;

  SELECT s.DocumentStatus_Name INTO v_to_name
    FROM cwatis.documentstatuses s
   WHERE s.DocumentStatus_Id = p_to_id
     AND s.DocumentType_id = v_type_id;

  IF v_to_name IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус не относится к типу документа';
  END IF;

  IF p_to_id = v_cur_id THEN
    -- изменение даты текущего статуса
    IF p_date IS NULL THEN
      SET v_msg = CONCAT('Не указана дата статуса «', v_to_name, '»');
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
    IF p_date > NOW() THEN
      SET v_msg = CONCAT('Дата статуса «', v_to_name, '» позже текущего момента');
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;

    SELECT m.status_date INTO v_prev_date
      FROM cwatis.documentstatuses s
      JOIN cwatis.whdocument_status_marks m
        ON m.WhDocument_Id = p_id AND m.DocumentStatus_Id = s.Parent_Status_Id
     WHERE s.DocumentStatus_Id = v_cur_id;

    IF p_date < v_prev_date THEN
      SET v_msg = CONCAT('Дата статуса «', v_to_name, '» раньше даты предыдущего статуса (',
                         DATE_FORMAT(v_prev_date, '%d.%m.%Y %H:%i'), ')');
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;

    UPDATE cwatis.whdocument_status_marks m
       SET m.status_date   = p_date,
           m.update_at     = NOW(),
           m.update_by     = LEFT(p_user_by, 10),
           m.update_userid = NULLIF(p_user_id, 0)
     WHERE m.WhDocument_Id = p_id
       AND m.DocumentStatus_Id = v_cur_id
       AND NOT (m.status_date <=> p_date);
  ELSE
    IF NOT EXISTS (SELECT 1 FROM cwatis.documentstatus_transitions t
                    WHERE t.FromStatus_Id = v_cur_id AND t.ToStatus_Id = p_to_id) THEN
      SELECT s.DocumentStatus_Name INTO v_cur_name
        FROM cwatis.documentstatuses s
       WHERE s.DocumentStatus_Id = v_cur_id;
      SET v_msg = CONCAT('Переход из статуса «', IFNULL(v_cur_name, '—'),
                         '» в «', v_to_name, '» не разрешён');
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;

    -- путь по дереву от S до корня
    WITH RECURSIVE path AS (
      SELECT s.DocumentStatus_Id AS id, s.Parent_Status_Id AS parent_id
        FROM cwatis.documentstatuses s
       WHERE s.DocumentStatus_Id = p_to_id
      UNION ALL
      SELECT p.DocumentStatus_Id, p.Parent_Status_Id
        FROM path JOIN cwatis.documentstatuses p ON p.DocumentStatus_Id = path.parent_id
    )
    SELECT GROUP_CONCAT(id) INTO v_path FROM path;

    SET v_to_marked = EXISTS (SELECT 1 FROM cwatis.whdocument_status_marks m
                               WHERE m.WhDocument_Id = p_id
                                 AND m.DocumentStatus_Id = p_to_id
                                 AND m.status_date IS NOT NULL);

    IF NOT v_to_marked THEN
      IF p_date IS NULL THEN
        SET v_msg = CONCAT('Не указана дата статуса «', v_to_name, '»');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
      END IF;
      IF p_date > NOW() THEN
        SET v_msg = CONCAT('Дата статуса «', v_to_name, '» позже текущего момента');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
      END IF;

      SELECT MAX(m.status_date) INTO v_prev_date
        FROM cwatis.whdocument_status_marks m
       WHERE m.WhDocument_Id = p_id
         AND FIND_IN_SET(m.DocumentStatus_Id, v_path) > 0;

      IF p_date < v_prev_date THEN
        SET v_msg = CONCAT('Дата статуса «', v_to_name, '» раньше даты предыдущего статуса (',
                           DATE_FORMAT(v_prev_date, '%d.%m.%Y %H:%i'), ')');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
      END IF;

      -- пустые отметки пути заполняются, заполненные не меняются
      -- (status_date присваивается последним: условие смотрит старое значение)
      INSERT INTO cwatis.whdocument_status_marks
             (WhDocument_Id, DocumentStatus_Id, create_at, create_by, create_userid,
              update_at, update_by, update_userid, status_date)
      SELECT * FROM (
        SELECT p_id AS doc_id, s.DocumentStatus_Id AS st_id, NOW() AS create_at,
               LEFT(p_user_by, 10) AS create_by, NULLIF(p_user_id, 0) AS create_userid,
               NULL AS update_at, NULL AS update_by, NULL AS update_userid,
               p_date AS status_date
          FROM cwatis.documentstatuses s
         WHERE FIND_IN_SET(s.DocumentStatus_Id, v_path) > 0) AS n
      ON DUPLICATE KEY UPDATE
             create_at     = IF(whdocument_status_marks.status_date IS NULL, n.create_at,     whdocument_status_marks.create_at),
             create_by     = IF(whdocument_status_marks.status_date IS NULL, n.create_by,     whdocument_status_marks.create_by),
             create_userid = IF(whdocument_status_marks.status_date IS NULL, n.create_userid, whdocument_status_marks.create_userid),
             update_at     = IF(whdocument_status_marks.status_date IS NULL, NULL,            whdocument_status_marks.update_at),
             update_by     = IF(whdocument_status_marks.status_date IS NULL, NULL,            whdocument_status_marks.update_by),
             update_userid = IF(whdocument_status_marks.status_date IS NULL, NULL,            whdocument_status_marks.update_userid),
             status_date   = IF(whdocument_status_marks.status_date IS NULL, n.status_date,   whdocument_status_marks.status_date);
    END IF;

    -- отметки вне пути очищаются
    UPDATE cwatis.whdocument_status_marks m
       SET m.status_date = NULL, m.create_at = NULL, m.create_by = NULL, m.create_userid = NULL,
           m.update_at = NULL, m.update_by = NULL, m.update_userid = NULL
     WHERE m.WhDocument_Id = p_id
       AND m.status_date IS NOT NULL
       AND FIND_IN_SET(m.DocumentStatus_Id, v_path) = 0;
  END IF;

  UPDATE cwatis.wh_documents d
     SET d.DocumentStatus_Id = p_to_id,
         d.update_at     = NOW(),
         d.update_by     = p_user_by,
         d.update_userid = NULLIF(p_user_id, 0)
   WHERE d.WhDocument_Id = p_id;
END
