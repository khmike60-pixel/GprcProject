CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc__RecalcSums`(IN p_doc_id INT)
begin
-- Служебная: итоги складского документа по строкам (сумма без НДС, НДС, с НДС).
-- Используется: WhDocLine_*, WhDoc__CreateTransferIn
  DECLARE v_novat DECIMAL(20,2);
  DECLARE v_vat   DECIMAL(20,2);
  DECLARE v_total DECIMAL(20,2);

  SELECT SUM(l.WhDocLine_Amount), SUM(l.WhDocLine_SumVat), SUM(l.WhDocLine_Sum)
    INTO v_novat, v_vat, v_total
    FROM hubtrade.wh_document_lines l
   WHERE l.WhDocument_Id = p_doc_id;
  CALL hubtrade.Doc__SetSums(p_doc_id, v_novat, v_vat, v_total);
END