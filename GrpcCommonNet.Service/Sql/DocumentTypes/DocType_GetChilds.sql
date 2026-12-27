CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocType_GetChilds`(IN Code VARCHAR(250))
begin
-- ---------------------------------------------------------------------
-- Тип документа по коду и все его потомки (без предков).
--   * Код не найден — пустой результат.
--   * Код не уникален — берётся узел с меньшим Id.
-- Результат: t.*, ParentName; сортировка по Parents.
-- Используется: DocumentTypeRepository.GetChildsAsync
-- ---------------------------------------------------------------------
  DECLARE v_id INT;

  SET v_id = (SELECT DocumentType_Id
                FROM hubtrade.documenttypes
               WHERE DocumentType_Code = TRIM(Code)
               ORDER BY DocumentType_Id
               LIMIT 1);

  SELECT t.*, p.DocumentType_Name AS ParentName
    FROM hubtrade.documenttypes t
    LEFT JOIN hubtrade.documenttypes p ON p.DocumentType_Id = t.ParentId
   WHERE FIND_IN_SET(v_id, t.ids)
   ORDER BY t.Parents;
END
