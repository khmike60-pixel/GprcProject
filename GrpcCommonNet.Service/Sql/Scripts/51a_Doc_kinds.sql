-- =====================================================================
-- 51a. Дополнение к 51: виды документов и представления для чтения
-- ---------------------------------------------------------------------
-- Для базы, где выполнен 51 в первой редакции (без видов документов).
--   * document_kinds, documenttypes.Doc_Kind (по головным типам,
--     потомки наследуют);
--   * v_wh_documents, v_contracts — с прежними именами колонок.
-- Выполнять после 51 и 51t, перед 52. Повторный запуск — ошибка.
-- =====================================================================
SET NAMES utf8mb4;
SET @old_mode = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES';

DROP PROCEDURE IF EXISTS hubtrade.__s51a_guard;
DELIMITER $$
CREATE PROCEDURE hubtrade.__s51a_guard()
begin
  IF NOT EXISTS (SELECT 1 FROM information_schema.TABLES WHERE TABLE_SCHEMA = 'hubtrade' AND TABLE_NAME = 'doc_registry') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Сначала выполните скрипты 51 и 51t';
  END IF;
  IF EXISTS (SELECT 1 FROM information_schema.TABLES WHERE TABLE_SCHEMA = 'hubtrade' AND TABLE_NAME = 'document_kinds') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Скрипт 51a уже выполнен';
  END IF;
END$$
DELIMITER ;
CALL hubtrade.__s51a_guard();
DROP PROCEDURE hubtrade.__s51a_guard;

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

-- Проверка: вид у каждого типа, кроме корней без вида
SELECT t.DocumentType_Id, t.DocumentType_Code, t.ParentId, t.Doc_Kind
  FROM hubtrade.documenttypes t
 ORDER BY t.ids;
SELECT (SELECT COUNT(*) FROM hubtrade.v_contracts) AS v_contracts, (SELECT COUNT(*) FROM hubtrade.contracts) AS contracts,
       (SELECT COUNT(*) FROM hubtrade.v_wh_documents) AS v_wh_documents, (SELECT COUNT(*) FROM hubtrade.wh_documents) AS wh_documents;
