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
END