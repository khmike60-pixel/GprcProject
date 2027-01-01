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
END