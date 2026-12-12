CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc_SetStatus`(
  IN p_id        INT,
  IN p_status_id INT,
  IN p_user_id   INT,
  IN p_user_by   VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Перевод складского документа в другой статус одной транзакцией.
--   * Статус должен принадлежать типу документа.
--   * Разрешены только переходы из documentstatus_transitions.
--   * Документ уже в этом статусе — ничего не делает.
--   * Дата статуса записывается в whdocument_status_marks: на каждый
--     статус хранится одна строка с последней датой.
--   * Действия по статусам (проводка в реестр остатков, бронь и т.д.)
--     будут добавлены позже.
-- Используется: WhDocumentRepository.SetStatusAsync
-- ---------------------------------------------------------------------
  DECLARE v_type_id    INT;
  DECLARE v_from_id    INT;
  DECLARE v_from_name  VARCHAR(100);
  DECLARE v_to_name    VARCHAR(100);
  DECLARE v_msg        VARCHAR(255);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  START TRANSACTION;

  SELECT d.DocumentType_Id, d.DocumentStatus_Id INTO v_type_id, v_from_id
    FROM cwatis.wh_documents d
   WHERE d.WhDocument_Id = p_id
     FOR UPDATE;

  IF v_type_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;

  SELECT s.DocumentStatus_Name INTO v_to_name
    FROM cwatis.documentstatuses s
   WHERE s.DocumentStatus_Id = p_status_id
     AND s.DocumentType_id = v_type_id;

  IF v_to_name IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус не относится к типу документа';
  END IF;

  IF NOT (v_from_id <=> p_status_id) THEN
    IF NOT EXISTS (SELECT 1 FROM cwatis.documentstatus_transitions t
                    WHERE t.FromStatus_Id = v_from_id AND t.ToStatus_Id = p_status_id) THEN
      SELECT s.DocumentStatus_Name INTO v_from_name
        FROM cwatis.documentstatuses s
       WHERE s.DocumentStatus_Id = v_from_id;
      SET v_msg = CONCAT('Переход из статуса «', IFNULL(v_from_name, '—'),
                         '» в «', v_to_name, '» не разрешён');
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;

    UPDATE cwatis.wh_documents d
       SET d.DocumentStatus_Id = p_status_id,
           d.update_at     = NOW(),
           d.update_by     = p_user_by,
           d.update_userid = NULLIF(p_user_id, 0)
     WHERE d.WhDocument_Id = p_id;

    INSERT INTO cwatis.whdocument_status_marks
           (WhDocument_Id, DocumentStatus_Id, create_at, create_by, create_userid)
    VALUES (p_id, p_status_id, NOW(), LEFT(p_user_by, 10), NULLIF(p_user_id, 0)) AS m
    ON DUPLICATE KEY UPDATE
           create_at     = m.create_at,
           create_by     = m.create_by,
           create_userid = m.create_userid;
  END IF;

  COMMIT;
END
