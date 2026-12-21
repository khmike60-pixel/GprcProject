CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc_Create`(
  IN  p_type_id            INT,
  IN  p_number             VARCHAR(50),
  IN  p_date               DATE,
  IN  p_date_operation     DATETIME,
  IN  p_reserve_date_from  DATE,
  IN  p_reserve_date_to    DATE,
  IN  p_contragent_from_id INT,
  IN  p_contragent_to_id   INT,
  IN  p_via_contragent_id  INT,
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
-- Создание заголовка складского документа в статусе DRAFT
-- (с первой строкой истории статусов).
--   * Тип должен иметь форму (DocumentType_Form) и не быть представлением
--     (Base_Type_Id): ордер-представление показывает документы базового типа.
--   * Если у типа заданы переходы, среди них должен быть переход пользователя
--     из DRAFT: иначе документы типа создаёт только система
--     (например, «Прием с другого склада»).
--   * Заявка (p_request_id) должна быть документом типа 'Request_%'.
--     Если контракт не указан, он берётся из заявки.
--   * Даты брони (p_reserve_date_from / p_reserve_date_to, у брони):
--     начало не позже окончания.
--   * 0 в ссылках считается NULL.
--   * Своей транзакции нет: строки пишет репозиторий в той же транзакции.
-- Результат: p_id — Id нового документа.
-- Используется: WhDocumentRepository.CreateAsync
-- ---------------------------------------------------------------------
  DECLARE v_request_id  INT DEFAULT NULLIF(p_request_id, 0);
  DECLARE v_contract_id INT DEFAULT NULLIF(p_contract_id, 0);

  IF p_date IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указана дата документа';
  END IF;

  IF p_reserve_date_from > p_reserve_date_to THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Дата начала брони позже даты окончания';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM cwatis.documenttypes t
                  WHERE t.DocumentType_Id = p_type_id
                    AND IFNULL(TRIM(t.DocumentType_Form), '') <> '') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Для типа документа не указана форма: создать документ этого типа нельзя';
  END IF;

  IF EXISTS (SELECT 1 FROM cwatis.documenttypes t
              WHERE t.DocumentType_Id = p_type_id AND t.Base_Type_Id IS NOT NULL) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ создаётся в заявке, а не в ордере';
  END IF;

  IF EXISTS (SELECT 1 FROM cwatis.documenttype_transitions x WHERE x.DocumentType_Id = p_type_id)
     AND NOT EXISTS (SELECT 1 FROM cwatis.documenttype_transitions x
                      WHERE x.DocumentType_Id = p_type_id AND x.From_Code = 'DRAFT' AND x.Is_System = 0) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документы этого типа создаёт система';
  END IF;

  CALL cwatis.WhDoc__CheckRequest(v_request_id);

  IF v_contract_id IS NULL AND v_request_id IS NOT NULL THEN
    SELECT r.Contract_Id INTO v_contract_id
      FROM cwatis.wh_documents r
     WHERE r.WhDocument_Id = v_request_id;
  END IF;

  INSERT INTO cwatis.wh_documents
         (DocumentType_Id, Status_Code, Status_Date, WhDocument_Number, WhDocument_Date,
          WhDocument_DateOperation, Reserve_Date_From, Reserve_Date_To, ContragentFrom_Id, ContragentTo_Id, ViaContragent_Id,
          LocationFrom_Id, LocationTo_Id, IsOwnTransfer, Contract_Id, Request_Id,
          Basis_Id, CurrencyId, WhDocument_Comment,
          create_at, create_by, create_userid)
  VALUES (p_type_id, 'DRAFT', NOW(), NULLIF(TRIM(p_number), ''), p_date,
          p_date_operation, p_reserve_date_from, p_reserve_date_to, NULLIF(p_contragent_from_id, 0), NULLIF(p_contragent_to_id, 0), NULLIF(p_via_contragent_id, 0),
          NULLIF(p_location_from_id, 0), NULLIF(p_location_to_id, 0), IFNULL(p_is_own_transfer, 0),
          v_contract_id, v_request_id,
          NULLIF(p_basis_id, 0), NULLIF(p_currency_id, 0), NULLIF(p_comment, ''),
          NOW(), p_user_by, NULLIF(p_user_id, 0));

  SET p_id = LAST_INSERT_ID();

  INSERT INTO cwatis.whdocument_status_history
         (WhDocument_Id, View_Type_Id, From_Code, To_Code, Status_Date, Is_System, create_at, create_by, create_userid)
  VALUES (p_id, p_type_id, NULL, 'DRAFT', NOW(), 0, NOW(), p_user_by, NULLIF(p_user_id, 0));
END
