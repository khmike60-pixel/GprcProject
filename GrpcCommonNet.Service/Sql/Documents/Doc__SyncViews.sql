CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Doc__SyncViews`(
  IN p_doc_id    INT,
  IN p_from_code VARCHAR(30),   -- категория «из»; NULL — документ только что создан
  IN p_to_code   VARCHAR(30),   -- категория «в»
  IN p_date      DATETIME,
  IN p_user_id   INT,
  IN p_user_by   VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Служебная: выдача и снятие представлений документа (ордеров).
--   * Переход в категорию DRAFT — представления удаляются.
--   * Переход из DRAFT (или создание) в категорию CONFIRMED — выдаются
--     все представления типа (documenttypes.Base_Type_Id = тип), которых
--     ещё нет: номер = номер документа + '_O', дата = дата статуса.
--   * Остальные переходы представления не меняют (при CANCELLED, REJECTED,
--     INPROCESS, EXECUTED ордер остаётся с общим статусом).
-- Используется: Doc__OnStatus, Doc_RevertStatus, WhDoc__CreateTransferIn
-- ---------------------------------------------------------------------
  IF p_to_code = 'DRAFT' THEN
    DELETE FROM hubtrade.doc_views WHERE Doc_Id = p_doc_id;
  ELSEIF p_to_code = 'CONFIRMED' AND IFNULL(p_from_code, 'DRAFT') = 'DRAFT' THEN
    INSERT INTO hubtrade.doc_views (Doc_Id, View_Type_Id, View_Number, View_Date, create_at, create_by, create_userid)
    SELECT r.Doc_Id, v.DocumentType_Id, CONCAT(IFNULL(r.Doc_Number, r.Doc_Id), '_O'),
           DATE(IFNULL(p_date, NOW())), NOW(), p_user_by, NULLIF(p_user_id, 0)
      FROM hubtrade.doc_registry r
      JOIN hubtrade.documenttypes v ON v.Base_Type_Id = r.DocumentType_Id
     WHERE r.Doc_Id = p_doc_id
       AND NOT EXISTS (SELECT 1 FROM hubtrade.doc_views x
                        WHERE x.Doc_Id = r.Doc_Id AND x.View_Type_Id = v.DocumentType_Id);
  END IF;
END