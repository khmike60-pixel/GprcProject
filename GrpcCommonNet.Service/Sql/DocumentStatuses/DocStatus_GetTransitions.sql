CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`DocStatus_GetTransitions`(IN p_type_id INT)
begin
-- ---------------------------------------------------------------------
-- Переходы между статусами типа документа: из какого статуса в какой.
-- Начальный статус документа — DRAFT; статус без переходов — финальный.
-- Используется: DocumentStatusRepository.GetTransitionsAsync
-- ---------------------------------------------------------------------
  SELECT tr.Transition_Id, tr.FromStatus_Id, tr.ToStatus_Id
    FROM cwatis.documentstatus_transitions tr
    JOIN cwatis.documentstatuses f ON f.DocumentStatus_Id = tr.FromStatus_Id
   WHERE f.DocumentType_id = p_type_id
   ORDER BY tr.FromStatus_Id, tr.ToStatus_Id;
END
