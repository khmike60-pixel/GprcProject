-- 83. Остатки: документ задним числом не меняет текущие остатки и у товара,
--     которого на этом складе или месте на подтверждённую дату не было.
--     * WhDoc__Post — для такой операции добавляет в wh_balance_register запись
--       с нулём на единую дату реестра.
--     * WhStock__ConfirmedAt (новая) — единая дата реестра; заменяет
--       WhStock__IsConfirmed, та удаляется.
--     * WhDoc__CheckStock, WhDoc_CheckExecute — по единой дате.
--     * WhStock_Transfer — порядок блокировок, как при проведении документа.
--     Последний шаг добавляет нулевые записи документам, проведённым задним
--     числом после переноса до этого скрипта. Пока реестр пуст, он ничего не делает.
--     Выполнять после 82. Таблицы и триггеры не меняются. Можно повторять.

DROP FUNCTION IF EXISTS hubtrade.WhStock__ConfirmedAt;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`WhStock__ConfirmedAt`() RETURNS datetime
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: момент подтверждённых остатков — единый для всего реестра
-- (wh_balance_register). NULL — остатки не подтверждались.
--   Операция не позже этого момента текущие остатки не меняет.
--   Запись читается с блокировкой: пока документ проводится, перенос
--   остатков (WhStock_Transfer) ждёт, и дата под ним не сменится.
-- Используется: WhDoc__Post, WhDoc__CheckStock, WhDoc_CheckExecute
-- ---------------------------------------------------------------------
  DECLARE v_dt DATETIME DEFAULT NULL;
  DECLARE CONTINUE HANDLER FOR NOT FOUND BEGIN END;

  SELECT b.BalanceReg_DateTime INTO v_dt
    FROM hubtrade.wh_balance_register b
   ORDER BY b.BalanceReg_Id
   LIMIT 1
     FOR SHARE;
  RETURN v_dt;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhDoc__CheckStock;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc__CheckStock`(
  IN p_doc_id INT,
  IN p_date   DATETIME,     -- дата проведения
  IN p_posted TINYINT)      -- 1 — операции документа уже записаны
begin
-- ---------------------------------------------------------------------
-- Служебная: хватает ли наличия на складе-отправителе. Нехватка — ошибка.
--   Проверяются два момента — дата проведения и сейчас: при проведении
--   задним числом товар мог уйти позже.
--   Дата проведения не позже подтверждённых остатков (WhStock__ConfirmedAt) —
--     не проверяется: текущие остатки такой документ не меняет.
--   Место отбора здесь не проверяется (предупреждает WhDoc_CheckExecute).
-- Используется: WhDoc__Post, WhDoc__OnStatus (отгрузка на другой склад)
-- ---------------------------------------------------------------------
  DECLARE v_warehouse INT;
  DECLARE v_confirmed TINYINT DEFAULT IFNULL(p_date <= hubtrade.WhStock__ConfirmedAt(), 0);
  DECLARE v_msg       VARCHAR(500);

  SELECT r.LocationFrom_Id INTO v_warehouse FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_doc_id;
  IF v_warehouse IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указан склад отправителя: провести документ нельзя';
  END IF;
  -- одновременное проведение по одному складу — по очереди
  SELECT l.location_id INTO v_warehouse FROM global_db.locations l WHERE l.location_id = v_warehouse FOR UPDATE;

  SET v_msg = (
    SELECT CONCAT('Не хватает товара «', LEFT(IFNULL(g.MCode, g.MGoodGroupId), 40), '»: нужно ',
                  CAST(x.Need AS CHAR), ', есть ', CAST(x.Available AS CHAR))
      FROM (SELECT n.MGoodGroupId, n.Need,
                   LEAST(hubtrade.WhStock__Qty(v_warehouse, n.MGoodGroupId, p_date),
                         hubtrade.WhStock__Qty(v_warehouse, n.MGoodGroupId, NOW()))
                   + IF(p_posted = 1, n.Need, 0) AS Available
              FROM (SELECT l.MGoodGroupId, SUM(l.WhDocLine_Qty) AS Need
                      FROM hubtrade.wh_document_lines l
                     WHERE l.WhDocument_Id = p_doc_id
                       AND v_confirmed = 0
                     GROUP BY l.MGoodGroupId) n) x
      JOIN global_db.rfr_goods_tree g ON g.MGoodGroupId = x.MGoodGroupId
     WHERE x.Available < x.Need
       AND IFNULL(g.IsService, 0) = 0
     ORDER BY g.MCode
     LIMIT 1);
  IF v_msg IS NOT NULL THEN
    SET v_msg = LEFT(v_msg, 128);
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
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
--     CONFIRMED   — дата документа не позже подтверждённых остатков: текущие
--                   остатки он не изменит, нехватка не проверяется;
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
  DECLARE v_reg_dt   DATETIME DEFAULT hubtrade.WhStock__ConfirmedAt();
  DECLARE v_confirmed TINYINT;

  SELECT r.DocumentType_Id, r.LocationFrom_Id, r.LocationTo_Id, r.Basis_Id, IFNULL(d.WhDocument_DateFact, v_date), s.DocumentStatus_Code
    INTO v_type, v_loc_from, v_loc_to, v_basis, v_date, v_code
    FROM hubtrade.doc_registry r
    JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE r.Doc_Id = p_doc_id;
  SET v_confirmed = IFNULL(v_date <= v_reg_dt, 0);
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
                      FROM hubtrade.wh_document_lines l
                     WHERE l.WhDocument_Id = p_doc_id
                       AND v_confirmed = 0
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
                      FROM hubtrade.wh_document_lines l
                     WHERE l.WhDocument_Id = p_doc_id
                       AND v_confirmed = 0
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
                       AND v_confirmed = 0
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

  -- документ задним числом: остаток уже подтверждён на более позднюю дату
  IF v_confirmed = 1 AND (v_out = 1 OR v_in = 1) THEN
    INSERT INTO tmp_wh_check VALUES (0, 'CONFIRMED', 0, NULL, NULL, NULL);
  END IF;

  SELECT c.Is_Error, c.Check_Code, c.MGoodGroupId, g.MCode AS Good_Name, c.Need_Qty, c.Stock_Qty,
         CASE c.Check_Code
           WHEN 'CONFIRMED'   THEN CONCAT('Остатки подтверждены на ', DATE_FORMAT(v_reg_dt, '%d.%m.%Y'), ', а документ от ', DATE_FORMAT(v_date, '%d.%m.%Y'),
                                          ': текущие остатки он не изменит, изменятся только остатки до его даты')
           WHEN 'NO_STOCK'    THEN CONCAT('«', IFNULL(g.MCode, ''), '»: не хватает наличия — нужно ', c.Need_Qty, ', есть ', c.Stock_Qty)
           WHEN 'RESERVED'    THEN CONCAT('«', IFNULL(g.MCode, ''), '»: задевается чужая бронь — нужно ', c.Need_Qty, ', свободно ', c.Stock_Qty)
           WHEN 'PLACE_SHORT' THEN CONCAT('«', IFNULL(g.MCode, ''), '»: на месте «', p.location_name, '» числится ', c.Stock_Qty, ', нужно ', c.Need_Qty)
           ELSE CONCAT('«', IFNULL(g.MCode, ''), '»: не указано место хранения')
         END AS Message
    FROM tmp_wh_check c
    LEFT JOIN global_db.rfr_goods_tree g ON g.MGoodGroupId = c.MGoodGroupId
    LEFT JOIN global_db.locations p ON p.location_id = c.Place_Id
   WHERE IFNULL(g.IsService, 0) = 0
   ORDER BY c.Is_Error DESC, c.Check_Code, g.MCode;

  DROP TEMPORARY TABLE IF EXISTS tmp_wh_check;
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
--   * Дата операции не позже подтверждённых остатков, а записи об этом товаре
--     на этом узле в wh_balance_register нет — добавляется запись с нулём на
--     единую дату реестра: до неё товара там не было. Поэтому документ задним
--     числом меняет остатки только до своей даты. При откате запись остаётся.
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
  DECLARE v_reg_dt   DATETIME DEFAULT hubtrade.WhStock__ConfirmedAt();     -- до операций: перенос остатков ждёт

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

      IF v_date <= v_reg_dt THEN
        INSERT INTO hubtrade.wh_balance_register
               (Location_Id, MGoodGroupId, BalanceReg_DateTime, BalanceReg_Qty, BalanceReg_Sum, BalanceReg_Comment,
                create_at, create_by, create_userid)
        SELECT DISTINCT o.Location_Id, o.MGoodGroupId, v_reg_dt, 0, 0, CONCAT('Документ задним числом, Id ', p_doc_id),
               NOW(), p_user_by, NULLIF(p_user_id, 0)
          FROM hubtrade.wh_operations o
         WHERE o.Doc_Id = p_doc_id AND o.Operation_Qty <> 0
           AND NOT EXISTS (SELECT 1 FROM hubtrade.wh_balance_register b
                            WHERE b.Location_Id = o.Location_Id AND b.MGoodGroupId = o.MGoodGroupId)
            ON DUPLICATE KEY UPDATE BalanceReg_Qty = hubtrade.wh_balance_register.BalanceReg_Qty;   -- уже добавил другой документ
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

DROP PROCEDURE IF EXISTS hubtrade.WhStock_Transfer;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhStock_Transfer`(
  IN p_date    DATE,             -- день, на конец которого подтверждаются остатки
  IN p_user_id INT,
  IN p_user_by VARCHAR(50))
    MODIFIES SQL DATA
begin
-- =====================================================================
-- Перенос остатков: подтверждённые остатки (wh_balance_register) всех
-- складов и мест — на конец дня p_date (23:59:59).
--   * Остаток рассчитывается от прежнего подтверждённого, вперёд или назад
--     (WhStock__NodeQty). Записываются и нулевые.
--   * Прежние записи реестра удаляются, операции остаются.
--   * Записи нет у товара, которого до этой даты в месте не было. Если он
--     появится задним числом, нулевую запись добавит WhDoc__Post.
--   * Сумма (BalanceReg_Sum) не переносится: правила сумм ещё не заданы.
--   * Бронь не переносится: она считается из операций.
--   * День — только прошедший: операции текущего ещё не закончены.
--   * Одна транзакция; проведение документов на это время ждёт. Второй
--     одновременный перенос — ошибка.
-- Результат: Confirmed_At, Previous_At (NULL — не было), Row_Count,
--   Negative_Count (отрицательных).
-- Зависит от: WhStock__NodeQty
-- Используется: WhDocumentRepository.TransferStockAsync
-- =====================================================================
  DECLARE v_dt    DATETIME DEFAULT CAST(CONCAT(p_date, ' 23:59:59') AS DATETIME);
  DECLARE v_old   DATETIME DEFAULT NULL;
  DECLARE v_dummy BIGINT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    DO RELEASE_LOCK('hubtrade.WhStock_Transfer');
    RESIGNAL;
  END;

  IF p_date IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указана дата переноса остатков';
  END IF;
  IF v_dt >= NOW() THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Перенести остатки можно только на прошедший день';
  END IF;
  IF IFNULL(GET_LOCK('hubtrade.WhStock_Transfer', 0), 0) <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Остатки уже переносит другой пользователь';
  END IF;

  START TRANSACTION;
  -- сначала реестр, затем операции — в том же порядке, что и WhDoc__Post;
  -- операции не меняются, пока считаются остатки
  SELECT MAX(b.BalanceReg_DateTime) INTO v_old FROM hubtrade.wh_balance_register b FOR UPDATE;
  SELECT COUNT(o.Operation_Qty) INTO v_dummy FROM hubtrade.wh_operations o FOR SHARE;

  DROP TEMPORARY TABLE IF EXISTS tmp_wh_transfer;
  CREATE TEMPORARY TABLE tmp_wh_transfer (
    Location_Id  INT NOT NULL,
    MGoodGroupId INT NOT NULL,
    Qty          DECIMAL(20,2) NOT NULL,
    PRIMARY KEY (Location_Id, MGoodGroupId));
  INSERT INTO tmp_wh_transfer (Location_Id, MGoodGroupId, Qty)
  SELECT k.Location_Id, k.MGoodGroupId, hubtrade.WhStock__NodeQty(k.Location_Id, k.MGoodGroupId, v_dt)
    FROM (SELECT o.Location_Id, o.MGoodGroupId
            FROM hubtrade.wh_operations o
           WHERE o.Operation_Qty <> 0 AND o.Operation_DateTime <= v_dt
           UNION
          SELECT b.Location_Id, b.MGoodGroupId FROM hubtrade.wh_balance_register b) k;

  DELETE FROM hubtrade.wh_balance_register;
  INSERT INTO hubtrade.wh_balance_register
         (Location_Id, MGoodGroupId, BalanceReg_DateTime, BalanceReg_Qty, BalanceReg_Comment, create_at, create_by, create_userid)
  SELECT t.Location_Id, t.MGoodGroupId, v_dt, t.Qty,
         IF(v_old IS NULL, 'Перенос остатков', CONCAT('Перенос остатков с ', DATE_FORMAT(v_old, '%d.%m.%Y'))),
         NOW(), p_user_by, NULLIF(p_user_id, 0)
    FROM tmp_wh_transfer t;
  COMMIT;
  DO RELEASE_LOCK('hubtrade.WhStock_Transfer');

  SELECT v_dt AS Confirmed_At, v_old AS Previous_At, COUNT(*) AS Row_Count, IFNULL(SUM(t.Qty < 0), 0) AS Negative_Count
    FROM tmp_wh_transfer t;
  DROP TEMPORARY TABLE IF EXISTS tmp_wh_transfer;
END$$
DELIMITER ;

DROP FUNCTION IF EXISTS hubtrade.WhStock__IsConfirmed;

INSERT INTO hubtrade.wh_balance_register
       (Location_Id, MGoodGroupId, BalanceReg_DateTime, BalanceReg_Qty, BalanceReg_Sum, BalanceReg_Comment, create_at)
SELECT DISTINCT o.Location_Id, o.MGoodGroupId, d.dt, 0, 0, 'Документ задним числом', NOW()
  FROM hubtrade.wh_operations o
  JOIN (SELECT MAX(b.BalanceReg_DateTime) AS dt FROM hubtrade.wh_balance_register b) d ON o.Operation_DateTime <= d.dt
  LEFT JOIN hubtrade.wh_balance_register x ON x.Location_Id = o.Location_Id AND x.MGoodGroupId = o.MGoodGroupId
 WHERE o.Operation_Qty <> 0 AND x.BalanceReg_Id IS NULL;

-- Проверка: должно быть 5, 0 и 0
SELECT (SELECT COUNT(*) FROM information_schema.ROUTINES
         WHERE ROUTINE_SCHEMA = 'hubtrade'
           AND ROUTINE_NAME IN ('WhStock__ConfirmedAt', 'WhDoc__CheckStock', 'WhDoc_CheckExecute', 'WhDoc__Post', 'WhStock_Transfer')) AS routines_ready,
       (SELECT COUNT(*) FROM information_schema.ROUTINES
         WHERE ROUTINE_SCHEMA = 'hubtrade' AND ROUTINE_NAME = 'WhStock__IsConfirmed') AS old_left,
       (SELECT COUNT(*) FROM hubtrade.wh_operations o
         WHERE o.Operation_Qty <> 0
           AND o.Operation_DateTime <= (SELECT MAX(b.BalanceReg_DateTime) FROM hubtrade.wh_balance_register b)
           AND NOT EXISTS (SELECT 1 FROM hubtrade.wh_balance_register b
                            WHERE b.Location_Id = o.Location_Id AND b.MGoodGroupId = o.MGoodGroupId)) AS without_record;
