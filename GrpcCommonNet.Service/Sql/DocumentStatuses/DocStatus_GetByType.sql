CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`DocStatus_GetByType`(IN p_type_id INT)
begin
-- ---------------------------------------------------------------------
-- Статусы типа документа в порядке сортировки.
-- IsInherited = 1 — статус с таким кодом есть у родительского типа
-- (унаследован): его код не меняется и удалить его можно только у предка.
-- Используется: DocumentStatusRepository.GetByTypeAsync
-- ---------------------------------------------------------------------
  SELECT s.*, (ps.DocumentStatus_Id IS NOT NULL) AS IsInherited
    FROM cwatis.documentstatuses s
    JOIN cwatis.documenttypes t ON t.DocumentType_Id = s.DocumentType_id
    LEFT JOIN cwatis.documentstatuses ps
           ON ps.DocumentType_id = t.ParentId
          AND ps.DocumentStatus_Code = s.DocumentStatus_Code
   WHERE s.DocumentType_id = p_type_id
   ORDER BY s.DocumentStatus_Order, s.DocumentStatus_Id;
END
