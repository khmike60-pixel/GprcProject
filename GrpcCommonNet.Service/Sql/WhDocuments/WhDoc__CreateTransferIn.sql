CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc__CreateTransferIn`(
  IN  p_out_id  INT,
  IN  p_date    DATETIME,
  IN  p_user_id INT,
  IN  p_user_by VARCHAR(50),
  OUT p_id      INT)
begin
-- ---------------------------------------------------------------------
-- Служебная: «Прием с другого склада» по подтверждённой «Отгрузке на
-- другой склад» p_out_id.
--   * Копия шапки и строк (с местами хранения), Basis_Id = отгрузка, сразу в CONFIRMED с датой
--     подтверждения отгрузки (история: создание системой).
--   * У отгрузки может быть одна активная (CONFIRMED) приемка; есть — ошибка.
--   * Своей транзакции нет.
-- Используется: WhDoc_SetStatus
-- ---------------------------------------------------------------------
  DECLARE v_in_type INT;

  SELECT t.DocumentType_Id INTO v_in_type
    FROM cwatis.documenttypes t WHERE t.DocumentType_Code = 'Order_TransferIn';
  IF v_in_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Нет типа документа Order_TransferIn';
  END IF;

  IF EXISTS (SELECT 1 FROM cwatis.wh_documents d
              WHERE d.Basis_Id = p_out_id AND d.DocumentType_Id = v_in_type AND d.Status_Code = 'CONFIRMED') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'По отгрузке уже есть приемка, ожидающая исполнения';
  END IF;

  INSERT INTO cwatis.wh_documents
         (DocumentType_Id, Status_Code, Status_Date, WhDocument_Number, WhDocument_Date,
          WhDocument_DateOperation, ContragentFrom_Id, ContragentTo_Id, ViaContragent_Id,
          LocationFrom_Id, LocationTo_Id, IsOwnTransfer, Contract_Id, Request_Id,
          Basis_Id, CurrencyId, WhDocument_Comment,
          create_at, create_by, create_userid)
  SELECT v_in_type, 'CONFIRMED', p_date, d.WhDocument_Number, d.WhDocument_Date,
         d.WhDocument_DateOperation, d.ContragentFrom_Id, d.ContragentTo_Id, d.ViaContragent_Id,
         d.LocationFrom_Id, d.LocationTo_Id, d.IsOwnTransfer, d.Contract_Id, NULL,
         d.WhDocument_Id, d.CurrencyId, d.WhDocument_Comment,
         NOW(), p_user_by, NULLIF(p_user_id, 0)
    FROM cwatis.wh_documents d
   WHERE d.WhDocument_Id = p_out_id;
  SET p_id = LAST_INSERT_ID();

  INSERT INTO cwatis.whdocument_status_history
         (WhDocument_Id, View_Type_Id, From_Code, To_Code, Status_Date, Is_System, create_at, create_by, create_userid)
  VALUES (p_id, v_in_type, NULL, 'CONFIRMED', p_date, 1, NOW(), p_user_by, NULLIF(p_user_id, 0));

  INSERT INTO cwatis.wh_document_lines
         (WhDocument_Id, WhDocLine_Order, MGoodGroupId, WhDocLine_Name, UnitId,
          WhDocLine_Qty, WhDocLine_Price, WhDocLine_Amount, WhDocLine_VatPrc,
          WhDocLine_SumVat, WhDocLine_Sum, WhDocLine_Comment, PlaceFrom_Id, PlaceTo_Id,
          create_at, create_by, create_userid)
  SELECT p_id, l.WhDocLine_Order, l.MGoodGroupId, l.WhDocLine_Name, l.UnitId,
         l.WhDocLine_Qty, l.WhDocLine_Price, l.WhDocLine_Amount, l.WhDocLine_VatPrc,
         l.WhDocLine_SumVat, l.WhDocLine_Sum, l.WhDocLine_Comment, l.PlaceFrom_Id, l.PlaceTo_Id,
         NOW(), p_user_by, NULLIF(p_user_id, 0)
    FROM cwatis.wh_document_lines l
   WHERE l.WhDocument_Id = p_out_id
   ORDER BY l.WhDocLine_Order, l.WhDocLine_Id;
END
