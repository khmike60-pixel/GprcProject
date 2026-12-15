CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`RecalculateChildPaths`(IN p_ParentId int)
BEGIN
-- Совместимость: geolocations заменена на locations.
  CALL global_db.Location__RebuildPaths(p_ParentId);
END
