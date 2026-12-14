CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`GeoLocation_SetLock`(IN _GeoLocation_Id int)
BEGIN
-- Совместимость: блокировки в locations нет, признак всегда 0.
  SELECT 0 AS _GeoLocation_Lock;
END
