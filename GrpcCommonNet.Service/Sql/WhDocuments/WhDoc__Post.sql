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
END