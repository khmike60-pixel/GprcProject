CREATE DEFINER=`bookkeep`@`%` FUNCTION `hubtrade`.`WhStock__ConfirmedAt`() RETURNS datetime
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: момент подтверждённых остатков — единый для всего реестра
-- (wh_balance_register). NULL — остатки не подтверждались.
--   Операция не позже этого момента текущие остатки не меняет.
--   Запись читается с блокировкой: пока документ проводится, перенос
--   остатков (WhStock_Transfer) ждёт, и дата под ним не сменится.
-- Используется: WhDoc__Post, WhDoc__CheckStock, WhDoc_CheckExecute
-- ---------------------------------------------------------------------
  DECLARE v_dt DATETIME DEFAULT NULL;
  DECLARE CONTINUE HANDLER FOR NOT FOUND BEGIN END;

  SELECT b.BalanceReg_DateTime INTO v_dt
    FROM hubtrade.wh_balance_register b
   ORDER BY b.BalanceReg_Id
   LIMIT 1
     FOR SHARE;
  RETURN v_dt;
END