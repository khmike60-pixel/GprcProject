DROP PROCEDURE IF EXISTS hubtrade.Global_CheckRightObjectCode;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Global_CheckRightObjectCode`(
  IN _Code VARCHAR(100))
    READS SQL DATA
begin
-- ---------------------------------------------------------------------
-- Служебная: код глобального объекта прав не должен совпадать с локальным.
-- Используется: Global_AddRightObject, Global_EditRightObject
-- ---------------------------------------------------------------------
  IF EXISTS (SELECT 1 FROM hubtrade.right_objects o WHERE o.Right_Object_Code = _Code) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Объект с таким кодом есть в локальных правах. Укажите другой код.';
  END IF;
end
$$
DELIMITER ;
