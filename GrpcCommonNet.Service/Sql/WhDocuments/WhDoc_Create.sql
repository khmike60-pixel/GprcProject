CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc_Create`(
  IN  p_type_id            INT,
  IN  p_number             VARCHAR(50),
  IN  p_date               DATE,
  IN  p_date_operation     DATETIME,
  IN  p_contragent_from_id INT,
  IN  p_contragent_to_id   INT,
  IN  p_location_from_id   INT,
  IN  p_location_to_id     INT,
  IN  p_is_own_transfer    TINYINT,
  IN  p_contract_id        INT,
  IN  p_request_id         INT,
  IN  p_basis_id           INT,
  IN  p_currency_id        INT,
  IN  p_comment            TEXT,
  IN  p_user_id            INT,
  IN  p_user_by            VARCHAR(50),
  OUT p_id                 INT)
begin
-- ---------------------------------------------------------------------
-- Создание заголовка складского документа.
--   * Создать документ можно только у типа с формой (DocumentType_Form),
--     в том числе у типа-группы.
--   * Документ создаётся в статусе DRAFT своего типа. В
--     whdocument_status_marks создаётся строка на каждый статус типа:
--     DRAFT заполнен (status_date = create_at = NOW()), остальные пустые.
--   * Заявка (p_request_id) должна быть документом типа 'Request_%'.
--     Если контракт не указан, он берётся из заявки.
--   * 0 в ссылках считается NULL.
--   * Своей транзакции нет: строки пишет репозиторий в той же транзакции
--     (WhDocLine_Create).
-- Результат: p_id — Id нового документа.
-- Используется: WhDocumentRepository.CreateAsync
-- ---------------------------------------------------------------------
  DECLARE v_draft_id    INT;
  DECLARE v_request_id  INT DEFAULT NULLIF(p_request_id, 0);
  DECLARE v_contract_id INT DEFAULT NULLIF(p_contract_id, 0);

  IF p_date IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указана дата документа';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM cwatis.documenttypes t
                  WHERE t.DocumentType_Id = p_type_id
                    AND IFNULL(TRIM(t.DocumentType_Form), '') <> '') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Для типа документа не указана форма: создать документ этого типа нельзя';
  END IF;

  SELECT s.DocumentStatus_Id INTO v_draft_id
    FROM cwatis.documentstatuses s
   WHERE s.DocumentType_id = p_type_id
     AND s.DocumentStatus_Code = 'DRAFT';

  IF v_draft_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'У типа документа нет статуса DRAFT';
  END IF;

  CALL cwatis.WhDoc__CheckRequest(v_request_id);

  IF v_contract_id IS NULL AND v_request_id IS NOT NULL THEN
    SELECT r.Contract_Id INTO v_contract_id
      FROM cwatis.wh_documents r
     WHERE r.WhDocument_Id = v_request_id;
  END IF;

  INSERT INTO cwatis.wh_documents
         (DocumentType_Id, DocumentStatus_Id, WhDocument_Number, WhDocument_Date,
          WhDocument_DateOperation, ContragentFrom_Id, ContragentTo_Id,
          LocationFrom_Id, LocationTo_Id, IsOwnTransfer, Contract_Id, Request_Id,
          Basis_Id, CurrencyId, WhDocument_Comment,
          create_at, create_by, create_userid)
  VALUES (p_type_id, v_draft_id, NULLIF(TRIM(p_number), ''), p_date,
          p_date_operation, NULLIF(p_contragent_from_id, 0), NULLIF(p_contragent_to_id, 0),
          NULLIF(p_location_from_id, 0), NULLIF(p_location_to_id, 0), IFNULL(p_is_own_transfer, 0),
          v_contract_id, v_request_id,
          NULLIF(p_basis_id, 0), NULLIF(p_currency_id, 0), NULLIF(p_comment, ''),
          NOW(), p_user_by, NULLIF(p_user_id, 0));

  SET p_id = LAST_INSERT_ID();

  INSERT INTO cwatis.whdocument_status_marks
         (WhDocument_Id, DocumentStatus_Id, status_date, create_at, create_by, create_userid)
  SELECT p_id, s.DocumentStatus_Id,
         IF(s.DocumentStatus_Id = v_draft_id, NOW(), NULL),
         IF(s.DocumentStatus_Id = v_draft_id, NOW(), NULL),
         IF(s.DocumentStatus_Id = v_draft_id, LEFT(p_user_by, 10), NULL),
         IF(s.DocumentStatus_Id = v_draft_id, NULLIF(p_user_id, 0), NULL)
    FROM cwatis.documentstatuses s
   WHERE s.DocumentType_id = p_type_id;
END
