CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc_Delete`(IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление складских документов по списку Id одним запросом.
--   p_ids — Id через запятую: '12,15,20'.
--   * Удаляются только документы в статусе DRAFT (условие в WHERE).
--   * Документ, на который ссылается другой документ (заявка, основание),
--     не удаляется: его пропускает DELETE IGNORE (внешний ключ).
--     ORDER BY Id DESC: ордер удаляется раньше своей заявки, поэтому
--     заявка и ордер по ней из одного списка удаляются за раз.
--   * Строки и отметки статусов удаляются каскадом.
--   * Id, которых нет в базе, считаются удалёнными.
-- Результат: WhDocument_Id неудалённых документов.
-- Используется: WhDocumentRepository.DeleteIdsAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id документов';
  END IF;

  IF v_ids <> '' THEN
    DELETE IGNORE FROM cwatis.wh_documents
     WHERE WhDocument_Id IN (
             SELECT j.id
               FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j)
       AND DocumentStatus_Id IN (
             SELECT s.DocumentStatus_Id
               FROM cwatis.documentstatuses s
              WHERE s.DocumentStatus_Code = 'DRAFT')
     ORDER BY WhDocument_Id DESC;
  END IF;

  SELECT d.WhDocument_Id
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN cwatis.wh_documents d ON d.WhDocument_Id = j.id;
END
