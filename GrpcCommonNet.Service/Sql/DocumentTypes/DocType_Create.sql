CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocType_Create`(
  IN  p_parent_id               INT,
  IN  p_name                    VARCHAR(500),
  IN  p_code                    VARCHAR(100),
  IN  p_form                    VARCHAR(255),
  IN  p_kind_id                 INT,
  IN  p_contract_currency_type  TINYINT,
  IN  p_country_currency_id     INT,
  IN  p_data                    LONGTEXT,     -- JSON-текст; не тип JSON: MySql.Data не распознаёт JSON в параметрах процедур
  IN  p_view_master             VARCHAR(256),
  IN  p_view_detail             VARCHAR(256),
  IN  p_is_default              TINYINT,
  IN  p_is_contract             TINYINT,
  IN  p_approved_user_id        INT,
  IN  p_approved_by             VARCHAR(5),
  IN  p_approved_date           DATETIME,
  IN  p_doc_kind                VARCHAR(20),  -- вид документа; учитывается только у типа в корне
  OUT p_id                      INT)
begin
-- =====================================================================
-- Создание типа документа со всеми атрибутами, одной транзакцией.
-- Тип можно создать под любым узлом (или в корне), код задаёт пользователь.
-- Код обязателен и уникален (ключ uq_documenttypes_code).
-- Вид документа (Doc_Kind): у типа в корне — p_doc_kind (пустой — NULL),
-- у подчинённого — вид родителя (p_doc_kind не учитывается).
-- Ссылочные параметры со значением 0 и пустые строки записываются как NULL.
-- Статусы: копия статусов и переходов родителя, у корня — 6 базовых
-- (DocStatus__CopyFromParent).
-- Результат: OUT p_id и одна строка — созданный тип (t.*, ParentName).
-- Зависит от: DocType__RebuildSubtree, DocStatus__CopyFromParent
-- Используется: DocumentTypeRepository.CreateDocumentTypeAsync
-- =====================================================================
  DECLARE v_dummy INT;
  DECLARE v_kind  VARCHAR(20) DEFAULT NULLIF(TRIM(p_doc_kind), '');
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  IF COALESCE(TRIM(p_name), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите наименование типа документа';
  END IF;
  IF COALESCE(TRIM(p_code), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите код типа документа';
  END IF;
  IF EXISTS (SELECT 1 FROM hubtrade.documenttypes WHERE DocumentType_Code = TRIM(p_code)) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип документа с таким кодом уже есть';
  END IF;

  START TRANSACTION;
  IF NULLIF(p_parent_id, 0) IS NOT NULL THEN
    -- блокируем родителя: его путь не изменится, пока создаём потомка
    SELECT DocumentType_Id, Doc_Kind INTO v_dummy, v_kind
      FROM hubtrade.documenttypes WHERE DocumentType_Id = p_parent_id FOR UPDATE;
    IF v_dummy IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Родительский тип не найден';
    END IF;
  ELSEIF v_kind IS NOT NULL AND NOT EXISTS (SELECT 1 FROM hubtrade.document_kinds WHERE Kind_Code = v_kind) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неизвестный вид документа';
  END IF;

  INSERT INTO hubtrade.documenttypes
    (ParentId, DocumentType_Name, DocumentType_Code,
     DocumentType_Form, KindId, ContractCurrencyType_Id, rfr_countryCurr_Id,
     DocumentType_Data, ViewMaster, ViewDetail,
     DocumentType_IsDefault, IsContract,
     Approved_UserId, Approved_By, Approved_Date, Doc_Kind)
  VALUES
    (NULLIF(p_parent_id, 0), TRIM(p_name), TRIM(p_code),
     NULLIF(TRIM(p_form), ''), NULLIF(p_kind_id, 0),
     NULLIF(p_contract_currency_type, 0), NULLIF(p_country_currency_id, 0),
     p_data, NULLIF(TRIM(p_view_master), ''), NULLIF(TRIM(p_view_detail), ''),
     COALESCE(p_is_default, 0), COALESCE(p_is_contract, 0),
     NULLIF(p_approved_user_id, 0), NULLIF(TRIM(p_approved_by), ''), p_approved_date, v_kind);
  SET p_id = LAST_INSERT_ID();

  CALL hubtrade.DocType__RebuildSubtree(p_id);
  CALL hubtrade.DocStatus__CopyFromParent(p_id);
  COMMIT;

  SELECT t.*, p.DocumentType_Name AS ParentName
    FROM hubtrade.documenttypes t
    LEFT JOIN hubtrade.documenttypes p ON p.DocumentType_Id = t.ParentId
   WHERE t.DocumentType_Id = p_id;
END