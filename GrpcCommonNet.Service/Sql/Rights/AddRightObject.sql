DROP PROCEDURE IF EXISTS hubtrade.AddRightObject;
DELIMITER $$
CREATE DEFINER=`bookkeep`@`%` PROCEDURE `hubtrade`.`AddRightObject`(
  IN _ParentId INT,           -- 0 — верхний уровень
  IN _Name     VARCHAR(1000),
  IN _Code     VARCHAR(100))
    MODIFIES SQL DATA
begin
-- ---------------------------------------------------------------------
-- Добавляет локальный объект прав. Возвращает его запись.
-- Использует: CheckRightObjectCode, SetParentsIds4RightObjects
-- Используется: PermissionRepository.AddRightObjectAsync
-- ---------------------------------------------------------------------
  DECLARE v_id INT;

  CALL hubtrade.CheckRightObjectCode(_Code);

  INSERT INTO hubtrade.right_objects
     SET Right_Object_ParentId = _ParentId,
         Right_Object_Name = _Name,
         Right_Object_Code = _Code;
  SET v_id = LAST_INSERT_ID();

  CALL hubtrade.SetParentsIds4RightObjects(v_id);

  SELECT * FROM hubtrade.right_objects WHERE Right_Object_Id = v_id;
end
$$
DELIMITER ;
