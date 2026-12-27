CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocStatus__CopyFromParent`(
  IN p_type_id INT)
begin
-- ---------------------------------------------------------------------
-- Статусы нового типа (внутренняя, только из DocType_Create, в его
-- транзакции).
--   * Есть родитель — копия статусов родителя (категория, базовость,
--     названия, порядок) и переходов из формы родителя (сопоставление по
--     порядку статуса, он уникален в типе). Дальше копии независимы.
--   * Тип в корне — 6 базовых статусов из documentstatus_base, без
--     переходов.
-- ---------------------------------------------------------------------
  DECLARE v_parent INT;

  SELECT ParentId INTO v_parent FROM hubtrade.documenttypes WHERE DocumentType_Id = p_type_id;

  IF v_parent IS NULL THEN
    INSERT INTO hubtrade.documentstatuses
      (DocumentType_id, DocumentStatus_Code, Is_Base, DocumentStatus_Name, DocumentStatus_Short, DocumentStatus_Order)
    SELECT p_type_id, b.DocumentStatus_Code, 1, b.DocumentStatus_Name, b.DocumentStatus_Short, b.DocumentStatus_Order
      FROM hubtrade.documentstatus_base b;
  ELSE
    INSERT INTO hubtrade.documentstatuses
      (DocumentType_id, DocumentStatus_Code, Is_Base, DocumentStatus_Name, DocumentStatus_Short, DocumentStatus_Order)
    SELECT p_type_id, ps.DocumentStatus_Code, ps.Is_Base, ps.DocumentStatus_Name,
           ps.DocumentStatus_Short, ps.DocumentStatus_Order
      FROM hubtrade.documentstatuses ps
     WHERE ps.DocumentType_id = v_parent;

    INSERT INTO hubtrade.documentstatus_transitions (View_Type_Id, FromStatus_Id, ToStatus_Id, Is_System)
    SELECT p_type_id, nf.DocumentStatus_Id, nt.DocumentStatus_Id, tr.Is_System
      FROM hubtrade.documentstatus_transitions tr
      JOIN hubtrade.documentstatuses pf ON pf.DocumentStatus_Id = tr.FromStatus_Id
      JOIN hubtrade.documentstatuses pt ON pt.DocumentStatus_Id = tr.ToStatus_Id
      JOIN hubtrade.documentstatuses nf ON nf.DocumentType_id = p_type_id
                                       AND nf.DocumentStatus_Order = pf.DocumentStatus_Order
      JOIN hubtrade.documentstatuses nt ON nt.DocumentType_id = p_type_id
                                       AND nt.DocumentStatus_Order = pt.DocumentStatus_Order
     WHERE tr.View_Type_Id = v_parent;
  END IF;
END