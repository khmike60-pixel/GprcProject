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
END
