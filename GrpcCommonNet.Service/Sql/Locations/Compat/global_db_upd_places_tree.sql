CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`upd_places_tree`(IN p_name varchar(255), IN p_id int)
BEGIN
-- Совместимость: places заменена на locations (склады и места хранения, тип 2 и 3). Переименование места.
  UPDATE global_db.locations l
     SET l.location_name = p_name
   WHERE l.location_id = p_id
     AND l.location_type IN (2, 3);

  CALL global_db.Location__RebuildPaths(p_id);
END
