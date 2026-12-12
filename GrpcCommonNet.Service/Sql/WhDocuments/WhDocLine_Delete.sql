CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDocLine_Delete`(IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление строк складских документов по списку Id одним запросом.
--   p_ids — Id через запятую: '101,102'.
--   * Удаляются только строки документов в статусе DRAFT (условие в WHERE).
--   * Своей транзакции нет: вызывается внутри транзакции репозитория.
--   * Id, которых нет в базе, считаются удалёнными.
-- Результат: WhDocLine_Id неудалённых строк.
-- Используется: WhDocumentRepository (изменение документа)
-- ---------------------------------------------------------------------
  DECLARE v_ids TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id строк документа';
  END IF;

  IF v_ids <> '' THEN
    DELETE IGNORE FROM cwatis.wh_document_lines
     WHERE WhDocLine_Id IN (
             SELECT j.id
               FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j)
       AND WhDocument_Id IN (
             SELECT d.WhDocument_Id
               FROM cwatis.wh_documents d
               JOIN cwatis.documentstatuses s ON s.DocumentStatus_Id = d.DocumentStatus_Id
              WHERE s.DocumentStatus_Code = 'DRAFT');
  END IF;

  SELECT l.WhDocLine_Id
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN cwatis.wh_document_lines l ON l.WhDocLine_Id = j.id;
END
