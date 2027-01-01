-- 87. Бронь: в заявке — срок в днях, период — с момента бронирования.
--     * wh_documents — новое поле Reserve_Days (срок брони, дней).
--     * Бронирование (EXECUTED) ставит период: с даты статуса на Reserve_Days дней
--       (02.01 на 5 дней — по 07.01 включительно). Возврат до бронирования его
--       очищает.
--     * WhDoc_Create, WhDoc_Update — вместо дат брони принимают срок.
--     * v_wh_documents — поле Reserve_Days.
--     Данные: у прежних заявок срок рассчитывается из их периода. Период
--     забронированных не меняется, у ещё не забронированных очищается.
--     Выполнять после 86 и сразу обновить сервер и клиент: с прежним сервером
--     складские документы не сохранятся. Триггеры не меняются. Можно повторять.

SET @ddl = IF(EXISTS (SELECT 1 FROM information_schema.COLUMNS
                       WHERE TABLE_SCHEMA = 'hubtrade' AND TABLE_NAME = 'wh_documents' AND COLUMN_NAME = 'Reserve_Days'),
              'DO 0',
              'ALTER TABLE hubtrade.wh_documents
                 ADD COLUMN Reserve_Days SMALLINT NULL COMMENT ''Срок брони, дней (задаётся в заявке на бронь)'' AFTER WhDocument_DateFact,
                 MODIFY COLUMN Reserve_Date_From DATE NULL COMMENT ''Бронь с (дата); ставится при бронировании'',
                 MODIFY COLUMN Reserve_Date_To DATE NULL COMMENT ''Бронь по (дата включительно): дата бронирования + срок''');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

CREATE OR REPLACE DEFINER=`bookkeep`@`%` VIEW hubtrade.v_wh_documents AS
-- Складской документ: реестр (doc_registry) + wh_documents, прежние имена колонок.
-- Используется: WhDocumentRepository
SELECT d.WhDocument_Id, d.WhDocument_DatePlan, d.WhDocument_DateFact, d.Reserve_Days, d.Reserve_Date_From, d.Reserve_Date_To,
       d.ViaContragent_Id, d.IsOwnTransfer, d.Request_Id, d.WhDocument_Comment,
       r.DocumentType_Id, r.DocumentStatus_Id, s.DocumentStatus_Code AS Status_Code, s.DocumentStatus_Name AS Status_Name,
       s.DocumentStatus_Short AS Status_Short, r.Status_Date, r.Doc_Number AS WhDocument_Number, r.Doc_Date AS WhDocument_Date,
       r.ContragentFrom_Id, r.ContragentTo_Id, r.LocationFrom_Id, r.LocationTo_Id, r.Contract_Id, r.Basis_Id, r.CurrencyId,
       r.Sum_NoVat, r.Sum_Vat, r.Sum_Total,
       r.create_at, r.create_by, r.create_userid, r.update_at, r.update_by, r.update_userid
  FROM hubtrade.wh_documents d
  JOIN hubtrade.doc_registry r ON r.Doc_Id = d.WhDocument_Id
  JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id;

DROP PROCEDURE IF EXISTS hubtrade.WhDoc_Create;
DELIMITER $$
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
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhDoc_Update;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`WhDoc_Update`(
  IN p_id                 INT,
  IN p_mask               TEXT,
  IN p_number             VARCHAR(50),
  IN p_date               DATE,
  IN p_date_plan          DATETIME,
  IN p_reserve_days       INT,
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
--     number, date, date_plan, reserve_days,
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
--   * Срок брони — от 1 до 365 дней. Период по нему ставится при бронировании
--     (WhDoc__OnStatus).
--   * Заявка — документ типа 'Request_%'. Нет контракта, есть заявка —
--     контракт из заявки.
--   * 0 в ссылках считается NULL. Своей транзакции нет.
-- Используется: WhDocumentRepository.UpdateAsync
-- ---------------------------------------------------------------------
  DECLARE v_mask      TEXT DEFAULT REPLACE(IFNULL(p_mask, ''), ' ', '');
  DECLARE v_code      VARCHAR(30);
  DECLARE v_loc_from  INT;
  DECLARE v_loc_to    INT;

  SELECT s.DocumentStatus_Code
    INTO v_code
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
  IF FIND_IN_SET('reserve_days', v_mask) AND p_reserve_days NOT BETWEEN 1 AND 365 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Срок брони — от 1 до 365 дней';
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
         d.Reserve_Days             = IF(FIND_IN_SET('reserve_days', v_mask),      p_reserve_days,                 d.Reserve_Days),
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
--   * Поступление или оприходование вышло из черновика: в строках без места
--     приёмки ставится склад получателя (у приёма с другого склада — при
--     создании, WhDoc__CreateTransferIn).
--   * Операции (wh_operations): WhDoc__Post — наличие по статусу документа;
--     при проведении пользователем проверяется наличие. Бронь — только статус
--     (WhDoc__IsReserved).
--   * Заявка на бронь. Бронирование (EXECUTED): период — от даты статуса на
--     срок из заявки (Reserve_Days): 02.01 на 5 дней — по 07.01 включительно.
--     Без срока из черновика не выпускается. Возврат или откат до бронирования
--     период очищает; откат снятия брони оставляет прежний.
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

  IF v_type_code = 'Request_Reserve' THEN
    IF IFNULL(p_is_revert, 0) = 0 AND v_to_code IN ('CONFIRMED', 'INPROCESS', 'EXECUTED')
       AND EXISTS (SELECT 1 FROM hubtrade.wh_documents d WHERE d.WhDocument_Id = p_doc_id AND d.Reserve_Days IS NULL) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указан срок брони (дней)';
    END IF;
    IF v_to_code = 'EXECUTED' AND IFNULL(p_is_revert, 0) = 0 THEN
      UPDATE hubtrade.wh_documents d
        JOIN hubtrade.doc_registry r ON r.Doc_Id = d.WhDocument_Id
         SET d.Reserve_Date_From = DATE(r.Status_Date),
             d.Reserve_Date_To   = DATE(r.Status_Date) + INTERVAL d.Reserve_Days DAY
       WHERE d.WhDocument_Id = p_doc_id;
    ELSEIF v_to_code NOT IN ('EXECUTED', 'CANCELLED') THEN
      UPDATE hubtrade.wh_documents d
         SET d.Reserve_Date_From = NULL, d.Reserve_Date_To = NULL
       WHERE d.WhDocument_Id = p_doc_id AND (d.Reserve_Date_From IS NOT NULL OR d.Reserve_Date_To IS NOT NULL);
    END IF;
  END IF;

  IF IFNULL(p_is_revert, 0) = 0 AND v_type_code IN ('Request_Input', 'Order_TransferIn', 'Order_Surplus')
     AND v_from_code = 'DRAFT' AND v_to_code IN ('CONFIRMED', 'INPROCESS', 'EXECUTED') THEN
    UPDATE hubtrade.wh_document_lines l
      JOIN hubtrade.doc_registry r ON r.Doc_Id = l.WhDocument_Id
       SET l.PlaceTo_Id = r.LocationTo_Id
     WHERE l.WhDocument_Id = p_doc_id AND l.PlaceTo_Id IS NULL;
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
                                         IF(v_to_code = 'DRAFT', NOW(), p_date),     -- дата черновика — дата документа
                                         NULL, 1, p_user_id, p_user_by);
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

-- Прежние заявки: срок — из их периода
UPDATE hubtrade.wh_documents d
   SET d.Reserve_Days = LEAST(GREATEST(DATEDIFF(d.Reserve_Date_To, d.Reserve_Date_From), 1), 365)
 WHERE d.Reserve_Days IS NULL AND d.Reserve_Date_From IS NOT NULL AND d.Reserve_Date_To IS NOT NULL;

-- Ещё не забронированные: период поставит бронирование
UPDATE hubtrade.wh_documents d
  JOIN hubtrade.doc_registry r ON r.Doc_Id = d.WhDocument_Id
  JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   SET d.Reserve_Date_From = NULL, d.Reserve_Date_To = NULL
 WHERE s.DocumentStatus_Code NOT IN ('EXECUTED', 'CANCELLED')
   AND (d.Reserve_Date_From IS NOT NULL OR d.Reserve_Date_To IS NOT NULL);

-- Проверка: должно быть 1, 1 и 3
SELECT (SELECT COUNT(*) FROM information_schema.COLUMNS
         WHERE TABLE_SCHEMA = 'hubtrade' AND TABLE_NAME = 'wh_documents' AND COLUMN_NAME = 'Reserve_Days') AS column_ready,
       (SELECT COUNT(*) FROM information_schema.COLUMNS
         WHERE TABLE_SCHEMA = 'hubtrade' AND TABLE_NAME = 'v_wh_documents' AND COLUMN_NAME = 'Reserve_Days') AS view_ready,
       (SELECT COUNT(*) FROM information_schema.ROUTINES
         WHERE ROUTINE_SCHEMA = 'hubtrade'
           AND (ROUTINE_NAME IN ('WhDoc_Create', 'WhDoc_Update') AND ROUTINE_DEFINITION LIKE '%p_reserve_days%'
             OR ROUTINE_NAME = 'WhDoc__OnStatus' AND ROUTINE_DEFINITION LIKE '%Reserve_Days%')) AS routines_ready;
SELECT r.Doc_Number, s.DocumentStatus_Name, d.Reserve_Days, d.Reserve_Date_From, d.Reserve_Date_To
  FROM hubtrade.wh_documents d
  JOIN hubtrade.doc_registry r ON r.Doc_Id = d.WhDocument_Id
  JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
 WHERE d.Reserve_Days IS NOT NULL;
