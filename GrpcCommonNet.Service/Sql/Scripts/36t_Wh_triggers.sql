-- 36t. Триггеры складских документов под новую схему статусов (скрипт 36).
--      Запускает владелец триггеров ПОСЛЕ скрипта 36: старые триггеры
--      ссылаются на удалённый wh_documents.DocumentStatus_Id, и до замены
--      удаление документов и строк завершается ошибкой «Unknown column».
--      Логика прежняя: удалить можно только документ (строку документа)
--      в статусе DRAFT; обход — @ht_installer = 1.

DROP TRIGGER IF EXISTS cwatis.trg_wh_documents_bd;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` TRIGGER cwatis.trg_wh_documents_bd
BEFORE DELETE ON cwatis.wh_documents
FOR EACH ROW
begin
  if coalesce(@ht_installer, 0) = 0
     and not (OLD.Status_Code <=> 'DRAFT') then
    signal sqlstate '45000' set
    MESSAGE_TEXT = 'Удалить можно только документ в статусе DRAFT';
  END IF;
END$$
DELIMITER ;

DROP TRIGGER IF EXISTS cwatis.trg_wh_document_lines_bd;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` TRIGGER cwatis.trg_wh_document_lines_bd
BEFORE DELETE ON cwatis.wh_document_lines
FOR EACH ROW
begin
  if coalesce(@ht_installer, 0) = 0
     and not exists (select 1 from cwatis.wh_documents d
                      where d.WhDocument_Id = OLD.WhDocument_Id
                        and d.Status_Code = 'DRAFT') then
    signal sqlstate '45000' set
    MESSAGE_TEXT = 'Удалить строку можно только у документа в статусе DRAFT';
  END IF;
END$$
DELIMITER ;
