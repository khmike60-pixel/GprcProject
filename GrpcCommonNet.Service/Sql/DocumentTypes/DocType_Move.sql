CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`DocType_Move`(IN p_id INT, IN p_new_parent_id INT)
begin
-- ---------------------------------------------------------------------
-- Перенос узла (со всем поддеревом) к другому родителю.
-- p_new_parent_id = NULL — в корень.
-- Узел и его поддерево получают недостающие статусы нового родителя
-- (DocStatus__InheritSubtree); свои статусы поддерева сохраняются.
-- Зависит от: DocType__RebuildSubtree, DocStatus__InheritSubtree
-- Используется: DocumentTypeRepository.MoveDocumentTypeAsync
-- ---------------------------------------------------------------------
  DECLARE v_dummy INT;
  DECLARE v_cycle INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  START TRANSACTION;
  SET v_dummy = (SELECT DocumentType_Id FROM cwatis.documenttypes
                  WHERE DocumentType_Id = p_id FOR UPDATE);
  IF v_dummy IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип документа не найден';
  END IF;

  IF p_new_parent_id IS NOT NULL THEN
    SET v_dummy = (SELECT DocumentType_Id FROM cwatis.documenttypes
                    WHERE DocumentType_Id = p_new_parent_id FOR UPDATE);
    IF v_dummy IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Новый родительский тип не найден';
    END IF;

    -- новый родитель не может лежать внутри переносимого поддерева
    WITH RECURSIVE sub AS (
      SELECT DocumentType_Id AS id FROM cwatis.documenttypes WHERE DocumentType_Id = p_id
      UNION ALL
      SELECT c.DocumentType_Id FROM cwatis.documenttypes c JOIN sub ON c.ParentId = sub.id
    )
    SELECT COUNT(*) INTO v_cycle FROM sub WHERE id = p_new_parent_id;
    IF v_cycle > 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Нельзя перенести тип внутрь его собственного поддерева';
    END IF;
  END IF;

  UPDATE cwatis.documenttypes SET ParentId = p_new_parent_id WHERE DocumentType_Id = p_id;
  CALL cwatis.DocType__RebuildSubtree(p_id);
  CALL cwatis.DocStatus__InheritSubtree(p_id);
  COMMIT;
END
