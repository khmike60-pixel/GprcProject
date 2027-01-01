-- =====================================================================
-- 86. Контрагенты: изменение неизвестного контрагента (TYPE_SUBJ 2 и 3)
-- ---------------------------------------------------------------------
-- У неизвестного контрагента можно изменить краткое наименование, другие поля —
-- ошибка. Оно не повторяется среди контрагентов того же типа.
-- Юрлица, физлица, создание и удаление — без изменений.
-- Скрипт ставит все процедуры контрагентов заново (полностью заменяет 62): в базе
-- была первая редакция с именами Contragent__Val, __Check, __Apply, __Usage —
-- они удаляются. Таблицы, данные и триггеры не меняются. Можно повторять.
-- =====================================================================
SET NAMES utf8mb4;
SET @old_mode = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES';

DROP FUNCTION  IF EXISTS global_db.Contragent__Val;
DROP PROCEDURE IF EXISTS global_db.Contragent__Check;
DROP PROCEDURE IF EXISTS global_db.Contragent__Apply;
DROP PROCEDURE IF EXISTS global_db.Contragent__Usage;

DROP FUNCTION IF EXISTS global_db.Contragent_GetValue;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION `global_db`.`Contragent_GetValue`(
  p_data JSON,             -- данные контрагента
  p_key  VARCHAR(50))      -- имя поля
    RETURNS TEXT CHARSET utf8mb4
    DETERMINISTIC NO SQL
begin
-- ---------------------------------------------------------------------
-- Служебная: значение поля из данных контрагента. Поля нет, оно null или
-- пустая строка — NULL.
-- Используется: Contragent_Create, Contragent_Update, Contragent_Check,
-- Contragent_Apply
-- ---------------------------------------------------------------------
  DECLARE v_value JSON DEFAULT JSON_EXTRACT(p_data, CONCAT('$.', p_key));

  IF v_value IS NULL OR JSON_TYPE(v_value) = 'NULL' THEN
    RETURN NULL;
  END IF;
  RETURN NULLIF(TRIM(JSON_UNQUOTE(v_value)), '');
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS global_db.Contragent_Check;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Contragent_Check`(
  IN p_id   INT,        -- изменяемый контрагент; NULL — новый
  IN p_type INT,        -- 0 юрлицо, 1 физлицо, 2 и 3 — неизвестный (только name)
  IN p_data JSON)       -- передаваемые поля (см. Contragent_Apply)
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: проверка контрагента перед созданием и изменением.
--   * Обязательны: юрлицо — краткое наименование и страна; физлицо —
--     краткое наименование, фамилия и имя. У старых записей, где поле
--     уже пустое, оно не требуется.
--   * Страна — запись locations типа 0.
--   * Краткое наименование не повторяется среди контрагентов того же типа.
--   * ИНН юрлица (вместе с доп. полем TINEXT_SUBJ) не повторяется в одной
--     стране; не указанная страна считается совпадающей с любой.
--   * ПИНФЛ физлица не повторяется.
--   * Повторы проверяются, только если значение меняется: старые записи
--     с повтором можно сохранять.
-- Используется: Contragent_Create, Contragent_Update
-- ---------------------------------------------------------------------
  DECLARE v_msg         VARCHAR(500);
  DECLARE v_found       INT DEFAULT 0;
  DECLARE v_new         TEXT;
  DECLARE v_name        VARCHAR(30) CHARACTER SET utf8mb3 COLLATE utf8mb3_general_ci;
  DECLARE v_taxno       VARCHAR(20) CHARACTER SET utf8mb3 COLLATE utf8mb3_general_ci;
  DECLARE v_country     INT;
  DECLARE v_surname     VARCHAR(50);
  DECLARE v_firstname   VARCHAR(50);
  DECLARE v_old_name    VARCHAR(30) CHARACTER SET utf8mb3 COLLATE utf8mb3_general_ci;
  DECLARE v_old_taxno   VARCHAR(20) CHARACTER SET utf8mb3 COLLATE utf8mb3_general_ci;
  DECLARE v_old_ext     VARCHAR(10) CHARACTER SET utf8mb3 COLLATE utf8mb3_general_ci;
  DECLARE v_old_country INT;
  DECLARE v_old_surname   VARCHAR(50);
  DECLARE v_old_firstname VARCHAR(50);

  IF p_id IS NOT NULL THEN
    SELECT NULLIF(TRIM(s.MCODE_SUBJ), ''), NULLIF(TRIM(IF(p_type = 1, s.PIN_SUBJ, s.TIN_SUBJ)), ''),
           s.TINEXT_SUBJ, s.ID_M_GEOCOUNTRY
      INTO v_old_name, v_old_taxno, v_old_ext, v_old_country
      FROM global_db.m_subject s
     WHERE s.ID_M_SUBJ = p_id;
    IF p_type = 1 THEN
      SELECT NULLIF(TRIM(p.Surname), ''), NULLIF(TRIM(p.Firstname), '')
        INTO v_old_surname, v_old_firstname
        FROM global_db.m_person p
       WHERE p.ID_M_SUBJ = p_id
       ORDER BY p.DATE_BEG <= CURDATE() DESC, p.DATE_BEG DESC, p.ID_M_PERSON DESC
       LIMIT 1;
    END IF;
  END IF;

  -- Краткое наименование
  SET v_name = v_old_name;
  IF p_id IS NULL OR JSON_CONTAINS_PATH(p_data, 'one', '$.name') THEN
    SET v_new = global_db.Contragent_GetValue(p_data, 'name');
    IF CHAR_LENGTH(v_new) > 30 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Краткое наименование длиннее 30 знаков';
    END IF;
    SET v_name = v_new;
    IF v_name IS NULL AND (p_id IS NULL OR v_old_name IS NOT NULL) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указано краткое наименование контрагента';
    END IF;
  END IF;

  -- Страна
  SET v_country = v_old_country;
  IF p_id IS NULL OR JSON_CONTAINS_PATH(p_data, 'one', '$.country_id') THEN
    SET v_country = NULLIF(CAST(global_db.Contragent_GetValue(p_data, 'country_id') AS SIGNED), 0);
    IF v_country IS NULL AND p_type = 0 AND (p_id IS NULL OR v_old_country IS NOT NULL) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указана страна регистрации';
    END IF;
    IF v_country IS NOT NULL THEN
      SELECT COUNT(*) INTO v_found FROM global_db.locations c WHERE c.location_id = v_country AND c.location_type = 0;
      IF v_found = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Страна не найдена';
      END IF;
    END IF;
  END IF;

  -- Фамилия и имя
  IF p_type = 1 THEN
    IF p_id IS NULL OR JSON_CONTAINS_PATH(p_data, 'one', '$.surname') THEN
      SET v_surname = global_db.Contragent_GetValue(p_data, 'surname');
      IF v_surname IS NULL AND (p_id IS NULL OR v_old_surname IS NOT NULL) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указана фамилия';
      END IF;
    END IF;
    IF p_id IS NULL OR JSON_CONTAINS_PATH(p_data, 'one', '$.first_name') THEN
      SET v_firstname = global_db.Contragent_GetValue(p_data, 'first_name');
      IF v_firstname IS NULL AND (p_id IS NULL OR v_old_firstname IS NOT NULL) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указано имя';
      END IF;
    END IF;
  END IF;

  -- ИНН / ПИНФЛ
  SET v_taxno = v_old_taxno;
  IF p_id IS NULL OR JSON_CONTAINS_PATH(p_data, 'one', '$.taxno') THEN
    SET v_new = global_db.Contragent_GetValue(p_data, 'taxno');
    IF CHAR_LENGTH(v_new) > IF(p_type = 1, 14, 20) THEN
      SET v_msg = IF(p_type = 1, 'ПИНФЛ длиннее 14 знаков', 'ИНН длиннее 20 знаков');
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
    SET v_taxno = v_new;
  END IF;

  -- Повторы
  IF v_name IS NOT NULL AND NOT (v_name <=> v_old_name) THEN
    SELECT CONCAT(CASE p_type WHEN 0 THEN 'Юрлицо' WHEN 1 THEN 'Физлицо' ELSE 'Неизвестный контрагент' END, ' с кратким наименованием «', v_name, '» уже есть (Id ', s.ID_M_SUBJ, ')')
      INTO v_msg
      FROM global_db.m_subject s
     WHERE s.MCODE_SUBJ = v_name AND s.TYPE_SUBJ = p_type AND s.ID_M_SUBJ <> IFNULL(p_id, 0)
     LIMIT 1;
    IF v_msg IS NOT NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
  END IF;

  IF v_taxno IS NOT NULL AND NOT (v_taxno <=> v_old_taxno) THEN
    IF p_type = 1 THEN
      SELECT CONCAT('ПИНФЛ ', v_taxno, ' уже есть у физлица «', IFNULL(s.MCODE_SUBJ, ''), '» (Id ', s.ID_M_SUBJ, ')')
        INTO v_msg
        FROM global_db.m_subject s
       WHERE s.TYPE_SUBJ = 1 AND s.PIN_SUBJ = v_taxno AND s.ID_M_SUBJ <> IFNULL(p_id, 0)
       LIMIT 1;
    ELSE
      SELECT CONCAT('ИНН ', v_taxno, ' уже есть у юрлица «', IFNULL(s.MCODE_SUBJ, ''), '» (Id ', s.ID_M_SUBJ, ')')
        INTO v_msg
        FROM global_db.m_subject s
       WHERE s.TYPE_SUBJ = 0 AND s.TIN_SUBJ = v_taxno
         AND IFNULL(s.TINEXT_SUBJ, '') = IFNULL(v_old_ext, '')
         AND (s.ID_M_GEOCOUNTRY IS NULL OR v_country IS NULL OR s.ID_M_GEOCOUNTRY = v_country)
         AND s.ID_M_SUBJ <> IFNULL(p_id, 0)
       LIMIT 1;
    END IF;
    IF v_msg IS NOT NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS global_db.Contragent_Apply;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Contragent_Apply`(
  IN p_id     INT,      -- контрагент
  IN p_row_id INT,      -- запись данных: m_entity.ID_M_ENT или m_person.ID_M_PERSON; NULL — неизвестный контрагент
  IN p_data   JSON)     -- изменяемые поля; пустая строка очищает поле
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: записывает переданные поля контрагента. Полей, которых в
-- p_data нет, не касается. Проверок нет.
--   * Общие поля (m_subject): name, taxno (ИНН юрлица, ПИНФЛ физлица),
--     country_id, prefix, vat_number — одни на все даты.
--   * Остальные — в запись юрлица или физлица p_row_id.
--   * Страна и ПИНФЛ пишутся и в m_subject, и в запись данных.
-- Используется: Contragent_Create, Contragent_Update
-- ---------------------------------------------------------------------
  DECLARE v_type INT;

  SELECT s.TYPE_SUBJ INTO v_type FROM global_db.m_subject s WHERE s.ID_M_SUBJ = p_id;

  UPDATE global_db.m_subject s
       SET s.MCODE_SUBJ      = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.name'), global_db.Contragent_GetValue(p_data, 'name'), s.MCODE_SUBJ),
           s.ID_M_GEOCOUNTRY = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.country_id'), NULLIF(global_db.Contragent_GetValue(p_data, 'country_id'), 0), s.ID_M_GEOCOUNTRY),
           s.Prefix          = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.prefix'), global_db.Contragent_GetValue(p_data, 'prefix'), s.Prefix),
           s.NDSRegNum       = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.vat_number'), global_db.Contragent_GetValue(p_data, 'vat_number'), s.NDSRegNum),
           s.TIN_SUBJ        = IF(v_type = 0 AND JSON_CONTAINS_PATH(p_data, 'one', '$.taxno'), global_db.Contragent_GetValue(p_data, 'taxno'), s.TIN_SUBJ),
           s.PIN_SUBJ        = IF(v_type = 1 AND JSON_CONTAINS_PATH(p_data, 'one', '$.taxno'), global_db.Contragent_GetValue(p_data, 'taxno'), s.PIN_SUBJ)
     WHERE s.ID_M_SUBJ = p_id;

  IF v_type = 0 THEN
    UPDATE global_db.m_entity e
       SET e.ID_M_GEOCOUNTRY     = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.country_id'), NULLIF(global_db.Contragent_GetValue(p_data, 'country_id'), 0), e.ID_M_GEOCOUNTRY),
           e.ID_M_GEOCOUNTRY_RSD = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.country_rsd_id'), NULLIF(global_db.Contragent_GetValue(p_data, 'country_rsd_id'), 0), e.ID_M_GEOCOUNTRY_RSD),
           e.NameOrg             = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.full_name'), global_db.Contragent_GetValue(p_data, 'full_name'), e.NameOrg),
           e.Short               = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.short'), global_db.Contragent_GetValue(p_data, 'short'), e.Short),
           e.LatName             = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.lat_name'), global_db.Contragent_GetValue(p_data, 'lat_name'), e.LatName),
           e.Address             = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.address'), global_db.Contragent_GetValue(p_data, 'address'), e.Address),
           e.LatAddr             = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.lat_address'), global_db.Contragent_GetValue(p_data, 'lat_address'), e.LatAddr),
           e.FAddress            = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.fact_address'), global_db.Contragent_GetValue(p_data, 'fact_address'), e.FAddress),
           e.Phone               = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.phone'), global_db.Contragent_GetValue(p_data, 'phone'), e.Phone),
           e.FPhone              = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.fact_phone'), global_db.Contragent_GetValue(p_data, 'fact_phone'), e.FPhone),
           e.EMail               = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.email'), global_db.Contragent_GetValue(p_data, 'email'), e.EMail),
           e.Site                = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.site'), global_db.Contragent_GetValue(p_data, 'site'), e.Site),
           e.ContName            = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.contactor'), global_db.Contragent_GetValue(p_data, 'contactor'), e.ContName),
           e.ContPhone           = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.contactor_phone'), global_db.Contragent_GetValue(p_data, 'contactor_phone'), e.ContPhone),
           e.ContPost            = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.contactor_position'), global_db.Contragent_GetValue(p_data, 'contactor_position'), e.ContPost),
           e.Comment             = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.comment'), global_db.Contragent_GetValue(p_data, 'comment'), e.Comment),
           e.DOpen               = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.date_open'), global_db.Contragent_GetValue(p_data, 'date_open'), e.DOpen),
           e.DClose              = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.date_closed'), global_db.Contragent_GetValue(p_data, 'date_closed'), e.DClose),
           e.TaxInspect          = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.tax_inspect'), global_db.Contragent_GetValue(p_data, 'tax_inspect'), e.TaxInspect),
           e.Deal                = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.deal'), global_db.Contragent_GetValue(p_data, 'deal'), e.Deal),
           e.ZIP                 = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.zip'), global_db.Contragent_GetValue(p_data, 'zip'), e.ZIP),
           e.OKONH               = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.okonh'), global_db.Contragent_GetValue(p_data, 'okonh'), e.OKONH),
           e.OKPO                = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.okpo'), global_db.Contragent_GetValue(p_data, 'okpo'), e.OKPO),
           e.KOPF                = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.kopf'), global_db.Contragent_GetValue(p_data, 'kopf'), e.KOPF),
           e.KFS                 = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.kfs'), global_db.Contragent_GetValue(p_data, 'kfs'), e.KFS),
           e.SOOGU               = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.soogu'), global_db.Contragent_GetValue(p_data, 'soogu'), e.SOOGU),
           e.SOATO               = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.soato'), global_db.Contragent_GetValue(p_data, 'soato'), e.SOATO),
           e.KPP                 = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.kpp'), global_db.Contragent_GetValue(p_data, 'kpp'), e.KPP),
           e.OKED                = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.oked'), global_db.Contragent_GetValue(p_data, 'oked'), e.OKED),
           e.OGRN                = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.ogrn'), global_db.Contragent_GetValue(p_data, 'ogrn'), e.OGRN)
     WHERE e.ID_M_ENT = p_row_id;
  ELSEIF v_type = 1 THEN
    UPDATE global_db.m_person p
       SET p.ID_M_GEOCOUNTRY     = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.country_id'), NULLIF(global_db.Contragent_GetValue(p_data, 'country_id'), 0), p.ID_M_GEOCOUNTRY),
           p.ID_M_GEOCOUNTRY_RSD = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.country_rsd_id'), NULLIF(global_db.Contragent_GetValue(p_data, 'country_rsd_id'), 0), p.ID_M_GEOCOUNTRY_RSD),
           p.PINFL               = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.taxno'), global_db.Contragent_GetValue(p_data, 'taxno'), p.PINFL),
           p.INPS                = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.inps'), global_db.Contragent_GetValue(p_data, 'inps'), p.INPS),
           p.Surname             = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.surname'), global_db.Contragent_GetValue(p_data, 'surname'), p.Surname),
           p.Firstname           = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.first_name'), global_db.Contragent_GetValue(p_data, 'first_name'), p.Firstname),
           p.Patronymic          = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.patronymic'), global_db.Contragent_GetValue(p_data, 'patronymic'), p.Patronymic),
           p.Name                = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.full_name'), global_db.Contragent_GetValue(p_data, 'full_name'), p.Name),
           p.NameLatin           = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.lat_name'), global_db.Contragent_GetValue(p_data, 'lat_name'), p.NameLatin),
           p.Short               = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.short'), global_db.Contragent_GetValue(p_data, 'short'), p.Short),
           p.Sex                 = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.sex'), global_db.Contragent_GetValue(p_data, 'sex'), p.Sex),
           p.BirthDay            = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.birth_date'), global_db.Contragent_GetValue(p_data, 'birth_date'), p.BirthDay),
           p.BirthPlace          = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.birth_place'), global_db.Contragent_GetValue(p_data, 'birth_place'), p.BirthPlace),
           p.Nation              = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.nationality'), global_db.Contragent_GetValue(p_data, 'nationality'), p.Nation),
           p.PassportSer         = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.passport_series'), global_db.Contragent_GetValue(p_data, 'passport_series'), p.PassportSer),
           p.PassportNumb        = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.passport_number'), global_db.Contragent_GetValue(p_data, 'passport_number'), p.PassportNumb),
           p.PassportDate        = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.passport_date'), global_db.Contragent_GetValue(p_data, 'passport_date'), p.PassportDate),
           p.PassportHand        = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.passport_issued_by'), global_db.Contragent_GetValue(p_data, 'passport_issued_by'), p.PassportHand),
           p.PassportEnd         = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.passport_end'), global_db.Contragent_GetValue(p_data, 'passport_end'), p.PassportEnd),
           p.Address             = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.address_residence'), global_db.Contragent_GetValue(p_data, 'address_residence'), p.Address),
           p.ADDRESS_PASP_PERS   = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.address_registration'), global_db.Contragent_GetValue(p_data, 'address_registration'), p.ADDRESS_PASP_PERS),
           p.Phone               = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.phone'), global_db.Contragent_GetValue(p_data, 'phone'), p.Phone),
           p.EMail               = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.email'), global_db.Contragent_GetValue(p_data, 'email'), p.EMail),
           p.Rem                 = IF(JSON_CONTAINS_PATH(p_data, 'one', '$.comment'), global_db.Contragent_GetValue(p_data, 'comment'), p.Rem)
     WHERE p.ID_M_PERSON = p_row_id;
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS global_db.Contragent_Create;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Contragent_Create`(
  IN  p_type INT,       -- 0 юрлицо, 1 физлицо
  IN  p_data JSON,      -- поля контрагента (см. Contragent_Apply)
  OUT p_id   INT)
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Создание контрагента: запись m_subject и запись юрлица (m_entity) или
-- физлица (m_person).
--   * Проверки — Contragent_Check.
--   * date_beg («Данные действуют с») не указана — сегодня; позже
--     сегодняшнего дня нельзя.
--   * Юрлицо: полное наименование не указано — берётся краткое.
--   * Физлицо: не указаны краткое наименование — «Фамилия И.О.», полное —
--     «Фамилия Имя Отчество».
--   * Своей транзакции нет: её открывает сервер.
-- Результат: p_id — Id контрагента (m_subject.ID_M_SUBJ).
-- Используется: ContragentRepository.CreateAsync
-- ---------------------------------------------------------------------
  DECLARE v_data  JSON DEFAULT p_data;
  DECLARE v_date  DATE DEFAULT IFNULL(global_db.Contragent_GetValue(p_data, 'date_beg'), CURDATE());
  DECLARE v_sur   TEXT DEFAULT global_db.Contragent_GetValue(p_data, 'surname');
  DECLARE v_first TEXT DEFAULT global_db.Contragent_GetValue(p_data, 'first_name');
  DECLARE v_patr  TEXT DEFAULT global_db.Contragent_GetValue(p_data, 'patronymic');
  DECLARE v_short TEXT;

  IF p_type IS NULL OR p_type NOT IN (0, 1) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неизвестный тип контрагента';
  END IF;
  IF v_date > CURDATE() THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '«Данные действуют с» не может быть позже сегодняшнего дня';
  END IF;

  IF p_type = 1 AND v_sur IS NOT NULL AND v_first IS NOT NULL THEN
    SET v_short = CONCAT(v_sur, ' ', LEFT(v_first, 1), '.', IFNULL(CONCAT(LEFT(v_patr, 1), '.'), ''));
    IF global_db.Contragent_GetValue(v_data, 'name') IS NULL THEN
      SET v_data = JSON_SET(v_data, '$.name', LEFT(v_short, 30));
    END IF;
    IF global_db.Contragent_GetValue(v_data, 'short') IS NULL THEN
      SET v_data = JSON_SET(v_data, '$.short', LEFT(v_short, 50));
    END IF;
    IF global_db.Contragent_GetValue(v_data, 'full_name') IS NULL THEN
      SET v_data = JSON_SET(v_data, '$.full_name', LEFT(CONCAT_WS(' ', v_sur, v_first, v_patr), 100));
    END IF;
  ELSEIF p_type = 0 AND global_db.Contragent_GetValue(v_data, 'full_name') IS NULL THEN
    SET v_data = JSON_SET(v_data, '$.full_name', IFNULL(global_db.Contragent_GetValue(v_data, 'name'), ''));
  END IF;

  CALL global_db.Contragent_Check(NULL, p_type, v_data);

  INSERT INTO global_db.m_subject (TYPE_SUBJ, DisplayRegNumb) VALUES (p_type, p_type);
  SET p_id = LAST_INSERT_ID();

  IF p_type = 0 THEN
    INSERT INTO global_db.m_entity (ID_M_SUBJ, DATE_BEG) VALUES (p_id, v_date);
  ELSE
    INSERT INTO global_db.m_person (ID_M_SUBJ, DATE_BEG) VALUES (p_id, v_date);
  END IF;
  CALL global_db.Contragent_Apply(p_id, LAST_INSERT_ID(), v_data);
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS global_db.Contragent_Update;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Contragent_Update`(
  IN p_id   INT,
  IN p_data JSON)       -- изменяемые поля (см. Contragent_Apply); пустая строка очищает поле
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Изменение контрагента. Меняются только переданные поля, тип не меняется.
--   * Проверки — Contragent_Check.
--   * У неизвестного контрагента (TYPE_SUBJ 2, 3) есть только краткое
--     наименование: записей данных у него нет, другие поля — ошибка.
--   * Данные юрлица и физлица хранятся по датам. Правится текущая запись:
--     последняя с датой не позже сегодняшней. Если передана другая date_beg
--     («Данные действуют с»), создаётся новая запись — копия текущей с
--     изменёнными полями, прежняя остаётся в истории.
--   * Новая дата — позже даты текущей записи и не позже сегодняшнего дня.
--   * Своей транзакции нет: её открывает сервер.
-- Используется: ContragentRepository.UpdateAsync
-- ---------------------------------------------------------------------
  DECLARE v_type INT;
  DECLARE v_row  INT;
  DECLARE v_beg  DATE;
  DECLARE v_date DATE DEFAULT global_db.Contragent_GetValue(p_data, 'date_beg');
  DECLARE v_msg  VARCHAR(300);

  SELECT s.TYPE_SUBJ INTO v_type FROM global_db.m_subject s WHERE s.ID_M_SUBJ = p_id FOR UPDATE;
  IF v_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Контрагент не найден';
  END IF;
  IF v_type NOT IN (0, 1) AND JSON_LENGTH(JSON_REMOVE(p_data, '$.name')) > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'У неизвестного контрагента можно изменить только краткое наименование';
  END IF;

  CALL global_db.Contragent_Check(p_id, v_type, p_data);

  IF v_type IN (0, 1) THEN
    IF v_type = 0 THEN
      SELECT e.ID_M_ENT, e.DATE_BEG INTO v_row, v_beg
        FROM global_db.m_entity e
       WHERE e.ID_M_SUBJ = p_id
       ORDER BY e.DATE_BEG <= CURDATE() DESC, e.DATE_BEG DESC, e.ID_M_ENT DESC
       LIMIT 1;
    ELSE
      SELECT p.ID_M_PERSON, p.DATE_BEG INTO v_row, v_beg
        FROM global_db.m_person p
       WHERE p.ID_M_SUBJ = p_id
       ORDER BY p.DATE_BEG <= CURDATE() DESC, p.DATE_BEG DESC, p.ID_M_PERSON DESC
       LIMIT 1;
    END IF;

    IF v_row IS NULL THEN
      -- Записи данных ещё нет
      IF v_date > CURDATE() THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '«Данные действуют с» не может быть позже сегодняшнего дня';
      END IF;
      IF v_type = 0 THEN
        INSERT INTO global_db.m_entity (ID_M_SUBJ, DATE_BEG) VALUES (p_id, IFNULL(v_date, CURDATE()));
      ELSE
        INSERT INTO global_db.m_person (ID_M_SUBJ, DATE_BEG) VALUES (p_id, IFNULL(v_date, CURDATE()));
      END IF;
      SET v_row = LAST_INSERT_ID();

    ELSEIF v_date IS NOT NULL AND NOT (v_date <=> v_beg) THEN
      IF v_date > CURDATE() THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '«Данные действуют с» не может быть позже сегодняшнего дня';
      END IF;
      IF v_date < v_beg THEN
        SET v_msg = CONCAT('«Данные действуют с» должна быть позже даты текущей записи: ', DATE_FORMAT(v_beg, '%d.%m.%Y'));
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
      END IF;

      -- Копия текущей записи со всеми полями, в том числе теми, которых нет в форме
      IF v_type = 0 THEN
        DROP TEMPORARY TABLE IF EXISTS tmp_contragent_entity;
        CREATE TEMPORARY TABLE tmp_contragent_entity AS SELECT * FROM global_db.m_entity WHERE ID_M_ENT = v_row;
        UPDATE tmp_contragent_entity SET ID_M_ENT = 0, DATE_BEG = v_date;
        INSERT INTO global_db.m_entity SELECT * FROM tmp_contragent_entity;
        SET v_row = LAST_INSERT_ID();
        DROP TEMPORARY TABLE tmp_contragent_entity;
      ELSE
        DROP TEMPORARY TABLE IF EXISTS tmp_contragent_person;
        CREATE TEMPORARY TABLE tmp_contragent_person AS SELECT * FROM global_db.m_person WHERE ID_M_PERSON = v_row;
        UPDATE tmp_contragent_person SET ID_M_PERSON = 0, DATE_BEG = v_date;
        INSERT INTO global_db.m_person SELECT * FROM tmp_contragent_person;
        SET v_row = LAST_INSERT_ID();
        DROP TEMPORARY TABLE tmp_contragent_person;
      END IF;
    END IF;
  END IF;

  CALL global_db.Contragent_Apply(p_id, v_row, p_data);
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS global_db.Contragent_GetUsage;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Contragent_GetUsage`(
  IN  p_id    INT,
  OUT p_usage VARCHAR(1000))     -- где используется; NULL — нигде
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: где используется контрагент.
--   * Просматриваются все таблицы сервера с внешним ключом на m_subject,
--     в том числе других программ. Связи good_trademarks (CASCADE) и
--     cwatis (SET NULL) сервер при удалении не остановил бы.
--   * Ссылки без внешнего ключа: поставщик в строках контрактов и в товарах.
--   * Собственные данные контрагента (юрлицо, физлицо, подписанты, семья,
--     типы) использованием не считаются.
-- Используется: Contragent_Delete
-- ---------------------------------------------------------------------
  DECLARE v_schema VARCHAR(64);
  DECLARE v_table  VARCHAR(64);
  DECLARE v_column VARCHAR(64);
  DECLARE v_label  VARCHAR(200);
  DECLARE v_done   INT DEFAULT 0;
  DECLARE cur CURSOR FOR
    SELECT k.TABLE_SCHEMA, k.TABLE_NAME, k.COLUMN_NAME
      FROM information_schema.KEY_COLUMN_USAGE k
     WHERE k.REFERENCED_TABLE_SCHEMA = 'global_db'
       AND k.REFERENCED_TABLE_NAME = 'm_subject'
       AND NOT (k.TABLE_SCHEMA = 'global_db'
                AND k.TABLE_NAME IN ('m_entity', 'm_person', 'm_entity_signing', 'm_family', 'm_subject_and_types_rel'))
     ORDER BY k.TABLE_SCHEMA <> 'hubtrade', k.TABLE_SCHEMA <> 'global_db', k.TABLE_SCHEMA, k.TABLE_NAME;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

  SET p_usage = NULL;
  SET @contragent_id = p_id;

  OPEN cur;
  read_loop: LOOP
    FETCH cur INTO v_schema, v_table, v_column;
    IF v_done THEN
      LEAVE read_loop;
    END IF;
    SET @contragent_found = 0;
    SET @contragent_sql = CONCAT('SELECT EXISTS (SELECT 1 FROM `', v_schema, '`.`', v_table, '` WHERE `', v_column,
                                 '` = ?) INTO @contragent_found');
    PREPARE stmt FROM @contragent_sql;
    EXECUTE stmt USING @contragent_id;
    DEALLOCATE PREPARE stmt;
    IF @contragent_found = 1 THEN
      SET v_label = CASE CONCAT(v_schema, '.', v_table)
                      WHEN 'hubtrade.doc_registry'      THEN 'документы'
                      WHEN 'hubtrade.wh_documents'      THEN 'складские документы («Через кого»)'
                      WHEN 'hubtrade.contracts'         THEN 'контракты'
                      WHEN 'hubtrade.employees'         THEN 'сотрудники'
                      WHEN 'global_db.m_bank_account'   THEN 'банковские счета'
                      WHEN 'global_db.rfr_goods_tree'   THEN 'товары (производитель)'
                      WHEN 'global_db.good_trademarks'  THEN 'торговые марки'
                      WHEN 'refers.m_oursubject'        THEN 'свои организации'
                      WHEN 'refers.m_user'              THEN 'пользователи'
                      ELSE CASE v_schema
                             WHEN 'bookkeep' THEN 'бухгалтерия'
                             WHEN 'salary'   THEN 'зарплата'
                             WHEN 'cwatis'   THEN 'прежняя программа (cwatis)'
                             ELSE CONCAT(v_schema, '.', v_table)
                           END
                    END;
      IF p_usage IS NULL THEN
        SET p_usage = v_label;
      ELSEIF INSTR(p_usage, v_label) = 0 AND CHAR_LENGTH(p_usage) < 700 THEN
        SET p_usage = CONCAT(p_usage, ', ', v_label);
      END IF;
    END IF;
  END LOOP;
  CLOSE cur;

  IF EXISTS (SELECT 1 FROM hubtrade.contractlines l WHERE l.SupplierId = CAST(p_id AS CHAR)) THEN
    SET p_usage = CONCAT_WS(', ', p_usage, 'строки контрактов (поставщик)');
  END IF;
  IF EXISTS (SELECT 1 FROM global_db.rfr_goods_tree g WHERE g.SupplierId = p_id) THEN
    SET p_usage = CONCAT_WS(', ', p_usage, 'товары (поставщик)');
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS global_db.Contragent_Delete;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Contragent_Delete`(
  IN p_id INT)
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Удаление контрагента вместе с его данными: юрлицо, физлицо, подписанты,
-- семья, типы.
--   * Используемый контрагент не удаляется: ошибка с перечнем, где он
--     используется (Contragent_GetUsage).
--   * Своей транзакции нет: её открывает сервер.
-- Используется: ContragentRepository.DeleteAsync
-- ---------------------------------------------------------------------
  DECLARE v_name  VARCHAR(30);
  DECLARE v_found INT DEFAULT 0;
  DECLARE v_usage VARCHAR(1000);
  DECLARE v_msg   VARCHAR(1500);

  SELECT 1, s.MCODE_SUBJ INTO v_found, v_name FROM global_db.m_subject s WHERE s.ID_M_SUBJ = p_id FOR UPDATE;
  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Контрагент не найден';
  END IF;

  CALL global_db.Contragent_GetUsage(p_id, v_usage);
  IF v_usage IS NOT NULL THEN
    -- Текст ошибки MySQL — не длиннее 128 знаков
    SET v_msg = CONCAT('Используется: ', v_usage);
    IF CHAR_LENGTH(v_msg) > 128 THEN
      SET v_msg = CONCAT(LEFT(v_msg, 127), '…');
    END IF;
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  DELETE FROM global_db.m_subject_and_types_rel WHERE ID_M_SUBJ = p_id;
  DELETE FROM global_db.m_family         WHERE ID_M_SUBJ = p_id;
  DELETE FROM global_db.m_entity_signing WHERE ID_M_SUBJ = p_id;
  DELETE FROM global_db.m_entity         WHERE ID_M_SUBJ = p_id;
  DELETE FROM global_db.m_person         WHERE ID_M_SUBJ = p_id;
  DELETE FROM global_db.m_subject        WHERE ID_M_SUBJ = p_id;
END$$
DELIMITER ;

SET SESSION sql_mode = @old_mode;

-- ---------------------------------------------------------------------
-- Проверка
-- ---------------------------------------------------------------------
SELECT 'процедуры и функция контрагентов' AS check_name, COUNT(*) AS must_be_7
  FROM information_schema.ROUTINES
 WHERE ROUTINE_SCHEMA = 'global_db'
   AND ROUTINE_NAME IN ('Contragent_GetValue', 'Contragent_Check', 'Contragent_Apply', 'Contragent_GetUsage',
                        'Contragent_Create', 'Contragent_Update', 'Contragent_Delete');
SELECT 'процедуры с прежними именами' AS check_name, COUNT(*) AS must_be_0
  FROM information_schema.ROUTINES
 WHERE ROUTINE_SCHEMA = 'global_db' AND ROUTINE_NAME LIKE 'Contragent\_\_%';
