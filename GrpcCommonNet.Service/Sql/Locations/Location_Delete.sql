CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Location_Delete`(IN p_ids TEXT)
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Удаление мест расположения по списку Id одним запросом.
--   p_ids — Id через запятую: '562,571'.
--   * Место, у которого есть потомки вне списка или на которое ссылаются
--     документы, контрагенты, банки и т.д., пропускает DELETE IGNORE
--     (внешние ключи). Потомки удаляются раньше родителя (по глубине),
--     поэтому ветка из одного списка удаляется за раз.
--   * Id, которых нет в базе, считаются удалёнными.
-- Результат: location_id неудалённых мест.
-- Используется: LocationRepository.DeleteIdsAsync
-- ---------------------------------------------------------------------
  DECLARE v_ids TEXT DEFAULT REPLACE(IFNULL(p_ids, ''), ' ', '');

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id мест расположения';
  END IF;

  IF v_ids <> '' THEN
    DELETE IGNORE FROM global_db.locations
     WHERE location_id IN (
             SELECT j.id
               FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j)
     ORDER BY CHAR_LENGTH(location_ids) - CHAR_LENGTH(REPLACE(location_ids, ',', '')) DESC;
  END IF;

  SELECT l.location_id
    FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
    JOIN global_db.locations l ON l.location_id = j.id;
END
