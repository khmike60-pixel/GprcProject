CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`SalePurchaseType_Update`(
  IN  p_id          INT,
  IN  p_name        VARCHAR(1000),  -- наименование (comment)
  IN  p_country_id  INT,            -- страна (locations, тип 0)
  IN  p_currency_id INT,            -- валюта страны
  IN  p_main_id     INT,            -- основная валюта
  IN  p_salary_id   INT,            -- валюта выдачи
  IN  p_cross_id    INT)            -- кросс-валюта
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Изменение типа продажи/покупки: наименование, страна, валюты.
--   * Проверенный или утверждённый тип не меняется (SalePurchaseType__Changed).
--   * Проверки — SalePurchaseType__Check.
--   * Утверждение, «по умолчанию» и используемые валюты не меняются.
-- Используется: SalePurchaseTypeRepository.UpdateSalePurchaseTypeAsync
-- ---------------------------------------------------------------------
  DECLARE v_found INT DEFAULT 0;

  SELECT COUNT(*) INTO v_found FROM global_db.rfr_country_currency t WHERE t.id = p_id;
  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип продажи/покупки не найден';
  END IF;
  CALL global_db.SalePurchaseType__Changed(p_id);

  CALL global_db.SalePurchaseType__Check(p_id, p_name, p_country_id, p_currency_id, p_main_id, p_salary_id, p_cross_id);

  UPDATE global_db.rfr_country_currency t
     SET t.comment                = TRIM(p_name),
         t.ID_M_COUNTRY           = IF(t.ID_M_GEOCOUNTRY <=> p_country_id, t.ID_M_COUNTRY, p_country_id),
         t.ID_M_GEOCOUNTRY        = p_country_id,
         t.CurrencyId             = p_currency_id,
         t.main_currency_id       = p_main_id,
         t.salary_currency_id     = p_salary_id,
         t.cross_rate_currency_id = p_cross_id
   WHERE t.id = p_id;
END