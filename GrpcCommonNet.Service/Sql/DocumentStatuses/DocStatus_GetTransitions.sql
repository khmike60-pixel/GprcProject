CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocStatus_GetTransitions`(IN p_view_id INT)
begin
-- ---------------------------------------------------------------------
-- Переходы, разрешённые из формы типа или представления p_view_id.
-- Статусы — основного типа. Is_System = 1 — переход выполняет только
-- система (пользователю не показывается).
-- Используется: DocumentStatusRepository.GetTransitionsAsync
-- ---------------------------------------------------------------------
  SELECT tr.Transition_Id, tr.View_Type_Id, tr.FromStatus_Id, tr.ToStatus_Id, tr.Is_System
    FROM hubtrade.documentstatus_transitions tr
   WHERE tr.View_Type_Id = p_view_id
   ORDER BY tr.FromStatus_Id, tr.ToStatus_Id;
END