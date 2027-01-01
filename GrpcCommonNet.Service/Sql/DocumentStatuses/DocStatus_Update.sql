CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocStatus_Update`(
  IN p_id      INT,
  IN p_view_id INT,            -- 0/NULL или тип статуса — название у типа; представление — название в представлении
  IN p_name    VARCHAR(100),
  IN p_short   VARCHAR(20))
begin
-- ---------------------------------------------------------------------
-- Изменение названия статуса.
--   * У типа статуса: наименование и краткое наименование (обязательно
--     наименование). Категория, тип, базовость и порядок не меняются.
--   * В представлении (p_view_id — представление типа статуса): своё
--     название в doc_view_status_names; пустое наименование — своё
--     название удаляется (показывается название основного типа).
--   * Проверенный или утверждённый тип (представление) не меняется
--     (DocType__Changed).
-- Результат: одна строка — статус в типе / представлении p_view_id
-- (как DocStatus_GetByType).
-- Используется: DocumentStatusRepository.UpdateAsync
-- ---------------------------------------------------------------------
  DECLARE v_type INT;
  DECLARE v_view INT;
  DECLARE v_base INT;

  SELECT DocumentType_id INTO v_type FROM hubtrade.documentstatuses WHERE DocumentStatus_Id = p_id;
  IF v_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус документа не найден';
  END IF;
  SET v_view = IFNULL(NULLIF(p_view_id, 0), v_type);

  IF v_view = v_type THEN
    IF COALESCE(TRIM(p_name), '') = '' THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Укажите наименование статуса';
    END IF;
    CALL hubtrade.DocType__Changed(v_type);
    UPDATE hubtrade.documentstatuses
       SET DocumentStatus_Name  = TRIM(p_name),
           DocumentStatus_Short = NULLIF(TRIM(p_short), '')
     WHERE DocumentStatus_Id = p_id;
  ELSE
    SELECT Base_Type_Id INTO v_base FROM hubtrade.documenttypes WHERE DocumentType_Id = v_view;
    IF NOT (v_base <=> v_type) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Представление не относится к типу статуса';
    END IF;
    CALL hubtrade.DocType__Changed(v_view);
    IF COALESCE(TRIM(p_name), '') = '' THEN
      DELETE FROM hubtrade.doc_view_status_names WHERE View_Type_Id = v_view AND DocumentStatus_Id = p_id;
    ELSE
      INSERT INTO hubtrade.doc_view_status_names (View_Type_Id, DocumentStatus_Id, Status_Name, Status_Short)
      VALUES (v_view, p_id, TRIM(p_name), NULLIF(TRIM(p_short), ''))
      ON DUPLICATE KEY UPDATE Status_Name = VALUES(Status_Name), Status_Short = VALUES(Status_Short);
    END IF;
  END IF;

  SELECT s.DocumentStatus_Id, s.DocumentType_id, s.DocumentStatus_Code,
         IFNULL(n.Status_Name, s.DocumentStatus_Name) AS DocumentStatus_Name,
         IFNULL(n.Status_Short, s.DocumentStatus_Short) AS DocumentStatus_Short,
         s.DocumentStatus_Order, s.Is_Base, s.Is_Base AS IsBase,
         s.DocumentStatus_Name AS Type_Name, s.DocumentStatus_Short AS Type_Short,
         (n.View_Type_Id IS NOT NULL) AS Has_View_Name
    FROM hubtrade.documentstatuses s
    LEFT JOIN hubtrade.doc_view_status_names n
           ON n.View_Type_Id = v_view AND n.DocumentStatus_Id = s.DocumentStatus_Id
   WHERE s.DocumentStatus_Id = p_id;
END