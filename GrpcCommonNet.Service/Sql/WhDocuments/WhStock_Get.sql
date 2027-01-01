CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhStock_Get`(
  IN p_location_id INT,          -- склад или место; 0/NULL — все склады
  IN p_good_id     INT,          -- товар; 0/NULL — все
  IN p_datetime    DATETIME,     -- на момент (включительно); NULL или позже текущего — сейчас
  IN p_warehouse_ids TEXT)       -- только эти склады (Id через запятую; '' — ни одного); NULL — без ограничения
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
-- Занятое — строки документов, которые держали товар на этот момент
--   (WhDoc__IsReserved): по статусам заявок на бронь и отгрузок на другой склад.
--   От подтверждённых остатков не зависит.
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
     AND (p_warehouse_ids IS NULL OR FIND_IN_SET(global_db.Location__WarehouseId(loc.location_ids), p_warehouse_ids) > 0)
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
      FROM (SELECT r.Doc_Id, r.LocationFrom_Id
              FROM (SELECT dt.DocumentType_Id, hubtrade.WhDoc__BaseCode(dt.DocumentType_Id) AS Base_Code
                      FROM hubtrade.documenttypes dt) b
              JOIN hubtrade.doc_registry r ON r.DocumentType_Id = b.DocumentType_Id
              JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
              JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
              JOIN global_db.locations loc ON loc.location_id = r.LocationFrom_Id
             WHERE (v_location IS NULL OR FIND_IN_SET(v_location, loc.location_ids) > 0)
               AND (p_warehouse_ids IS NULL OR FIND_IN_SET(global_db.Location__WarehouseId(loc.location_ids), p_warehouse_ids) > 0)
               -- отбор для скорости: занимает сейчас или перестал занимать позже этого момента
               AND (b.Base_Code = 'Request_Reserve' AND (s.DocumentStatus_Code = 'EXECUTED' OR r.Status_Date > v_dt)
                 OR b.Base_Code = 'Order_TransferOut' AND (s.DocumentStatus_Code IN ('CONFIRMED', 'INPROCESS') OR r.Status_Date > v_dt))
               AND (d.Reserve_Date_To IS NULL OR d.Reserve_Date_To >= DATE(v_dt))
               AND hubtrade.WhDoc__IsReserved(r.Doc_Id, v_dt) = 1) x
      JOIN hubtrade.wh_document_lines l ON l.WhDocument_Id = x.Doc_Id
      JOIN global_db.rfr_goods_tree g ON g.MGoodGroupId = l.MGoodGroupId
     WHERE IFNULL(g.IsService, 0) = 0
       AND (v_good IS NULL OR l.MGoodGroupId = v_good)
     GROUP BY x.LocationFrom_Id, l.MGoodGroupId
    HAVING SUM(l.WhDocLine_Qty) <> 0;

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
END