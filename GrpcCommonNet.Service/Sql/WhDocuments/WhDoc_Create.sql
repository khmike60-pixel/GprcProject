CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc_Create`(
  IN  p_type_id            INT,
  IN  p_number             VARCHAR(50),
  IN  p_date               DATE,
  IN  p_date_plan          DATETIME,
  IN  p_reserve_days       INT,        -- срок брони, дней; у других документов NULL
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
-- Создание складского документа в базовом статусе DRAFT: строка реестра
-- (Doc__Register: вид WH, форма типа, не представление, контракт с
-- IsContract = 1) + строка wh_documents с тем же Id.
--   * Если у типа заданы переходы, среди них должен быть переход
--     пользователя из DRAFT: иначе документы типа создаёт только система
--     (например, «Прием с другого склада»).
--   * Заявка (p_request_id) — документ типа 'Request_%'. Если контракт не
--     указан, он берётся из заявки.
--   * Перемещение внутри склада (Order_Move): склад получателя = складу
--     отправителя.
--   * Срок брони — от 1 до 365 дней. Период по нему ставится при бронировании
--     (WhDoc__OnStatus).
--   * 0 в ссылках считается NULL. Своей транзакции нет.
-- Результат: p_id — Id нового документа.
-- Используется: WhDocumentRepository.CreateAsync
-- ---------------------------------------------------------------------
  DECLARE v_request_id  INT DEFAULT NULLIF(p_request_id, 0);
  DECLARE v_contract_id INT DEFAULT NULLIF(p_contract_id, 0);
  DECLARE v_loc_to_id   INT DEFAULT p_location_to_id;

  IF hubtrade.WhDoc__BaseCode(p_type_id) = 'Order_Move' THEN
    SET v_loc_to_id = p_location_from_id;
  END IF;

  IF p_reserve_days NOT BETWEEN 1 AND 365 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Срок брони — от 1 до 365 дней';
  END IF;

  IF EXISTS (SELECT 1 FROM hubtrade.documentstatus_transitions x WHERE x.View_Type_Id = p_type_id)
     AND NOT EXISTS (SELECT 1 FROM hubtrade.documentstatus_transitions x
                       JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = x.FromStatus_Id
                      WHERE x.View_Type_Id = p_type_id AND s.DocumentStatus_Code = 'DRAFT' AND x.Is_System = 0) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документы этого типа создаёт система';
  END IF;

  CALL hubtrade.WhDoc__CheckRequest(v_request_id);
  IF v_contract_id IS NULL AND v_request_id IS NOT NULL THEN
    SELECT r.Contract_Id INTO v_contract_id FROM hubtrade.doc_registry r WHERE r.Doc_Id = v_request_id;
  END IF;

  CALL hubtrade.Doc__Register(p_type_id, 'WH', p_number, p_date, v_contract_id, p_basis_id,
                              p_contragent_from_id, p_contragent_to_id, p_location_from_id, v_loc_to_id,
                              p_currency_id, NULL, NULL, 0, p_user_id, p_user_by, p_id);

  INSERT INTO hubtrade.wh_documents
         (WhDocument_Id, WhDocument_DatePlan, Reserve_Days,
          ViaContragent_Id, IsOwnTransfer, Request_Id, WhDocument_Comment)
  VALUES (p_id, p_date_plan, p_reserve_days,
          NULLIF(p_via_contragent_id, 0), IFNULL(p_is_own_transfer, 0), v_request_id, NULLIF(p_comment, ''));
END