CREATE DEFINER=`bookkeep`@`%` PROCEDURE `global_db`.`Place_SetLock`(IN _Place_Id int)
BEGIN
-- Совместимость: блокировки в locations нет, признак всегда 0.
  SELECT 0 AS _Place_Lock;
END
