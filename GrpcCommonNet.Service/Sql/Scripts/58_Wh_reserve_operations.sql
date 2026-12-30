-- =====================================================================
-- 58. Бронь в складских операциях
-- ---------------------------------------------------------------------
-- Выполнять после 56. Включает изменения скрипта 57: его выполнять не нужно
-- (если он уже выполнен — не мешает). Сервер и клиент не меняются.
-- Триггеры не меняются.
--   1. wh_operations.Reserve_Qty — бронь: + поставлена, - снята. Операция
--      меняет либо наличие, либо бронь.
--   2. Изменены: WhDoc__Post, WhDoc__OnStatus, WhStock_Get, WhStock__Qty,
--      WhStock__Reserved.
--   3. Остатки на момент позже текущего не считаются: он заменяется текущим
--      по часам сервера, операции с датой в будущем не учитываются.
--   4. Операции брони для уже существующих документов.
-- Скрипт можно выполнить повторно.
-- =====================================================================
SET NAMES utf8mb4;
SET @old_mode = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES';

-- ---------------------------------------------------------------------
-- 1. Таблица
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS hubtrade.__s58_prepare;
DELIMITER $$
CREATE PROCEDURE hubtrade.__s58_prepare()
begin
  IF NOT EXISTS (SELECT 1 FROM information_schema.COLUMNS
                  WHERE TABLE_SCHEMA = 'hubtrade' AND TABLE_NAME = 'wh_documents'
                    AND COLUMN_NAME = 'WhDocument_DateFact') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Сначала выполните скрипт 56';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.COLUMNS
                  WHERE TABLE_SCHEMA = 'hubtrade' AND TABLE_NAME = 'wh_operations'
                    AND COLUMN_NAME = 'Reserve_Qty') THEN
    ALTER TABLE hubtrade.wh_operations
      MODIFY COLUMN Operation_DateTime DATETIME NOT NULL
        COMMENT 'Дата операции; у окончания срока брони — в будущем',
      MODIFY COLUMN Operation_Qty DECIMAL(20,2) NOT NULL
        COMMENT 'Наличие: приход +, расход -; у операции брони — 0',
      ADD COLUMN Reserve_Qty DECIMAL(20,2) NOT NULL DEFAULT 0
        COMMENT 'Бронь: поставлена +, снята -; у прихода и расхода — 0' AFTER Operation_Qty,
      DROP CHECK ck_whoper_qty,
      ADD CONSTRAINT ck_whoper_qty CHECK ((Operation_Qty = 0) <> (Reserve_Qty = 0)),
      ADD UNIQUE KEY uq_whoper_line_location_reserve (WhDocLine_Id, Location_Id, Reserve_Qty),
      DROP KEY uq_whoper_line_location,
      COMMENT = 'Складские операции: приход, расход и бронь товара по складам и местам хранения';
  END IF;
END$$
DELIMITER ;
CALL hubtrade.__s58_prepare();
DROP PROCEDURE hubtrade.__s58_prepare;

-- ---------------------------------------------------------------------
-- 2. Функции и процедуры
-- ---------------------------------------------------------------------
DROP FUNCTION IF EXISTS hubtrade.WhStock__Qty;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`WhStock__Qty`(
  p_location_id INT,
  p_good_id     INT,
  p_datetime    DATETIME) RETURNS decimal(20,2)
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: наличие товара на момент p_datetime (включительно) на складе
-- или месте вместе со всеми вложенными местами.
--   Узел = последняя запись регистра не позже момента (нет — 0) + операции
--   узла после неё. Итог — сумма по узлам.
--   Момент позже текущего (по часам сервера) заменяется текущим.
-- Используется: WhDoc__CheckStock, WhDoc_CheckExecute
-- ---------------------------------------------------------------------
  DECLARE v_dt DATETIME DEFAULT LEAST(p_datetime, NOW());

  RETURN (
    SELECT IFNULL(SUM(IFNULL(b.BalanceReg_Qty, 0)
                      + IFNULL((SELECT SUM(o.Operation_Qty)
                                  FROM hubtrade.wh_operations o
                                 WHERE o.Location_Id = l.location_id
                                   AND o.MGoodGroupId = p_good_id
                                   AND o.Operation_DateTime <= v_dt
                                   AND (b.BalanceReg_DateTime IS NULL OR o.Operation_DateTime > b.BalanceReg_DateTime)), 0)), 0)
      FROM global_db.locations l
      LEFT JOIN hubtrade.wh_balance_register b
        ON b.BalanceReg_Id = (SELECT x.BalanceReg_Id
                                FROM hubtrade.wh_balance_register x
                               WHERE x.Location_Id = l.location_id
                                 AND x.MGoodGroupId = p_good_id
                                 AND x.BalanceReg_DateTime <= v_dt
                               ORDER BY x.BalanceReg_DateTime DESC
                               LIMIT 1)
     WHERE FIND_IN_SET(p_location_id, l.location_ids) > 0);
END$$
DELIMITER ;

DROP FUNCTION IF EXISTS hubtrade.WhStock__Reserved;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`WhStock__Reserved`(
  p_warehouse_id INT,
  p_good_id      INT,
  p_exclude_ids  VARCHAR(100)) RETURNS decimal(20,2)
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: занятое количество товара на складе сейчас — сумма
-- Reserve_Qty операций не позже текущего момента (брони и непринятые
-- отгрузки на другой склад; операции пишет WhDoc__Post).
--   p_exclude_ids — Id документов через запятую, которые не учитывать
--   (сам документ и его бронь); NULL — учитывать все.
-- Используется: WhDoc_CheckExecute
-- ---------------------------------------------------------------------
  RETURN (
    SELECT IFNULL(SUM(o.Reserve_Qty), 0)
      FROM hubtrade.wh_operations o
     WHERE o.Location_Id = p_warehouse_id
       AND o.MGoodGroupId = p_good_id
       AND o.Operation_DateTime <= NOW()
       AND o.Reserve_Qty <> 0
       AND FIND_IN_SET(o.Doc_Id, IFNULL(p_exclude_ids, '')) = 0);
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhStock_Get;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhStock_Get`(
  IN p_location_id INT,          -- склад или место; 0/NULL — все склады
  IN p_good_id     INT,          -- товар; 0/NULL — все
  IN p_datetime    DATETIME)     -- на момент (включительно); NULL или позже текущего — сейчас
begin
-- ---------------------------------------------------------------------
-- Остатки товаров.
-- Результат 1 — по складам: Warehouse_Id, Warehouse_Name, товар, Stock_Qty
--   (наличие на момент), Reserved_Qty (занято на момент: брони и непринятые
--   отгрузки на другой склад), Free_Qty. Если запрошено место, а не склад,
--   наличие — по этому месту с вложенными, занятое и свободное — NULL.
-- Результат 2 — по узлам: Location_Id, ParentId, наименование, Is_Warehouse
--   (1 — собственный остаток склада, «Без места»), товар, Stock_Qty
--   (собственный, без вложенных).
-- Занятое — сумма Reserve_Qty операций не позже момента. Операции с датой
--   в будущем (окончание срока брони) не учитываются: момент ограничен
--   текущим по часам сервера.
-- Используется: WhDocumentRepository.ListStockAsync (форма остатков)
-- ---------------------------------------------------------------------
  DECLARE v_location INT DEFAULT NULLIF(p_location_id, 0);
  DECLARE v_good     INT DEFAULT NULLIF(p_good_id, 0);
  DECLARE v_dt       DATETIME DEFAULT LEAST(IFNULL(p_datetime, NOW()), NOW());
  DECLARE v_loc_type INT;

  SELECT l.location_type INTO v_loc_type FROM global_db.locations l WHERE l.location_id = v_location;

  DROP TEMPORARY TABLE IF EXISTS tmp_wh_stock;
  CREATE TEMPORARY TABLE tmp_wh_stock (
    Location_Id  INT NOT NULL,
    Warehouse_Id INT NULL,
    MGoodGroupId INT NOT NULL,
    Qty          DECIMAL(20,2) NOT NULL,
    PRIMARY KEY (Location_Id, MGoodGroupId));

  INSERT INTO tmp_wh_stock (Location_Id, Warehouse_Id, MGoodGroupId, Qty)
  SELECT k.Location_Id, global_db.Location__WarehouseId(loc.location_ids), k.MGoodGroupId,
         IFNULL(b.BalanceReg_Qty, 0)
         + IFNULL((SELECT SUM(o.Operation_Qty)
                     FROM hubtrade.wh_operations o
                    WHERE o.Location_Id = k.Location_Id
                      AND o.MGoodGroupId = k.MGoodGroupId
                      AND o.Operation_DateTime <= v_dt
                      AND (b.BalanceReg_DateTime IS NULL OR o.Operation_DateTime > b.BalanceReg_DateTime)), 0)
    FROM (SELECT Location_Id, MGoodGroupId FROM hubtrade.wh_operations
           UNION
          SELECT Location_Id, MGoodGroupId FROM hubtrade.wh_balance_register) k
    JOIN global_db.locations loc ON loc.location_id = k.Location_Id
    LEFT JOIN hubtrade.wh_balance_register b
      ON b.BalanceReg_Id = (SELECT x.BalanceReg_Id
                              FROM hubtrade.wh_balance_register x
                             WHERE x.Location_Id = k.Location_Id
                               AND x.MGoodGroupId = k.MGoodGroupId
                               AND x.BalanceReg_DateTime <= v_dt
                             ORDER BY x.BalanceReg_DateTime DESC
                             LIMIT 1)
   WHERE (v_location IS NULL OR FIND_IN_SET(v_location, loc.location_ids) > 0)
     AND (v_good IS NULL OR k.MGoodGroupId = v_good);

  -- занято (по складам)
  DROP TEMPORARY TABLE IF EXISTS tmp_wh_reserved;
  CREATE TEMPORARY TABLE tmp_wh_reserved (
    Warehouse_Id INT NOT NULL,
    MGoodGroupId INT NOT NULL,
    Qty          DECIMAL(20,2) NOT NULL,
    PRIMARY KEY (Warehouse_Id, MGoodGroupId));
  IF v_location IS NULL OR v_loc_type < 3 THEN
    INSERT INTO tmp_wh_reserved (Warehouse_Id, MGoodGroupId, Qty)
    SELECT o.Location_Id, o.MGoodGroupId, SUM(o.Reserve_Qty)
      FROM hubtrade.wh_operations o
      JOIN global_db.locations loc ON loc.location_id = o.Location_Id
     WHERE o.Reserve_Qty <> 0
       AND o.Operation_DateTime <= v_dt
       AND (v_location IS NULL OR FIND_IN_SET(v_location, loc.location_ids) > 0)
       AND (v_good IS NULL OR o.MGoodGroupId = v_good)
     GROUP BY o.Location_Id, o.MGoodGroupId
    HAVING SUM(o.Reserve_Qty) <> 0;

    -- занятый товар, которого на складе не было вовсе
    INSERT IGNORE INTO tmp_wh_stock (Location_Id, Warehouse_Id, MGoodGroupId, Qty)
    SELECT v.Warehouse_Id, v.Warehouse_Id, v.MGoodGroupId, 0 FROM tmp_wh_reserved v;
  END IF;

  SELECT q.Warehouse_Id, w.location_name AS Warehouse_Name,
         q.MGoodGroupId, g.MCode AS Good_MCode, g.Name AS Good_Name,
         q.Stock_Qty,
         IF(v_loc_type = 3, NULL, IFNULL(v.Qty, 0))               AS Reserved_Qty,
         IF(v_loc_type = 3, NULL, q.Stock_Qty - IFNULL(v.Qty, 0)) AS Free_Qty
    FROM (SELECT t.Warehouse_Id, t.MGoodGroupId, SUM(t.Qty) AS Stock_Qty
            FROM tmp_wh_stock t
           GROUP BY t.Warehouse_Id, t.MGoodGroupId) q
    LEFT JOIN global_db.locations w ON w.location_id = q.Warehouse_Id
    LEFT JOIN global_db.rfr_goods_tree g ON g.MGoodGroupId = q.MGoodGroupId
    LEFT JOIN tmp_wh_reserved v ON v.Warehouse_Id = q.Warehouse_Id AND v.MGoodGroupId = q.MGoodGroupId
   ORDER BY w.location_name, g.MCode, q.MGoodGroupId;

  SELECT t.Location_Id, l.location_ParentId AS ParentId, l.location_name AS Location_Name,
         (l.location_type = 2) AS Is_Warehouse, t.Warehouse_Id, t.MGoodGroupId, t.Qty AS Stock_Qty
    FROM tmp_wh_stock t
    JOIN global_db.locations l ON l.location_id = t.Location_Id
   WHERE t.Qty <> 0
   ORDER BY l.location_names, t.MGoodGroupId;

  DROP TEMPORARY TABLE IF EXISTS tmp_wh_stock;
  DROP TEMPORARY TABLE IF EXISTS tmp_wh_reserved;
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
                                         p_date, NULL, 1, p_user_id, p_user_by);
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

-- ---------------------------------------------------------------------
-- 3. Операции брони существующих документов
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS hubtrade.__s58_data;
DELIMITER $$
CREATE PROCEDURE hubtrade.__s58_data()
begin
  DECLARE v_doc INT DEFAULT 0;
  WHILE v_doc IS NOT NULL DO
    SELECT MIN(r.Doc_Id) INTO v_doc
      FROM hubtrade.doc_registry r
      JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
     WHERE r.Doc_Id > v_doc
       AND hubtrade.WhDoc__BaseCode(r.DocumentType_Id) IN ('Request_Reserve', 'Order_TransferOut')
       AND NOT EXISTS (SELECT 1 FROM hubtrade.wh_operations o WHERE o.Doc_Id = r.Doc_Id AND o.Reserve_Qty <> 0);
    IF v_doc IS NOT NULL THEN
      CALL hubtrade.WhDoc__Post(v_doc, 0, NULL, 'SYS');
    END IF;
  END WHILE;
END$$
DELIMITER ;
CALL hubtrade.__s58_data();
DROP PROCEDURE hubtrade.__s58_data;

SET SESSION sql_mode = @old_mode;

-- ---------------------------------------------------------------------
-- Проверка
-- ---------------------------------------------------------------------
SELECT o.Doc_Id, o.Location_Id, g.MCode, o.Operation_DateTime, o.Operation_Qty, o.Reserve_Qty
  FROM hubtrade.wh_operations o
  JOIN global_db.rfr_goods_tree g ON g.MGoodGroupId = o.MGoodGroupId
 ORDER BY o.Doc_Id, o.Operation_DateTime, o.Operation_Id;
CALL hubtrade.WhStock_Get(0, 0, NULL);
