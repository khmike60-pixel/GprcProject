CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocStatus_GetByType`(IN p_type_id INT)
begin
-- ---------------------------------------------------------------------
-- Статусы типа документа в порядке сортировки.
--   * Для представления (Base_Type_Id) — статусы основного типа с
--     названиями в представлении (doc_view_status_names, иначе — основного
--     типа; краткое — своё, если задано); Has_View_Name = 1 — у
--     представления своё название.
--   * DocumentStatus_Code — категория (один из 6 базовых кодов),
--     Is_Base = 1 — базовый статус категории (не удаляется).
--   * Type_Name / Type_Short — название статуса у основного типа.
-- Используется: DocumentStatusRepository.GetByTypeAsync
-- ---------------------------------------------------------------------
  DECLARE v_main INT;

  SELECT IFNULL(t.Base_Type_Id, t.DocumentType_Id) INTO v_main
    FROM hubtrade.documenttypes t WHERE t.DocumentType_Id = p_type_id;

  SELECT s.DocumentStatus_Id, s.DocumentType_id, s.DocumentStatus_Code,
         IFNULL(n.Status_Name, s.DocumentStatus_Name) AS DocumentStatus_Name,
         IFNULL(n.Status_Short, s.DocumentStatus_Short) AS DocumentStatus_Short,
         s.DocumentStatus_Order, s.Is_Base, s.Is_Base AS IsBase,
         s.DocumentStatus_Name AS Type_Name, s.DocumentStatus_Short AS Type_Short,
         (n.View_Type_Id IS NOT NULL) AS Has_View_Name
    FROM hubtrade.documentstatuses s
    LEFT JOIN hubtrade.doc_view_status_names n
           ON n.View_Type_Id = p_type_id AND n.DocumentStatus_Id = s.DocumentStatus_Id
   WHERE s.DocumentType_id = v_main
   ORDER BY s.DocumentStatus_Order;
END