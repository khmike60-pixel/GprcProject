CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc__CreateTransferIn`(
  IN  p_out_id  INT,
  IN  p_date    DATETIME,
  IN  p_user_id INT,
  IN  p_user_by VARCHAR(50),
  OUT p_id      INT)
begin
-- ---------------------------------------------------------------------
-- Служебная: «Прием с другого склада» по подтверждённой «Отгрузке на
-- другой склад» p_out_id.
--   * Копия шапки и строк (с местами хранения; место приёмки не указано —
--     склад получателя), Basis_Id = отгрузка, сразу
--     в базовом CONFIRMED с датой подтверждения отгрузки (история: создание
--     системой); итоги — по строкам; выдаются ордера типа, если есть.
--   * У отгрузки может быть одна ожидающая (категория CONFIRMED) приемка.
--   * Своей транзакции нет.
-- Используется: WhDoc__OnStatus
-- ---------------------------------------------------------------------
  DECLARE v_in_type INT;
  DECLARE v_status  INT;

  SELECT t.DocumentType_Id INTO v_in_type
    FROM hubtrade.documenttypes t WHERE t.DocumentType_Code = 'Order_TransferIn';
  IF v_in_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Нет типа документа Order_TransferIn';
  END IF;
  SET v_status = hubtrade.Doc__BaseStatusId(v_in_type, 'CONFIRMED');

  IF EXISTS (SELECT 1 FROM hubtrade.doc_registry r
               JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
              WHERE r.Basis_Id = p_out_id AND r.DocumentType_Id = v_in_type
                AND s.DocumentStatus_Code = 'CONFIRMED') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'По отгрузке уже есть приемка, ожидающая исполнения';
  END IF;

  INSERT INTO hubtrade.doc_registry
         (DocumentType_Id, Doc_Number, Doc_Date, Contract_Id, Basis_Id,
          ContragentFrom_Id, ContragentTo_Id, LocationFrom_Id, LocationTo_Id, CurrencyId,
          DocumentStatus_Id, Status_Date, create_at, create_by, create_userid)
  SELECT v_in_type, r.Doc_Number, r.Doc_Date, r.Contract_Id, r.Doc_Id,
         r.ContragentFrom_Id, r.ContragentTo_Id, r.LocationFrom_Id, r.LocationTo_Id, r.CurrencyId,
         v_status, p_date, NOW(), p_user_by, NULLIF(p_user_id, 0)
    FROM hubtrade.doc_registry r
   WHERE r.Doc_Id = p_out_id;
  SET p_id = LAST_INSERT_ID();

  INSERT INTO hubtrade.document_status_history
         (Doc_Id, View_Type_Id, From_Status_Id, To_Status_Id, Status_Date, Is_System, create_at, create_by, create_userid)
  VALUES (p_id, v_in_type, NULL, v_status, p_date, 1, NOW(), p_user_by, NULLIF(p_user_id, 0));

  INSERT INTO hubtrade.wh_documents
         (WhDocument_Id, WhDocument_DatePlan, Reserve_Date_From, Reserve_Date_To,
          ViaContragent_Id, IsOwnTransfer, Request_Id, WhDocument_Comment)
  SELECT p_id, d.WhDocument_DatePlan, NULL, NULL,
         d.ViaContragent_Id, d.IsOwnTransfer, NULL, d.WhDocument_Comment
    FROM hubtrade.wh_documents d
   WHERE d.WhDocument_Id = p_out_id;

  INSERT INTO hubtrade.wh_document_lines
         (WhDocument_Id, WhDocLine_Order, MGoodGroupId, WhDocLine_Name, UnitId,
          WhDocLine_Qty, WhDocLine_Price, WhDocLine_Amount, WhDocLine_VatPrc,
          WhDocLine_SumVat, WhDocLine_Sum, WhDocLine_Comment, PlaceFrom_Id, PlaceTo_Id,
          create_at, create_by, create_userid)
  SELECT p_id, l.WhDocLine_Order, l.MGoodGroupId, l.WhDocLine_Name, l.UnitId,
         l.WhDocLine_Qty, l.WhDocLine_Price, l.WhDocLine_Amount, l.WhDocLine_VatPrc,
         l.WhDocLine_SumVat, l.WhDocLine_Sum, l.WhDocLine_Comment, l.PlaceFrom_Id, IFNULL(l.PlaceTo_Id, r.LocationTo_Id),
         NOW(), p_user_by, NULLIF(p_user_id, 0)
    FROM hubtrade.wh_document_lines l
    JOIN hubtrade.doc_registry r ON r.Doc_Id = l.WhDocument_Id
   WHERE l.WhDocument_Id = p_out_id
   ORDER BY l.WhDocLine_Order, l.WhDocLine_Id;

  CALL hubtrade.WhDoc__RecalcSums(p_id);
  CALL hubtrade.Doc__SyncViews(p_id, NULL, 'CONFIRMED', p_date, p_user_id, p_user_by);
END