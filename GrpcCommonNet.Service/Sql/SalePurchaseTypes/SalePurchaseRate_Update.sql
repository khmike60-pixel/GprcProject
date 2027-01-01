CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`SalePurchaseRate_Update`(
  IN  p_id          INT,
  IN  p_date        DATETIME,       -- дата установки курсов (время отбрасывается)
  IN  p_rates       JSON,           -- [{"id":5,"rate1":13500,"rate2":13250}]: прайс-лист и конвертация
  IN  p_salary_rate DECIMAL(24,6),  -- курс выдачи
  IN  p_bank_res    DECIMAL(24,6),  -- безнал. в нал., резидент (%)
  IN  p_bank_nonres DECIMAL(24,6),  -- безнал. в нал., нерезидент (%)
  IN  p_cash_bank   DECIMAL(24,6),  -- нал. в безнал. (%)
  IN  p_vat         DECIMAL(24,6),  -- НДС (%)
  IN  p_oncost      DECIMAL(24,6),  -- накладные расходы (%)
  IN  p_maxprofit   DECIMAL(24,6),  -- максимальная рентабельность (%)
  IN  p_comment     VARCHAR(1000))
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Изменение курсов типа продажи/покупки.
--   * Проверенные или утверждённые курсы не меняются: сначала снимают
--     отметку (SalePurchaseRate_SetState).
--   * Проверки — SalePurchaseRate__Check.
-- Используется: SalePurchaseTypeRepository.UpdateSalePurchaseRateAsync
-- ---------------------------------------------------------------------
  DECLARE v_type      INT DEFAULT NULL;
  DECLARE v_confirmed INT DEFAULT 0;
  DECLARE v_checked   INT DEFAULT 0;
  DECLARE v_json      JSON;

  SELECT r.country_currency_id, IFNULL(r.priceparams_confirmed, 0), IFNULL(r.priceparams_checked, 0)
    INTO v_type, v_confirmed, v_checked
    FROM global_db.rfr_price_params r
   WHERE r.priceparams_id = p_id;
  IF v_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Курсы не найдены';
  END IF;
  IF v_confirmed <> 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Курсы утверждены: изменить их нельзя';
  END IF;
  IF v_checked <> 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Курсы проверены: сначала снимите проверку';
  END IF;

  CALL global_db.SalePurchaseRate__Check(p_id, v_type, p_date, p_rates, p_salary_rate, p_bank_res, p_bank_nonres,
                                         p_cash_bank, p_vat, p_oncost, p_maxprofit, p_comment, v_json);

  UPDATE global_db.rfr_price_params r
     SET r.priceparams_date                = DATE(p_date),
         r.priceparams_json                = v_json,
         r.priceparams_salary_rate         = ROUND(p_salary_rate, 2),
         r.priceparams_bank_to_cash_res    = ROUND(p_bank_res, 2),
         r.priceparams_bank_to_cash_nonres = ROUND(p_bank_nonres, 2),
         r.priceparams_cash_to_bank        = ROUND(p_cash_bank, 2),
         r.priceparams_VAT                 = ROUND(p_vat, 2),
         r.priceparams_oncost              = ROUND(p_oncost, 2),
         r.priceparams_maxprofit           = ROUND(p_maxprofit, 2),
         r.priceparams_comment             = NULLIF(TRIM(p_comment), '')
   WHERE r.priceparams_id = p_id
     AND IFNULL(r.priceparams_confirmed, 0) = 0
     AND IFNULL(r.priceparams_checked, 0) = 0;
END