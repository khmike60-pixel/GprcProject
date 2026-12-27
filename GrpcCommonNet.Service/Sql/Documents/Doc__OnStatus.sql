CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Doc__OnStatus`(
  IN p_doc_id      INT,
  IN p_from_status INT,
  IN p_to_status   INT,
  IN p_date        DATETIME,
  IN p_reason      TEXT,
  IN p_is_revert   TINYINT,
  IN p_user_id     INT,
  IN p_user_by     VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Служебная: вызов обработчика вида документа (documenttypes.Doc_Kind)
-- после смены статуса или отката.
--   WH — WhDoc__OnStatus, CONTRACT — Contract__OnStatus, остальные — нет.
-- Используется: Doc_SetStatus, Doc_RevertStatus
-- ---------------------------------------------------------------------
  DECLARE v_type INT;
  DECLARE v_kind VARCHAR(20);

  SELECT r.DocumentType_Id INTO v_type FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_doc_id;
  SET v_kind = hubtrade.Doc__Kind(v_type);

  IF v_kind = 'WH' THEN
    CALL hubtrade.WhDoc__OnStatus(p_doc_id, v_type, p_from_status, p_to_status, p_date, p_reason, p_is_revert, p_user_id, p_user_by);
  ELSEIF v_kind = 'CONTRACT' THEN
    CALL hubtrade.Contract__OnStatus(p_doc_id, v_type, p_from_status, p_to_status, p_date, p_reason, p_is_revert, p_user_id, p_user_by);
  END IF;
END