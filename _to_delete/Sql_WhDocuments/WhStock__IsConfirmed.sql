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
END