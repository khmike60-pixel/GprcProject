-- 80. Курсы используемых валют: проверенные курсы закрыты для правки и удаления
--     так же, как утверждённые (общее правило для «Проверен» и «Утверждён»).
--     * global_db.SalePurchaseRate_Update — раньше правка снимала проверку,
--       теперь сначала нужно снять отметку.
--     * global_db.SalePurchaseRate_Delete — проверенные не удаляются.
--     * В global_db.SalePurchaseRate_SetState изменён только комментарий.
--     Таблицы, данные и триггеры не меняются. Нужны скрипты 76 и 77.
--     Скрипт можно выполнять повторно.

DROP PROCEDURE IF EXISTS global_db.SalePurchaseRate_Update;
DELIMITER $$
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
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS global_db.SalePurchaseRate_Delete;
DELIMITER $$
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
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS global_db.SalePurchaseRate_SetState;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`SalePurchaseRate_SetState`(
  IN p_id        INT,
  IN p_checked   TINYINT,           -- 1 — проверить, 0 — снять проверку, NULL — не менять
  IN p_confirmed TINYINT,           -- 1 — утвердить, 0 — снять утверждение, NULL — не менять
  IN p_user_id   INT)               -- кто проверяет или утверждает
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Проверка и утверждение курсов типа продажи/покупки.
--   * Проверка и утверждение независимы: утвердить можно и без проверки.
--   * Если отметка уже стоит, её автор и дата не меняются.
--   * Проверенные или утверждённые курсы закрыты для правки и удаления
--     (SalePurchaseRate_Update, SalePurchaseRate_Delete).
-- Используется: SalePurchaseTypeRepository.UpdateSalePurchaseRateAsync
-- ---------------------------------------------------------------------
  DECLARE v_found INT DEFAULT 0;

  SELECT COUNT(*) INTO v_found FROM global_db.rfr_price_params r WHERE r.priceparams_id = p_id;
  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Курсы не найдены';
  END IF;
  IF IFNULL(p_user_id, 0) <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не определён пользователь';
  END IF;

  IF p_checked IS NOT NULL THEN
    UPDATE global_db.rfr_price_params r
       SET r.priceparams_checked    = IF(p_checked <> 0, 1, 0),
           r.priceparams_checker_id = IF(p_checked <> 0, p_user_id, NULL),
           r.priceparams_check_date = IF(p_checked <> 0, NOW(), NULL)
     WHERE r.priceparams_id = p_id
       AND (IFNULL(r.priceparams_checked, 0) <> 0) <> (p_checked <> 0);
  END IF;

  IF p_confirmed IS NOT NULL THEN
    UPDATE global_db.rfr_price_params r
       SET r.priceparams_confirmed    = IF(p_confirmed <> 0, 1, 0),
           r.priceparams_confirmer_id = IF(p_confirmed <> 0, p_user_id, NULL),
           r.priceparams_conf_date    = IF(p_confirmed <> 0, NOW(), NULL)
     WHERE r.priceparams_id = p_id
       AND (IFNULL(r.priceparams_confirmed, 0) <> 0) <> (p_confirmed <> 0);
  END IF;
END$$
DELIMITER ;

-- Проверка: должно быть 3
SELECT COUNT(*) AS procedures_ready
  FROM information_schema.ROUTINES
 WHERE ROUTINE_SCHEMA = 'global_db'
   AND ROUTINE_NAME IN ('SalePurchaseRate_Update', 'SalePurchaseRate_Delete', 'SalePurchaseRate_SetState');
