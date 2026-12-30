CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Doc__Update`(
  IN p_doc_id      INT,
  IN p_mask        TEXT,     -- number,date,contract,basis,contragent_from,contragent_to,location_from,location_to,currency
  IN p_number      VARCHAR(255),
  IN p_date        DATE,
  IN p_contract_id INT,
  IN p_basis_id    INT,
  IN p_from_id     INT,
  IN p_to_id       INT,
  IN p_loc_from_id INT,
  IN p_loc_to_id   INT,
  IN p_currency_id INT,
  IN p_user_id     INT,
  IN p_user_by     VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Служебная: изменение общих полей документа по маске и отметка об
-- изменении (update_*; ставится и при пустой маске).
--   * Проверки состояния документа (например, «только в DRAFT») делает
--     процедура типа до вызова.
--   * Дата документа — это и дата статуса «Черновик» (Doc__SyncDraftDate).
--   * Ссылки — Doc__CheckLinks. 0 в ссылках считается NULL.
--   * Своей транзакции нет.
-- Используется: WhDoc_Update, Contract_Update
-- ---------------------------------------------------------------------
  DECLARE v_mask TEXT DEFAULT REPLACE(IFNULL(p_mask, ''), ' ', '');

  IF FIND_IN_SET('date', v_mask) AND p_date IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указана дата документа';
  END IF;
  CALL hubtrade.Doc__CheckLinks(p_doc_id,
       IF(FIND_IN_SET('contract', v_mask), NULLIF(p_contract_id, 0), NULL),
       IF(FIND_IN_SET('basis', v_mask),    NULLIF(p_basis_id, 0),    NULL));

  UPDATE hubtrade.doc_registry r
     SET r.Doc_Number        = IF(FIND_IN_SET('number', v_mask),          NULLIF(TRIM(p_number), ''), r.Doc_Number),
         r.Doc_Date          = IF(FIND_IN_SET('date', v_mask),            p_date,                     r.Doc_Date),
         r.Contract_Id       = IF(FIND_IN_SET('contract', v_mask),        NULLIF(p_contract_id, 0),   r.Contract_Id),
         r.Basis_Id          = IF(FIND_IN_SET('basis', v_mask),           NULLIF(p_basis_id, 0),      r.Basis_Id),
         r.ContragentFrom_Id = IF(FIND_IN_SET('contragent_from', v_mask), NULLIF(p_from_id, 0),       r.ContragentFrom_Id),
         r.ContragentTo_Id   = IF(FIND_IN_SET('contragent_to', v_mask),   NULLIF(p_to_id, 0),         r.ContragentTo_Id),
         r.LocationFrom_Id   = IF(FIND_IN_SET('location_from', v_mask),   NULLIF(p_loc_from_id, 0),   r.LocationFrom_Id),
         r.LocationTo_Id     = IF(FIND_IN_SET('location_to', v_mask),     NULLIF(p_loc_to_id, 0),     r.LocationTo_Id),
         r.CurrencyId        = IF(FIND_IN_SET('currency', v_mask),        NULLIF(p_currency_id, 0),   r.CurrencyId),
         r.update_at     = NOW(),
         r.update_by     = p_user_by,
         r.update_userid = NULLIF(p_user_id, 0)
   WHERE r.Doc_Id = p_doc_id;

  IF FIND_IN_SET('date', v_mask) THEN
    CALL hubtrade.Doc__SyncDraftDate(p_doc_id);
  END IF;
END