CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`SalePurchaseRate_Create`(
  IN  p_type_id     INT,            -- тип продажи/покупки
  IN  p_date        DATETIME,       -- дата установки курсов (время отбрасывается)
  IN  p_rates       JSON,           -- [{"id":5,"rate1":13500,"rate2":13250}]: прайс-лист и конвертация
  IN  p_salary_rate DECIMAL(24,6),  -- курс выдачи
  IN  p_bank_res    DECIMAL(24,6),  -- безнал. в нал., резидент (%)
  IN  p_bank_nonres DECIMAL(24,6),  -- безнал. в нал., нерезидент (%)
  IN  p_cash_bank   DECIMAL(24,6),  -- нал. в безнал. (%)
  IN  p_vat         DECIMAL(24,6),  -- НДС (%)
  IN  p_oncost      DECIMAL(24,6),  -- накладные расходы (%)
  IN  p_maxprofit   DECIMAL(24,6),  -- максимальная рентабельность (%)
  IN  p_comment     VARCHAR(1000),
  OUT p_id          INT)
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Новые курсы типа продажи/покупки на дату: не проверены, не утверждены.
--   * Проверки — SalePurchaseRate__Check.
--   * Другие программы берут последнюю запись на дату, не глядя на
--     утверждение: новые курсы действуют сразу.
-- Результат: p_id — Id записи.
-- Используется: SalePurchaseTypeRepository.CreateSalePurchaseRateAsync
-- ---------------------------------------------------------------------
  DECLARE v_json JSON;

  CALL global_db.SalePurchaseRate__Check(NULL, p_type_id, p_date, p_rates, p_salary_rate, p_bank_res, p_bank_nonres,
                                         p_cash_bank, p_vat, p_oncost, p_maxprofit, p_comment, v_json);

  INSERT INTO global_db.rfr_price_params
         (country_currency_id, priceparams_date, priceparams_json, priceparams_salary_rate,
          priceparams_bank_to_cash_res, priceparams_bank_to_cash_nonres, priceparams_cash_to_bank,
          priceparams_VAT, priceparams_oncost, priceparams_maxprofit,
          priceparams_checked, priceparams_confirmed, priceparams_comment)
  VALUES (p_type_id, DATE(p_date), v_json, ROUND(p_salary_rate, 2),
          ROUND(p_bank_res, 2), ROUND(p_bank_nonres, 2), ROUND(p_cash_bank, 2),
          ROUND(p_vat, 2), ROUND(p_oncost, 2), ROUND(p_maxprofit, 2),
          0, 0, NULLIF(TRIM(p_comment), ''));

  SET p_id = LAST_INSERT_ID();
END
