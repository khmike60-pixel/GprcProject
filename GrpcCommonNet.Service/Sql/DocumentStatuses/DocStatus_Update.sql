CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`DocStatus_Update`(
  IN p_id     INT,
  IN p_name   VARCHAR(100),
  IN p_short  VARCHAR(20))
begin
-- ---------------------------------------------------------------------
-- Изменение наименования и краткого наименования статуса одного типа.
-- Тот же код у других типов может называться по-своему: их не трогаем.
-- Код, тип и порядок не меняются.
-- Результат: одна строка — статус (s.*, IsBase).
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

  SELECT s.*, (s.DocumentStatus_Code IS NOT NULL) AS IsBase
    FROM cwatis.documentstatuses s
   WHERE s.DocumentStatus_Id = p_id;
END
