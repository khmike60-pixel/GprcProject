-- 76. Курсы используемых валют (rfr_price_params): создание, изменение, удаление.
--     * global_db.SalePurchaseRate_Create, _Update, _Delete,
--       служебная SalePurchaseRate__Check.
--     * На дату у типа одна запись; нужны оба курса по каждой используемой
--       валюте. Утверждённые курсы не меняются и не удаляются.
--     Таблицы, данные и триггеры не меняются. Прежние процедуры
--     (update_priceparams и другие) остаются.
--     Скрипт можно выполнять повторно.

DROP PROCEDURE IF EXISTS global_db.SalePurchaseRate__Check;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`SalePurchaseRate__Check`(
  IN  p_id          INT,            -- изменяемая запись; NULL — новая
  IN  p_type_id     INT,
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
  OUT p_json        JSON)           -- курсы для записи: в порядке используемых валют, с кодами
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: проверка курсов типа продажи/покупки перед записью.
--   * На дату у типа одна запись.
--   * Оба курса нужны по каждой используемой валюте типа и больше нуля;
--     других валют в списке быть не должно.
--   * Курс выдачи больше нуля; проценты — от 0 до 999,99.
-- Результат: p_json — в том же виде, что пишет update_priceparams.
-- Используется: SalePurchaseRate_Create, SalePurchaseRate_Update
-- ---------------------------------------------------------------------
  DECLARE v_msg   VARCHAR(500) DEFAULT NULL;
  DECLARE v_found INT DEFAULT 0;
  DECLARE v_used  JSON DEFAULT NULL;
  DECLARE v_id    INT;
  DECLARE v_code  VARCHAR(50);
  DECLARE v_rate1 DECIMAL(24,6);
  DECLARE v_rate2 DECIMAL(24,6);
  DECLARE i       INT DEFAULT 0;

  SET p_json = NULL;

  SELECT 1, t.currency_in_use INTO v_found, v_used
    FROM global_db.rfr_country_currency t
   WHERE t.id = p_type_id;
  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип продажи/покупки не найден';
  END IF;
  IF IFNULL(JSON_LENGTH(v_used), 0) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'У типа нет используемых валют: сначала добавьте их';
  END IF;

  IF p_date IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указана дата курсов';
  END IF;
  IF EXISTS (SELECT 1 FROM global_db.rfr_price_params r
              WHERE r.country_currency_id = p_type_id
                AND r.priceparams_date >= DATE(p_date)
                AND r.priceparams_date <  DATE(p_date) + INTERVAL 1 DAY
                AND r.priceparams_id <> IFNULL(p_id, 0)) THEN
    SET v_msg = CONCAT('На ', DATE_FORMAT(p_date, '%d.%m.%Y'), ' курсы этого типа уже есть');
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  IF IFNULL(p_salary_rate, 0) <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указан курс выдачи';
  END IF;

  SELECT CONCAT(x.title, ': укажите значение от 0 до 999,99') INTO v_msg
    FROM (SELECT 1 AS n, p_bank_res AS v, 'Безнал. в нал. (резидент)' AS title
          UNION ALL SELECT 2, p_bank_nonres, 'Безнал. в нал. (нерезидент)'
          UNION ALL SELECT 3, p_cash_bank,   'Нал. в безнал.'
          UNION ALL SELECT 4, p_vat,         'НДС'
          UNION ALL SELECT 5, p_oncost,      'Накладные расходы'
          UNION ALL SELECT 6, p_maxprofit,   'Рентабельность') x
   WHERE x.v IS NULL OR x.v < 0 OR x.v > 999.99
   ORDER BY x.n
   LIMIT 1;
  IF v_msg IS NOT NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  IF CHAR_LENGTH(IFNULL(p_comment, '')) > 255 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Комментарий длиннее 255 символов';
  END IF;

  IF p_rates IS NULL OR JSON_TYPE(p_rates) <> 'ARRAY' OR JSON_LENGTH(p_rates) <> JSON_LENGTH(v_used) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Состав валют типа изменился: обновите список и повторите';
  END IF;

  SET p_json = JSON_ARRAY();
  WHILE i < JSON_LENGTH(v_used) DO
    SET v_id   = JSON_EXTRACT(v_used, CONCAT('$[', i, '].id'));
    SET v_code = JSON_UNQUOTE(JSON_EXTRACT(v_used, CONCAT('$[', i, '].code')));
    SET v_found = 0, v_rate1 = NULL, v_rate2 = NULL;

    SELECT COUNT(*), MAX(j.rate1), MAX(j.rate2)
      INTO v_found, v_rate1, v_rate2
      FROM JSON_TABLE(p_rates, '$[*]' COLUMNS (id    INT           PATH '$.id',
                                               rate1 DECIMAL(24,6) PATH '$.rate1',
                                               rate2 DECIMAL(24,6) PATH '$.rate2')) j
     WHERE j.id = v_id;
    IF v_found <> 1 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Состав валют типа изменился: обновите список и повторите';
    END IF;
    IF IFNULL(v_rate1, 0) <= 0 OR IFNULL(v_rate2, 0) <= 0 THEN
      SET v_msg = CONCAT(v_code, ': укажите оба курса — прайс-листа и конвертации');
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;

    SET p_json = JSON_ARRAY_APPEND(p_json, '$', JSON_OBJECT('id', v_id, 'code', v_code,
                   'rate1', CAST(v_rate1 AS DECIMAL(20,2)), 'rate2', CAST(v_rate2 AS DECIMAL(20,2))));
    SET i = i + 1;
  END WHILE;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS global_db.SalePurchaseRate_Create;
DELIMITER $$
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
END$$
DELIMITER ;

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
--   * Утверждённые курсы не меняются.
--   * Проверка снимается: проверяли прежние значения.
--   * Проверки — SalePurchaseRate__Check.
-- Используется: SalePurchaseTypeRepository.UpdateSalePurchaseRateAsync
-- ---------------------------------------------------------------------
  DECLARE v_type      INT DEFAULT NULL;
  DECLARE v_confirmed INT DEFAULT 0;
  DECLARE v_json      JSON;

  SELECT r.country_currency_id, IFNULL(r.priceparams_confirmed, 0) INTO v_type, v_confirmed
    FROM global_db.rfr_price_params r
   WHERE r.priceparams_id = p_id;
  IF v_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Курсы не найдены';
  END IF;
  IF v_confirmed <> 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Курсы утверждены: изменить их нельзя';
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
         r.priceparams_checked             = 0,
         r.priceparams_checker_id          = NULL,
         r.priceparams_check_date          = NULL,
         r.priceparams_comment             = NULLIF(TRIM(p_comment), '')
   WHERE r.priceparams_id = p_id
     AND IFNULL(r.priceparams_confirmed, 0) = 0;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS global_db.SalePurchaseRate_Delete;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`SalePurchaseRate_Delete`(
  IN  p_id          INT)
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Удаление курсов типа продажи/покупки. Утверждённые не удаляются.
-- Используется: SalePurchaseTypeRepository.DeleteSalePurchaseRateAsync
-- ---------------------------------------------------------------------
  DECLARE v_confirmed INT DEFAULT NULL;
  DECLARE v_msg       VARCHAR(200);

  SELECT IFNULL(r.priceparams_confirmed, 0), CONCAT('Курсы на ', DATE_FORMAT(r.priceparams_date, '%d.%m.%Y'), ' утверждены')
    INTO v_confirmed, v_msg
    FROM global_db.rfr_price_params r
   WHERE r.priceparams_id = p_id;
  IF v_confirmed <> 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  DELETE FROM global_db.rfr_price_params
   WHERE priceparams_id = p_id
     AND IFNULL(priceparams_confirmed, 0) = 0;
END$$
DELIMITER ;

-- Проверка: должно быть 4
SELECT COUNT(*) AS procedures_ready
  FROM information_schema.ROUTINES
 WHERE ROUTINE_SCHEMA = 'global_db'
   AND ROUTINE_NAME IN ('SalePurchaseRate__Check', 'SalePurchaseRate_Create', 'SalePurchaseRate_Update', 'SalePurchaseRate_Delete');
