CREATE DEFINER=`bookkeep`@`%` PROCEDURE `cwatis`.`DocStatus_Delete`(IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление статусов по списку Id одним запросом.
--   p_ids — Id через запятую: '67,68'.
--   * Удаляется статус только этого типа: копии у подчинённых типов
--     независимы и остаются.
--   * Переходы из статуса и в него удаляются вместе с ним (CASCADE).
--   * Статус, который стоит у документов или в их отметках статусов,
--     не удаляется: его пропускает DELETE IGNORE (внешние ключи).
--   * Id, которых нет в базе, считаются удалёнными.
-- Результат: DocumentStatus_Id неудалённых статусов.
-- Используется: DocumentStatusRepository.DeleteIdsAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id статусов';
  END IF;

  IF v_ids <> '' THEN
    DELETE IGNORE FROM cwatis.documentstatuses
     WHERE DocumentStatus_Id IN (
             SELECT j.id
               FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j);
  END IF;

  SELECT s.DocumentStatus_Id
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN cwatis.documentstatuses s ON s.DocumentStatus_Id = j.id;
END
