-- 36. Складские документы: простая схема статусов.
--
--   * 6 базовых статусов (documentstatus_base) — общие для всех документов:
--     DRAFT 10, CONFIRMED 40, INPROCESS 50, EXECUTED 60, REJECTED 70, CANCELLED 80.
--     Краткое наименование — только из базы.
--   * Представление — тип документа со своей формой. Ордер-представление
--     (documenttypes.Base_Type_Id) показывает документы базового типа:
--     заявка и ордер — одна запись wh_documents.
--   * documenttype_status_names — полное наименование статуса в представлении
--     (нет строки — наименование из базы).
--   * documenttype_transitions — переходы представления; Is_System = 1 —
--     только для системы (синхронизация перемещения, позже — event).
--   * Текущий статус — в документе (Status_Code, Status_Date), история —
--     whdocument_status_history (только добавление).
--   * Одна операция — один переход: WhDoc_SetStatus.
--   * Перемещение: «Отгрузка на другой склад» (Order_TransferOut) при
--     подтверждении создаёт «Прием с другого склада» (Order_TransferIn,
--     Basis_Id = отгрузка) в CONFIRMED; исполнение/отклонение приемки
--     переносится на отгрузку; возврат отгрузки в черновик или отмена
--     отменяют приемку.
--
--   Все складские документы удаляются (тестовые данные).
--   Старая схема складских статусов удаляется: whdocument_status_marks,
--   documentstatus_actions, WhDoc_SetStatuses, WhDoc_GetStatusMarks, WhDoc__*.
--   Договоры остаются на старой схеме (documentstatuses, contract_status_marks).
--
--   ТРИГГЕРЫ trg_wh_documents_bd и trg_wh_document_lines_bd ссылаются на
--   wh_documents.DocumentStatus_Id, который здесь удаляется. Их новый текст —
--   в 36t_Wh_triggers.sql (запускает владелец триггеров после этого скрипта).

SET @ht_installer = 1;

-- =====================================================================
-- 1. Удаление складских документов и старой схемы
-- =====================================================================
UPDATE cwatis.wh_documents SET Request_Id = NULL, Basis_Id = NULL;
DELETE FROM cwatis.wh_document_lines;
DELETE FROM cwatis.wh_documents;

DROP PROCEDURE IF EXISTS cwatis.WhDoc_SetStatuses;
DROP PROCEDURE IF EXISTS cwatis.WhDoc_GetStatusMarks;
DROP PROCEDURE IF EXISTS cwatis.WhDoc_SetStatus;
DROP PROCEDURE IF EXISTS cwatis.WhDoc__StatusStep;
DROP PROCEDURE IF EXISTS cwatis.WhDoc__MoveToCode;
DROP PROCEDURE IF EXISTS cwatis.WhDoc__CreateLinked;
DROP PROCEDURE IF EXISTS cwatis.WhDoc__ApplyStatusActions;

DROP TABLE IF EXISTS cwatis.documentstatus_actions;
DROP TABLE IF EXISTS cwatis.whdocument_status_marks;

-- =====================================================================
-- 2. Базовые статусы
-- =====================================================================
INSERT INTO cwatis.documentstatus_base
       (DocumentStatus_Code, Parent_Code, DocumentStatus_Name, DocumentStatus_Short, DocumentStatus_Order)
VALUES ('INPROCESS', 'CONFIRMED', 'Исполняется', '*', 50);

UPDATE cwatis.documentstatus_base b
  JOIN (SELECT 'DRAFT' AS c, 'Черновик' AS n, NULL AS s, 10 AS o
        UNION ALL SELECT 'CONFIRMED', 'Подтвержден', '+', 40
        UNION ALL SELECT 'INPROCESS', 'Исполняется', '*', 50
        UNION ALL SELECT 'EXECUTED',  'Исполнен',    '⬛', 60
        UNION ALL SELECT 'REJECTED',  'Отклонен',    '-', 70
        UNION ALL SELECT 'CANCELLED', 'Отменен',     'x', 80) x ON x.c = b.DocumentStatus_Code
   SET b.DocumentStatus_Name  = x.n,
       b.DocumentStatus_Short = x.s,
       b.DocumentStatus_Order = x.o;

-- =====================================================================
-- 3. Типы: представления и перемещение
-- =====================================================================
ALTER TABLE cwatis.documenttypes
  ADD COLUMN Base_Type_Id INT NULL COMMENT 'Представление: документы и статусы базового типа, своя форма и переходы' AFTER ParentId,
  ADD KEY ix_documenttypes_base (Base_Type_Id),
  ADD CONSTRAINT fk_documenttypes_base FOREIGN KEY (Base_Type_Id)
      REFERENCES cwatis.documenttypes (DocumentType_Id);

UPDATE cwatis.documenttypes v
  JOIN (SELECT 'Order_Reserve' AS view_code, 'Request_Reserve' AS base_code
        UNION ALL SELECT 'Order_Output', 'Request_Shipment'
        UNION ALL SELECT 'Order_Input',  'Request_Input') x ON x.view_code = v.DocumentType_Code
  JOIN cwatis.documenttypes b ON b.DocumentType_Code = x.base_code
   SET v.Base_Type_Id = b.DocumentType_Id;

SET @wh_out = (SELECT DocumentType_Id FROM cwatis.documenttypes WHERE DocumentType_Code = 'WhOutgoing');
SET @wh_in  = (SELECT DocumentType_Id FROM cwatis.documenttypes WHERE DocumentType_Code = 'WhIncoming');
CALL cwatis.DocType_Create(@wh_out, 'Отгрузка на другой склад', 'Order_TransferOut', 'OrderTransferOutForm',
                           0, 0, 0, NULL, NULL, NULL, 0, 0, 0, NULL, NULL, @t_out);
CALL cwatis.DocType_Create(@wh_in,  'Прием с другого склада',   'Order_TransferIn',  'OrderTransferInForm',
                           0, 0, 0, NULL, NULL, NULL, 0, 0, 0, NULL, NULL, @t_in);

-- =====================================================================
-- 4. Наименования статусов в представлениях
-- =====================================================================
CREATE TABLE cwatis.documenttype_status_names (
  DocumentType_Id  INT          NOT NULL COMMENT 'Представление (тип документа)',
  Status_Code      VARCHAR(30)  NOT NULL COMMENT 'Базовый статус',
  Status_Name      VARCHAR(100) NOT NULL COMMENT 'Полное наименование статуса в представлении',
  PRIMARY KEY (DocumentType_Id, Status_Code),
  KEY ix_dtsn_code (Status_Code),
  CONSTRAINT fk_dtsn_type FOREIGN KEY (DocumentType_Id) REFERENCES cwatis.documenttypes (DocumentType_Id) ON DELETE CASCADE,
  CONSTRAINT fk_dtsn_code FOREIGN KEY (Status_Code) REFERENCES cwatis.documentstatus_base (DocumentStatus_Code) ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3
  COMMENT='Полное наименование статуса в представлении; нет строки — наименование из documentstatus_base';

INSERT INTO cwatis.documenttype_status_names (DocumentType_Id, Status_Code, Status_Name)
SELECT t.DocumentType_Id, x.code, x.name
  FROM cwatis.documenttypes t
  JOIN (
        SELECT 'Request_Reserve' AS type_code, 'DRAFT' AS code, 'Черновик' AS name
        UNION ALL SELECT 'Request_Reserve',   'CONFIRMED', 'Заказано'
        UNION ALL SELECT 'Request_Reserve',   'INPROCESS', 'Исполняется'
        UNION ALL SELECT 'Request_Reserve',   'EXECUTED',  'Забронировано'
        UNION ALL SELECT 'Request_Reserve',   'REJECTED',  'Отклонено'
        UNION ALL SELECT 'Request_Reserve',   'CANCELLED', 'Отменено'
        UNION ALL SELECT 'Order_Reserve',     'CONFIRMED', 'Заказано'
        UNION ALL SELECT 'Order_Reserve',     'INPROCESS', 'Исполняется'
        UNION ALL SELECT 'Order_Reserve',     'EXECUTED',  'Забронировано'
        UNION ALL SELECT 'Order_Reserve',     'REJECTED',  'Отклонено'
        UNION ALL SELECT 'Order_Reserve',     'CANCELLED', 'Отменено'
        UNION ALL SELECT 'Request_Shipment',  'DRAFT',     'Черновик'
        UNION ALL SELECT 'Request_Shipment',  'CONFIRMED', 'Подтверждено'
        UNION ALL SELECT 'Request_Shipment',  'INPROCESS', 'Исполняется'
        UNION ALL SELECT 'Request_Shipment',  'EXECUTED',  'Отгружено'
        UNION ALL SELECT 'Request_Shipment',  'REJECTED',  'Отклонено'
        UNION ALL SELECT 'Request_Shipment',  'CANCELLED', 'Отменен'
        UNION ALL SELECT 'Order_Output',      'CONFIRMED', 'Подтверждено'
        UNION ALL SELECT 'Order_Output',      'INPROCESS', 'Исполняется'
        UNION ALL SELECT 'Order_Output',      'EXECUTED',  'Отгружено'
        UNION ALL SELECT 'Order_Output',      'REJECTED',  'Отклонено'
        UNION ALL SELECT 'Order_Output',      'CANCELLED', 'Отменен'
        UNION ALL SELECT 'Request_Input',     'DRAFT',     'Черновик'
        UNION ALL SELECT 'Request_Input',     'CONFIRMED', 'Подтверждено'
        UNION ALL SELECT 'Request_Input',     'INPROCESS', 'Исполняется'
        UNION ALL SELECT 'Request_Input',     'EXECUTED',  'Исполнен'
        UNION ALL SELECT 'Request_Input',     'REJECTED',  'Отклонен'
        UNION ALL SELECT 'Request_Input',     'CANCELLED', 'Отменен'
        UNION ALL SELECT 'Order_Input',       'CONFIRMED', 'Подтверждено'
        UNION ALL SELECT 'Order_Input',       'INPROCESS', 'Исполняется'
        UNION ALL SELECT 'Order_Input',       'EXECUTED',  'Исполнен'
        UNION ALL SELECT 'Order_Input',       'REJECTED',  'Отклонен'
        UNION ALL SELECT 'Order_Input',       'CANCELLED', 'Отменен'
        UNION ALL SELECT 'Order_TransferOut', 'DRAFT',     'Черновик'
        UNION ALL SELECT 'Order_TransferOut', 'CONFIRMED', 'Отгружено'
        UNION ALL SELECT 'Order_TransferOut', 'INPROCESS', 'Исполняется'
        UNION ALL SELECT 'Order_TransferOut', 'EXECUTED',  'Принято'
        UNION ALL SELECT 'Order_TransferOut', 'REJECTED',  'Отклонен'
        UNION ALL SELECT 'Order_TransferOut', 'CANCELLED', 'Отменен'
        UNION ALL SELECT 'Order_TransferIn',  'CONFIRMED', 'Отгружено'
        UNION ALL SELECT 'Order_TransferIn',  'INPROCESS', 'Исполняется'
        UNION ALL SELECT 'Order_TransferIn',  'EXECUTED',  'Принято'
        UNION ALL SELECT 'Order_TransferIn',  'REJECTED',  'Отклонен'
        UNION ALL SELECT 'Order_TransferIn',  'CANCELLED', 'Отменен'
       ) x ON x.type_code = t.DocumentType_Code;

-- =====================================================================
-- 5. Переходы представлений
-- =====================================================================
CREATE TABLE cwatis.documenttype_transitions (
  DocumentType_Id  INT          NOT NULL COMMENT 'Представление (тип документа)',
  From_Code        VARCHAR(30)  NOT NULL COMMENT 'Из статуса',
  To_Code          VARCHAR(30)  NOT NULL COMMENT 'В статус',
  Is_System        TINYINT(1)   NOT NULL DEFAULT 0 COMMENT '1 — переход выполняет только система (в форме не показывается)',
  PRIMARY KEY (DocumentType_Id, From_Code, To_Code),
  KEY ix_dtt_from (From_Code),
  KEY ix_dtt_to (To_Code),
  CONSTRAINT fk_dtt_type FOREIGN KEY (DocumentType_Id) REFERENCES cwatis.documenttypes (DocumentType_Id) ON DELETE CASCADE,
  CONSTRAINT fk_dtt_from FOREIGN KEY (From_Code) REFERENCES cwatis.documentstatus_base (DocumentStatus_Code) ON UPDATE CASCADE,
  CONSTRAINT fk_dtt_to   FOREIGN KEY (To_Code)   REFERENCES cwatis.documentstatus_base (DocumentStatus_Code) ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3
  COMMENT='Разрешённые переходы статусов в представлении (тип документа)';

INSERT INTO cwatis.documenttype_transitions (DocumentType_Id, From_Code, To_Code, Is_System)
SELECT t.DocumentType_Id, x.f, x.t2, x.s
  FROM cwatis.documenttypes t
  JOIN (
        -- заявка (менеджер)
        SELECT 'Request_Reserve' AS type_code, 'DRAFT' AS f, 'CONFIRMED' AS t2, 0 AS s
        UNION ALL SELECT 'Request_Reserve',   'CONFIRMED', 'DRAFT',     0
        UNION ALL SELECT 'Request_Reserve',   'CONFIRMED', 'CANCELLED', 0
        UNION ALL SELECT 'Request_Reserve',   'EXECUTED',  'CANCELLED', 0
        UNION ALL SELECT 'Request_Reserve',   'REJECTED',  'DRAFT',     0
        UNION ALL SELECT 'Request_Reserve',   'REJECTED',  'CANCELLED', 0
        UNION ALL SELECT 'Request_Shipment',  'DRAFT',     'CONFIRMED', 0
        UNION ALL SELECT 'Request_Shipment',  'CONFIRMED', 'DRAFT',     0
        UNION ALL SELECT 'Request_Shipment',  'CONFIRMED', 'CANCELLED', 0
        UNION ALL SELECT 'Request_Shipment',  'REJECTED',  'DRAFT',     0
        UNION ALL SELECT 'Request_Shipment',  'REJECTED',  'CANCELLED', 0
        UNION ALL SELECT 'Request_Input',     'DRAFT',     'CONFIRMED', 0
        UNION ALL SELECT 'Request_Input',     'CONFIRMED', 'DRAFT',     0
        UNION ALL SELECT 'Request_Input',     'CONFIRMED', 'CANCELLED', 0
        UNION ALL SELECT 'Request_Input',     'REJECTED',  'DRAFT',     0
        UNION ALL SELECT 'Request_Input',     'REJECTED',  'CANCELLED', 0
        -- ордер (кладовщик)
        UNION ALL SELECT 'Order_Reserve',     'CONFIRMED', 'EXECUTED',  0
        UNION ALL SELECT 'Order_Reserve',     'CONFIRMED', 'REJECTED',  0
        UNION ALL SELECT 'Order_Output',      'CONFIRMED', 'EXECUTED',  0
        UNION ALL SELECT 'Order_Output',      'CONFIRMED', 'REJECTED',  0
        UNION ALL SELECT 'Order_Input',       'CONFIRMED', 'EXECUTED',  0
        UNION ALL SELECT 'Order_Input',       'CONFIRMED', 'REJECTED',  0
        -- перемещение: отгрузка (кладовщик 1)
        UNION ALL SELECT 'Order_TransferOut', 'DRAFT',     'CONFIRMED', 0
        UNION ALL SELECT 'Order_TransferOut', 'CONFIRMED', 'DRAFT',     0
        UNION ALL SELECT 'Order_TransferOut', 'CONFIRMED', 'CANCELLED', 0
        UNION ALL SELECT 'Order_TransferOut', 'REJECTED',  'DRAFT',     0
        UNION ALL SELECT 'Order_TransferOut', 'REJECTED',  'CANCELLED', 0
        UNION ALL SELECT 'Order_TransferOut', 'CONFIRMED', 'EXECUTED',  1
        UNION ALL SELECT 'Order_TransferOut', 'CONFIRMED', 'REJECTED',  1
        -- перемещение: приемка (кладовщик 2)
        UNION ALL SELECT 'Order_TransferIn',  'CONFIRMED', 'EXECUTED',  0
        UNION ALL SELECT 'Order_TransferIn',  'CONFIRMED', 'REJECTED',  0
        UNION ALL SELECT 'Order_TransferIn',  'CONFIRMED', 'CANCELLED', 1
       ) x ON x.type_code = t.DocumentType_Code;

-- =====================================================================
-- 6. Документ: текущий статус, «через кого», история
-- =====================================================================
ALTER TABLE cwatis.wh_documents
  DROP FOREIGN KEY fk_whdoc_status;

ALTER TABLE cwatis.wh_documents
  DROP COLUMN DocumentStatus_Id,
  ADD COLUMN Status_Code VARCHAR(30) NOT NULL DEFAULT 'DRAFT' COMMENT 'Текущий статус (documentstatus_base)' AFTER DocumentType_Id,
  ADD COLUMN Status_Date DATETIME NULL COMMENT 'Дата текущего статуса' AFTER Status_Code,
  ADD COLUMN ViaContragent_Id INT NULL COMMENT 'Через кого (физлицо, global_db.m_subject)' AFTER ContragentTo_Id,
  ADD KEY ix_whdoc_status (Status_Code),
  ADD KEY ix_whdoc_via (ViaContragent_Id),
  ADD CONSTRAINT fk_whdoc_status_code FOREIGN KEY (Status_Code) REFERENCES cwatis.documentstatus_base (DocumentStatus_Code) ON UPDATE CASCADE,
  ADD CONSTRAINT fk_whdoc_via FOREIGN KEY (ViaContragent_Id) REFERENCES global_db.m_subject (ID_M_SUBJ);

CREATE TABLE cwatis.whdocument_status_history (
  History_Id     INT          NOT NULL AUTO_INCREMENT,
  WhDocument_Id  INT          NOT NULL COMMENT 'Документ',
  View_Type_Id   INT          NULL     COMMENT 'Представление, из которого изменён статус',
  From_Code      VARCHAR(30)  NULL     COMMENT 'Из статуса; NULL — создание документа',
  To_Code        VARCHAR(30)  NOT NULL COMMENT 'В статус',
  Status_Date    DATETIME     NOT NULL COMMENT 'Дата статуса (вводит пользователь)',
  Reason         TEXT         NULL     COMMENT 'Причина (обязательна для REJECTED)',
  Is_System      TINYINT(1)   NOT NULL DEFAULT 0 COMMENT '1 — изменено системой',
  create_at      DATETIME     NOT NULL COMMENT 'Когда записано',
  create_by      VARCHAR(50)  NULL     COMMENT 'Кто: аббревиатура',
  create_userid  INT          NULL     COMMENT 'Кто (refers.m_user)',
  PRIMARY KEY (History_Id),
  KEY ix_wsh_doc (WhDocument_Id, History_Id),
  KEY ix_wsh_view (View_Type_Id),
  KEY ix_wsh_from (From_Code),
  KEY ix_wsh_to (To_Code),
  KEY ix_wsh_user (create_userid),
  CONSTRAINT fk_wsh_doc  FOREIGN KEY (WhDocument_Id) REFERENCES cwatis.wh_documents (WhDocument_Id) ON DELETE CASCADE,
  CONSTRAINT fk_wsh_view FOREIGN KEY (View_Type_Id)  REFERENCES cwatis.documenttypes (DocumentType_Id) ON DELETE SET NULL,
  CONSTRAINT fk_wsh_from FOREIGN KEY (From_Code)     REFERENCES cwatis.documentstatus_base (DocumentStatus_Code) ON UPDATE CASCADE,
  CONSTRAINT fk_wsh_to   FOREIGN KEY (To_Code)       REFERENCES cwatis.documentstatus_base (DocumentStatus_Code) ON UPDATE CASCADE,
  CONSTRAINT fk_wsh_user FOREIGN KEY (create_userid) REFERENCES refers.m_user (UserId) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3
  COMMENT='История статусов складского документа (только добавление)';

-- =====================================================================
-- 7. Процедуры документа и строк
-- =====================================================================
DROP PROCEDURE IF EXISTS cwatis.WhDoc_Create;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc_Create`(
  IN  p_type_id            INT,
  IN  p_number             VARCHAR(50),
  IN  p_date               DATE,
  IN  p_date_operation     DATETIME,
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
-- Создание заголовка складского документа в статусе DRAFT
-- (с первой строкой истории статусов).
--   * Тип должен иметь форму (DocumentType_Form) и не быть представлением
--     (Base_Type_Id): ордер-представление показывает документы базового типа.
--   * Если у типа заданы переходы, среди них должен быть переход пользователя
--     из DRAFT: иначе документы типа создаёт только система
--     (например, «Прием с другого склада»).
--   * Заявка (p_request_id) должна быть документом типа 'Request_%'.
--     Если контракт не указан, он берётся из заявки.
--   * 0 в ссылках считается NULL.
--   * Своей транзакции нет: строки пишет репозиторий в той же транзакции.
-- Результат: p_id — Id нового документа.
-- Используется: WhDocumentRepository.CreateAsync
-- ---------------------------------------------------------------------
  DECLARE v_request_id  INT DEFAULT NULLIF(p_request_id, 0);
  DECLARE v_contract_id INT DEFAULT NULLIF(p_contract_id, 0);

  IF p_date IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указана дата документа';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM cwatis.documenttypes t
                  WHERE t.DocumentType_Id = p_type_id
                    AND IFNULL(TRIM(t.DocumentType_Form), '') <> '') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Для типа документа не указана форма: создать документ этого типа нельзя';
  END IF;

  IF EXISTS (SELECT 1 FROM cwatis.documenttypes t
              WHERE t.DocumentType_Id = p_type_id AND t.Base_Type_Id IS NOT NULL) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ создаётся в заявке, а не в ордере';
  END IF;

  IF EXISTS (SELECT 1 FROM cwatis.documenttype_transitions x WHERE x.DocumentType_Id = p_type_id)
     AND NOT EXISTS (SELECT 1 FROM cwatis.documenttype_transitions x
                      WHERE x.DocumentType_Id = p_type_id AND x.From_Code = 'DRAFT' AND x.Is_System = 0) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документы этого типа создаёт система';
  END IF;

  CALL cwatis.WhDoc__CheckRequest(v_request_id);

  IF v_contract_id IS NULL AND v_request_id IS NOT NULL THEN
    SELECT r.Contract_Id INTO v_contract_id
      FROM cwatis.wh_documents r
     WHERE r.WhDocument_Id = v_request_id;
  END IF;

  INSERT INTO cwatis.wh_documents
         (DocumentType_Id, Status_Code, Status_Date, WhDocument_Number, WhDocument_Date,
          WhDocument_DateOperation, ContragentFrom_Id, ContragentTo_Id, ViaContragent_Id,
          LocationFrom_Id, LocationTo_Id, IsOwnTransfer, Contract_Id, Request_Id,
          Basis_Id, CurrencyId, WhDocument_Comment,
          create_at, create_by, create_userid)
  VALUES (p_type_id, 'DRAFT', NOW(), NULLIF(TRIM(p_number), ''), p_date,
          p_date_operation, NULLIF(p_contragent_from_id, 0), NULLIF(p_contragent_to_id, 0), NULLIF(p_via_contragent_id, 0),
          NULLIF(p_location_from_id, 0), NULLIF(p_location_to_id, 0), IFNULL(p_is_own_transfer, 0),
          v_contract_id, v_request_id,
          NULLIF(p_basis_id, 0), NULLIF(p_currency_id, 0), NULLIF(p_comment, ''),
          NOW(), p_user_by, NULLIF(p_user_id, 0));

  SET p_id = LAST_INSERT_ID();

  INSERT INTO cwatis.whdocument_status_history
         (WhDocument_Id, View_Type_Id, From_Code, To_Code, Status_Date, Is_System, create_at, create_by, create_userid)
  VALUES (p_id, p_type_id, NULL, 'DRAFT', NOW(), 0, NOW(), p_user_by, NULLIF(p_user_id, 0));
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS cwatis.WhDoc_Update;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc_Update`(
  IN p_id                 INT,
  IN p_mask               TEXT,
  IN p_number             VARCHAR(50),
  IN p_date               DATE,
  IN p_date_operation     DATETIME,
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
--     number, date, date_operation, contragent_from, contragent_to,
--     via_contragent, location_from, location_to, is_own_transfer, contract,
--     request, basis, currency, comment.
--   Пустая маска: поля не меняются, только проверка статуса и отметка
--   об изменении (так вызывается при замене строк).
--   * Изменять можно только документ в статусе DRAFT. Исключение —
--     via_contragent («через кого»): его можно менять и в CONFIRMED
--     (кладовщик указывает при исполнении ордера).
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

  SELECT 1, d.Status_Code INTO v_found, v_code
    FROM cwatis.wh_documents d
   WHERE d.WhDocument_Id = p_id
     FOR UPDATE;

  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;

  SET v_only_via = (v_mask = 'via_contragent');
  IF NOT (v_code = 'DRAFT' OR (v_only_via AND v_code = 'CONFIRMED')) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Изменять можно только документ в статусе DRAFT';
  END IF;
  IF FIND_IN_SET('date', v_mask) AND p_date IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указана дата документа';
  END IF;
  IF FIND_IN_SET('request', v_mask) THEN
    CALL cwatis.WhDoc__CheckRequest(NULLIF(p_request_id, 0));
  END IF;

  UPDATE cwatis.wh_documents d
     SET d.WhDocument_Number        = IF(FIND_IN_SET('number', v_mask),          NULLIF(TRIM(p_number), ''),       d.WhDocument_Number),
         d.WhDocument_Date          = IF(FIND_IN_SET('date', v_mask),            p_date,                           d.WhDocument_Date),
         d.WhDocument_DateOperation = IF(FIND_IN_SET('date_operation', v_mask),  p_date_operation,                 d.WhDocument_DateOperation),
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

  -- контракт из заявки, если своего нет
  UPDATE cwatis.wh_documents d
    JOIN cwatis.wh_documents r ON r.WhDocument_Id = d.Request_Id
     SET d.Contract_Id = r.Contract_Id
   WHERE d.WhDocument_Id = p_id
     AND d.Contract_Id IS NULL
     AND r.Contract_Id IS NOT NULL;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS cwatis.WhDoc_Delete;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc_Delete`(
  IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление складских документов по списку Id одним запросом.
--   p_ids — Id через запятую: '12,15,20'.
--   * Удаляются только документы в статусе DRAFT (условие в WHERE).
--   * Документ, на который ссылается другой документ (заявка, основание),
--     не удаляется: его пропускает DELETE IGNORE (внешний ключ).
--     ORDER BY Id DESC: ссылающийся документ удаляется раньше основания.
--   * Строки и история статусов удаляются каскадом.
--   * Id, которых нет в базе, считаются удалёнными.
-- Результат: WhDocument_Id неудалённых документов.
-- Используется: WhDocumentRepository.DeleteIdsAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id документов';
  END IF;

  IF v_ids <> '' THEN
    DELETE IGNORE FROM cwatis.wh_documents
     WHERE WhDocument_Id IN (
             SELECT j.id
               FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j)
       AND Status_Code = 'DRAFT'
     ORDER BY WhDocument_Id DESC;
  END IF;

  SELECT d.WhDocument_Id
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN cwatis.wh_documents d ON d.WhDocument_Id = j.id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS cwatis.WhDocLine_Create;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDocLine_Create`(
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
  IN  p_user_id     INT,
  IN  p_user_by     VARCHAR(50),
  OUT p_id          INT)
begin
-- ---------------------------------------------------------------------
-- Добавление одной строки складского документа.
--   * Добавлять можно только в документ в статусе DRAFT.
--   * p_order — номер строки, уникален в документе. 0 или NULL —
--     следующий после последнего.
--   * Единица измерения берётся ТОЛЬКО из товара (rfr_goods_tree.UnitId);
--     p_unit_id оставлен для совместимости и не используется.
--   * Суммы приходят готовыми из клиента и не пересчитываются.
--   * Своей транзакции нет: вызывается в транзакции репозитория.
-- Результат: p_id — Id новой строки.
-- Используется: WhDocumentRepository.CreateAsync, AddLinesAsync
-- ---------------------------------------------------------------------
  DECLARE v_code  VARCHAR(30);
  DECLARE v_found INT DEFAULT 0;
  DECLARE v_order INT DEFAULT NULLIF(p_order, 0);
  DECLARE v_good  INT DEFAULT 0;
  DECLARE v_unit  INT DEFAULT NULL;

  SELECT 1, d.Status_Code INTO v_found, v_code
    FROM cwatis.wh_documents d
   WHERE d.WhDocument_Id = p_document_id;

  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;
  IF NOT (v_code <=> 'DRAFT') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Изменять строки можно только у документа в статусе DRAFT';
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

  IF v_order IS NULL THEN
    SELECT IFNULL(MAX(l.WhDocLine_Order), 0) + 1 INTO v_order
      FROM cwatis.wh_document_lines l
     WHERE l.WhDocument_Id = p_document_id;
  ELSEIF EXISTS (SELECT 1 FROM cwatis.wh_document_lines l
                  WHERE l.WhDocument_Id = p_document_id AND l.WhDocLine_Order = v_order) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Строка с таким номером уже есть в документе';
  END IF;

  INSERT INTO cwatis.wh_document_lines
         (WhDocument_Id, WhDocLine_Order, MGoodGroupId, WhDocLine_Name, UnitId,
          WhDocLine_Qty, WhDocLine_Price, WhDocLine_Amount, WhDocLine_VatPrc,
          WhDocLine_SumVat, WhDocLine_Sum, WhDocLine_Comment,
          create_at, create_by, create_userid)
  VALUES (p_document_id, v_order, p_good_id, NULLIF(p_name, ''), v_unit,
          IFNULL(p_qty, 0), p_price, p_amount, p_vat_prc,
          p_sum_vat, p_sum, NULLIF(p_comment, ''),
          NOW(), p_user_by, NULLIF(p_user_id, 0));

  SET p_id = LAST_INSERT_ID();
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS cwatis.WhDocLine_Update;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDocLine_Update`(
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
  IN p_user_id INT,
  IN p_user_by VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Изменение одной строки складского документа.
--   p_mask — изменяемые поля через запятую, имена как в proto WhDocumentLine:
--     order, name, quantity, price, amount, vat_prc, sum_vat, sum, comment.
--   * Товар и единица измерения не меняются (единица — только из товара).
--   * Изменять можно только строки документа в статусе DRAFT.
--   * order — номер строки, уникален в документе.
--   * Суммы приходят готовыми из клиента и не пересчитываются.
--   * Своей транзакции нет: вызывается в транзакции репозитория.
-- Используется: WhDocumentRepository.UpdateLineAsync
-- ---------------------------------------------------------------------
  DECLARE v_mask  TEXT DEFAULT REPLACE(IFNULL(p_mask, ''), ' ', '');
  DECLARE v_found INT DEFAULT 0;
  DECLARE v_doc   INT;
  DECLARE v_code  VARCHAR(30);

  SELECT 1, l.WhDocument_Id, d.Status_Code INTO v_found, v_doc, v_code
    FROM cwatis.wh_document_lines l
    JOIN cwatis.wh_documents d ON d.WhDocument_Id = l.WhDocument_Id
   WHERE l.WhDocLine_Id = p_id
     FOR UPDATE;

  IF v_found = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Строка документа не найдена';
  END IF;
  IF NOT (v_code <=> 'DRAFT') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Изменять строки можно только у документа в статусе DRAFT';
  END IF;
  IF FIND_IN_SET('order', v_mask) THEN
    IF NULLIF(p_order, 0) IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Не указан номер строки';
    END IF;
    IF EXISTS (SELECT 1 FROM cwatis.wh_document_lines l
                WHERE l.WhDocument_Id = v_doc AND l.WhDocLine_Order = p_order AND l.WhDocLine_Id <> p_id) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Строка с таким номером уже есть в документе';
    END IF;
  END IF;

  UPDATE cwatis.wh_document_lines l
     SET l.WhDocLine_Order   = IF(FIND_IN_SET('order', v_mask),    p_order,                 l.WhDocLine_Order),
         l.WhDocLine_Name    = IF(FIND_IN_SET('name', v_mask),     NULLIF(TRIM(p_name), ''), l.WhDocLine_Name),
         l.WhDocLine_Qty     = IF(FIND_IN_SET('quantity', v_mask), IFNULL(p_qty, 0),        l.WhDocLine_Qty),
         l.WhDocLine_Price   = IF(FIND_IN_SET('price', v_mask),    p_price,                 l.WhDocLine_Price),
         l.WhDocLine_Amount  = IF(FIND_IN_SET('amount', v_mask),   p_amount,                l.WhDocLine_Amount),
         l.WhDocLine_VatPrc  = IF(FIND_IN_SET('vat_prc', v_mask),  p_vat_prc,               l.WhDocLine_VatPrc),
         l.WhDocLine_SumVat  = IF(FIND_IN_SET('sum_vat', v_mask),  p_sum_vat,               l.WhDocLine_SumVat),
         l.WhDocLine_Sum     = IF(FIND_IN_SET('sum', v_mask),      p_sum,                   l.WhDocLine_Sum),
         l.WhDocLine_Comment = IF(FIND_IN_SET('comment', v_mask),  NULLIF(p_comment, ''),   l.WhDocLine_Comment),
         l.update_at     = NOW(),
         l.update_by     = p_user_by,
         l.update_userid = NULLIF(p_user_id, 0)
   WHERE l.WhDocLine_Id = p_id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS cwatis.WhDocLine_Delete;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDocLine_Delete`(
  IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление строк складских документов по списку Id одним запросом.
--   p_ids — Id через запятую: '101,102'.
--   * Удаляются только строки документов в статусе DRAFT (условие в WHERE).
--   * Своей транзакции нет: вызывается внутри транзакции репозитория.
--   * Id, которых нет в базе, считаются удалёнными.
-- Результат: WhDocLine_Id неудалённых строк.
-- Используется: WhDocumentRepository.DeleteLinesAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id строк документа';
  END IF;

  IF v_ids <> '' THEN
    DELETE IGNORE FROM cwatis.wh_document_lines
     WHERE WhDocLine_Id IN (
             SELECT j.id
               FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j)
       AND WhDocument_Id IN (
             SELECT d.WhDocument_Id
               FROM cwatis.wh_documents d
              WHERE d.Status_Code = 'DRAFT');
  END IF;

  SELECT l.WhDocLine_Id
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN cwatis.wh_document_lines l ON l.WhDocLine_Id = j.id;
END$$
DELIMITER ;

-- =====================================================================
-- 8. Статусы
-- =====================================================================
DROP PROCEDURE IF EXISTS cwatis.WhDoc__ApplyStatus;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc__ApplyStatus`(
  IN p_id        INT,
  IN p_view_id   INT,
  IN p_to_code   VARCHAR(30),
  IN p_date      DATETIME,
  IN p_reason    TEXT,
  IN p_is_system TINYINT,
  IN p_user_id   INT,
  IN p_user_by   VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Служебная: один переход статуса складского документа, без синхронизации.
--   p_view_id — представление (тип документа или его ордер-представление);
--     0/NULL — тип документа.
--   * Переход должен быть в documenttype_transitions представления;
--     системный (Is_System = 1) — только при p_is_system = 1.
--   * Дата: NULL — сейчас; не позже текущего момента и не раньше даты
--     текущего статуса.
--   * REJECTED от пользователя — причина обязательна.
--   * Пишет статус в документ и строку истории.
--   * Своей транзакции нет.
-- Используется: WhDoc_SetStatus
-- ---------------------------------------------------------------------
  DECLARE v_type_id   INT;
  DECLARE v_view_id   INT;
  DECLARE v_view_base INT;
  DECLARE v_from      VARCHAR(30);
  DECLARE v_from_date DATETIME;
  DECLARE v_date      DATETIME DEFAULT IFNULL(p_date, NOW());
  DECLARE v_from_name VARCHAR(100);
  DECLARE v_to_name   VARCHAR(100);
  DECLARE v_msg       VARCHAR(255);

  SELECT d.DocumentType_Id, d.Status_Code, d.Status_Date INTO v_type_id, v_from, v_from_date
    FROM cwatis.wh_documents d
   WHERE d.WhDocument_Id = p_id
     FOR UPDATE;

  IF v_type_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;

  SET v_view_id = IFNULL(NULLIF(p_view_id, 0), v_type_id);
  IF v_view_id <> v_type_id THEN
    SELECT t.Base_Type_Id INTO v_view_base
      FROM cwatis.documenttypes t WHERE t.DocumentType_Id = v_view_id;
    IF NOT (v_view_base <=> v_type_id) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Представление не относится к типу документа';
    END IF;
  END IF;

  SELECT IFNULL(n.Status_Name, b.DocumentStatus_Name) INTO v_to_name
    FROM cwatis.documentstatus_base b
    LEFT JOIN cwatis.documenttype_status_names n
      ON n.DocumentType_Id = v_view_id AND n.Status_Code = b.DocumentStatus_Code
   WHERE b.DocumentStatus_Code = p_to_code;

  IF v_to_name IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неизвестный статус';
  END IF;

  IF p_to_code = v_from THEN
    SET v_msg = CONCAT('Документ уже в статусе «', v_to_name, '»');
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  IF NOT EXISTS (SELECT 1 FROM cwatis.documenttype_transitions x
                  WHERE x.DocumentType_Id = v_view_id
                    AND x.From_Code = v_from
                    AND x.To_Code = p_to_code
                    AND (x.Is_System = 0 OR p_is_system = 1)) THEN
    SELECT IFNULL(n.Status_Name, b.DocumentStatus_Name) INTO v_from_name
      FROM cwatis.documentstatus_base b
      LEFT JOIN cwatis.documenttype_status_names n
        ON n.DocumentType_Id = v_view_id AND n.Status_Code = b.DocumentStatus_Code
     WHERE b.DocumentStatus_Code = v_from;
    SET v_msg = CONCAT('Переход из статуса «', IFNULL(v_from_name, v_from), '» в «', v_to_name, '» не разрешён');
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  IF v_date > NOW() THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Дата статуса позже текущего момента';
  END IF;
  IF v_date < v_from_date THEN
    SET v_msg = CONCAT('Дата статуса раньше даты текущего статуса (', DATE_FORMAT(v_from_date, '%d.%m.%Y %H:%i'), ')');
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;
  IF p_to_code = 'REJECTED' AND p_is_system = 0 AND IFNULL(TRIM(p_reason), '') = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите причину отклонения';
  END IF;

  UPDATE cwatis.wh_documents d
     SET d.Status_Code   = p_to_code,
         d.Status_Date   = v_date,
         d.update_at     = NOW(),
         d.update_by     = p_user_by,
         d.update_userid = NULLIF(p_user_id, 0)
   WHERE d.WhDocument_Id = p_id;

  INSERT INTO cwatis.whdocument_status_history
         (WhDocument_Id, View_Type_Id, From_Code, To_Code, Status_Date, Reason, Is_System,
          create_at, create_by, create_userid)
  VALUES (p_id, v_view_id, v_from, p_to_code, v_date, NULLIF(TRIM(p_reason), ''), IFNULL(p_is_system, 0),
          NOW(), p_user_by, NULLIF(p_user_id, 0));
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS cwatis.WhDoc__CreateTransferIn;

DELIMITER $$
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
--   * Копия шапки и строк, Basis_Id = отгрузка, сразу в CONFIRMED с датой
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
          WhDocLine_SumVat, WhDocLine_Sum, WhDocLine_Comment,
          create_at, create_by, create_userid)
  SELECT p_id, l.WhDocLine_Order, l.MGoodGroupId, l.WhDocLine_Name, l.UnitId,
         l.WhDocLine_Qty, l.WhDocLine_Price, l.WhDocLine_Amount, l.WhDocLine_VatPrc,
         l.WhDocLine_SumVat, l.WhDocLine_Sum, l.WhDocLine_Comment,
         NOW(), p_user_by, NULLIF(p_user_id, 0)
    FROM cwatis.wh_document_lines l
   WHERE l.WhDocument_Id = p_out_id
   ORDER BY l.WhDocLine_Order, l.WhDocLine_Id;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS cwatis.WhDoc_SetStatus;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc_SetStatus`(
  IN p_id            INT,
  IN p_view_id       INT,
  IN p_expected_code VARCHAR(30),
  IN p_to_code       VARCHAR(30),
  IN p_date          DATETIME,
  IN p_reason        TEXT,
  IN p_user_id       INT,
  IN p_user_by       VARCHAR(50))
begin
-- ---------------------------------------------------------------------
-- Перевод складского документа в другой статус пользователем
-- (одна операция — один переход).
--   p_view_id       — представление, из формы которого меняется статус.
--   p_expected_code — статус, который видел пользователь; на сервере
--                     другой — ошибка, ничего не пишется.
--   Проверки и запись — WhDoc__ApplyStatus. Затем перемещение:
--   * «Отгрузка на другой склад» → CONFIRMED: создаётся «Прием с другого
--     склада» в CONFIRMED (WhDoc__CreateTransferIn);
--   * «Отгрузка на другой склад» из CONFIRMED → DRAFT / CANCELLED:
--     ожидающая приемка → CANCELLED (системой);
--   * «Прием с другого склада» → EXECUTED / REJECTED: отгрузка-основание
--     → тот же статус (системой, с той же датой и причиной).
--   * Своей транзакции нет: вызывается в транзакции репозитория.
-- Используется: WhDocumentRepository.SetStatusAsync
-- ---------------------------------------------------------------------
  DECLARE v_code      VARCHAR(30);
  DECLARE v_type_code VARCHAR(100);
  DECLARE v_basis_id  INT;
  DECLARE v_date      DATETIME;
  DECLARE v_in_id     INT;
  DECLARE v_in_type   INT;

  SELECT d.Status_Code, t.DocumentType_Code, d.Basis_Id INTO v_code, v_type_code, v_basis_id
    FROM cwatis.wh_documents d
    JOIN cwatis.documenttypes t ON t.DocumentType_Id = d.DocumentType_Id
   WHERE d.WhDocument_Id = p_id
     FOR UPDATE;

  IF v_code IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;
  IF NOT (v_code <=> p_expected_code) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус документа изменён другим пользователем. Обновите данные';
  END IF;

  CALL cwatis.WhDoc__ApplyStatus(p_id, p_view_id, p_to_code, p_date, p_reason, 0, p_user_id, p_user_by);

  SELECT d.Status_Date INTO v_date FROM cwatis.wh_documents d WHERE d.WhDocument_Id = p_id;

  IF v_type_code = 'Order_TransferOut' THEN
    IF p_to_code = 'CONFIRMED' THEN
      CALL cwatis.WhDoc__CreateTransferIn(p_id, v_date, p_user_id, p_user_by, v_in_id);
    ELSEIF v_code = 'CONFIRMED' AND p_to_code IN ('DRAFT', 'CANCELLED') THEN
      SELECT t.DocumentType_Id INTO v_in_type
        FROM cwatis.documenttypes t WHERE t.DocumentType_Code = 'Order_TransferIn';
      SELECT MIN(d.WhDocument_Id) INTO v_in_id
        FROM cwatis.wh_documents d
       WHERE d.Basis_Id = p_id AND d.DocumentType_Id = v_in_type AND d.Status_Code = 'CONFIRMED';
      IF v_in_id IS NOT NULL THEN
        CALL cwatis.WhDoc__ApplyStatus(v_in_id, v_in_type, 'CANCELLED', v_date, NULL, 1, p_user_id, p_user_by);
      END IF;
    END IF;
  ELSEIF v_type_code = 'Order_TransferIn' AND p_to_code IN ('EXECUTED', 'REJECTED') AND v_basis_id IS NOT NULL THEN
    CALL cwatis.WhDoc__ApplyStatus(v_basis_id, NULL, p_to_code, v_date, p_reason, 1, p_user_id, p_user_by);
  END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS cwatis.WhDoc_GetStatus;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`WhDoc_GetStatus`(
  IN p_id      INT,
  IN p_view_id INT)
begin
-- ---------------------------------------------------------------------
-- Статус складского документа для формы статусов, в представлении
-- p_view_id (0/NULL — тип документа). Три результата:
--   1. Документ: текущий статус (код, наименование в представлении,
--      краткое, дата).
--   2. История: переходы по порядку (наименования — в представлении).
--   3. Переходы пользователя из текущего статуса в этом представлении
--      (системные не показываются).
-- Используется: WhDocumentRepository.GetStatusAsync
-- ---------------------------------------------------------------------
  DECLARE v_type_id INT;
  DECLARE v_view_id INT;
  DECLARE v_code    VARCHAR(30);

  SELECT d.DocumentType_Id, d.Status_Code INTO v_type_id, v_code
    FROM cwatis.wh_documents d WHERE d.WhDocument_Id = p_id;
  IF v_type_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Документ не найден';
  END IF;
  SET v_view_id = IFNULL(NULLIF(p_view_id, 0), v_type_id);

  SELECT d.WhDocument_Id, v_view_id AS View_Type_Id, d.Status_Code, d.Status_Date,
         IFNULL(n.Status_Name, b.DocumentStatus_Name) AS Status_Name, b.DocumentStatus_Short AS Status_Short
    FROM cwatis.wh_documents d
    JOIN cwatis.documentstatus_base b ON b.DocumentStatus_Code = d.Status_Code
    LEFT JOIN cwatis.documenttype_status_names n ON n.DocumentType_Id = v_view_id AND n.Status_Code = d.Status_Code
   WHERE d.WhDocument_Id = p_id;

  SELECT h.History_Id, h.From_Code, IFNULL(nf.Status_Name, bf.DocumentStatus_Name) AS From_Name,
         h.To_Code, IFNULL(nt.Status_Name, bt.DocumentStatus_Name) AS To_Name,
         h.Status_Date, h.Reason, h.Is_System, h.create_at, h.create_by, h.create_userid
    FROM cwatis.whdocument_status_history h
    LEFT JOIN cwatis.documentstatus_base bf ON bf.DocumentStatus_Code = h.From_Code
    LEFT JOIN cwatis.documenttype_status_names nf ON nf.DocumentType_Id = v_view_id AND nf.Status_Code = h.From_Code
    JOIN cwatis.documentstatus_base bt ON bt.DocumentStatus_Code = h.To_Code
    LEFT JOIN cwatis.documenttype_status_names nt ON nt.DocumentType_Id = v_view_id AND nt.Status_Code = h.To_Code
   WHERE h.WhDocument_Id = p_id
   ORDER BY h.History_Id;

  SELECT x.To_Code, IFNULL(n.Status_Name, b.DocumentStatus_Name) AS To_Name, b.DocumentStatus_Order
    FROM cwatis.documenttype_transitions x
    JOIN cwatis.documentstatus_base b ON b.DocumentStatus_Code = x.To_Code
    LEFT JOIN cwatis.documenttype_status_names n ON n.DocumentType_Id = v_view_id AND n.Status_Code = x.To_Code
   WHERE x.DocumentType_Id = v_view_id
     AND x.From_Code = v_code
     AND x.Is_System = 0
   ORDER BY b.DocumentStatus_Order;
END$$
DELIMITER ;

SET @ht_installer = NULL;
