-- 37t. Триггер удаления складских документов (после скрипта 37).
--      Запускает владелец триггеров.
--      Удалить можно документ в статусе DRAFT или CANCELLED; какие именно
--      отменённые документы можно удалять, решает WhDoc_Delete.
--      Триггер строк не меняется: строку можно удалить только у черновика
--      (при удалении документа строки удаляются каскадом, триггеры строк
--      при каскадном удалении не срабатывают). Обход — @ht_installer = 1.

DROP TRIGGER IF EXISTS cwatis.trg_wh_documents_bd;

DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` TRIGGER cwatis.trg_wh_documents_bd
BEFORE DELETE ON cwatis.wh_documents
FOR EACH ROW
begin
  if coalesce(@ht_installer, 0) = 0
     and not (OLD.Status_Code <=> 'DRAFT' or OLD.Status_Code <=> 'CANCELLED') then
    signal sqlstate '45000' set
    MESSAGE_TEXT = 'Удалить можно только документ в статусе DRAFT или CANCELLED';
  END IF;
END$$
DELIMITER ;
