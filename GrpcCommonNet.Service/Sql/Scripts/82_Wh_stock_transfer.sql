-- 82. Остатки: подтверждённые остатки и перенос на новую дату.
--     Остаток на любой момент считается от подтверждённого (wh_balance_register)
--     вперёд или назад; записи нет — ноль с начала учёта.
--     * Новые: WhStock__NodeQty, WhStock__IsConfirmed, WhStock_Transfer.
--     * WhStock__Qty, WhStock_Get — расчёт через WhStock__NodeQty.
--     * WhDoc__CheckStock, WhDoc_CheckExecute — документ с датой не позже
--       подтверждённых остатков не требует текущего наличия; форма статусов
--       предупреждает, что текущие остатки он не изменит.
--     * global_db.Location_Merge — подтверждённый остаток есть только у одной из
--       объединяемых записей: второй он рассчитывается на ту же дату.
--     * Объект прав WhStock.TRANSFER «Перенести остатки» (локальный набор); ролям
--       не выдаётся.
--     Таблицы и триггеры не меняются. Остатки скрипт не переносит: пока реестр
--     пуст, цифры в форме «Остатки» не изменятся.
--     Скрипт можно выполнять повторно.

DROP FUNCTION IF EXISTS hubtrade.WhStock__NodeQty;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`WhStock__NodeQty`(
  p_location_id INT,             -- склад или место
  p_good_id     INT,
  p_datetime    DATETIME) RETURNS decimal(20,2)
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: собственное наличие товара на складе или месте (без вложенных
-- мест) на момент p_datetime включительно.
--   Опора — подтверждённый остаток (wh_balance_register) на момент D:
--     * момент позже D — остаток + операции после D по момент;
--     * момент раньше D — остаток − операции после момента по D;
--     * записи нет — ноль с начала учёта: все операции по момент.
--   Поэтому операция с датой не позже D меняет остатки только до своей даты.
-- Используется: WhStock__Qty, WhStock_Get, WhStock_Transfer
-- ---------------------------------------------------------------------
  DECLARE v_reg_dt DATETIME DEFAULT NULL;
  DECLARE v_qty    DECIMAL(20,2) DEFAULT 0;
  DECLARE CONTINUE HANDLER FOR NOT FOUND BEGIN END;

  SELECT b.BalanceReg_DateTime, b.BalanceReg_Qty INTO v_reg_dt, v_qty
    FROM hubtrade.wh_balance_register b
   WHERE b.Location_Id = p_location_id AND b.MGoodGroupId = p_good_id
   ORDER BY b.BalanceReg_DateTime DESC
   LIMIT 1;

  IF v_reg_dt IS NULL THEN
    RETURN (SELECT IFNULL(SUM(o.Operation_Qty), 0)
              FROM hubtrade.wh_operations o
             WHERE o.Location_Id = p_location_id AND o.MGoodGroupId = p_good_id
               AND o.Operation_DateTime <= p_datetime);
  ELSEIF p_datetime >= v_reg_dt THEN
    RETURN v_qty + (SELECT IFNULL(SUM(o.Operation_Qty), 0)
                      FROM hubtrade.wh_operations o
                     WHERE o.Location_Id = p_location_id AND o.MGoodGroupId = p_good_id
                       AND o.Operation_DateTime > v_reg_dt AND o.Operation_DateTime <= p_datetime);
  END IF;
  RETURN v_qty - (SELECT IFNULL(SUM(o.Operation_Qty), 0)
                    FROM hubtrade.wh_operations o
                   WHERE o.Location_Id = p_location_id AND o.MGoodGroupId = p_good_id
                     AND o.Operation_DateTime > p_datetime AND o.Operation_DateTime <= v_reg_dt);
END$$
DELIMITER ;

DROP FUNCTION IF EXISTS hubtrade.WhStock__IsConfirmed;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`WhStock__IsConfirmed`(
  p_location_id INT,             -- склад или место (без вложенных)
  p_good_id     INT,
  p_datetime    DATETIME) RETURNS tinyint(1)
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: 1, если остаток товара на этом складе или месте подтверждён на
-- момент p_datetime или позже. Операция с такой датой текущий остаток уже не
-- меняет, и наличия для неё не требуется.
-- Используется: WhDoc__CheckStock, WhDoc_CheckExecute
-- ---------------------------------------------------------------------
  RETURN EXISTS (SELECT 1 FROM hubtrade.wh_balance_register b
                  WHERE b.Location_Id = p_location_id AND b.MGoodGroupId = p_good_id
                    AND b.BalanceReg_DateTime >= p_datetime);
END$$
DELIMITER ;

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
-- или месте вместе со всеми вложенными местами — сумма WhStock__NodeQty.
--   Момент позже текущего (по часам сервера) заменяется текущим.
-- Используется: WhDoc__CheckStock, WhDoc_CheckExecute
-- ---------------------------------------------------------------------
  DECLARE v_dt DATETIME DEFAULT LEAST(p_datetime, NOW());

  RETURN (SELECT IFNULL(SUM(hubtrade.WhStock__NodeQty(l.location_id, p_good_id, v_dt)), 0)
            FROM global_db.locations l
           WHERE FIND_IN_SET(p_location_id, l.location_ids) > 0);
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
-- Наличие — от подтверждённого остатка вперёд или назад (WhStock__NodeQty).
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
         hubtrade.WhStock__NodeQty(k.Location_Id, k.MGoodGroupId, v_dt)
    FROM (SELECT DISTINCT Location_Id, MGoodGroupId FROM hubtrade.wh_operations
           UNION
          SELECT Location_Id, MGoodGroupId FROM hubtrade.wh_balance_register) k
    JOIN global_db.locations loc ON loc.location_id = k.Location_Id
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
--   * Записи нет у товара, которого до этой даты в месте не было.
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
  -- операции не меняются, пока считаются остатки
  SELECT COUNT(o.Operation_Qty) INTO v_dummy FROM hubtrade.wh_operations o FOR SHARE;
  SELECT MAX(b.BalanceReg_DateTime) INTO v_old FROM hubtrade.wh_balance_register b FOR UPDATE;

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
--   Строки, у которых остаток уже подтверждён на дату проведения или позже
--     (WhStock__IsConfirmed), не проверяются: текущий остаток они не меняют.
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
                       AND hubtrade.WhStock__IsConfirmed(IFNULL(l.PlaceFrom_Id, v_warehouse), l.MGoodGroupId, p_date) = 0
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
--                   остатки он не изменит; такие строки на нехватку не проверяются;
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
  DECLARE v_reg_dt   DATETIME;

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
                      FROM hubtrade.wh_document_lines l
                     WHERE l.WhDocument_Id = p_doc_id
                       AND hubtrade.WhStock__IsConfirmed(IFNULL(l.PlaceFrom_Id, v_loc_from), l.MGoodGroupId, v_date) = 0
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
                       AND hubtrade.WhStock__IsConfirmed(IFNULL(l.PlaceFrom_Id, v_loc_from), l.MGoodGroupId, v_date) = 0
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
                       AND hubtrade.WhStock__IsConfirmed(l.PlaceFrom_Id, l.MGoodGroupId, v_date) = 0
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
  IF (v_out = 1 OR v_in = 1)
     AND EXISTS (SELECT 1 FROM hubtrade.wh_document_lines l
                  WHERE l.WhDocument_Id = p_doc_id
                    AND (v_out = 1 AND hubtrade.WhStock__IsConfirmed(IFNULL(l.PlaceFrom_Id, v_loc_from), l.MGoodGroupId, v_date) = 1
                      OR v_in = 1 AND hubtrade.WhStock__IsConfirmed(IFNULL(l.PlaceTo_Id, v_loc_to), l.MGoodGroupId, v_date) = 1)) THEN
    INSERT INTO tmp_wh_check VALUES (0, 'CONFIRMED', 0, NULL, NULL, NULL);
    SELECT MAX(b.BalanceReg_DateTime) INTO v_reg_dt FROM hubtrade.wh_balance_register b;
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

DROP PROCEDURE IF EXISTS global_db.Location_Merge;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Location_Merge`(
  IN p_main_id INT,     -- основной склад или место: остаётся
  IN p_ids     TEXT)    -- объединяемые с ним (через запятую): удаляются
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Объединение складов (тип 2) или мест хранения (тип 3) — необратимо.
--   * Объединять можно только записи одного типа: склад со складом,
--     место с местом; места — только внутри одного склада; место нельзя
--     объединить со своим предком или потомком.
--   * Склады нельзя объединить, пока между ними есть незавершённые
--     документы (статус не EXECUTED / REJECTED / CANCELLED).
--   * Вложенные места объединяемой записи переходят к основной. Если у
--     основной уже есть место с тем же наименованием или кратким
--     обозначением — объединение отклоняется со списком повторов
--     (сначала переименуйте или объедините эти места).
--   * Ссылки на объединяемую запись во всех таблицах (документы, остатки,
--     бухгалтерия и т.д.) переводятся на основную
--     (UpdatePlacesForeignKeys); строки точек остатков
--     wh_balance_register на одну дату по одному товару складываются; если
--     точка есть только у одной записи, второй она рассчитывается.
--   * Объединяемая запись удаляется, пути пересчитываются.
-- Одна транзакция. Результат: строка основной записи.
-- Зависит от: hubtrade.WhStock__NodeQty
-- Используется: LocationRepository.MergeAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids       TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');
  DECLARE v_type      INT DEFAULT NULL;
  DECLARE v_main_name VARCHAR(250);
  DECLARE v_main_ids  VARCHAR(1000);
  DECLARE v_msg       VARCHAR(2000);
  DECLARE v_id        INT;
  DECLARE v_done      INT DEFAULT FALSE;
  DECLARE cur CURSOR FOR
    SELECT DISTINCT j.id
      FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
     WHERE j.id <> p_main_id;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = TRUE;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  IF v_ids = '' OR v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указаны объединяемые склады или места';
  END IF;

  SELECT l.location_type, l.location_name, l.location_ids INTO v_type, v_main_name, v_main_ids
    FROM global_db.locations l
   WHERE l.location_id = p_main_id;

  IF v_type IS NULL OR v_type NOT IN (2, 3) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Основная запись должна быть складом или местом хранения';
  END IF;

  -- Объединяемые: есть, того же типа
  SELECT CONCAT('Не найдены записи: ', GROUP_CONCAT(j.id)) INTO v_msg
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    LEFT JOIN global_db.locations l ON l.location_id = j.id
   WHERE l.location_id IS NULL
  HAVING COUNT(*) > 0;
  IF v_msg IS NOT NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  SELECT CONCAT(IF(v_type = 2, 'Со складом можно объединить только склады: ', 'С местом можно объединить только места хранения: '),
                GROUP_CONCAT(CONCAT('«', l.location_name, '»') SEPARATOR ', ')) INTO v_msg
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN global_db.locations l ON l.location_id = j.id
   WHERE l.location_type <> v_type
  HAVING COUNT(*) > 0;
  IF v_msg IS NOT NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  IF v_type = 3 THEN
    -- Места: один склад, не предок и не потомок основного
    SELECT CONCAT('Объединять можно только места одного склада: ',
                  GROUP_CONCAT(CONCAT('«', l.location_name, '»') SEPARATOR ', ')) INTO v_msg
      FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
      JOIN global_db.locations l ON l.location_id = j.id
     WHERE NOT (global_db.Location__WarehouseId(l.location_ids) <=> global_db.Location__WarehouseId(v_main_ids))
    HAVING COUNT(*) > 0;
    IF v_msg IS NOT NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;

    SELECT CONCAT('Место нельзя объединить со своим предком или потомком: ',
                  GROUP_CONCAT(CONCAT('«', l.location_name, '»') SEPARATOR ', ')) INTO v_msg
      FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
      JOIN global_db.locations l ON l.location_id = j.id
     WHERE l.location_id <> p_main_id
       AND (FIND_IN_SET(p_main_id, l.location_ids) > 0 OR FIND_IN_SET(l.location_id, v_main_ids) > 0)
    HAVING COUNT(*) > 0;
    IF v_msg IS NOT NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
  ELSE
    -- Склады: нет незавершённых документов между ними
    SELECT CONCAT('Между складами есть незавершённые документы: ',
                  GROUP_CONCAT(CONCAT('№ ', IFNULL(d.Doc_Number, d.Doc_Id)) SEPARATOR ', '),
                  '. Исполните или отмените их') INTO v_msg
      FROM hubtrade.doc_registry d
      JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = d.DocumentStatus_Id
      JOIN JSON_TABLE(CONCAT('[', v_ids, ',', p_main_id, ']'), '$[*]' COLUMNS (id INT PATH '$')) a ON a.id = d.LocationFrom_Id
      JOIN JSON_TABLE(CONCAT('[', v_ids, ',', p_main_id, ']'), '$[*]' COLUMNS (id INT PATH '$')) b ON b.id = d.LocationTo_Id
     WHERE d.LocationFrom_Id <> d.LocationTo_Id
       AND s.DocumentStatus_Code NOT IN ('EXECUTED', 'REJECTED', 'CANCELLED')
    HAVING COUNT(*) > 0;
    IF v_msg IS NOT NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
  END IF;

  -- Повторы наименований и КО среди вложенных мест после переноса
  SELECT CONCAT('У «', v_main_name, '» после объединения будут повторы мест: ',
                GROUP_CONCAT(DISTINCT CONCAT('«', c.location_name, '» (', IFNULL(c.location_code, ''), ')') SEPARATOR ', '),
                '. Сначала переименуйте или объедините эти места') INTO v_msg
    FROM global_db.locations c
    JOIN global_db.locations o
      ON o.location_id <> c.location_id
     AND o.location_type = 3
     AND (o.location_name = c.location_name OR o.location_code = c.location_code)
     AND (o.location_ParentId = p_main_id
          OR o.location_ParentId IN (SELECT j.id FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
                                      WHERE j.id <> p_main_id))
   WHERE c.location_type = 3
     AND c.location_ParentId IN (SELECT j.id FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
                                  WHERE j.id <> p_main_id)
  HAVING COUNT(*) > 0;
  IF v_msg IS NOT NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  START TRANSACTION;

  SET v_done = FALSE;          -- проверки выше (SELECT … INTO без строк) взводят обработчик NOT FOUND
  OPEN cur;
  merge_loop: LOOP
    FETCH cur INTO v_id;
    IF v_done THEN
      LEAVE merge_loop;
    END IF;

    -- Вложенные места — к основной записи
    UPDATE global_db.locations
       SET location_ParentId = p_main_id
     WHERE location_ParentId = v_id;

    -- Подтверждённый остаток есть только у одной из двух записей: второй — рассчитанный
    -- на ту же дату, иначе её операции до этой даты выпали бы из остатка
    INSERT INTO hubtrade.wh_balance_register
           (Location_Id, MGoodGroupId, BalanceReg_DateTime, BalanceReg_Qty, BalanceReg_Comment, create_at)
    SELECT n.Other_Id, n.MGoodGroupId, n.BalanceReg_DateTime, n.Qty, 'Объединение складов или мест', NOW()
      FROM (SELECT o.Other_Id, b.MGoodGroupId, b.BalanceReg_DateTime,
                   hubtrade.WhStock__NodeQty(o.Other_Id, b.MGoodGroupId, b.BalanceReg_DateTime) AS Qty
              FROM hubtrade.wh_balance_register b
              JOIN (SELECT p_main_id AS This_Id, v_id AS Other_Id
                     UNION ALL
                    SELECT v_id, p_main_id) o ON o.This_Id = b.Location_Id
              LEFT JOIN hubtrade.wh_balance_register x
                     ON x.Location_Id = o.Other_Id AND x.MGoodGroupId = b.MGoodGroupId
             WHERE x.BalanceReg_Id IS NULL) n;

    -- Точки остатков на одну дату по одному товару: складываем в строку основной
    UPDATE hubtrade.wh_balance_register m
      JOIN hubtrade.wh_balance_register x
        ON x.Location_Id = v_id
       AND x.MGoodGroupId = m.MGoodGroupId
       AND x.BalanceReg_DateTime = m.BalanceReg_DateTime
       SET m.BalanceReg_Qty = m.BalanceReg_Qty + x.BalanceReg_Qty,
           m.BalanceReg_Sum = m.BalanceReg_Sum + x.BalanceReg_Sum
     WHERE m.Location_Id = p_main_id;

    DELETE x
      FROM hubtrade.wh_balance_register x
      JOIN hubtrade.wh_balance_register m
        ON m.Location_Id = p_main_id
       AND m.MGoodGroupId = x.MGoodGroupId
       AND m.BalanceReg_DateTime = x.BalanceReg_DateTime
     WHERE x.Location_Id = v_id;

    -- Все ссылки (кроме дерева locations) — на основную запись
    CALL global_db.UpdatePlacesForeignKeys(p_main_id, v_id);

    DELETE FROM global_db.locations WHERE location_id = v_id;
  END LOOP;
  CLOSE cur;

  CALL global_db.Location__RebuildPaths(p_main_id);

  COMMIT;

  SELECT * FROM global_db.locations WHERE location_id = p_main_id;
END$$
DELIMITER ;

INSERT INTO hubtrade.right_objects (Right_Object_ParentId, Right_Object_Name, Right_Object_Code)
SELECT p.Right_Object_Id, 'Перенести остатки', 'WhStock.TRANSFER'
  FROM hubtrade.right_objects p
 WHERE p.Right_Object_Code = 'WhStock'
   AND NOT EXISTS (SELECT 1 FROM hubtrade.right_objects o WHERE o.Right_Object_Code = 'WhStock.TRANSFER');
CALL hubtrade.SetParentsIds4RightObjects(NULL);

-- Проверка: должно быть 8 и 1
SELECT (SELECT COUNT(*) FROM information_schema.ROUTINES
         WHERE ROUTINE_SCHEMA IN ('hubtrade', 'global_db')
           AND ROUTINE_NAME IN ('WhStock__NodeQty', 'WhStock__IsConfirmed', 'WhStock__Qty', 'WhStock_Get', 'WhStock_Transfer',
                                'WhDoc__CheckStock', 'WhDoc_CheckExecute', 'Location_Merge')) AS routines_ready,
       (SELECT COUNT(*) FROM hubtrade.right_objects
         WHERE Right_Object_Code = 'WhStock.TRANSFER' AND Right_Object_IsAction = 1) AS right_ready;
