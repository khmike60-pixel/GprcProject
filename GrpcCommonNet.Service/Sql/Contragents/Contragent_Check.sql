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
END