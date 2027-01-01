DROP PROCEDURE IF EXISTS hubtrade.CheckRightObjectCode;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`CheckRightObjectCode`(
  IN _Code VARCHAR(100))
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: код локального объекта прав не должен совпадать с глобальным,
-- иначе локальный перекрыл бы его.
-- Используется: AddRightObject, EditRightObject
-- ---------------------------------------------------------------------
  IF EXISTS (SELECT 1 FROM global_db.right_objects g
              WHERE CONVERT(g.Right_Object_Code USING utf8mb4) COLLATE utf8mb4_0900_ai_ci = _Code) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Объект с таким кодом есть в глобальных правах. Укажите другой код.';
  END IF;
end
$$
DELIMITER ;
