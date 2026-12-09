CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`DocStatus_Update`(
  IN p_id     INT,
  IN p_name   VARCHAR(100),
  IN p_short  VARCHAR(20))
begin
-- ---------------------------------------------------------------------
-- Изменение наименования и краткого наименования статуса одного типа.
-- У потомков и предков наименования не меняются: тот же код может
-- называться по-разному на каждом уровне. Код, тип и порядок не меняются.
-- Результат: одна строка — статус (s.*, IsInherited).
-- Используется: DocumentStatusRepository.UpdateAsync
-- ---------------------------------------------------------------------
  IF COALESCE(TRIM(p_name), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите наименование статуса';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM cwatis.documentstatuses WHERE DocumentStatus_Id = p_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус документа не найден';
  END IF;

  UPDATE cwatis.documentstatuses
     SET DocumentStatus_Name  = TRIM(p_name),
         DocumentStatus_Short = NULLIF(TRIM(p_short), '')
   WHERE DocumentStatus_Id = p_id;

  SELECT s.*, (ps.DocumentStatus_Id IS NOT NULL) AS IsInherited
    FROM cwatis.documentstatuses s
    JOIN cwatis.documenttypes t ON t.DocumentType_Id = s.DocumentType_id
    LEFT JOIN cwatis.documentstatuses ps
           ON ps.DocumentType_id = t.ParentId
          AND ps.DocumentStatus_Code = s.DocumentStatus_Code
   WHERE s.DocumentStatus_Id = p_id;
END
