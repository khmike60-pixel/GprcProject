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
--     Каждый шаг — перевод в новый текущий статус (WhDoc__StatusStep):
--       отметка статуса T — S = T; снятие отметки X — S = родитель X;
--       S = текущий — изменение даты текущего статуса.
--   После шагов выполняются правила documentstatus_actions по разнице
--   отмеченных статусов до и после (WhDoc__ApplyStatusActions): создание
--   ордера по заявке, перевод связанных документов, запреты.
--   Любая ошибка (в шагах или правилах) — откат всего.
--   * Своей транзакции нет: вызывается в транзакции репозитория.
-- Используется: WhDocumentRepository.SetStatusesAsync
-- ---------------------------------------------------------------------
  DECLARE v_type_id INT;
  DECLARE v_cur_id  INT;
  DECLARE v_before_ids  TEXT;
  DECLARE v_step_before TEXT;
  DECLARE v_cleared     TEXT DEFAULT '';
  DECLARE v_step_clear  TEXT;
  DECLARE v_to_id   INT;
  DECLARE v_date    DATETIME;
  DECLARE v_n       INT;
  DECLARE v_i       INT DEFAULT 0;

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
  IF v_n > 0 THEN
    -- отметки до смены (для правил)
    SELECT GROUP_CONCAT(m.DocumentStatus_Id) INTO v_before_ids
      FROM cwatis.whdocument_status_marks m
     WHERE m.WhDocument_Id = p_id AND m.status_date IS NOT NULL;

    WHILE v_i < v_n DO
      SET v_to_id = NULL, v_date = NULL;
      SELECT j.status_id, j.status_date INTO v_to_id, v_date
        FROM JSON_TABLE(p_steps, '$[*]' COLUMNS (
               n           FOR ORDINALITY,
               status_id   INT      PATH '$.status_id',
               status_date DATETIME PATH '$.status_date')) j
       WHERE j.n = v_i + 1;

      SELECT IFNULL(GROUP_CONCAT(m.DocumentStatus_Id), '') INTO v_step_before
        FROM cwatis.whdocument_status_marks m
       WHERE m.WhDocument_Id = p_id AND m.status_date IS NOT NULL;

      CALL cwatis.WhDoc__StatusStep(p_id, v_to_id, v_date, p_user_id, p_user_by);

      -- отметки, снятые этим шагом
      SELECT GROUP_CONCAT(m.DocumentStatus_Id) INTO v_step_clear
        FROM cwatis.whdocument_status_marks m
       WHERE m.WhDocument_Id = p_id AND m.status_date IS NULL
         AND FIND_IN_SET(m.DocumentStatus_Id, v_step_before) > 0;
      IF v_step_clear IS NOT NULL THEN
        SET v_cleared = CONCAT_WS(',', NULLIF(v_cleared, ''), v_step_clear);
      END IF;
      SET v_i = v_i + 1;
    END WHILE;

    CALL cwatis.WhDoc__ApplyStatusActions(p_id, v_before_ids, v_cleared, p_user_id, p_user_by);
  END IF;
END
