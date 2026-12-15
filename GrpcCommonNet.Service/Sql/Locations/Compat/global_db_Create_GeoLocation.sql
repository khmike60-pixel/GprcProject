CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Create_GeoLocation`(IN _GeoLocation_Id int, IN _GeoLocation_ParentId int, IN _GeoLocation_Name varchar(255), IN _GeoLocation_MCode varchar(255), IN _GeoLocation_Names varchar(5000), IN _GeoLocation_Ids varchar(1000))
BEGIN
-- Совместимость: geolocations заменена на locations. Создаёт страну (без родителя)
-- или город. _GeoLocation_Id, _MCode, _Names, _Ids не используются: пути строятся заново.
  DECLARE v_parent INT DEFAULT NULLIF(_GeoLocation_ParentId, 0);
  DECLARE v_type   INT DEFAULT IF(NULLIF(_GeoLocation_ParentId, 0) IS NULL, 0, 1);
  DECLARE v_id     INT;

  SET _GeoLocation_Name = REPLACE(_GeoLocation_Name, '%', '*');
  CALL global_db.Location__CheckParent(NULL, v_type, v_parent);

  INSERT INTO global_db.locations (location_ParentId, location_name, location_type, location_data)
  VALUES (v_parent, _GeoLocation_Name, v_type, JSON_OBJECT());
  SET v_id = LAST_INSERT_ID();
  CALL global_db.Location__RebuildPaths(v_id);

  SELECT v_id AS _GeoLocation_Id;
END
