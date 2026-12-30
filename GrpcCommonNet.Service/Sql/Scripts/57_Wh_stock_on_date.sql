-- =====================================================================
-- 57. Остатки на дату: бронь тоже считается на дату
-- ---------------------------------------------------------------------
-- Выполнять после 56. Прежние сервер и клиент со скриптом работают.
-- Таблицы и триггеры не меняются.
--   Изменена WhStock_Get: занятое (брони, непринятые отгрузки на другой
--   склад) — на запрошенный момент по истории статусов, а не сейчас.
-- Скрипт можно выполнить повторно.
-- =====================================================================
SET NAMES utf8mb4;
SET @old_mode = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES';

DROP PROCEDURE IF EXISTS hubtrade.WhStock_Get;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhStock_Get`(
  IN p_location_id INT,          -- склад или место; 0/NULL — все склады
  IN p_good_id     INT,          -- товар; 0/NULL — все
  IN p_datetime    DATETIME)     -- на момент (включительно); NULL — сейчас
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
-- Занятое на прошлый момент — по истории статусов документов. Бронь занимает
--   товар до даты складской операции отгрузки, созданной из неё: статус брони
--   мог смениться позже (фактическая дата отгрузки — задним числом).
-- Используется: WhDocumentRepository.ListStockAsync (форма остатков)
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
    SELECT x.LocationFrom_Id, l.MGoodGroupId, SUM(l.WhDocLine_Qty)
      FROM (SELECT r.Doc_Id, r.LocationFrom_Id, hubtrade.WhDoc__BaseCode(r.DocumentType_Id) AS Base_Code,
                   -- статус на момент v_dt
                   IF(r.Status_Date <= v_dt, r.DocumentStatus_Id,
                      (SELECT h.To_Status_Id
                         FROM hubtrade.document_status_history h
                        WHERE h.Doc_Id = r.Doc_Id AND h.Status_Date <= v_dt
                        ORDER BY h.Status_Date DESC, h.History_Id DESC
                        LIMIT 1)) AS Status_Id
              FROM hubtrade.doc_registry r
              JOIN global_db.locations loc ON loc.location_id = r.LocationFrom_Id
             WHERE v_location IS NULL OR FIND_IN_SET(v_location, loc.location_ids) > 0) x
      JOIN hubtrade.wh_documents d ON d.WhDocument_Id = x.Doc_Id
      JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = x.Status_Id
      JOIN hubtrade.wh_document_lines l ON l.WhDocument_Id = x.Doc_Id
     WHERE (v_good IS NULL OR l.MGoodGroupId = v_good)
       AND ((x.Base_Code = 'Request_Reserve' AND s.DocumentStatus_Code = 'EXECUTED'
            AND (d.Reserve_Date_From IS NULL OR d.Reserve_Date_From <= DATE(v_dt))
            AND (d.Reserve_Date_To   IS NULL OR d.Reserve_Date_To   >= DATE(v_dt))
            AND NOT EXISTS (SELECT 1
                              FROM hubtrade.doc_registry q
                              JOIN hubtrade.wh_operations o ON o.Doc_Id = q.Doc_Id
                             WHERE q.Basis_Id = x.Doc_Id AND o.Operation_DateTime <= v_dt))
        OR (x.Base_Code = 'Order_TransferOut' AND s.DocumentStatus_Code = 'CONFIRMED'))
     GROUP BY x.LocationFrom_Id, l.MGoodGroupId;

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

SET SESSION sql_mode = @old_mode;

-- ---------------------------------------------------------------------
-- Проверка: остатки сейчас и на конец вчерашнего дня
-- ---------------------------------------------------------------------
CALL hubtrade.WhStock_Get(0, 0, NULL);
CALL hubtrade.WhStock_Get(0, 0, CURDATE() - INTERVAL 1 SECOND);
