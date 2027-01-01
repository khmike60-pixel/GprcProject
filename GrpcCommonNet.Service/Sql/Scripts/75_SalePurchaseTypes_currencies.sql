-- 75. Типы продаж/покупок: используемые валюты.
--     * global_db.SalePurchaseType_SetCurrencies — список валют типа целиком.
--     * Валюту, по которой у типа уже есть курсы, убрать нельзя; валюта
--       страны в список не входит.
--     Таблицы, данные и триггеры не меняются.
--     Скрипт можно выполнять повторно.

DROP PROCEDURE IF EXISTS global_db.SalePurchaseType_SetCurrencies;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`SalePurchaseType_SetCurrencies`(
  IN p_id           INT,
  IN p_currency_ids JSON)           -- Id валют по порядку: [5,30,43]; [] — ни одной
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Используемые валюты типа продажи/покупки (currency_in_use): валюты,
-- по которым хранятся курсы. Список задаётся целиком.
--   * Порядок сохраняется: прежние процедуры записывают курсы по порядку
--     валют, поэтому новая валюта добавляется в конец.
--   * Валюта страны не указывается: она учитывается всегда.
--   * Валюту, по которой у типа уже есть курсы, убрать нельзя.
--   * Утверждение типа не меняется.
-- Используется: SalePurchaseTypeRepository.UpdateSalePurchaseTypeAsync
-- ---------------------------------------------------------------------
  DECLARE v_found INT DEFAULT 0;
  DECLARE v_own   INT DEFAULT NULL;
  DECLARE v_old   JSON DEFAULT NULL;
  DECLARE v_new   JSON DEFAULT JSON_ARRAY();
  DECLARE v_msg   VARCHAR(500) DEFAULT NULL;
  DECLARE v_id    INT;
  DECLARE v_code  VARCHAR(50);
  DECLARE i       INT DEFAULT 0;

  SELECT 1, t.CurrencyId, t.currency_in_use
    INTO v_found, v_own, v_old
    FROM global_db.rfr_country_currency t
   WHERE t.id = p_id
     FOR UPDATE;
  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип продажи/покупки не найден';
  END IF;
  IF p_currency_ids IS NULL OR JSON_TYPE(p_currency_ids) <> 'ARRAY' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не задан список валют';
  END IF;

  WHILE i < JSON_LENGTH(p_currency_ids) DO
    SET v_id = JSON_EXTRACT(p_currency_ids, CONCAT('$[', i, ']'));
    SET v_code = (SELECT c.Abbrev FROM global_db.rfr_currency c WHERE c.CurrencyId = v_id LIMIT 1);
    IF v_code IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Валюта не найдена';
    END IF;
    IF v_id = v_own THEN
      SET v_msg = CONCAT(v_code, ' — валюта страны, она учитывается всегда');
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
    IF JSON_CONTAINS(v_new, JSON_OBJECT('id', v_id)) THEN
      SET v_msg = CONCAT('Валюта ', v_code, ' указана дважды');
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
    SET v_new = JSON_ARRAY_APPEND(v_new, '$', JSON_OBJECT('id', v_id, 'code', v_code));
    SET i = i + 1;
  END WHILE;

  SELECT GROUP_CONCAT(DISTINCT o.code ORDER BY o.code SEPARATOR ', ')
    INTO v_msg
    FROM JSON_TABLE(IFNULL(v_old, JSON_ARRAY()), '$[*]'
           COLUMNS (id INT PATH '$.id', code VARCHAR(50) CHARACTER SET utf8mb4 PATH '$.code')) o
   WHERE NOT JSON_CONTAINS(v_new, JSON_OBJECT('id', o.id))
     AND EXISTS (SELECT 1 FROM global_db.rfr_price_params r
                  WHERE r.country_currency_id = p_id
                    AND JSON_CONTAINS(r.priceparams_json, JSON_OBJECT('id', o.id)));
  IF v_msg IS NOT NULL THEN
    SET v_msg = CONCAT('Нельзя убрать валюту, по которой уже есть курсы: ', v_msg);
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  UPDATE global_db.rfr_country_currency t
     SET t.currency_in_use = IF(JSON_LENGTH(v_new) = 0, NULL, v_new)
   WHERE t.id = p_id;
END$$
DELIMITER ;

-- Проверка: должно быть 1
SELECT COUNT(*) AS procedures_ready
  FROM information_schema.ROUTINES
 WHERE ROUTINE_SCHEMA = 'global_db'
   AND ROUTINE_NAME = 'SalePurchaseType_SetCurrencies';
