CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc_CreateShipment`(
  IN  p_reserve_id INT,
  IN  p_user_id    INT,
  IN  p_user_by    VARCHAR(50),
  OUT p_id         INT)
begin
-- ---------------------------------------------------------------------
-- Создание «Заявки на отгрузку» (черновик) из исполненной брони.
--   * Бронь: тип Request_Reserve или подчинённый, статус EXECUTED, срок не
--     истёк.
--   * У брони может быть одна действующая отгрузка: новую можно создать,
--     если прежняя удалена, отклонена или отменена.
--   * Копируются шапка и строки (с местами хранения); дата — сегодня,
--     основание (Basis_Id) — бронь.
--   * Бронь снимается, когда отгрузка исполнена (WhDoc__OnStatus).
--   * Своей транзакции нет.
-- Результат: p_id — Id отгрузки.
-- Используется: WhDocumentRepository.CreateShipmentAsync (кнопка «Создать отгрузку» в брони)
-- ---------------------------------------------------------------------
  DECLARE v_type      INT;
  DECLARE v_code      VARCHAR(30);
  DECLARE v_to        DATE;
  DECLARE v_ship_type INT;
  DECLARE v_number    VARCHAR(255);
  DECLARE v_contract  INT;
  DECLARE v_from_id   INT;
  DECLARE v_to_id     INT;
  DECLARE v_loc_from  INT;
  DECLARE v_loc_to    INT;
  DECLARE v_currency  INT;
  DECLARE v_other     VARCHAR(255);
  DECLARE v_msg       VARCHAR(500);

  SELECT r.DocumentType_Id, s.DocumentStatus_Code, d.Reserve_Date_To, r.Doc_Number, r.Contract_Id,
         r.ContragentFrom_Id, r.ContragentTo_Id, r.LocationFrom_Id, r.LocationTo_Id, r.CurrencyId
    INTO v_type, v_code, v_to, v_number, v_contract, v_from_id, v_to_id, v_loc_from, v_loc_to, v_currency
    FROM hubtrade.doc_registry r
    JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE r.Doc_Id = p_reserve_id
     FOR UPDATE;
  IF v_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Бронь не найдена';
  END IF;
  IF NOT (hubtrade.WhDoc__BaseCode(v_type) <=> 'Request_Reserve') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Отгрузку можно создать только из брони';
  END IF;
  IF v_code <> 'EXECUTED' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Отгрузку можно создать только из исполненной брони';
  END IF;
  IF v_to < CURDATE() THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Срок брони истёк';
  END IF;

  SELECT IFNULL(r.Doc_Number, r.Doc_Id) INTO v_other
    FROM hubtrade.doc_registry r
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE r.Basis_Id = p_reserve_id
     AND s.DocumentStatus_Code NOT IN ('REJECTED', 'CANCELLED')
     AND hubtrade.WhDoc__BaseCode(r.DocumentType_Id) = 'Request_Shipment'
   LIMIT 1;
  IF v_other IS NOT NULL THEN
    SET v_msg = LEFT(CONCAT('По этой брони уже есть отгрузка № ', v_other), 128);
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  SELECT t.DocumentType_Id INTO v_ship_type
    FROM hubtrade.documenttypes t WHERE t.DocumentType_Code = 'Request_Shipment';

  CALL hubtrade.Doc__Register(v_ship_type, 'WH', v_number, CURDATE(), v_contract, p_reserve_id,
                              v_from_id, v_to_id, v_loc_from, v_loc_to, v_currency,
                              NULL, NULL, 0, p_user_id, p_user_by, p_id);

  INSERT INTO hubtrade.wh_documents
         (WhDocument_Id, WhDocument_DatePlan, Reserve_Date_From, Reserve_Date_To,
          ViaContragent_Id, IsOwnTransfer, Request_Id, WhDocument_Comment)
  SELECT p_id, NOW(), NULL, NULL, d.ViaContragent_Id, d.IsOwnTransfer, NULL, d.WhDocument_Comment
    FROM hubtrade.wh_documents d WHERE d.WhDocument_Id = p_reserve_id;

  INSERT INTO hubtrade.wh_document_lines
         (WhDocument_Id, WhDocLine_Order, MGoodGroupId, WhDocLine_Name, UnitId,
          WhDocLine_Qty, WhDocLine_Price, WhDocLine_Amount, WhDocLine_VatPrc,
          WhDocLine_SumVat, WhDocLine_Sum, WhDocLine_Comment, PlaceFrom_Id, PlaceTo_Id,
          create_at, create_by, create_userid)
  SELECT p_id, l.WhDocLine_Order, l.MGoodGroupId, l.WhDocLine_Name, l.UnitId,
         l.WhDocLine_Qty, l.WhDocLine_Price, l.WhDocLine_Amount, l.WhDocLine_VatPrc,
         l.WhDocLine_SumVat, l.WhDocLine_Sum, l.WhDocLine_Comment, l.PlaceFrom_Id, l.PlaceTo_Id,
         NOW(), p_user_by, NULLIF(p_user_id, 0)
    FROM hubtrade.wh_document_lines l
   WHERE l.WhDocument_Id = p_reserve_id
   ORDER BY l.WhDocLine_Order, l.WhDocLine_Id;

  CALL hubtrade.WhDoc__RecalcSums(p_id);
END