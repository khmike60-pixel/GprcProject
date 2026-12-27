CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDocLine_Delete`(
  IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление строк складских документов по списку Id.
--   p_ids — Id через запятую: '101,102'.
--   * Удаляются только строки документов в категории DRAFT.
--   * Итоги затронутых документов в реестре пересчитываются.
--   * Своей транзакции нет. Id, которых нет в базе, считаются удалёнными.
-- Результат: WhDocLine_Id неудалённых строк.
-- Используется: WhDocumentRepository.DeleteLinesAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id строк документа';
  END IF;

  IF v_ids <> '' THEN
    DROP TEMPORARY TABLE IF EXISTS tmp_whline_docs;
    CREATE TEMPORARY TABLE tmp_whline_docs (Doc_Id INT NOT NULL PRIMARY KEY);
    INSERT IGNORE INTO tmp_whline_docs (Doc_Id)
    SELECT l.WhDocument_Id
      FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
      JOIN hubtrade.wh_document_lines l ON l.WhDocLine_Id = j.id
      JOIN hubtrade.doc_registry r ON r.Doc_Id = l.WhDocument_Id
      JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
     WHERE s.DocumentStatus_Code = 'DRAFT';

    DELETE IGNORE FROM hubtrade.wh_document_lines
     WHERE WhDocLine_Id IN (
             SELECT j.id FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j)
       AND WhDocument_Id IN (SELECT t.Doc_Id FROM tmp_whline_docs t);

    UPDATE hubtrade.doc_registry r
      JOIN tmp_whline_docs t ON t.Doc_Id = r.Doc_Id
       SET r.Sum_NoVat = (SELECT IFNULL(SUM(l.WhDocLine_Amount), 0) FROM hubtrade.wh_document_lines l WHERE l.WhDocument_Id = r.Doc_Id),
           r.Sum_Vat   = (SELECT IFNULL(SUM(l.WhDocLine_SumVat), 0) FROM hubtrade.wh_document_lines l WHERE l.WhDocument_Id = r.Doc_Id),
           r.Sum_Total = (SELECT IFNULL(SUM(l.WhDocLine_Sum), 0)    FROM hubtrade.wh_document_lines l WHERE l.WhDocument_Id = r.Doc_Id);

    DROP TEMPORARY TABLE IF EXISTS tmp_whline_docs;
  END IF;

  SELECT l.WhDocLine_Id
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN hubtrade.wh_document_lines l ON l.WhDocLine_Id = j.id;
END