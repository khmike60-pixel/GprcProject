CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`DocStatus_Delete`(
  IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление статусов по списку Id одним запросом.
--   p_ids — Id через запятую: '67,68'.
--   * Удаляется статус только этого типа: копии у подчинённых типов
--     независимы и остаются.
--   * Переходы из статуса и в него удаляются вместе с ним (CASCADE).
--   * Пустые отметки статуса (status_date IS NULL) удаляются: строки
--     отметки может не быть, это значит «не установлен».
--   * Не удаляется статус, который является родителем другого статуса.
--   * Не удаляется (его пропускает DELETE IGNORE, внешние ключи) статус,
--     который стоит у документов или установлен в их отметках.
--   * Id, которых нет в базе, считаются удалёнными.
-- Результат: DocumentStatus_Id неудалённых статусов.
-- Используется: DocumentStatusRepository.DeleteIdsAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids  TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');
  DECLARE v_free TEXT;

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id статусов';
  END IF;

  -- статусы без дочерних
  IF v_ids <> '' THEN
    SELECT IFNULL(GROUP_CONCAT(j.id), '') INTO v_free
      FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
     WHERE NOT EXISTS (SELECT 1 FROM cwatis.documentstatuses c WHERE c.Parent_Status_Id = j.id);
    SET v_ids = v_free;
  END IF;

  IF v_ids <> '' THEN
    DELETE FROM cwatis.whdocument_status_marks
     WHERE status_date IS NULL
       AND DocumentStatus_Id IN (
             SELECT j.id
               FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j);

    DELETE FROM cwatis.contract_status_marks
     WHERE status_date IS NULL
       AND DocumentStatus_Id IN (
             SELECT j.id
               FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j);

    DELETE IGNORE FROM cwatis.documentstatuses
     WHERE DocumentStatus_Id IN (
             SELECT j.id
               FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j);
  END IF;

  SELECT s.DocumentStatus_Id
    FROM JSON_TABLE(CONCAT('[', REPLACE(IFNULL(p_ids, ''), ' ', ''), ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN cwatis.documentstatuses s ON s.DocumentStatus_Id = j.id;
END
