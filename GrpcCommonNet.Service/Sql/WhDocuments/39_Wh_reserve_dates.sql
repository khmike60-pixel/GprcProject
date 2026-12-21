-- 39. Даты брони складского документа.
--     wh_documents: Reserve_Date_From, Reserve_Date_To (DATE) — период брони
--     (заявка и ордер на бронь — одна запись). Окончание брони понадобится
--     для события, отменяющего просроченную бронь.
--     WhDoc_Create / WhDoc_Update: новые параметры p_reserve_date_from,
--     p_reserve_date_to (после p_date_operation), поля маски
--     reserve_date_from, reserve_date_to; начало не позже окончания.
--     Триггеры не меняются. Данные не меняются.

ALTER TABLE cwatis.wh_documents
  ADD COLUMN Reserve_Date_From DATE NULL COMMENT 'Бронь с (дата)' AFTER WhDocument_DateOperation,
  ADD COLUMN Reserve_Date_To   DATE NULL COMMENT 'Бронь по (дата включительно)' AFTER Reserve_Date_From,
  ADD KEY ix_whdoc_reserve_to (Reserve_Date_To);

DROP PROCEDURE IF EXISTS cwatis.WhDoc_Create;

DELIMITER $$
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
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS cwatis.WhDoc_Update;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc_Update`(
  IN p_id                 INT,
  IN p_mask               TEXT,
  IN p_number             VARCHAR(50),
  IN p_date               DATE,
  IN p_date_operation     DATETIME,
  IN p_reserve_date_from  DATE,
  IN p_reserve_date_to    DATE,
  IN p_contragent_from_id INT,
  IN p_contragent_to_id   INT,
  IN p_via_contragent_id  INT,
  IN p_location_from_id   INT,
  IN p_location_to_id     INT,
  IN p_is_own_transfer    TINYINT,
  IN p_contract_id        INT,
  IN p_request_id         INT,
  IN p_basis_id           INT,
  IN p_currency_id        INT,
  IN p_comment            TEXT,
  IN p_user_id            INT,
  IN p_user_by            VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Изменение заголовка складского документа.
--   p_mask — изменяемые поля через запятую, имена как в proto WhDocument:
--     number, date, date_operation, reserve_date_from, reserve_date_to,
--     contragent_from, contragent_to,
--     via_contragent, location_from, location_to, is_own_transfer, contract,
--     request, basis, currency, comment.
--   Пустая маска: поля не меняются, только проверка статуса и отметка
--   об изменении (так вызывается при замене строк).
--   * Изменять можно только документ в статусе DRAFT. Исключение —
--     via_contragent («через кого»): его можно менять и в CONFIRMED
--     (кладовщик указывает при исполнении ордера).
--   * Даты брони: начало не позже окончания (с учётом неизменяемой даты).
--   * Тип и статус здесь не меняются (статус — WhDoc_SetStatus).
--   * Заявка должна быть документом типа 'Request_%'. Если после
--     изменения контракта нет, а заявка есть, контракт берётся из заявки.
--   * 0 в ссылках считается NULL.
--   * Своей транзакции нет: вызывается в транзакции репозитория.
-- Используется: WhDocumentRepository.UpdateAsync
-- ---------------------------------------------------------------------
  DECLARE v_mask      TEXT DEFAULT REPLACE(IFNULL(p_mask, ''), ' ', '');
  DECLARE v_code      VARCHAR(30);
  DECLARE v_found     INT DEFAULT 0;
  DECLARE v_only_via  TINYINT;
  DECLARE v_res_from  DATE;
  DECLARE v_res_to    DATE;

  SELECT 1, d.Status_Code, d.Reserve_Date_From, d.Reserve_Date_To
    INTO v_found, v_code, v_res_from, v_res_to
    FROM cwatis.wh_documents d
   WHERE d.WhDocument_Id = p_id
     FOR UPDATE;

  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;

  SET v_only_via = (v_mask = 'via_contragent');
  IF NOT (v_code = 'DRAFT' OR (v_only_via AND v_code = 'CONFIRMED')) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Изменять можно только документ в статусе DRAFT';
  END IF;
  IF FIND_IN_SET('date', v_mask) AND p_date IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указана дата документа';
  END IF;
  IF FIND_IN_SET('reserve_date_from', v_mask) THEN SET v_res_from = p_reserve_date_from; END IF;
  IF FIND_IN_SET('reserve_date_to', v_mask) THEN SET v_res_to = p_reserve_date_to; END IF;
  IF v_res_from > v_res_to THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Дата начала брони позже даты окончания';
  END IF;
  IF FIND_IN_SET('request', v_mask) THEN
    CALL cwatis.WhDoc__CheckRequest(NULLIF(p_request_id, 0));
  END IF;

  UPDATE cwatis.wh_documents d
     SET d.WhDocument_Number        = IF(FIND_IN_SET('number', v_mask),          NULLIF(TRIM(p_number), ''),       d.WhDocument_Number),
         d.WhDocument_Date          = IF(FIND_IN_SET('date', v_mask),            p_date,                           d.WhDocument_Date),
         d.WhDocument_DateOperation = IF(FIND_IN_SET('date_operation', v_mask),  p_date_operation,                 d.WhDocument_DateOperation),
         d.Reserve_Date_From        = IF(FIND_IN_SET('reserve_date_from', v_mask), p_reserve_date_from,            d.Reserve_Date_From),
         d.Reserve_Date_To          = IF(FIND_IN_SET('reserve_date_to', v_mask),   p_reserve_date_to,              d.Reserve_Date_To),
         d.ContragentFrom_Id        = IF(FIND_IN_SET('contragent_from', v_mask), NULLIF(p_contragent_from_id, 0),  d.ContragentFrom_Id),
         d.ContragentTo_Id          = IF(FIND_IN_SET('contragent_to', v_mask),   NULLIF(p_contragent_to_id, 0),    d.ContragentTo_Id),
         d.ViaContragent_Id         = IF(FIND_IN_SET('via_contragent', v_mask),  NULLIF(p_via_contragent_id, 0),   d.ViaContragent_Id),
         d.LocationFrom_Id          = IF(FIND_IN_SET('location_from', v_mask),   NULLIF(p_location_from_id, 0),    d.LocationFrom_Id),
         d.LocationTo_Id            = IF(FIND_IN_SET('location_to', v_mask),     NULLIF(p_location_to_id, 0),      d.LocationTo_Id),
         d.IsOwnTransfer            = IF(FIND_IN_SET('is_own_transfer', v_mask), IFNULL(p_is_own_transfer, 0),     d.IsOwnTransfer),
         d.Contract_Id              = IF(FIND_IN_SET('contract', v_mask),        NULLIF(p_contract_id, 0),         d.Contract_Id),
         d.Request_Id               = IF(FIND_IN_SET('request', v_mask),         NULLIF(p_request_id, 0),          d.Request_Id),
         d.Basis_Id                 = IF(FIND_IN_SET('basis', v_mask),           NULLIF(p_basis_id, 0),            d.Basis_Id),
         d.CurrencyId               = IF(FIND_IN_SET('currency', v_mask),        NULLIF(p_currency_id, 0),         d.CurrencyId),
         d.WhDocument_Comment       = IF(FIND_IN_SET('comment', v_mask),         NULLIF(p_comment, ''),            d.WhDocument_Comment),
         d.update_at     = NOW(),
         d.update_by     = p_user_by,
         d.update_userid = NULLIF(p_user_id, 0)
   WHERE d.WhDocument_Id = p_id;

  -- контракт из заявки, если своего нет
  UPDATE cwatis.wh_documents d
    JOIN cwatis.wh_documents r ON r.WhDocument_Id = d.Request_Id
     SET d.Contract_Id = r.Contract_Id
   WHERE d.WhDocument_Id = p_id
     AND d.Contract_Id IS NULL
     AND r.Contract_Id IS NOT NULL;
END$$
DELIMITER ;
