CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`DocStatus__InheritSubtree`(IN p_type_id INT)
begin
-- ---------------------------------------------------------------------
-- Наследование статусов (внутренняя): копирует статусы родителя узла
-- p_type_id в сам узел и во все его подчинённые типы, у которых статуса
-- с таким кодом ещё нет. Наименование, краткое наименование и порядок
-- берутся у родителя. Свои статусы поддерева не меняются.
-- Узел в корне (без родителя) — ничего не делает.
-- Вызывается внутри транзакции DocType_Create и DocType_Move.
-- ---------------------------------------------------------------------
  INSERT INTO cwatis.documentstatuses
    (DocumentType_id, DocumentStatus_Code, DocumentStatus_Name, DocumentStatus_Short, DocumentStatus_Order)
  WITH RECURSIVE sub AS (                       -- сам узел и все потомки
    SELECT DocumentType_Id AS id FROM cwatis.documenttypes WHERE DocumentType_Id = p_type_id
    UNION ALL
    SELECT c.DocumentType_Id FROM cwatis.documenttypes c JOIN sub ON c.ParentId = sub.id
  )
  SELECT sub.id, ps.DocumentStatus_Code, ps.DocumentStatus_Name, ps.DocumentStatus_Short, ps.DocumentStatus_Order
    FROM sub
    JOIN cwatis.documenttypes n     ON n.DocumentType_Id = p_type_id
    JOIN cwatis.documentstatuses ps ON ps.DocumentType_id = n.ParentId
   WHERE NOT EXISTS (SELECT 1 FROM cwatis.documentstatuses x
                      WHERE x.DocumentType_id = sub.id
                        AND x.DocumentStatus_Code = ps.DocumentStatus_Code);
END
