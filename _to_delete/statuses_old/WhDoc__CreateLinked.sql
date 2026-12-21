CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc__CreateLinked`(
  IN  p_src_id    INT,
  IN  p_type_id   INT,
  IN  p_code      VARCHAR(30),
  IN  p_prefix    VARCHAR(20),
  IN  p_date      DATETIME,
  IN  p_user_id   INT,
  IN  p_user_by   VARCHAR(50),
  OUT p_id        INT)
begin
-- ---------------------------------------------------------------------
-- Служебная: документ типа p_type_id по документу p_src_id (заявке).
--   * У заявки может быть только один активный (не CANCELLED) документ
--     этого типа; есть — ошибка. Отменённые остаются в истории.
--   * Номер — p_prefix + номер заявки (нет номера — её Id); дата — сегодня;
--     дата операции, контрагенты, склады, перемещение, договор, валюта,
--     комментарий — из заявки; Request_Id = заявка. Строки копируются все.
--   * Статус: DRAFT с датой p_date, затем перевод в p_code с той же датой.
--   * Своей транзакции нет.
-- Используется: WhDoc__ApplyStatusActions (CREATE_LINKED)
-- ---------------------------------------------------------------------
  DECLARE v_active    VARCHAR(160);
  DECLARE v_number    VARCHAR(50);
  DECLARE v_type_name VARCHAR(255);
  DECLARE v_msg       VARCHAR(255);

  SELECT IFNULL(NULLIF(TRIM(d.WhDocument_Number), ''), CONCAT('№ ', d.WhDocument_Id)) INTO v_active
    FROM cwatis.wh_documents d
    JOIN cwatis.documentstatuses s ON s.DocumentStatus_Id = d.DocumentStatus_Id
   WHERE d.Request_Id = p_src_id
     AND d.DocumentType_Id = p_type_id
     AND IFNULL(s.DocumentStatus_Code, '') <> 'CANCELLED'
   LIMIT 1;

  IF v_active IS NOT NULL THEN
    SELECT t.DocumentType_Name INTO v_type_name
      FROM cwatis.documenttypes t WHERE t.DocumentType_Id = p_type_id;
    SET v_msg = LEFT(CONCAT('У заявки уже есть документ «', IFNULL(v_type_name, ''), '» ', v_active,
                            '. Сначала отмените его'), 128);
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  SELECT LEFT(CONCAT(IFNULL(p_prefix, ''), IFNULL(NULLIF(TRIM(d.WhDocument_Number), ''), d.WhDocument_Id)), 50)
    INTO v_number
    FROM cwatis.wh_documents d
   WHERE d.WhDocument_Id = p_src_id;

  INSERT INTO cwatis.wh_documents
         (DocumentType_Id, DocumentStatus_Id, WhDocument_Number, WhDocument_Date,
          WhDocument_DateOperation, ContragentFrom_Id, ContragentTo_Id,
          LocationFrom_Id, LocationTo_Id, IsOwnTransfer, Contract_Id, Request_Id,
          Basis_Id, CurrencyId, WhDocument_Comment,
          create_at, create_by, create_userid)
  SELECT p_type_id, ds.DocumentStatus_Id, v_number, CURDATE(),
         d.WhDocument_DateOperation, d.ContragentFrom_Id, d.ContragentTo_Id,
         d.LocationFrom_Id, d.LocationTo_Id, d.IsOwnTransfer, d.Contract_Id, d.WhDocument_Id,
         NULL, d.CurrencyId, d.WhDocument_Comment,
         NOW(), p_user_by, NULLIF(p_user_id, 0)
    FROM cwatis.wh_documents d
    JOIN cwatis.documentstatuses ds ON ds.DocumentType_id = p_type_id AND ds.DocumentStatus_Code = 'DRAFT'
   WHERE d.WhDocument_Id = p_src_id;

  IF ROW_COUNT() = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Связанный документ не создан: нет заявки или у типа нет статуса DRAFT';
  END IF;
  SET p_id = LAST_INSERT_ID();

  -- отметки: по строке на каждый статус типа, DRAFT — с датой p_date
  INSERT INTO cwatis.whdocument_status_marks
         (WhDocument_Id, DocumentStatus_Id, status_date, create_at, create_by, create_userid)
  SELECT p_id, s.DocumentStatus_Id,
         IF(s.DocumentStatus_Code = 'DRAFT', p_date, NULL),
         IF(s.DocumentStatus_Code = 'DRAFT', NOW(), NULL),
         IF(s.DocumentStatus_Code = 'DRAFT', LEFT(p_user_by, 10), NULL),
         IF(s.DocumentStatus_Code = 'DRAFT', NULLIF(p_user_id, 0), NULL)
    FROM cwatis.documentstatuses s
   WHERE s.DocumentType_id = p_type_id;

  -- строки
  INSERT INTO cwatis.wh_document_lines
         (WhDocument_Id, WhDocLine_Order, MGoodGroupId, WhDocLine_Name, UnitId,
          WhDocLine_Qty, WhDocLine_Price, WhDocLine_Amount, WhDocLine_VatPrc,
          WhDocLine_SumVat, WhDocLine_Sum, WhDocLine_Comment,
          create_at, create_by, create_userid)
  SELECT p_id, l.WhDocLine_Order, l.MGoodGroupId, l.WhDocLine_Name, l.UnitId,
         l.WhDocLine_Qty, l.WhDocLine_Price, l.WhDocLine_Amount, l.WhDocLine_VatPrc,
         l.WhDocLine_SumVat, l.WhDocLine_Sum, l.WhDocLine_Comment,
         NOW(), p_user_by, NULLIF(p_user_id, 0)
    FROM cwatis.wh_document_lines l
   WHERE l.WhDocument_Id = p_src_id
   ORDER BY l.WhDocLine_Order, l.WhDocLine_Id;

  IF p_code <> 'DRAFT' THEN
    CALL cwatis.WhDoc__MoveToCode(p_id, p_code, p_date, p_user_id, p_user_by);
  END IF;
END
