CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`DocStatus_Delete`(
  IN p_ids TEXT)
begin
-- ---------------------------------------------------------------------
-- Удаление дополнительных статусов по списку Id.
--   p_ids — Id через запятую: '67,68'.
--   * Базовый статус (Is_Base = 1) не удаляется.
--   * Переходы и названия в представлениях удаляются вместе со статусом
--     (CASCADE).
--   * Статус, который стоит у документов или есть в их истории, не
--     удаляется (его пропускает DELETE IGNORE, внешние ключи).
--   * Id, которых нет в базе, считаются удалёнными.
-- Результат: DocumentStatus_Id неудалённых статусов.
-- Используется: DocumentStatusRepository.DeleteIdsAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id статусов';
  END IF;

  IF v_ids <> '' THEN
    DELETE IGNORE FROM hubtrade.documentstatuses
     WHERE Is_Base = 0
       AND DocumentStatus_Id IN (
             SELECT j.id FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j);
  END IF;

  SELECT s.DocumentStatus_Id
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN hubtrade.documentstatuses s ON s.DocumentStatus_Id = j.id;
END