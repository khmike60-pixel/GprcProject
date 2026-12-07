CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`DocType_Create`(
  IN  p_parent_id               INT,
  IN  p_name                    VARCHAR(500),
  IN  p_code                    VARCHAR(100),
  IN  p_is_predefined           TINYINT,
  IN  p_allow_subtypes          TINYINT,
  IN  p_form                    VARCHAR(255),
  IN  p_kind_id                 INT,
  IN  p_contract_currency_type  TINYINT,
  IN  p_country_currency_id     INT,
  IN  p_data                    JSON,
  IN  p_view_master             VARCHAR(256),
  IN  p_view_detail             VARCHAR(256),
  IN  p_is_default              TINYINT,
  IN  p_is_contract             TINYINT,
  IN  p_approved_user_id        INT,
  IN  p_approved_by             VARCHAR(5),
  IN  p_approved_date           DATETIME,
  OUT p_id                      INT)
begin
-- =====================================================================
-- Создание типа документа со всеми атрибутами, одной транзакцией.
-- Пользователь: p_code = NULL, p_is_predefined = 0, p_allow_subtypes = 0 —
--   код и признак подтипа проставит триггер trg_documenttypes_bi.
-- Установщик (SET @ht_installer = 1): задаёт код и флаги.
-- Ссылочные параметры со значением 0 и пустые строки записываются как NULL.
-- Результат: OUT p_id и одна строка — созданный тип (t.*, ParentName).
-- Зависит от: DocType__RebuildSubtree
-- Используется: DocumentTypeRepository.CreateDocumentTypeAsync
-- =====================================================================
  DECLARE v_dummy INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  IF COALESCE(TRIM(p_name), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите наименование типа документа';
  END IF;

  START TRANSACTION;
  IF NULLIF(p_parent_id, 0) IS NOT NULL THEN
    -- блокируем родителя: его путь не изменится, пока создаём потомка
    SET v_dummy = (SELECT DocumentType_Id FROM cwatis.documenttypes
                    WHERE DocumentType_Id = p_parent_id FOR UPDATE);
    IF v_dummy IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Родительский тип не найден';
    END IF;
  END IF;

  INSERT INTO cwatis.documenttypes
    (ParentId, DocumentType_Name, DocumentType_Code,
     DocumentType_IsPredefined, DocumentType_AllowSubtypes,
     DocumentType_Form, KindId, ContractCurrencyType_Id, rfr_countryCurr_Id,
     DocumentType_Data, ViewMaster, ViewDetail,
     DocumentType_IsDefault, IsContract,
     Approved_UserId, Approved_By, Approved_Date)
  VALUES
    (NULLIF(p_parent_id, 0), TRIM(p_name), NULLIF(TRIM(p_code), ''),
     COALESCE(p_is_predefined, 0), COALESCE(p_allow_subtypes, 0),
     NULLIF(TRIM(p_form), ''), NULLIF(p_kind_id, 0),
     NULLIF(p_contract_currency_type, 0), NULLIF(p_country_currency_id, 0),
     p_data, NULLIF(TRIM(p_view_master), ''), NULLIF(TRIM(p_view_detail), ''),
     COALESCE(p_is_default, 0), COALESCE(p_is_contract, 0),
     NULLIF(p_approved_user_id, 0), NULLIF(TRIM(p_approved_by), ''), p_approved_date);
  SET p_id = LAST_INSERT_ID();

  CALL cwatis.DocType__RebuildSubtree(p_id);
  COMMIT;

  SELECT t.*, p.DocumentType_Name AS ParentName
    FROM cwatis.documenttypes t
    LEFT JOIN cwatis.documenttypes p ON p.DocumentType_Id = t.ParentId
   WHERE t.DocumentType_Id = p_id;
END
