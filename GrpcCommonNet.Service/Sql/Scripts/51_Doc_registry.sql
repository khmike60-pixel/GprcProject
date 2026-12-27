-- =====================================================================
-- 51. Реестр документов и новая схема статусов (hubtrade)
-- ---------------------------------------------------------------------
-- ВНИМАНИЕ: после этого скрипта текущие процедуры WhDoc_*, DocStatus_*
-- и код контрактов работать не будут. Выполнять одним пакетом вместе с
-- новыми процедурами (скрипт 52) и сразу после — скрипт 51t (триггеры).
--
-- 1. documentstatuses: категория (DocumentStatus_Code) обязательна,
--    Is_Base, без Parent_Status_Id; базовый код — один на тип.
--    Статусы создаются заново: у каждого основного типа (не представления)
--    6 базовых. Названия: documenttype_status_names → нынешний статус
--    типа → documentstatus_base.
-- 2. documentstatus_transitions: + View_Type_Id (форма, из которой
--    разрешён переход), + Is_System. Перенос: складские —
--    из documenttype_transitions, остальные — из нынешних переходов по кодам.
-- 3. doc_view_status_names: свои названия статусов у представлений.
-- 4. doc_registry: реестр; контракты сохраняют Id, складские документы
--    получают новые Id (следом за контрактами). Все — «Черновик».
-- 5. doc_views: выданные представления (ордера). Пока пусто.
-- 6. document_status_history: одна строка «создание» на документ.
-- 7. wh_documents, contracts: Id = Id реестра, общие колонки удаляются.
-- 8. Удаляются: documenttype_status_names, documenttype_transitions,
--    whdocument_status_history, contract_status_marks.
-- 9. Виды документов: document_kinds, documenttypes.Doc_Kind (задаётся у
--    головного типа, потомки наследуют).
-- 10. v_doc_list: реестр + представления; v_wh_documents, v_contracts —
--     складские документы и контракты с прежними именами колонок (для чтения).
-- 11. Проверка.
-- =====================================================================

SET NAMES utf8mb4;
USE hubtrade;
SET @ht_installer = 1;
SET @old_fk = @@FOREIGN_KEY_CHECKS;
SET @old_mode = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES';

-- защита от повторного запуска
DROP PROCEDURE IF EXISTS hubtrade.__ht51_guard;
DELIMITER $$
CREATE PROCEDURE hubtrade.__ht51_guard()
BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.TABLES
              WHERE TABLE_SCHEMA = 'hubtrade' AND TABLE_NAME = 'doc_registry') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Скрипт 51 уже выполнялся: doc_registry существует';
  END IF;
END$$
DELIMITER ;
CALL hubtrade.__ht51_guard();
DROP PROCEDURE hubtrade.__ht51_guard;

-- ---------------------------------------------------------------------
-- 0. Что сохранить до перестройки статусов
-- ---------------------------------------------------------------------
-- основной тип для представления
DROP TABLE IF EXISTS hubtrade.__t51_main;
CREATE TABLE hubtrade.__t51_main AS
SELECT t.DocumentType_Id AS type_id,
       IFNULL(t.Base_Type_Id, t.DocumentType_Id) AS main_id,
       (t.Base_Type_Id IS NOT NULL) AS is_view
  FROM hubtrade.documenttypes t;

-- названия статусов основных типов
DROP TABLE IF EXISTS hubtrade.__t51_names;
CREATE TABLE hubtrade.__t51_names AS
SELECT m.type_id, b.DocumentStatus_Code AS code,
       COALESCE(n.Status_Name, s.DocumentStatus_Name, b.DocumentStatus_Name) AS name,
       COALESCE(NULLIF(TRIM(s.DocumentStatus_Short), ''), b.DocumentStatus_Short) AS short,
       b.DocumentStatus_Order AS ord
  FROM hubtrade.__t51_main m
  JOIN hubtrade.documentstatus_base b
  LEFT JOIN hubtrade.documenttype_status_names n
         ON n.DocumentType_Id = m.type_id AND n.Status_Code = b.DocumentStatus_Code
  LEFT JOIN hubtrade.documentstatuses s
         ON s.DocumentType_id = m.type_id AND s.DocumentStatus_Code = b.DocumentStatus_Code
 WHERE m.is_view = 0;

-- названия статусов у представлений
DROP TABLE IF EXISTS hubtrade.__t51_view_names;
CREATE TABLE hubtrade.__t51_view_names AS
SELECT m.type_id AS view_id, m.main_id, n.Status_Code AS code, n.Status_Name AS name,
       (SELECT NULLIF(TRIM(s.DocumentStatus_Short), '') FROM hubtrade.documentstatuses s
         WHERE s.DocumentType_id = m.type_id AND s.DocumentStatus_Code = n.Status_Code LIMIT 1) AS short
  FROM hubtrade.__t51_main m
  JOIN hubtrade.documenttype_status_names n ON n.DocumentType_Id = m.type_id
 WHERE m.is_view = 1;

-- переходы по кодам: складские (новая схема) и остальные (старые, по статусам с кодами)
DROP TABLE IF EXISTS hubtrade.__t51_tr;
CREATE TABLE hubtrade.__t51_tr AS
SELECT x.DocumentType_Id AS view_id, m.main_id, x.From_Code AS from_code, x.To_Code AS to_code, x.Is_System AS is_system
  FROM hubtrade.documenttype_transitions x
  JOIN hubtrade.__t51_main m ON m.type_id = x.DocumentType_Id;

INSERT INTO hubtrade.__t51_tr (view_id, main_id, from_code, to_code, is_system)
SELECT DISTINCT f.DocumentType_id, m.main_id, f.DocumentStatus_Code, t.DocumentStatus_Code, 0
  FROM hubtrade.documentstatus_transitions x
  JOIN hubtrade.documentstatuses f ON f.DocumentStatus_Id = x.FromStatus_Id
  JOIN hubtrade.documentstatuses t ON t.DocumentStatus_Id = x.ToStatus_Id
  JOIN hubtrade.__t51_main m ON m.type_id = f.DocumentType_id
 WHERE f.DocumentStatus_Code IS NOT NULL AND t.DocumentStatus_Code IS NOT NULL
   AND f.DocumentType_id = t.DocumentType_id
   AND m.is_view = 0
   AND NOT EXISTS (SELECT 1 FROM hubtrade.__t51_main m2
                     JOIN hubtrade.documenttype_transitions y ON y.DocumentType_Id = m2.type_id
                    WHERE m2.main_id = m.main_id);

-- ---------------------------------------------------------------------
-- 1. documentstatuses: заново
-- ---------------------------------------------------------------------
ALTER TABLE hubtrade.contracts DROP FOREIGN KEY fk_contracts_status;
DROP TABLE hubtrade.contract_status_marks;

DELETE FROM hubtrade.documentstatus_transitions;
UPDATE hubtrade.documentstatuses SET Parent_Status_Id = NULL;
DELETE FROM hubtrade.documentstatuses;

SET FOREIGN_KEY_CHECKS = 0;   -- смена NULL/NOT NULL у колонки внешнего ключа
ALTER TABLE hubtrade.documentstatuses
  DROP FOREIGN KEY fk_documentstatuses_parent,
  DROP INDEX ix_documentstatuses_parent,
  DROP COLUMN Parent_Status_Id,
  DROP INDEX uq_documentstatuses_type_code,
  MODIFY DocumentStatus_Code varchar(30) NOT NULL COMMENT 'Категория — базовый статус (documentstatus_base); по ней работает программа',
  MODIFY DocumentStatus_Name varchar(100) NOT NULL COMMENT 'Название статуса; пользователь может менять',
  MODIFY DocumentStatus_Order int NOT NULL COMMENT 'Порядок показа; уникален в пределах типа',
  ADD COLUMN Is_Base tinyint(1) NOT NULL DEFAULT 0 COMMENT '1 — базовый статус типа (не удаляется, категорию не меняет)' AFTER DocumentStatus_Code,
  ADD UNIQUE KEY uq_documentstatuses_type_base (DocumentType_id, (IF(Is_Base = 1, DocumentStatus_Code, NULL))),
  AUTO_INCREMENT = 1,
  COMMENT = 'Статусы типа документа: базовые (по одному на категорию) и дополнительные';
SET FOREIGN_KEY_CHECKS = @old_fk;

INSERT INTO hubtrade.documentstatuses
       (DocumentType_id, DocumentStatus_Code, Is_Base, DocumentStatus_Name, DocumentStatus_Short, DocumentStatus_Order)
SELECT type_id, code, 1, name, short, ord
  FROM hubtrade.__t51_names
 ORDER BY type_id, ord;

-- ---------------------------------------------------------------------
-- 2. Переходы
-- ---------------------------------------------------------------------
ALTER TABLE hubtrade.documentstatus_transitions
  ADD KEY ix_transition_from (FromStatus_Id),
  DROP INDEX uq_transition,
  ADD COLUMN View_Type_Id int NOT NULL COMMENT 'Тип или представление, из формы которого разрешён переход' AFTER Transition_Id,
  ADD COLUMN Is_System tinyint(1) NOT NULL DEFAULT 0 COMMENT '1 — переход выполняет только система (в форме не показывается)',
  ADD UNIQUE KEY uq_transition (View_Type_Id, FromStatus_Id, ToStatus_Id),
  ADD CONSTRAINT fk_transition_view FOREIGN KEY (View_Type_Id) REFERENCES hubtrade.documenttypes (DocumentType_Id) ON DELETE CASCADE,
  AUTO_INCREMENT = 1,
  COMMENT = 'Разрешённые переходы статусов: статусы основного типа, форма — тип или его представление';

INSERT INTO hubtrade.documentstatus_transitions (View_Type_Id, FromStatus_Id, ToStatus_Id, Is_System)
SELECT x.view_id, f.DocumentStatus_Id, t.DocumentStatus_Id, MAX(x.is_system)
  FROM hubtrade.__t51_tr x
  JOIN hubtrade.documentstatuses f ON f.DocumentType_id = x.main_id AND f.Is_Base = 1 AND f.DocumentStatus_Code = x.from_code
  JOIN hubtrade.documentstatuses t ON t.DocumentType_id = x.main_id AND t.Is_Base = 1 AND t.DocumentStatus_Code = x.to_code
 GROUP BY x.view_id, f.DocumentStatus_Id, t.DocumentStatus_Id;

-- ---------------------------------------------------------------------
-- 3. Названия статусов у представлений
-- ---------------------------------------------------------------------
CREATE TABLE hubtrade.doc_view_status_names (
  View_Type_Id      int          NOT NULL COMMENT 'Представление (documenttypes с Base_Type_Id)',
  DocumentStatus_Id int          NOT NULL COMMENT 'Статус основного типа',
  Status_Name       varchar(100) NOT NULL COMMENT 'Название статуса в представлении',
  Status_Short      varchar(20)  DEFAULT NULL COMMENT 'Краткое название в представлении',
  PRIMARY KEY (View_Type_Id, DocumentStatus_Id),
  KEY ix_dvsn_status (DocumentStatus_Id),
  CONSTRAINT fk_dvsn_view   FOREIGN KEY (View_Type_Id) REFERENCES hubtrade.documenttypes (DocumentType_Id) ON DELETE CASCADE,
  CONSTRAINT fk_dvsn_status FOREIGN KEY (DocumentStatus_Id) REFERENCES hubtrade.documentstatuses (DocumentStatus_Id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Свои названия статусов в представлении; нет строки — название статуса основного типа';

INSERT INTO hubtrade.doc_view_status_names (View_Type_Id, DocumentStatus_Id, Status_Name, Status_Short)
SELECT v.view_id, s.DocumentStatus_Id, v.name, v.short
  FROM hubtrade.__t51_view_names v
  JOIN hubtrade.documentstatuses s
    ON s.DocumentType_id = v.main_id AND s.Is_Base = 1 AND s.DocumentStatus_Code = v.code;

-- ---------------------------------------------------------------------
-- 4. Реестр
-- ---------------------------------------------------------------------
CREATE TABLE hubtrade.doc_registry (
  Doc_Id            int           NOT NULL AUTO_INCREMENT COMMENT 'Идентификатор документа (= Id в таблице типа)',
  DocumentType_Id   int           NOT NULL COMMENT 'Тип документа (основной, не представление)',
  Doc_Number        varchar(255)  DEFAULT NULL COMMENT 'Номер',
  Doc_Date          date          DEFAULT NULL COMMENT 'Дата документа',
  Contract_Id       int           DEFAULT NULL COMMENT 'Контракт (doc_registry)',
  Basis_Id          int           DEFAULT NULL COMMENT 'Документ-основание (doc_registry)',
  ContragentFrom_Id int           DEFAULT NULL COMMENT 'Отправитель / продавец (global_db.m_subject)',
  ContragentTo_Id   int           DEFAULT NULL COMMENT 'Получатель / покупатель (global_db.m_subject)',
  LocationFrom_Id   int           DEFAULT NULL COMMENT 'Склад отправителя (global_db.locations)',
  LocationTo_Id     int           DEFAULT NULL COMMENT 'Склад получателя (global_db.locations)',
  CurrencyId        int           DEFAULT NULL COMMENT 'Валюта (global_db.rfr_currency)',
  Sum_NoVat         decimal(20,2) NOT NULL DEFAULT 0 COMMENT 'Сумма без НДС',
  Sum_Vat           decimal(20,2) NOT NULL DEFAULT 0 COMMENT 'Сумма НДС',
  Sum_Total         decimal(20,2) NOT NULL DEFAULT 0 COMMENT 'Сумма с НДС',
  DocumentStatus_Id int           NOT NULL COMMENT 'Текущий статус (documentstatuses основного типа)',
  Status_Date       datetime      NOT NULL COMMENT 'Дата текущего статуса',
  create_at         datetime      NOT NULL COMMENT 'Дата ввода',
  create_by         varchar(50)   DEFAULT NULL COMMENT 'Кто ввёл: аббревиатура',
  create_userid     int           DEFAULT NULL COMMENT 'Кто ввёл (refers.m_user)',
  update_at         datetime      DEFAULT NULL COMMENT 'Дата изменения',
  update_by         varchar(50)   DEFAULT NULL COMMENT 'Кто изменил: аббревиатура',
  update_userid     int           DEFAULT NULL COMMENT 'Кто изменил (refers.m_user)',
  PRIMARY KEY (Doc_Id),
  KEY ix_docreg_type_date (DocumentType_Id, Doc_Date),
  KEY ix_docreg_date (Doc_Date),
  KEY ix_docreg_contract (Contract_Id),
  KEY ix_docreg_basis (Basis_Id),
  KEY ix_docreg_from (ContragentFrom_Id),
  KEY ix_docreg_to (ContragentTo_Id),
  KEY ix_docreg_loc_from (LocationFrom_Id),
  KEY ix_docreg_loc_to (LocationTo_Id),
  KEY ix_docreg_currency (CurrencyId),
  KEY ix_docreg_status (DocumentStatus_Id),
  CONSTRAINT fk_docreg_type     FOREIGN KEY (DocumentType_Id)   REFERENCES hubtrade.documenttypes (DocumentType_Id),
  CONSTRAINT fk_docreg_contract FOREIGN KEY (Contract_Id)       REFERENCES hubtrade.doc_registry (Doc_Id),
  CONSTRAINT fk_docreg_basis    FOREIGN KEY (Basis_Id)          REFERENCES hubtrade.doc_registry (Doc_Id),
  CONSTRAINT fk_docreg_from     FOREIGN KEY (ContragentFrom_Id) REFERENCES global_db.m_subject (ID_M_SUBJ),
  CONSTRAINT fk_docreg_to       FOREIGN KEY (ContragentTo_Id)   REFERENCES global_db.m_subject (ID_M_SUBJ),
  CONSTRAINT fk_docreg_loc_from FOREIGN KEY (LocationFrom_Id)   REFERENCES global_db.locations (location_id),
  CONSTRAINT fk_docreg_loc_to   FOREIGN KEY (LocationTo_Id)     REFERENCES global_db.locations (location_id),
  CONSTRAINT fk_docreg_currency FOREIGN KEY (CurrencyId)        REFERENCES global_db.rfr_currency (CurrencyId),
  CONSTRAINT fk_docreg_status   FOREIGN KEY (DocumentStatus_Id) REFERENCES hubtrade.documentstatuses (DocumentStatus_Id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Реестр документов: общие поля и статус всех типизированных документов';

-- контракты: Id сохраняются; продавец — отправитель, покупатель — получатель
INSERT INTO hubtrade.doc_registry
       (Doc_Id, DocumentType_Id, Doc_Number, Doc_Date, ContragentFrom_Id, ContragentTo_Id, CurrencyId,
        Sum_NoVat, Sum_Vat, Sum_Total, DocumentStatus_Id, Status_Date,
        create_at, create_by, create_userid, update_at, update_by, update_userid)
SELECT c.contract_id, c.DocumentType_Id, c.contract_Number, c.contract_Date, c.contract_SellerId, c.contract_BuyerId, c.CurrencyId,
       IFNULL(c.Amount, 0), IFNULL(c.SumVat, 0), IFNULL(c.Sum, 0),
       s.DocumentStatus_Id, NOW(),
       IFNULL(c.create_at, NOW()), c.create_by, c.create_userid, c.update_at, c.update_by, c.update_userid
  FROM hubtrade.contracts c
  JOIN hubtrade.documentstatuses s ON s.DocumentType_id = c.DocumentType_Id AND s.Is_Base = 1 AND s.DocumentStatus_Code = 'DRAFT';

-- складские: новые Id следом за контрактами
DROP TABLE IF EXISTS hubtrade.__t51_wh;
CREATE TABLE hubtrade.__t51_wh (old_id int PRIMARY KEY, new_id int NOT NULL UNIQUE);
SET @n = (SELECT IFNULL(MAX(Doc_Id), 0) FROM hubtrade.doc_registry);
SET @n = GREATEST(@n, (SELECT IFNULL(MAX(contract_id), 0) FROM hubtrade.contracts),
                      (SELECT AUTO_INCREMENT - 1 FROM information_schema.TABLES
                        WHERE TABLE_SCHEMA = 'hubtrade' AND TABLE_NAME = 'contracts'));
INSERT INTO hubtrade.__t51_wh (old_id, new_id)
SELECT WhDocument_Id, @n + ROW_NUMBER() OVER (ORDER BY WhDocument_Id)
  FROM hubtrade.wh_documents;

INSERT INTO hubtrade.doc_registry
       (Doc_Id, DocumentType_Id, Doc_Number, Doc_Date, Contract_Id, Basis_Id,
        ContragentFrom_Id, ContragentTo_Id, LocationFrom_Id, LocationTo_Id, CurrencyId,
        Sum_NoVat, Sum_Vat, Sum_Total, DocumentStatus_Id, Status_Date,
        create_at, create_by, create_userid, update_at, update_by, update_userid)
SELECT w.new_id, d.DocumentType_Id, d.WhDocument_Number, d.WhDocument_Date, d.Contract_Id, b.new_id,
       d.ContragentFrom_Id, d.ContragentTo_Id, d.LocationFrom_Id, d.LocationTo_Id, d.CurrencyId,
       IFNULL(l.s_novat, 0), IFNULL(l.s_vat, 0), IFNULL(l.s_total, 0),
       s.DocumentStatus_Id, NOW(),
       d.create_at, d.create_by, d.create_userid, d.update_at, d.update_by, d.update_userid
  FROM hubtrade.wh_documents d
  JOIN hubtrade.__t51_wh w ON w.old_id = d.WhDocument_Id
  LEFT JOIN hubtrade.__t51_wh b ON b.old_id = d.Basis_Id
  LEFT JOIN (SELECT WhDocument_Id, SUM(WhDocLine_Amount) s_novat, SUM(WhDocLine_SumVat) s_vat, SUM(WhDocLine_Sum) s_total
               FROM hubtrade.wh_document_lines GROUP BY WhDocument_Id) l ON l.WhDocument_Id = d.WhDocument_Id
  JOIN hubtrade.documentstatuses s ON s.DocumentType_id = d.DocumentType_Id AND s.Is_Base = 1 AND s.DocumentStatus_Code = 'DRAFT'
 ORDER BY w.new_id;

SET @n = (SELECT MAX(Doc_Id) + 1 FROM hubtrade.doc_registry);
SET @s = CONCAT('ALTER TABLE hubtrade.doc_registry AUTO_INCREMENT = ', IFNULL(@n, 1));
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

-- ---------------------------------------------------------------------
-- 5. Представления (ордера)
-- ---------------------------------------------------------------------
CREATE TABLE hubtrade.doc_views (
  View_Id       int          NOT NULL AUTO_INCREMENT COMMENT 'Идентификатор представления',
  Doc_Id        int          NOT NULL COMMENT 'Документ (doc_registry)',
  View_Type_Id  int          NOT NULL COMMENT 'Тип-представление (documenttypes с Base_Type_Id)',
  View_Number   varchar(255) DEFAULT NULL COMMENT 'Номер представления (номер документа + суффикс)',
  View_Date     date         DEFAULT NULL COMMENT 'Дата выдачи',
  create_at     datetime     NOT NULL COMMENT 'Когда выдано',
  create_by     varchar(50)  DEFAULT NULL COMMENT 'Кто: аббревиатура',
  create_userid int          DEFAULT NULL COMMENT 'Кто (refers.m_user)',
  PRIMARY KEY (View_Id),
  UNIQUE KEY uq_docview (Doc_Id, View_Type_Id),
  KEY ix_docview_type (View_Type_Id),
  CONSTRAINT fk_docview_doc  FOREIGN KEY (Doc_Id)       REFERENCES hubtrade.doc_registry (Doc_Id) ON DELETE CASCADE,
  CONSTRAINT fk_docview_type FOREIGN KEY (View_Type_Id) REFERENCES hubtrade.documenttypes (DocumentType_Id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Выданные представления документа (ордера): создаются при CONFIRMED, удаляются при возврате в DRAFT';

-- ---------------------------------------------------------------------
-- 6. История статусов
-- ---------------------------------------------------------------------
CREATE TABLE hubtrade.document_status_history (
  History_Id     int         NOT NULL AUTO_INCREMENT,
  Doc_Id         int         NOT NULL COMMENT 'Документ (doc_registry)',
  View_Type_Id   int         NOT NULL COMMENT 'Тип или представление, из формы которого изменён статус',
  From_Status_Id int         DEFAULT NULL COMMENT 'Из статуса; NULL — создание документа',
  To_Status_Id   int         NOT NULL COMMENT 'В статус',
  Status_Date    datetime    NOT NULL COMMENT 'Дата статуса',
  Reason         mediumtext  COMMENT 'Причина (обязательна для категории REJECTED)',
  Is_System      tinyint(1)  NOT NULL DEFAULT 0 COMMENT '1 — изменено системой',
  create_at      datetime    NOT NULL COMMENT 'Когда записано',
  create_by      varchar(50) DEFAULT NULL COMMENT 'Кто: аббревиатура',
  create_userid  int         DEFAULT NULL COMMENT 'Кто (refers.m_user)',
  PRIMARY KEY (History_Id),
  KEY ix_dsh_doc (Doc_Id, History_Id),
  KEY ix_dsh_view (View_Type_Id),
  KEY ix_dsh_from (From_Status_Id),
  KEY ix_dsh_to (To_Status_Id),
  KEY ix_dsh_user (create_userid),
  CONSTRAINT fk_dsh_doc  FOREIGN KEY (Doc_Id)         REFERENCES hubtrade.doc_registry (Doc_Id) ON DELETE CASCADE,
  CONSTRAINT fk_dsh_view FOREIGN KEY (View_Type_Id)   REFERENCES hubtrade.documenttypes (DocumentType_Id),
  CONSTRAINT fk_dsh_from FOREIGN KEY (From_Status_Id) REFERENCES hubtrade.documentstatuses (DocumentStatus_Id),
  CONSTRAINT fk_dsh_to   FOREIGN KEY (To_Status_Id)   REFERENCES hubtrade.documentstatuses (DocumentStatus_Id),
  CONSTRAINT fk_dsh_user FOREIGN KEY (create_userid)  REFERENCES refers.m_user (UserId) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='История статусов документов (только добавление)';

INSERT INTO hubtrade.document_status_history
       (Doc_Id, View_Type_Id, From_Status_Id, To_Status_Id, Status_Date, Reason, Is_System, create_at, create_by, create_userid)
SELECT r.Doc_Id, r.DocumentType_Id, NULL, r.DocumentStatus_Id, r.Status_Date, 'Перевод в реестр документов', 1, NOW(), NULL, NULL
  FROM hubtrade.doc_registry r
 ORDER BY r.Doc_Id;

-- ---------------------------------------------------------------------
-- 7. Таблицы типов: Id = Id реестра, общие колонки удаляются
-- ---------------------------------------------------------------------
-- 7.1 Складские документы
SET FOREIGN_KEY_CHECKS = 0;

DROP TABLE hubtrade.whdocument_status_history;

UPDATE hubtrade.wh_document_lines l JOIN hubtrade.__t51_wh w ON w.old_id = l.WhDocument_Id SET l.WhDocument_Id = w.new_id;
UPDATE hubtrade.wh_documents d JOIN hubtrade.__t51_wh w ON w.old_id = d.Request_Id SET d.Request_Id = w.new_id;
UPDATE hubtrade.wh_documents d JOIN hubtrade.__t51_wh w ON w.old_id = d.WhDocument_Id SET d.WhDocument_Id = w.new_id;

ALTER TABLE hubtrade.wh_documents
  DROP FOREIGN KEY fk_whdoc_basis,
  DROP FOREIGN KEY fk_whdoc_contract,
  DROP FOREIGN KEY fk_whdoc_currency,
  DROP FOREIGN KEY fk_whdoc_from,
  DROP FOREIGN KEY fk_whdoc_loc_from,
  DROP FOREIGN KEY fk_whdoc_loc_to,
  DROP FOREIGN KEY fk_whdoc_status_code,
  DROP FOREIGN KEY fk_whdoc_to,
  DROP FOREIGN KEY fk_whdoc_type;

ALTER TABLE hubtrade.wh_documents
  DROP INDEX ix_whdoc_type_date,
  DROP INDEX ix_whdoc_date,
  DROP INDEX ix_whdoc_contract,
  DROP INDEX ix_whdoc_basis,
  DROP INDEX ix_whdoc_from,
  DROP INDEX ix_whdoc_to,
  DROP INDEX ix_whdoc_loc_from,
  DROP INDEX ix_whdoc_loc_to,
  DROP INDEX ix_whdoc_currency,
  DROP INDEX ix_whdoc_status,
  DROP COLUMN DocumentType_Id,
  DROP COLUMN Status_Code,
  DROP COLUMN Status_Date,
  DROP COLUMN WhDocument_Number,
  DROP COLUMN WhDocument_Date,
  DROP COLUMN ContragentFrom_Id,
  DROP COLUMN ContragentTo_Id,
  DROP COLUMN LocationFrom_Id,
  DROP COLUMN LocationTo_Id,
  DROP COLUMN Contract_Id,
  DROP COLUMN Basis_Id,
  DROP COLUMN CurrencyId,
  DROP COLUMN create_at,
  DROP COLUMN create_by,
  DROP COLUMN create_userid,
  DROP COLUMN update_at,
  DROP COLUMN update_by,
  DROP COLUMN update_userid,
  MODIFY WhDocument_Id int NOT NULL COMMENT 'Идентификатор документа (= doc_registry.Doc_Id)',
  ADD CONSTRAINT fk_whdoc_registry FOREIGN KEY (WhDocument_Id) REFERENCES hubtrade.doc_registry (Doc_Id) ON DELETE CASCADE,
  COMMENT = 'Складские документы: поля, свойственные только складским (общие — в doc_registry)';

-- 7.2 Контракты
ALTER TABLE hubtrade.contracts
  DROP FOREIGN KEY FK_contract_BuyerId_m_subject,
  DROP FOREIGN KEY FK_contracts_SellerId_m_subject,
  DROP FOREIGN KEY FK_contracts_CurrencyId,
  DROP FOREIGN KEY FK_contracts_DocumentType_Id;

ALTER TABLE hubtrade.contracts
  DROP INDEX FK_contract_BuyerId_m_subject,
  DROP INDEX FK_contracts_SellerId_m_subject,
  DROP INDEX FK_contracts_CurrencyId,
  DROP INDEX FK_contracts_DocumentType_Id,
  DROP INDEX fk_contracts_status,
  DROP COLUMN contract_SellerId,
  DROP COLUMN contract_BuyerId,
  DROP COLUMN contract_Date,
  DROP COLUMN contract_Number,
  DROP COLUMN CurrencyId,
  DROP COLUMN `Sum`,
  DROP COLUMN Amount,
  DROP COLUMN SumVat,
  DROP COLUMN DocumentType_Id,
  DROP COLUMN DocumentStatus_Id,
  DROP COLUMN create_at,
  DROP COLUMN create_by,
  DROP COLUMN create_userid,
  DROP COLUMN update_at,
  DROP COLUMN update_by,
  DROP COLUMN update_userid,
  MODIFY contract_id int NOT NULL COMMENT 'Идентификатор контракта (= doc_registry.Doc_Id)',
  ADD CONSTRAINT fk_contracts_registry FOREIGN KEY (contract_id) REFERENCES hubtrade.doc_registry (Doc_Id) ON DELETE CASCADE,
  COMMENT = 'Контракты: поля, свойственные только контрактам (общие — в doc_registry)';

SET FOREIGN_KEY_CHECKS = @old_fk;

-- ---------------------------------------------------------------------
-- 8. Старые таблицы статусов
-- ---------------------------------------------------------------------
DROP TABLE hubtrade.documenttype_status_names;
DROP TABLE hubtrade.documenttype_transitions;

DROP TABLE hubtrade.__t51_main;
DROP TABLE hubtrade.__t51_names;
DROP TABLE hubtrade.__t51_view_names;
DROP TABLE hubtrade.__t51_tr;
DROP TABLE hubtrade.__t51_wh;

-- ---------------------------------------------------------------------
-- 9. Виды документов
-- ---------------------------------------------------------------------
CREATE TABLE hubtrade.document_kinds (
  Kind_Code varchar(20)  NOT NULL COMMENT 'Код вида документа',
  Kind_Name varchar(100) NOT NULL COMMENT 'Наименование',
  PRIMARY KEY (Kind_Code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Виды документов: определяют таблицу документа и обработчик статусов';

INSERT INTO hubtrade.document_kinds (Kind_Code, Kind_Name) VALUES
  ('WH', 'Складские документы'),
  ('CONTRACT', 'Контракты'),
  ('INVOICE', 'Счета-фактуры');

ALTER TABLE hubtrade.documenttypes
  ADD COLUMN Doc_Kind varchar(20) DEFAULT NULL COMMENT 'Вид документа (document_kinds); задаётся у головного типа, потомки наследуют' AFTER Base_Type_Id,
  ADD KEY ix_documenttypes_kind (Doc_Kind),
  ADD CONSTRAINT fk_documenttypes_kind FOREIGN KEY (Doc_Kind) REFERENCES hubtrade.document_kinds (Kind_Code);

UPDATE hubtrade.documenttypes SET Doc_Kind = 'WH'       WHERE ParentId IS NULL AND DocumentType_Code = 'WhDocuments';
UPDATE hubtrade.documenttypes SET Doc_Kind = 'CONTRACT' WHERE ParentId IS NULL AND DocumentType_Code = 'Contracts';
UPDATE hubtrade.documenttypes SET Doc_Kind = 'INVOICE'  WHERE ParentId IS NULL AND DocumentType_Code = 'Invoices';

UPDATE hubtrade.documenttypes d
  JOIN hubtrade.documenttypes r
    ON r.ParentId IS NULL AND r.DocumentType_Id = CAST(SUBSTRING_INDEX(d.ids, ',', 1) AS UNSIGNED)
   SET d.Doc_Kind = r.Doc_Kind
 WHERE d.ParentId IS NOT NULL;

-- ---------------------------------------------------------------------
-- 10. Списки для чтения
-- ---------------------------------------------------------------------
CREATE OR REPLACE ALGORITHM=UNDEFINED DEFINER=`bookkeep`@`%` SQL SECURITY DEFINER VIEW hubtrade.v_doc_list AS
SELECT r.Doc_Id, CAST(NULL AS SIGNED) AS View_Id,
       r.DocumentType_Id AS Type_Id, t.DocumentType_Code AS Type_Code, t.DocumentType_Name AS Type_Name,
       r.DocumentType_Id AS Main_Type_Id,
       r.Doc_Number AS Number, r.Doc_Date AS Date,
       r.Contract_Id, r.Basis_Id, r.ContragentFrom_Id, r.ContragentTo_Id, r.LocationFrom_Id, r.LocationTo_Id, r.CurrencyId,
       r.Sum_NoVat, r.Sum_Vat, r.Sum_Total,
       r.DocumentStatus_Id, s.DocumentStatus_Code AS Status_Code,
       s.DocumentStatus_Name AS Status_Name, s.DocumentStatus_Short AS Status_Short, r.Status_Date,
       r.create_at, r.create_by, r.update_at, r.update_by
  FROM hubtrade.doc_registry r
  JOIN hubtrade.documenttypes t ON t.DocumentType_Id = r.DocumentType_Id
  JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
UNION ALL
SELECT r.Doc_Id, v.View_Id,
       v.View_Type_Id, vt.DocumentType_Code, vt.DocumentType_Name,
       r.DocumentType_Id,
       v.View_Number, v.View_Date,
       r.Contract_Id, r.Basis_Id, r.ContragentFrom_Id, r.ContragentTo_Id, r.LocationFrom_Id, r.LocationTo_Id, r.CurrencyId,
       r.Sum_NoVat, r.Sum_Vat, r.Sum_Total,
       r.DocumentStatus_Id, s.DocumentStatus_Code,
       IFNULL(n.Status_Name, s.DocumentStatus_Name), IFNULL(n.Status_Short, s.DocumentStatus_Short), r.Status_Date,
       v.create_at, v.create_by, NULL, NULL
  FROM hubtrade.doc_views v
  JOIN hubtrade.doc_registry r ON r.Doc_Id = v.Doc_Id
  JOIN hubtrade.documenttypes vt ON vt.DocumentType_Id = v.View_Type_Id
  JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id
  LEFT JOIN hubtrade.doc_view_status_names n
         ON n.View_Type_Id = v.View_Type_Id AND n.DocumentStatus_Id = r.DocumentStatus_Id;

-- складские документы с прежними именами колонок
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

-- контракты с прежними именами колонок
CREATE OR REPLACE ALGORITHM=MERGE DEFINER=`bookkeep`@`%` SQL SECURITY DEFINER VIEW hubtrade.v_contracts AS
SELECT c.*,
       r.ContragentFrom_Id AS contract_SellerId, r.ContragentTo_Id AS contract_BuyerId,
       r.Doc_Date AS contract_Date, r.Doc_Number AS contract_Number, r.CurrencyId,
       r.Sum_Total AS `Sum`, r.Sum_NoVat AS Amount, r.Sum_Vat AS SumVat,
       r.DocumentType_Id, r.DocumentStatus_Id, s.DocumentStatus_Code AS Status_Code,
       s.DocumentStatus_Name AS Status_Name, s.DocumentStatus_Short AS Status_Short, r.Status_Date,
       r.create_at, r.create_by, r.create_userid, r.update_at, r.update_by, r.update_userid
  FROM hubtrade.contracts c
  JOIN hubtrade.doc_registry r ON r.Doc_Id = c.contract_id
  JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id;

SET SESSION sql_mode = @old_mode;
SET @ht_installer = NULL;

-- ---------------------------------------------------------------------
-- 11. Проверка
-- ---------------------------------------------------------------------
-- статусы: у каждого основного типа 6 базовых, у представлений — нет
SELECT t.DocumentType_Id, t.DocumentType_Code, t.Doc_Kind, (t.Base_Type_Id IS NOT NULL) AS is_view,
       COUNT(s.DocumentStatus_Id) AS statuses,
       (SELECT COUNT(*) FROM hubtrade.documentstatus_transitions x WHERE x.View_Type_Id = t.DocumentType_Id) AS transitions,
       (SELECT COUNT(*) FROM hubtrade.doc_view_status_names n WHERE n.View_Type_Id = t.DocumentType_Id) AS view_names,
       (SELECT COUNT(*) FROM hubtrade.doc_registry r WHERE r.DocumentType_Id = t.DocumentType_Id) AS docs
  FROM hubtrade.documenttypes t
  LEFT JOIN hubtrade.documentstatuses s ON s.DocumentType_id = t.DocumentType_Id
 GROUP BY t.DocumentType_Id, t.DocumentType_Code, t.Doc_Kind, t.Base_Type_Id
 ORDER BY t.DocumentType_Id;

SELECT (SELECT COUNT(*) FROM hubtrade.doc_registry) AS registry,
       (SELECT COUNT(*) FROM hubtrade.contracts) AS contracts,
       (SELECT COUNT(*) FROM hubtrade.wh_documents) AS wh_documents,
       (SELECT COUNT(*) FROM hubtrade.document_status_history) AS history,
       (SELECT COUNT(*) FROM hubtrade.contracts c LEFT JOIN hubtrade.doc_registry r ON r.Doc_Id = c.contract_id WHERE r.Doc_Id IS NULL) AS contracts_lost_0,
       (SELECT COUNT(*) FROM hubtrade.wh_documents d LEFT JOIN hubtrade.doc_registry r ON r.Doc_Id = d.WhDocument_Id WHERE r.Doc_Id IS NULL) AS wh_lost_0,
       (SELECT COUNT(*) FROM hubtrade.wh_document_lines l LEFT JOIN hubtrade.wh_documents d ON d.WhDocument_Id = l.WhDocument_Id WHERE d.WhDocument_Id IS NULL) AS lines_lost_0,
       (SELECT COUNT(*) FROM hubtrade.contractlines l LEFT JOIN hubtrade.contracts c ON c.contract_id = l.contract_id WHERE l.contract_id IS NOT NULL AND c.contract_id IS NULL) AS clines_lost_0,
       (SELECT COUNT(*) FROM hubtrade.doc_registry r JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = r.DocumentStatus_Id WHERE s.DocumentStatus_Code <> 'DRAFT' OR s.DocumentType_id <> r.DocumentType_Id) AS not_draft_0;
