CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocStatus_SetTransitions`(
  IN p_view_id    INT,
  IN p_from_id    INT,
  IN p_to_ids     LONGTEXT,     -- JSON-массив id статусов, например [12,14]
  IN p_system_ids LONGTEXT)     -- JSON-массив: какие из p_to_ids — системные переходы; NULL — нет
begin
-- =====================================================================
-- Заменяет все переходы из статуса p_from_id в форме типа или
-- представления p_view_id одной транзакцией.
--   * Статусы — основного типа (для представления — типа Base_Type_Id).
--   * Пустой массив (или NULL) — из статуса в этой форме переходов нет.
--   * Переход возможен только в другой статус того же типа.
--   * Проверенный или утверждённый тип (представление) не меняется
--     (DocType__Changed).
--   * p_system_ids — подмножество p_to_ids с Is_System = 1.
-- (MySql.Data не распознаёт JSON в параметрах процедур — текст.)
-- Результат: переходы из p_from_id в этой форме.
-- Используется: DocumentStatusRepository.SetTransitionsAsync
-- =====================================================================
  DECLARE v_main    INT;
  DECLARE v_type_id INT;
  DECLARE v_ids     LONGTEXT;
  DECLARE v_sys     LONGTEXT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  SET v_ids = COALESCE(NULLIF(TRIM(p_to_ids), ''), '[]');
  SET v_sys = COALESCE(NULLIF(TRIM(p_system_ids), ''), '[]');
  IF JSON_VALID(v_ids) = 0 OR JSON_VALID(v_sys) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Список статусов перехода задан неверно';
  END IF;
  IF JSON_TYPE(v_ids) <> 'ARRAY' OR JSON_TYPE(v_sys) <> 'ARRAY' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Список статусов перехода задан неверно';
  END IF;

  START TRANSACTION;
  SELECT IFNULL(Base_Type_Id, DocumentType_Id) INTO v_main
    FROM hubtrade.documenttypes WHERE DocumentType_Id = p_view_id;
  IF v_main IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Тип документа не найден';
  END IF;
  CALL hubtrade.DocType__Changed(p_view_id);
  SELECT DocumentType_id INTO v_type_id
    FROM hubtrade.documentstatuses WHERE DocumentStatus_Id = p_from_id FOR UPDATE;
  IF NOT (v_type_id <=> v_main) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Статус не относится к типу документа';
  END IF;

  IF EXISTS (SELECT 1
               FROM JSON_TABLE(v_ids, '$[*]' COLUMNS (id INT PATH '$')) j
               LEFT JOIN hubtrade.documentstatuses s
                      ON s.DocumentStatus_Id = j.id AND s.DocumentType_id = v_main
              WHERE s.DocumentStatus_Id IS NULL OR j.id = p_from_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Переход возможен только в другой статус того же типа документа';
  END IF;

  DELETE FROM hubtrade.documentstatus_transitions WHERE View_Type_Id = p_view_id AND FromStatus_Id = p_from_id;

  INSERT INTO hubtrade.documentstatus_transitions (View_Type_Id, FromStatus_Id, ToStatus_Id, Is_System)
  SELECT p_view_id, p_from_id, j.id,
         MAX(EXISTS (SELECT 1 FROM JSON_TABLE(v_sys, '$[*]' COLUMNS (id INT PATH '$')) k WHERE k.id = j.id))
    FROM JSON_TABLE(v_ids, '$[*]' COLUMNS (id INT PATH '$')) j
   GROUP BY j.id;
  COMMIT;

  SELECT Transition_Id, View_Type_Id, FromStatus_Id, ToStatus_Id, Is_System
    FROM hubtrade.documentstatus_transitions
   WHERE View_Type_Id = p_view_id AND FromStatus_Id = p_from_id
   ORDER BY ToStatus_Id;
END