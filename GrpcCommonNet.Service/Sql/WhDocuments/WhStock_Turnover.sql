CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhStock_Turnover`(
  IN p_location_id INT,          -- склад или место с вложенными; 0/NULL — все склады
  IN p_from        DATETIME,     -- начало периода (включительно); NULL — с самого начала
  IN p_to          DATETIME)     -- конец периода (включительно); NULL или позже текущего — сейчас
begin
-- ---------------------------------------------------------------------
-- Обороты товаров за период: MGoodGroupId, Income_Qty (приход),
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

  SELECT x.MGoodGroupId,
         SUM(IF(x.Qty > 0, x.Qty, 0))  AS Income_Qty,
         SUM(IF(x.Qty < 0, -x.Qty, 0)) AS Outcome_Qty
    FROM (SELECT o.Doc_Id, o.MGoodGroupId, SUM(o.Operation_Qty) AS Qty
            FROM hubtrade.wh_operations o
            JOIN global_db.locations loc ON loc.location_id = o.Location_Id
           WHERE o.Operation_Qty <> 0
             AND o.Operation_DateTime <= v_to
             AND (p_from IS NULL OR o.Operation_DateTime >= p_from)
             AND (v_location IS NULL OR FIND_IN_SET(v_location, loc.location_ids) > 0)
           GROUP BY o.Doc_Id, o.MGoodGroupId
          HAVING SUM(o.Operation_Qty) <> 0) x
   GROUP BY x.MGoodGroupId;
END