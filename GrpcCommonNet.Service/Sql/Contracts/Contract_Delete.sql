CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Contract_Delete`(
  IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление контрактов по списку Id (как прежний DELETE IGNORE).
--   p_ids — Id через запятую.
--   * Удаляются только документы вида CONTRACT.
--   * Не удаляется контракт, на который ссылаются: допсоглашения
--     (contract_RootId / contract_PreviousId) или другие документы
--     (Contract_Id / Basis_Id в реестре). Ссылающиеся из того же списка
--     удаляются раньше (по убыванию Id).
--   * Строки, история и статусы удаляются каскадом.
--   * Id, которых нет в базе, считаются удалёнными.
-- Результат: contract_id неудалённых контрактов.
-- Используется: ContractRepository.DeleteIdsContractAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids  TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');
  DECLARE v_done INT DEFAULT 0;
  DECLARE v_id   INT;
  DECLARE cur CURSOR FOR
    SELECT c.contract_id
      FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
      JOIN hubtrade.contracts c ON c.contract_id = j.id
     ORDER BY c.contract_id DESC;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id контрактов';
  END IF;

  IF v_ids <> '' THEN
    OPEN cur;
    read_loop: LOOP
      FETCH cur INTO v_id;
      IF v_done = 1 THEN LEAVE read_loop; END IF;
      IF NOT EXISTS (SELECT 1 FROM hubtrade.contracts x
                      WHERE x.contract_id <> v_id AND (x.contract_RootId = v_id OR x.contract_PreviousId = v_id))
         AND NOT EXISTS (SELECT 1 FROM hubtrade.doc_registry r
                          WHERE r.Doc_Id <> v_id AND (r.Contract_Id = v_id OR r.Basis_Id = v_id)) THEN
        CALL hubtrade.Doc__Delete(v_id);
      END IF;
    END LOOP;
    CLOSE cur;
  END IF;

  SELECT c.contract_id
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN hubtrade.contracts c ON c.contract_id = j.id;
END