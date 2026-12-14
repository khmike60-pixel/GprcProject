CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Update_Places`(IN _Place_Id int, IN _Place_Name varchar(255), IN _Place_Names varchar(5000), IN _Place_Ids varchar(1000))
BEGIN
-- Совместимость: places заменена на locations (тип 2). Переименование места.
  SET _Place_Name = REPLACE(REPLACE(_Place_Name, '%', '*'), ' / ', '/');

  UPDATE global_db.locations l
     SET l.location_name = _Place_Name
   WHERE l.location_id = _Place_Id
     AND l.location_type = 2;

  CALL global_db.Location__RebuildPaths(_Place_Id);

  SELECT _Place_Id;
END
