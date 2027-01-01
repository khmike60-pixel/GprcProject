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
END