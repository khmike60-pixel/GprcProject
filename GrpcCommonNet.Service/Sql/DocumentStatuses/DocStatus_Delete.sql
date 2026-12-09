CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`DocStatus_Delete`(IN p_id INT)
begin
-- ---------------------------------------------------------------------
-- Удаление статуса у типа и у всех его подчинённых типов (копии с тем же
-- кодом), одной транзакцией.
--   * Унаследованный статус (есть у родительского типа) не удаляется:
--     удалить его можно только у того предка, где он заведён.
--   * Статуса нет — ничего не делает (считается удалённым).
--   * Право на удаление проверяет триггер trg_documentstatuses_bd,
--     ссылки из документов — внешние ключи.
-- Используется: DocumentStatusRepository.DeleteIdsAsync
-- ---------------------------------------------------------------------
  DECLARE v_type_id     INT;
  DECLARE v_code        VARCHAR(30);
  DECLARE v_parent_name VARCHAR(500);
  DECLARE v_msg         VARCHAR(255);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  START TRANSACTION;
  SELECT DocumentType_id, DocumentStatus_Code INTO v_type_id, v_code
    FROM cwatis.documentstatuses WHERE DocumentStatus_Id = p_id FOR UPDATE;

  IF v_type_id IS NOT NULL THEN
    SELECT p.DocumentType_Name INTO v_parent_name
      FROM cwatis.documenttypes t
      JOIN cwatis.documenttypes p ON p.DocumentType_Id = t.ParentId
      JOIN cwatis.documentstatuses ps
        ON ps.DocumentType_id = p.DocumentType_Id AND ps.DocumentStatus_Code = v_code
     WHERE t.DocumentType_Id = v_type_id;
    IF v_parent_name IS NOT NULL THEN
      SET v_msg = LEFT(CONCAT('Статус унаследован от типа «', v_parent_name,
                              '»: удалить его можно только там'), 255);
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;

    -- сам статус и его копии во всех подчинённых типах
    WITH RECURSIVE sub AS (
      SELECT v_type_id AS id
      UNION ALL
      SELECT c.DocumentType_Id FROM cwatis.documenttypes c JOIN sub ON c.ParentId = sub.id
    )
    DELETE s FROM cwatis.documentstatuses s
      JOIN sub ON sub.id = s.DocumentType_id
     WHERE s.DocumentStatus_Code = v_code;
  END IF;
  COMMIT;
END
