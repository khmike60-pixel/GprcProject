CREATE DEFINER=`bookkeep`@`%` FUNCTION `global_db`.`Location__WarehouseId`(
  p_ids VARCHAR(1000))            -- путь location_ids места (через запятую)
  RETURNS INT
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: склад (тип 2) на пути location_ids; NULL — пути склада нет
-- (страна, город). Для склада — он сам, для места хранения — его склад.
-- Используется: Location__CheckParent, Location__CheckNameCode
-- ---------------------------------------------------------------------
  DECLARE v_id INT DEFAULT NULL;

  SELECT l.location_id INTO v_id
    FROM global_db.locations l
   WHERE l.location_type = 2
     AND FIND_IN_SET(l.location_id, p_ids) > 0
   LIMIT 1;

  RETURN v_id;
END
