DROP PROCEDURE IF EXISTS hubtrade.Global_AddRightObject;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`Global_AddRightObject`(
  IN _ParentId INT,           -- 0 — верхний уровень
  IN _Name     VARCHAR(1000),
  IN _Code     VARCHAR(100))
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Добавляет глобальный объект прав. Возвращает его запись.
-- Использует: Global_CheckRightObjectCode, Global_SetParentsIds4RightObjects
-- Используется: PermissionRepository.AddRightObjectAsync
-- ---------------------------------------------------------------------
  DECLARE v_id INT;

  CALL hubtrade.Global_CheckRightObjectCode(_Code);

  INSERT INTO global_db.right_objects
     SET Right_Object_ParentId = _ParentId,
         Right_Object_Name = _Name,
         Right_Object_Code = _Code;
  SET v_id = LAST_INSERT_ID();

  CALL hubtrade.Global_SetParentsIds4RightObjects(v_id);

  SELECT * FROM global_db.right_objects WHERE Right_Object_Id = v_id;
end
$$
DELIMITER ;
