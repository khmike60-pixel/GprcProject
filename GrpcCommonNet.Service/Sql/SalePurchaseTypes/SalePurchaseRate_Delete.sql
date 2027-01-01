CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`SalePurchaseRate_Delete`(
  IN  p_id          INT)
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Удаление курсов типа продажи/покупки. Проверенные или утверждённые
-- не удаляются.
-- Используется: SalePurchaseTypeRepository.DeleteSalePurchaseRateAsync
-- ---------------------------------------------------------------------
  DECLARE v_locked INT DEFAULT 0;
  DECLARE v_msg    VARCHAR(200);

  SELECT IFNULL(r.priceparams_confirmed, 0) <> 0 OR IFNULL(r.priceparams_checked, 0) <> 0,
         CONCAT('Курсы на ', DATE_FORMAT(r.priceparams_date, '%d.%m.%Y'),
                IF(IFNULL(r.priceparams_confirmed, 0) <> 0, ' утверждены', ' проверены'))
    INTO v_locked, v_msg
    FROM global_db.rfr_price_params r
   WHERE r.priceparams_id = p_id;
  IF v_locked THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  DELETE FROM global_db.rfr_price_params
   WHERE priceparams_id = p_id
     AND IFNULL(priceparams_confirmed, 0) = 0
     AND IFNULL(priceparams_checked, 0) = 0;
END