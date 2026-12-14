CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`GeoLocation_NodeMove`(IN _GeoLocation_Id int, IN _GeoLocation_Name varchar(255), IN _GeoLocation_ParentId int, IN _GeoLocation_Names varchar(5000), IN _GeoLocation_Ids varchar(1000))
BEGIN
-- Совместимость: geolocations заменена на locations. Переносит страну/город
-- под нового родителя (без родителя — становится страной). Пути строятся заново.
  DECLARE v_parent INT DEFAULT NULLIF(_GeoLocation_ParentId, 0);
  DECLARE v_type   INT DEFAULT IF(NULLIF(_GeoLocation_ParentId, 0) IS NULL, 0, 1);

  CALL global_db.Location__CheckParent(_GeoLocation_Id, v_type, v_parent);

  UPDATE global_db.locations l
     SET l.location_ParentId = v_parent,
         l.location_type = v_type
   WHERE l.location_id = _GeoLocation_Id
     AND l.location_type < 2;

  CALL global_db.Location__RebuildPaths(_GeoLocation_Id);

  SELECT _GeoLocation_Id AS Id;
END
