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
END