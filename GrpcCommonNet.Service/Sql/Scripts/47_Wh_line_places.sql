-- 47. Места хранения в строках складских документов.
--     * wh_document_lines: PlaceFrom_Id (место отбора — место хранения
--       склада-отправителя), PlaceTo_Id (место приёмки — склада-получателя);
--       оба необязательны, ссылки на global_db.locations.
--     * WhDocLine_Create: параметры p_place_from_id, p_place_to_id.
--     * WhDocLine_Update: поля маски place_from, place_to; одни места можно
--       менять и в CONFIRMED / INPROCESS (кладовщик в ордере), остальное —
--       только в DRAFT.
--     * WhDoc_Update: пустая маска (отметка об изменении) разрешена и в
--       CONFIRMED / INPROCESS; при смене склада чужие места строк очищаются.
--     * WhDoc__CreateTransferIn: места копируются вместе со строками.
--     * Новая служебная WhDoc__CheckLinePlaces.
--     ВНИМАНИЕ: у WhDocLine_Create и WhDocLine_Update новые параметры —
--     сервер нужно обновить вместе со скриптом.
--     Триггеры не меняются.

ALTER TABLE cwatis.wh_document_lines
  ADD COLUMN PlaceFrom_Id INT NULL COMMENT 'Место отбора: место хранения склада-отправителя (global_db.locations, тип 3)' AFTER WhDocLine_Comment,
  ADD COLUMN PlaceTo_Id   INT NULL COMMENT 'Место приёмки: место хранения склада-получателя (global_db.locations, тип 3)' AFTER PlaceFrom_Id,
  ADD CONSTRAINT fk_whdocline_place_from FOREIGN KEY (PlaceFrom_Id) REFERENCES global_db.locations (location_id),
  ADD CONSTRAINT fk_whdocline_place_to   FOREIGN KEY (PlaceTo_Id)   REFERENCES global_db.locations (location_id);

DROP PROCEDURE IF EXISTS cwatis.WhDoc__CheckLinePlaces;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc__CheckLinePlaces`(
  IN p_document_id   INT,
  IN p_place_from_id INT,      -- место отбора; NULL — не проверяется
  IN p_place_to_id   INT)      -- место приёмки; NULL — не проверяется
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: проверка мест хранения строки складского документа.
--   * Место отбора — место хранения (тип 3) склада-отправителя документа
--     (LocationFrom_Id), место приёмки — склада-получателя (LocationTo_Id).
-- Используется: WhDocLine_Create, WhDocLine_Update
-- ---------------------------------------------------------------------
  DECLARE v_loc_from INT;
  DECLARE v_loc_to   INT;
  DECLARE v_type     INT;
  DECLARE v_ids      VARCHAR(1000);
  DECLARE v_name     VARCHAR(250);
  DECLARE v_msg      VARCHAR(500);

  IF p_place_from_id IS NULL AND p_place_to_id IS NULL THEN
    -- проверять нечего
    SET v_msg = NULL;
  ELSE
    SELECT d.LocationFrom_Id, d.LocationTo_Id INTO v_loc_from, v_loc_to
      FROM cwatis.wh_documents d
     WHERE d.WhDocument_Id = p_document_id;

    IF p_place_from_id IS NOT NULL THEN
      SET v_type = NULL;
      SELECT l.location_type, l.location_ids, l.location_name INTO v_type, v_ids, v_name
        FROM global_db.locations l
       WHERE l.location_id = p_place_from_id;

      IF v_type IS NULL OR v_type <> 3 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Место отбора должно быть местом хранения склада';
      END IF;
      IF v_loc_from IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Место отбора указать нельзя: в документе не указан склад отправителя';
      END IF;
      IF NOT (global_db.Location__WarehouseId(v_ids) <=> v_loc_from) THEN
        SET v_msg = CONCAT('Место «', v_name, '» не относится к складу отправителя');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
      END IF;
    END IF;

    IF p_place_to_id IS NOT NULL THEN
      SET v_type = NULL;
      SELECT l.location_type, l.location_ids, l.location_name INTO v_type, v_ids, v_name
        FROM global_db.locations l
       WHERE l.location_id = p_place_to_id;

      IF v_type IS NULL OR v_type <> 3 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Место приёмки должно быть местом хранения склада';
      END IF;
      IF v_loc_to IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Место приёмки указать нельзя: в документе не указан склад получателя';
      END IF;
      IF NOT (global_db.Location__WarehouseId(v_ids) <=> v_loc_to) THEN
        SET v_msg = CONCAT('Место «', v_name, '» не относится к складу получателя');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
      END IF;
    END IF;
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS cwatis.WhDocLine_Create;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDocLine_Create`(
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
--   * Добавлять можно только в документ в статусе DRAFT.
--   * p_order — номер строки, уникален в документе. 0 или NULL —
--     следующий после последнего.
--   * Единица измерения берётся ТОЛЬКО из товара (rfr_goods_tree.UnitId);
--     p_unit_id оставлен для совместимости и не используется.
--   * Суммы приходят готовыми из клиента и не пересчитываются.
--   * Места хранения (необязательны): место отбора — склада-отправителя,
--     место приёмки — склада-получателя (WhDoc__CheckLinePlaces).
--   * Своей транзакции нет: вызывается в транзакции репозитория.
-- Результат: p_id — Id новой строки.
-- Используется: WhDocumentRepository.CreateAsync, AddLinesAsync
-- ---------------------------------------------------------------------
  DECLARE v_code  VARCHAR(30);
  DECLARE v_found INT DEFAULT 0;
  DECLARE v_order INT DEFAULT NULLIF(p_order, 0);
  DECLARE v_good  INT DEFAULT 0;
  DECLARE v_unit  INT DEFAULT NULL;

  SELECT 1, d.Status_Code INTO v_found, v_code
    FROM cwatis.wh_documents d
   WHERE d.WhDocument_Id = p_document_id;

  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;
  IF NOT (v_code <=> 'DRAFT') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Изменять строки можно только у документа в статусе DRAFT';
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

  CALL cwatis.WhDoc__CheckLinePlaces(p_document_id, NULLIF(p_place_from_id, 0), NULLIF(p_place_to_id, 0));

  IF v_order IS NULL THEN
    SELECT IFNULL(MAX(l.WhDocLine_Order), 0) + 1 INTO v_order
      FROM cwatis.wh_document_lines l
     WHERE l.WhDocument_Id = p_document_id;
  ELSEIF EXISTS (SELECT 1 FROM cwatis.wh_document_lines l
                  WHERE l.WhDocument_Id = p_document_id AND l.WhDocLine_Order = v_order) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Строка с таким номером уже есть в документе';
  END IF;

  INSERT INTO cwatis.wh_document_lines
         (WhDocument_Id, WhDocLine_Order, MGoodGroupId, WhDocLine_Name, UnitId,
          WhDocLine_Qty, WhDocLine_Price, WhDocLine_Amount, WhDocLine_VatPrc,
          WhDocLine_SumVat, WhDocLine_Sum, WhDocLine_Comment, PlaceFrom_Id, PlaceTo_Id,
          create_at, create_by, create_userid)
  VALUES (p_document_id, v_order, p_good_id, NULLIF(p_name, ''), v_unit,
          IFNULL(p_qty, 0), p_price, p_amount, p_vat_prc,
          p_sum_vat, p_sum, NULLIF(p_comment, ''), NULLIF(p_place_from_id, 0), NULLIF(p_place_to_id, 0),
          NOW(), p_user_by, NULLIF(p_user_id, 0));

  SET p_id = LAST_INSERT_ID();
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS cwatis.WhDocLine_Update;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDocLine_Update`(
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
--   * Товар и единица измерения не меняются (единица — только из товара).
--   * Изменять можно только строки документа в статусе DRAFT. Места
--     хранения (place_from, place_to — одни, без других полей) можно менять
--     и в CONFIRMED / INPROCESS: их указывает кладовщик в ордере.
--   * Место отбора — место хранения склада-отправителя, место приёмки —
--     склада-получателя (WhDoc__CheckLinePlaces).
--   * order — номер строки, уникален в документе.
--   * Суммы приходят готовыми из клиента и не пересчитываются.
--   * Своей транзакции нет: вызывается в транзакции репозитория.
-- Используется: WhDocumentRepository.UpdateLineAsync
-- ---------------------------------------------------------------------
  DECLARE v_mask  TEXT DEFAULT REPLACE(IFNULL(p_mask, ''), ' ', '');
  DECLARE v_found INT DEFAULT 0;
  DECLARE v_doc   INT;
  DECLARE v_code  VARCHAR(30);
  DECLARE v_place_only TINYINT DEFAULT 0;

  SELECT 1, l.WhDocument_Id, d.Status_Code INTO v_found, v_doc, v_code
    FROM cwatis.wh_document_lines l
    JOIN cwatis.wh_documents d ON d.WhDocument_Id = l.WhDocument_Id
   WHERE l.WhDocLine_Id = p_id
     FOR UPDATE;

  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Строка документа не найдена';
  END IF;
  SET v_place_only = v_mask <> ''
                     AND REPLACE(REPLACE(REPLACE(v_mask, 'place_from', ''), 'place_to', ''), ',', '') = '';
  IF NOT (v_code <=> 'DRAFT' OR (v_place_only AND v_code IN ('CONFIRMED', 'INPROCESS'))) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Изменять строки можно только у документа в статусе DRAFT (места хранения — до исполнения)';
  END IF;
  CALL cwatis.WhDoc__CheckLinePlaces(v_doc,
       IF(FIND_IN_SET('place_from', v_mask), NULLIF(p_place_from_id, 0), NULL),
       IF(FIND_IN_SET('place_to', v_mask),   NULLIF(p_place_to_id, 0),   NULL));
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
         l.PlaceFrom_Id      = IF(FIND_IN_SET('place_from', v_mask), NULLIF(p_place_from_id, 0), l.PlaceFrom_Id),
         l.PlaceTo_Id        = IF(FIND_IN_SET('place_to', v_mask),   NULLIF(p_place_to_id, 0),   l.PlaceTo_Id),
         l.update_at     = NOW(),
         l.update_by     = p_user_by,
         l.update_userid = NULLIF(p_user_id, 0)
   WHERE l.WhDocLine_Id = p_id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS cwatis.WhDoc_Update;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc_Update`(
  IN p_id                 INT,
  IN p_mask               TEXT,
  IN p_number             VARCHAR(50),
  IN p_date               DATE,
  IN p_date_operation     DATETIME,
  IN p_reserve_date_from  DATE,
  IN p_reserve_date_to    DATE,
  IN p_contragent_from_id INT,
  IN p_contragent_to_id   INT,
  IN p_via_contragent_id  INT,
  IN p_location_from_id   INT,
  IN p_location_to_id     INT,
  IN p_is_own_transfer    TINYINT,
  IN p_contract_id        INT,
  IN p_request_id         INT,
  IN p_basis_id           INT,
  IN p_currency_id        INT,
  IN p_comment            TEXT,
  IN p_user_id            INT,
  IN p_user_by            VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Изменение заголовка складского документа.
--   p_mask — изменяемые поля через запятую, имена как в proto WhDocument:
--     number, date, date_operation, reserve_date_from, reserve_date_to,
--     contragent_from, contragent_to,
--     via_contragent, location_from, location_to, is_own_transfer, contract,
--     request, basis, currency, comment.
--   Пустая маска: поля не меняются, только проверка статуса и отметка
--   об изменении (так вызывается при замене строк).
--   * Изменять можно только документ в статусе DRAFT. Исключения:
--     via_contragent («через кого») можно менять и в CONFIRMED (кладовщик
--     указывает при исполнении ордера); пустая маска (отметка об изменении
--     при изменении мест хранения в строках) — и в CONFIRMED / INPROCESS.
--   * При смене склада места хранения строк, которые ему не принадлежат,
--     очищаются.
--   * Даты брони: начало не позже окончания (с учётом неизменяемой даты).
--   * Тип и статус здесь не меняются (статус — WhDoc_SetStatus).
--   * Заявка должна быть документом типа 'Request_%'. Если после
--     изменения контракта нет, а заявка есть, контракт берётся из заявки.
--   * 0 в ссылках считается NULL.
--   * Своей транзакции нет: вызывается в транзакции репозитория.
-- Используется: WhDocumentRepository.UpdateAsync
-- ---------------------------------------------------------------------
  DECLARE v_mask      TEXT DEFAULT REPLACE(IFNULL(p_mask, ''), ' ', '');
  DECLARE v_code      VARCHAR(30);
  DECLARE v_found     INT DEFAULT 0;
  DECLARE v_only_via  TINYINT;
  DECLARE v_res_from  DATE;
  DECLARE v_res_to    DATE;
  DECLARE v_loc_from  INT;
  DECLARE v_loc_to    INT;

  SELECT 1, d.Status_Code, d.Reserve_Date_From, d.Reserve_Date_To
    INTO v_found, v_code, v_res_from, v_res_to
    FROM cwatis.wh_documents d
   WHERE d.WhDocument_Id = p_id
     FOR UPDATE;

  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;

  SET v_only_via = (v_mask = 'via_contragent');
  IF NOT (v_code = 'DRAFT' OR (v_only_via AND v_code = 'CONFIRMED')
          OR (v_mask = '' AND v_code IN ('CONFIRMED', 'INPROCESS'))) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Изменять можно только документ в статусе DRAFT';
  END IF;
  IF FIND_IN_SET('date', v_mask) AND p_date IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указана дата документа';
  END IF;
  IF FIND_IN_SET('reserve_date_from', v_mask) THEN SET v_res_from = p_reserve_date_from; END IF;
  IF FIND_IN_SET('reserve_date_to', v_mask) THEN SET v_res_to = p_reserve_date_to; END IF;
  IF v_res_from > v_res_to THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Дата начала брони позже даты окончания';
  END IF;
  IF FIND_IN_SET('request', v_mask) THEN
    CALL cwatis.WhDoc__CheckRequest(NULLIF(p_request_id, 0));
  END IF;

  UPDATE cwatis.wh_documents d
     SET d.WhDocument_Number        = IF(FIND_IN_SET('number', v_mask),          NULLIF(TRIM(p_number), ''),       d.WhDocument_Number),
         d.WhDocument_Date          = IF(FIND_IN_SET('date', v_mask),            p_date,                           d.WhDocument_Date),
         d.WhDocument_DateOperation = IF(FIND_IN_SET('date_operation', v_mask),  p_date_operation,                 d.WhDocument_DateOperation),
         d.Reserve_Date_From        = IF(FIND_IN_SET('reserve_date_from', v_mask), p_reserve_date_from,            d.Reserve_Date_From),
         d.Reserve_Date_To          = IF(FIND_IN_SET('reserve_date_to', v_mask),   p_reserve_date_to,              d.Reserve_Date_To),
         d.ContragentFrom_Id        = IF(FIND_IN_SET('contragent_from', v_mask), NULLIF(p_contragent_from_id, 0),  d.ContragentFrom_Id),
         d.ContragentTo_Id          = IF(FIND_IN_SET('contragent_to', v_mask),   NULLIF(p_contragent_to_id, 0),    d.ContragentTo_Id),
         d.ViaContragent_Id         = IF(FIND_IN_SET('via_contragent', v_mask),  NULLIF(p_via_contragent_id, 0),   d.ViaContragent_Id),
         d.LocationFrom_Id          = IF(FIND_IN_SET('location_from', v_mask),   NULLIF(p_location_from_id, 0),    d.LocationFrom_Id),
         d.LocationTo_Id            = IF(FIND_IN_SET('location_to', v_mask),     NULLIF(p_location_to_id, 0),      d.LocationTo_Id),
         d.IsOwnTransfer            = IF(FIND_IN_SET('is_own_transfer', v_mask), IFNULL(p_is_own_transfer, 0),     d.IsOwnTransfer),
         d.Contract_Id              = IF(FIND_IN_SET('contract', v_mask),        NULLIF(p_contract_id, 0),         d.Contract_Id),
         d.Request_Id               = IF(FIND_IN_SET('request', v_mask),         NULLIF(p_request_id, 0),          d.Request_Id),
         d.Basis_Id                 = IF(FIND_IN_SET('basis', v_mask),           NULLIF(p_basis_id, 0),            d.Basis_Id),
         d.CurrencyId               = IF(FIND_IN_SET('currency', v_mask),        NULLIF(p_currency_id, 0),         d.CurrencyId),
         d.WhDocument_Comment       = IF(FIND_IN_SET('comment', v_mask),         NULLIF(p_comment, ''),            d.WhDocument_Comment),
         d.update_at     = NOW(),
         d.update_by     = p_user_by,
         d.update_userid = NULLIF(p_user_id, 0)
   WHERE d.WhDocument_Id = p_id;

  -- места хранения строк, не принадлежащие новому складу, очищаются
  IF FIND_IN_SET('location_from', v_mask) OR FIND_IN_SET('location_to', v_mask) THEN
    SELECT d.LocationFrom_Id, d.LocationTo_Id INTO v_loc_from, v_loc_to
      FROM cwatis.wh_documents d
     WHERE d.WhDocument_Id = p_id;

    UPDATE cwatis.wh_document_lines l
      LEFT JOIN global_db.locations pf ON pf.location_id = l.PlaceFrom_Id
      LEFT JOIN global_db.locations pt ON pt.location_id = l.PlaceTo_Id
       SET l.PlaceFrom_Id = IF(l.PlaceFrom_Id IS NOT NULL
                               AND NOT (global_db.Location__WarehouseId(pf.location_ids) <=> v_loc_from), NULL, l.PlaceFrom_Id),
           l.PlaceTo_Id   = IF(l.PlaceTo_Id IS NOT NULL
                               AND NOT (global_db.Location__WarehouseId(pt.location_ids) <=> v_loc_to), NULL, l.PlaceTo_Id)
     WHERE l.WhDocument_Id = p_id
       AND (l.PlaceFrom_Id IS NOT NULL OR l.PlaceTo_Id IS NOT NULL);
  END IF;

  -- контракт из заявки, если своего нет
  UPDATE cwatis.wh_documents d
    JOIN cwatis.wh_documents r ON r.WhDocument_Id = d.Request_Id
     SET d.Contract_Id = r.Contract_Id
   WHERE d.WhDocument_Id = p_id
     AND d.Contract_Id IS NULL
     AND r.Contract_Id IS NOT NULL;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS cwatis.WhDoc__CreateTransferIn;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc__CreateTransferIn`(
  IN  p_out_id  INT,
  IN  p_date    DATETIME,
  IN  p_user_id INT,
  IN  p_user_by VARCHAR(50),
  OUT p_id      INT)
begin
-- ---------------------------------------------------------------------
-- Служебная: «Прием с другого склада» по подтверждённой «Отгрузке на
-- другой склад» p_out_id.
--   * Копия шапки и строк (с местами хранения), Basis_Id = отгрузка, сразу в CONFIRMED с датой
--     подтверждения отгрузки (история: создание системой).
--   * У отгрузки может быть одна активная (CONFIRMED) приемка; есть — ошибка.
--   * Своей транзакции нет.
-- Используется: WhDoc_SetStatus
-- ---------------------------------------------------------------------
  DECLARE v_in_type INT;

  SELECT t.DocumentType_Id INTO v_in_type
    FROM cwatis.documenttypes t WHERE t.DocumentType_Code = 'Order_TransferIn';
  IF v_in_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Нет типа документа Order_TransferIn';
  END IF;

  IF EXISTS (SELECT 1 FROM cwatis.wh_documents d
              WHERE d.Basis_Id = p_out_id AND d.DocumentType_Id = v_in_type AND d.Status_Code = 'CONFIRMED') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'По отгрузке уже есть приемка, ожидающая исполнения';
  END IF;

  INSERT INTO cwatis.wh_documents
         (DocumentType_Id, Status_Code, Status_Date, WhDocument_Number, WhDocument_Date,
          WhDocument_DateOperation, ContragentFrom_Id, ContragentTo_Id, ViaContragent_Id,
          LocationFrom_Id, LocationTo_Id, IsOwnTransfer, Contract_Id, Request_Id,
          Basis_Id, CurrencyId, WhDocument_Comment,
          create_at, create_by, create_userid)
  SELECT v_in_type, 'CONFIRMED', p_date, d.WhDocument_Number, d.WhDocument_Date,
         d.WhDocument_DateOperation, d.ContragentFrom_Id, d.ContragentTo_Id, d.ViaContragent_Id,
         d.LocationFrom_Id, d.LocationTo_Id, d.IsOwnTransfer, d.Contract_Id, NULL,
         d.WhDocument_Id, d.CurrencyId, d.WhDocument_Comment,
         NOW(), p_user_by, NULLIF(p_user_id, 0)
    FROM cwatis.wh_documents d
   WHERE d.WhDocument_Id = p_out_id;
  SET p_id = LAST_INSERT_ID();

  INSERT INTO cwatis.whdocument_status_history
         (WhDocument_Id, View_Type_Id, From_Code, To_Code, Status_Date, Is_System, create_at, create_by, create_userid)
  VALUES (p_id, v_in_type, NULL, 'CONFIRMED', p_date, 1, NOW(), p_user_by, NULLIF(p_user_id, 0));

  INSERT INTO cwatis.wh_document_lines
         (WhDocument_Id, WhDocLine_Order, MGoodGroupId, WhDocLine_Name, UnitId,
          WhDocLine_Qty, WhDocLine_Price, WhDocLine_Amount, WhDocLine_VatPrc,
          WhDocLine_SumVat, WhDocLine_Sum, WhDocLine_Comment, PlaceFrom_Id, PlaceTo_Id,
          create_at, create_by, create_userid)
  SELECT p_id, l.WhDocLine_Order, l.MGoodGroupId, l.WhDocLine_Name, l.UnitId,
         l.WhDocLine_Qty, l.WhDocLine_Price, l.WhDocLine_Amount, l.WhDocLine_VatPrc,
         l.WhDocLine_SumVat, l.WhDocLine_Sum, l.WhDocLine_Comment, l.PlaceFrom_Id, l.PlaceTo_Id,
         NOW(), p_user_by, NULLIF(p_user_id, 0)
    FROM cwatis.wh_document_lines l
   WHERE l.WhDocument_Id = p_out_id
   ORDER BY l.WhDocLine_Order, l.WhDocLine_Id;
END$$
DELIMITER ;
