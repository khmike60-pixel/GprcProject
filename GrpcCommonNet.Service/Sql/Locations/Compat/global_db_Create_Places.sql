CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Create_Places`(IN _Place_ParentId int, IN _Place_Name varchar(255), IN _Place_Names varchar(5000), IN _Place_Ids varchar(1000), IN _Place_GeoLocationId int)
BEGIN
-- Совместимость: places заменена на locations. Родитель — место
-- _Place_ParentId, а если его нет — город _Place_GeoLocationId.
-- В городе создаётся склад (тип 2), в складе или месте — место хранения (тип 3).
-- Краткое обозначение не задаётся (его заполняют в форме «Склады и места»).
  DECLARE v_parent INT DEFAULT COALESCE(NULLIF(_Place_ParentId, 0), NULLIF(_Place_GeoLocationId, 0));
  DECLARE v_id     INT;
  DECLARE v_type   INT DEFAULT 2;

  SET _Place_Name = REPLACE(_Place_Name, '%', '*');
  SELECT IF(p.location_type IN (2, 3), 3, 2) INTO v_type
    FROM global_db.locations p
   WHERE p.location_id = v_parent;

  CALL global_db.Location__CheckParent(NULL, v_type, v_parent);

  INSERT INTO global_db.locations (location_ParentId, location_name, location_type, location_data)
  VALUES (v_parent, _Place_Name, v_type, JSON_OBJECT());
  SET v_id = LAST_INSERT_ID();
  CALL global_db.Location__RebuildPaths(v_id);

  SELECT v_id AS _Place_Id;
END
