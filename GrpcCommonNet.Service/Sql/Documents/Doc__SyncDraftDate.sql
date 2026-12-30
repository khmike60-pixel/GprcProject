CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Doc__SyncDraftDate`(
  IN p_doc_id INT)
begin
-- ---------------------------------------------------------------------
-- Служебная: дата статуса категории DRAFT = дате документа (Doc_Date).
--   * Все записи истории о черновике и, если документ сейчас в черновике, —
--     дата статуса в реестре. Когда документ переводили в черновик на самом
--     деле, видно по create_at записи истории.
--   * Своей транзакции нет.
-- Используется: Doc__Update
-- ---------------------------------------------------------------------
  UPDATE hubtrade.document_status_history h
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = h.To_Status_Id
    JOIN hubtrade.doc_registry r ON r.Doc_Id = h.Doc_Id
     SET h.Status_Date = r.Doc_Date
   WHERE h.Doc_Id = p_doc_id AND s.DocumentStatus_Code = 'DRAFT';

  UPDATE hubtrade.doc_registry r
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
     SET r.Status_Date = r.Doc_Date
   WHERE r.Doc_Id = p_doc_id AND s.DocumentStatus_Code = 'DRAFT';
END