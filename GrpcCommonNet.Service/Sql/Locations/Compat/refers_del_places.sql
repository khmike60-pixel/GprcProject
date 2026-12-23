CREATE DEFINER=`bookkeep`@`%` PROCEDURE `refers`.`del_places`(IN _Ids text)
BEGIN
-- Совместимость: global_db.places заменена на global_db.locations (склады и места хранения, тип 2 и 3).
-- Удаляет места из списка вместе со всеми вложенными местами.
  DECLARE v_ids TEXT DEFAULT REPLACE(IFNULL(_Ids, ''), ' ', '');

  IF v_ids <> '' AND v_ids NOT REGEXP '^[0-9]+(,[0-9]+)*$' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Неверный список Id мест';
  END IF;

  IF v_ids <> '' THEN
    DELETE FROM global_db.locations
     WHERE location_type IN (2, 3)
       AND EXISTS (SELECT 1
                     FROM JSON_TABLE(CONCAT('[', v_ids, ']'), '$[*]' COLUMNS (id INT PATH '$')) j
                    WHERE FIND_IN_SET(j.id, location_ids) > 0)
     ORDER BY CHAR_LENGTH(location_ids) - CHAR_LENGTH(REPLACE(location_ids, ',', '')) DESC;
  END IF;
END
