CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`DocStatus__CopyFromParent`(IN p_type_id INT)
begin
-- ---------------------------------------------------------------------
-- Копирование статусов и переходов родителя в новый тип (внутренняя).
-- Вызывается только при создании типа (DocType_Create), внутри его
-- транзакции: у нового типа статусов ещё нет. Дальше копии независимы:
-- изменения у родителя на потомка не влияют.
-- Переходы сопоставляются по порядку статуса (он уникален в типе).
-- Тип в корне (без родителя) — ничего не делает.
-- ---------------------------------------------------------------------
  INSERT INTO cwatis.documentstatuses
    (DocumentType_id, DocumentStatus_Code, DocumentStatus_Name, DocumentStatus_Short, DocumentStatus_Order)
  SELECT n.DocumentType_Id, ps.DocumentStatus_Code, ps.DocumentStatus_Name,
         ps.DocumentStatus_Short, ps.DocumentStatus_Order
    FROM cwatis.documenttypes n
    JOIN cwatis.documentstatuses ps ON ps.DocumentType_id = n.ParentId
   WHERE n.DocumentType_Id = p_type_id;

  INSERT INTO cwatis.documentstatus_transitions (FromStatus_Id, ToStatus_Id)
  SELECT nf.DocumentStatus_Id, nt.DocumentStatus_Id
    FROM cwatis.documenttypes n
    JOIN cwatis.documentstatuses pf ON pf.DocumentType_id = n.ParentId
    JOIN cwatis.documentstatus_transitions tr ON tr.FromStatus_Id = pf.DocumentStatus_Id
    JOIN cwatis.documentstatuses pt ON pt.DocumentStatus_Id = tr.ToStatus_Id
    JOIN cwatis.documentstatuses nf ON nf.DocumentType_id = n.DocumentType_Id
                                   AND nf.DocumentStatus_Order = pf.DocumentStatus_Order
    JOIN cwatis.documentstatuses nt ON nt.DocumentType_id = n.DocumentType_Id
                                   AND nt.DocumentStatus_Order = pt.DocumentStatus_Order
   WHERE n.DocumentType_Id = p_type_id;
END
