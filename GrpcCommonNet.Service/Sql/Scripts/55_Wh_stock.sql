-- =====================================================================
-- 55. Остатки: проведение складских документов, проверки, отгрузка из брони
-- ---------------------------------------------------------------------
-- Выполнять после 54. Одновременно поставить новые сервер и клиент:
-- колонка WhDocument_DateOperation и параметр p_date_operation
-- переименованы, прежний сервер с этим скриптом работать не будет.
-- Триггеры не меняются.
--   1. wh_documents.WhDocument_DateOperation -> WhDocument_DatePlan
--      (плановая дата); дата проведения — дата статуса EXECUTED.
--      v_wh_documents пересоздаётся.
--   2. Новые: WhDoc__BaseCode, WhStock__Qty, WhStock__Reserved, WhStock_Get,
--      WhDoc__CheckStock, WhDoc__Post, WhDoc_CheckExecute,
--      WhDoc_CreateShipment.
--   3. Изменены: WhDoc__CreateTransferIn, WhDoc_Create, WhDoc_Update,
--      WhDoc__OnStatus, Doc_RevertStatus.
--   4. Тип Order_Move «Перемещение внутри склада»: DRAFT -> EXECUTED,
--      DRAFT -> CANCELLED. Форма пока не задана, поэтому документы этого
--      типа создать нельзя; форму задаст следующий скрипт.
--   5. Операции уже исполненных документов (без проверки наличия).
-- Скрипт можно выполнить повторно.
-- =====================================================================
SET NAMES utf8mb4;
SET @old_mode = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES';

DROP PROCEDURE IF EXISTS hubtrade.__s55_prepare;
DELIMITER $$
CREATE PROCEDURE hubtrade.__s55_prepare()
begin
  IF NOT EXISTS (SELECT 1 FROM information_schema.TABLES
                  WHERE TABLE_SCHEMA = 'hubtrade' AND TABLE_NAME = 'wh_operations') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Сначала выполните скрипт 54';
  END IF;
  IF EXISTS (SELECT 1 FROM information_schema.COLUMNS
              WHERE TABLE_SCHEMA = 'hubtrade' AND TABLE_NAME = 'wh_documents'
                AND COLUMN_NAME = 'WhDocument_DateOperation') THEN
    ALTER TABLE hubtrade.wh_documents
      CHANGE COLUMN WhDocument_DateOperation WhDocument_DatePlan DATETIME NULL
      COMMENT 'Плановая (желаемая) дата; дата проведения — дата статуса EXECUTED';
  END IF;
END$$
DELIMITER ;
CALL hubtrade.__s55_prepare();
DROP PROCEDURE hubtrade.__s55_prepare;

-- ---------------------------------------------------------------------
-- 1. Представление (новое имя колонки)
-- ---------------------------------------------------------------------
CREATE OR REPLACE ALGORITHM=MERGE DEFINER=`bookkeep`@`%` SQL SECURITY DEFINER VIEW hubtrade.v_wh_documents AS
SELECT d.*,
       r.DocumentType_Id, r.DocumentStatus_Id, s.DocumentStatus_Code AS Status_Code,
       s.DocumentStatus_Name AS Status_Name, s.DocumentStatus_Short AS Status_Short, r.Status_Date,
       r.Doc_Number AS WhDocument_Number, r.Doc_Date AS WhDocument_Date,
       r.ContragentFrom_Id, r.ContragentTo_Id, r.LocationFrom_Id, r.LocationTo_Id,
       r.Contract_Id, r.Basis_Id, r.CurrencyId,
       r.Sum_NoVat, r.Sum_Vat, r.Sum_Total,
       r.create_at, r.create_by, r.create_userid, r.update_at, r.update_by, r.update_userid
  FROM hubtrade.wh_documents d
  JOIN hubtrade.doc_registry r ON r.Doc_Id = d.WhDocument_Id
  JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id;

-- ---------------------------------------------------------------------
-- 2–3. Функции и процедуры
-- ---------------------------------------------------------------------
DROP FUNCTION IF EXISTS hubtrade.WhDoc__BaseCode;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION hubtrade.WhDoc__BaseCode(p_type_id INT) RETURNS varchar(100)
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: код складского типа, который определяет правила учёта.
-- Пользователь может заводить подчинённые типы со своими кодами: для них
-- берётся ближайший известный код вверх по дереву. NULL — тип не участвует
-- в учёте товара (папка, контракт, счёт-фактура).
-- Используется: WhDoc__OnStatus, WhDoc__Post, WhDoc__CheckStock,
--   WhDoc_CheckExecute, WhDoc_CreateShipment, WhDoc_Create, WhDoc_Update,
--   WhStock__Reserved
-- ---------------------------------------------------------------------
  RETURN (SELECT a.DocumentType_Code
            FROM hubtrade.documenttypes t
            JOIN hubtrade.documenttypes a ON FIND_IN_SET(a.DocumentType_Id, t.ids) > 0
           WHERE t.DocumentType_Id = p_type_id
             AND a.DocumentType_Code IN ('Request_Reserve', 'Request_Shipment', 'Request_Input',
                                         'Order_TransferOut', 'Order_TransferIn', 'Order_WriteOff',
                                         'Order_Surplus', 'Order_Move', 'Inventory_Act')
           ORDER BY FIND_IN_SET(a.DocumentType_Id, t.ids) DESC
           LIMIT 1);
END$$
DELIMITER ;

DROP FUNCTION IF EXISTS hubtrade.WhStock__Qty;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION hubtrade.WhStock__Qty(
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
-- Используется: WhDoc__CheckStock, WhDoc_CheckExecute
-- ---------------------------------------------------------------------
  RETURN (
    SELECT IFNULL(SUM(IFNULL(b.BalanceReg_Qty, 0)
                      + IFNULL((SELECT SUM(o.Operation_Qty)
                                  FROM hubtrade.wh_operations o
                                 WHERE o.Location_Id = l.location_id
                                   AND o.MGoodGroupId = p_good_id
                                   AND o.Operation_DateTime <= p_datetime
                                   AND (b.BalanceReg_DateTime IS NULL OR o.Operation_DateTime > b.BalanceReg_DateTime)), 0)), 0)
      FROM global_db.locations l
      LEFT JOIN hubtrade.wh_balance_register b
        ON b.BalanceReg_Id = (SELECT x.BalanceReg_Id
                                FROM hubtrade.wh_balance_register x
                               WHERE x.Location_Id = l.location_id
                                 AND x.MGoodGroupId = p_good_id
                                 AND x.BalanceReg_DateTime <= p_datetime
                               ORDER BY x.BalanceReg_DateTime DESC
                               LIMIT 1)
     WHERE FIND_IN_SET(p_location_id, l.location_ids) > 0);
END$$
DELIMITER ;

DROP FUNCTION IF EXISTS hubtrade.WhStock__Reserved;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION hubtrade.WhStock__Reserved(
  p_warehouse_id INT,
  p_good_id      INT,
  p_exclude_ids  VARCHAR(100)) RETURNS decimal(20,2)
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: занятое количество товара на складе сейчас:
--   * исполненные брони, срок которых идёт сегодня;
--   * подтверждённые отгрузки на другой склад, ещё не принятые (товар
--     числится на складе до приёма, но уже отправлен).
--   p_exclude_ids — Id документов через запятую, которые не учитывать
--   (сам документ и его бронь); NULL — учитывать все.
-- Используется: WhDoc_CheckExecute
-- ---------------------------------------------------------------------
  RETURN (
    SELECT IFNULL(SUM(l.WhDocLine_Qty), 0)
      FROM hubtrade.wh_document_lines l
      JOIN hubtrade.doc_registry r ON r.Doc_Id = l.WhDocument_Id
      JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
      JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
     WHERE l.MGoodGroupId = p_good_id
       AND r.LocationFrom_Id = p_warehouse_id
       AND FIND_IN_SET(r.Doc_Id, IFNULL(p_exclude_ids, '')) = 0
       AND ((s.DocumentStatus_Code = 'EXECUTED'
            AND (d.Reserve_Date_From IS NULL OR d.Reserve_Date_From <= CURDATE())
            AND (d.Reserve_Date_To   IS NULL OR d.Reserve_Date_To   >= CURDATE())
            AND hubtrade.WhDoc__BaseCode(r.DocumentType_Id) = 'Request_Reserve')
        OR (s.DocumentStatus_Code = 'CONFIRMED'
            AND hubtrade.WhDoc__BaseCode(r.DocumentType_Id) = 'Order_TransferOut')));
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhStock_Get;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.WhStock_Get(
  IN p_location_id INT,          -- склад или место; 0/NULL — все склады
  IN p_good_id     INT,          -- товар; 0/NULL — все
  IN p_datetime    DATETIME)     -- на момент (включительно); NULL — сейчас
begin
-- ---------------------------------------------------------------------
-- Остатки товаров.
-- Результат 1 — по складам: Warehouse_Id, Warehouse_Name, товар, Stock_Qty
--   (наличие на момент), Reserved_Qty (занято сейчас: брони и непринятые
--   отгрузки на другой склад), Free_Qty. Если запрошено место, а не склад,
--   наличие — по этому месту с вложенными, занятое и свободное — NULL.
-- Результат 2 — по узлам: Location_Id, ParentId, наименование, Is_Warehouse
--   (1 — собственный остаток склада, «Без места»), товар, Stock_Qty
--   (собственный, без вложенных).
-- Используется: пока нет (форма остатков)
-- ---------------------------------------------------------------------
  DECLARE v_location INT DEFAULT NULLIF(p_location_id, 0);
  DECLARE v_good     INT DEFAULT NULLIF(p_good_id, 0);
  DECLARE v_dt       DATETIME DEFAULT IFNULL(p_datetime, NOW());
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
    SELECT r.LocationFrom_Id, l.MGoodGroupId, SUM(l.WhDocLine_Qty)
      FROM hubtrade.doc_registry r
      JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
      JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
      JOIN hubtrade.wh_document_lines l ON l.WhDocument_Id = r.Doc_Id
      JOIN global_db.locations loc ON loc.location_id = r.LocationFrom_Id
     WHERE (v_location IS NULL OR FIND_IN_SET(v_location, loc.location_ids) > 0)
       AND (v_good IS NULL OR l.MGoodGroupId = v_good)
       AND ((s.DocumentStatus_Code = 'EXECUTED'
            AND (d.Reserve_Date_From IS NULL OR d.Reserve_Date_From <= CURDATE())
            AND (d.Reserve_Date_To   IS NULL OR d.Reserve_Date_To   >= CURDATE())
            AND hubtrade.WhDoc__BaseCode(r.DocumentType_Id) = 'Request_Reserve')
        OR (s.DocumentStatus_Code = 'CONFIRMED'
            AND hubtrade.WhDoc__BaseCode(r.DocumentType_Id) = 'Order_TransferOut'))
     GROUP BY r.LocationFrom_Id, l.MGoodGroupId;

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

DROP PROCEDURE IF EXISTS hubtrade.WhDoc__CheckStock;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.WhDoc__CheckStock(
  IN p_doc_id INT,
  IN p_date   DATETIME,     -- дата проведения
  IN p_posted TINYINT)      -- 1 — операции документа уже записаны
begin
-- ---------------------------------------------------------------------
-- Служебная: хватает ли наличия на складе-отправителе. Нехватка — ошибка.
--   Проверяются два момента — дата проведения и сейчас: при проведении
--   задним числом товар мог уйти позже.
--   Место отбора здесь не проверяется (предупреждает WhDoc_CheckExecute).
-- Используется: WhDoc__Post, WhDoc__OnStatus (отгрузка на другой склад)
-- ---------------------------------------------------------------------
  DECLARE v_warehouse INT;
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

DROP PROCEDURE IF EXISTS hubtrade.WhDoc__Post;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.WhDoc__Post(
  IN p_doc_id  INT,
  IN p_check   TINYINT,      -- 1 — проверить наличие (проводит пользователь)
  IN p_user_id INT,
  IN p_user_by VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Служебная: приводит операции документа (wh_operations) в соответствие с
-- его статусом. EXECUTED — операции есть, любой другой статус — нет.
--   * Расход со склада-отправителя: отгрузка, отгрузка на другой склад,
--     списание. Приход на склад-получатель: поступление, приём с другого
--     склада, оприходование. Перемещение внутри склада — расход с одного
--     места и приход на другое.
--   * Узел — место хранения строки, а если не указано — склад.
--   * Дата операции — дата статуса EXECUTED.
--   * Бронь, акт инвентаризации, услуги и нулевые количества операций не
--     дают. Для документа не складского вида ничего не делает.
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

  SELECT r.DocumentType_Id, s.DocumentStatus_Code, r.Status_Date, r.LocationFrom_Id, r.LocationTo_Id
    INTO v_type, v_code, v_date, v_loc_from, v_loc_to
    FROM hubtrade.doc_registry r
    JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE r.Doc_Id = p_doc_id;

  IF v_type IS NOT NULL THEN
    DELETE FROM hubtrade.wh_operations WHERE Doc_Id = p_doc_id;

    IF v_code = 'EXECUTED' THEN
      SET v_base = hubtrade.WhDoc__BaseCode(v_type);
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
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhDoc_CheckExecute;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.WhDoc_CheckExecute(
  IN p_doc_id INT,
  IN p_date   DATETIME)      -- дата проведения; NULL — сейчас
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
--   MGoodGroupId, Good_Name, Need_Qty, Stock_Qty, Message — текст.
-- Используется: пока нет (форма статусов)
-- ---------------------------------------------------------------------
  DECLARE v_date     DATETIME DEFAULT IFNULL(p_date, NOW());
  DECLARE v_type     INT;
  DECLARE v_base     VARCHAR(100);
  DECLARE v_loc_from INT;
  DECLARE v_loc_to   INT;
  DECLARE v_basis    INT;
  DECLARE v_out      TINYINT;
  DECLARE v_in       TINYINT;

  SELECT r.DocumentType_Id, r.LocationFrom_Id, r.LocationTo_Id, r.Basis_Id
    INTO v_type, v_loc_from, v_loc_to, v_basis
    FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_doc_id;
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
     OR (v_in = 1 AND EXISTS (SELECT 1 FROM global_db.locations p
                               WHERE p.location_type = 3 AND FIND_IN_SET(v_loc_to, p.location_ids) > 0)) THEN
    INSERT INTO tmp_wh_check
    SELECT 0, 'NO_PLACE', l.MGoodGroupId, SUM(l.WhDocLine_Qty), NULL, NULL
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

DROP PROCEDURE IF EXISTS hubtrade.WhDoc_CreateShipment;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.WhDoc_CreateShipment(
  IN  p_reserve_id INT,
  IN  p_user_id    INT,
  IN  p_user_by    VARCHAR(50),
  OUT p_id         INT)
begin
-- ---------------------------------------------------------------------
-- Создание «Заявки на отгрузку» (черновик) из исполненной брони.
--   * Бронь: тип Request_Reserve или подчинённый, статус EXECUTED, срок не
--     истёк.
--   * У брони может быть одна действующая отгрузка: новую можно создать,
--     если прежняя удалена, отклонена или отменена.
--   * Копируются шапка и строки (с местами хранения); дата — сегодня,
--     основание (Basis_Id) — бронь.
--   * Бронь снимается, когда отгрузка исполнена (WhDoc__OnStatus).
--   * Своей транзакции нет.
-- Результат: p_id — Id отгрузки.
-- Используется: пока нет (кнопка «Создать отгрузку» в брони)
-- ---------------------------------------------------------------------
  DECLARE v_type      INT;
  DECLARE v_code      VARCHAR(30);
  DECLARE v_to        DATE;
  DECLARE v_ship_type INT;
  DECLARE v_number    VARCHAR(255);
  DECLARE v_contract  INT;
  DECLARE v_from_id   INT;
  DECLARE v_to_id     INT;
  DECLARE v_loc_from  INT;
  DECLARE v_loc_to    INT;
  DECLARE v_currency  INT;
  DECLARE v_other     VARCHAR(255);
  DECLARE v_msg       VARCHAR(500);

  SELECT r.DocumentType_Id, s.DocumentStatus_Code, d.Reserve_Date_To, r.Doc_Number, r.Contract_Id,
         r.ContragentFrom_Id, r.ContragentTo_Id, r.LocationFrom_Id, r.LocationTo_Id, r.CurrencyId
    INTO v_type, v_code, v_to, v_number, v_contract, v_from_id, v_to_id, v_loc_from, v_loc_to, v_currency
    FROM hubtrade.doc_registry r
    JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE r.Doc_Id = p_reserve_id
     FOR UPDATE;
  IF v_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Бронь не найдена';
  END IF;
  IF NOT (hubtrade.WhDoc__BaseCode(v_type) <=> 'Request_Reserve') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Отгрузку можно создать только из брони';
  END IF;
  IF v_code <> 'EXECUTED' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Отгрузку можно создать только из исполненной брони';
  END IF;
  IF v_to < CURDATE() THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Срок брони истёк';
  END IF;

  SELECT IFNULL(r.Doc_Number, r.Doc_Id) INTO v_other
    FROM hubtrade.doc_registry r
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE r.Basis_Id = p_reserve_id
     AND s.DocumentStatus_Code NOT IN ('REJECTED', 'CANCELLED')
     AND hubtrade.WhDoc__BaseCode(r.DocumentType_Id) = 'Request_Shipment'
   LIMIT 1;
  IF v_other IS NOT NULL THEN
    SET v_msg = LEFT(CONCAT('По этой брони уже есть отгрузка № ', v_other), 128);
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  SELECT t.DocumentType_Id INTO v_ship_type
    FROM hubtrade.documenttypes t WHERE t.DocumentType_Code = 'Request_Shipment';

  CALL hubtrade.Doc__Register(v_ship_type, 'WH', v_number, CURDATE(), v_contract, p_reserve_id,
                              v_from_id, v_to_id, v_loc_from, v_loc_to, v_currency,
                              NULL, NULL, 0, p_user_id, p_user_by, p_id);

  INSERT INTO hubtrade.wh_documents
         (WhDocument_Id, WhDocument_DatePlan, Reserve_Date_From, Reserve_Date_To,
          ViaContragent_Id, IsOwnTransfer, Request_Id, WhDocument_Comment)
  SELECT p_id, NOW(), NULL, NULL, d.ViaContragent_Id, d.IsOwnTransfer, NULL, d.WhDocument_Comment
    FROM hubtrade.wh_documents d WHERE d.WhDocument_Id = p_reserve_id;

  INSERT INTO hubtrade.wh_document_lines
         (WhDocument_Id, WhDocLine_Order, MGoodGroupId, WhDocLine_Name, UnitId,
          WhDocLine_Qty, WhDocLine_Price, WhDocLine_Amount, WhDocLine_VatPrc,
          WhDocLine_SumVat, WhDocLine_Sum, WhDocLine_Comment, PlaceFrom_Id, PlaceTo_Id,
          create_at, create_by, create_userid)
  SELECT p_id, l.WhDocLine_Order, l.MGoodGroupId, l.WhDocLine_Name, l.UnitId,
         l.WhDocLine_Qty, l.WhDocLine_Price, l.WhDocLine_Amount, l.WhDocLine_VatPrc,
         l.WhDocLine_SumVat, l.WhDocLine_Sum, l.WhDocLine_Comment, l.PlaceFrom_Id, l.PlaceTo_Id,
         NOW(), p_user_by, NULLIF(p_user_id, 0)
    FROM hubtrade.wh_document_lines l
   WHERE l.WhDocument_Id = p_reserve_id
   ORDER BY l.WhDocLine_Order, l.WhDocLine_Id;

  CALL hubtrade.WhDoc__RecalcSums(p_id);
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhDoc__CreateTransferIn;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.WhDoc__CreateTransferIn(
  IN  p_out_id  INT,
  IN  p_date    DATETIME,
  IN  p_user_id INT,
  IN  p_user_by VARCHAR(50),
  OUT p_id      INT)
begin
-- ---------------------------------------------------------------------
-- Служебная: «Прием с другого склада» по подтверждённой «Отгрузке на
-- другой склад» p_out_id.
--   * Копия шапки и строк (с местами хранения), Basis_Id = отгрузка, сразу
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
         l.WhDocLine_SumVat, l.WhDocLine_Sum, l.WhDocLine_Comment, l.PlaceFrom_Id, l.PlaceTo_Id,
         NOW(), p_user_by, NULLIF(p_user_id, 0)
    FROM hubtrade.wh_document_lines l
   WHERE l.WhDocument_Id = p_out_id
   ORDER BY l.WhDocLine_Order, l.WhDocLine_Id;

  CALL hubtrade.WhDoc__RecalcSums(p_id);
  CALL hubtrade.Doc__SyncViews(p_id, NULL, 'CONFIRMED', p_date, p_user_id, p_user_by);
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhDoc_Create;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.WhDoc_Create(
  IN  p_type_id            INT,
  IN  p_number             VARCHAR(50),
  IN  p_date               DATE,
  IN  p_date_plan          DATETIME,
  IN  p_reserve_date_from  DATE,
  IN  p_reserve_date_to    DATE,
  IN  p_contragent_from_id INT,
  IN  p_contragent_to_id   INT,
  IN  p_via_contragent_id  INT,
  IN  p_location_from_id   INT,
  IN  p_location_to_id     INT,
  IN  p_is_own_transfer    TINYINT,
  IN  p_contract_id        INT,
  IN  p_request_id         INT,
  IN  p_basis_id           INT,
  IN  p_currency_id        INT,
  IN  p_comment            TEXT,
  IN  p_user_id            INT,
  IN  p_user_by            VARCHAR(50),
  OUT p_id                 INT)
begin
-- ---------------------------------------------------------------------
-- Создание складского документа в базовом статусе DRAFT: строка реестра
-- (Doc__Register: вид WH, форма типа, не представление, контракт с
-- IsContract = 1) + строка wh_documents с тем же Id.
--   * Если у типа заданы переходы, среди них должен быть переход
--     пользователя из DRAFT: иначе документы типа создаёт только система
--     (например, «Прием с другого склада»).
--   * Заявка (p_request_id) — документ типа 'Request_%'. Если контракт не
--     указан, он берётся из заявки.
--   * Перемещение внутри склада (Order_Move): склад получателя = складу
--     отправителя.
--   * Даты брони: начало не позже окончания.
--   * 0 в ссылках считается NULL. Своей транзакции нет.
-- Результат: p_id — Id нового документа.
-- Используется: WhDocumentRepository.CreateAsync
-- ---------------------------------------------------------------------
  DECLARE v_request_id  INT DEFAULT NULLIF(p_request_id, 0);
  DECLARE v_contract_id INT DEFAULT NULLIF(p_contract_id, 0);
  DECLARE v_loc_to_id   INT DEFAULT p_location_to_id;

  IF hubtrade.WhDoc__BaseCode(p_type_id) = 'Order_Move' THEN
    SET v_loc_to_id = p_location_from_id;
  END IF;

  IF p_reserve_date_from > p_reserve_date_to THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Дата начала брони позже даты окончания';
  END IF;

  IF EXISTS (SELECT 1 FROM hubtrade.documentstatus_transitions x WHERE x.View_Type_Id = p_type_id)
     AND NOT EXISTS (SELECT 1 FROM hubtrade.documentstatus_transitions x
                       JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = x.FromStatus_Id
                      WHERE x.View_Type_Id = p_type_id AND s.DocumentStatus_Code = 'DRAFT' AND x.Is_System = 0) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документы этого типа создаёт система';
  END IF;

  CALL hubtrade.WhDoc__CheckRequest(v_request_id);
  IF v_contract_id IS NULL AND v_request_id IS NOT NULL THEN
    SELECT r.Contract_Id INTO v_contract_id FROM hubtrade.doc_registry r WHERE r.Doc_Id = v_request_id;
  END IF;

  CALL hubtrade.Doc__Register(p_type_id, 'WH', p_number, p_date, v_contract_id, p_basis_id,
                              p_contragent_from_id, p_contragent_to_id, p_location_from_id, v_loc_to_id,
                              p_currency_id, NULL, NULL, 0, p_user_id, p_user_by, p_id);

  INSERT INTO hubtrade.wh_documents
         (WhDocument_Id, WhDocument_DatePlan, Reserve_Date_From, Reserve_Date_To,
          ViaContragent_Id, IsOwnTransfer, Request_Id, WhDocument_Comment)
  VALUES (p_id, p_date_plan, p_reserve_date_from, p_reserve_date_to,
          NULLIF(p_via_contragent_id, 0), IFNULL(p_is_own_transfer, 0), v_request_id, NULLIF(p_comment, ''));
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhDoc_Update;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.WhDoc_Update(
  IN p_id                 INT,
  IN p_mask               TEXT,
  IN p_number             VARCHAR(50),
  IN p_date               DATE,
  IN p_date_plan          DATETIME,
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
--     number, date, date_plan, reserve_date_from, reserve_date_to,
--     contragent_from, contragent_to, via_contragent, location_from,
--     location_to, is_own_transfer, contract, request, basis, currency,
--     comment.
--   Общие поля пишутся в реестр (Doc__Update), остальные — в wh_documents.
--   Пустая маска: только проверка статуса и отметка об изменении.
--   * Изменять можно документ в категории DRAFT. Исключения:
--     via_contragent (одно) — и в CONFIRMED; пустая маска — и в CONFIRMED /
--     INPROCESS.
--   * При смене склада места хранения строк, которые ему не принадлежат,
--     очищаются.
--   * Перемещение внутри склада (Order_Move): склад получателя = складу
--     отправителя.
--   * Даты брони: начало не позже окончания.
--   * Заявка — документ типа 'Request_%'. Нет контракта, есть заявка —
--     контракт из заявки.
--   * 0 в ссылках считается NULL. Своей транзакции нет.
-- Используется: WhDocumentRepository.UpdateAsync
-- ---------------------------------------------------------------------
  DECLARE v_mask      TEXT DEFAULT REPLACE(IFNULL(p_mask, ''), ' ', '');
  DECLARE v_code      VARCHAR(30);
  DECLARE v_res_from  DATE;
  DECLARE v_res_to    DATE;
  DECLARE v_loc_from  INT;
  DECLARE v_loc_to    INT;

  SELECT s.DocumentStatus_Code, d.Reserve_Date_From, d.Reserve_Date_To
    INTO v_code, v_res_from, v_res_to
    FROM hubtrade.doc_registry r
    JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE r.Doc_Id = p_id
     FOR UPDATE;
  IF v_code IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;

  IF NOT (v_code = 'DRAFT' OR (v_mask = 'via_contragent' AND v_code = 'CONFIRMED')
          OR (v_mask = '' AND v_code IN ('CONFIRMED', 'INPROCESS'))) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Изменять можно только документ в статусе «Черновик»';
  END IF;
  IF FIND_IN_SET('reserve_date_from', v_mask) THEN SET v_res_from = p_reserve_date_from; END IF;
  IF FIND_IN_SET('reserve_date_to', v_mask) THEN SET v_res_to = p_reserve_date_to; END IF;
  IF v_res_from > v_res_to THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Дата начала брони позже даты окончания';
  END IF;
  IF FIND_IN_SET('request', v_mask) THEN
    IF NULLIF(p_request_id, 0) <=> p_id THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не может быть заявкой для самого себя';
    END IF;
    CALL hubtrade.WhDoc__CheckRequest(NULLIF(p_request_id, 0));
  END IF;

  CALL hubtrade.Doc__Update(p_id, v_mask, p_number, p_date, p_contract_id, p_basis_id,
                            p_contragent_from_id, p_contragent_to_id, p_location_from_id, p_location_to_id,
                            p_currency_id, p_user_id, p_user_by);

  UPDATE hubtrade.doc_registry r
     SET r.LocationTo_Id = r.LocationFrom_Id
   WHERE r.Doc_Id = p_id
     AND hubtrade.WhDoc__BaseCode(r.DocumentType_Id) = 'Order_Move';

  UPDATE hubtrade.wh_documents d
     SET d.WhDocument_DatePlan      = IF(FIND_IN_SET('date_plan', v_mask),         p_date_plan,                    d.WhDocument_DatePlan),
         d.Reserve_Date_From        = IF(FIND_IN_SET('reserve_date_from', v_mask), p_reserve_date_from,            d.Reserve_Date_From),
         d.Reserve_Date_To          = IF(FIND_IN_SET('reserve_date_to', v_mask),   p_reserve_date_to,              d.Reserve_Date_To),
         d.ViaContragent_Id         = IF(FIND_IN_SET('via_contragent', v_mask),    NULLIF(p_via_contragent_id, 0), d.ViaContragent_Id),
         d.IsOwnTransfer            = IF(FIND_IN_SET('is_own_transfer', v_mask),   IFNULL(p_is_own_transfer, 0),   d.IsOwnTransfer),
         d.Request_Id               = IF(FIND_IN_SET('request', v_mask),           NULLIF(p_request_id, 0),        d.Request_Id),
         d.WhDocument_Comment       = IF(FIND_IN_SET('comment', v_mask),           NULLIF(p_comment, ''),          d.WhDocument_Comment)
   WHERE d.WhDocument_Id = p_id;

  -- места хранения строк, не принадлежащие новому складу, очищаются
  IF FIND_IN_SET('location_from', v_mask) OR FIND_IN_SET('location_to', v_mask) THEN
    SELECT r.LocationFrom_Id, r.LocationTo_Id INTO v_loc_from, v_loc_to
      FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_id;

    UPDATE hubtrade.wh_document_lines l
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
  UPDATE hubtrade.doc_registry r
    JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
    JOIN hubtrade.doc_registry q ON q.Doc_Id = d.Request_Id
     SET r.Contract_Id = q.Contract_Id
   WHERE r.Doc_Id = p_id
     AND r.Contract_Id IS NULL
     AND q.Contract_Id IS NOT NULL;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhDoc__OnStatus;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.WhDoc__OnStatus(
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
--   * Операции (wh_operations): WhDoc__Post — записываются в EXECUTED,
--     удаляются при выходе из него; при проведении пользователем
--     проверяется наличие.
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
        END IF;
      END IF;
    END IF;
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Doc_RevertStatus;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.Doc_RevertStatus(
  IN p_doc_id          INT,
  IN p_expected_status INT,
  IN p_user_id         INT,
  IN p_user_by         VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Откат последнего перехода статуса документа (кнопка «Откатить статус»;
-- право на кнопку проверяет клиент).
--   * p_expected_status — статус, который видел пользователь; другой — ошибка.
--   * Документ в статусе категории DRAFT не откатывается.
--   * Документ возвращается в статус «из» последней записи истории с датой
--     предыдущей записи; запись истории удаляется.
--   * Связанные документы (Basis_Id в обе стороны), изменённые той же
--     операцией (системная запись, не дальше 2 секунд):
--       - переход — откатывается так же;
--       - создание документа — документ удаляется.
--     Связанный документ, ушедший дальше, запрещает откат.
--   * Обработчик вида документа вызывается для самого документа с
--     признаком «откат» (ордер при возврате в DRAFT удаляется).
--   * Операции связанных складских документов приводятся в соответствие с
--     их статусом (WhDoc__Post), самого документа — в обработчике.
--   * Своей транзакции нет.
-- Результат: изменённые документы — Doc_Id, Action ('U' — изменён,
-- 'D' — удалён); первая строка — сам документ.
-- Используется: WhDocumentRepository.RevertStatusAsync, ContractRepository.RevertStatusAsync
-- ---------------------------------------------------------------------
  DECLARE v_cur      INT;
  DECLARE v_code     VARCHAR(30);
  DECLARE v_basis    INT;
  DECLARE v_hid      INT;
  DECLARE v_from     INT;
  DECLARE v_at       DATETIME;
  DECLARE v_sys      TINYINT;
  DECLARE v_new_date DATETIME;
  DECLARE v_done     INT DEFAULT 0;
  DECLARE l_id       INT;
  DECLARE l_number   VARCHAR(255);
  DECLARE l_hid      INT;
  DECLARE l_from     INT;
  DECLARE l_at       DATETIME;
  DECLARE l_sys      TINYINT;
  DECLARE v_link     INT;
  DECLARE cur CURSOR FOR
    SELECT l.Doc_Id, l.Doc_Number, h.History_Id, h.From_Status_Id, h.create_at, h.Is_System
      FROM hubtrade.doc_registry l
      JOIN hubtrade.document_status_history h
        ON h.History_Id = (SELECT MAX(x.History_Id) FROM hubtrade.document_status_history x WHERE x.Doc_Id = l.Doc_Id)
     WHERE l.Doc_Id <> p_doc_id
       AND (l.Basis_Id = p_doc_id OR l.Doc_Id = v_basis);
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

  SELECT r.DocumentStatus_Id, s.DocumentStatus_Code, r.Basis_Id INTO v_cur, v_code, v_basis
    FROM hubtrade.doc_registry r
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE r.Doc_Id = p_doc_id
     FOR UPDATE;
  SET v_done = 0;
  IF v_cur IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;
  IF NOT (v_cur <=> p_expected_status) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус документа уже изменён: обновите документ';
  END IF;
  IF v_code = 'DRAFT' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ в черновике: откат невозможен, подтвердите документ заново';
  END IF;

  SELECT h.History_Id, h.From_Status_Id, h.create_at, h.Is_System INTO v_hid, v_from, v_at, v_sys
    FROM hubtrade.document_status_history h
   WHERE h.Doc_Id = p_doc_id
   ORDER BY h.History_Id DESC
   LIMIT 1;
  SET v_done = 0;
  IF v_hid IS NULL OR v_from IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'У документа нет перехода, который можно откатить';
  END IF;

  DROP TEMPORARY TABLE IF EXISTS tmp_doc_revert;
  CREATE TEMPORARY TABLE tmp_doc_revert (
    Doc_Id INT NOT NULL, Action CHAR(1) NOT NULL, History_Id INT NULL, From_Status_Id INT NULL);
  INSERT INTO tmp_doc_revert VALUES (p_doc_id, 'U', v_hid, v_from);

  OPEN cur;
  read_loop: LOOP
    FETCH cur INTO l_id, l_number, l_hid, l_from, l_at, l_sys;
    IF v_done = 1 THEN LEAVE read_loop; END IF;
    IF (l_sys = 1 OR v_sys = 1) AND ABS(TIMESTAMPDIFF(SECOND, l_at, v_at)) <= 2 THEN
      INSERT INTO tmp_doc_revert VALUES (l_id, IF(l_from IS NULL, 'D', 'U'), l_hid, l_from);
    ELSEIF l_hid > v_hid THEN
      CLOSE cur;
      SET @doc_revert_msg = LEFT(CONCAT('Связанный документ № ', IFNULL(l_number, l_id),
                                        ' изменён позже. Сначала откатите статус в нём'), 128);
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @doc_revert_msg;
    END IF;
  END LOOP;
  CLOSE cur;

  -- документы, созданные этой операцией (триггер удаления строк — в обход)
  SET @ht_installer = 1;
  DELETE r FROM hubtrade.doc_registry r
    JOIN tmp_doc_revert t ON t.Doc_Id = r.Doc_Id AND t.Action = 'D';
  SET @ht_installer = NULL;

  -- переходы: удалить запись истории, статус — «из», дата — предыдущей записи
  DELETE h FROM hubtrade.document_status_history h
    JOIN tmp_doc_revert t ON t.History_Id = h.History_Id AND t.Action = 'U';

  UPDATE hubtrade.doc_registry r
    JOIN tmp_doc_revert t ON t.Doc_Id = r.Doc_Id AND t.Action = 'U'
     SET r.DocumentStatus_Id = t.From_Status_Id,
         r.Status_Date       = (SELECT h.Status_Date FROM hubtrade.document_status_history h
                                 WHERE h.Doc_Id = r.Doc_Id ORDER BY h.History_Id DESC LIMIT 1),
         r.update_at         = NOW(),
         r.update_by         = p_user_by,
         r.update_userid     = NULLIF(p_user_id, 0);

  -- связанные документы, вернувшиеся в черновик, — без представлений
  DELETE v FROM hubtrade.doc_views v
    JOIN tmp_doc_revert t ON t.Doc_Id = v.Doc_Id AND t.Action = 'U' AND t.Doc_Id <> p_doc_id
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = t.From_Status_Id
   WHERE s.DocumentStatus_Code = 'DRAFT';

  -- операции связанных документов — по их новому статусу
  SELECT MIN(t.Doc_Id) INTO v_link FROM tmp_doc_revert t WHERE t.Action = 'U' AND t.Doc_Id <> p_doc_id;
  WHILE v_link IS NOT NULL DO
    CALL hubtrade.WhDoc__Post(v_link, 0, p_user_id, p_user_by);
    SELECT MIN(t.Doc_Id) INTO v_link FROM tmp_doc_revert t
     WHERE t.Action = 'U' AND t.Doc_Id <> p_doc_id AND t.Doc_Id > v_link;
  END WHILE;

  SELECT r.Status_Date INTO v_new_date FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_doc_id;
  CALL hubtrade.Doc__OnStatus(p_doc_id, v_cur, v_from, v_new_date, NULL, 1, p_user_id, p_user_by);

  SELECT t.Doc_Id, t.Action FROM tmp_doc_revert t ORDER BY (t.Doc_Id <> p_doc_id), t.Doc_Id;
  DROP TEMPORARY TABLE IF EXISTS tmp_doc_revert;
END$$
DELIMITER ;

-- ---------------------------------------------------------------------
-- 4–5. Тип «Перемещение внутри склада» и операции исполненных документов
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS hubtrade.__s55_data;
DELIMITER $$
CREATE PROCEDURE hubtrade.__s55_data()
begin
  DECLARE v_parent INT;
  DECLARE v_type   INT;
  DECLARE v_doc    INT;

  IF NOT EXISTS (SELECT 1 FROM hubtrade.documenttypes WHERE DocumentType_Code = 'Order_Move') THEN
    SELECT DocumentType_Id INTO v_parent FROM hubtrade.documenttypes WHERE DocumentType_Code = 'WhDocuments';
    CALL hubtrade.DocType_Create(v_parent, 'Перемещение внутри склада', 'Order_Move', NULL,
                                 0, 0, 0, NULL, NULL, NULL, 0, 0, 0, NULL, NULL, NULL, v_type);
    DELETE FROM hubtrade.documentstatus_transitions WHERE View_Type_Id = v_type;
    INSERT INTO hubtrade.documentstatus_transitions (View_Type_Id, FromStatus_Id, ToStatus_Id, Is_System)
    SELECT v_type, f.DocumentStatus_Id, t.DocumentStatus_Id, 0
      FROM hubtrade.documentstatuses f
      JOIN hubtrade.documentstatuses t ON t.DocumentType_id = f.DocumentType_id
     WHERE f.DocumentType_id = v_type
       AND f.DocumentStatus_Code = 'DRAFT' AND f.Is_Base = 1
       AND t.DocumentStatus_Code IN ('EXECUTED', 'CANCELLED') AND t.Is_Base = 1;
  END IF;

  SELECT MIN(r.Doc_Id) INTO v_doc
    FROM hubtrade.doc_registry r
    JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE s.DocumentStatus_Code = 'EXECUTED';
  WHILE v_doc IS NOT NULL DO
    CALL hubtrade.WhDoc__Post(v_doc, 0, NULL, 'SYS');
    SELECT MIN(r.Doc_Id) INTO v_doc
      FROM hubtrade.doc_registry r
      JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
      JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
     WHERE s.DocumentStatus_Code = 'EXECUTED' AND r.Doc_Id > v_doc;
  END WHILE;
END$$
DELIMITER ;
CALL hubtrade.__s55_data();
DROP PROCEDURE hubtrade.__s55_data;

SET SESSION sql_mode = @old_mode;

-- ---------------------------------------------------------------------
-- Проверка
-- ---------------------------------------------------------------------
SELECT 'процедуры и функции' AS check_name, COUNT(*) AS must_be_13
  FROM information_schema.ROUTINES
 WHERE ROUTINE_SCHEMA = 'hubtrade'
   AND ROUTINE_NAME IN ('WhDoc__BaseCode', 'WhStock__Qty', 'WhStock__Reserved', 'WhStock_Get', 'WhDoc__CheckStock', 'WhDoc__Post', 'WhDoc_CheckExecute', 'WhDoc_CreateShipment', 'WhDoc__CreateTransferIn', 'WhDoc_Create', 'WhDoc_Update', 'WhDoc__OnStatus', 'Doc_RevertStatus');
SELECT 'переходы Order_Move' AS check_name, COUNT(*) AS must_be_2
  FROM hubtrade.documentstatus_transitions x
  JOIN hubtrade.documenttypes t ON t.DocumentType_Id = x.View_Type_Id
 WHERE t.DocumentType_Code = 'Order_Move';
SELECT o.* FROM hubtrade.wh_operations o ORDER BY o.Operation_Id;
