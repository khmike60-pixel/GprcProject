CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc_Update`(
  IN p_id                 INT,
  IN p_mask               TEXT,
  IN p_number             VARCHAR(50),
  IN p_date               DATE,
  IN p_date_plan          DATETIME,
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
--     number, date, date_plan, reserve_date_from, reserve_date_to,
--     contragent_from, contragent_to, via_contragent, location_from,
--     location_to, is_own_transfer, contract, request, basis, currency,
--     comment.
--   Общие поля пишутся в реестр (Doc__Update), остальные — в wh_documents.
--   Пустая маска: только проверка статуса и отметка об изменении.
--   * Изменять можно документ в категории DRAFT. Исключения:
--     via_contragent (одно) — и в CONFIRMED; пустая маска — и в CONFIRMED /
--     INPROCESS.
--   * При смене склада места хранения строк, которые ему не принадлежат,
--     очищаются.
--   * Перемещение внутри склада (Order_Move): склад получателя = складу
--     отправителя.
--   * Даты брони: начало не позже окончания.
--   * Заявка — документ типа 'Request_%'. Нет контракта, есть заявка —
--     контракт из заявки.
--   * 0 в ссылках считается NULL. Своей транзакции нет.
-- Используется: WhDocumentRepository.UpdateAsync
-- ---------------------------------------------------------------------
  DECLARE v_mask      TEXT DEFAULT REPLACE(IFNULL(p_mask, ''), ' ', '');
  DECLARE v_code      VARCHAR(30);
  DECLARE v_res_from  DATE;
  DECLARE v_res_to    DATE;
  DECLARE v_loc_from  INT;
  DECLARE v_loc_to    INT;

  SELECT s.DocumentStatus_Code, d.Reserve_Date_From, d.Reserve_Date_To
    INTO v_code, v_res_from, v_res_to
    FROM hubtrade.doc_registry r
    JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE r.Doc_Id = p_id
     FOR UPDATE;
  IF v_code IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;

  IF NOT (v_code = 'DRAFT' OR (v_mask = 'via_contragent' AND v_code = 'CONFIRMED')
          OR (v_mask = '' AND v_code IN ('CONFIRMED', 'INPROCESS'))) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Изменять можно только документ в статусе «Черновик»';
  END IF;
  IF FIND_IN_SET('reserve_date_from', v_mask) THEN SET v_res_from = p_reserve_date_from; END IF;
  IF FIND_IN_SET('reserve_date_to', v_mask) THEN SET v_res_to = p_reserve_date_to; END IF;
  IF v_res_from > v_res_to THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Дата начала брони позже даты окончания';
  END IF;
  IF FIND_IN_SET('request', v_mask) THEN
    IF NULLIF(p_request_id, 0) <=> p_id THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не может быть заявкой для самого себя';
    END IF;
    CALL hubtrade.WhDoc__CheckRequest(NULLIF(p_request_id, 0));
  END IF;

  CALL hubtrade.Doc__Update(p_id, v_mask, p_number, p_date, p_contract_id, p_basis_id,
                            p_contragent_from_id, p_contragent_to_id, p_location_from_id, p_location_to_id,
                            p_currency_id, p_user_id, p_user_by);

  UPDATE hubtrade.doc_registry r
     SET r.LocationTo_Id = r.LocationFrom_Id
   WHERE r.Doc_Id = p_id
     AND hubtrade.WhDoc__BaseCode(r.DocumentType_Id) = 'Order_Move';

  UPDATE hubtrade.wh_documents d
     SET d.WhDocument_DatePlan      = IF(FIND_IN_SET('date_plan', v_mask),         p_date_plan,                    d.WhDocument_DatePlan),
         d.Reserve_Date_From        = IF(FIND_IN_SET('reserve_date_from', v_mask), p_reserve_date_from,            d.Reserve_Date_From),
         d.Reserve_Date_To          = IF(FIND_IN_SET('reserve_date_to', v_mask),   p_reserve_date_to,              d.Reserve_Date_To),
         d.ViaContragent_Id         = IF(FIND_IN_SET('via_contragent', v_mask),    NULLIF(p_via_contragent_id, 0), d.ViaContragent_Id),
         d.IsOwnTransfer            = IF(FIND_IN_SET('is_own_transfer', v_mask),   IFNULL(p_is_own_transfer, 0),   d.IsOwnTransfer),
         d.Request_Id               = IF(FIND_IN_SET('request', v_mask),           NULLIF(p_request_id, 0),        d.Request_Id),
         d.WhDocument_Comment       = IF(FIND_IN_SET('comment', v_mask),           NULLIF(p_comment, ''),          d.WhDocument_Comment)
   WHERE d.WhDocument_Id = p_id;

  -- места хранения строк, не принадлежащие новому складу, очищаются
  IF FIND_IN_SET('location_from', v_mask) OR FIND_IN_SET('location_to', v_mask) THEN
    SELECT r.LocationFrom_Id, r.LocationTo_Id INTO v_loc_from, v_loc_to
      FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_id;

    UPDATE hubtrade.wh_document_lines l
      LEFT JOIN global_db.locations pf ON pf.location_id = l.PlaceFrom_Id
      LEFT JOIN global_db.locations pt ON pt.location_id = l.PlaceTo_Id
       SET l.PlaceFrom_Id = IF(l.PlaceFrom_Id IS NOT NULL
                               AND NOT (global_db.Location__WarehouseId(pf.location_ids) <=> v_loc_from), NULL, l.PlaceFrom_Id),
           l.PlaceTo_Id   = IF(l.PlaceTo_Id IS NOT NULL
                               AND NOT (global_db.Location__WarehouseId(pt.location_ids) <=> v_loc_to), NULL, l.PlaceTo_Id)
     WHERE l.WhDocument_Id = p_id
       AND (l.PlaceFrom_Id IS NOT NULL OR l.PlaceTo_Id IS NOT NULL);
  END IF;

  -- контракт из заявки, если своего нет
  UPDATE hubtrade.doc_registry r
    JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
    JOIN hubtrade.doc_registry q ON q.Doc_Id = d.Request_Id
     SET r.Contract_Id = q.Contract_Id
   WHERE r.Doc_Id = p_id
     AND r.Contract_Id IS NULL
     AND q.Contract_Id IS NOT NULL;
END