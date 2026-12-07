CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`DocType_GetBranch`(IN Code VARCHAR(250))
BEGIN
-- ---------------------------------------------------------------------
-- Ветка типа документа по коду: все предки узла, сам узел и все потомки.
--   * Code пустой или NULL — весь справочник.
--   * Код не найден — пустой результат.
--   * Код не уникален (подтипы наследуют код вида) — берётся
--     предопределённый узел, при равенстве — с меньшим Id.
--   * Ветка строится по ParentId рекурсивно, не зависит от ids / Parents.
-- Результат: t.*, ParentName; сортировка по Parents.
-- Используется: DocumentTypeRepository.GetBranchAsync
-- ---------------------------------------------------------------------
  DECLARE v_id INT;

  IF COALESCE(TRIM(Code), '') = '' THEN
    SELECT t.*, p.DocumentType_Name AS ParentName
      FROM cwatis.documenttypes t
      LEFT JOIN cwatis.documenttypes p ON p.DocumentType_Id = t.ParentId
     ORDER BY t.Parents;
  ELSE
    SET v_id = (SELECT DocumentType_Id
                  FROM cwatis.documenttypes
                 WHERE DocumentType_Code = TRIM(Code)
                 ORDER BY DocumentType_IsPredefined DESC, DocumentType_Id
                 LIMIT 1);

    -- v_id = NULL (код не найден) — обе рекурсии пустые, результат пустой
    WITH RECURSIVE
      up AS (                                   -- сам узел и все предки
        SELECT DocumentType_Id AS id, ParentId AS parent_id
          FROM cwatis.documenttypes WHERE DocumentType_Id = v_id
        UNION ALL
        SELECT d.DocumentType_Id, d.ParentId
          FROM cwatis.documenttypes d JOIN up ON d.DocumentType_Id = up.parent_id
      ),
      down AS (                                 -- сам узел и все потомки
        SELECT DocumentType_Id AS id
          FROM cwatis.documenttypes WHERE DocumentType_Id = v_id
        UNION ALL
        SELECT d.DocumentType_Id
          FROM cwatis.documenttypes d JOIN down ON d.ParentId = down.id
      ),
      branch AS (
        SELECT id FROM up
        UNION
        SELECT id FROM down
      )
    SELECT t.*, p.DocumentType_Name AS ParentName
      FROM branch b
      JOIN cwatis.documenttypes t ON t.DocumentType_Id = b.id
      LEFT JOIN cwatis.documenttypes p ON p.DocumentType_Id = t.ParentId
     ORDER BY t.Parents;
  END IF;
END
