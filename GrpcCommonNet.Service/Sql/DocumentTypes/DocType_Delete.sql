CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`DocType_Delete`(IN p_id INT)
begin
-- ---------------------------------------------------------------------
-- Удаление типа. Только лист: тип с подчинёнными типами не удаляется.
-- Статусы типа удаляются вместе с ним (ON DELETE CASCADE).
-- Ссылки из документов (contracts и т.д.) проверяют внешние ключи.
-- Используется: DocumentTypeRepository.DeleteByIdAsync, DeleteIdsAsync
-- ---------------------------------------------------------------------
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  START TRANSACTION;
  IF EXISTS (SELECT 1 FROM cwatis.documenttypes WHERE ParentId = p_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'У типа есть подчинённые типы: сначала удалите или перенесите их';
  END IF;
  DELETE FROM cwatis.documenttypes WHERE DocumentType_Id = p_id;
  IF ROW_COUNT() = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип документа не найден';
  END IF;
  COMMIT;
END
