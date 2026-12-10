CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`DocStatus_GetByType`(IN p_type_id INT)
begin
-- ---------------------------------------------------------------------
-- Статусы типа документа в порядке сортировки.
-- IsBase = 1 — базовый статус (есть код, его обрабатывает программа).
-- Используется: DocumentStatusRepository.GetByTypeAsync
-- ---------------------------------------------------------------------
  SELECT s.*, (s.DocumentStatus_Code IS NOT NULL) AS IsBase
    FROM cwatis.documentstatuses s
   WHERE s.DocumentType_id = p_type_id
   ORDER BY s.DocumentStatus_Order;
END
