-- =====================================================================
-- 52. Процедуры реестра документов и новой модели статусов
-- ---------------------------------------------------------------------
-- Выполнять после 51 и 51t. Триггеры здесь не меняются.
--   1. Реестр: Doc__Kind, Doc__BaseStatusId, Doc__StatusName/Short,
--      Doc__CheckLinks, Doc__Register, Doc__Update, Doc__SetSums, Doc__Delete.
--   2. Статусы: Doc__ApplyStatus, Doc__OnStatus (обработчик по виду),
--      Contract__OnStatus, Doc_SetStatus, Doc_RevertStatus, Doc_GetStatus.
--   3. Ордера и склад: Doc__SyncViews, WhDoc__OnStatus, WhDoc__RecalcSums,
--      WhDoc__CheckRequest, WhDoc__CheckLinePlaces, WhDoc__CreateTransferIn.
--   4. Складские документы: WhDoc_Create / _Update / _Delete,
--      WhDocLine_Create / _Update / _Delete; удаляются WhDoc_SetStatus,
--      WhDoc_RevertStatus, WhDoc_GetStatus, WhDoc__ApplyStatus.
--   5. Статусы типов: DocStatus_GetByType / _Create / _Update / _Delete /
--      _GetTransitions / _SetTransitions, DocStatus__CopyFromParent.
--   6. Типы: DocType__SetKind, DocType_Create / _Update (p_doc_kind),
--      DocType_Move.
--   7. Контракты: Contract__MainBAccount, Contract__MainSign,
--      Contract__RecalcSums, Contract_Create / _Update / _Delete,
--      ContractLine_Create / _Update / _Delete, Contract_Tree_Get (v_contracts).
--   8. global_db.Location_Merge: незавершённые документы — по реестру.
-- Процедуры без своей транзакции вызываются в транзакции репозитория.
-- =====================================================================
SET NAMES utf8mb4;
SET @old_mode = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES';

-- защита: нужен реестр (скрипт 51)
DROP PROCEDURE IF EXISTS hubtrade.__s52_guard;
DELIMITER $$
CREATE PROCEDURE hubtrade.__s52_guard()
begin
  IF NOT EXISTS (SELECT 1 FROM information_schema.TABLES WHERE TABLE_SCHEMA = 'hubtrade' AND TABLE_NAME = 'doc_registry')
     OR NOT EXISTS (SELECT 1 FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = 'hubtrade' AND TABLE_NAME = 'documenttypes' AND COLUMN_NAME = 'Doc_Kind') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Сначала выполните скрипты 51 и 51t';
  END IF;
END$$
DELIMITER ;
CALL hubtrade.__s52_guard();
DROP PROCEDURE hubtrade.__s52_guard;

-- ---------------------------------------------------------------------
-- 1. Реестр: функции и служебные процедуры
-- ---------------------------------------------------------------------
DROP FUNCTION IF EXISTS hubtrade.Doc__Kind;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION hubtrade.Doc__Kind(p_type_id INT) RETURNS varchar(20)
    READS SQL DATA
begin
-- Вид документа типа (document_kinds); NULL — папка / тип не найден.
  RETURN (SELECT t.Doc_Kind FROM hubtrade.documenttypes t WHERE t.DocumentType_Id = p_type_id);
END$$
DELIMITER ;

DROP FUNCTION IF EXISTS hubtrade.Doc__BaseStatusId;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION hubtrade.Doc__BaseStatusId(p_type_id INT, p_code VARCHAR(30)) RETURNS int
    READS SQL DATA
begin
-- Базовый статус типа p_type_id категории p_code (для представления — его основного типа).
  RETURN (SELECT s.DocumentStatus_Id
            FROM hubtrade.documenttypes t
            JOIN hubtrade.documentstatuses s
              ON s.DocumentType_id = IFNULL(t.Base_Type_Id, t.DocumentType_Id)
             AND s.Is_Base = 1 AND s.DocumentStatus_Code = p_code
           WHERE t.DocumentType_Id = p_type_id);
END$$
DELIMITER ;

DROP FUNCTION IF EXISTS hubtrade.Doc__StatusName;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION hubtrade.Doc__StatusName(p_view_id INT, p_status_id INT) RETURNS varchar(100)
    READS SQL DATA
begin
-- Название статуса в представлении: своё у представления, иначе — статуса типа.
  RETURN IFNULL((SELECT n.Status_Name FROM hubtrade.doc_view_status_names n
                  WHERE n.View_Type_Id = p_view_id AND n.DocumentStatus_Id = p_status_id),
                (SELECT s.DocumentStatus_Name FROM hubtrade.documentstatuses s
                  WHERE s.DocumentStatus_Id = p_status_id));
END$$
DELIMITER ;

DROP FUNCTION IF EXISTS hubtrade.Doc__StatusShort;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION hubtrade.Doc__StatusShort(p_view_id INT, p_status_id INT) RETURNS varchar(20)
    READS SQL DATA
begin
-- Краткое название статуса в представлении: своё у представления, иначе — статуса типа.
  RETURN IFNULL((SELECT n.Status_Short FROM hubtrade.doc_view_status_names n
                  WHERE n.View_Type_Id = p_view_id AND n.DocumentStatus_Id = p_status_id),
                (SELECT s.DocumentStatus_Short FROM hubtrade.documentstatuses s
                  WHERE s.DocumentStatus_Id = p_status_id));
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Doc__CheckLinks;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.Doc__CheckLinks(
  IN p_doc_id      INT,       -- сам документ (NULL — новый)
  IN p_contract_id INT,       -- NULL — не проверяется
  IN p_basis_id    INT)       -- NULL — не проверяется
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: проверка ссылок документа.
--   * Контракт — документ реестра, тип которого допускает привязку
--     (documenttypes.IsContract = 1).
--   * Основание — документ реестра; не сам документ.
-- Используется: Doc__Register, Doc__Update
-- ---------------------------------------------------------------------
  IF p_contract_id IS NOT NULL THEN
    IF p_contract_id <=> p_doc_id THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не может ссылаться на себя как на контракт';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM hubtrade.doc_registry r
                     JOIN hubtrade.documenttypes t ON t.DocumentType_Id = r.DocumentType_Id
                    WHERE r.Doc_Id = p_contract_id AND t.IsContract = 1) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Указанный контракт не найден или к документам его типа нельзя привязывать другие документы';
    END IF;
  END IF;
  IF p_basis_id IS NOT NULL THEN
    IF p_basis_id <=> p_doc_id THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не может быть основанием самого себя';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_basis_id) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ-основание не найден';
    END IF;
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Doc__Register;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.Doc__Register(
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
  IN  p_status_date DATETIME,        -- NULL — сейчас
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
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.Doc__Update(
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
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Doc__SetSums;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.Doc__SetSums(
  IN p_doc_id    INT,
  IN p_sum_novat DECIMAL(20,2),
  IN p_sum_vat   DECIMAL(20,2),
  IN p_sum_total DECIMAL(20,2))
begin
-- Служебная: итоги документа (считает процедура типа). NULL — 0.
-- Используется: WhDoc__RecalcSums, Contract__RecalcSums, Contract_Create / _Update (суммы без строк)
  UPDATE hubtrade.doc_registry r
     SET r.Sum_NoVat = IFNULL(p_sum_novat, 0),
         r.Sum_Vat   = IFNULL(p_sum_vat, 0),
         r.Sum_Total = IFNULL(p_sum_total, 0)
   WHERE r.Doc_Id = p_doc_id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Doc__Delete;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.Doc__Delete(IN p_doc_id INT)
begin
-- ---------------------------------------------------------------------
-- Служебная: удаление документа. Таблица типа, её строки, представления
-- и история удаляются каскадом. Документ, на который ссылаются другие
-- (контракт, основание), не удаляется — ошибка внешнего ключа.
-- Проверки «можно ли удалять» делает процедура типа.
-- Используется: WhDoc_Delete, Contract_Delete, Doc_RevertStatus
-- ---------------------------------------------------------------------
  DELETE FROM hubtrade.doc_registry WHERE Doc_Id = p_doc_id;
END$$
DELIMITER ;

-- ---------------------------------------------------------------------
-- 2. Статусы: смена, обработчики, откат, данные для формы
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS hubtrade.Doc__ApplyStatus;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.Doc__ApplyStatus(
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
--   * Категория REJECTED от пользователя — причина обязательна.
--   * Пишет статус в реестр и строку истории. Своей транзакции нет.
-- Используется: Doc_SetStatus, обработчики (WhDoc__OnStatus)
-- ---------------------------------------------------------------------
  DECLARE v_type      INT;
  DECLARE v_view      INT;
  DECLARE v_view_base INT;
  DECLARE v_from      INT;
  DECLARE v_from_date DATETIME;
  DECLARE v_to_code   VARCHAR(30);
  DECLARE v_date      DATETIME DEFAULT IFNULL(p_date, NOW());
  DECLARE v_msg       VARCHAR(255);

  SELECT r.DocumentType_Id, r.DocumentStatus_Id, r.Status_Date INTO v_type, v_from, v_from_date
    FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_doc_id FOR UPDATE;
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

  IF v_date > NOW() THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Дата статуса позже текущего момента';
  END IF;
  IF v_date < v_from_date THEN
    SET v_msg = CONCAT('Дата статуса раньше даты текущего статуса (', DATE_FORMAT(v_from_date, '%d.%m.%Y %H:%i'), ')');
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

DROP PROCEDURE IF EXISTS hubtrade.Contract__OnStatus;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.Contract__OnStatus(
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
-- Обработчик смены статуса контракта. Пока действий нет.
-- Используется: Doc__OnStatus
  DO 0;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Doc__OnStatus;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.Doc__OnStatus(
  IN p_doc_id      INT,
  IN p_from_status INT,
  IN p_to_status   INT,
  IN p_date        DATETIME,
  IN p_reason      TEXT,
  IN p_is_revert   TINYINT,
  IN p_user_id     INT,
  IN p_user_by     VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Служебная: вызов обработчика вида документа (documenttypes.Doc_Kind)
-- после смены статуса или отката.
--   WH — WhDoc__OnStatus, CONTRACT — Contract__OnStatus, остальные — нет.
-- Используется: Doc_SetStatus, Doc_RevertStatus
-- ---------------------------------------------------------------------
  DECLARE v_type INT;
  DECLARE v_kind VARCHAR(20);

  SELECT r.DocumentType_Id INTO v_type FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_doc_id;
  SET v_kind = hubtrade.Doc__Kind(v_type);

  IF v_kind = 'WH' THEN
    CALL hubtrade.WhDoc__OnStatus(p_doc_id, v_type, p_from_status, p_to_status, p_date, p_reason, p_is_revert, p_user_id, p_user_by);
  ELSEIF v_kind = 'CONTRACT' THEN
    CALL hubtrade.Contract__OnStatus(p_doc_id, v_type, p_from_status, p_to_status, p_date, p_reason, p_is_revert, p_user_id, p_user_by);
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Doc_SetStatus;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.Doc_SetStatus(
  IN p_doc_id          INT,
  IN p_view_id         INT,
  IN p_expected_status INT,
  IN p_to_status       INT,
  IN p_date            DATETIME,
  IN p_reason          TEXT,
  IN p_user_id         INT,
  IN p_user_by         VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Смена статуса любого документа пользователем (одна операция — один
-- переход).
--   p_view_id         — тип или представление, из формы которого меняется
--                       статус; 0/NULL — тип документа.
--   p_expected_status — статус, который видел пользователь; на сервере
--                       другой — ошибка, ничего не пишется.
--   Проверки и запись — Doc__ApplyStatus; затем обработчик вида
--   документа (Doc__OnStatus): ордера, перемещения и т.п.
--   Своей транзакции нет: вызывается в транзакции репозитория.
-- Используется: WhDocumentRepository.SetStatusAsync, ContractRepository.SetStatusAsync
-- ---------------------------------------------------------------------
  DECLARE v_from INT;
  DECLARE v_date DATETIME;

  SELECT r.DocumentStatus_Id INTO v_from FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_doc_id FOR UPDATE;
  IF v_from IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;
  IF NOT (v_from <=> p_expected_status) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус документа изменён другим пользователем. Обновите данные';
  END IF;

  CALL hubtrade.Doc__ApplyStatus(p_doc_id, p_view_id, p_to_status, p_date, p_reason, 0, p_user_id, p_user_by);

  SELECT r.Status_Date INTO v_date FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_doc_id;
  CALL hubtrade.Doc__OnStatus(p_doc_id, v_from, p_to_status, v_date, p_reason, 0, p_user_id, p_user_by);
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Doc_RevertStatus;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.Doc_RevertStatus(
  IN p_doc_id          INT,
  IN p_expected_status INT,
  IN p_user_id         INT,
  IN p_user_by         VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Откат последнего перехода статуса документа (кнопка «Откатить статус»;
-- право на кнопку проверяет клиент).
--   * p_expected_status — статус, который видел пользователь; другой — ошибка.
--   * Документ в статусе категории DRAFT не откатывается.
--   * Документ возвращается в статус «из» последней записи истории с датой
--     предыдущей записи; запись истории удаляется.
--   * Связанные документы (Basis_Id в обе стороны), изменённые той же
--     операцией (системная запись, не дальше 2 секунд):
--       - переход — откатывается так же;
--       - создание документа — документ удаляется.
--     Связанный документ, ушедший дальше, запрещает откат.
--   * Обработчик вида документа вызывается для самого документа с
--     признаком «откат» (ордер при возврате в DRAFT удаляется).
--   * Своей транзакции нет.
-- Результат: изменённые документы — Doc_Id, Action ('U' — изменён,
-- 'D' — удалён); первая строка — сам документ.
-- Используется: WhDocumentRepository.RevertStatusAsync, ContractRepository.RevertStatusAsync
-- ---------------------------------------------------------------------
  DECLARE v_cur      INT;
  DECLARE v_code     VARCHAR(30);
  DECLARE v_basis    INT;
  DECLARE v_hid      INT;
  DECLARE v_from     INT;
  DECLARE v_at       DATETIME;
  DECLARE v_sys      TINYINT;
  DECLARE v_new_date DATETIME;
  DECLARE v_done     INT DEFAULT 0;
  DECLARE l_id       INT;
  DECLARE l_number   VARCHAR(255);
  DECLARE l_hid      INT;
  DECLARE l_from     INT;
  DECLARE l_at       DATETIME;
  DECLARE l_sys      TINYINT;
  DECLARE cur CURSOR FOR
    SELECT l.Doc_Id, l.Doc_Number, h.History_Id, h.From_Status_Id, h.create_at, h.Is_System
      FROM hubtrade.doc_registry l
      JOIN hubtrade.document_status_history h
        ON h.History_Id = (SELECT MAX(x.History_Id) FROM hubtrade.document_status_history x WHERE x.Doc_Id = l.Doc_Id)
     WHERE l.Doc_Id <> p_doc_id
       AND (l.Basis_Id = p_doc_id OR l.Doc_Id = v_basis);
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

  SELECT r.DocumentStatus_Id, s.DocumentStatus_Code, r.Basis_Id INTO v_cur, v_code, v_basis
    FROM hubtrade.doc_registry r
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE r.Doc_Id = p_doc_id
     FOR UPDATE;
  SET v_done = 0;
  IF v_cur IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;
  IF NOT (v_cur <=> p_expected_status) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус документа уже изменён: обновите документ';
  END IF;
  IF v_code = 'DRAFT' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ в черновике: откат невозможен, подтвердите документ заново';
  END IF;

  SELECT h.History_Id, h.From_Status_Id, h.create_at, h.Is_System INTO v_hid, v_from, v_at, v_sys
    FROM hubtrade.document_status_history h
   WHERE h.Doc_Id = p_doc_id
   ORDER BY h.History_Id DESC
   LIMIT 1;
  SET v_done = 0;
  IF v_hid IS NULL OR v_from IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'У документа нет перехода, который можно откатить';
  END IF;

  DROP TEMPORARY TABLE IF EXISTS tmp_doc_revert;
  CREATE TEMPORARY TABLE tmp_doc_revert (
    Doc_Id INT NOT NULL, Action CHAR(1) NOT NULL, History_Id INT NULL, From_Status_Id INT NULL);
  INSERT INTO tmp_doc_revert VALUES (p_doc_id, 'U', v_hid, v_from);

  OPEN cur;
  read_loop: LOOP
    FETCH cur INTO l_id, l_number, l_hid, l_from, l_at, l_sys;
    IF v_done = 1 THEN LEAVE read_loop; END IF;
    IF (l_sys = 1 OR v_sys = 1) AND ABS(TIMESTAMPDIFF(SECOND, l_at, v_at)) <= 2 THEN
      INSERT INTO tmp_doc_revert VALUES (l_id, IF(l_from IS NULL, 'D', 'U'), l_hid, l_from);
    ELSEIF l_hid > v_hid THEN
      CLOSE cur;
      SET @doc_revert_msg = LEFT(CONCAT('Связанный документ № ', IFNULL(l_number, l_id),
                                        ' изменён позже. Сначала откатите статус в нём'), 128);
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @doc_revert_msg;
    END IF;
  END LOOP;
  CLOSE cur;

  -- документы, созданные этой операцией (триггер удаления строк — в обход)
  SET @ht_installer = 1;
  DELETE r FROM hubtrade.doc_registry r
    JOIN tmp_doc_revert t ON t.Doc_Id = r.Doc_Id AND t.Action = 'D';
  SET @ht_installer = NULL;

  -- переходы: удалить запись истории, статус — «из», дата — предыдущей записи
  DELETE h FROM hubtrade.document_status_history h
    JOIN tmp_doc_revert t ON t.History_Id = h.History_Id AND t.Action = 'U';

  UPDATE hubtrade.doc_registry r
    JOIN tmp_doc_revert t ON t.Doc_Id = r.Doc_Id AND t.Action = 'U'
     SET r.DocumentStatus_Id = t.From_Status_Id,
         r.Status_Date       = (SELECT h.Status_Date FROM hubtrade.document_status_history h
                                 WHERE h.Doc_Id = r.Doc_Id ORDER BY h.History_Id DESC LIMIT 1),
         r.update_at         = NOW(),
         r.update_by         = p_user_by,
         r.update_userid     = NULLIF(p_user_id, 0);

  -- связанные документы, вернувшиеся в черновик, — без представлений
  DELETE v FROM hubtrade.doc_views v
    JOIN tmp_doc_revert t ON t.Doc_Id = v.Doc_Id AND t.Action = 'U' AND t.Doc_Id <> p_doc_id
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = t.From_Status_Id
   WHERE s.DocumentStatus_Code = 'DRAFT';

  SELECT r.Status_Date INTO v_new_date FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_doc_id;
  CALL hubtrade.Doc__OnStatus(p_doc_id, v_cur, v_from, v_new_date, NULL, 1, p_user_id, p_user_by);

  SELECT t.Doc_Id, t.Action FROM tmp_doc_revert t ORDER BY (t.Doc_Id <> p_doc_id), t.Doc_Id;
  DROP TEMPORARY TABLE IF EXISTS tmp_doc_revert;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Doc_GetStatus;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.Doc_GetStatus(
  IN p_doc_id  INT,
  IN p_view_id INT)
begin
-- ---------------------------------------------------------------------
-- Статус документа для формы статусов в представлении p_view_id
-- (0/NULL — тип документа). Названия статусов — в представлении.
-- Четыре результата:
--   1. Документ: Doc_Id, View_Type_Id, DocumentStatus_Id, Status_Code
--      (категория), Status_Name, Status_Short, Status_Date.
--   2. История по порядку: из статуса / в статус (Id, категория, название),
--      дата, причина, системный, представление, кто и когда.
--   3. Переходы пользователя из текущего статуса в этом представлении
--      (системные не показываются).
--   4. Статусы для формы: статусы из переходов этого представления и его
--      представлений-ордеров и текущий статус; по порядку.
--      Is_Final = 1 — из статуса нет переходов ни в одном представлении
--      документа (тип и его ордера).
-- Используется: WhDocumentRepository.GetStatusAsync, ContractRepository.GetStatusAsync
-- ---------------------------------------------------------------------
  DECLARE v_type INT;
  DECLARE v_view INT;
  DECLARE v_cur  INT;
  DECLARE v_base INT;

  SELECT r.DocumentType_Id, r.DocumentStatus_Id INTO v_type, v_cur
    FROM hubtrade.doc_registry r WHERE r.Doc_Id = p_doc_id;
  IF v_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;
  SET v_view = IFNULL(NULLIF(p_view_id, 0), v_type);
  IF v_view <> v_type THEN
    SELECT t.Base_Type_Id INTO v_base FROM hubtrade.documenttypes t WHERE t.DocumentType_Id = v_view;
    IF NOT (v_base <=> v_type) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Представление не относится к типу документа';
    END IF;
  END IF;

  SELECT r.Doc_Id, v_view AS View_Type_Id, r.DocumentStatus_Id, s.DocumentStatus_Code AS Status_Code,
         hubtrade.Doc__StatusName(v_view, r.DocumentStatus_Id) AS Status_Name,
         hubtrade.Doc__StatusShort(v_view, r.DocumentStatus_Id) AS Status_Short,
         r.Status_Date
    FROM hubtrade.doc_registry r
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE r.Doc_Id = p_doc_id;

  SELECT h.History_Id,
         h.From_Status_Id, sf.DocumentStatus_Code AS From_Code, hubtrade.Doc__StatusName(v_view, h.From_Status_Id) AS From_Name,
         h.To_Status_Id, st.DocumentStatus_Code AS To_Code, hubtrade.Doc__StatusName(v_view, h.To_Status_Id) AS To_Name,
         h.Status_Date, h.Reason, h.Is_System, h.View_Type_Id, h.create_at, h.create_by, h.create_userid
    FROM hubtrade.document_status_history h
    LEFT JOIN hubtrade.documentstatuses sf ON sf.DocumentStatus_Id = h.From_Status_Id
    JOIN hubtrade.documentstatuses st ON st.DocumentStatus_Id = h.To_Status_Id
   WHERE h.Doc_Id = p_doc_id
   ORDER BY h.History_Id;

  SELECT x.ToStatus_Id AS To_Status_Id, s.DocumentStatus_Code AS To_Code,
         hubtrade.Doc__StatusName(v_view, x.ToStatus_Id) AS To_Name, s.DocumentStatus_Order
    FROM hubtrade.documentstatus_transitions x
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = x.ToStatus_Id
   WHERE x.View_Type_Id = v_view
     AND x.FromStatus_Id = v_cur
     AND x.Is_System = 0
   ORDER BY s.DocumentStatus_Order;

  SELECT s.DocumentStatus_Id, s.DocumentStatus_Code AS Status_Code,
         hubtrade.Doc__StatusName(v_view, s.DocumentStatus_Id) AS Status_Name,
         hubtrade.Doc__StatusShort(v_view, s.DocumentStatus_Id) AS Status_Short,
         s.DocumentStatus_Order,
         NOT EXISTS (SELECT 1 FROM hubtrade.documentstatus_transitions f
                      WHERE f.FromStatus_Id = s.DocumentStatus_Id
                        AND (f.View_Type_Id = v_type
                             OR f.View_Type_Id IN (SELECT o.DocumentType_Id FROM hubtrade.documenttypes o
                                                    WHERE o.Base_Type_Id = v_type))) AS Is_Final
    FROM hubtrade.documentstatuses s
   WHERE s.DocumentType_id = v_type
     AND (s.DocumentStatus_Id = v_cur
          OR EXISTS (SELECT 1 FROM hubtrade.documentstatus_transitions x
                      WHERE (x.View_Type_Id = v_view
                             OR x.View_Type_Id IN (SELECT o.DocumentType_Id FROM hubtrade.documenttypes o
                                                    WHERE o.Base_Type_Id = v_view))
                        AND (x.FromStatus_Id = s.DocumentStatus_Id OR x.ToStatus_Id = s.DocumentStatus_Id)))
   ORDER BY s.DocumentStatus_Order;
END$$
DELIMITER ;

-- ---------------------------------------------------------------------
-- 3. Представления (ордера) и обработчик складских документов
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS hubtrade.Doc__SyncViews;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.Doc__SyncViews(
  IN p_doc_id    INT,
  IN p_from_code VARCHAR(30),   -- категория «из»; NULL — документ только что создан
  IN p_to_code   VARCHAR(30),   -- категория «в»
  IN p_date      DATETIME,
  IN p_user_id   INT,
  IN p_user_by   VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Служебная: выдача и снятие представлений документа (ордеров).
--   * Переход в категорию DRAFT — представления удаляются.
--   * Переход из DRAFT (или создание) в категорию CONFIRMED — выдаются
--     все представления типа (documenttypes.Base_Type_Id = тип), которых
--     ещё нет: номер = номер документа + '_O', дата = дата статуса.
--   * Остальные переходы представления не меняют (при CANCELLED, REJECTED,
--     INPROCESS, EXECUTED ордер остаётся с общим статусом).
-- Используется: Doc__OnStatus, Doc_RevertStatus, WhDoc__CreateTransferIn
-- ---------------------------------------------------------------------
  IF p_to_code = 'DRAFT' THEN
    DELETE FROM hubtrade.doc_views WHERE Doc_Id = p_doc_id;
  ELSEIF p_to_code = 'CONFIRMED' AND IFNULL(p_from_code, 'DRAFT') = 'DRAFT' THEN
    INSERT INTO hubtrade.doc_views (Doc_Id, View_Type_Id, View_Number, View_Date, create_at, create_by, create_userid)
    SELECT r.Doc_Id, v.DocumentType_Id, CONCAT(IFNULL(r.Doc_Number, r.Doc_Id), '_O'),
           DATE(IFNULL(p_date, NOW())), NOW(), p_user_by, NULLIF(p_user_id, 0)
      FROM hubtrade.doc_registry r
      JOIN hubtrade.documenttypes v ON v.Base_Type_Id = r.DocumentType_Id
     WHERE r.Doc_Id = p_doc_id
       AND NOT EXISTS (SELECT 1 FROM hubtrade.doc_views x
                        WHERE x.Doc_Id = r.Doc_Id AND x.View_Type_Id = v.DocumentType_Id);
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhDoc__RecalcSums;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.WhDoc__RecalcSums(IN p_doc_id INT)
begin
-- Служебная: итоги складского документа по строкам (сумма без НДС, НДС, с НДС).
-- Используется: WhDocLine_*, WhDoc__CreateTransferIn
  DECLARE v_novat DECIMAL(20,2);
  DECLARE v_vat   DECIMAL(20,2);
  DECLARE v_total DECIMAL(20,2);

  SELECT SUM(l.WhDocLine_Amount), SUM(l.WhDocLine_SumVat), SUM(l.WhDocLine_Sum)
    INTO v_novat, v_vat, v_total
    FROM hubtrade.wh_document_lines l
   WHERE l.WhDocument_Id = p_doc_id;
  CALL hubtrade.Doc__SetSums(p_doc_id, v_novat, v_vat, v_total);
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhDoc__CheckRequest;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.WhDoc__CheckRequest(IN p_request_id INT)
begin
-- ---------------------------------------------------------------------
-- Служебная: проверяет, что документ p_request_id существует и является
-- заявкой (код типа начинается с 'Request_'). NULL — заявки нет, проверка
-- не нужна.
-- Используется: WhDoc_Create, WhDoc_Update
-- ---------------------------------------------------------------------
  IF p_request_id IS NOT NULL AND NOT EXISTS (
       SELECT 1
         FROM hubtrade.wh_documents d
         JOIN hubtrade.doc_registry r ON r.Doc_Id = d.WhDocument_Id
         JOIN hubtrade.documenttypes t ON t.DocumentType_Id = r.DocumentType_Id
        WHERE d.WhDocument_Id = p_request_id
          AND t.DocumentType_Code LIKE 'Request\_%') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ, указанный как заявка, не найден или не является заявкой';
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhDoc__CheckLinePlaces;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.WhDoc__CheckLinePlaces(
  IN p_document_id   INT,
  IN p_place_from_id INT,      -- место отбора; NULL — не проверяется
  IN p_place_to_id   INT)      -- место приёмки; NULL — не проверяется
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: проверка мест хранения строки складского документа.
--   * Место отбора — место хранения (тип 3) склада-отправителя документа
--     (LocationFrom_Id), место приёмки — склада-получателя (LocationTo_Id).
-- Используется: WhDocLine_Create, WhDocLine_Update
-- ---------------------------------------------------------------------
  DECLARE v_loc_from INT;
  DECLARE v_loc_to   INT;
  DECLARE v_type     INT;
  DECLARE v_ids      VARCHAR(1000);
  DECLARE v_name     VARCHAR(250);
  DECLARE v_msg      VARCHAR(500);

  IF p_place_from_id IS NULL AND p_place_to_id IS NULL THEN
    -- проверять нечего
    SET v_msg = NULL;
  ELSE
    SELECT r.LocationFrom_Id, r.LocationTo_Id INTO v_loc_from, v_loc_to
      FROM hubtrade.doc_registry r
     WHERE r.Doc_Id = p_document_id;

    IF p_place_from_id IS NOT NULL THEN
      SET v_type = NULL;
      SELECT l.location_type, l.location_ids, l.location_name INTO v_type, v_ids, v_name
        FROM global_db.locations l
       WHERE l.location_id = p_place_from_id;

      IF v_type IS NULL OR v_type <> 3 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Место отбора должно быть местом хранения склада';
      END IF;
      IF v_loc_from IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Место отбора указать нельзя: в документе не указан склад отправителя';
      END IF;
      IF NOT (global_db.Location__WarehouseId(v_ids) <=> v_loc_from) THEN
        SET v_msg = CONCAT('Место «', v_name, '» не относится к складу отправителя');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
      END IF;
    END IF;

    IF p_place_to_id IS NOT NULL THEN
      SET v_type = NULL;
      SELECT l.location_type, l.location_ids, l.location_name INTO v_type, v_ids, v_name
        FROM global_db.locations l
       WHERE l.location_id = p_place_to_id;

      IF v_type IS NULL OR v_type <> 3 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Место приёмки должно быть местом хранения склада';
      END IF;
      IF v_loc_to IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Место приёмки указать нельзя: в документе не указан склад получателя';
      END IF;
      IF NOT (global_db.Location__WarehouseId(v_ids) <=> v_loc_to) THEN
        SET v_msg = CONCAT('Место «', v_name, '» не относится к складу получателя');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
      END IF;
    END IF;
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhDoc__CreateTransferIn;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.WhDoc__CreateTransferIn(
  IN  p_out_id  INT,
  IN  p_date    DATETIME,
  IN  p_user_id INT,
  IN  p_user_by VARCHAR(50),
  OUT p_id      INT)
begin
-- ---------------------------------------------------------------------
-- Служебная: «Прием с другого склада» по подтверждённой «Отгрузке на
-- другой склад» p_out_id.
--   * Копия шапки и строк (с местами хранения), Basis_Id = отгрузка, сразу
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
         (WhDocument_Id, WhDocument_DateOperation, Reserve_Date_From, Reserve_Date_To,
          ViaContragent_Id, IsOwnTransfer, Request_Id, WhDocument_Comment)
  SELECT p_id, d.WhDocument_DateOperation, NULL, NULL,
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
         l.WhDocLine_SumVat, l.WhDocLine_Sum, l.WhDocLine_Comment, l.PlaceFrom_Id, l.PlaceTo_Id,
         NOW(), p_user_by, NULLIF(p_user_id, 0)
    FROM hubtrade.wh_document_lines l
   WHERE l.WhDocument_Id = p_out_id
   ORDER BY l.WhDocLine_Order, l.WhDocLine_Id;

  CALL hubtrade.WhDoc__RecalcSums(p_id);
  CALL hubtrade.Doc__SyncViews(p_id, NULL, 'CONFIRMED', p_date, p_user_id, p_user_by);
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhDoc__OnStatus;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.WhDoc__OnStatus(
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
--   * Только при смене статуса пользователем (не при откате: связанные
--     документы откатывает Doc_RevertStatus):
--     - «Отгрузка на другой склад» в CONFIRMED (из DRAFT) — создаётся
--       «Прием с другого склада» (WhDoc__CreateTransferIn);
--     - «Отгрузка на другой склад» из категории CONFIRMED в DRAFT /
--       CANCELLED — ожидающая приемка → CANCELLED (системой);
--     - «Прием с другого склада» в EXECUTED / REJECTED — отгрузка-основание
--       → тот же базовый статус (системой, с той же датой и причиной).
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

  SELECT t.DocumentType_Code INTO v_type_code FROM hubtrade.documenttypes t WHERE t.DocumentType_Id = p_type_id;
  SELECT s.DocumentStatus_Code INTO v_from_code FROM hubtrade.documentstatuses s WHERE s.DocumentStatus_Id = p_from_status;
  SELECT s.DocumentStatus_Code INTO v_to_code   FROM hubtrade.documentstatuses s WHERE s.DocumentStatus_Id = p_to_status;

  CALL hubtrade.Doc__SyncViews(p_doc_id, v_from_code, v_to_code, p_date, p_user_id, p_user_by);

  IF IFNULL(p_is_revert, 0) = 0 THEN
    IF v_type_code = 'Order_TransferOut' THEN
      IF v_to_code = 'CONFIRMED' AND v_from_code = 'DRAFT' THEN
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
      END IF;
    END IF;
  END IF;
END$$
DELIMITER ;

-- ---------------------------------------------------------------------
-- 4. Складские документы
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS hubtrade.WhDoc_Create;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.WhDoc_Create(
  IN  p_type_id            INT,
  IN  p_number             VARCHAR(50),
  IN  p_date               DATE,
  IN  p_date_operation     DATETIME,
  IN  p_reserve_date_from  DATE,
  IN  p_reserve_date_to    DATE,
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
--   * Даты брони: начало не позже окончания.
--   * 0 в ссылках считается NULL. Своей транзакции нет.
-- Результат: p_id — Id нового документа.
-- Используется: WhDocumentRepository.CreateAsync
-- ---------------------------------------------------------------------
  DECLARE v_request_id  INT DEFAULT NULLIF(p_request_id, 0);
  DECLARE v_contract_id INT DEFAULT NULLIF(p_contract_id, 0);

  IF p_reserve_date_from > p_reserve_date_to THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Дата начала брони позже даты окончания';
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
                              p_contragent_from_id, p_contragent_to_id, p_location_from_id, p_location_to_id,
                              p_currency_id, NULL, NULL, 0, p_user_id, p_user_by, p_id);

  INSERT INTO hubtrade.wh_documents
         (WhDocument_Id, WhDocument_DateOperation, Reserve_Date_From, Reserve_Date_To,
          ViaContragent_Id, IsOwnTransfer, Request_Id, WhDocument_Comment)
  VALUES (p_id, p_date_operation, p_reserve_date_from, p_reserve_date_to,
          NULLIF(p_via_contragent_id, 0), IFNULL(p_is_own_transfer, 0), v_request_id, NULLIF(p_comment, ''));
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhDoc_Update;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.WhDoc_Update(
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

  UPDATE hubtrade.wh_documents d
     SET d.WhDocument_DateOperation = IF(FIND_IN_SET('date_operation', v_mask),    p_date_operation,               d.WhDocument_DateOperation),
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
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhDoc_Delete;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.WhDoc_Delete(
  IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление складских документов по списку Id.
--   p_ids — Id через запятую: '12,15,20'.
--   * ВРЕМЕННО (как в скрипте 38): документы удаляются в любом статусе.
--   * Удаляются только документы вида WH (контракт этим списком не удалить).
--   * Вместе с документом удаляются документы, которые система создала по
--     нему (у типа нет ручного перехода из DRAFT; Basis_Id) — приём с
--     другого склада.
--   * Документ, на который ссылается другой документ (заявка, основание,
--     контракт), не удаляется: его пропускает DELETE IGNORE (внешний ключ).
--     Ссылающийся документ удаляется раньше (по убыванию Id).
--   * Строки, ордера и история удаляются каскадом.
--   * Id, которых нет в базе, считаются удалёнными.
-- Результат: WhDocument_Id неудалённых документов.
-- Используется: WhDocumentRepository.DeleteIdsAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id документов';
  END IF;

  IF v_ids <> '' THEN
    DROP TEMPORARY TABLE IF EXISTS tmp_whdoc_del;
    CREATE TEMPORARY TABLE tmp_whdoc_del (Doc_Id INT NOT NULL PRIMARY KEY);

    INSERT IGNORE INTO tmp_whdoc_del (Doc_Id)
    SELECT r.Doc_Id
      FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
      JOIN hubtrade.doc_registry r ON r.Doc_Id = j.id
      JOIN hubtrade.wh_documents d ON d.WhDocument_Id = r.Doc_Id;

    -- документы, созданные системой по удаляемым документам
    INSERT IGNORE INTO tmp_whdoc_del (Doc_Id)
    SELECT c.Doc_Id
      FROM hubtrade.doc_registry c
      JOIN hubtrade.wh_documents d ON d.WhDocument_Id = c.Doc_Id
     WHERE c.Basis_Id IN (SELECT j.id FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j)
       AND NOT EXISTS (SELECT 1 FROM hubtrade.documentstatus_transitions x
                         JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = x.FromStatus_Id
                        WHERE x.View_Type_Id = c.DocumentType_Id
                          AND s.DocumentStatus_Code = 'DRAFT' AND x.Is_System = 0);

    -- заявка, на которую ссылается документ не из списка (wh_documents.Request_Id),
    -- не удаляется
    DROP TEMPORARY TABLE IF EXISTS tmp_whdoc_del2;
    CREATE TEMPORARY TABLE tmp_whdoc_del2 (Doc_Id INT NOT NULL PRIMARY KEY);
    INSERT INTO tmp_whdoc_del2 (Doc_Id) SELECT Doc_Id FROM tmp_whdoc_del;
    DELETE t FROM tmp_whdoc_del t
      JOIN hubtrade.wh_documents q ON q.Request_Id = t.Doc_Id
      LEFT JOIN tmp_whdoc_del2 k ON k.Doc_Id = q.WhDocument_Id
     WHERE k.Doc_Id IS NULL;

    DELETE IGNORE FROM hubtrade.doc_registry
     WHERE Doc_Id IN (SELECT t.Doc_Id FROM tmp_whdoc_del t)
     ORDER BY Doc_Id DESC;

    DROP TEMPORARY TABLE IF EXISTS tmp_whdoc_del;
    DROP TEMPORARY TABLE IF EXISTS tmp_whdoc_del2;
  END IF;

  SELECT r.Doc_Id AS WhDocument_Id
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN hubtrade.doc_registry r ON r.Doc_Id = j.id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhDocLine_Create;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.WhDocLine_Create(
  IN  p_document_id INT,
  IN  p_order       INT,
  IN  p_good_id     INT,
  IN  p_name        VARCHAR(255),
  IN  p_unit_id     INT,
  IN  p_qty         DECIMAL(20,2),
  IN  p_price       DECIMAL(20,2),
  IN  p_amount      DECIMAL(20,2),
  IN  p_vat_prc     DECIMAL(5,2),
  IN  p_sum_vat     DECIMAL(20,2),
  IN  p_sum         DECIMAL(20,2),
  IN  p_comment     TEXT,
  IN  p_place_from_id INT,      -- место отбора (место хранения склада-отправителя); NULL/0 — без места
  IN  p_place_to_id   INT,      -- место приёмки (место хранения склада-получателя); NULL/0 — без места
  IN  p_user_id     INT,
  IN  p_user_by     VARCHAR(50),
  OUT p_id          INT)
begin
-- ---------------------------------------------------------------------
-- Добавление одной строки складского документа.
--   * Только в документ в категории DRAFT.
--   * p_order — номер строки, уникален в документе. 0/NULL — следующий.
--   * Единица измерения — ТОЛЬКО из товара (rfr_goods_tree.UnitId);
--     p_unit_id оставлен для совместимости и не используется.
--   * Суммы строки приходят из клиента; итоги документа в реестре
--     пересчитываются (WhDoc__RecalcSums).
--   * Места хранения — WhDoc__CheckLinePlaces.
--   * Своей транзакции нет.
-- Результат: p_id — Id новой строки.
-- Используется: WhDocumentRepository.CreateAsync, AddLinesAsync
-- ---------------------------------------------------------------------
  DECLARE v_code  VARCHAR(30);
  DECLARE v_order INT DEFAULT NULLIF(p_order, 0);
  DECLARE v_good  INT DEFAULT 0;
  DECLARE v_unit  INT DEFAULT NULL;

  SELECT s.DocumentStatus_Code INTO v_code
    FROM hubtrade.wh_documents d
    JOIN hubtrade.doc_registry r ON r.Doc_Id = d.WhDocument_Id
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE d.WhDocument_Id = p_document_id
     FOR UPDATE;

  IF v_code IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;
  IF v_code <> 'DRAFT' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Изменять строки можно только у документа в статусе «Черновик»';
  END IF;
  IF NULLIF(p_good_id, 0) IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'В строке документа не указан товар';
  END IF;

  SELECT 1, NULLIF(g.UnitId, 0) INTO v_good, v_unit
    FROM global_db.rfr_goods_tree g
   WHERE g.MGoodGroupId = p_good_id;

  IF v_good = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Товар строки не найден в справочнике товаров';
  END IF;
  IF v_unit IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'У товара не указана единица измерения';
  END IF;

  CALL hubtrade.WhDoc__CheckLinePlaces(p_document_id, NULLIF(p_place_from_id, 0), NULLIF(p_place_to_id, 0));

  IF v_order IS NULL THEN
    SELECT IFNULL(MAX(l.WhDocLine_Order), 0) + 1 INTO v_order
      FROM hubtrade.wh_document_lines l
     WHERE l.WhDocument_Id = p_document_id;
  ELSEIF EXISTS (SELECT 1 FROM hubtrade.wh_document_lines l
                  WHERE l.WhDocument_Id = p_document_id AND l.WhDocLine_Order = v_order) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Строка с таким номером уже есть в документе';
  END IF;

  INSERT INTO hubtrade.wh_document_lines
         (WhDocument_Id, WhDocLine_Order, MGoodGroupId, WhDocLine_Name, UnitId,
          WhDocLine_Qty, WhDocLine_Price, WhDocLine_Amount, WhDocLine_VatPrc,
          WhDocLine_SumVat, WhDocLine_Sum, WhDocLine_Comment, PlaceFrom_Id, PlaceTo_Id,
          create_at, create_by, create_userid)
  VALUES (p_document_id, v_order, p_good_id, NULLIF(p_name, ''), v_unit,
          IFNULL(p_qty, 0), p_price, p_amount, p_vat_prc,
          p_sum_vat, p_sum, NULLIF(p_comment, ''), NULLIF(p_place_from_id, 0), NULLIF(p_place_to_id, 0),
          NOW(), p_user_by, NULLIF(p_user_id, 0));

  SET p_id = LAST_INSERT_ID();
  CALL hubtrade.WhDoc__RecalcSums(p_document_id);
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhDocLine_Update;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.WhDocLine_Update(
  IN p_id      INT,
  IN p_mask    TEXT,
  IN p_order   INT,
  IN p_name    VARCHAR(255),
  IN p_qty     DECIMAL(20,2),
  IN p_price   DECIMAL(20,2),
  IN p_amount  DECIMAL(20,2),
  IN p_vat_prc DECIMAL(5,2),
  IN p_sum_vat DECIMAL(20,2),
  IN p_sum     DECIMAL(20,2),
  IN p_comment TEXT,
  IN p_place_from_id INT,      -- место отбора; NULL/0 — без места
  IN p_place_to_id   INT,      -- место приёмки; NULL/0 — без места
  IN p_user_id INT,
  IN p_user_by VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Изменение одной строки складского документа.
--   p_mask — изменяемые поля через запятую, имена как в proto WhDocumentLine:
--     order, name, quantity, price, amount, vat_prc, sum_vat, sum, comment,
--     place_from, place_to.
--   * Товар и единица измерения не меняются.
--   * Только у документа в категории DRAFT. Места хранения (place_from,
--     place_to — одни) — и в CONFIRMED / INPROCESS (указывает кладовщик).
--   * order — номер строки, уникален в документе.
--   * Итоги документа в реестре пересчитываются (WhDoc__RecalcSums).
--   * Своей транзакции нет.
-- Используется: WhDocumentRepository.UpdateLineAsync
-- ---------------------------------------------------------------------
  DECLARE v_mask  TEXT DEFAULT REPLACE(IFNULL(p_mask, ''), ' ', '');
  DECLARE v_doc   INT;
  DECLARE v_code  VARCHAR(30);
  DECLARE v_place_only TINYINT DEFAULT 0;

  SELECT l.WhDocument_Id, s.DocumentStatus_Code INTO v_doc, v_code
    FROM hubtrade.wh_document_lines l
    JOIN hubtrade.doc_registry r ON r.Doc_Id = l.WhDocument_Id
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE l.WhDocLine_Id = p_id
     FOR UPDATE;

  IF v_doc IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Строка документа не найдена';
  END IF;
  SET v_place_only = v_mask <> ''
                     AND REPLACE(REPLACE(REPLACE(v_mask, 'place_from', ''), 'place_to', ''), ',', '') = '';
  IF NOT (v_code = 'DRAFT' OR (v_place_only AND v_code IN ('CONFIRMED', 'INPROCESS'))) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Изменять строки можно только у черновика (места хранения — до исполнения)';
  END IF;
  CALL hubtrade.WhDoc__CheckLinePlaces(v_doc,
       IF(FIND_IN_SET('place_from', v_mask), NULLIF(p_place_from_id, 0), NULL),
       IF(FIND_IN_SET('place_to', v_mask),   NULLIF(p_place_to_id, 0),   NULL));
  IF FIND_IN_SET('order', v_mask) THEN
    IF NULLIF(p_order, 0) IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указан номер строки';
    END IF;
    IF EXISTS (SELECT 1 FROM hubtrade.wh_document_lines l
                WHERE l.WhDocument_Id = v_doc AND l.WhDocLine_Order = p_order AND l.WhDocLine_Id <> p_id) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Строка с таким номером уже есть в документе';
    END IF;
  END IF;

  UPDATE hubtrade.wh_document_lines l
     SET l.WhDocLine_Order   = IF(FIND_IN_SET('order', v_mask),    p_order,                 l.WhDocLine_Order),
         l.WhDocLine_Name    = IF(FIND_IN_SET('name', v_mask),     NULLIF(TRIM(p_name), ''), l.WhDocLine_Name),
         l.WhDocLine_Qty     = IF(FIND_IN_SET('quantity', v_mask), IFNULL(p_qty, 0),        l.WhDocLine_Qty),
         l.WhDocLine_Price   = IF(FIND_IN_SET('price', v_mask),    p_price,                 l.WhDocLine_Price),
         l.WhDocLine_Amount  = IF(FIND_IN_SET('amount', v_mask),   p_amount,                l.WhDocLine_Amount),
         l.WhDocLine_VatPrc  = IF(FIND_IN_SET('vat_prc', v_mask),  p_vat_prc,               l.WhDocLine_VatPrc),
         l.WhDocLine_SumVat  = IF(FIND_IN_SET('sum_vat', v_mask),  p_sum_vat,               l.WhDocLine_SumVat),
         l.WhDocLine_Sum     = IF(FIND_IN_SET('sum', v_mask),      p_sum,                   l.WhDocLine_Sum),
         l.WhDocLine_Comment = IF(FIND_IN_SET('comment', v_mask),  NULLIF(p_comment, ''),   l.WhDocLine_Comment),
         l.PlaceFrom_Id      = IF(FIND_IN_SET('place_from', v_mask), NULLIF(p_place_from_id, 0), l.PlaceFrom_Id),
         l.PlaceTo_Id        = IF(FIND_IN_SET('place_to', v_mask),   NULLIF(p_place_to_id, 0),   l.PlaceTo_Id),
         l.update_at     = NOW(),
         l.update_by     = p_user_by,
         l.update_userid = NULLIF(p_user_id, 0)
   WHERE l.WhDocLine_Id = p_id;

  IF NOT v_place_only THEN
    CALL hubtrade.WhDoc__RecalcSums(v_doc);
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.WhDocLine_Delete;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.WhDocLine_Delete(
  IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление строк складских документов по списку Id.
--   p_ids — Id через запятую: '101,102'.
--   * Удаляются только строки документов в категории DRAFT.
--   * Итоги затронутых документов в реестре пересчитываются.
--   * Своей транзакции нет. Id, которых нет в базе, считаются удалёнными.
-- Результат: WhDocLine_Id неудалённых строк.
-- Используется: WhDocumentRepository.DeleteLinesAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id строк документа';
  END IF;

  IF v_ids <> '' THEN
    DROP TEMPORARY TABLE IF EXISTS tmp_whline_docs;
    CREATE TEMPORARY TABLE tmp_whline_docs (Doc_Id INT NOT NULL PRIMARY KEY);
    INSERT IGNORE INTO tmp_whline_docs (Doc_Id)
    SELECT l.WhDocument_Id
      FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
      JOIN hubtrade.wh_document_lines l ON l.WhDocLine_Id = j.id
      JOIN hubtrade.doc_registry r ON r.Doc_Id = l.WhDocument_Id
      JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
     WHERE s.DocumentStatus_Code = 'DRAFT';

    DELETE IGNORE FROM hubtrade.wh_document_lines
     WHERE WhDocLine_Id IN (
             SELECT j.id FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j)
       AND WhDocument_Id IN (SELECT t.Doc_Id FROM tmp_whline_docs t);

    UPDATE hubtrade.doc_registry r
      JOIN tmp_whline_docs t ON t.Doc_Id = r.Doc_Id
       SET r.Sum_NoVat = (SELECT IFNULL(SUM(l.WhDocLine_Amount), 0) FROM hubtrade.wh_document_lines l WHERE l.WhDocument_Id = r.Doc_Id),
           r.Sum_Vat   = (SELECT IFNULL(SUM(l.WhDocLine_SumVat), 0) FROM hubtrade.wh_document_lines l WHERE l.WhDocument_Id = r.Doc_Id),
           r.Sum_Total = (SELECT IFNULL(SUM(l.WhDocLine_Sum), 0)    FROM hubtrade.wh_document_lines l WHERE l.WhDocument_Id = r.Doc_Id);

    DROP TEMPORARY TABLE IF EXISTS tmp_whline_docs;
  END IF;

  SELECT l.WhDocLine_Id
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN hubtrade.wh_document_lines l ON l.WhDocLine_Id = j.id;
END$$
DELIMITER ;

-- старые процедуры статусов складских документов (заменены Doc_*)
DROP PROCEDURE IF EXISTS hubtrade.WhDoc_SetStatus;
DROP PROCEDURE IF EXISTS hubtrade.WhDoc_RevertStatus;
DROP PROCEDURE IF EXISTS hubtrade.WhDoc_GetStatus;
DROP PROCEDURE IF EXISTS hubtrade.WhDoc__ApplyStatus;

-- ---------------------------------------------------------------------
-- 5. Статусы типов документов (форма статусов)
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS hubtrade.DocStatus_GetByType;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.DocStatus_GetByType(IN p_type_id INT)
begin
-- ---------------------------------------------------------------------
-- Статусы типа документа в порядке сортировки.
--   * Для представления (Base_Type_Id) — статусы основного типа с
--     названиями в представлении (doc_view_status_names, иначе — основного
--     типа; краткое — своё, если задано); Has_View_Name = 1 — у
--     представления своё название.
--   * DocumentStatus_Code — категория (один из 6 базовых кодов),
--     Is_Base = 1 — базовый статус категории (не удаляется).
--   * Type_Name / Type_Short — название статуса у основного типа.
-- Используется: DocumentStatusRepository.GetByTypeAsync
-- ---------------------------------------------------------------------
  DECLARE v_main INT;

  SELECT IFNULL(t.Base_Type_Id, t.DocumentType_Id) INTO v_main
    FROM hubtrade.documenttypes t WHERE t.DocumentType_Id = p_type_id;

  SELECT s.DocumentStatus_Id, s.DocumentType_id, s.DocumentStatus_Code,
         IFNULL(n.Status_Name, s.DocumentStatus_Name) AS DocumentStatus_Name,
         IFNULL(n.Status_Short, s.DocumentStatus_Short) AS DocumentStatus_Short,
         s.DocumentStatus_Order, s.Is_Base, s.Is_Base AS IsBase,
         s.DocumentStatus_Name AS Type_Name, s.DocumentStatus_Short AS Type_Short,
         (n.View_Type_Id IS NOT NULL) AS Has_View_Name
    FROM hubtrade.documentstatuses s
    LEFT JOIN hubtrade.doc_view_status_names n
           ON n.View_Type_Id = p_type_id AND n.DocumentStatus_Id = s.DocumentStatus_Id
   WHERE s.DocumentType_id = v_main
   ORDER BY s.DocumentStatus_Order;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.DocStatus_Create;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.DocStatus_Create(
  IN  p_type_id INT,
  IN  p_code    VARCHAR(30),     -- категория: код базового статуса (обязательна)
  IN  p_name    VARCHAR(100),
  IN  p_short   VARCHAR(20),
  IN  p_order   INT,             -- 0/NULL — после последнего (+10)
  OUT p_id      INT)
begin
-- =====================================================================
-- Добавление дополнительного (не базового) статуса типу документа.
--   * Категория обязательна: код из documentstatus_base. Процедуры
--     документов обрабатывают статус по категории.
--   * Базовые статусы (6 на тип) создаются вместе с типом; здесь
--     создаётся только дополнительный (Is_Base = 0).
--   * Представлению статус не добавляется: у него статусы основного типа.
--   * Статус добавляется только этому типу (в подчинённые не копируется).
--     Переходы для него задаются отдельно.
--   * Порядок уникален в пределах типа.
-- Результат: OUT p_id и одна строка — статус (как DocStatus_GetByType).
-- Используется: DocumentStatusRepository.CreateAsync
-- =====================================================================
  DECLARE v_dummy INT;
  DECLARE v_base  INT;
  DECLARE v_code  VARCHAR(30) DEFAULT NULLIF(TRIM(p_code), '');
  DECLARE v_order INT DEFAULT NULLIF(p_order, 0);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  IF COALESCE(TRIM(p_name), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите наименование статуса';
  END IF;
  IF v_code IS NULL OR NOT EXISTS (SELECT 1 FROM hubtrade.documentstatus_base WHERE DocumentStatus_Code = v_code) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите категорию статуса (один из базовых статусов)';
  END IF;

  START TRANSACTION;
  SELECT DocumentType_Id, Base_Type_Id INTO v_dummy, v_base
    FROM hubtrade.documenttypes WHERE DocumentType_Id = p_type_id FOR UPDATE;
  IF v_dummy IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип документа не найден';
  END IF;
  IF v_base IS NOT NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'У представления нет своих статусов: статус добавляется основному типу';
  END IF;

  IF v_order IS NULL THEN
    SET v_order = (SELECT COALESCE(MAX(DocumentStatus_Order), 0) + 10
                     FROM hubtrade.documentstatuses WHERE DocumentType_id = p_type_id);
  ELSEIF EXISTS (SELECT 1 FROM hubtrade.documentstatuses
                  WHERE DocumentType_id = p_type_id AND DocumentStatus_Order = v_order) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'У типа уже есть статус с таким порядком';
  END IF;

  INSERT INTO hubtrade.documentstatuses
    (DocumentType_id, DocumentStatus_Code, Is_Base, DocumentStatus_Name, DocumentStatus_Short, DocumentStatus_Order)
  VALUES
    (p_type_id, v_code, 0, TRIM(p_name), NULLIF(TRIM(p_short), ''), v_order);
  SET p_id = LAST_INSERT_ID();
  COMMIT;

  SELECT s.DocumentStatus_Id, s.DocumentType_id, s.DocumentStatus_Code, s.DocumentStatus_Name,
         s.DocumentStatus_Short, s.DocumentStatus_Order, s.Is_Base, s.Is_Base AS IsBase,
         s.DocumentStatus_Name AS Type_Name, s.DocumentStatus_Short AS Type_Short, 0 AS Has_View_Name
    FROM hubtrade.documentstatuses s
   WHERE s.DocumentStatus_Id = p_id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.DocStatus_Update;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.DocStatus_Update(
  IN p_id      INT,
  IN p_view_id INT,            -- 0/NULL или тип статуса — название у типа; представление — название в представлении
  IN p_name    VARCHAR(100),
  IN p_short   VARCHAR(20))
begin
-- ---------------------------------------------------------------------
-- Изменение названия статуса.
--   * У типа статуса: наименование и краткое наименование (обязательно
--     наименование). Категория, тип, базовость и порядок не меняются.
--   * В представлении (p_view_id — представление типа статуса): своё
--     название в doc_view_status_names; пустое наименование — своё
--     название удаляется (показывается название основного типа).
-- Результат: одна строка — статус в типе / представлении p_view_id
-- (как DocStatus_GetByType).
-- Используется: DocumentStatusRepository.UpdateAsync
-- ---------------------------------------------------------------------
  DECLARE v_type INT;
  DECLARE v_view INT;
  DECLARE v_base INT;

  SELECT DocumentType_id INTO v_type FROM hubtrade.documentstatuses WHERE DocumentStatus_Id = p_id;
  IF v_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус документа не найден';
  END IF;
  SET v_view = IFNULL(NULLIF(p_view_id, 0), v_type);

  IF v_view = v_type THEN
    IF COALESCE(TRIM(p_name), '') = '' THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите наименование статуса';
    END IF;
    UPDATE hubtrade.documentstatuses
       SET DocumentStatus_Name  = TRIM(p_name),
           DocumentStatus_Short = NULLIF(TRIM(p_short), '')
     WHERE DocumentStatus_Id = p_id;
  ELSE
    SELECT Base_Type_Id INTO v_base FROM hubtrade.documenttypes WHERE DocumentType_Id = v_view;
    IF NOT (v_base <=> v_type) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Представление не относится к типу статуса';
    END IF;
    IF COALESCE(TRIM(p_name), '') = '' THEN
      DELETE FROM hubtrade.doc_view_status_names WHERE View_Type_Id = v_view AND DocumentStatus_Id = p_id;
    ELSE
      INSERT INTO hubtrade.doc_view_status_names (View_Type_Id, DocumentStatus_Id, Status_Name, Status_Short)
      VALUES (v_view, p_id, TRIM(p_name), NULLIF(TRIM(p_short), ''))
      ON DUPLICATE KEY UPDATE Status_Name = VALUES(Status_Name), Status_Short = VALUES(Status_Short);
    END IF;
  END IF;

  SELECT s.DocumentStatus_Id, s.DocumentType_id, s.DocumentStatus_Code,
         IFNULL(n.Status_Name, s.DocumentStatus_Name) AS DocumentStatus_Name,
         IFNULL(n.Status_Short, s.DocumentStatus_Short) AS DocumentStatus_Short,
         s.DocumentStatus_Order, s.Is_Base, s.Is_Base AS IsBase,
         s.DocumentStatus_Name AS Type_Name, s.DocumentStatus_Short AS Type_Short,
         (n.View_Type_Id IS NOT NULL) AS Has_View_Name
    FROM hubtrade.documentstatuses s
    LEFT JOIN hubtrade.doc_view_status_names n
           ON n.View_Type_Id = v_view AND n.DocumentStatus_Id = s.DocumentStatus_Id
   WHERE s.DocumentStatus_Id = p_id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.DocStatus_Delete;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.DocStatus_Delete(
  IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление дополнительных статусов по списку Id.
--   p_ids — Id через запятую: '67,68'.
--   * Базовый статус (Is_Base = 1) не удаляется.
--   * Переходы и названия в представлениях удаляются вместе со статусом
--     (CASCADE).
--   * Статус, который стоит у документов или есть в их истории, не
--     удаляется (его пропускает DELETE IGNORE, внешние ключи).
--   * Id, которых нет в базе, считаются удалёнными.
-- Результат: DocumentStatus_Id неудалённых статусов.
-- Используется: DocumentStatusRepository.DeleteIdsAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id статусов';
  END IF;

  IF v_ids <> '' THEN
    DELETE IGNORE FROM hubtrade.documentstatuses
     WHERE Is_Base = 0
       AND DocumentStatus_Id IN (
             SELECT j.id FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j);
  END IF;

  SELECT s.DocumentStatus_Id
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = j.id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.DocStatus_GetTransitions;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.DocStatus_GetTransitions(IN p_view_id INT)
begin
-- ---------------------------------------------------------------------
-- Переходы, разрешённые из формы типа или представления p_view_id.
-- Статусы — основного типа. Is_System = 1 — переход выполняет только
-- система (пользователю не показывается).
-- Используется: DocumentStatusRepository.GetTransitionsAsync
-- ---------------------------------------------------------------------
  SELECT tr.Transition_Id, tr.View_Type_Id, tr.FromStatus_Id, tr.ToStatus_Id, tr.Is_System
    FROM hubtrade.documentstatus_transitions tr
   WHERE tr.View_Type_Id = p_view_id
   ORDER BY tr.FromStatus_Id, tr.ToStatus_Id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.DocStatus_SetTransitions;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.DocStatus_SetTransitions(
  IN p_view_id    INT,
  IN p_from_id    INT,
  IN p_to_ids     LONGTEXT,     -- JSON-массив id статусов, например [12,14]
  IN p_system_ids LONGTEXT)     -- JSON-массив: какие из p_to_ids — системные переходы; NULL — нет
begin
-- =====================================================================
-- Заменяет все переходы из статуса p_from_id в форме типа или
-- представления p_view_id одной транзакцией.
--   * Статусы — основного типа (для представления — типа Base_Type_Id).
--   * Пустой массив (или NULL) — из статуса в этой форме переходов нет.
--   * Переход возможен только в другой статус того же типа.
--   * p_system_ids — подмножество p_to_ids с Is_System = 1.
-- (MySql.Data не распознаёт JSON в параметрах процедур — текст.)
-- Результат: переходы из p_from_id в этой форме.
-- Используется: DocumentStatusRepository.SetTransitionsAsync
-- =====================================================================
  DECLARE v_main    INT;
  DECLARE v_type_id INT;
  DECLARE v_ids     LONGTEXT;
  DECLARE v_sys     LONGTEXT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  SET v_ids = COALESCE(NULLIF(TRIM(p_to_ids), ''), '[]');
  SET v_sys = COALESCE(NULLIF(TRIM(p_system_ids), ''), '[]');
  IF JSON_VALID(v_ids) = 0 OR JSON_VALID(v_sys) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Список статусов перехода задан неверно';
  END IF;
  IF JSON_TYPE(v_ids) <> 'ARRAY' OR JSON_TYPE(v_sys) <> 'ARRAY' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Список статусов перехода задан неверно';
  END IF;

  START TRANSACTION;
  SELECT IFNULL(Base_Type_Id, DocumentType_Id) INTO v_main
    FROM hubtrade.documenttypes WHERE DocumentType_Id = p_view_id;
  IF v_main IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип документа не найден';
  END IF;
  SELECT DocumentType_id INTO v_type_id
    FROM hubtrade.documentstatuses WHERE DocumentStatus_Id = p_from_id FOR UPDATE;
  IF NOT (v_type_id <=> v_main) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус не относится к типу документа';
  END IF;

  IF EXISTS (SELECT 1
               FROM JSON_TABLE(v_ids, '$[*]' COLUMNS (id INT PATH '$')) j
               LEFT JOIN hubtrade.documentstatuses s
                      ON s.DocumentStatus_Id = j.id AND s.DocumentType_id = v_main
              WHERE s.DocumentStatus_Id IS NULL OR j.id = p_from_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Переход возможен только в другой статус того же типа документа';
  END IF;

  DELETE FROM hubtrade.documentstatus_transitions WHERE View_Type_Id = p_view_id AND FromStatus_Id = p_from_id;

  INSERT INTO hubtrade.documentstatus_transitions (View_Type_Id, FromStatus_Id, ToStatus_Id, Is_System)
  SELECT p_view_id, p_from_id, j.id,
         MAX(EXISTS (SELECT 1 FROM JSON_TABLE(v_sys, '$[*]' COLUMNS (id INT PATH '$')) k WHERE k.id = j.id))
    FROM JSON_TABLE(v_ids, '$[*]' COLUMNS (id INT PATH '$')) j
   GROUP BY j.id;
  COMMIT;

  SELECT Transition_Id, View_Type_Id, FromStatus_Id, ToStatus_Id, Is_System
    FROM hubtrade.documentstatus_transitions
   WHERE View_Type_Id = p_view_id AND FromStatus_Id = p_from_id
   ORDER BY ToStatus_Id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.DocStatus__CopyFromParent;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.DocStatus__CopyFromParent(
  IN p_type_id INT)
begin
-- ---------------------------------------------------------------------
-- Статусы нового типа (внутренняя, только из DocType_Create, в его
-- транзакции).
--   * Есть родитель — копия статусов родителя (категория, базовость,
--     названия, порядок) и переходов из формы родителя (сопоставление по
--     порядку статуса, он уникален в типе). Дальше копии независимы.
--   * Тип в корне — 6 базовых статусов из documentstatus_base, без
--     переходов.
-- ---------------------------------------------------------------------
  DECLARE v_parent INT;

  SELECT ParentId INTO v_parent FROM hubtrade.documenttypes WHERE DocumentType_Id = p_type_id;

  IF v_parent IS NULL THEN
    INSERT INTO hubtrade.documentstatuses
      (DocumentType_id, DocumentStatus_Code, Is_Base, DocumentStatus_Name, DocumentStatus_Short, DocumentStatus_Order)
    SELECT p_type_id, b.DocumentStatus_Code, 1, b.DocumentStatus_Name, b.DocumentStatus_Short, b.DocumentStatus_Order
      FROM hubtrade.documentstatus_base b;
  ELSE
    INSERT INTO hubtrade.documentstatuses
      (DocumentType_id, DocumentStatus_Code, Is_Base, DocumentStatus_Name, DocumentStatus_Short, DocumentStatus_Order)
    SELECT p_type_id, ps.DocumentStatus_Code, ps.Is_Base, ps.DocumentStatus_Name,
           ps.DocumentStatus_Short, ps.DocumentStatus_Order
      FROM hubtrade.documentstatuses ps
     WHERE ps.DocumentType_id = v_parent;

    INSERT INTO hubtrade.documentstatus_transitions (View_Type_Id, FromStatus_Id, ToStatus_Id, Is_System)
    SELECT p_type_id, nf.DocumentStatus_Id, nt.DocumentStatus_Id, tr.Is_System
      FROM hubtrade.documentstatus_transitions tr
      JOIN hubtrade.documentstatuses pf ON pf.DocumentStatus_Id = tr.FromStatus_Id
      JOIN hubtrade.documentstatuses pt ON pt.DocumentStatus_Id = tr.ToStatus_Id
      JOIN hubtrade.documentstatuses nf ON nf.DocumentType_id = p_type_id
                                       AND nf.DocumentStatus_Order = pf.DocumentStatus_Order
      JOIN hubtrade.documentstatuses nt ON nt.DocumentType_id = p_type_id
                                       AND nt.DocumentStatus_Order = pt.DocumentStatus_Order
     WHERE tr.View_Type_Id = v_parent;
  END IF;
END$$
DELIMITER ;

-- ---------------------------------------------------------------------
-- 6. Типы документов: вид документа (Doc_Kind)
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS hubtrade.DocType__SetKind;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.DocType__SetKind(
  IN p_id   INT,
  IN p_kind VARCHAR(20))
begin
-- ---------------------------------------------------------------------
-- Служебная: вид документа узлу p_id и всему поддереву.
--   * Если вид меняется и в поддереве есть документы — ошибка: вид
--     определяет таблицу документа и обработчик статусов.
--   * Неизвестный вид — ошибка.
-- Используется: DocType_Update, DocType_Move
-- ---------------------------------------------------------------------
  IF p_kind IS NOT NULL AND NOT EXISTS (SELECT 1 FROM hubtrade.document_kinds WHERE Kind_Code = p_kind) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неизвестный вид документа';
  END IF;

  IF EXISTS (SELECT 1 FROM hubtrade.documenttypes t
              WHERE FIND_IN_SET(p_id, t.ids) AND NOT (t.Doc_Kind <=> p_kind))
     AND EXISTS (SELECT 1 FROM hubtrade.doc_registry r
                   JOIN hubtrade.documenttypes t ON t.DocumentType_Id = r.DocumentType_Id
                  WHERE FIND_IN_SET(p_id, t.ids)) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Вид документа нельзя изменить: в типе или подчинённых типах есть документы';
  END IF;

  UPDATE hubtrade.documenttypes t
     SET t.Doc_Kind = p_kind
   WHERE FIND_IN_SET(p_id, t.ids) AND NOT (t.Doc_Kind <=> p_kind);
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.DocType_Create;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.DocType_Create(
  IN  p_parent_id               INT,
  IN  p_name                    VARCHAR(500),
  IN  p_code                    VARCHAR(100),
  IN  p_form                    VARCHAR(255),
  IN  p_kind_id                 INT,
  IN  p_contract_currency_type  TINYINT,
  IN  p_country_currency_id     INT,
  IN  p_data                    LONGTEXT,     -- JSON-текст; не тип JSON: MySql.Data не распознаёт JSON в параметрах процедур
  IN  p_view_master             VARCHAR(256),
  IN  p_view_detail             VARCHAR(256),
  IN  p_is_default              TINYINT,
  IN  p_is_contract             TINYINT,
  IN  p_approved_user_id        INT,
  IN  p_approved_by             VARCHAR(5),
  IN  p_approved_date           DATETIME,
  IN  p_doc_kind                VARCHAR(20),  -- вид документа; учитывается только у типа в корне
  OUT p_id                      INT)
begin
-- =====================================================================
-- Создание типа документа со всеми атрибутами, одной транзакцией.
-- Тип можно создать под любым узлом (или в корне), код задаёт пользователь.
-- Код обязателен и уникален (ключ uq_documenttypes_code).
-- Вид документа (Doc_Kind): у типа в корне — p_doc_kind (пустой — NULL),
-- у подчинённого — вид родителя (p_doc_kind не учитывается).
-- Ссылочные параметры со значением 0 и пустые строки записываются как NULL.
-- Статусы: копия статусов и переходов родителя, у корня — 6 базовых
-- (DocStatus__CopyFromParent).
-- Результат: OUT p_id и одна строка — созданный тип (t.*, ParentName).
-- Зависит от: DocType__RebuildSubtree, DocStatus__CopyFromParent
-- Используется: DocumentTypeRepository.CreateDocumentTypeAsync
-- =====================================================================
  DECLARE v_dummy INT;
  DECLARE v_kind  VARCHAR(20) DEFAULT NULLIF(TRIM(p_doc_kind), '');
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  IF COALESCE(TRIM(p_name), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите наименование типа документа';
  END IF;
  IF COALESCE(TRIM(p_code), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите код типа документа';
  END IF;
  IF EXISTS (SELECT 1 FROM hubtrade.documenttypes WHERE DocumentType_Code = TRIM(p_code)) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип документа с таким кодом уже есть';
  END IF;

  START TRANSACTION;
  IF NULLIF(p_parent_id, 0) IS NOT NULL THEN
    -- блокируем родителя: его путь не изменится, пока создаём потомка
    SELECT DocumentType_Id, Doc_Kind INTO v_dummy, v_kind
      FROM hubtrade.documenttypes WHERE DocumentType_Id = p_parent_id FOR UPDATE;
    IF v_dummy IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Родительский тип не найден';
    END IF;
  ELSEIF v_kind IS NOT NULL AND NOT EXISTS (SELECT 1 FROM hubtrade.document_kinds WHERE Kind_Code = v_kind) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неизвестный вид документа';
  END IF;

  INSERT INTO hubtrade.documenttypes
    (ParentId, DocumentType_Name, DocumentType_Code,
     DocumentType_Form, KindId, ContractCurrencyType_Id, rfr_countryCurr_Id,
     DocumentType_Data, ViewMaster, ViewDetail,
     DocumentType_IsDefault, IsContract,
     Approved_UserId, Approved_By, Approved_Date, Doc_Kind)
  VALUES
    (NULLIF(p_parent_id, 0), TRIM(p_name), TRIM(p_code),
     NULLIF(TRIM(p_form), ''), NULLIF(p_kind_id, 0),
     NULLIF(p_contract_currency_type, 0), NULLIF(p_country_currency_id, 0),
     p_data, NULLIF(TRIM(p_view_master), ''), NULLIF(TRIM(p_view_detail), ''),
     COALESCE(p_is_default, 0), COALESCE(p_is_contract, 0),
     NULLIF(p_approved_user_id, 0), NULLIF(TRIM(p_approved_by), ''), p_approved_date, v_kind);
  SET p_id = LAST_INSERT_ID();

  CALL hubtrade.DocType__RebuildSubtree(p_id);
  CALL hubtrade.DocStatus__CopyFromParent(p_id);
  COMMIT;

  SELECT t.*, p.DocumentType_Name AS ParentName
    FROM hubtrade.documenttypes t
    LEFT JOIN hubtrade.documenttypes p ON p.DocumentType_Id = t.ParentId
   WHERE t.DocumentType_Id = p_id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.DocType_Update;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.DocType_Update(
  IN p_id                      INT,
  IN p_name                    VARCHAR(500),
  IN p_code                    VARCHAR(100),
  IN p_form                    VARCHAR(255),
  IN p_kind_id                 INT,
  IN p_contract_currency_type  TINYINT,
  IN p_country_currency_id     INT,
  IN p_data                    LONGTEXT,      -- JSON-текст; не тип JSON: MySql.Data не распознаёт JSON в параметрах процедур
  IN p_view_master             VARCHAR(256),
  IN p_view_detail             VARCHAR(256),
  IN p_is_default              TINYINT,
  IN p_is_contract             TINYINT,
  IN p_approved_user_id        INT,
  IN p_approved_by             VARCHAR(5),
  IN p_approved_date           DATETIME,
  IN p_doc_kind                VARCHAR(20))   -- вид документа; учитывается только у типа в корне
BEGIN
-- =====================================================================
-- Изменение атрибутов типа документа одной транзакцией.
-- НЕ меняет ParentId (перенос — DocType_Move).
-- Код обязателен и уникален (ключ uq_documenttypes_code).
-- Вид документа меняется только у типа в корне и переходит на всё
-- поддерево; если в поддереве есть документы — ошибка (DocType__SetKind).
-- У подчинённого типа p_doc_kind не учитывается (вид наследуется).
-- При смене названия пересчитывает Parents у всего поддерева.
-- Ссылочные параметры со значением 0 и пустые строки записываются как NULL.
-- Результат: одна строка — тип (t.*, ParentName).
-- Зависит от: DocType__RebuildSubtree, DocType__SetKind
-- Используется: DocumentTypeRepository.UpdateDocumentTypeAsync
-- =====================================================================
  DECLARE v_old_name VARCHAR(500);
  DECLARE v_parent   INT;
  DECLARE v_found    INT DEFAULT 0;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  IF COALESCE(TRIM(p_name), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите наименование типа документа';
  END IF;
  IF COALESCE(TRIM(p_code), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите код типа документа';
  END IF;
  IF EXISTS (SELECT 1 FROM hubtrade.documenttypes
              WHERE DocumentType_Code = TRIM(p_code) AND DocumentType_Id <> p_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип документа с таким кодом уже есть';
  END IF;

  START TRANSACTION;
  SELECT COUNT(*), MAX(DocumentType_Name), MAX(ParentId) INTO v_found, v_old_name, v_parent
    FROM hubtrade.documenttypes WHERE DocumentType_Id = p_id FOR UPDATE;
  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип документа не найден';
  END IF;

  UPDATE hubtrade.documenttypes
     SET DocumentType_Name       = TRIM(p_name),
         DocumentType_Code       = TRIM(p_code),
         DocumentType_Form       = NULLIF(TRIM(p_form), ''),
         KindId                  = NULLIF(p_kind_id, 0),
         ContractCurrencyType_Id = NULLIF(p_contract_currency_type, 0),
         rfr_countryCurr_Id      = NULLIF(p_country_currency_id, 0),
         DocumentType_Data       = p_data,
         ViewMaster              = NULLIF(TRIM(p_view_master), ''),
         ViewDetail              = NULLIF(TRIM(p_view_detail), ''),
         DocumentType_IsDefault  = COALESCE(p_is_default, 0),
         IsContract              = COALESCE(p_is_contract, 0),
         Approved_UserId         = NULLIF(p_approved_user_id, 0),
         Approved_By             = NULLIF(TRIM(p_approved_by), ''),
         Approved_Date           = p_approved_date
   WHERE DocumentType_Id = p_id;

  IF v_parent IS NULL THEN
    CALL hubtrade.DocType__SetKind(p_id, NULLIF(TRIM(p_doc_kind), ''));
  END IF;

  -- новое название — пересчитать Parents у узла и всех потомков
  IF NOT (TRIM(p_name) <=> v_old_name) THEN
    CALL hubtrade.DocType__RebuildSubtree(p_id);
  END IF;
  COMMIT;

  SELECT t.*, p.DocumentType_Name AS ParentName
    FROM hubtrade.documenttypes t
    LEFT JOIN hubtrade.documenttypes p ON p.DocumentType_Id = t.ParentId
   WHERE t.DocumentType_Id = p_id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.DocType_Move;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.DocType_Move(IN p_id INT, IN p_new_parent_id INT)
begin
-- ---------------------------------------------------------------------
-- Перенос узла (со всем поддеревом) к другому родителю.
-- p_new_parent_id = NULL — в корень (вид документа поддерева остаётся).
-- Под новым родителем поддерево получает его вид документа; если вид
-- меняется, а в поддереве есть документы — перенос запрещён.
-- Статусы и переходы узла и поддерева не меняются.
-- Зависит от: DocType__RebuildSubtree, DocType__SetKind
-- Используется: DocumentTypeRepository.MoveDocumentTypeAsync
-- ---------------------------------------------------------------------
  DECLARE v_dummy INT;
  DECLARE v_cycle INT;
  DECLARE v_kind  VARCHAR(20);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  START TRANSACTION;
  SELECT DocumentType_Id, Doc_Kind INTO v_dummy, v_kind
    FROM hubtrade.documenttypes WHERE DocumentType_Id = p_id FOR UPDATE;
  IF v_dummy IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип документа не найден';
  END IF;

  IF p_new_parent_id IS NOT NULL THEN
    SET v_dummy = NULL;
    SELECT DocumentType_Id, Doc_Kind INTO v_dummy, v_kind
      FROM hubtrade.documenttypes WHERE DocumentType_Id = p_new_parent_id FOR UPDATE;
    IF v_dummy IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Новый родительский тип не найден';
    END IF;

    -- новый родитель не может лежать внутри переносимого поддерева
    WITH RECURSIVE sub AS (
      SELECT DocumentType_Id AS id FROM hubtrade.documenttypes WHERE DocumentType_Id = p_id
      UNION ALL
      SELECT c.DocumentType_Id FROM hubtrade.documenttypes c JOIN sub ON c.ParentId = sub.id
    )
    SELECT COUNT(*) INTO v_cycle FROM sub WHERE id = p_new_parent_id;
    IF v_cycle > 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Нельзя перенести тип внутрь его собственного поддерева';
    END IF;
  END IF;

  UPDATE hubtrade.documenttypes SET ParentId = p_new_parent_id WHERE DocumentType_Id = p_id;
  CALL hubtrade.DocType__RebuildSubtree(p_id);
  CALL hubtrade.DocType__SetKind(p_id, v_kind);
  COMMIT;
END$$
DELIMITER ;

-- ---------------------------------------------------------------------
-- 7. Контракты
-- ---------------------------------------------------------------------
DROP FUNCTION IF EXISTS hubtrade.Contract__MainBAccount;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION hubtrade.Contract__MainBAccount(p_subj_id INT) RETURNS int
    READS SQL DATA
begin
-- Основной расчётный счёт контрагента для контрактов (как в старом триггере tr_contracts_before_update).
  RETURN (SELECT ba.ID_M_BACCOUNT
            FROM global_db.m_bank_account ba
            LEFT JOIN global_db.m_bank_account_currency mbac ON mbac.ID_M_BACCOUNT = ba.ID_M_BACCOUNT
           WHERE ba.ID_M_SUBJ = p_subj_id AND ba.Type = 0 AND mbac.IsMain AND ba.IsSaleBuy = 1
           LIMIT 1);
END$$
DELIMITER ;

DROP FUNCTION IF EXISTS hubtrade.Contract__MainSign;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` FUNCTION hubtrade.Contract__MainSign(p_subj_id INT) RETURNS int
    READS SQL DATA
begin
-- Основной подписант контрагента (как в старом триггере tr_contracts_before_update).
  RETURN (SELECT es.ID_ENT_SIGN
            FROM global_db.m_entity_signing es
           WHERE es.ID_M_SUBJ = p_subj_id AND es.IS_MAIN_SIGN AND es.TYPE_SIGN = 0
           LIMIT 1);
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Contract__RecalcSums;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.Contract__RecalcSums(IN p_contract_id INT)
begin
-- ---------------------------------------------------------------------
-- Служебная: итоги контракта по строкам без отметки «удалена»
-- (как в старом триггере tr_contractlines_after_update). Если строк нет
-- совсем, итоги не меняются (ручные суммы контракта).
-- Используется: ContractLine_*
-- ---------------------------------------------------------------------
  DECLARE v_novat DECIMAL(20,2);
  DECLARE v_vat   DECIMAL(20,2);
  DECLARE v_total DECIMAL(20,2);

  IF EXISTS (SELECT 1 FROM hubtrade.contractlines l WHERE l.contract_id = p_contract_id) THEN
    SELECT SUM(l.contractline_amount), SUM(l.contractline_sumvat), SUM(l.contractline_sum)
      INTO v_novat, v_vat, v_total
      FROM hubtrade.contractlines l
     WHERE l.contract_id = p_contract_id
       AND IFNULL(l.operation, '') <> 'удалена';
    CALL hubtrade.Doc__SetSums(p_contract_id, v_novat, v_vat, v_total);
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Contract_Create;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.Contract_Create(
  IN  p_type_id            INT,
  IN  p_root_id            INT,
  IN  p_previous_id        INT,
  IN  p_seller_id          INT,
  IN  p_seller_name        VARCHAR(255),
  IN  p_seller_sign_id     INT,
  IN  p_buyer_id           INT,
  IN  p_buyer_name         VARCHAR(255),
  IN  p_buyer_sign_id      INT,
  IN  p_shipper_id         INT,
  IN  p_shipper_name       VARCHAR(255),
  IN  p_consignee_id       INT,
  IN  p_consignee_name     VARCHAR(255),
  IN  p_initiator_id       INT,
  IN  p_initiator_name     VARCHAR(50),
  IN  p_executor_id        INT,
  IN  p_executor_name      VARCHAR(50),
  IN  p_date               DATE,
  IN  p_expiration_date    DATE,
  IN  p_number             VARCHAR(255),
  IN  p_name               VARCHAR(255),
  IN  p_doc_name           VARCHAR(255),
  IN  p_currency_id        INT,
  IN  p_currency_pay_id    INT,
  IN  p_amount             DECIMAL(20,2),   -- сумма без НДС
  IN  p_sum_vat            DECIMAL(20,2),
  IN  p_sum                DECIMAL(20,2),   -- сумма с НДС
  IN  p_is_vat             TINYINT,
  IN  p_vat_prc            DECIMAL(5,2),
  IN  p_data               LONGTEXT,        -- JSON-текст
  IN  p_sd_id              INT,
  IN  p_project_types      VARCHAR(20),
  IN  p_templdoc_id        INT,
  IN  p_comment            VARCHAR(255),
  IN  p_sign_place_id      INT,
  IN  p_user_id            INT,
  IN  p_user_by            VARCHAR(50),
  OUT p_id                 INT)
begin
-- ---------------------------------------------------------------------
-- Создание контракта в базовом статусе DRAFT: строка реестра
-- (Doc__Register: вид CONTRACT, форма типа) + строка contracts с тем же Id.
--   * Продавец — ContragentFrom_Id, покупатель — ContragentTo_Id реестра.
--   * Расчётные счета продавца и покупателя — основные (как старый триггер).
--   * Подписант — переданный, иначе основной подписант контрагента.
--   * Суммы — ручные (пока у контракта нет строк).
--   * Аудит — пользователь сервера (p_user_id, p_user_by).
--   * 0 в ссылках считается NULL. Своей транзакции нет.
-- Результат: p_id — Id нового контракта.
-- Используется: ContractRepository.CreateContractAsync
-- ---------------------------------------------------------------------
  DECLARE v_seller INT DEFAULT NULLIF(p_seller_id, 0);
  DECLARE v_buyer  INT DEFAULT NULLIF(p_buyer_id, 0);

  CALL hubtrade.Doc__Register(p_type_id, 'CONTRACT', p_number, p_date, NULL, NULL,
                              v_seller, v_buyer, NULL, NULL, p_currency_id,
                              NULL, NULL, 0, p_user_id, p_user_by, p_id);
  CALL hubtrade.Doc__SetSums(p_id, p_amount, p_sum_vat, p_sum);

  INSERT INTO hubtrade.contracts
         (contract_id, contract_RootId, contract_PreviousId,
          contract_SellerName, contract_SellerSignId, contract_SellerBAccountId,
          contract_BuyerName, contract_BuyerSignId, contract_BuyerBAccountId,
          contract_ShipperId, contract_ShipperName, contract_ConsigneeId, contract_ConsigneeName,
          Initiator_Id, Initiator_Name, Executor_Id, Executor_Name,
          contract_ExpirationDate, contract_Name, contract_DocName, CurrencyPaymentId,
          IsVat, VatPrc, contract_data, SDid, ProjectTypes, TemplDoc_Id, Comment, Contract_SignPlaceId)
  VALUES (p_id, NULLIF(p_root_id, 0), NULLIF(p_previous_id, 0),
          p_seller_name, IFNULL(NULLIF(p_seller_sign_id, 0), hubtrade.Contract__MainSign(v_seller)), hubtrade.Contract__MainBAccount(v_seller),
          p_buyer_name,  IFNULL(NULLIF(p_buyer_sign_id, 0),  hubtrade.Contract__MainSign(v_buyer)),  hubtrade.Contract__MainBAccount(v_buyer),
          NULLIF(p_shipper_id, 0), p_shipper_name, NULLIF(p_consignee_id, 0), p_consignee_name,
          NULLIF(p_initiator_id, 0), p_initiator_name, NULLIF(p_executor_id, 0), p_executor_name,
          p_expiration_date, p_name, p_doc_name, NULLIF(p_currency_pay_id, 0),
          IFNULL(p_is_vat, 1), IFNULL(p_vat_prc, 12), NULLIF(p_data, ''), NULLIF(p_sd_id, 0),
          NULLIF(p_project_types, ''), NULLIF(p_templdoc_id, 0), p_comment, NULLIF(p_sign_place_id, 0));
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Contract_Update;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.Contract_Update(
  IN p_id                 INT,
  IN p_mask               TEXT,
  IN p_type_id            INT,
  IN p_root_id            INT,
  IN p_previous_id        INT,
  IN p_seller_id          INT,
  IN p_seller_name        VARCHAR(255),
  IN p_seller_sign_id     INT,
  IN p_seller_baccount_id INT,
  IN p_buyer_id           INT,
  IN p_buyer_name         VARCHAR(255),
  IN p_buyer_sign_id      INT,
  IN p_buyer_baccount_id  INT,
  IN p_shipper_id         INT,
  IN p_shipper_name       VARCHAR(255),
  IN p_consignee_id       INT,
  IN p_consignee_name     VARCHAR(255),
  IN p_initiator_id       INT,
  IN p_initiator_name     VARCHAR(50),
  IN p_executor_id        INT,
  IN p_executor_name      VARCHAR(50),
  IN p_date               DATE,
  IN p_expiration_date    DATE,
  IN p_number             VARCHAR(255),
  IN p_name               VARCHAR(255),
  IN p_doc_name           VARCHAR(255),
  IN p_currency_id        INT,
  IN p_currency_pay_id    INT,
  IN p_amount             DECIMAL(20,2),
  IN p_sum_vat            DECIMAL(20,2),
  IN p_sum                DECIMAL(20,2),
  IN p_is_vat             TINYINT,
  IN p_vat_prc            DECIMAL(5,2),
  IN p_data               LONGTEXT,
  IN p_sd_id              INT,
  IN p_project_types      VARCHAR(20),
  IN p_templdoc_id        INT,
  IN p_comment            VARCHAR(255),
  IN p_sign_place_id      INT,
  IN p_user_id            INT,
  IN p_user_by            VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Изменение контракта по маске.
--   p_mask — изменяемые поля через запятую, прежние имена колонок
--     (как MappingContract): DocumentType_Id, contract_RootId,
--     contract_PreviousId, contract_SellerId, contract_SellerName,
--     contract_SellerSignId, contract_SellerBAccountId, contract_BuyerId,
--     contract_BuyerName, contract_BuyerSignId, contract_BuyerBAccountId,
--     contract_ShipperId, contract_ShipperName, contract_ConsigneeId,
--     contract_ConsigneeName, Initiator_Id, Initiator_Name, Executor_Id,
--     Executor_Name, contract_Date, contract_ExpirationDate,
--     contract_Number, contract_Name, contract_DocName, CurrencyId,
--     CurrencyPaymentId, Amount, SumVat, Sum, IsVat, VatPrc,
--     contract_data, SDid, ProjectTypes, TemplDoc_Id, Comment,
--     Contract_SignPlaceId. Аудит (create_*, update_*) из маски не
--     берётся: отметка об изменении — пользователь сервера.
--   * Смена продавца / покупателя: расчётный счёт — основной у нового
--     контрагента; подписант — переданный в маске (не 0), иначе основной.
--   * Суммы (Amount, SumVat, Sum) принимаются, только пока у контракта нет
--     строк; при строках итоги считаются по строкам и из маски не берутся.
--   * Тип (DocumentType_Id) — только тип вида CONTRACT с формой и только у
--     контракта в категории DRAFT; статус — базовый DRAFT нового типа.
--   * 0 в ссылках считается NULL. Своей транзакции нет.
-- Используется: ContractRepository.UpdateContractAsync
-- ---------------------------------------------------------------------
  DECLARE v_mask     TEXT DEFAULT REPLACE(IFNULL(p_mask, ''), ' ', '');
  DECLARE v_found    INT DEFAULT 0;
  DECLARE v_type     INT;
  DECLARE v_code     VARCHAR(30);
  DECLARE v_seller   INT;
  DECLARE v_buyer    INT;
  DECLARE v_new_type INT;
  DECLARE v_reg_mask TEXT DEFAULT '';

  SELECT 1, r.DocumentType_Id, s.DocumentStatus_Code, r.ContragentFrom_Id, r.ContragentTo_Id
    INTO v_found, v_type, v_code, v_seller, v_buyer
    FROM hubtrade.doc_registry r
    JOIN hubtrade.contracts c ON c.contract_id = r.Doc_Id
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
   WHERE r.Doc_Id = p_id
     FOR UPDATE;
  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Контракт не найден';
  END IF;

  -- тип
  SET v_new_type = NULLIF(p_type_id, 0);
  IF FIND_IN_SET('DocumentType_Id', v_mask) AND NOT (v_new_type <=> v_type) THEN
    IF v_code <> 'DRAFT' THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип можно изменить только у контракта в статусе «Черновик»';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM hubtrade.documenttypes t
                    WHERE t.DocumentType_Id = v_new_type AND t.Doc_Kind = 'CONTRACT'
                      AND t.Base_Type_Id IS NULL AND IFNULL(TRIM(t.DocumentType_Form), '') <> '') THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Новый тип не является типом контракта или для него не указана форма';
    END IF;
    UPDATE hubtrade.doc_registry r
       SET r.DocumentType_Id = v_new_type,
           r.DocumentStatus_Id = hubtrade.Doc__BaseStatusId(v_new_type, 'DRAFT')
     WHERE r.Doc_Id = p_id;
  END IF;

  -- общие поля реестра
  IF FIND_IN_SET('contract_Number', v_mask)   THEN SET v_reg_mask = CONCAT(v_reg_mask, ',number');          END IF;
  IF FIND_IN_SET('contract_Date', v_mask)     THEN SET v_reg_mask = CONCAT(v_reg_mask, ',date');            END IF;
  IF FIND_IN_SET('contract_SellerId', v_mask) THEN SET v_reg_mask = CONCAT(v_reg_mask, ',contragent_from'); END IF;
  IF FIND_IN_SET('contract_BuyerId', v_mask)  THEN SET v_reg_mask = CONCAT(v_reg_mask, ',contragent_to');   END IF;
  IF FIND_IN_SET('CurrencyId', v_mask)        THEN SET v_reg_mask = CONCAT(v_reg_mask, ',currency');        END IF;
  CALL hubtrade.Doc__Update(p_id, v_reg_mask, p_number, p_date, NULL, NULL,
                            p_seller_id, p_buyer_id, NULL, NULL, p_currency_id, p_user_id, p_user_by);

  -- ручные суммы — только без строк
  IF (FIND_IN_SET('Amount', v_mask) OR FIND_IN_SET('SumVat', v_mask) OR FIND_IN_SET('Sum', v_mask))
     AND NOT EXISTS (SELECT 1 FROM hubtrade.contractlines l WHERE l.contract_id = p_id) THEN
    UPDATE hubtrade.doc_registry r
       SET r.Sum_NoVat = IF(FIND_IN_SET('Amount', v_mask), IFNULL(p_amount, 0),  r.Sum_NoVat),
           r.Sum_Vat   = IF(FIND_IN_SET('SumVat', v_mask), IFNULL(p_sum_vat, 0), r.Sum_Vat),
           r.Sum_Total = IF(FIND_IN_SET('Sum', v_mask),    IFNULL(p_sum, 0),     r.Sum_Total)
     WHERE r.Doc_Id = p_id;
  END IF;

  UPDATE hubtrade.contracts c
     SET c.contract_RootId           = IF(FIND_IN_SET('contract_RootId', v_mask),           NULLIF(p_root_id, 0),            c.contract_RootId),
         c.contract_PreviousId       = IF(FIND_IN_SET('contract_PreviousId', v_mask),       NULLIF(p_previous_id, 0),        c.contract_PreviousId),
         c.contract_SellerName       = IF(FIND_IN_SET('contract_SellerName', v_mask),       p_seller_name,                   c.contract_SellerName),
         c.contract_SellerSignId     = IF(FIND_IN_SET('contract_SellerSignId', v_mask),     NULLIF(p_seller_sign_id, 0),     c.contract_SellerSignId),
         c.contract_SellerBAccountId = IF(FIND_IN_SET('contract_SellerBAccountId', v_mask), NULLIF(p_seller_baccount_id, 0), c.contract_SellerBAccountId),
         c.contract_BuyerName        = IF(FIND_IN_SET('contract_BuyerName', v_mask),        p_buyer_name,                    c.contract_BuyerName),
         c.contract_BuyerSignId      = IF(FIND_IN_SET('contract_BuyerSignId', v_mask),      NULLIF(p_buyer_sign_id, 0),      c.contract_BuyerSignId),
         c.contract_BuyerBAccountId  = IF(FIND_IN_SET('contract_BuyerBAccountId', v_mask),  NULLIF(p_buyer_baccount_id, 0),  c.contract_BuyerBAccountId),
         c.contract_ShipperId        = IF(FIND_IN_SET('contract_ShipperId', v_mask),        NULLIF(p_shipper_id, 0),         c.contract_ShipperId),
         c.contract_ShipperName      = IF(FIND_IN_SET('contract_ShipperName', v_mask),      p_shipper_name,                  c.contract_ShipperName),
         c.contract_ConsigneeId      = IF(FIND_IN_SET('contract_ConsigneeId', v_mask),      NULLIF(p_consignee_id, 0),       c.contract_ConsigneeId),
         c.contract_ConsigneeName    = IF(FIND_IN_SET('contract_ConsigneeName', v_mask),    p_consignee_name,                c.contract_ConsigneeName),
         c.Initiator_Id              = IF(FIND_IN_SET('Initiator_Id', v_mask),              NULLIF(p_initiator_id, 0),       c.Initiator_Id),
         c.Initiator_Name            = IF(FIND_IN_SET('Initiator_Name', v_mask),            p_initiator_name,                c.Initiator_Name),
         c.Executor_Id               = IF(FIND_IN_SET('Executor_Id', v_mask),               NULLIF(p_executor_id, 0),        c.Executor_Id),
         c.Executor_Name             = IF(FIND_IN_SET('Executor_Name', v_mask),             p_executor_name,                 c.Executor_Name),
         c.contract_ExpirationDate   = IF(FIND_IN_SET('contract_ExpirationDate', v_mask),   p_expiration_date,               c.contract_ExpirationDate),
         c.contract_Name             = IF(FIND_IN_SET('contract_Name', v_mask),             p_name,                          c.contract_Name),
         c.contract_DocName          = IF(FIND_IN_SET('contract_DocName', v_mask),          p_doc_name,                      c.contract_DocName),
         c.CurrencyPaymentId         = IF(FIND_IN_SET('CurrencyPaymentId', v_mask),         NULLIF(p_currency_pay_id, 0),    c.CurrencyPaymentId),
         c.IsVat                     = IF(FIND_IN_SET('IsVat', v_mask),                     p_is_vat,                        c.IsVat),
         c.VatPrc                    = IF(FIND_IN_SET('VatPrc', v_mask),                    p_vat_prc,                       c.VatPrc),
         c.contract_data             = IF(FIND_IN_SET('contract_data', v_mask),             NULLIF(p_data, ''),              c.contract_data),
         c.SDid                      = IF(FIND_IN_SET('SDid', v_mask),                      NULLIF(p_sd_id, 0),              c.SDid),
         c.ProjectTypes              = IF(FIND_IN_SET('ProjectTypes', v_mask),              NULLIF(p_project_types, ''),     c.ProjectTypes),
         c.TemplDoc_Id               = IF(FIND_IN_SET('TemplDoc_Id', v_mask),               NULLIF(p_templdoc_id, 0),        c.TemplDoc_Id),
         c.Comment                   = IF(FIND_IN_SET('Comment', v_mask),                   p_comment,                       c.Comment),
         c.Contract_SignPlaceId      = IF(FIND_IN_SET('Contract_SignPlaceId', v_mask),      NULLIF(p_sign_place_id, 0),      c.Contract_SignPlaceId)
   WHERE c.contract_id = p_id;

  -- смена продавца / покупателя: счёт — основной, подписант — переданный или основной
  IF FIND_IN_SET('contract_SellerId', v_mask) AND NOT (NULLIF(p_seller_id, 0) <=> v_seller) THEN
    UPDATE hubtrade.contracts c
       SET c.contract_SellerBAccountId = hubtrade.Contract__MainBAccount(NULLIF(p_seller_id, 0)),
           c.contract_SellerSignId     = IF(FIND_IN_SET('contract_SellerSignId', v_mask) AND NULLIF(p_seller_sign_id, 0) IS NOT NULL,
                                            p_seller_sign_id, hubtrade.Contract__MainSign(NULLIF(p_seller_id, 0)))
     WHERE c.contract_id = p_id;
  END IF;
  IF FIND_IN_SET('contract_BuyerId', v_mask) AND NOT (NULLIF(p_buyer_id, 0) <=> v_buyer) THEN
    UPDATE hubtrade.contracts c
       SET c.contract_BuyerBAccountId = hubtrade.Contract__MainBAccount(NULLIF(p_buyer_id, 0)),
           c.contract_BuyerSignId     = IF(FIND_IN_SET('contract_BuyerSignId', v_mask) AND NULLIF(p_buyer_sign_id, 0) IS NOT NULL,
                                           p_buyer_sign_id, hubtrade.Contract__MainSign(NULLIF(p_buyer_id, 0)))
     WHERE c.contract_id = p_id;
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Contract_Delete;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.Contract_Delete(
  IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление контрактов по списку Id (как прежний DELETE IGNORE).
--   p_ids — Id через запятую.
--   * Удаляются только документы вида CONTRACT.
--   * Не удаляется контракт, на который ссылаются: допсоглашения
--     (contract_RootId / contract_PreviousId) или другие документы
--     (Contract_Id / Basis_Id в реестре). Ссылающиеся из того же списка
--     удаляются раньше (по убыванию Id).
--   * Строки, история и статусы удаляются каскадом.
--   * Id, которых нет в базе, считаются удалёнными.
-- Результат: contract_id неудалённых контрактов.
-- Используется: ContractRepository.DeleteIdsContractAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids  TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');
  DECLARE v_done INT DEFAULT 0;
  DECLARE v_id   INT;
  DECLARE cur CURSOR FOR
    SELECT c.contract_id
      FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
      JOIN hubtrade.contracts c ON c.contract_id = j.id
     ORDER BY c.contract_id DESC;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id контрактов';
  END IF;

  IF v_ids <> '' THEN
    OPEN cur;
    read_loop: LOOP
      FETCH cur INTO v_id;
      IF v_done = 1 THEN LEAVE read_loop; END IF;
      IF NOT EXISTS (SELECT 1 FROM hubtrade.contracts x
                      WHERE x.contract_id <> v_id AND (x.contract_RootId = v_id OR x.contract_PreviousId = v_id))
         AND NOT EXISTS (SELECT 1 FROM hubtrade.doc_registry r
                          WHERE r.Doc_Id <> v_id AND (r.Contract_Id = v_id OR r.Basis_Id = v_id)) THEN
        CALL hubtrade.Doc__Delete(v_id);
      END IF;
    END LOOP;
    CLOSE cur;
  END IF;

  SELECT c.contract_id
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN hubtrade.contracts c ON c.contract_id = j.id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.ContractLine_Create;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.ContractLine_Create(
  IN  p_contract_id   INT,
  IN  p_order         INT,
  IN  p_operation     VARCHAR(20),
  IN  p_name          VARCHAR(255),
  IN  p_good_id       INT,
  IN  p_unit_id       INT,
  IN  p_qty           DECIMAL(20,2),
  IN  p_price         DECIMAL(20,2),
  IN  p_is_vat        TINYINT,
  IN  p_vat_prc       DECIMAL(5,2),
  IN  p_comment       TEXT,
  IN  p_round         DECIMAL(10,4),
  IN  p_specification TINYINT,
  IN  p_added_from    VARCHAR(10),
  IN  p_supplier_id   TEXT,
  IN  p_base_discount DECIMAL(5,2),
  IN  p_discount_add  DECIMAL(5,2),
  IN  p_base_price    DECIMAL(20,2),
  IN  p_previous_id   INT,
  IN  p_user_id       INT,
  IN  p_user_by       VARCHAR(50),
  OUT p_id            INT)
begin
-- ---------------------------------------------------------------------
-- Добавление строки контракта.
--   * Суммы строки (без НДС, НДС, с НДС) считает триггер
--     tr_contractlines_before_insert из количества, цены и % НДС.
--   * Итоги контракта в реестре — по строкам (Contract__RecalcSums).
--   * Аудит — пользователь сервера. 0 в ссылках считается NULL.
--   * Своей транзакции нет.
-- Результат: p_id — Id строки.
-- Используется: ContractRepository.CreateContractLineAsync
-- ---------------------------------------------------------------------
  IF NOT EXISTS (SELECT 1 FROM hubtrade.contracts c WHERE c.contract_id = p_contract_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Контракт не найден';
  END IF;

  INSERT INTO hubtrade.contractlines
         (contract_id, contractline_order, operation, contractline_Name, rfr_MGoodGroupId, UnitId,
          contractline_qty, contractline_price, IsVat, contractline_vat_prc,
          Comment, RoundForLine, Specification, Added_From, SupplierId,
          contractline_baseDiscount, DiscountAdditional, contractline_baseprice, contractline_PreviousId,
          create_at, create_by, create_userid)
  VALUES (p_contract_id, p_order, IFNULL(p_operation, ''), p_name, NULLIF(p_good_id, 0), NULLIF(p_unit_id, 0),
          p_qty, p_price, IFNULL(p_is_vat, 0), p_vat_prc,
          p_comment, p_round, IFNULL(p_specification, 1), p_added_from, NULLIF(p_supplier_id, ''),
          IFNULL(p_base_discount, 0), p_discount_add, p_base_price, NULLIF(p_previous_id, 0),
          NOW(), p_user_by, NULLIF(p_user_id, 0));
  SET p_id = LAST_INSERT_ID();

  CALL hubtrade.Contract__RecalcSums(p_contract_id);
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.ContractLine_Update;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.ContractLine_Update(
  IN p_id            INT,
  IN p_mask          TEXT,
  IN p_order         INT,
  IN p_operation     VARCHAR(20),
  IN p_name          VARCHAR(255),
  IN p_good_id       INT,
  IN p_unit_id       INT,
  IN p_qty           DECIMAL(20,2),
  IN p_price         DECIMAL(20,2),
  IN p_is_vat        TINYINT,
  IN p_vat_prc       DECIMAL(5,2),
  IN p_comment       TEXT,
  IN p_round         DECIMAL(10,4),
  IN p_specification TINYINT,
  IN p_added_from    VARCHAR(10),
  IN p_supplier_id   TEXT,
  IN p_base_discount DECIMAL(5,2),
  IN p_discount_add  DECIMAL(5,2),
  IN p_base_price    DECIMAL(20,2),
  IN p_previous_id   INT,
  IN p_user_id       INT,
  IN p_user_by       VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Изменение строки контракта по маске.
--   p_mask — имена как в MappingLine: order, operation, name, product.id,
--     unit.id, qty, price, is_vat, vat_prc, comment, round_for_line,
--     specification, added_from, supplier.id, base_discount,
--     discount_additional, base_price, previous_id.
--   * Суммы строки считает триггер tr_contractlines_before_update
--     (amount, sum_vat, sum из маски не берутся).
--   * Итоги контракта в реестре — по строкам (Contract__RecalcSums).
--   * Своей транзакции нет.
-- Используется: ContractRepository.UpdateLineAsync
-- ---------------------------------------------------------------------
  DECLARE v_mask     TEXT DEFAULT REPLACE(LOWER(IFNULL(p_mask, '')), ' ', '');
  DECLARE v_contract INT;

  SELECT l.contract_id INTO v_contract FROM hubtrade.contractlines l WHERE l.contractline_id = p_id FOR UPDATE;
  IF v_contract IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Строка контракта не найдена';
  END IF;

  UPDATE hubtrade.contractlines l
     SET l.contractline_order        = IF(FIND_IN_SET('order', v_mask),               p_order,                      l.contractline_order),
         l.operation                 = IF(FIND_IN_SET('operation', v_mask),           IFNULL(p_operation, ''),      l.operation),
         l.contractline_Name         = IF(FIND_IN_SET('name', v_mask),                p_name,                       l.contractline_Name),
         l.rfr_MGoodGroupId          = IF(FIND_IN_SET('product.id', v_mask),          NULLIF(p_good_id, 0),         l.rfr_MGoodGroupId),
         l.UnitId                    = IF(FIND_IN_SET('unit.id', v_mask),             NULLIF(p_unit_id, 0),         l.UnitId),
         l.contractline_qty          = IF(FIND_IN_SET('qty', v_mask),                 p_qty,                        l.contractline_qty),
         l.contractline_price        = IF(FIND_IN_SET('price', v_mask),               p_price,                      l.contractline_price),
         l.IsVat                     = IF(FIND_IN_SET('is_vat', v_mask),              IFNULL(p_is_vat, 0),          l.IsVat),
         l.contractline_vat_prc      = IF(FIND_IN_SET('vat_prc', v_mask),             p_vat_prc,                    l.contractline_vat_prc),
         l.Comment                   = IF(FIND_IN_SET('comment', v_mask),             p_comment,                    l.Comment),
         l.RoundForLine              = IF(FIND_IN_SET('round_for_line', v_mask),      p_round,                      l.RoundForLine),
         l.Specification             = IF(FIND_IN_SET('specification', v_mask),       p_specification,              l.Specification),
         l.Added_From                = IF(FIND_IN_SET('added_from', v_mask),          p_added_from,                 l.Added_From),
         l.SupplierId                = IF(FIND_IN_SET('supplier.id', v_mask),         NULLIF(p_supplier_id, ''),    l.SupplierId),
         l.contractline_baseDiscount = IF(FIND_IN_SET('base_discount', v_mask),       IFNULL(p_base_discount, 0),   l.contractline_baseDiscount),
         l.DiscountAdditional        = IF(FIND_IN_SET('discount_additional', v_mask), p_discount_add,               l.DiscountAdditional),
         l.contractline_baseprice    = IF(FIND_IN_SET('base_price', v_mask),          p_base_price,                 l.contractline_baseprice),
         l.contractline_PreviousId   = IF(FIND_IN_SET('previous_id', v_mask),         NULLIF(p_previous_id, 0),     l.contractline_PreviousId),
         l.update_at     = NOW(),
         l.update_by     = p_user_by,
         l.update_userid = NULLIF(p_user_id, 0)
   WHERE l.contractline_id = p_id;

  CALL hubtrade.Contract__RecalcSums(v_contract);
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.ContractLine_Delete;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE hubtrade.ContractLine_Delete(
  IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление строк контрактов по списку Id (как прежний DELETE IGNORE).
--   * Строка, на которую ссылается другая строка (contractline_PreviousId),
--     не удаляется.
--   * Итоги затронутых контрактов — по оставшимся строкам; если строк не
--     осталось, итоги обнуляются.
--   * Своей транзакции нет. Id, которых нет в базе, считаются удалёнными.
-- Результат: contractline_id неудалённых строк.
-- Используется: ContractRepository.DeleteIdsContractLineAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id строк контракта';
  END IF;

  IF v_ids <> '' THEN
    DROP TEMPORARY TABLE IF EXISTS tmp_cline_docs;
    CREATE TEMPORARY TABLE tmp_cline_docs (Doc_Id INT NOT NULL PRIMARY KEY);
    INSERT IGNORE INTO tmp_cline_docs (Doc_Id)
    SELECT l.contract_id
      FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
      JOIN hubtrade.contractlines l ON l.contractline_id = j.id
     WHERE l.contract_id IS NOT NULL;

    DELETE IGNORE FROM hubtrade.contractlines
     WHERE contractline_id IN (
             SELECT j.id FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j)
     ORDER BY contractline_id DESC;

    UPDATE hubtrade.doc_registry r
      JOIN tmp_cline_docs t ON t.Doc_Id = r.Doc_Id
       SET r.Sum_NoVat = (SELECT IFNULL(SUM(l.contractline_amount), 0) FROM hubtrade.contractlines l
                           WHERE l.contract_id = r.Doc_Id AND IFNULL(l.operation, '') <> 'удалена'),
           r.Sum_Vat   = (SELECT IFNULL(SUM(l.contractline_sumvat), 0) FROM hubtrade.contractlines l
                           WHERE l.contract_id = r.Doc_Id AND IFNULL(l.operation, '') <> 'удалена'),
           r.Sum_Total = (SELECT IFNULL(SUM(l.contractline_sum), 0) FROM hubtrade.contractlines l
                           WHERE l.contract_id = r.Doc_Id AND IFNULL(l.operation, '') <> 'удалена');
    DROP TEMPORARY TABLE IF EXISTS tmp_cline_docs;
  END IF;

  SELECT l.contractline_id
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN hubtrade.contractlines l ON l.contractline_id = j.id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS hubtrade.Contract_Tree_Get;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Contract_Tree_Get`(
	in _Start DATE, 
	in _End DATE, 
	in _WithAgreement bool, 
	in _BuyerId int,
	in _SellerId int
)
begin
-- ---------------------------------------------------------------------
-- Дерево контрактов (рамочные, контракты, допсоглашения) за период.
-- Читает v_contracts: реестр документов + contracts с прежними именами колонок.
-- Используется: ContractRepository.GetTreeNodesAsync
-- ---------------------------------------------------------------------
	WITH RECURSIVE contract_tree AS (
		-- Базовый уровень: корневые контракты (contract_rootid IS NULL)
		SELECT 
			c.contract_id AS node_id,
			c.contract_rootid AS parent_id,
			c.contract_date,
			c.contract_number,
			c.contract_DocName,
			c.contract_BuyerId, 
			c.contract_BuyerName, 
			c.contract_SellerId, 
			c.contract_SellerName,
			c.DocumentType_Id, 
			dt.DocumentType_Code,
			dt.DocumentType_Name,
			dt.DocumentType_Form,
			dt.IsContract,
			c.CurrencyId,
			cu.Abbrev,
			c.sum, 
			c.amount, 
			c.sumvat,
			c.contract_consigneeId, 
			c.contract_consigneeName,
			c.contract_shipperId, 
			c.contract_shipperName,
			c.contract_data, 
			c.ProjectTypes,
			0 AS tree_level,
			c.contract_id AS root_id,
			c.contract_date AS root_date,
			CAST(c.contract_id AS CHAR(1000)) AS path
		FROM hubtrade.v_contracts c
		LEFT JOIN hubtrade.documenttypes dt ON c.DocumentType_Id = dt.DocumentType_Id
		LEFT JOIN global_db.rfr_currency cu ON cu.CurrencyId = c.CurrencyId
		WHERE c.contract_rootid IS NULL
			AND c.contract_Date >= _Start 
			AND c.contract_Date <= _End
		
		UNION ALL
		
		-- Рекурсивный уровень: дочерние документы
		SELECT 
			c.contract_id AS node_id,
			c.contract_rootid AS parent_id,
			c.contract_date,
			c.contract_number,
			c.contract_DocName,
			c.contract_BuyerId, 
			c.contract_BuyerName, 
			c.contract_SellerId, 
			c.contract_SellerName,
			c.DocumentType_Id, 
			dt.DocumentType_Code,
			dt.DocumentType_Name,
			dt.DocumentType_Form,
			dt.IsContract,
			c.CurrencyId,
			cu.Abbrev,
			c.sum, 
			c.amount, 
			c.sumvat,
			c.contract_consigneeId, 
			c.contract_consigneeName,
			c.contract_shipperId, 
			c.contract_shipperName,
			c.contract_data, 
			c.ProjectTypes,
			ct.tree_level + 1 AS tree_level,
			ct.root_id,
			ct.root_date,
			CONCAT(ct.path, '/', c.contract_id) AS path
		FROM contract_tree ct
		INNER JOIN hubtrade.v_contracts c ON c.contract_rootid = ct.node_id
		LEFT JOIN hubtrade.documenttypes dt ON c.DocumentType_Id = dt.DocumentType_Id
		LEFT JOIN global_db.rfr_currency cu ON cu.CurrencyId = c.CurrencyId
		WHERE ct.tree_level < 10
	),
	-- Определяем типы документов
	typed_tree AS (
		SELECT 
			ct.*,
			CASE 
				-- 1. frame_root: IsContract = false, корневой, есть дети
				WHEN ct.IsContract = 0 
					AND ct.tree_level = 0 
					AND EXISTS (SELECT 1 FROM contract_tree ct2 WHERE ct2.parent_id = ct.node_id)
				THEN 'frame_root'
				
				-- 2. first_contract: IsContract = true, есть дети (независимо от уровня)
				WHEN ct.IsContract = 1 
					AND EXISTS (SELECT 1 FROM contract_tree ct2 WHERE ct2.parent_id = ct.node_id)
				THEN 'first_contract'
				
				-- 3. agreement: есть родитель, который является first_contract
				WHEN ct.parent_id IS NOT NULL 
					AND EXISTS (
						SELECT 1 FROM contract_tree ct2 
						WHERE ct2.node_id = ct.parent_id 
							AND ct2.IsContract = 1
							AND EXISTS (SELECT 1 FROM contract_tree ct3 WHERE ct3.parent_id = ct2.node_id)
					)
				THEN 'agreement'
				
				-- 4. contract_without_agreements: нет детей
				WHEN NOT EXISTS (SELECT 1 FROM contract_tree ct2 WHERE ct2.parent_id = ct.node_id)
				THEN 'contract_without_agreements'
				
				-- 5. Если ничего не подошло
				ELSE 'contract_without_agreements'
			END AS node_type
		FROM contract_tree ct
	),
	-- Находим последнее допсоглашение (agreement) для каждого first_contract
	last_agreements AS (
		SELECT 
			td1.node_id AS first_contract_id,
			td1.root_id,
			td1.root_date,
			td1.parent_id AS first_parent_id,
			td1.contract_date AS first_contract_date,
			td1.contract_number AS first_contract_number,
			td1.contract_DocName AS first_contract_DocName,
			td1.contract_BuyerId AS first_BuyerId,
			td1.contract_BuyerName AS first_BuyerName,
			td1.contract_SellerId AS first_SellerId,
			td1.contract_SellerName AS first_SellerName,
			td1.DocumentType_Id AS first_DocumentType_Id,
			td1.DocumentType_Code AS first_DocumentType_Code,
			td1.DocumentType_Name AS first_DocumentType_Name,
			td1.DocumentType_Form AS first_DocumentType_Form,
			td1.IsContract AS first_IsContract,
			td1.CurrencyId AS first_CurrencyId,
			td1.Abbrev AS first_Abbrev,
			td1.sum AS first_sum,
			td1.amount AS first_amount,
			td1.sumvat AS first_sumvat,
			td1.contract_consigneeId AS first_consigneeId,
			td1.contract_consigneeName AS first_consigneeName,
			td1.contract_shipperId AS first_shipperId,
			td1.contract_shipperName AS first_shipperName,
			td1.contract_data AS first_contract_data,
			td1.ProjectTypes AS first_ProjectTypes,
			td1.path AS first_path,
			td1.tree_level AS first_tree_level,
			MAX(td2.contract_date) AS last_agreement_date,
			(SELECT td3.node_id 
			 FROM typed_tree td3 
			 WHERE td3.root_id = td1.root_id 
			   AND td3.node_type = 'agreement'
			   AND td3.parent_id = td1.node_id
			 ORDER BY td3.contract_date DESC, td3.node_id DESC 
			 LIMIT 1) AS last_agreement_id,
			-- Данные последнего допсоглашения для суммы
			(SELECT td3.sum 
			 FROM typed_tree td3 
			 WHERE td3.root_id = td1.root_id 
			   AND td3.node_type = 'agreement'
			   AND td3.parent_id = td1.node_id
			 ORDER BY td3.contract_date DESC, td3.node_id DESC 
			 LIMIT 1) AS last_agreement_sum,
			(SELECT td3.amount 
			 FROM typed_tree td3 
			 WHERE td3.root_id = td1.root_id 
			   AND td3.node_type = 'agreement'
			   AND td3.parent_id = td1.node_id
			 ORDER BY td3.contract_date DESC, td3.node_id DESC 
			 LIMIT 1) AS last_agreement_amount,
			(SELECT td3.sumvat 
			 FROM typed_tree td3 
			 WHERE td3.root_id = td1.root_id 
			   AND td3.node_type = 'agreement'
			   AND td3.parent_id = td1.node_id
			 ORDER BY td3.contract_date DESC, td3.node_id DESC 
			 LIMIT 1) AS last_agreement_sumvat
		FROM typed_tree td1
		INNER JOIN typed_tree td2 ON td1.root_id = td2.root_id
		where 1 = 1 
			and td1.node_type = 'first_contract'
			AND td2.node_type = 'agreement'
			AND td2.parent_id = td1.node_id
		GROUP BY td1.node_id, td1.root_id, td1.root_date,
			td1.parent_id,
			td1.contract_date, td1.contract_number,
			td1.contract_DocName,
			td1.contract_BuyerId, td1.contract_BuyerName,
			td1.contract_SellerId, td1.contract_SellerName,
			td1.DocumentType_Id, td1.DocumentType_Code,
			td1.DocumentType_Name, td1.DocumentType_Form,
			td1.IsContract, td1.CurrencyId, td1.Abbrev,
			td1.sum, td1.amount, td1.sumvat,
			td1.contract_consigneeId, td1.contract_consigneeName,
			td1.contract_shipperId, td1.contract_shipperName,
			td1.contract_data, td1.ProjectTypes,
			td1.path, td1.tree_level
	),
	expanded AS (
		-- 1. FRAME_ROOT - рамочные контракты
		SELECT 
			td.node_id * 1000 + 1 AS node_id,
			NULL AS parent_node_id,
			0 AS tree_level,
			td.root_id AS root_group_id,
			td.root_date,
			'frame_root' AS node_type,
			td.node_id AS contract_id,
			td.parent_id AS contract_rootid,
			td.contract_date,
			td.contract_number,
			td.contract_DocName,
			td.contract_BuyerId, 
			td.contract_BuyerName, 
			td.contract_SellerId, 
			td.contract_SellerName,
			td.DocumentType_Id,
			td.DocumentType_Code,
			td.DocumentType_Name,
			td.DocumentType_Form,
			td.IsContract,
			td.CurrencyId,
			td.Abbrev,
			td.sum, 
			td.amount, 
			td.sumvat,
			td.contract_consigneeId, 
			td.contract_consigneeName,
			td.contract_shipperId, 
			td.contract_shipperName,
			td.contract_data, 
			td.ProjectTypes,
			td.path,
			td.tree_level AS original_level,
			td.root_id AS sort_id,
			td.contract_date AS sort_date
		FROM typed_tree td
		WHERE 1 = 1 
			and td.node_type = 'frame_root'
--			AND _WithAgreement = 1
		
		UNION ALL
		
		-- 2. ROOT - последнее допсоглашение с данными first_contract
		SELECT 
			la.last_agreement_id * 1000 + 2 AS node_id,
			CASE 
				-- Если first_contract имеет родителя (рамочный контракт)
				WHEN la.first_parent_id IS NOT NULL 
					AND EXISTS (SELECT 1 FROM typed_tree td WHERE td.node_id = la.first_parent_id AND td.node_type = 'frame_root')
				THEN la.first_parent_id * 1000 + 1
				-- Если first_contract не имеет родителя (корневой)
				ELSE NULL
			END AS parent_node_id,
			1 AS tree_level,
			la.root_id AS root_group_id,
			la.root_date,
			'root' AS node_type,
			la.last_agreement_id AS contract_id,
			la.first_contract_id AS contract_rootid,
			la.first_contract_date AS contract_date,
			la.first_contract_number AS contract_number,
			la.first_contract_DocName AS contract_DocName,
			la.first_BuyerId AS contract_BuyerId,
			la.first_BuyerName AS contract_BuyerName,
			la.first_SellerId AS contract_SellerId,
			la.first_SellerName AS contract_SellerName,
			la.first_DocumentType_Id AS DocumentType_Id,
			la.first_DocumentType_Code AS DocumentType_Code,
			la.first_DocumentType_Name AS DocumentType_Name,
			la.first_DocumentType_Form AS DocumentType_Form,
			la.first_IsContract AS IsContract,
			la.first_CurrencyId AS CurrencyId,
			la.first_Abbrev AS Abbrev,
			-- Сумма из последнего допсоглашения
			la.last_agreement_sum AS sum,
			la.last_agreement_amount AS amount,
			la.last_agreement_sumvat AS sumvat,
			la.first_consigneeId AS contract_consigneeId,
			la.first_consigneeName AS contract_consigneeName,
			la.first_shipperId AS contract_shipperId,
			la.first_shipperName AS contract_shipperName,
			la.first_contract_data AS contract_data,
			la.first_ProjectTypes AS ProjectTypes,
			la.first_path AS path,
			la.first_tree_level AS original_level,
			la.root_id AS sort_id,
			la.last_agreement_date AS sort_date
		FROM last_agreements la
		WHERE 1 = 1
--			and _WithAgreement = 1
			AND la.last_agreement_id IS NOT NULL
		
		UNION ALL
		
		-- 3. AGREEMENT - все допсоглашения (tree_level = 2, как у first_contract)
		SELECT 
			td.node_id * 1000 + 3 AS node_id,
			la.last_agreement_id * 1000 + 2 AS parent_node_id,
			2 AS tree_level,  -- Исправлено: теперь 2, как у first_contract
			td.root_id AS root_group_id,
			td.root_date,
			'agreement' AS node_type,
			td.node_id AS contract_id,
			td.parent_id AS contract_rootid,
			td.contract_date,
			td.contract_number,
			td.contract_DocName,
			td.contract_BuyerId, 
			td.contract_BuyerName, 
			td.contract_SellerId, 
			td.contract_SellerName,
			td.DocumentType_Id,
			td.DocumentType_Code,
			td.DocumentType_Name,
			td.DocumentType_Form,
			td.IsContract,
			td.CurrencyId,
			td.Abbrev,
			td.sum, 
			td.amount, 
			td.sumvat,
			td.contract_consigneeId, 
			td.contract_consigneeName,
			td.contract_shipperId, 
			td.contract_shipperName,
			td.contract_data, 
			td.ProjectTypes,
			td.path,
			td.tree_level AS original_level,
			td.root_id AS sort_id,
			td.contract_date AS sort_date
		FROM typed_tree td
		INNER JOIN last_agreements la ON td.root_id = la.root_id AND td.parent_id = la.first_contract_id
		WHERE 1 = 1
			and td.node_type = 'agreement'
--			AND _WithAgreement = 1
		
		UNION ALL
		
		-- 4. FIRST_CONTRACT - самостоятельный контракт (tree_level = 2)
		SELECT 
			td.node_id * 1000 + 4 AS node_id,
			la.last_agreement_id * 1000 + 2 AS parent_node_id,
			2 AS tree_level,  -- Исправлено: теперь 2
			td.root_id AS root_group_id,
			td.root_date,
			'first_contract' AS node_type,
			td.node_id AS contract_id,
			td.parent_id AS contract_rootid,
			td.contract_date,
			td.contract_number,
			td.contract_DocName,
			td.contract_BuyerId, 
			td.contract_BuyerName, 
			td.contract_SellerId, 
			td.contract_SellerName,
			td.DocumentType_Id,
			td.DocumentType_Code,
			td.DocumentType_Name,
			td.DocumentType_Form,
			td.IsContract,
			td.CurrencyId,
			td.Abbrev,
			td.sum, 
			td.amount, 
			td.sumvat,
			td.contract_consigneeId, 
			td.contract_consigneeName,
			td.contract_shipperId, 
			td.contract_shipperName,
			td.contract_data, 
			td.ProjectTypes,
			td.path,
			td.tree_level AS original_level,
			td.root_id AS sort_id,
			td.contract_date AS sort_date
		FROM typed_tree td
		INNER JOIN last_agreements la ON td.node_id = la.first_contract_id
		WHERE 1 = 1
			and td.node_type = 'first_contract'
--			AND _WithAgreement = 1
		
		UNION ALL
		
		-- 5. CONTRACT_WITHOUT_AGREEMENTS - документы без детей
		SELECT 
			td.node_id * 1000 + 5 AS node_id,
			CASE 
				WHEN td.parent_id IS NOT NULL THEN td.parent_id * 1000 + 1
				ELSE NULL
			END AS parent_node_id,
			CASE 
				WHEN td.parent_id IS NOT NULL THEN 1
				ELSE 0
			END AS tree_level,
			td.root_id AS root_group_id,
			td.root_date,
			'contract_without_agreements' AS node_type,
			td.node_id AS contract_id,
			td.parent_id AS contract_rootid,
			td.contract_date,
			td.contract_number,
			td.contract_DocName,
			td.contract_BuyerId, 
			td.contract_BuyerName, 
			td.contract_SellerId, 
			td.contract_SellerName,
			td.DocumentType_Id,
			td.DocumentType_Code,
			td.DocumentType_Name,
			td.DocumentType_Form,
			td.IsContract,
			td.CurrencyId,
			td.Abbrev,
			td.sum, 
			td.amount, 
			td.sumvat,
			td.contract_consigneeId, 
			td.contract_consigneeName,
			td.contract_shipperId, 
			td.contract_shipperName,
			td.contract_data, 
			td.ProjectTypes,
			td.path,
			td.tree_level AS original_level,
			CASE 
				WHEN td.parent_id IS NOT NULL THEN td.parent_id
				ELSE td.node_id
			END AS sort_id,
			td.contract_date AS sort_date
		FROM typed_tree td
		where 1= 1
			and td.node_type = 'contract_without_agreements'
--			AND _WithAgreement = 1
	)
	SELECT 
		node_id,
		parent_node_id,
		tree_level,
		node_type,
		root_group_id,
		root_date,
		sort_id,
		sort_date,
		path,
		original_level,
		contract_id,
		contract_rootid,
		contract_date,
		contract_number,
		contract_DocName,
		contract_BuyerId, 
		contract_BuyerName, 
		contract_SellerId, 
		contract_SellerName,
		DocumentType_Id,
		DocumentType_Code,
		DocumentType_Name,
		DocumentType_Form,
		IsContract,
		CurrencyId,
		Abbrev,
		sum, 
		amount, 
		sumvat,
		contract_consigneeId, 
		contract_consigneeName,
		contract_shipperId, 
		contract_shipperName,
		contract_data, 
		ProjectTypes
	FROM expanded
	where 1 = 1
		and (_WithAgreement = 1 or node_type in ('contract_without_agreements', 'frame_root', 'root'))
		and (ifnull(_BuyerId, 0) = 0 or _BuyerId = contract_BuyerId)
		and (ifnull(_SellerId, 0) = 0 or _SellerId = contract_SellerId)
	ORDER BY 
		root_date DESC,
		sort_id,
		tree_level,
		sort_date DESC;
	
END$$
DELIMITER ;

-- ---------------------------------------------------------------------
-- 8. global_db.Location_Merge: незавершённые документы между складами — по реестру
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS global_db.Location_Merge;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Location_Merge`(
  IN p_main_id INT,     -- основной склад или место: остаётся
  IN p_ids     TEXT)    -- объединяемые с ним (через запятую): удаляются
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Объединение складов (тип 2) или мест хранения (тип 3) — необратимо.
--   * Объединять можно только записи одного типа: склад со складом,
--     место с местом; места — только внутри одного склада; место нельзя
--     объединить со своим предком или потомком.
--   * Склады нельзя объединить, пока между ними есть незавершённые
--     документы (статус не EXECUTED / REJECTED / CANCELLED).
--   * Вложенные места объединяемой записи переходят к основной. Если у
--     основной уже есть место с тем же наименованием или кратким
--     обозначением — объединение отклоняется со списком повторов
--     (сначала переименуйте или объедините эти места).
--   * Ссылки на объединяемую запись во всех таблицах (документы, остатки,
--     бухгалтерия и т.д.) переводятся на основную
--     (UpdatePlacesForeignKeys); строки точек остатков
--     wh_balance_register на одну дату по одному товару складываются.
--   * Объединяемая запись удаляется, пути пересчитываются.
-- Одна транзакция. Результат: строка основной записи.
-- Используется: LocationRepository.MergeAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids       TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');
  DECLARE v_type      INT DEFAULT NULL;
  DECLARE v_main_name VARCHAR(250);
  DECLARE v_main_ids  VARCHAR(1000);
  DECLARE v_msg       VARCHAR(2000);
  DECLARE v_id        INT;
  DECLARE v_done      INT DEFAULT FALSE;
  DECLARE cur CURSOR FOR
    SELECT DISTINCT j.id
      FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
     WHERE j.id <> p_main_id;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = TRUE;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  IF v_ids = '' OR v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указаны объединяемые склады или места';
  END IF;

  SELECT l.location_type, l.location_name, l.location_ids INTO v_type, v_main_name, v_main_ids
    FROM global_db.locations l
   WHERE l.location_id = p_main_id;

  IF v_type IS NULL OR v_type NOT IN (2, 3) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Основная запись должна быть складом или местом хранения';
  END IF;

  -- Объединяемые: есть, того же типа
  SELECT CONCAT('Не найдены записи: ', GROUP_CONCAT(j.id)) INTO v_msg
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    LEFT JOIN global_db.locations l ON l.location_id = j.id
   WHERE l.location_id IS NULL
  HAVING COUNT(*) > 0;
  IF v_msg IS NOT NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  SELECT CONCAT(IF(v_type = 2, 'Со складом можно объединить только склады: ', 'С местом можно объединить только места хранения: '),
                GROUP_CONCAT(CONCAT('«', l.location_name, '»') SEPARATOR ', ')) INTO v_msg
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN global_db.locations l ON l.location_id = j.id
   WHERE l.location_type <> v_type
  HAVING COUNT(*) > 0;
  IF v_msg IS NOT NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  IF v_type = 3 THEN
    -- Места: один склад, не предок и не потомок основного
    SELECT CONCAT('Объединять можно только места одного склада: ',
                  GROUP_CONCAT(CONCAT('«', l.location_name, '»') SEPARATOR ', ')) INTO v_msg
      FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
      JOIN global_db.locations l ON l.location_id = j.id
     WHERE NOT (global_db.Location__WarehouseId(l.location_ids) <=> global_db.Location__WarehouseId(v_main_ids))
    HAVING COUNT(*) > 0;
    IF v_msg IS NOT NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;

    SELECT CONCAT('Место нельзя объединить со своим предком или потомком: ',
                  GROUP_CONCAT(CONCAT('«', l.location_name, '»') SEPARATOR ', ')) INTO v_msg
      FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
      JOIN global_db.locations l ON l.location_id = j.id
     WHERE l.location_id <> p_main_id
       AND (FIND_IN_SET(p_main_id, l.location_ids) > 0 OR FIND_IN_SET(l.location_id, v_main_ids) > 0)
    HAVING COUNT(*) > 0;
    IF v_msg IS NOT NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
  ELSE
    -- Склады: нет незавершённых документов между ними
    SELECT CONCAT('Между складами есть незавершённые документы: ',
                  GROUP_CONCAT(CONCAT('№ ', IFNULL(d.Doc_Number, d.Doc_Id)) SEPARATOR ', '),
                  '. Исполните или отмените их') INTO v_msg
      FROM hubtrade.doc_registry d
      JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = d.DocumentStatus_Id
      JOIN JSON_TABLE(CONCAT('[', v_ids, ',', p_main_id, ']'), '$[*]' COLUMNS (id INT PATH '$')) a ON a.id = d.LocationFrom_Id
      JOIN JSON_TABLE(CONCAT('[', v_ids, ',', p_main_id, ']'), '$[*]' COLUMNS (id INT PATH '$')) b ON b.id = d.LocationTo_Id
     WHERE d.LocationFrom_Id <> d.LocationTo_Id
       AND s.DocumentStatus_Code NOT IN ('EXECUTED', 'REJECTED', 'CANCELLED')
    HAVING COUNT(*) > 0;
    IF v_msg IS NOT NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
  END IF;

  -- Повторы наименований и КО среди вложенных мест после переноса
  SELECT CONCAT('У «', v_main_name, '» после объединения будут повторы мест: ',
                GROUP_CONCAT(DISTINCT CONCAT('«', c.location_name, '» (', IFNULL(c.location_code, ''), ')') SEPARATOR ', '),
                '. Сначала переименуйте или объедините эти места') INTO v_msg
    FROM global_db.locations c
    JOIN global_db.locations o
      ON o.location_id <> c.location_id
     AND o.location_type = 3
     AND (o.location_name = c.location_name OR o.location_code = c.location_code)
     AND (o.location_ParentId = p_main_id
          OR o.location_ParentId IN (SELECT j.id FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
                                      WHERE j.id <> p_main_id))
   WHERE c.location_type = 3
     AND c.location_ParentId IN (SELECT j.id FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
                                  WHERE j.id <> p_main_id)
  HAVING COUNT(*) > 0;
  IF v_msg IS NOT NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  START TRANSACTION;

  SET v_done = FALSE;          -- проверки выше (SELECT … INTO без строк) взводят обработчик NOT FOUND
  OPEN cur;
  merge_loop: LOOP
    FETCH cur INTO v_id;
    IF v_done THEN
      LEAVE merge_loop;
    END IF;

    -- Вложенные места — к основной записи
    UPDATE global_db.locations
       SET location_ParentId = p_main_id
     WHERE location_ParentId = v_id;

    -- Точки остатков на одну дату по одному товару: складываем в строку основной
    UPDATE hubtrade.wh_balance_register m
      JOIN hubtrade.wh_balance_register x
        ON x.Location_Id = v_id
       AND x.MGoodGroupId = m.MGoodGroupId
       AND x.BalanceReg_DateTime = m.BalanceReg_DateTime
       SET m.BalanceReg_Qty = m.BalanceReg_Qty + x.BalanceReg_Qty,
           m.BalanceReg_Sum = m.BalanceReg_Sum + x.BalanceReg_Sum
     WHERE m.Location_Id = p_main_id;

    DELETE x
      FROM hubtrade.wh_balance_register x
      JOIN hubtrade.wh_balance_register m
        ON m.Location_Id = p_main_id
       AND m.MGoodGroupId = x.MGoodGroupId
       AND m.BalanceReg_DateTime = x.BalanceReg_DateTime
     WHERE x.Location_Id = v_id;

    -- Все ссылки (кроме дерева locations) — на основную запись
    CALL global_db.UpdatePlacesForeignKeys(p_main_id, v_id);

    DELETE FROM global_db.locations WHERE location_id = v_id;
  END LOOP;
  CLOSE cur;

  CALL global_db.Location__RebuildPaths(p_main_id);

  COMMIT;

  SELECT * FROM global_db.locations WHERE location_id = p_main_id;
END$$
DELIMITER ;

SET SESSION sql_mode = @old_mode;

-- ---------------------------------------------------------------------
-- Проверка
-- ---------------------------------------------------------------------
SELECT ROUTINE_SCHEMA, ROUTINE_TYPE, ROUTINE_NAME, SQL_MODE
  FROM information_schema.ROUTINES
 WHERE (ROUTINE_SCHEMA = 'hubtrade' AND (ROUTINE_NAME LIKE 'Doc%' OR ROUTINE_NAME LIKE 'WhDoc%' OR ROUTINE_NAME LIKE 'Contract%'))
    OR (ROUTINE_SCHEMA = 'global_db' AND ROUTINE_NAME = 'Location_Merge')
 ORDER BY ROUTINE_SCHEMA, ROUTINE_NAME;

SELECT 'старые процедуры статусов удалены' AS check_name, COUNT(*) AS must_be_0
  FROM information_schema.ROUTINES
 WHERE ROUTINE_SCHEMA = 'hubtrade'
   AND ROUTINE_NAME IN ('WhDoc_SetStatus', 'WhDoc_RevertStatus', 'WhDoc_GetStatus', 'WhDoc__ApplyStatus');
