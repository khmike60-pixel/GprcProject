-- =====================================================================
-- 59. Дата статуса «Черновик» = дате документа
-- ---------------------------------------------------------------------
-- Для всех документов: складских, контрактов и будущих видов.
-- Выполнять после 58. Прежние сервер и клиент со скриптом работают.
-- Триггеры и таблицы не меняются.
--   1. Новая: Doc__SyncDraftDate.
--   2. Изменены:
--        Doc__Register    — черновик создаётся с датой документа;
--        Doc__Update      — изменилась дата документа — меняется и дата черновика;
--        Doc__ApplyStatus — возврат в черновик ставит дату документа;
--        WhDoc__OnStatus  — отправка возвращена в черновик: ожидающий приём
--                           отменяется текущей датой.
--   3. Данные: дата черновика у существующих документов.
-- Скрипт можно выполнить повторно.
-- =====================================================================
SET NAMES utf8mb4;
SET @old_mode = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES';

DROP PROCEDURE IF EXISTS hubtrade.Doc__SyncDraftDate;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Doc__SyncDraftDate`(
  IN p_doc_id INT)
begin
-- ---------------------------------------------------------------------
-- Служебная: дата статуса категории DRAFT = дате документа (Doc_Date).
--   * Все записи истории о черновике и, если документ сейчас в черновике, —
--     дата статуса в реестре. Когда документ переводили в черновик на самом
--     деле, видно по create_at записи истории.
--   * Своей транзакции нет.
-- Используется: Doc__Update
-- ---------------------------------------------------------------------
  UPDATE hubtrade.document_status_history h
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = h.To_Status_Id
    JOIN hubtrade.doc_registry r ON r.Doc_Id = h.Doc_Id
     SET h.Status_Date = r.Doc_Date
   WHERE h.Doc_Id = p_doc_id AND s.DocumentStatus_Code = 'DRAFT';

  UPDATE hubtrade.doc_registry r
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
     SET r.Status_Date = r.Doc_Date
   WHERE r.Doc_Id = p_doc_id AND s.DocumentStatus_Code = 'DRAFT';
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Doc__Register;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Doc__Register`(
  IN  p_type_id     INT,
  IN  p_kind        VARCHAR(20),     -- ожидаемый вид документа (WH, CONTRACT ...)
  IN  p_number      VARCHAR(255),
  IN  p_date        DATE,
  IN  p_contract_id INT,
  IN  p_basis_id    INT,
  IN  p_from_id     INT,
  IN  p_to_id       INT,
  IN  p_loc_from_id INT,
  IN  p_loc_to_id   INT,
  IN  p_currency_id INT,
  IN  p_status_id   INT,             -- NULL/0 — базовый DRAFT типа
  IN  p_status_date DATETIME,        -- NULL — сейчас; у черновика — всегда дата документа
  IN  p_is_system   TINYINT,         -- 1 — документ создаёт система
  IN  p_user_id     INT,
  IN  p_user_by     VARCHAR(50),
  OUT p_doc_id      INT)
begin
-- ---------------------------------------------------------------------
-- Служебная: создание строки реестра и первой строки истории.
--   * Тип: существует, не представление, вид = p_kind, указана форма
--     (DocumentType_Form) — иначе документы типа не создаются.
--   * Статус: статус этого типа; NULL — базовый DRAFT.
--   * Дата статуса категории DRAFT = дате документа.
--   * Ссылки — Doc__CheckLinks. 0 в ссылках считается NULL.
--   * Своей транзакции нет.
-- Используется: WhDoc_Create, WhDoc__CreateTransferIn, Contract_Create
-- ---------------------------------------------------------------------
  DECLARE v_kind   VARCHAR(20);
  DECLARE v_base   INT;
  DECLARE v_form   VARCHAR(255);
  DECLARE v_found  INT DEFAULT 0;
  DECLARE v_status INT DEFAULT NULLIF(p_status_id, 0);
  DECLARE v_date   DATETIME DEFAULT IFNULL(p_status_date, NOW());

  SELECT 1, t.Doc_Kind, t.Base_Type_Id, t.DocumentType_Form INTO v_found, v_kind, v_base, v_form
    FROM hubtrade.documenttypes t WHERE t.DocumentType_Id = p_type_id;
  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип документа не найден';
  END IF;
  IF v_base IS NOT NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ создаётся в основном типе, а не в представлении';
  END IF;
  IF NOT (v_kind <=> p_kind) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Вид типа документа не подходит для этого документа';
  END IF;
  IF IFNULL(TRIM(v_form), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'У типа не указана форма: документы этого типа не создаются';
  END IF;
  IF p_date IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указана дата документа';
  END IF;

  IF v_status IS NULL THEN
    SET v_status = hubtrade.Doc__BaseStatusId(p_type_id, 'DRAFT');
  ELSEIF NOT EXISTS (SELECT 1 FROM hubtrade.documentstatuses s
                      WHERE s.DocumentStatus_Id = v_status AND s.DocumentType_id = p_type_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус не относится к типу документа';
  END IF;
  IF v_status IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'У типа документа нет базового статуса DRAFT';
  END IF;

  IF EXISTS (SELECT 1 FROM hubtrade.documentstatuses s
              WHERE s.DocumentStatus_Id = v_status AND s.DocumentStatus_Code = 'DRAFT') THEN
    SET v_date = p_date;
  END IF;

  CALL hubtrade.Doc__CheckLinks(NULL, NULLIF(p_contract_id, 0), NULLIF(p_basis_id, 0));

  INSERT INTO hubtrade.doc_registry
         (DocumentType_Id, Doc_Number, Doc_Date, Contract_Id, Basis_Id,
          ContragentFrom_Id, ContragentTo_Id, LocationFrom_Id, LocationTo_Id, CurrencyId,
          DocumentStatus_Id, Status_Date, create_at, create_by, create_userid)
  VALUES (p_type_id, NULLIF(TRIM(p_number), ''), p_date, NULLIF(p_contract_id, 0), NULLIF(p_basis_id, 0),
          NULLIF(p_from_id, 0), NULLIF(p_to_id, 0), NULLIF(p_loc_from_id, 0), NULLIF(p_loc_to_id, 0), NULLIF(p_currency_id, 0),
          v_status, v_date, NOW(), p_user_by, NULLIF(p_user_id, 0));
  SET p_doc_id = LAST_INSERT_ID();

  INSERT INTO hubtrade.document_status_history
         (Doc_Id, View_Type_Id, From_Status_Id, To_Status_Id, Status_Date, Is_System, create_at, create_by, create_userid)
  VALUES (p_doc_id, p_type_id, NULL, v_status, v_date, IFNULL(p_is_system, 0), NOW(), p_user_by, NULLIF(p_user_id, 0));
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Doc__Update;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Doc__Update`(
  IN p_doc_id      INT,
  IN p_mask        TEXT,     -- number,date,contract,basis,contragent_from,contragent_to,location_from,location_to,currency
  IN p_number      VARCHAR(255),
  IN p_date        DATE,
  IN p_contract_id INT,
  IN p_basis_id    INT,
  IN p_from_id     INT,
  IN p_to_id       INT,
  IN p_loc_from_id INT,
  IN p_loc_to_id   INT,
  IN p_currency_id INT,
  IN p_user_id     INT,
  IN p_user_by     VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Служебная: изменение общих полей документа по маске и отметка об
-- изменении (update_*; ставится и при пустой маске).
--   * Проверки состояния документа (например, «только в DRAFT») делает
--     процедура типа до вызова.
--   * Дата документа — это и дата статуса «Черновик» (Doc__SyncDraftDate).
--   * Ссылки — Doc__CheckLinks. 0 в ссылках считается NULL.
--   * Своей транзакции нет.
-- Используется: WhDoc_Update, Contract_Update
-- ---------------------------------------------------------------------
  DECLARE v_mask TEXT DEFAULT REPLACE(IFNULL(p_mask, ''), ' ', '');

  IF FIND_IN_SET('date', v_mask) AND p_date IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указана дата документа';
  END IF;
  CALL hubtrade.Doc__CheckLinks(p_doc_id,
       IF(FIND_IN_SET('contract', v_mask), NULLIF(p_contract_id, 0), NULL),
       IF(FIND_IN_SET('basis', v_mask),    NULLIF(p_basis_id, 0),    NULL));

  UPDATE hubtrade.doc_registry r
     SET r.Doc_Number        = IF(FIND_IN_SET('number', v_mask),          NULLIF(TRIM(p_number), ''), r.Doc_Number),
         r.Doc_Date          = IF(FIND_IN_SET('date', v_mask),            p_date,                     r.Doc_Date),
         r.Contract_Id       = IF(FIND_IN_SET('contract', v_mask),        NULLIF(p_contract_id, 0),   r.Contract_Id),
         r.Basis_Id          = IF(FIND_IN_SET('basis', v_mask),           NULLIF(p_basis_id, 0),      r.Basis_Id),
         r.ContragentFrom_Id = IF(FIND_IN_SET('contragent_from', v_mask), NULLIF(p_from_id, 0),       r.ContragentFrom_Id),
         r.ContragentTo_Id   = IF(FIND_IN_SET('contragent_to', v_mask),   NULLIF(p_to_id, 0),         r.ContragentTo_Id),
         r.LocationFrom_Id   = IF(FIND_IN_SET('location_from', v_mask),   NULLIF(p_loc_from_id, 0),   r.LocationFrom_Id),
         r.LocationTo_Id     = IF(FIND_IN_SET('location_to', v_mask),     NULLIF(p_loc_to_id, 0),     r.LocationTo_Id),
         r.CurrencyId        = IF(FIND_IN_SET('currency', v_mask),        NULLIF(p_currency_id, 0),   r.CurrencyId),
         r.update_at     = NOW(),
         r.update_by     = p_user_by,
         r.update_userid = NULLIF(p_user_id, 0)
   WHERE r.Doc_Id = p_doc_id;

  IF FIND_IN_SET('date', v_mask) THEN
    CALL hubtrade.Doc__SyncDraftDate(p_doc_id);
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Doc__ApplyStatus;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Doc__ApplyStatus`(
  IN p_doc_id    INT,
  IN p_view_id   INT,          -- тип или представление, из формы которого переход; 0/NULL — тип документа
  IN p_to_status INT,
  IN p_date      DATETIME,     -- NULL — сейчас
  IN p_reason    TEXT,
  IN p_is_system TINYINT,
  IN p_user_id   INT,
  IN p_user_by   VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Служебная: один переход статуса без обработчика вида документа.
--   * Представление — сам тип или представление (Base_Type_Id) типа.
--   * Новый статус — статус типа документа, не текущий.
--   * Переход должен быть в documentstatus_transitions для представления;
--     системный (Is_System = 1) — только при p_is_system = 1.
--   * Дата: не позже текущего момента и не раньше даты текущего статуса.
--     У категории DRAFT дата всегда равна дате документа, p_date не
--     учитывается и эти проверки не действуют.
--   * Категория REJECTED от пользователя — причина обязательна.
--   * Пишет статус в реестр и строку истории. Своей транзакции нет.
-- Используется: Doc_SetStatus, обработчики (WhDoc__OnStatus)
-- ---------------------------------------------------------------------
  DECLARE v_type      INT;
  DECLARE v_view      INT;
  DECLARE v_view_base INT;
  DECLARE v_from      INT;
  DECLARE v_from_date DATETIME;
  DECLARE v_from_code VARCHAR(30);
  DECLARE v_to_code   VARCHAR(30);
  DECLARE v_doc_date  DATE;
  DECLARE v_date      DATETIME DEFAULT IFNULL(p_date, NOW());
  DECLARE v_msg       VARCHAR(255);

  SELECT r.DocumentType_Id, r.DocumentStatus_Id, r.Status_Date, r.Doc_Date, s.DocumentStatus_Code
    INTO v_type, v_from, v_from_date, v_doc_date, v_from_code
    FROM hubtrade.doc_registry r
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE r.Doc_Id = p_doc_id
     FOR UPDATE;
  IF v_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;

  SET v_view = IFNULL(NULLIF(p_view_id, 0), v_type);
  IF v_view <> v_type THEN
    SELECT t.Base_Type_Id INTO v_view_base FROM hubtrade.documenttypes t WHERE t.DocumentType_Id = v_view;
    IF NOT (v_view_base <=> v_type) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Представление не относится к типу документа';
    END IF;
  END IF;

  SELECT s.DocumentStatus_Code INTO v_to_code
    FROM hubtrade.documentstatuses s
   WHERE s.DocumentStatus_Id = p_to_status AND s.DocumentType_id = v_type;
  IF v_to_code IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус не относится к типу документа';
  END IF;

  IF p_to_status = v_from THEN
    SET v_msg = LEFT(CONCAT('Документ уже в статусе «', hubtrade.Doc__StatusName(v_view, p_to_status), '»'), 255);
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  IF NOT EXISTS (SELECT 1 FROM hubtrade.documentstatus_transitions x
                  WHERE x.View_Type_Id = v_view
                    AND x.FromStatus_Id = v_from
                    AND x.ToStatus_Id = p_to_status
                    AND (x.Is_System = 0 OR p_is_system = 1)) THEN
    SET v_msg = LEFT(CONCAT('Переход из статуса «', hubtrade.Doc__StatusName(v_view, v_from), '» в «',
                            hubtrade.Doc__StatusName(v_view, p_to_status), '» не разрешён'), 255);
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  IF v_to_code = 'DRAFT' THEN
    SET v_date = v_doc_date;
  ELSEIF v_date > NOW() THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Дата статуса позже текущего момента';
  ELSEIF v_date < v_from_date THEN
    SET v_msg = IF(v_from_code = 'DRAFT',
                   CONCAT('Дата статуса раньше даты документа (', DATE_FORMAT(v_from_date, '%d.%m.%Y'), ')'),
                   CONCAT('Дата статуса раньше даты текущего статуса (', DATE_FORMAT(v_from_date, '%d.%m.%Y %H:%i'), ')'));
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;
  IF v_to_code = 'REJECTED' AND IFNULL(p_is_system, 0) = 0 AND IFNULL(TRIM(p_reason), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите причину отклонения';
  END IF;

  UPDATE hubtrade.doc_registry r
     SET r.DocumentStatus_Id = p_to_status,
         r.Status_Date       = v_date,
         r.update_at         = NOW(),
         r.update_by         = p_user_by,
         r.update_userid     = NULLIF(p_user_id, 0)
   WHERE r.Doc_Id = p_doc_id;

  INSERT INTO hubtrade.document_status_history
         (Doc_Id, View_Type_Id, From_Status_Id, To_Status_Id, Status_Date, Reason, Is_System,
          create_at, create_by, create_userid)
  VALUES (p_doc_id, v_view, v_from, p_to_status, v_date, NULLIF(TRIM(p_reason), ''), IFNULL(p_is_system, 0),
          NOW(), p_user_by, NULLIF(p_user_id, 0));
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
--   * Операции (wh_operations): WhDoc__Post — наличие и бронь по статусу
--     документа; при проведении пользователем проверяется наличие.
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
          CALL hubtrade.WhDoc__Post(v_basis_id, 0, p_user_id, p_user_by);      -- окончание брони
        END IF;
      END IF;
    END IF;
  END IF;
END$$
DELIMITER ;

-- ---------------------------------------------------------------------
-- Данные
-- ---------------------------------------------------------------------
START TRANSACTION;
UPDATE hubtrade.document_status_history h
  JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = h.To_Status_Id
  JOIN hubtrade.doc_registry r ON r.Doc_Id = h.Doc_Id
   SET h.Status_Date = r.Doc_Date
 WHERE s.DocumentStatus_Code = 'DRAFT' AND h.Status_Date <> r.Doc_Date AND h.History_Id > 0;
UPDATE hubtrade.doc_registry r
  JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   SET r.Status_Date = r.Doc_Date
 WHERE s.DocumentStatus_Code = 'DRAFT' AND r.Status_Date <> r.Doc_Date AND r.Doc_Id > 0;
COMMIT;

SET SESSION sql_mode = @old_mode;

-- ---------------------------------------------------------------------
-- Проверка
-- ---------------------------------------------------------------------
SELECT 'дата черновика не равна дате документа' AS check_name, COUNT(*) AS must_be_0
  FROM hubtrade.document_status_history h
  JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = h.To_Status_Id
  JOIN hubtrade.doc_registry r ON r.Doc_Id = h.Doc_Id
 WHERE s.DocumentStatus_Code = 'DRAFT' AND (h.Status_Date <> r.Doc_Date
       OR (r.DocumentStatus_Id = h.To_Status_Id AND r.Status_Date <> r.Doc_Date));
