CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Places_NodeMove`(IN _Place_Id int, IN _Place_ParentId int, IN _Place_Ids varchar(1000), IN _Place_Names varchar(5000), IN _Place_GeoLocationId int, IN _MoveNode_Name varchar(255))
BEGIN
-- Совместимость: places заменена на locations (тип 2). Новый родитель —
-- место _Place_ParentId, а если его нет — город _Place_GeoLocationId.
  DECLARE v_parent INT DEFAULT COALESCE(NULLIF(_Place_ParentId, 0), NULLIF(_Place_GeoLocationId, 0));

  CALL global_db.Location__CheckParent(_Place_Id, 2, v_parent);

  UPDATE global_db.locations l
     SET l.location_ParentId = v_parent
   WHERE l.location_id = _Place_Id
     AND l.location_type = 2;

  CALL global_db.Location__RebuildPaths(_Place_Id);

  SELECT _Place_Id;
END
