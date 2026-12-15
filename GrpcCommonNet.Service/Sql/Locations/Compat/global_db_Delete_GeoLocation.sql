CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Delete_GeoLocation`(IN _GeoLocation_Id int)
BEGIN
-- Совместимость: geolocations заменена на locations.
  DECLARE result INT DEFAULT 0;

  DELETE FROM global_db.locations
   WHERE location_id = _GeoLocation_Id
     AND location_type < 2;

  SET result = IF(ROW_COUNT() > 0, 1, 0);
  SELECT result AS IsDeleted;
END
