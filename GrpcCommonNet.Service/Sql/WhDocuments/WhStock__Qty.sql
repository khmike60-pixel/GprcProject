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
END