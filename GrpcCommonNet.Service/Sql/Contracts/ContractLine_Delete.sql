CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`ContractLine_Delete`(
  IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление строк контрактов по списку Id (как прежний DELETE IGNORE).
--   * Строка, на которую ссылается другая строка (contractline_PreviousId),
--     не удаляется.
--   * Итоги затронутых контрактов — по оставшимся строкам; если строк не
--     осталось, итоги обнуляются.
--   * Своей транзакции нет. Id, которых нет в базе, считаются удалёнными.
-- Результат: contractline_id неудалённых строк.
-- Используется: ContractRepository.DeleteIdsContractLineAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id строк контракта';
  END IF;

  IF v_ids <> '' THEN
    DROP TEMPORARY TABLE IF EXISTS tmp_cline_docs;
    CREATE TEMPORARY TABLE tmp_cline_docs (Doc_Id INT NOT NULL PRIMARY KEY);
    INSERT IGNORE INTO tmp_cline_docs (Doc_Id)
    SELECT l.contract_id
      FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
      JOIN hubtrade.contractlines l ON l.contractline_id = j.id
     WHERE l.contract_id IS NOT NULL;

    DELETE IGNORE FROM hubtrade.contractlines
     WHERE contractline_id IN (
             SELECT j.id FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j)
     ORDER BY contractline_id DESC;

    UPDATE hubtrade.doc_registry r
      JOIN tmp_cline_docs t ON t.Doc_Id = r.Doc_Id
       SET r.Sum_NoVat = (SELECT IFNULL(SUM(l.contractline_amount), 0) FROM hubtrade.contractlines l
                           WHERE l.contract_id = r.Doc_Id AND IFNULL(l.operation, '') <> 'удалена'),
           r.Sum_Vat   = (SELECT IFNULL(SUM(l.contractline_sumvat), 0) FROM hubtrade.contractlines l
                           WHERE l.contract_id = r.Doc_Id AND IFNULL(l.operation, '') <> 'удалена'),
           r.Sum_Total = (SELECT IFNULL(SUM(l.contractline_sum), 0) FROM hubtrade.contractlines l
                           WHERE l.contract_id = r.Doc_Id AND IFNULL(l.operation, '') <> 'удалена');
    DROP TEMPORARY TABLE IF EXISTS tmp_cline_docs;
  END IF;

  SELECT l.contractline_id
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN hubtrade.contractlines l ON l.contractline_id = j.id;
END