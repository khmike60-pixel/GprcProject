-- =====================================================================
-- 56. Фактическая дата исполнения в ордерах на отгрузку и на поступление
-- ---------------------------------------------------------------------
-- Выполнять после 55, до установки новых сервера и клиента (прежние со
-- скриптом работают). Триггеры не меняются.
--   1. wh_documents.WhDocument_DateFact — фактическая дата: это дата
--      складских операций. Не указана — дата статуса EXECUTED, как раньше.
--      v_wh_documents пересоздаётся.
--   2. Новая: WhDoc_SetDateFact.
--   3. Изменены: WhDoc__Post, WhDoc_CheckExecute, WhDoc__OnStatus.
-- Операции уже исполненных документов не меняются.
-- Скрипт можно выполнить повторно.
-- =====================================================================
SET NAMES utf8mb4;
SET @old_mode = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES';

DROP PROCEDURE IF EXISTS hubtrade.__s56_prepare;
DELIMITER $$
CREATE PROCEDURE hubtrade.__s56_prepare()
begin
  IF NOT EXISTS (SELECT 1 FROM information_schema.ROUTINES
                  WHERE ROUTINE_SCHEMA = 'hubtrade' AND ROUTINE_NAME = 'WhDoc__Post') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Сначала выполните скрипт 55';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.COLUMNS
                  WHERE TABLE_SCHEMA = 'hubtrade' AND TABLE_NAME = 'wh_documents'
                    AND COLUMN_NAME = 'WhDocument_DateFact') THEN
    ALTER TABLE hubtrade.wh_documents
      MODIFY COLUMN WhDocument_DatePlan DATETIME NULL COMMENT 'Плановая (желаемая) дата',
      ADD COLUMN WhDocument_DateFact DATETIME NULL
        COMMENT 'Фактическая дата исполнения (дата складских операций); нет — дата статуса EXECUTED'
        AFTER WhDocument_DatePlan;
  END IF;
END$$
DELIMITER ;
CALL hubtrade.__s56_prepare();
DROP PROCEDURE hubtrade.__s56_prepare;

CREATE OR REPLACE ALGORITHM=MERGE DEFINER=`bookkeep`@`%` SQL SECURITY DEFINER VIEW hubtrade.v_wh_documents AS
SELECT d.*,
       r.DocumentType_Id, r.DocumentStatus_Id, s.DocumentStatus_Code AS Status_Code,
       s.DocumentStatus_Name AS Status_Name, s.DocumentStatus_Short AS Status_Short, r.Status_Date,
       r.Doc_Number AS WhDocument_Number, r.Doc_Date AS WhDocument_Date,
       r.ContragentFrom_Id, r.ContragentTo_Id, r.LocationFrom_Id, r.LocationTo_Id,
       r.Contract_Id, r.Basis_Id, r.CurrencyId,
       r.Sum_NoVat, r.Sum_Vat, r.Sum_Total,
       r.create_at, r.create_by, r.create_userid, r.update_at, r.update_by, r.update_userid
  FROM hubtrade.wh_documents d
  JOIN hubtrade.doc_registry r ON r.Doc_Id = d.WhDocument_Id
  JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id;

DROP PROCEDURE IF EXISTS hubtrade.WhDoc_SetDateFact;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc_SetDateFact`(
  IN p_id        INT,
  IN p_date_fact DATETIME,      -- NULL — очистить
  IN p_user_id   INT,
  IN p_user_by   VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Фактическая дата исполнения: её указывают в ордере на отгрузку и на
-- поступление до исполнения. Это дата складских операций документа
-- (WhDoc__Post); не указана — операции датируются датой статуса EXECUTED.
--   * Только у отгрузки и поступления.
--   * Только в категориях CONFIRMED и INPROCESS. У исполненного документа
--     сначала откатывают статус.
--   * Не позже текущего момента.
--   * Своей транзакции нет.
-- Используется: WhDocumentRepository.UpdateAsync
-- ---------------------------------------------------------------------
  DECLARE v_type INT;
  DECLARE v_code VARCHAR(30);

  SELECT r.DocumentType_Id, s.DocumentStatus_Code INTO v_type, v_code
    FROM hubtrade.doc_registry r
    JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE r.Doc_Id = p_id
     FOR UPDATE;
  IF v_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;
  IF IFNULL(hubtrade.WhDoc__BaseCode(v_type), '') NOT IN ('Request_Shipment', 'Request_Input') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Фактическая дата указывается только у отгрузки и поступления';
  END IF;
  IF v_code = 'EXECUTED' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ исполнен: чтобы изменить фактическую дату, откатите статус';
  END IF;
  IF v_code NOT IN ('CONFIRMED', 'INPROCESS') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Фактическую дату можно указать только у подтверждённого документа';
  END IF;
  IF p_date_fact > NOW() THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Фактическая дата позже текущего момента';
  END IF;

  UPDATE hubtrade.wh_documents d
     SET d.WhDocument_DateFact = p_date_fact
   WHERE d.WhDocument_Id = p_id;

  -- отметка об изменении
  CALL hubtrade.Doc__Update(p_id, '', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, p_user_id, p_user_by);
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhDoc__Post;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc__Post`(
  IN p_doc_id  INT,
  IN p_check   TINYINT,      -- 1 — проверить наличие (проводит пользователь)
  IN p_user_id INT,
  IN p_user_by VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Служебная: приводит операции документа (wh_operations) в соответствие с
-- его статусом. EXECUTED — операции есть, любой другой статус — нет.
--   * Расход со склада-отправителя: отгрузка, отгрузка на другой склад,
--     списание. Приход на склад-получатель: поступление, приём с другого
--     склада, оприходование. Перемещение внутри склада — расход с одного
--     места и приход на другое.
--   * Узел — место хранения строки, а если не указано — склад.
--   * Дата операции — фактическая дата документа (WhDocument_DateFact, её
--     указывают в ордере на отгрузку и на поступление), а если не указана —
--     дата статуса EXECUTED.
--   * Бронь, акт инвентаризации, услуги и нулевые количества операций не
--     дают. Для документа не складского вида ничего не делает.
--   * Своей транзакции нет.
-- Используется: WhDoc__OnStatus, Doc_RevertStatus
-- ---------------------------------------------------------------------
  DECLARE v_type     INT;
  DECLARE v_base     VARCHAR(100);
  DECLARE v_code     VARCHAR(30);
  DECLARE v_date     DATETIME;
  DECLARE v_loc_from INT;
  DECLARE v_loc_to   INT;
  DECLARE v_out      TINYINT DEFAULT 0;
  DECLARE v_in       TINYINT DEFAULT 0;
  DECLARE v_move     TINYINT DEFAULT 0;

  SELECT r.DocumentType_Id, s.DocumentStatus_Code, IFNULL(d.WhDocument_DateFact, r.Status_Date), r.LocationFrom_Id, r.LocationTo_Id
    INTO v_type, v_code, v_date, v_loc_from, v_loc_to
    FROM hubtrade.doc_registry r
    JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE r.Doc_Id = p_doc_id;

  IF v_type IS NOT NULL THEN
    DELETE FROM hubtrade.wh_operations WHERE Doc_Id = p_doc_id;

    IF v_code = 'EXECUTED' THEN
      SET v_base = hubtrade.WhDoc__BaseCode(v_type);
      SET v_move = IFNULL(v_base = 'Order_Move', 0);
      SET v_out  = IFNULL(v_base IN ('Request_Shipment', 'Order_TransferOut', 'Order_WriteOff', 'Order_Move'), 0);
      SET v_in   = IFNULL(v_base IN ('Request_Input', 'Order_TransferIn', 'Order_Surplus', 'Order_Move'), 0);

      IF v_out = 1 AND v_loc_from IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указан склад отправителя: провести документ нельзя';
      END IF;
      IF v_in = 1 AND v_loc_to IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указан склад получателя: провести документ нельзя';
      END IF;
      IF v_move = 1 AND v_loc_from <> v_loc_to THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Перемещение внутри склада: склад должен быть один';
      END IF;
      IF v_move = 1 AND EXISTS (SELECT 1 FROM hubtrade.wh_document_lines l
                                 WHERE l.WhDocument_Id = p_doc_id
                                   AND IFNULL(l.PlaceFrom_Id, v_loc_from) = IFNULL(l.PlaceTo_Id, v_loc_to)) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Перемещение внутри склада: в каждой строке укажите разные места «откуда» и «куда»';
      END IF;

      -- одновременное проведение по одному складу — по очереди; до записи операций,
      -- иначе два проведения блокируют друг друга
      IF v_out = 1 THEN
        SELECT l.location_id INTO v_loc_from FROM global_db.locations l WHERE l.location_id = v_loc_from FOR UPDATE;
      END IF;

      IF v_out = 1 THEN
        INSERT INTO hubtrade.wh_operations
               (Doc_Id, WhDocLine_Id, Location_Id, MGoodGroupId, Operation_DateTime, Operation_Qty,
                create_at, create_by, create_userid)
        SELECT p_doc_id, l.WhDocLine_Id, IFNULL(l.PlaceFrom_Id, v_loc_from), l.MGoodGroupId, v_date, -l.WhDocLine_Qty,
               NOW(), p_user_by, NULLIF(p_user_id, 0)
          FROM hubtrade.wh_document_lines l
          JOIN global_db.rfr_goods_tree g ON g.MGoodGroupId = l.MGoodGroupId
         WHERE l.WhDocument_Id = p_doc_id AND l.WhDocLine_Qty <> 0 AND IFNULL(g.IsService, 0) = 0;
      END IF;
      IF v_in = 1 THEN
        INSERT INTO hubtrade.wh_operations
               (Doc_Id, WhDocLine_Id, Location_Id, MGoodGroupId, Operation_DateTime, Operation_Qty,
                create_at, create_by, create_userid)
        SELECT p_doc_id, l.WhDocLine_Id, IFNULL(l.PlaceTo_Id, v_loc_to), l.MGoodGroupId, v_date, l.WhDocLine_Qty,
               NOW(), p_user_by, NULLIF(p_user_id, 0)
          FROM hubtrade.wh_document_lines l
          JOIN global_db.rfr_goods_tree g ON g.MGoodGroupId = l.MGoodGroupId
         WHERE l.WhDocument_Id = p_doc_id AND l.WhDocLine_Qty <> 0 AND IFNULL(g.IsService, 0) = 0;
      END IF;

      IF p_check = 1 AND v_out = 1 AND v_move = 0 THEN
        CALL hubtrade.WhDoc__CheckStock(p_doc_id, v_date, 1);
      END IF;
    END IF;
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhDoc_CheckExecute;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc_CheckExecute`(
  IN p_doc_id INT,
  IN p_date   DATETIME)      -- дата статуса; NULL — сейчас. Указана фактическая дата — берётся она
begin
-- ---------------------------------------------------------------------
-- Проверка документа перед исполнением (отгрузки на другой склад — перед
-- подтверждением). Ничего не меняет. Вызывать, пока документ не исполнен.
-- Результат — замечания, пусто — замечаний нет:
--   Is_Error 1 — сервер не проведёт документ, 0 — предупреждение;
--   Check_Code:
--     NO_STOCK    — не хватает наличия на складе (ошибка);
--     RESERVED    — задевается чужая бронь или непринятая отгрузка;
--     PLACE_SHORT — на месте отбора числится меньше, чем в строке;
--     NO_PLACE    — у склада есть места хранения, а в строке место не указано;
--   MGoodGroupId, Good_Name, Need_Qty, Stock_Qty, Message — текст.
-- Используется: WhDocumentRepository.CheckStatusAsync (форма статусов)
-- ---------------------------------------------------------------------
  DECLARE v_date     DATETIME DEFAULT IFNULL(p_date, NOW());
  DECLARE v_type     INT;
  DECLARE v_base     VARCHAR(100);
  DECLARE v_loc_from INT;
  DECLARE v_loc_to   INT;
  DECLARE v_basis    INT;
  DECLARE v_out      TINYINT;
  DECLARE v_in       TINYINT;

  SELECT r.DocumentType_Id, r.LocationFrom_Id, r.LocationTo_Id, r.Basis_Id, IFNULL(d.WhDocument_DateFact, v_date)
    INTO v_type, v_loc_from, v_loc_to, v_basis, v_date
    FROM hubtrade.doc_registry r
    JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id
   WHERE r.Doc_Id = p_doc_id;
  SET v_base = hubtrade.WhDoc__BaseCode(v_type);
  SET v_out  = IFNULL(v_base IN ('Request_Shipment', 'Order_TransferOut', 'Order_WriteOff', 'Order_Move'), 0);
  SET v_in   = IFNULL(v_base IN ('Request_Input', 'Order_TransferIn', 'Order_Surplus'), 0);

  DROP TEMPORARY TABLE IF EXISTS tmp_wh_check;
  CREATE TEMPORARY TABLE tmp_wh_check (
    Is_Error     TINYINT NOT NULL,
    Check_Code   VARCHAR(20) NOT NULL,
    MGoodGroupId INT NOT NULL,
    Need_Qty     DECIMAL(20,2) NULL,
    Stock_Qty    DECIMAL(20,2) NULL,
    Place_Id     INT NULL);

  IF v_out = 1 AND v_base <> 'Order_Move' AND v_loc_from IS NOT NULL THEN
    INSERT INTO tmp_wh_check
    SELECT 1, 'NO_STOCK', x.MGoodGroupId, x.Need, x.Stock, NULL
      FROM (SELECT n.MGoodGroupId, n.Need,
                   LEAST(hubtrade.WhStock__Qty(v_loc_from, n.MGoodGroupId, v_date),
                         hubtrade.WhStock__Qty(v_loc_from, n.MGoodGroupId, NOW())) AS Stock
              FROM (SELECT l.MGoodGroupId, SUM(l.WhDocLine_Qty) AS Need
                      FROM hubtrade.wh_document_lines l WHERE l.WhDocument_Id = p_doc_id
                     GROUP BY l.MGoodGroupId) n) x
     WHERE x.Stock < x.Need;

    -- чужая бронь: своя бронь (основание) и сам документ не учитываются
    INSERT INTO tmp_wh_check
    SELECT 0, 'RESERVED', x.MGoodGroupId, x.Need, x.Free, NULL
      FROM (SELECT n.MGoodGroupId, n.Need,
                   hubtrade.WhStock__Qty(v_loc_from, n.MGoodGroupId, NOW())
                   - hubtrade.WhStock__Reserved(v_loc_from, n.MGoodGroupId, CONCAT_WS(',', p_doc_id, v_basis)) AS Free,
                   hubtrade.WhStock__Qty(v_loc_from, n.MGoodGroupId, NOW()) AS Stock
              FROM (SELECT l.MGoodGroupId, SUM(l.WhDocLine_Qty) AS Need
                      FROM hubtrade.wh_document_lines l WHERE l.WhDocument_Id = p_doc_id
                     GROUP BY l.MGoodGroupId) n) x
     WHERE x.Free < x.Need AND x.Stock >= x.Need;
  END IF;

  IF v_out = 1 THEN
    INSERT INTO tmp_wh_check
    SELECT 0, 'PLACE_SHORT', x.MGoodGroupId, x.Need, x.Stock, x.PlaceFrom_Id
      FROM (SELECT n.MGoodGroupId, n.PlaceFrom_Id, n.Need,
                   hubtrade.WhStock__Qty(n.PlaceFrom_Id, n.MGoodGroupId, v_date) AS Stock
              FROM (SELECT l.MGoodGroupId, l.PlaceFrom_Id, SUM(l.WhDocLine_Qty) AS Need
                      FROM hubtrade.wh_document_lines l
                     WHERE l.WhDocument_Id = p_doc_id AND l.PlaceFrom_Id IS NOT NULL
                     GROUP BY l.MGoodGroupId, l.PlaceFrom_Id) n) x
     WHERE x.Stock < x.Need;
  END IF;

  IF (v_out = 1 AND v_base <> 'Order_Move' AND EXISTS (SELECT 1 FROM global_db.locations p
                               WHERE p.location_type = 3 AND FIND_IN_SET(v_loc_from, p.location_ids) > 0))
     OR (v_in = 1 AND EXISTS (SELECT 1 FROM global_db.locations p
                               WHERE p.location_type = 3 AND FIND_IN_SET(v_loc_to, p.location_ids) > 0)) THEN
    INSERT INTO tmp_wh_check
    SELECT 0, 'NO_PLACE', l.MGoodGroupId, SUM(l.WhDocLine_Qty), NULL, NULL
      FROM hubtrade.wh_document_lines l
     WHERE l.WhDocument_Id = p_doc_id
       AND IF(v_out = 1, l.PlaceFrom_Id, l.PlaceTo_Id) IS NULL
     GROUP BY l.MGoodGroupId;
  END IF;

  SELECT c.Is_Error, c.Check_Code, c.MGoodGroupId, g.MCode AS Good_Name, c.Need_Qty, c.Stock_Qty,
         CASE c.Check_Code
           WHEN 'NO_STOCK'    THEN CONCAT('«', IFNULL(g.MCode, ''), '»: не хватает наличия — нужно ', c.Need_Qty, ', есть ', c.Stock_Qty)
           WHEN 'RESERVED'    THEN CONCAT('«', IFNULL(g.MCode, ''), '»: задевается чужая бронь — нужно ', c.Need_Qty, ', свободно ', c.Stock_Qty)
           WHEN 'PLACE_SHORT' THEN CONCAT('«', IFNULL(g.MCode, ''), '»: на месте «', p.location_name, '» числится ', c.Stock_Qty, ', нужно ', c.Need_Qty)
           ELSE CONCAT('«', IFNULL(g.MCode, ''), '»: не указано место хранения')
         END AS Message
    FROM tmp_wh_check c
    JOIN global_db.rfr_goods_tree g ON g.MGoodGroupId = c.MGoodGroupId
    LEFT JOIN global_db.locations p ON p.location_id = c.Place_Id
   WHERE IFNULL(g.IsService, 0) = 0
   ORDER BY c.Is_Error DESC, c.Check_Code, g.MCode;

  DROP TEMPORARY TABLE IF EXISTS tmp_wh_check;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhDoc__OnStatus;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc__OnStatus`(
  IN p_doc_id      INT,
  IN p_type_id     INT,
  IN p_from_status INT,
  IN p_to_status   INT,
  IN p_date        DATETIME,
  IN p_reason      TEXT,
  IN p_is_revert   TINYINT,
  IN p_user_id     INT,
  IN p_user_by     VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Обработчик смены статуса складского документа (вид WH).
--   * Ордера (представления): Doc__SyncViews — выдача при DRAFT → CONFIRMED,
--     снятие при возврате в DRAFT (и при откате в DRAFT).
--   * Операции (wh_operations): WhDoc__Post — записываются в EXECUTED,
--     удаляются при выходе из него; при проведении пользователем
--     проверяется наличие.
--   * Возврат в DRAFT (и откат в него): фактическая дата очищается — ордер
--     снят, при новой выдаче её указывают заново.
--   * Только при смене статуса пользователем (не при откате: связанные
--     документы откатывает Doc_RevertStatus):
--     - «Отгрузка на другой склад» в CONFIRMED (из DRAFT) — создаётся
--       «Прием с другого склада» (WhDoc__CreateTransferIn);
--     - «Отгрузка на другой склад» из категории CONFIRMED в DRAFT /
--       CANCELLED — ожидающая приемка → CANCELLED (системой);
--     - «Прием с другого склада» в EXECUTED / REJECTED — отгрузка-основание
--       → тот же базовый статус (системой, с той же датой и причиной), и её
--       операции (без проверки наличия: товар уже отправлен);
--     - «Отгрузка на другой склад» в CONFIRMED — проверяется наличие;
--     - отгрузка в EXECUTED, созданная из брони (Basis_Id), — бронь целиком
--       → CANCELLED (системой, с причиной). Дата — не раньше даты брони.
-- Используется: Doc__OnStatus
-- ---------------------------------------------------------------------
  DECLARE v_type_code VARCHAR(100);
  DECLARE v_from_code VARCHAR(30);
  DECLARE v_to_code   VARCHAR(30);
  DECLARE v_basis_id  INT;
  DECLARE v_basis_type INT;
  DECLARE v_in_type   INT;
  DECLARE v_in_id     INT;
  DECLARE v_target    INT;
  DECLARE v_basis_code VARCHAR(30);
  DECLARE v_basis_date DATETIME;
  DECLARE v_number    VARCHAR(255);

  SET v_type_code = hubtrade.WhDoc__BaseCode(p_type_id);
  SELECT s.DocumentStatus_Code INTO v_from_code FROM hubtrade.documentstatuses s WHERE s.DocumentStatus_Id = p_from_status;
  SELECT s.DocumentStatus_Code INTO v_to_code   FROM hubtrade.documentstatuses s WHERE s.DocumentStatus_Id = p_to_status;

  CALL hubtrade.Doc__SyncViews(p_doc_id, v_from_code, v_to_code, p_date, p_user_id, p_user_by);

  IF v_to_code = 'DRAFT' THEN
    UPDATE hubtrade.wh_documents d SET d.WhDocument_DateFact = NULL
     WHERE d.WhDocument_Id = p_doc_id AND d.WhDocument_DateFact IS NOT NULL;
  END IF;

  CALL hubtrade.WhDoc__Post(p_doc_id, IF(IFNULL(p_is_revert, 0) = 0, 1, 0), p_user_id, p_user_by);

  IF IFNULL(p_is_revert, 0) = 0 THEN
    IF v_type_code = 'Order_TransferOut' THEN
      IF v_to_code = 'CONFIRMED' AND v_from_code = 'DRAFT' THEN
        CALL hubtrade.WhDoc__CheckStock(p_doc_id, p_date, 0);
        CALL hubtrade.WhDoc__CreateTransferIn(p_doc_id, p_date, p_user_id, p_user_by, v_in_id);
      ELSEIF v_from_code = 'CONFIRMED' AND v_to_code IN ('DRAFT', 'CANCELLED') THEN
        SELECT t.DocumentType_Id INTO v_in_type
          FROM hubtrade.documenttypes t WHERE t.DocumentType_Code = 'Order_TransferIn';
        SELECT MIN(r.Doc_Id) INTO v_in_id
          FROM hubtrade.doc_registry r
          JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
         WHERE r.Basis_Id = p_doc_id AND r.DocumentType_Id = v_in_type AND s.DocumentStatus_Code = 'CONFIRMED';
        IF v_in_id IS NOT NULL THEN
          CALL hubtrade.Doc__ApplyStatus(v_in_id, v_in_type, hubtrade.Doc__BaseStatusId(v_in_type, 'CANCELLED'),
                                         p_date, NULL, 1, p_user_id, p_user_by);
        END IF;
      END IF;
    ELSEIF v_type_code = 'Order_TransferIn' AND v_to_code IN ('EXECUTED', 'REJECTED') THEN
      SELECT r.Basis_Id INTO v_basis_id FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_doc_id;
      IF v_basis_id IS NOT NULL THEN
        SELECT r.DocumentType_Id INTO v_basis_type FROM hubtrade.doc_registry r WHERE r.Doc_Id = v_basis_id;
        SET v_target = hubtrade.Doc__BaseStatusId(v_basis_type, v_to_code);
        CALL hubtrade.Doc__ApplyStatus(v_basis_id, v_basis_type, v_target, p_date, p_reason, 1, p_user_id, p_user_by);
        CALL hubtrade.WhDoc__Post(v_basis_id, 0, p_user_id, p_user_by);
      END IF;
    ELSEIF v_type_code = 'Request_Shipment' AND v_to_code = 'EXECUTED' THEN
      SELECT r.Basis_Id, r.Doc_Number INTO v_basis_id, v_number FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_doc_id;
      IF v_basis_id IS NOT NULL THEN
        SELECT r.DocumentType_Id, s.DocumentStatus_Code, r.Status_Date INTO v_basis_type, v_basis_code, v_basis_date
          FROM hubtrade.doc_registry r
          JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
         WHERE r.Doc_Id = v_basis_id;
        IF v_basis_code = 'EXECUTED' AND hubtrade.WhDoc__BaseCode(v_basis_type) = 'Request_Reserve' THEN
          CALL hubtrade.Doc__ApplyStatus(v_basis_id, v_basis_type, hubtrade.Doc__BaseStatusId(v_basis_type, 'CANCELLED'),
                                         GREATEST(p_date, v_basis_date),
                                         CONCAT('Отгружено по документу № ', IFNULL(v_number, p_doc_id)),
                                         1, p_user_id, p_user_by);
        END IF;
      END IF;
    END IF;
  END IF;
END$$
DELIMITER ;

SET SESSION sql_mode = @old_mode;

-- ---------------------------------------------------------------------
-- Проверка
-- ---------------------------------------------------------------------
SELECT 'колонка в таблице и представлении' AS check_name, COUNT(*) AS must_be_2
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = 'hubtrade' AND TABLE_NAME IN ('wh_documents', 'v_wh_documents')
   AND COLUMN_NAME = 'WhDocument_DateFact';
SELECT 'процедуры с фактической датой' AS check_name, COUNT(*) AS must_be_4
  FROM information_schema.ROUTINES
 WHERE ROUTINE_SCHEMA = 'hubtrade'
   AND ROUTINE_NAME IN ('WhDoc_SetDateFact', 'WhDoc__Post', 'WhDoc_CheckExecute', 'WhDoc__OnStatus')
   AND ROUTINE_DEFINITION LIKE '%WhDocument_DateFact%';
