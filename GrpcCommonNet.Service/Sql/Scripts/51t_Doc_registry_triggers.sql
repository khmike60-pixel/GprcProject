-- =====================================================================
-- 51t. Триггеры под реестр документов (выполнять сразу после 51)
-- ---------------------------------------------------------------------
-- 1. Удаляются:
--    tr_contracts_before_update   — подстановка банковского счёта и
--      подписанта переходит в процедуры Contract_Create / Contract_Update
--      (продавец и покупатель теперь в doc_registry);
--    tr_contractlines_after_update — итоги контракта считают процедуры
--      (Doc__SetSums), колонок сумм в contracts больше нет.
--    tr_contractlines_before_insert / _before_update (суммы строки) — остаются.
-- 2. trg_wh_document_lines_bd — «только в DRAFT» по категории статуса в реестре.
-- 3. trg_documentstatuses_bu — без Parent_Status_Id; пользователь меняет
--    только название и краткое название (тип, категорию, признак базового
--    и порядок — нельзя).
-- =====================================================================

SET NAMES utf8mb4;
SET @old_mode = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES';

DROP TRIGGER IF EXISTS hubtrade.tr_contracts_before_update;
DROP TRIGGER IF EXISTS hubtrade.tr_contractlines_after_update;

DROP TRIGGER IF EXISTS hubtrade.trg_wh_document_lines_bd;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` TRIGGER hubtrade.trg_wh_document_lines_bd
BEFORE DELETE ON hubtrade.wh_document_lines FOR EACH ROW
begin
  if coalesce(@ht_installer, 0) = 0
     and not exists (select 1
                       from hubtrade.doc_registry r
                       join hubtrade.documentstatuses s on s.DocumentStatus_Id = r.DocumentStatus_Id
                      where r.Doc_Id = OLD.WhDocument_Id
                        and s.DocumentStatus_Code = 'DRAFT') then
    signal sqlstate '45000' set
    MESSAGE_TEXT = 'Удалить строку можно только у документа в статусе категории DRAFT';
  END IF;
END$$
DELIMITER ;

DROP TRIGGER IF EXISTS hubtrade.trg_documentstatuses_bu;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` TRIGGER hubtrade.trg_documentstatuses_bu
BEFORE UPDATE ON hubtrade.documentstatuses FOR EACH ROW
begin
  if coalesce(@ht_installer, 0) = 0
     and not (    NEW.DocumentType_id      <=> OLD.DocumentType_id
              and NEW.DocumentStatus_Code  <=> OLD.DocumentStatus_Code
              and NEW.Is_Base              <=> OLD.Is_Base
              and NEW.DocumentStatus_Order <=> OLD.DocumentStatus_Order) then
    signal sqlstate '45000' set
    MESSAGE_TEXT = 'У статуса пользователь может менять только название';
  END IF;
END$$
DELIMITER ;

SET SESSION sql_mode = @old_mode;

SELECT TRIGGER_NAME, EVENT_OBJECT_TABLE, ACTION_TIMING, EVENT_MANIPULATION
  FROM information_schema.TRIGGERS
 WHERE TRIGGER_SCHEMA = 'hubtrade'
 ORDER BY EVENT_OBJECT_TABLE, TRIGGER_NAME;
