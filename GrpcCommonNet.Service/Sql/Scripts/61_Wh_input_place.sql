-- =====================================================================
-- 61. Место приёмки обязательно: поступление, приём с другого склада,
--     оприходование
-- ---------------------------------------------------------------------
-- Выполнять после 59. Триггеры и таблицы не меняются.
--   * Документ вышел из черновика (приём с другого склада — создан) — в
--     строках без места приёмки ставится склад получателя.
--   * Место, очищенное после черновика, заменяется складом получателя.
--   * С пустым местом приёмки документ не исполняется.
--   Изменены: WhDoc__CheckLinePlaces, WhDocLine_Update, WhDoc__Post,
--   WhDoc__CreateTransferIn, WhDoc__OnStatus, WhDoc_CheckExecute.
--   Данные: склад получателя в строках таких документов не в черновике, где
--   место пустое. Остатки не меняются.
-- Скрипт можно выполнить повторно.
-- =====================================================================
SET NAMES utf8mb4;
SET @old_mode = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES';

DROP PROCEDURE IF EXISTS hubtrade.WhDoc__CheckLinePlaces;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc__CheckLinePlaces`(
  IN p_document_id   INT,
  IN p_place_from_id INT,      -- место отбора; NULL — не проверяется
  IN p_place_to_id   INT)      -- место приёмки; NULL — не проверяется
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: проверка мест хранения строки складского документа.
--   * Место отбора — место хранения (тип 3) склада-отправителя документа
--     (LocationFrom_Id), место приёмки — склада-получателя (LocationTo_Id)
--     или сам этот склад (в ордерах приёма подставляется, если место не
--     указано).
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
    SELECT r.LocationFrom_Id, r.LocationTo_Id INTO v_loc_from, v_loc_to
      FROM hubtrade.doc_registry r
     WHERE r.Doc_Id = p_document_id;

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

    IF p_place_to_id IS NOT NULL AND NOT (p_place_to_id <=> v_loc_to) THEN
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

DROP PROCEDURE IF EXISTS hubtrade.WhDocLine_Update;
DELIMITER $$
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
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhDoc__Post;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc__Post`(
  IN p_doc_id  INT,
  IN p_check   TINYINT,      -- 1 — проверить наличие (проводит пользователь)
  IN p_user_id INT,
  IN p_user_by VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Служебная: приводит операции документа (wh_operations) в соответствие с
-- его статусом. Операция меняет либо наличие (Operation_Qty), либо бронь
-- (Reserve_Qty).
-- Наличие — только в EXECUTED:
--   * Расход со склада-отправителя: отгрузка, отгрузка на другой склад,
--     списание. Приход на склад-получатель: поступление, приём с другого
--     склада, оприходование. Перемещение внутри склада — расход с одного
--     места и приход на другое.
--   * Узел — место хранения строки, а если не указано — склад.
--   * Поступление, приём с другого склада и оприходование с пустым местом
--     приёмки в строке пользователь провести не может (услуги не проверяются).
--   * Дата операции — фактическая дата документа (WhDocument_DateFact, её
--     указывают в ордере на отгрузку и на поступление), а если не указана —
--     дата статуса EXECUTED.
-- Бронь — на складе-отправителе, две операции на строку: + начало, - окончание
-- (окончания ещё нет — только начало; оно не раньше окончания — ни одной):
--   * Заявка на бронь. Начало — дата статуса EXECUTED, но не раньше начала
--     срока. Окончание — день после срока, а если бронь снята раньше:
--     отгрузкой из неё — дата отгрузки, отменой — дата отмены. Окончание
--     срока пишется сразу, датой в будущем: до неё остатки его не учитывают.
--   * Отгрузка на другой склад: с подтверждения до приёма, отказа или отмены.
--   * У документа в DRAFT операций нет.
-- Акт инвентаризации, услуги и нулевые количества операций не дают.
-- Для документа не складского вида ничего не делает.
--   * Своей транзакции нет.
-- Используется: WhDoc__OnStatus, Doc_RevertStatus
-- ---------------------------------------------------------------------
  DECLARE v_type     INT;
  DECLARE v_base     VARCHAR(100);
  DECLARE v_code     VARCHAR(30);
  DECLARE v_date     DATETIME;
  DECLARE v_loc_from INT;
  DECLARE v_loc_to   INT;
  DECLARE v_out      TINYINT DEFAULT 0;
  DECLARE v_in       TINYINT DEFAULT 0;
  DECLARE v_move     TINYINT DEFAULT 0;
  DECLARE v_active   VARCHAR(30);        -- категории статусов, в которых товар занят
  DECLARE v_start_id INT;
  DECLARE v_start    DATETIME;
  DECLARE v_end      DATETIME;
  DECLARE v_ship     DATETIME;

  SELECT r.DocumentType_Id, s.DocumentStatus_Code, IFNULL(d.WhDocument_DateFact, r.Status_Date), r.LocationFrom_Id, r.LocationTo_Id
    INTO v_type, v_code, v_date, v_loc_from, v_loc_to
    FROM hubtrade.doc_registry r
    JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE r.Doc_Id = p_doc_id;

  IF v_type IS NOT NULL THEN
    DELETE FROM hubtrade.wh_operations WHERE Doc_Id = p_doc_id;
    SET v_base = hubtrade.WhDoc__BaseCode(v_type);

    IF v_code = 'EXECUTED' THEN
      SET v_move = IFNULL(v_base = 'Order_Move', 0);
      SET v_out  = IFNULL(v_base IN ('Request_Shipment', 'Order_TransferOut', 'Order_WriteOff', 'Order_Move'), 0);
      SET v_in   = IFNULL(v_base IN ('Request_Input', 'Order_TransferIn', 'Order_Surplus', 'Order_Move'), 0);

      IF v_out = 1 AND v_loc_from IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указан склад отправителя: провести документ нельзя';
      END IF;
      IF v_in = 1 AND v_loc_to IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указан склад получателя: провести документ нельзя';
      END IF;
      IF p_check = 1 AND v_base IN ('Request_Input', 'Order_TransferIn', 'Order_Surplus')
         AND EXISTS (SELECT 1 FROM hubtrade.wh_document_lines l
                       JOIN global_db.rfr_goods_tree g ON g.MGoodGroupId = l.MGoodGroupId
                      WHERE l.WhDocument_Id = p_doc_id AND l.PlaceTo_Id IS NULL AND IFNULL(g.IsService, 0) = 0) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не во всех строках указано место приёмки: исполнить документ нельзя';
      END IF;
      IF v_move = 1 AND v_loc_from <> v_loc_to THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Перемещение внутри склада: склад должен быть один';
      END IF;
      IF v_move = 1 AND EXISTS (SELECT 1 FROM hubtrade.wh_document_lines l
                                 WHERE l.WhDocument_Id = p_doc_id
                                   AND IFNULL(l.PlaceFrom_Id, v_loc_from) = IFNULL(l.PlaceTo_Id, v_loc_to)) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Перемещение внутри склада: в каждой строке укажите разные места «откуда» и «куда»';
      END IF;

      -- одновременное проведение по одному складу — по очереди; до записи операций,
      -- иначе два проведения блокируют друг друга
      IF v_out = 1 THEN
        SELECT l.location_id INTO v_loc_from FROM global_db.locations l WHERE l.location_id = v_loc_from FOR UPDATE;
      END IF;

      IF v_out = 1 THEN
        INSERT INTO hubtrade.wh_operations
               (Doc_Id, WhDocLine_Id, Location_Id, MGoodGroupId, Operation_DateTime, Operation_Qty,
                create_at, create_by, create_userid)
        SELECT p_doc_id, l.WhDocLine_Id, IFNULL(l.PlaceFrom_Id, v_loc_from), l.MGoodGroupId, v_date, -l.WhDocLine_Qty,
               NOW(), p_user_by, NULLIF(p_user_id, 0)
          FROM hubtrade.wh_document_lines l
          JOIN global_db.rfr_goods_tree g ON g.MGoodGroupId = l.MGoodGroupId
         WHERE l.WhDocument_Id = p_doc_id AND l.WhDocLine_Qty <> 0 AND IFNULL(g.IsService, 0) = 0;
      END IF;
      IF v_in = 1 THEN
        INSERT INTO hubtrade.wh_operations
               (Doc_Id, WhDocLine_Id, Location_Id, MGoodGroupId, Operation_DateTime, Operation_Qty,
                create_at, create_by, create_userid)
        SELECT p_doc_id, l.WhDocLine_Id, IFNULL(l.PlaceTo_Id, v_loc_to), l.MGoodGroupId, v_date, l.WhDocLine_Qty,
               NOW(), p_user_by, NULLIF(p_user_id, 0)
          FROM hubtrade.wh_document_lines l
          JOIN global_db.rfr_goods_tree g ON g.MGoodGroupId = l.MGoodGroupId
         WHERE l.WhDocument_Id = p_doc_id AND l.WhDocLine_Qty <> 0 AND IFNULL(g.IsService, 0) = 0;
      END IF;

      IF p_check = 1 AND v_out = 1 AND v_move = 0 THEN
        CALL hubtrade.WhDoc__CheckStock(p_doc_id, v_date, 1);
      END IF;
    END IF;

    -- бронь
    SET v_active = CASE v_base WHEN 'Request_Reserve' THEN 'EXECUTED'
                               WHEN 'Order_TransferOut' THEN 'CONFIRMED,INPROCESS' END;
    IF v_active IS NOT NULL AND v_code <> 'DRAFT' AND v_loc_from IS NOT NULL THEN
      -- последний вход в занятое состояние и выход из него — по истории
      SELECT MAX(h.History_Id) INTO v_start_id
        FROM hubtrade.document_status_history h
        JOIN hubtrade.documentstatuses t ON t.DocumentStatus_Id = h.To_Status_Id
        LEFT JOIN hubtrade.documentstatuses f ON f.DocumentStatus_Id = h.From_Status_Id
       WHERE h.Doc_Id = p_doc_id
         AND FIND_IN_SET(t.DocumentStatus_Code, v_active) > 0
         AND FIND_IN_SET(IFNULL(f.DocumentStatus_Code, ''), v_active) = 0;
      SET v_start = (SELECT h.Status_Date FROM hubtrade.document_status_history h WHERE h.History_Id = v_start_id);
      SET v_end   = (SELECT h.Status_Date
                       FROM hubtrade.document_status_history h
                       JOIN hubtrade.documentstatuses t ON t.DocumentStatus_Id = h.To_Status_Id
                      WHERE h.Doc_Id = p_doc_id AND h.History_Id > v_start_id
                        AND FIND_IN_SET(t.DocumentStatus_Code, v_active) = 0
                      ORDER BY h.History_Id
                      LIMIT 1);

      IF v_base = 'Request_Reserve' THEN
        -- отгрузка из брони: по статусу, а не по операциям — при откате они удаляются позже
        SELECT MIN(IFNULL(d.WhDocument_DateFact, r.Status_Date)) INTO v_ship
          FROM hubtrade.doc_registry r
          JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
          JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
         WHERE r.Basis_Id = p_doc_id
           AND s.DocumentStatus_Code = 'EXECUTED'
           AND hubtrade.WhDoc__BaseCode(r.DocumentType_Id) = 'Request_Shipment';
        SET v_end = IFNULL(v_ship, v_end);
        SELECT GREATEST(v_start, IFNULL(CAST(d.Reserve_Date_From AS DATETIME), v_start)),
               LEAST(IFNULL(v_end, CAST(d.Reserve_Date_To + INTERVAL 1 DAY AS DATETIME)),
                     IFNULL(CAST(d.Reserve_Date_To + INTERVAL 1 DAY AS DATETIME), v_end))
          INTO v_start, v_end
          FROM hubtrade.wh_documents d WHERE d.WhDocument_Id = p_doc_id;
      END IF;

      IF v_start IS NOT NULL AND (v_end IS NULL OR v_end > v_start) THEN
        INSERT INTO hubtrade.wh_operations
               (Doc_Id, WhDocLine_Id, Location_Id, MGoodGroupId, Operation_DateTime, Operation_Qty, Reserve_Qty,
                create_at, create_by, create_userid)
        SELECT p_doc_id, l.WhDocLine_Id, v_loc_from, l.MGoodGroupId, IF(k.n = 1, v_start, v_end), 0,
               IF(k.n = 1, l.WhDocLine_Qty, -l.WhDocLine_Qty), NOW(), p_user_by, NULLIF(p_user_id, 0)
          FROM hubtrade.wh_document_lines l
          JOIN global_db.rfr_goods_tree g ON g.MGoodGroupId = l.MGoodGroupId
          JOIN (SELECT 1 AS n UNION ALL SELECT 2) k ON k.n = 1 OR v_end IS NOT NULL
         WHERE l.WhDocument_Id = p_doc_id AND l.WhDocLine_Qty <> 0 AND IFNULL(g.IsService, 0) = 0;
      END IF;
    END IF;
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhDoc__CreateTransferIn;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc__CreateTransferIn`(
  IN  p_out_id  INT,
  IN  p_date    DATETIME,
  IN  p_user_id INT,
  IN  p_user_by VARCHAR(50),
  OUT p_id      INT)
begin
-- ---------------------------------------------------------------------
-- Служебная: «Прием с другого склада» по подтверждённой «Отгрузке на
-- другой склад» p_out_id.
--   * Копия шапки и строк (с местами хранения; место приёмки не указано —
--     склад получателя), Basis_Id = отгрузка, сразу
--     в базовом CONFIRMED с датой подтверждения отгрузки (история: создание
--     системой); итоги — по строкам; выдаются ордера типа, если есть.
--   * У отгрузки может быть одна ожидающая (категория CONFIRMED) приемка.
--   * Своей транзакции нет.
-- Используется: WhDoc__OnStatus
-- ---------------------------------------------------------------------
  DECLARE v_in_type INT;
  DECLARE v_status  INT;

  SELECT t.DocumentType_Id INTO v_in_type
    FROM hubtrade.documenttypes t WHERE t.DocumentType_Code = 'Order_TransferIn';
  IF v_in_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Нет типа документа Order_TransferIn';
  END IF;
  SET v_status = hubtrade.Doc__BaseStatusId(v_in_type, 'CONFIRMED');

  IF EXISTS (SELECT 1 FROM hubtrade.doc_registry r
               JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
              WHERE r.Basis_Id = p_out_id AND r.DocumentType_Id = v_in_type
                AND s.DocumentStatus_Code = 'CONFIRMED') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'По отгрузке уже есть приемка, ожидающая исполнения';
  END IF;

  INSERT INTO hubtrade.doc_registry
         (DocumentType_Id, Doc_Number, Doc_Date, Contract_Id, Basis_Id,
          ContragentFrom_Id, ContragentTo_Id, LocationFrom_Id, LocationTo_Id, CurrencyId,
          DocumentStatus_Id, Status_Date, create_at, create_by, create_userid)
  SELECT v_in_type, r.Doc_Number, r.Doc_Date, r.Contract_Id, r.Doc_Id,
         r.ContragentFrom_Id, r.ContragentTo_Id, r.LocationFrom_Id, r.LocationTo_Id, r.CurrencyId,
         v_status, p_date, NOW(), p_user_by, NULLIF(p_user_id, 0)
    FROM hubtrade.doc_registry r
   WHERE r.Doc_Id = p_out_id;
  SET p_id = LAST_INSERT_ID();

  INSERT INTO hubtrade.document_status_history
         (Doc_Id, View_Type_Id, From_Status_Id, To_Status_Id, Status_Date, Is_System, create_at, create_by, create_userid)
  VALUES (p_id, v_in_type, NULL, v_status, p_date, 1, NOW(), p_user_by, NULLIF(p_user_id, 0));

  INSERT INTO hubtrade.wh_documents
         (WhDocument_Id, WhDocument_DatePlan, Reserve_Date_From, Reserve_Date_To,
          ViaContragent_Id, IsOwnTransfer, Request_Id, WhDocument_Comment)
  SELECT p_id, d.WhDocument_DatePlan, NULL, NULL,
         d.ViaContragent_Id, d.IsOwnTransfer, NULL, d.WhDocument_Comment
    FROM hubtrade.wh_documents d
   WHERE d.WhDocument_Id = p_out_id;

  INSERT INTO hubtrade.wh_document_lines
         (WhDocument_Id, WhDocLine_Order, MGoodGroupId, WhDocLine_Name, UnitId,
          WhDocLine_Qty, WhDocLine_Price, WhDocLine_Amount, WhDocLine_VatPrc,
          WhDocLine_SumVat, WhDocLine_Sum, WhDocLine_Comment, PlaceFrom_Id, PlaceTo_Id,
          create_at, create_by, create_userid)
  SELECT p_id, l.WhDocLine_Order, l.MGoodGroupId, l.WhDocLine_Name, l.UnitId,
         l.WhDocLine_Qty, l.WhDocLine_Price, l.WhDocLine_Amount, l.WhDocLine_VatPrc,
         l.WhDocLine_SumVat, l.WhDocLine_Sum, l.WhDocLine_Comment, l.PlaceFrom_Id, IFNULL(l.PlaceTo_Id, r.LocationTo_Id),
         NOW(), p_user_by, NULLIF(p_user_id, 0)
    FROM hubtrade.wh_document_lines l
    JOIN hubtrade.doc_registry r ON r.Doc_Id = l.WhDocument_Id
   WHERE l.WhDocument_Id = p_out_id
   ORDER BY l.WhDocLine_Order, l.WhDocLine_Id;

  CALL hubtrade.WhDoc__RecalcSums(p_id);
  CALL hubtrade.Doc__SyncViews(p_id, NULL, 'CONFIRMED', p_date, p_user_id, p_user_by);
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhDoc__OnStatus;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc__OnStatus`(
  IN p_doc_id      INT,
  IN p_type_id     INT,
  IN p_from_status INT,
  IN p_to_status   INT,
  IN p_date        DATETIME,
  IN p_reason      TEXT,
  IN p_is_revert   TINYINT,
  IN p_user_id     INT,
  IN p_user_by     VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Обработчик смены статуса складского документа (вид WH).
--   * Ордера (представления): Doc__SyncViews — выдача при DRAFT → CONFIRMED,
--     снятие при возврате в DRAFT (и при откате в DRAFT).
--   * Поступление или оприходование вышло из черновика: в строках без места
--     приёмки ставится склад получателя (у приёма с другого склада — при
--     создании, WhDoc__CreateTransferIn).
--   * Операции (wh_operations): WhDoc__Post — наличие и бронь по статусу
--     документа; при проведении пользователем проверяется наличие.
--   * Возврат в DRAFT (и откат в него): фактическая дата очищается — ордер
--     снят, при новой выдаче её указывают заново.
--   * Только при смене статуса пользователем (не при откате: связанные
--     документы откатывает Doc_RevertStatus):
--     - «Отгрузка на другой склад» в CONFIRMED (из DRAFT) — создаётся
--       «Прием с другого склада» (WhDoc__CreateTransferIn);
--     - «Отгрузка на другой склад» из категории CONFIRMED в DRAFT /
--       CANCELLED — ожидающая приемка → CANCELLED (системой);
--     - «Прием с другого склада» в EXECUTED / REJECTED — отгрузка-основание
--       → тот же базовый статус (системой, с той же датой и причиной), и её
--       операции (без проверки наличия: товар уже отправлен);
--     - «Отгрузка на другой склад» в CONFIRMED — проверяется наличие;
--     - отгрузка в EXECUTED, созданная из брони (Basis_Id), — бронь целиком
--       → CANCELLED (системой, с причиной). Дата — не раньше даты брони.
-- Используется: Doc__OnStatus
-- ---------------------------------------------------------------------
  DECLARE v_type_code VARCHAR(100);
  DECLARE v_from_code VARCHAR(30);
  DECLARE v_to_code   VARCHAR(30);
  DECLARE v_basis_id  INT;
  DECLARE v_basis_type INT;
  DECLARE v_in_type   INT;
  DECLARE v_in_id     INT;
  DECLARE v_target    INT;
  DECLARE v_basis_code VARCHAR(30);
  DECLARE v_basis_date DATETIME;
  DECLARE v_number    VARCHAR(255);

  SET v_type_code = hubtrade.WhDoc__BaseCode(p_type_id);
  SELECT s.DocumentStatus_Code INTO v_from_code FROM hubtrade.documentstatuses s WHERE s.DocumentStatus_Id = p_from_status;
  SELECT s.DocumentStatus_Code INTO v_to_code   FROM hubtrade.documentstatuses s WHERE s.DocumentStatus_Id = p_to_status;

  CALL hubtrade.Doc__SyncViews(p_doc_id, v_from_code, v_to_code, p_date, p_user_id, p_user_by);

  IF v_to_code = 'DRAFT' THEN
    UPDATE hubtrade.wh_documents d SET d.WhDocument_DateFact = NULL
     WHERE d.WhDocument_Id = p_doc_id AND d.WhDocument_DateFact IS NOT NULL;
  END IF;

  IF IFNULL(p_is_revert, 0) = 0 AND v_type_code IN ('Request_Input', 'Order_TransferIn', 'Order_Surplus')
     AND v_from_code = 'DRAFT' AND v_to_code IN ('CONFIRMED', 'INPROCESS', 'EXECUTED') THEN
    UPDATE hubtrade.wh_document_lines l
      JOIN hubtrade.doc_registry r ON r.Doc_Id = l.WhDocument_Id
       SET l.PlaceTo_Id = r.LocationTo_Id
     WHERE l.WhDocument_Id = p_doc_id AND l.PlaceTo_Id IS NULL;
  END IF;

  CALL hubtrade.WhDoc__Post(p_doc_id, IF(IFNULL(p_is_revert, 0) = 0, 1, 0), p_user_id, p_user_by);

  IF IFNULL(p_is_revert, 0) = 0 THEN
    IF v_type_code = 'Order_TransferOut' THEN
      IF v_to_code = 'CONFIRMED' AND v_from_code = 'DRAFT' THEN
        CALL hubtrade.WhDoc__CheckStock(p_doc_id, p_date, 0);
        CALL hubtrade.WhDoc__CreateTransferIn(p_doc_id, p_date, p_user_id, p_user_by, v_in_id);
      ELSEIF v_from_code = 'CONFIRMED' AND v_to_code IN ('DRAFT', 'CANCELLED') THEN
        SELECT t.DocumentType_Id INTO v_in_type
          FROM hubtrade.documenttypes t WHERE t.DocumentType_Code = 'Order_TransferIn';
        SELECT MIN(r.Doc_Id) INTO v_in_id
          FROM hubtrade.doc_registry r
          JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
         WHERE r.Basis_Id = p_doc_id AND r.DocumentType_Id = v_in_type AND s.DocumentStatus_Code = 'CONFIRMED';
        IF v_in_id IS NOT NULL THEN
          CALL hubtrade.Doc__ApplyStatus(v_in_id, v_in_type, hubtrade.Doc__BaseStatusId(v_in_type, 'CANCELLED'),
                                         IF(v_to_code = 'DRAFT', NOW(), p_date),     -- дата черновика — дата документа
                                         NULL, 1, p_user_id, p_user_by);
        END IF;
      END IF;
    ELSEIF v_type_code = 'Order_TransferIn' AND v_to_code IN ('EXECUTED', 'REJECTED') THEN
      SELECT r.Basis_Id INTO v_basis_id FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_doc_id;
      IF v_basis_id IS NOT NULL THEN
        SELECT r.DocumentType_Id INTO v_basis_type FROM hubtrade.doc_registry r WHERE r.Doc_Id = v_basis_id;
        SET v_target = hubtrade.Doc__BaseStatusId(v_basis_type, v_to_code);
        CALL hubtrade.Doc__ApplyStatus(v_basis_id, v_basis_type, v_target, p_date, p_reason, 1, p_user_id, p_user_by);
        CALL hubtrade.WhDoc__Post(v_basis_id, 0, p_user_id, p_user_by);
      END IF;
    ELSEIF v_type_code = 'Request_Shipment' AND v_to_code = 'EXECUTED' THEN
      SELECT r.Basis_Id, r.Doc_Number INTO v_basis_id, v_number FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_doc_id;
      IF v_basis_id IS NOT NULL THEN
        SELECT r.DocumentType_Id, s.DocumentStatus_Code, r.Status_Date INTO v_basis_type, v_basis_code, v_basis_date
          FROM hubtrade.doc_registry r
          JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
         WHERE r.Doc_Id = v_basis_id;
        IF v_basis_code = 'EXECUTED' AND hubtrade.WhDoc__BaseCode(v_basis_type) = 'Request_Reserve' THEN
          CALL hubtrade.Doc__ApplyStatus(v_basis_id, v_basis_type, hubtrade.Doc__BaseStatusId(v_basis_type, 'CANCELLED'),
                                         GREATEST(p_date, v_basis_date),
                                         CONCAT('Отгружено по документу № ', IFNULL(v_number, p_doc_id)),
                                         1, p_user_id, p_user_by);
          CALL hubtrade.WhDoc__Post(v_basis_id, 0, p_user_id, p_user_by);      -- окончание брони
        END IF;
      END IF;
    END IF;
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhDoc_CheckExecute;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc_CheckExecute`(
  IN p_doc_id INT,
  IN p_date   DATETIME)      -- дата статуса; NULL — сейчас. Указана фактическая дата — берётся она
begin
-- ---------------------------------------------------------------------
-- Проверка документа перед исполнением (отгрузки на другой склад — перед
-- подтверждением). Ничего не меняет. Вызывать, пока документ не исполнен.
-- Результат — замечания, пусто — замечаний нет:
--   Is_Error 1 — сервер не проведёт документ, 0 — предупреждение;
--   Check_Code:
--     NO_STOCK    — не хватает наличия на складе (ошибка);
--     RESERVED    — задевается чужая бронь или непринятая отгрузка;
--     PLACE_SHORT — на месте отбора числится меньше, чем в строке;
--     NO_PLACE    — у склада есть места хранения, а в строке место не указано;
--                   место приёмки обязательно всегда (ошибка), кроме черновика:
--                   при выходе из него ставится склад получателя;
--   MGoodGroupId, Good_Name, Need_Qty, Stock_Qty, Message — текст.
-- Используется: WhDocumentRepository.CheckStatusAsync (форма статусов)
-- ---------------------------------------------------------------------
  DECLARE v_date     DATETIME DEFAULT IFNULL(p_date, NOW());
  DECLARE v_type     INT;
  DECLARE v_base     VARCHAR(100);
  DECLARE v_loc_from INT;
  DECLARE v_loc_to   INT;
  DECLARE v_basis    INT;
  DECLARE v_code     VARCHAR(30);
  DECLARE v_out      TINYINT;
  DECLARE v_in       TINYINT;

  SELECT r.DocumentType_Id, r.LocationFrom_Id, r.LocationTo_Id, r.Basis_Id, IFNULL(d.WhDocument_DateFact, v_date), s.DocumentStatus_Code
    INTO v_type, v_loc_from, v_loc_to, v_basis, v_date, v_code
    FROM hubtrade.doc_registry r
    JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE r.Doc_Id = p_doc_id;
  SET v_base = hubtrade.WhDoc__BaseCode(v_type);
  SET v_out  = IFNULL(v_base IN ('Request_Shipment', 'Order_TransferOut', 'Order_WriteOff', 'Order_Move'), 0);
  SET v_in   = IFNULL(v_base IN ('Request_Input', 'Order_TransferIn', 'Order_Surplus'), 0);

  DROP TEMPORARY TABLE IF EXISTS tmp_wh_check;
  CREATE TEMPORARY TABLE tmp_wh_check (
    Is_Error     TINYINT NOT NULL,
    Check_Code   VARCHAR(20) NOT NULL,
    MGoodGroupId INT NOT NULL,
    Need_Qty     DECIMAL(20,2) NULL,
    Stock_Qty    DECIMAL(20,2) NULL,
    Place_Id     INT NULL);

  IF v_out = 1 AND v_base <> 'Order_Move' AND v_loc_from IS NOT NULL THEN
    INSERT INTO tmp_wh_check
    SELECT 1, 'NO_STOCK', x.MGoodGroupId, x.Need, x.Stock, NULL
      FROM (SELECT n.MGoodGroupId, n.Need,
                   LEAST(hubtrade.WhStock__Qty(v_loc_from, n.MGoodGroupId, v_date),
                         hubtrade.WhStock__Qty(v_loc_from, n.MGoodGroupId, NOW())) AS Stock
              FROM (SELECT l.MGoodGroupId, SUM(l.WhDocLine_Qty) AS Need
                      FROM hubtrade.wh_document_lines l WHERE l.WhDocument_Id = p_doc_id
                     GROUP BY l.MGoodGroupId) n) x
     WHERE x.Stock < x.Need;

    -- чужая бронь: своя бронь (основание) и сам документ не учитываются
    INSERT INTO tmp_wh_check
    SELECT 0, 'RESERVED', x.MGoodGroupId, x.Need, x.Free, NULL
      FROM (SELECT n.MGoodGroupId, n.Need,
                   hubtrade.WhStock__Qty(v_loc_from, n.MGoodGroupId, NOW())
                   - hubtrade.WhStock__Reserved(v_loc_from, n.MGoodGroupId, CONCAT_WS(',', p_doc_id, v_basis)) AS Free,
                   hubtrade.WhStock__Qty(v_loc_from, n.MGoodGroupId, NOW()) AS Stock
              FROM (SELECT l.MGoodGroupId, SUM(l.WhDocLine_Qty) AS Need
                      FROM hubtrade.wh_document_lines l WHERE l.WhDocument_Id = p_doc_id
                     GROUP BY l.MGoodGroupId) n) x
     WHERE x.Free < x.Need AND x.Stock >= x.Need;
  END IF;

  IF v_out = 1 THEN
    INSERT INTO tmp_wh_check
    SELECT 0, 'PLACE_SHORT', x.MGoodGroupId, x.Need, x.Stock, x.PlaceFrom_Id
      FROM (SELECT n.MGoodGroupId, n.PlaceFrom_Id, n.Need,
                   hubtrade.WhStock__Qty(n.PlaceFrom_Id, n.MGoodGroupId, v_date) AS Stock
              FROM (SELECT l.MGoodGroupId, l.PlaceFrom_Id, SUM(l.WhDocLine_Qty) AS Need
                      FROM hubtrade.wh_document_lines l
                     WHERE l.WhDocument_Id = p_doc_id AND l.PlaceFrom_Id IS NOT NULL
                     GROUP BY l.MGoodGroupId, l.PlaceFrom_Id) n) x
     WHERE x.Stock < x.Need;
  END IF;

  IF (v_out = 1 AND v_base <> 'Order_Move' AND EXISTS (SELECT 1 FROM global_db.locations p
                               WHERE p.location_type = 3 AND FIND_IN_SET(v_loc_from, p.location_ids) > 0))
     OR (v_in = 1 AND v_code <> 'DRAFT') THEN
    INSERT INTO tmp_wh_check
    SELECT v_in, 'NO_PLACE', l.MGoodGroupId, SUM(l.WhDocLine_Qty), NULL, NULL
      FROM hubtrade.wh_document_lines l
     WHERE l.WhDocument_Id = p_doc_id
       AND IF(v_out = 1, l.PlaceFrom_Id, l.PlaceTo_Id) IS NULL
     GROUP BY l.MGoodGroupId;
  END IF;

  SELECT c.Is_Error, c.Check_Code, c.MGoodGroupId, g.MCode AS Good_Name, c.Need_Qty, c.Stock_Qty,
         CASE c.Check_Code
           WHEN 'NO_STOCK'    THEN CONCAT('«', IFNULL(g.MCode, ''), '»: не хватает наличия — нужно ', c.Need_Qty, ', есть ', c.Stock_Qty)
           WHEN 'RESERVED'    THEN CONCAT('«', IFNULL(g.MCode, ''), '»: задевается чужая бронь — нужно ', c.Need_Qty, ', свободно ', c.Stock_Qty)
           WHEN 'PLACE_SHORT' THEN CONCAT('«', IFNULL(g.MCode, ''), '»: на месте «', p.location_name, '» числится ', c.Stock_Qty, ', нужно ', c.Need_Qty)
           ELSE CONCAT('«', IFNULL(g.MCode, ''), '»: не указано место хранения')
         END AS Message
    FROM tmp_wh_check c
    JOIN global_db.rfr_goods_tree g ON g.MGoodGroupId = c.MGoodGroupId
    LEFT JOIN global_db.locations p ON p.location_id = c.Place_Id
   WHERE IFNULL(g.IsService, 0) = 0
   ORDER BY c.Is_Error DESC, c.Check_Code, g.MCode;

  DROP TEMPORARY TABLE IF EXISTS tmp_wh_check;
END$$
DELIMITER ;

-- ---------------------------------------------------------------------
-- Данные
-- ---------------------------------------------------------------------
START TRANSACTION;
UPDATE hubtrade.wh_document_lines l
  JOIN hubtrade.doc_registry r ON r.Doc_Id = l.WhDocument_Id
  JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   SET l.PlaceTo_Id = r.LocationTo_Id
 WHERE l.PlaceTo_Id IS NULL AND l.WhDocLine_Id > 0
   AND s.DocumentStatus_Code IN ('CONFIRMED', 'INPROCESS', 'EXECUTED')
   AND hubtrade.WhDoc__BaseCode(r.DocumentType_Id) IN ('Request_Input', 'Order_TransferIn', 'Order_Surplus');
COMMIT;

SET SESSION sql_mode = @old_mode;

-- ---------------------------------------------------------------------
-- Проверка (пустым место остаётся, только если в документе нет склада)
-- ---------------------------------------------------------------------
SELECT 'строки приёма без места (не черновики)' AS check_name, COUNT(*) AS must_be_0
  FROM hubtrade.wh_document_lines l
  JOIN hubtrade.doc_registry r ON r.Doc_Id = l.WhDocument_Id
  JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
 WHERE l.PlaceTo_Id IS NULL AND r.LocationTo_Id IS NOT NULL
   AND s.DocumentStatus_Code IN ('CONFIRMED', 'INPROCESS', 'EXECUTED')
   AND hubtrade.WhDoc__BaseCode(r.DocumentType_Id) IN ('Request_Input', 'Order_TransferIn', 'Order_Surplus');
