CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDocLine_Update`(
  IN p_id      INT,
  IN p_mask    TEXT,
  IN p_order   INT,
  IN p_name    VARCHAR(255),
  IN p_qty     DECIMAL(20,2),
  IN p_price   DECIMAL(20,2),
  IN p_amount  DECIMAL(20,2),
  IN p_vat_prc DECIMAL(5,2),
  IN p_sum_vat DECIMAL(20,2),
  IN p_sum     DECIMAL(20,2),
  IN p_comment TEXT,
  IN p_place_from_id INT,      -- место отбора; NULL/0 — без места
  IN p_place_to_id   INT,      -- место приёмки; NULL/0 — без места
  IN p_user_id INT,
  IN p_user_by VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Изменение одной строки складского документа.
--   p_mask — изменяемые поля через запятую, имена как в proto WhDocumentLine:
--     order, name, quantity, price, amount, vat_prc, sum_vat, sum, comment,
--     place_from, place_to.
--   * Товар и единица измерения не меняются.
--   * Только у документа в категории DRAFT. Места хранения (place_from,
--     place_to — одни) — и в CONFIRMED / INPROCESS (указывает кладовщик).
--   * В поступлении, приёме с другого склада и оприходовании после черновика
--     место приёмки не бывает пустым: вместо пустого — склад получателя.
--   * order — номер строки, уникален в документе.
--   * Итоги документа в реестре пересчитываются (WhDoc__RecalcSums).
--   * Своей транзакции нет.
-- Используется: WhDocumentRepository.UpdateLineAsync
-- ---------------------------------------------------------------------
  DECLARE v_mask  TEXT DEFAULT REPLACE(IFNULL(p_mask, ''), ' ', '');
  DECLARE v_doc   INT;
  DECLARE v_code  VARCHAR(30);
  DECLARE v_place_only TINYINT DEFAULT 0;
  DECLARE v_place_to INT DEFAULT NULLIF(p_place_to_id, 0);

  SELECT l.WhDocument_Id, s.DocumentStatus_Code INTO v_doc, v_code
    FROM hubtrade.wh_document_lines l
    JOIN hubtrade.doc_registry r ON r.Doc_Id = l.WhDocument_Id
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE l.WhDocLine_Id = p_id
     FOR UPDATE;

  IF v_doc IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Строка документа не найдена';
  END IF;
  SET v_place_only = v_mask <> ''
                     AND REPLACE(REPLACE(REPLACE(v_mask, 'place_from', ''), 'place_to', ''), ',', '') = '';
  IF NOT (v_code = 'DRAFT' OR (v_place_only AND v_code IN ('CONFIRMED', 'INPROCESS'))) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Изменять строки можно только у черновика (места хранения — до исполнения)';
  END IF;
  IF FIND_IN_SET('place_to', v_mask) AND v_place_to IS NULL AND v_code <> 'DRAFT' THEN
    SELECT r.LocationTo_Id INTO v_place_to
      FROM hubtrade.doc_registry r
     WHERE r.Doc_Id = v_doc
       AND hubtrade.WhDoc__BaseCode(r.DocumentType_Id) IN ('Request_Input', 'Order_TransferIn', 'Order_Surplus');
  END IF;
  CALL hubtrade.WhDoc__CheckLinePlaces(v_doc,
       IF(FIND_IN_SET('place_from', v_mask), NULLIF(p_place_from_id, 0), NULL),
       IF(FIND_IN_SET('place_to', v_mask),   v_place_to,                 NULL));
  IF FIND_IN_SET('order', v_mask) THEN
    IF NULLIF(p_order, 0) IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указан номер строки';
    END IF;
    IF EXISTS (SELECT 1 FROM hubtrade.wh_document_lines l
                WHERE l.WhDocument_Id = v_doc AND l.WhDocLine_Order = p_order AND l.WhDocLine_Id <> p_id) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Строка с таким номером уже есть в документе';
    END IF;
  END IF;

  UPDATE hubtrade.wh_document_lines l
     SET l.WhDocLine_Order   = IF(FIND_IN_SET('order', v_mask),    p_order,                 l.WhDocLine_Order),
         l.WhDocLine_Name    = IF(FIND_IN_SET('name', v_mask),     NULLIF(TRIM(p_name), ''), l.WhDocLine_Name),
         l.WhDocLine_Qty     = IF(FIND_IN_SET('quantity', v_mask), IFNULL(p_qty, 0),        l.WhDocLine_Qty),
         l.WhDocLine_Price   = IF(FIND_IN_SET('price', v_mask),    p_price,                 l.WhDocLine_Price),
         l.WhDocLine_Amount  = IF(FIND_IN_SET('amount', v_mask),   p_amount,                l.WhDocLine_Amount),
         l.WhDocLine_VatPrc  = IF(FIND_IN_SET('vat_prc', v_mask),  p_vat_prc,               l.WhDocLine_VatPrc),
         l.WhDocLine_SumVat  = IF(FIND_IN_SET('sum_vat', v_mask),  p_sum_vat,               l.WhDocLine_SumVat),
         l.WhDocLine_Sum     = IF(FIND_IN_SET('sum', v_mask),      p_sum,                   l.WhDocLine_Sum),
         l.WhDocLine_Comment = IF(FIND_IN_SET('comment', v_mask),  NULLIF(p_comment, ''),   l.WhDocLine_Comment),
         l.PlaceFrom_Id      = IF(FIND_IN_SET('place_from', v_mask), NULLIF(p_place_from_id, 0), l.PlaceFrom_Id),
         l.PlaceTo_Id        = IF(FIND_IN_SET('place_to', v_mask),   v_place_to,                 l.PlaceTo_Id),
         l.update_at     = NOW(),
         l.update_by     = p_user_by,
         l.update_userid = NULLIF(p_user_id, 0)
   WHERE l.WhDocLine_Id = p_id;

  IF NOT v_place_only THEN
    CALL hubtrade.WhDoc__RecalcSums(v_doc);
  END IF;
END