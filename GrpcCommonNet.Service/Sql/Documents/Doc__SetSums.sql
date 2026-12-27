CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Doc__SetSums`(
  IN p_doc_id    INT,
  IN p_sum_novat DECIMAL(20,2),
  IN p_sum_vat   DECIMAL(20,2),
  IN p_sum_total DECIMAL(20,2))
begin
-- Служебная: итоги документа (считает процедура типа). NULL — 0.
-- Используется: WhDoc__RecalcSums, Contract__RecalcSums, Contract_Create / _Update (суммы без строк)
  UPDATE hubtrade.doc_registry r
     SET r.Sum_NoVat = IFNULL(p_sum_novat, 0),
         r.Sum_Vat   = IFNULL(p_sum_vat, 0),
         r.Sum_Total = IFNULL(p_sum_total, 0)
   WHERE r.Doc_Id = p_doc_id;
END