CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhStock_Turnover`(
  IN p_location_id INT,          -- склад или место с вложенными; 0/NULL — все склады
  IN p_from        DATETIME,     -- начало периода (включительно); NULL — с самого начала
  IN p_to          DATETIME,     -- конец периода (включительно); NULL или позже текущего — сейчас
  IN p_warehouse_ids TEXT,       -- только эти склады (Id через запятую; '' — ни одного); NULL — без ограничения
  IN p_by_location TINYINT)      -- 1 — по каждому складу и месту отдельно
begin
-- ---------------------------------------------------------------------
-- Обороты товаров за период: Location_Id (0, если не p_by_location), MGoodGroupId, Income_Qty (приход),
-- Outcome_Qty (расход, положительное число).
--   * Строки одного документа по товару сворачиваются: перемещение внутри
--     выбранного склада (или места с вложенными) — не приход и не расход.
--     Перемещение между складами — два документа: по «всем складам» оно даёт
--     и расход, и приход.
--   * Брони в обороты не входят (Operation_Qty = 0).
--   * Остаток на конец = остаток на начало + приход − расход; остатки —
--     WhStock_Get.
-- Используется: WhDocumentRepository.ListStockAsync (форма остатков)
-- ---------------------------------------------------------------------
  DECLARE v_location INT DEFAULT NULLIF(p_location_id, 0);
  DECLARE v_to       DATETIME DEFAULT LEAST(IFNULL(p_to, NOW()), NOW());

  SELECT x.Location_Id, x.MGoodGroupId,
         SUM(IF(x.Qty > 0, x.Qty, 0))  AS Income_Qty,
         SUM(IF(x.Qty < 0, -x.Qty, 0)) AS Outcome_Qty
    FROM (SELECT o.Doc_Id, o.Location_Id, o.MGoodGroupId, SUM(o.Operation_Qty) AS Qty
            FROM (SELECT p.Doc_Id, IF(p_by_location = 1, p.Location_Id, 0) AS Location_Id, p.MGoodGroupId, p.Operation_Qty
                    FROM hubtrade.wh_operations p
                    JOIN global_db.locations loc ON loc.location_id = p.Location_Id
                   WHERE p.Operation_Qty <> 0
                     AND p.Operation_DateTime <= v_to
                     AND (p_from IS NULL OR p.Operation_DateTime >= p_from)
                     AND (v_location IS NULL OR FIND_IN_SET(v_location, loc.location_ids) > 0)
                     AND (p_warehouse_ids IS NULL OR FIND_IN_SET(global_db.Location__WarehouseId(loc.location_ids), p_warehouse_ids) > 0)) o
           GROUP BY o.Doc_Id, o.Location_Id, o.MGoodGroupId
          HAVING SUM(o.Operation_Qty) <> 0) x
   GROUP BY x.Location_Id, x.MGoodGroupId;
END