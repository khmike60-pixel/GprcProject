CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocType_Update`(
  IN p_id                      INT,
  IN p_name                    VARCHAR(500),
  IN p_code                    VARCHAR(100),
  IN p_form                    VARCHAR(255),
  IN p_kind_id                 INT,
  IN p_contract_currency_type  TINYINT,
  IN p_country_currency_id     INT,
  IN p_data                    LONGTEXT,      -- JSON-текст; не тип JSON: MySql.Data не распознаёт JSON в параметрах процедур
  IN p_view_master             VARCHAR(256),
  IN p_view_detail             VARCHAR(256),
  IN p_is_default              TINYINT,
  IN p_is_contract             TINYINT,
  IN p_approved_user_id        INT,
  IN p_approved_by             VARCHAR(5),
  IN p_approved_date           DATETIME,
  IN p_doc_kind                VARCHAR(20))   -- вид документа; учитывается только у типа в корне
BEGIN
-- =====================================================================
-- Изменение атрибутов типа документа одной транзакцией.
-- НЕ меняет ParentId (перенос — DocType_Move).
-- Код обязателен и уникален (ключ uq_documenttypes_code).
-- Вид документа меняется только у типа в корне и переходит на всё
-- поддерево; если в поддереве есть документы — ошибка (DocType__SetKind).
-- У подчинённого типа p_doc_kind не учитывается (вид наследуется).
-- Проверенный или утверждённый тип не меняется (DocType__Changed).
-- p_approved_* не учитываются: утверждение — только DocType_SetState.
-- При смене названия пересчитывает Parents у всего поддерева.
-- Ссылочные параметры со значением 0 и пустые строки записываются как NULL.
-- Результат: одна строка — тип (t.*, ParentName).
-- Зависит от: DocType__RebuildSubtree, DocType__SetKind, DocType__Changed
-- Используется: DocumentTypeRepository.UpdateDocumentTypeAsync
-- =====================================================================
  DECLARE v_old_name VARCHAR(500);
  DECLARE v_parent   INT;
  DECLARE v_found    INT DEFAULT 0;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  IF COALESCE(TRIM(p_name), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите наименование типа документа';
  END IF;
  IF COALESCE(TRIM(p_code), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите код типа документа';
  END IF;
  IF EXISTS (SELECT 1 FROM hubtrade.documenttypes
              WHERE DocumentType_Code = TRIM(p_code) AND DocumentType_Id <> p_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип документа с таким кодом уже есть';
  END IF;

  START TRANSACTION;
  SELECT COUNT(*), MAX(DocumentType_Name), MAX(ParentId) INTO v_found, v_old_name, v_parent
    FROM hubtrade.documenttypes WHERE DocumentType_Id = p_id FOR UPDATE;
  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип документа не найден';
  END IF;
  CALL hubtrade.DocType__Changed(p_id);

  UPDATE hubtrade.documenttypes
     SET DocumentType_Name       = TRIM(p_name),
         DocumentType_Code       = TRIM(p_code),
         DocumentType_Form       = NULLIF(TRIM(p_form), ''),
         KindId                  = NULLIF(p_kind_id, 0),
         ContractCurrencyType_Id = NULLIF(p_contract_currency_type, 0),
         rfr_countryCurr_Id      = NULLIF(p_country_currency_id, 0),
         DocumentType_Data       = p_data,
         ViewMaster              = NULLIF(TRIM(p_view_master), ''),
         ViewDetail              = NULLIF(TRIM(p_view_detail), ''),
         DocumentType_IsDefault  = COALESCE(p_is_default, 0),
         IsContract              = COALESCE(p_is_contract, 0)
   WHERE DocumentType_Id = p_id;

  IF v_parent IS NULL THEN
    CALL hubtrade.DocType__SetKind(p_id, NULLIF(TRIM(p_doc_kind), ''));
  END IF;

  -- новое название — пересчитать Parents у узла и всех потомков
  IF NOT (TRIM(p_name) <=> v_old_name) THEN
    CALL hubtrade.DocType__RebuildSubtree(p_id);
  END IF;
  COMMIT;

  SELECT t.*, p.DocumentType_Name AS ParentName
    FROM hubtrade.documenttypes t
    LEFT JOIN hubtrade.documenttypes p ON p.DocumentType_Id = t.ParentId
   WHERE t.DocumentType_Id = p_id;
END