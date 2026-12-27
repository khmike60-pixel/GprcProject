CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Contract__RecalcSums`(IN p_contract_id INT)
begin
-- ---------------------------------------------------------------------
-- Служебная: итоги контракта по строкам без отметки «удалена»
-- (как в старом триггере tr_contractlines_after_update). Если строк нет
-- совсем, итоги не меняются (ручные суммы контракта).
-- Используется: ContractLine_*
-- ---------------------------------------------------------------------
  DECLARE v_novat DECIMAL(20,2);
  DECLARE v_vat   DECIMAL(20,2);
  DECLARE v_total DECIMAL(20,2);

  IF EXISTS (SELECT 1 FROM hubtrade.contractlines l WHERE l.contract_id = p_contract_id) THEN
    SELECT SUM(l.contractline_amount), SUM(l.contractline_sumvat), SUM(l.contractline_sum)
      INTO v_novat, v_vat, v_total
      FROM hubtrade.contractlines l
     WHERE l.contract_id = p_contract_id
       AND IFNULL(l.operation, '') <> 'удалена';
    CALL hubtrade.Doc__SetSums(p_contract_id, v_novat, v_vat, v_total);
  END IF;
END