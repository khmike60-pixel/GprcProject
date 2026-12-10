CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`DocStatus_SetTransitions`(
  IN p_from_id  INT,
  IN p_to_ids   LONGTEXT)     -- JSON-массив id статусов, например [12,14]; не тип JSON: MySql.Data не распознаёт JSON в параметрах процедур
begin
-- =====================================================================
-- Заменяет все переходы из статуса p_from_id одной транзакцией.
--   * Пустой массив (или NULL) — переходов нет: статус становится финальным.
--   * Переход возможен только в другой статус того же типа документа.
-- Результат: переходы из p_from_id (Transition_Id, FromStatus_Id, ToStatus_Id).
-- Используется: DocumentStatusRepository.SetTransitionsAsync
-- =====================================================================
  DECLARE v_type_id INT;
  DECLARE v_ids     LONGTEXT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  SET v_ids = COALESCE(NULLIF(TRIM(p_to_ids), ''), '[]');
  IF JSON_VALID(v_ids) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Список статусов перехода задан неверно';
  END IF;
  IF JSON_TYPE(v_ids) <> 'ARRAY' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Список статусов перехода задан неверно';
  END IF;

  START TRANSACTION;
  -- блокируем статус: два одновременных изменения его переходов не смешаются
  SELECT DocumentType_id INTO v_type_id
    FROM cwatis.documentstatuses WHERE DocumentStatus_Id = p_from_id FOR UPDATE;
  IF v_type_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус документа не найден';
  END IF;

  IF EXISTS (SELECT 1
               FROM JSON_TABLE(v_ids, '$[*]' COLUMNS (id INT PATH '$')) j
               LEFT JOIN cwatis.documentstatuses s
                      ON s.DocumentStatus_Id = j.id AND s.DocumentType_id = v_type_id
              WHERE s.DocumentStatus_Id IS NULL OR j.id = p_from_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Переход возможен только в другой статус того же типа документа';
  END IF;

  DELETE FROM cwatis.documentstatus_transitions WHERE FromStatus_Id = p_from_id;

  INSERT INTO cwatis.documentstatus_transitions (FromStatus_Id, ToStatus_Id)
  SELECT DISTINCT p_from_id, j.id
    FROM JSON_TABLE(v_ids, '$[*]' COLUMNS (id INT PATH '$')) j;
  COMMIT;

  SELECT Transition_Id, FromStatus_Id, ToStatus_Id
    FROM cwatis.documentstatus_transitions
   WHERE FromStatus_Id = p_from_id
   ORDER BY ToStatus_Id;
END
