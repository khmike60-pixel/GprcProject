-- 33. Аудит изменения отметок статусов (update_at/by/userid) и изменение даты текущего статуса.
--     Требует скрипты 31, 31a, 32. Триггеры не затрагиваются.
--     Таблицы: whdocument_status_marks, contract_status_marks — колонки update_*.
--     Процедуры: WhDoc_GetStatusMarks (возвращает update_*),
--                WhDoc_SetStatuses (шаг «изменить дату текущего статуса», аудит update_*).

-- =====================================================================
-- Таблицы
-- =====================================================================
ALTER TABLE cwatis.whdocument_status_marks
  MODIFY COLUMN create_at datetime NULL COMMENT 'Когда документ переведён в статус (запись отметки)',
  MODIFY COLUMN create_by varchar(10) DEFAULT NULL COMMENT 'Кто перевёл в статус: аббревиатура',
  MODIFY COLUMN create_userid int DEFAULT NULL COMMENT 'Кто перевёл в статус (refers.m_user)',
  ADD COLUMN update_at datetime NULL COMMENT 'Когда последний раз изменена дата статуса' AFTER create_userid,
  ADD COLUMN update_by varchar(10) DEFAULT NULL COMMENT 'Кто изменил дату статуса: аббревиатура' AFTER update_at,
  ADD COLUMN update_userid int DEFAULT NULL COMMENT 'Кто изменил дату статуса (refers.m_user)' AFTER update_by,
  ADD KEY ix_wsm_upd_user (update_userid),
  ADD CONSTRAINT fk_wsm_upd_user FOREIGN KEY (update_userid) REFERENCES refers.m_user (UserId) ON DELETE SET NULL;

ALTER TABLE cwatis.contract_status_marks
  MODIFY COLUMN create_at datetime NULL COMMENT 'Когда договор переведён в статус (запись отметки)',
  MODIFY COLUMN create_by varchar(10) DEFAULT NULL COMMENT 'Кто перевёл в статус: аббревиатура',
  MODIFY COLUMN create_userid int DEFAULT NULL COMMENT 'Кто перевёл в статус (refers.m_user)',
  ADD COLUMN update_at datetime NULL COMMENT 'Когда последний раз изменена дата статуса' AFTER create_userid,
  ADD COLUMN update_by varchar(10) DEFAULT NULL COMMENT 'Кто изменил дату статуса: аббревиатура' AFTER update_at,
  ADD COLUMN update_userid int DEFAULT NULL COMMENT 'Кто изменил дату статуса (refers.m_user)' AFTER update_by,
  ADD KEY ix_csm_upd_user (update_userid),
  ADD CONSTRAINT fk_csm_upd_user FOREIGN KEY (update_userid) REFERENCES refers.m_user (UserId) ON DELETE SET NULL;

-- =====================================================================
-- WhDoc_GetStatusMarks
-- =====================================================================
DROP PROCEDURE IF EXISTS cwatis.WhDoc_GetStatusMarks;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc_GetStatusMarks`(
  IN p_id INT)
begin
-- ---------------------------------------------------------------------
-- Статусы складского документа для формы статусов. Два результата:
--   1. Все статусы типа документа в порядке сортировки с отметками:
--      status_date IS NULL — статус не установлен (строки отметки может
--      не быть: статус добавлен к типу позже документа).
--      IsCurrent = 1 — текущий статус документа.
--      create_* — кто и когда перевёл в статус, update_* — последняя
--      правка даты статуса.
--   2. Переходы между статусами типа (FromStatus_Id, ToStatus_Id).
-- Используется: WhDocumentRepository.GetStatusMarksAsync
-- ---------------------------------------------------------------------
  DECLARE v_type_id INT;

  SELECT d.DocumentType_Id INTO v_type_id
    FROM cwatis.wh_documents d
   WHERE d.WhDocument_Id = p_id;

  IF v_type_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;

  SELECT s.DocumentStatus_Id, s.Parent_Status_Id, s.DocumentStatus_Code,
         s.DocumentStatus_Name, s.DocumentStatus_Short, s.DocumentStatus_Order,
         m.status_date, m.create_at, m.create_by, m.create_userid,
         m.update_at, m.update_by, m.update_userid,
         (s.DocumentStatus_Id = d.DocumentStatus_Id) AS IsCurrent
    FROM cwatis.wh_documents d
    JOIN cwatis.documentstatuses s ON s.DocumentType_id = d.DocumentType_Id
    LEFT JOIN cwatis.whdocument_status_marks m
           ON m.WhDocument_Id = d.WhDocument_Id AND m.DocumentStatus_Id = s.DocumentStatus_Id
   WHERE d.WhDocument_Id = p_id
   ORDER BY s.DocumentStatus_Order;

  SELECT t.FromStatus_Id, t.ToStatus_Id
    FROM cwatis.documentstatus_transitions t
    JOIN cwatis.documentstatuses f ON f.DocumentStatus_Id = t.FromStatus_Id
   WHERE f.DocumentType_id = v_type_id;
END$$
DELIMITER ;

-- =====================================================================
-- WhDoc_SetStatuses
-- =====================================================================
DROP PROCEDURE IF EXISTS cwatis.WhDoc_SetStatuses;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc_SetStatuses`(
  IN p_id                 INT,
  IN p_expected_status_id INT,
  IN p_steps              JSON,
  IN p_user_id            INT,
  IN p_user_by            VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Смена статусов складского документа последовательностью шагов.
--   p_expected_status_id — текущий статус, с которым открывалась форма.
--     Если документ уже в другом статусе — ошибка, ничего не пишется.
--   p_steps — [{"status_id": 201, "status_date": "2026-12-17 15:00:00"}, ...]
--     Каждый шаг — перевод в новый текущий статус S:
--       отметка статуса T — S = T; снятие отметки X — S = родитель X.
--     Шаг с S, равным текущему статусу, — изменение даты текущего
--     статуса (дату можно менять, пока у статуса нет следующего).
--   * Шаг разрешён, если есть переход из текущего статуса в S.
--   * Установлены ровно статусы пути по дереву (Parent_Status_Id)
--     от корня до S: пустые отметки пути заполняются датой шага
--     (create_at = NOW(), автор — p_user_*), отметки вне пути очищаются,
--     отметки на пути, заполненные раньше, не меняются.
--   * Дата шага: не позже текущего момента и не раньше даты последней
--     заполненной отметки пути (для изменения даты — не раньше даты
--     родителя). Если S уже отмечен (снятие отметки), дата не используется.
--   * Аудит отметки: create_* — кто и когда перевёл в статус,
--     update_* — кто и когда последний раз менял дату статуса.
--   * Своей транзакции нет: вызывается в транзакции репозитория.
-- Используется: WhDocumentRepository.SetStatusesAsync
-- ---------------------------------------------------------------------
  DECLARE v_type_id   INT;
  DECLARE v_cur_id    INT;
  DECLARE v_to_id     INT;
  DECLARE v_to_name   VARCHAR(100);
  DECLARE v_cur_name  VARCHAR(100);
  DECLARE v_date      DATETIME;
  DECLARE v_prev_date DATETIME;
  DECLARE v_to_marked TINYINT;
  DECLARE v_path      TEXT;
  DECLARE v_msg       VARCHAR(255);
  DECLARE v_n         INT;
  DECLARE v_i         INT DEFAULT 0;

  SELECT d.DocumentType_Id, d.DocumentStatus_Id INTO v_type_id, v_cur_id
    FROM cwatis.wh_documents d
   WHERE d.WhDocument_Id = p_id
     FOR UPDATE;

  IF v_type_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;

  IF NOT (v_cur_id <=> p_expected_status_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус документа изменён другим пользователем. Обновите данные';
  END IF;

  IF p_steps IS NULL OR JSON_TYPE(p_steps) <> 'ARRAY' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список шагов смены статуса';
  END IF;

  SET v_n = JSON_LENGTH(p_steps);

  steps: WHILE v_i < v_n DO
    SELECT j.status_id, j.status_date INTO v_to_id, v_date
      FROM JSON_TABLE(p_steps, '$[*]' COLUMNS (
             n           FOR ORDINALITY,
             status_id   INT      PATH '$.status_id',
             status_date DATETIME PATH '$.status_date')) j
     WHERE j.n = v_i + 1;
    SET v_to_name = NULL;

    SELECT s.DocumentStatus_Name INTO v_to_name
      FROM cwatis.documentstatuses s
     WHERE s.DocumentStatus_Id = v_to_id
       AND s.DocumentType_id = v_type_id;

    IF v_to_name IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус не относится к типу документа';
    END IF;

    IF v_to_id = v_cur_id THEN
      -- изменение даты текущего статуса
      IF v_date IS NULL THEN
        SET v_msg = CONCAT('Не указана дата статуса «', v_to_name, '»');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
      END IF;
      IF v_date > NOW() THEN
        SET v_msg = CONCAT('Дата статуса «', v_to_name, '» позже текущего момента');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
      END IF;

      SET v_prev_date = NULL;
      SELECT m.status_date INTO v_prev_date
        FROM cwatis.documentstatuses s
        JOIN cwatis.whdocument_status_marks m
          ON m.WhDocument_Id = p_id AND m.DocumentStatus_Id = s.Parent_Status_Id
       WHERE s.DocumentStatus_Id = v_cur_id;

      IF v_date < v_prev_date THEN
        SET v_msg = CONCAT('Дата статуса «', v_to_name, '» раньше даты предыдущего статуса (',
                           DATE_FORMAT(v_prev_date, '%d.%m.%Y %H:%i'), ')');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
      END IF;

      UPDATE cwatis.whdocument_status_marks m
         SET m.status_date   = v_date,
             m.update_at     = NOW(),
             m.update_by     = LEFT(p_user_by, 10),
             m.update_userid = NULLIF(p_user_id, 0)
       WHERE m.WhDocument_Id = p_id
         AND m.DocumentStatus_Id = v_cur_id
         AND NOT (m.status_date <=> v_date);

      SET v_i = v_i + 1;
      ITERATE steps;
    END IF;

    IF NOT EXISTS (SELECT 1 FROM cwatis.documentstatus_transitions t
                    WHERE t.FromStatus_Id = v_cur_id AND t.ToStatus_Id = v_to_id) THEN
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
       WHERE s.DocumentStatus_Id = v_to_id
      UNION ALL
      SELECT p.DocumentStatus_Id, p.Parent_Status_Id
        FROM path JOIN cwatis.documentstatuses p ON p.DocumentStatus_Id = path.parent_id
    )
    SELECT GROUP_CONCAT(id) INTO v_path FROM path;

    SET v_to_marked = EXISTS (SELECT 1 FROM cwatis.whdocument_status_marks m
                               WHERE m.WhDocument_Id = p_id
                                 AND m.DocumentStatus_Id = v_to_id
                                 AND m.status_date IS NOT NULL);

    IF NOT v_to_marked THEN
      IF v_date IS NULL THEN
        SET v_msg = CONCAT('Не указана дата статуса «', v_to_name, '»');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
      END IF;
      IF v_date > NOW() THEN
        SET v_msg = CONCAT('Дата статуса «', v_to_name, '» позже текущего момента');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
      END IF;

      SELECT MAX(m.status_date) INTO v_prev_date
        FROM cwatis.whdocument_status_marks m
       WHERE m.WhDocument_Id = p_id
         AND FIND_IN_SET(m.DocumentStatus_Id, v_path) > 0;

      IF v_date < v_prev_date THEN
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
               v_date AS status_date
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

    SET v_cur_id = v_to_id;
    SET v_i = v_i + 1;
  END WHILE steps;

  IF v_n > 0 THEN
    UPDATE cwatis.wh_documents d
       SET d.DocumentStatus_Id = v_cur_id,
           d.update_at     = NOW(),
           d.update_by     = p_user_by,
           d.update_userid = NULLIF(p_user_id, 0)
     WHERE d.WhDocument_Id = p_id;
  END IF;
END$$
DELIMITER ;
