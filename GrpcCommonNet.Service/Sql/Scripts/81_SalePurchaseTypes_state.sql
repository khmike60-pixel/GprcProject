-- 81. Типы продаж (покупок): «Проверить» и «Утвердить».
--     * global_db.rfr_country_currency — колонки checked, check_id, check_date
--       (для утверждения confirmed, conf_id, conf_date уже есть).
--     * Новые: SalePurchaseType__Changed, SalePurchaseType_SetState.
--     * SalePurchaseType_Update, SalePurchaseType_SetCurrencies — проверенный или
--       утверждённый тип и список его валют не меняются.
--     * SalePurchaseType__Check — запрет для утверждённых перенесён в __Changed.
--     Данные, права и триггеры не меняются. Процедуры других программ не меняются.
--     Скрипт можно выполнять повторно.

SET @ddl = IF((SELECT COUNT(*) FROM information_schema.COLUMNS
                WHERE TABLE_SCHEMA = 'global_db' AND TABLE_NAME = 'rfr_country_currency' AND COLUMN_NAME = 'checked') = 0,
  'ALTER TABLE global_db.rfr_country_currency
     ADD COLUMN checked TINYINT NULL COMMENT ''Признак, что запись проверена'',
     ADD COLUMN check_id INT NULL COMMENT ''Id пользователя, проверившего запись'',
     ADD COLUMN check_date DATETIME NULL COMMENT ''Дата проверки''',
  'DO 0');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

DROP PROCEDURE IF EXISTS global_db.SalePurchaseType__Changed;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`SalePurchaseType__Changed`(
  IN  p_id          INT)            -- тип, который сейчас изменят
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: вызывается перед изменением типа продажи/покупки и списка
-- его используемых валют.
--   * Проверенный или утверждённый тип не меняется — ошибка: сначала
--     снимают отметку (SalePurchaseType_SetState).
-- Используется: SalePurchaseType_Update, SalePurchaseType_SetCurrencies
-- ---------------------------------------------------------------------
  DECLARE v_msg VARCHAR(128) DEFAULT NULL;

  SELECT CONCAT('Тип «', LEFT(t.comment, 50), '» ',
                CASE WHEN IFNULL(t.confirmed, 0) = 0 THEN 'проверен: сначала снимите проверку'
                     WHEN IFNULL(t.checked, 0) = 0   THEN 'утверждён: сначала снимите утверждение'
                     ELSE 'проверен и утверждён: сначала снимите обе отметки' END) INTO v_msg
    FROM global_db.rfr_country_currency t
   WHERE t.id = p_id AND (IFNULL(t.confirmed, 0) <> 0 OR IFNULL(t.checked, 0) <> 0);
  IF v_msg IS NOT NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS global_db.SalePurchaseType_SetState;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`SalePurchaseType_SetState`(
  IN  p_id          INT,
  IN  p_checked     TINYINT,        -- 1 — проверить, 0 — снять проверку, NULL — не менять
  IN  p_confirmed   TINYINT,        -- 1 — утвердить, 0 — снять утверждение, NULL — не менять
  IN  p_user_id     INT)            -- кто проверяет или утверждает
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Проверка и утверждение типа продажи/покупки (право на кнопки проверяет
-- клиент).
--   * Проверка и утверждение независимы: утвердить можно и без проверки.
--   * Если отметка уже стоит, её автор и дата не меняются.
--   * Проверенный или утверждённый тип и список его валют закрыты для
--     изменений (SalePurchaseType__Changed). Курсы типа — отдельные
--     записи со своими отметками: их вводят как обычно.
-- Используется: SalePurchaseTypeRepository.UpdateSalePurchaseTypeAsync
-- ---------------------------------------------------------------------
  DECLARE v_found INT DEFAULT 0;

  SELECT COUNT(*) INTO v_found FROM global_db.rfr_country_currency t WHERE t.id = p_id;
  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип продажи/покупки не найден';
  END IF;
  IF IFNULL(p_user_id, 0) <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не определён пользователь';
  END IF;

  IF p_checked IS NOT NULL THEN
    UPDATE global_db.rfr_country_currency t
       SET t.checked    = IF(p_checked <> 0, 1, 0),
           t.check_id   = IF(p_checked <> 0, p_user_id, NULL),
           t.check_date = IF(p_checked <> 0, NOW(), NULL)
     WHERE t.id = p_id
       AND (IFNULL(t.checked, 0) <> 0) <> (p_checked <> 0);
  END IF;

  IF p_confirmed IS NOT NULL THEN
    UPDATE global_db.rfr_country_currency t
       SET t.confirmed = IF(p_confirmed <> 0, 1, 0),
           t.conf_id   = IF(p_confirmed <> 0, p_user_id, NULL),
           t.conf_date = IF(p_confirmed <> 0, NOW(), NULL)
     WHERE t.id = p_id
       AND (IFNULL(t.confirmed, 0) <> 0) <> (p_confirmed <> 0);
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS global_db.SalePurchaseType_Update;
DELIMITER $$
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
END$$
DELIMITER ;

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
--   * У проверенного или утверждённого типа список не меняется
--     (SalePurchaseType__Changed).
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
  CALL global_db.SalePurchaseType__Changed(p_id);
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

DROP PROCEDURE IF EXISTS global_db.SalePurchaseType__Check;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`SalePurchaseType__Check`(
  IN p_id               INT,            -- изменяемый тип; NULL — новый
  IN p_name             VARCHAR(1000),  -- наименование (comment)
  IN p_country_id       INT,            -- страна (locations, тип 0)
  IN p_currency_id      INT,            -- валюта страны
  IN p_main_id          INT,            -- основная валюта
  IN p_salary_id        INT,            -- валюта выдачи
  IN p_cross_id         INT)            -- кросс-валюта
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: проверка типа продажи/покупки перед созданием и изменением.
--   * Наименование, страна и все четыре валюты обязательны.
--   * Страна — место расположения с типом «страна».
--   * У типа, на который есть ссылки (курсы, цены, типы документов
--     HubTrade и cwatis), страна и валюты не меняются: по ним уже
--     посчитаны курсы и цены. Наименование менять можно.
--   * Отметки «проверен» и «утверждён» проверяет SalePurchaseType__Changed.
-- Используется: SalePurchaseType_Create, SalePurchaseType_Update
-- ---------------------------------------------------------------------
  DECLARE v_msg       VARCHAR(500) DEFAULT NULL;
  DECLARE v_found     INT DEFAULT 0;
  DECLARE v_changed   INT DEFAULT 0;

  IF TRIM(IFNULL(p_name, '')) = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указано наименование типа';
  END IF;
  IF CHAR_LENGTH(TRIM(p_name)) > 255 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Наименование типа длиннее 255 символов';
  END IF;

  SELECT COUNT(*) INTO v_found
    FROM global_db.locations l
   WHERE l.location_id = p_country_id
     AND l.location_type = 0;
  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указана страна продажи/покупки';
  END IF;

  SELECT CONCAT('Не указана ', x.title) INTO v_msg
    FROM (SELECT 1 AS n, p_currency_id AS id, 'валюта страны' AS title
          UNION ALL SELECT 2, p_main_id,   'основная валюта'
          UNION ALL SELECT 3, p_salary_id, 'валюта выдачи'
          UNION ALL SELECT 4, p_cross_id,  'кросс-валюта') x
    LEFT JOIN global_db.rfr_currency c ON c.CurrencyId = x.id
   WHERE c.CurrencyId IS NULL
   ORDER BY x.n
   LIMIT 1;
  IF v_msg IS NOT NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  IF p_id IS NOT NULL THEN
    SELECT NOT (t.ID_M_GEOCOUNTRY        <=> p_country_id
            AND t.CurrencyId             <=> p_currency_id
            AND t.main_currency_id       <=> p_main_id
            AND t.salary_currency_id     <=> p_salary_id
            AND t.cross_rate_currency_id <=> p_cross_id)
      INTO v_changed
      FROM global_db.rfr_country_currency t
     WHERE t.id = p_id;

    IF v_changed = 1 THEN
      SET v_msg = CONCAT_WS(', ',
        IF(EXISTS (SELECT 1 FROM global_db.rfr_price_params r WHERE r.country_currency_id = p_id), 'курсы', NULL),
        IF(EXISTS (SELECT 1 FROM cwatis.pricecards r          WHERE r.CountryCurrId = p_id)
        OR EXISTS (SELECT 1 FROM cwatis.price_parameters r    WHERE r.country_currency_id = p_id), 'цены', NULL),
        IF(EXISTS (SELECT 1 FROM hubtrade.documenttypes r     WHERE r.rfr_countryCurr_Id = p_id)
        OR EXISTS (SELECT 1 FROM cwatis.documenttypes r       WHERE r.rfr_countryCurr_Id = p_id), 'типы документов', NULL));
      IF v_msg <> '' THEN
        SET v_msg = CONCAT('Страну и валюты менять нельзя: тип уже используют ', v_msg);
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
      END IF;
    END IF;
  END IF;
END$$
DELIMITER ;

-- Проверка: должно быть 5 и 3
SELECT (SELECT COUNT(*) FROM information_schema.ROUTINES
         WHERE ROUTINE_SCHEMA = 'global_db'
           AND ROUTINE_NAME IN ('SalePurchaseType__Changed', 'SalePurchaseType_SetState', 'SalePurchaseType_Update',
                                'SalePurchaseType_SetCurrencies', 'SalePurchaseType__Check')) AS procedures_ready,
       (SELECT COUNT(*) FROM information_schema.COLUMNS
         WHERE TABLE_SCHEMA = 'global_db' AND TABLE_NAME = 'rfr_country_currency'
           AND COLUMN_NAME IN ('checked', 'check_id', 'check_date')) AS columns_ready;
