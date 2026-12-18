CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc__ApplyStatusActions`(
  IN p_id            INT,
  IN p_before_ids    TEXT,
  IN p_cleared_ids   TEXT,
  IN p_user_id       INT,
  IN p_user_by       VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Служебная: выполняет правила documentstatus_actions для документа p_id.
--   p_before_ids    — Id статусов, отмеченных до смены (через запятую);
--   p_cleared_ids   — Id статусов, отметки которых снимались в этой смене
--   (хотя бы на одном шаге). Снятая и поставленная заново отметка —
--   это и снятие, и установка.
--   SET   — статус отмечен сейчас, и до смены не был отмечен (или отмечен заново);
--   UNSET — был отмечен до смены, и сейчас не отмечен (или отмечен заново).
--   Сначала выполняются UNSET, затем SET; внутри — по Action_Order, Action_Id.
--   Дата для связанных документов — дата сработавшего статуса (SET)
--   или текущего статуса документа (UNSET).
--   Действия правил новых правил не порождают.
--   Своей транзакции нет.
-- Используется: WhDoc_SetStatuses
-- ---------------------------------------------------------------------
  DECLARE v_type_id     INT;
  DECLARE v_cur_id      INT;
  DECLARE v_request_id  INT;
  DECLARE v_actions     TEXT;
  DECLARE v_action_id   INT;
  DECLARE v_status_id   INT;
  DECLARE v_event       VARCHAR(10);
  DECLARE v_action      VARCHAR(30);
  DECLARE v_target_type INT;
  DECLARE v_target_code VARCHAR(30);
  DECLARE v_prefix      VARCHAR(20);
  DECLARE v_message     VARCHAR(100);
  DECLARE v_date        DATETIME;
  DECLARE v_linked_id   INT;
  DECLARE v_new_id      INT;
  DECLARE v_pos         INT DEFAULT 1;

  SELECT d.DocumentType_Id, d.DocumentStatus_Id, d.Request_Id
    INTO v_type_id, v_cur_id, v_request_id
    FROM cwatis.wh_documents d
   WHERE d.WhDocument_Id = p_id;

  SET p_before_ids    = IFNULL(p_before_ids, '');
  SET p_cleared_ids   = IFNULL(p_cleared_ids, '');

  SELECT GROUP_CONCAT(a.Action_Id ORDER BY a.Event = 'SET', a.Action_Order, a.Action_Id) INTO v_actions
    FROM cwatis.documentstatus_actions a
    JOIN cwatis.documentstatuses s
      ON s.DocumentType_id = a.DocumentType_Id AND s.DocumentStatus_Code = a.Status_Code
    LEFT JOIN cwatis.whdocument_status_marks m
      ON m.WhDocument_Id = p_id AND m.DocumentStatus_Id = s.DocumentStatus_Id AND m.status_date IS NOT NULL
   WHERE a.DocumentType_Id = v_type_id
     AND (   (a.Event = 'SET'
              AND m.DocumentStatus_Id IS NOT NULL
              AND (FIND_IN_SET(s.DocumentStatus_Id, p_before_ids) = 0
                   OR FIND_IN_SET(s.DocumentStatus_Id, p_cleared_ids) > 0))
          OR (a.Event = 'UNSET'
              AND FIND_IN_SET(s.DocumentStatus_Id, p_before_ids) > 0
              AND (m.DocumentStatus_Id IS NULL
                   OR FIND_IN_SET(s.DocumentStatus_Id, p_cleared_ids) > 0)));

  WHILE v_actions IS NOT NULL AND v_pos <= 1 + LENGTH(v_actions) - LENGTH(REPLACE(v_actions, ',', '')) DO
    SET v_action_id = CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(v_actions, ',', v_pos), ',', -1) AS UNSIGNED);
    SET v_pos = v_pos + 1;

    SELECT a.Event, a.Action, a.Target_Type_Id, a.Target_Status_Code, a.Number_Prefix, a.Message, s.DocumentStatus_Id
      INTO v_event, v_action, v_target_type, v_target_code, v_prefix, v_message, v_status_id
      FROM cwatis.documentstatus_actions a
      JOIN cwatis.documentstatuses s
        ON s.DocumentType_id = a.DocumentType_Id AND s.DocumentStatus_Code = a.Status_Code
     WHERE a.Action_Id = v_action_id;

    -- дата: сработавший статус (SET) или текущий статус (UNSET)
    SET v_date = NULL;
    SELECT m.status_date INTO v_date
      FROM cwatis.whdocument_status_marks m
     WHERE m.WhDocument_Id = p_id
       AND m.DocumentStatus_Id = IF(v_event = 'SET', v_status_id, v_cur_id);
    SET v_date = IFNULL(v_date, NOW());

    CASE v_action
      WHEN 'DENY' THEN
        SET v_message = IFNULL(v_message, 'Изменение статуса запрещено');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_message;

      WHEN 'CREATE_LINKED' THEN
        CALL cwatis.WhDoc__CreateLinked(p_id, v_target_type, IFNULL(v_target_code, 'DRAFT'), v_prefix,
                                        v_date, p_user_id, p_user_by, v_new_id);

      WHEN 'SET_LINKED_STATUS' THEN
        -- все активные (не CANCELLED) связанные документы типа Target_Type_Id
        SET v_linked_id = 0;
        linked: LOOP
          SET v_new_id = NULL;
          SELECT MIN(d.WhDocument_Id) INTO v_new_id
            FROM cwatis.wh_documents d
            JOIN cwatis.documentstatuses s ON s.DocumentStatus_Id = d.DocumentStatus_Id
           WHERE d.Request_Id = p_id
             AND d.DocumentType_Id = v_target_type
             AND d.WhDocument_Id > v_linked_id
             AND IFNULL(s.DocumentStatus_Code, '') <> 'CANCELLED';
          IF v_new_id IS NULL THEN LEAVE linked; END IF;
          SET v_linked_id = v_new_id;
          CALL cwatis.WhDoc__MoveToCode(v_linked_id, v_target_code, v_date, p_user_id, p_user_by);
        END LOOP linked;

      WHEN 'SET_BASIS_STATUS' THEN
        IF v_request_id IS NOT NULL THEN
          CALL cwatis.WhDoc__MoveToCode(v_request_id, v_target_code, v_date, p_user_id, p_user_by);
        END IF;
    END CASE;
  END WHILE;
END
