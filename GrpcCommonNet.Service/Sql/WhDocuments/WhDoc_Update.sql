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
--   * Изменять можно только документ в статусе DRAFT. Исключения:
--     via_contragent («через кого») можно менять и в CONFIRMED (кладовщик
--     указывает при исполнении ордера); пустая маска (отметка об изменении
--     при изменении мест хранения в строках) — и в CONFIRMED / INPROCESS.
--   * При смене склада места хранения строк, которые ему не принадлежат,
--     очищаются.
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
  DECLARE v_loc_from  INT;
  DECLARE v_loc_to    INT;

  SELECT 1, d.Status_Code, d.Reserve_Date_From, d.Reserve_Date_To
    INTO v_found, v_code, v_res_from, v_res_to
    FROM cwatis.wh_documents d
   WHERE d.WhDocument_Id = p_id
     FOR UPDATE;

  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;

  SET v_only_via = (v_mask = 'via_contragent');
  IF NOT (v_code = 'DRAFT' OR (v_only_via AND v_code = 'CONFIRMED')
          OR (v_mask = '' AND v_code IN ('CONFIRMED', 'INPROCESS'))) THEN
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

  -- места хранения строк, не принадлежащие новому складу, очищаются
  IF FIND_IN_SET('location_from', v_mask) OR FIND_IN_SET('location_to', v_mask) THEN
    SELECT d.LocationFrom_Id, d.LocationTo_Id INTO v_loc_from, v_loc_to
      FROM cwatis.wh_documents d
     WHERE d.WhDocument_Id = p_id;

    UPDATE cwatis.wh_document_lines l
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
  UPDATE cwatis.wh_documents d
    JOIN cwatis.wh_documents r ON r.WhDocument_Id = d.Request_Id
     SET d.Contract_Id = r.Contract_Id
   WHERE d.WhDocument_Id = p_id
     AND d.Contract_Id IS NULL
     AND r.Contract_Id IS NOT NULL;
END
