-- 30. WhDocLine_Update: изменение одной строки складского документа по маске полей.
--     Новая процедура. Триггеры не затрагиваются.

DROP PROCEDURE IF EXISTS cwatis.WhDocLine_Update;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDocLine_Update`(
  IN  p_id          INT,
  IN  p_mask        TEXT,
  IN  p_order       INT,
  IN  p_name        VARCHAR(255),
  IN  p_qty         DECIMAL(20,2),
  IN  p_price       DECIMAL(20,2),
  IN  p_amount      DECIMAL(20,2),
  IN  p_vat_prc     DECIMAL(5,2),
  IN  p_sum_vat     DECIMAL(20,2),
  IN  p_sum         DECIMAL(20,2),
  IN  p_comment     TEXT,
  IN  p_user_id     INT,
  IN  p_user_by     VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Изменение одной строки складского документа.
--   p_mask — изменяемые поля через запятую, имена как в proto WhDocumentLine:
--     order, name, quantity, price, amount, vat_prc, sum_vat, sum, comment.
--   * Товар и единица измерения не меняются (единица — только из товара).
--   * Изменять можно только строки документа в статусе DRAFT.
--   * order — номер строки, уникален в документе.
--   * Суммы приходят готовыми из клиента и не пересчитываются.
--   * Своей транзакции нет: вызывается в транзакции репозитория.
-- Используется: WhDocumentRepository.UpdateLineAsync
-- ---------------------------------------------------------------------
  DECLARE v_mask  TEXT DEFAULT REPLACE(IFNULL(p_mask, ''), ' ', '');
  DECLARE v_found INT DEFAULT 0;
  DECLARE v_doc   INT;
  DECLARE v_code  VARCHAR(30);

  SELECT 1, l.WhDocument_Id, s.DocumentStatus_Code INTO v_found, v_doc, v_code
    FROM cwatis.wh_document_lines l
    JOIN cwatis.wh_documents d ON d.WhDocument_Id = l.WhDocument_Id
    LEFT JOIN cwatis.documentstatuses s ON s.DocumentStatus_Id = d.DocumentStatus_Id
   WHERE l.WhDocLine_Id = p_id
     FOR UPDATE;

  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Строка документа не найдена';
  END IF;
  IF NOT (v_code <=> 'DRAFT') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Изменять строки можно только у документа в статусе DRAFT';
  END IF;
  IF FIND_IN_SET('order', v_mask) THEN
    IF NULLIF(p_order, 0) IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указан номер строки';
    END IF;
    IF EXISTS (SELECT 1 FROM cwatis.wh_document_lines l
                WHERE l.WhDocument_Id = v_doc AND l.WhDocLine_Order = p_order AND l.WhDocLine_Id <> p_id) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Строка с таким номером уже есть в документе';
    END IF;
  END IF;

  UPDATE cwatis.wh_document_lines l
     SET l.WhDocLine_Order   = IF(FIND_IN_SET('order', v_mask),    p_order,                 l.WhDocLine_Order),
         l.WhDocLine_Name    = IF(FIND_IN_SET('name', v_mask),     NULLIF(TRIM(p_name), ''), l.WhDocLine_Name),
         l.WhDocLine_Qty     = IF(FIND_IN_SET('quantity', v_mask), IFNULL(p_qty, 0),        l.WhDocLine_Qty),
         l.WhDocLine_Price   = IF(FIND_IN_SET('price', v_mask),    p_price,                 l.WhDocLine_Price),
         l.WhDocLine_Amount  = IF(FIND_IN_SET('amount', v_mask),   p_amount,                l.WhDocLine_Amount),
         l.WhDocLine_VatPrc  = IF(FIND_IN_SET('vat_prc', v_mask),  p_vat_prc,               l.WhDocLine_VatPrc),
         l.WhDocLine_SumVat  = IF(FIND_IN_SET('sum_vat', v_mask),  p_sum_vat,               l.WhDocLine_SumVat),
         l.WhDocLine_Sum     = IF(FIND_IN_SET('sum', v_mask),      p_sum,                   l.WhDocLine_Sum),
         l.WhDocLine_Comment = IF(FIND_IN_SET('comment', v_mask),  NULLIF(p_comment, ''),   l.WhDocLine_Comment),
         l.update_at     = NOW(),
         l.update_by     = p_user_by,
         l.update_userid = NULLIF(p_user_id, 0)
   WHERE l.WhDocLine_Id = p_id;
END$$
DELIMITER ;
