CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocType_Move`(IN p_id INT, IN p_new_parent_id INT)
begin
-- ---------------------------------------------------------------------
-- Перенос узла (со всем поддеревом) к другому родителю.
-- p_new_parent_id = NULL — в корень (вид документа поддерева остаётся).
-- Под новым родителем поддерево получает его вид документа; если вид
-- меняется, а в поддереве есть документы — перенос запрещён.
-- Статусы и переходы узла и поддерева не меняются.
-- Проверенный или утверждённый тип не переносится (DocType__Changed).
-- Зависит от: DocType__RebuildSubtree, DocType__SetKind, DocType__Changed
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
  CALL hubtrade.DocType__Changed(p_id);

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
END