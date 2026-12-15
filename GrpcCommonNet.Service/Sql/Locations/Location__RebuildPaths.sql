CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Location__RebuildPaths`(IN p_id INT)
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: пересчитывает пути location_ids и location_names у места p_id
-- и у всех его потомков по ссылкам на родителей.
-- Используется: Location_Insert, Location_Update и процедуры совместимости
-- (Create_GeoLocation, Update_Places и др.)
-- ---------------------------------------------------------------------
  DECLARE v_ids   VARCHAR(1000) DEFAULT NULL;
  DECLARE v_names VARCHAR(2000) DEFAULT NULL;

  SELECT p.location_ids, p.location_names INTO v_ids, v_names
    FROM global_db.locations t
    JOIN global_db.locations p ON p.location_id = t.location_ParentId
   WHERE t.location_id = p_id;

  WITH RECURSIVE tree AS (
    SELECT t.location_id AS id,
           CAST(IF(v_ids IS NULL, t.location_id, CONCAT(v_ids, ',', t.location_id)) AS CHAR(1000)) AS ids,
           CAST(IF(v_names IS NULL, t.location_name, CONCAT(v_names, ' / ', t.location_name)) AS CHAR(2000)) AS names
      FROM global_db.locations t
     WHERE t.location_id = p_id
    UNION ALL
    SELECT c.location_id,
           CONCAT(tr.ids, ',', c.location_id),
           CONCAT(tr.names, ' / ', c.location_name)
      FROM global_db.locations c
      JOIN tree tr ON c.location_ParentId = tr.id
  )
  UPDATE global_db.locations l
    JOIN tree x ON x.id = l.location_id
     SET l.location_ids = x.ids,
         l.location_names = x.names;
END
