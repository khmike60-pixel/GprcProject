CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`SalePurchaseType_Create`(
  IN  p_name        VARCHAR(1000),  -- наименование (comment)
  IN  p_country_id  INT,            -- страна (locations, тип 0)
  IN  p_currency_id INT,            -- валюта страны
  IN  p_main_id     INT,            -- основная валюта
  IN  p_salary_id   INT,            -- валюта выдачи
  IN  p_cross_id    INT,            -- кросс-валюта
  OUT p_id          INT)
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Создание типа продажи/покупки.
--   * Проверки — SalePurchaseType__Check.
--   * Новый тип не утверждён, не «по умолчанию», без используемых валют.
--   * ID_M_COUNTRY — прежняя колонка страны, её читают другие программы:
--     пишется то же значение, что в ID_M_GEOCOUNTRY.
-- Результат: p_id — Id нового типа.
-- Используется: SalePurchaseTypeRepository.CreateSalePurchaseTypeAsync
-- ---------------------------------------------------------------------
  CALL global_db.SalePurchaseType__Check(NULL, p_name, p_country_id, p_currency_id, p_main_id, p_salary_id, p_cross_id);

  INSERT INTO global_db.rfr_country_currency
         (comment, ID_M_COUNTRY, ID_M_GEOCOUNTRY, CurrencyId, main_currency_id,
          salary_currency_id, cross_rate_currency_id, confirmed, by_default)
  VALUES (TRIM(p_name), p_country_id, p_country_id, p_currency_id, p_main_id,
          p_salary_id, p_cross_id, 0, 0);

  SET p_id = LAST_INSERT_ID();
END
