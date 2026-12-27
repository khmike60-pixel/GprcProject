CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocType__SetKind`(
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
END