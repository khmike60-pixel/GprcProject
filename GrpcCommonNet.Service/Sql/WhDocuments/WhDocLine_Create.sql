CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDocLine_Create`(
  IN  p_document_id INT,
  IN  p_order       INT,
  IN  p_good_id     INT,
  IN  p_name        VARCHAR(255),
  IN  p_unit_id     INT,
  IN  p_qty         DECIMAL(20,2),
  IN  p_price       DECIMAL(20,2),
  IN  p_amount      DECIMAL(20,2),
  IN  p_vat_prc     DECIMAL(5,2),
  IN  p_sum_vat     DECIMAL(20,2),
  IN  p_sum         DECIMAL(20,2),
  IN  p_comment     TEXT,
  IN  p_place_from_id INT,      -- место отбора (место хранения склада-отправителя); NULL/0 — без места
  IN  p_place_to_id   INT,      -- место приёмки (место хранения склада-получателя); NULL/0 — без места
  IN  p_user_id     INT,
  IN  p_user_by     VARCHAR(50),
  OUT p_id          INT)
begin
-- ---------------------------------------------------------------------
-- Добавление одной строки складского документа.
--   * Только в документ в категории DRAFT.
--   * p_order — номер строки, уникален в документе. 0/NULL — следующий.
--   * Единица измерения — ТОЛЬКО из товара (rfr_goods_tree.UnitId);
--     p_unit_id оставлен для совместимости и не используется.
--   * Суммы строки приходят из клиента; итоги документа в реестре
--     пересчитываются (WhDoc__RecalcSums).
--   * Места хранения — WhDoc__CheckLinePlaces.
--   * Своей транзакции нет.
-- Результат: p_id — Id новой строки.
-- Используется: WhDocumentRepository.CreateAsync, AddLinesAsync
-- ---------------------------------------------------------------------
  DECLARE v_code  VARCHAR(30);
  DECLARE v_order INT DEFAULT NULLIF(p_order, 0);
  DECLARE v_good  INT DEFAULT 0;
  DECLARE v_unit  INT DEFAULT NULL;

  SELECT s.DocumentStatus_Code INTO v_code
    FROM hubtrade.wh_documents d
    JOIN hubtrade.doc_registry r ON r.Doc_Id = d.WhDocument_Id
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE d.WhDocument_Id = p_document_id
     FOR UPDATE;

  IF v_code IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;
  IF v_code <> 'DRAFT' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Изменять строки можно только у документа в статусе «Черновик»';
  END IF;
  IF NULLIF(p_good_id, 0) IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'В строке документа не указан товар';
  END IF;

  SELECT 1, NULLIF(g.UnitId, 0) INTO v_good, v_unit
    FROM global_db.rfr_goods_tree g
   WHERE g.MGoodGroupId = p_good_id;

  IF v_good = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Товар строки не найден в справочнике товаров';
  END IF;
  IF v_unit IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'У товара не указана единица измерения';
  END IF;

  CALL hubtrade.WhDoc__CheckLinePlaces(p_document_id, NULLIF(p_place_from_id, 0), NULLIF(p_place_to_id, 0));

  IF v_order IS NULL THEN
    SELECT IFNULL(MAX(l.WhDocLine_Order), 0) + 1 INTO v_order
      FROM hubtrade.wh_document_lines l
     WHERE l.WhDocument_Id = p_document_id;
  ELSEIF EXISTS (SELECT 1 FROM hubtrade.wh_document_lines l
                  WHERE l.WhDocument_Id = p_document_id AND l.WhDocLine_Order = v_order) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Строка с таким номером уже есть в документе';
  END IF;

  INSERT INTO hubtrade.wh_document_lines
         (WhDocument_Id, WhDocLine_Order, MGoodGroupId, WhDocLine_Name, UnitId,
          WhDocLine_Qty, WhDocLine_Price, WhDocLine_Amount, WhDocLine_VatPrc,
          WhDocLine_SumVat, WhDocLine_Sum, WhDocLine_Comment, PlaceFrom_Id, PlaceTo_Id,
          create_at, create_by, create_userid)
  VALUES (p_document_id, v_order, p_good_id, NULLIF(p_name, ''), v_unit,
          IFNULL(p_qty, 0), p_price, p_amount, p_vat_prc,
          p_sum_vat, p_sum, NULLIF(p_comment, ''), NULLIF(p_place_from_id, 0), NULLIF(p_place_to_id, 0),
          NOW(), p_user_by, NULLIF(p_user_id, 0));

  SET p_id = LAST_INSERT_ID();
  CALL hubtrade.WhDoc__RecalcSums(p_document_id);
END