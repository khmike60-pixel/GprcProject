CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Places_NodeMove`(IN _Place_Id int, IN _Place_ParentId int, IN _Place_Ids varchar(1000), IN _Place_Names varchar(5000), IN _Place_GeoLocationId int, IN _MoveNode_Name varchar(255))
BEGIN
-- Совместимость: places заменена на locations (склады и места хранения, тип 2 и 3). Новый родитель —
-- место _Place_ParentId, а если его нет — город _Place_GeoLocationId.
  DECLARE v_parent INT DEFAULT COALESCE(NULLIF(_Place_ParentId, 0), NULLIF(_Place_GeoLocationId, 0));
  DECLARE v_type   INT DEFAULT NULL;

  SELECT l.location_type INTO v_type
    FROM global_db.locations l
   WHERE l.location_id = _Place_Id
     AND l.location_type IN (2, 3);

  IF v_type IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Склад или место хранения не найдены';
  END IF;

  CALL global_db.Location__CheckParent(_Place_Id, v_type, v_parent);

  UPDATE global_db.locations l
     SET l.location_ParentId = v_parent
   WHERE l.location_id = _Place_Id
     AND l.location_type IN (2, 3);

  CALL global_db.Location__RebuildPaths(_Place_Id);

  SELECT _Place_Id;
END
